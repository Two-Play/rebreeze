/*
    The popups: one see-through layer at the bottom right of the active
    screen, above the panel (its exclusive zone keeps them clear of it),
    the newest at the bottom, older ones moving up – like the toasts of
    Windows 11. It never takes the keyboard.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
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

    LayerShell.Window.scope: "notification"
    LayerShell.Window.layer: LayerShell.Window.LayerTop
    LayerShell.Window.anchors: LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorRight
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
    LayerShell.Window.wantsToBeOnActiveScreen: true

    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus
    width: cardWidth + pad * 2
    height: Math.max(1, list.contentHeight + pad * 2)
    // stays up while the last card slides out
    visible: Server.count > 0 || list.count > 0

    ListView {
        id: list
        objectName: "toasts"
        x: stack.pad
        y: stack.pad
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
