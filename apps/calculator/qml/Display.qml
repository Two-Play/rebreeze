/*
    The calculator's display: the expression in small grey letters, the
    number (or the error) large below it, right-aligned; long numbers
    get a smaller font instead of being cut off. Right-click for copy and
    paste.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calculator
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

Item {
    id: display

    property string expression: Calc.expression
    property string value: Calc.display
    property bool error: Calc.error
    // the size of the number when it fits
    property real largest: Kirigami.Units.gridUnit * 2.9
    readonly property alias number: number
    readonly property alias menu: menu

    implicitHeight: expressionLabel.implicitHeight + largest * 1.35 + Kirigami.Units.smallSpacing

    QQC2.Label {
        id: expressionLabel
        objectName: "expression"
        anchors { left: parent.left; right: parent.right; top: parent.top }
        anchors.leftMargin: Kirigami.Units.largeSpacing
        anchors.rightMargin: Kirigami.Units.largeSpacing
        horizontalAlignment: Text.AlignRight
        // the beginning goes, the end (where one types) stays
        elide: Text.ElideLeft
        text: display.expression
        color: Style.subText
        // keeps its height when empty, so the number does not jump
        height: Math.max(implicitHeight, fontMetrics.height)
        FontMetrics { id: fontMetrics; font: expressionLabel.font }
    }

    Text {
        id: number
        objectName: "number"
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; top: expressionLabel.bottom }
        anchors.leftMargin: Kirigami.Units.largeSpacing
        anchors.rightMargin: Kirigami.Units.largeSpacing
        text: display.value
        textFormat: Text.PlainText
        color: Style.text
        horizontalAlignment: Text.AlignRight
        verticalAlignment: Text.AlignVCenter
        font.weight: Font.DemiBold
        font.pixelSize: display.error ? display.largest * 0.62 : display.largest
        // smaller rather than cut off; an error message may wrap
        fontSizeMode: Text.Fit
        minimumPixelSize: Kirigami.Units.gridUnit * 0.8
        wrapMode: display.error ? Text.WordWrap : Text.NoWrap
        maximumLineCount: 2
        font.features: { "tnum": 1 }
        Accessible.role: Accessible.StaticText
        Accessible.name: display.value
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: (point) => menu.popup(display, point.position.x, point.position.y, [
            { id: "copy", text: i18n("Copy"), icon: "edit-copy", shortcut: "Ctrl+C", enabled: !display.error },
            { id: "paste", text: i18n("Paste"), icon: "edit-paste", shortcut: "Ctrl+V" }])
    }
    Native.NativeMenu {
        id: menu
        translucent: Style.blur
        onTriggered: id => {
            if (id === "copy") Calc.copyToClipboard();
            else if (id === "paste") Calc.pasteFromClipboard();
        }
    }
}
