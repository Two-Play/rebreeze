/*
    Pasting into the window that has the focus: the keys Shift+Insert (or
    Ctrl+V) through KWin's fake-input protocol.

    Sending keys is off unless the user turned it on ("./clipboard.sh paste
    on"): only then is a Paster made at all. KWin is meant to offer the
    protocol only to a program whose desktop file asks for it
    (X-KDE-Wayland-Interfaces=org_kde_kwin_fake_input, which clipboard.sh
    writes with "paste on"); KWin 6.8 hands it to any program of the
    session, so the switch of this program is what counts. Where KWin
    does not offer it, available() is false and the popups only copy.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QObject>

struct org_kde_kwin_fake_input;
struct wl_event_queue;

class Paster : public QObject
{
    Q_OBJECT
public:
    enum Keys { ShiftInsert, CtrlV };

    explicit Paster(QObject *parent = nullptr);
    ~Paster() override;

    // KWin handed the protocol to this program
    bool available() const { return m_input != nullptr; }
    // presses and releases the paste keys; false when not available
    bool paste(Keys keys);

#ifdef REBREEZE_TEST_HOOKS
    // tests: the pointer to a place of the screen, a click, a key (evdev code)
    void movePointer(qreal x, qreal y);
    void click();
    void key(uint code, bool pressed);
#endif

private:
    void flush();
    org_kde_kwin_fake_input *m_input = nullptr;
    wl_event_queue *m_queue = nullptr;
};
