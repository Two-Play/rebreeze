/*
    Drive health for the "Drive health" page (replaces kcm_disks of
    plasma-disks): the drives the desktop's SMART watcher (kded module
    "smart") knows, read from its D-Bus objects, with their health and
    whether failures are reported for them (the "ignore" property the
    module keeps itself, like the KDE module sets it).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariantList>

class DevicesDisks : public QObject
{
    Q_OBJECT
    // [{object, product, path, failed, instabilities: [text], ignore, report}]
    Q_PROPERTY(QVariantList drives READ drives NOTIFY drivesChanged)
    // the watcher answers (kded runs with the module loaded)
    Q_PROPERTY(bool valid READ valid NOTIFY drivesChanged)
public:
    explicit DevicesDisks(QObject *parent = nullptr);

    QVariantList drives() const { return m_drives; }
    bool valid() const { return m_valid; }

    Q_INVOKABLE void refresh();
    // report failures of a drive (monitor) or not
    Q_INVOKABLE void setMonitored(const QString &object, bool monitored);

Q_SIGNALS:
    void drivesChanged();

private Q_SLOTS:
    void changedLater();

private:
    QVariantList m_drives;
    bool m_valid = false;
    bool m_pending = false;
};
