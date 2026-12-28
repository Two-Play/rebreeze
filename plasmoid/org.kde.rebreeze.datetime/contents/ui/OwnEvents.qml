/*
    All events of the calendar popup: those of the ReBreeze calendar app
    (its own files, asked with "rebreeze-calendar --events FROM TO", which
    prints them as JSON and needs no window), and those of Plasma's calendar
    plugins (EventsBackend.qml, if its module is there). Without the app
    only the plugins' events show.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.plasma.plasma5support as P5Support

Item {
    id: own

    // Plasma's calendar plugins (EventsBackend.qml) or null
    property var plugins: null
    // the month the calendar shows
    property date shown: new Date()
    // goes up whenever the events may have changed (bind to it)
    property int revision: 0
    // the app's events by day ("2026-12-24"): plain objects as EventsBackend gives them
    property var table: ({})

    function key(date) { return date.getFullYear() + "-" + (date.getMonth() + 1) + "-" + date.getDate(); }
    function iso(date) {
        return date.getFullYear() + "-" + String(date.getMonth() + 1).padStart(2, "0") + "-" + String(date.getDate()).padStart(2, "0");
    }
    // "2026-12-24T10:00" as local time
    function stamp(text) {
        const m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})/.exec(String(text));
        return m ? new Date(+m[1], +m[2] - 1, +m[3], +m[4], +m[5]) : new Date(NaN);
    }
    // what the app printed: every event on each of its days
    function take(json) {
        const next = {};
        let list = [];
        try { list = JSON.parse(json); } catch (e) { list = []; }
        if (!Array.isArray(list))
            list = [];
        for (const e of list.slice(0, 2000)) {
            const start = stamp(e.start), end = stamp(e.end);
            if (isNaN(start.getTime()))
                continue;
            const allDay = e.allDay === true;
            // the end is not part of the event: one that ends at midnight does not touch the next day
            const last = isNaN(end.getTime()) || end <= start ? start : new Date(end.getTime() - 60000);
            const entry = { title: String(e.title || ""), description: String(e.location || ""), start: start,
                            end: allDay ? start : (isNaN(end.getTime()) ? start : end), allDay: allDay, minor: false,
                            color: /^#[0-9a-fA-F]{6}$/.test(String(e.color)) ? String(e.color) : "" };
            let day = new Date(start.getFullYear(), start.getMonth(), start.getDate());
            for (let i = 0; i < 400 && day <= last; ++i) {
                const k = key(day);
                (next[k] = next[k] || []).push(entry);
                day = new Date(day.getFullYear(), day.getMonth(), day.getDate() + 1);
            }
        }
        table = next;
        revision++;
    }

    function eventsFor(date) {
        revision;
        const out = (table[key(date)] || []).concat(plugins ? plugins.eventsFor(date) : []);
        out.sort((a, b) => a.allDay !== b.allDay ? (a.allDay ? -1 : 1) : a.start - b.start);
        return out;
    }
    function countFor(date) { return eventsFor(date).length; }
    function titlesFor(date) { return eventsFor(date).map(e => e.title); }

    // asks the app for the days the grid can show (the month and its neighbours' ends)
    function refresh() {
        const from = new Date(shown.getFullYear(), shown.getMonth(), -6);
        const to = new Date(shown.getFullYear(), shown.getMonth() + 1, 14);
        // the apps are in ~/.local/bin, often not in the PATH of Plasma
        runner.connectSource(`PATH="$HOME/.local/bin:$PATH"; command -v rebreeze-calendar >/dev/null && rebreeze-calendar --events ${iso(from)} ${iso(to)}`);
    }

    onShownChanged: {
        if (plugins)
            plugins.shown = shown;
        refresh();
    }
    onPluginsChanged: {
        if (plugins)
            plugins.shown = shown;
        revision++;
    }
    Connections {
        target: own.plugins
        function onRevisionChanged() { own.revision++; }
    }
    P5Support.DataSource {
        id: runner
        engine: "executable"
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName);
            if (data["exit code"] === 0)
                own.take(data["stdout"]);
        }
    }
    Component.onCompleted: refresh()
}
