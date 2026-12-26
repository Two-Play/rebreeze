/*
    The engine of the setup assistant: finds out what the system has
    (Klassy, the sound tools, the toolbox for the apps, an earlier
    installation, the current colours and panel widgets), reads the colours
    of the ReBreeze schemes for the previews and runs the chosen steps –
    the scripts of the repository, one after the other – with their output.

    REBREEZE_REPO=<folder> is the repository whose scripts run (setup.sh
    sets it), REBREEZE_INSTALLER_DRYRUN=1 only shows the commands
    (./setup.sh --dry-run, the tests). Test build only (testhooks.h):
    REBREEZE_INSTALLER_FAIL=<step id> lets that step fail,
    REBREEZE_INSTALLER_TOOLBOX=yes|no answers whether there is a toolbox
    and REBREEZE_PREFIX=<folder> is where installed apps are looked for.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <functional>
#include <QPointer>
#include <QProcess>
#include <QVariant>

class QWindow;

class Installer : public QObject
{
    Q_OBJECT
    // the ReBreeze folder with install.sh and the other scripts
    Q_PROPERTY(bool dryRun READ dryRun CONSTANT)
    // still looking at the system
    Q_PROPERTY(bool detecting READ detecting NOTIFY detected)
    // what was found: plasma, klassy, sounds, msgfmt, toolbox, toolboxName,
    // installed, accent, light, sound, iconsFluent, taskbar, startMenu,
    // quickSettings ("kde", "rebreeze" or "none"), programs (installed ids)
    Q_PROPERTY(QVariantMap system READ system NOTIFY detected)

    // ---- running the steps ----
    // [{id, title, state: waiting|running|done|failed|skipped, message}]
    Q_PROPERTY(QVariantList steps READ steps NOTIFY stepsChanged)
    Q_PROPERTY(int current READ current NOTIFY stepsChanged)
    Q_PROPERTY(bool running READ running NOTIFY runningChanged)
    Q_PROPERTY(bool finished READ finished NOTIFY runningChanged)
    Q_PROPERTY(int failedCount READ failedCount NOTIFY stepsChanged)
    Q_PROPERTY(QString log READ log NOTIFY logChanged)
    // the sound variant being made for listening, or ""
    Q_PROPERTY(QString preparingSound READ preparingSound NOTIFY preparingSoundChanged)

public:
    explicit Installer(QObject *parent = nullptr);

    QString repo() const { return m_repo; }
    bool dryRun() const { return m_dryRun; }
    bool detecting() const { return m_pending > 0; }
    QVariantMap system() const { return m_system; }
    QVariantList steps() const { return m_steps; }
    int current() const { return m_current; }
    bool running() const { return m_running; }
    bool finished() const { return m_finished; }
    int failedCount() const;
    QString log() const { return m_log; }
    QString preparingSound() const { return m_preparingSound; }

    Q_INVOKABLE void detect();
    // window, view, text, accent and selection colour of a ReBreeze scheme
    Q_INVOKABLE QVariantMap scheme(const QString &accent, bool light) const;
    // plays a sample of a sound variant (glas, tiefe, aura); makes it first
    // in the cache when it is not installed
    Q_INVOKABLE void playSound(const QString &variant);

    // plan: [{id, title, command: [script, args…]}], run one after the other
    Q_INVOKABLE void run(const QVariantList &plan);
    // no further steps after the one running (a script is never cut off)
    Q_INVOKABLE void cancel();
    // ends the step that runs now (the script and what it started); it counts as failed
    Q_INVOKABLE void stopStep();
    Q_INVOKABLE void logout();
    Q_INVOKABLE void openLogFolder();
    // the whole output into a file next to the build folders; its path
    QString saveLog();

Q_SIGNALS:
    void detected();
    void stepsChanged();
    void runningChanged();
    void logChanged();
    void preparingSoundChanged();
    // dry run: what logout() would have done
    void loggedOut();

private:
    void probe(const QString &program, const QStringList &args, std::function<void(int, const QString &)> done);
    void probeDone();
    void readConfig();
    void startNext();
    // after a step that restarts the Plasma shell: go on once it runs again
    void startNextWhenShellIsUp(int tries);
    bool m_waiting = false;
    void setStep(int index, const QString &key, const QVariant &value);
    void appendLog(const QString &text);
    QString soundFile(const QString &variant) const;

    QString m_repo;
    QString m_prefix;
    bool m_dryRun = false;
    int m_pending = 0;
    QVariantMap m_system;

    QVariantList m_steps;
    QVariantList m_plan;
    int m_current = -1;
    bool m_running = false;
    bool m_finished = false;
    bool m_cancelled = false;
    QString m_log;
    QString m_partial;
    QPointer<QProcess> m_process;
    QString m_preparingSound;
};

#ifdef REBREEZE_TEST_HOOKS
// for tests/pages.qml
class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool grab(QWindow *window, const QString &path);
};
#endif
