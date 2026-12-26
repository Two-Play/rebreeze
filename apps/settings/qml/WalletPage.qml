/*
    Own page "Password wallet" (replaces KDE's "KDE Wallet" module):
    whether apps may keep passwords in the wallet, when it closes again,
    which wallet is used for what, the wallet manager in the tray, the
    Secret Service for other apps and which app may open which wallet
    without asking. kwalletrc like the KDE module; kwalletd re-reads it
    through its "reconfigure" call. New wallets and new passwords are
    asked for by the wallet service itself.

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
    area: "accounts"
    title: i18n("Password wallet")

    readonly property string kw: "org.kde.kwalletd6"
    readonly property string kwPath: "/modules/kwalletd6"
    function get(key, fallback) {
        Sys.revision;
        return Sys.read("kwalletrc", "Wallet", key, fallback);
    }
    function reload() {
        Sys.callAsync("session", kw, kwPath, "org.kde.KWallet", "reconfigure");
    }
    function set(key, value) {
        Sys.write("kwalletrc", "Wallet", key, value);
        reload();
    }
    readonly property bool enabled_: get("Enabled", true) === true
    readonly property bool closeIdle: get("Close When Idle", false) === true
    readonly property bool oneWallet: get("Use One Wallet", true) === true
    property int tick: 0
    // ask again a moment after creating a wallet (kwalletd shows its dialog)
    Timer { id: later; interval: 3000; repeat: true; property int left: 0; onTriggered: { page.tick++; if (--left <= 0) stop(); } }
    // kwalletd's wallets and which are open, asked without waiting (kwalletd
    // may have to start first): when the page opens and at each tick
    property var walletList: []
    property var openWallets: []
    function readWallets() {
        Sys.callThen(page, "session", kw, kwPath, "org.kde.KWallet", "wallets", [], list => {
            page.walletList = Array.isArray(list) ? list : [];
            for (const w of page.walletList) {
                Sys.callThen(page, "session", kw, kwPath, "org.kde.KWallet", "isOpen", [w], open => {
                    const others = page.openWallets.filter(o => o !== w);
                    page.openWallets = open === true ? others.concat([w]) : others;
                });
            }
        });
    }
    onTickChanged: readWallets()
    Component.onCompleted: readWallets()
    readonly property var wallets: {
        const out = walletList.slice();
        for (const w of [String(get("Default Wallet", "kdewallet")), String(get("Local Wallet", "localwallet"))])
            if (out.indexOf(w) < 0) out.push(w);
        return out;
    }
    // apps with a fixed answer: [{wallet, app, allow}]
    readonly property var access: {
        Sys.revision;
        const out = [];
        for (const [group, allow] of [["Auto Allow", true], ["Auto Deny", false]]) {
            for (const w of wallets) {
                const v = Sys.read("kwalletrc", group, w, "");
                for (const app of String(v).split(",").map(s => s.trim()).filter(s => s !== ""))
                    out.push({ wallet: w, app: app, allow: allow });
            }
        }
        return out;
    }
    function listOf(group, wallet) {
        return String(Sys.read("kwalletrc", group, wallet, "")).split(",").map(s => s.trim()).filter(s => s !== "");
    }
    function setAccess(wallet, app, mode) {
        // mode: "allow", "deny" or "" (ask)
        for (const [group, m] of [["Auto Allow", "allow"], ["Auto Deny", "deny"]]) {
            let list = listOf(group, wallet).filter(a => a !== app);
            if (m === mode) list.push(app);
            if (list.length > 0) Sys.write("kwalletrc", group, wallet, list.join(","));
            else Sys.reset("kwalletrc", group, wallet);
        }
        reload();
    }
    // a new wallet becomes the default only when it exists (kwalletd creates
    // it when its password is set); a cancelled password leaves the old default
    property string wantWallet: ""
    property bool wantLocal: false
    onWalletsChanged: {
        if (wantWallet !== "" && wallets.indexOf(wantWallet) >= 0) {
            set(wantLocal ? "Local Wallet" : "Default Wallet", wantWallet);
            wantWallet = "";
        }
    }
    function newWallet(name, local) {
        wantWallet = name;
        wantLocal = local;
        // opening a wallet that does not exist makes kwalletd create it and
        // ask for its password
        Sys.callAsync("session", kw, kwPath, "org.kde.KWallet", "openAsync", [name, 0, "rebreeze-settings", false]);
        later.left = 10;
        later.restart();
    }

    QQC2.Label {
        text: i18n("The wallet keeps the passwords of Wi-Fi networks, online accounts and apps encrypted.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    SwitchCard {
        iconName: "wallet-open"
        title: i18n("Use the password wallet")
        subtitle: i18n("When off, apps ask for passwords every time")
        isOn: page.enabled_
        onSwitched: on => page.set("Enabled", on)
    }
    SwitchCard {
        enabled: page.enabled_
        iconName: "object-locked"
        title: i18n("Offer passwords to other apps")
        subtitle: i18n("Through the Secret Service, used by many non-KDE apps")
        isOn: { Sys.revision; return Sys.read("kwalletrc", "org.freedesktop.secrets", "apiEnabled", true) === true; }
        onSwitched: on => { Sys.write("kwalletrc", "org.freedesktop.secrets", "apiEnabled", on); page.reload(); }
    }

    // ---- Closing -----------------------------------------------------------
    SectionLabel { text: i18n("Close the wallet") }
    QQC2.Label {
        text: i18n("A closed wallet asks for its password again. It is best to close it when it is not used.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }
    ExpanderCard {
        enabled: page.enabled_
        iconName: "wallet-closed"
        title: i18n("When it is not used for a while")
        subtitle: page.closeIdle ? i18np("After 1 minute", "After %1 minutes", Number(page.get("Idle Timeout", 10))) : i18n("Off")
        switchable: true
        isOn: page.closeIdle
        expanded: page.closeIdle
        onSwitched: on => { page.set("Close When Idle", on); expanded = on; }
        SpinCard {
            enabled: page.closeIdle
            title: i18n("Close after")
            from: 1
            to: 999
            value: Number(page.get("Idle Timeout", 10))
            suffix: " " + i18n("min")
            onChanged: v => page.set("Idle Timeout", v)
        }
    }
    SwitchCard {
        enabled: page.enabled_
        iconName: "system-lock-screen"
        title: i18n("When the screen locks")
        isOn: page.get("Close on Screensaver", false) === true
        onSwitched: on => page.set("Close on Screensaver", on)
    }
    SwitchCard {
        enabled: page.enabled_
        iconName: "application-exit"
        title: i18n("When the last app stops using it")
        isOn: page.get("Leave Open", true) !== true
        onSwitched: on => page.set("Leave Open", !on)
    }

    // ---- Wallets ------------------------------------------------------------
    SectionLabel { text: i18n("Wallets") }
    SettingCard {
        enabled: page.enabled_
        iconName: "wallet-open"
        title: i18n("Wallet for passwords")
        subtitle: i18n("Used by apps unless they choose another")
        chevron: false
        RowLayout {
            QQC2.ComboBox {
                wheelEnabled: false
                implicitWidth: Kirigami.Units.gridUnit * 10
                model: page.wallets
                currentIndex: page.wallets.indexOf(String(page.get("Default Wallet", "kdewallet")))
                onActivated: index => page.set("Default Wallet", page.wallets[index])
                Accessible.name: i18n("Wallet for passwords")
            }
            QQC2.Button {
                text: i18n("New…")
                onClicked: { newDialog.local = false; newDialog.open(); }
            }
        }
    }
    ExpanderCard {
        enabled: page.enabled_
        iconName: "computer"
        title: i18n("Own wallet for passwords on this computer")
        subtitle: page.oneWallet ? i18n("Off: one wallet for everything") : String(page.get("Local Wallet", "localwallet"))
        switchable: true
        isOn: !page.oneWallet
        expanded: !page.oneWallet
        onSwitched: on => { page.set("Use One Wallet", !on); expanded = on; }
        SettingCard {
            enabled: !page.oneWallet
            title: i18n("Wallet for local passwords")
            chevron: false
            RowLayout {
                QQC2.ComboBox {
                    wheelEnabled: false
                    implicitWidth: Kirigami.Units.gridUnit * 10
                    model: page.wallets
                    currentIndex: page.wallets.indexOf(String(page.get("Local Wallet", "localwallet")))
                    onActivated: index => page.set("Local Wallet", page.wallets[index])
                    Accessible.name: i18n("Wallet for local passwords")
                }
                QQC2.Button {
                    text: i18n("New…")
                    onClicked: { newDialog.local = true; newDialog.open(); }
                }
            }
        }
    }
    Repeater {
        model: page.wallets
        delegate: SettingCard {
            required property string modelData
            enabled: page.enabled_
            iconName: "wallet-closed"
            title: modelData
            subtitle: page.openWallets.indexOf(modelData) >= 0 ? i18n("Open") : i18n("Closed")
            chevron: false
            QQC2.Button {
                text: i18n("Change password…")
                onClicked: Sys.callAsync("session", page.kw, page.kwPath, "org.kde.KWallet", "changePassword", [modelData, 0, "rebreeze-settings"])
            }
        }
    }

    // ---- Access -------------------------------------------------------------
    SectionLabel { text: i18n("Apps with a fixed answer") }
    QQC2.Label {
        visible: page.access.length === 0
        text: i18n("No app has a fixed answer yet. When an app asks to open a wallet, you can allow or deny it for good.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }
    Repeater {
        model: page.access
        delegate: SettingCard {
            id: accessRow
            required property var modelData
            iconName: "application-x-executable"
            title: modelData.app
            subtitle: i18n("Wallet %1", modelData.wallet)
            chevron: false
            RowLayout {
                QQC2.ComboBox {
                    wheelEnabled: false
                    implicitWidth: Kirigami.Units.gridUnit * 9
                    model: [i18n("Always allow"), i18n("Always deny")]
                    currentIndex: accessRow.modelData.allow ? 0 : 1
                    onActivated: index => page.setAccess(accessRow.modelData.wallet, accessRow.modelData.app, index === 0 ? "allow" : "deny")
                    Accessible.name: accessRow.title
                }
                QQC2.ToolButton {
                    icon.name: "edit-delete"
                    onClicked: page.setAccess(accessRow.modelData.wallet, accessRow.modelData.app, "")
                    QQC2.ToolTip.text: i18n("Ask again")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: i18n("Ask %1 again", accessRow.title)
                }
            }
        }
    }

    // ---- Manager ------------------------------------------------------------
    SectionLabel { text: i18n("Wallet manager") }
    SwitchCard {
        enabled: page.enabled_
        iconName: "kwalletmanager"
        maskIcon: false
        title: i18n("Show the wallet manager in the system tray")
        subtitle: i18n("While a wallet is open")
        isOn: page.get("Launch Manager", false) === true
        onSwitched: on => page.set("Launch Manager", on)
    }
    SwitchCard {
        enabled: page.enabled_ && page.get("Launch Manager", false) === true
        iconName: "wallet-closed"
        title: i18n("Hide it when the last wallet closes")
        isOn: page.get("Leave Manager Open", false) !== true
        onSwitched: on => page.set("Leave Manager Open", !on)
    }
    SettingCard {
        visible: Sys.hasProgram("kwalletmanager5")
        iconName: "kwalletmanager"
        maskIcon: false
        title: i18n("Show saved passwords")
        subtitle: i18n("Opens the wallet manager")
        onClicked: Sys.start("kwalletmanager5")
    }

    FormDialog {
        id: newDialog
        property bool local: false
        title: i18n("New wallet")
        acceptText: i18n("Create")
        acceptEnabled: walletName.text.trim() !== "" && walletName.text.indexOf("/") < 0 && page.wallets.indexOf(walletName.text.trim()) < 0
        onAboutToShow: { walletName.text = ""; walletName.forceActiveFocus(); }
        onAccepted: page.newWallet(walletName.text.trim(), local)
        QQC2.Label {
            text: i18n("The wallet asks for a password for the new wallet next.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        QQC2.TextField { id: walletName; Layout.fillWidth: true; placeholderText: i18n("Name"); onAccepted: newDialog.accept() }
    }
}
