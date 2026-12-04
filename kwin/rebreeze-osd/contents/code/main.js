/*
    ReBreeze OSD – fading the on-screen display for volume, brightness, etc. in and out.

    The display is only faded in and out smoothly. (It cannot slide behind the panel:
    KWin always places on-screen displays above the panel.) It is therefore taken
    over from the "Fading popups" effect, otherwise two animations would run against
    each other. The position is set by the KWin script rebreeze-center-launcher.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
"use strict";

var HOLD_MS = 70;        // wait briefly invisible until Plasma has set the blur
var FADE_IN_MS = 180;
var FADE_OUT_MS = 160;

var osdEffect = {
    windowAdded: function (window) {
        if (!window.onScreenDisplay || !window.visible) return;
        effect.grab(window, Effect.WindowAddedGrabRole, true);
        animate({
            window: window,
            animations: [
                {
                    type: Effect.Opacity,
                    curve: QEasingCurve.OutCubic,
                    delay: HOLD_MS,
                    keepAtStart: true,
                    duration: FADE_IN_MS,
                    from: 0.0,
                    to: 1.0
                }
            ]
        });
    },
    windowClosed: function (window) {
        if (!window.onScreenDisplay || !window.visible || window.skipsCloseAnimation) return;
        effect.grab(window, Effect.WindowClosedGrabRole, true);
        // fade out quickly: KWin removes the blur from closed windows immediately
        animate({
            window: window,
            duration: FADE_OUT_MS,
            animations: [
                {
                    type: Effect.Opacity,
                    curve: QEasingCurve.OutCubic,
                    from: 1.0,
                    to: 0.0
                }
            ]
        });
    },
    init: function () {
        effects.windowAdded.connect(osdEffect.windowAdded);
        effects.windowClosed.connect(osdEffect.windowClosed);
    }
};

osdEffect.init();
