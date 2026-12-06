/*
    Pen events for the tablet tester (Drawing tablet page): QML's pointer
    handlers give the position and pressure of a pen but not its tilt, so
    the events of a window are watched here and passed on whole.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QPointer>
#include <QVariantMap>

class QWindow;

class InputTablet : public QObject
{
    Q_OBJECT
public:
    explicit InputTablet(QObject *parent = nullptr);

    // pass on the pen events of this window (null: stop)
    Q_INVOKABLE void watch(QWindow *window);

Q_SIGNALS:
    // {kind: "press"|"move"|"release"|"enter"|"leave", x, y (in the
    // window), pressure (0–1), xTilt, yTilt (degrees), rotation (degrees),
    // tangentialPressure, z, buttons (Qt buttons), tool ("pen"|"eraser"|…),
    // device (name)}
    void penEvent(const QVariantMap &event);

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    QPointer<QWindow> m_window;
};
