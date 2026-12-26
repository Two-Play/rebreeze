/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "recorder.h"
#include "config.h"
#include "editor.h"
#include "library.h"
#include "meter.h"
#include "testhooks.h"

#include <KLocalizedString>
#include <KStatusNotifierItem>
#include <KWindowSystem>

#include <QAction>
#include <QClipboard>
#include <QGuiApplication>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QMenu>
#include <QTimer>
#include <QWindow>

using namespace Qt::StringLiterals;

Recorder::Recorder(Config *config, Meter *meter, Library *library, Editor *editor, QObject *parent)
    : QObject(parent)
    , m_config(config)
    , m_meter(meter)
    , m_library(library)
    , m_editor(editor)
{
    connect(m_meter, &Meter::silentChanged, this, &Recorder::silenceChanged);
    // turning skip silence off resumes a recording paused by it
    connect(m_config, &Config::changed, this, [this] {
        if (!m_config->skipSilence() && m_quietPause && m_state == u"paused") {
            m_quietPause = false;
            Q_EMIT resumeRequested();
        }
    });
}

Recorder::~Recorder()
{
    delete m_tray;
}

void Recorder::setState(const QString &s)
{
    if (s == m_state) return;
    m_state = s;
    updateTray();
    Q_EMIT stateChanged();
}

void Recorder::setElapsed(qint64 v)
{
    if (v == m_elapsed) return;
    const bool newSecond = v / 1000 != m_elapsed / 1000;
    m_elapsed = v;
    Q_EMIT elapsedChanged();
    if (newSecond) updateTray();
}

void Recorder::setHidden(bool v)
{
    if (v == m_hidden) return;
    m_hidden = v;
    Q_EMIT hiddenChanged();
}

QVariantList Recorder::markers() const
{
    QVariantList out;
    for (qint64 m : m_markers) out << m;
    return out;
}

QString Recorder::newPath()
{
    const QString folder = m_config->folder();
    if (!QDir().mkpath(folder)) return {};
    const QString ext = Config::extension(m_config->format());
    const QString stamp = QDateTime::currentDateTime().toString(u"yyyy-MM-dd HH-mm-ss"_s);
    const QString base = i18nc("file name of a new recording; %1 the date and time", "Recording %1", stamp);
    QString path = folder + u'/' + base + u'.' + ext;
    for (int n = 2; QFileInfo::exists(path); ++n) path = folder + u'/' + base + u" (%1)."_s.arg(n) + ext;
    return path;
}

// ---- what is asked ------------------------------------------------------------------

void Recorder::start()
{
    if (m_state != u"idle") return;
    const QString path = newPath();
    if (path.isEmpty()) {
        recordingFailed(i18n("The folder “%1” cannot be made.", m_config->folder()));
        return;
    }
    m_path = path;
    m_markers.clear();
    m_elapsed = 0;
    m_quietPause = false;
    m_userPaused = false;
    clearError();
    Q_EMIT markersChanged();
    Q_EMIT elapsedChanged();
    setState(u"starting"_s);
    Q_EMIT startRequested(path);
}

void Recorder::stop()
{
    if (m_state != u"recording" && m_state != u"paused") return;
    setState(u"saving"_s);
    m_meter->setCapturing(false);
    Q_EMIT stopRequested();
}

void Recorder::togglePause()
{
    if (m_state == u"recording") {
        m_userPaused = true;
        Q_EMIT pauseRequested();
    } else if (m_state == u"paused") {
        m_userPaused = false;
        m_quietPause = false;
        Q_EMIT resumeRequested();
    }
}

void Recorder::toggle()
{
    if (m_state == u"idle") start();
    else stop();
}

void Recorder::mark()
{
    if (m_state != u"recording" && m_state != u"paused") return;
    if (!m_markers.isEmpty() && m_markers.last() == m_elapsed) return;
    m_markers << m_elapsed;
    Q_EMIT markersChanged();
}

void Recorder::silenceChanged()
{
    if (!m_config->skipSilence() || m_userPaused) return;
    if (m_meter->silent() && m_state == u"recording") {
        m_quietPause = true;
        Q_EMIT stateChanged();
        Q_EMIT pauseRequested();
    } else if (!m_meter->silent() && m_quietPause && m_state == u"paused") {
        m_quietPause = false;
        Q_EMIT stateChanged();
        Q_EMIT resumeRequested();
    }
}

// ---- QtMultimedia's answers ----------------------------------------------------------

void Recorder::recordingStarted(const QString &path)
{
    if (!path.isEmpty()) m_path = path;
    // the meter listens to the same microphone
    m_meter->start(m_config->device());
    m_meter->setCapturing(true);
    setState(u"recording"_s);
}

void Recorder::recordingPaused(bool paused)
{
    if (m_state != u"recording" && m_state != u"paused") return;
    m_meter->setCapturing(!paused);
    setState(paused ? u"paused"_s : u"recording"_s);
}

void Recorder::recordingFinished(const QString &path, qint64 duration)
{
    const QString file = path.isEmpty() ? m_path : path;
    m_meter->setCapturing(false);
    const QByteArray peaks = m_meter->takePeaks();
    m_meter->stop();
    if (!QFileInfo::exists(file)) {
        recordingFailed(i18n("The recording was not saved."));
        return;
    }
    if (duration > 0) m_elapsed = duration;
    // markers past the end (marked while it stopped) land on the end
    for (qint64 &m : m_markers) m = std::min(m, m_elapsed);
    m_library->adopt(file, duration > 0 ? duration : -1, m_markers, peaks);
    if (m_config->autoGain() && m_editor->evenOut(file, [this, file](bool) { done(file); })) return;
    done(file);
}

