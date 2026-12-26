/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "desktop.h"

#include <KConfig>
#include <KConfigGroup>
#include <KSharedConfig>
#include <KUser>

#include <QColor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDir>
#include <QFileInfo>
#include <QMap>
#include <QProcess>
#include <QStandardPaths>
#include <QUrl>

using namespace Qt::StringLiterals;

namespace
{
KConfigGroup readGroup(const QString &file, const QString &name)
{
    KSharedConfig::Ptr cfg = KSharedConfig::openConfig(file, KConfig::NoGlobals);
    cfg->reparseConfiguration();
    return cfg->group(name);
}
}

Desktop::Desktop(QObject *parent)
    : QObject(parent)
{
    // ReBreeze colour schemes: one entry per accent with its dark and its
    // light scheme ("ReBreezeEisblau" and "ReBreezeEisblauLight"); the
    // swatch shows the accent as it looks on dark (DecorationFocus)
    QStringList seen;
    QMap<QString, QVariantMap> byBase;
    QStringList order;
    const QStringList dirs = QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"color-schemes"_s, QStandardPaths::LocateDirectory);
    for (const QString &dir : dirs) {
        const QStringList files = QDir(dir).entryList({u"ReBreeze*.colors"_s}, QDir::Files, QDir::Name);
        for (const QString &file : files) {
            const QString id = QFileInfo(file).completeBaseName();
            if (seen.contains(id)) {
                continue;
            }
            seen << id;
            const bool light = id.endsWith(u"Light"_s);
            const QString base = light ? id.chopped(5) : id;
            KConfig scheme(dir + u'/' + file, KConfig::SimpleConfig);
            const QList<int> rgb = scheme.group(u"Colors:View"_s).readEntry("DecorationFocus", QList<int>{});
            const QColor color = rgb.size() >= 3 ? QColor(rgb[0], rgb[1], rgb[2]) : QColor(Qt::gray);
            QVariantMap &entry = byBase[base];
            if (!order.contains(base)) {
                order << base;
            }
            if (light) {
                entry[u"lightId"_s] = id;
                entry[u"lightColor"_s] = color;
            } else {
                QString name = scheme.group(u"General"_s).readEntry("Name", id);
                // "ReBreeze (Ice blue)" → "Ice blue"
                if (name.contains(u'(')) {
                    name = name.section(u'(', 1).chopped(1);
                }
                entry[u"id"_s] = id;
                entry[u"name"_s] = name;
                entry[u"color"_s] = color;
            }
        }
    }
    for (const QString &base : std::as_const(order)) {
        QVariantMap entry = byBase.value(base);
        if (!entry.contains(u"id"_s)) {
            continue;
        }
        if (!entry.contains(u"lightId"_s)) {
            entry[u"lightId"_s] = entry.value(u"id"_s);
        }
        m_accents << entry;
    }
}

QString Desktop::wallpaper() const
{
    KSharedConfig::Ptr cfg = KSharedConfig::openConfig(u"plasma-org.kde.plasma.desktop-appletsrc"_s, KConfig::NoGlobals);
    cfg->reparseConfiguration();
    const KConfigGroup containments = cfg->group(u"Containments"_s);
    for (const QString &id : containments.groupList()) {
        // only desktops have an image wallpaper, panels don't
        const KConfigGroup c = containments.group(id);
        const QString image = c.group(u"Wallpaper"_s).group(u"org.kde.image"_s).group(u"General"_s).readEntry("Image");
        if (image.isEmpty()) {
            continue;
        }
        QString path = QUrl(image).isLocalFile() ? QUrl(image).toLocalFile() : image;
        // a wallpaper package (folder): take its largest image
        if (QFileInfo(path).isDir()) {
            const QFileInfoList imgs = QDir(path + u"/contents/images"_s).entryInfoList(QDir::Files, QDir::Size);
            path = imgs.isEmpty() ? QString() : imgs.first().absoluteFilePath();
        }
        if (!path.isEmpty()) {
            return QUrl::fromLocalFile(path).toString();
        }
    }
    return {};
}

QString Desktop::colorScheme() const
{
    return readGroup(u"kdeglobals"_s, u"General"_s).readEntry("ColorScheme");
}

