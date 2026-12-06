/*
    Keyboard helpers: the shortcut that switches straight to one layout.
    KWin creates such an action only when kglobalaccel already has keys
    for it ("Switch keyboard layout to <translated layout name>" in the
    component "KDE Keyboard Layout Switcher"), so the action has to be
    registered first, as the KDE keyboard module does. Sys.setShortcut can
    only change actions that exist.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>

class InputKeyboard : public QObject
{
    Q_OBJECT
public:
    explicit InputKeyboard(QObject *parent = nullptr);

    // keys (portable text) of the shortcut to a layout, "" if none;
    // longName: the layout's name as KWin lists it (getLayoutsList)
    Q_INVOKABLE QString layoutShortcut(const QString &longName) const;
    // "" removes it; KWin picks it up after its layouts are reloaded
    Q_INVOKABLE void setLayoutShortcut(const QString &longName, const QString &keys);
};
