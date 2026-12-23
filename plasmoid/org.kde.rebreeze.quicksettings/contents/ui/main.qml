/*
    ReBreeze Quick Settings

    Network, volume and battery as one button in the panel.
    A click opens the quick settings: tiles (Wi-Fi, Bluetooth, airplane mode,
    power saving, night light, do not disturb), sliders for brightness and
    volume, and detail pages for networks, devices, outputs and power modes.

    Every backend is loaded on its own: if a Plasma module is missing, only
    its tile or slider disappears.

    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    Loader { id: audioLoader; source: "AudioBackend.qml"; visible: false }
    Loader { id: netLoader; source: "NetworkBackend.qml"; visible: false }
    Loader { id: btLoader; source: "BluetoothBackend.qml"; visible: false }
    Loader { id: powerLoader; source: "PowerBackend.qml"; visible: false }
    Loader { id: notifyLoader; source: "NotifyBackend.qml"; visible: false }
    Loader { id: mediaLoader; source: "MediaBackend.qml"; visible: false }
    readonly property var audio: audioLoader.status === Loader.Ready ? audioLoader.item : null
    readonly property var net: netLoader.status === Loader.Ready ? netLoader.item : null
    readonly property var bt: btLoader.status === Loader.Ready ? btLoader.item : null
    readonly property var power: powerLoader.status === Loader.Ready ? powerLoader.item : null
    readonly property var notify: notifyLoader.status === Loader.Ready ? notifyLoader.item : null
    readonly property var media: mediaLoader.status === Loader.Ready ? mediaLoader.item : null

    // opens a settings page: the ReBreeze settings app, otherwise System Settings
    P5Support.DataSource {
        id: runner
        engine: "executable"
        onNewData: sourceName => disconnectSource(sourceName)
    }
    function openSettings(module) {
        // the apps are in ~/.local/bin, often not in the PATH of Plasma
        runner.connectSource(`PATH="$HOME/.local/bin:$PATH"; rebreeze-settings ${module} || systemsettings ${module}`);
        root.expanded = false;
    }

    // The accent of tiles, sliders and the play button: the selection colour of
    // the colour scheme (ReBreeze: a vivid accent), with its text colour on it.
    // A muted or greyish selection (other colour schemes) gets full saturation.
    readonly property bool vividSelection: {
        const s = Kirigami.Theme.highlightColor.hslSaturation;
        return s > 0.5 || s < 0.08;
    }
    readonly property color accent: {
        const c = Kirigami.Theme.highlightColor;
        return vividSelection ? c : Qt.hsla(c.hslHue, 0.9, Math.min(Math.max(c.hslLightness, 0.48), 0.56), 1);
    }
    readonly property color onAccent: vividSelection
        ? Kirigami.Theme.highlightedTextColor
        : (0.2126 * accent.r + 0.7152 * accent.g + 0.0722 * accent.b > 0.62 ? "#1b1b1d" : "white")

    readonly property bool airplaneMode: Plasmoid.configuration.airplaneMode
    function setAirplaneMode(on) { Plasmoid.configuration.airplaneMode = on; }

    function volumeStep(steps) {
        if (audio)
            audio.setPercent(audio.percent + steps * Plasmoid.configuration.volumeStep);
    }

    preferredRepresentation: compactRepresentation
    Plasmoid.icon: net ? net.icon : "preferences-system"
    Plasmoid.status: PlasmaCore.Types.ActiveStatus

    toolTipMainText: {
        if (!net)
            return Plasmoid.title;
        if (net.connecting)
            return i18n("Connecting…");
        return net.activeName ? net.activeName : (net.online ? i18n("Connected") : i18n("Not connected"));
    }
    toolTipSubText: {
        const lines = [];
        if (audio)
            lines.push(audio.muted ? i18n("Volume: muted") : i18n("Volume: %1%", audio.percent));
        if (power && power.hasBattery)
            lines.push(i18n("Battery: %1%", power.percent));
        return lines.join("\n");
    }

    compactRepresentation: CompactButton {}
    fullRepresentation: QuickPanel {}
}
