/*
    The popups: one see-through layer at the bottom right of the active
    screen, above the panel (its exclusive zone keeps them clear of it),
    the newest at the bottom, older ones moving up. With two or more, a
    small bar on top closes all of them at once (they stay in the
    notification centre).
    It takes the keyboard only while a reply is written in one of them.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import ReBreeze.Notifications
import ReBreeze.Ui

Window {
    id: stack
    objectName: "notificationStack"
    title: "ReBreeze notifications"

    // room around the cards for their shadow
    readonly property int pad: Kirigami.Units.gridUnit
    readonly property int cardWidth: Kirigami.Units.gridUnit * 23
    // the popup whose reply field is open (0: none)
    property int replyingId: 0
    onReplyingIdChanged: if (replyingId !== 0) requestActivate()
    // popups and those waiting for a place
    readonly property int total: Server.count + Server.queued
    readonly property bool showBar: total >= 2

    LayerShell.Window.scope: "notification"
    LayerShell.Window.layer: LayerShell.Window.LayerTop
    LayerShell.Window.anchors: LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorRight
    LayerShell.Window.keyboardInteractivity: replyingId !== 0 ? LayerShell.Window.KeyboardInteractivityOnDemand
                                                              : LayerShell.Window.KeyboardInteractivityNone
    LayerShell.Window.wantsToBeOnActiveScreen: true

    color: "transparent"
    flags: Qt.FramelessWindowHint
    width: cardWidth + pad * 2
    height: Math.max(1, list.y + list.contentHeight + pad)
    // stays up while the last card slides out
    visible: Server.count > 0 || list.count > 0

    // ---- all at once ----
    QQC2.AbstractButton {
        id: closeAll
        objectName: "closeAll"
        visible: stack.showBar
        x: stack.pad + stack.cardWidth - width
        y: stack.pad
        hoverEnabled: true
        leftPadding: Kirigami.Units.largeSpacing
        rightPadding: Kirigami.Units.largeSpacing
        implicitHeight: Kirigami.Units.gridUnit * 1.7
        implicitWidth: closeAllRow.implicitWidth + leftPadding + rightPadding
        text: i18np("Close %1 notification", "Close all %1 notifications", stack.total)
        Accessible.name: text
        QQC2.ToolTip.visible: hovered
        QQC2.ToolTip.text: i18n("They stay in the notification centre")
        onClicked: Server.hidePopups()
        background: Item {
            RectangularShadow {
                anchors.fill: parent
                radius: closeAllPlate.radius
                offset.y: 2
                blur: 12
                color: Qt.rgba(0, 0, 0, Style.dark ? 0.4 : 0.16)
            }
            Rectangle {
                id: closeAllPlate
                anchors.fill: parent
                radius: Style.radius
                color: Style.dark ? Qt.tint(Style.window, Qt.rgba(1, 1, 1, closeAll.down ? 0.14 : closeAll.hovered ? 0.10 : 0.04))
                                  : Qt.tint(Style.window, Qt.rgba(0, 0, 0, closeAll.down ? 0.10 : closeAll.hovered ? 0.06 : 0))
                border.color: Style.chipBorder
                Behavior on color { ColorAnimation { duration: Style.fast } }
            }
        }
        contentItem: Row {
            id: closeAllRow
            spacing: Kirigami.Units.smallSpacing * 2
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                source: "window-close-symbolic"
                isMask: true
                color: Style.subText
                width: Math.round(Kirigami.Units.iconSizes.small * 0.7)
                height: width
            }
            QQC2.Label {
                anchors.verticalCenter: parent.verticalCenter
                text: closeAll.text
                font: Kirigami.Theme.smallFont
                color: Style.text
            }
        }
    }

    ListView {
        id: list
        objectName: "toasts"
        x: stack.pad
        y: stack.pad + (stack.showBar ? closeAll.height + spacing : 0)
        width: stack.cardWidth
        height: contentHeight
        interactive: false
        spacing: Kirigami.Units.smallSpacing * 2
        model: Server

        delegate: Toast {
            width: list.width
        }

        add: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
                NumberAnimation { property: "slide"; from: stack.cardWidth * 0.6; to: 0; duration: Style.animDuration * 1.4; easing.type: Easing.OutCubic }
            }
        }
        remove: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; to: 0; duration: Style.animDuration; easing.type: Easing.InCubic }
                NumberAnimation { property: "slide"; to: stack.cardWidth; duration: Style.animDuration; easing.type: Easing.InCubic }
            }
        }
        displaced: Transition {
            NumberAnimation { property: "y"; duration: Style.animDuration; easing.type: Easing.OutCubic }
        }
    }
}
