/*
    The time, and how it is written. `now` moves on at every full second
    while seconds are wanted (panel setting or open popup), otherwise at every
    full minute. Formatting is here so the panel, the popup, the tooltip and
    the configuration page write the same.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick

QtObject {
    id: clock

    property date now: new Date()
    // seconds needed: tick every second, else every minute
    property bool seconds: false
    // stops the clock (the tests set `now` themselves)
    property bool running: true
    // "locale", "12" or "24"
    property string hourFormat: "locale"

    readonly property date today: new Date(now.getFullYear(), now.getMonth(), now.getDate())

    readonly property bool localeUsesAmPm: /a/i.test(Qt.locale().timeFormat(Locale.ShortFormat).replace(/'[^']*'/g, ""))
    readonly property bool amPm: hourFormat === "12" || (hourFormat !== "24" && localeUsesAmPm)

    function timeFormat(withSeconds) {
        const tail = withSeconds ? ":mm:ss" : ":mm";
        return amPm ? "h" + tail + " AP" : "HH" + tail;
    }
    function timeText(date, withSeconds) {
        return Qt.formatTime(date, timeFormat(withSeconds));
    }
    // kind: short, long, weekday, iso or custom (then `custom` is a Qt format)
    function dateText(date, kind, custom) {
        const locale = Qt.locale();
        switch (kind) {
        case "long": return date.toLocaleDateString(locale, Locale.LongFormat);
        case "weekday": return date.toLocaleDateString(locale, "ddd d MMM");
        case "iso": return Qt.formatDate(date, "yyyy-MM-dd");
        case "custom": {
            const text = custom ? date.toLocaleDateString(locale, custom) : "";
            return text !== "" ? text : date.toLocaleDateString(locale, Locale.ShortFormat);
        }
        default: return date.toLocaleDateString(locale, Locale.ShortFormat);
        }
    }
    // ISO 8601 week number
    function weekNumber(date) {
        const d = new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()));
        const day = d.getUTCDay() || 7;
        d.setUTCDate(d.getUTCDate() + 4 - day);
        const yearStart = new Date(Date.UTC(d.getUTCFullYear(), 0, 1));
        return Math.ceil(((d - yearStart) / 86400000 + 1) / 7);
    }

    property Timer ticker: Timer {
        running: clock.running
        repeat: true
        triggeredOnStart: true
        // to the next full second or minute (a little past it)
        interval: 1000
        onTriggered: {
            const d = new Date();
            clock.now = d;
            interval = clock.seconds ? 1000 - d.getMilliseconds() + 5
                                     : 60000 - (d.getSeconds() * 1000 + d.getMilliseconds()) + 5;
        }
    }
    onSecondsChanged: if (running) ticker.restart()
}
