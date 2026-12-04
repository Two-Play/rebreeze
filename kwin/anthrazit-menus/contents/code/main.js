/*
    Anthrazit Menüs – Kontext- und Aufklappmenüs rollen sich auf wie bei
    Windows 11: Das Menü wird von der Kante beim Mauszeiger aus aufgedeckt,
    der Inhalt gleitet dabei ein kleines Stück mit, und es blendet kurz ein.
    Beim Schließen verschwindet es fast sofort.

    Blur: KWin lässt ihn bei verschobenen oder beschnittenen Fenstern weg,
    deshalb fordert der Effekt ihn für das Menü ausdrücklich an. Außerdem
    setzt das Menü seinen Blur erst kurz nach dem Erscheinen – es bleibt
    60 ms unsichtbar. Beim Schließen nimmt KWin den Blur sofort weg, deshalb
    ist das Ausblenden sehr kurz.

    Öffnet ein Menü oberhalb des Zeigers (z. B. aus der Taskleiste), rollt
    es nach oben auf; sonst nach unten. Die Menüs werden dem Effekt „Fading popups“
    abgenommen, damit nicht zwei Animationen gegeneinander laufen.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
"use strict";

var HOLD_MS = 60;        // kurz unsichtbar warten, bis das Menü seinen Blur gesetzt hat
var OPEN_MS = 300;
var FADE_IN_MS = 90;
var CLOSE_MS = 45;       // kurz: geschlossene Fenster haben keinen Blur mehr
var DISTANCE = 14;       // px, die der Inhalt beim Aufrollen mitgleitet

function isMenu(w) {
    if (!w || !w.visible) return false;
    if (w.tooltip || w.onScreenDisplay || w.notification || w.criticalNotification) return false;
    return w.popupMenu || w.dropdownMenu || w.comboBox || w.popupWindow === true;
}

var menuEffect = {
    windowAdded: function (w) {
        if (!isMenu(w)) return;
        var g = w.geometry || w.frameGeometry || { y: 0, height: 0 };
        var cursor = effects.cursorPos || { y: g.y };
        // Menü überwiegend über dem Zeiger: nach oben aufrollen, sonst nach unten
        var fromBelow = g.y + g.height / 2 < cursor.y;
        var dy = fromBelow ? DISTANCE : -DISTANCE;

        effect.grab(w, Effect.WindowAddedGrabRole, true);
        // KWin lässt den Blur bei verschobenen/beschnittenen Fenstern weg –
        // außer er wird ausdrücklich angefordert
        w.setData(Effect.WindowForceBlurRole, true);
        animate({
            window: w,
            animations: [
                {
                    // Aufrollen: sichtbarer Ausschnitt wächst von der Kante am Zeiger aus
                    // (nicht ganz bei 0 beginnen, sonst meldet der Treiber einen Fehler)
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
