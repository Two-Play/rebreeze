/*
    What is on the disks: the mounted disks with their used and free
    space, and one walk through the home folder that sorts every file into
    a category (documents, pictures, caches, …) and keeps the largest
    files and folders. The breakdown puts the home folder's categories
    next to the system's parts (apps from RPM and Flatpak, Btrfs
    snapshots, the rest of the system).

    Tests: REBREEZE_STORAGE_MOUNTS=file.json replaces the system's mounts
    and their sizes:
        {"home": "/home", "mounts": [{"device": "/dev/vda3", "mount": "/",
          "type": "btrfs", "total": 1000, "free": 200, "label": "fedora"}]}

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QHash>
#include <QList>
#include <QString>
#include <QStringList>
#include <QVariantList>

#include <atomic>

struct Volume {
    QString device;
    QString label;
    QString type;
    QStringList mountPoints;
    qint64 total = 0;
    qint64 free = 0;
    bool system = false;    // holds /
    bool home = false;      // holds the home folder
    qint64 used() const { return qMax<qint64>(0, total - free); }
    double freeRatio() const { return total > 0 ? double(free) / double(total) : 1.0; }
    QVariantMap toMap() const;
};

namespace Volumes
{
QList<Volume> list();
// the volumes that hold / and the home folder (once each)
QList<Volume> systemVolumes(const QList<Volume> &all);
}

struct HomeScan {
    // bytes per category id: documents, pictures, videos, music,
    // downloads, caches, trash, flatpak (the user's apps and their data),
    // other (the rest of the home folder)
    QHash<QString, qint64> bytes;
    qint64 total = 0;
    qint64 files = 0;
    QVariantList largeFiles;      // {path, name, size, modified}
    QVariantList largeFolders;    // {path, name, size}
    bool cancelled = false;
};

namespace Scanner
{
// walks the home folder; progress counts files, cancel stops it
HomeScan scanHome(int topCount = 15, std::atomic<qint64> *progress = nullptr, std::atomic<bool> *cancel = nullptr);
// the RPM packages' size (rpm -qa), -1 if not known
qint64 rpmBytes();
// the system's Flatpak installation (/var/lib/flatpak)
qint64 flatpakSystemBytes();

// the breakdown of the system disks: [{id, bytes}] in a fixed order,
// "system" is what is used and not in any other category
QVariantList breakdown(const QList<Volume> &systemVolumes, const HomeScan &home, qint64 rpm, qint64 flatpakSystem, qint64 snapshots);
}
