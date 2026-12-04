/*
    Anthrazit OSD – Ein- und Ausblenden der Bildschirmanzeige für Lautstärke,
    Helligkeit usw.

    Die Anzeige wird nur weich ein- und ausgeblendet. (Hinter das Panel kann
    sie nicht fahren: KWin legt Bildschirmanzeigen immer über das Panel.)
    Sie wird dafür dem Effekt „Fading popups“ abgenommen, sonst liefen zwei
    Animationen gegeneinander. Die Position setzt das KWin-Skript
    anthrazit-center-launcher.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
"use strict";

var HOLD_MS = 70;        // kurz unsichtbar warten, bis Plasma den Blur gesetzt hat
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
        // schnell ausblenden: KWin nimmt geschlossenen Fenstern sofort den Blur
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
