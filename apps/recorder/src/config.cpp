/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "config.h"

#include <KConfigGroup>

#include <QCoreApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QGuiApplication>
#include <QKeyEvent>
#include <QProcess>
#include <QQuickWindow>
#include <QStandardPaths>

#include <algorithm>

using namespace Qt::StringLiterals;

Config *Config::s_instance = nullptr;

Config::Config(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"rebreeze-recorderrc"_s))
{
    s_instance = this;
}

Config *Config::instance()
{
    if (!s_instance) new Config;
    return s_instance;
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
    if (g.hasKey(key) && g.readEntry(key, T()) == value) return;
    g.writeEntry(key, value);
    m_config->sync();
    Q_EMIT changed();
}

void Config::reload()
{
    m_config->reparseConfiguration();
    Q_EMIT changed();
}

QString Config::device() const
{
    return read("Device", QString());
}

void Config::setDevice(const QString &v)
{
    write("Device", v);
}

QString Config::format() const
{
    const QString v = read("Format", u"opus"_s);
    return v == u"flac" || v == u"wav" || v == u"mp3" ? v : u"opus"_s;
}

void Config::setFormat(const QString &v)
{
    write("Format", v == u"flac" || v == u"wav" || v == u"mp3" ? v : u"opus"_s);
}

int Config::quality() const
{
    return std::clamp(read("Quality", 1), 0, 3);
}

void Config::setQuality(int v)
{
    write("Quality", std::clamp(v, 0, 3));
}

QString Config::defaultFolder() const
{
    const QString home = QDir::homePath();
    if (QFileInfo(home + u"/Recordings"_s).isDir()) return home + u"/Recordings"_s;
    // the music folder (XDG), if the user has one apart from the home folder
    const QString music = QStandardPaths::writableLocation(QStandardPaths::MusicLocation);
    if (!music.isEmpty() && music != home && QFileInfo(music).isDir()) return music + u"/Recordings"_s;
    return home + u"/Recordings"_s;
}

QString Config::folder() const
{
    const QString v = read("Folder", QString());
    return v.isEmpty() ? defaultFolder() : v;
}

void Config::setFolder(const QString &v)
{
    write("Folder", v == defaultFolder() ? QString() : v);
}

bool Config::skipSilence() const
{
    return read("SkipSilence", false);
}

void Config::setSkipSilence(bool v)
{
    write("SkipSilence", v);
}

bool Config::autoGain() const
{
    return read("AutoGain", false);
}

void Config::setAutoGain(bool v)
{
    write("AutoGain", v);
}

qreal Config::playbackRate() const
{
    return std::clamp(read("PlaybackRate", 1.0), 0.5, 2.0);
}

void Config::setPlaybackRate(qreal v)
{
    write("PlaybackRate", std::clamp(v, 0.5, 2.0));
}

bool Config::ownTitleBar() const
{
    return read("OwnTitleBar", false);
}

void Config::setOwnTitleBar(bool v)
{
    write("OwnTitleBar", v);
}

int Config::bitRate(const QString &format, int quality) const
{
    quality = std::clamp(quality, 0, 3);
    if (format == u"mp3") return QList<int>{64000, 128000, 192000, 256000}.at(quality);
    if (format == u"opus") return QList<int>{24000, 48000, 96000, 160000}.at(quality);
    return 0;
}

QString Config::extension(const QString &format)
{
    if (format == u"flac") return u"flac"_s;
    if (format == u"wav") return u"wav"_s;
    if (format == u"mp3") return u"mp3"_s;
    return u"ogg"_s;
}

void Config::releaseWindow(QWindow *window)
{
    if (window) window->destroy();
}

// ---- tests -------------------------------------------------------------------

#ifdef REBREEZE_TEST_HOOKS

bool TestTools::grab(QWindow *window, const QString &path)
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    if (!quick) return false;
    // a window that was just made anew may not be exposed yet
    QElapsedTimer waited;
    waited.start();
    while (!quick->isExposed() && waited.elapsed() < 3000)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
    if (!quick->isExposed()) return false;
    return quick->grabWindow().save(path);
}

void TestTools::press(QWindow *window, int key, int modifiers, const QString &text)
{
    if (!window) return;
    QKeyEvent press(QEvent::KeyPress, key, Qt::KeyboardModifiers(modifiers), text);
    QGuiApplication::sendEvent(window, &press);
    QKeyEvent release(QEvent::KeyRelease, key, Qt::KeyboardModifiers(modifiers), text);
    QGuiApplication::sendEvent(window, &release);
}

QString TestTools::readConfig(const QString &group, const QString &key) const
{
    KConfig file(u"rebreeze-recorderrc"_s, KConfig::SimpleConfig);
    return file.group(group).readEntry(key, QString());
}

bool TestTools::exists(const QString &path) const
{
    return QFile::exists(path);
}

QStringList TestTools::list(const QString &folder) const
{
    return QDir(folder).entryList(QDir::Files | QDir::Hidden, QDir::Name);
}

qint64 TestTools::probe(const QString &path) const
{
    const QString out = run(u"ffprobe"_s, {u"-v"_s, u"error"_s, u"-show_entries"_s, u"format=duration"_s, u"-of"_s, u"csv=p=0"_s, path});
    bool ok = false;
    const double s = out.trimmed().toDouble(&ok);
    return ok ? qint64(s * 1000.0 + 0.5) : -1;
}

QString TestTools::codec(const QString &path) const
{
    return run(u"ffprobe"_s, {u"-v"_s, u"error"_s, u"-select_streams"_s, u"a:0"_s, u"-show_entries"_s, u"stream=codec_name"_s, u"-of"_s,
                               u"csv=p=0"_s, path})
        .trimmed();
}

QString TestTools::run(const QString &program, const QStringList &args) const
{
    QProcess p;
    p.start(program, args);
    if (!p.waitForFinished(30000)) return {};
    return QString::fromUtf8(p.readAllStandardOutput());
}

bool TestTools::writeFile(const QString &path, const QString &text) const
{
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return false;
    return f.write(text.toUtf8()) >= 0;
}

qreal TestTools::maxVolume(const QString &path) const
{
    QProcess p;
    p.start(u"ffmpeg"_s, {u"-nostdin"_s, u"-i"_s, path, u"-af"_s, u"volumedetect"_s, u"-f"_s, u"null"_s, u"-"_s});
    if (!p.waitForFinished(30000)) return -91;
    const QString err = QString::fromUtf8(p.readAllStandardError());
    const int at = err.indexOf(u"max_volume:"_s);
    if (at < 0) return -91;
    bool ok = false;
    const qreal v = err.mid(at + 11).section(u' ', 1, 1).toDouble(&ok);
    return ok ? v : -91;
}
#endif
