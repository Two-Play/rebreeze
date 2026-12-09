/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "config.h"

#include <KConfigGroup>
#include <QStandardPaths>
#include <QUrl>

using namespace Qt::StringLiterals;

Config::Config(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"rebreeze-mediaplayerrc"_s))
{
}

template<typename T>
T Config::read(const char *key, const T &def) const
{
    return m_config->group(u"General"_s).readEntry(key, def);
}

template<typename T>
void Config::write(const char *key, const T &value)
{
    KConfigGroup g = m_config->group(u"General"_s);
    if (g.readEntry(key, T()) == value && g.hasKey(key)) return;
    g.writeEntry(key, value);
    m_config->sync();
    Q_EMIT changed();
}

qreal Config::volume() const { return read("Volume", 0.8); }
void Config::setVolume(qreal v) { write("Volume", std::clamp(v, 0.0, 1.0)); }
bool Config::muted() const { return read("Muted", false); }
void Config::setMuted(bool on) { write("Muted", on); }
bool Config::shuffle() const { return read("Shuffle", false); }
void Config::setShuffle(bool on) { write("Shuffle", on); }
QString Config::repeat() const { return read("Repeat", u"off"_s); }
void Config::setRepeat(const QString &mode)
{
    write("Repeat", (mode == u"all" || mode == u"one") ? mode : u"off"_s);
}
int Config::seekStep() const { return read("SeekStep", 10); }
void Config::setSeekStep(int s) { write("SeekStep", std::clamp(s, 1, 120)); }
bool Config::rememberQueue() const { return read("RememberQueue", true); }
void Config::setRememberQueue(bool on)
{
    write("RememberQueue", on);
    if (!on) saveQueue({}, -1);
}
bool Config::videoFullView() const { return read("VideoFullView", true); }
void Config::setVideoFullView(bool on) { write("VideoFullView", on); }
bool Config::sidebarCollapsed() const { return read("SidebarCollapsed", false); }
void Config::setSidebarCollapsed(bool on) { write("SidebarCollapsed", on); }

QStringList Config::defaultMusicFolders() const
{
    return {QStandardPaths::writableLocation(QStandardPaths::MusicLocation)};
}
QStringList Config::defaultVideoFolders() const
{
    return {QStandardPaths::writableLocation(QStandardPaths::MoviesLocation)};
}

QStringList Config::musicFolders() const
{
    const QStringList own = m_config->group(u"Library"_s).readPathEntry("MusicFolders", QStringList());
    return own.isEmpty() ? defaultMusicFolders() : own;
}
void Config::setMusicFolders(const QStringList &folders)
{
    KConfigGroup g = m_config->group(u"Library"_s);
    if (folders.isEmpty() || folders == defaultMusicFolders()) g.deleteEntry("MusicFolders");
    else g.writePathEntry("MusicFolders", folders);
    m_config->sync();
    Q_EMIT foldersChanged();
}
QStringList Config::videoFolders() const
{
    const QStringList own = m_config->group(u"Library"_s).readPathEntry("VideoFolders", QStringList());
    return own.isEmpty() ? defaultVideoFolders() : own;
}
void Config::setVideoFolders(const QStringList &folders)
{
    KConfigGroup g = m_config->group(u"Library"_s);
    if (folders.isEmpty() || folders == defaultVideoFolders()) g.deleteEntry("VideoFolders");
    else g.writePathEntry("VideoFolders", folders);
    m_config->sync();
    Q_EMIT foldersChanged();
}

QStringList Config::savedQueue() const
{
    return m_config->group(u"Queue"_s).readEntry("Urls", QStringList());
}
int Config::savedIndex() const
{
    return m_config->group(u"Queue"_s).readEntry("Index", -1);
}
void Config::saveQueue(const QStringList &urls, int index)
{
    KConfigGroup g = m_config->group(u"Queue"_s);
    if (urls.isEmpty() || !rememberQueue()) {
        g.deleteGroup();
    } else {
        g.writeEntry("Urls", urls);
        g.writeEntry("Index", index);
    }
    m_config->sync();
}

QString Config::pathOf(const QUrl &url)
{
    return url.isLocalFile() ? url.toLocalFile() : url.toString();
}
