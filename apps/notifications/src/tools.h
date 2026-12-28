/*
    Sending notifications over D-Bus like any app does: for --demo (a few
    samples to see the look) and for the tests, which also watch the
    service's signals and take pictures of the popups.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QColor>
#include <QObject>
#include <QVariantMap>

class Tools : public QObject
{
    Q_OBJECT
    // what the service last told the apps
    Q_PROPERTY(uint lastClosed MEMBER m_lastClosed NOTIFY signalled)
    Q_PROPERTY(uint lastReason MEMBER m_lastReason NOTIFY signalled)
    Q_PROPERTY(uint lastActionId MEMBER m_lastActionId NOTIFY signalled)
    Q_PROPERTY(QString lastAction MEMBER m_lastAction NOTIFY signalled)
    Q_PROPERTY(uint lastReplyId MEMBER m_lastReplyId NOTIFY signalled)
    Q_PROPERTY(QString lastReply MEMBER m_lastReply NOTIFY signalled)
public:
    explicit Tools(QObject *parent = nullptr);

    // Notify on the session bus; the id, or 0
    Q_INVOKABLE uint notify(const QString &appName, const QString &appIcon, const QString &summary, const QString &body,
                            const QStringList &actions = {}, const QVariantMap &hints = {}, int timeout = -1, uint replacesId = 0);
    // the same with a picture as image-data (a gradient in two colours)
    Q_INVOKABLE uint notifyWithImage(const QString &appName, const QString &summary, const QString &body, const QColor &from, const QColor &to);
    // image-data with wrong numbers (tests): the service must ignore the picture
    Q_INVOKABLE uint notifyWithBadImage(int width, int height, int stride, int pixelBytes);
    Q_INVOKABLE void close(uint id);
    Q_INVOKABLE QStringList capabilities();
    Q_INVOKABLE QString serverName();
    // every visible window as <folder>/<prefix>-<n>.png; how many
    Q_INVOKABLE int grabWindows(const QString &folder, const QString &prefix);
    // the geometry of the visible windows (tests)
    Q_INVOKABLE QVariantList windows();
    // holds the service name like Plasma does (no takeover allowed), and
    // lets it go again (tests)
    Q_INVOKABLE bool occupy();
    // tries to take the name from the running service, as plasmashell does at its start
    Q_INVOKABLE bool takeOver();
    // an app asks for quiet, and ends it (Plasma's Inhibit extension)
    Q_INVOKABLE uint inhibit(const QString &desktopEntry, const QString &reason);
    Q_INVOKABLE void uninhibit(uint cookie);
    Q_INVOKABLE void vacate();
    // moves the pointer to a place in a window, as the mouse would (tests)
    Q_INVOKABLE void hover(QObject *window, qreal x, qreal y);
    // a top-level window by its objectName
    Q_INVOKABLE QObject *window(const QString &objectName);

    // a few samples (--demo)
    static void demo();

Q_SIGNALS:
    void signalled();

private Q_SLOTS:
    void onClosed(uint id, uint reason);
    void onAction(uint id, const QString &key);
    void onReplied(uint id, const QString &text);

private:
    uint m_lastClosed = 0;
    uint m_lastReason = 0;
    uint m_lastActionId = 0;
    QString m_lastAction;
    uint m_lastReplyId = 0;
    QString m_lastReply;
};