void Recorder::done(const QString &path)
{
    // the file changed size when it was evened out
    m_library->adopt(path, m_elapsed > 0 ? m_elapsed : -1, m_markers, m_library->storedPeaks(path));
    m_lastSaved = path;
    m_path.clear();
    m_quietPause = false;
    setState(u"idle"_s);
    Q_EMIT saved(path);
    if (m_hidden) {
        // closed while recording: say where it went, then end
        notify(i18n("Recording saved"), QFileInfo(path).completeBaseName());
        if (TEST_ENV("REBREEZE_RECORDER_TEST").isEmpty()) QTimer::singleShot(500, qApp, &QCoreApplication::quit);
    }
}

void Recorder::recordingFailed(const QString &error)
{
    m_meter->setCapturing(false);
    m_meter->takePeaks();
    m_meter->stop();
    m_error = error;
    m_quietPause = false;
    setState(u"idle"_s);
    Q_EMIT errorChanged();
    if (m_hidden) notify(i18n("Recording failed"), error);
}

void Recorder::clearError()
{
    if (m_error.isEmpty()) return;
    m_error.clear();
    Q_EMIT errorChanged();
}

// ---- tray -----------------------------------------------------------------------------

void Recorder::updateTray()
{
    const bool want = m_state == u"recording" || m_state == u"paused" || m_state == u"saving";
    if (!want) {
        delete m_tray;
        m_tray = nullptr;
        m_pauseAction = nullptr;
        return;
    }
    if (!m_tray) {
        m_tray = new KStatusNotifierItem(u"rebreeze-recorder"_s);
        m_tray->setCategory(KStatusNotifierItem::ApplicationStatus);
        m_tray->setTitle(i18n("Voice Recorder"));
        // no Quit: it would lose the recording
        m_tray->setStandardActionsEnabled(false);
        auto *menu = new QMenu;
        m_pauseAction = menu->addAction(QIcon::fromTheme(u"media-playback-pause"_s), i18n("Pause"));
        connect(m_pauseAction, &QAction::triggered, this, &Recorder::togglePause);
        QAction *markAction = menu->addAction(QIcon::fromTheme(u"bookmark-new"_s), i18n("Add marker"));
        connect(markAction, &QAction::triggered, this, &Recorder::mark);
        QAction *stopAction = menu->addAction(QIcon::fromTheme(u"media-playback-stop"_s), i18n("Stop and save"));
        connect(stopAction, &QAction::triggered, this, &Recorder::stop);
        menu->addSeparator();
        QAction *show = menu->addAction(QIcon::fromTheme(u"window"_s), i18n("Show window"));
        connect(show, &QAction::triggered, this, &Recorder::showRequested);
        m_tray->setContextMenu(menu);
        connect(m_tray, &KStatusNotifierItem::activateRequested, this, &Recorder::showRequested);
    }
    const bool paused = m_state == u"paused";
    const QString icon = paused ? u"media-playback-pause"_s : u"media-record"_s;
    m_tray->setIconByName(icon);
    // recording asks for attention: the tray shows it even when it hides others
    m_tray->setStatus(paused ? KStatusNotifierItem::Active : KStatusNotifierItem::NeedsAttention);
    m_tray->setAttentionIconByName(icon);
    const QString time = m_library->durationText(m_elapsed);
    m_tray->setToolTip(icon, paused ? i18n("Recording paused") : i18n("Recording"), time);
    if (m_pauseAction) {
        m_pauseAction->setText(paused ? i18n("Resume") : i18n("Pause"));
        m_pauseAction->setIcon(QIcon::fromTheme(paused ? u"media-record"_s : u"media-playback-pause"_s));
        m_pauseAction->setEnabled(m_state != u"saving");
    }
}

void Recorder::notify(const QString &summary, const QString &body)
{
    QDBusMessage msg = QDBusMessage::createMethodCall(u"org.freedesktop.Notifications"_s, u"/org/freedesktop/Notifications"_s,
                                                      u"org.freedesktop.Notifications"_s, u"Notify"_s);
    const QVariantMap hints{{u"desktop-entry"_s, u"org.kde.rebreeze.recorder"_s}};
    msg << i18n("Voice Recorder") << uint(0) << u"audio-input-microphone"_s << summary << body << QStringList() << hints << -1;
    // never start a notification server (a private test bus has none)
    msg.setAutoStartService(false);
    QDBusConnection::sessionBus().asyncCall(msg);
}

// ---- one instance -----------------------------------------------------------------------

void Instance::activate(const QString &token)
{
    if (!token.isEmpty()) qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8());
    Q_EMIT activateRequested();
}

void Instance::toggle()
{
    m_recorder->toggle();
}

void System::activate(QWindow *window)
{
    if (!window) return;
    window->show();
    window->raise();
    const QString token = qEnvironmentVariable("XDG_ACTIVATION_TOKEN");
    if (!token.isEmpty() && KWindowSystem::isPlatformWayland()) {
        KWindowSystem::setCurrentXdgActivationToken(token);
        qunsetenv("XDG_ACTIVATION_TOKEN");
    }
    KWindowSystem::activateWindow(window);
    window->requestActivate();
}

QUrl System::fileUrl(const QString &path) const
{
    return QUrl::fromLocalFile(path);
}

void System::copyText(const QString &text)
{
    QGuiApplication::clipboard()->setText(text);
}
