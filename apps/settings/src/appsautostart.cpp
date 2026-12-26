/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "appsautostart.h"
#include "registry.h"

#include <KConfigGroup>
#include <KDesktopFile>
#include <KService>
#include <KShell>

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QSet>
#include <QStandardPaths>
#include <QTimer>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(AppsAutostart)

namespace
{
QString runCommand(const QString &program, const QStringList &args)
{
    QProcess p;
    p.start(program, args);
    if (!p.waitForFinished(5000)) {
        p.kill();
        return {};
    }
    return QString::fromUtf8(p.readAllStandardOutput());
}

// whether an entry of the system applies to a Plasma session (the same
// rules the autostart of the session follows)
bool forPlasma(const KConfigGroup &g)
{
    const QStringList only = g.readXdgListEntry("OnlyShowIn");
    const QStringList not_ = g.readXdgListEntry("NotShowIn");
    if (!only.isEmpty() && !only.contains(u"KDE"_s)) return false;
    if (not_.contains(u"KDE"_s)) return false;
    return true;
}
}

AppsAutostart::AppsAutostart(QObject *parent)
    : QObject(parent)
{
}

void AppsAutostart::bump()
{
    ++m_revision;
    Q_EMIT changed();
}

QString AppsAutostart::folder(const QString &kind) const
{
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    if (kind == u"logout") return config + u"/plasma-workspace/shutdown"_s;
    if (kind == u"prestart") return config + u"/plasma-workspace/env"_s;
    return config + u"/autostart"_s;
}

QVariantList AppsAutostart::entries() const
{
    QVariantList out;
    const QDir autostart(folder(u"app"_s));
    for (const QFileInfo &fi : autostart.entryInfoList({u"*.desktop"_s}, QDir::Files, QDir::Name)) {
        KDesktopFile file(fi.absoluteFilePath());
        const KConfigGroup g = file.desktopGroup();
        const bool script = g.readEntry("X-KDE-AutostartScript", false);
        const QString exec = g.readEntry("Exec");
        // a system entry switched off by the user (a copy only saying
        // Hidden): shown with the system's entries
        if (g.readEntry("Hidden", false) && exec.isEmpty()) continue;
        QString target;
        if (script) {
            const QStringList parts = KShell::splitArgs(exec);
            target = parts.isEmpty() ? exec : parts.first();
        }
        out << QVariantMap{{u"path"_s, fi.absoluteFilePath()},
                           {u"file"_s, fi.fileName()},
                           {u"kind"_s, script ? u"login"_s : u"app"_s},
                           {u"name"_s, file.readName().isEmpty() ? fi.completeBaseName() : file.readName()},
                           {u"icon"_s, script ? u"dialog-scripts"_s : file.readIcon()},
                           {u"comment"_s, file.readComment()},
                           {u"exec"_s, exec},
                           {u"target"_s, target},
                           {u"enabled"_s, !g.readEntry("Hidden", false)},
                           {u"executable"_s, !script || QFileInfo(target).isExecutable()}};
    }
    for (const QString kind : {u"logout"_s, u"prestart"_s}) {
        const QDir dir(folder(kind));
        for (const QFileInfo &fi : dir.entryInfoList(QDir::Files | QDir::System, QDir::Name)) {
            const QString target = fi.isSymLink() ? fi.symLinkTarget() : fi.absoluteFilePath();
            out << QVariantMap{{u"path"_s, fi.absoluteFilePath()},
                               {u"file"_s, fi.fileName()},
                               {u"kind"_s, kind},
                               {u"name"_s, fi.fileName()},
                               {u"icon"_s, u"dialog-scripts"_s},
                               {u"comment"_s, QString()},
                               {u"exec"_s, target},
                               {u"target"_s, target},
                               {u"enabled"_s, true},
                               // scripts before the start are sourced, they need not be executable
                               {u"executable"_s, kind == u"prestart" || QFileInfo(target).isExecutable()}};
        }
    }
    return out;
}

QVariantList AppsAutostart::systemEntries() const
{
    QVariantList out;
    QSet<QString> seen;
    const QString own = folder(u"app"_s);
    for (const QString &dir : QStandardPaths::locateAll(QStandardPaths::GenericConfigLocation, u"autostart"_s, QStandardPaths::LocateDirectory)) {
        if (QDir(dir).absolutePath() == QDir(own).absolutePath()) continue;
        for (const QFileInfo &fi : QDir(dir).entryInfoList({u"*.desktop"_s}, QDir::Files, QDir::Name)) {
            if (seen.contains(fi.fileName())) continue;
            seen.insert(fi.fileName());
            KDesktopFile file(fi.absoluteFilePath());
            const KConfigGroup g = file.desktopGroup();
            if (g.readEntry("Hidden", false) || !forPlasma(g)) continue;
            // a copy of the user's own decides (the user's file wins)
            bool enabled = true;
            const QString user = own + u'/' + fi.fileName();
            if (QFile::exists(user)) {
                KDesktopFile userFile(user);
                if (!userFile.desktopGroup().readEntry("Exec").isEmpty() && !userFile.desktopGroup().readEntry("Hidden", false)) continue; // listed as the user's
                enabled = !userFile.desktopGroup().readEntry("Hidden", false);
            }
            out << QVariantMap{{u"file"_s, fi.fileName()},
                               {u"path"_s, fi.absoluteFilePath()},
                               {u"name"_s, file.readName()},
                               {u"icon"_s, file.readIcon()},
                               {u"comment"_s, file.readComment()},
                               {u"enabled"_s, enabled}};
        }
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"name"_s).toString().localeAwareCompare(b.toMap().value(u"name"_s).toString()) < 0;
    });
    return out;
}

