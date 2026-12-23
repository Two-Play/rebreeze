/*
    Own page "Drawing tablet", replaces the KDE module kcm_tablet: per
    tablet the screen it maps to, its orientation and the mapped area of
    screen and tablet; for the pen left-handed use, pen or mouse mode,
    following the mouse pointer, the pen buttons, the pressure curve and
    range, calibration (a full-screen crosshair wizard) and a tester for
    pressure and tilt; for the pad its buttons, rings and dials. Device
    settings go to KWin (InputDevices), which stores them like for the KDE
    module; button bindings and "sync with mouse" go to kcminputrc, where
    KWin reads them.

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
    area: "devices"
    title: i18n("Drawing tablet")

    // tablets: a pen and (maybe) a pad of the same hardware group
    readonly property var tablets: {
        InputDevices.revision;
        const pens = InputDevices.ofKind("pen");
        const pads = InputDevices.ofKind("pad");
        const out = pens.map(p => ({ name: p.name, pen: p.sysName, pad: (pads.find(d => d.group === p.group && p.group !== "") || { sysName: "" }).sysName }));
        // pads without a pen (not seen yet) are tablets too
        for (const d of pads)
            if (!out.some(t => t.pad === d.sysName)) out.push({ name: d.name, pen: "", pad: d.sysName });
        return out;
    }
    property int chosen: 0
    readonly property var tablet: tablets.length > 0 ? tablets[Math.min(chosen, tablets.length - 1)] : null
    readonly property string pen: tablet ? tablet.pen : ""
    readonly property string pad: tablet ? tablet.pad : ""

    function val(sys, prop) {
        InputDevices.revision;
        return sys === "" ? undefined : InputDevices.get(sys, prop);
    }
    readonly property var screens: {
        try {
            return (JSON.parse(Sys.run("kscreen-doctor", ["-j"]) || "{}").outputs || []).filter(o => o.enabled && o.connected);
        } catch (e) {
            return [];
        }
    }
    // the screen the pen maps to: "*" all screens, "" the current one
    readonly property string target: val(pen, "mapToWorkspace") === true ? "*" : String(val(pen, "outputName") || "")
    function area(prop) {
        const a = val(pen, prop);
        // a list from C++ arrives as a sequence, not as a JS array
        return a && a.length === 4 ? Array.from(a) : [0, 0, 1, 1];
    }
    // "stretch", "fit" (keep the aspect ratio) or "portion"
    // the mode the user chose is kept: what the numbers look like can fit
    // several (a whole-screen "part" is also "stretch"); without a choice it
    // is worked out from the numbers
    property string chosenMapping: ""
    onPenChanged: chosenMapping = ""
    readonly property string mapping: chosenMapping !== "" ? chosenMapping : derivedMapping
    readonly property string derivedMapping: {
        const o = area("outputArea"), i = area("inputArea");
        const full = r => r[0] === 0 && r[1] === 0 && r[2] === 1 && r[3] === 1;
        if (full(o) && full(i)) return "stretch";
        if (full(o) && i[0] === 0 && i[1] === 0) return "fit";
        return "portion";
    }
    // the tablet's size in mm and the size of the target screen
    function aspect() {
        const size = val(pen, "size");
        const s = page.screens.find(x => x.name === page.target) || page.screens[0];
        if (!size || size.length !== 2 || !(size[0] > 0) || !(size[1] > 0) || !s) return null;
        return { tablet: size[0] / size[1], screen: s.size.width / s.size.height };
    }
    function setMapping(v) {
        chosenMapping = v;
        if (v === "stretch" || v === "portion") {
            InputDevices.setArea(pen, "outputArea", 0, 0, 1, 1);
            if (val(pen, "supportsInputArea")) InputDevices.setArea(pen, "inputArea", 0, 0, 1, 1);
            if (v === "portion") InputDevices.setArea(pen, "outputArea", 0, 0, 0.5, 0.5);
        } else {
            // use the part of the tablet that has the screen's shape
            const a = aspect();
            InputDevices.setArea(pen, "outputArea", 0, 0, 1, 1);
            if (a && val(pen, "supportsInputArea")) {
                if (a.tablet > a.screen) InputDevices.setArea(pen, "inputArea", 0, 0, a.screen / a.tablet, 1);
                else InputDevices.setArea(pen, "inputArea", 0, 0, 1, a.tablet / a.screen);
            }
        }
    }
    // pressure curves: KWin stores the control points of one Bézier segment
    // from (0,0) to (1,1) as "x1,y1;x2,y2;1,1;" and reads the first two
    // points; presets are compared by those two points
    function curveKey(s) {
        const pts = String(s || "").split(";").filter(p => p.indexOf(",") > 0).slice(0, 2)
            .map(p => p.split(",").map(v => Math.round(Number(v) * 1000) / 1000).join(","));
        return pts.length === 2 ? pts.join(";") : "0,0;1,1";
    }
    readonly property string currentCurve: curveKey(val(pen, "pressureCurve") || val(pen, "defaultPressureCurve"))

    // "" or "tester"
    property string level: ""
    trail: level === "tester" ? [i18n("Try the pen")] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: InputTablet.watch(level === "tester" ? page.Window.window : null)
    Component.onDestruction: InputTablet.watch(null)

    // the calibration window
    property var calibration: null
    function calibrate() {
        const screen = String(val(pen, "outputName") || "");
        calibration = calibrationComponent.createObject(null, {
            pen: pen, oldMatrix: String(val(pen, "calibrationMatrix") || ""),
            outputArea: area("outputArea"), inputArea: area("inputArea")
        });
        calibration.finished.connect(() => { calibration.destroy(); page.calibration = null; });
        calibration.show();
        for (const s of Qt.application.screens) if (s.name === screen) calibration.screen = s;
        calibration.showFullScreen();
        return calibration;
    }
    Component {
        id: calibrationComponent
        InputTabletCalibration {}
    }
    // which mode of the pad the rings are set up for (pads with a mode
    // button switch the rings between up to four modes)
    property int ringMode: 0

    readonly property var curves: [
        { value: "0,0;1,1", text: i18n("Even") },
        { value: "0,0.5;0.5,1", text: i18n("Soft"), subtitle: i18n("Light strokes are already strong") },
        { value: "0.5,0;1,0.5", text: i18n("Firm"), subtitle: i18n("Needs more pressure for strong strokes") }
    ]

    readonly property int rings: pad !== "" ? Number(val(pad, "tabletPadRingCount") || 0) : 0
    readonly property int dials: pad !== "" ? Number(val(pad, "tabletPadDialCount") || 0) : 0
    readonly property int strips: pad !== "" ? Number(val(pad, "tabletPadStripCount") || 0) : 0
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            visible: page.tablets.length === 0
            text: i18n("No drawing tablet found. Connect one to change its settings.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        ComboCard {
            visible: page.tablets.length > 1
            iconName: "input-tablet"
            title: i18n("Tablet")
            model: page.tablets.map((t, i) => ({ value: i, text: t.name }))
            value: Math.min(page.chosen, page.tablets.length - 1)
            comboWidth: Kirigami.Units.gridUnit * 15
            onActivated: v => page.chosen = v
        }

        // ---- Screen --------------------------------------------------------
        SectionLabel { visible: page.pen !== ""; text: i18n("Screen") }
        ComboCard {
            objectName: "target"
            visible: page.pen !== ""
            iconName: "monitor"
            title: i18n("Map to")
            model: [
                { value: "", text: i18n("The screen with the pointer") },
                { value: "*", text: i18n("All screens") }
            ].concat(page.screens.map(s => ({ value: s.name, text: (Sys.monitorName(s.name) || s.name) + " (" + s.name + ")" })))
            value: page.target
            comboWidth: Kirigami.Units.gridUnit * 14
            onActivated: v => {
                InputDevices.set(page.pen, "mapToWorkspace", v === "*");
                InputDevices.set(page.pen, "outputName", v === "*" ? "" : v);
            }
        }
        ComboCard {
            visible: page.pen !== "" && page.val(page.pen, "supportsRotation") === true
            iconName: "object-rotate-right"
            title: i18n("Orientation")
            model: [
                { value: 0, text: i18n("Not rotated") },
                { value: 90, text: i18n("90° clockwise") },
                { value: 180, text: i18n("Upside down") },
                { value: 270, text: i18n("90° counterclockwise") }
            ]
            value: Number(page.val(page.pen, "rotation") || 0)
            onActivated: v => InputDevices.set(page.pen, "rotation", v)
        }
        ExpanderCard {
            visible: page.pen !== ""
            iconName: "transform-crop"
            title: i18n("Mapped area")
            subtitle: ({ stretch: i18n("Whole tablet on the whole screen"), fit: i18n("Keep the aspect ratio"), portion: i18n("Part of the screen") })[page.mapping]
            RadioCard {
                title: i18n("Use")
                model: [
                    { value: "stretch", text: i18n("Stretch to fill"), subtitle: i18n("The whole tablet on the whole screen") },
                    { value: "fit", text: i18n("Keep the aspect ratio"), subtitle: i18n("Circles stay round; a part of the tablet is not used") },
                    { value: "portion", text: i18n("Part of the screen"), subtitle: i18n("The tablet covers only an area of the screen") }
                ].filter(m => m.value !== "fit" || page.val(page.pen, "supportsInputArea") === true)
                value: page.mapping
                onActivated: v => page.setMapping(v)
            }
            Repeater {
                model: page.mapping === "portion" ? [
                    { i: 0, text: i18n("Screen area: left edge") }, { i: 1, text: i18n("Screen area: top edge") },
                    { i: 2, text: i18n("Screen area: width") }, { i: 3, text: i18n("Screen area: height") }
                ] : []
                delegate: SpinCard {
                    required property var modelData
                    title: modelData.text
                    from: modelData.i < 2 ? 0 : 5; to: 100; suffix: " %"
                    value: Math.round(page.area("outputArea")[modelData.i] * 100)
                    onChanged: v => {
                        const a = page.area("outputArea").slice();
                        a[modelData.i] = v / 100;
                        // the area must stay on the screen
                        a[2] = Math.min(a[2], 1 - a[0]);
                        a[3] = Math.min(a[3], 1 - a[1]);
                        InputDevices.setArea(page.pen, "outputArea", a[0], a[1], a[2], a[3]);
                    }
                }
            }
            Repeater {
                model: page.mapping !== "stretch" && page.val(page.pen, "supportsInputArea") === true ? [
                    { i: 0, text: i18n("Tablet area: left edge") }, { i: 1, text: i18n("Tablet area: top edge") },
                    { i: 2, text: i18n("Tablet area: width") }, { i: 3, text: i18n("Tablet area: height") }
                ] : []
                delegate: SpinCard {
                    required property var modelData
                    title: modelData.text
                    from: modelData.i < 2 ? 0 : 5; to: 100; suffix: " %"
                    value: Math.round(page.area("inputArea")[modelData.i] * 100)
                    onChanged: v => {
                        const a = page.area("inputArea").slice();
                        a[modelData.i] = v / 100;
                        a[2] = Math.min(a[2], 1 - a[0]);
                        a[3] = Math.min(a[3], 1 - a[1]);
                        InputDevices.setArea(page.pen, "inputArea", a[0], a[1], a[2], a[3]);
                    }
                }
            }
        }

        // ---- Pen -----------------------------------------------------------
        SectionLabel { visible: page.pen !== ""; text: i18n("Pen") }
        RadioCard {
            objectName: "penMode"
            visible: page.pen !== ""
            iconName: "draw-freehand"
            title: i18n("Mode")
            model: [
                { value: false, text: i18n("Pen"), subtitle: i18n("The pointer is where the pen touches") },
                { value: true, text: i18n("Mouse"), subtitle: i18n("The tablet works like a large touchpad") }
            ]
            value: page.val(page.pen, "tabletToolIsRelative") === true
            onActivated: v => InputDevices.set(page.pen, "tabletToolIsRelative", v)
        }
        SwitchCard {
            visible: page.pen !== ""
            iconName: "input-mouse"
            title: i18n("Move the mouse pointer with the pen")
            subtitle: i18n("Otherwise the pen has a pointer of its own")
            isOn: { Sys.revision; return Sys.read("kcminputrc", "Tablet", "SyncWithMouse", false) === true; }
            onSwitched: on => {
                Sys.write("kcminputrc", "Tablet", "SyncWithMouse", on);
                Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
            }
        }
        SwitchCard {
            visible: page.pen !== "" && page.val(page.pen, "supportsLeftHanded") === true
            iconName: "input-tablet"
            title: i18n("Left-handed")
            subtitle: i18n("The tablet is used turned around")
            isOn: page.val(page.pen, "leftHanded") === true
            onSwitched: on => InputDevices.set(page.pen, "leftHanded", on)
        }
        ExpanderCard {
            visible: page.pen !== ""
            iconName: "input-tablet"
            title: i18n("Pen buttons")
            subtitle: i18n("What the buttons on the pen do")
            Repeater {
                model: [
                    { code: 331, text: i18n("Pen button 1") },
                    { code: 332, text: i18n("Pen button 2") },
                    { code: 329, text: i18n("Pen button 3") }
                ]
                delegate: InputBindingCard {
                    required property var modelData
                    title: modelData.text
                    group: "ButtonRebinds/TabletTool/" + (page.tablet ? page.tablet.name : "")
                    key: String(modelData.code)
                    penButtons: true
                }
            }
        }
        RadioCard {
            visible: page.pen !== ""
            iconName: "draw-brush"
            title: i18n("Pressure")
            model: page.curves.concat(page.curves.some(c => c.value === page.currentCurve) ? [] : [{ value: page.currentCurve, text: i18n("Own curve") }])
            value: page.currentCurve
            onActivated: v => InputDevices.set(page.pen, "pressureCurve", v)
        }
        ExpanderCard {
            visible: page.pen !== "" && page.val(page.pen, "supportsPressureRange") === true
            iconName: "draw-brush"
            title: i18n("Pressure range")
            subtitle: i18n("%1 % to %2 %", Math.round(Number(page.val(page.pen, "pressureRangeMin") || 0) * 100), Math.round(Number(page.val(page.pen, "pressureRangeMax") ?? 1) * 100))
            SliderCard {
                title: i18n("Lowest pressure")
                subtitle: i18n("Lighter touches are ignored")
                from: 0; to: 50
                value: Math.round(Number(page.val(page.pen, "pressureRangeMin") || 0) * 100)
                valueText: i18nc("percent", "%1 %", Math.round(value))
                onChanged: v => InputDevices.set(page.pen, "pressureRangeMin", v / 100)
            }
            SliderCard {
                title: i18n("Highest pressure")
                subtitle: i18n("Full strength is reached here")
                from: 50; to: 100
                value: Math.round(Number(page.val(page.pen, "pressureRangeMax") ?? 1) * 100)
                valueText: i18nc("percent", "%1 %", Math.round(value))
                onChanged: v => InputDevices.set(page.pen, "pressureRangeMax", v / 100)
            }
        }
        SettingCard {
            visible: page.pen !== "" && page.val(page.pen, "supportsCalibrationMatrix") === true
            iconName: "crosshairs"
            title: i18n("Calibration")
            subtitle: page.target === "*" ? i18n("To calibrate, map the tablet to one screen first")
                : page.val(page.pen, "calibrationMatrix") !== page.val(page.pen, "defaultCalibrationMatrix")
                ? i18n("This tablet was calibrated by hand") : i18n("For pen displays: so the pen hits exactly where it points")
            chevron: false
            QQC2.Button {
                objectName: "calibrate"
                text: i18n("Calibrate…")
                enabled: page.target !== "*" && page.calibration === null
                onClicked: page.calibrate()
            }
            QQC2.Button {
                text: i18n("Reset")
                enabled: page.val(page.pen, "calibrationMatrix") !== page.val(page.pen, "defaultCalibrationMatrix")
                onClicked: InputDevices.set(page.pen, "calibrationMatrix", page.val(page.pen, "defaultCalibrationMatrix"))
            }
        }
        SettingCard {
            visible: page.pen !== ""
            iconName: "draw-freehand"
            title: i18n("Try the pen")
            subtitle: i18n("Draw, and see pressure, tilt and buttons")
            onClicked: page.level = "tester"
        }

        // ---- Pad -----------------------------------------------------------
        SectionLabel { visible: page.pad !== ""; text: i18n("Buttons on the tablet") }
        QQC2.Label {
            visible: page.pad !== "" && Number(page.val(page.pad, "tabletPadButtonCount") || 0) === 0
            text: i18n("No buttons found on this tablet.")
            color: Style.subText
        }
        Repeater {
            model: page.pad !== "" ? Number(page.val(page.pad, "tabletPadButtonCount") || 0) : 0
            delegate: InputBindingCard {
                required property int index
                iconName: "input-tablet"
                title: i18n("Button %1", index + 1)
                group: "ButtonRebinds/Tablet/" + String(page.val(page.pad, "name") || "")
                key: String(index)
            }
        }
        SectionLabel { visible: page.rings + page.dials > 0; text: i18n("Rings and dials") }
        ComboCard {
            visible: page.rings > 0
            iconName: "input-tablet"
            title: i18n("Set up the rings for")
            subtitle: i18n("Tablets with a mode button switch the ring between modes")
            model: [0, 1, 2, 3].map(m => ({ value: m, text: i18n("Mode %1", m + 1) }))
            value: page.ringMode
            onActivated: v => page.ringMode = v
        }
        Repeater {
            model: page.rings
            delegate: InputBindingCard {
                required property int index
                iconName: "input-tablet"
                title: i18n("Ring %1", index + 1)
                relative: true
                group: "ButtonRebinds/TabletRing/" + String(page.val(page.pad, "name") || "") + "/" + page.ringMode
                key: String(index)
            }
        }
        Repeater {
            model: page.dials
            delegate: InputBindingCard {
                required property int index
                iconName: "input-tablet"
                title: i18n("Dial %1", index + 1)
                relative: true
                group: "ButtonRebinds/TabletDial/" + String(page.val(page.pad, "name") || "")
                key: String(index)
            }
        }
        Notice {
            visible: page.strips > 0
            text: i18np("This tablet has a touch strip. What it does is decided by the app in use; it cannot be changed here.",
                        "This tablet has %1 touch strips. What they do is decided by the app in use; they cannot be changed here.", page.strips)
        }

        SectionLabel { text: i18n("More") }
        SettingCard {
            iconName: "input-tablet"
            title: i18n("Touch screen")
            subtitle: i18n("Which screen a touch screen belongs to")
            onClicked: page.moduleClicked("@touchscreen")
        }
    }

    // ---- Level: tester -------------------------------------------------
    ColumnLayout {
        id: tester
        visible: page.level === "tester"
        spacing: 4
        Layout.fillWidth: true
        property var last: ({})
        property var lastPoint: null
        Connections {
            target: InputTablet
            function onPenEvent(e) {
                tester.last = e;
                const p = canvas.mapFromItem(null, e.x, e.y);
                if (e.kind === "press") tester.lastPoint = p;
                else if (e.kind === "move" && tester.lastPoint && e.pressure > 0) {
                    canvas.strokes.push({ from: tester.lastPoint, to: p, width: 1 + e.pressure * 14, erase: e.tool === "eraser" });
                    tester.lastPoint = p;
                    canvas.requestPaint();
                } else if (e.kind === "release" || e.kind === "leave") tester.lastPoint = null;
            }
        }
        QQC2.Label {
            text: i18n("Draw in the area with the pen. The lines get wider with more pressure; the values below show what the tablet reports.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        Card {
            padding: Kirigami.Units.smallSpacing
            Canvas {
                id: canvas
                objectName: "testerCanvas"
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 16
                property var strokes: []
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    ctx.lineCap = "round";
                    for (const s of strokes) {
                        if (s.erase) continue;
                        ctx.strokeStyle = Style.accent;
                        ctx.lineWidth = s.width;
                        ctx.beginPath();
                        ctx.moveTo(s.from.x, s.from.y);
                        ctx.lineTo(s.to.x, s.to.y);
                        ctx.stroke();
                    }
                }
                // the pen's position while it hovers
                Rectangle {
                    readonly property point at: tester.last.x !== undefined ? canvas.mapFromItem(null, tester.last.x, tester.last.y) : Qt.point(-100, -100)
                    visible: tester.last.kind !== undefined && tester.last.kind !== "leave"
                    x: at.x - width / 2; y: at.y - height / 2
                    width: 10; height: 10; radius: 5
                    color: "transparent"
                    border.color: Style.accent
                }
            }
        }
        Card {
            spacing: Kirigami.Units.smallSpacing
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                InfoRow { label: i18n("Pressure"); value: tester.last.pressure !== undefined ? i18nc("percent", "%1 %", Math.round(tester.last.pressure * 100)) : "–" }
                UsageBar { Layout.fillWidth: true; value: tester.last.pressure || 0; warnAt: 2 }
                InfoRow { label: i18n("Tilt"); value: tester.last.xTilt !== undefined ? i18n("%1° sideways, %2° forwards", Math.round(tester.last.xTilt), Math.round(tester.last.yTilt)) : "–" }
                InfoRow { label: i18n("Turned"); value: tester.last.rotation !== undefined ? i18n("%1°", Math.round(tester.last.rotation)) : "–" }
                InfoRow { label: i18n("Position"); value: tester.last.x !== undefined ? i18n("%1, %2", Math.round(tester.last.x), Math.round(tester.last.y)) : "–" }
                InfoRow {
                    label: i18n("Buttons")
                    value: {
                        const b = tester.last.buttons || 0;
                        const names = [];
                        if (b & 1) names.push(i18n("Tip"));
                        if (b & 2) names.push(i18n("Button 1"));
                        if (b & 4) names.push(i18n("Button 2"));
                        if (b & ~7) names.push(i18n("More"));
                        return names.length > 0 ? names.join(", ") : i18n("None");
                    }
                }
                InfoRow { label: i18n("Tool"); value: ({ pen: i18n("Pen tip"), eraser: i18n("Eraser"), cursor: i18n("Puck") })[tester.last.tool] || "–" }
            }
        }
        QQC2.Button {
            text: i18n("Clear")
            icon.name: "edit-clear"
            onClicked: { canvas.strokes = []; canvas.requestPaint(); }
        }
    }
}
