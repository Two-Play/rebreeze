/*
    Own page "Screen edges": everything of KDE's modules "Screen edges"
    (kcm_kwinscreenedges) and "Touch screen" gestures (kcm_kwintouchscreen).
    What each of the four corners and four edges does when the pointer is
    pushed into it, maximising and tiling by dragging, switching desktops
    at the edge, delays and the barriers between screens; the touch screen
    edges on an inner level.

    Like KDE's modules: built-in actions in kwinrc [ElectricBorders] (and
    [TouchEdges]); effects, the task switcher and scripts keep their own
    list of edge numbers (e.g. [Effect-overview] BorderActivate), and an
    edge belongs to at most one of them.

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
    area: "workspace"
    title: i18n("Screen edges")

    property string level: ""
    trail: level === "touch" ? [i18n("Touch screen")] : []
    function goToLevel(index) { if (index === 0) level = ""; }

    // KWin's edge numbers (9 = none)
    readonly property var corners: [
        { key: "TopLeft", border: 7, name: i18n("Top left corner"), icon: "arrow-up-left" },
        { key: "TopRight", border: 1, name: i18n("Top right corner"), icon: "arrow-up-right" },
        { key: "BottomLeft", border: 5, name: i18n("Bottom left corner"), icon: "arrow-down-left" },
        { key: "BottomRight", border: 3, name: i18n("Bottom right corner"), icon: "arrow-down-right" }
    ]
    readonly property var edges: [
        { key: "Top", border: 0, name: i18n("Top edge"), icon: "arrow-up" },
        { key: "Bottom", border: 4, name: i18n("Bottom edge"), icon: "arrow-down" },
        { key: "Left", border: 6, name: i18n("Left edge"), icon: "arrow-left" },
        { key: "Right", border: 2, name: i18n("Right edge"), icon: "arrow-right" }
    ]
    // touch screens only have the four edges
    readonly property var touchEdges: edges.map(e => Object.assign({ touch: true }, e))

    function get(group, key, fallback) {
        Sys.revision;
        return Sys.read("kwinrc", group, key, fallback);
    }
    function set(group, key, value) {
        Sys.write("kwinrc", group, key, value);
        Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
    }

    // actions KWin itself runs, stored by name per edge
    readonly property var builtins: [
        { value: "None", text: i18n("Nothing") },
        { value: "ShowDesktop", text: i18n("Peek at the desktop") },
        { value: "LockScreen", text: i18n("Lock the screen") },
        { value: "KRunner", text: i18n("Open the search") },
        { value: "ActivityManager", text: i18n("Show the activities") },
        { value: "ApplicationLauncher", text: i18n("Open the start menu") }
    ]
    function pluginOn(id, byDefault) {
        return get("Plugins", id + "Enabled", byDefault) === true;
    }
    // actions that keep a list of edges: [{value, text, group, key, touchKey, def, effect}]
    readonly property var listActions: {
        Sys.revision;
        const out = [];
        if (pluginOn("overview", true)) {
            out.push({ value: "Overview", text: i18n("Overview"), group: "Effect-overview", key: "BorderActivate", touchKey: "TouchBorderActivate", def: [7], effect: "overview" });
            out.push({ value: "Grid", text: i18n("Grid of all desktops"), group: "Effect-overview", key: "GridBorderActivate", touchKey: "GridTouchBorderActivate", def: [], effect: "overview" });
        }
        if (pluginOn("windowview", true)) {
            out.push({ value: "WindowsAll", text: i18n("Windows of all desktops"), group: "Effect-windowview", key: "BorderActivateAll", touchKey: "TouchBorderActivateAll", def: [], effect: "windowview" });
            out.push({ value: "WindowsDesktop", text: i18n("Windows of this desktop"), group: "Effect-windowview", key: "BorderActivate", touchKey: "TouchBorderActivate", def: [], effect: "windowview" });
            out.push({ value: "WindowsApp", text: i18n("Windows of the current app"), group: "Effect-windowview", key: "BorderActivateClass", touchKey: "TouchBorderActivateClass", def: [], effect: "windowview" });
            out.push({ value: "WindowsAppDesktop", text: i18n("Windows of the current app on this desktop"), group: "Effect-windowview", key: "BorderActivateClassCurrentDesktop", touchKey: "TouchBorderActivateClassCurrentDesktop", def: [], effect: "windowview" });
        }
        out.push({ value: "TabBox", text: i18n("Task switcher"), group: "TabBox", key: "BorderActivate", touchKey: "TouchBorderActivate", def: [], effect: "" });
        out.push({ value: "TabBoxAlternative", text: i18n("Alternative task switcher"), group: "TabBox", key: "BorderAlternativeActivate", touchKey: "TouchBorderAlternativeActivate", def: [], effect: "" });
        // scripts and script effects that offer an edge action
        for (const p of KWinTools.edgePackages()) {
            if (!pluginOn(p.id, p.byDefault)) continue;
            out.push({ value: p.kind + ":" + p.id, text: p.name, group: (p.kind === "effect" ? "Effect-" : "Script-") + p.id,
                       key: "BorderActivate", touchKey: "TouchBorderActivate", def: [], effect: p.kind === "effect" ? p.id : "" });
        }
        return out;
    }
    function actionsFor(touch) {
        return builtins.concat(listActions.map(a => ({ value: a.value, text: a.text })));
    }
    function edgeList(a, touch) {
        const raw = String(get(a.group, touch ? a.touchKey : a.key, a.def.join(",")));
        return raw.split(",").filter(e => e.trim() !== "").map(Number).filter(e => e !== 9 && !isNaN(e));
    }
    function actionOf(c) {
        const touch = c.touch === true;
        for (const a of listActions)
            if (edgeList(a, touch).indexOf(c.border) >= 0) return a.value;
        const v = String(get(touch ? "TouchEdges" : "ElectricBorders", c.key, "None"));
        return builtins.some(b => b.value === v) ? v : "None";
    }
    function setAction(c, v) {
        const touch = c.touch === true;
        const reconfigure = new Set();
        // an edge belongs to one action: take it out of every list first
        for (const a of listActions) {
            const list = edgeList(a, touch);
            const had = list.indexOf(c.border) >= 0;
            const wants = a.value === v;
            if (had === wants) continue;
            const next = wants ? list.concat([c.border]) : list.filter(e => e !== c.border);
            // an empty list where KWin has a default edge is written as 9 (none)
            Sys.write("kwinrc", a.group, touch ? a.touchKey : a.key, next.length > 0 ? next.join(",") : (a.def.length > 0 ? "9" : ""));
            if (a.effect !== "") reconfigure.add(a.effect);
        }
        const builtin = builtins.some(b => b.value === v) ? v : "None";
        Sys.write("kwinrc", touch ? "TouchEdges" : "ElectricBorders", c.key, builtin);
        Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
        for (const e of reconfigure)
            Sys.call("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "reconfigureEffect", [e]);
    }

    component EdgeCard: ComboCard {
        required property var modelData
        iconName: modelData.icon
        title: modelData.name
        model: page.actionsFor(modelData.touch === true)
        value: page.actionOf(modelData)
        comboWidth: Kirigami.Units.gridUnit * 15
        onActivated: v => page.setAction(modelData, v)
    }

    // =====================================================================
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            text: i18n("Push the pointer against a corner or an edge of the screen to start an action.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }

        SectionLabel { text: i18n("Corners") }
        Repeater {
            model: page.corners
            delegate: EdgeCard {}
        }

        SectionLabel { text: i18n("Edges") }
        Repeater {
            model: page.edges
            delegate: EdgeCard {}
        }

        SectionLabel { text: i18n("Dragging windows") }
        SwitchCard {
            iconName: "window-maximize"
            title: i18n("Maximise when dragged to the top")
            isOn: page.get("Windows", "ElectricBorderMaximize", true) === true
            onSwitched: on => page.set("Windows", "ElectricBorderMaximize", on)
        }
        ExpanderCard {
            iconName: "view-split-left-right"
            title: i18n("Tile when dragged to the left or right")
            subtitle: i18n("Half the screen, or a quarter near the corners")
            switchable: true
            isOn: page.get("Windows", "ElectricBorderTiling", true) === true
            onSwitched: on => page.set("Windows", "ElectricBorderTiling", on)
            SpinCard {
                title: i18n("Quarter tiling near the corners")
                subtitle: i18n("Part of the screen edge next to each corner")
                enabled: page.get("Windows", "ElectricBorderTiling", true) === true
                from: 0
                to: 50
                suffix: " %"
                value: Math.round(Number(page.get("Windows", "ElectricBorderCornerRatio", 0.25)) * 100)
                onChanged: v => page.set("Windows", "ElectricBorderCornerRatio", v / 100)
            }
        }
        ComboCard {
            iconName: "virtual-desktops"
            title: i18n("Switch desktop at the edge")
            model: [
                { value: 0, text: i18n("Never") },
                { value: 1, text: i18n("Only when moving windows") },
                { value: 2, text: i18n("Always") }
            ]
            value: Number(page.get("Windows", "ElectricBorders", 0))
            comboWidth: Kirigami.Units.gridUnit * 14
            onActivated: v => page.set("Windows", "ElectricBorders", v)
        }

        SectionLabel { text: i18n("Behaviour") }
        SwitchCard {
            iconName: "view-fullscreen"
            title: i18n("Also when a window is full screen")
            isOn: page.get("ScreenEdges", "RemainActiveOnFullscreen", false) === true
            onSwitched: on => page.set("ScreenEdges", "RemainActiveOnFullscreen", on)
        }
        SpinCard {
            id: delayCard
            iconName: "chronometer"
            title: i18n("Reaction time")
            subtitle: i18n("How long the pointer has to push against the edge")
            from: 0
            to: 1000
            stepSize: 25
            suffix: " ms"
            value: Number(page.get("Windows", "ElectricBorderDelay", 75))
            onChanged: v => {
                Sys.write("kwinrc", "Windows", "ElectricBorderDelay", v);
                // like KDE: the pause before the next action is longer than the reaction time
                if (Number(page.get("Windows", "ElectricBorderCooldown", 350)) < v + 50)
                    Sys.write("kwinrc", "Windows", "ElectricBorderCooldown", v + 50);
                Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
            }
        }
        SpinCard {
            iconName: "chronometer-pause"
            title: i18n("Pause before the next action")
            from: delayCard.value + 50
            to: 2000
            stepSize: 25
            suffix: " ms"
            value: Number(page.get("Windows", "ElectricBorderCooldown", 350))
            onChanged: v => page.set("Windows", "ElectricBorderCooldown", v)
        }

        SectionLabel { text: i18n("Between screens") }
        SwitchCard {
            iconName: "transform-move"
            title: i18n("Stop the pointer at the corners")
            subtitle: i18n("Makes buttons in the corners easier to hit with several screens")
            isOn: page.get("EdgeBarrier", "CornerBarrier", true) === true
            onSwitched: on => page.set("EdgeBarrier", "CornerBarrier", on)
        }
        SpinCard {
            iconName: "monitor"
            title: i18n("Resistance at the edges")
            subtitle: i18n("Extra distance to move the pointer onto the next screen; 0 turns it off")
            from: 0
            to: 1000
            stepSize: 10
            suffix: " px"
            value: Number(page.get("EdgeBarrier", "EdgeBarrier", 100))
            onChanged: v => page.set("EdgeBarrier", "EdgeBarrier", v)
        }

        SectionLabel { text: i18n("More") }
        SettingCard {
            iconName: "input-touchscreen"
            title: i18n("Touch screen")
            subtitle: i18n("Actions when swiping in from an edge")
            onClicked: page.level = "touch"
        }
    }

    // ===================================================================== touch
    ColumnLayout {
        visible: page.level === "touch"
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            text: i18n("Swipe in from an edge of a touch screen to start an action.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: page.touchEdges
            delegate: EdgeCard {}
        }
    }
}
