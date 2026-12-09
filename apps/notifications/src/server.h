/*
    The notification service of ReBreeze: it takes over
    org.freedesktop.Notifications (the Desktop Notifications Specification
    1.2, as KDE, GNOME and every toolkit use it) and keeps the notifications
    shown right now in a list model for the QML popups.

      Notify, CloseNotification, GetCapabilities, GetServerInformation
      NotificationClosed(id, reason), ActionInvoked(id, key),
      ActivationToken(id, token)

    Plasma's own service must not hold the name: the service starts before
    plasmashell (notifications.sh install), or --replace takes the name
    over from a service that allows it.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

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
    QString category;
    QDateTime time;
    int serial = 0;       // changes on every replace (popups restart their time)
};

class Server : public QAbstractListModel, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.Notifications")
    // the name is ours (false: another service has it)
    Q_PROPERTY(bool registered READ registered NOTIFY registeredChanged)
    // in the bus's queue for the name: it comes when the holder lets it go
    Q_PROPERTY(bool waiting READ waiting NOTIFY registeredChanged)
    // popups at most at once; the others wait
    Q_PROPERTY(int maxShown MEMBER m_maxShown NOTIFY layoutChanged)
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)
    // waiting for room
    Q_PROPERTY(int queued READ queued NOTIFY countChanged)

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

    // from the popups
    Q_INVOKABLE void expire(uint id);
    Q_INVOKABLE void dismiss(uint id);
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

Q_SIGNALS:
    Q_SCRIPTABLE void NotificationClosed(uint id, uint reason);
    Q_SCRIPTABLE void ActionInvoked(uint id, const QString &actionKey);
    Q_SCRIPTABLE void ActivationToken(uint id, const QString &activationToken);

    void registeredChanged();
    void layoutChanged();
    void countChanged();

private:
    void close(uint id, uint reason);
    void fillQueue();
    int rowOf(uint id) const;
    static QString safeBody(const QString &body);
    QString imageFrom(uint id, const QVariantMap &hints);

    QList<Notification> m_shown;
    QList<Notification> m_queue;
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
