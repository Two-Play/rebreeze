/*
    One building block in the gallery: its name, what it is for, the live
    example on the content colour, and the code to use it (folded away,
    with a copy button) – like the samples of the WinUI gallery.

    Sample {
        title: "SwitchCard"
        description: i18n("…")
        code: `SwitchCard { … }`
        SwitchCard { … }          // the live example
    }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Card {
    id: sample

    property string title
    property string description
    property string code
    // the example in a row (buttons) instead of a column (cards)
    property bool row: false
    default property alias example: area.data

    objectName: "sample-" + title
    spacing: Kirigami.Units.largeSpacing

    // a short accent frame when the search jumps here
    function flash() { flashAnim.restart(); }
    border.width: 1
    SequentialAnimation {
        id: flashAnim
        ColorAnimation { target: sample; property: "border.color"; to: Style.accent; duration: Style.fast }
        PauseAnimation { duration: 700 }
        ColorAnimation { target: sample; property: "border.color"; to: Style.cardBorder; duration: Style.animDuration * 2 }
    }

    ColumnLayout {
        spacing: 2
        Layout.fillWidth: true
        QQC2.Label {
            text: sample.title
            font.weight: Font.DemiBold
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.1
            color: Style.text
            Layout.fillWidth: true
        }
        QQC2.Label {
            visible: text !== ""
            text: sample.description
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }

    // the live example, on the colour of a page
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: area.implicitHeight + Kirigami.Units.gridUnit * 2
        radius: Style.radius
        color: Style.content
        border.color: Style.cardBorder

        GridLayout {
            id: area
            x: Kirigami.Units.gridUnit
            y: Kirigami.Units.gridUnit
            width: parent.width - Kirigami.Units.gridUnit * 2
            flow: sample.row ? GridLayout.LeftToRight : GridLayout.TopToBottom
            columns: sample.row ? 100 : 1
            rows: sample.row ? 1 : 100
            columnSpacing: Kirigami.Units.largeSpacing
            rowSpacing: Kirigami.Units.smallSpacing * 2
        }
    }

    CodeView {
        visible: sample.code !== ""
        code: sample.code
        Layout.fillWidth: true
    }
}
