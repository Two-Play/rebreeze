/*
    The app's own title bar (when chosen in the settings): icon and name,
    the window buttons of Windows 11 on the right; dragging moves the
    window, a double click maximizes it.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Item {
    id: bar

    required property var window
    implicitHeight: Kirigami.Units.gridUnit * 2

    TapHandler {
        acceptedButtons: Qt.LeftButton
        onDoubleTapped: bar.window.toggleMaximized()
    }
    DragHandler {
        target: null
        onActiveChanged: if (active) bar.window.startSystemMove()
    }

    RowLayout {
        anchors.left: parent.left
        anchors.leftMargin: Kirigami.Units.largeSpacing
        anchors.verticalCenter: parent.verticalCenter
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            source: "accessories-calculator"
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
        }
        QQC2.Label {
            text: bar.window.title
            font.pointSize: Kirigami.Theme.smallFont.pointSize
        }
    }

    Row {
        id: windowButtons
        objectName: "windowButtons"
        anchors.right: parent.right
        anchors.top: parent.top
        height: parent.height
        WindowButton {
            iconName: "window-minimize-symbolic"
            label: i18n("Minimize")
            onClicked: bar.window.showMinimized()
        }
        WindowButton {
            iconName: bar.window.maximized ? "window-restore-symbolic" : "window-maximize-symbolic"
            label: bar.window.maximized ? i18n("Restore") : i18n("Maximize")
            onClicked: bar.window.toggleMaximized()
        }
        WindowButton {
            iconName: "window-close-symbolic"
            label: i18n("Close window")
            danger: true
            onClicked: bar.window.close()
        }
    }
    // wide, flat buttons; close turns red, as in Windows 11
    component WindowButton: QQC2.AbstractButton {
        id: wb
        property string iconName
        property string label
        property bool danger: false
        width: Kirigami.Units.gridUnit * 2.6
        height: parent.height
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