void AppsAutostart::setSystemEnabled(const QString &file, bool on)
{
    // a plain file name, never a path
    if (file.isEmpty() || file.contains(u'/') || file.startsWith(u'.')) return;
    const QString user = folder(u"app"_s) + u'/' + file;
    if (on) {
        // only the small "Hidden" copy is removed, never an own entry
        KDesktopFile userFile(user);
        if (userFile.desktopGroup().readEntry("Exec").isEmpty()) {
            QFile::remove(user);
        } else if (QFile::exists(user)) {
            // a full copy of the entry: enabled again by dropping its Hidden
            KConfigGroup g = userFile.desktopGroup();
            g.deleteEntry("Hidden");
            userFile.sync();
        }
    } else {
        QDir().mkpath(folder(u"app"_s));
        KDesktopFile userFile(user);
        KConfigGroup g = userFile.desktopGroup();
        g.writeEntry("Hidden", true);
        userFile.sync();
    }
    bump();
}

QString AppsAutostart::addApp(const QString &desktopId)
{
    const KService::Ptr s = KService::serviceByDesktopName(desktopId);
    if (!s) return {};
    QDir().mkpath(folder(u"app"_s));
    const QString target = folder(u"app"_s) + u'/' + QFileInfo(s->entryPath()).fileName();
    if (QFile::exists(target)) {
        KDesktopFile existing(target);
        if (!existing.desktopGroup().readEntry("Exec").isEmpty()) {
            // an entry the user already has (maybe changed): kept, only switched on
            existing.desktopGroup().deleteEntry("Hidden");
            existing.sync();
            bump();
            return target;
        }
        QFile::remove(target);   // only the small "Hidden" copy of a system entry
    }
    if (!QFile::copy(s->entryPath(), target)) return {};
    QFile(target).setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ReadGroup | QFile::ReadOther);
    // a copied entry may carry Hidden or NoDisplay meant for menus
    KDesktopFile file(target);
    KConfigGroup g = file.desktopGroup();
    g.deleteEntry("Hidden");
    file.sync();
    bump();
    return target;
}

QString AppsAutostart::addScript(const QString &script, const QString &kind)
{
    const QFileInfo fi(script);
    if (!fi.exists()) return {};
    QDir().mkpath(folder(kind));
    QString target;
    if (kind == u"login") {
        // a desktop entry that runs the script, as the KDE module writes it
        target = folder(kind) + u'/' + fi.fileName() + u".desktop"_s;
        KDesktopFile file(target);
        KConfigGroup g = file.desktopGroup();
        g.writeEntry("Type", u"Application"_s);
        g.writeEntry("Name", fi.fileName());
        g.writeEntry("Icon", u"dialog-scripts"_s);
        g.writeEntry("Exec", KShell::quoteArg(fi.absoluteFilePath()));
        g.writeEntry("X-KDE-AutostartScript", true);
        g.writeEntry("Hidden", false);   // an old, switched-off entry of the same script
        file.sync();
    } else {
        // logout and pre-start scripts: a link to the script (scripts run
        // before the start must end in .sh to be sourced)
        QString name = fi.fileName();
        if (kind == u"prestart" && !name.endsWith(u".sh"_s)) name += u".sh"_s;
        target = folder(kind) + u'/' + name;
        const QFileInfo existing(target);
        // never delete the script itself (it may already live in this folder)
        if (existing.exists() && existing.canonicalFilePath() == fi.canonicalFilePath()) return target;
        // only an old link is replaced; a real file of the user stays
        if (existing.isSymLink()) QFile::remove(target);
        else if (existing.exists()) return {};
        if (!QFile::link(fi.absoluteFilePath(), target)) return {};
    }
    bump();
    return target;
}

void AppsAutostart::remove(const QString &path)
{
    // only entries in the user's own folders
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    // canonical folder, so "../" cannot leave it; the file itself may be a link (not followed)
    const QFileInfo fi(path);
    const QString dir = QFileInfo(fi.absolutePath()).canonicalFilePath();
    if (dir.isEmpty() || fi.fileName().isEmpty() || !dir.startsWith(QFileInfo(config).canonicalFilePath() + u'/')) return;
    QFile::remove(dir + u'/' + fi.fileName());
    bump();
}

