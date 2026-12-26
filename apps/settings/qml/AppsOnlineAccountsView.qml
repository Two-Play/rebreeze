/*
    The contents of the "Online accounts" page, built on KDE's own online
    accounts library (org.kde.kaccounts, the same models and jobs KDE's
    module uses): the accounts with the services each one is used for,
    renaming and removing them, and adding one of the offered providers.
    Adding opens the provider's own sign-in (web login or the provider's
    small wizard), which belongs to the library, not to a settings module.
    Loaded by OnlineAccountsPage only when the library is installed.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kaccounts as KAccounts
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root
    // the account shown on its own level: {id, name, provider, icon, services}
    property var account: null
    signal accountOpened(var account)
    property string message: ""
    spacing: 4

    function accountTitle(displayName, providerDisplayName, providerName) {
        if (displayName && providerDisplayName) return i18n("%1 (%2)", displayName, providerDisplayName);
        return displayName || i18n("%1 account", providerDisplayName || providerName);
    }

    Component { id: createJob; KAccounts.CreateAccountJob {} }
    Component { id: removeJob; KAccounts.RemoveAccountJob {} }
    Component { id: renameJob; KAccounts.ChangeAccountDisplayNameJob {} }
    Component { id: toggleJob; KAccounts.AccountServiceToggleJob {} }

    Notice {
        visible: root.message !== ""
        type: "error"
        text: root.message
    }

    // ---- The list --------------------------------------------------------
    ColumnLayout {
        visible: root.account === null
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { text: i18n("Your accounts"); first: true }
        QQC2.Label {
            visible: accounts.count === 0
            text: i18n("No online account added yet.")
            color: Style.subText
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            id: accounts
            model: KAccounts.AccountsModel { id: accountsModel }
            delegate: SettingCard {
                required property var model
                iconName: model.iconName || "cloud-upload"
                maskIcon: false
                title: root.accountTitle(model.displayName, model.providerDisplayName, model.providerName)
                subtitle: model.providerDisplayName || model.providerName || ""
                onClicked: root.accountOpened({ id: model.id, title: title, name: model.displayName, provider: model.providerDisplayName || model.providerName,
                                               icon: model.iconName, services: model.services })
            }
        }

        SectionLabel { text: i18n("Add an account") }
        // the same as in KDE's module: CreateAccountJob shows the provider's
        // own sign-in (Nextcloud and ownCloud: their kaccounts-providers
        // window for the server address and the login in the browser;
        // Google and openDesktop: the web sign-in of signon-ui)
        QQC2.Label {
            text: i18n("The provider's sign-in opens in its own window.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: KAccounts.ProvidersModel {}
            delegate: SettingCard {
                required property var model
                iconName: model.iconName || "cloud-upload"
                maskIcon: false
                title: model.displayName
                subtitle: model.description || ""
                // some providers allow one account only
                enabled: model.supportsMultipleAccounts === true || model.accountsCount === 0
                onClicked: {
                    root.message = "";
                    const job = createJob.createObject(root, { providerName: model.name });
                    job.finished.connect(() => {
                        // 1: cancelled by the user
                        if (job.error !== 0 && job.error !== 1) root.message = job.errorText || i18n("The account could not be added.");
                        job.destroy();
                    });
                    job.start();
                }
            }
        }
    }

    // ---- One account -----------------------------------------------------
    ColumnLayout {
        visible: root.account !== null
        spacing: 4
        Layout.fillWidth: true

        Card {
            RowLayout {
                spacing: Kirigami.Units.gridUnit
                Layout.fillWidth: true
                Kirigami.Icon {
                    source: root.account ? (root.account.icon || "cloud-upload") : ""
                    Layout.preferredWidth: Kirigami.Units.iconSizes.large
                    Layout.preferredHeight: Kirigami.Units.iconSizes.large
                }
                ColumnLayout {
                    spacing: 2
                    Layout.fillWidth: true
                    Kirigami.Heading { text: root.account ? root.account.title : ""; level: 3; elide: Text.ElideRight; Layout.fillWidth: true }
                    QQC2.Label { text: root.account ? root.account.provider : ""; color: Style.subText }
                }
                QQC2.Button {
                    text: i18n("Rename…")
                    onClicked: renameDialog.open()
                }
            }
        }
        SectionLabel { text: i18n("Use this account for") }
        QQC2.Label {
            visible: services.count === 0
            text: i18n("This account has nothing to switch on or off.")
            color: Style.subText
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            id: services
            model: root.account ? root.account.services : null
            delegate: SwitchCard {
                required property var model
                title: model.displayName
                subtitle: model.description || ""
                isOn: model.enabled
                onSwitched: on => {
                    const job = toggleJob.createObject(root, { accountId: root.account.id, serviceId: model.name, serviceEnabled: on });
                    job.finished.connect(() => job.destroy());
                    job.start();
                }
            }
        }
        SectionLabel { text: i18n("Remove") }
        SettingCard {
            iconName: "edit-delete"
            title: i18n("Remove this account")
            subtitle: i18n("Apps can no longer use it; the account at the provider stays")
            onClicked: removeDialog.open()
        }
    }

    FormDialog {
        id: renameDialog
        title: i18n("Rename account")
        acceptText: i18n("Rename")
        acceptEnabled: newName.text.trim() !== ""
        onAboutToShow: { newName.text = root.account ? root.account.name : ""; newName.forceActiveFocus(); }
        onAccepted: {
            if (!root.account) return;
            const job = renameJob.createObject(root, { accountId: root.account.id, displayName: newName.text.trim() });
            job.finished.connect(() => job.destroy());
            job.start();
            root.account = Object.assign({}, root.account, { name: newName.text.trim(), title: newName.text.trim() });
        }
        QQC2.TextField { id: newName; Layout.fillWidth: true; onAccepted: renameDialog.accept() }
    }
    FormDialog {
        id: removeDialog
        title: i18n("Remove account")
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: {
            const job = removeJob.createObject(root, { accountId: root.account.id });
            job.finished.connect(() => job.destroy());
            job.start();
            root.account = null;
        }
        QQC2.Label {
            textFormat: Text.PlainText
            text: root.account ? i18n("Remove the account %1 from this computer?", root.account.title) : ""
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
}
