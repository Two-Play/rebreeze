/*
    A flat button of a tool, navigation or command bar: icon only (the text
    goes to the tool tip, with the key that does the same) or icon and
    text, optionally with a menu arrow. Soft fill on hover, the selection
    colour when pressed or checked, an accent frame for keyboard focus.

    BarButton { icon.name: "zoom-in"; text: i18n("Zoom in"); shortcut: "Ctrl++"; onClicked: … }
    BarButton { icon.name: "view-sort"; text: i18n("Sort"); showText: true; showArrow: true }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.AbstractButton {
    id: button

    // the text beside the icon (else only in the tool tip)
    property bool showText: false
    // a small ⌄: the button opens a menu
    property bool showArrow: false
    // the key that does the same, for the tool tip ("Ctrl+N")
    property string shortcut: ""

    implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.9)
    implicitWidth: showText || showArrow ? contentRow.implicitWidth + Kirigami.Units.largeSpacing * 2 : implicitHeight
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    icon.width: Kirigami.Units.iconSizes.small
    icon.height: Kirigami.Units.iconSizes.small
    Accessible.name: text
    Accessible.description: shortcut

    QQC2.ToolTip.text: shortcut !== "" ? i18nc("tooltip: action (shortcut)", "%1 (%2)", text, shortcut) : text
    QQC2.ToolTip.visible: hovered && !showText && text !== ""
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay

    background: Rectangle {
        radius: Style.radius
        color: button.down || button.checked ? Style.navSelected : button.hovered && button.enabled ? Style.navHover : "transparent"
        border.width: button.visualFocus ? 2 : 0
        border.color: Style.accent
    }
    contentItem: Item {
        implicitWidth: contentRow.implicitWidth
        implicitHeight: contentRow.implicitHeight
        RowLayout {
            id: contentRow
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing * 1.5
            Kirigami.Icon {
                source: button.icon.name !== "" ? button.icon.name : button.icon.source
                visible: button.icon.name !== "" || button.icon.source.toString() !== ""
                Layout.preferredWidth: button.icon.width
                Layout.preferredHeight: button.icon.height
                opacity: button.enabled ? 1 : 0.35
                // pressed icons give a little
                scale: button.down ? 0.88 : 1
                Behavior on scale { NumberAnimation { duration: Style.fast; easing.type: Easing.OutCubic } }
            }
            QQC2.Label {
                visible: button.showText
                text: button.text
                opacity: button.enabled ? 1 : 0.45
            }
            Chevron {
                visible: button.showArrow
                size: Kirigami.Units.iconSizes.small * 0.75
            }
        }
    }
}
