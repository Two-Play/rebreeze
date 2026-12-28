/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "store.h"
#include "dates.h"

#include "async.h"

#include <KCalendarCore/Alarm>
#include <KCalendarCore/CalFormat>
#include <KCalendarCore/Duration>
#include <KCalendarCore/ICalFormat>
#include <KCalendarCore/Recurrence>
#include <KLocalizedString>

#ifdef HAVE_HOLIDAYS
#include <KHolidays/HolidayRegion>
#endif

#include <QBitArray>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <QThread>
#include <QTimeZone>
#include <QUrl>

#include <algorithm>

using namespace Qt::StringLiterals;
using namespace KCalendarCore;

namespace
{
// a calendar file larger than this is not read: nobody's calendar, and
// parsing it would take minutes and gigabytes
constexpr qint64 kMaxBytes = 32 * 1024 * 1024;
// instances of one sub-daily series per query (FREQ=MINUTELY and the like)
constexpr int kMaxInstances = 500;
constexpr int kMaxUndo = 20;
constexpr int kMaxAgenda = 500;
const QString kHolidays = u"holidays"_s;
const QString kHolidayColor = u"#9a6fd0"_s;
const QStringList kPalette = {u"#3d8fd9"_s, u"#2fa77a"_s, u"#d9853b"_s, u"#d4526e"_s, u"#8f6fd0"_s, u"#c2a12c"_s, u"#3aa6b9"_s, u"#7c8794"_s};
const QByteArray kEmpty = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//ReBreeze//Calendar//EN\r\nEND:VCALENDAR\r\n";

QDateTime dayStart(const QDate &d)
{
    return QDateTime(d, QTime(0, 0));
}

// all-day events: plain local dates; the end is the last day
QDateTime allDayStamp(const QDate &d)
{
    return QDateTime(d, QTime(0, 0));
}

QTime timeOf(int minute)
{
    minute = qBound(0, minute, 24 * 60 - 1);
    return QTime(minute / 60, minute % 60);
}

int minuteOf(const QTime &t)
{
    return t.hour() * 60 + t.minute();
}

QString idText(const QDateTime &recurrenceId)
{
    return recurrenceId.isValid() ? QString::number(recurrenceId.toMSecsSinceEpoch()) : QString();
}

// the recurrence id as the series writes it: a date for all-day events,
// else the time in the zone of the series
QDateTime instanceId(const Event::Ptr &series, const QString &text)
{
    if (text.isEmpty() || !series) return {};
    bool ok = false;
    const qint64 ms = text.toLongLong(&ok);
    if (!ok) return {};
    const QDateTime t = QDateTime::fromMSecsSinceEpoch(ms);
    if (series->allDay()) return allDayStamp(t.date());
    const QDateTime start = series->dtStart();
    return start.timeSpec() == Qt::LocalTime ? t : t.toTimeZone(start.timeZone());
}

int reminderOf(const Event::Ptr &e)
{
    const auto alarms = e->alarms();
    for (const Alarm::Ptr &a : alarms) {
        if (!a->enabled() || !a->hasStartOffset()) continue;
        return int(qMax<qint64>(0, -a->startOffset().asSeconds()) / 60);
    }
    return -1;
}

bool matches(const Occurrence &o, const QString &search)
{
    return search.isEmpty() || o.title.contains(search, Qt::CaseInsensitive) || o.location.contains(search, Qt::CaseInsensitive)
        || o.notes.contains(search, Qt::CaseInsensitive);
}

QString pretty(const QString &id)
{
    QString n = id;
    n.replace(u'_', u' ').replace(u'-', u' ');
    if (!n.isEmpty()) n[0] = n.at(0).toUpper();
    return n;
}

QVariantMap noRepeat()
{
    return {{u"freq"_s, u"none"_s}, {u"interval"_s, 1}, {u"days"_s, QVariantList()}, {u"ends"_s, u"never"_s}, {u"until"_s, QString()}, {u"count"_s, 10}};
}

// the same map whatever order or types QML sent it in
QVariantMap normalized(const QVariantMap &r)
{
    QVariantMap out = noRepeat();
    out[u"freq"_s] = r.value(u"freq"_s, u"none"_s).toString();
    out[u"interval"_s] = qMax(1, r.value(u"interval"_s, 1).toInt());
    QList<int> days;
    const QVariantList given = r.value(u"days"_s).toList();
    for (const QVariant &d : given)
        if (d.toInt() >= 1 && d.toInt() <= 7 && !days.contains(d.toInt())) days << d.toInt();
    std::sort(days.begin(), days.end());
    QVariantList list;
    for (int d : std::as_const(days)) list << d;
    out[u"days"_s] = out.value(u"freq"_s).toString() == u"weekly" ? list : QVariantList();
    const QString ends = r.value(u"ends"_s, u"never"_s).toString();
    out[u"ends"_s] = ends;
    out[u"until"_s] = ends == u"until" ? r.value(u"until"_s).toString() : QString();
    out[u"count"_s] = ends == u"count" ? qMax(1, r.value(u"count"_s, 10).toInt()) : 10;
    return out;
}

// the same instances apart from where the series ends: every so many days, weeks … on the same days
bool sameShape(const QVariantMap &a, const QVariantMap &b)
{
    const QVariantMap x = normalized(a), y = normalized(b);
    return x.value(u"freq"_s) == y.value(u"freq"_s) && x.value(u"interval"_s) == y.value(u"interval"_s) && x.value(u"days"_s) == y.value(u"days"_s);
}
}

// ---- start ------------------------------------------------------------------------

Store::Store(Mode mode, const QString &folder, QObject *parent)
    : QObject(parent)
    , m_mode(mode)
    , m_folder(folder)
{
    if (m_folder.isEmpty())
        m_folder = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/rebreeze-calendar/calendars"_s;
    if (m_mode == Threaded) {
        QDir().mkpath(m_folder);
        m_watcher = new QFileSystemWatcher(this);
        m_watcher->addPath(m_folder);
        m_rescan.setSingleShot(true);
        m_rescan.setInterval(250);
        connect(&m_rescan, &QTimer::timeout, this, &Store::scan);
        connect(m_watcher, &QFileSystemWatcher::directoryChanged, &m_rescan, qOverload<>(&QTimer::start));
        connect(m_watcher, &QFileSystemWatcher::fileChanged, &m_rescan, qOverload<>(&QTimer::start));
        // subscriptions: looked at every half hour, read again when older than six hours
        m_refresh.setInterval(30 * 60 * 1000);
        connect(&m_refresh, &QTimer::timeout, this, [this] {
            const QDateTime old = QDateTime::currentDateTime().addSecs(-6 * 3600);
            for (const Cal &c : std::as_const(m_cals))
                if (!c.url.isEmpty() && (!c.modified.isValid() || c.modified < old)) fetch(c.id);
        });
        m_refresh.start();
    }
    readMeta();
    scan();
}

Store::~Store() = default;

QStringList Store::palette() const
{
    return kPalette;
}

bool Store::holidaysAvailable() const
{
#ifdef HAVE_HOLIDAYS
    return true;
#else
    return false;
#endif
}

QVariantList Store::holidayRegions() const
{
    QVariantList out;
#ifdef HAVE_HOLIDAYS
    const QStringList codes = KHolidays::HolidayRegion::regionCodes();
    for (const QString &code : codes) {
        const QString name = KHolidays::HolidayRegion::name(code);
        out << QVariantMap{{u"code"_s, code}, {u"name"_s, name.isEmpty() ? code : name}};
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"name"_s).toString().localeAwareCompare(b.toMap().value(u"name"_s).toString()) < 0;
    });
#endif
    return out;
}

void Store::setHolidayRegion(const QString &code)
{
    if (code == m_holidayRegion) return;
    m_holidayRegion = code;
    writeMeta();
    touch(true);
}

void Store::ensureDefault()
{
    if (!m_cals.isEmpty()) return;
    addCalendar(i18nc("name of the first calendar", "Personal"), kPalette.first());
    m_undo.clear();
    Q_EMIT undoChanged();
}

// ---- reading ----------------------------------------------------------------------

