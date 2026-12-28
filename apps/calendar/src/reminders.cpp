/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "reminders.h"
#include "dates.h"
#include "store.h"

#include <algorithm>
#include <KLocalizedString>

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSaveFile>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

namespace
{
// the longest reminder the form offers is a week; files may ask for more
constexpr qint64 kWindowDays = 29;
constexpr qint64 kMinute = 60000;
}

Reminders::Reminders(Store *store, const QString &stateFile, QObject *parent)
    : QObject(parent)
    , m_store(store)
    , m_stateFile(stateFile)
{
    if (m_stateFile.isEmpty())
        m_stateFile = QStandardPaths::writableLocation(QStandardPaths::GenericStateLocation) + u"/rebreeze-calendar/last-reminder"_s;
    m_timer.setSingleShot(true);
    connect(&m_timer, &QTimer::timeout, this, &Reminders::check);
    // many changes at once (a file read again): one look
    m_soon.setSingleShot(true);
    m_soon.setInterval(200);
    connect(&m_soon, &QTimer::timeout, this, &Reminders::check);
    connect(m_store, &Store::changed, &m_soon, qOverload<>(&QTimer::start));
    connect(Dates::instance(), &Dates::jumped, this, &Reminders::check);
    connect(Dates::instance(), &Dates::minuteChanged, this, [this] {
        if (m_next > 0 && m_next <= Dates::instance()->nowMs()) check();
    });
}

qint64 Reminders::readLast() const
{
    QFile f(m_stateFile);
    if (!f.open(QIODevice::ReadOnly)) return 0;
    return f.readAll().trimmed().toLongLong();
}

void Reminders::writeLast(qint64 ms) const
{
    QDir().mkpath(QFileInfo(m_stateFile).absolutePath());
    QSaveFile f(m_stateFile);
    if (!f.open(QIODevice::WriteOnly)) return;
    f.write(QByteArray::number(ms));
    f.commit();
}

void Reminders::check()
{
    // calendars still being read: their reminders would be missed
    if (m_store->loading()) {
        m_soon.start();
        return;
    }
    const qint64 now = Dates::instance()->nowMs();
    qint64 last = readLast();
    // the first start, or the clock was set back: nothing old is reported
    if (last <= 0 || last > now) last = now;
    const QDateTime from = QDateTime::fromMSecsSinceEpoch(last);
    const QDateTime to = QDateTime::fromMSecsSinceEpoch(now).addDays(kWindowDays);
    const QList<Occurrence> all = m_store->occurrences(from.addDays(-1), to, false);
    qint64 next = 0;
    bool reported = false;
    for (const Occurrence &o : all) {
        if (o.reminder < 0) continue;
        const qint64 start = o.start.toMSecsSinceEpoch(), end = o.end.toMSecsSinceEpoch();
        const qint64 at = start - o.reminder * kMinute;
        if (at > now) {
            if (next == 0 || at < next) next = at;
            continue;
        }
        // became due since the last look, and is not over (an event without
        // length: started no more than five minutes ago)
        if (at <= last || qMax(end, start + 5 * kMinute) <= now) continue;
        QVariantMap m = m_store->toMap(o);
        QString text = m.value(u"timeText"_s).toString();
        if (o.start.date() != Dates::instance()->now().date())
            text = i18nc("%1: a date, %2: a time or All day", "%1, %2", Dates::instance()->mediumDate(Dates::iso(o.start.date())), text);
        if (!o.location.isEmpty()) text = i18nc("%1: when, %2: where", "%1 · %2", text, o.location);
        m.insert(u"text"_s, text);
        m_sent << m;
        reported = true;
        Q_EMIT due(m);
    }
    writeLast(now);
    if (reported) {
        while (m_sent.size() > 50) m_sent.removeFirst();
        Q_EMIT sentChanged();
    }
    if (next != m_next) {
        m_next = next;
        Q_EMIT nextChanged();
    }
    arm();
}

void Reminders::arm()
{
    m_timer.stop();
    // the test clock only moves when the test moves it
    if (Dates::instance()->fake()) return;
    // at most an hour: a timer does not count the time the computer sleeps
    // (Dates::jumped covers waking up), and reminders further away than
    // the window come into it
    const qint64 wait = m_next <= 0 ? 3600 * 1000 : std::clamp<qint64>(m_next - Dates::instance()->nowMs() + 200, 500, 3600 * 1000);
    m_timer.start(int(wait));
}
