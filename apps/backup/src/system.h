/*
    What the backup app needs from the desktop:

    - notifications (org.freedesktop.Notifications): a failed backup, a
      backup that is too old; never starts a notification server
    - whether the computer runs on battery (UPower) and whether the
      network is metered (NetworkManager); in the tests set by the test
    - the drives that come and go (Solid, over UDisks2); in the tests a
      list of fake drives in the scratch folder, never the real ones
    - the colour theme of the window

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QDateTime>
#include <QObject>
#include <QVariantList>

class QWindow;

class System : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool onBattery READ onBattery WRITE setOnBattery NOTIFY powerChanged)
    Q_PROPERTY(bool metered READ metered WRITE setMetered NOTIFY powerChanged)
    // what was sent as notifications: {summary, body, urgency, time}
    Q_PROPERTY(QVariantList sent READ sent NOTIFY sentChanged)
    // the background part is installed (backup.sh install)
    Q_PROPERTY(bool backgroundInstalled READ backgroundInstalled CONSTANT)
    Q_PROPERTY(bool test READ test CONSTANT)

public:
    explicit System(QObject *parent = nullptr);
    static System *instance();

    bool onBattery() const;
    void setOnBattery(bool v);
    bool metered() const;
    void setMetered(bool v);
    QVariantList sent() const { return m_sent; }
    bool backgroundInstalled() const;
    bool test() const;

    // urgency: 0 low, 1 normal, 2 critical
    Q_INVOKABLE void notify(const QString &summary, const QString &body, const QString &icon, int urgency);
    Q_INVOKABLE void applyTheme(const QString &theme);
    Q_INVOKABLE void activate(QWindow *window);
    Q_INVOKABLE void openFolder(const QString &path);

Q_SIGNALS:
    void powerChanged();
    void sentChanged();

private:
    bool m_fakeBattery = false;
    bool m_fakeMetered = false;
    QVariantList m_sent;
};

class Drives : public QObject
{
    Q_OBJECT
    // {uuid, name, path (mount point, empty when not mounted), size, free}
    Q_PROPERTY(QVariantList list READ list NOTIFY changed)

public:
    explicit Drives(QObject *parent = nullptr);

    QVariantList list() const;
    // the mount point of a drive; mounts it if it is plugged in but not
    // mounted (waits up to 30 s). Empty if it is not there.
    QString mountPath(const QString &uuid, bool mount);
    Q_INVOKABLE bool present(const QString &uuid) const;
    // tests: a fake drive plugged in or out
    Q_INVOKABLE void simulate(const QString &uuid, bool plugged);

Q_SIGNALS:
    void changed();
    // a drive was plugged in (its file system's UUID)
    void plugged(const QString &uuid);

private:
    void fill();
    QVariantList m_list;
    QVariantList m_fake;
    QStringList m_unplugged;
};

#ifdef REBREEZE_TEST_HOOKS
// the window tests' helpers (testhooks.h): only in a test build
class TestTools : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE bool grab(QWindow *window, const QString &path);
    Q_INVOKABLE QString env(const QString &name) const { return qEnvironmentVariable(name.toLocal8Bit().constData()); }
    Q_INVOKABLE QString home() const;
    Q_INVOKABLE bool writeFile(const QString &path, const QString &text);
    Q_INVOKABLE QString readFile(const QString &path) const;
    Q_INVOKABLE bool exists(const QString &path) const;
    Q_INVOKABLE bool remove(const QString &path);
    Q_INVOKABLE QStringList listDir(const QString &path) const;
    // the test clock
    Q_INVOKABLE void setNow(const QString &iso);
    Q_INVOKABLE void advance(int seconds);
    Q_INVOKABLE QString now() const;
};
#endif
