/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "updatepolicy.h"

#include <KConfig>
#include <KConfigGroup>
#include <KLazyLocalizedString>
#include <KLocalizedString>

#include <QFile>
#include <QRegularExpression>

using namespace Qt::StringLiterals;

namespace UpdatePolicy
{
namespace
{
const QString kFile = u"PlasmaDiscoverUpdates"_s;
const QString kOwn = u"ReBreeze"_s;
const QString kState = u"ReBreezeState"_s;

struct Rule {
    QRegularExpression re;
    int level;
    KLazyLocalizedString why;
};

const QList<Rule> &rules()
{
    // the parts that are only replaced when the computer (or the session)
    // starts again; checked in this order, the first match wins
    static const QList<Rule> list = {
        {QRegularExpression(u"^(kernel|kernel-rt)(-core|-modules.*|-uki.*)?$"_s), System, kli18n("A new kernel is used after a restart")},
        {QRegularExpression(u"^(kmod|akmod)-"_s), System, kli18n("Drivers are loaded when the computer starts")},
        {QRegularExpression(u"(^linux-firmware|-firmware$|^microcode_ctl$|-ucode)"_s), System, kli18n("Firmware is loaded when the computer starts")},
        {QRegularExpression(u"^(glibc|systemd|dbus|dbus-broker|dbus-daemon|dbus-libs|dracut|grub2|shim|sddm)(-.*)?$"_s), System,
         kli18n("A core part of the system: it is replaced when the computer restarts")},
        {QRegularExpression(u"^(mesa|xorg-x11-drv-nvidia|nvidia-)"_s), System, kli18n("Graphics drivers are in use by the whole desktop")},
        {QRegularExpression(u"^(plasma|kwin|libplasma|kf6|qt6|qt5|kdecoration|kglobalacceld|layer-shell-qt|powerdevil|polkit-kde|xdg-desktop-portal|"
                            u"pipewire|wireplumber|xorg-x11-server|xwayland|kscreen|libkscreen|breeze|ksystemstats|kde-gtk-config)"_s),
         Session, kli18n("The desktop uses it until you log out")},
    };
    return list;
}
}

Settings read()
{
    Settings s;
    KConfig updates(kFile);
    const KConfigGroup global = updates.group(u"Global"_s), own = updates.group(kOwn);
    s.automatic = global.readEntry("UseUnattendedUpdates", false);
    s.interval = global.readEntry("RequiredNotificationInterval", 86400);
    s.packages = own.readEntry("SystemPackages", true);
    s.flatpaks = own.readEntry("Flatpaks", true);
    const QTime t = QTime::fromString(own.readEntry("CheckTime", u"10:00"_s), u"HH:mm"_s);
    if (t.isValid()) s.time = t;
    s.install = own.readEntry("Automatic", u"install"_s) != "download"_L1;
    s.meteredDownloads = own.readEntry("MeteredDownloads", false);
    s.pausedUntil = QDate::fromString(own.readEntry("PausedUntil", QString()), Qt::ISODate);
    s.notifications = own.readEntry("Notifications", true);
    s.securityOnly = own.readEntry("SecurityOnly", false);
    const QString apply = own.readEntry("Apply", QString());
    if (apply == "now"_L1 || apply == "restart"_L1 || apply == "ask"_L1) {
        s.apply = apply;
    } else {
        KConfig discover(u"discoverrc"_s);
        s.apply = discover.group(u"Software"_s).readEntry("UseOfflineUpdates", false) ? u"restart"_s : u"now"_s;
    }
    if (atomic()) s.apply = u"restart"_s;
    return s;
}

bool atomic()
{
    return QFile::exists(u"/run/ostree-booted"_s);
}

QString levelName(int level)
{
    switch (level) {
    case App:
        return u"app"_s;
    case Session:
        return u"session"_s;
    case System:
        return u"system"_s;
    }
    return u"none"_s;
}

int levelOf(const QString &name)
{
    return name == "system"_L1 ? System : name == "session"_L1 ? Session : name == "app"_L1 ? App : None;
}

QVariantMap classify(const QString &kind, const QString &name, uint pkRestart, bool running)
{
    int level = None;
    QString why;
    if (kind == "package"_L1) {
        for (const Rule &r : rules()) {
            if (r.re.match(name).hasMatch()) {
                level = r.level;
                why = r.why.toString();
                break;
            }
        }
        // what the update information says, if it asks for more
        const int pk = pkRestart == 4 || pkRestart == 6 ? System : pkRestart == 3 || pkRestart == 5 ? Session : pkRestart == 2 ? App : None;
        if (pk > level) {
            level = pk;
            why = pk == System ? i18n("The update information asks for a restart")
                : pk == Session ? i18n("The update information asks to log out")
                                : i18n("The update information asks to restart the app");
        }
    }
    if (level < App && running) {
        level = App;
        why = i18n("The app is open: it uses the new version after it starts again");
    }
    if (level == None) why = i18n("No restart needed");
    return QVariantMap{{u"level"_s, levelName(level)}, {u"reason"_s, why}};
}

QString bootId()
{
    QFile f(u"/proc/sys/kernel/random/boot_id"_s);
    return f.open(QIODevice::ReadOnly) ? QString::fromLatin1(f.readAll()).trimmed() : QString();
}

void recordCheck(const QDateTime &when)
{
    KConfig c(kFile);
    c.group(kState).writeEntry("LastCheck", when.toString(Qt::ISODate));
}

void recordInstall(const QDateTime &when)
{
    KConfig c(kFile);
    c.group(kState).writeEntry("LastInstall", when.toString(Qt::ISODate));
}

void recordRestart(const QString &level)
{
    KConfig c(kFile);
    KConfigGroup g = c.group(kState);
    if (level != "system"_L1 && level != "session"_L1) {
        g.deleteEntry("RestartNeeded");
        g.deleteEntry("RestartBoot");
        g.deleteEntry("RestartSession");
        return;
    }
    // a system restart already asked for stays, a log-out does not lower it
    if (level == "session"_L1 && restartNeeded() == "system"_L1) return;
    g.writeEntry("RestartNeeded", level);
    g.writeEntry("RestartBoot", bootId());
    g.writeEntry("RestartSession", qEnvironmentVariable("XDG_SESSION_ID"));
}

QString restartNeeded()
{
    KConfig c(kFile);
    const KConfigGroup g = c.group(kState);
    const QString level = g.readEntry("RestartNeeded", QString());
    // done once the computer started again (or, for the session, logged in again)
    if (level.isEmpty() || g.readEntry("RestartBoot", QString()) != bootId()) return {};
    if (level == "session"_L1 && g.readEntry("RestartSession", QString()) != qEnvironmentVariable("XDG_SESSION_ID")) return {};
    return level;
}

QDateTime lastCheck()
{
    KConfig c(kFile);
    return QDateTime::fromString(c.group(kState).readEntry("LastCheck", QString()), Qt::ISODate);
}

QDateTime lastInstall()
{
    KConfig c(kFile);
    return QDateTime::fromString(c.group(kState).readEntry("LastInstall", QString()), Qt::ISODate);
}

QDateTime nextCheck(const Settings &s, const QDateTime &last, const QDateTime &now)
{
    if (s.interval < 0) return {};
    if (!last.isValid()) return now;
    const int days = std::max(1, s.interval / 86400);
    QDateTime due(last.date().addDays(days), s.time);
    // a missed time (the computer was off) is caught up at once
    return due;
}

QVariantMap automaticPlan(const Settings &s, bool metered, const QDate &today)
{
    QString why;
    if (s.interval < 0) why = u"never"_s;
    else if (!s.automatic || (!s.packages && !s.flatpaks)) why = u"off"_s;
    else if (s.paused(today)) why = u"paused"_s;
    else if (metered && !s.meteredDownloads) why = u"metered"_s;
    // "ask": nothing is installed by itself, the download is prepared
    const bool install = s.install && s.apply != "ask"_L1;
    return QVariantMap{
        {u"run"_s, why.isEmpty()},
        {u"why"_s, why},
        {u"packages"_s, s.packages},
        {u"flatpaks"_s, s.flatpaks},
        {u"install"_s, install},
        {u"offline"_s, s.apply != "now"_L1},
    };
}
}