Store::Parsed Store::parseBytes(const QByteArray &bytes)
{
    Parsed p;
    p.hash = QCryptographicHash::hash(bytes, QCryptographicHash::Sha1);
    if (bytes.size() > kMaxBytes) {
        p.error = i18n("The file is larger than %1 MB.", kMaxBytes / 1024 / 1024);
        return p;
    }
    MemoryCalendar::Ptr cal(new MemoryCalendar(QTimeZone::systemTimeZone()));
    if (!bytes.trimmed().isEmpty()) {
        ICalFormat format;
        if (!bytes.contains("BEGIN:VCALENDAR") || !format.fromRawString(cal, bytes)) {
            p.error = i18n("This is not a calendar file, or it is damaged.");
            return p;
        }
    }
    // "read" but nothing came out of it, or the end is missing: writing it
    // back would lose what the file still holds
    if (!bytes.trimmed().isEmpty()) {
        const bool cut = !bytes.contains("END:VCALENDAR");
        // an event without a start is none: what was read of it is not what the file says
        int usable = cal->rawTodos().size() + cal->rawJournals().size();
        const Event::List read = cal->rawEvents();
        for (const Event::Ptr &e : read)
            if (e->dtStart().isValid()) ++usable;
        const bool lost = usable == 0 && (bytes.contains("BEGIN:VEVENT") || bytes.contains("BEGIN:VTODO") || bytes.contains("BEGIN:VJOURNAL"));
        if (cut || lost) {
            p.error = i18n("This is not a calendar file, or it is damaged.");
            return p;
        }
    }
    // made in a worker thread, used in the main one
    if (QCoreApplication::instance() && cal->thread() != QCoreApplication::instance()->thread())
        cal->moveToThread(QCoreApplication::instance()->thread());
    p.data = cal;
    return p;
}

Store::Parsed Store::parseFile(const QString &path)
{
    const QFileInfo info(path);
    QFile f(path);
    Parsed p;
    if (info.size() > kMaxBytes) {
        p.error = i18n("The file is larger than %1 MB.", kMaxBytes / 1024 / 1024);
    } else if (!f.open(QIODevice::ReadOnly)) {
        p.error = i18n("The file cannot be read.");
    } else {
        p = parseBytes(f.readAll());
    }
    p.size = info.size();
    p.modified = info.lastModified();
    return p;
}

void Store::read(const QString &id)
{
    const QString file = path(id);
    if (m_mode != Threaded) {
        take(id, parseFile(file));
        return;
    }
    ++m_pending;
    if (m_pending == 1) Q_EMIT loadingChanged();
    ::Async::onWorker(
        this, [file] { return parseFile(file); },
        [this, id](const Parsed &parsed) {
            take(id, parsed);
            --m_pending;
            if (m_pending == 0) Q_EMIT loadingChanged();
        });
}

void Store::take(const QString &id, const Parsed &parsed)
{
    Cal *cal = find(id);
    if (!cal) return;
    cal->size = parsed.size;
    cal->modified = parsed.modified;
    const bool same = cal->loaded && parsed.hash == cal->hash && cal->error == parsed.error;
    cal->loaded = true;
    if (same) return;
    cal->hash = parsed.hash;
    cal->error = parsed.error;
    // a file that cannot be read keeps nothing in memory and is never written
    cal->data = parsed.data;
    cal->untouched = true;
    touch(true);
}

void Store::reload()
{
    scan();
}

void Store::scan()
{
    QDir dir(m_folder);
    const QFileInfoList files = dir.entryInfoList({u"*.ics"_s}, QDir::Files, QDir::Name);
    QStringList seen;
    bool listChanged = false;
    for (const QFileInfo &f : files) {
        const QString id = f.completeBaseName();
        seen << id;
        if (m_watcher) m_watcher->addPath(f.absoluteFilePath());
        Cal *cal = find(id);
        if (!cal) {
            Cal fresh;
            fresh.id = id;
            fresh.name = pretty(id);
            fresh.color = kPalette.at(m_cals.size() % kPalette.size());
            m_cals << fresh;
            listChanged = true;
            read(id);
        } else if (!cal->loaded || cal->size != f.size() || cal->modified != f.lastModified()) {
            read(id);
        }
    }
    // gone from the folder; a subscription that was never read has no file yet
    for (int i = m_cals.size() - 1; i >= 0; --i) {
        if (seen.contains(m_cals.at(i).id) || (!m_cals.at(i).url.isEmpty() && !m_cals.at(i).loaded)) continue;
        m_cals.removeAt(i);
        listChanged = true;
    }
    if (listChanged) {
        writeMeta();
        touch(true);
    }
}

bool Store::waitLoaded(int ms)
{
    QElapsedTimer t;
    t.start();
    while (m_pending > 0 && t.elapsed() < ms) QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    return m_pending == 0;
}

// ---- the list of calendars -----------------------------------------------------------

void Store::readMeta()
{
    QFile f(m_folder + u"/calendars.json"_s);
#ifdef HAVE_HOLIDAYS
    // the first start: the holidays of the system's region
    m_holidayRegion = KHolidays::HolidayRegion::defaultRegionCode();
#endif
    if (!f.open(QIODevice::ReadOnly)) return;
    const QJsonObject root = QJsonDocument::fromJson(f.readAll()).object();
    m_metaRead = true;
    const QJsonArray list = root.value(u"calendars"_s).toArray();
    for (const QJsonValue &v : list) {
        const QJsonObject o = v.toObject();
        Cal c;
        c.id = o.value(u"id"_s).toString();
        // only names this app made: never a path
        static const QRegularExpression plain(u"^[A-Za-z0-9._ -]+$"_s);
        if (c.id.isEmpty() || !plain.match(c.id).hasMatch() || c.id.startsWith(u'.') || find(c.id)) continue;
        c.name = o.value(u"name"_s).toString(pretty(c.id));
        c.color = o.value(u"color"_s).toString(kPalette.first());
        c.visible = o.value(u"visible"_s).toBool(true);
        c.url = o.value(u"url"_s).toString();
        // the file decides whether it is still there (scan)
        if (QFile::exists(path(c.id)) || !c.url.isEmpty()) m_cals << c;
    }
    const QJsonObject h = root.value(u"holidays"_s).toObject();
    if (h.contains(u"region"_s)) m_holidayRegion = h.value(u"region"_s).toString();
    m_holidaysVisible = h.value(u"visible"_s).toBool(true);
}

void Store::writeMeta()
{
    // --events only reads
    if (m_mode == ReadOnly) return;
    QJsonArray list;
    for (const Cal &c : std::as_const(m_cals)) {
        QJsonObject o{{u"id"_s, c.id}, {u"name"_s, c.name}, {u"color"_s, c.color}, {u"visible"_s, c.visible}};
        if (!c.url.isEmpty()) o.insert(u"url"_s, c.url);
        list << o;
    }
    const QJsonObject root{{u"calendars"_s, list}, {u"holidays"_s, QJsonObject{{u"region"_s, m_holidayRegion}, {u"visible"_s, m_holidaysVisible}}}};
    QDir().mkpath(m_folder);
    QSaveFile f(m_folder + u"/calendars.json"_s);
    if (!f.open(QIODevice::WriteOnly)) return;
    f.write(QJsonDocument(root).toJson());
    f.commit();
}

QVariantList Store::calendars() const
{
    QVariantList out;
    for (const Cal &c : m_cals) {
        out << QVariantMap{{u"id"_s, c.id},
                           {u"name"_s, c.name},
                           {u"color"_s, c.color},
                           {u"visible"_s, c.visible},
                           {u"readOnly"_s, !c.url.isEmpty() || !c.error.isEmpty() || !c.data},
                           {u"subscription"_s, !c.url.isEmpty()},
                           {u"url"_s, c.url},
                           {u"error"_s, c.error},
                           {u"loading"_s, !c.loaded},
                           {u"count"_s, c.data ? int(c.data->rawEvents().size()) : 0}};
    }
    if (holidaysAvailable() && !m_holidayRegion.isEmpty()) {
        out << QVariantMap{{u"id"_s, kHolidays},  {u"name"_s, i18n("Holidays")}, {u"color"_s, kHolidayColor}, {u"visible"_s, m_holidaysVisible},
                           {u"readOnly"_s, true}, {u"subscription"_s, false},    {u"url"_s, QString()},       {u"error"_s, QString()},
                           {u"loading"_s, false}, {u"count"_s, 0},               {u"holidays"_s, true}};
    }
    return out;
}

