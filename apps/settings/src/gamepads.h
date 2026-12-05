/*
    Game controllers: the list comes from the kernel (/proc/bus/input/devices,
    every device with a joystick handler), the battery from UPower. While
    `active` is set, the chosen controller's event device is read (read
    only) for the live test: buttons and sticks, nothing is written.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QHash>
#include <QSet>
#include <QVariantList>
#include <QVariantMap>

class QSocketNotifier;
class QTimer;

class Gamepads : public QObject
{
    Q_OBJECT
    // [{name, node, bus ("usb", "bluetooth", ""), family ("playstation",
    //   "xbox", "nintendo", ""), battery (0..100 or -1), charging}]
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)
    Q_PROPERTY(int current READ current WRITE setCurrent NOTIFY currentChanged)
    // read input while true (only while the page is shown)
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    // live state: sticks lx, ly, rx, ry (-1..1), triggers lt, rt (0..1),
    // d-pad hx, hy (-1, 0, 1)
    Q_PROPERTY(QVariantMap axes READ axes NOTIFY inputChanged)
    // names of the held buttons: south, east, north, west, l1, r1, l2, r2,
    // select, start, home, l3, r3, up, down, left, right
    Q_PROPERTY(QStringList pressed READ pressed NOTIFY inputChanged)
    // false if the event device cannot be opened (permissions)
    Q_PROPERTY(bool readable READ readable NOTIFY inputChanged)
public:
    explicit Gamepads(QObject *parent = nullptr);
    ~Gamepads() override;

    QVariantList devices() const;
    int current() const;
    void setCurrent(int index);
    bool active() const;
    void setActive(bool active);
    QVariantMap axes() const;
    QStringList pressed() const;
    bool readable() const;

    Q_INVOKABLE void refresh();

Q_SIGNALS:
    void devicesChanged();
    void currentChanged();
    void activeChanged();
    void inputChanged();

private:
    void open();
    void close();
    void readEvents();
    void updateBattery();

    QVariantList m_devices;
    int m_current = 0;
    bool m_active = false;
    bool m_readable = true;

    int m_fd = -1;
    QSocketNotifier *m_notifier = nullptr;
    QTimer *m_poll = nullptr;
    // per axis code: minimum and maximum
    QHash<int, QPair<int, int>> m_range;
    QHash<int, int> m_raw;
    QSet<QString> m_pressed;
};
