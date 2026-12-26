/*
    The notification centre: opened from the bell in the
    tray, at the bottom right above the panel. The notifications that left
    their popup, newest on top and grouped by app: a group shows its three
    newest, the rest opens from its header, where the app can also be
    muted and its notifications cleared. A click runs the app's default
    action, the cross closes one. The bell in the header switches do not
    disturb; the sliders open the settings (do not disturb for a while,
    quiet hours, the apps that may pop up). It closes on Escape and when
    another window gets the focus.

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
    // "": the notifications, "settings": do not disturb and the apps
    property string page: ""
    // a group shows this many; the rest when it is opened
    readonly property int foldAfter: 3
    property var openGroups: ({})
    function toggleGroup(app) {
        const next = Object.assign({}, openGroups);
        if (next[app]) delete next[app];
        else next[app] = true;
        openGroups = next;
    }
    // why it is quiet right now, or ""
    readonly property string quietText: {
        if (Server.doNotDisturb) {
            return Server.doNotDisturbUntil.getTime() > 0 ? i18n("Do not disturb until %1", centre.clock(Server.doNotDisturbUntil))
                                                           : i18n("Do not disturb is on");
        }
        if (Server.scheduledQuiet) return i18n("Quiet hours until %1", centre.clockOf(Server.scheduleTo));
        if (Server.inhibitedByApps) return i18n("Paused by an app");
        return "";
    }
    function clock(time) { return Qt.formatTime(time, Qt.locale().timeFormat(Locale.ShortFormat)); }
    function clockOf(minutes) { return clock(new Date(2000, 0, 1, Math.floor(minutes / 60), minutes % 60)); }
    // the minutes until 8 o'clock tomorrow morning
    function untilMorning() {
        const t = new Date();
        const morning = new Date(t.getFullYear(), t.getMonth(), t.getDate() + 1, 8, 0);
        return Math.max(1, Math.round((morning - t) / 60000));
    }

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
            page = "";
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
    Shortcut {
        sequence: "Escape"
        onActivated: {
            if (centre.page !== "") centre.page = "";
            else Tray.open = false;
        }
    }
    Timer { interval: 30000; repeat: true; running: centre.visible; onTriggered: centre.now = new Date() }

    function ago(time) {
        const s = Math.max(0, (now - time) / 1000);
        if (s < 60) return i18n("Now");
        if (s < 3600) return i18np("1 min ago", "%1 min ago", Math.floor(s / 60));
        if (s < 86400) return i18np("1 hour ago", "%1 hours ago", Math.floor(s / 3600));
        return Qt.formatDateTime(time, Qt.locale().dateFormat(Locale.ShortFormat));
    }

    // a small button with one icon, as in the header and the groups
    component IconButton: QQC2.AbstractButton {
        id: iconButton
        property string iconName
        property string label
        // a switch (toggles): on or off; strong: filled with the accent while on
        property bool toggles: false
        property bool on: false
        property bool strong: false
        property real iconScale: 1
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        implicitWidth: Kirigami.Units.gridUnit * 2
        implicitHeight: implicitWidth
        Accessible.name: label
        Accessible.checkable: toggles
        Accessible.checked: on
        QQC2.ToolTip.visible: hovered && label !== ""
        QQC2.ToolTip.text: label
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        background: Rectangle {
            radius: Style.radius
            color: iconButton.on && iconButton.strong ? Style.accent
                 : iconButton.down ? Style.chipHover : iconButton.hovered || iconButton.on ? Style.chip : "transparent"
            border.width: iconButton.visualFocus ? 2 : 0
            border.color: Style.accent
            Behavior on color { ColorAnimation { duration: Style.fast } }
        }
        contentItem: Item {
            Kirigami.Icon {
                anchors.centerIn: parent
                width: Math.round(Kirigami.Units.iconSizes.small * iconButton.iconScale)
                height: width
                source: iconButton.iconName
                isMask: true
                color: iconButton.on && iconButton.strong ? Style.accentText : Style.text
            }
        }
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
        readonly property int bodyTop: header.y + header.implicitHeight + (quietNote.visible ? quietNote.implicitHeight + Kirigami.Units.smallSpacing : 0)
                                       + Kirigami.Units.largeSpacing
        implicitHeight: bodyTop
                        + (centre.page === "settings" ? settings.contentHeight + Kirigami.Units.largeSpacing
                           : Server.history.count > 0 ? list.contentHeight + Kirigami.Units.largeSpacing
                           : empty.implicitHeight)
        radius: Style.radiusLarge
        color: Style.dark ? Qt.tint(Style.window, Qt.rgba(1, 1, 1, 0.03)) : Style.window
        border.color: Style.chipBorder
        clip: true

        // ---- header: title, clear all, do not disturb, settings ----
        RowLayout {
            id: header
            x: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
            y: Kirigami.Units.largeSpacing
            width: parent.width - x * 2
            spacing: Kirigami.Units.smallSpacing

            IconButton {
                objectName: "back"
                visible: centre.page !== ""
                iconName: "go-previous-symbolic"
                label: i18n("Back")
                onClicked: centre.page = ""
            }
            QQC2.Label {
                objectName: "title"
                text: centre.page === "settings" ? i18n("Notification settings") : i18n("Notifications")
                font.weight: Font.DemiBold
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.15
                color: Style.text
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Button {
                objectName: "clearAll"
                visible: centre.page === "" && Server.history.count > 0
                flat: true
                text: i18n("Clear all")
                onClicked: Server.clearAll()
            }
            // do not disturb: the bell, crossed out while on
            IconButton {
                id: dnd
                objectName: "doNotDisturb"
                toggles: true
                on: Server.doNotDisturb
                strong: true
                onClicked: Server.doNotDisturb = !Server.doNotDisturb
                iconName: on ? "notifications-disabled-symbolic" : "notifications-symbolic"
                label: on ? i18n("Do not disturb is on") : i18n("Do not disturb")
            }
            IconButton {
                objectName: "settingsButton"
                toggles: true
                on: centre.page === "settings"
                onClicked: centre.page = on ? "" : "settings"
                iconName: "configure-symbolic"
                label: i18n("Notification settings")
            }
        }

        // why nothing pops up right now
        RowLayout {
            id: quietNote
            objectName: "quietNote"
            visible: centre.quietText !== ""
            anchors.top: header.bottom
            anchors.topMargin: Kirigami.Units.smallSpacing
            x: header.x
            width: header.width
            spacing: Kirigami.Units.smallSpacing * 2
            Kirigami.Icon {
                source: "notifications-disabled-symbolic"
                isMask: true
                color: Style.subText
                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                Layout.preferredHeight: Kirigami.Units.iconSizes.small
            }
            QQC2.Label {
                objectName: "quietText"
                text: centre.quietText
                font: Kirigami.Theme.smallFont
                color: Style.subText
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        // ---- nothing there ----
        ColumnLayout {
            id: empty
            objectName: "empty"
            visible: centre.page === "" && Server.history.count === 0
            y: panel.bodyTop
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - Kirigami.Units.gridUnit * 4
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon {
                source: Server.quiet ? "notifications-disabled" : "notifications"
                Layout.preferredWidth: Kirigami.Units.iconSizes.large
                Layout.preferredHeight: Kirigami.Units.iconSizes.large
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Kirigami.Units.gridUnit * 1.5
                Layout.bottomMargin: Kirigami.Units.smallSpacing
                opacity: 0.6
            }
            QQC2.Label {
                objectName: "emptyTitle"
                text: i18n("No new notifications")
                font.weight: Font.DemiBold
                color: Style.text
                Layout.alignment: Qt.AlignHCenter
            }
            QQC2.Label {
                objectName: "emptyHint"
                text: Server.quiet ? i18n("Popups are paused. What comes in is collected here.")
                                   : i18n("What you have not seen yet is collected here.")
                color: Style.subText
                font: Kirigami.Theme.smallFont
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                Layout.fillWidth: true
                Layout.bottomMargin: Kirigami.Units.gridUnit * 2
            }
        }

        // ---- the notifications, grouped by app ----
        ListView {
            id: list
            objectName: "history"
            visible: centre.page === ""
            y: panel.bodyTop
            height: parent.height - y - Kirigami.Units.largeSpacing
            x: Kirigami.Units.largeSpacing
            width: parent.width - x * 2
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: Server.history
            // all entries exist (at most 50): the height of the content is
            // exact, also with folded groups, and the panel fits it
            cacheBuffer: 100000
            // in the panel's margin, not over the cards
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                parent: panel
                x: panel.width - width - 2
                y: list.y
                height: list.height
                // (only for the page that shows)
                policy: list.visible ? QQC2.ScrollBar.AsNeeded : QQC2.ScrollBar.AlwaysOff
            }

            section.property: "appName"
            section.delegate: RowLayout {
                id: group
                required property string section
                // (the model's count changes with every notification)
                readonly property int size: Server.history.count >= 0 ? Server.history.groupSize(section) : 0
                readonly property bool open: centre.openGroups[section] === true
                readonly property bool muted: Server.mutedApps.indexOf(section) >= 0
                readonly property string name: section !== "" ? section : i18n("Other")
                objectName: "group-" + section
                width: ListView.view.width
                height: implicitHeight + Kirigami.Units.smallSpacing
                spacing: Kirigami.Units.smallSpacing
                QQC2.Label {
                    text: group.name
                    textFormat: Text.PlainText
                    font: Kirigami.Theme.smallFont
                    color: Style.subText
                    elide: Text.ElideRight
                    Layout.leftMargin: Kirigami.Units.smallSpacing
                }
                QQC2.Label {
                    objectName: "count"
                    visible: group.size > 1
                    text: group.size
                    font: Kirigami.Theme.smallFont
                    color: Style.subText
                    leftPadding: Kirigami.Units.smallSpacing * 1.5
                    rightPadding: leftPadding
                    background: Rectangle { radius: height / 2; color: Style.chip }
                }
                Item { Layout.fillWidth: true }
                QQC2.Button {
                    objectName: "fold-" + group.section
                    visible: group.size > centre.foldAfter
                    flat: true
                    font: Kirigami.Theme.smallFont
                    text: group.open ? i18n("Show less") : i18np("Show 1 more", "Show %1 more", group.size - centre.foldAfter)
                    onClicked: centre.toggleGroup(group.section)
                }
                IconButton {
                    objectName: "mute-" + group.section
                    implicitWidth: Kirigami.Units.gridUnit * 1.5
                    toggles: true
                    on: group.muted
                    onClicked: Server.setMuted(group.section, !group.muted)
                    iconScale: 0.8
                    iconName: "notifications-disabled-symbolic"
                    label: group.muted ? i18n("%1 is muted: no popups. Click to allow them again.", group.name)
                                       : i18n("Mute %1: no popups, only this list", group.name)
                }
                IconButton {
                    objectName: "clearGroup-" + group.section
                    implicitWidth: Kirigami.Units.gridUnit * 1.5
                    iconScale: 0.7
                    iconName: "window-close-symbolic"
                    label: i18n("Clear the notifications of %1", group.name)
                    onClicked: Server.clearHistory(group.section)
                }
            }

            delegate: HistoryItem {
                width: ListView.view.width
                when: centre.ago(time)
                folded: groupIndex >= centre.foldAfter && centre.openGroups[appName] !== true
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

        // ---- the settings: do not disturb, quiet hours, apps ----
        Flickable {
            id: settings
            objectName: "settings"
            visible: centre.page === "settings"
            y: panel.bodyTop
            height: parent.height - y - Kirigami.Units.largeSpacing
            x: Kirigami.Units.largeSpacing
            width: parent.width - x * 2
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentHeight: settingsColumn.implicitHeight
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                parent: panel
                x: panel.width - width - 2
                y: settings.y
                height: settings.height
                // (only for the page that shows)
                policy: settings.visible ? QQC2.ScrollBar.AsNeeded : QQC2.ScrollBar.AlwaysOff
            }

            // the times one can pick: every half hour, and the one that is set
            function times(current) {
                const out = [];
                for (let m = 0; m < 24 * 60; m += 30) out.push({ text: centre.clockOf(m), value: m });
                if (current % 30 !== 0) {
                    out.push({ text: centre.clockOf(current), value: current });
                    out.sort((a, b) => a.value - b.value);
                }
                return out;
            }
            // the apps to choose from: those with notifications here, and the muted ones
            readonly property var apps: {
                const out = Server.history.count >= 0 ? Server.history.apps() : [];
                for (const a of Server.mutedApps)
                    if (out.indexOf(a) < 0) out.push(a);
                return out;
            }

            ColumnLayout {
                id: settingsColumn
                width: settings.width
                spacing: Kirigami.Units.smallSpacing * 2

                SectionLabel {
                    first: true
                    text: i18n("Do not disturb")
                    Layout.leftMargin: Kirigami.Units.smallSpacing
                }
                SwitchCard {
                    objectName: "dndSwitch"
                    iconName: "notifications-disabled-symbolic"
                    title: i18n("Do not disturb")
                    subtitle: Server.doNotDisturb && Server.doNotDisturbUntil.getTime() > 0
                              ? i18n("On until %1", centre.clock(Server.doNotDisturbUntil))
                              : i18n("Only critical notifications pop up; the others wait in this list")
                    isOn: Server.doNotDisturb
                    onSwitched: on => Server.doNotDisturb = on
                }
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing * 2
                    Layout.fillWidth: true
                    QQC2.Button {
                        objectName: "dndHour"
                        text: i18n("For 1 hour")
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        onClicked: Server.setDoNotDisturbFor(60)
                    }
                    QQC2.Button {
                        objectName: "dndMorning"
                        text: i18n("Until %1 tomorrow", centre.clockOf(8 * 60))
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        onClicked: Server.setDoNotDisturbFor(centre.untilMorning())
                    }
                }
                SwitchCard {
                    objectName: "quietHours"
                    iconName: "clock-symbolic"
                    title: i18n("Quiet hours")
                    subtitle: Server.scheduleEnabled ? i18n("Every day from %1 to %2", centre.clockOf(Server.scheduleFrom), centre.clockOf(Server.scheduleTo))
                                                     : i18n("Do not disturb at the same time every day")
                    isOn: Server.scheduleEnabled
                    onSwitched: on => Server.scheduleEnabled = on
                }
                ComboCard {
                    objectName: "quietFrom"
                    visible: Server.scheduleEnabled
                    title: i18n("From")
                    comboWidth: Kirigami.Units.gridUnit * 7
                    model: settings.times(Server.scheduleFrom)
                    value: Server.scheduleFrom
                    onActivated: v => Server.scheduleFrom = v
                }
                ComboCard {
                    objectName: "quietTo"
                    visible: Server.scheduleEnabled
                    title: i18n("To")
                    comboWidth: Kirigami.Units.gridUnit * 7
                    model: settings.times(Server.scheduleTo)
                    value: Server.scheduleTo
                    onActivated: v => Server.scheduleTo = v
                }

                SectionLabel {
                    text: i18n("Popups by app")
                    Layout.leftMargin: Kirigami.Units.smallSpacing
                }
                QQC2.Label {
                    objectName: "noApps"
                    visible: settings.apps.length === 0
                    text: i18n("Apps appear here once they have sent a notification.")
                    color: Style.subText
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.smallSpacing
                }
                Repeater {
                    model: settings.apps
                    delegate: SwitchCard {
                        required property string modelData
                        readonly property bool muted: Server.mutedApps.indexOf(modelData) >= 0
                        objectName: "app-" + modelData
                        title: modelData !== "" ? modelData : i18n("Other")
                        subtitle: muted ? i18n("Muted: no popups, only this list") : i18n("Shows popups")
                        isOn: !muted
                        onSwitched: on => Server.setMuted(modelData, !on)
                    }
                }
            }
        }
    }
}
