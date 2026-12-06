/*
    Own page "Display": the connected screens as tiles, below the settings
    of the chosen one (resolution, refresh rate, scale, orientation, HDR,
    adaptive sync, main screen). Data and changes go through kscreen-doctor,
    the same backend the KDE module uses. A change that could leave the
    screen unusable (resolution, rate, scale, orientation, turning a screen
    off) has to be kept within 15 seconds, otherwise it is undone.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "system"
    title: i18n("Display")

    property var outputs: []
    property int current: 0
    readonly property var output: outputs.length > 0 ? outputs[Math.min(current, outputs.length - 1)] : null
    // commands that undo the last change while it is not confirmed
    property var revertCommands: []
    property int countdown: 0

    function load() {
        try {
            const data = JSON.parse(Sys.run("kscreen-doctor", ["-j"]) || "{}");
            outputs = (data.outputs || []).filter(o => o.connected)
                .sort((a, b) => (a.enabled === b.enabled ? a.priority - b.priority : (a.enabled ? -1 : 1)));
        } catch (e) {
            outputs = [];
        }
    }
    Component.onCompleted: load()

    function modeOf(o) {
        return o ? o.modes.find(m => m.id === o.currentModeId) : null;
    }
    function run(commands) {
        Sys.run("kscreen-doctor", commands);
        load();
    }
    // apply now, keep or undo within 15 s
    function risky(commands, revert) {
        run(commands);
        revertCommands = revert;
        countdown = 15;
        tick.start();
    }
    function keep() {
        tick.stop();
        revertCommands = [];
        countdown = 0;
    }
    function undo() {
        tick.stop();
        const r = revertCommands;
        revertCommands = [];
        countdown = 0;
        if (r.length > 0) run(r);
    }
    Timer {
        id: tick
        interval: 1000
        repeat: true
        onTriggered: {
            page.countdown -= 1;
            if (page.countdown <= 0) page.undo();
        }
    }

    readonly property string key: output ? "output." + output.name + "." : ""
    readonly property var mode: modeOf(output)
    // resolutions, largest first
    readonly property var sizes: {
        if (!output) return [];
        const seen = {};
        const list = [];
        for (const m of output.modes) {
            const k = m.size.width + "x" + m.size.height;
            if (seen[k]) continue;
            seen[k] = true;
            list.push(m.size);
        }
        return list.sort((a, b) => b.width * b.height - a.width * a.height);
    }
    readonly property var rates: {
        if (!output || !mode) return [];
        return output.modes.filter(m => m.size.width === mode.size.width && m.size.height === mode.size.height)
            .sort((a, b) => b.refreshRate - a.refreshRate);
    }
    function bestMode(size) {
        const same = output.modes.filter(m => m.size.width === size.width && m.size.height === size.height);
        // the same rate if possible, otherwise the highest
        const keepRate = same.find(m => Math.round(m.refreshRate) === Math.round(page.mode.refreshRate));
        return keepRate || same.sort((a, b) => b.refreshRate - a.refreshRate)[0];
    }
    function ratio(w, h) {
        const gcd = (a, b) => b ? gcd(b, a % b) : a;
        const g = gcd(w, h);
        const r = (w / g) + ":" + (h / g);
        return { "64:27": "21:9", "43:18": "21:9", "12:5": "21:9", "32:9": "32:9", "16:10": "16:10", "16:9": "16:9", "8:5": "16:10" }[r] || r;
    }
    readonly property var rotations: [
        { value: 1, text: i18n("Landscape"), word: "normal" },
        { value: 2, text: i18n("Portrait"), word: "left" },
        { value: 8, text: i18n("Portrait (flipped)"), word: "right" },
        { value: 4, text: i18n("Landscape (flipped)"), word: "inverted" }
    ]

    // ---- Keep the change? ----------------------------------------------
    Kirigami.InlineMessage {
        Layout.fillWidth: true
        Layout.bottomMargin: Kirigami.Units.largeSpacing
        visible: page.countdown > 0
        type: Kirigami.MessageType.Warning
        text: i18np("Keep these display settings? Reverting in %1 second.", "Keep these display settings? Reverting in %1 seconds.", page.countdown)
        actions: [
            Kirigami.Action { text: i18n("Keep changes"); icon.name: "dialog-ok"; onTriggered: page.keep() },
            Kirigami.Action { text: i18n("Revert"); icon.name: "edit-undo"; onTriggered: page.undo() }
        ]
    }

    // ---- Screens -------------------------------------------------------
    QQC2.Label {
        visible: page.outputs.length === 0
        text: i18n("No screen information available.")
        color: Style.subText
    }
    GridLayout {
        visible: page.outputs.length > 1
        columns: Math.max(1, Math.min(3, Math.floor(width / (Kirigami.Units.gridUnit * 13))))
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Layout.bottomMargin: Kirigami.Units.largeSpacing
        Repeater {
            model: page.outputs
            delegate: DeviceTile {
                required property var modelData
                required property int index
                readonly property var m: page.modeOf(modelData)
                Layout.preferredWidth: 1
                iconName: "monitor"
                title: (Sys.monitorName(modelData.name) || modelData.name) + (modelData.priority === 1 && modelData.enabled ? "  ·  " + i18n("Main") : "")
                subtitle: modelData.enabled && m ? i18nc("connector · resolution", "%1 · %2 × %3", modelData.name, m.size.width, m.size.height) : i18nc("connector · off", "%1 · off", modelData.name)
                current: index === page.current
                onClicked: page.current = index
            }
        }
    }
    // a single screen: just its name
    QQC2.Label {
        visible: page.outputs.length === 1
        text: page.output ? (Sys.monitorName(page.output.name) || page.output.name) + "  ·  " + page.output.name : ""
        color: Style.subText
        Layout.bottomMargin: Kirigami.Units.largeSpacing
    }

    // ---- Settings of the chosen screen ---------------------------------
    SwitchCard {
        visible: page.outputs.length > 1 && !!page.output
        iconName: "monitor"
        title: i18n("Use this screen")
        subtitle: i18n("Turned off, it shows nothing")
        isOn: !!page.output && page.output.enabled
        // never turn off the last screen
        enabled: !page.output || !page.output.enabled || page.outputs.filter(o => o.enabled).length > 1
        onSwitched: on => {
            const cmd = page.key + (on ? "enable" : "disable");
            const back = page.key + (on ? "disable" : "enable");
            if (on) page.run([cmd]); else page.risky([cmd], [back]);
        }
    }
    SettingCard {
        visible: page.outputs.filter(o => o.enabled).length > 1 && !!page.output && page.output.enabled
        iconName: "starred-symbolic"
        title: i18n("Main screen")
        subtitle: i18n("Panels and new windows prefer it")
        chevron: false
        QQC2.Button {
            text: page.output && page.output.priority === 1 ? i18n("This is the main screen") : i18n("Make main screen")
            enabled: !!page.output && page.output.priority !== 1
            onClicked: page.run([page.key + "priority.1"])
        }
    }

    SectionLabel {
        visible: !!page.output && page.output.enabled
        text: i18n("Scale and layout")
    }
    ComboCard {
        visible: !!page.output && page.output.enabled
        iconName: "zoom-in"
        title: i18n("Scale")
        subtitle: i18n("Size of text, apps and other items")
        model: {
            const list = [1, 1.25, 1.5, 1.75, 2, 2.25, 2.5, 3];
            const cur = page.output ? Math.round(page.output.scale * 100) / 100 : 1;
            if (list.indexOf(cur) < 0) list.push(cur);
            return list.sort((a, b) => a - b).map(v => ({ value: v, text: i18nc("scale percent", "%1 %", Math.round(v * 100)) + (v === 1 ? "  " + i18n("(recommended)") : "") }));
        }
        value: page.output ? Math.round(page.output.scale * 100) / 100 : 1
        onActivated: v => page.risky([page.key + "scale." + v], [page.key + "scale." + page.output.scale])
    }
    ComboCard {
        visible: !!page.output && page.output.enabled
        iconName: "view-fullscreen"
        title: i18n("Display resolution")
        subtitle: i18n("Adjust the resolution to fit the screen")
        model: page.sizes.map((s, i) => ({
            value: s.width + "x" + s.height,
            text: s.width + " × " + s.height + "  (" + page.ratio(s.width, s.height) + ")" + (i === 0 ? "  " + i18n("(recommended)") : "")
        }))
        value: page.mode ? page.mode.size.width + "x" + page.mode.size.height : ""
        comboWidth: Kirigami.Units.gridUnit * 14
        onActivated: v => {
            const s = page.sizes.find(x => x.width + "x" + x.height === v);
            const m = page.bestMode(s);
            if (m) page.risky([page.key + "mode." + m.id], [page.key + "mode." + page.mode.id]);
        }
    }
    ComboCard {
        visible: !!page.output && page.output.enabled && page.rates.length > 1
        iconName: "chronometer"
        title: i18n("Refresh rate")
        subtitle: i18n("A higher rate makes movement smoother")
        model: page.rates.map(m => ({ value: m.id, text: i18nc("refresh rate", "%1 Hz", Math.round(m.refreshRate * 100) / 100) }))
        value: page.mode ? page.mode.id : ""
        onActivated: v => page.risky([page.key + "mode." + v], [page.key + "mode." + page.mode.id])
    }
    ComboCard {
        visible: !!page.output && page.output.enabled
        iconName: "object-rotate-right"
        title: i18n("Display orientation")
        model: page.rotations
        value: page.output ? page.output.rotation : 1
        onActivated: v => {
            const now = page.rotations.find(r => r.value === page.output.rotation) || page.rotations[0];
            const to = page.rotations.find(r => r.value === v);
            page.risky([page.key + "rotation." + to.word], [page.key + "rotation." + now.word]);
        }
    }

    SectionLabel {
        visible: !!page.output && page.output.enabled && (page.output.hdr !== undefined || page.output.vrrPolicy !== undefined)
        text: i18n("Colour and motion")
    }
    SwitchCard {
        visible: !!page.output && page.output.enabled && page.output.hdr !== undefined
        iconName: "color-management"
        title: i18n("Use HDR")
        subtitle: i18n("Brighter, more vivid pictures in HDR videos and games")
        isOn: !!page.output && !!page.output.hdr
        onSwitched: on => page.run([page.key + "hdr." + (on ? "enable" : "disable")])
    }
    ComboCard {
        visible: !!page.output && page.output.enabled && page.output.vrrPolicy !== undefined
        iconName: "games-config-options"
        title: i18n("Adaptive sync")
        subtitle: i18n("Prevents tearing in games (VRR, FreeSync, G-Sync)")
        model: [
            { value: 2, text: i18n("Automatic") },
            { value: 1, text: i18n("Always") },
            { value: 0, text: i18n("Never") }
        ]
        value: page.output ? page.output.vrrPolicy : 2
        onActivated: v => page.run([page.key + "vrrpolicy." + ({ 0: "never", 1: "always", 2: "automatic" })[v]])
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "redshift-status-on"
        title: i18n("Night light")
        subtitle: i18n("Warmer colours in the evening")
        onClicked: page.moduleClicked("@nightlight")
    }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Arrangement, overscan, colour profiles and the complete KDE module")
        onClicked: page.moduleClicked("kcm_kscreen")
    }
}
