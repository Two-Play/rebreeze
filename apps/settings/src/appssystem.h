/*
    Facts about the computer for the "About" page (what KDE's "About this
    System" module and the Info Center show) and moving the files of a
    user folder for the "Folders" page.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QPointer>
#include <QThread>
#include <QVariantList>
#include <QVariantMap>

class AppsSystem : public QObject
{
    Q_OBJECT
public:
    ~AppsSystem() override;
    explicit AppsSystem(QObject *parent = nullptr);

    // the lines of kinfo as [{key, value}] in their order; english = the
    // English texts (for copying into bug reports)
    Q_INVOKABLE QVariantList kinfo(bool english) const;
    // /etc/os-release as a map (NAME, VERSION, HOME_URL, LOGO, …)
    Q_INVOKABLE QVariantMap osRelease() const;
    // the firmware's facts (/sys/class/dmi/id, the readable ones)
    Q_INVOKABLE QVariantMap dmi() const;
    // output of a program (at most 5 s); with english the C locale
    Q_INVOKABLE QString run(const QString &program, const QStringList &args, bool english = false) const;
    // /proc/meminfo in KiB: {MemTotal, MemAvailable, SwapTotal, …}
    Q_INVOKABLE QVariantMap memInfo() const;
    // graphics cards from /sys/class/drm: [{card, driver, vendor, device, connectors}]
    Q_INVOKABLE QVariantList gpus() const;
    // a size in bytes in the user's units
    Q_INVOKABLE QString size(double bytes) const;

    // moves the contents of a folder into another (same file system: a
    // rename, else copy and remove); returns the number of entries that
    // could not be moved
    Q_INVOKABLE int moveContents(const QString &from, const QString &to);
    // the same in a thread of its own, without a time limit: the window
    // stays usable; moveFinished follows. Entries that exist in the new
    // folder are counted apart (collisions) from real errors (errors: one
    // text per entry that could not be moved).
    Q_INVOKABLE void moveContentsAsync(const QString &from, const QString &to);
    Q_INVOKABLE bool moving() const { return m_move && m_move->isRunning(); }

    // the serial number and the other DMI facts only root may read, through
    // the same KAuth helper as KDE's "About this System" module
    // (org.kde.kinfocenter.dmidecode, action "systeminformation"; polkit
    // decides whether it asks for a password). Answers with serialRead:
    // {system-manufacturer, system-product-name, system-version,
    // system-serial-number} or an error ("missing", "cancelled",
    // "denied" or a text).
    Q_INVOKABLE void readSerial();

Q_SIGNALS:
    void moveFinished(const QString &from, const QString &to, int collisions, const QStringList &errors);
    void serialRead(const QVariantMap &facts, const QString &error);

private:
    QPointer<QThread> m_move;   // the running move: waited for in the destructor
};
