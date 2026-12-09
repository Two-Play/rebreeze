/*
    The button left of a page title: back to the page before, at the place
    it was left. Hidden when there is nowhere to go back to.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

QQC2.AbstractButton {
    id: button

    property real size: Kirigami.Units.gridUnit * 1.8
    readonly property var app: QQC2.ApplicationWindow.window

    objectName: "backButton"
    visible: app !== null && app.canGoBack === true
    implicitWidth: size
    implicitHeight: size
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    onClicked: app.goBack()
    Accessible.name: i18n("Back")
    QQC2.ToolTip.text: i18n("Back")
    QQC2.ToolTip.visible: hovered
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay

    background: Rectangle {
        radius: Style.radius
        color: button.down ? Style.alpha(Style.text, 0.13) : button.hovered ? Style.navHover : "transparent"
        border.width: button.visualFocus ? 2 : 0
        border.color: Style.accent
    }
    contentItem: Item {
        Chevron {
            anchors.centerIn: parent
            direction: "left"
            size: Kirigami.Units.iconSizes.small
        }
    }
}
