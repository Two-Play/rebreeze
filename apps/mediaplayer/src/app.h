/*
    The window's link to the outside: a second start hands its files to the
    open player (org.kde.rebreeze.mediaplayer, activate/open), and the
    tools of the tests.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QPointF>
#include <QSet>
#include <QStringList>
#include <QVariant>

class QWindow;

class Instance : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.rebreeze.MediaPlayer")
    // the files of the command line of the first start
    Q_PROPERTY(QStringList startUrls MEMBER m_startUrls CONSTANT)
public:
    using QObject::QObject;
    QStringList m_startUrls;

    // brings the window to the front (with the activation token of a launch)
    Q_INVOKABLE void raise(QWindow *window);

public Q_SLOTS:
    Q_SCRIPTABLE void activate(const QString &token);
    Q_SCRIPTABLE void open(const QStringList &urls, const QString &token);

Q_SIGNALS:
    void activateRequested();
    void openRequested(const QStringList &urls);

private:
    QString m_token;
};

// no screen saver or screen lock while a video plays
// (org.freedesktop.ScreenSaver Inhibit / UnInhibit)
class ScreenSaver : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool inhibit READ inhibit WRITE setInhibit NOTIFY inhibitChanged)
public:
    using QObject::QObject;
    ~ScreenSaver() override;
    bool inhibit() const { return m_inhibit; }
    void setInhibit(bool on);

Q_SIGNALS:
    void inhibitChanged();

private:
    bool m_inhibit = false;
    // the cookie of the running inhibition, 0: none (or the answer is awaited)
    quint32 m_cookie = 0;
    // switched off before the cookie came
    bool m_releaseAtOnce = false;
};

#ifdef REBREEZE_TEST_HOOKS
// development only
class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool grab(QWindow *window, const QString &path);
    // a picture of the window: how many pixels in the given rectangle
    // differ clearly from black (a video that shows)
    Q_INVOKABLE qreal brightShare(QWindow *window, qreal x, qreal y, qreal w, qreal h);
    Q_INVOKABLE QString configFile(const QString &name) const;
    // files dropped on the window at the point (drag and drop from Files)
    Q_INVOKABLE bool drop(QWindow *window, const QPointF &at, const QStringList &urls);
    // a property / method of another D-Bus service on the session bus
    Q_INVOKABLE QVariant dbusProperty(const QString &service, const QString &path, const QString &interface, const QString &name);
    Q_INVOKABLE bool dbusCall(const QString &service, const QString &path, const QString &interface, const QString &method,
                              const QVariantList &args = {});
    Q_INVOKABLE bool dbusSetProperty(const QString &service, const QString &path, const QString &interface, const QString &name,
                                     const QVariant &value);
    Q_INVOKABLE QStringList dbusNames();
    // a stand-in for the session's screen saver service on the (private) bus,
    // counting who inhibits it
    Q_INVOKABLE bool fakeScreenSaver();
    Q_INVOKABLE int screenSaverInhibitors() const;
    // `count` small files "<n>.png" with rising times in a new folder in the cache folder; its path
    Q_INVOKABLE QString makeCoverFiles(int count);
    // the playing state as the MPRIS metadata has it (title, artist, artUrl)
    Q_INVOKABLE QVariantMap mprisMetadata(const QString &service);
};
#endif

#ifdef REBREEZE_TEST_HOOKS
// the stand-in for org.freedesktop.ScreenSaver (tests)
class FakeScreenSaver : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.ScreenSaver")
public:
    using QObject::QObject;
    QSet<quint32> cookies;
    quint32 last = 100;
public Q_SLOTS:
    Q_SCRIPTABLE quint32 Inhibit(const QString &, const QString &) { cookies.insert(++last); return last; }
    Q_SCRIPTABLE void UnInhibit(quint32 cookie) { cookies.remove(cookie); }
};
#endif
