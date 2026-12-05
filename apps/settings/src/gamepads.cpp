/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "gamepads.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusObjectPath>
#include <QDBusReply>
#include <QFile>
#include <QRegularExpression>
#include <QSocketNotifier>
#include <QTimer>

#include <cerrno>
#include <cmath>

#include <fcntl.h>
#include <linux/input.h>
#include <sys/ioctl.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{
QString buttonName(int code)
{
    switch (code) {
    case BTN_SOUTH: return u"south"_s;
    case BTN_EAST: return u"east"_s;
    case BTN_NORTH: return u"north"_s;
    case BTN_WEST: return u"west"_s;
    case BTN_TL: return u"l1"_s;
    case BTN_TR: return u"r1"_s;
    case BTN_TL2: return u"l2"_s;
    case BTN_TR2: return u"r2"_s;
    case BTN_SELECT: return u"select"_s;
    case BTN_START: return u"start"_s;
    case BTN_MODE: return u"home"_s;
    case BTN_THUMBL: return u"l3"_s;
    case BTN_THUMBR: return u"r3"_s;
    case BTN_DPAD_UP: return u"up"_s;
    case BTN_DPAD_DOWN: return u"down"_s;
    case BTN_DPAD_LEFT: return u"left"_s;
    case BTN_DPAD_RIGHT: return u"right"_s;
    default: return {};
    }
}

const int axisCodes[] = {ABS_X, ABS_Y, ABS_RX, ABS_RY, ABS_Z, ABS_RZ, ABS_HAT0X, ABS_HAT0Y};
}

Gamepads::Gamepads(QObject *parent)
    : QObject(parent)
    , m_poll(new QTimer(this))
{
    // controllers come and go (Bluetooth); the list is small, so a cheap
    // poll is simpler than a udev monitor (no extra library)
    m_poll->setInterval(3000);
    connect(m_poll, &QTimer::timeout, this, &Gamepads::refresh);
    refresh();
}

Gamepads::~Gamepads()
{
    close();
}

void Gamepads::refresh()
{
    QFile file(u"/proc/bus/input/devices"_s);
    if (!file.open(QIODevice::ReadOnly)) {
        return;
    }
    static const QRegularExpression idRe(u"Bus=([0-9a-f]+) Vendor=([0-9a-f]+) Product=([0-9a-f]+)"_s);
    static const QRegularExpression nameRe(u"Name=\"(.*)\""_s);
    static const QRegularExpression eventRe(u"\\b(event\\d+)\\b"_s);
    static const QRegularExpression jsRe(u"\\bjs\\d+\\b"_s);

    QVariantList found;
    const QStringList blocks = QString::fromUtf8(file.readAll()).split(u"\n\n"_s, Qt::SkipEmptyParts);
    for (const QString &block : blocks) {
        QString name, node, bus, vendor;
        bool joystick = false;
        for (const QString &line : block.split(u'\n')) {
            if (line.startsWith(u"I:")) {
                const auto m = idRe.match(line);
                if (m.hasMatch()) {
                    bus = m.captured(1);
                    vendor = m.captured(2);
                }
            } else if (line.startsWith(u"N:")) {
                name = nameRe.match(line).captured(1);
            } else if (line.startsWith(u"H:")) {
                joystick = jsRe.match(line).hasMatch();
                node = eventRe.match(line).captured(1);
            }
        }
        // the DualSense and others add motion sensor nodes with their own
        // joystick handler: not a controller of their own
        if (!joystick || node.isEmpty() || name.contains(u"Motion Sensors"_s) || name.contains(u"IMU"_s)) {
            continue;
        }
        const QString family = vendor == u"054c" ? u"playstation"_s
            : vendor == u"045e" ? u"xbox"_s
            : vendor == u"057e" ? u"nintendo"_s
            : QString();
        found << QVariantMap{
            {u"name"_s, name},
            {u"node"_s, node},
            {u"bus"_s, bus == u"0003" ? u"usb"_s : bus == u"0005" ? u"bluetooth"_s : QString()},
            {u"family"_s, family},
            {u"battery"_s, -1},
            {u"charging"_s, false},
        };
    }

    const QString oldNode = m_current < m_devices.size() ? m_devices.at(m_current).toMap().value(u"node"_s).toString() : QString();
    const bool sameList = [&] {
        if (found.size() != m_devices.size()) return false;
        for (int i = 0; i < found.size(); ++i) {
            if (found.at(i).toMap().value(u"node"_s) != m_devices.at(i).toMap().value(u"node"_s)) return false;
        }
        return true;
    }();
    if (sameList) {
        updateBattery();
        return;
    }
    m_devices = found;
    updateBattery();
    Q_EMIT devicesChanged();

    // keep the chosen controller if it is still there
    int index = 0;
    for (int i = 0; i < m_devices.size(); ++i) {
        if (m_devices.at(i).toMap().value(u"node"_s) == oldNode) index = i;
    }
    if (index != m_current) {
        m_current = index;
        Q_EMIT currentChanged();
    }
    if (m_active) {
        open();
    }
}

