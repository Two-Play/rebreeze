/*
    The notification centre: opened from the bell in the
    tray, at the bottom right above the panel. The notifications that left
    their popup, newest on top and grouped by app; a click runs the app's
    default action, the cross closes one, a group or all. The bell in the
    header switches do not disturb. It closes on Escape and when another
    window gets the focus.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import ReBreeze.Notifications
import ReBreeze.Ui

Window {
    id: centre
    objectName: "notificationCentre"
    title: i18n("Notification centre")

    readonly property int pad: Kirigami.Units.gridUnit
    readonly property int panelWidth: Kirigami.Units.gridUnit * 24
    readonly property int maxHeight: Math.round((screen ? screen.height : 900) * 0.72)
    // the relative times ("5 min ago") move on
    property date now: new Date()

    LayerShell.Window.scope: "notification-centre"
    LayerShell.Window.layer: LayerShell.Window.LayerTop
    LayerShell.Window.anchors: LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorRight
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
    LayerShell.Window.wantsToBeOnActiveScreen: true

    color: "transparent"
    flags: Qt.FramelessWindowHint
    width: panelWidth + pad * 2
    height: Math.min(maxHeight, panel.implicitHeight) + pad * 2
    visible: Tray.open

    onVisibleChanged: {
        if (visible) {
            now = new Date();
            requestActivate();
            list.positionViewAtBeginning();
        }
    }
    // closes when another window gets the focus (once it had it)
    property bool hadFocus: false
    onActiveChanged: {
        if (active) hadFocus = true;
        else if (hadFocus && visible) {
            hadFocus = false;
            Tray.open = false;
        }
    }
    Shortcut { sequence: "Escape"; onActivated: Tray.open = false }
    Timer { interval: 30000; repeat: true; running: centre.visible; onTriggered: centre.now = new Date() }

    function ago(time) {
        const s = Math.max(0, (now - time) / 1000);
        if (s < 60) return i18n("Now");
        if (s < 3600) return i18np("1 min ago", "%1 min ago", Math.floor(s / 60));
        if (s < 86400) return i18np("1 hour ago", "%1 hours ago", Math.floor(s / 3600));
        return Qt.formatDateTime(time, Qt.locale().dateFormat(Locale.ShortFormat));
    }

    RectangularShadow {
        anchors.fill: panel
        radius: panel.radius
        offset.y: 4
        blur: 24
        color: Qt.rgba(0, 0, 0, Style.dark ? 0.5 : 0.2)
    }

    Rectangle {
        id: panel
        objectName: "panel"
        x: centre.pad
        y: centre.pad
        width: centre.panelWidth
        height: centre.height - centre.pad * 2
        implicitHeight: header.y + header.implicitHeight + list.anchors.topMargin
                        + (Server.history.count > 0 ? list.contentHeight + list.anchors.bottomMargin
                                                    : empty.anchors.topMargin + empty.implicitHeight)
        radius: Style.radiusLarge
        color: Style.dark ? Qt.tint(Style.window, Qt.rgba(1, 1, 1, 0.03)) : Style.window
        border.color: Style.chipBorder
        clip: true

        // ---- header: title, do not disturb, clear all ----
        RowLayout {
            id: header
            x: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
            y: Kirigami.Units.largeSpacing
            width: parent.width - x * 2
            spacing: Kirigami.Units.smallSpacing * 2

            QQC2.Label {
                text: i18n("Notifications")
                font.weight: Font.DemiBold
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.15
                color: Style.text
                Layout.fillWidth: true
            }
            QQC2.Button {
                objectName: "clearAll"
                visible: Server.history.count > 0
                flat: true
                text: i18n("Clear all")
                onClicked: Server.clearHistory()
            }
            // do not disturb: the bell, crossed out while on
            QQC2.AbstractButton {
                id: dnd
                objectName: "doNotDisturb"
                checkable: true
                checked: Server.doNotDisturb
                hoverEnabled: true
                onToggled: Server.doNotDisturb = checked
                implicitWidth: Kirigami.Units.gridUnit * 2
                implicitHeight: implicitWidth
                Accessible.name: i18n("Do not disturb")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.text: checked ? i18n("Do not disturb is on") : i18n("Do not disturb")
                background: Rectangle {
                    radius: Style.radiusSmall
                    color: dnd.checked ? Style.accent : dnd.down ? Style.chip : dnd.hovered ? Style.chipHover : "transparent"
                }
                contentItem: Item {
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: Kirigami.Units.iconSizes.small
                        height: width
                        source: dnd.checked ? "notifications-disabled-symbolic" : "notifications-symbolic"
                        isMask: true
                        color: dnd.checked ? Style.accentText : Style.text
                    }
                }
            }
        }

        // ---- nothing there ----
        ColumnLayout {
            id: empty
            objectName: "empty"
            visible: Server.history.count === 0
            anchors.top: header.bottom
            anchors.topMargin: Kirigami.Units.gridUnit * 2
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Kirigami.Units.smallSpacing * 2
            Kirigami.Icon {
                source: Server.doNotDisturb ? "notifications-disabled" : "notifications"
                Layout.preferredWidth: Kirigami.Units.iconSizes.large
                Layout.preferredHeight: Kirigami.Units.iconSizes.large
                Layout.alignment: Qt.AlignHCenter
                opacity: 0.6
            }
            QQC2.Label {
                text: i18n("No new notifications")
                color: Style.subText
                Layout.alignment: Qt.AlignHCenter
                Layout.bottomMargin: Kirigami.Units.gridUnit * 2
            }
        }

        // ---- the notifications, grouped by app ----
        ListView {
            id: list
            objectName: "history"
            anchors.top: header.bottom
            anchors.topMargin: Kirigami.Units.largeSpacing
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Kirigami.Units.largeSpacing
            x: Kirigami.Units.largeSpacing
            width: parent.width - x * 2
            clip: true
            spacing: Kirigami.Units.smallSpacing * 2
            boundsBehavior: Flickable.StopAtBounds
            model: Server.history
            // in the panel's margin, not over the cards
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                parent: panel
                x: panel.width - width - 2
                y: list.y
                height: list.height
                policy: QQC2.ScrollBar.AsNeeded
            }

            section.property: "appName"
            section.delegate: RowLayout {
                id: group
                required property string section
                width: ListView.view.width
                spacing: Kirigami.Units.smallSpacing * 2
                QQC2.Label {
                    text: group.section !== "" ? group.section : i18n("Other")
                    font: Kirigami.Theme.smallFont
                    color: Style.subText
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.smallSpacing
                    Layout.topMargin: Kirigami.Units.smallSpacing
                }
                QQC2.AbstractButton {
                    id: clearGroup
                    objectName: "clearGroup-" + group.section
                    hoverEnabled: true
                    implicitWidth: Kirigami.Units.gridUnit * 1.2
                    implicitHeight: implicitWidth
                    Layout.rightMargin: Kirigami.Units.smallSpacing
                    Layout.topMargin: Kirigami.Units.smallSpacing
                    Accessible.name: i18n("Clear the notifications of %1", group.section)
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.text: Accessible.name
                    onClicked: Server.clearHistory(group.section)
                    background: Rectangle {
                        radius: Style.radiusSmall
                        color: clearGroup.down ? Style.chip : clearGroup.hovered ? Style.chipHover : "transparent"
                    }
                    contentItem: Item {
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            source: "window-close-symbolic"
                            isMask: true
                            color: Style.subText
                            width: Math.round(Kirigami.Units.iconSizes.small * 0.7)
                            height: width
                        }
                    }
                }
            }

            delegate: HistoryItem {
                width: ListView.view.width
                when: centre.ago(time)
            }

            add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Style.animDuration } }
            remove: Transition {
                ParallelAnimation {
                    NumberAnimation { property: "opacity"; to: 0; duration: Style.fast }
                    NumberAnimation { property: "x"; to: list.width / 3; duration: Style.fast }
                }
            }
            displaced: Transition { NumberAnimation { property: "y"; duration: Style.animDuration; easing.type: Easing.OutCubic } }
        }
    }
}
