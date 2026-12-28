/*
    The month: six weeks of days, each with its events as small bars
    (all-day ones filled), "+ n more" when they do not fit, today's
    number in the accent colour, optionally the week numbers.

    Mouse: a click chooses a day, a double click makes an event there, an
    event dragged to another day moves it, the wheel turns the months.
    Keyboard: the arrows move the chosen day, Enter makes an event on it,
    Tab goes through the events.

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
    objectName: "monthView"

    // the window's state (Main.qml)
    required property var host
    readonly property string day: host.day
    readonly property string first: Dates.gridStart(day)
    readonly property var cells: (Store.revision, Store.days(first, 42, host.search))
    readonly property bool weekNumbers: Config.weekNumbers
    readonly property real gutter: weekNumbers ? Kirigami.Units.gridUnit * 1.6 : 0
    readonly property real cellWidth: (width - gutter) / 7
    readonly property real cellHeight: (height - header.height) / 6
    readonly property real chipHeight: Math.round(Kirigami.Units.gridUnit * 1.15) + 1
    readonly property real numberHeight: Kirigami.Units.gridUnit * 1.5
    // how many events a day shows before "+ n more"
    readonly property int rows: Math.max(1, Math.floor((cellHeight - numberHeight - 2) / chipHeight))

    // an event being dragged to another day
    property var dragged: null
    property string dropDay: ""

    activeFocusOnTab: true
    Accessible.role: Accessible.Table
    Accessible.name: i18nc("%1: month and year", "Month: %1", Dates.monthTitle(day))
    Accessible.description: i18n("Arrow keys choose a day, Enter makes an event, Tab goes through the events.")

    function dayAt(x, y) {
        const col = Math.floor((x - gutter) / cellWidth), row = Math.floor((y - header.height) / cellHeight);
        if (col < 0 || col > 6 || row < 0 || row > 5) return "";
        return Dates.addDays(first, row * 7 + col);
    }

    // the keyboard for the days and times, away from an event that had it
    function takeKeys() {
        forceActiveFocus();
        const item = Window.activeFocusItem;
        if (item && item !== view) item.focus = false;
    }
    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Left: host.select(Dates.addDays(day, -1)); break;
        case Qt.Key_Right: host.select(Dates.addDays(day, 1)); break;
        case Qt.Key_Up: host.select(Dates.addDays(day, -7)); break;
        case Qt.Key_Down: host.select(Dates.addDays(day, 7)); break;
        case Qt.Key_Home: host.select(Dates.weekStart(day)); break;
        case Qt.Key_End: host.select(Dates.addDays(Dates.weekStart(day), 6)); break;
        case Qt.Key_Return: case Qt.Key_Enter: host.newEvent(day, -1, -1); break;
        default: return;
        }
        event.accepted = true;
    }

    // ---- weekday names ----------------------------------------------------------------
    Row {
        id: header
        x: view.gutter
        height: Kirigami.Units.gridUnit * 1.6
        Repeater {
            model: 7
            QQC2.Label {
                required property int index
                width: view.cellWidth
                height: header.height
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: Dates.dayName((Dates.firstDayOfWeek - 1 + index) % 7 + 1, view.cellWidth < Kirigami.Units.gridUnit * 7)
                color: Style.subText
                font: Kirigami.Theme.smallFont
                elide: Text.ElideRight
            }
        }
    }

    // ---- week numbers -----------------------------------------------------------------
    Repeater {
        model: view.weekNumbers ? 6 : 0
        QQC2.Label {
            required property int index
            objectName: "week-" + index
            x: 0
            y: header.height + index * view.cellHeight + Kirigami.Units.smallSpacing
            width: view.gutter
            horizontalAlignment: Text.AlignHCenter
            text: Dates.weekNumber(Dates.addDays(view.first, index * 7))
            color: Style.subText
            font: Kirigami.Theme.smallFont
            Accessible.name: i18n("Week %1", text)
        }
    }

    // ---- the days ---------------------------------------------------------------------
    Repeater {
        model: 42
        Item {
            id: cell
            required property int index
            readonly property string iso: Dates.addDays(view.first, index)
            readonly property var info: view.cells.length > index ? view.cells[index] : ({ allDay: [], timed: [] })
            readonly property var events: info.allDay.concat(info.timed)
            readonly property bool today: iso === Dates.today
            readonly property bool chosen: iso === view.day
            readonly property bool otherMonth: Dates.month(iso) !== Dates.month(view.day)
            readonly property int shown: events.length > view.rows ? view.rows - 1 : events.length
            objectName: "day-" + iso
            x: view.gutter + (index % 7) * view.cellWidth
            y: header.height + Math.floor(index / 7) * view.cellHeight
            width: view.cellWidth
            height: view.cellHeight

            Accessible.role: Accessible.Cell
            Accessible.name: events.length > 0 ? i18ncp("%2: a date", "%2, 1 event", "%2, %1 events", events.length, Dates.longDate(iso)) : Dates.longDate(iso)

            Rectangle {
                anchors.fill: parent
                anchors.margins: 0.5
                radius: Style.radiusSmall
                color: view.dropDay === cell.iso ? Style.dropTarget
                     : cell.chosen ? Style.alpha(Style.accent, 0.10)
                     : hover.containsMouse ? Style.alpha(Style.text, 0.03) : "transparent"
                border.width: cell.chosen && view.activeFocus ? 2 : 1
                border.color: cell.chosen && view.activeFocus ? Style.accent : Style.separator
            }
            MouseArea {
                id: hover
                anchors.fill: parent
                hoverEnabled: true
                onClicked: {
                    view.takeKeys();
                    view.host.select(cell.iso);
                }
                onDoubleClicked: view.host.newEvent(cell.iso, -1, -1)
            }
            // the number of the day; today on the accent colour
            Rectangle {
                id: badge
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 3
                width: Math.max(number.implicitWidth + Kirigami.Units.smallSpacing * 2, height)
                height: view.numberHeight - 4
                radius: height / 2
                color: cell.today ? Style.accent : "transparent"
                QQC2.Label {
                    id: number
                    objectName: "number"
                    anchors.centerIn: parent
                    // the first of a month says which
                    text: Dates.dayOfMonth(cell.iso) === 1 && view.cellWidth > Kirigami.Units.gridUnit * 5
                          ? Dates.mediumDate(cell.iso).split(", ").pop() : Dates.dayOfMonth(cell.iso)
                    color: cell.today ? Style.accentText : cell.otherMonth ? Style.subText : Style.text
                    opacity: cell.otherMonth && !cell.today ? 0.7 : 1
                    font.weight: cell.today ? Font.DemiBold : Font.Normal
                }
            }
            Column {
                x: 2
                y: view.numberHeight
                width: parent.width - 3
                spacing: 1
                Repeater {
                    model: cell.events.slice(0, cell.shown)
                    EventChip {
                        required property var modelData
                        occ: modelData
                        width: parent.width
                        selected: view.host.selectedKey === modelData.key
                        opacity: view.dragged && view.dragged.key === modelData.key ? 0.4 : cell.otherMonth ? 0.7 : 1
                        dragEnabled: !modelData.readOnly && !modelData.holiday
                        onActivated: view.host.showDetails(modelData, this)
                        onEdit: view.host.editEvent(modelData)
                        onRemove: view.host.deleteEvent(modelData)
                        onMenu: (mx, my) => view.host.eventMenu(modelData, this, mx, my)
                        onDragStarted: view.dragged = modelData
                        onDragMoved: (sx, sy) => {
                            const p = view.mapFromItem(null, sx, sy);
                            view.dropDay = view.dayAt(p.x, p.y);
                        }
                        onDragEnded: cancelled => {
                            const to = view.dropDay, occ = view.dragged;
                            view.dragged = null;
                            view.dropDay = "";
                            if (!cancelled && occ && to !== "") view.host.moveDays(occ, Dates.daysBetween(cell.iso, to));
                        }
                    }
                }
                QQC2.Label {
                    objectName: "more"
                    visible: cell.events.length > cell.shown
                    x: Kirigami.Units.smallSpacing
                    width: parent.width - x
                    text: i18np("+ 1 more", "+ %1 more", cell.events.length - cell.shown)
                    font: Kirigami.Theme.smallFont
                    color: moreArea.containsMouse ? Style.accent : Style.subText
                    elide: Text.ElideRight
                    Accessible.role: Accessible.Button
                    Accessible.name: i18n("Show all events of %1", Dates.longDate(cell.iso))
                    MouseArea {
                        id: moreArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.host.openDay(cell.iso)
                    }
                }
            }
        }
    }

    // the wheel turns the months (one per notch)
    WheelHandler {
        property real rest: 0
        onWheel: event => {
            rest += event.angleDelta.y;
            while (Math.abs(rest) >= 120) {
                view.host.go(rest > 0 ? -1 : 1);
                rest -= rest > 0 ? 120 : -120;
            }
        }
    }
}
