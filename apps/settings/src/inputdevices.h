/*
    All input devices KWin knows (mice, touchpads, drawing tablets, touch
    screens, keyboards), through KWin's input device interface on D-Bus,
    the same one the KDE mouse, touchpad, tablet and touch screen modules
    use. Every setting is per device, like in those modules; KWin applies
    a change at once and stores it itself (kcminputrc,
    [Libinput][vendor][product][name]).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QHash>
#include <QObject>
#include <QVariantList>
#include <QVariantMap>

class InputDevices : public QObject
{
    Q_OBJECT
    // [{sysName, name, kind, group}] with kind one of "mouse", "touchpad",
    // "pen", "pad", "touch", "keyboard", "other"; group: the hardware the
    // device belongs to (a tablet's pen and pad share it)
    Q_PROPERTY(QVariantList devices READ devices NOTIFY changed)
    // bumps on every change, so QML re-reads get()
    Q_PROPERTY(int revision READ revision NOTIFY changed)
public:
    explicit InputDevices(QObject *parent = nullptr);

    QVariantList devices() const;
    int revision() const;

    // the devices of one kind (see above)
    Q_INVOKABLE QVariantList ofKind(const QString &kind) const;
    // a property of org.kde.KWin.InputDevice; areas ("(dddd)") come as
    // [x, y, width, height], sizes as [width, height]
    Q_INVOKABLE QVariant get(const QString &sysName, const QString &prop) const;
    // sets a property, sent with the D-Bus type KWin uses for it
    Q_INVOKABLE bool set(const QString &sysName, const QString &prop, const QVariant &value);
    // inputArea / outputArea: fractions of the tablet or the screen
    Q_INVOKABLE bool setArea(const QString &sysName, const QString &prop, double x, double y, double width, double height);

    Q_INVOKABLE void refresh();

    // names of the sub-folders of a folder matching a pattern ("BAT*"),
    // links to folders included (as in /sys); Sys.listDir lists files only
    Q_INVOKABLE QStringList folders(const QString &path, const QString &pattern) const;

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void deviceListChanged();

private:
    void load(const QString &sysName);

    QStringList m_order;
    QHash<QString, QVariantMap> m_props;
    int m_revision = 0;
};
