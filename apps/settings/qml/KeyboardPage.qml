/*
    Own page "Keyboard", replaces the KDE module kcm_keyboard: the layouts
    (add, change variant and label, order, remove, a shortcut each, spare
    layouts), how switching works (for all windows or per window, shortcuts,
    a popup), the keyboard model, Num Lock, key repeat, and a level with all
    XKB key options ("Advanced" in the KDE module). Layouts and options live
    in kxkbrc, the rest in kcminputrc, like in the KDE module; KWin re-reads
    them. Names of models, layouts and options come from xkeyboard-config.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kquickcontrols as KQuickControls
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "devices"
    title: i18n("Keyboard")

    // "", "switching" or "options"
    property string level: ""
    readonly property var levelTitles: ({ switching: i18n("Switching layouts"), options: i18n("Key options") })
    trail: level !== "" ? [levelTitles[level]] : []
    function goToLevel(index) { if (index === 0) level = ""; }

    readonly property string kl: "org.kde.KeyboardLayouts"
    // [[layout, variant, long name]] as KWin uses them right now
    readonly property var running: { Sys.revision; return Sys.call("session", "org.kde.keyboard", "/Layouts", kl, "getLayoutsList") || []; }
    readonly property int currentLayout: { Sys.revision; return Number(Sys.call("session", "org.kde.keyboard", "/Layouts", kl, "getLayout") || 0); }

    // ---- xkeyboard-config: models, layouts, variants, options ----------
    readonly property var xkb: {
        const out = { models: [], layouts: [], variants: {}, groups: [], groupOf: {} };
        let section = "";
        const tr = s => i18nd("xkeyboard-config", s);
        for (const line of Sys.readFile("/usr/share/X11/xkb/rules/evdev.lst").split("\n")) {
            if (line.startsWith("!")) { section = line.slice(1).trim(); continue; }
            const m = line.match(/^\s+(\S+)\s+(.*)$/);
            if (!m) continue;
            if (section === "model") out.models.push({ value: m[1], text: tr(m[2]) });
            else if (section === "layout") out.layouts.push({ value: m[1], text: tr(m[2]) });
            else if (section === "variant") {
                const v = m[2].match(/^(\S+):\s*(.*)$/);
                if (!v) continue;
                (out.variants[v[1]] = out.variants[v[1]] || []).push({ value: m[1], text: tr(v[2]) });
            } else if (section === "option") {
                const colon = m[1].indexOf(":");
                if (colon < 0) {
                    const g = { id: m[1], text: tr(m[2]), options: [] };
                    out.groups.push(g);
                    out.groupOf[m[1]] = g;
                } else {
                    const g = out.groupOf[m[1].slice(0, colon)];
                    if (g) g.options.push({ value: m[1], text: tr(m[2]) });
                }
            }
        }
        // groups where several options can be on at once
        const xml = Sys.readFile("/usr/share/X11/xkb/rules/evdev.xml");
        const re = /<group allowMultipleSelection="true">\s*<configItem>\s*<name>([^<]+)<\/name>/g;
        let r;
        while ((r = re.exec(xml)) !== null)
            if (out.groupOf[r[1]]) out.groupOf[r[1]].multiple = true;
        out.models.sort((a, b) => a.text.localeCompare(b.text));
        out.layouts.sort((a, b) => a.text.localeCompare(b.text));
        return out;
    }
    function layoutName(layout, variant) {
        if (variant) {
            const v = (xkb.variants[layout] || []).find(x => x.value === variant);
            if (v) return v.text;
        }
        const l = xkb.layouts.find(x => x.value === layout);
        return l ? l.text : layout;
    }

    // ---- kxkbrc --------------------------------------------------------
    function rc(key, fallback) {
        Sys.revision;
        return Sys.read("kxkbrc", "Layout", key, fallback);
    }
    function list(key) {
        const v = rc(key, "");
        if (Array.isArray(v)) return v.map(String);
        return String(v) === "" ? [] : String(v).split(",");
    }
    readonly property bool custom: rc("Use", false) === true
    // [{layout, variant, label}] as configured
    readonly property var layouts: {
        const l = list("LayoutList"), v = list("VariantList"), d = list("DisplayNames");
        return l.map((x, i) => ({ layout: x, variant: v[i] || "", label: d[i] || "" }));
    }
    function writeRc(key, value) {
        Sys.write("kxkbrc", "Layout", key, value);
        Sys.emitSignal("/Layouts", "org.kde.keyboard", "reloadConfig");
        refresh.restart();
    }
    function saveLayouts(list) {
        // also takes [layout, variant, label] like KWin's list
        const entries = list.map(e => Array.isArray(e) ? { layout: e[0], variant: e[1] || "", label: "" } : e);
        Sys.write("kxkbrc", "Layout", "Use", true);
        Sys.write("kxkbrc", "Layout", "LayoutList", entries.map(e => e.layout).join(","));
        Sys.write("kxkbrc", "Layout", "VariantList", entries.map(e => e.variant).join(","));
        Sys.write("kxkbrc", "Layout", "DisplayNames", entries.map(e => e.label).join(","));
        // spare layouts need more layouts than main ones
        const loop = Number(rc("LayoutLoopCount", -1));
        if (loop >= entries.length) Sys.write("kxkbrc", "Layout", "LayoutLoopCount", -1);
        Sys.emitSignal("/Layouts", "org.kde.keyboard", "reloadConfig");
        refresh.restart();
    }
    Timer { id: refresh; interval: 800; onTriggered: Sys.touch() }
    // the current settings for the layouts list (from KWin when not set here)
    readonly property var shown: custom ? layouts : running.map(r => ({ layout: r[0], variant: r[1], label: "" }))
    readonly property var options: list("Options")
    function setOption(option, on, group) {
        let opts = options.filter(o => o !== option);
        // a group without multiple choice keeps one option
        if (on && group && !group.multiple) opts = opts.filter(o => !o.startsWith(group.id + ":"));
        if (on) opts.push(option);
        Sys.write("kxkbrc", "Layout", "ResetOldOptions", true);
        writeRc("Options", opts.join(","));
    }

    // ---- kcminputrc ----------------------------------------------------
    function get(key, fallback) {
        Sys.revision;
        return Sys.read("kcminputrc", "Keyboard", key, fallback);
    }
    function set(key, value) {
        Sys.write("kcminputrc", "Keyboard", key, value);
        Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
    }
    // global shortcuts of the layout switcher
    readonly property var switcher: { Sys.revision; return Sys.shortcuts().filter(s => s.component === "KDE Keyboard Layout Switcher"); }
    function switcherKeys(action) {
        const a = switcher.find(s => s.action === action);
        return a && a.keys.length > 0 ? a.keys[0] : "";
    }

    InputLayoutDialog {
        id: layoutDialog
        layouts: page.xkb.layouts
        variants: page.xkb.variants
        model: String(page.rc("Model", "pc104"))
        property int index: -1
        onChosen: (layout, variant, label) => {
            const entries = page.shown.slice();
            const e = { layout: layout, variant: variant, label: label };
            if (index >= 0) entries[index] = e; else entries.push(e);
            page.saveLayouts(entries);
        }
    }

    // ---- Main level ----------------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { first: true; text: i18n("Layouts") }
        SwitchCard {
            objectName: "customLayouts"
            iconName: "input-keyboard"
            title: i18n("Choose the layouts myself")
            subtitle: page.custom ? i18n("The layouts below are used") : i18n("Off: the layout of the system is used")
            isOn: page.custom
            onSwitched: on => {
                if (on && page.layouts.length === 0) page.saveLayouts(page.shown);
                else page.writeRc("Use", on);
            }
        }
        Repeater {
            model: page.shown
            delegate: SettingCard {
                id: row
                required property var modelData
                required property int index
                readonly property bool active: index === page.currentLayout
                readonly property string longName: page.running[index] ? page.running[index][2] : ""
                iconName: "input-keyboard"
                title: page.layoutName(modelData.layout, modelData.variant)
                subtitle: [modelData.label || modelData.layout, active ? i18n("In use") : "",
                           InputKeyboard.layoutShortcut(longName) !== "" ? Sys.keyText(InputKeyboard.layoutShortcut(longName)) : ""].filter(s => s !== "").join("  ·  ")
                chevron: false
                onClicked: if (!active) { Sys.call("session", "org.kde.keyboard", "/Layouts", page.kl, "setLayout", [index]); refresh.restart(); }
                RowLayout {
                    spacing: 0
                    QQC2.Button {
                        visible: !row.active
                        text: i18n("Use")
                        onClicked: row.clicked()
                    }
                    QQC2.ToolButton {
                        visible: page.custom
                        icon.name: "go-up"
                        enabled: row.index > 0
                        onClicked: {
                            const e = page.shown.slice();
                            e.splice(row.index - 1, 0, e.splice(row.index, 1)[0]);
                            page.saveLayouts(e);
                        }
                        QQC2.ToolTip.text: i18n("Move up")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                    QQC2.ToolButton {
                        visible: page.custom
                        icon.name: "go-down"
                        enabled: row.index < page.shown.length - 1
                        onClicked: {
                            const e = page.shown.slice();
                            e.splice(row.index + 1, 0, e.splice(row.index, 1)[0]);
                            page.saveLayouts(e);
                        }
                        QQC2.ToolTip.text: i18n("Move down")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                    QQC2.ToolButton {
                        visible: page.custom
                        icon.name: "document-edit"
                        onClicked: {
                            layoutDialog.editing = true;
                            layoutDialog.index = row.index;
                            layoutDialog.title = i18n("Change layout");
                            layoutDialog.openFor(row.modelData.layout, row.modelData.variant, row.modelData.label);
                        }
                        QQC2.ToolTip.text: i18n("Variant and label")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                    QQC2.ToolButton {
                        visible: page.custom
                        icon.name: "edit-delete"
                        enabled: page.shown.length > 1
                        onClicked: page.ask(i18n("Remove this layout?"), row.modelData.label || row.modelData.layout, () => page.saveLayouts(page.shown.filter((l, i) => i !== row.index)))
                        QQC2.ToolTip.text: i18n("Remove layout")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                }
            }
        }
        SettingCard {
            visible: page.custom
            iconName: "list-add"
            title: i18n("Add a layout")
            onClicked: {
                layoutDialog.editing = false;
                layoutDialog.index = -1;
                layoutDialog.title = i18n("Add a layout");
                layoutDialog.openFor("", "", "");
            }
        }
        SettingCard {
            iconName: "exchange-positions"
            title: i18n("Switching layouts")
            subtitle: page.switcherKeys("Switch to Next Keyboard Layout") !== ""
                ? i18n("Next layout with %1", Sys.keyText(page.switcherKeys("Switch to Next Keyboard Layout")))
                : i18n("Shortcuts, per window or for all, spare layouts")
            onClicked: page.level = "switching"
        }

        // ---- Typing ----------------------------------------------------
        SectionLabel { text: i18n("Typing") }
        RadioCard {
            objectName: "repeat"
            iconName: "media-playlist-repeat"
            title: i18n("When a key is held down")
            model: [
                { value: "repeat", text: i18n("Repeat it") },
                { value: "accent", text: i18n("Show accented letters"), subtitle: i18n("Like on a phone: é, è, ê for e") },
                { value: "nothing", text: i18n("Nothing") }
            ]
            value: String(page.get("KeyRepeat", "repeat"))
            onActivated: v => page.set("KeyRepeat", v)
        }
        SliderCard {
            objectName: "delay"
            enabled: page.get("KeyRepeat", "repeat") !== "nothing"
            iconName: "chronometer"
            title: i18n("Delay before repeating")
            from: 100; to: 5000; stepSize: 10
            value: Number(page.get("RepeatDelay", 600))
            valueText: i18n("%1 ms", Math.round(value))
            onChanged: v => page.set("RepeatDelay", Math.round(v))
        }
        SliderCard {
            objectName: "rate"
            enabled: page.get("KeyRepeat", "repeat") !== "nothing"
            iconName: "speedometer"
            title: i18n("Repeat rate")
            from: 0.2; to: 100; stepSize: 0.1
            value: Number(page.get("RepeatRate", 25))
            valueText: i18n("%1 per second", Math.round(value * 10) / 10)
            onChanged: v => page.set("RepeatRate", Math.round(v * 10) / 10)
        }
        QQC2.TextField {
            Layout.fillWidth: true
            placeholderText: i18n("Try it here")
        }
        ComboCard {
            objectName: "numlock"
            iconName: "input-keyboard"
            title: i18n("Num Lock at login")
            model: [
                { value: 0, text: i18n("On") },
                { value: 1, text: i18n("Off") },
                { value: 2, text: i18n("Leave unchanged") }
            ]
            value: Number(page.get("NumLock", 2))
            onActivated: v => page.set("NumLock", v)
        }

        // ---- Hardware --------------------------------------------------
        SectionLabel { text: i18n("Keyboard") }
        ComboCard {
            objectName: "model"
            iconName: "input-keyboard"
            title: i18n("Keyboard model")
            subtitle: i18n("Matters for special keys")
            model: page.xkb.models
            value: String(page.rc("Model", "pc104"))
            comboWidth: Kirigami.Units.gridUnit * 16
            onActivated: v => page.writeRc("Model", v)
        }
        SettingCard {
            objectName: "optionsLink"
            iconName: "configure"
            title: i18n("Key options")
            subtitle: page.rc("ResetOldOptions", false) === true && page.options.length > 0
                ? i18np("%1 option on", "%1 options on", page.options.length)
                : i18n("Caps Lock, Compose key, special characters and more")
            onClicked: page.level = "options"
        }
        SettingCard {
            visible: Sys.hasProgram("tastenbrett")
            iconName: "view-preview"
            title: i18n("Show the current layout")
            chevron: false
            QQC2.Button {
                text: i18n("Preview")
                onClicked: {
                    const cur = page.shown[page.currentLayout] || page.shown[0] || { layout: "us", variant: "" };
                    Sys.start("tastenbrett", ["--model", String(page.rc("Model", "pc104")), "--layout", cur.layout, "--variant", cur.variant, "--options", page.options.join(",")]);
                }
            }
        }

        SectionLabel { text: i18n("More") }
        SettingCard {
            iconName: "input-keyboard"
            title: i18n("Keyboard shortcuts")
            subtitle: i18n("Shortcuts of the system and the apps")
            onClicked: page.moduleClicked("@shortcuts")
        }
        SettingCard {
            iconName: "input-keyboard-virtual"
            title: i18n("On-screen keyboard")
            subtitle: i18n("Keyboard on the screen for touch input")
            onClicked: page.moduleClicked("@virtualkeyboard")
        }
    }

    // ---- Level: switching ----------------------------------------------
    ColumnLayout {
        visible: page.level === "switching"
        spacing: 4
        Layout.fillWidth: true

        ComboCard {
            objectName: "switchMode"
            iconName: "window"
            title: i18n("A new layout applies to")
            model: [
                { value: "Global", text: i18n("All windows") },
                { value: "Desktop", text: i18n("All windows on this desktop") },
                { value: "WinClass", text: i18n("All windows of the app") },
                { value: "Window", text: i18n("Only this window") }
            ]
            value: String(page.rc("SwitchMode", "Global"))
            comboWidth: Kirigami.Units.gridUnit * 14
            onActivated: v => page.writeRc("SwitchMode", v)
        }
        SwitchCard {
            iconName: "dialog-messages"
            title: i18n("Show the new layout on the screen")
            subtitle: i18n("A short popup when the layout changes")
            isOn: { Sys.revision; return Sys.read("plasmarc", "OSD", "kbdLayoutChangedEnabled", true) === true; }
            onSwitched: on => Sys.write("plasmarc", "OSD", "kbdLayoutChangedEnabled", on)
        }
        SectionLabel { text: i18n("Shortcuts") }
        Repeater {
            model: [
                { action: "Switch to Next Keyboard Layout", text: i18n("Next layout") },
                { action: "Switch to Last-Used Keyboard Layout", text: i18n("Last used layout") }
            ]
            delegate: SettingCard {
                id: switchKey
                required property var modelData
                iconName: "input-keyboard"
                title: modelData.text
                chevron: false
                KQuickControls.KeySequenceItem {
                    keySequence: page.switcherKeys(switchKey.modelData.action)
                    showCancelButton: true
                    checkForConflictsAgainst: KQuickControls.ShortcutType.None
                    onKeySequenceModified: {
                        const k = Sys.keyPortable(keySequence);
                        Sys.setShortcut("KDE Keyboard Layout Switcher", switchKey.modelData.action, k === "" ? [] : [k]);
                        Sys.touch();
                    }
                }
            }
        }
        Repeater {
            model: page.custom ? page.shown : []
            delegate: SettingCard {
                id: layoutKey
                required property var modelData
                required property int index
                readonly property string longName: page.running[index] ? page.running[index][2] : ""
                visible: longName !== ""
                iconName: "input-keyboard"
                title: i18n("Switch to %1", page.layoutName(modelData.layout, modelData.variant))
                chevron: false
                KQuickControls.KeySequenceItem {
                    keySequence: InputKeyboard.layoutShortcut(layoutKey.longName)
                    showCancelButton: true
                    checkForConflictsAgainst: KQuickControls.ShortcutType.None
                    onKeySequenceModified: {
                        InputKeyboard.setLayoutShortcut(layoutKey.longName, Sys.keyPortable(keySequence));
                        refresh.restart();
                    }
                }
            }
        }
        SettingCard {
            iconName: "configure"
            title: i18n("Older shortcuts (XKB)")
            subtitle: i18n("Modifier keys alone, e.g. both Shift keys; also for the third level")
            onClicked: { page.level = "options"; }
        }
        SectionLabel { text: i18n("Spare layouts") }
        ExpanderCard {
            visible: page.custom
            iconName: "view-list-details"
            title: i18n("Use spare layouts")
            subtitle: i18n("Only the first layouts are switched through; the others from the menu")
            switchable: true
            enabled: page.shown.length > 2
            isOn: Number(page.rc("LayoutLoopCount", -1)) > 0
            onSwitched: on => { page.writeRc("LayoutLoopCount", on ? Math.max(2, Math.min(4, page.shown.length - 1)) : -1); expanded = on; }
            SpinCard {
                enabled: Number(page.rc("LayoutLoopCount", -1)) > 0
                title: i18n("Main layouts")
                from: 2; to: Math.max(2, page.shown.length - 1)
                value: Math.max(2, Number(page.rc("LayoutLoopCount", 2)))
                onChanged: v => page.writeRc("LayoutLoopCount", v)
            }
        }
        QQC2.Label {
            visible: !page.custom || page.shown.length <= 2
            text: i18n("Spare layouts need at least three layouts of your own.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
    }

    // ---- Level: key options --------------------------------------------
    ColumnLayout {
        visible: page.level === "options"
        spacing: 4
        Layout.fillWidth: true

        SwitchCard {
            objectName: "ownOptions"
            iconName: "configure"
            title: i18n("Use my own key options")
            subtitle: i18n("Off: the options of the system apply")
            isOn: page.rc("ResetOldOptions", false) === true
            onSwitched: on => page.writeRc("ResetOldOptions", on)
        }
        RowLayout {
            Layout.fillWidth: true
            QQC2.TextField {
                id: optionSearch
                Layout.fillWidth: true
                placeholderText: i18n("Search options")
                Accessible.name: placeholderText
            }
            QQC2.Button {
                text: i18n("Turn all off")
                enabled: page.options.length > 0
                onClicked: page.writeRc("Options", "")
            }
        }
        Repeater {
            model: page.level === "options" ? page.xkb.groups : []
            delegate: ExpanderCard {
                id: group
                required property var modelData
                readonly property var matching: {
                    const q = optionSearch.text.trim().toLowerCase();
                    return q === "" ? modelData.options : modelData.options.filter(o => o.text.toLowerCase().indexOf(q) >= 0 || group.modelData.text.toLowerCase().indexOf(q) >= 0);
                }
                readonly property int count: modelData.options.filter(o => page.options.indexOf(o.value) >= 0).length
                visible: matching.length > 0
                enabled: page.rc("ResetOldOptions", false) === true
                iconName: "configure"
                title: modelData.text
                subtitle: count > 0 ? modelData.options.filter(o => page.options.indexOf(o.value) >= 0).map(o => o.text).join(", ") : i18n("Default")
                expanded: optionSearch.text.trim() !== ""
                Repeater {
                    model: group.expanded ? group.matching : []
                    delegate: QQC2.CheckDelegate {
                        required property var modelData
                        Layout.fillWidth: true
                        text: modelData.text
                        checked: page.options.indexOf(modelData.value) >= 0
                        onToggled: page.setOption(modelData.value, checked, group.modelData)
                    }
                }
            }
        }
    }

    // asks before something is removed
    function ask(title, text, action) {
        sure.title = title;
        sure.text = text;
        sure.action = action;
        sure.open();
    }
    ConfirmDialog {
        id: sure
        property var action: null
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: if (action) action()
    }
}
