/*
    The quick settings popup: main page with tiles and sliders, a footer with
    battery and settings, and detail pages that slide in from the right.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras

PlasmaExtras.Representation {
    id: panel

    // "" = main page, otherwise "network", "bluetooth", "audio", "power"
    property string page: ""
    readonly property int pad: Kirigami.Units.largeSpacing

    collapseMarginsHint: true
    Layout.preferredWidth: wantedWidth
    Layout.minimumWidth: Layout.preferredWidth
    Layout.maximumWidth: Layout.preferredWidth
    readonly property real wantedWidth: Kirigami.Units.gridUnit * 21
    readonly property real wantedHeight: page === "" ? mainPage.implicitHeight + footer.height
                                                     : Math.max(mainPage.implicitHeight + footer.height, Kirigami.Units.gridUnit * 22)
    Layout.preferredHeight: wantedHeight
    Layout.minimumHeight: Layout.preferredHeight
    Layout.maximumHeight: Layout.preferredHeight

    // back to the main page when the popup closes
    Connections {
        target: root
        function onExpandedChanged() {
            if (!root.expanded)
                panel.page = "";
            else if (root.net)
                root.net.scan();
        }
    }
    Keys.onEscapePressed: event => {
        if (page !== "") {
            page = "";
            event.accepted = true;
        } else {
            event.accepted = false;
        }
    }
    // The keyboard follows the pages: a page that opens takes the focus (its
    // back button), and going back returns it to what opened the page.
    // Without a focus ring unless the keyboard was used (no Tab reason).
    property Item opener: null
    onPageChanged: {
        if (page !== "") {
            const w = panel.Window.window;
            const f = w ? w.activeFocusItem : null;
            if (!opener && f && f !== panel)
                opener = f;
            if (detail.item && detail.shown === page)
                detail.item.focusFirst();
        } else if (mainPage.visible) {
            returnFocus();
        }
        // (else: once the main page is visible again, see mainPage)
    }
    function returnFocus() {
        if (opener)
            opener.forceActiveFocus(Qt.OtherFocusReason);
        opener = null;
    }

    // media playback: its own box above the popup
    MediaFlyout {
        anchorWindow: panel.Window.window
    }

    // ── tiles: built from what the backends offer ──────────────────────────
    readonly property var tiles: {
        const t = [];
        const net = root.net, bt = root.bt, power = root.power, notify = root.notify;
        if (net) {
            if (net.wifiAvailable) {
                t.push({ id: "wifi", icon: net.wifiEnabled ? net.icon : "network-wireless-disconnected",
                         text: net.wifiEnabled && net.activeName ? net.activeName : i18n("Wi-Fi"),
                         checked: net.wifiEnabled, details: "network" });
            } else {
                t.push({ id: "network", icon: net.icon,
                         text: net.activeName ? net.activeName : i18n("Network"),
                         checked: net.online, details: "network" });
            }
        }
        if (bt && bt.available) {
            t.push({ id: "bluetooth", icon: bt.isOn ? "network-bluetooth" : "network-bluetooth-inactive",
                     text: bt.connectedName ? bt.connectedName : i18n("Bluetooth"),
                     checked: bt.isOn, details: "bluetooth" });
        }
        if (root.hasRadios) {
            const on = root.airplaneMode;
            t.push({ id: "airplane", icon: on ? "network-flightmode-on" : "network-flightmode-off",
                     text: i18n("Airplane mode"), checked: on, details: "" });
        }
        if (power && power.hasProfiles) {
            const saver = power.profile === "power-saver";
            t.push({ id: "saver", icon: "battery-profile-powersave", text: i18n("Power saver"),
                     checked: saver, details: "power" });
        }
        if (power && power.hasNightLight) {
            t.push({ id: "night", icon: "redshift-status-on", text: i18n("Night light"),
                     checked: power.nightLightOn, details: "" });
        }
        if (notify) {
            t.push({ id: "dnd", icon: notify.doNotDisturb ? "notifications-disabled" : "notifications",
                     text: i18n("Do not disturb"), checked: notify.doNotDisturb, details: "" });
        }
        return t;
    }

    function toggleTile(id) {
        switch (id) {
        case "wifi": root.net.setWifi(!root.net.wifiEnabled); break;
        case "network": page = "network"; break;
        case "bluetooth": root.bt.setEnabled(!root.bt.isOn); break;
        case "airplane": root.setAirplaneMode(!root.airplaneMode); break;
        case "saver": root.power.setProfile(root.power.profile === "power-saver" ? "balanced" : "power-saver"); break;
        case "night": root.power.toggleNightLight(); break;
        case "dnd": root.notify.setDoNotDisturb(!root.notify.doNotDisturb); break;
        }
    }

    // ── pages ──────────────────────────────────────────────────────────────
    Item {
        id: pages
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: footer.top }
        clip: true

        ColumnLayout {
            id: mainPage
            width: pages.width
            x: panel.page === "" ? 0 : -pages.width * 0.25
            opacity: panel.page === "" ? 1 : 0
            visible: opacity > 0
            onVisibleChanged: if (visible && panel.page === "") panel.returnFocus()
            spacing: Kirigami.Units.largeSpacing
            Behavior on x { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }

            // three equal columns with fixed widths: long names (of the
            // network) must not widen a column
            Grid {
                id: tileGrid
                Layout.fillWidth: true
                Layout.topMargin: panel.pad * 1.5
                Layout.leftMargin: panel.pad * 1.5
                Layout.rightMargin: panel.pad * 1.5
                columns: 3
                columnSpacing: panel.pad
                rowSpacing: panel.pad
                readonly property real cell: (width - 2 * columnSpacing) / 3

                Repeater {
                    model: panel.tiles
                    Tile {
                        width: tileGrid.cell
                        iconName: modelData.icon
                        text: modelData.text
                        checked: modelData.checked
                        hasDetails: modelData.details !== ""
                        onToggled: panel.toggleTile(modelData.id)
                        onDetailsRequested: panel.page = modelData.details
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: panel.pad
                Layout.rightMargin: panel.pad
                Layout.bottomMargin: panel.pad * 1.5
                Layout.topMargin: panel.pad * 0.5
                spacing: 0

                Repeater {
                    model: root.power && root.power.hasBrightness ? root.power.displays : null
                    SliderRow {
                        Layout.fillWidth: true
                        iconName: "brightness-high"
                        iconClickable: false
                        iconToolTip: model.label || model.displayName
                        accessibleName: i18n("Brightness of %1", model.label || model.displayName)
                        value: model.brightness
                        to: model.maxBrightness
                        onMoved: v => root.power.setBrightness(model.displayName, Math.round(v))
                    }
                }

                SliderRow {
                    visible: root.audio !== null && root.audio.sink !== null
                    Layout.fillWidth: true
                    iconName: root.audio ? root.audio.icon : ""
                    iconToolTip: root.audio && root.audio.muted ? i18n("Unmute") : i18n("Mute")
                    accessibleName: i18n("Volume")
                    value: root.audio ? root.audio.percent : 0
                    hasDetails: true
                    detailsToolTip: i18n("Choose output")
                    onMoved: v => root.audio.setPercent(v)
                    onIconClicked: root.audio.toggleMute()
                    onDetailsRequested: panel.page = "audio"
                }
            }
        }

        Loader {
            id: detail
            width: pages.width
            height: pages.height
            x: panel.page !== "" ? 0 : pages.width
            opacity: panel.page !== "" ? 1 : 0
            visible: opacity > 0
            active: visible || panel.page !== ""
            Behavior on x { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
            // keep the last page while it slides out
            property string shown
            Connections {
                target: panel
                function onPageChanged() { if (panel.page !== "") detail.shown = panel.page; }
            }
            source: shown === "network" ? "NetworkPage.qml"
                  : shown === "bluetooth" ? "BluetoothPage.qml"
                  : shown === "audio" ? "AudioPage.qml"
                  : shown === "power" ? "PowerPage.qml" : ""
            onLoaded: {
                item.anchors.fill = detail;
                item.anchors.margins = panel.pad;
                item.back.connect(() => panel.page = "");
                if (panel.page !== "")
                    item.focusFirst();
            }
        }
    }

    // ── footer: battery left, settings right (a darker strip) ──────────────
    Rectangle {
        id: footer
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Kirigami.Units.gridUnit * 2.6
        color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.55)
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 1
            color: Qt.alpha(Kirigami.Theme.textColor, 0.08)
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: panel.pad * 1.5
            anchors.rightMargin: panel.pad
            spacing: Kirigami.Units.smallSpacing

            // power: the battery where there is one; opens the power page
            // (modes, blocking sleep), which links on to the settings
            PlasmaComponents3.ToolButton {
                id: powerButton
                objectName: "powerButton"
                readonly property bool battery: root.power !== null && root.power.hasBattery
                visible: root.power !== null
                icon.name: battery ? root.power.batteryIcon : "preferences-system-power-management"
                text: battery ? i18n("%1%", root.power.percent) : i18n("Power")
                Accessible.name: battery ? i18n("Battery: %1%", root.power.percent) : i18n("Power")
                PlasmaComponents3.ToolTip.text: {
                    if (!battery)
                        return i18n("Power modes, block sleep");
                    if (root.power.pluggedIn)
                        return root.power.charging ? i18n("Charging") : i18n("Plugged in");
                    const min = Math.round(root.power.remainingMsec / 60000);
                    return min > 0 ? i18n("%1 h %2 min remaining", Math.floor(min / 60), min % 60) : i18n("On battery");
                }
                PlasmaComponents3.ToolTip.visible: hovered
                onClicked: panel.page = panel.page === "power" ? "" : "power"
            }
            // shown while this panel keeps the computer awake
            PlasmaComponents3.ToolButton {
                objectName: "sleepBlockedHint"
                visible: root.power !== null && root.power.sleepBlocked === true
                icon.name: "system-suspend-inhibited"
                text: i18n("Sleep blocked")
                Accessible.name: i18n("Sleep and screen locking are blocked")
                PlasmaComponents3.ToolTip.text: Accessible.name
                PlasmaComponents3.ToolTip.visible: hovered
                onClicked: panel.page = "power"
            }
            Item { Layout.fillWidth: true }
            PlasmaComponents3.ToolButton {
                icon.name: "configure-symbolic"
                display: PlasmaComponents3.AbstractButton.IconOnly
                text: i18n("Settings")
                PlasmaComponents3.ToolTip.text: text
                PlasmaComponents3.ToolTip.visible: hovered
                onClicked: root.openSettings("")
            }
        }
    }
}
