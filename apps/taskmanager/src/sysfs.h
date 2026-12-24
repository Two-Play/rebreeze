/*
    Small helpers to read the kernel's files (/sys, /proc, udev's data).

    Every path goes through sysPath(): normally it is the path itself; in a
    test build (REBREEZE_TEST_HOOKS, apps/common/src/testhooks.h) with
    REBREEZE_TASKMANAGER_ROOT=<folder> it lies below that folder. The tests
    point it at a fake tree (batteries, sensors, fans, an NPU, …) so they
    never read the real hardware. The process list always reads the real
    /proc.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <algorithm>

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QString>

namespace SysFs
{
// the folder all hardware paths lie below ("" on a real system)
inline QString &rootStorage()
{
    static QString r = [] {
#ifdef REBREEZE_TEST_HOOKS
        QString v = qEnvironmentVariable("REBREEZE_TASKMANAGER_ROOT");
        while (v.endsWith(u'/')) v.chop(1);
        return v;
#else
        return QString();
#endif
    }();
    return r;
}
inline const QString &root()
{
    return rootStorage();
}
// tests only: read below another folder from now on
inline void setRoot(const QString &folder)
{
    rootStorage() = folder;
}

inline QString path(const QString &p)
{
    return root().isEmpty() ? p : root() + p;
}

// the text of a file (whitespace trimmed), "" when it cannot be read
inline QString readText(const QString &absolute)
{
    QFile f(absolute);
    if (!f.open(QIODevice::ReadOnly)) return {};
    return QString::fromUtf8(f.read(1 << 20)).trimmed();
}

inline QByteArray readBytes(const QString &absolute)
{
    QFile f(absolute);
    if (!f.open(QIODevice::ReadOnly)) return {};
    return f.read(1 << 20);
}

inline double readNumber(const QString &absolute, double fallback = -1)
{
    bool ok = false;
    const double v = readText(absolute).toDouble(&ok);
    return ok ? v : fallback;
}

// the file name a symbolic link points to ("amdgpu" for …/device/driver)
inline QString linkName(const QString &absolute)
{
    const QString target = QFileInfo(absolute).canonicalFilePath();
    return target.isEmpty() ? QString() : QFileInfo(target).fileName();
}

// sorted the way people count: hwmon2 before hwmon10
inline QStringList entries(const QString &absolute, const QStringList &filters = {})
{
    QDir d(absolute);
    d.setSorting(QDir::Name | QDir::LocaleAware);
    QStringList list = d.entryList(filters, QDir::Dirs | QDir::Files | QDir::NoDotAndDotDot | QDir::System);
    std::sort(list.begin(), list.end(), [](const QString &a, const QString &b) {
        auto split = [](const QString &s) {
            qsizetype i = s.size();
            while (i > 0 && s.at(i - 1).isDigit()) --i;
            return std::pair<QString, long long>(s.left(i), i < s.size() ? s.mid(i).toLongLong() : -1);
        };
        return split(a) < split(b);
    });
    return list;
}

// the name of a PCI device from the pci.ids list ("" when not listed)
QString pciName(const QString &vendor, const QString &device);
}
