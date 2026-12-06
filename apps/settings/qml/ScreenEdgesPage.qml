/*
    Own page "Screen edges": what happens when the pointer is pushed into
    a corner, maximising by dragging to the top, and how quickly the
    edges react. kwinrc [ElectricBorders] and the overview's own edge
    list, like in the KDE module.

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

    // KWin's edge numbers
    readonly property var corners: [
        { key: "TopLeft", border: 7, name: i18n("Top left corner"), icon: "arrow-up-left" },
        { key: "TopRight", border: 1, name: i18n("Top right corner"), icon: "arrow-up-right" },
        { key: "BottomLeft", border: 5, name: i18n("Bottom left corner"), icon: "arrow-down-left" },
        { key: "BottomRight", border: 3, name: i18n("Bottom right corner"), icon: "arrow-down-right" }
    ]
    readonly property var actions: [
        { value: "None", text: i18n("Nothing") },
        { value: "Overview", text: i18n("Overview") },
        { value: "ShowDesktop", text: i18n("Show the desktop") },
        { value: "ApplicationLauncher", text: i18n("Open the start menu") },
        { value: "KRunner", text: i18n("Open the search") },
        { value: "LockScreen", text: i18n("Lock the screen") }
    ]
    function get(group, key, fallback) {
        Sys.revision;
        return Sys.read("kwinrc", group, key, fallback);
    }
    // the overview keeps its edges itself (default: top left)
    readonly property var overviewEdges: String(get("Effect-overview", "BorderActivate", "7")).split(",").filter(e => e !== "").map(Number).filter(e => e !== 9)
    function actionOf(c) {
        if (overviewEdges.indexOf(c.border) >= 0) return "Overview";
        return String(get("ElectricBorders", c.key, "None"));
    }
    function setAction(c, v) {
        let edges = overviewEdges.filter(e => e !== c.border);
        if (v === "Overview") edges.push(c.border);
        Sys.write("kwinrc", "Effect-overview", "BorderActivate", edges.length > 0 ? edges.join(",") : "9");   // 9 = none
        Sys.write("kwinrc", "ElectricBorders", c.key, v === "Overview" ? "None" : v);
        Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
    }

    SectionLabel { first: true; text: i18n("Corners") }
    Repeater {
        model: page.corners
        delegate: ComboCard {
            required property var modelData
            iconName: modelData.icon
            title: modelData.name
            model: page.actions
            value: page.actionOf(modelData)
            comboWidth: Kirigami.Units.gridUnit * 13
            onActivated: v => page.setAction(modelData, v)
        }
    }

    SectionLabel { text: i18n("Edges") }
    SwitchCard {
        iconName: "window-maximize"
        title: i18n("Maximise when dragged to the top")
        isOn: page.get("Windows", "ElectricBorderMaximize", true) === true
        onSwitched: on => { Sys.write("kwinrc", "Windows", "ElectricBorderMaximize", on); Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure"); }
    }
    ComboCard {
        iconName: "chronometer"
        title: i18n("Reaction time")
        subtitle: i18n("How long the pointer has to stay at the edge")
        model: [
            { value: 0, text: i18n("At once") },
            { value: 75, text: i18n("Short") },
            { value: 300, text: i18n("Medium") },
            { value: 600, text: i18n("Long") }
        ]
        value: Number(page.get("Windows", "ElectricBorderDelay", 75))
        onActivated: v => { Sys.write("kwinrc", "Windows", "ElectricBorderDelay", v); Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure"); }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Edges in the middle, touch screen edges and the complete KDE module")
        onClicked: page.moduleClicked("kcm_kwinscreenedges")
    }
}