Store::Cal *Store::find(const QString &id)
{
    for (Cal &c : m_cals)
        if (c.id == id) return &c;
    return nullptr;
}

const Store::Cal *Store::find(const QString &id) const
{
    for (const Cal &c : m_cals)
        if (c.id == id) return &c;
    return nullptr;
}

Store::Cal *Store::writable(const QString &id)
{
    Cal *c = find(id);
    return c && c->data && c->url.isEmpty() && c->error.isEmpty() ? c : nullptr;
}

QString Store::writableCalendar(const QString &preferred) const
{
    auto ok = [](const Cal &c) { return c.data && c.url.isEmpty() && c.error.isEmpty(); };
    for (const QString &id : {preferred, m_defaultCalendar}) {
        const Cal *c = find(id);
        if (c && ok(*c)) return c->id;
    }
    for (const Cal &c : m_cals)
        if (ok(c)) return c.id;
    return {};
}

QString Store::freshId(const QString &name) const
{
    // a file name from the name: plain letters and digits
    QString base;
    for (const QChar ch : name.toLower()) {
        if ((ch >= u'a' && ch <= u'z') || (ch >= u'0' && ch <= u'9')) base += ch;
        else if (!base.isEmpty() && !base.endsWith(u'-')) base += u'-';
    }
    while (base.endsWith(u'-')) base.chop(1);
    base.truncate(40);
    if (base.isEmpty()) base = u"calendar"_s;
    QString id = base;
    for (int n = 2; find(id) || QFile::exists(path(id)) || id == kHolidays; ++n) id = base + u'-' + QString::number(n);
    return id;
}

QString Store::addCalendar(const QString &name, const QString &color)
{
    Cal c;
    c.name = name.trimmed().isEmpty() ? i18n("Calendar") : name.trimmed();
    c.id = freshId(c.name);
    c.color = kPalette.contains(color) ? color : kPalette.at(m_cals.size() % kPalette.size());
    c.data = MemoryCalendar::Ptr(new MemoryCalendar(QTimeZone::systemTimeZone()));
    c.loaded = true;
    remember(i18n("Add calendar"), {c.id});
    m_cals << c;
    if (!write(m_cals.last())) {
        m_cals.removeLast();
        m_undo.removeLast();
        return {};
    }
    writeMeta();
    touch(true);
    return c.id;
}

void Store::updateCalendar(const QString &id, const QString &name, const QString &color)
{
    Cal *c = find(id);
    if (!c) return;
    if (!name.trimmed().isEmpty()) c->name = name.trimmed();
    if (kPalette.contains(color)) c->color = color;
    writeMeta();
    touch(true);
}

void Store::setVisible(const QString &id, bool visible)
{
    if (id == kHolidays) {
        m_holidaysVisible = visible;
    } else if (Cal *c = find(id)) {
        c->visible = visible;
    } else {
        return;
    }
    writeMeta();
    touch(true);
}

bool Store::removeCalendar(const QString &id)
{
    Cal *c = find(id);
    if (!c) return false;
    remember(i18n("Remove calendar “%1”", c->name), {id});
    // only a file of this folder, by the name this app gave it
    if (QFile::exists(path(id)) && !QFile::remove(path(id))) {
        m_undo.removeLast();
        return false;
    }
    // and the copy from before this session's changes
    QFile::remove(path(id) + u'~');
    m_cals.removeIf([&](const Cal &x) { return x.id == id; });
    writeMeta();
    touch(true);
    return true;
}

// ---- writing ----------------------------------------------------------------------

bool Store::write(Cal &cal)
{
    if (!cal.data) return false;
    QByteArray bytes = ICalFormat().toString(cal.data.staticCast<Calendar>()).toUtf8();
    if (bytes.trimmed().isEmpty()) bytes = kEmpty;
    QDir().mkpath(m_folder);
    // the calendar as it was before this session's first change, beside it
    // (<id>.ics~): KCalendarCore keeps what it understands, a file from
    // another program may hold more
    if (cal.untouched && QFile::exists(path(cal.id))) {
        QFile::remove(path(cal.id) + u'~');
        QFile::copy(path(cal.id), path(cal.id) + u'~');
    }
    cal.untouched = false;
    // a temporary file that replaces the old one: never half a calendar
    QSaveFile f(path(cal.id));
    if (!f.open(QIODevice::WriteOnly) || f.write(bytes) != bytes.size() || !f.commit()) {
        m_lastError = i18n("The calendar could not be saved: %1", f.errorString());
        return false;
    }
    const QFileInfo info(path(cal.id));
    cal.size = info.size();
    cal.modified = info.lastModified();
    cal.hash = QCryptographicHash::hash(bytes, QCryptographicHash::Sha1);
    cal.loaded = true;
    if (m_watcher) m_watcher->addPath(path(cal.id));
    return true;
}

void Store::touch(bool calendarsToo)
{
    ++m_revision;
    m_cache.clear();
    if (calendarsToo) Q_EMIT calendarsChanged();
    Q_EMIT changed();
}

void Store::remember(const QString &text, const QStringList &ids)
{
    Undo u;
    u.text = text;
    for (const QString &id : ids) {
        Snapshot s;
        s.id = id;
        QFile f(path(id));
        const Cal *c = find(id);
        s.existed = c && f.open(QIODevice::ReadOnly);
        if (s.existed) {
            s.ics = f.readAll();
            s.meta = {{u"name"_s, c->name}, {u"color"_s, c->color}, {u"visible"_s, c->visible}, {u"url"_s, c->url}};
        }
        u.before << s;
    }
    m_undo << u;
    while (m_undo.size() > kMaxUndo) m_undo.removeFirst();
    Q_EMIT undoChanged();
}

void Store::undo()
{
    if (m_undo.isEmpty()) return;
    const Undo u = m_undo.takeLast();
    for (const Snapshot &s : u.before) {
        if (!s.existed) {
            QFile::remove(path(s.id));
            m_cals.removeIf([&](const Cal &x) { return x.id == s.id; });
            continue;
        }
        Cal *c = find(s.id);
        if (!c) {
            Cal fresh;
            fresh.id = s.id;
            m_cals << fresh;
            c = &m_cals.last();
        }
        c->name = s.meta.value(u"name"_s).toString();
        c->color = s.meta.value(u"color"_s).toString();
        c->visible = s.meta.value(u"visible"_s).toBool();
        c->url = s.meta.value(u"url"_s).toString();
        QSaveFile f(path(s.id));
        if (f.open(QIODevice::WriteOnly) && f.write(s.ics) == s.ics.size() && f.commit()) {
            Parsed p = parseBytes(s.ics);
            const QFileInfo info(path(s.id));
            p.size = info.size();
            p.modified = info.lastModified();
            c->loaded = false;
            take(s.id, p);
        }
    }
    writeMeta();
    touch(true);
    Q_EMIT undoChanged();
}

// ---- expanding --------------------------------------------------------------------

