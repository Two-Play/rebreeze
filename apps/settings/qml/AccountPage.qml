/*
    Own page "Your account" (replaces KDE's "Users" module): your picture,
    name, email, account type, password and fingerprints, the other users
    of this computer (each on a level of its own) and adding users.
    Through AccountsService and fprintd like the KDE module, see
    AppsUsers. Logging in automatically is on the "Login screen" page.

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
    title: i18n("Your account")

    // the path of another user shown on its own level, or ""
    property string other: ""
    readonly property var users: { AppsUsers.revision; return AppsUsers.users(); }
    readonly property var me: users.find(u => u.current) || null
    readonly property var otherUser: users.find(u => u.path === other) || null
    readonly property int admins: users.filter(u => u.admin).length
    trail: otherUser ? [otherUser.realName || otherUser.name] : []
    function goToLevel(index) { if (index === 0) other = ""; }
    onOtherChanged: contentItem.contentY = 0

    // ---- Your account --------------------------------------------------
    ColumnLayout {
        visible: page.other === ""
        spacing: 4
        Layout.fillWidth: true

        AppsUserDetails {
            visible: page.me !== null
            user: page.me
            admins: page.admins
        }
        QQC2.Label {
            visible: page.me === null
            text: i18n("The account service is not available.")
            color: Style.subText
        }

        SectionLabel { text: i18n("Other users") }
        Repeater {
            model: page.users.filter(u => !u.current)
            delegate: SettingCard {
                required property var modelData
                title: modelData.realName || modelData.name
                subtitle: modelData.name + "  ·  " + (modelData.admin ? i18n("Administrator") : i18n("Standard user"))
                          + (modelData.loggedIn ? "  ·  " + i18n("Logged in") : "")
                iconName: "im-user"
                onClicked: page.other = modelData.path
            }
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Add a user")
            subtitle: i18n("Someone else who uses this computer")
            onClicked: addDialog.open()
        }

        SectionLabel { text: i18n("More") }
        SettingCard {
            iconName: "cloud-upload"
            title: i18n("Online accounts")
            subtitle: i18n("Accounts of web services for apps")
            onClicked: page.moduleClicked("@onlineaccounts")
        }
        SettingCard {
            iconName: "wallet-open"
            title: i18n("Password wallet")
            subtitle: i18n("Keep passwords of apps safe")
            onClicked: page.moduleClicked("@wallet")
        }
        SettingCard {
            iconName: "system-lock-screen"
            title: i18n("Lock screen")
            subtitle: i18n("When the screen locks")
            onClicked: page.moduleClicked("@lockscreen")
        }
        SettingCard {
            iconName: "system-users"
            title: i18n("Login screen")
            subtitle: i18n("Log in automatically, look of the login screen")
            onClicked: page.moduleClicked("@loginscreen")
        }
    }

    // ---- Another user --------------------------------------------------
    AppsUserDetails {
        visible: page.otherUser !== null
        user: page.otherUser
        admins: page.admins
        onDeleted: page.other = ""
    }

    FormDialog {
        id: addDialog
        title: i18n("Add a user")
        acceptText: i18n("Add")
        property bool nameTouched: false
        readonly property bool nameOk: AppsUsers.nameValid(userName.text)
        acceptEnabled: realName.text.trim() !== "" && nameOk && pw1.text !== "" && pw1.text === pw2.text
        onAboutToShow: { realName.text = ""; userName.text = ""; nameTouched = false; pw1.text = ""; pw2.text = ""; adminBox.checked = false; realName.forceActiveFocus(); }
        onAccepted: AppsUsers.createUser(userName.text, realName.text.trim(), adminBox.checked, pw1.text)
        QQC2.Label { text: i18n("Full name") }
        QQC2.TextField {
            id: realName
            Layout.fillWidth: true
            onTextEdited: if (!addDialog.nameTouched) userName.text = AppsUsers.suggestName(text)
        }
        QQC2.Label { text: i18n("User name") }
        QQC2.TextField {
            id: userName
            Layout.fillWidth: true
            onTextEdited: { addDialog.nameTouched = true; text = text.toLowerCase(); }
        }
        QQC2.Label {
            visible: userName.text !== "" && !addDialog.nameOk
            text: i18n("Only lower case letters, digits, - and _, starting with a letter; the name must be free.")
            color: Style.negative
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        QQC2.Label { text: i18n("Password") }
        QQC2.TextField { id: pw1; Layout.fillWidth: true; echoMode: TextInput.Password }
        QQC2.Label { text: i18n("Repeat the password") }
        QQC2.TextField { id: pw2; Layout.fillWidth: true; echoMode: TextInput.Password }
        QQC2.Label {
            visible: pw2.text !== "" && pw1.text !== pw2.text
            text: i18n("The passwords are not the same.")
            color: Style.negative
        }
        QQC2.CheckBox { id: adminBox; text: i18n("Administrator") }
    }
}
