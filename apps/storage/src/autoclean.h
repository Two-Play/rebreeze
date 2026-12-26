/*
    The settings (~/.config/rebreeze-storagerc) and the automatic clean-up.

    The automatic part runs as "rebreeze-storage --auto" from a systemd
    user timer every hour (installed only by ./storage.sh install):

      - when the clean-up is on and due by its schedule (daily, weekly,
        monthly), or when space runs low and that should trigger it, the
        rules run: the Trash older than N days, caches not used for N
        days, old thumbnails, and (off unless chosen) downloads older than
        N days, which go to the Trash
      - then it looks at the disks that hold the system and the home
        folder: below 10 % free it warns, below 5 % it warns urgently
        (a notification; again only when it got worse, or after a day)

    It never does anything that needs administrator rights.

    Tests: REBREEZE_STORAGE_NOTIFYLOG=file gets the notifications as JSON
    lines instead of the desktop.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include "scan.h"

#include <QObject>
#include <QVariant>

// the settings: "Group/Key" with defaults in one place
class Config : public QObject
{
    Q_OBJECT
    // changes with every write: bindings use it to read again
    Q_PROPERTY(int revision READ revision NOTIFY changed)
public:
    explicit Config(QObject *parent = nullptr);
    int revision() const { return m_revision; }
    Q_INVOKABLE QVariant get(const QString &key) const;
    Q_INVOKABLE void set(const QString &key, const QVariant &value);
    // the options of a clean-up category as saved
    Q_INVOKABLE QVariantMap options(const QString &category) const;
    Q_INVOKABLE void setOption(const QString &category, const QString &key, const QVariant &value);

    static QVariant read(const QString &key);
    static void write(const QString &key, const QVariant &value);
    static QVariant defaultValue(const QString &key);
Q_SIGNALS:
    void changed();
private:
    int m_revision = 0;
};

// waits for a click on the warning (or its closing)
class WarningWaiter : public QObject
{
    Q_OBJECT
public:
    // true when it was clicked within the time
    bool wait(int ms);
public Q_SLOTS:
    void invoked(uint id, const QString &action);
    void closed(uint id, uint reason);
private:
    class QEventLoop *m_loop = nullptr;
    bool m_clicked = false;
};

struct AutoReport {
    bool ran = false;          // the rules ran
    bool lowSpace = false;     // … because space ran low
    qint64 freed = 0;
    QStringList done;          // one line per rule
    QStringList errors;
    int level = 0;             // 0 enough space, 1 low, 2 very low
    bool warned = false;
    QString warning;           // the text of the warning
};

namespace AutoClean
{
// whether a run with this schedule is due (seconds since 1970)
bool due(const QString &schedule, qint64 lastRun, qint64 now);
// 0 enough space, 1 below warnPercent, 2 below criticalPercent; worst
// gets the volume with the least free space
int level(const QList<Volume> &volumes, int warnPercent, int criticalPercent, Volume *worst = nullptr);
// whether to warn: when it got worse, or a day after the last warning
bool shouldWarn(int level, int lastLevel, qint64 lastWarn, qint64 now);
// the rules as set, now (no schedule, no warning)
AutoReport applyRules();
// what the timer runs: schedule, rules, low space, warning
AutoReport run(qint64 now);
// sends a notification (urgency 1 normal, 2 critical); returns its id
uint notify(const QString &summary, const QString &body, int urgency, bool openAction);
}
