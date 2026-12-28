/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "installer.h"
#include "testhooks.h"

#include <KConfig>
#include <KLocalizedString>
#include <KConfigGroup>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

#include <algorithm>
#include <csignal>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
QString configHome()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
}
QString dataHome()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
}
QString cacheHome()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation);
}
// "r,g,b" as KDE colour schemes write it
QColor parseColor(const QString &value)
{
    const QStringList parts = value.split(u',');
    if (parts.size() < 3) return {};
    return QColor(parts[0].trimmed().toInt(), parts[1].trimmed().toInt(), parts[2].trimmed().toInt());
}
const QStringList accents = {u"Eisblau"_s, u"Platin"_s, u"Petrol"_s, u"Bernstein"_s};
// the sound variants and the sound theme each one installs
const QMap<QString, QString> soundThemes = {{u"glas"_s, u"ReBreeze"_s}, {u"tiefe"_s, u"ReBreezeTiefe"_s}, {u"aura"_s, u"ReBreezeAura"_s}};
// the apps and the program each one installs
const QMap<QString, QString> programs = {
    {u"settings"_s, u"rebreeze-settings"_s},       {u"files"_s, u"rebreeze-files"_s},
    {u"taskmanager"_s, u"rebreeze-taskmanager"_s}, {u"store"_s, u"rebreeze-store"_s},
    {u"terminal"_s, u"rebreeze-terminal"_s},       {u"mediaplayer"_s, u"rebreeze-mediaplayer"_s},
    {u"imageviewer"_s, u"rebreeze-imageviewer"_s}, {u"notifications"_s, u"rebreeze-notifications"_s},
    {u"polkitagent"_s, u"rebreeze-polkit-agent"_s},     {u"clock"_s, u"rebreeze-clock"_s},
    {u"calculator"_s, u"rebreeze-calculator"_s},        {u"editor"_s, u"rebreeze-editor"_s},
    {u"modelviewer"_s, u"rebreeze-modelviewer"_s},      {u"gallery"_s, u"rebreeze-gallery"_s},
    {u"calendar"_s, u"rebreeze-calendar"_s},
};
}

Installer::Installer(QObject *parent)
    : QObject(parent)
{
    m_repo = qEnvironmentVariable("REBREEZE_REPO", QStringLiteral(REBREEZE_SOURCE_DIR));
    m_repo = QDir(m_repo).canonicalPath();
    // the apps install to ~/.local (tests point it to a folder of their own)
    m_prefix = TEST_ENV("REBREEZE_PREFIX");
    if (m_prefix.isEmpty()) m_prefix = QDir::homePath() + u"/.local"_s;
    m_dryRun = !qEnvironmentVariableIsEmpty("REBREEZE_INSTALLER_DRYRUN");
}

// ---- finding out what the system has ------------------------------------------

void Installer::probe(const QString &program, const QStringList &args, std::function<void(int, const QString &)> done)
{
    if (QStandardPaths::findExecutable(program).isEmpty()) {
        done(-1, {});
        return;
    }
    ++m_pending;
    auto *p = new QProcess(this);
    p->setProcessChannelMode(QProcess::MergedChannels);
    connect(p, &QProcess::finished, this, [this, p, done](int code, QProcess::ExitStatus status) {
        done(status == QProcess::NormalExit ? code : -1, QString::fromUtf8(p->readAll()));
        p->deleteLater();
        probeDone();
    });
    connect(p, &QProcess::errorOccurred, this, [this, p, done](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        done(-1, {});
        p->deleteLater();
        probeDone();
    });
    p->start(program, args);
    p->closeWriteChannel();
}

void Installer::probeDone()
{
    if (--m_pending == 0) Q_EMIT detected();
}

