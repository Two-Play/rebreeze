/*
    Own page "Window rules": everything of KDE's module "Window rules"
    (kcm_kwinrules). The list of rules (turn on or off, reorder, duplicate,
    remove, import and export in KDE's file format) and an editor level per
    rule: which windows it matches (class, types, title, role, machine,
    tag, parent window) and every property KWin's rules know, each with
    its policy (when it opens, remember, always, now, until it closes).
    "Detect" asks KWin for the properties of a window you click
    (queryWindowInfo), like the KDE module. Rules live in kwinrulesrc and
    are written in one go, since KWin re-reads the file when it changes.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "apps"
    title: i18n("Window rules")

    readonly property string file: "kwinrulesrc"

    // ---- the rules -----------------------------------------------------
    property int rulesRevision: 0
    readonly property var ruleData: { rulesRevision; Sys.revision; return KWinTools.readRules(); }
    readonly property var ids: ruleData.order
    readonly property var rules: ruleData.rules
    function rule(id) { return rules[id] || {}; }
    function save(order, map) {
        KWinTools.writeRules(order, map);
        rulesRevision++;
        Sys.call("session", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure");
    }
    function newId() {
        // a random UUID like KDE uses
        return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, c => {
            const r = Math.random() * 16 | 0;
            return (c === "x" ? r : (r & 0x3 | 0x8)).toString(16);
        });
    }

    // the editor level: the id of the rule shown, or ""
    property string level: ""
    trail: level !== "" ? [describe(level)] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    function describe(id) {
        const r = rule(id);
        return r.Description || r.wmclass || i18n("Unnamed rule");
    }

    // what a rule can do in the quick form: [label, {key: value}]
    readonly property var actions: [
        [i18n("Keep above other windows"), { above: true, aboverule: 2 }],
        [i18n("Open maximised"), { maximizehoriz: true, maximizehorizrule: 3, maximizevert: true, maximizevertrule: 3 }],
        [i18n("No title bar and frame"), { decorationpolicy: "none", decorationpolicyrule: 2 }],
        [i18n("Not in the taskbar"), { skiptaskbar: true, skiptaskbarrule: 2 }]
    ]
    // the quick actions a rule has
    function effects(id) {
        const r = rule(id);
        const out = [];
        for (const a of actions) {
            const keys = Object.keys(a[1]).filter(k => !k.endsWith("rule"));
            if (keys.every(k => String(r[k]) === String(a[1][k]) && Number(r[k + "rule"] || 0) > 1)) out.push(a[0]);
        }
        return out;
    }
    function matchText(id) {
        const r = rule(id);
        const parts = [];
        if (r.wmclass && Number(r.wmclassmatch || 0) > 0) parts.push(i18n("App: %1", r.wmclass));
        if (r.title && Number(r.titlematch || 0) > 0) parts.push(i18n("Title: %1", r.title));
        return parts.join(" · ") || i18n("All windows");
    }
    function propertyCount(id) {
        const r = rule(id);
        return props.filter(p => (p.key + "rule") in r).length;
    }

    function addRule(description, wmclass, chosen) {
        const id = newId();
        const r = { Description: description || i18n("Settings for %1", wmclass), wmclass: wmclass, wmclassmatch: 2 /* part of the class */, wmclasscomplete: false };
        for (const i of chosen)
            for (const k in actions[i][1]) r[k] = actions[i][1][k];
        const map = Object.assign({}, rules);
        map[id] = r;
        save(ids.concat([id]), map);
        return id;
    }
    function removeRule(id) {
        const map = Object.assign({}, rules);
        delete map[id];
        if (level === id) level = "";
        save(ids.filter(r => r !== id), map);
    }
    function askRemove(id) {
        removeAsk.ruleId = id;
        removeAsk.open();
    }
    ConfirmDialog {
        id: removeAsk
        property string ruleId: ""
        title: i18n("Remove this rule?")
        text: i18n("The rule \"%1\" is deleted.", page.describe(ruleId))
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: page.removeRule(ruleId)
    }
    function duplicateRule(id) {
        const copy = Object.assign({}, rule(id));
        copy.Description = i18n("Copy of %1", describe(id));
        const nid = newId();
        const map = Object.assign({}, rules);
        map[nid] = copy;
        const order = ids.slice();
        order.splice(order.indexOf(id) + 1, 0, nid);
        save(order, map);
        return nid;
    }
    function moveRule(id, by) {
        const order = ids.slice();
        const i = order.indexOf(id);
        const j = i + by;
        if (i < 0 || j < 0 || j >= order.length) return;
        order.splice(i, 1);
        order.splice(j, 0, id);
        save(order, rules);
    }
    function setRuleEnabled(id, on) {
        setKeys(id, { Enabled: on ? null : false });
    }
    // change keys of one rule; null removes a key
    function setKeys(id, changes) {
        const r = Object.assign({}, rule(id));
        for (const k in changes) {
            if (changes[k] === null || changes[k] === undefined) delete r[k];
            else r[k] = changes[k];
        }
        const map = Object.assign({}, rules);
        map[id] = r;
        save(ids, map);
    }

    // ---- import and export ---------------------------------------------
    property var message: null
    function importRules(path) {
        const list = KWinTools.readRulesFile(path);
        if (list.length === 0) {
            message = { type: "error", text: i18n("The file contains no window rules.") };
            return;
        }
        const map = Object.assign({}, rules);
        const order = ids.slice();
        for (const r of list) {
            // like KDE: a rule with the same description is replaced
            const same = order.find(id => (map[id].Description || "") !== "" && map[id].Description === r.Description);
            if (same) map[same] = r;
            else {
                const id = newId();
                map[id] = r;
                order.push(id);
            }
        }
        save(order, map);
        message = { type: "positive", text: i18np("%1 rule imported.", "%1 rules imported.", list.length) };
    }
    function exportRules(path, list) {
        const ok = KWinTools.writeRulesFile(path, list.map(id => rule(id)));
        message = ok ? { type: "positive", text: i18np("%1 rule exported.", "%1 rules exported.", list.length) }
                     : { type: "error", text: i18n("The file could not be written.") };
    }

    // ---- detecting a window --------------------------------------------
    property bool detecting: false
    property var detected: null
    // what to do with the answer: "add" fills the quick form, "edit" the rule
    property string detectFor: ""
    function detect(target) {
        detectFor = target;
        detecting = true;
        KWinTools.queryWindow();
    }
    Connections {
        target: KWinTools
        function onWindowInfo(info) {
            page.detecting = false;
            page.detected = info;
            if (page.detectFor === "add") {
                appField.text = info.resourceClass || "";
                if (nameField.text === "") nameField.text = i18n("Settings for %1", info.resourceClass || info.caption || "");
            }
        }
        function onWindowError(message) {
            page.detecting = false;
            if (message !== "") page.message = { type: "error", text: i18n("The window could not be detected: %1", message) };
        }
    }
    // the detected value of a rule key, as kwinrulesrc text, or ""
    function detectedValue(key) {
        const d = detected;
        if (!d) return "";
        const pick = (v) => v === undefined || v === null ? "" : (Array.isArray(v) ? v.join(",") : String(v));
        switch (key) {
        case "wmclass": return pick(d.resourceClass);
        case "title": return pick(d.caption);
        case "windowrole": return pick(d.role);
        case "clientmachine": return pick(d.clientMachine);
        case "tag": return pick(d.tag);
        case "position": return d.x !== undefined ? Math.round(d.x) + "," + Math.round(d.y) : "";
        case "size": case "minsize": case "maxsize": return d.width !== undefined ? Math.round(d.width) + "," + Math.round(d.height) : "";
        case "maximizehoriz": return pick(d.maximizeHorizontal);
        case "maximizevert": return pick(d.maximizeVertical);
        case "minimize": return pick(d.minimized);
        case "above": return pick(d.keepAbove);
        case "below": return pick(d.keepBelow);
        case "skiptaskbar": return pick(d.skipTaskbar);
        case "skippager": return pick(d.skipPager);
        case "skipswitcher": return pick(d.skipSwitcher);
        case "fullscreen": return pick(d.fullscreen);
        case "desktops": return pick(d.desktops);
        case "activity": return pick(d.activities);
        case "desktopfile": return pick(d.desktopFile);
        case "excludefromcapture": return pick(d.excludeFromCapture);
        case "layer": return pick(d.layer);
        default: return "";
        }
    }

    // ---- everything a rule can set -------------------------------------
    readonly property var desktopOptions: {
        Sys.revision;
        const list = Sys.prop("session", "org.kde.KWin", "/VirtualDesktopManager", "org.kde.KWin.VirtualDesktopManager", "desktops") || [];
        return [{ value: "", text: i18n("All desktops"), all: true }].concat(list.slice().sort((a, b) => a[0] - b[0]).map(d => ({ value: d[1], text: d[2] })));
    }
    // asked only in the editor: it may start the activity manager
    readonly property var activityOptions: {
        if (level === "") return [];
        const ids = Sys.call("session", "org.kde.ActivityManager", "/ActivityManager/Activities", "org.kde.ActivityManager.Activities", "ListActivities") || [];
        return [{ value: "00000000-0000-0000-0000-000000000000", text: i18n("All activities"), all: true }].concat(ids.map(id => ({
            value: id, text: Sys.call("session", "org.kde.ActivityManager", "/ActivityManager/Activities", "org.kde.ActivityManager.Activities", "ActivityName", [id]) || id
        })));
    }
    readonly property var screenOptions: Qt.application.screens.map((s, i) => ({ value: i, text: s.name + (s.model ? " (" + s.model + ")" : "") }))
    readonly property var levels: [
        { value: 0, text: i18n("None") }, { value: 1, text: i18n("Low") }, { value: 2, text: i18n("Medium") },
        { value: 3, text: i18n("High") }, { value: 4, text: i18n("Extreme") }
    ]
    readonly property var props: [
        // size and position
        { key: "position", label: i18n("Position"), icon: "transform-move", type: "point", policy: "set", section: 0 },
        { key: "size", label: i18n("Size"), icon: "transform-scale", type: "size", policy: "set", section: 0 },
        { key: "maximizehoriz", label: i18n("Maximised horizontally"), icon: "resizecol", type: "bool", policy: "set", section: 0 },
        { key: "maximizevert", label: i18n("Maximised vertically"), icon: "resizerow", type: "bool", policy: "set", section: 0 },
        { key: "desktops", label: i18n("Virtual desktops"), icon: "virtual-desktops", type: "list", policy: "set", section: 0, options: desktopOptions },
        { key: "activity", label: i18n("Activities"), icon: "activities", type: "list", policy: "set", section: 0, options: activityOptions },
        { key: "screen", label: i18n("Screen"), icon: "monitor", type: "option", policy: "set", section: 0, options: screenOptions },
        { key: "fullscreen", label: i18n("Full screen"), icon: "view-fullscreen", type: "bool", policy: "set", section: 0 },
        { key: "minimize", label: i18n("Minimised"), icon: "window-minimize", type: "bool", policy: "set", section: 0 },
        { key: "placement", label: i18n("Where it opens"), icon: "region", type: "option", policy: "force", section: 0, options: [
            { value: 1, text: i18n("Default") }, { value: 0, text: i18n("No placement") }, { value: 4, text: i18n("Where it overlaps least") },
            { value: 9, text: i18n("Maximised") }, { value: 5, text: i18n("In the middle") }, { value: 3, text: i18n("Anywhere") },
            { value: 6, text: i18n("Top left") }, { value: 7, text: i18n("Under the pointer") }, { value: 8, text: i18n("On the main window") }
        ] },
        { key: "ignoregeometry", label: i18n("Ignore the size and position the app asks for"), icon: "view-time-schedule-baselined-remove", type: "bool", policy: "set", section: 0 },
        { key: "minsize", label: i18n("Minimum size"), icon: "transform-scale", type: "size", policy: "force", section: 0 },
        { key: "maxsize", label: i18n("Maximum size"), icon: "transform-scale", type: "size", policy: "force", section: 0 },
        // arrangement and access
        { key: "above", label: i18n("Keep above other windows"), icon: "window-keep-above", type: "bool", policy: "set", section: 1 },
        { key: "below", label: i18n("Keep below other windows"), icon: "window-keep-below", type: "bool", policy: "set", section: 1 },
        { key: "skiptaskbar", label: i18n("Not in the taskbar"), icon: "kt-show-statusbar", type: "bool", policy: "set", section: 1 },
        { key: "skippager", label: i18n("Not in the desktop pager"), icon: "org.kde.plasma.pager", type: "bool", policy: "set", section: 1 },
        { key: "skipswitcher", label: i18n("Not in the task switcher"), icon: "preferences-system-windows-effect-flipswitch", type: "bool", policy: "set", section: 1 },
        { key: "shortcut", label: i18n("Shortcut to focus it"), icon: "configure-shortcuts", type: "shortcut", policy: "set", section: 1 },
        // appearance and fixes
        { key: "decorationpolicy", label: i18n("Title bar and frame"), icon: "window", type: "option", policy: "force", section: 2, options: [
            { value: "none", text: i18n("None") }, { value: "client-preference", text: i18n("If the app asks for it") },
            { value: "server", text: i18n("Always") }, { value: "shadow", text: i18n("Only a shadow") }
        ] },
        { key: "decocolor", label: i18n("Title bar colours"), icon: "preferences-desktop-theme", type: "option", policy: "force", section: 2,
          options: Sys.colorSchemes().map(c => ({ value: c.id, text: c.name })) },
        { key: "opacityactive", label: i18n("Opacity when active"), icon: "edit-opacity", type: "percent", policy: "force", section: 2 },
        { key: "opacityinactive", label: i18n("Opacity when inactive"), icon: "edit-opacity", type: "percent", policy: "force", section: 2 },
        { key: "fsplevel", label: i18n("Focus stealing prevention"), icon: "preferences-system-windows-effect-glide", type: "option", policy: "force", section: 2, options: levels },
        { key: "fpplevel", label: i18n("Focus protection"), icon: "preferences-system-windows-effect-minimize", type: "option", policy: "force", section: 2, options: levels },
        { key: "acceptfocus", label: i18n("Accepts the focus"), icon: "preferences-desktop-cursors", type: "bool", policy: "force", section: 2 },
        { key: "disableglobalshortcuts", label: i18n("Ignore global shortcuts"), icon: "input-keyboard-virtual-off", type: "bool", policy: "force", section: 2 },
        { key: "closeable", label: i18n("Can be closed"), icon: "dialog-close", type: "bool", policy: "force", section: 2 },
        { key: "excludefromcapture", label: i18n("Hide from screenshots and recordings"), icon: "view-private", type: "bool", policy: "force", section: 2 },
        { key: "desktopfile", label: i18n("Desktop file name"), icon: "application-x-desktop", type: "string", policy: "force", section: 2 },
        { key: "layer", label: i18n("Layer"), icon: "view-sort", type: "option", policy: "force", section: 2, options: [
            { value: "desktop", text: i18n("Desktop") }, { value: "below", text: i18n("Below") }, { value: "normal", text: i18n("Normal") },
            { value: "above", text: i18n("Above") }, { value: "notification", text: i18n("Notification") },
            { value: "fullscreen", text: i18n("Full screen") },
            { value: "critical-notification", text: i18n("Critical notification") }, { value: "osd", text: i18n("On-screen display") },
            { value: "popup", text: i18n("Pop-up") }, { value: "overlay", text: i18n("Overlay") }
        ] },
        { key: "adaptivesync", label: i18n("Adaptive sync"), icon: "monitor-symbolic", type: "bool", policy: "force", section: 2 },
        { key: "tearing", label: i18n("Allow tearing"), icon: "monitor-symbolic", type: "bool", policy: "force", section: 2 }
    ]
    readonly property var sections: [i18n("Size and position"), i18n("Arrangement and access"), i18n("Look and fixes")]
    function defaultValue(p) {
        const d = detectedValue(p.key);
        if (d !== "") return d;
        switch (p.type) {
        case "bool": return "true";
        case "percent": return "100";
        case "point": return "0,0";
        case "size": return "800,600";
        case "option": return p.options && p.options.length > 0 ? String(p.options[0].value) : "";
        case "list": return p.options && p.options.length > 0 && p.options[0].all ? String(p.options[0].value) : "";
        default: return "";
        }
    }
    function addProperty(id, p) {
        const c = {};
        c[p.key] = defaultValue(p);
        // like KDE: properties that can be set start with "when it opens"
        c[p.key + "rule"] = p.policy === "set" ? 3 : 2;
        setKeys(id, c);
    }
    function removeProperty(id, p) {
        const c = {};
        c[p.key] = null;
        c[p.key + "rule"] = null;
        setKeys(id, c);
    }

    // window types: NET masks
    readonly property var windowTypes: [
        { mask: 1, text: i18n("Normal window") }, { mask: 32, text: i18n("Dialog") }, { mask: 256, text: i18n("Utility window") },
        { mask: 4, text: i18n("Dock (panel)") }, { mask: 8, text: i18n("Toolbar") }, { mask: 16, text: i18n("Torn-off menu") },
        { mask: 512, text: i18n("Splash screen") }, { mask: 2, text: i18n("Desktop") }, { mask: 128, text: i18n("Standalone menu bar") },
        { mask: 65536, text: i18n("On-screen display") }
    ]

    // =====================================================================
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        Notice {
            visible: page.message !== null
            type: page.message ? page.message.type : "info"
            text: page.message ? page.message.text : ""
            actionText: i18n("Close")
            onAction: page.message = null
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Add a rule")
            subtitle: i18n("For example: always keep an app on top")
            onClicked: addDialog.open()
        }

        SectionLabel { text: i18n("Rules") }
        QQC2.Label {
            visible: page.ids.length === 0
            text: i18n("There are no window rules yet.")
            color: Style.subText
        }
        QQC2.Label {
            visible: page.ids.length > 1
            text: i18n("Rules higher in the list win over lower ones.")
            color: Style.subText
            font: Kirigami.Theme.smallFont
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: page.ids
            delegate: SettingCard {
                id: card
                required property string modelData
                required property int index
                readonly property bool on: String(page.rule(modelData).Enabled || "true") !== "false"
                iconName: "window"
                opacity: on ? 1 : 0.6
                title: page.describe(modelData)
                subtitle: {
                    const parts = [page.matchText(modelData)];
                    const n = page.propertyCount(modelData);
                    if (n > 0) parts.push(i18np("%1 setting", "%1 settings", n));
                    return parts.join(" · ");
                }
                onClicked: page.level = modelData
                RowLayout {
                    spacing: 0
                    QQC2.ToolButton {
                        icon.name: "go-up"
                        enabled: card.index > 0
                        onClicked: page.moveRule(card.modelData, -1)
                        QQC2.ToolTip.text: i18n("Move up")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                    QQC2.ToolButton {
                        icon.name: "go-down"
                        enabled: card.index < page.ids.length - 1
                        onClicked: page.moveRule(card.modelData, 1)
                        QQC2.ToolTip.text: i18n("Move down")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                    QQC2.ToolButton {
                        icon.name: "edit-copy"
                        onClicked: page.duplicateRule(card.modelData)
                        QQC2.ToolTip.text: i18n("Duplicate")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                    QQC2.ToolButton {
                        icon.name: "edit-delete"
                        onClicked: page.askRemove(card.modelData)
                        QQC2.ToolTip.text: i18n("Remove rule")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                    QQC2.Switch {
                        checked: card.on
                        onToggled: page.setRuleEnabled(card.modelData, checked)
                        Accessible.name: i18n("Use %1", card.title)
                    }
                }
            }
        }

        SectionLabel { text: i18n("Share") }
        SettingCard {
            iconName: "document-import"
            title: i18n("Import rules")
            subtitle: i18n("From a file exported here or in KDE's settings")
            onClicked: importPicker.open()
        }
        SettingCard {
            enabled: page.ids.length > 0
            iconName: "document-export"
            title: i18n("Export all rules")
            subtitle: i18n("To a file for another computer")
            onClicked: { exportPicker.list = page.ids.slice(); exportPicker.open(); }
        }
    }

    // ===================================================================== editor
    ColumnLayout {
        id: editor
        visible: page.level !== ""
        spacing: 4
        Layout.fillWidth: true
        readonly property string id: page.level
        readonly property var r: page.rule(id)
        function set(changes) { page.setKeys(id, changes); }

        Notice {
            visible: page.detecting && page.detectFor === "edit"
            type: "info"
            text: i18n("Click the window you want the rule for.")
        }
        Notice {
            visible: page.message !== null && page.level !== ""
            type: page.message ? page.message.type : "info"
            text: page.message ? page.message.text : ""
            actionText: i18n("Close")
            onAction: page.message = null
        }
        TextCard {
            iconName: "entry-edit"
            title: i18n("Description")
            text: editor.r.Description || ""
            onAccepted: t => editor.set({ Description: t })
        }
        SwitchCard {
            iconName: "dialog-ok-apply"
            title: i18n("Use this rule")
            isOn: String(editor.r.Enabled || "true") !== "false"
            onSwitched: on => page.setRuleEnabled(editor.id, on)
        }

        SectionLabel { text: i18n("Which windows") }
        SettingCard {
            iconName: "edit-find"
            title: i18n("Detect a window")
            subtitle: page.detected ? i18n("Detected: %1", page.detected.caption || page.detected.resourceClass || "") : i18n("Click a window to fill in its properties")
            chevron: false
            onClicked: page.detect("edit")
            QQC2.Button {
                text: i18n("Detect")
                icon.name: "edit-find"
                enabled: !page.detecting
                onClicked: page.detect("edit")
            }
        }
        KwinRuleMatch {
            iconName: "application-x-executable"
            title: i18n("App (window class)")
            match: Number(editor.r.wmclassmatch || 0)
            value: editor.r.wmclass || ""
            detected: page.detectedValue("wmclass")
            onEdited: (m, t) => editor.set({ wmclassmatch: m, wmclass: t })
        }
        SwitchCard {
            visible: Number(editor.r.wmclassmatch || 0) > 0
            iconName: "window-duplicate"
            title: i18n("Match the whole window class")
            subtitle: i18n("Class and name of the window, separated by a space")
            isOn: String(editor.r.wmclasscomplete) === "true"
            onSwitched: on => editor.set({ wmclasscomplete: on })
        }
        ExpanderCard {
            iconName: "window"
            title: i18n("Window types")
            readonly property int types: Number(editor.r.types || 0)
            subtitle: types === 0 ? i18n("All window types") : page.windowTypes.filter(t => types & t.mask).map(t => t.text).join(", ")
            Repeater {
                model: page.windowTypes
                delegate: SwitchCard {
                    required property var modelData
                    readonly property int types: Number(editor.r.types || 0)
                    title: modelData.text
                    isOn: (types & modelData.mask) !== 0
                    onSwitched: on => {
                        const next = on ? (types | modelData.mask) : (types & ~modelData.mask);
                        editor.set({ types: next === 0 ? null : next });
                    }
                }
            }
        }
        KwinRuleMatch {
            iconName: "edit-comment"
            title: i18n("Window title")
            match: Number(editor.r.titlematch || 0)
            value: editor.r.title || ""
            detected: page.detectedValue("title")
            onEdited: (m, t) => editor.set({ titlematch: m, title: t })
        }
        KwinRuleMatch {
            iconName: "dialog-object-properties"
            title: i18n("Window role")
            match: Number(editor.r.windowrolematch || 0)
            value: editor.r.windowrole || ""
            detected: page.detectedValue("windowrole")
            onEdited: (m, t) => editor.set({ windowrolematch: m, windowrole: t })
        }
        KwinRuleMatch {
            iconName: "computer"
            title: i18n("Computer (host name)")
            match: Number(editor.r.clientmachinematch || 0)
            value: editor.r.clientmachine || ""
            detected: page.detectedValue("clientmachine")
            onEdited: (m, t) => editor.set({ clientmachinematch: m, clientmachine: t })
        }
        KwinRuleMatch {
            iconName: "tag"
            title: i18n("Window tag")
            match: Number(editor.r.tagmatch || 0)
            value: editor.r.tag || ""
            detected: page.detectedValue("tag")
            onEdited: (m, t) => editor.set({ tagmatch: m, tag: t })
        }
        ComboCard {
            iconName: "window-duplicate"
            title: i18n("Has a parent window")
            subtitle: i18n("Dialogs and other windows that belong to another one")
            model: [
                { value: "any", text: i18n("Does not matter") },
                { value: "yes", text: i18n("Yes") },
                { value: "no", text: i18n("No") }
            ]
            value: String(editor.r.hastransientparentmatch) !== "true" ? "any" : String(editor.r.hastransientparent) === "true" ? "yes" : "no"
            onActivated: v => editor.set(v === "any" ? { hastransientparentmatch: null, hastransientparent: null }
                                                     : { hastransientparentmatch: true, hastransientparent: v === "yes" })
        }
        Notice {
            visible: Number(editor.r.wmclassmatch || 0) === 0 && !editor.r.types
            type: "warning"
            text: i18n("The rule matches windows of every app. Limit it at least to some window types.")
        }

        SectionLabel { text: i18n("What the rule sets") }
        QQC2.Label {
            visible: page.propertyCount(editor.id) === 0
            text: i18n("Nothing yet. Add a setting below.")
            color: Style.subText
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: page.level !== "" ? page.props.filter(p => (p.key + "rule") in editor.r) : []
            delegate: KwinRuleProperty {
                required property var modelData
                prop: modelData
                value: editor.r[modelData.key] === undefined ? "" : String(editor.r[modelData.key])
                policy: Number(editor.r[modelData.key + "rule"] || 1)
                onEdited: v => { const c = {}; c[modelData.key] = v; editor.set(c); }
                onPolicyEdited: p => { const c = {}; c[modelData.key + "rule"] = p; editor.set(c); }
                onRemoved: page.removeProperty(editor.id, modelData)
            }
        }
        Notice {
            visible: ("ignoregeometry" in editor.r) === false && (("positionrule" in editor.r) || ("sizerule" in editor.r))
            type: "info"
            text: i18n("Some apps set their own size and position after opening. To enforce yours, also add “Ignore the size and position the app asks for”.")
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Add a setting")
            subtitle: i18n("Position, size, desktops, layer, opacity, focus …")
            onClicked: propertyDialog.open()
        }

        SectionLabel { text: i18n("This rule") }
        SettingCard {
            iconName: "edit-copy"
            title: i18n("Duplicate")
            onClicked: page.level = page.duplicateRule(editor.id)
        }
        SettingCard {
            iconName: "document-export"
            title: i18n("Export this rule")
            onClicked: { exportPicker.list = [editor.id]; exportPicker.open(); }
        }
        SettingCard {
            iconName: "edit-delete"
            title: i18n("Remove this rule")
            onClicked: page.askRemove(editor.id)
        }
    }

    // ===================================================================== dialogs
    FormDialog {
        id: addDialog
        title: i18n("Add a rule")
        acceptText: i18n("Add")
        acceptIcon: "list-add"
        acceptEnabled: appField.text.trim() !== ""
        onOpened: {
            appField.text = "";
            nameField.text = "";
            page.detected = null;
            for (let i = 0; i < checks.count; ++i) checks.itemAt(i).checked = false;
            appField.forceActiveFocus();
        }
        onAccepted: {
            const chosen = [];
            for (let i = 0; i < checks.count; ++i) if (checks.itemAt(i).checked) chosen.push(i);
            page.level = page.addRule(nameField.text.trim(), appField.text.trim(), chosen);
        }
        QQC2.Label { text: i18n("App (part of the window class, e.g. firefox)") }
        RowLayout {
            Layout.fillWidth: true
            QQC2.TextField { id: appField; Layout.fillWidth: true }
            QQC2.Button {
                text: i18n("Detect")
                icon.name: "edit-find"
                enabled: !page.detecting
                onClicked: page.detect("add")
                QQC2.ToolTip.text: i18n("Then click the window")
                QQC2.ToolTip.visible: hovered
            }
        }
        QQC2.Label {
            visible: page.detecting && page.detectFor === "add"
            text: i18n("Click the window you want the rule for.")
            color: Style.subText
        }
        QQC2.Label { text: i18n("Name of the rule (optional)") }
        QQC2.TextField { id: nameField; Layout.fillWidth: true }
        QQC2.Label { text: i18n("What should happen (more settings in the next step)") }
        ColumnLayout {
            spacing: 0
            Repeater {
                id: checks
                model: page.actions
                delegate: QQC2.CheckBox { required property var modelData; text: modelData[0] }
            }
        }
    }

    FormDialog {
        id: propertyDialog
        title: i18n("Add a setting")
        acceptText: i18n("Close")
        acceptIcon: "dialog-close"
        contentWidth: Kirigami.Units.gridUnit * 26
        onOpened: propertySearch.text = ""
        QQC2.TextField {
            id: propertySearch
            placeholderText: i18n("Search")
            Layout.fillWidth: true
        }
        QQC2.ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 20
            contentWidth: availableWidth
            ColumnLayout {
                width: parent.width
                spacing: 2
                Repeater {
                    model: page.sections
                    delegate: ColumnLayout {
                        id: sec
                        required property string modelData
                        required property int index
                        readonly property var items: page.props.filter(p => p.section === index
                            && !(p.key + "rule" in editor.r)
                            && p.label.toLowerCase().indexOf(propertySearch.text.toLowerCase()) >= 0)
                        visible: items.length > 0
                        spacing: 2
                        Layout.fillWidth: true
                        SectionLabel { text: sec.modelData }
                        Repeater {
                            model: sec.items
                            delegate: SettingCard {
                                required property var modelData
                                iconName: modelData.icon
                                title: modelData.label
                                subtitle: page.detectedValue(modelData.key) !== "" ? i18n("Detected: %1", page.detectedValue(modelData.key)) : ""
                                chevron: false
                                onClicked: { page.addProperty(editor.id, modelData); propertyDialog.close(); }
                                QQC2.Button {
                                    text: i18n("Add")
                                    icon.name: "list-add"
                                    onClicked: { page.addProperty(editor.id, modelData); propertyDialog.close(); }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    FileDialog {
        id: importPicker
        title: i18n("Import window rules")
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Window rules (*.kwinrule)"), i18n("All files (*)")]
        onAccepted: page.importRules(String(selectedFile))
    }
    FileDialog {
        id: exportPicker
        property var list: []
        title: i18n("Export window rules")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "kwinrule"
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Window rules (*.kwinrule)")]
        onAccepted: page.exportRules(String(selectedFile), list)
    }
}
