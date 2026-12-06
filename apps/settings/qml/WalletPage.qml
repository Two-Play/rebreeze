/*
    Own page "Passwords (KWallet)": whether apps may keep passwords in
    the wallet, closing it when it is not used, and the wallet manager.
    kwalletrc like the KDE module.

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

    function get(key, fallback) {
        Sys.revision;
        return Sys.read("kwalletrc", "Wallet", key, fallback);
    }
    function set(key, value) {
        Sys.write("kwalletrc", "Wallet", key, value);
        Sys.callAsync("session", "org.kde.kwalletd6", "/modules/kwalletd6", "org.kde.KWallet", "reconfigure");
    }
    readonly property bool enabled_: get("Enabled", true) === true
    readonly property bool closeIdle: get("Close When Idle", false) === true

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

    SectionLabel { text: i18n("Safety") }
    ExpanderCard {
        enabled: page.enabled_
        iconName: "wallet-closed"
        title: i18n("Close the wallet when it is not used")
        subtitle: page.closeIdle ? i18np("After 1 minute", "After %1 minutes", Number(page.get("Idle Timeout", 10))) : i18n("Off")
        switchable: true
        isOn: page.closeIdle
        expanded: page.closeIdle
        onSwitched: on => { page.set("Close When Idle", on); expanded = on; }
        ComboCard {
            enabled: page.closeIdle
            title: i18n("Close after")
            model: [
                { value: 5, text: i18n("5 minutes") },
                { value: 10, text: i18n("10 minutes") },
                { value: 30, text: i18n("30 minutes") },
                { value: 60, text: i18n("1 hour") }
            ]
            value: Number(page.get("Idle Timeout", 10))
            comboWidth: Kirigami.Units.gridUnit * 7
            onActivated: v => page.set("Idle Timeout", v)
        }
    }
    SwitchCard {
        enabled: page.enabled_
        iconName: "system-lock-screen"
        title: i18n("Close the wallet when the screen locks")
        isOn: page.get("Close on Screensaver", false) === true
        onSwitched: on => page.set("Close on Screensaver", on)
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        visible: Sys.hasProgram("kwalletmanager5")
        iconName: "kwalletmanager"
        title: i18n("Show saved passwords")
        subtitle: i18n("Opens the wallet manager")
        onClicked: Sys.start("kwalletmanager5")
    }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Several wallets, app access and the complete KDE module")
        onClicked: page.moduleClicked("kcm_kwallet5")
    }
}
