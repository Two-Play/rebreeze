/*
    Mice and touchpads through KWin's input device interface (D-Bus), the
    same one the KDE mouse/touchpad modules use. KWin applies a change at
    once and stores it itself (kcminputrc, group [Libinput][vendor][product][name]).

    Settings apply to all devices of a kind at once (all mice, all
    touchpads), like on Windows.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantList>

class Pointer : public QObject
{
    Q_OBJECT
    // [{name, sysName}]
    Q_PROPERTY(QVariantList mice READ mice NOTIFY changed)
    Q_PROPERTY(QVariantList touchpads READ touchpads NOTIFY changed)
    // bumps on every change, so QML re-reads get()/supports()
    Q_PROPERTY(int revision READ revision NOTIFY changed)
public:
    explicit Pointer(QObject *parent = nullptr);

    QVariantList mice() const;
    QVariantList touchpads() const;
    int revision() const;

    // kind: "mouse" or "touchpad"; prop: a property of org.kde.KWin.InputDevice
    Q_INVOKABLE QVariant get(const QString &kind, const QString &prop) const;
    Q_INVOKABLE void set(const QString &kind, const QString &prop, const QVariant &value);
    // true if at least one device of the kind supports it ("supportsXyz")
    Q_INVOKABLE bool supports(const QString &kind, const QString &supportsProp) const;

    Q_INVOKABLE void refresh();

Q_SIGNALS:
    void changed();

private:
    QStringList devices(const QString &kind) const;

    QStringList m_mice, m_touchpads;
    QVariantList m_miceInfo, m_touchpadsInfo;
    int m_revision = 0;
};
