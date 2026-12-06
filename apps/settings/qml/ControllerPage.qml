/*
    Own page "Game controllers": the connected controllers with battery and
    connection, and a live test (buttons light up, sticks and triggers
    move). Nothing is changed on the controller. Replaces the KDE module
    kcm_gamecontroller, including its switch to use a controller as pointer
    and keyboard.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

QQC2.ScrollView {
    id: page

    signal categoryClicked(string id)
    signal moduleClicked(string id)

    readonly property var devices: Gamepads.devices
    readonly property var device: devices.length > 0 ? devices[Math.min(Gamepads.current, devices.length - 1)] : null
    readonly property string family: device ? device.family : ""

    // read the controller only while the page is shown
    Component.onCompleted: Gamepads.active = true
    Component.onDestruction: Gamepads.active = false

    function connection(d) {
        return d.bus === "usb" ? i18n("USB") : d.bus === "bluetooth" ? i18n("Bluetooth") : i18n("Connected");
    }
    function batteryText(d) {
        if (d.battery < 0)
            return "";
        return d.charging ? i18nc("battery", "%1 % · charging", d.battery) : i18nc("battery", "%1 %", d.battery);
    }
    // button labels as printed on the controller
    function label(button) {
        const labels = {
            "playstation": { south: "✕", east: "○", north: "△", west: "□", l1: "L1", r1: "R1", l2: "L2", r2: "R2", select: i18n("Create"), start: i18n("Options") },
            "xbox": { south: "A", east: "B", north: "Y", west: "X", l1: "LB", r1: "RB", l2: "LT", r2: "RT", select: i18n("View"), start: i18n("Menu") },
            "nintendo": { south: "B", east: "A", north: "X", west: "Y", l1: "L", r1: "R", l2: "ZL", r2: "ZR", select: "−", start: "+" }
        };
        const generic = { south: "A", east: "B", north: "Y", west: "X", l1: "L1", r1: "R1", l2: "L2", r2: "R2", select: i18n("Select"), start: i18n("Start") };
        return (labels[family] || generic)[button];
    }
    function held(button) {
        return Gamepads.pressed.indexOf(button) >= 0;
    }

    contentWidth: availableWidth
    implicitWidth: Kirigami.Units.gridUnit * 20
    implicitHeight: Kirigami.Units.gridUnit * 20

    // ---- Parts of the drawing -------------------------------------------
    component Key: Rectangle {
        id: key
        property string name
        property string text: page.label(name) || ""
        readonly property bool on: page.held(name)
        width: Kirigami.Units.gridUnit * 1.9
        height: width
        radius: width / 2
        color: on ? Style.accent : Style.cardHover
        border.width: 1
        border.color: on ? Style.accent : Style.cardBorder
        Behavior on color { ColorAnimation { duration: 60 } }
        QQC2.Label {
            anchors.centerIn: parent
            text: key.text
            color: key.on ? Kirigami.Theme.backgroundColor : Style.text
            font.weight: Font.DemiBold
        }
    }
    component Pill: Rectangle {
        id: pill
        property string name
        property string text: page.label(name) || ""
        readonly property bool on: page.held(name)
        width: Kirigami.Units.gridUnit * 4
        height: Kirigami.Units.gridUnit * 1.3
        radius: height / 2
        color: on ? Style.accent : Style.cardHover
        border.width: 1
        border.color: on ? Style.accent : Style.cardBorder
        Behavior on color { ColorAnimation { duration: 60 } }
        QQC2.Label {
            anchors.centerIn: parent
            text: pill.text
            color: pill.on ? Kirigami.Theme.backgroundColor : Style.subText
            font: Kirigami.Theme.smallFont
        }
    }
    // a trigger: fills up as far as it is pressed
    component Trigger: Rectangle {
        id: trig
        property string name
        property real amount
        width: Kirigami.Units.gridUnit * 4
        height: Kirigami.Units.gridUnit * 1.3
        radius: Style.radius
        color: Style.cardHover
        border.width: 1
        border.color: Style.cardBorder
        clip: true
        Rectangle {
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: parent.width * Math.max(trig.amount, page.held(trig.name) ? 0.08 : 0)
            radius: Style.radius
            color: Style.accent
        }
        QQC2.Label {
            anchors.centerIn: parent
            text: page.label(trig.name) + (trig.amount > 0.01 ? "  " + Math.round(trig.amount * 100) + " %" : "")
            color: trig.amount > 0.5 ? Kirigami.Theme.backgroundColor : Style.subText
            font: Kirigami.Theme.smallFont
        }
    }
    component Arrow: Rectangle {
        property string name
        readonly property bool on: page.held(name)
        width: Kirigami.Units.gridUnit * 1.8
        height: width
        radius: 4
        color: on ? Style.accent : Style.cardHover
        border.width: 1
        border.color: on ? Style.accent : Style.cardBorder
        Behavior on color { ColorAnimation { duration: 60 } }
    }
    component Stick: Rectangle {
        id: stick
        property real dx
        property real dy
        property string name
        readonly property bool on: page.held(name)
        width: Kirigami.Units.gridUnit * 4.4
        height: width
        radius: width / 2
        color: "transparent"
        border.width: 1
        border.color: on ? Style.accent : Style.cardBorder
        // cross hair
        Rectangle { anchors.centerIn: parent; width: parent.width - 8; height: 1; color: Style.cardBorder }
        Rectangle { anchors.centerIn: parent; height: parent.height - 8; width: 1; color: Style.cardBorder }
        Rectangle {
            readonly property real reach: (stick.width - width) / 2
            width: Kirigami.Units.gridUnit * 1.8
            height: width
            radius: width / 2
            x: reach + stick.dx * reach
            y: reach + stick.dy * reach
            color: stick.on ? Style.accent : (Math.abs(stick.dx) + Math.abs(stick.dy) > 0 ? Style.alpha(Style.accent, 0.55) : Style.cardHover)
            border.width: 1
            border.color: Style.cardBorder
        }
    }

    // the title stays at the top once it has scrolled away
    PinnedHeader {
        objectName: "pinnedHeader"
        view: page
        leftMargin: pageColumn.x
        contentWidth: pageColumn.width
        shown: page.contentItem.contentY > fullHeader.y + fullHeader.height - Kirigami.Units.largeSpacing
        PageHeader {
            compact: true
            category: "devices"
            title: i18n("Game controllers")
            onCategoryClicked: id => page.categoryClicked(id)
        }
    }

    ColumnLayout {
        id: pageColumn
        width: Math.min(page.availableWidth - Kirigami.Units.gridUnit * 3, Kirigami.Units.gridUnit * 48)
        x: Kirigami.Units.gridUnit * 1.5
        spacing: 4

        PageHeader {
            id: fullHeader
            category: "devices"
            title: i18n("Game controllers")
            onCategoryClicked: id => page.categoryClicked(id)
        }

        // ---- Controllers ------------------------------------------------
        GridLayout {
            visible: page.devices.length > 0
            columns: Math.max(1, Math.min(3, Math.floor(width / (Kirigami.Units.gridUnit * 13))))
            columnSpacing: Kirigami.Units.largeSpacing
            rowSpacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            Repeater {
                model: page.devices
                delegate: DeviceTile {
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: 1
                    iconName: "input-gamepad"
                    title: modelData.name
                    subtitle: [page.connection(modelData), page.batteryText(modelData)].filter(t => t !== "").join(" · ")
                    current: index === Gamepads.current
                    onClicked: Gamepads.current = index
                }
            }
        }
        SettingCard {
            visible: page.devices.length === 0
            iconName: "input-gamepad"
            title: i18n("No controller connected")
            subtitle: i18n("Connect one with a cable or pair it over Bluetooth")
            chevron: false
        }

        // KWin's game controller plugin: the controller moves the pointer
        // and types (kwinrc [Plugins] gamecontrollerEnabled, like the KDE module)
        SwitchCard {
            objectName: "asPointer"
            Layout.topMargin: Kirigami.Units.smallSpacing
            iconName: "input-mouse"
            title: i18n("Use as pointer and keyboard")
            subtitle: i18n("Outside of games the controller moves the pointer and types; games still get it as a controller")
            isOn: { Sys.revision; return Sys.read("kwinrc", "Plugins", "gamecontrollerEnabled", false) === true; }
            onSwitched: on => {
                Sys.write("kwinrc", "Plugins", "gamecontrollerEnabled", on);
                Sys.call("session", "org.kde.KWin", "/Plugins", "org.kde.KWin.Plugins", on ? "LoadPlugin" : "UnloadPlugin", ["gamecontroller"]);
            }
        }
        Notice {
            visible: { Sys.revision; return page.devices.length > 0 && Sys.read("kwinrc", "Plugins", "gamecontrollerEnabled", false) !== true; }
            text: i18n("The computer may go to sleep or lock while you only use the controller.")
        }
        SettingCard {
            visible: !!page.device
            iconName: "documentinfo"
            title: i18n("Controller type")
            subtitle: page.device ? ({ playstation: "PlayStation", xbox: "Xbox", nintendo: "Nintendo" })[page.device.family] || i18n("Other") : ""
            chevron: false
            QQC2.Label {
                text: page.device ? page.connection(page.device) : ""
                color: Style.subText
            }
        }

        // ---- Battery ----------------------------------------------------
        SettingCard {
            visible: !!page.device && page.device.battery >= 0
            Layout.topMargin: Kirigami.Units.smallSpacing
            iconName: !page.device ? "battery-full" : page.device.charging ? "battery-full-charging" : page.device.battery > 60 ? "battery-full" : page.device.battery > 20 ? "battery-good" : "battery-low"
            title: i18n("Battery")
            subtitle: page.device && page.device.charging ? i18n("Charging") : i18n("On battery")
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                QQC2.ProgressBar {
                    from: 0; to: 100
                    value: page.device ? page.device.battery : 0
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                }
                QQC2.Label {
                    text: page.device ? i18nc("battery", "%1 %", page.device.battery) : ""
                    color: Style.subText
                    horizontalAlignment: Text.AlignRight
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 2.2
                }
            }
        }

        // ---- Live test --------------------------------------------------
        SectionLabel {
            visible: !!page.device
            text: i18n("Test")
        }
        Rectangle {
            visible: !!page.device
            Layout.fillWidth: true
            implicitHeight: pad.height + hint.implicitHeight + Kirigami.Units.gridUnit * 2.5
            radius: Style.radius
            color: Style.card
            border.width: 1
            border.color: Style.cardBorder

            QQC2.Label {
                id: hint
                anchors { top: parent.top; topMargin: Kirigami.Units.gridUnit * 0.8; horizontalCenter: parent.horizontalCenter }
                text: Gamepads.readable ? i18n("Press buttons and move the sticks") : i18n("The controller cannot be read (no permission)")
                color: Style.subText
            }

            // the controller from above
            Item {
                id: pad
                readonly property real u: Kirigami.Units.gridUnit
                readonly property var axes: Gamepads.axes
                width: u * 28
                height: u * 14
                anchors { top: hint.bottom; topMargin: u * 0.8; horizontalCenter: parent.horizontalCenter }
                scale: Math.min(1, (parent.width - u * 2) / width)
                transformOrigin: Item.Top

                Trigger { name: "l2"; amount: pad.axes.lt || 0; x: pad.u * 2; y: 0 }
                Trigger { name: "r2"; amount: pad.axes.rt || 0; x: pad.width - width - pad.u * 2; y: 0 }
                Pill { name: "l1"; x: pad.u * 2; y: pad.u * 1.7 }
                Pill { name: "r1"; x: pad.width - width - pad.u * 2; y: pad.u * 1.7 }

                Rectangle {
                    id: body
                    y: pad.u * 3.4
                    width: pad.width
                    height: pad.height - y
                    radius: pad.u * 3.5
                    color: Style.track
                    border.width: 1
                    border.color: Style.cardBorder

                    // d-pad
                    Item {
                        id: dpad
                        width: pad.u * 5.4
                        height: width
                        x: pad.u * 2.4
                        y: pad.u * 1.2
                        Arrow { name: "up"; x: (dpad.width - width) / 2; y: 0 }
                        Arrow { name: "down"; x: (dpad.width - width) / 2; y: dpad.height - height }
                        Arrow { name: "left"; x: 0; y: (dpad.height - height) / 2 }
                        Arrow { name: "right"; x: dpad.width - width; y: (dpad.height - height) / 2 }
                    }

                    // face buttons
                    Item {
                        id: face
                        width: pad.u * 5.6
                        height: width
                        x: body.width - width - pad.u * 2.4
                        y: pad.u * 1.1
                        Key { name: "north"; x: (face.width - width) / 2; y: 0 }
                        Key { name: "south"; x: (face.width - width) / 2; y: face.height - height }
                        Key { name: "west"; x: 0; y: (face.height - height) / 2 }
                        Key { name: "east"; x: face.width - width; y: (face.height - height) / 2 }
                    }

                    // middle
                    Row {
                        spacing: pad.u * 0.6
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: pad.u * 1.4
                        Pill { name: "select"; width: pad.u * 3.6 }
                        Key { name: "home"; text: "⌂"; width: pad.u * 1.6 }
                        Pill { name: "start"; width: pad.u * 3.6 }
                    }

                    Stick { name: "l3"; dx: pad.axes.lx || 0; dy: pad.axes.ly || 0; x: body.width / 2 - width - pad.u * 1.6; y: body.height - height - pad.u * 0.9 }
                    Stick { name: "r3"; dx: pad.axes.rx || 0; dy: pad.axes.ry || 0; x: body.width / 2 + pad.u * 1.6; y: body.height - height - pad.u * 0.9 }
                }
            }
        }

        // ---- More -------------------------------------------------------
        SectionLabel { text: i18n("More") }
        SettingCard {
            iconName: "network-bluetooth"
            title: i18n("Bluetooth")
            subtitle: i18n("Pair a wireless controller")
            onClicked: page.moduleClicked("@bluetooth")
        }
        Item { implicitHeight: Kirigami.Units.gridUnit * 2 }
    }
}
