/*
    The find bar in the upper right corner of a terminal (Ctrl+Shift+F),
    like in Windows Terminal: the text, match case, up and down, the count.
    Enter finds the next match upwards (the newest output is at the bottom),
    Shift+Enter downwards, Escape closes.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Rectangle {
    id: bar

    required property var view
    readonly property alias text: field.text
    property bool caseSensitive: false
    signal closed()

    function open() {
        visible = true;
        field.forceActiveFocus();
        field.selectAll();
        if (field.text !== "") view.find(field.text, caseSensitive, false);
    }
    function close() {
        if (!visible) return;
        visible = false;
        view.clearFind();
        closed();
    }
    function next(forward) {
        if (field.text !== "") view.find(field.text, caseSensitive, forward);
    }

    visible: false
    objectName: "findBar"
    width: Math.min(Kirigami.Units.gridUnit * 24, parent.width - Kirigami.Units.gridUnit * 2)
    height: layout.implicitHeight + Kirigami.Units.smallSpacing * 2
    radius: Style.radius * 1.4
    color: Style.raisedSolid
    border.color: Style.cardBorder
    z: 5

    // a soft shadow like the flyouts
    Rectangle {
        z: -1
        anchors.fill: parent
        anchors.topMargin: 2
        anchors.bottomMargin: -3
        radius: parent.radius
        color: Qt.rgba(0, 0, 0, Style.dark ? 0.35 : 0.12)
    }

    RowLayout {
        id: layout
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.smallSpacing

        SearchField {
            id: field
            objectName: "findField"
            Layout.fillWidth: true
            placeholderText: i18n("Find")
            onTextChanged: {
                if (text === "") bar.view.clearFind();
                else bar.view.find(text, bar.caseSensitive, false);
            }
            Keys.onReturnPressed: event => bar.next(event.modifiers & Qt.ShiftModifier)
            Keys.onEnterPressed: event => bar.next(event.modifiers & Qt.ShiftModifier)
            Keys.onEscapePressed: bar.close()
        }
        QQC2.Label {
            text: field.text === "" ? "" : bar.view.matchCount === 0 ? i18n("No results")
                : i18nc("match 3 of 12", "%1/%2", bar.view.matchIndex, bar.view.matchCount)
            color: field.text !== "" && bar.view.matchCount === 0 ? Style.negative : Style.subText
            visible: text !== ""
        }
        QQC2.ToolButton {
            icon.name: "format-text-uppercase"
            checkable: true
            checked: bar.caseSensitive
            onToggled: {
                bar.caseSensitive = checked;
                if (field.text !== "") bar.view.find(field.text, checked, false);
            }
            Accessible.name: i18n("Match case")
            QQC2.ToolTip.text: Accessible.name
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
        QQC2.ToolButton {
            icon.name: "go-up"
            enabled: bar.view.matchCount > 0
            onClicked: bar.next(false)
            Accessible.name: i18n("Previous match")
            QQC2.ToolTip.text: i18n("Previous match (Enter)")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
        QQC2.ToolButton {
            icon.name: "go-down"
            enabled: bar.view.matchCount > 0
            onClicked: bar.next(true)
            Accessible.name: i18n("Next match")
            QQC2.ToolTip.text: i18n("Next match (Shift+Enter)")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
        QQC2.ToolButton {
            icon.name: "window-close-symbolic"
            onClicked: bar.close()
            Accessible.name: i18n("Close")
            QQC2.ToolTip.text: i18n("Close (Esc)")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
    }
}