void Installer::detect()
{
    if (m_pending > 0) return;
    ++m_pending; // until everything below is started
    readConfig();

    const QString toolbox = qEnvironmentVariable("TOOLBOX", u"rebreeze-dev"_s);
    m_system[u"toolboxName"_s] = toolbox;
    m_system[u"klassy"_s] = !QStandardPaths::findExecutable(u"klassy-settings"_s).isEmpty();
    m_system[u"msgfmt"_s] = !QStandardPaths::findExecutable(u"msgfmt"_s).isEmpty();
    m_system[u"installed"_s] = QDir(dataHome() + u"/rebreeze/backup"_s).exists();
    m_system[u"sddm"_s] = QDir(u"/usr/share/sddm/themes/rebreeze"_s).exists();

    QStringList installed;
    for (auto it = programs.cbegin(); it != programs.cend(); ++it) {
        if (QFileInfo(m_prefix + u"/bin/"_s + it.value()).isExecutable()) installed << it.key();
    }
    if (KConfig(u"kdeglobals"_s).group(u"KDE"_s).readEntry("widgetStyle") == u"ReBreeze"_s) installed << u"widgetstyle"_s;
    m_system[u"programs"_s] = installed;

    probe(u"plasmashell"_s, {u"--version"_s}, [this](int code, const QString &out) {
        const auto m = QRegularExpression(u"(\\d+\\.\\d+(\\.\\d+)?)"_s).match(out);
        m_system[u"plasma"_s] = code == 0 && m.hasMatch() ? m.captured(1) : QString();
    });
    m_system[u"sounds"_s] = false;
    if (!QStandardPaths::findExecutable(u"ffmpeg"_s).isEmpty()) {
        probe(u"python3"_s, {u"-c"_s, u"import numpy"_s}, [this](int code, const QString &) {
            m_system[u"sounds"_s] = code == 0;
        });
    }
    m_system[u"toolbox"_s] = false;
    // tests: no podman in the throw-away session, the answer is given
    const QString testToolbox = TEST_ENV("REBREEZE_INSTALLER_TOOLBOX");
    if (!testToolbox.isEmpty()) {
        m_system[u"toolbox"_s] = testToolbox == u"yes"_s;
    } else if (!QStandardPaths::findExecutable(u"toolbox"_s).isEmpty()) {
        probe(u"podman"_s, {u"container"_s, u"exists"_s, toolbox}, [this](int code, const QString &) {
            m_system[u"toolbox"_s] = code == 0;
        });
    }
    probeDone();
}

void Installer::readConfig()
{
    KConfig globals(u"kdeglobals"_s);
    // the colours now: a ReBreeze scheme names its accent, any other scheme
    // at least says whether it is light
    const QString schemeName = globals.group(u"General"_s).readEntry("ColorScheme");
    const auto m = QRegularExpression(u"^ReBreeze(Eisblau|Platin|Petrol|Bernstein)(Light)?$"_s).match(schemeName);
    m_system[u"scheme"_s] = schemeName;
    m_system[u"accent"_s] = m.hasMatch() ? m.captured(1) : QString();
    const QColor window = parseColor(globals.group(u"Colors:Window"_s).readEntry("BackgroundNormal"));
    m_system[u"light"_s] = m.hasMatch() ? !m.captured(2).isEmpty() : (window.isValid() && window.lightnessF() > 0.5);

    const QString soundTheme = globals.group(u"Sounds"_s).readEntry("Theme");
    m_system[u"sound"_s] = soundThemes.key(soundTheme);
    m_system[u"iconsFluent"_s] = globals.group(u"Icons"_s).readEntry("Theme") == u"ReBreezeFluent"_s;

    // the widgets in the panels: which taskbar, start menu and tray
    QStringList plugins;
    QFile applets(configHome() + u"/plasma-org.kde.plasma.desktop-appletsrc"_s);
    if (applets.open(QIODevice::ReadOnly)) {
        for (const QByteArray &line : applets.readAll().split('\n')) {
            if (line.startsWith("plugin=")) plugins << QString::fromUtf8(line.mid(7)).trimmed();
        }
    }
    auto which = [&](const QString &ours, const QStringList &kde) {
        if (plugins.contains(ours)) return u"rebreeze"_s;
        for (const QString &k : kde)
            if (plugins.contains(k)) return u"kde"_s;
        return u"none"_s;
    };
    m_system[u"taskbar"_s] = which(u"org.kde.rebreeze.tasks"_s, {u"org.kde.plasma.icontasks"_s, u"org.kde.plasma.taskmanager"_s});
    m_system[u"startMenu"_s] =
        which(u"org.kde.rebreeze.startmenu"_s, {u"org.kde.plasma.kickoff"_s, u"org.kde.plasma.kicker"_s, u"org.kde.plasma.kickerdash"_s});
    m_system[u"quickSettings"_s] = which(u"org.kde.rebreeze.quicksettings"_s, {u"org.kde.plasma.systemtray"_s});
}

