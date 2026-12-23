/*
    The sandbox of one Flatpak app (what `flatpak info --show-permissions`
    lists, and what KDE's "Flatpak Settings" of an app change): network,
    sockets, devices, features, files and folders, D-Bus names and
    environment variables. Every row shows what is in effect (what the app
    asks for, changed by the system's and your overrides); a change is
    written to your override file, and a row can go back to what the app
    asks for. See AppsPermissions.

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
    property string appId
    spacing: 4
    Layout.fillWidth: true

    readonly property var perm: { AppsPermissions.revision; return appId !== "" ? AppsPermissions.flatpak(appId) : null; }
    // the layers in the order Flatpak applies them
    readonly property var layers: perm ? [perm.base, perm.system, perm.global, perm.override] : []

    // whether an entry of a [Context] list is in effect
    function effective(key, item) {
        let on = false;
        for (const l of layers) {
            const list = l[key] || [];
            if (list.indexOf(item) >= 0) on = true;
            if (list.indexOf("!" + item) >= 0) on = false;
        }
        return on;
    }
    function changed(key, item) {
        const list = perm ? (perm.override[key] || []) : [];
        return list.indexOf(item) >= 0 || list.indexOf("!" + item) >= 0;
    }
    function fsPath(e) {
        return e.replace(/^!/, "").replace(/:(ro|rw|create)$/, "");
    }
    function fsMode(e) {
        if (e.startsWith("!")) return "deny";
        const m = e.match(/:(ro|rw|create)$/);
        return m ? m[1] : "rw";
    }
    // file system entries in effect: [{path, mode, changed}]
    readonly property var filesystems: {
        const map = {};
        const order = [];
        for (const l of layers) {
            for (const e of (l.filesystems || [])) {
                const p = fsPath(e);
                if (order.indexOf(p) < 0) order.push(p);
                map[p] = fsMode(e);
            }
        }
        const own = perm ? (perm.override.filesystems || []).map(fsPath) : [];
        return order.map(p => ({ path: p, mode: map[p], changed: own.indexOf(p) >= 0 }));
    }
    // a map of names (bus policies, environment) in effect: [{name, value, changed}]
    function merged(key) {
        const map = {};
        for (const l of layers) for (const n in (l[key] || {})) map[n] = l[key][n];
        const own = perm ? Object.keys(perm.override[key] || {}) : [];
        return Object.keys(map).sort().map(n => ({ name: n, value: map[n], changed: own.indexOf(n) >= 0 }));
    }
    readonly property bool anyChange: {
        if (!perm) return false;
        const o = perm.override;
        return ["shared", "sockets", "devices", "features", "filesystems", "persistent"].some(k => (o[k] || []).length > 0)
            || Object.keys(o.session || {}).length > 0 || Object.keys(o.system || {}).length > 0 || Object.keys(o.environment || {}).length > 0;
    }

    // [key, [[item, title, subtitle]]]
    readonly property var groups: [
        [i18n("Network and communication"), "shared", [
            ["network", i18n("Network"), i18n("Use the internet and the local network")],
            ["ipc", i18n("Shared memory with other programs"), i18n("Needed by many X11 apps")]]],
        [i18n("Display and sound"), "sockets", [
            ["wayland", i18n("Wayland windows"), ""],
            ["x11", i18n("X11 windows"), i18n("Old programs; can see other X11 windows")],
            ["fallback-x11", i18n("X11 only without Wayland"), ""],
            ["inherit-wayland-socket", i18n("Use the Wayland connection it was started with"), ""],
            ["pulseaudio", i18n("Sound"), i18n("Play and record sound")],
            ["cups", i18n("Printing"), ""],
            ["pcsc", i18n("Smart cards"), ""],
            ["ssh-auth", i18n("SSH keys"), i18n("Use the SSH agent")],
            ["gpg-agent", i18n("GPG keys"), i18n("Use the GPG agent")],
            ["session-bus", i18n("All of the session bus"), i18n("Talk to every program of your session")],
            ["system-bus", i18n("All of the system bus"), i18n("Talk to every system service")]]],
        [i18n("Devices"), "devices", [
            ["dri", i18n("Graphics acceleration"), ""],
            ["input", i18n("Input devices"), i18n("Game controllers and other input devices")],
            ["usb", i18n("USB devices"), ""],
            ["kvm", i18n("Virtualisation"), ""],
            ["shm", i18n("Shared memory folder"), "/dev/shm"],
            ["all", i18n("All devices"), i18n("For example webcams")]]],
        [i18n("Features"), "features", [
            ["bluetooth", i18n("Bluetooth"), ""],
            ["devel", i18n("Development tools"), i18n("Allows debugging other programs")],
            ["multiarch", i18n("Programs for other processors"), i18n("For example 32-bit programs")],
            ["canbus", i18n("CAN bus"), ""],
            ["per-app-dev-shm", i18n("Own shared memory folder"), ""]]]
    ]
    readonly property var fsNames: ({
        "host": i18n("All files"), "host-os": i18n("System programs and libraries"), "host-etc": i18n("System configuration"),
        "home": i18n("Home folder"), "xdg-desktop": i18n("Desktop"), "xdg-documents": i18n("Documents"), "xdg-download": i18n("Downloads"),
        "xdg-music": i18n("Music"), "xdg-pictures": i18n("Pictures"), "xdg-videos": i18n("Videos"), "xdg-templates": i18n("Templates"),
        "xdg-public-share": i18n("Public"), "xdg-config": i18n("Configuration of apps"), "xdg-cache": i18n("Cache of apps"), "xdg-data": i18n("Data of apps"),
        "xdg-run": i18n("Runtime files"), "/tmp": i18n("Temporary files")
    })
    readonly property var fsModes: [
        { value: "rw", text: i18n("Read and write") }, { value: "ro", text: i18n("Read only") },
        { value: "create", text: i18n("Read, write, create") }, { value: "deny", text: i18n("No access") }
    ]
    readonly property var busPolicies: [
        { value: "talk", text: i18n("Talk") }, { value: "own", text: i18n("Own") }, { value: "see", text: i18n("See") }, { value: "none", text: i18n("None") }
    ]

    component ResetButton: QQC2.ToolButton {
        icon.name: "edit-undo"
        QQC2.ToolTip.text: i18n("As the app asks")
        QQC2.ToolTip.visible: hovered
        Accessible.name: QQC2.ToolTip.text
    }

    Notice {
        visible: root.anyChange
        text: i18n("Some permissions differ from what the app asks for.")
        actionText: i18n("Undo all")
        onAction: root.ask(i18n("Undo all changes?"), i18n("All permissions go back to what the app asks for."), () => AppsPermissions.resetFlatpak(root.appId))
    }

    Repeater {
        model: root.groups
        delegate: ColumnLayout {
            id: group
            required property var modelData
            spacing: 4
            Layout.fillWidth: true
            SectionLabel { text: group.modelData[0] }
            Repeater {
                model: group.modelData[2]
                delegate: SettingCard {
                    id: item
                    required property var modelData
                    readonly property bool on: root.effective(group.modelData[1], modelData[0])
                    readonly property bool own: root.changed(group.modelData[1], modelData[0])
                    title: modelData[1]
                    subtitle: (modelData[2] ? modelData[2] + "  ·  " : "") + modelData[0] + (own ? "  ·  " + i18n("changed by you") : "")
                    chevron: false
                    onClicked: AppsPermissions.setContext(root.appId, group.modelData[1], modelData[0], on ? 0 : 1)
                    RowLayout {
                        ResetButton {
                            visible: item.own
                            onClicked: AppsPermissions.setContext(root.appId, group.modelData[1], item.modelData[0], -1)
                        }
                        QQC2.Switch {
                            checked: item.on
                            onToggled: AppsPermissions.setContext(root.appId, group.modelData[1], item.modelData[0], checked ? 1 : 0)
                            Accessible.name: item.title
                        }
                    }
                }
            }
        }
    }

    // ---- Files -----------------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        SectionLabel { text: i18n("Files and folders"); Layout.fillWidth: true }
        QQC2.Button {
            text: i18n("Add…")
            icon.name: "list-add"
            flat: true
            onClicked: { addDialog.kind = "fs"; addDialog.open(); }
        }
    }
    QQC2.Label {
        visible: root.filesystems.length === 0
        text: i18n("No access to your files except what you open through a file dialog.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }
    Repeater {
        model: root.filesystems
        delegate: SettingCard {
            id: fsRow
            required property var modelData
            iconName: "folder"
            title: root.fsNames[modelData.path.split("/")[0]] ? root.fsNames[modelData.path.split("/")[0]] + (modelData.path.indexOf("/") > 0 ? " " + modelData.path.slice(modelData.path.indexOf("/")) : "") : modelData.path
            subtitle: modelData.path + (modelData.changed ? "  ·  " + i18n("changed by you") : "")
            chevron: false
            RowLayout {
                ResetButton {
                    visible: fsRow.modelData.changed
                    onClicked: AppsPermissions.setFilesystem(root.appId, fsRow.modelData.path, "")
                }
                QQC2.ComboBox {
                    wheelEnabled: false
                    implicitWidth: Kirigami.Units.gridUnit * 10
                    model: root.fsModes
                    textRole: "text"
                    valueRole: "value"
                    currentIndex: root.fsModes.findIndex(m => m.value === fsRow.modelData.mode)
                    onActivated: index => AppsPermissions.setFilesystem(root.appId, fsRow.modelData.path, root.fsModes[index].value)
                    Accessible.name: fsRow.title
                }
            }
        }
    }

    // ---- D-Bus -----------------------------------------------------------
    Repeater {
        model: [[false, i18n("Session bus names")], [true, i18n("System bus names")]]
        delegate: ColumnLayout {
            id: bus
            required property var modelData
            readonly property var names: root.merged(modelData[0] ? "system" : "session")
            spacing: 4
            Layout.fillWidth: true
            RowLayout {
                Layout.fillWidth: true
                SectionLabel { text: bus.modelData[1]; Layout.fillWidth: true }
                QQC2.Button {
                    text: i18n("Add…")
                    icon.name: "list-add"
                    flat: true
                    onClicked: { addDialog.kind = bus.modelData[0] ? "system" : "session"; addDialog.open(); }
                }
            }
            Repeater {
                model: bus.names
                delegate: SettingCard {
                    id: busRow
                    required property var modelData
                    iconName: "network-connect"
                    title: modelData.name
                    subtitle: modelData.changed ? i18n("changed by you") : ""
                    chevron: false
                    RowLayout {
                        ResetButton {
                            visible: busRow.modelData.changed
                            onClicked: AppsPermissions.setBus(root.appId, bus.modelData[0], busRow.modelData.name, "")
                        }
                        QQC2.ComboBox {
                            wheelEnabled: false
                            implicitWidth: Kirigami.Units.gridUnit * 7
                            model: root.busPolicies
                            textRole: "text"
                            valueRole: "value"
                            currentIndex: root.busPolicies.findIndex(p => p.value === busRow.modelData.value)
                            onActivated: index => AppsPermissions.setBus(root.appId, bus.modelData[0], busRow.modelData.name, root.busPolicies[index].value)
                            Accessible.name: busRow.title
                        }
                    }
                }
            }
        }
    }

    // ---- Environment -----------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        SectionLabel { text: i18n("Environment variables"); Layout.fillWidth: true }
        QQC2.Button {
            text: i18n("Add…")
            icon.name: "list-add"
            flat: true
            onClicked: { addDialog.kind = "env"; addDialog.open(); }
        }
    }
    Repeater {
        model: root.merged("environment")
        delegate: TextCard {
            id: envRow
            required property var modelData
            iconName: "code-variable"
            title: modelData.name
            subtitle: modelData.changed ? i18n("changed by you") : ""
            text: modelData.value
            fieldWidth: Kirigami.Units.gridUnit * 14
            onAccepted: t => AppsPermissions.setEnvironment(root.appId, modelData.name, t)
        }
    }

    FormDialog {
        id: addDialog
        // "fs", "session", "system" or "env"
        property string kind: "fs"
        title: kind === "fs" ? i18n("Add a file or folder") : kind === "env" ? i18n("Add an environment variable")
             : kind === "system" ? i18n("Add a system bus name") : i18n("Add a session bus name")
        acceptText: i18n("Add")
        acceptEnabled: first.text.trim() !== ""
        onAboutToShow: { first.text = ""; second.text = ""; choice.currentIndex = 0; first.forceActiveFocus(); }
        onAccepted: {
            const t = first.text.trim();
            if (kind === "fs") AppsPermissions.setFilesystem(root.appId, t, root.fsModes[choice.currentIndex].value);
            else if (kind === "env") AppsPermissions.setEnvironment(root.appId, t, second.text);
            else AppsPermissions.setBus(root.appId, kind === "system", t, root.busPolicies[choice.currentIndex].value);
        }
        QQC2.Label {
            text: addDialog.kind === "fs" ? i18n("A path (~/Games, /media) or a name like home, host or xdg-download")
                : addDialog.kind === "env" ? i18n("Name") : i18n("Bus name, for example org.kde.StatusNotifierWatcher")
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        QQC2.TextField { id: first; Layout.fillWidth: true }
        QQC2.Label { visible: addDialog.kind === "env"; text: i18n("Value") }
        QQC2.TextField { id: second; visible: addDialog.kind === "env"; Layout.fillWidth: true }
        QQC2.ComboBox {
            id: choice
            visible: addDialog.kind !== "env"
            Layout.fillWidth: true
            model: addDialog.kind === "fs" ? root.fsModes : root.busPolicies
            textRole: "text"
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