QList<Occurrence> Store::occurrences(const QDateTime &from, const QDateTime &to, bool withHolidays) const
{
    QList<Occurrence> out;
    for (const Cal &cal : m_cals) {
        if (!cal.visible || !cal.data) continue;
        const bool readOnly = !cal.url.isEmpty();
        const Event::List events = cal.data->rawEvents();
        // the instances that have an exception: the series leaves them out
        QSet<QPair<QString, qint64>> replaced;
        for (const Event::Ptr &e : events)
            if (e->hasRecurrenceId()) replaced.insert({e->uid(), e->recurrenceId().toMSecsSinceEpoch()});

        auto add = [&](const Event::Ptr &e, const QDateTime &start, const QDateTime &recurrenceId, bool repeating) {
            Occurrence o;
            o.allDay = e->allDay();
            if (o.allDay) {
                const qint64 days = qMax<qint64>(0, e->dtStart().date().daysTo(e->dtEnd().date()));
                o.start = dayStart(start.date());
                o.end = dayStart(start.date().addDays(days + 1));
            } else {
                const qint64 secs = qMax<qint64>(0, e->dtStart().secsTo(e->dtEnd()));
                o.start = start.toLocalTime();
                o.end = start.addSecs(secs).toLocalTime();
            }
            // [start, end) against [from, to); an event without length counts at its start
            if (!(o.start < to && (o.end > from || (o.end == o.start && o.start >= from)))) return;
            o.uid = e->uid();
            o.calendarId = cal.id;
            o.recurrenceId = recurrenceId;
            o.title = e->summary();
            o.location = e->location();
            o.notes = e->description();
            o.color = cal.color;
            o.repeating = repeating;
            o.readOnly = readOnly;
            o.reminder = reminderOf(e);
            out << o;
        };

        for (const Event::Ptr &e : events) {
            if (!e->dtStart().isValid()) continue;
            if (e->hasRecurrenceId()) {
                add(e, e->dtStart(), e->recurrenceId(), true);
            } else if (e->recurs()) {
                // an instance that began before the window may reach into it
                const qint64 length = qMax<qint64>(0, e->dtStart().secsTo(e->dtEnd()));
                const QDateTime first = from.addSecs(-length - 86400);
                Recurrence *r = e->recurrence();
                const ushort type = r->recurrenceType();
                QList<QDateTime> times;
                if (type == Recurrence::rMinutely || type == Recurrence::rHourly || type == Recurrence::rOther) {
                    // every minute for ever: only so many of them
                    QDateTime t = r->getNextDateTime(from.addSecs(-length - 1));
                    while (t.isValid() && t < to && times.size() < kMaxInstances) {
                        times << t;
                        t = r->getNextDateTime(t);
                    }
                } else {
                    times = r->timesInInterval(first, to);
                }
                for (const QDateTime &t : std::as_const(times))
                    if (!replaced.contains({e->uid(), t.toMSecsSinceEpoch()})) add(e, t, t, true);
            } else {
                add(e, e->dtStart(), {}, false);
            }
        }
    }
    if (withHolidays) out << holidays(from.date(), to.addMSecs(-1).date());
    std::stable_sort(out.begin(), out.end(), [](const Occurrence &a, const Occurrence &b) {
        if (a.start != b.start) return a.start < b.start;
        if (a.allDay != b.allDay) return a.allDay;
        return a.title.localeAwareCompare(b.title) < 0;
    });
    return out;
}

QList<Occurrence> Store::holidays(const QDate &from, const QDate &to) const
{
    QList<Occurrence> out;
#ifdef HAVE_HOLIDAYS
    if (m_holidayRegion.isEmpty() || !m_holidaysVisible) return out;
    const KHolidays::HolidayRegion region(m_holidayRegion);
    if (!region.isValid()) return out;
    const auto list = region.rawHolidays(from, to);
    for (const KHolidays::Holiday &h : list) {
        // the days off, not every day of remembrance
        if (h.dayType() != KHolidays::Holiday::NonWorkday) continue;
        Occurrence o;
        o.uid = u"holiday-"_s + h.observedStartDate().toString(Qt::ISODate) + u'-' + h.name();
        o.calendarId = kHolidays;
        o.title = h.name();
        o.start = dayStart(h.observedStartDate());
        o.end = dayStart(h.observedEndDate().addDays(1));
        o.allDay = true;
        o.color = kHolidayColor;
        o.readOnly = true;
        o.holiday = true;
        out << o;
    }
#else
    Q_UNUSED(from)
    Q_UNUSED(to)
#endif
    return out;
}

QVariantMap Store::toMap(const Occurrence &o) const
{
    // the day an all-day event ends on, not the midnight after it
    const QDateTime last = o.allDay ? o.end.addDays(-1) : o.end;
    QVariantMap m{{u"key"_s, o.calendarId + u'|' + o.uid + u'|' + idText(o.recurrenceId)},
                  {u"uid"_s, o.uid},
                  {u"calendarId"_s, o.calendarId},
                  {u"recurrenceId"_s, idText(o.recurrenceId)},
                  {u"title"_s, o.title.isEmpty() ? i18n("(No title)") : o.title},
                  {u"location"_s, o.location},
                  {u"notes"_s, o.notes},
                  {u"color"_s, o.color},
                  {u"allDay"_s, o.allDay},
                  {u"startDay"_s, Dates::iso(o.start.date())},
                  {u"startMinute"_s, minuteOf(o.start.time())},
                  {u"endDay"_s, Dates::iso(last.date())},
                  {u"endMinute"_s, minuteOf(o.end.time())},
                  {u"startMs"_s, o.start.toMSecsSinceEpoch()},
                  {u"endMs"_s, o.end.toMSecsSinceEpoch()},
                  {u"repeating"_s, o.repeating},
                  {u"readOnly"_s, o.readOnly},
                  {u"holiday"_s, o.holiday},
                  {u"reminder"_s, o.reminder}};
    QString when;
    if (o.allDay) {
        when = o.end == o.start.addDays(1) ? i18n("All day") : i18nc("from day – to day", "%1 – %2", Dates::instance() ? Dates::instance()->mediumDate(Dates::iso(o.start.date())) : Dates::iso(o.start.date()),
                                                                 Dates::instance() ? Dates::instance()->mediumDate(Dates::iso(last.date())) : Dates::iso(last.date()));
    } else {
        when = Dates::timeRange(o.start, o.end);
    }
    m.insert(u"timeText"_s, when);
    return m;
}

QVariantList Store::days(const QString &from, int count, const QString &search) const
{
    const QDate first = Dates::day(from);
    if (!first.isValid() || count < 1 || count > 400) return {};
    if (m_cacheRevision != m_revision) {
        m_cache.clear();
        m_cacheRevision = m_revision;
    }
    const QString key = from + u'/' + QString::number(count) + u'/' + search;
    const auto cached = m_cache.constFind(key);
    if (cached != m_cache.constEnd()) return *cached;

    QList<Occurrence> all = occurrences(dayStart(first), dayStart(first.addDays(count)));
    if (!search.isEmpty()) all.removeIf([&](const Occurrence &o) { return !matches(o, search); });

    QVariantList out;
    for (int i = 0; i < count; ++i) {
        const QDate day = first.addDays(i);
        const QDateTime begin = dayStart(day), end = dayStart(day.addDays(1));
        QVariantList allDay;
        struct Slot {
            QVariantMap map;
            int top, bottom, col = 0, cols = 1;
        };
        QList<Slot> timed;
        for (const Occurrence &o : std::as_const(all)) {
            const bool inDay = o.start < end && (o.end > begin || (o.end == o.start && o.start >= begin));
            if (!inDay) continue;
            QVariantMap m = toMap(o);
            m.insert(u"continuesBefore"_s, o.start < begin);
            m.insert(u"continuesAfter"_s, o.end > end);
            if (o.allDay) {
                allDay << m;
                continue;
            }
            // minutes on the wall clock: right also on a day of 23 or 25 hours
            Slot s{m, o.start < begin ? 0 : minuteOf(o.start.time()), o.end >= end ? 24 * 60 : minuteOf(o.end.time())};
            timed << s;
        }
        // side by side what overlaps: columns inside each group of overlapping events
        std::stable_sort(timed.begin(), timed.end(), [](const Slot &a, const Slot &b) {
            return a.top != b.top ? a.top < b.top : a.bottom > b.bottom;
        });
        QList<int> ends;   // the end of the last event of each column
        int groupStart = 0, groupEnd = -1;
        auto closeGroup = [&](int upTo) {
            for (int k = groupStart; k < upTo; ++k) timed[k].cols = qMax(1, int(ends.size()));
            ends.clear();
            groupStart = upTo;
        };
        for (int k = 0; k < timed.size(); ++k) {
            Slot &s = timed[k];
            // short events still take the room of a line of text
            const int shownBottom = qMax(s.bottom, s.top + 30);
            if (s.top >= groupEnd) {
                closeGroup(k);
                groupEnd = -1;
            }
            int col = 0;
            while (col < ends.size() && ends.at(col) > s.top) ++col;
            if (col == ends.size()) ends << shownBottom;
            else ends[col] = shownBottom;
            s.col = col;
            groupEnd = qMax(groupEnd, shownBottom);
        }
        closeGroup(timed.size());
        QVariantList timedOut;
        for (Slot &s : timed) {
            s.map.insert(u"top"_s, s.top);
            s.map.insert(u"bottom"_s, s.bottom);
            s.map.insert(u"col"_s, s.col);
            s.map.insert(u"cols"_s, s.cols);
            timedOut << s.map;
        }
        out << QVariantMap{{u"day"_s, Dates::iso(day)}, {u"allDay"_s, allDay}, {u"timed"_s, timedOut}};
    }
    m_cache.insert(key, out);
    return out;
}