bool Desktop::lightMode() const
{
    const QString id = colorScheme();
    return id.startsWith(u"ReBreeze"_s) ? id.endsWith(u"Light"_s) : readGroup(u"kdeglobals"_s, u"Colors:Window"_s).readEntry("BackgroundNormal", QColor(Qt::white)).lightnessF() >= 0.5;
}

void Desktop::setLightMode(bool light)
{
    // the same accent in the other mode; from a foreign scheme: Eisblau
    QString base = colorScheme();
    if (!base.startsWith(u"ReBreeze"_s)) {
        base = u"ReBreezeEisblau"_s;
    }
    if (base.endsWith(u"Light"_s)) {
        base.chop(5);
    }
    setColorScheme(light ? base + u"Light"_s : base);
}

QVariantList Desktop::accents() const
{
    return m_accents;
}

void Desktop::setColorScheme(const QString &id)
{
    if (id == colorScheme()) {
        return;
    }
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p](int code, QProcess::ExitStatus status) {
        if (code != 0 || status != QProcess::NormalExit) {
            const QString err = QString::fromLocal8Bit(p->readAllStandardError()).trimmed();
            qWarning("plasma-apply-colorscheme: %s", qUtf8Printable(err));
            Q_EMIT colorSchemeFailed(err.isEmpty() ? QStringLiteral("exit code %1").arg(code) : err);
        }
        p->deleteLater();
        Q_EMIT changed();
    });
    connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        qWarning("plasma-apply-colorscheme could not be started");
        Q_EMIT colorSchemeFailed(QStringLiteral("plasma-apply-colorscheme could not be started"));
        p->deleteLater();
        Q_EMIT changed();
    });
    p->start(u"plasma-apply-colorscheme"_s, {id});
}

// "Transparency effects": the blur effect that is in use, KWin's own or
// ReBreeze Glass (kwin/effects/rebreeze-glass, glass.sh), which blurs in its
// place. Switched off, the glass is only remembered (Paused) so that
// switching on again brings it back and not KWin's blur.
bool Desktop::blur() const
{
    const KConfigGroup plugins = readGroup(u"kwinrc"_s, u"Plugins"_s);
    return plugins.readEntry("blurEnabled", true) || plugins.readEntry("rebreezeglassEnabled", false);
}

void Desktop::setBlur(bool on)
{
    KSharedConfig::Ptr cfg = KSharedConfig::openConfig(u"kwinrc"_s, KConfig::NoGlobals);
    cfg->reparseConfiguration();
    KConfigGroup plugins = cfg->group(u"Plugins"_s);
    KConfigGroup glass = cfg->group(u"Effect-rebreezeglass"_s);
    const bool useGlass = plugins.readEntry("rebreezeglassEnabled", false) || glass.readEntry("Paused", false);
    if (useGlass) {
        plugins.writeEntry("rebreezeglassEnabled", on, KConfig::Notify);
        plugins.writeEntry("blurEnabled", false, KConfig::Notify);
        if (on) glass.deleteEntry("Paused");
        else glass.writeEntry("Paused", true);
    } else {
        plugins.writeEntry("blurEnabled", on, KConfig::Notify);
    }
    cfg->sync();
    // apply right away, like the KWin effects module does
    QDBusMessage msg = QDBusMessage::createMethodCall(u"org.kde.KWin"_s, u"/Effects"_s, u"org.kde.kwin.Effects"_s, on ? u"loadEffect"_s : u"unloadEffect"_s);
    msg << (useGlass ? u"rebreezeglass"_s : u"blur"_s);
    QDBusConnection::sessionBus().asyncCall(msg);
    Q_EMIT changed();
}

QString Desktop::iconTheme() const
{
    return readGroup(u"kdeglobals"_s, u"Icons"_s).readEntry("Theme", u"breeze"_s);
}

QString Desktop::cursorTheme() const
{
    return readGroup(u"kcminputrc"_s, u"Mouse"_s).readEntry("cursorTheme", u"breeze_cursors"_s);
}

QString Desktop::soundTheme() const
{
    return readGroup(u"kdeglobals"_s, u"Sounds"_s).readEntry("Theme", u"ocean"_s);
}

QString Desktop::userName() const
{
    const KUser user;
    const QString full = user.property(KUser::FullName).toString();
    return full.isEmpty() ? user.loginName() : full;
}

void Desktop::refresh()
{
    Q_EMIT changed();
}
