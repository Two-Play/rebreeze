/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "timers.h"
#include "clocksource.h"
#include "config.h"

#include <KConfigGroup>
#include <KLocalizedString>

#include <QUuid>

#include <algorithm>

using namespace Qt::StringLiterals;

TimerModel::TimerModel(QObject *parent)
    : QAbstractListModel(parent)
{
    load();
    // smooth enough for the ring and the seconds, only while one runs
    m_ticker.setInterval(200);
    connect(&m_ticker, &QTimer::timeout, this, &TimerModel::check);
    connect(ClockSource::instance(), &ClockSource::jumped, this, &TimerModel::check);
    // no check() here: the first one is main's, once the surface is connected
    updateTicking();
}

int TimerModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : int(m_timers.size());
}

QHash<int, QByteArray> TimerModel::roleNames() const
{
    return {{IdRole, "timerId"},          {NameRole, "name"},           {DurationRole, "duration"},
            {TotalRole, "total"},          {RemainingRole, "remaining"}, {StateRole, "timerState"},
            {ProgressRole, "progress"},    {RemainingTextRole, "remainingText"}, {EndsAtRole, "endsAt"}};
}

qint64 TimerModel::remainingOf(const Timer &t) const
{
    if (t.state == Running) return std::max<qint64>(0, t.endsAt - ClockSource::instance()->nowMs());
    if (t.state == Ringing) return 0;
    return t.remaining;
}

QVariant TimerModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_timers.size()) return {};
    const Timer &t = m_timers.at(index.row());
    switch (role) {
    case IdRole: return t.id;
    case NameRole: return t.name.isEmpty() ? durationText(t.duration) : t.name;
    case DurationRole: return t.duration;
    case TotalRole: return t.total;
    case RemainingRole: return remainingOf(t);
    case StateRole: return int(t.state);
    case ProgressRole: return t.total > 0 ? double(remainingOf(t)) / double(t.total) : 0.0;
    case RemainingTextRole: return Format::countdown(remainingOf(t));
    case EndsAtRole: return t.state == Running ? t.endsAt : 0;
    }
    return {};
}

QString TimerModel::durationText(qint64 ms)
{
    const qint64 s = ms / 1000;
    const qint64 h = s / 3600, m = (s / 60) % 60, sec = s % 60;
    QStringList parts;
    if (h > 0) parts << i18nc("duration in hours", "%1 h", h);
    if (m > 0) parts << i18nc("duration in minutes", "%1 min", m);
    if (sec > 0 || parts.isEmpty()) parts << i18nc("duration in seconds", "%1 s", sec);
    return parts.join(u' ');
}

int TimerModel::runningCount() const
{
    return int(std::count_if(m_timers.cbegin(), m_timers.cend(), [](const Timer &t) { return t.state == Running; }));
}

int TimerModel::ringingCount() const
{
    return int(std::count_if(m_timers.cbegin(), m_timers.cend(), [](const Timer &t) { return t.state == Ringing; }));
}

qint64 TimerModel::nextDue() const
{
    qint64 best = 0;
    for (const Timer &t : m_timers)
        if (t.state == Running && (best == 0 || t.endsAt < best)) best = t.endsAt;
    return best;
}

void TimerModel::check()
{
    const qint64 now = ClockSource::instance()->nowMs();
    QStringList done;
    for (int row = 0; row < m_timers.size(); ++row) {
        Timer &t = m_timers[row];
        if (t.state == Running && t.endsAt <= now) {
            t.remaining = 0;
            setState(t, Ringing);
            save(t);
            done << t.id;
        }
        if (t.state == Running || done.contains(t.id)) changedRow(row);
    }
    if (!done.isEmpty()) {
        updateTicking();
        Q_EMIT stateChanged();
        for (const QString &id : std::as_const(done)) {
            const int row = indexOf(id);
            if (row >= 0) Q_EMIT finished(id, data(index(row), NameRole).toString());
        }
    }
}

void TimerModel::setState(Timer &t, State s)
{
    const bool wasRinging = t.state == Ringing;
    t.state = s;
    if (wasRinging && s != Ringing) Q_EMIT silenced(t.id);
}

void TimerModel::updateTicking()
{
    if (runningCount() > 0) {
        if (!m_ticker.isActive()) m_ticker.start();
    } else {
        m_ticker.stop();
    }
}

// ---- actions ----------------------------------------------------------------------

QString TimerModel::add(const QString &name, qint64 durationMs, bool startNow)
{
    Timer t;
    t.id = QUuid::createUuid().toString(QUuid::WithoutBraces).left(8);
    t.name = name;
    t.duration = std::max<qint64>(1000, durationMs);
    t.total = t.duration;
    t.remaining = t.duration;
    const int row = int(m_timers.size());
    beginInsertRows({}, row, row);
    m_timers << t;
    endInsertRows();
    save(t);
    saveOrder();
    Q_EMIT countChanged();
    if (startNow) start(t.id);
    return t.id;
}

QString TimerModel::addQuick(qint64 durationMs)
{
    const qint64 length = std::max<qint64>(1000, durationMs);
    for (const Timer &t : std::as_const(m_timers)) {
        if (t.name.isEmpty() && t.state == Idle && t.duration == length && t.remaining == t.duration) {
            const QString id = t.id;
            start(id);
            return id;
        }
    }
    return add(QString(), length, true);
}

void TimerModel::start(const QString &id)
{
    const int row = indexOf(id);
    if (row < 0) return;
    Timer &t = m_timers[row];
    if (t.state == Running) return;
    if (t.state == Ringing || t.remaining <= 0) {
        // again from the start
        t.remaining = t.duration;
        t.total = t.duration;
    }
    t.endsAt = ClockSource::instance()->nowMs() + t.remaining;
    setState(t, Running);
    save(t);
    changedRow(row);
    updateTicking();
    Q_EMIT stateChanged();
}

