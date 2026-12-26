/*
    The notification service of ReBreeze: it takes over
    org.freedesktop.Notifications (the Desktop Notifications Specification
    1.2, as KDE, GNOME and every toolkit use it) and keeps the notifications
    shown right now in a list model for the QML popups.

      Notify, CloseNotification, GetCapabilities, GetServerInformation
      NotificationClosed(id, reason), ActionInvoked(id, key),
      ActivationToken(id, token)

    Plasma's own service must not hold the name: the service starts before
    plasmashell (notifications.sh install), or --replace waits for it.

    A popup whose time ends goes into the history (the notification centre
    behind the tray icon) and stays open there, its actions still usable,
    unless the app gave it a time of its own or marked it transient. Do not
    disturb is Plasma's setting (plasmanotifyrc, [DoNotDisturb] Until, the
    quick settings tile switches it), and apps can ask for quiet with
    Inhibit (Plasma's extension of the specification): then only critical
    notifications pop up, the others go straight into the history.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KConfigWatcher>

#include <QAbstractListModel>
#include <QDateTime>
#include <QDBusContext>
#include <QHash>
#include <QImage>
#include <QObject>
#include <QQuickImageProvider>
#include <QVariantList>
#include <QVariantMap>

class QWindow;

struct Notification {
    uint id = 0;
    QString appName;
    QString appIcon;      // the app's icon (theme name or file)
    QString summary;
    QString body;         // already safe rich text for QML
    QVariantList actions; // [{ id, text }] without "default"
    bool hasDefault = false;
    QString image;        // image://notification/…, file:// or a theme name
    int urgency = 1;      // 0 low, 1 normal, 2 critical
    int timeout = 0;      // ms, 0 = stays until closed
    QString desktopEntry;
    bool resident = false;
    bool transient = false;
    int progress = -1;    // hint "value", 0 … 100
    QDateTime time;
    int serial = 0;       // changes on every replace (popups restart their time)
    bool explicitTimeout = false; // the app chose the time: it expires
    bool read = false;    // seen in the notification centre
    // KDE's inline reply (action "inline-reply"): the label of its button,
    // the hint in its field
    bool canReply = false;
    QString replyLabel;
    QString replyPlaceholder;
};

// the data of a notification for QML (the roles of both lists)
QVariant notificationData(const Notification &n, int role);
QHash<int, QByteArray> notificationRoles();

// the notifications that left their popup but are not closed: the history
// of the notification centre, newest first, grouped by app (the app with
// the newest notification on top)
class NotificationList : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)

public:
    using QAbstractListModel::QAbstractListModel;
    int rowCount(const QModelIndex &parent = {}) const override { return parent.isValid() ? 0 : m_items.size(); }
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override { return notificationRoles(); }

    const QList<Notification> &items() const { return m_items; }
    int rowOf(uint id) const;
    void add(const Notification &n);
    void replace(int row, const Notification &n);
    Notification take(int row);
    void markRead();
    // how many notifications an app has here (the group's header)
    Q_INVOKABLE int groupSize(const QString &appName) const;
    // the apps in here, in the order of their groups
    Q_INVOKABLE QStringList apps() const;

Q_SIGNALS:
    void countChanged();

private:
    void groupsChanged();
    QList<Notification> m_items;
};

class Server : public QAbstractListModel, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.Notifications")
    // the name is ours (false: another service has it)
    Q_PROPERTY(bool registered READ registered NOTIFY registeredChanged)
    // in the bus's queue for the name: it comes when the holder lets it go
    Q_PROPERTY(bool waiting READ waiting NOTIFY registeredChanged)
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)
    // waiting for room
    Q_PROPERTY(int queued READ queued NOTIFY countChanged)
    // the notification centre's list, and how many in it are not seen yet
    Q_PROPERTY(NotificationList *history READ history CONSTANT)
    Q_PROPERTY(int unread READ unread NOTIFY unreadChanged)
    // Plasma's "do not disturb"
    Q_PROPERTY(bool doNotDisturb READ doNotDisturb WRITE setDoNotDisturb NOTIFY quietChanged)
    // an app asked for quiet (Inhibit, e.g. a video in full screen)
    Q_PROPERTY(bool inhibitedByApps READ inhibitedByApps NOTIFY quietChanged)
    // either: only critical notifications pop up
    Q_PROPERTY(bool quiet READ quiet NOTIFY quietChanged)
    // the extension of Plasma's server (org.freedesktop.Notifications)
    Q_PROPERTY(bool Inhibited READ quiet NOTIFY quietChanged SCRIPTABLE true)
    // when do not disturb ends by itself (invalid: until it is turned off)
    Q_PROPERTY(QDateTime doNotDisturbUntil READ doNotDisturbUntil NOTIFY quietChanged)
    // quiet hours: every day from … to … (minutes of the day; over midnight
    // when from is later than to)
    Q_PROPERTY(bool scheduleEnabled READ scheduleEnabled WRITE setScheduleEnabled NOTIFY scheduleChanged)
    Q_PROPERTY(int scheduleFrom READ scheduleFrom WRITE setScheduleFrom NOTIFY scheduleChanged)
    Q_PROPERTY(int scheduleTo READ scheduleTo WRITE setScheduleTo NOTIFY scheduleChanged)
    // the quiet hours are running now
    Q_PROPERTY(bool scheduledQuiet READ scheduledQuiet NOTIFY quietChanged)
    // apps whose notifications never pop up (they go to the history, seen)
    Q_PROPERTY(QStringList mutedApps READ mutedApps NOTIFY mutedAppsChanged)

public:
    enum Roles {
        IdRole = Qt::UserRole + 1,
        AppNameRole,
        AppIconRole,
        SummaryRole,
        BodyRole,
        ActionsRole,
        HasDefaultRole,
        ImageRole,
        UrgencyRole,
        TimeoutRole,
        ProgressRole,
        TimeRole,
        SerialRole,
        ResidentRole,
        ReadRole,
        CanReplyRole,
        ReplyLabelRole,
        ReplyPlaceholderRole,
        // popups: how many more of this app wait for a place (on its newest popup)
        MoreRole,
        // history: the place in the app's group, and the group's size
        GroupIndexRole,
        GroupSizeRole,
    };
    enum CloseReason { Expired = 1, Dismissed = 2, ClosedByCall = 3, Undefined = 4 };

    explicit Server(QObject *parent = nullptr);

    // takes the bus name; replace: also from a service that allows it
    // false only if the name is taken and this one is not waiting for it
    Q_INVOKABLE bool registerOn(bool replace);
    bool registered() const { return m_registered; }
    bool waiting() const { return m_waiting; }
    // gives the name back (tests)
    Q_INVOKABLE void releaseName();

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;
    int queued() const { return m_queue.size(); }

    QImage image(const QString &key) const { return m_images.value(key); }

    NotificationList *history() { return &m_history; }
    int unread() const;
    bool doNotDisturb() const { return m_dnd; }
    void setDoNotDisturb(bool on);
    bool inhibitedByApps() const { return !m_inhibitions.isEmpty(); }
    bool quiet() const { return m_dnd || inhibitedByApps() || m_scheduled; }
    QDateTime doNotDisturbUntil() const { return m_dndUntil; }
    // on for so many minutes (0: until it is turned off)
    Q_INVOKABLE void setDoNotDisturbFor(int minutes);
    bool scheduleEnabled() const { return m_scheduleEnabled; }
    void setScheduleEnabled(bool on);
    int scheduleFrom() const { return m_scheduleFrom; }
    void setScheduleFrom(int minutes);
    int scheduleTo() const { return m_scheduleTo; }
    void setScheduleTo(int minutes);
    bool scheduledQuiet() const { return m_scheduled; }
    QStringList mutedApps() const { return m_muted; }
    Q_INVOKABLE bool isMuted(const QString &appName) const { return m_muted.contains(appName); }
    Q_INVOKABLE void setMuted(const QString &appName, bool muted);

    // the notification centre was opened: all seen
    Q_INVOKABLE void markRead();
    // closes every notification in the history (of one app)
    // the notifications of one app (its name exactly, also an empty one)
    Q_INVOKABLE void clearHistory(const QString &appName);
    Q_INVOKABLE void clearAll();

    // from the popups
    // a link of a body: only http, https and mailto are opened
    Q_INVOKABLE void openLink(const QString &link);
    Q_INVOKABLE void expire(uint id);
    Q_INVOKABLE void dismiss(uint id);
    // every popup away at once: as if their time were over (they stay in
    // the notification centre), the waiting ones too
    Q_INVOKABLE void hidePopups() { hidePopups({}, true); }
    // the same for one app (its "+3 more" opens the notification centre)
    Q_INVOKABLE void hidePopupsOf(const QString &appName) { hidePopups(appName, false); }
    // the text typed into a popup's reply field (KDE's inline reply)
    Q_INVOKABLE void reply(uint id, const QString &text);
    // the user picked an action ("default" for a click on the popup);
    // window: the popup, for an activation token
    Q_INVOKABLE void invoke(uint id, const QString &action, QWindow *window = nullptr);

    // ---- org.freedesktop.Notifications ------------------------------------
public Q_SLOTS:
    Q_SCRIPTABLE uint Notify(const QString &appName, uint replacesId, const QString &appIcon, const QString &summary, const QString &body,
                             const QStringList &actions, const QVariantMap &hints, int expireTimeout);
    Q_SCRIPTABLE void CloseNotification(uint id);
    Q_SCRIPTABLE QStringList GetCapabilities() const;
    Q_SCRIPTABLE QString GetServerInformation(QString &vendor, QString &version, QString &specVersion) const;
    // Plasma's extension: quiet while an app needs it
    Q_SCRIPTABLE uint Inhibit(const QString &desktopEntry, const QString &reason, const QVariantMap &hints);
    Q_SCRIPTABLE void UnInhibit(uint cookie);

Q_SIGNALS:
    Q_SCRIPTABLE void NotificationClosed(uint id, uint reason);
    Q_SCRIPTABLE void ActionInvoked(uint id, const QString &actionKey);
    Q_SCRIPTABLE void ActivationToken(uint id, const QString &activationToken);
    // KDE's extension (capability "inline-reply")
    Q_SCRIPTABLE void NotificationReplied(uint id, const QString &text);

    void registeredChanged();
    void countChanged();
    void unreadChanged();
    void quietChanged();
    void scheduleChanged();
    void mutedAppsChanged();

private:
    void readOwnSettings();
    void updateSchedule();
    void moreChanged();
    void hidePopups(const QString &appName, bool all);
    int waitingOf(const QString &appName) const;
    void close(uint id, uint reason);
    void toHistory(const Notification &n);
    void readDoNotDisturb();
    void fillQueue();
    int rowOf(uint id) const;
    static QString safeBody(const QString &body);
    static QString safeIcon(const QString &icon);
    QString imageFrom(uint id, const QVariantMap &hints);

    QList<Notification> m_shown;
    QList<Notification> m_queue;
    NotificationList m_history;
    bool m_dnd = false;
    QDateTime m_dndUntil;
    bool m_scheduleEnabled = false;
    int m_scheduleFrom = 22 * 60;
    int m_scheduleTo = 7 * 60;
    bool m_scheduled = false;
    QStringList m_muted;
    QHash<uint, QString> m_inhibitions; // cookie → app
    uint m_nextCookie = 1;
    KConfigWatcher::Ptr m_watcher;
    QHash<QString, QImage> m_images;
    uint m_nextId = 1;
    int m_serial = 0;
    int m_maxShown = 4;
    bool m_registered = false;
    bool m_waiting = false;
    bool m_watching = false;
};

// image://notification/<key>: pictures sent as image-data
class NotificationImages : public QQuickImageProvider
{
public:
    explicit NotificationImages(Server *server)
        : QQuickImageProvider(QQuickImageProvider::Image)
        , m_server(server)
    {
    }
    QImage requestImage(const QString &id, QSize *size, const QSize &requested) override;

private:
    Server *m_server;
};
