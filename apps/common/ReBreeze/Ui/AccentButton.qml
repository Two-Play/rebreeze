/*
    The one button that matters on a page (Install, Update all, Restart):
    filled with the accent colour, its text in the readable colour for it.

    AccentButton { text: i18n("Install"); icon.name: "download"; onClicked: … }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.AbstractButton {
    id: button

    hoverEnabled: true
    activeFocusOnTab: true
    leftPadding: Kirigami.Units.largeSpacing
    rightPadding: Kirigami.Units.largeSpacing
    topPadding: 0
    bottomPadding: 0
    // the same size as a normal button with this text and icon, so it lines
    // up with the buttons next to it
    implicitWidth: Math.max(metrics.implicitWidth, implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: metrics.implicitHeight
    QQC2.Button {
        id: metrics
        visible: false
        text: button.text
        icon.name: button.icon.name
    }
    icon.width: Kirigami.Units.iconSizes.small
    icon.height: Kirigami.Units.iconSizes.small
    Accessible.role: Accessible.Button

    scale: down ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: Style.fast; easing.type: Easing.OutCubic } }

    background: Rectangle {
        radius: Style.radius
        color: !button.enabled ? Style.alpha(Style.accent, 0.35)
             : button.down ? Qt.darker(Style.accent, 1.15)
             : button.hovered ? Qt.lighter(Style.accent, 1.08) : Style.accent
        border.width: button.visualFocus ? 2 : 0
        border.color: Style.text
        Behavior on color { ColorAnimation { duration: Style.fast } }
    }
    contentItem: RowLayout {
        spacing: Kirigami.Units.smallSpacing * 1.5
        // the icon only gives the shape; it is filled with the text colour
        // (colourful or white theme icons would be hard to read on the accent)
        Item {
            visible: button.icon.name !== "" || button.icon.source.toString() !== ""
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: button.icon.width
            Layout.preferredHeight: button.icon.height
            Kirigami.Icon {
                id: glyph
                anchors.fill: parent
                source: button.icon.name === "" ? button.icon.source
                      : button.icon.name.endsWith("-symbolic") ? button.icon.name : button.icon.name + "-symbolic"
                fallback: button.icon.name
                visible: false
                layer.enabled: true
            }
            // brightness pushes the shape to black or white, keeping its alpha
            MultiEffect {
                anchors.fill: parent
                source: glyph
                brightness: Style.luminance(Style.accentText) < 0.5 ? -1.0 : 1.0
            }
        }
        QQC2.Label {
            textFormat: Text.PlainText
            text: button.text
            color: Style.accentText
            opacity: button.enabled ? 1 : 0.7
            font.weight: Font.DemiBold
            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
        }
    }
}
