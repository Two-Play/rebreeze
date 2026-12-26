/*
    Own page "Remote desktop": let other computers see and control this
    desktop over RDP (KRdp), with everything of KDE's module: on/off and
    starting with the desktop (the systemd user service), who may sign in
    (the own account and extra users with their own password, kept in the
    wallet where KRdp reads them through QtKeychain), port, picture quality
    and the TLS certificate. Settings in krdpserverrc like the module; a
    running server restarts to pick a change up.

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
    area: "system"
    title: i18n("Remote desktop")

    readonly property string rc: "krdpserverrc"
    readonly property string unit: "app-org.kde.krdpserver.service"
    // where KRdp looks for user passwords (QtKeychain service)
    readonly property string keychain: "KRDP"
    property int tick: 0
    function get(key, fallback) {
        Sys.revision;
        return Sys.read(rc, "General", key, fallback);
    }
    function set(key, value) {
        Sys.write(rc, "General", key, value);
        restartIfRunning();
    }
    readonly property bool running: { page.tick; return Sys.run("systemctl", ["--user", "is-active", unit]).trim() === "active"; }
    readonly property bool installed: Sys.hasProgram("krdpserver")
    readonly property var users: {
        const u = get("Users", []);
        return (Array.isArray(u) ? u : String(u).split(",")).map(x => String(x).trim()).filter(x => x !== "");
    }
    readonly property bool canSignIn: get("SystemUserEnabled", false) === true || users.length > 0
    readonly property string addresses: { page.tick; return Sys.run("hostname", ["-I"]).trim().split(/\s+/).filter(a => a !== "" && a.indexOf(":") < 0).join(", "); }
    function systemctl(args) {
        Sys.run("systemctl", ["--user"].concat(args));
        page.tick++;
    }
    // a change is read when the server starts: say so, restart on request
    property bool restartNeeded: false
    function restartIfRunning() {
        if (running) restartNeeded = true;
    }
    property string walletError: ""
    Connections {
        target: NetWallet
        function onDone(ok, message) {
            page.walletError = ok ? "" : (message || i18n("The wallet could not be opened."));
            const u = page.savingUser;
            page.savingUser = null;
            if (!ok || !u) return;
            if (u.oldName !== "" && u.oldName !== u.name) NetWallet.removePassword(page.keychain, u.oldName);
            page.set("Users", u.list);
        }
    }
    // the user list changes only once the wallet has taken the password
    property var savingUser: null
    function saveUser(oldName, name, password) {
        const list = users.filter(u => u !== oldName && u !== name);
        list.push(name);
        if (password === "") {
            // only possible for the same name (a new name needs a password)
            set("Users", list);
            return;
        }
        savingUser = { oldName: oldName, name: name, list: list };
        NetWallet.setPassword(keychain, name, password);
    }
    function removeUser(name) {
        NetWallet.removePassword(keychain, name);
        set("Users", users.filter(u => u !== name));
    }

    QQC2.Label {
        visible: !page.installed
        text: i18n("KRdp is not installed.")
        color: Style.subText
    }
    Notice {
        visible: page.walletError !== ""
        type: "error"
        text: i18n("Password wallet: %1", page.walletError)
        Layout.fillWidth: true
    }
    // like the module: KRdp sends the screen only as H.264 video
    readonly property bool h264Missing: NetProbe.h264Support === 2
    Notice {
        visible: page.installed && page.h264Missing
        type: "error"
        text: i18n("Remote desktop cannot be turned on because this system cannot encode H.264 video. Install an H.264 encoder for FFmpeg (libx264 or OpenH264) or a VA-API driver that encodes H.264; your distribution explains how.")
        actionText: i18n("Check again")
        onAction: NetProbe.probeH264()
        Layout.fillWidth: true
    }
    SwitchCard {
        enabled: page.installed && page.canSignIn && (!page.h264Missing || page.running)
        iconName: "krfb"
        title: i18n("Remote desktop")
        subtitle: page.running ? i18n("On · reachable on port %1", Number(page.get("ListenPort", 3389)))
                : page.h264Missing ? i18n("Needs H.264 video encoding")
                : page.canSignIn ? i18n("Off") : i18n("Allow signing in first")
        isOn: page.running
        onSwitched: on => {
            if (on) enableAsk.open();
            else { page.systemctl(["stop", page.unit]); page.restartNeeded = false; }
        }
    }
    Notice {
        visible: page.running && page.restartNeeded
        Layout.fillWidth: true
        type: "info"
        text: i18n("The changes apply when the server starts again. People who are connected are disconnected.")
        actionText: i18n("Restart server")
        onAction: { page.systemctl(["restart", page.unit]); page.restartNeeded = false; }
    }
    ConfirmDialog {
        id: enableAsk
        title: i18n("Allow remote control of this computer?")
        text: i18n("Others who know a user name and password below can see and control your screen over the network (port %1). Addresses: %2.", Number(page.get("ListenPort", 3389)), page.addresses || i18n("none found"))
        acceptText: i18n("Turn on")
        acceptIcon: "dialog-ok"
        onAccepted: page.systemctl(["start", page.unit])
    }
    SwitchCard {
        enabled: page.installed
        iconName: "system-run"
        title: i18n("Start with the desktop")
        isOn: page.get("Autostart", false) === true
        onSwitched: on => { Sys.write(page.rc, "General", "Autostart", on); page.systemctl([on ? "enable" : "disable", page.unit]); }
    }
    SwitchCard {
        enabled: page.installed
        iconName: "video-display"
        title: i18n("Only for the remote user")
        subtitle: i18n("Turns off the screens here and gives the remote user screens of their own. Takes effect when the server starts again.")
        isOn: page.get("ExclusiveMode", false) === true
        onSwitched: on => Sys.write(page.rc, "General", "ExclusiveMode", on)
    }
    SettingCard {
        visible: page.running && page.addresses !== ""
        iconName: "network-connect"
        title: i18n("Connect to")
        subtitle: page.addresses.split(", ").map(a => a + ":" + Number(page.get("ListenPort", 3389))).join(", ")
        chevron: false
        QQC2.Button {
            text: i18n("Restart server")
            icon.name: "view-refresh"
            onClicked: { page.systemctl(["restart", page.unit]); page.restartNeeded = false; }
        }
    }

    SectionLabel { text: i18n("Who may sign in") }
    SwitchCard {
        iconName: "im-user"
        title: i18n("Sign in with your own account")
        subtitle: i18n("Your user name and password on this computer")
        isOn: page.get("SystemUserEnabled", false) === true
        onSwitched: on => page.set("SystemUserEnabled", on)
    }
    Repeater {
        model: page.users
        delegate: SettingCard {
            required property string modelData
            iconName: "user"
            title: modelData
            subtitle: i18n("Own password")
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    text: i18n("Change…")
                    icon.name: "document-edit"
                    onClicked: userDialog.edit(modelData)
                }
                QQC2.ToolButton {
                    icon.name: "edit-delete"
                    onClicked: page.ask(i18n("Remove this user?"), i18n("%1 can no longer sign in with remote control.", modelData), () => page.removeUser(modelData))
                    QQC2.ToolTip.text: i18n("Remove")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }
    SettingCard {
        iconName: "list-add-user"
        title: i18n("Add a user")
        subtitle: i18n("A name and password only for remote desktop")
        onClicked: userDialog.edit("")
    }
    FormDialog {
        id: userDialog
        property string oldName: ""
        title: oldName === "" ? i18n("Add a user") : i18n("Change user")
        acceptText: i18n("Save")
        acceptEnabled: nameField.text.trim() !== "" && (oldName !== "" || passField.text !== "")
                       && (oldName === nameField.text.trim() || passField.text !== "")
                       && passField.text === repeatField.text
                       && (nameField.text.trim() === oldName || page.users.indexOf(nameField.text.trim()) < 0)
        function edit(name) {
            oldName = name;
            nameField.text = name;
            passField.text = "";
            repeatField.text = "";
            open();
        }
        onAccepted: page.saveUser(oldName, nameField.text.trim(), passField.text)
        QQC2.Label { text: i18n("User name") }
        QQC2.TextField {
            id: nameField
            Layout.fillWidth: true
            Accessible.name: i18n("User name")
        }
        QQC2.Label { text: userDialog.oldName === "" ? i18n("Password") : i18n("New password (empty: keep it; a new name needs one)") }
        Kirigami.PasswordField {
            id: passField
            Layout.fillWidth: true
            Accessible.name: i18n("Password")
        }
        QQC2.Label { text: i18n("Repeat the password") }
        Kirigami.PasswordField {
            id: repeatField
            Layout.fillWidth: true
            Accessible.name: i18n("Repeat the password")
        }
    }

    SectionLabel { text: i18n("Connection") }
    SettingCard {
        iconName: "network-connect"
        title: i18n("Port")
        chevron: false
        QQC2.SpinBox {
            wheelEnabled: false
            from: 1024
            to: 65535
            editable: true
            textFromValue: (v, l) => String(v)
            valueFromText: (t, l) => Number(t)
            value: Number(page.get("ListenPort", 3389))
            onValueModified: page.set("ListenPort", value)
            Accessible.name: i18n("Port")
        }
    }
    ExpanderCard {
        iconName: "video-display"
        title: i18n("Adapt the picture quality to the connection")
        subtitle: page.get("AdaptiveQuality", true) === true ? i18n("On") : i18n("Fixed quality: %1", Number(page.get("Quality", 75)))
        switchable: true
        isOn: page.get("AdaptiveQuality", true) === true
        onSwitched: on => page.set("AdaptiveQuality", on)
        SliderCard {
            enabled: page.get("AdaptiveQuality", true) !== true
            title: i18n("Quality")
            from: 0
            to: 100
            stepSize: 5
            value: Number(page.get("Quality", 75))
            valueText: String(Math.round(value))
            fromText: i18n("Faster")
            toText: i18n("Sharper")
            onChanged: val => page.set("Quality", Math.round(val))
        }
    }

    SectionLabel { text: i18n("Security") }
    ExpanderCard {
        iconName: "security-high"
        title: i18n("Create the certificate by itself")
        subtitle: i18n("Off: use your own certificate and key")
        switchable: true
        isOn: page.get("AutogenerateCertificates", true) === true
        expanded: !isOn
        onSwitched: on => page.set("AutogenerateCertificates", on)
        PathCard {
            enabled: page.get("AutogenerateCertificates", true) !== true
            title: i18n("Certificate")
            folder: false
            nameFilters: [i18n("Certificates (*.crt *.pem)"), i18n("All files (*)")]
            path: String(page.get("Certificate", ""))
            onPicked: p => page.set("Certificate", p)
        }
        PathCard {
            enabled: page.get("AutogenerateCertificates", true) !== true
            title: i18n("Certificate key")
            folder: false
            nameFilters: [i18n("Keys (*.key *.pem)"), i18n("All files (*)")]
            path: String(page.get("CertificateKey", ""))
            onPicked: p => page.set("CertificateKey", p)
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