QVariantList Store::agenda(const QString &from, int count, const QString &search) const
{
    const QDate first = Dates::day(from);
    if (!first.isValid() || count < 1) return {};
    count = qMin(count, 3660);
    QList<Occurrence> all = occurrences(dayStart(first), dayStart(first.addDays(count)));
    if (!search.isEmpty()) all.removeIf([&](const Occurrence &o) { return !matches(o, search); });
    // by the day each one starts on (or the first day of the window)
    QVariantList out;
    QString currentDay;
    QVariantList current;
    int n = 0;
    auto flush = [&] {
        if (!current.isEmpty()) out << QVariantMap{{u"day"_s, currentDay}, {u"events"_s, current}};
        current.clear();
    };
    for (const Occurrence &o : std::as_const(all)) {
        if (++n > kMaxAgenda) break;
        const QString day = Dates::iso(qMax(o.start.date(), first));
        if (day != currentDay) {
            flush();
            currentDay = day;
        }
        current << toMap(o);
    }
    flush();
    // all-day events sort before the day's timed ones, but one that began
    // earlier and one that begins today may have swapped days: keep days in order
    std::stable_sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(u"day"_s).toString() < b.toMap().value(u"day"_s).toString();
    });
    // the same day twice in a row (after the sort): one entry
    QVariantList merged;
    for (const QVariant &v : std::as_const(out)) {
        QVariantMap m = v.toMap();
        if (!merged.isEmpty() && merged.last().toMap().value(u"day"_s) == m.value(u"day"_s)) {
            QVariantMap last = merged.last().toMap();
            last[u"events"_s] = last.value(u"events"_s).toList() + m.value(u"events"_s).toList();
            merged.last() = last;
        } else {
            merged << m;
        }
    }
    return merged;
}

// ---- one event --------------------------------------------------------------------

Event::Ptr Store::master(const Cal &cal, const QString &uid) const
{
    return cal.data ? cal.data->event(uid) : Event::Ptr();
}

QVariantMap Store::repeatOf(const Event::Ptr &e) const
{
    QVariantMap out = noRepeat();
    if (!e || !e->recurs()) return out;
    Recurrence *r = e->recurrence();
    QString freq = u"custom"_s;
    switch (r->recurrenceType()) {
    case Recurrence::rDaily: freq = u"daily"_s; break;
    case Recurrence::rWeekly: freq = u"weekly"_s; break;
    case Recurrence::rMonthlyDay: freq = u"monthly"_s; break;
    case Recurrence::rYearlyMonth:
    case Recurrence::rYearlyDay: freq = u"yearly"_s; break;
    default: break;
    }
    // a day of the month other than the start's, or several: more than the form can say
    if (freq == u"monthly" && !(r->monthDays().isEmpty() || (r->monthDays().size() == 1 && r->monthDays().first() == e->dtStart().date().day())))
        freq = u"custom"_s;
    if (freq == u"yearly" && r->recurrenceType() == Recurrence::rYearlyDay) freq = u"custom"_s;
    if (!r->rDateTimes().isEmpty() || !r->rDates().isEmpty() || r->rRules().size() != 1) freq = u"custom"_s;
    out[u"freq"_s] = freq;
    out[u"interval"_s] = qMax(1, r->frequency());
    if (freq == u"weekly") {
        const QBitArray days = r->days();
        QVariantList list;
        for (int i = 0; i < 7 && i < days.size(); ++i)
            if (days.testBit(i)) list << i + 1;
        if (list.isEmpty()) list << e->dtStart().toLocalTime().date().dayOfWeek();
        out[u"days"_s] = list;
    }
    if (r->duration() > 0) {
        out[u"ends"_s] = u"count"_s;
        out[u"count"_s] = r->duration();
    } else if (r->duration() == 0) {
        out[u"ends"_s] = u"until"_s;
        out[u"until"_s] = Dates::iso(e->allDay() ? r->endDate() : r->endDateTime().toLocalTime().date());
    }
    return out;
}

QVariantMap Store::event(const QString &calendarId, const QString &uid, const QString &recurrenceId) const
{
    const Cal *cal = find(calendarId);
    if (!cal || !cal->data) return {};
    Event::Ptr series = master(*cal, uid);
    Event::Ptr shown = series;
    QDateTime recId = instanceId(series, recurrenceId);
    if (!series) {
        // an exception whose series is not in the file: an event of its own
        const Event::List all = cal->data->rawEvents();
        for (const Event::Ptr &e : all)
            if (e->uid() == uid && idText(e->recurrenceId()) == recurrenceId) shown = e;
        if (!shown) return {};
        recId = shown->recurrenceId();
    } else if (recId.isValid()) {
        if (const Event::Ptr ex = cal->data->event(uid, recId)) shown = ex;
    }
    Occurrence o;
    o.uid = uid;
    o.calendarId = calendarId;
    o.recurrenceId = recId;
    o.allDay = shown->allDay();
    // the instance's own times: the exception's, or the series' moved to that day
    const bool isException = shown != series;
    const QDateTime start = isException || !recId.isValid() ? shown->dtStart() : recId;
    if (o.allDay) {
        const qint64 days = qMax<qint64>(0, shown->dtStart().date().daysTo(shown->dtEnd().date()));
        o.start = dayStart(start.date());
        o.end = dayStart(start.date().addDays(days + 1));
    } else {
        const qint64 secs = qMax<qint64>(0, shown->dtStart().secsTo(shown->dtEnd()));
        o.start = start.toLocalTime();
        o.end = start.addSecs(secs).toLocalTime();
    }
    o.title = shown->summary();
    o.location = shown->location();
    o.notes = shown->description();
    o.color = cal->color;
    o.repeating = series && series->recurs();
    o.readOnly = !cal->url.isEmpty() || !cal->error.isEmpty();
    o.reminder = reminderOf(shown);
    QVariantMap m = toMap(o);
    m[u"title"_s] = shown->summary();
    m.insert(u"isNew"_s, false);
    m.insert(u"exception"_s, isException && series);
    m.insert(u"repeat"_s, repeatOf(series));
    // shown in local time; kept in its own zone
    const QTimeZone zone = shown->dtStart().timeZone();
    const bool foreign = !o.allDay && shown->dtStart().timeSpec() != Qt::LocalTime && zone.isValid() && zone.id() != QTimeZone::systemTimeZoneId();
    m.insert(u"zone"_s, foreign ? QString::fromUtf8(zone.id()) : QString());
    return m;
}

QVariantMap Store::blank(const QString &day, int startMinute, int endMinute) const
{
    Occurrence o;
    const QDate d = Dates::day(day).isValid() ? Dates::day(day) : QDate::currentDate();
    o.calendarId = writableCalendar();
    o.allDay = startMinute < 0;
    if (o.allDay) {
        o.start = dayStart(d);
        o.end = dayStart(d.addDays(1));
    } else {
        o.start = QDateTime(d, timeOf(startMinute));
        o.end = endMinute > startMinute ? (endMinute >= 24 * 60 ? dayStart(d.addDays(1)) : QDateTime(d, timeOf(endMinute)))
                                        : o.start.addSecs(qMax(5, m_defaultDuration) * 60);
    }
    o.reminder = m_defaultReminder;
    const Cal *cal = find(o.calendarId);
    o.color = cal ? cal->color : kPalette.first();
    QVariantMap m = toMap(o);
    m[u"title"_s] = QString();
    m.insert(u"isNew"_s, true);
    m.insert(u"exception"_s, false);
    m.insert(u"repeat"_s, noRepeat());
    m.insert(u"zone"_s, QString());
    return m;
}