void Gamepads::updateBattery()
{
    // UPower lists controller batteries as "gaming input" (type 12) with
    // the controller's name as model
    QDBusInterface upower(u"org.freedesktop.UPower"_s, u"/org/freedesktop/UPower"_s, u"org.freedesktop.UPower"_s,
                          QDBusConnection::systemBus());
    const QDBusReply<QList<QDBusObjectPath>> reply = upower.call(u"EnumerateDevices"_s);
    if (!reply.isValid()) {
        return;
    }
    QList<QVariantMap> batteries;
    for (const QDBusObjectPath &path : reply.value()) {
        QDBusInterface dev(u"org.freedesktop.UPower"_s, path.path(), u"org.freedesktop.UPower.Device"_s,
                           QDBusConnection::systemBus());
        if (dev.property("Type").toUInt() != 12) continue;
        batteries << QVariantMap{
            {u"model"_s, dev.property("Model").toString()},
            {u"percent"_s, qRound(dev.property("Percentage").toDouble())},
            // 1 charging, 4 fully charged (still on the cable)
            {u"charging"_s, dev.property("State").toUInt() == 1 || dev.property("State").toUInt() == 4},
        };
    }
    bool changed = false;
    for (int i = 0; i < m_devices.size(); ++i) {
        QVariantMap d = m_devices.at(i).toMap();
        int percent = -1;
        bool charging = false;
        for (const QVariantMap &b : std::as_const(batteries)) {
            if (b.value(u"model"_s).toString() == d.value(u"name"_s).toString()
                || (batteries.size() == 1 && m_devices.size() == 1)) {
                percent = b.value(u"percent"_s).toInt();
                charging = b.value(u"charging"_s).toBool();
            }
        }
        if (d.value(u"battery"_s).toInt() != percent || d.value(u"charging"_s).toBool() != charging) {
            d.insert(u"battery"_s, percent);
            d.insert(u"charging"_s, charging);
            m_devices[i] = d;
            changed = true;
        }
    }
    if (changed) {
        Q_EMIT devicesChanged();
    }
}

QVariantList Gamepads::devices() const
{
    return m_devices;
}

int Gamepads::current() const
{
    return m_current;
}

void Gamepads::setCurrent(int index)
{
    if (index == m_current || index < 0 || index >= m_devices.size()) {
        return;
    }
    m_current = index;
    Q_EMIT currentChanged();
    if (m_active) {
        open();
    }
}

bool Gamepads::active() const
{
    return m_active;
}

void Gamepads::setActive(bool active)
{
    if (active == m_active) {
        return;
    }
    m_active = active;
    if (active) {
        refresh();
        open();
        m_poll->start();
    } else {
        m_poll->stop();
        close();
    }
    Q_EMIT activeChanged();
}

