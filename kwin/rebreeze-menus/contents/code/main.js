/*
    ReBreeze Menus – context and drop-down menus roll open:
    the menu is revealed from the edge at the mouse pointer, the content glides
    along a little, and it fades in briefly. When closing, it disappears almost
    instantly.

    Blur: KWin drops it for moved or clipped windows, so the effect explicitly
    requests it for the menu. Also, the menu only sets its blur shortly after
    appearing – it stays invisible for 60 ms. When closing, KWin removes the blur
    immediately, which is why the fade-out is very short.

    If a menu opens above the pointer (e.g. from the taskbar), it rolls up;
    otherwise it rolls down. The menus are taken over from the "Fading popups"
    effect so that two animations don't run against each other.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
"use strict";

var HOLD_MS = 60;        // wait briefly invisible until the menu has set its blur
var OPEN_MS = 300;
var FADE_IN_MS = 90;
var CLOSE_MS = 45;       // short: closed windows no longer have any blur
var DISTANCE = 14;       // px the content glides along while rolling out

function isMenu(w) {
    if (!w || !w.visible) return false;
    if (w.tooltip || w.onScreenDisplay || w.notification || w.criticalNotification) return false;
    if (w.popupMenu || w.dropdownMenu || w.comboBox) return true;
    // Wayland has no window types: the menus of Plasma and of every native
    // app arrive as a plain popup (KWin 6.8), and without this the effect
    // would only see the menus of X11 apps. Other popups (completion, date
    // picker) cannot be told apart there and roll out too.
    return w.waylandClient === true && w.popupWindow === true;
}

var menuEffect = {
    windowAdded: function (w) {
        if (!isMenu(w)) return;
        var g = w.geometry || w.frameGeometry || { y: 0, height: 0 };
        var cursor = effects.cursorPos || { y: g.y };
        // Menu mostly above the pointer: roll up, otherwise down
        var fromBelow = g.y + g.height / 2 < cursor.y;
        var dy = fromBelow ? DISTANCE : -DISTANCE;

        effect.grab(w, Effect.WindowAddedGrabRole, true);
        // KWin drops the blur for moved/clipped windows –
        // unless it is explicitly requested
        w.setData(Effect.WindowForceBlurRole, true);
        animate({
            window: w,
            animations: [
                {
                    // Rolling out: the visible section grows from the edge at the pointer
                    // (don't start at exactly 0, otherwise the driver reports an error)
                    type: Effect.Clip,
                    curve: QEasingCurve.OutCubic,
                    delay: HOLD_MS, keepAtStart: true,
                    duration: OPEN_MS,
                    sourceAnchor: fromBelow ? Effect.Bottom : Effect.Top,
                    targetAnchor: fromBelow ? Effect.Bottom : Effect.Top,
                    from: { value1: 1.0, value2: 0.02 },
                    to: { value1: 1.0, value2: 1.0 }
                },
                {
                    type: Effect.Translation,
                    curve: QEasingCurve.OutCubic,
                    delay: HOLD_MS, keepAtStart: true,
                    duration: OPEN_MS,
                    from: { value1: 0, value2: dy },
                    to: { value1: 0, value2: 0 }
                },
                {
                    type: Effect.Opacity,
                    curve: QEasingCurve.OutCubic,
                    delay: HOLD_MS, keepAtStart: true,
                    duration: FADE_IN_MS,
                    from: 0.0,
                    to: 1.0
                }
            ]
        });
    },
    windowClosed: function (w) {
        if (!isMenu(w) || w.skipsCloseAnimation) return;
        effect.grab(w, Effect.WindowClosedGrabRole, true);
        animate({
            window: w,
            duration: CLOSE_MS,
            animations: [
                { type: Effect.Opacity, curve: QEasingCurve.InCubic, from: 1.0, to: 0.0 }
            ]
        });
    },
    init: function () {
        effects.windowAdded.connect(menuEffect.windowAdded);
        effects.windowClosed.connect(menuEffect.windowClosed);
    }
};

menuEffect.init();