QString Store::repeatText(const QVariantMap &given) const
{
    const QVariantMap r = normalized(given);
    const QString freq = r.value(u"freq"_s).toString();
    const int n = r.value(u"interval"_s).toInt();
    QString text;
    if (freq == u"none") return i18n("Does not repeat");
    if (freq == u"custom") return i18n("Repeats by a rule of its own");
    if (freq == u"daily") text = i18np("Every day", "Every %1 days", n);
    else if (freq == u"monthly") text = i18np("Every month", "Every %1 months", n);
    else if (freq == u"yearly") text = i18np("Every year", "Every %1 years", n);
    else {
        QStringList names;
        const QVariantList days = r.value(u"days"_s).toList();
        for (const QVariant &d : days) names << QLocale().dayName(d.toInt(), QLocale::ShortFormat);
        text = names.isEmpty() ? i18np("Every week", "Every %1 weeks", n)
                               : i18ncp("%2: days of the week, as in Mon, Wed", "Every week on %2", "Every %1 weeks on %2", n, names.join(u", "_s));
    }
    const QString ends = r.value(u"ends"_s).toString();
    if (ends == u"until" && Dates::instance())
        return i18nc("%1: how it repeats, %2: a date", "%1, until %2", text, Dates::instance()->shortDate(r.value(u"until"_s).toString()));
    if (ends == u"count") return i18ncp("%2: how it repeats", "%2, once", "%2, %1 times", r.value(u"count"_s).toInt(), text);
    return text;
}

QString Store::linkify(const QString &text) const
{
    // http, https and mailto only; everything else stays text
    static const QRegularExpression link(u"\\b(?:https?://|mailto:)[^\\s<>\"']+"_s, QRegularExpression::CaseInsensitiveOption);
    QString out;
    qsizetype at = 0;
    auto it = link.globalMatch(text);
    while (it.hasNext()) {
        const auto m = it.next();
        QString url = m.captured(0);
        // a full stop or bracket after an address belongs to the sentence
        while (!url.isEmpty() && u".,;:!?)]}"_s.contains(url.back())) url.chop(1);
        if (url.isEmpty() || !safeLink(url)) continue;
        out += text.mid(at, m.capturedStart(0) - at).toHtmlEscaped();
        out += u"<a href=\""_s + url.toHtmlEscaped() + u"\">"_s + url.toHtmlEscaped() + u"</a>"_s;
        at = m.capturedStart(0) + url.size();
    }
    out += text.mid(at).toHtmlEscaped();
    out.replace(u'\n', u"<br>"_s);
    return out;
}

bool Store::safeLink(const QString &url) const
{
    const QUrl u(url, QUrl::StrictMode);
    const QString scheme = u.scheme().toLower();
    return u.isValid() && (scheme == u"http" || scheme == u"https" || scheme == u"mailto");
}

// ---- changing ---------------------------------------------------------------------

void Store::fill(const Event::Ptr &e, const QVariantMap &data, const QDateTime &start, const QDateTime &end, bool withRepeat) const
{
    e->setSummary(data.value(u"title"_s).toString().trimmed());
    e->setLocation(data.value(u"location"_s).toString().trimmed());
    e->setDescription(data.value(u"notes"_s).toString());
    const bool allDay = data.value(u"allDay"_s).toBool();
    e->setAllDay(allDay);
    e->setDtStart(start);
    e->setDtEnd(end);
    e->clearAlarms();
    const int reminder = data.value(u"reminder"_s, -1).toInt();
    if (reminder >= 0) {
        const Alarm::Ptr a = e->newAlarm();
        a->setDisplayAlarm(e->summary());
        a->setStartOffset(Duration(-reminder * 60));
        a->setEnabled(true);
    }
    e->setLastModified(QDateTime::currentDateTimeUtc());
    if (!withRepeat) return;
    const QVariantMap rep = normalized(data.value(u"repeat"_s).toMap());
    const QString freq = rep.value(u"freq"_s).toString();
    // a rule the form cannot show stays as it is
    if (freq == u"custom") return;
    Recurrence *r = e->recurrence();
    r->clear();
    if (freq == u"none") return;
    const int interval = rep.value(u"interval"_s).toInt();
    const QDate startDay = allDay ? start.date() : start.date();
    if (freq == u"daily") {
        r->setDaily(interval);
    } else if (freq == u"weekly") {
        QBitArray days(7);
        const QVariantList list = rep.value(u"days"_s).toList();
        for (const QVariant &d : list) days.setBit(d.toInt() - 1);
        if (list.isEmpty()) days.setBit(startDay.dayOfWeek() - 1);
        r->setWeekly(interval, days, QLocale().firstDayOfWeek());
    } else if (freq == u"monthly") {
        r->setMonthly(interval);
        r->addMonthlyDate(short(startDay.day()));
    } else if (freq == u"yearly") {
        r->setYearly(interval);
    }
    const QString ends = rep.value(u"ends"_s).toString();
    if (ends == u"count") {
        r->setDuration(rep.value(u"count"_s).toInt());
    } else if (ends == u"until") {
        const QDate until = Dates::day(rep.value(u"until"_s).toString());
        if (until.isValid()) {
            if (allDay) r->setEndDate(until);
            else r->setEndDateTime(QDateTime(until, QTime(23, 59, 59)).toTimeZone(start.timeZone()));
        }
    }
}

