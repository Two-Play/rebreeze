/*
    The calendars and their events.

    Storage: one iCalendar file per calendar,
    <data>/rebreeze-calendar/calendars/<id>.ics, read and written with
    KCalendarCore (no Akonadi, no account). Name, colour and visibility of
    each calendar are kept beside them in calendars.json. A file another
    program puts there becomes a calendar; a file another program changes
    is read again. A subscription is a calendar whose file is a copy of an
    address (http, https or a local file) and is never written by hand.

    - Files are parsed in a worker thread (Async), so a broken or huge
      file never freezes the window; a file that cannot be read is shown
      with its error and is never written over.
    - Every write goes to a temporary file that replaces the old one.
    - Repeating events are expanded by KCalendarCore, in the event's own
      time zone: 09:00 every week stays 09:00 across a change of the clocks.
    - Editing or deleting one instance of a series writes an exception
      (RECURRENCE-ID) or an excluded date; "this and following" splits
      the series; "all" changes the series itself.
    - Each change can be undone (the calendar's file as it was before).

    Days are "yyyy-MM-dd" and times minutes since midnight, local time
    (see dates.h).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KCalendarCore/Event>
#include <KCalendarCore/MemoryCalendar>

#include <QDateTime>
#include <QHash>
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

class QFileSystemWatcher;
class QNetworkAccessManager;

// one event on one day or stretch of time: a single event, or one
// instance of a series
struct Occurrence {
    QString uid;
    QString calendarId;
    // the instance's original start in a series (also for an exception)
    QDateTime recurrenceId;
    QDateTime start;
    // exclusive; all-day events end at midnight after their last day
    QDateTime end;
    bool allDay = false;
    QString title, location, notes, color;
    bool repeating = false;
    bool readOnly = false;
    bool holiday = false;
    // minutes before the start, -1: none
    int reminder = -1;
};

class Store : public QObject
{
    Q_OBJECT
    // goes up with every change of what the views show: bind to it
    Q_PROPERTY(int revision READ revision NOTIFY changed)
    // [{id, name, color, visible, readOnly, subscription, url, error, count, loading}]
    Q_PROPERTY(QVariantList calendars READ calendars NOTIFY calendarsChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY undoChanged)
    Q_PROPERTY(QString undoText READ undoText NOTIFY undoChanged)
    // the colours a calendar can have
    Q_PROPERTY(QStringList palette READ palette CONSTANT)
    Q_PROPERTY(bool holidaysAvailable READ holidaysAvailable CONSTANT)
    // [{code, name}] of the regions KHolidays knows
    Q_PROPERTY(QVariantList holidayRegions READ holidayRegions CONSTANT)
    Q_PROPERTY(QString folder READ folder CONSTANT)
    // "" for none; shown as a calendar of its own ("holidays") that can be hidden
    Q_PROPERTY(QString holidayRegion READ holidayRegion WRITE setHolidayRegion NOTIFY calendarsChanged)
    // what a new event starts with (the settings)
    Q_PROPERTY(int defaultReminder MEMBER m_defaultReminder)
    Q_PROPERTY(int defaultDuration MEMBER m_defaultDuration)
    Q_PROPERTY(QString defaultCalendar MEMBER m_defaultCalendar)

public:
    enum Mode {
        Threaded, // files are parsed in a worker thread (the app)
        Blocking, // … in the caller's (unit tests)
        ReadOnly, // … in the caller's, and nothing is ever written (--events)
    };
    // folder: where the calendars are; empty: the data folder of the user
    explicit Store(Mode mode = Threaded, const QString &folder = QString(), QObject *parent = nullptr);
    ~Store() override;

    int revision() const { return m_revision; }
    QVariantList calendars() const;
    bool loading() const { return m_pending > 0; }
    bool canUndo() const { return !m_undo.isEmpty(); }
    QString undoText() const { return m_undo.isEmpty() ? QString() : m_undo.last().text; }
    QStringList palette() const;
    bool holidaysAvailable() const;
    QVariantList holidayRegions() const;
    QString folder() const { return m_folder; }
    QString holidayRegion() const { return m_holidayRegion; }
    void setHolidayRegion(const QString &code);
    // a first calendar when there is none at all (the app, not --events)
    void ensureDefault();

    // reads the folder (again): new, changed and removed files
    Q_INVOKABLE void reload();

    // ---- what the views show ---------------------------------------------------------
    // the days from `from`, `count` of them: [{day, allDay: [occurrence…],
    // timed: [occurrence… with top, bottom (minutes of that day), col, cols]}];
    // with a search text only what matches (title, place, notes)
    Q_INVOKABLE QVariantList days(const QString &from, int count, const QString &search = QString()) const;
    // only the days that have events, for the agenda
    Q_INVOKABLE QVariantList agenda(const QString &from, int count, const QString &search = QString()) const;
    // everything needed to edit an event (or one instance of a series)
    Q_INVOKABLE QVariantMap event(const QString &calendarId, const QString &uid, const QString &recurrenceId = QString()) const;
    // an empty event on that day (minute < 0: all day) with the defaults
    Q_INVOKABLE QVariantMap blank(const QString &day, int startMinute = -1, int endMinute = -1) const;
    // a one-line text of a repetition: "Every week on Mon, Wed until 31/01/2027"
    Q_INVOKABLE QString repeatText(const QVariantMap &repeat) const;
    // notes as rich text: escaped, with links for http, https and mailto only
    Q_INVOKABLE QString linkify(const QString &text) const;
    Q_INVOKABLE bool safeLink(const QString &url) const;

    // ---- changes ---------------------------------------------------------------------
    // scope for a series: "one", "following" or "all". Returns the event's uid,
    // empty when nothing was saved (lastError says why)
    Q_INVOKABLE QString save(const QVariantMap &data, const QString &scope = QStringLiteral("all"));
    // moves or resizes: new start and end as "yyyy-MM-ddTHH:mm"
    Q_INVOKABLE QString move(const QString &calendarId, const QString &uid, const QString &recurrenceId, const QString &start, const QString &end,
                             const QString &scope = QStringLiteral("all"));
    Q_INVOKABLE bool remove(const QString &calendarId, const QString &uid, const QString &recurrenceId = QString(),
                            const QString &scope = QStringLiteral("all"));
    Q_INVOKABLE void undo();
    Q_INVOKABLE QString lastError() const { return m_lastError; }

    // ---- calendars -------------------------------------------------------------------
    Q_INVOKABLE QString addCalendar(const QString &name, const QString &color);
    Q_INVOKABLE void updateCalendar(const QString &id, const QString &name, const QString &color);
    Q_INVOKABLE void setVisible(const QString &id, bool visible);
    Q_INVOKABLE bool removeCalendar(const QString &id);
    // the calendar new events go to: the chosen one if it can be written, else the first that can
    Q_INVOKABLE QString writableCalendar(const QString &preferred = QString()) const;
    // a calendar that follows an address; read at once, then every few hours
    Q_INVOKABLE QString subscribe(const QString &name, const QString &color, const QString &url);
    Q_INVOKABLE void refresh(const QString &id);
    // the events of a file into a calendar (empty id: a new calendar named after the file)
    Q_INVOKABLE void importFile(const QString &path, const QString &calendarId = QString());
    Q_INVOKABLE bool exportCalendar(const QString &id, const QString &path);
    Q_INVOKABLE QString localPath(const QUrl &url) const;

    // ---- for the reminders and the command line ----------------------------------------
    // the visible events that overlap [from, to), sorted by start
    QList<Occurrence> occurrences(const QDateTime &from, const QDateTime &to, bool withHolidays = true) const;
    QVariantMap toMap(const Occurrence &o) const;
    // tests: wait until nothing is being read any more
    bool waitLoaded(int ms = 10000);

Q_SIGNALS:
    void changed();
    void calendarsChanged();
    void loadingChanged();
    void undoChanged();
    // an import or a subscription is done: empty text when it went well
    void imported(const QString &calendarId, int count, const QString &error);

private:
    struct Cal {
        QString id, name, color, url, error;
        bool visible = true;
        bool loaded = false;
        // read from the folder and not written by this session yet: a copy is kept before the first write
        bool untouched = false;
        // what the file looked like when it was last read or written
        qint64 size = -1;
        QDateTime modified;
        QByteArray hash;
        KCalendarCore::MemoryCalendar::Ptr data;
    };
    struct Snapshot {
        QString id;
        bool existed = false;
        QByteArray ics;
        QVariantMap meta;
    };
    struct Undo {
        QString text;
        QList<Snapshot> before;
    };
    struct Parsed {
        KCalendarCore::MemoryCalendar::Ptr data;
        QString error;
        QByteArray hash;
        qint64 size = -1;
        QDateTime modified;
    };

    static Parsed parseFile(const QString &path);
    static Parsed parseBytes(const QByteArray &bytes);
    void read(const QString &id);
    void take(const QString &id, const Parsed &parsed);
    void scan();
    Cal *find(const QString &id);
    const Cal *find(const QString &id) const;
    Cal *writable(const QString &id);
    QString path(const QString &id) const { return m_folder + u'/' + id + QStringLiteral(".ics"); }
    QString freshId(const QString &name) const;
    bool write(Cal &cal);
    void writeMeta();
    void readMeta();
    void remember(const QString &text, const QStringList &ids);
    void touch(bool calendarsToo = false);
    void fetch(const QString &id);
    void mergeInto(const QString &calendarId, const KCalendarCore::MemoryCalendar::Ptr &from, const QString &name);

    KCalendarCore::Event::Ptr master(const Cal &cal, const QString &uid) const;
    void fill(const KCalendarCore::Event::Ptr &e, const QVariantMap &data, const QDateTime &start, const QDateTime &end, bool withRepeat) const;
    QVariantMap repeatOf(const KCalendarCore::Event::Ptr &e) const;
    QList<Occurrence> holidays(const QDate &from, const QDate &to) const;

    Mode m_mode;
    QString m_holidayRegion;
    bool m_holidaysVisible = true;
    bool m_metaRead = false;
    int m_defaultReminder = 15;
    int m_defaultDuration = 60;
    QString m_defaultCalendar;
    QString m_folder;
    QList<Cal> m_cals;
    int m_revision = 0;
    int m_pending = 0;
    QList<Undo> m_undo;
    QString m_lastError;
    QFileSystemWatcher *m_watcher = nullptr;
    QTimer m_rescan;
    QTimer m_refresh;
    QNetworkAccessManager *m_net = nullptr;
    mutable QHash<QString, QVariantList> m_cache;
    mutable int m_cacheRevision = -1;
};
