/*
    Power helpers the plain Sys calls cannot do: the batteries UPower
    knows with their details and charge history (like the KDE mobile power
    module), and the battery charge limits, which only root may write.
    Those go through PowerDevil's own KAuth helper
    (org.kde.powerdevil.chargethresholdhelper), exactly like the KDE power
    module; polkit asks for the password if needed.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QVariantList>

class InputPower : public QObject
{
    Q_OBJECT
    // [{path, type, model, vendor, serial, percentage, state, capacity,
    //   technology, rechargeable, powerSupply, energy, energyFull,
    //   energyFullDesign, energyRate, voltage, timeToEmpty, timeToFull}]
    Q_PROPERTY(QVariantList batteries READ batteries NOTIFY batteriesChanged)
    // true while a charge limit change waits for the helper (password)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    // the error of the last change, "" if it worked
    Q_PROPERTY(QString error READ error NOTIFY busyChanged)
public:
    explicit InputPower(QObject *parent = nullptr);

    QVariantList batteries() const;
    bool busy() const;
    QString error() const;

    // charge (or rate) history of a battery: [{time (s since epoch), value}]
    // over the last `seconds`, oldest first
    Q_INVOKABLE QVariantList history(const QString &path, const QString &type, int seconds) const;
    // start / stop charging thresholds in percent (-1: leave out)
    Q_INVOKABLE void setChargeThresholds(int start, int stop);
    // battery conservation mode (some laptops: limit charge to ~60 %)
    Q_INVOKABLE void setConservationMode(bool enabled);

    Q_INVOKABLE void refresh();

Q_SIGNALS:
    void batteriesChanged();
    void busyChanged();
    // after a successful change of the charge limits
    void chargeLimitsChanged();

private:
    void runHelper(const QString &action, const QVariantMap &arguments);

    QVariantList m_batteries;
    bool m_busy = false;
    QString m_error;
};
