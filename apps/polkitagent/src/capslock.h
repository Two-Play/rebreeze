/*
    Whether Caps Lock is on, for the hint under the password field
    (KModifierKeyInfo: on Wayland KWin tells it, on X11 the X server).

        import ReBreeze.PolkitAgent
        visible: Keyboard.capsLock

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <KModifierKeyInfo>

#include <QObject>

class Keyboard : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool capsLock READ capsLock NOTIFY capsLockChanged)

public:
    explicit Keyboard(QObject *parent = nullptr)
        : QObject(parent)
    {
        connect(&m_info, &KModifierKeyInfo::keyLocked, this, [this](Qt::Key key, bool) {
            if (key == Qt::Key_CapsLock) Q_EMIT capsLockChanged();
        });
    }
    bool capsLock() const { return m_info.isKeyLocked(Qt::Key_CapsLock); }

Q_SIGNALS:
    void capsLockChanged();

private:
    KModifierKeyInfo m_info;
};
