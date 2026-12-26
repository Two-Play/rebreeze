/*
    The clean-up categories. Each one is measured (scan: its items with
    their size, the ones that are safe to remove chosen, the ones that
    must stay marked "kept" with the reason) and cleaned (clean: only the
    items given, after the person confirmed). Both run in a worker thread
    and touch no QObject.

    How each category removes:
      delete    removed for good, only inside its own folder
      trash     moved to the Trash (can be restored)
      admin     with administrator rights: pkexec runs the system's own
                tool (snapper, journalctl, dnf, rm); polkit asks
      own       the tool's own way (flatpak, podman, docker)
      info      nothing is removed, the size is only shown

    Item fields: key, name, detail, size (-1: not known), date (ms since
    1970, 0: none), path, checked (the default choice), kept (must stay)
    and reason (why it is kept), and the category's own fields.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

namespace Cleaners
{
struct ScanResult {
    QVariantList items;
    QVariantMap info;
    QString message;           // shown above the items
    bool unavailable = false;  // nothing of this kind on this computer
    bool needsAuth = false;    // only readable with administrator rights
};

struct CleanResult {
    bool ok = true;
    qint64 freed = 0;
    int count = 0;
    QString message;           // what went wrong
    QStringList removedKeys;
};

// in the order the page shows them
QStringList ids();
// {title, explanation, icon, action, admin, actionText, options: [{key, label, from, to, default, suffix}]}
QVariantMap describe(const QString &id);
// the defaults of a category's options
QVariantMap defaultOptions(const QString &id);

ScanResult scan(const QString &id, const QVariantMap &options);
CleanResult clean(const QString &id, const QVariantList &items, const QVariantMap &options);

// Btrfs snapshots: the timeline limits of one snapper configuration
CleanResult setTimelineLimits(const QString &config, const QVariantMap &limits);

// tools shared with the automatic clean-up and the tests
// running programs of this user whose name or open files point into
// path: the first one's name, empty if none
QString usedBy(const QString &path);
// compares two RPM versions ("6.18.3-200.fc45"): <0, 0, >0
int compareVersions(const QString &a, const QString &b);
// files inside dir (not following links) older than the given days,
// removed for good; returns what was freed
CleanResult removeOlderFiles(const QString &dir, int days, const QString &root);
}
