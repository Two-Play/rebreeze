/*
    Options of the application style (the rest of KDE's application style
    module): toolbar labels, icons on buttons and in menus, and the
    style's own settings: Breeze's (breezerc, what its configure dialog
    offers) and Klassy's (klassy/klassyrc, every option of its kcfg).
    Apps re-read them right away.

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

    property string style: "Breeze"

    spacing: 4
    Layout.fillWidth: true

    function kde(group, key, fallback) { Sys.revision; return Sys.read("kdeglobals", group, key, fallback); }
    function setKde(group, key, value, change) {
        Sys.write("kdeglobals", group, key, value);
        Sys.emitSignal("/KGlobalSettings", "org.kde.KGlobalSettings", "notifyChange", [change, 0]);
    }
    function breeze(key, fallback) { Sys.revision; return Sys.read("breezerc", "Style", key, fallback); }
    // KDE's module keeps choices as their number, this page as their name
    function breezeChoice(key, names, fallback) {
        const v = String(breeze(key, fallback));
        return /^\d+$/.test(v) ? (names[Number(v)] || fallback) : v;
    }
    function setBreeze(key, value) {
        Sys.write("breezerc", "Style", key, value);
        Sys.emitSignal("/BreezeStyle", "org.kde.Breeze.Style", "reparseConfiguration");
    }
    readonly property var toolbarModes: [
        { value: "NoText", text: i18n("Icons only") },
        { value: "TextOnly", text: i18n("Text only") },
        { value: "TextBesideIcon", text: i18n("Text beside icons") },
        { value: "TextUnderIcon", text: i18n("Text below icons") }
    ]

    SectionLabel { text: i18n("Toolbars and icons") }
    ComboCard {
        objectName: "mainToolbar"
        iconName: "configure-toolbars"
        title: i18n("Main toolbar labels")
        model: root.toolbarModes
        value: root.kde("Toolbar style", "ToolButtonStyle", "TextBesideIcon")
        onActivated: v => root.setKde("Toolbar style", "ToolButtonStyle", v, 6)
    }
    ComboCard {
        iconName: "configure-toolbars"
        title: i18n("Other toolbar labels")
        model: root.toolbarModes
        value: root.kde("Toolbar style", "ToolButtonStyleOtherToolbars", "TextBesideIcon")
        onActivated: v => root.setKde("Toolbar style", "ToolButtonStyleOtherToolbars", v, 6)
    }
    SwitchCard {
        objectName: "iconsOnButtons"
        iconName: "dialog-ok"
        title: i18n("Icons on buttons")
        isOn: root.kde("KDE", "ShowIconsOnPushButtons", true)
        onSwitched: on => root.setKde("KDE", "ShowIconsOnPushButtons", on, 2)
    }
    SwitchCard {
        iconName: "application-menu"
        title: i18n("Icons in menus")
        isOn: root.kde("KDE", "ShowIconsInMenuItems", true)
        onSwitched: on => root.setKde("KDE", "ShowIconsInMenuItems", on, 2)
    }

    // ---- Breeze ----------------------------------------------------------
    ColumnLayout {
        visible: root.style.toLowerCase() === "breeze"
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("Options of Breeze") }
        ComboCard {
            objectName: "breezeMnemonics"
            iconName: "format-text-underline"
            title: i18n("Underlined letters for the keyboard")
            subtitle: i18n("The letter to press with Alt in menus and buttons")
            model: [
                { value: "MN_NEVER", text: i18n("Never") },
                { value: "MN_AUTO", text: i18n("While Alt is held") },
                { value: "MN_ALWAYS", text: i18n("Always") }
            ]
            value: root.breezeChoice("MnemonicsMode", ["MN_NEVER", "MN_AUTO", "MN_ALWAYS"], "MN_AUTO")
            onActivated: v => root.setBreeze("MnemonicsMode", v)
        }
        ComboCard {
            iconName: "transform-move"
            title: i18n("Move windows by dragging")
            model: [
                { value: "WD_NONE", text: i18n("The title bar only") },
                { value: "WD_MINIMAL", text: i18n("Title bar, menu bar and toolbars") },
                { value: "WD_FULL", text: i18n("Any empty area") }
            ]
            value: root.breezeChoice("WindowDragMode", ["WD_NONE", "WD_MINIMAL", "WD_FULL"], "WD_MINIMAL")
            comboWidth: Kirigami.Units.gridUnit * 13
            onActivated: v => root.setBreeze("WindowDragMode", v)
        }
        SliderCard {
            objectName: "breezeMenuOpacity"
            iconName: "blurfx"
            title: i18n("Menu opacity")
            subtitle: i18n("Lower values make menus see-through")
            from: 0; to: 100; stepSize: 5
            value: root.breeze("MenuOpacity", 100)
            valueText: Math.round(value) + " %"
            onChanged: v => root.setBreeze("MenuOpacity", Math.round(v))
        }
        ExpanderCard {
            iconName: "media-playback-start"
            title: i18n("Animations")
            subtitle: i18n("Of buttons, lists and progress bars")
            switchable: true
            isOn: root.breeze("AnimationsEnabled", true)
            onSwitched: on => root.setBreeze("AnimationsEnabled", on)
            SpinCard {
                title: i18n("Duration")
                suffix: " ms"
                from: 0; to: 1000; stepSize: 10
                value: root.breeze("AnimationsDuration", 100)
                onChanged: v => root.setBreeze("AnimationsDuration", v)
            }
            SwitchCard {
                title: i18n("Animate busy progress bars")
                isOn: root.breeze("ProgressBarAnimated", true)
                onSwitched: on => root.setBreeze("ProgressBarAnimated", on)
            }
            SwitchCard {
                title: i18n("Fade between pages")
                isOn: root.breeze("StackedWidgetTransitionsEnabled", false)
                onSwitched: on => root.setBreeze("StackedWidgetTransitionsEnabled", on)
            }
        }
        ComboCard {
            iconName: "arrow-up"
            title: i18n("Arrows at the top of scroll bars")
            model: [{ value: 0, text: i18n("None") }, { value: 1, text: i18n("One") }, { value: 2, text: i18n("Two") }]
            value: root.breeze("ScrollBarSubLineButtons", 0)
            onActivated: v => root.setBreeze("ScrollBarSubLineButtons", v)
        }
        ComboCard {
            iconName: "arrow-down"
            title: i18n("Arrows at the bottom of scroll bars")
            model: [{ value: 0, text: i18n("None") }, { value: 1, text: i18n("One") }, { value: 2, text: i18n("Two") }]
            value: root.breeze("ScrollBarAddLineButtons", 0)
            onActivated: v => root.setBreeze("ScrollBarAddLineButtons", v)
        }
        Repeater {
            model: [
                ["ToolBarDrawItemSeparator", i18n("Lines between toolbar items"), true],
                ["ViewDrawFocusIndicator", i18n("Focus frame in lists"), true],
                ["ViewDrawTreeBranchLines", i18n("Lines in tree views"), true],
                ["ViewInvertSortIndicator", i18n("Sort arrow points the other way"), true],
                ["SliderDrawTickMarks", i18n("Tick marks on sliders"), true],
                ["TabBarDrawCenteredTabs", i18n("Centre the tabs"), false],
                ["DockWidgetDrawFrame", i18n("Frames around docked panels"), false],
                ["SidePanelDrawFrame", i18n("Frames around side panels"), false],
                ["MenuItemDrawStrongFocus", i18n("Strong highlight of menu entries"), true],
                ["SplitterProxyEnabled", i18n("Wider grab area for splitters"), false]
            ]
            delegate: SwitchCard {
                required property var modelData
                title: modelData[1]
                isOn: root.breeze(modelData[0], modelData[2])
                onSwitched: on => root.setBreeze(modelData[0], on)
            }
        }
    }

    // ---- Klassy -----------------------------------------------------------
    ColumnLayout {
        visible: root.style.toLowerCase() === "klassy"
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("Options of Klassy") }
        LookKcfgOptions {
            kcfg: visible ? "klassy" : ""
            file: "klassy/klassyrc"
            labels: LookKlassyLabels {}
            onEdited: Sys.emitSignal("/KlassyStyle", "org.kde.Klassy.Style", "reparseConfiguration")
        }
    }
}
