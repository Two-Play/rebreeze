/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "devicessoundthemes.h"
#include "registry.h"

#include <KConfig>
#include <KConfigGroup>
#include <KLocalizedString>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>
#include <QTemporaryDir>

using namespace Qt::StringLiterals;

REBREEZE_SINGLETON(DevicesSoundThemes)

namespace
{
QString userSounds()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/sounds"_s;
}
}

DevicesSoundThemes::DevicesSoundThemes(QObject *parent)
    : QObject(parent)
{
}

QString DevicesSoundThemes::themeDir(const QString &id) const
{
    if (id.isEmpty() || id.contains(u'/')) return {};
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"sounds"_s, QStandardPaths::LocateDirectory)) {
        if (QFile::exists(base + u'/' + id + u"/index.theme"_s)) return base + u'/' + id;
    }
    return {};
}

QVariantList DevicesSoundThemes::themes() const
{
    QVariantList out;
    QSet<QString> seen;
    const QString user = userSounds();
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"sounds"_s, QStandardPaths::LocateDirectory)) {
        for (const QFileInfo &fi : QDir(base).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
            const QString index = fi.absoluteFilePath() + u"/index.theme"_s;
            if (seen.contains(fi.fileName()) || !QFile::exists(index)) continue;
            const KConfig config(index, KConfig::SimpleConfig);
            const KConfigGroup g = config.group(u"Sound Theme"_s);
            // hidden themes (freedesktop is the fallback, not a choice)
            if (g.readEntry("Hidden", false)) continue;
            seen.insert(fi.fileName());
            QStringList inherits = g.readEntry("Inherits", QStringList());
            inherits.removeAll(u"freedesktop"_s);
            out << QVariantMap{{u"id"_s, fi.fileName()},
                               {u"name"_s, g.readEntry("Name", fi.fileName())},
                               {u"comment"_s, g.readEntry("Comment", QString())},
                               {u"inherits"_s, inherits},
                               {u"example"_s, g.readEntry("Example", QString())},
                               {u"removable"_s, QFileInfo(base).canonicalFilePath() == QFileInfo(user).canonicalFilePath()}};
        }
    }
    return out;
}

QString DevicesSoundThemes::soundFile(const QString &theme, const QStringList &names) const
{
    // breadth first through the theme and what it inherits, then freedesktop
    QStringList queue{theme};
    QSet<QString> done;
    while (!queue.isEmpty()) {
        const QString id = queue.takeFirst();
        if (done.contains(id)) continue;
        done.insert(id);
        const QString dir = themeDir(id);
        if (dir.isEmpty()) continue;
        const KConfig config(dir + u"/index.theme"_s, KConfig::SimpleConfig);
        const KConfigGroup g = config.group(u"Sound Theme"_s);
        QStringList subdirs = g.readEntry("Directories", QStringList());
        if (subdirs.isEmpty()) subdirs << u"stereo"_s;
        for (const QString &name : names) {
            for (const QString &sub : std::as_const(subdirs)) {
                for (const QString &ext : {u".oga"_s, u".ogg"_s, u".wav"_s}) {
                    const QString f = dir + u'/' + sub + u'/' + name + ext;
                    if (QFile::exists(f)) return f;
                }
            }
        }
        queue << g.readEntry("Inherits", QStringList());
        if (queue.isEmpty() && !done.contains(u"freedesktop"_s)) queue << u"freedesktop"_s;
    }
    return {};
}

void DevicesSoundThemes::play(const QString &file)
{
    stop();
    if (file.isEmpty()) return;
    m_player = new QProcess(this);
    QProcess *p = m_player;
    connect(p, &QProcess::finished, this, [this, p] {
        p->deleteLater();
        if (m_player == p) {
            m_player = nullptr;
            m_playing.clear();
            Q_EMIT playingChanged();
        }
    });
    // pw-play on PipeWire, paplay otherwise; the event role keeps it in
    // the notification sounds' volume
    const bool pw = !QStandardPaths::findExecutable(u"pw-play"_s).isEmpty();
    if (pw) p->start(u"pw-play"_s, {u"--media-role=Notification"_s, file});
    else p->start(u"paplay"_s, {u"--property=media.role=event"_s, file});
    m_playing = file;
    Q_EMIT playingChanged();
}

void DevicesSoundThemes::stop()
{
    if (!m_player) return;
    QProcess *p = m_player;
    m_player = nullptr;
    p->disconnect(this);
    p->kill();
    p->waitForFinished(500);
    p->deleteLater();
    m_playing.clear();
    Q_EMIT playingChanged();
}

QStringList DevicesSoundThemes::install(const QString &path)
{
    m_error.clear();
    QStringList installed;
    QTemporaryDir tmp;
    QString root = path;
    if (!QFileInfo(path).isDir()) {
        if (!tmp.isValid()) { m_error = i18n("No room for unpacking the file."); return {}; }
        QProcess p;
        const bool zip = path.endsWith(u".zip"_s, Qt::CaseInsensitive);
        if (zip) p.start(u"unzip"_s, {u"-q"_s, path, u"-d"_s, tmp.path()});
        else p.start(u"tar"_s, {u"-xf"_s, path, u"-C"_s, tmp.path()});
        if (!p.waitForFinished(60000) || p.exitCode() != 0) {
            m_error = i18n("The file could not be unpacked.");
            return {};
        }
        root = tmp.path();
    }
    // every folder with an index.theme that describes a sound theme
    QDirIterator it(root, {u"index.theme"_s}, QDir::Files, QDirIterator::Subdirectories);
    const QString target = userSounds();
    QDir().mkpath(target);
    while (it.hasNext()) {
        const QFileInfo index(it.next());
        const KConfig config(index.absoluteFilePath(), KConfig::SimpleConfig);
        if (!config.hasGroup(u"Sound Theme"_s)) continue;
        // a flat archive has the theme at its top: named after the archive, not the temporary folder
        const bool flat = index.absolutePath() == QDir(root).absolutePath();
        const QString id = flat ? QFileInfo(path).completeBaseName().remove(QRegularExpression(u"\\.tar$"_s)) : index.dir().dirName();
        if (id.isEmpty() || id.startsWith(u'.') || id.contains(u'/')) continue;
        const QString dest = target + u'/' + id;
        // copied next to the old theme first: a failed copy keeps what is there
        const QString fresh = dest + u".new"_s;
        QDir(fresh).removeRecursively();
        QProcess cp;
        cp.start(u"cp"_s, {u"-r"_s, u"--"_s, index.absolutePath(), fresh});
        if (!(cp.waitForFinished(60000) && cp.exitStatus() == QProcess::NormalExit && cp.exitCode() == 0)) {
            QDir(fresh).removeRecursively();
            continue;
        }
        if (QFileInfo::exists(dest)) QDir(dest).removeRecursively();
        if (QDir().rename(fresh, dest)) installed << id;
        else QDir(fresh).removeRecursively();
    }
    if (installed.isEmpty() && m_error.isEmpty()) m_error = i18n("The file contains no sound theme.");
    if (!installed.isEmpty()) {
        ++m_revision;
        Q_EMIT changed();
    }
    return installed;
}

bool DevicesSoundThemes::remove(const QString &id)
{
    if (id.isEmpty() || id.contains(u'/') || id.startsWith(u'.')) return false;
    QDir dir(userSounds() + u'/' + id);
    if (!dir.exists(u"index.theme"_s)) return false;
    const bool ok = dir.removeRecursively();
    ++m_revision;
    Q_EMIT changed();
    return ok;
}
