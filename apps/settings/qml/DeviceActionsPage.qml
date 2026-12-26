/*
    Own page "Device actions": what is offered when a device is plugged in
    ("Open with File Manager", "Import photos", …), like KDE's device
    actions module: the list of actions, adding, changing (name, icon,
    command and which devices it is for) and removing own ones; a changed
    system action is kept as an own copy and can be reset. Which devices
    an action is for is a Solid predicate; simple ones (conditions joined
    with "and" or "or") are edited as a list, all of them as text.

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
    title: i18n("Device actions")

    readonly property var actions: { NetDevices.revision; return NetDevices.actions(); }
    readonly property var types: NetDevices.deviceTypes()
    // "" = the list; "edit" = one action (editId/editAction)
    property string level: ""
    property string editId: ""
    property string editAction: ""
    readonly property var current: actions.find(a => a.id === editId && a.action === editAction) || null
    trail: level === "edit" && current ? [current.name] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: contentItem.contentY = 0
    function edit(id, action) {
        editId = id;
        editAction = action;
        level = "edit";
    }
    function save(values) { NetDevices.saveAction(editId, editAction, values); }

    // ---- Solid predicates ------------------------------------------------
    function tokenize(text) {
        const out = [];
        const re = /\s*(\[|\]|==|!=|&|'(?:[^'\\]|\\.)*'|[^\s\[\]&=!']+)/g;
        let m;
        while ((m = re.exec(text)) !== null) out.push(m[1]);
        return out;
    }
    // a tree: {op, items} or {is: type} or {type, prop, cmp, value}
    function parse(text) {
        const t = tokenize(text);
        let i = 0;
        function expr() {
            const tok = t[i++];
            if (tok === "[") {
                const left = expr();
                const op = t[i++];
                const right = expr();
                if (t[i++] !== "]" || (op !== "AND" && op !== "OR")) throw "syntax";
                return { op: op, items: [left, right] };
            }
            if (tok === "IS") return { is: t[i++] };
            const dot = tok ? tok.indexOf(".") : -1;
            if (dot < 0) throw "syntax";
            const cmp = t[i++];
            if (cmp !== "==" && cmp !== "!=" && cmp !== "&") throw "syntax";
            return { type: tok.slice(0, dot), prop: tok.slice(dot + 1), cmp: cmp, value: t[i++] };
        }
        try {
            const tree = expr();
            return i === t.length ? tree : null;
        } catch (e) {
            return null;
        }
    }
    // the tree as a flat list of conditions with one joining word, or null
    function simple(text) {
        const tree = parse(text);
        if (!tree) return null;
        let op = "";
        const out = [];
        function walk(n) {
            if (n.op) {
                if (op !== "" && op !== n.op) return false;
                op = n.op;
                return n.items.every(walk);
            }
            out.push(n);
            return true;
        }
        return walk(tree) ? { op: op || "AND", items: out } : null;
    }
    function atomText(a) {
        if (a.is !== undefined) return "IS " + a.is;
        let v = String(a.value === undefined ? "" : a.value);
        if (!/^'.*'$/.test(v) && !/^(true|false|-?\d+(\.\d+)?)$/.test(v)) v = "'" + v.replace(/'/g, "\\'") + "'";
        return a.type + "." + a.prop + " " + a.cmp + " " + v;
    }
    function compose(op, items) {
        if (items.length === 0) return "";
        if (items.length === 1) return atomText(items[0]);
        return "[ " + atomText(items[0]) + " " + op + " " + compose(op, items.slice(1)) + " ]";
    }
    function propsOf(type) {
        const t = types.find(x => x.type === type);
        return t ? t.props : [];
    }
    readonly property var parsed: current ? simple(current.predicate) : null
    function setConditions(op, items) { save({ predicate: compose(op, items) }); }
    // readable form of a condition, for the list
    function describe(text) {
        const s = simple(text);
        if (!s) return text;
        return s.items.map(a => a.is !== undefined ? i18n("is %1", a.is) : a.type + "." + a.prop + " " + a.cmp + " " + a.value)
                .join(s.op === "AND" ? i18n(" and ") : i18n(" or "));
    }

    // ---- The list ------------------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            text: i18n("Offered in the device notifier when a device is plugged in.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Add an action")
            onClicked: addDialog.open()
        }
        SectionLabel { text: i18n("Actions") }
        Repeater {
            model: page.actions
            delegate: SettingCard {
                required property var modelData
                iconName: modelData.icon || "system-run"
                maskIcon: false
                title: modelData.name
                subtitle: page.describe(modelData.predicate)
                onClicked: page.edit(modelData.id, modelData.action)
            }
        }
    }
    FormDialog {
        id: addDialog
        title: i18n("Add an action")
        acceptText: i18n("Add")
        acceptIcon: "list-add"
        acceptEnabled: addName.text.trim() !== "" && addCommand.text.trim() !== ""
        onOpened: { addName.text = ""; addCommand.text = ""; addName.forceActiveFocus(); }
        onAccepted: {
            const id = NetDevices.addAction({ name: addName.text.trim(), exec: addCommand.text.trim(), icon: "system-run",
                                              predicate: "[ IS StorageAccess AND StorageVolume.ignored == false ]" });
            page.edit(id, "open");
        }
        QQC2.Label { text: i18n("Name") }
        QQC2.TextField { id: addName; Layout.fillWidth: true; Accessible.name: i18n("Name") }
        QQC2.Label { text: i18n("Command") }
        QQC2.TextField {
            id: addCommand
            Layout.fillWidth: true
            placeholderText: "dolphin %f"
            Accessible.name: i18n("Command")
        }
        QQC2.Label {
            text: i18n("%f is the folder of the device, %d its device file, %i its ID.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }

    // ---- One action ------------------------------------------------------
    ColumnLayout {
        visible: page.level === "edit" && page.current !== null
        spacing: 4
        Layout.fillWidth: true

        SettingCard {
            iconName: page.current ? (page.current.icon || "system-run") : ""
            maskIcon: false
            title: page.current ? page.current.name : ""
            subtitle: !page.current ? "" : page.current.local && page.current.system ? i18n("Changed system action")
                    : page.current.local ? i18n("Own action") : i18n("System action")
            chevron: false
            QQC2.Button {
                visible: page.current !== null && page.current.local
                text: page.current && page.current.system ? i18n("Reset") : i18n("Remove")
                icon.name: page.current && page.current.system ? "edit-undo" : "edit-delete"
                onClicked: {
                    const wasSystem = page.current.system;
                    const id = page.editId;
                    page.ask(wasSystem ? i18n("Reset this action?") : i18n("Remove this action?"), page.current.name,
                             () => { NetDevices.removeAction(id); if (!wasSystem) page.level = ""; });
                }
            }
        }
        SectionLabel { text: i18n("Action") }
        TextCard {
            iconName: "edit-rename"
            title: i18n("Name")
            text: page.current ? page.current.name : ""
            onAccepted: t => { if (t.trim() !== "") page.save({ name: t.trim() }); }
        }
        TextCard {
            iconName: page.current && page.current.icon ? page.current.icon : "image-missing"
            title: i18n("Icon")
            subtitle: i18n("Name of an icon of the theme")
            text: page.current ? page.current.icon : ""
            onAccepted: t => page.save({ icon: t.trim() })
        }
        TextCard {
            iconName: "utilities-terminal"
            title: i18n("Command")
            subtitle: i18n("%f folder, %d device file, %i device ID")
            fieldWidth: Kirigami.Units.gridUnit * 18
            text: page.current ? page.current.exec : ""
            onAccepted: t => { if (t.trim() !== "") page.save({ exec: t.trim() }); }
        }

        SectionLabel { text: i18n("For these devices") }
        QQC2.Label {
            visible: page.parsed === null
            text: i18n("This condition is too complex for the list; change it as text below.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        ComboCard {
            visible: page.parsed !== null && page.parsed.items.length > 1
            iconName: "view-filter"
            title: i18n("Conditions")
            model: [{ value: "AND", text: i18n("All must apply") }, { value: "OR", text: i18n("One is enough") }]
            value: page.parsed ? page.parsed.op : "AND"
            onActivated: val => { if (page.parsed) page.setConditions(val, page.parsed.items); }
        }
        Repeater {
            model: page.parsed ? page.parsed.items : []
            delegate: SettingCard {
                id: cond
                required property var modelData
                required property int index
                readonly property bool isType: modelData.is !== undefined
                readonly property string devType: isType ? modelData.is : modelData.type
                title: i18n("Condition %1", index + 1)
                chevron: false
                function change(values) {
                    const items = page.parsed.items.slice();
                    items[cond.index] = values;
                    page.setConditions(page.parsed.op, items);
                }
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.ComboBox {
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                        model: page.types.map(t => t.type)
                        currentIndex: model.indexOf(cond.devType)
                        onActivated: i => cond.change(cond.isType ? { is: model[i] }
                                                     : { type: model[i], prop: (page.propsOf(model[i])[0] || {}).id || "", cmp: "==", value: cond.modelData.value })
                        Accessible.name: i18n("Device kind")
                    }
                    QQC2.ComboBox {
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                        textRole: "name"
                        valueRole: "id"
                        model: [{ id: "", name: i18n("is this kind") }].concat(page.propsOf(cond.devType))
                        currentIndex: cond.isType ? 0 : Math.max(0, model.findIndex(p => p.id === cond.modelData.prop))
                        onActivated: i => cond.change(i === 0 ? { is: cond.devType }
                                                     : { type: cond.devType, prop: model[i].id, cmp: cond.isType ? "==" : cond.modelData.cmp, value: cond.isType ? "''" : cond.modelData.value })
                        Accessible.name: i18n("Property")
                    }
                    QQC2.ComboBox {
                        visible: !cond.isType
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 6
                        textRole: "text"
                        valueRole: "value"
                        model: [{ value: "==", text: i18n("equals") }, { value: "!=", text: i18n("differs from") }, { value: "&", text: i18n("contains") }]
                        currentIndex: Math.max(0, model.findIndex(c => c.value === cond.modelData.cmp))
                        onActivated: i => cond.change(Object.assign({}, cond.modelData, { cmp: model[i].value }))
                        Accessible.name: i18n("Comparison")
                    }
                    QQC2.TextField {
                        visible: !cond.isType
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 7
                        text: String(cond.modelData.value || "").replace(/^'(.*)'$/, "$1")
                        onEditingFinished: if (text !== String(cond.modelData.value || "").replace(/^'(.*)'$/, "$1")) cond.change(Object.assign({}, cond.modelData, { value: text }))
                        Accessible.name: i18n("Value")
                    }
                    QQC2.ToolButton {
                        enabled: page.parsed.items.length > 1
                        icon.name: "list-remove"
                        onClicked: {
                            const items = page.parsed.items.slice();
                            items.splice(cond.index, 1);
                            page.setConditions(page.parsed.op, items);
                        }
                        QQC2.ToolTip.text: i18n("Remove")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                }
            }
        }
        SettingCard {
            visible: page.parsed !== null
            iconName: "list-add"
            title: i18n("Add a condition")
            onClicked: if (page.parsed) page.setConditions(page.parsed.op, page.parsed.items.concat([{ type: "StorageVolume", prop: "ignored", cmp: "==", value: "false" }]))
        }
        ExpanderCard {
            iconName: "code-context"
            title: i18n("Condition as text")
            subtitle: i18n("Solid predicate, for example [ IS StorageVolume AND StorageVolume.usage == 'FileSystem' ]")
            expanded: page.parsed === null
            SettingCard {
                title: i18n("Predicate")
                chevron: false
                QQC2.TextField {
                    id: rawField
                    width: Kirigami.Units.gridUnit * 22
                    text: page.current ? page.current.predicate : ""
                    color: page.parse(text) ? Kirigami.Theme.textColor : Style.negative
                    onEditingFinished: if (page.parse(text) && text !== page.current.predicate) page.save({ predicate: text.trim() })
                    Accessible.name: i18n("Predicate")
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
