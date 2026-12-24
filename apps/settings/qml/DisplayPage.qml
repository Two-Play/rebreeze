/*
    Own page "Display", replaces the KDE module kcm_kscreen: the screens
    in their arrangement (drag to rearrange), below the settings of the
    chosen one: on/off, main screen, mirroring, resolution, refresh rate,
    scale, orientation and auto-rotation, brightness, HDR, colour profile,
    colour accuracy and resolution, RGB range, overscan, adaptive sync,
    sharpness; and the global settings for older X11 apps and tearing.

    Changes go through kscreen-doctor, the same KScreen backend the KDE
    module uses. kscreen-doctor's JSON lacks some values; they are taken
    from its text output (which also tells what a screen can do) and from
    KWin's own output store (kwinoutputconfig.json). A change that could
    leave the screen unusable has to be kept within 15 seconds, otherwise
    it is undone.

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
    property string currentName: ""
    readonly property var output: outputs.find(o => o.name === currentName) || outputs[0] || null
    readonly property var enabledOutputs: outputs.filter(o => o.enabled)
    // commands that undo the last change while it is not confirmed
    property var revertCommands: []
    property int countdown: 0

    // ---- Reading -------------------------------------------------------
    // "Output: 1 DP-3 <uuid>" blocks of `kscreen-doctor -o`: {name: {uuid, Key: value}}
    function parseText(text) {
        const out = {};
        let cur = null;
        for (const raw of text.replace(/\x1b\[[0-9;]*m/g, "").split("\n")) {
            const head = raw.match(/^Output:\s+\d+\s+(\S+)\s*(\S*)/);
            if (head) { cur = { uuid: head[2] }; out[head[1]] = cur; continue; }
            const kv = raw.match(/^\s+([^:]+):\s*(.*)$/);
            if (cur && kv) cur[kv[1].trim()] = kv[2].trim();
            else if (cur && raw.trim() !== "") cur[raw.trim()] = true;
        }
        return out;
    }
    function load() {
        let data = {};
        try { data = JSON.parse(Sys.run("kscreen-doctor", ["-j"]) || "{}"); } catch (e) {}
        const text = parseText(Sys.run("kscreen-doctor", ["-o"]) || "");
        // KWin's store, by uuid: the values kscreen-doctor does not print
        const stored = {};
        try {
            const cfg = JSON.parse(Sys.readFile(Sys.configPath() + "/kwinoutputconfig.json") || "[]");
            const list = (cfg.find(s => s.name === "outputs") || { data: [] }).data;
            for (const o of list) if (o.uuid) stored[o.uuid] = o;
        } catch (e) {}
        const list = (data.outputs || []).filter(o => o.connected);
        for (const o of list) {
            const t = text[o.name] || {};
            o.text = t;
            o.stored = stored[t.uuid] || {};
            o.caps = {
                vrr: o.vrrPolicy !== undefined && t["Vrr"] !== "incapable",
                hdr: t["HDR"] !== undefined && t["HDR"] !== "incapable",
                rgbRange: t["RgbRange"] !== undefined && t["RgbRange"] !== "unknown",
                bpc: t["Color resolution"] !== undefined && t["Color resolution"] !== "unknown",
                edr: t["Allow EDR"] !== undefined && t["Allow EDR"] !== "unsupported",
                sharpness: t["Sharpness control"] !== undefined && t["Sharpness control"] !== "unsupported",
                autoBrightness: t["Automatic brightness"] !== undefined && t["Automatic brightness"] !== "unsupported",
                autoRotate: t["Auto Rotate Policy"] !== undefined && t["Auto Rotate Policy"] !== "incapable",
                // adaptive backlight modulation (laptop panels of AMD graphics)
                abm: t["Adaptive backlight modulation"] !== undefined && !/unsupported|incapable/.test(t["Adaptive backlight modulation"]),
                brightness: String(t["Brightness control"] || "").startsWith("supported"),
                icc: t["ICC profile"] !== undefined && t["ICC profile"] !== "incapable",
                ddc: o.stored.detectedDdcCi === true,
                // KWin offers overscan only where the driver has it (HDMI and
                // DVI mostly); the text output prints it for every screen
                overscan: /^(HDMI|DVI)/.test(o.name) || Number(t["Overscan"] || 0) > 0
            };
        }
        // enabled ones first, by priority
        outputs = list.sort((a, b) => (a.enabled === b.enabled ? a.priority - b.priority : (a.enabled ? -1 : 1)));
        if (!outputs.some(o => o.name === currentName) && outputs.length > 0) currentName = outputs[0].name;
        tabletMode = !!data.tabletModeAvailable;
    }
    property bool tabletMode: false
    // the HDR calibration window (full screen on the chosen screen)
    property var calibration: null
    function calibrateHdr() {
        if (!output) return null;
        calibration = calibrationComponent.createObject(null, { output: output });
        calibration.finished.connect(() => { page.load(); calibration.destroy(); page.calibration = null; });
        calibration.start();
        return calibration;
    }
    Component {
        id: calibrationComponent
        InputHdrCalibration {}
    }
    Component.onCompleted: load()
    // leaving the page (back, search, another area, closing the window)
    // must not leave a mode nobody confirmed
    Component.onDestruction: if (countdown > 0) undo()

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
        // while a countdown runs, the first starting value of each setting
        // wins: a second change must not overwrite the way back of the first
        const merged = countdown > 0 ? revertCommands.slice() : [];
        const keyOf = c => c.split(".").slice(0, 3).join(".");
        for (const r of revert) {
            if (!merged.some(m => keyOf(m) === keyOf(r))) merged.push(r);
        }
        revertCommands = merged;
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
    readonly property bool on: !!output && output.enabled
    readonly property var stored: output ? output.stored : ({})
    readonly property var caps: output ? output.caps : ({})
    readonly property var mode: modeOf(output)
    readonly property bool hdrOn: !!output && !!output.hdr
    function label(o) {
        return Sys.monitorName(o.name) || o.name;
    }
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
    // the screen's size in the arrangement (logical pixels)
    function logicalSize(o) {
        if (o.size && o.size.width > 0) return o.size;
        const m = modeOf(o);
        if (!m) return { width: 1920, height: 1080 };
        const portrait = o.rotation === 2 || o.rotation === 8;
        const w = (portrait ? m.size.height : m.size.width) / (o.scale || 1);
        const h = (portrait ? m.size.width : m.size.height) / (o.scale || 1);
        return { width: Math.round(w), height: Math.round(h) };
    }

    // global settings (kwinrc), KWin re-reads them
    function kwin(group, key, fallback) {
        Sys.revision;
        return Sys.read("kwinrc", group, key, fallback);
    }
    function setKwin(group, key, value) {
        Sys.write("kwinrc", group, key, value);
        Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
    }

    // ---- Keep the change? ----------------------------------------------
    // a dialog: an inline message at the top of a scrolling page is overlooked
    ConfirmDialog {
        id: keepAsk
        title: i18n("Keep these display settings?")
        text: i18np("Reverting in %1 second.", "Reverting in %1 seconds.", page.countdown)
        acceptText: i18n("Keep changes")
        acceptIcon: "dialog-ok"
        otherText: i18n("Revert")
        otherIcon: "edit-undo"
        cancelVisible: false
        closePolicy: QQC2.Popup.NoAutoClose
        onAccepted: page.keep()
        onOther: { page.undo(); close(); }
        onRejected: page.undo()
    }
    onCountdownChanged: {
        if (countdown > 0 && !keepAsk.visible) keepAsk.open();
        else if (countdown <= 0 && keepAsk.visible) keepAsk.close();
    }

    // ---- Screens -------------------------------------------------------
    QQC2.Label {
        visible: page.outputs.length === 0
        text: i18n("No screen information available.")
        color: Style.subText
    }
    InputScreenArrangement {
        objectName: "arrangement"
        visible: page.enabledOutputs.length > 1
        Layout.fillWidth: true
        screens: page.enabledOutputs.map(o => {
            const s = page.logicalSize(o);
            return { name: o.name, label: page.label(o), x: o.pos.x, y: o.pos.y, width: s.width, height: s.height, current: o.name === page.currentName };
        })
        onPicked: name => page.currentName = name
        onMoved: positions => {
            const cmd = [];
            const back = [];
            let changed = false;
            for (const name in positions) {
                const o = page.outputs.find(x => x.name === name);
                if (positions[name][0] !== o.pos.x || positions[name][1] !== o.pos.y) changed = true;
                cmd.push("output." + name + ".position." + positions[name][0] + "," + positions[name][1]);
                back.push("output." + name + ".position." + o.pos.x + "," + o.pos.y);
            }
            // put down where it was: nothing to confirm
            if (changed) page.risky(cmd, back);
        }
    }
    RowLayout {
        visible: page.enabledOutputs.length > 1
        Layout.fillWidth: true
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        QQC2.Label {
            text: i18n("Drag the screens to arrange them like on your desk.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        QQC2.Button {
            text: i18n("Identify")
            icon.name: "documentinfo"
            onClicked: Sys.call("session", "org.kde.KWin", "/org/kde/KWin/Effect/OutputLocator1", "org.kde.KWin.Effect.OutputLocator1", "show")
        }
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
                readonly property var m: page.modeOf(modelData)
                Layout.preferredWidth: 1
                iconName: "monitor"
                title: page.label(modelData) + (modelData.priority === 1 && modelData.enabled ? "  ·  " + i18n("Main") : "")
                subtitle: modelData.enabled && m ? i18nc("connector · resolution", "%1 · %2 × %3", modelData.name, m.size.width, m.size.height) : i18nc("connector · off", "%1 · off", modelData.name)
                current: modelData.name === page.currentName
                onClicked: page.currentName = modelData.name
            }
        }
    }
    // a single screen: just its name
    QQC2.Label {
        visible: page.outputs.length === 1
        textFormat: Text.PlainText
        text: page.output ? page.label(page.output) + "  ·  " + page.output.name : ""
        color: Style.subText
        Layout.bottomMargin: Kirigami.Units.largeSpacing
    }

    // ---- The chosen screen ---------------------------------------------
    SwitchCard {
        visible: page.outputs.length > 1 && !!page.output
        iconName: "monitor"
        title: i18n("Use this screen")
        subtitle: i18n("Turned off, it shows nothing")
        isOn: page.on
        // never turn off the last screen
        enabled: !page.on || page.enabledOutputs.length > 1
        onSwitched: on => {
            const cmd = page.key + (on ? "enable" : "disable");
            const back = page.key + (on ? "disable" : "enable");
            if (on) page.run([cmd]); else page.risky([cmd], [back]);
        }
    }
    SettingCard {
        visible: page.enabledOutputs.length > 1 && page.on
        iconName: "starred-symbolic"
        title: i18n("Main screen")
        subtitle: i18n("Panels and new windows prefer it; some games use it too")
        chevron: false
        QQC2.Button {
            text: page.output && page.output.priority === 1 ? i18n("This is the main screen") : i18n("Make main screen")
            enabled: !!page.output && page.output.priority !== 1
            onClicked: page.run([page.key + "priority.1"])
        }
    }
    ComboCard {
        visible: page.enabledOutputs.length > 1 && page.on
        iconName: "video-display"
        title: i18n("Show the same as")
        subtitle: i18n("Mirror another screen instead of extending the desktop")
        model: [{ value: "none", text: i18n("Nothing, extend the desktop") }].concat(
            page.enabledOutputs.filter(o => o.name !== page.currentName).map(o => ({ value: o.name, text: page.label(o) })))
        value: {
            if (!page.output || !page.output.replicationSource) return "none";
            const src = page.outputs.find(o => o.id === page.output.replicationSource);
            return src ? src.name : "none";
        }
        comboWidth: Kirigami.Units.gridUnit * 13
        onActivated: v => {
            const src = page.outputs.find(o => o.id === page.output.replicationSource);
            page.risky([page.key + "mirror." + v], [page.key + "mirror." + (src ? src.name : "none")]);
        }
    }

    // ---- Scale and layout ----------------------------------------------
    SectionLabel {
        visible: page.on
        text: i18n("Scale and layout")
    }
    ComboCard {
        visible: page.on && !(page.output && page.output.replicationSource)
        iconName: "zoom-in"
        title: i18n("Scale")
        subtitle: i18n("Size of text, apps and other items")
        model: {
            const list = [1, 1.25, 1.5, 1.75, 2, 2.25, 2.5, 3];
            const cur = page.output ? Math.round(page.output.scale * 100) / 100 : 1;
            if (list.indexOf(cur) < 0) list.push(cur);
            return list.sort((a, b) => a - b).map(v => ({ value: v, text: i18nc("scale percent", "%1 %", Math.round(v * 100)) }));
        }
        value: page.output ? Math.round(page.output.scale * 100) / 100 : 1
        onActivated: v => page.risky([page.key + "scale." + v], [page.key + "scale." + page.output.scale])
    }
    Timer {
        id: scaleApply
        property int want: 100
        interval: 500
        onTriggered: {
            if (!page.output || Math.abs(want / 100 - page.output.scale) < 0.001) return;
            page.risky([page.key + "scale." + (want / 100)], [page.key + "scale." + page.output.scale]);
        }
    }
    SliderCard {
        visible: page.on && !(page.output && page.output.replicationSource)
        iconName: "transform-scale"
        title: i18n("Custom scale")
        subtitle: i18n("In steps of 5 %")
        from: 50; to: 300; stepSize: 5
        value: Math.round((page.output ? page.output.scale : 1) * 100)
        valueText: i18nc("scale percent", "%1 %", Math.round(value))
        // every arrow key is a step: wait until it has stopped, and do
        // nothing when the value is the one that is set anyway
        onChanged: v => { scaleApply.want = v; scaleApply.restart(); }
    }
    ComboCard {
        visible: page.on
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
        visible: page.on && page.rates.length > 1
        iconName: "chronometer"
        title: i18n("Refresh rate")
        subtitle: i18n("A higher rate makes movement smoother")
        model: page.rates.map(m => ({ value: m.id, text: i18nc("refresh rate", "%1 Hz", Math.round(m.refreshRate * 100) / 100) }))
        value: page.mode ? page.mode.id : ""
        onActivated: v => page.risky([page.key + "mode." + v], [page.key + "mode." + page.mode.id])
    }
    ComboCard {
        visible: page.on && page.caps.vrr === true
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
    ComboCard {
        visible: page.on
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
    ComboCard {
        visible: page.on && page.caps.autoRotate === true
        iconName: "rotation-allowed"
        title: i18n("Turn automatically")
        subtitle: i18n("With the position sensor of the device")
        model: [
            { value: "Never", text: i18n("Never") },
            { value: "InTabletMode", text: i18n("Only in tablet mode") },
            { value: "Always", text: i18n("Always") }
        ].filter(m => m.value !== "InTabletMode" || page.tabletMode)
        value: page.stored.autoRotation || "InTabletMode"
        onActivated: v => page.run([page.key + "autoRotatePolicy." + ({ Never: "never", InTabletMode: "inTabletMode", Always: "always" })[v]])
    }
    SpinCard {
        visible: page.on && page.caps.overscan === true
        iconName: "transform-scale"
        title: i18n("Overscan")
        subtitle: i18n("A frame around the picture, for TVs that cut off its edges")
        from: 0; to: 100
        suffix: " %"
        value: Number(page.output && page.output.text ? page.output.text["Overscan"] || 0 : 0)
        // apply after the typing or clicking has stopped
        onChanged: v => { overscanApply.pending = v; overscanApply.cmd = page.key + "overscan." + v; overscanApply.restart(); }
    }
    Timer {
        id: overscanApply
        property int pending: 0
        // the setting is named with its value when it is typed: the screen
        // may be another one when the timer runs out
        property string cmd: ""
        interval: 600
        onTriggered: if (cmd !== "") page.run([cmd])
    }

    // ---- Brightness and colour -----------------------------------------
    SectionLabel {
        visible: page.on && (page.caps.brightness || page.caps.autoBrightness || page.caps.ddc || page.caps.hdr
                             || page.caps.edr || page.caps.icc || page.caps.sharpness || page.caps.abm || page.hdrOn) === true
        text: i18n("Brightness and colour")
    }
    SliderCard {
        visible: page.on && (page.caps.brightness === true || page.hdrOn)
        iconName: "brightness-high"
        title: i18n("Brightness")
        from: 0; to: 100
        value: Math.round((page.output ? (page.output.brightness ?? 1) : 1) * 100)
        valueText: i18nc("percent", "%1 %", Math.round(value))
        onChanged: v => page.run([page.key + "brightness." + Math.round(v)])
    }
    SwitchCard {
        visible: page.on && page.caps.autoBrightness === true
        iconName: "display-brightness"
        title: i18n("Adapt brightness to the surroundings")
        subtitle: i18n("Uses the light sensor of the device")
        isOn: page.stored.automaticBrightness === true
        onSwitched: on => page.run([page.key + "autoBrightness." + (on ? "enable" : "disable")])
    }
    SliderCard {
        objectName: "abm"
        visible: page.on && page.caps.abm === true
        // KWin uses it only when efficiency is preferred over colour accuracy
        enabled: (page.stored.colorPowerTradeoff || "PreferEfficiency") === "PreferEfficiency"
        iconName: "battery-profile-powersave"
        title: i18n("Save power with the backlight")
        subtitle: enabled ? i18n("Dims the backlight and brightens the picture to match; colours get less accurate")
                          : i18n("Only when colour accuracy is set to prefer efficiency")
        from: 0; to: 4; stepSize: 1
        value: page.stored.abmLevel ?? (Number(String(page.output && page.output.text ? page.output.text["Adaptive backlight modulation"] : "").match(/\d/)?.[0]) || 0)
        valueText: value === 0 ? i18n("Off") : i18n("Level %1", Math.round(value))
        onChanged: v => page.run([page.key + "abm." + Math.round(v)])
    }
    SwitchCard {
        visible: page.on && page.caps.ddc === true && !page.hdrOn
        iconName: "video-display-brightness"
        title: i18n("Control the monitor's own brightness")
        subtitle: i18n("Over DDC/CI, like with the buttons on the monitor")
        isOn: page.stored.allowDdcCi !== false
        onSwitched: on => page.run([page.key + "ddcCi." + (on ? "allow" : "disallow")])
    }
    ExpanderCard {
        visible: page.on && page.caps.hdr === true
        objectName: "hdr"
        iconName: "color-management"
        title: i18n("Use HDR")
        subtitle: i18n("Brighter, more vivid pictures in HDR videos and games")
        switchable: true
        isOn: page.hdrOn
        onSwitched: on => { page.run([page.key + "hdr." + (on ? "enable" : "disable"), page.key + "wcg." + (on ? "enable" : "disable")]); expanded = on; }
        SliderCard {
            enabled: page.hdrOn
            title: i18n("Brightness of normal content")
            subtitle: i18n("Of everything that is not HDR (SDR)")
            from: 100; to: 1000; stepSize: 10
            value: page.output ? (page.output["sdr-brightness"] || 200) : 200
            valueText: i18nc("brightness in nits", "%1 nits", Math.round(value))
            onChanged: v => page.run([page.key + "sdr-brightness." + Math.round(v)])
        }
        SliderCard {
            enabled: page.hdrOn
            title: i18n("Highest brightness of the screen")
            subtitle: i18n("Lower it if bright parts lose detail")
            from: 200; to: 3000; stepSize: 50
            value: page.stored.maxPeakBrightnessOverride || 1000
            valueText: i18nc("brightness in nits", "%1 nits", Math.round(value))
            onChanged: v => page.run([page.key + "maxBrightnessOverride." + Math.round(v)])
        }
        SettingCard {
            enabled: page.hdrOn
            title: i18n("Calibrate HDR brightness")
            subtitle: i18n("Find the brightest white of the screen and set normal white, with test patterns")
            chevron: false
            QQC2.Button {
                objectName: "calibrate"
                text: i18n("Calibrate…")
                icon.name: "color-management"
                onClicked: page.calibrateHdr()
            }
        }
    }
    SwitchCard {
        visible: page.on && page.caps.edr === true && page.caps.hdr !== true
        iconName: "color-management"
        title: i18n("Show HDR content on this screen (EDR)")
        subtitle: i18n("Raises the backlight for HDR content; uses more battery")
        isOn: page.stored.edrPolicy === "always"
        onSwitched: on => page.run([page.key + "edrPolicy." + (on ? "always" : "never")])
    }
    ExpanderCard {
        visible: page.on && page.caps.icc === true
        iconName: "color-profile"
        title: i18n("Colour profile")
        subtitle: ({ sRGB: i18n("None"), ICC: i18n("ICC profile"), EDID: i18n("Built into the screen") })[page.hdrOn ? (page.stored.hdrColorProfileSource || "EDID") : (page.stored.colorProfileSource || "sRGB")] || ""
        ComboCard {
            title: page.hdrOn ? i18n("Profile in HDR") : i18n("Profile")
            model: (page.hdrOn ? [] : [{ value: "sRGB", text: i18n("None") }]).concat([
                { value: "ICC", text: i18n("ICC profile") },
                { value: "EDID", text: i18n("Built into the screen") }
            ])
            value: page.hdrOn ? (page.stored.hdrColorProfileSource || "EDID") : (page.stored.colorProfileSource || "sRGB")
            onActivated: v => page.run([page.key + (page.hdrOn ? "hdrColorProfileSource." : "colorProfileSource.") + v])
        }
        PathCard {
            visible: (page.hdrOn ? page.stored.hdrColorProfileSource : page.stored.colorProfileSource) === "ICC"
            title: i18n("ICC profile file")
            folder: false
            nameFilters: [i18n("ICC profiles (*.icc *.icm)")]
            path: page.hdrOn ? (page.stored.hdrIccProfilePath || "") : (page.output ? page.output.iccProfilePath || "" : "")
            onPicked: p => page.run([page.key + (page.hdrOn ? "hdrIccProfile." : "iccprofile.") + p])
        }
        SliderCard {
            visible: page.hdrOn || (page.stored.colorProfileSource || "sRGB") !== "sRGB"
            title: i18n("Colour intensity of normal content")
            subtitle: i18n("Makes sRGB colours more vivid")
            from: 0; to: 100
            value: Math.round((page.stored.sdrGamutWideness ?? 0) * 100)
            valueText: i18nc("percent", "%1 %", Math.round(value))
            onChanged: v => page.run([page.key + "sdrGamut." + Math.round(v)])
        }
        ComboCard {
            title: i18n("Colour accuracy")
            model: [
                { value: "PreferEfficiency", text: i18n("Prefer efficiency") },
                { value: "PreferAccuracy", text: i18n("Prefer accuracy") }
            ]
            value: page.stored.colorPowerTradeoff || "PreferEfficiency"
            onActivated: v => page.run([page.key + "colorPowerTradeoff." + (v === "PreferAccuracy" ? "preferAccuracy" : "preferEfficiency")])
        }
        ComboCard {
            visible: page.caps.bpc === true
            title: i18n("Limit colour depth to")
            subtitle: i18n("Of the picture sent to the screen; screenshots stay the same")
            model: [
                { value: 0, text: i18n("Automatic") },
                { value: 6, text: i18np("%1 bit per colour", "%1 bits per colour", 6) },
                { value: 8, text: i18np("%1 bit per colour", "%1 bits per colour", 8) },
                { value: 10, text: i18np("%1 bit per colour", "%1 bits per colour", 10) },
                { value: 12, text: i18np("%1 bit per colour", "%1 bits per colour", 12) }
            ]
            value: page.stored.maxBitsPerColor || 0
            onActivated: v => page.run([page.key + "maxbpc." + (v === 0 ? "automatic" : v)])
        }
        ComboCard {
            visible: page.caps.rgbRange === true
            title: i18n("RGB range")
            subtitle: i18n("Change it only if colours look washed out")
            model: [
                { value: "Automatic", text: i18n("Automatic") },
                { value: "Full", text: i18n("Full") },
                { value: "Limited", text: i18n("Limited") }
            ]
            value: page.stored.rgbRange || "Automatic"
            onActivated: v => page.run([page.key + "rgbrange." + v.toLowerCase()])
        }
    }
    SliderCard {
        visible: page.on && page.caps.sharpness === true
        iconName: "contrast"
        title: i18n("Sharpness")
        from: 0; to: 100
        value: Math.round((page.stored.sharpness ?? 0) * 100)
        valueText: i18nc("percent", "%1 %", Math.round(value))
        onChanged: v => page.run([page.key + "sharpness." + Math.round(v)])
    }

    // ---- For all screens -----------------------------------------------
    SectionLabel { text: i18n("For all screens") }
    RadioCard {
        objectName: "legacyScale"
        iconName: "preferences-desktop-display"
        title: i18n("Older apps (X11) on scaled screens")
        model: [
            { value: true, text: i18n("The apps scale themselves"), subtitle: i18n("Sharp where an app can scale, otherwise small") },
            { value: false, text: i18n("The system scales them"), subtitle: i18n("Always the right size, but slightly blurry") }
        ]
        value: page.kwin("Xwayland", "XwaylandClientsScale", true) === true
        onActivated: v => page.setKwin("Xwayland", "XwaylandClientsScale", v)
    }
    SwitchCard {
        iconName: "games-config-options"
        title: i18n("Allow tearing in full-screen windows")
        subtitle: i18n("Lowers the delay in games; not every graphics driver supports it")
        isOn: page.kwin("Compositing", "AllowTearing", true) === true
        onSwitched: on => page.setKwin("Compositing", "AllowTearing", on)
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "redshift-status-on"
        title: i18n("Night light")
        subtitle: i18n("Warmer colours in the evening")
        onClicked: page.moduleClicked("@nightlight")
    }
    SettingCard {
        iconName: "input-tablet"
        title: i18n("Touch screen")
        subtitle: i18n("Which screen a touch screen belongs to")
        onClicked: page.moduleClicked("@touchscreen")
    }
}