QString Store::save(const QVariantMap &data, const QString &scope)
{
    m_lastError.clear();
    const QString calId = data.value(u"calendarId"_s).toString();
    const QString uid = data.value(u"uid"_s).toString();
    const QString fromId = data.value(u"originalCalendarId"_s, calId).toString();
    Cal *target = writable(calId);
    Cal *source = uid.isEmpty() ? target : writable(fromId);
    if (!target || !source) {
        m_lastError = i18n("This calendar cannot be changed.");
        return {};
    }
    const bool allDay = data.value(u"allDay"_s).toBool();
    const QDate startDay = Dates::day(data.value(u"startDay"_s).toString());
    const QDate endDay = Dates::day(data.value(u"endDay"_s).toString());
    if (!startDay.isValid() || !endDay.isValid()) {
        m_lastError = i18n("The date is not valid.");
        return {};
    }
    // local times as the form shows them
    QDateTime start, end;
    if (allDay) {
        start = allDayStamp(startDay);
        end = allDayStamp(endDay);
    } else {
        const int endMinute = data.value(u"endMinute"_s).toInt();
        start = QDateTime(startDay, timeOf(data.value(u"startMinute"_s).toInt()), QTimeZone::systemTimeZone());
        end = endMinute >= 24 * 60 ? QDateTime(endDay.addDays(1), QTime(0, 0), QTimeZone::systemTimeZone())
                                   : QDateTime(endDay, timeOf(endMinute), QTimeZone::systemTimeZone());
    }
    if (end < start) {
        m_lastError = i18n("The event ends before it starts.");
        return {};
    }

    // ---- a new event
    if (uid.isEmpty()) {
        remember(i18n("Add event"), {calId});
        const Event::Ptr e(new Event);
        e->setUid(CalFormat::createUniqueId());
        e->setCreated(QDateTime::currentDateTimeUtc());
        fill(e, data, start, end, true);
        target->data->addEvent(e);
        write(*target);
        touch();
        return e->uid();
    }

    Event::Ptr series = master(*source, uid);
    const QString recText = data.value(u"recurrenceId"_s).toString();
    const QDateTime recId = instanceId(series, recText);
    Event::Ptr exception = series && recId.isValid() ? source->data->event(uid, recId) : Event::Ptr();
    if (!series) {
        // an exception without its series: an event of its own
        const Event::List all = source->data->rawEvents();
        for (const Event::Ptr &e : all)
            if (e->uid() == uid && idText(e->recurrenceId()) == recText) series = e;
        if (!series) {
            m_lastError = i18n("The event is not there any more.");
            return {};
        }
    }
    // the event keeps its own time zone
    if (!allDay && series->dtStart().timeSpec() != Qt::LocalTime && !series->allDay() && series->dtStart().timeZone().isValid()) {
        start = start.toTimeZone(series->dtStart().timeZone());
        end = end.toTimeZone(series->dtStart().timeZone());
    }
    const bool repeating = series->recurs() && recId.isValid();
    const QString mode = repeating ? scope : u"all"_s;
    QStringList touched{fromId};
    if (calId != fromId) touched << calId;
    remember(i18n("Change event"), touched);

    if (mode == u"one") {
        // ---- only this instance: an exception of the series
        Event::Ptr ex = exception;
        if (!ex) {
            ex = Event::Ptr(series->clone());
            ex->clearRecurrence();
            ex->setRecurrenceId(recId);
            source->data->addEvent(ex);
        }
        fill(ex, data, start, end, false);
    } else if (mode == u"following") {
        // ---- this and the following: the series ends before, a new one starts here
        Recurrence *old = series->recurrence();
        const int total = old->duration();
        const int before = total > 0 ? old->durationTo(recId.addSecs(-1)) : 0;
        const QVariantMap oldRule = repeatOf(series);
        const Event::Ptr next(series->clone());
        next->setUid(CalFormat::createUniqueId());
        next->setCreated(QDateTime::currentDateTimeUtc());
        QVariantMap d = data;
        QVariantMap rule = normalized(data.value(u"repeat"_s).toMap());
        // "10 times" was the whole series: the rest is what is left of it
        if (total > 0 && rule.value(u"ends"_s).toString() == u"count" && rule.value(u"count"_s).toInt() == total) rule[u"count"_s] = qMax(1, total - before);
        d[u"repeat"_s] = rule;
        if (rule.value(u"freq"_s).toString() == u"custom" && total > 0) next->recurrence()->setDuration(qMax(1, total - before));
        fill(next, d, start, end, true);
        if (series->allDay()) old->setEndDate(recId.date().addDays(-1));
        else old->setEndDateTime(recId.addSecs(-1));
        // exceptions from here on belong to the new series; they keep their
        // place only when it still has the same instances
        const bool samePlaces = sameShape(oldRule, repeatOf(next)) && next->dtStart() == recId;
        const Incidence::List instances = source->data->instances(series);
        for (const Incidence::Ptr &i : instances) {
            if (i->recurrenceId() < recId) continue;
            const Event::Ptr e = i.staticCast<Event>();
            source->data->deleteEvent(e);
            if (samePlaces) {
                e->setUid(next->uid());
                target->data->addEvent(e);
            }
        }
        target->data->addEvent(next);
        if (target != source) write(*target);
        write(*source);
        touch();
        return next->uid();
    } else {
        // ---- the event, or the whole series: moved by what the shown instance moved
        const Event::Ptr shown = exception ? exception : series;
        const QDateTime shownStart = exception ? exception->dtStart() : (repeating ? recId : series->dtStart());
        const QDateTime seriesStart = series->dtStart();
        QDateTime newStart = start, newEnd = end;
        const bool wasAllDay = series->allDay();
        qint64 dayShift = 0;
        bool timeChanged = false;
        if (repeating) {
            if (allDay) {
                dayShift = shownStart.date().daysTo(start.date());
                const qint64 length = start.date().daysTo(end.date());
                newStart = allDayStamp(seriesStart.date().addDays(dayShift));
                newEnd = allDayStamp(newStart.date().addDays(length));
            } else {
                // on the wall clock of the event's zone, so 09:00 stays 09:00 in summer and winter
                const QTimeZone zone = start.timeZone();
                const QDateTime was = shownStart.toTimeZone(zone), now = start.toTimeZone(zone), first = seriesStart.toTimeZone(zone);
                dayShift = wasAllDay ? shownStart.date().daysTo(now.date()) : was.date().daysTo(now.date());
                timeChanged = wasAllDay || was.time() != now.time();
                newStart = QDateTime((wasAllDay ? seriesStart.date() : first.date()).addDays(dayShift), now.time(), zone);
                newEnd = newStart.addSecs(start.secsTo(end));
            }
        }
        const QVariantMap oldRule = repeatOf(series);
        const QList<QDateTime> exTimes = series->recurrence()->exDateTimes();
        const QList<QDate> exDays = series->recurrence()->exDates();
        Q_UNUSED(shown)
        // where the exceptions are now: the calendar may move them along itself when the series' start changes
        QHash<Incidence *, QDateTime> places;
        if (repeating) {
            const Incidence::List before = source->data->instances(series);
            for (const Incidence::Ptr &i : before) places.insert(i.data(), i->recurrenceId());
        }
        fill(series, data, newStart, newEnd, true);
        if (repeating) {
            const bool sameRule = sameShape(oldRule, repeatOf(series)) || normalized(data.value(u"repeat"_s).toMap()).value(u"freq"_s).toString() == u"custom";
            const bool sameKind = wasAllDay == allDay;
            const Incidence::List instances = source->data->instances(series);
            if (sameRule && sameKind && !timeChanged && dayShift == 0) {
                // nothing moved: excluded dates and exceptions stay where they are
                for (const QDateTime &t : exTimes) series->recurrence()->addExDateTime(t);
                for (const QDate &d : exDays) series->recurrence()->addExDate(d);
            } else if (sameRule && sameKind) {
                // the series moved as a whole: so do its excluded dates and exceptions
                const qint64 secs = seriesStart.secsTo(newStart);
                for (const QDateTime &t : exTimes) series->recurrence()->addExDateTime(t.addSecs(secs));
                for (const QDate &d : exDays) series->recurrence()->addExDate(d.addDays(dayShift));
                QSet<Incidence *> done;
                for (const Incidence::Ptr &i : instances) {
                    // each only once, however often the calendar lists it
                    if (done.contains(i.data())) continue;
                    done.insert(i.data());
                    const Event::Ptr e = i.staticCast<Event>();
                    source->data->deleteEvent(e);
                    const QDateTime was = places.value(i.data(), e->recurrenceId());
                    e->setRecurrenceId(allDay ? allDayStamp(was.date().addDays(dayShift)) : was.addSecs(secs));
                    source->data->addEvent(e);
                }
            } else {
                // other days altogether: the exceptions have no place any more
                for (const Incidence::Ptr &i : instances) source->data->deleteEvent(i.staticCast<Event>());
            }
        }
        if (target != source) {
            const Incidence::List instances = source->data->instances(series);
            for (const Incidence::Ptr &i : instances) {
                source->data->deleteEvent(i.staticCast<Event>());
                target->data->addEvent(i.staticCast<Event>());
            }
            source->data->deleteEvent(series);
            target->data->addEvent(series);
        }
    }
    if (target != source) write(*target);
    write(*source);
    touch();
    return uid;
}

QString Store::move(const QString &calendarId, const QString &uid, const QString &recurrenceId, const QString &start, const QString &end,
                    const QString &scope)
{
    QVariantMap data = event(calendarId, uid, recurrenceId);
    if (data.isEmpty()) return {};
    const QDateTime s = QDateTime::fromString(start, Qt::ISODate), e = QDateTime::fromString(end, Qt::ISODate);
    if (!s.isValid() || !e.isValid()) return {};
    data[u"startDay"_s] = Dates::iso(s.date());
    data[u"startMinute"_s] = minuteOf(s.time());
    // an end at midnight is the end of the day before
    if (!data.value(u"allDay"_s).toBool() && e.time() == QTime(0, 0) && e > s) {
        data[u"endDay"_s] = Dates::iso(e.date().addDays(-1));
        data[u"endMinute"_s] = 24 * 60;
    } else {
        data[u"endDay"_s] = Dates::iso(e.date());
        data[u"endMinute"_s] = minuteOf(e.time());
    }
    const QString saved = save(data, scope);
    if (!saved.isEmpty() && !m_undo.isEmpty()) {
        m_undo.last().text = i18n("Move event");
        Q_EMIT undoChanged();
    }
    return saved;
}

