/*
    A day to type or to pick: a text field ("24/12/2026", "24.12.2026" or
    "2026-12-24") with a button that opens a month to choose from. Up and
    down move it by a day. `day` is "yyyy-MM-dd".

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calendar
import ReBreeze.Ui

RowLayout {
    id: field

    property string day: Dates.today
    signal edited(string day)
    readonly property bool valid: Dates.parseDate(input.text) !== ""
    readonly property alias input: input
    readonly property alias popup: popup
    property string name: i18n("Date")

    spacing: 2

    function show() { input.text = Dates.shortDate(day); }
    function set(d) {
        if (d === "" || d === day) { show(); return; }
        day = d;
        show();
        edited(d);
    }
    onDayChanged: if (!input.activeFocus) show()
    Component.onCompleted: show()

    QQC2.TextField {
        id: input
        Layout.fillWidth: true
        implicitWidth: Kirigami.Units.gridUnit * 8
        color: field.valid ? Style.text : Style.negative
        selectByMouse: true
        Accessible.name: field.name
        Accessible.description: i18n("A date, such as %1. Up and down change it by a day.", Dates.shortDate(Dates.today))
        onEditingFinished: field.set(Dates.parseDate(text))
        Keys.onUpPressed: field.set(Dates.addDays(field.day, 1))
        Keys.onDownPressed: field.set(Dates.addDays(field.day, -1))
    }
    BarButton {
        objectName: "pickDate"
        icon.name: "view-calendar"
        text: i18n("Choose a day")
        onClicked: {
            month.day = field.day;
            popup.open();
        }
    }

    QQC2.Popup {
        id: popup
        y: field.height + 2
        padding: Kirigami.Units.largeSpacing
        focus: true
        background: Rectangle {
            radius: Style.radiusLarge
            color: Style.raisedSolid
            border.color: Style.cardBorder
        }
        onOpened: month.forceActiveFocus()
        contentItem: MiniMonth {
            id: month
            implicitWidth: Kirigami.Units.gridUnit * 15
            chosen: field.day
            onPicked: d => {
                field.set(d);
                popup.close();
            }
        }
    }
}
