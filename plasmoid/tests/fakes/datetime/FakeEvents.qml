// Stand-in for the calendar plugins (panel.sh datetime): a few fixed events
// around 24 December 2026, the day the test sets the clock to.
import QtQuick

QtObject {
    property date shown: new Date()
    property int revision: 0
    readonly property var table: ({
        "2026-12-24": [
            { title: "Team meeting <b>plain</b>", description: "", start: new Date(2026, 11, 24, 10, 0), end: new Date(2026, 11, 24, 11, 0), allDay: false, minor: false, color: "#e0a030" },
            { title: "Christmas Eve", description: "", start: new Date(2026, 11, 24), end: new Date(2026, 11, 24), allDay: true, minor: true, color: "" }
        ],
        "2026-12-25": [
            { title: "Christmas Day", description: "", start: new Date(2026, 11, 25), end: new Date(2026, 11, 25), allDay: true, minor: false, color: "" }
        ],
        "2026-12-31": [
            { title: "New Year's Eve", description: "", start: new Date(2026, 11, 31), end: new Date(2026, 11, 31), allDay: true, minor: true, color: "" }
        ]
    })
    function key(date) { return date.getFullYear() + "-" + (date.getMonth() + 1) + "-" + date.getDate(); }
    function eventsFor(date) {
        const list = (table[key(date)] || []).slice();
        list.sort((a, b) => a.allDay !== b.allDay ? (a.allDay ? -1 : 1) : a.start - b.start);
        return list;
    }
    function countFor(date) { return eventsFor(date).length; }
    function titlesFor(date) { return eventsFor(date).map(e => e.title); }
}
