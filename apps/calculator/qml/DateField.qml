/*
    A date to pick: a button with the date that opens a month calendar
    (arrows for the months before and after, today ringed, the chosen
    day in the accent colour). Dates are "yyyy-MM-dd".

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calculator
import ReBreeze.Ui

QQC2.Button {
    id: field

    property string date: Units.today()
    signal picked(string date)
    readonly property alias popup: popup

    text: Units.longDate(date)
    icon.name: "view-calendar"
    focusPolicy: Qt.StrongFocus
    implicitWidth: Math.max(implicitContentWidth + leftPadding + rightPadding, Kirigami.Units.gridUnit * 14)
    onClicked: {
        const d = field.date.split("-");
        grid.year = parseInt(d[0]);
        grid.month = parseInt(d[1]) - 1;
        popup.cursor = field.date;
        typed.text = "";
        popup.open();
    }

    // "yyyy-MM-dd" (also d.M.yyyy) to a valid date, or "": for typing
    function parse(text) {
        let m = /^\s*(\d{4})-(\d{1,2})-(\d{1,2})\s*$/.exec(text);
        let y, mo, d;
        if (m) { y = +m[1]; mo = +m[2]; d = +m[3]; }
        else if ((m = /^\s*(\d{1,2})\.(\d{1,2})\.(\d{4})\s*$/.exec(text))) { y = +m[3]; mo = +m[2]; d = +m[1]; }
        else return "";
        const date = new Date(y, mo - 1, d);
        if (date.getFullYear() !== y || date.getMonth() !== mo - 1 || date.getDate() !== d) return "";
        return iso(date);
    }
    // the day the keyboard is on: arrows move it, Enter picks it
    function pick(isoDate) {
        field.date = isoDate;
        field.picked(isoDate);
        popup.close();
    }

    function iso(d) {
        const p = n => (n < 10 ? "0" : "") + n;
        return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate());
    }

    QQC2.Popup {
        id: popup
        objectName: "calendar"
        y: field.height + 2
        padding: Kirigami.Units.largeSpacing
        modal: false
        focus: true
        // the day the arrow keys are on ("yyyy-MM-dd")
        property string cursor: ""
        function moveCursor(days) {
            const p = cursor.split("-");
            const d = new Date(+p[0], +p[1] - 1, +p[2] + days);
            cursor = field.iso(d);
            grid.year = d.getFullYear();
            grid.month = d.getMonth();
        }
        // PageUp/PageDown: month, with Shift: year
        function step(months) {
            const m = grid.year * 12 + grid.month + months;
            grid.year = Math.floor(m / 12);
            grid.month = ((m % 12) + 12) % 12;
        }
        onOpened: keys.forceActiveFocus()
        background: Rectangle {
            radius: Style.radiusLarge
            color: Style.raisedSolid
            border.color: Style.cardBorder
        }

        contentItem: ColumnLayout {
            id: keys
            spacing: Kirigami.Units.smallSpacing
            focus: true
            Keys.onPressed: event => {
                if (event.key === Qt.Key_PageUp) { popup.step(event.modifiers & Qt.ShiftModifier ? -12 : -1); event.accepted = true; }
                else if (event.key === Qt.Key_PageDown) { popup.step(event.modifiers & Qt.ShiftModifier ? 12 : 1); event.accepted = true; }
                else if (typed.activeFocus) return;   // the arrow keys belong to the text then
                else if (event.key === Qt.Key_Left) { popup.moveCursor(-1); event.accepted = true; }
                else if (event.key === Qt.Key_Right) { popup.moveCursor(1); event.accepted = true; }
                else if (event.key === Qt.Key_Up) { popup.moveCursor(-7); event.accepted = true; }
                else if (event.key === Qt.Key_Down) { popup.moveCursor(7); event.accepted = true; }
                else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && popup.cursor !== "") {
                    field.pick(popup.cursor);
                    event.accepted = true;
                }
            }
            RowLayout {
                Layout.fillWidth: true
                QQC2.Label {
                    objectName: "monthTitle"
                    text: Units.monthTitle(grid.year, grid.month + 1)
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.smallSpacing
                }
                QQC2.ToolButton {
                    icon.name: "arrow-left-double"
                    display: QQC2.AbstractButton.IconOnly
                    text: i18n("Previous year")
                    onClicked: popup.step(-12)
                }
                QQC2.ToolButton {
                    icon.name: "go-up"
                    display: QQC2.AbstractButton.IconOnly
                    text: i18n("Previous month")
                    onClicked: popup.step(-1)
                }
                QQC2.ToolButton {
                    icon.name: "go-down"
                    display: QQC2.AbstractButton.IconOnly
                    text: i18n("Next month")
                    onClicked: popup.step(1)
                }
                QQC2.ToolButton {
                    icon.name: "arrow-right-double"
                    display: QQC2.AbstractButton.IconOnly
                    text: i18n("Next year")
                    onClicked: popup.step(12)
                }
            }
            // a date can also be typed: 2026-12-24 or 24.12.2026, Enter takes it
            QQC2.TextField {
                id: typed
                objectName: "typedDate"
                placeholderText: i18n("Type a date, such as 2026-12-24")
                Accessible.name: i18n("Date")
                Layout.fillWidth: true
                color: field.parse(text) !== "" || text === "" ? Style.text : Style.negative
                onAccepted: {
                    const d = field.parse(text);
                    if (d !== "") field.pick(d);
                }
            }
            QQC2.DayOfWeekRow {
                locale: grid.locale
                Layout.fillWidth: true
                delegate: QQC2.Label {
                    required property string shortName
                    text: shortName
                    color: Style.subText
                    horizontalAlignment: Text.AlignHCenter
                }
            }
            QQC2.MonthGrid {
                id: grid
                objectName: "monthGrid"
                locale: Qt.locale()
                Layout.preferredWidth: Kirigami.Units.gridUnit * 14
                Layout.preferredHeight: Kirigami.Units.gridUnit * 11
                delegate: QQC2.AbstractButton {
                    id: day
                    required property var model
                    readonly property string iso: field.iso(model.date)
                    readonly property bool chosen: iso === field.date
                    readonly property bool cursor: popup.visible && iso === popup.cursor
                    hoverEnabled: true
                    focusPolicy: Qt.NoFocus
                    opacity: model.month === grid.month ? 1 : 0.45
                    onClicked: field.pick(iso)
                    background: Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(parent.width, parent.height)
                        height: width
                        radius: width / 2
                        color: day.chosen ? Style.accent : day.hovered ? Style.navHover : "transparent"
                        // today ringed; the day of the keyboard framed
                        border.width: day.cursor ? 2 : day.model.today && !day.chosen ? 1 : 0
                        border.color: Style.accent
                    }
                    contentItem: QQC2.Label {
                        text: day.model.day
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        color: day.chosen ? Style.accentText : Style.text
                    }
                }
            }
        }
    }
}