QVariantMap Installer::scheme(const QString &accent, bool light) const
{
    const QString name = u"ReBreeze"_s + (accents.contains(accent) ? accent : u"Eisblau"_s) + (light ? u"Light"_s : QString());
    KConfig file(m_repo + u"/colors/"_s + name + u".colors"_s, KConfig::SimpleConfig);
    auto color = [&](const char *group, const char *key) { return parseColor(file.group(QString::fromLatin1(group)).readEntry(key)); };
    return {
        {u"name"_s, name},
        {u"window"_s, color("Colors:Window", "BackgroundNormal")},
        {u"view"_s, color("Colors:View", "BackgroundNormal")},
        {u"text"_s, color("Colors:Window", "ForegroundNormal")},
        {u"accent"_s, color("Colors:View", "DecorationFocus")},
        {u"selection"_s, color("Colors:Selection", "BackgroundNormal")},
    };
}

// ---- listening to a sound variant --------------------------------------------------

QString Installer::soundFile(const QString &variant) const
{
    const QString name = u"/stereo/message-new-instant.oga"_s;
    const QString installed = dataHome() + u"/sounds/"_s + soundThemes.value(variant) + name;
    if (QFileInfo::exists(installed)) return installed;
    return cacheHome() + u"/rebreeze/sound-preview/"_s + variant + name;
}

void Installer::playSound(const QString &variant)
{
    if (!soundThemes.contains(variant) || !m_preparingSound.isEmpty()) return;
    const QString file = soundFile(variant);
    auto play = [file] {
        if (!QProcess::startDetached(u"pw-play"_s, {file})) QProcess::startDetached(u"paplay"_s, {file});
    };
    if (QFileInfo::exists(file)) {
        play();
        return;
    }
    if (!m_system.value(u"sounds"_s).toBool()) return;
    // not installed yet: make just this one sound in the cache
    m_preparingSound = variant;
    Q_EMIT preparingSoundChanged();
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, file, play] {
        p->deleteLater();
        m_preparingSound.clear();
        Q_EMIT preparingSoundChanged();
        if (QFileInfo::exists(file)) play();
    });
    p->start(u"python3"_s, {m_repo + u"/tools/gen-sounds.py"_s, u"--variant"_s, variant, u"--only"_s, u"message-new-instant"_s, u"--out"_s,
                            QFileInfo(file).absolutePath().chopped(7)}); // without "/stereo"
}

// ---- running the steps -----------------------------------------------------------

int Installer::failedCount() const
{
    int n = 0;
    for (const QVariant &s : m_steps)
        if (s.toMap().value(u"state"_s) == u"failed"_s) ++n;
    return n;
}

void Installer::run(const QVariantList &plan)
{
    if (m_running) return;
    m_plan = plan;
    m_steps.clear();
    for (const QVariant &v : plan) {
        const QVariantMap item = v.toMap();
        m_steps << QVariantMap{{u"id"_s, item.value(u"id"_s)},
                               {u"title"_s, item.value(u"title"_s)},
                               {u"state"_s, u"waiting"_s},
                               {u"message"_s, QString()},
                               {u"progress"_s, -1.0}};
    }
    m_current = -1;
    m_cancelled = false;
    m_finished = false;
    m_running = true;
    m_log.clear();
    appendLog(u"ReBreeze Setup – %1%2\n"_s.arg(QDateTime::currentDateTime().toString(Qt::ISODate), m_dryRun ? u" (dry run)"_s : QString()));
    Q_EMIT stepsChanged();
    Q_EMIT runningChanged();
    startNext();
}

