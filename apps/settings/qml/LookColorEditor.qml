/*
    Editing a colour scheme (what KDE's colour scheme editor offers): its
    options (tint every colour with the accent colour, accent-coloured
    title bars, contrast, shaded sorted column), every colour of every
    colour set, and how inactive and disabled windows look. Changes stay
    here until "Save": a scheme of the user is overwritten, a system
    scheme is saved under a new name.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root

    property string schemeId
    signal done(string id)

    spacing: 4
    Layout.fillWidth: true

    readonly property var info: LookThemes.schemes().find(s => s.id === schemeId) || ({ name: schemeId, removable: false })
    // the scheme's values and the user's changes on top
    property var values: ({})
    property var edits: ({})
    onSchemeIdChanged: reload()
    function reload() {
        values = schemeId === "" ? {} : LookThemes.schemeValues(schemeId);
        edits = {};
    }
    function get(key) { return edits[key] !== undefined ? edits[key] : values[key]; }
    function set(key, value) {
        const e = Object.assign({}, edits);
        e[key] = value;
        edits = e;
    }
    readonly property bool dirty: Object.keys(edits).length > 0
    readonly property bool isCurrent: { Sys.revision; return Sys.read("kdeglobals", "General", "ColorScheme", "") === schemeId; }
    // an own scheme is saved under its own id (the name may differ from it),
    // a system one as a copy
    function saveChanges() {
        if (info.removable) save(schemeId, false);
        else save(get("General/Name") + " " + i18n("(own)"), true);
    }
    function save(name, apply) {
        const id = LookThemes.saveScheme(name, schemeId, edits);
        if (id === "") return;
        if (apply || (isCurrent && id === schemeId)) {
            const accent = Sys.read("kdeglobals", "General", "AccentColor", "");
            const m = String(accent).match(/^(\d+),(\d+),(\d+)/);
            LookThemes.applyScheme(id, m ? Qt.rgba(m[1] / 255, m[2] / 255, m[3] / 255, 1).toString() : "");
        }
        root.done(id);
        if (id === schemeId) reload();
    }

    readonly property var sets: [
        { value: "Colors:View", text: i18n("Lists and text fields") },
        { value: "Colors:Window", text: i18n("Windows") },
        { value: "Colors:Button", text: i18n("Buttons") },
        { value: "Colors:Selection", text: i18n("Selection") },
        { value: "Colors:Tooltip", text: i18n("Tooltips") },
        { value: "Colors:Complementary", text: i18n("Complementary (contrast areas)") },
        { value: "Colors:Header", text: i18n("Headers") },
        { value: "Colors:Header][Inactive", text: i18n("Headers of inactive windows") },
        { value: "WM", text: i18n("Title bars") }
    ]
    property string colorSet: "Colors:View"
    readonly property var keyNames: ({
        BackgroundNormal: i18n("Background"), BackgroundAlternate: i18n("Alternate background"),
        ForegroundNormal: i18n("Text"), ForegroundInactive: i18n("Inactive text"), ForegroundActive: i18n("Active text"),
        ForegroundLink: i18n("Link"), ForegroundVisited: i18n("Visited link"), ForegroundNegative: i18n("Negative text"),
        ForegroundNeutral: i18n("Neutral text"), ForegroundPositive: i18n("Positive text"),
        DecorationFocus: i18n("Focus"), DecorationHover: i18n("Hover"),
        activeBackground: i18n("Active title bar"), activeForeground: i18n("Active title bar text"), activeBlend: i18n("Active title bar, second colour"),
        inactiveBackground: i18n("Inactive title bar"), inactiveForeground: i18n("Inactive title bar text"), inactiveBlend: i18n("Inactive title bar, second colour")
    })
    readonly property var roles: LookThemes.schemeRoles().filter(r => r.set === root.colorSet)

    // ---- Name and saving ---------------------------------------------------
    TextCard {
        id: nameCard
        objectName: "schemeName"
        iconName: "edit-rename"
        title: i18n("Name")
        subtitle: root.info.removable ? i18n("Your own scheme") : i18n("A scheme of the system: it is saved as a copy")
        text: root.get("General/Name") || ""
        onAccepted: t => root.set("General/Name", t)
    }
    RowLayout {
        spacing: Kirigami.Units.smallSpacing
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        Item { Layout.fillWidth: true }
        QQC2.Button {
            text: i18n("Undo changes")
            icon.name: "edit-undo"
            enabled: root.dirty
            onClicked: root.reload()
        }
        QQC2.Button {
            text: i18n("Save as new…")
            icon.name: "document-save-as"
            onClicked: { saveAs.name = (root.get("General/Name") || "") + " " + i18n("(copy)"); saveAs.open(); }
        }
        AccentButton {
            objectName: "saveScheme"
            text: root.info.removable ? i18n("Save") : i18n("Save and use")
            icon.name: "document-save"
            enabled: root.dirty || !root.info.removable
            onClicked: root.saveChanges()
        }
    }
    FormDialog {
        id: saveAs
        property alias name: saveName.text
        title: i18n("Save as a new scheme")
        acceptText: i18n("Save and use")
        acceptEnabled: saveName.text.trim() !== ""
        onAccepted: root.save(saveName.text.trim(), true)
        QQC2.TextField { id: saveName; Layout.fillWidth: true; Accessible.name: i18n("Name") }
    }

    // ---- Options -------------------------------------------------------------
    SectionLabel { text: i18n("Options") }
    ExpanderCard {
        objectName: "tint"
        iconName: "color-fill"
        title: i18n("Tint all colours with the accent colour")
        subtitle: i18n("Backgrounds and texts take on a little of the accent colour")
        switchable: true
        isOn: Number(root.get("General/TintFactor")) > 0
        onSwitched: on => root.set("General/TintFactor", on ? 0.1 : 0)
        SliderCard {
            title: i18n("Strength")
            from: 1; to: 100
            enabled: Number(root.get("General/TintFactor")) > 0
            value: Math.round(Number(root.get("General/TintFactor")) * 100)
            valueText: Math.round(value) + " %"
            onChanged: v => root.set("General/TintFactor", Math.round(v) / 100)
        }
    }
    SwitchCard {
        objectName: "accentTitlebar"
        iconName: "window"
        title: i18n("Title bars in the accent colour")
        subtitle: i18n("The title bar and header of the active window")
        isOn: root.get("General/accentActiveTitlebar") === true
        onSwitched: on => root.set("General/accentActiveTitlebar", on)
    }
    SwitchCard {
        iconName: "window-duplicate"
        title: i18n("Inactive title bars in the accent colour too")
        isOn: root.get("General/accentInactiveTitlebar") === true
        onSwitched: on => root.set("General/accentInactiveTitlebar", on)
    }
    SwitchCard {
        iconName: "view-sort"
        title: i18n("Shade the sorted column in lists")
        isOn: root.get("General/shadeSortColumn") !== false
        onSwitched: on => root.set("General/shadeSortColumn", on)
    }
    SliderCard {
        iconName: "contrast"
        title: i18n("Contrast")
        subtitle: i18n("Of shadows and lines in old-style apps")
        from: 0; to: 10
        value: Number(root.get("KDE/contrast"))
        valueText: String(Math.round(value))
        onChanged: v => root.set("KDE/contrast", Math.round(v))
    }
    SliderCard {
        iconName: "select-rectangular"
        title: i18n("Contrast of frames and lines")
        subtitle: i18n("Values under 15 % can look odd in some apps")
        from: 0; to: 100
        value: Math.round(Number(root.get("KDE/frameContrast")) * 100)
        valueText: Math.round(value) + " %"
        onChanged: v => root.set("KDE/frameContrast", Math.round(v) / 100)
    }

    // ---- Colours --------------------------------------------------------------
    SectionLabel { text: i18n("Colours") }
    ComboCard {
        objectName: "colorSet"
        iconName: "color-picker"
        title: i18n("Part")
        model: root.sets
        value: root.colorSet
        comboWidth: Kirigami.Units.gridUnit * 14
        onActivated: v => root.colorSet = v
    }
    Repeater {
        model: root.roles
        delegate: ColorCard {
            required property var modelData
            readonly property string key: modelData.set + "/" + modelData.key
            title: root.keyNames[modelData.key] || modelData.key
            subtitle: root.edits[key] !== undefined ? i18n("Changed") : ""
            color: root.get(key) || "transparent"
            onPicked: c => root.set(key, String(c))
        }
    }

    // ---- Inactive and disabled -------------------------------------------------
    SectionLabel { text: i18n("Inactive windows and disabled elements") }
    Repeater {
        model: [
            { state: "Inactive", title: i18n("Inactive windows"), icon: "window-duplicate" },
            { state: "Disabled", title: i18n("Disabled elements"), icon: "action-unavailable-symbolic" }
        ]
        delegate: ExpanderCard {
            id: effect
            required property var modelData
            readonly property string p: "ColorEffects:" + modelData.state + "/"
            iconName: modelData.icon
            title: modelData.title
            subtitle: i18n("How their colours change")
            switchable: true
            isOn: root.get(p + "Enable") === true
            onSwitched: on => root.set(p + "Enable", on)
            ComboCard {
                title: i18n("Brightness")
                model: [{ value: 0, text: i18n("Unchanged") }, { value: 1, text: i18n("Shade") }, { value: 2, text: i18n("Darken") }, { value: 3, text: i18n("Lighten") }]
                value: Number(root.get(effect.p + "IntensityEffect"))
                onActivated: v => root.set(effect.p + "IntensityEffect", v)
            }
            SliderCard {
                title: i18n("Amount")
                from: -100; to: 100
                value: Math.round(Number(root.get(effect.p + "IntensityAmount")) * 100)
                valueText: Math.round(value) + " %"
                onChanged: v => root.set(effect.p + "IntensityAmount", Math.round(v) / 100)
            }
            ComboCard {
                title: i18n("Colour")
                model: [{ value: 0, text: i18n("Unchanged") }, { value: 1, text: i18n("Desaturate") }, { value: 2, text: i18n("Fade") }, { value: 3, text: i18n("Tint") }]
                value: Number(root.get(effect.p + "ColorEffect"))
                onActivated: v => root.set(effect.p + "ColorEffect", v)
            }
            SliderCard {
                title: i18n("Amount")
                from: 0; to: 100
                value: Math.round(Number(root.get(effect.p + "ColorAmount")) * 100)
                valueText: Math.round(value) + " %"
                onChanged: v => root.set(effect.p + "ColorAmount", Math.round(v) / 100)
            }
            ColorCard {
                title: i18n("Fade or tint towards")
                color: root.get(effect.p + "Color") || "#808080"
                onPicked: c => root.set(effect.p + "Color", String(c))
            }
            ComboCard {
                title: i18n("Contrast")
                model: [{ value: 0, text: i18n("Unchanged") }, { value: 1, text: i18n("Fade") }, { value: 2, text: i18n("Tint") }]
                value: Number(root.get(effect.p + "ContrastEffect"))
                onActivated: v => root.set(effect.p + "ContrastEffect", v)
            }
            SliderCard {
                title: i18n("Amount")
                from: 0; to: 100
                value: Math.round(Number(root.get(effect.p + "ContrastAmount")) * 100)
                valueText: Math.round(value) + " %"
                onChanged: v => root.set(effect.p + "ContrastAmount", Math.round(v) / 100)
            }
            SwitchCard {
                visible: effect.modelData.state === "Inactive"
                title: i18n("Selections change too")
                isOn: root.get(effect.p + "ChangeSelectionColor") === true
                onSwitched: on => root.set(effect.p + "ChangeSelectionColor", on)
            }
        }
    }
}
