/*
    Klassy's settings for certain windows ("window-specific overrides"),
    like klassy-settings: rules that match windows by class or title (a
    regular expression) and give them a preset, their own border size,
    a hidden or opaque title bar, the colour of the app, or an opaque
    header for apps matched by program name. Kept as [Windeco Exception N]
    groups in klassy/klassyrc, numbered in order, with the choices as
    numbers like Klassy writes them. Klassy's built-in rule (VirtualBox
    gets an opaque header) can only be switched off, in
    [Default Windeco Exception 0].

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
    objectName: "klassyExceptionList"

    spacing: 4
    Layout.fillWidth: true

    readonly property string file: "klassy/klassyrc"
    // the rule dialog (a popup; tests reach it here)
    readonly property alias editor: editor
    readonly property var borderSizes: ["None", "NoSides", "Tiny", "Normal", "Large", "VeryLarge", "Huge", "VeryHuge", "Oversized"]
    readonly property var borderNames: [i18n("No borders"), i18n("No side borders"), i18n("Tiny"), i18n("Normal"), i18n("Large"), i18n("Very large"), i18n("Huge"), i18n("Very huge"), i18n("Oversized")]
    readonly property var hideChoices: ["Never", "Always", "Maximized", "AnyMaximization", "KeptBehind", "AnyMaximizationOrKeptBehind"]
    readonly property var hideNames: [i18n("Never"), i18n("Always"), i18n("On maximised windows"), i18n("On any maximisation"),
                                      i18n("On windows kept below"), i18n("On any maximisation or windows kept below")]
    readonly property var presetNames: { LookKlassy.revision; return LookKlassy.presets().filter(p => p.saved).map(p => p.name); }

    // a choice kept as number or name → its number
    function indexOf(value, names) {
        const v = String(value);
        return /^\d+$/.test(v) ? Number(v) : Math.max(0, names.indexOf(v));
    }
    function flag(v) { return v === true || String(v) === "true"; }
    readonly property var rules: {
        Sys.revision;
        const out = [];
        const names = Sys.groups(file).filter(g => /^Windeco Exception \d+$/.test(g))
            .sort((a, b) => Number(a.split(" ").pop()) - Number(b.split(" ").pop()));
        for (const g of names) {
            const r = k => Sys.read(file, g, k, "");
            out.push({
                type: indexOf(r("ExceptionWindowPropertyType") || 0, ["ExceptionWindowClassName", "ExceptionWindowTitle"]),
                pattern: String(r("ExceptionWindowPropertyPattern")),
                program: String(r("ExceptionProgramNamePattern")),
                preset: String(r("ExceptionPreset")),
                hide: indexOf(r("HideTitleBar") || 0, hideChoices),
                opaque: flag(r("OpaqueTitleBar")),
                appColor: flag(r("ExceptionMatchTitleBarToApplicationColor")),
                opaqueHeader: flag(r("PreventApplyOpacityToHeader")),
                border: flag(r("ExceptionBorder")) ? indexOf(r("BorderSize") || 0, borderSizes) : -1,
                enabled: String(r("Enabled")) !== "false"
            });
        }
        return out;
    }
    readonly property bool builtInOn: { Sys.revision; return String(Sys.read(file, "Default Windeco Exception 0", "Enabled", true)) !== "false"; }

    function notify() {
        Sys.emitSignal("/KlassyDecoration", "org.kde.Klassy.Style", "reparseConfiguration");
        Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
    }
    // writes the whole list at once, numbered again from 0
    function save(list) {
        const groups = {};
        for (const g of Sys.groups(file)) if (/^Windeco Exception \d+$/.test(g)) groups[g] = null;
        list.forEach((r, i) => {
            groups["Windeco Exception " + i] = {
                Enabled: r.enabled, ExceptionWindowPropertyType: r.type, ExceptionWindowPropertyPattern: r.pattern,
                ExceptionProgramNamePattern: r.program, ExceptionPreset: r.preset, HideTitleBar: r.hide,
                OpaqueTitleBar: r.opaque, ExceptionMatchTitleBarToApplicationColor: r.appColor,
                PreventApplyOpacityToHeader: r.opaqueHeader, ExceptionBorder: r.border >= 0, BorderSize: Math.max(0, r.border)
            };
        });
        Sys.writeAll(file, groups);
        notify();
    }
    function replace(index, rule) {
        const list = rules.slice();
        if (index < 0) list.push(rule); else list[index] = rule;
        save(list);
    }
    function describe(r) {
        return [r.type === 1 ? i18n("Window title") : i18n("Window class"),
                r.preset !== "" ? i18n("preset “%1”", r.preset) : "",
                r.hide > 0 ? i18n("title bar hidden: %1", hideNames[r.hide].toLowerCase()) : "",
                r.opaque ? i18n("opaque title bar") : "",
                r.appColor ? i18n("colour of the app") : "",
                r.border >= 0 ? borderNames[r.border] : "",
                r.program !== "" ? i18n("opaque header for %1", r.program) : ""].filter(s => s !== "").join(" · ");
    }

    QQC2.Label {
        text: i18n("Windows that match a rule get its settings instead of the general ones. Patterns are regular expressions.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    SwitchCard {
        objectName: "klassyBuiltInRule"
        iconName: "virtualbox"
        title: i18n("Built-in rule: VirtualBox")
        subtitle: i18n("An opaque header for VirtualBox, which draws wrongly otherwise")
        isOn: root.builtInOn
        onSwitched: on => {
            // Klassy keeps only "false"; on is the default
            if (on) Sys.removeGroup(root.file, "Default Windeco Exception 0");
            else Sys.write(root.file, "Default Windeco Exception 0", "Enabled", false);
            root.notify();
        }
    }
    Repeater {
        model: root.rules
        delegate: SettingCard {
            required property var modelData
            required property int index
            iconName: modelData.type === 1 ? "window" : "application-x-executable"
            title: modelData.pattern || modelData.program || i18n("(no pattern)")
            subtitle: root.describe(modelData)
            onClicked: editor.edit(index, modelData)
            RowLayout {
                spacing: 0
                QQC2.Switch {
                    checked: modelData.enabled
                    onToggled: { const r = Object.assign({}, modelData); r.enabled = checked; root.replace(index, r); }
                    Accessible.name: i18n("Use this rule")
                }
                QQC2.ToolButton {
                    icon.name: "arrow-up"
                    enabled: index > 0
                    onClicked: { const l = root.rules.slice(); l.splice(index - 1, 0, l.splice(index, 1)[0]); root.save(l); }
                    Accessible.name: i18n("Move up")
                }
                QQC2.ToolButton {
                    icon.name: "edit-delete"
                    onClicked: { const l = root.rules.slice(); l.splice(index, 1); root.save(l); }
                    QQC2.ToolTip.text: i18n("Remove")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }
    SettingCard {
        objectName: "addKlassyException"
        iconName: "list-add"
        title: i18n("Add a rule")
        onClicked: editor.edit(-1, { type: 0, pattern: "", program: "", preset: "", hide: 0, opaque: false,
                                     appColor: false, opaqueHeader: false, border: -1, enabled: true })
    }

    Connections {
        target: KWinTools
        enabled: editor.detecting
        function onWindowInfo(info) { editor.useWindowInfo(info); }
        function onWindowError(message) { editor.detecting = false; editor.detectError = message; }
    }
    FormDialog {
        id: editor
        objectName: "klassyExceptionEditor"
        property int index: -1
        function edit(i, rule) {
            index = i;
            typeBox.currentIndex = rule.type;
            pattern.text = rule.pattern;
            presetBox.currentIndex = Math.max(0, root.presetNames.indexOf(rule.preset) + 1);
            borderCheck.checked = rule.border >= 0;
            borderBox.currentIndex = rule.border >= 0 ? rule.border : 3;
            hideBox.currentIndex = rule.hide;
            opaque.checked = rule.opaque;
            appColor.checked = rule.appColor;
            program.text = rule.program;
            opaqueHeader.checked = rule.opaqueHeader;
            open();
        }
        function rule() {
            return { type: typeBox.currentIndex, pattern: pattern.text.trim(), program: program.text.trim(),
                     preset: presetBox.currentIndex > 0 ? root.presetNames[presetBox.currentIndex - 1] : "",
                     hide: hideBox.currentIndex, opaque: opaque.checked, appColor: appColor.checked,
                     opaqueHeader: opaqueHeader.checked, border: borderCheck.checked ? borderBox.currentIndex : -1,
                     enabled: index < 0 ? true : root.rules[index].enabled };
        }
        title: index < 0 ? i18n("New rule") : i18n("Edit rule")
        acceptText: i18n("Save")
        acceptEnabled: pattern.text.trim() !== "" || program.text.trim() !== ""
        onAccepted: root.replace(index, rule())

        SectionLabel { text: i18n("Which windows") }
        QQC2.ComboBox {
            id: typeBox
            model: [i18n("Window class (the app)"), i18n("Window title")]
            Layout.fillWidth: true
            Accessible.name: i18n("Match by")
        }
        QQC2.TextField {
            id: pattern
            placeholderText: i18n("Pattern, e.g. firefox")
            Layout.fillWidth: true
            Accessible.name: i18n("Pattern")
        }
        // like klassy-settings: click a window, its class or title becomes
        // the pattern (KWin's queryWindowInfo, through KWinTools)
        property bool detecting: false
        property string detectError: ""
        function useWindowInfo(info) {
            detecting = false;
            detectError = "";
            const text = typeBox.currentIndex === 1 ? (info.caption || "") : (info.resourceClass || info.resourceName || "");
            if (text !== "") pattern.text = text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
        }
        QQC2.Button {
            objectName: "klassyDetect"
            text: editor.detecting ? i18n("Click the window…") : i18n("Detect window properties")
            icon.name: "edit-select"
            enabled: !editor.detecting
            onClicked: { editor.detecting = true; editor.detectError = ""; KWinTools.queryWindow(); }
        }
        QQC2.Label {
            visible: editor.detectError !== ""
            text: i18n("The window could not be detected: %1", editor.detectError)
            color: Style.negative
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        SectionLabel { text: i18n("Window frame") }
        QQC2.ComboBox {
            id: presetBox
            model: [i18n("No preset")].concat(root.presetNames)
            Layout.fillWidth: true
            Accessible.name: i18n("Preset")
        }
        RowLayout {
            Layout.fillWidth: true
            QQC2.CheckBox { id: borderCheck; text: i18n("Own border size") }
            QQC2.ComboBox {
                id: borderBox
                enabled: borderCheck.checked
                model: root.borderNames
                Layout.fillWidth: true
                Accessible.name: i18n("Border size")
            }
        }
        RowLayout {
            Layout.fillWidth: true
            QQC2.Label { text: i18n("Hide the title bar") }
            QQC2.ComboBox {
                id: hideBox
                model: root.hideNames
                Layout.fillWidth: true
                Accessible.name: i18n("Hide the title bar")
            }
        }
        QQC2.CheckBox { id: opaque; text: i18n("Opaque title bar") }
        QQC2.CheckBox { id: appColor; text: i18n("Title bar in the colour of the app") }
        SectionLabel { text: i18n("Application style") }
        QQC2.TextField {
            id: program
            placeholderText: i18n("Program name pattern, e.g. dolphin")
            Layout.fillWidth: true
            Accessible.name: i18n("Program name pattern")
        }
        QQC2.CheckBox {
            id: opaqueHeader
            text: i18n("Opaque header (needs the Klassy app style)")
        }
    }
}
