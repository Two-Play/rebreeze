/*
    The popup: the time and date large on top, a month calendar (today filled
    with the accent, the selected day ringed, a dot for days with events,
    optionally the week numbers), the selected day's events, and a footer with
    links to the calendar app (on the selected day), the clock app and the
    date and time settings.

    Keyboard, with the focus in the calendar: the arrows move by a day or a
    week, Page Up/Down by a month (with Shift by a year), Home or T go to
    today. Escape closes the popup (Plasma).

    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras

PlasmaExtras.Representation {
    id: panel

    readonly property int pad: Kirigami.Units.largeSpacing
    readonly property var clock: root.clock
    // where the events come from (null: none)
    property var events: root.events
    readonly property bool weekNumbers: Plasmoid.configuration.showWeekNumbers

    // the day that is selected, and the month that is shown
    property date selected: clock.today
    property int shownYear: clock.today.getFullYear()
    property int shownMonth: clock.today.getMonth()
    readonly property bool onToday: sameDay(selected, clock.today)
                                    && shownYear === clock.today.getFullYear() && shownMonth === clock.today.getMonth()

    // Monday = 1 … Sunday = 0, as Date.getDay() counts
    readonly property int firstDay: Qt.locale().firstDayOfWeek % 7
    // the 42 days of the grid: the month, filled up from its neighbours
    readonly property var days: {
        const first = new Date(shownYear, shownMonth, 1);
        const lead = (first.getDay() - firstDay + 7) % 7;
        const out = [];
        for (let i = 0; i < 42; ++i)
            out.push(new Date(shownYear, shownMonth, 1 - lead + i));
        return out;
    }
    readonly property string monthTitle: new Date(shownYear, shownMonth, 1).toLocaleDateString(Qt.locale(), "MMMM yyyy")
    readonly property var selectedEvents: events ? events.eventsFor(selected) : []

    function sameDay(a, b) {
        return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
    }
    function select(date) {
        selected = new Date(date.getFullYear(), date.getMonth(), date.getDate());
        shownYear = selected.getFullYear();
        shownMonth = selected.getMonth();
    }
    function moveDays(n) {
        select(new Date(selected.getFullYear(), selected.getMonth(), selected.getDate() + n));
    }
    // by months, staying on the same day where the month has it (31 → 30, 28)
    function moveMonths(n) {
        const target = new Date(selected.getFullYear(), selected.getMonth() + n, 1);
        const last = new Date(target.getFullYear(), target.getMonth() + 1, 0).getDate();
        select(new Date(target.getFullYear(), target.getMonth(), Math.min(selected.getDate(), last)));
    }
    // only the shown month (the buttons): the selection stays
    function showMonth(n) {
        const target = new Date(shownYear, shownMonth + n, 1);
        shownYear = target.getFullYear();
        shownMonth = target.getMonth();
    }
    function goToday() { select(clock.today); }
    function dayName(date) {
        const text = date.toLocaleDateString(Qt.locale(), Locale.LongFormat);
        const n = events ? events.countFor(date) : 0;
        return n > 0 ? i18np("%2, 1 event", "%2, %1 events", n, text) : text;
    }
    function eventTime(e) {
        if (e.allDay)
            return i18n("All day");
        const from = clock.timeText(e.start, false);
        if (!e.end || isNaN(e.end.getTime()) || e.end.getTime() === e.start.getTime())
            return from;
        return i18nc("from – to, times of an event", "%1 – %2", from, clock.timeText(e.end, false));
    }

    onShownYearChanged: syncEvents()
    onShownMonthChanged: syncEvents()
    onEventsChanged: syncEvents()
    function syncEvents() {
        if (events)
            events.shown = new Date(shownYear, shownMonth, 1);
    }

    collapseMarginsHint: true
    Layout.preferredWidth: Kirigami.Units.gridUnit * 21
    Layout.minimumWidth: Layout.preferredWidth
    Layout.maximumWidth: Layout.preferredWidth
    Layout.preferredHeight: content.implicitHeight + footer.height
    Layout.minimumHeight: Layout.preferredHeight
    Layout.maximumHeight: Layout.preferredHeight

    // opens on today; a new day moves a selection that was on "today" along
    Connections {
        target: root
        function onExpandedChanged() {
            if (root.expanded) {
                panel.goToday();
                grid.forceActiveFocus(Qt.OtherFocusReason);
            }
        }
    }
    property date lastToday: clock.today
    Connections {
        target: panel.clock
        function onTodayChanged() {
            if (panel.sameDay(panel.selected, panel.lastToday))
                panel.goToday();
            panel.lastToday = panel.clock.today;
        }
    }

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: 0

        // ── the time and the date ──────────────────────────────────────────
        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: panel.pad * 1.5
            Layout.leftMargin: panel.pad * 2
            Layout.rightMargin: panel.pad * 2
            spacing: 0
            PlasmaComponents3.Label {
                objectName: "bigTime"
                Layout.fillWidth: true
                text: panel.clock.timeText(panel.clock.now, true)
                textFormat: Text.PlainText
                font.pixelSize: Math.round(Kirigami.Theme.defaultFont.pixelSize * 2.4)
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            PlasmaComponents3.Label {
                objectName: "bigDate"
                Layout.fillWidth: true
                text: panel.clock.now.toLocaleDateString(Qt.locale(), Locale.LongFormat)
                textFormat: Text.PlainText
                elide: Text.ElideRight
                opacity: 0.75
            }
        }

        // ── month, back and forth, today ───────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: panel.pad * 1.5
            Layout.leftMargin: panel.pad * 2
            Layout.rightMargin: panel.pad
            spacing: Kirigami.Units.smallSpacing
            PlasmaComponents3.Label {
                objectName: "monthTitle"
                Layout.fillWidth: true
                text: panel.monthTitle
                textFormat: Text.PlainText
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            PlasmaComponents3.ToolButton {
                objectName: "todayButton"
                // keeps its place, so the arrows do not jump
                opacity: panel.onToday ? 0 : 1
                enabled: !panel.onToday
                text: i18n("Today")
                onClicked: panel.goToday()
            }
            PlasmaComponents3.ToolButton {
                objectName: "previousMonth"
                icon.name: "go-up-symbolic"
                display: PlasmaComponents3.AbstractButton.IconOnly
                text: i18n("Previous month")
                PlasmaComponents3.ToolTip.text: text
                PlasmaComponents3.ToolTip.visible: hovered
                onClicked: panel.showMonth(-1)
            }
            PlasmaComponents3.ToolButton {
                objectName: "nextMonth"
                icon.name: "go-down-symbolic"
                display: PlasmaComponents3.AbstractButton.IconOnly
                text: i18n("Next month")
                PlasmaComponents3.ToolTip.text: text
                PlasmaComponents3.ToolTip.visible: hovered
                onClicked: panel.showMonth(1)
            }
        }

        // ── the calendar ───────────────────────────────────────────────────
        Item {
            id: grid
            objectName: "grid"
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            Layout.leftMargin: panel.pad * 1.5
            Layout.rightMargin: panel.pad * 1.5
            readonly property int columns: panel.weekNumbers ? 8 : 7
            readonly property real cellWidth: width / columns
            readonly property real cellHeight: Math.round(Kirigami.Units.gridUnit * 2.1)
            readonly property real headHeight: Math.round(Kirigami.Units.gridUnit * 1.5)
            implicitHeight: headHeight + 6 * cellHeight

            activeFocusOnTab: true
            Accessible.role: Accessible.Grouping
            Accessible.name: i18n("Calendar, %1", panel.dayName(panel.selected))
            Accessible.focusable: true
            Keys.onPressed: event => {
                const rtl = Qt.application.layoutDirection === Qt.RightToLeft;
                switch (event.key) {
                case Qt.Key_Left: panel.moveDays(rtl ? 1 : -1); break;
                case Qt.Key_Right: panel.moveDays(rtl ? -1 : 1); break;
                case Qt.Key_Up: panel.moveDays(-7); break;
                case Qt.Key_Down: panel.moveDays(7); break;
                case Qt.Key_PageUp: panel.moveMonths(event.modifiers & Qt.ShiftModifier ? -12 : -1); break;
                case Qt.Key_PageDown: panel.moveMonths(event.modifiers & Qt.ShiftModifier ? 12 : 1); break;
                case Qt.Key_Home:
                case Qt.Key_T: panel.goToday(); break;
                default: return;
                }
                event.accepted = true;
            }
            // the wheel turns the months (touchpads deliver small deltas)
            WheelHandler {
                property int delta: 0
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    if (event.angleDelta.y === 0) return;
                    delta += event.angleDelta.y;
                    const steps = Math.trunc(delta / 120);
                    if (steps === 0) return;
                    delta -= steps * 120;
                    panel.showMonth(-steps);
                }
            }

            // names of the days
            Repeater {
                model: 7
                PlasmaComponents3.Label {
                    required property int index
                    x: (index + (panel.weekNumbers ? 1 : 0)) * grid.cellWidth
                    width: grid.cellWidth
                    height: grid.headHeight
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: Qt.locale().dayName((panel.firstDay + index) % 7, Locale.ShortFormat)
                    textFormat: Text.PlainText
                    font: Kirigami.Theme.smallFont
                    opacity: 0.6
                }
            }
            // week numbers (ISO 8601: the week of the row's Thursday)
            Repeater {
                model: panel.weekNumbers ? 6 : 0
                PlasmaComponents3.Label {
                    required property int index
                    readonly property date thursday: {
                        for (let i = 0; i < 7; ++i)
                            if (panel.days[index * 7 + i].getDay() === 4)
                                return panel.days[index * 7 + i];
                        return panel.days[index * 7];
                    }
                    objectName: "week-" + index
                    x: 0
                    y: grid.headHeight + index * grid.cellHeight
                    width: grid.cellWidth
                    height: grid.cellHeight
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: panel.clock.weekNumber(thursday)
                    font: Kirigami.Theme.smallFont
                    opacity: 0.5
                    Accessible.name: i18n("Week %1", text)
                }
            }
            // the days
            Repeater {
                model: panel.days
                Item {
                    id: cell
                    required property int index
                    required property date modelData
                    readonly property bool today: panel.sameDay(modelData, panel.clock.today)
                    readonly property bool current: panel.sameDay(modelData, panel.selected)
                    readonly property bool inMonth: modelData.getMonth() === panel.shownMonth
                    readonly property int eventCount: panel.events ? panel.events.countFor(modelData) : 0
                    readonly property alias pressed: area.pressed
                    readonly property alias hovered: area.containsMouse
                    objectName: "day-" + modelData.getFullYear() + "-" + (modelData.getMonth() + 1) + "-" + modelData.getDate()

                    x: (index % 7 + (panel.weekNumbers ? 1 : 0)) * grid.cellWidth
                    y: grid.headHeight + Math.floor(index / 7) * grid.cellHeight
                    width: grid.cellWidth
                    height: grid.cellHeight
                    Accessible.role: Accessible.Button
                    Accessible.name: panel.dayName(modelData)
                    Accessible.onPressAction: panel.select(modelData)

                    // one round plate: the pointer's answer (the strengths of
                    // the panel buttons), today's fill, the selection's ring
                    Rectangle {
                        id: plate
                        anchors.centerIn: parent
                        width: Math.min(parent.width, parent.height) - 4
                        height: width
                        radius: width / 2
                        color: cell.today ? root.accent : Kirigami.Theme.textColor
                        opacity: cell.today ? (area.pressed ? 0.8 : area.containsMouse ? 0.9 : 1)
                                            : (area.pressed ? 0.14 : area.containsMouse ? 0.10 : 0)
                        Behavior on opacity { NumberAnimation { duration: 156; easing.type: Easing.OutCubic } }
                    }
                    Rectangle {
                        anchors.fill: plate
                        anchors.margins: cell.today ? -3 : 0
                        radius: width / 2
                        color: "transparent"
                        border.width: 2
                        border.color: grid.activeFocus ? Kirigami.Theme.focusColor : root.accent
                        visible: cell.current && (!cell.today || grid.activeFocus)
                    }
                    PlasmaComponents3.Label {
                        anchors.centerIn: plate
                        text: cell.modelData.getDate()
                        color: cell.today ? root.onAccent : Kirigami.Theme.textColor
                        opacity: cell.inMonth || cell.today ? 1 : 0.4
                        font.weight: cell.today ? Font.DemiBold : Font.Normal
                        font.features: { "tnum": 1 }
                    }
                    // days with events
                    Rectangle {
                        visible: cell.eventCount > 0
                        anchors.horizontalCenter: plate.horizontalCenter
                        anchors.bottom: plate.bottom
                        anchors.bottomMargin: 3
                        width: 4
                        height: 4
                        radius: 2
                        color: cell.today ? root.onAccent : root.accent
                        opacity: cell.inMonth || cell.today ? 1 : 0.5
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            panel.select(cell.modelData);
                            grid.forceActiveFocus(Qt.MouseFocusReason);
                        }
                    }
                }
            }
        }

        // ── the selected day ───────────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            implicitHeight: 1
            color: Qt.alpha(Kirigami.Theme.textColor, 0.08)
        }
        ColumnLayout {
            id: agenda
            objectName: "agenda"
            Layout.fillWidth: true
            Layout.topMargin: panel.pad
            Layout.bottomMargin: panel.pad
            Layout.leftMargin: panel.pad * 2
            Layout.rightMargin: panel.pad * 2
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents3.Label {
                objectName: "agendaTitle"
                Layout.fillWidth: true
                text: panel.sameDay(panel.selected, panel.clock.today)
                    ? i18n("Today")
                    : panel.selected.toLocaleDateString(Qt.locale(), Locale.LongFormat)
                textFormat: Text.PlainText
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            PlasmaComponents3.Label {
                objectName: "noEvents"
                Layout.fillWidth: true
                visible: panel.selectedEvents.length === 0
                text: i18n("No events")
                opacity: 0.6
            }
            Repeater {
                // more than a handful: the first ones and a count
                model: panel.selectedEvents.slice(0, 5)
                RowLayout {
                    id: entry
                    required property var modelData
                    objectName: "event"
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing
                    Accessible.role: Accessible.ListItem
                    Accessible.name: entry.modelData.title + ", " + panel.eventTime(entry.modelData)
                    Rectangle {
                        Layout.preferredWidth: 3
                        Layout.fillHeight: true
                        Layout.topMargin: 2
                        Layout.bottomMargin: 2
                        radius: 1.5
                        color: entry.modelData.color !== "" ? entry.modelData.color : root.accent
                        opacity: entry.modelData.minor ? 0.5 : 1
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        PlasmaComponents3.Label {
                            Layout.fillWidth: true
                            text: entry.modelData.title
                            // from a calendar plugin: never as markup
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            maximumLineCount: 2
                            wrapMode: Text.Wrap
                        }
                        PlasmaComponents3.Label {
                            Layout.fillWidth: true
                            text: panel.eventTime(entry.modelData)
                            textFormat: Text.PlainText
                            font: Kirigami.Theme.smallFont
                            opacity: 0.7
                        }
                    }
                }
            }
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                visible: panel.selectedEvents.length > 5
                text: i18np("and 1 more", "and %1 more", panel.selectedEvents.length - 5)
                font: Kirigami.Theme.smallFont
                opacity: 0.7
            }
        }
    }

    // ── footer: the clock app left, the settings right (as in the quick settings)
    Rectangle {
        id: footer
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Kirigami.Units.gridUnit * 2.6
        color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.55)
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 1
            color: Qt.alpha(Kirigami.Theme.textColor, 0.08)
        }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: panel.pad * 1.5
            anchors.rightMargin: panel.pad
            spacing: Kirigami.Units.smallSpacing
            PlasmaComponents3.ToolButton {
                objectName: "openCalendar"
                icon.name: "view-calendar-symbolic"
                text: i18n("Calendar")
                PlasmaComponents3.ToolTip.text: i18n("Open the calendar app on the selected day")
                PlasmaComponents3.ToolTip.visible: hovered
                onClicked: root.openCalendar(panel.selected)
            }
            PlasmaComponents3.ToolButton {
                objectName: "openClock"
                icon.name: "clock-symbolic"
                text: i18n("Alarms and timers")
                PlasmaComponents3.ToolTip.text: i18n("Open the clock app")
                PlasmaComponents3.ToolTip.visible: hovered
                onClicked: root.openClock()
            }
            Item { Layout.fillWidth: true }
            PlasmaComponents3.ToolButton {
                objectName: "openSettings"
                icon.name: "configure-symbolic"
                display: PlasmaComponents3.AbstractButton.IconOnly
                text: i18n("Date and time settings")
                PlasmaComponents3.ToolTip.text: text
                PlasmaComponents3.ToolTip.visible: hovered
                onClicked: root.openSettings()
            }
        }
    }
}
