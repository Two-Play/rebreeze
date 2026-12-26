/*
    ReBreeze – the log-out dialog (ksmserver-logout-greeter): sleep,
    hibernate, restart, shut down, log out, cancel, over the dimmed desktop,
    in the look of the lock screen.

    The program loads this file as contents/logout/Logout.qml of the shell
    package, connects the signals below and provides (context properties):
    sdtype with ShutdownType (what was asked for; "default" shows every
    action, otherwise the one asked for with a countdown), maysd, canLogout,
    spdMethods, softwareUpdatePending and the hints about where a restart
    leads. If this file has an error, the program takes the dialog of
    Plasma's own shell.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick

Item {
    id: root

    signal logoutRequested()
    signal haltRequested()
    signal haltUpdateRequested()
    signal suspendRequested(int spdMethod)
    signal rebootRequested()
    signal rebootRequested2(int opt)
    signal rebootUpdateRequested()
    signal cancelRequested()
    signal lockScreenRequested()
    signal cancelSoftwareUpdateRequested()

    readonly property string domain: "rebreeze-lockscreen"
    // what the program says (a test may set other values)
    property int kind: sdtype
    property bool mayShutDown: maysd
    property bool mayLogOut: canLogout
    property bool maySleep: spdMethods.SuspendState === true
    property bool mayHibernate: spdMethods.HibernateState === true
    property bool updates: softwareUpdatePending === true

    readonly property bool all: kind === ShutdownType.ShutdownTypeDefault
    readonly property bool wantsReboot: kind === ShutdownType.ShutdownTypeReboot
    readonly property bool wantsHalt: kind === ShutdownType.ShutdownTypeHalt
    readonly property bool wantsLogout: kind === ShutdownType.ShutdownTypeNone

    SystemPalette { id: palette; colorGroup: SystemPalette.Active }
    readonly property color accent: {
        const c = palette.highlight;
        return Qt.hsla(c.hslHue, c.hslSaturation, Math.max(c.hslLightness, 0.64), 1);
    }
    readonly property real s: Math.max(0.7, Math.min(1.3, height / 1080))

    // ---- The actions on offer ------------------------------------------------------
    readonly property var actions: {
        const list = [];
        if (all && maySleep)
            list.push({ id: "sleep", icon: "suspend", text: i18nd(domain, "Sleep") });
        if (all && mayHibernate)
            list.push({ id: "hibernate", icon: "hibernate", text: i18nd(domain, "Hibernate") });
        if (mayShutDown && (all || wantsReboot)) {
            if (updates)
                list.push({ id: "rebootUpdate", icon: "reboot", text: i18nd(domain, "Install updates and restart") });
            list.push({ id: "reboot", icon: "reboot", text: i18nd(domain, "Restart") });
        }
        if (mayShutDown && (all || wantsHalt)) {
            if (updates)
                list.push({ id: "haltUpdate", icon: "power", text: i18nd(domain, "Install updates and shut down") });
            list.push({ id: "halt", icon: "power", text: i18nd(domain, "Shut down") });
        }
        if (mayLogOut && (all || wantsLogout))
            list.push({ id: "logout", icon: "logout", text: i18nd(domain, "Log out") });
        list.push({ id: "cancel", icon: "close", text: i18nd(domain, "Cancel") });
        return list;
    }
    // the action that was asked for: gets the keyboard, and happens when the countdown ends
    readonly property string wanted: wantsReboot ? (updates ? "rebootUpdate" : "reboot")
                                   : wantsHalt ? (updates ? "haltUpdate" : "halt")
                                   : wantsLogout ? "logout"
                                   : "halt"
    function trigger(id) {
        counting = false;
        perform(id);
    }
    // tells the program what to do (the test puts a recorder here, so that
    // nothing is asked of any session manager)
    property var perform: function (id) {
        switch (id) {
        case "sleep": root.suspendRequested(2); break;
        case "hibernate": root.suspendRequested(4); break;
        case "reboot": root.rebootRequested(); break;
        case "rebootUpdate": root.rebootUpdateRequested(); break;
        case "halt": root.haltRequested(); break;
        case "haltUpdate": root.haltUpdateRequested(); break;
        case "logout": root.logoutRequested(); break;
        default: root.cancelRequested();
        }
    }

    // ---- Countdown: only when one action was asked for -------------------------------
    property int remaining: 30
    property bool counting: !all
    Timer {
        interval: 1000
        repeat: true
        running: root.counting
        onTriggered: {
            root.remaining -= 1;
            if (root.remaining <= 0) root.trigger(root.wanted);
        }
    }

    // ---- Look --------------------------------------------------------------------
    Rectangle {
        anchors.fill: parent
        color: "#0b0c0e"
        opacity: 0.82
    }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.cancelRequested()
        onEntered: if (root.Window.window) root.Window.window.requestActivate()
    }

    property real shown: 0
    NumberAnimation on shown { from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic; running: true }

    Column {
        id: content
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 12 * (1 - root.shown)
        width: Math.min(parent.width - 48, 900)
        spacing: 22 * root.s
        opacity: root.shown

        Text {
            id: title
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            color: "#ffffff"
            font.pixelSize: Math.max(18, 26 * root.s)
            font.weight: Font.DemiBold
            text: {
                if (!root.counting)
                    return root.all ? i18nd(root.domain, "What would you like to do?") : i18nd(root.domain, "Choose an action");
                switch (root.wanted) {
                case "reboot": return i18ndp(root.domain, "Restarting in %1 second", "Restarting in %1 seconds", root.remaining);
                case "rebootUpdate": return i18ndp(root.domain, "Installing updates and restarting in %1 second", "Installing updates and restarting in %1 seconds", root.remaining);
                case "haltUpdate": return i18ndp(root.domain, "Installing updates and shutting down in %1 second", "Installing updates and shutting down in %1 seconds", root.remaining);
                case "logout": return i18ndp(root.domain, "Logging out in %1 second", "Logging out in %1 seconds", root.remaining);
                default: return i18ndp(root.domain, "Shutting down in %1 second", "Shutting down in %1 seconds", root.remaining);
                }
            }
            Accessible.role: Accessible.Heading
            Accessible.name: text
        }

        // where a restart leads, if not back here
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText      // the entry's name comes from the boot loader
            color: "#e3e4e8"
            font.pixelSize: Math.max(13, 15 * root.s)
            visible: text !== "" && (root.all || root.wantsReboot)
            text: rebootToFirmwareSetup ? (isUefi ? i18nd(root.domain, "After the restart the computer opens the UEFI firmware settings.")
                                                  : i18nd(root.domain, "After the restart the computer opens the firmware setup."))
                : rebootToBootLoaderMenu ? i18nd(root.domain, "After the restart the computer shows the boot loader menu.")
                : rebootToBootLoaderEntry !== "" ? i18nd(root.domain, "After the restart the computer starts %1.", rebootToBootLoaderEntry)
                : ""
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }
        Loader {
            width: parent.width
            source: "OtherUsers.qml"
            visible: status === Loader.Ready && item.count > 0 && !root.wantsLogout
            height: visible ? implicitHeight : 0
        }

        Flow {
            id: tiles
            anchors.horizontalCenter: parent.horizontalCenter
            // one row if it fits, else as many rows as it takes
            readonly property real tile: Math.max(104, 124 * root.s)
            width: Math.min(parent.width, Math.max(1, Math.floor((parent.width + spacing) / (tile + spacing))) * (tile + spacing) - spacing,
                            buttons.count * (tile + spacing) - spacing)
            spacing: 10 * root.s
            topPadding: 8 * root.s

            Repeater {
                id: buttons
                model: root.actions

                FocusScope {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property bool hovered: area.containsMouse

                    width: tiles.tile
                    height: face.height + label.implicitHeight + 14
                    activeFocusOnTab: true
                    focus: modelData.id === (root.all ? "halt" : root.wanted)

                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.text
                    Accessible.focusable: true
                    Accessible.onPressAction: root.trigger(modelData.id)

                    Rectangle {
                        id: face
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.max(52, 64 * root.s)
                        height: width
                        radius: width / 2
                        color: Qt.rgba(1, 1, 1, area.pressed ? 0.26 : (tile.hovered || tile.activeFocus ? 0.18 : 0.10))
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.16)
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: -4
                            radius: width / 2
                            color: "transparent"
                            visible: tile.activeFocus
                            border.width: 2
                            border.color: root.accent
                        }
                        Image {
                            anchors.centerIn: parent
                            width: Math.round(parent.width * 0.42)
                            height: width
                            sourceSize: Qt.size(width * 2, height * 2)
                            source: "../lockscreen/icons/" + tile.modelData.icon + ".svg"
                        }
                    }
                    Text {
                        id: label
                        anchors.top: face.bottom
                        anchors.topMargin: 10
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        textFormat: Text.PlainText
                        text: tile.modelData.text
                        color: "#ffffff"
                        opacity: tile.hovered || tile.activeFocus ? 1 : 0.86
                        font.pixelSize: Math.max(13, 14 * root.s)
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.trigger(tile.modelData.id)
                    }
                    Keys.onReturnPressed: root.trigger(modelData.id)
                    Keys.onEnterPressed: root.trigger(modelData.id)
                    Keys.onSpacePressed: root.trigger(modelData.id)
                    Keys.onLeftPressed: root.move(index, LayoutMirroring.enabled ? 1 : -1)
                    Keys.onRightPressed: root.move(index, LayoutMirroring.enabled ? -1 : 1)
                }
            }
        }
    }

    function move(from, step) {
        counting = false;
        const n = buttons.count;
        const next = buttons.itemAt((from + step + n) % n);
        if (next) next.forceActiveFocus(Qt.TabFocusReason);
    }

    // Escape cancels; any other key stops the countdown (somebody is there)
    focus: true
    Keys.onEscapePressed: root.cancelRequested()
    Keys.onPressed: event => {
        if (root.counting && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter && event.key !== Qt.Key_Space)
            root.counting = false;
    }
    Component.onCompleted: {
        for (let i = 0; i < buttons.count; ++i) {
            const item = buttons.itemAt(i);
            if (item && item.focus) { item.forceActiveFocus(Qt.TabFocusReason); return; }
        }
        const last = buttons.itemAt(buttons.count - 1);
        if (last) last.forceActiveFocus(Qt.TabFocusReason);
    }
}