void TimerModel::pause(const QString &id)
{
    const int row = indexOf(id);
    if (row < 0) return;
    Timer &t = m_timers[row];
    if (t.state != Running) return;
    t.remaining = remainingOf(t);
    t.endsAt = 0;
    setState(t, Paused);
    save(t);
    changedRow(row);
    updateTicking();
    Q_EMIT stateChanged();
}

void TimerModel::reset(const QString &id)
{
    const int row = indexOf(id);
    if (row < 0) return;
    Timer &t = m_timers[row];
    t.remaining = t.duration;
    t.total = t.duration;
    t.endsAt = 0;
    setState(t, Idle);
    save(t);
    changedRow(row);
    updateTicking();
    Q_EMIT stateChanged();
}

void TimerModel::addMinute(const QString &id)
{
    const int row = indexOf(id);
    if (row < 0) return;
    Timer &t = m_timers[row];
    const qint64 now = ClockSource::instance()->nowMs();
    switch (t.state) {
    case Running:
        t.endsAt += 60000;
        t.total = std::max(t.total + 60000, t.endsAt - now);
        break;
    case Ringing:
        t.total = 60000;
        t.endsAt = now + 60000;
        setState(t, Running);
        break;
    case Idle:
    case Paused:
        t.remaining += 60000;
        t.total = std::max(t.total + 60000, t.remaining);
        break;
    }
    save(t);
    changedRow(row);
    updateTicking();
    Q_EMIT stateChanged();
}

void TimerModel::remove(const QString &id)
{
    const int row = indexOf(id);
    if (row < 0) return;
    const bool ringing = m_timers.at(row).state == Ringing;
    beginRemoveRows({}, row, row);
    m_timers.removeAt(row);
    endRemoveRows();
    Config::instance()->file()->group(u"Timers"_s).group(id).deleteGroup();
    saveOrder();
    if (ringing) Q_EMIT silenced(id);
    updateTicking();
    Q_EMIT countChanged();
    Q_EMIT stateChanged();
}

void TimerModel::rename(const QString &id, const QString &name)
{
    const int row = indexOf(id);
    if (row < 0) return;
    m_timers[row].name = name.trimmed();
    save(m_timers[row]);
    changedRow(row);
}

void TimerModel::setDuration(const QString &id, qint64 durationMs)
{
    const int row = indexOf(id);
    if (row < 0) return;
    Timer &t = m_timers[row];
    // U-13: the same length changes nothing, a running timer keeps running
    if (t.duration == std::max<qint64>(1000, durationMs)) return;
    t.duration = std::max<qint64>(1000, durationMs);
    t.total = t.duration;
    t.remaining = t.duration;
    t.endsAt = 0;
    setState(t, Idle);
    save(t);
    changedRow(row);
    updateTicking();
    Q_EMIT stateChanged();
}

QVariantMap TimerModel::get(const QString &id) const
{
    const int row = indexOf(id);
    if (row < 0) return {};
    QVariantMap m;
    const auto names = roleNames();
    for (auto it = names.cbegin(); it != names.cend(); ++it) m.insert(QString::fromUtf8(it.value()), data(index(row), it.key()));
    return m;
}

int TimerModel::indexOf(const QString &id) const
{
    for (int i = 0; i < m_timers.size(); ++i)
        if (m_timers.at(i).id == id) return i;
    return -1;
}

void TimerModel::changedRow(int row)
{
    const QModelIndex i = index(row);
    Q_EMIT dataChanged(i, i);
}

// ---- file -------------------------------------------------------------------------

void TimerModel::load()
{
    const KConfigGroup all = Config::instance()->file()->group(u"Timers"_s);
    QStringList order = all.readEntry("Order", QStringList());
    for (const QString &g : all.groupList())
        if (!order.contains(g)) order << g;
    for (const QString &id : std::as_const(order)) {
        if (!all.hasGroup(id)) continue;
        const KConfigGroup g = all.group(id);
        Timer t;
        t.id = id;
        t.name = g.readEntry("Name", QString());
        t.duration = std::max<qint64>(1000, g.readEntry("Duration", qint64(300000)));
        t.total = std::max(t.duration, g.readEntry("Total", t.duration));
        t.remaining = std::clamp(g.readEntry("Remaining", t.duration), qint64(0), t.total);
        t.endsAt = g.readEntry("EndsAt", qint64(0));
        t.state = State(std::clamp(g.readEntry("State", 0), 0, 3));
        if (t.state == Running && t.endsAt == 0) t.state = Idle;
        // it rang before the app ended: it is not ringing again at each start
        if (t.state == Ringing) {
            t.state = Idle;
            t.remaining = t.duration;
            t.total = t.duration;
            t.endsAt = 0;
        }
        m_timers << t;
    }
}

void TimerModel::save(const Timer &t)
{
    KConfigGroup g = Config::instance()->file()->group(u"Timers"_s).group(t.id);
    g.writeEntry("Name", t.name);
    g.writeEntry("Duration", t.duration);
    g.writeEntry("Total", t.total);
    g.writeEntry("Remaining", t.remaining);
    g.writeEntry("EndsAt", t.endsAt);
    g.writeEntry("State", int(t.state));
    Config::instance()->file()->sync();
}

void TimerModel::saveOrder()
{
    QStringList ids;
    for (const Timer &t : std::as_const(m_timers)) ids << t.id;
    Config::instance()->file()->group(u"Timers"_s).writeEntry("Order", ids);
    Config::instance()->file()->sync();
}
