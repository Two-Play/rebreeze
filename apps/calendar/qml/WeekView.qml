/*
    The week (seven days, three in a narrow window) and the day: the days
    side by side, all-day events in a row on top, below it the hours with
    the timed events; events at the same time share the width. A line
    shows the time now.

    Mouse: a drag over free time makes an event of that length, a double
    click one of the usual length; an event is moved by dragging it (also
    to another day) and made longer or shorter at its lower edge, in
    steps of a quarter of an hour.
    Keyboard: Left and Right choose the day, Up and Down the time (half
    hours), Enter makes an event there; on an event (Tab) Enter edits it,
    Delete removes it, Ctrl+arrows move it, Ctrl+Shift+Up/Down change
    its length.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calendar
import ReBreeze.Ui

FocusScope {
    id: view
    objectName: "weekView"

    required property var host
    // 7 (a week), 3 or 1
    property int count: 7
    readonly property string day: host.day
    readonly property string first: count === 7 ? Dates.weekStart(day) : day
    readonly property var cells: (Store.revision, Store.days(first, count, host.search))
    readonly property real gutter: Kirigami.Units.gridUnit * 3.2
    readonly property real columnWidth: (width - gutter) / count
    readonly property real hourHeight: Kirigami.Units.gridUnit * 2.6
    readonly property int snap: 15
    // the time the keyboard is on, minutes since midnight
    property int cursor: Math.max(0, Math.min(23 * 60, Config.dayStartsAt * 60 + 120))
    // the most all-day events of a day, at most three rows are shown
    readonly property int allDayRows: {
        let n = 0;
        for (const c of cells) n = Math.max(n, c.allDay.length);
        return Math.min(n, 3);
    }
    readonly property alias timeline: timeline

    // what the mouse is doing: null, or {kind: "new"|"move"|"resize", …}
    property var drag: null

    activeFocusOnTab: true
    Accessible.role: Accessible.Table
    Accessible.name: count === 1 ? Dates.longDate(day) : i18nc("%1: the days of a week", "Week: %1", Dates.weekTitle(first, Dates.addDays(first, count - 1)))
    Accessible.description: i18n("Left and Right choose the day, Up and Down the time, Enter makes an event there, Tab goes through the events.")

    function minuteAt(y) { return Math.max(0, Math.min(24 * 60, y / hourHeight * 60)); }
    function snapped(m) { return Math.max(0, Math.min(24 * 60, Math.round(m / snap) * snap)); }
    function columnAt(x) { return Math.max(0, Math.min(count - 1, Math.floor(x / columnWidth))); }
    function showMinute(m) {
        const y = m / 60 * hourHeight;
        if (y < timeline.contentY) timeline.contentY = Math.max(0, y - hourHeight / 2);
        else if (y + hourHeight / 2 > timeline.contentY + timeline.height)
            timeline.contentY = Math.min(timeline.contentHeight - timeline.height, y + hourHeight - timeline.height);
    }
    function isoTime(dayIso, minute) {
        // 24:00 is midnight of the next day
        if (minute >= 24 * 60) return Dates.addDays(dayIso, 1) + "T00:00";
        const p = n => (n < 10 ? "0" : "") + n;
        return dayIso + "T" + p(Math.floor(minute / 60)) + ":" + p(minute % 60);
    }
    // moves an event by days and minutes, or changes its end (keyboard and mouse)
    // the keyboard for the days and times, away from an event that had it
    function takeKeys() {
        forceActiveFocus();
        const item = Window.activeFocusItem;
        if (item && item !== view) item.focus = false;
    }
    // the event that had the keyboard when it was moved
    property string keepFocus: ""
    function shift(occ, days, minutes, lengthBy) {
        if (occ.readOnly || occ.holiday) return;
        const length = (occ.endMs - occ.startMs) / 60000;
        let start = occ.startMinute + minutes;
        // stays on its day
        start = Math.max(0, Math.min(24 * 60 - snap, start));
        const newLength = Math.max(snap, length + lengthBy);
        const startDay = Dates.addDays(occ.startDay, days);
        const end = start + newLength;
        host.moveEvent(occ, isoTime(startDay, start), isoTime(Dates.addDays(startDay, Math.floor(end / (24 * 60))), end % (24 * 60)));
    }

    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Left: host.select(Dates.addDays(day, -1)); break;
        case Qt.Key_Right: host.select(Dates.addDays(day, 1)); break;
        case Qt.Key_Up: cursor = Math.max(0, cursor - 30); showMinute(cursor); break;
        case Qt.Key_Down: cursor = Math.min(23 * 60 + 30, cursor + 30); showMinute(cursor + 30); break;
        case Qt.Key_Home: host.select(first); break;
        case Qt.Key_End: host.select(Dates.addDays(first, count - 1)); break;
        case Qt.Key_Return: case Qt.Key_Enter: host.newEvent(day, cursor, -1); break;
        default: return;
        }
        event.accepted = true;
    }

    // ---- the days' names and numbers --------------------------------------------------
    Item {
        id: header
        width: parent.width
        height: Kirigami.Units.gridUnit * 2.9
        QQC2.Label {
            visible: Config.weekNumbers
            objectName: "weekNumber"
            width: view.gutter
            height: parent.height
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: i18nc("short for week number, as in W52", "W%1", Dates.weekNumber(view.first))
            color: Style.subText
            font: Kirigami.Theme.smallFont
        }
        Repeater {
            model: view.count
            Item {
                id: head
                required property int index
                readonly property string iso: Dates.addDays(view.first, index)
                readonly property bool today: iso === Dates.today
                readonly property bool chosen: iso === view.day
                objectName: "head-" + iso
                x: view.gutter + index * view.columnWidth
                width: view.columnWidth
                height: header.height
                Accessible.role: Accessible.ColumnHeader
                Accessible.name: Dates.longDate(iso)
                Column {
                    anchors.centerIn: parent
                    spacing: 1
                    QQC2.Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Dates.dayName(Dates.dayOfWeek(head.iso), view.columnWidth < Kirigami.Units.gridUnit * 7)
                        color: head.today ? Style.accent : Style.subText
                        font: Kirigami.Theme.smallFont
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.max(num.implicitWidth + Kirigami.Units.smallSpacing * 3, height)
                        height: Kirigami.Units.gridUnit * 1.5
                        radius: height / 2
                        color: head.today ? Style.accent : headArea.containsMouse ? Style.navHover : "transparent"
                        border.width: head.chosen && !head.today ? 1 : 0
                        border.color: Style.accent
                        QQC2.Label {
                            id: num
                            anchors.centerIn: parent
                            text: Dates.dayOfMonth(head.iso)
                            color: head.today ? Style.accentText : Style.text
                            font.weight: Font.DemiBold
                        }
                    }
                }
                MouseArea {
                    id: headArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: view.host.select(head.iso)
                    onDoubleClicked: view.host.openDay(head.iso)
                }
            }
        }
    }

    // ---- all-day events ---------------------------------------------------------------
    Item {
        id: allDay
        objectName: "allDayRow"
        y: header.height
        width: parent.width
        readonly property real chip: Math.round(Kirigami.Units.gridUnit * 1.15) + 1
        height: view.allDayRows > 0 ? view.allDayRows * chip + Kirigami.Units.smallSpacing * 2 : Kirigami.Units.smallSpacing
        QQC2.Label {
            visible: view.allDayRows > 0
            width: view.gutter - Kirigami.Units.smallSpacing
            y: Kirigami.Units.smallSpacing
            horizontalAlignment: Text.AlignRight
            text: i18n("All day")
            font: Kirigami.Theme.smallFont
            color: Style.subText
            elide: Text.ElideRight
        }
        Repeater {
            model: view.count
            Item {
                id: slot
                required property int index
                readonly property string iso: Dates.addDays(view.first, index)
                readonly property var events: view.cells.length > index ? view.cells[index].allDay : []
                readonly property int shown: events.length > 3 ? 2 : events.length
                x: view.gutter + index * view.columnWidth
                y: Kirigami.Units.smallSpacing
                width: view.columnWidth
                height: allDay.height
                MouseArea {
                    anchors.fill: parent
                    onDoubleClicked: view.host.newEvent(slot.iso, -1, -1)
                    onClicked: view.host.select(slot.iso)
                }
                Column {
                    x: 1
                    width: parent.width - 2
                    spacing: 1
                    Repeater {
                        model: slot.events.slice(0, slot.shown)
                        EventChip {
                            required property var modelData
                            occ: modelData
                            width: parent.width
                            selected: view.host.selectedKey === modelData.key
                            dragEnabled: false
                            onActivated: view.host.showDetails(modelData, this)
                            onEdit: view.host.editEvent(modelData)
                            onRemove: view.host.deleteEvent(modelData)
                            onMenu: (mx, my) => view.host.eventMenu(modelData, this, mx, my)
                        }
                    }
                    QQC2.Label {
                        visible: slot.events.length > slot.shown
                        x: Kirigami.Units.smallSpacing
                        text: i18np("+ 1 more", "+ %1 more", slot.events.length - slot.shown)
                        font: Kirigami.Theme.smallFont
                        color: Style.subText
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.host.openAgenda(slot.iso)
                        }
                    }
                }
            }
        }
    }
    Rectangle {
        y: allDay.y + allDay.height
        width: parent.width
        height: 1
        color: Style.separator
    }

    // ---- the hours --------------------------------------------------------------------
    Flickable {
        id: timeline
        objectName: "timeline"
        y: allDay.y + allDay.height + 1
        width: parent.width
        height: parent.height - y
        contentWidth: width
        contentHeight: view.hourHeight * 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // dragging makes and moves events, it does not scroll
        interactive: false
        QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
        Component.onCompleted: contentY = Math.max(0, Math.min(contentHeight - height, Config.dayStartsAt * view.hourHeight))
        onHeightChanged: contentY = Math.max(0, Math.min(contentHeight - height, contentY))

        // hour lines and their labels
        Repeater {
            model: 24
            Item {
                required property int index
                y: index * view.hourHeight
                width: timeline.width
                height: view.hourHeight
                Rectangle {
                    x: view.gutter
                    width: parent.width - view.gutter
                    height: 1
                    color: Style.separator
                    visible: index > 0
                }
                QQC2.Label {
                    visible: index > 0
                    width: view.gutter - Kirigami.Units.smallSpacing
                    y: -height / 2
                    horizontalAlignment: Text.AlignRight
                    text: Dates.hourText(index)
                    font: Kirigami.Theme.smallFont
                    color: Style.subText
                }
            }
        }

        // free time: a drag makes an event, a double click too
        MouseArea {
            id: ground
            objectName: "ground"
            x: view.gutter
            width: timeline.width - view.gutter
            height: timeline.contentHeight
            preventStealing: true
            property real pressY
            onPressed: e => {
                view.takeKeys();
                pressY = e.y;
                view.host.select(Dates.addDays(view.first, view.columnAt(e.x)));
                view.cursor = Math.floor(view.minuteAt(e.y) / 30) * 30;
            }
            onPositionChanged: e => {
                if (!pressed) return;
                if (!view.drag && Math.abs(e.y - pressY) < Kirigami.Units.gridUnit * 0.5) return;
                const a = view.snapped(view.minuteAt(pressY)), b = view.snapped(view.minuteAt(e.y));
                view.drag = { kind: "new", column: view.columnAt(e.x), top: Math.min(a, b), bottom: Math.max(a, b) };
            }
            onReleased: e => {
                const d = view.drag;
                view.drag = null;
                if (d && d.kind === "new" && d.bottom - d.top >= view.snap)
                    view.host.newEvent(Dates.addDays(view.first, d.column), d.top, d.bottom);
            }
            onCanceled: view.drag = null
            onDoubleClicked: e => view.host.newEvent(Dates.addDays(view.first, view.columnAt(e.x)),
                                                     Math.floor(view.minuteAt(e.y) / 30) * 30, -1)
            onWheel: w => {
                // Shift or a sideways wheel: the next days; else the hours
                if ((w.modifiers & Qt.ShiftModifier) || Math.abs(w.angleDelta.x) > Math.abs(w.angleDelta.y)) {
                    const d = w.angleDelta.x !== 0 ? w.angleDelta.x : w.angleDelta.y;
                    if (Math.abs(d) >= 120) view.host.go(d > 0 ? -1 : 1);
                } else {
                    timeline.contentY = Math.max(0, Math.min(timeline.contentHeight - timeline.height, timeline.contentY - w.angleDelta.y));
                }
            }
        }

        // the days
        Repeater {
            model: view.count
            Item {
                id: column
                required property int index
                readonly property string iso: Dates.addDays(view.first, index)
                readonly property var events: view.cells.length > index ? view.cells[index].timed : []
                objectName: "column-" + iso
                x: view.gutter + index * view.columnWidth
                width: view.columnWidth
                height: timeline.contentHeight

                Rectangle {
                    width: 1
                    height: parent.height
                    color: Style.separator
                }
                // today, softly; the chosen day and time of the keyboard
                Rectangle {
                    anchors.fill: parent
                    anchors.leftMargin: 1
                    visible: column.iso === Dates.today
                    color: Style.alpha(Style.accent, 0.05)
                }
                Rectangle {
                    objectName: "cursor"
                    visible: view.activeFocus && column.iso === view.day
                    x: 2
                    y: view.cursor / 60 * view.hourHeight + 1
                    width: parent.width - 4
                    height: view.hourHeight / 2 - 2
                    radius: Style.radiusSmall
                    color: Style.alpha(Style.accent, 0.12)
                    border.width: 2
                    border.color: Style.accent
                }

                Repeater {
                    model: column.events
                    Rectangle {
                        id: block
                        required property var modelData
                        readonly property var occ: modelData
                        readonly property bool moving: view.drag && view.drag.key === occ.key
                        readonly property bool selected: view.host.selectedKey === occ.key
                        readonly property real slotWidth: (column.width - 3) / occ.cols
                        objectName: "event-" + occ.uid
                        x: 2 + occ.col * slotWidth
                        y: occ.top / 60 * view.hourHeight + 1
                        width: slotWidth - 1
                        height: Math.max((occ.bottom - occ.top) / 60 * view.hourHeight - 2, Kirigami.Units.gridUnit * 1.1)
                        radius: Style.radiusSmall
                        color: Style.alpha(Qt.color(occ.color), selected ? 0.5 : area.containsMouse ? 0.38 : 0.28)
                        border.width: activeFocus ? 2 : 0
                        border.color: Style.accent
                        opacity: moving ? 0.35 : 1
                        clip: true
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: i18nc("%1: title of an event, %2: its time", "%1, %2", occ.title, occ.timeText)
                        Accessible.description: occ.location
                        Accessible.onPressAction: view.host.showDetails(occ, block)

                        // moved with the keyboard: the event keeps the keyboard at its new place
                        Component.onCompleted: if (view.keepFocus === occ.key) { view.keepFocus = ""; forceActiveFocus(); }
                        Keys.onPressed: event => {
                            const ctrl = event.modifiers & Qt.ControlModifier, shift = event.modifiers & Qt.ShiftModifier;
                            if (ctrl) view.keepFocus = occ.key;
                            if (event.key === Qt.Key_Escape) view.takeKeys();
                            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) view.host.editEvent(occ);
                            else if (event.key === Qt.Key_Space) view.host.showDetails(occ, block);
                            else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) view.host.deleteEvent(occ);
                            else if (event.key === Qt.Key_Menu) view.host.eventMenu(occ, block, width / 2, height / 2);
                            else if (ctrl && shift && event.key === Qt.Key_Down) view.shift(occ, 0, 0, view.snap);
                            else if (ctrl && shift && event.key === Qt.Key_Up) view.shift(occ, 0, 0, -view.snap);
                            else if (ctrl && event.key === Qt.Key_Down) view.shift(occ, 0, view.snap, 0);
                            else if (ctrl && event.key === Qt.Key_Up) view.shift(occ, 0, -view.snap, 0);
                            else if (ctrl && event.key === Qt.Key_Left) view.shift(occ, -1, 0, 0);
                            else if (ctrl && event.key === Qt.Key_Right) view.shift(occ, 1, 0, 0);
                            else return;
                            event.accepted = true;
                        }

                        Rectangle {
                            width: 3
                            height: parent.height
                            color: block.occ.color
                            visible: !block.occ.continuesBefore
                        }
                        Column {
                            x: Kirigami.Units.smallSpacing * 2
                            y: 2
                            width: parent.width - x - 2
                            QQC2.Label {
                                width: parent.width
                                textFormat: Text.PlainText
                                text: block.occ.title
                                font.weight: Font.DemiBold
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                elide: Text.ElideRight
                                color: Style.text
                            }
                            QQC2.Label {
                                width: parent.width
                                visible: block.height > Kirigami.Units.gridUnit * 2.1
                                textFormat: Text.PlainText
                                text: block.occ.timeText + (block.occ.location !== "" ? " · " + block.occ.location : "")
                                font: Kirigami.Theme.smallFont
                                elide: Text.ElideRight
                                color: Style.text
                                opacity: 0.8
                            }
                        }

                        MouseArea {
                            id: area
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            preventStealing: true
                            readonly property bool canChange: !block.occ.readOnly && !block.occ.holiday
                            // the lower edge changes the length
                            readonly property bool resizable: canChange && block.occ.continuesAfter !== true
                            readonly property bool atEdge: resizable && containsMouse && mouseY > area.height - 6
                            cursorShape: atEdge || (view.drag && view.drag.kind === "resize") ? Qt.SizeVerCursor : Qt.ArrowCursor
                            property point pressAt
                            property bool edge: false
                            onPressed: e => {
                                block.forceActiveFocus();
                                if (e.button === Qt.RightButton) { view.host.eventMenu(block.occ, block, e.x, e.y); return; }
                                pressAt = mapToItem(ground, e.x, e.y);
                                edge = resizable && e.y > area.height - 6;
                            }
                            onPositionChanged: e => {
                                if (!(pressedButtons & Qt.LeftButton) || !canChange) return;
                                const p = mapToItem(ground, e.x, e.y);
                                if (!view.drag && Math.abs(p.x - pressAt.x) + Math.abs(p.y - pressAt.y) < Kirigami.Units.gridUnit * 0.5) return;
                                const o = block.occ, length = o.bottom - o.top;
                                if (edge) {
                                    const bottom = Math.max(o.top + view.snap, view.snapped(view.minuteAt(p.y)));
                                    view.drag = { kind: "resize", key: o.key, column: column.index, top: o.top, bottom: bottom };
                                } else {
                                    const by = view.snapped((p.y - pressAt.y) / view.hourHeight * 60);
                                    const top = Math.max(0, Math.min(24 * 60 - view.snap, o.top + by));
                                    view.drag = { kind: "move", key: o.key, column: view.columnAt(p.x), top: top, bottom: Math.min(24 * 60, top + length),
                                                  days: view.columnAt(p.x) - column.index, minutes: top - o.top };
                                }
                            }
                            onReleased: e => {
                                const d = view.drag;
                                view.drag = null;
                                if (e.button !== Qt.LeftButton) return;
                                if (!d) { view.host.showDetails(block.occ, block); return; }
                                if (d.kind === "resize") view.shift(block.occ, 0, 0, d.bottom - block.occ.bottom);
                                else if (d.days !== 0 || d.minutes !== 0) view.shift(block.occ, d.days, d.minutes, 0);
                            }
                            onCanceled: view.drag = null
                            onDoubleClicked: e => { if (e.button === Qt.LeftButton) view.host.editEvent(block.occ); }
                        }
                    }
                }
            }
        }

        // what a drag would make: the new event, or the event at its new place
        Rectangle {
            objectName: "dragPreview"
            visible: view.drag !== null
            x: view.gutter + (view.drag ? view.drag.column : 0) * view.columnWidth + 2
            y: (view.drag ? view.drag.top : 0) / 60 * view.hourHeight + 1
            width: view.columnWidth - 4
            height: Math.max(((view.drag ? view.drag.bottom - view.drag.top : 0)) / 60 * view.hourHeight - 2, 4)
            radius: Style.radiusSmall
            color: Style.alpha(Style.accent, 0.3)
            border.color: Style.accent
            QQC2.Label {
                x: Kirigami.Units.smallSpacing
                y: 2
                visible: view.drag !== null
                text: view.drag ? i18nc("from – to, the times of an event", "%1 – %2", Dates.timeText(view.drag.top), Dates.timeText(view.drag.bottom % (24 * 60))) : ""
                font: Kirigami.Theme.smallFont
                color: Style.text
            }
        }

        // now
        Rectangle {
            objectName: "nowLine"
            readonly property int column: Dates.daysBetween(view.first, Dates.today)
            visible: column >= 0 && column < view.count
            x: view.gutter + column * view.columnWidth
            y: Dates.nowMinute / 60 * view.hourHeight - 1
            width: view.columnWidth
            height: 2
            color: Style.negative
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: -4
                width: 8
                height: 8
                radius: 4
                color: Style.negative
            }
        }
    }
}