void Gamepads::open()
{
    close();
    if (m_current >= m_devices.size()) {
        Q_EMIT inputChanged();
        return;
    }
    const QByteArray path = "/dev/input/" + m_devices.at(m_current).toMap().value(u"node"_s).toString().toLatin1();
    m_fd = ::open(path.constData(), O_RDONLY | O_NONBLOCK | O_CLOEXEC);
    m_readable = m_fd >= 0;
    if (m_fd < 0) {
        Q_EMIT inputChanged();
        return;
    }
    // ranges and current position of the axes
    for (int code : axisCodes) {
        input_absinfo info{};
        if (ioctl(m_fd, EVIOCGABS(code), &info) == 0) {
            m_range.insert(code, {info.minimum, info.maximum});
            m_raw.insert(code, info.value);
        }
    }
    m_notifier = new QSocketNotifier(m_fd, QSocketNotifier::Read, this);
    connect(m_notifier, &QSocketNotifier::activated, this, &Gamepads::readEvents);
    Q_EMIT inputChanged();
}

void Gamepads::close()
{
    delete m_notifier;
    m_notifier = nullptr;
    if (m_fd >= 0) {
        ::close(m_fd);
        m_fd = -1;
    }
    m_range.clear();
    m_raw.clear();
    m_pressed.clear();
}

void Gamepads::readEvents()
{
    input_event ev[64];
    bool dirty = false;
    for (;;) {
        const ssize_t n = ::read(m_fd, ev, sizeof ev);
        if (n <= 0) {
            if (n == 0 || errno != EAGAIN) {
                // unplugged: the poll finds out and updates the list
                close();
                Q_EMIT inputChanged();
            }
            break;
        }
        for (size_t i = 0; i < size_t(n) / sizeof(input_event); ++i) {
            const input_event &e = ev[i];
            if (e.type == EV_KEY) {
                const QString name = buttonName(e.code);
                if (name.isEmpty()) continue;
                if (e.value) m_pressed.insert(name);
                else m_pressed.remove(name);
            } else if (e.type == EV_ABS && m_range.contains(e.code)) {
                m_raw.insert(e.code, e.value);
            } else if (e.type == EV_SYN && e.code == SYN_REPORT) {
                dirty = true;
            }
        }
    }
    if (dirty) {
        Q_EMIT inputChanged();
    }
}

QVariantMap Gamepads::axes() const
{
    auto stick = [this](int code) -> double {
        if (!m_range.contains(code)) return 0.0;
        const auto [min, max] = m_range.value(code);
        if (max <= min) return 0.0;
        const double v = (m_raw.value(code) - min) * 2.0 / (max - min) - 1.0;
        // a small dead zone keeps the dot calm in the middle
        return std::abs(v) < 0.04 ? 0.0 : v;
    };
    auto trigger = [this](int code) -> double {
        if (!m_range.contains(code)) return 0.0;
        const auto [min, max] = m_range.value(code);
        return max > min ? double(m_raw.value(code) - min) / (max - min) : 0.0;
    };
    return {
        {u"lx"_s, stick(ABS_X)},
        {u"ly"_s, stick(ABS_Y)},
        {u"rx"_s, stick(ABS_RX)},
        {u"ry"_s, stick(ABS_RY)},
        {u"lt"_s, trigger(ABS_Z)},
        {u"rt"_s, trigger(ABS_RZ)},
        {u"hx"_s, m_raw.value(ABS_HAT0X)},
        {u"hy"_s, m_raw.value(ABS_HAT0Y)},
    };
}

QStringList Gamepads::pressed() const
{
    QStringList list = m_pressed.values();
    // d-pads that report a hat instead of buttons
    const int hx = m_raw.value(ABS_HAT0X), hy = m_raw.value(ABS_HAT0Y);
    if (hx < 0) list << u"left"_s;
    if (hx > 0) list << u"right"_s;
    if (hy < 0) list << u"up"_s;
    if (hy > 0) list << u"down"_s;
    return list;
}

bool Gamepads::readable() const
{
    return m_readable;
}