bool Store::remove(const QString &calendarId, const QString &uid, const QString &recurrenceId, const QString &scope)
{
    m_lastError.clear();
    Cal *cal = writable(calendarId);
    if (!cal) {
        m_lastError = i18n("This calendar cannot be changed.");
        return false;
    }
    Event::Ptr series = master(*cal, uid);
    const QDateTime recId = instanceId(series, recurrenceId);
    remember(i18n("Delete event"), {calendarId});
    if (!series) {
        bool found = false;
        const Event::List all = cal->data->rawEvents();
        for (const Event::Ptr &e : all) {
            if (e->uid() != uid || idText(e->recurrenceId()) != recurrenceId) continue;
            cal->data->deleteEvent(e);
            found = true;
        }
        if (!found) {
            m_undo.removeLast();
            Q_EMIT undoChanged();
            return false;
        }
    } else if (series->recurs() && recId.isValid() && scope == u"one") {
        if (const Event::Ptr ex = cal->data->event(uid, recId)) cal->data->deleteEvent(ex);
        if (series->allDay()) series->recurrence()->addExDate(recId.date());
        else series->recurrence()->addExDateTime(recId);
        series->setLastModified(QDateTime::currentDateTimeUtc());
    } else if (series->recurs() && recId.isValid() && scope == u"following") {
        const Incidence::List instances = cal->data->instances(series);
        for (const Incidence::Ptr &i : instances)
            if (i->recurrenceId() >= recId) cal->data->deleteEvent(i.staticCast<Event>());
        if (recId <= series->dtStart()) {
            // from the first one on: all of it
            const Incidence::List rest = cal->data->instances(series);
            for (const Incidence::Ptr &i : rest) cal->data->deleteEvent(i.staticCast<Event>());
            cal->data->deleteEvent(series);
        } else {
            if (series->allDay()) series->recurrence()->setEndDate(recId.date().addDays(-1));
            else series->recurrence()->setEndDateTime(recId.addSecs(-1));
            series->setLastModified(QDateTime::currentDateTimeUtc());
        }
    } else {
        const Incidence::List instances = cal->data->instances(series);
        for (const Incidence::Ptr &i : instances) cal->data->deleteEvent(i.staticCast<Event>());
        cal->data->deleteEvent(series);
    }
    write(*cal);
    touch();
    return true;
}

// ---- import, export, subscriptions ---------------------------------------------------

QString Store::localPath(const QUrl &url) const
{
    return url.isLocalFile() ? url.toLocalFile() : url.toString();
}

void Store::mergeInto(const QString &calendarId, const MemoryCalendar::Ptr &from, const QString &name)
{
    QString id = calendarId;
    if (!writable(id)) {
        id = addCalendar(name, QString());
    } else {
        remember(i18n("Import"), {id});
    }
    Cal *cal = writable(id);
    if (!cal || !from) {
        Q_EMIT imported(id, 0, i18n("This calendar cannot be changed."));
        return;
    }
    int count = 0;
    const Event::List events = from->rawEvents();
    for (const Event::Ptr &e : events) {
        if (!e->dtStart().isValid()) continue;
        // the same event again (same uid and instance): the newer copy replaces it
        if (const Event::Ptr old = cal->data->event(e->uid(), e->recurrenceId())) cal->data->deleteEvent(old);
        cal->data->addEvent(Event::Ptr(e->clone()));
        ++count;
    }
    write(*cal);
    touch(true);
    Q_EMIT imported(id, count, QString());
}

void Store::importFile(const QString &file, const QString &calendarId)
{
    const QString name = pretty(QFileInfo(file).completeBaseName());
    auto done = [this, calendarId, name](const Parsed &p) {
        if (m_mode == Threaded) {
            --m_pending;
            if (m_pending == 0) Q_EMIT loadingChanged();
        }
        if (!p.data) Q_EMIT imported(calendarId, 0, p.error);
        else mergeInto(calendarId, p.data, name);
    };
    if (m_mode != Threaded) {
        done(parseFile(file));
        return;
    }
    ++m_pending;
    if (m_pending == 1) Q_EMIT loadingChanged();
    ::Async::onWorker(this, [file] { return parseFile(file); }, done);
}

bool Store::exportCalendar(const QString &id, const QString &file)
{
    const Cal *cal = find(id);
    if (!cal || !cal->data || file.isEmpty()) return false;
    QByteArray bytes = ICalFormat().toString(cal->data.staticCast<Calendar>()).toUtf8();
    if (bytes.trimmed().isEmpty()) bytes = kEmpty;
    QSaveFile f(file);
    return f.open(QIODevice::WriteOnly) && f.write(bytes) == bytes.size() && f.commit();
}

QString Store::subscribe(const QString &name, const QString &color, const QString &address)
{
    m_lastError.clear();
    QString text = address.trimmed();
    if (text.startsWith(u"webcal://"_s, Qt::CaseInsensitive)) text = u"https://"_s + text.mid(9);
    QUrl url = QUrl::fromUserInput(text);
    const QString scheme = url.scheme().toLower();
    if (!url.isValid() || (scheme != u"http" && scheme != u"https" && scheme != u"file")) {
        m_lastError = i18n("Not an address of a calendar: it has to start with https:// or http://, or be a file.");
        return {};
    }
    Cal c;
    c.name = name.trimmed().isEmpty() ? (url.isLocalFile() ? pretty(QFileInfo(url.toLocalFile()).completeBaseName()) : url.host()) : name.trimmed();
    c.id = freshId(c.name);
    c.color = kPalette.contains(color) ? color : kPalette.at(m_cals.size() % kPalette.size());
    c.url = url.toString();
    m_cals << c;
    writeMeta();
    touch(true);
    fetch(c.id);
    return c.id;
}

void Store::refresh(const QString &id)
{
    const Cal *c = find(id);
    if (c && !c->url.isEmpty()) fetch(id);
}

void Store::fetch(const QString &id)
{
    const Cal *c = find(id);
    if (!c) return;
    const QUrl url(c->url);
    // what arrived: checked, then it replaces the copy in the folder
    auto arrived = [this, id](const QByteArray &bytes, const QString &problem) {
        Cal *cal = find(id);
        if (!cal) return;
        Parsed p;
        if (problem.isEmpty()) p = parseBytes(bytes);
        else p.error = problem;
        if (!p.data) {
            // the old copy stays; only the message changes
            cal->error.clear();
            if (!cal->data) cal->error = p.error;
            cal->loaded = true;
            touch(true);
            Q_EMIT imported(id, 0, p.error);
            return;
        }
        QSaveFile f(path(id));
        if (f.open(QIODevice::WriteOnly) && f.write(bytes) == bytes.size() && f.commit()) {
            const QFileInfo info(path(id));
            p.size = info.size();
            p.modified = info.lastModified();
            cal->loaded = false;
            take(id, p);
            if (m_watcher) m_watcher->addPath(path(id));
        }
        Q_EMIT imported(id, int(p.data->rawEvents().size()), QString());
    };
    if (url.isLocalFile()) {
        QFile f(url.toLocalFile());
        if (QFileInfo(f).size() > kMaxBytes) arrived({}, i18n("The file is larger than %1 MB.", kMaxBytes / 1024 / 1024));
        else if (!f.open(QIODevice::ReadOnly)) arrived({}, i18n("The file cannot be read."));
        else arrived(f.readAll(), QString());
        return;
    }
    if (!m_net) m_net = new QNetworkAccessManager(this);
    QNetworkRequest request(url);
    request.setTransferTimeout(20000);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    request.setRawHeader("Accept", "text/calendar, text/plain;q=0.5");
    QNetworkReply *reply = m_net->get(request);
    connect(reply, &QNetworkReply::downloadProgress, reply, [reply](qint64 received, qint64 total) {
        if (received > kMaxBytes || total > kMaxBytes) reply->abort();
    });
    connect(reply, &QNetworkReply::finished, this, [reply, arrived] {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) arrived({}, i18n("The calendar could not be fetched: %1", reply->errorString()));
        else arrived(reply->readAll(), QString());
    });
}