void Installer::cancel()
{
    if (!m_running) return;
    m_cancelled = true;
    for (int i = m_current + 1; i < m_steps.size(); ++i) setStep(i, u"state"_s, u"skipped"_s);
    // nothing running between two steps: done now
    if (!m_process && !m_waiting) startNext();
}

void Installer::startNextWhenShellIsUp(int tries)
{
    m_waiting = true;
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, tries](int code, QProcess::ExitStatus) {
        p->deleteLater();
        // running (or no pgrep, or waited long enough): on
        if (code == 0 || tries >= 40) {
            m_waiting = false;
            startNext();
            return;
        }
        QTimer::singleShot(500, this, [this, tries] { startNextWhenShellIsUp(tries + 1); });
    });
    connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        p->deleteLater();
        m_waiting = false;
        startNext();
    });
    p->start(u"pgrep"_s, {u"-x"_s, u"plasmashell"_s});
}

void Installer::stopStep()
{
    // the step has its own process group (see startNext): the build tools it started end with it
    if (m_process && m_process->state() == QProcess::Running) {
        appendLog(i18n("\n✗ stopped by the user\n"));
        ::kill(-pid_t(m_process->processId()), SIGTERM);
    }
}

void Installer::setStep(int index, const QString &key, const QVariant &value)
{
    if (index < 0 || index >= m_steps.size()) return;
    QVariantMap s = m_steps[index].toMap();
    if (s.value(key) == value) return;
    s[key] = value;
    m_steps[index] = s;
    Q_EMIT stepsChanged();
}

void Installer::appendLog(const QString &text)
{
    m_log += text;
    Q_EMIT logChanged();
}

