/*
    The window buttons of an app's own title bar: minimize, maximize or
    restore, close. Wide and flat; close turns red, as in Windows 11.
    Used by TitleBar and TabStrip; on its own for other title bars.

    WindowButtons { window: win; height: parent.height; anchors.right: parent.right }

    The window needs toggleMaximized() and maximized (as the ReBreeze
    windows with their own frame have them).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Row {
    id: buttons

    property var window: null

    objectName: "windowButtons"

    WindowButton {
        objectName: "minimizeButton"
        iconName: "window-minimize-symbolic"
        label: i18n("Minimize")
        onClicked: buttons.window.showMinimized()
    }
    WindowButton {
        objectName: "maximizeButton"
        iconName: buttons.window && buttons.window.maximized ? "window-restore-symbolic" : "window-maximize-symbolic"
        label: buttons.window && buttons.window.maximized ? i18n("Restore") : i18n("Maximize")
        onClicked: buttons.window.toggleMaximized()
    }
    WindowButton {
        objectName: "closeWindowButton"
        iconName: "window-close-symbolic"
        label: i18n("Close window")
        danger: true
        onClicked: buttons.window.close()
    }

    component WindowButton: QQC2.AbstractButton {
        id: wb
        property string iconName
        property string label
        property bool danger: false
        width: Kirigami.Units.gridUnit * 2.6
        height: parent ? parent.height : 0
        hoverEnabled: true
        // like the frame the system draws: not on the Tab key's way
        focusPolicy: Qt.NoFocus
        Accessible.role: Accessible.Button
        Accessible.name: label
        QQC2.ToolTip.text: label
        QQC2.ToolTip.visible: hovered
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        background: Rectangle {
            color: wb.danger && (wb.hovered || wb.down) ? (wb.down ? Qt.darker("#c42b1c", 1.15) : "#c42b1c")
                : wb.down ? Style.cardPressed : wb.hovered ? Style.navHover : "transparent"
            Behavior on color { ColorAnimation { duration: Style.fast } }
        }
        contentItem: Item {
            Kirigami.Icon {
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.small
                height: width
                source: wb.iconName
                color: wb.danger && wb.hovered ? "white" : Style.text
                isMask: true
            }
        }
    }
}
