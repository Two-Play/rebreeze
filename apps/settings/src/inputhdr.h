/*
    HDR test patterns for the HDR calibration (Display page): tells the
    compositor how the pixels of a window are meant, over the Wayland
    colour management protocol (wp_color_manager_v1), like KDE's HDR
    calibrator does. A window marked "linear" with a maximum of N nits
    shows white as N nits, brighter than normal white, which is what the
    calibration needs to find the brightest the screen can show.

    The app links neither libwayland-client nor Qt's private Wayland
    module: both are already loaded by Qt's Wayland platform plugin, so
    the few functions needed are looked up at run time. Without Wayland,
    or when the compositor lacks the needed parts of the protocol,
    available is false and nothing is sent.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QHash>
#include <QObject>
#include <QPointer>

class QWindow;

class InputHdr : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    // why it is not available (for tests and bug reports)
    Q_PROPERTY(QString status READ status CONSTANT)
public:
    explicit InputHdr(QObject *parent = nullptr);
    ~InputHdr() override;

    bool available();
    QString status();

    // the window's colours are linear sRGB: 1.0 is maxNits, normal white
    // (the reference) refNits; false if it could not be done
    Q_INVOKABLE bool setLinear(QWindow *window, int refNits, int maxNits);
    // back to normal colours
    Q_INVOKABLE void unset(QWindow *window);

    // used by the protocol callbacks
    void addSupported(int what, uint value);
    void descriptionDone(void *description, bool ready);

private:
    bool init();
    struct Surface {
        void *wlSurface = nullptr;
        void *cmSurface = nullptr;
        void *description = nullptr;
    };
    void drop(Surface &s);

    QString m_status;
    bool m_tried = false;
    bool m_ok = false;
    void *m_queue = nullptr;
    void *m_displayWrapper = nullptr;
    void *m_registry = nullptr;
    void *m_manager = nullptr;
    QList<uint> m_intents, m_features, m_tfs, m_primaries;
    QHash<void *, int> m_pending; // description -> 0 waiting, 1 ready, 2 failed
    QHash<QWindow *, Surface> m_surfaces;
};
