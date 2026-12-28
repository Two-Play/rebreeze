/*
    A small month to choose a day from: in the sidebar (the day the views
    show) and in the date fields. Today is ringed, the chosen day filled,
    days with events have a dot (when `dots` is on). Arrow keys move by a
    day or a week, Page Up/Down by a month, Enter picks.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calendar
import ReBreeze.Ui

FocusScope {
    id: mini

    // the day the keyboard is on (and the month shown), and the chosen day
    property string day: Dates.today
    property string chosen: ""
    property bool dots: false
    signal picked(string day)

    readonly property string first: Dates.gridStart(day)
    readonly property var marks: dots ? (Store.revision, Store.days(first, 42)) : []
    implicitHeight: column.implicitHeight
    implicitWidth: Kirigami.Units.gridUnit * 14
    activeFocusOnTab: true
    Accessible.role: Accessible.Grouping
    Accessible.name: i18nc("%1: month and year", "Month: %1", Dates.monthTitle(day))

    function move(days) { day = Dates.addDays(day, days); }
    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Left: move(-1); break;
        case Qt.Key_Right: move(1); break;
        case Qt.Key_Up: move(-7); break;
        case Qt.Key_Down: move(7); break;
        case Qt.Key_PageUp: day = Dates.addMonths(day, event.modifiers & Qt.ShiftModifier ? -12 : -1); break;
        case Qt.Key_PageDown: day = Dates.addMonths(day, event.modifiers & Qt.ShiftModifier ? 12 : 1); break;
        case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space: mini.picked(day); break;
        default: return;
        }
        event.accepted = true;
    }

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: 0
            QQC2.Label {
                objectName: "miniTitle"
                text: Dates.monthTitle(mini.day)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.smallSpacing
            }
            BarButton {
                objectName: "miniPrevious"
                icon.name: "go-up"
                text: i18n("Previous month")
                onClicked: mini.day = Dates.addMonths(mini.day, -1)
            }
            BarButton {
                objectName: "miniNext"
                icon.name: "go-down"
                text: i18n("Next month")
                onClicked: mini.day = Dates.addMonths(mini.day, 1)
            }
        }
        Grid {
            id: grid
            Layout.fillWidth: true
            columns: 7
            readonly property real cell: Math.floor(width / 7)
            Repeater {
                model: 7
                QQC2.Label {
                    required property int index
                    width: grid.cell
                    horizontalAlignment: Text.AlignHCenter
                    text: Dates.dayName((Dates.firstDayOfWeek - 1 + index) % 7 + 1, true).substring(0, 2)
                    font: Kirigami.Theme.smallFont
                    color: Style.subText
                }
            }
            Repeater {
                model: 42
                Item {
                    id: cell
                    required property int index
                    readonly property string iso: Dates.addDays(mini.first, index)
                    readonly property bool today: iso === Dates.today
                    readonly property bool isChosen: iso === mini.chosen
                    readonly property bool cursor: iso === mini.day && mini.activeFocus
                    readonly property bool marked: mini.dots && mini.marks.length > index
                                                   && mini.marks[index].allDay.length + mini.marks[index].timed.length > 0
                    objectName: "mini-" + iso
                    width: grid.cell
                    height: grid.cell
                    opacity: Dates.month(iso) === Dates.month(mini.day) ? 1 : 0.45
                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(parent.width, parent.height) - 2
                        height: width
                        radius: width / 2
                        color: cell.isChosen ? Style.accent : area.containsMouse ? Style.navHover : "transparent"
                        border.width: cell.cursor ? 2 : cell.today && !cell.isChosen ? 1 : 0
                        border.color: Style.accent
                    }
                    QQC2.Label {
                        anchors.centerIn: parent
                        text: Dates.dayOfMonth(cell.iso)
                        font: Kirigami.Theme.smallFont
                        color: cell.isChosen ? Style.accentText : Style.text
                    }
                    Rectangle {
                        visible: cell.marked && !cell.isChosen
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        width: 4
                        height: 4
                        radius: 2
                        color: Style.accent
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            mini.day = cell.iso;
                            mini.picked(cell.iso);
                        }
                    }
                }
            }
        }
    }
    // the wheel turns the months
    WheelHandler {
        property real rest: 0
        onWheel: event => {
            rest += event.angleDelta.y;
            while (Math.abs(rest) >= 120) {
                mini.day = Dates.addMonths(mini.day, rest > 0 ? -1 : 1);
                rest -= rest > 0 ? 120 : -120;
            }
        }
    }
}
