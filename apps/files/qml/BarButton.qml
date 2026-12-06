/*
    A flat button of the navigation and command bars: icon only (the text
    goes to the tooltip) or icon and text, optionally with a menu arrow.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

QQC2.AbstractButton {
    id: button

    property bool showText: false
    property bool showArrow: false
    property string shortcutText: ""
    property bool highlighted: false

    implicitHeight: Look.barHeight
    implicitWidth: showText || showArrow ? contentRow.implicitWidth + Kirigami.Units.largeSpacing * 2 : implicitHeight
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    icon.width: Kirigami.Units.iconSizes.small
    icon.height: Kirigami.Units.iconSizes.small
    Accessible.name: text

    QQC2.ToolTip.text: shortcutText ? i18nc("tooltip: action (shortcut)", "%1 (%2)", text, shortcutText) : text
    QQC2.ToolTip.visible: hovered && !showText && text !== ""
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay

    background: Rectangle {
        radius: Style.radius
        color: button.down || button.checked || button.highlighted ? Style.navSelected : button.hovered && button.enabled ? Look.hover : "transparent"
        border.width: button.visualFocus ? 2 : 0
        border.color: Style.accent
        Behavior on color { ColorAnimation { duration: Look.fast } }
    }
    contentItem: Item {
        implicitWidth: contentRow.implicitWidth
        implicitHeight: contentRow.implicitHeight
        RowLayout {
            id: contentRow
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing * 1.5
            Kirigami.Icon {
                source: button.icon.name
                Layout.preferredWidth: button.icon.width
                Layout.preferredHeight: button.icon.height
                opacity: button.enabled ? 1 : 0.35
                // pressed icons give a little
                scale: button.down ? 0.88 : 1
                Behavior on scale { NumberAnimation { duration: Look.fast; easing.type: Easing.OutCubic } }
            }
            QQC2.Label {
                visible: button.showText
                text: button.text
                opacity: button.enabled ? 1 : 0.45
            }
            Kirigami.Icon {
                visible: button.showArrow
                source: "arrow-down"
                isMask: true
                color: Style.subText
                Layout.preferredWidth: Kirigami.Units.iconSizes.small * 0.75
                Layout.preferredHeight: Kirigami.Units.iconSizes.small * 0.75
            }
        }
    }
}
