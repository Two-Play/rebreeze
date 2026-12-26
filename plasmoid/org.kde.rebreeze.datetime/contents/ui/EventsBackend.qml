/*
    The events of the calendar, from Plasma's calendar plugins (holidays, PIM
    events, astronomical events …: whatever is installed and switched on in
    the configuration). Loaded on its own: without the module the calendar
    works, it just has no events.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.workspace.calendar as PlasmaCalendar

Item {
    id: backend

    // the month the calendar shows: the plugins load the events around it
    property date shown: new Date()
    // goes up whenever the events may have changed (bind to it)
    property int revision: 0
    // the plugins there are, for the configuration page
    readonly property alias plugins: manager.model

    // the events of a day as plain objects, all-day ones first, then by time
    function eventsFor(date) {
        revision;
        const list = calendar.daysModel.eventsForDate(date) || [];
        const out = [];
        for (let i = 0; i < list.length; ++i) {
            const e = list[i];
            out.push({ title: String(e.title || ""), description: String(e.description || ""),
                       start: e.startDateTime, end: e.endDateTime, allDay: e.isAllDay === true,
                       minor: e.isMinor === true, color: String(e.eventColor || "") });
        }
        out.sort((a, b) => a.allDay !== b.allDay ? (a.allDay ? -1 : 1) : a.start - b.start);
        return out;
    }
    function countFor(date) { return eventsFor(date).length; }
    function titlesFor(date) { return eventsFor(date).map(e => e.title); }

    onShownChanged: calendar.displayedDate = new Date(shown.getFullYear(), shown.getMonth(), 1)

    PlasmaCalendar.EventPluginsManager {
        id: manager
        enabledPlugins: Plasmoid.configuration.enabledCalendarPlugins
    }
    PlasmaCalendar.Calendar {
        id: calendar
        days: 7
        weeks: 6
        firstDayOfWeek: Qt.locale().firstDayOfWeek
        today: root.clock.today
        Component.onCompleted: daysModel.setPluginsManager(manager)
    }
    Connections {
        target: calendar.daysModel
        function onAgendaUpdated() { backend.revision++; }
        function onDataChanged() { backend.revision++; }
        function onModelReset() { backend.revision++; }
    }
}
