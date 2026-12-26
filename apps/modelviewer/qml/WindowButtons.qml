/*
    Minimize, maximize and close for the app's own title bar: wide and
    flat, close turns red (as in the Files and Terminal apps).

    WindowButtons { window: win }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Row {
    id: buttons
    objectName: "windowButtons"
    property var window: null

    WindowButton {
        iconName: "window-minimize-symbolic"
        label: i18n("Minimize")
        onClicked: buttons.window.showMinimized()
    }
    WindowButton {
        iconName: buttons.window && buttons.window.maximized ? "window-restore-symbolic" : "window-maximize-symbolic"
        label: buttons.window && buttons.window.maximized ? i18n("Restore") : i18n("Maximize")
        onClicked: buttons.window.toggleMaximized()
    }
    WindowButton {
        objectName: "closeWindow"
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
        height: buttons.height
        hoverEnabled: true
        focusPolicy: Qt.NoFocus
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