void AppsAutostart::setEnabled(const QString &path, bool on)
{
    KDesktopFile file(path);
    KConfigGroup g = file.desktopGroup();
    if (on) g.deleteEntry("Hidden");
    else g.writeEntry("Hidden", true);
    file.sync();
    bump();
}

bool AppsAutostart::makeExecutable(const QString &path)
{
    QFile f(path);
    const bool ok = f.setPermissions(f.permissions() | QFile::ExeOwner | QFile::ExeUser);
    bump();
    return ok;
}

QVariantMap AppsAutostart::properties(const QString &path) const
{
    KDesktopFile file(path);
    const KConfigGroup g = file.desktopGroup();
    return {{u"name"_s, file.readName()},
            {u"comment"_s, file.readComment()},
            {u"exec"_s, g.readEntry("Exec")},
            {u"path"_s, g.readEntry("Path")},
            {u"icon"_s, file.readIcon()},
            {u"terminal"_s, g.readEntry("Terminal", false)},
            {u"onlyPlasma"_s, g.readXdgListEntry("OnlyShowIn") == QStringList{u"KDE"_s}}};
}

void AppsAutostart::setProperties(const QString &path, const QVariantMap &values)
{
    KDesktopFile file(path);
    KConfigGroup g = file.desktopGroup();
    // the plain keys win over translated ones, like a properties dialog
    // writes them
    auto put = [&](const char *key, const QString &v) {
        if (v.isEmpty()) g.deleteEntry(key);
        else g.writeEntry(key, v);
    };
    if (values.contains(u"name"_s)) {
        g.writeEntry("Name", values.value(u"name"_s).toString());
        for (const QString &k : g.keyList()) {
            if (k.startsWith(u"Name["_s)) g.deleteEntry(k);
        }
    }
    if (values.contains(u"comment"_s)) {
        put("Comment", values.value(u"comment"_s).toString());
        for (const QString &k : g.keyList()) {
            if (k.startsWith(u"Comment["_s)) g.deleteEntry(k);
        }
    }
    if (values.contains(u"exec"_s)) {
        g.writeEntry("Exec", values.value(u"exec"_s).toString());
        // the command was chosen by hand: an old D-Bus or Flatpak hint
        // could start something else
        g.deleteEntry("TryExec");
    }
    if (values.contains(u"path"_s)) put("Path", values.value(u"path"_s).toString());
    if (values.contains(u"icon"_s)) put("Icon", values.value(u"icon"_s).toString());
    if (values.contains(u"terminal"_s)) {
        if (values.value(u"terminal"_s).toBool()) g.writeEntry("Terminal", true);
        else g.deleteEntry("Terminal");
    }
    if (values.contains(u"onlyPlasma"_s)) {
        if (values.value(u"onlyPlasma"_s).toBool()) g.writeXdgListEntry("OnlyShowIn", {u"KDE"_s});
        else g.deleteEntry("OnlyShowIn");
    }
    file.sync();
    bump();
}

QString AppsAutostart::unitName(const QString &file) const
{
    QString base = file;
    if (base.endsWith(u".desktop"_s)) base.chop(8);
    // systemd-xdg-autostart-generator names the unit after the file
    const QString escaped = runCommand(u"systemd-escape"_s, {base}).trimmed();
    return u"app-"_s + (escaped.isEmpty() ? base : escaped) + u"@autostart.service"_s;
}

QVariantMap AppsAutostart::unit(const QString &unit) const
{
    const QString out = runCommand(u"systemctl"_s, {u"--user"_s, u"show"_s, u"--no-pager"_s,
                                                    u"-p"_s, u"LoadState,ActiveState,SubState,Description,ActiveEnterTimestamp,ExecMainPID,Result"_s, unit});
    QVariantMap m;
    for (const QString &line : out.split(u'\n', Qt::SkipEmptyParts)) {
        const int i = line.indexOf(u'=');
        if (i > 0) m.insert(line.left(i), line.mid(i + 1));
    }
    return {{u"exists"_s, m.value(u"LoadState"_s).toString() == u"loaded"},
            {u"activeState"_s, m.value(u"ActiveState"_s)},
            {u"subState"_s, m.value(u"SubState"_s)},
            {u"result"_s, m.value(u"Result"_s)},
            {u"description"_s, m.value(u"Description"_s)},
            {u"since"_s, m.value(u"ActiveEnterTimestamp"_s)},
            {u"pid"_s, m.value(u"ExecMainPID"_s).toInt()}};
}

QString AppsAutostart::logs(const QString &unit, int lines) const
{
    return runCommand(u"journalctl"_s, {u"--user"_s, u"-u"_s, unit, u"-n"_s, QString::number(lines), u"--no-pager"_s, u"-o"_s, u"short"_s, u"-b"_s});
}

void AppsAutostart::startUnit(const QString &unit, bool start)
{
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p]() {
        p->deleteLater();
        bump();
    });
    p->start(u"systemctl"_s, {u"--user"_s, start ? u"start"_s : u"stop"_s, unit});
}
