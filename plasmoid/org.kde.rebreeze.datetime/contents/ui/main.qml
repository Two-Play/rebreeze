/*
    ReBreeze Date and Time

    The time, with the date below it, as a button in the panel. A click opens
    a month calendar with the day's events (from the ReBreeze calendar app and
    from Plasma's calendar plugins, if they are there) and links to the
    ReBreeze calendar and clock apps and to the date and time settings.

    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    readonly property alias clock: clock
    Clock {
        id: clock
        // seconds: when the panel shows them, and while the popup is open
        seconds: Plasmoid.configuration.showSeconds || root.expanded
        hourFormat: Plasmoid.configuration.hourFormat
    }

    // Plasma's calendar plugins (holidays, PIM events …); without the module
    // the calendar simply has no events
    Loader { id: eventsLoader; source: "EventsBackend.qml"; visible: false }
    // … and the events of the ReBreeze calendar app, if it is installed
    readonly property var events: ownEvents
    OwnEvents {
        id: ownEvents
        visible: false
        plugins: eventsLoader.status === Loader.Ready ? eventsLoader.item : null
    }
    // the app's events may have changed since the popup was last open
    onExpandedChanged: if (expanded) ownEvents.refresh()

    // The accent of "today" and of the selected day: as in the quick settings
    readonly property bool vividSelection: {
        const s = Kirigami.Theme.highlightColor.hslSaturation;
        return s > 0.5 || s < 0.08;
    }
    readonly property color accent: {
        const c = Kirigami.Theme.highlightColor;
        return vividSelection ? c : Qt.hsla(c.hslHue, 0.9, Math.min(Math.max(c.hslLightness, 0.48), 0.56), 1);
    }
    readonly property color onAccent: vividSelection
        ? Kirigami.Theme.highlightedTextColor
        : (0.2126 * accent.r + 0.7152 * accent.g + 0.0722 * accent.b > 0.62 ? "#1b1b1d" : "white")

    // what the panel shows
    readonly property string timeText: clock.timeText(clock.now, Plasmoid.configuration.showSeconds)
    readonly property string dateText: clock.dateText(clock.now, Plasmoid.configuration.dateFormat,
                                                      Plasmoid.configuration.customDateFormat)

    P5Support.DataSource {
        id: runner
        engine: "executable"
        onNewData: sourceName => disconnectSource(sourceName)
    }
    // the apps are in ~/.local/bin, often not in the PATH of Plasma
    function run(command) {
        runner.connectSource(`PATH="$HOME/.local/bin:$PATH"; ${command}`);
        root.expanded = false;
    }
    // the ReBreeze calendar on a day, to add or change events
    function openCalendar(date) { run("rebreeze-calendar --date " + ownEvents.iso(date)); }
    // the ReBreeze clock (alarms, timers, world clock), else KDE's
    function openClock() { run("rebreeze-clock || kclock"); }
    // date and time settings: the ReBreeze settings app, otherwise System Settings
    function openSettings() { run("rebreeze-settings kcm_clock || systemsettings kcm_clock"); }

    preferredRepresentation: compactRepresentation
    Plasmoid.icon: "preferences-system-time"
    Plasmoid.status: PlasmaCore.Types.ActiveStatus

    toolTipMainText: clock.now.toLocaleDateString(Qt.locale(), Locale.LongFormat)
    toolTipSubText: {
        const lines = [i18n("Week %1", clock.weekNumber(clock.now))];
        const todays = events ? events.titlesFor(clock.today) : [];
        for (const t of todays.slice(0, 3))
            lines.push(t);
        return lines.join("\n");
    }
    toolTipTextFormat: Text.PlainText

    compactRepresentation: CompactClock {}
    fullRepresentation: CalendarPanel {}
}