void Installer::startNext()
{
    ++m_current;
    if (m_cancelled || m_current >= m_plan.size()) {
        m_current = qMin(m_current, int(m_plan.size()));
        m_running = false;
        m_finished = true;
        appendLog(u"\n%1\n"_s.arg(m_cancelled ? i18n("Cancelled.") : failedCount() > 0 ? i18n("Finished with errors.") : i18n("Finished.")));
        saveLog();
        Q_EMIT stepsChanged();
        Q_EMIT runningChanged();
        return;
    }
    const QVariantMap item = m_plan[m_current].toMap();
    const QString id = item.value(u"id"_s).toString();
    const QStringList command = item.value(u"command"_s).toStringList();
    // a step that needs another one is not tried when that one failed
    auto failed = [this](const QString &other) {
        for (const QVariant &s : std::as_const(m_steps))
            if (s.toMap().value(u"id"_s) == other && s.toMap().value(u"state"_s) == u"failed"_s) return true;
        return false;
    };
    const bool needsFiles = id == u"picker"_s && failed(u"app-files"_s);
    // the default apps need at least one of their apps
    const QStringList defaultApps{u"app-imageviewer"_s, u"app-mediaplayer"_s, u"app-files"_s, u"app-terminal"_s};
    bool anyApp = false;
    for (const QString &a : defaultApps)
        for (const QVariant &s : std::as_const(m_steps))
            if (s.toMap().value(u"id"_s) == a && s.toMap().value(u"state"_s) != u"failed"_s) anyApp = true;
    const bool needsApps = id == u"defaults"_s && !anyApp && std::any_of(defaultApps.begin(), defaultApps.end(), failed);
    if (needsFiles || needsApps) {
        appendLog(u"\n– %1: skipped, a step it needs failed\n"_s.arg(item.value(u"title"_s).toString()));
        setStep(m_current, u"message"_s, i18n("Skipped: a step it needs failed"));
        setStep(m_current, u"state"_s, u"failed"_s);
        startNext();
        return;
    }
    setStep(m_current, u"state"_s, u"running"_s);
    appendLog(u"\n▶ %1\n$ %2\n"_s.arg(item.value(u"title"_s).toString(), command.join(u' ')));

    auto *p = new QProcess(this);
    m_process = p;
    m_partial.clear();
    p->setWorkingDirectory(m_repo);
    p->setProcessChannelMode(QProcess::MergedChannels);
    QStringList args;
    if (m_dryRun) {
        // only show what would run
        const bool fail = TEST_ENV("REBREEZE_INSTALLER_FAIL") == id;
        args = {u"-c"_s,
                u"echo \"• would run: $*\"; for i in 1 2 3 4; do echo \"[$i/4] working\"; sleep 0.1; done; %1"_s.arg(
                    fail ? u"echo 'error: simulated failure' >&2; exit 1"_s : u"exit 0"_s),
                u"setup"_s};
        args << command;
    } else {
        args = command;
    }

    connect(p, &QProcess::readyRead, this, [this, p] {
        m_partial += QString::fromUtf8(p->readAll());
        int nl;
        while ((nl = m_partial.indexOf(u'\n')) >= 0) {
            const QString line = m_partial.left(nl).trimmed();
            m_partial.remove(0, nl + 1);
            m_log += line + u'\n';
            // "• what was done" lines of the scripts; "[3/40] …" while building
            static const QRegularExpression ninja(u"^\\[(\\d+)/(\\d+)\\]"_s);
            const auto m = ninja.match(line);
            if (m.hasMatch() && m.captured(2).toInt() > 0) {
                setStep(m_current, u"progress"_s, m.captured(1).toDouble() / m.captured(2).toDouble());
            } else if (line.startsWith(u"• "_s)) {
                setStep(m_current, u"message"_s, line.mid(2));
            }
        }
        Q_EMIT logChanged();
    });
    connect(p, &QProcess::finished, this, [this, p](int code, QProcess::ExitStatus status) {
        if (!m_partial.isEmpty()) appendLog(m_partial + u'\n');
        m_partial.clear();
        const bool ok = status == QProcess::NormalExit && code == 0;
        if (!ok) appendLog(i18n("✗ exit code %1\n", code));
        setStep(m_current, u"state"_s, ok ? u"done"_s : u"failed"_s);
        setStep(m_current, u"progress"_s, -1.0);
        p->deleteLater();
        m_process = nullptr;
        // these restart the Plasma shell: the next one must not meet it half way
        static const QStringList restartsShell{u"theme"_s, u"taskbar"_s, u"startmenu"_s, u"tray"_s, u"uninstall"_s};
        const QString doneId = m_plan.value(m_current).toMap().value(u"id"_s).toString();
        if (!m_dryRun && restartsShell.contains(doneId)) startNextWhenShellIsUp(0);
        else startNext();
    });
    connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        appendLog(i18n("✗ could not start bash\n"));
        setStep(m_current, u"state"_s, u"failed"_s);
        p->deleteLater();
        m_process = nullptr;
        startNext();
    });
    p->setChildProcessModifier([] { ::setsid(); });
    p->start(u"bash"_s, args);
    // the scripts never get to ask: what to do was chosen in the window
    p->closeWriteChannel();
}

QString Installer::saveLog()
{
    const QString dir = cacheHome() + u"/rebreeze"_s;
    QDir().mkpath(dir);
    const QString path = dir + u"/setup.log"_s;
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return {};
    f.write(m_log.toUtf8());
    return path;
}

void Installer::openLogFolder()
{
    const QString path = saveLog();
    if (!path.isEmpty()) QDesktopServices::openUrl(QUrl::fromLocalFile(QFileInfo(path).absolutePath()));
}

void Installer::logout()
{
    if (m_dryRun) {
        Q_EMIT loggedOut();
        return;
    }
    // Plasma's own prompt: open apps can still ask to save their work
    QDBusConnection::sessionBus().asyncCall(
        QDBusMessage::createMethodCall(u"org.kde.LogoutPrompt"_s, u"/LogoutPrompt"_s, u"org.kde.LogoutPrompt"_s, u"promptLogout"_s));
}

#ifdef REBREEZE_TEST_HOOKS
bool TestTools::grab(QWindow *window, const QString &path)
{
    auto *quick = qobject_cast<QQuickWindow *>(window);
    return quick && quick->grabWindow().save(path);
}
#endif
