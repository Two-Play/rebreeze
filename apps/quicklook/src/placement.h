/*
    Keeps the preview window in the middle of its screen while its size
    follows what it shows.

    On Wayland an app cannot place its window: a small KWin script, loaded
    over D-Bus while the app runs, centres the app's window whenever its
    size changes (not while it is moved or resized by hand, and not when
    it is full screen). Elsewhere the window is moved by the app.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>
#include <QPointer>
#include <QSize>

class QWindow;

class Placement : public QObject
{
    Q_OBJECT
public:
    explicit Placement(QObject *parent = nullptr);
    ~Placement() override;

    // a size for the window: wanted, but at most this part of the screen
    Q_INVOKABLE QSize fit(QWindow *window, int width, int height, qreal part) const;
    // to the middle (now, and on Wayland whenever its size changes)
    Q_INVOKABLE void centre(QWindow *window);

private:
    void startScript();
    void stopScript();
    QString m_scriptName;
};
