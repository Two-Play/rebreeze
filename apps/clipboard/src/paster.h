/*
    Pasting into the window that has the focus: the keys Shift+Insert (or
    Ctrl+V) through KWin's fake-input protocol.

    KWin offers that protocol only to a program whose desktop file asks for
    it (X-KDE-Wayland-Interfaces=org_kde_kwin_fake_input), which
    "./clipboard.sh paste on" writes and "paste off" takes out again.
    Without it available() is false and nothing is ever sent: the popups
    then only copy.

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
