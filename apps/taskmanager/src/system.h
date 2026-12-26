/*
    The readings for the window: processor and memory (with a history for
    the graphs) and the process list, refreshed on a timer. Also the
    settings of the task manager and what it needs from KWin (keep the
    window above the others, bring it to the front).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "procscan.h"

#include <QObject>
#include <QTimer>
#include <QColor>
#include <QVariantList>
#include <QVariantMap>

class GpuProcesses;
class Hardware;
class Sensors;
class ProcessModel;
class QWindow;

class System : public QObject
{
    Q_OBJECT
    Q_PROPERTY(ProcessModel *processes READ processes CONSTANT)
    Q_PROPERTY(Hardware *hardware READ hardware CONSTANT)
    Q_PROPERTY(Sensors *sensors READ sensors CONSTANT)
    // all threads, and the open files of the processes that may be read (-1: not counted yet)
    Q_PROPERTY(int threadCount READ threadCount NOTIFY updated)
    Q_PROPERTY(int handleCount READ handleCount NOTIFY updated)
    Q_PROPERTY(double cpu READ cpu NOTIFY updated)
    Q_PROPERTY(QVariantList cpuHistory READ cpuHistory NOTIFY updated)
    Q_PROPERTY(QVariantList cores READ cores NOTIFY updated)
    Q_PROPERTY(double memTotal READ memTotal NOTIFY updated)
    Q_PROPERTY(double memUsed READ memUsed NOTIFY updated)
    Q_PROPERTY(double memAvailable READ memAvailable NOTIFY updated)
    Q_PROPERTY(double memCached READ memCached NOTIFY updated)
    Q_PROPERTY(double memPercent READ memPercent NOTIFY updated)
    Q_PROPERTY(QVariantList memHistory READ memHistory NOTIFY updated)
    Q_PROPERTY(double swapTotal READ swapTotal NOTIFY updated)
    Q_PROPERTY(double swapUsed READ swapUsed NOTIFY updated)
    Q_PROPERTY(QString uptime READ uptime NOTIFY updated)
    Q_PROPERTY(QString cpuName READ cpuName CONSTANT)
    Q_PROPERTY(int coreCount READ coreCount CONSTANT)
    Q_PROPERTY(int historyLength READ historyLength CONSTANT)
    Q_PROPERTY(bool paused READ paused WRITE setPaused NOTIFY pausedChanged)
    // the window is minimized or hidden: nothing is read until it is back
    Q_PROPERTY(bool hidden READ hidden WRITE setHidden NOTIFY hiddenChanged)
    // settings (rebreeze-taskmanagerrc)
    Q_PROPERTY(int interval READ interval WRITE setInterval NOTIFY settingsChanged)
    Q_PROPERTY(bool alwaysOnTop READ alwaysOnTop WRITE setAlwaysOnTop NOTIFY settingsChanged)
    Q_PROPERTY(bool warnEnabled READ warnEnabled WRITE setWarnEnabled NOTIFY settingsChanged)
    Q_PROPERTY(int warnThreshold READ warnThreshold WRITE setWarnThreshold NOTIFY settingsChanged)
    Q_PROPERTY(bool launchWatchEnabled READ launchWatchEnabled WRITE setLaunchWatchEnabled NOTIFY settingsChanged)
    Q_PROPERTY(bool sidebarCollapsed READ sidebarCollapsed WRITE setSidebarCollapsed NOTIFY settingsChanged)
    // optional columns of the process list: "nice", "priority"
    Q_PROPERTY(QStringList processColumns READ processColumns WRITE setProcessColumns NOTIFY settingsChanged)
    // performance page: order of the categories ("cpu", "memory", "disk",
    // "net", "gpu", "npu", "battery", "temp", "fan") and own graph colours (category → "#rrggbb"; a missing
    // category uses its default)
    Q_PROPERTY(QStringList performanceOrder READ performanceOrder WRITE setPerformanceOrder NOTIFY performanceLayoutChanged)
    Q_PROPERTY(QVariantMap graphColors READ graphColors NOTIFY performanceLayoutChanged)
    Q_PROPERTY(bool performanceCustomized READ performanceCustomized NOTIFY performanceLayoutChanged)
    // a source for the GPU column exists (DRM fdinfo or nvidia-smi)
    Q_PROPERTY(bool processGpuAvailable READ processGpuAvailable CONSTANT)
    Q_PROPERTY(bool watcherRunning READ watcherRunning NOTIFY watcherChanged)
    Q_PROPERTY(QString shortcut READ shortcut NOTIFY shortcutChanged)
    Q_PROPERTY(bool defaultShortcut READ defaultShortcut NOTIFY shortcutChanged)
public:
    explicit System(QObject *parent = nullptr);

    ProcessModel *processes() const { return m_model; }
    Hardware *hardware() const { return m_hardware; }
    Sensors *sensors() const { return m_sensors; }
    int threadCount() const { return m_threads; }
    int handleCount() const { return m_handles; }
    double cpu() const { return m_cpu; }
    QVariantList cpuHistory() const { return m_cpuHistory; }
    QVariantList cores() const { return m_cores; }
    double memTotal() const { return double(m_mem.total); }
    double memUsed() const { return double(m_mem.used()); }
    double memAvailable() const { return double(m_mem.available); }
    double memCached() const { return double(m_mem.cached); }
    double memPercent() const { return m_mem.percent(); }
    QVariantList memHistory() const { return m_memHistory; }
    double swapTotal() const { return double(m_mem.swapTotal); }
    double swapUsed() const { return double(m_mem.swapTotal - m_mem.swapFree); }
    QString uptime() const;
    QString cpuName() const { return m_cpuName; }
    int coreCount() const { return m_scanner.cores(); }
    int historyLength() const { return 60; }
    bool paused() const { return m_paused; }
    void setPaused(bool p);
    bool hidden() const { return m_hidden; }
    void setHidden(bool h);

    int interval() const;
    void setInterval(int ms);
    bool alwaysOnTop() const;
    void setAlwaysOnTop(bool on);
    bool warnEnabled() const;
    void setWarnEnabled(bool on);
    int warnThreshold() const;
    void setWarnThreshold(int percent);
    bool launchWatchEnabled() const;
    void setLaunchWatchEnabled(bool on);
    bool sidebarCollapsed() const;
    void setSidebarCollapsed(bool on);
    QStringList processColumns() const;
    void setProcessColumns(const QStringList &columns);
    bool watcherRunning() const { return m_watcherRunning; }
    QStringList performanceOrder() const;
    void setPerformanceOrder(const QStringList &order);
    QVariantMap graphColors() const;
    bool performanceCustomized() const;
    bool processGpuAvailable() const;
    static QStringList defaultPerformanceOrder();
    QString shortcut() const;
    bool defaultShortcut() const;

    Q_INVOKABLE QString formatBytes(double bytes) const;
    // own colour of a category's graphs (a color or "#rrggbb"); "" goes
    // back to the default
    Q_INVOKABLE void setGraphColor(const QString &category, const QVariant &color);
    // default order and colours of the performance page
    Q_INVOKABLE void resetPerformanceLayout();
    // the watcher (rebreeze-taskmanager --watch) in the background: memory
    // warning and apps that could not be started
    Q_INVOKABLE void startWatcher();
    // registers Ctrl+Shift+Esc for the task manager (again)
    Q_INVOKABLE void registerShortcut();
    // keep the window above all others; on Wayland through a KWin script
    Q_INVOKABLE void keepAbove(QWindow *window, bool above);
    // bring the window to the front (also when another app has the focus)
    Q_INVOKABLE void activate(QWindow *window);
    Q_INVOKABLE void openSettings(const QString &module);
    // puts text on the clipboard
    Q_INVOKABLE void copyText(const QString &text);
    // the file manager with the file selected (its folder if that fails)
    Q_INVOKABLE void showInFolder(const QString &path);

Q_SIGNALS:
    void updated();
    void pausedChanged();
    void hiddenChanged();
    void settingsChanged();
    void watcherChanged();
    void shortcutChanged();
    void performanceLayoutChanged();

private:
    void sample();
    void runKWinScript(const QString &code);
    void checkWatcher();

    ProcScanner m_scanner;
    ProcessModel *m_model;
    Hardware *m_hardware;
    Sensors *m_sensors;
    int m_threads = 0;
    int m_handles = -1;
    int m_handleTick = 0;
    GpuProcesses *m_gpu;
    QTimer m_timer;
    MemInfo m_mem;
    double m_cpu = 0;
    QVariantList m_cpuHistory, m_memHistory, m_cores;
    QString m_cpuName;
    bool m_paused = false;
    bool m_hidden = false;
    bool m_watcherRunning = false;
    int m_scriptCount = 0;
};

// the D-Bus face of the open window: a second start only calls activate()
class Instance : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.rebreeze.TaskManager")
public:
    using QObject::QObject;
public Q_SLOTS:
    Q_SCRIPTABLE void activate(const QString &token);
Q_SIGNALS:
    void activateRequested();
};

#ifdef REBREEZE_TEST_HOOKS
// development only: a picture of a window for the tests
class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool grab(QWindow *window, const QString &path);
    // a mouse drag with the left button from one point of the window to another
    Q_INVOKABLE void drag(QWindow *window, const QPointF &from, const QPointF &to);
    // a key press and release sent to the window (the focused item gets it)
    Q_INVOKABLE void key(QWindow *window, int key, int modifiers = 0);
    // the text of a file in the configuration folder ("rebreeze-taskmanagerrc")
    Q_INVOKABLE QString configFile(const QString &name) const;
    // an environment variable (run.sh hands over the pids of its own test processes)
    Q_INVOKABLE QString env(const QString &name) const;
    // the state letter of /proc/<pid>/stat ("T": stopped), "" when gone
    Q_INVOKABLE QString procState(int pid) const;
    // the text of a file (what the fake elevation helper wrote)
    Q_INVOKABLE QString readFile(const QString &path) const;
    // field n of /proc/<pid>/stat as in proc(5) (19: nice), "" when gone
    Q_INVOKABLE QString procField(int pid, int n) const;
    // sched_getscheduler, and the class of ioprio_get (-1: not readable)
    Q_INVOKABLE int schedPolicy(int pid) const;
    Q_INVOKABLE int ioClass(int pid) const;
    // the task manager's own process id
    Q_INVOKABLE int pid() const;
};
#endif
