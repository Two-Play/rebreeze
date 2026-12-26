/*
    The settings of one user account (replaces the user page of KDE's
    "Users" module): picture, full name, user name (not while the user is
    logged in), email, administrator, password, fingerprints (only for
    yourself) and deleting the account (not yourself). Everything goes
    through AccountsService and fprintd, see AppsUsers; a password may be
    asked for.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root
    // one entry of AppsUsers.users()
    property var user: null
    property int admins: 1
    signal deleted()
    spacing: 4
    Layout.fillWidth: true

    readonly property string displayName: user ? (user.realName || user.name) : ""
    // the reader's finger names, as fprintd calls them
    readonly property var fingerNames: ({
        "left-thumb": i18n("Left thumb"), "left-index-finger": i18n("Left index finger"), "left-middle-finger": i18n("Left middle finger"),
        "left-ring-finger": i18n("Left ring finger"), "left-little-finger": i18n("Left little finger"),
        "right-thumb": i18n("Right thumb"), "right-index-finger": i18n("Right index finger"), "right-middle-finger": i18n("Right middle finger"),
        "right-ring-finger": i18n("Right ring finger"), "right-little-finger": i18n("Right little finger")
    })
    readonly property var fingers: { AppsUsers.revision; return user && user.current && AppsUsers.fingerprintDevice !== "" ? AppsUsers.fingers(user.name) : []; }

    // ---- Header --------------------------------------------------------
    Card {
        RowLayout {
            spacing: Kirigami.Units.gridUnit
            Layout.fillWidth: true
            AppsAvatar {
                source: root.user ? root.user.icon : ""
                name: root.displayName
                size: Kirigami.Units.gridUnit * 4.5
            }
            ColumnLayout {
                spacing: 2
                Layout.fillWidth: true
                Kirigami.Heading {
                    text: root.displayName
                    level: 2
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    textFormat: Text.PlainText
                    text: root.user ? root.user.name : ""
                    color: Style.subText
                }
                QQC2.Label {
                    text: root.user && root.user.admin ? i18n("Administrator") : i18n("Standard user")
                    color: Style.subText
                }
            }
            QQC2.Button {
                text: i18n("Change picture…")
                onClicked: pictureDialog.open()
            }
        }
    }
    Notice {
        visible: AppsUsers.error !== ""
        type: "error"
        text: i18n("The change did not work: %1", AppsUsers.error)
    }

    SectionLabel { text: i18n("Account") }
    TextCard {
        iconName: "im-user"
        title: i18n("Full name")
        text: root.user ? root.user.realName : ""
        onAccepted: t => { if (root.user) AppsUsers.setRealName(root.user.path, t.trim()); }
    }
    TextCard {
        iconName: "user-identity"
        title: i18n("User name")
        subtitle: root.user && root.user.loggedIn ? i18n("Cannot be changed while the user is logged in") : i18n("Lower case letters, digits, - and _")
        enabled: !!root.user && !root.user.loggedIn
        text: root.user ? root.user.name : ""
        onAccepted: t => { if (root.user && AppsUsers.nameValid(t.trim())) AppsUsers.setUserName(root.user.path, t.trim()); }
    }
    TextCard {
        iconName: "mail-message"
        title: i18n("Email address")
        text: root.user ? root.user.email : ""
        placeholder: "name@example.com"
        onAccepted: t => { if (root.user) AppsUsers.setEmail(root.user.path, t.trim()); }
    }
    SwitchCard {
        iconName: "security-high"
        title: i18n("Administrator")
        subtitle: root.user && root.user.admin && root.admins <= 1 ? i18n("The only administrator cannot become a standard user") : i18n("May change the system and install software")
        enabled: !!root.user && !(root.user.admin && root.admins <= 1)
        isOn: !!root.user && root.user.admin
        onSwitched: on => { if (root.user) AppsUsers.setAdmin(root.user.path, on); }
    }
    SettingCard {
        iconName: "lock"
        title: i18n("Password")
        subtitle: i18n("Change the password for logging in")
        onClicked: passwordDialog.open()
    }

    // ---- Fingerprints ----------------------------------------------------
    SectionLabel { visible: !!root.user && root.user.current && AppsUsers.fingerprintDevice !== ""; text: i18n("Fingerprints") }
    QQC2.Label {
        visible: !!root.user && root.user.current && AppsUsers.fingerprintDevice !== ""
        text: i18n("A finger can be used instead of the password to unlock the screen and to allow changes to the system.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }
    Repeater {
        model: root.fingers
        delegate: SettingCard {
            id: fingerRow
            required property string modelData
            iconName: "fingerprint"
            title: root.fingerNames[modelData] || modelData
            chevron: false
            QQC2.ToolButton {
                icon.name: "edit-delete"
                onClicked: root.ask(i18n("Remove this fingerprint?"), fingerRow.title, () => { if (root.user) AppsUsers.deleteFinger(root.user.name, fingerRow.modelData); })
                QQC2.ToolTip.text: i18n("Remove")
                QQC2.ToolTip.visible: hovered
                Accessible.name: i18n("Remove %1", fingerRow.title)
            }
        }
    }
    SettingCard {
        visible: !!root.user && root.user.current && AppsUsers.fingerprintDevice !== ""
        iconName: "list-add"
        title: i18n("Add a fingerprint")
        onClicked: fingerDialog.open()
    }

    // ---- Delete ----------------------------------------------------------
    SectionLabel { visible: !!root.user && !root.user.current; text: i18n("Remove") }
    SettingCard {
        visible: !!root.user && !root.user.current
        iconName: "edit-delete"
        title: i18n("Delete this account")
        subtitle: root.user && root.user.loggedIn ? i18n("%1 is logged in right now", root.displayName) : ""
        onClicked: deleteDialog.open()
    }

    // ---- Dialogs ---------------------------------------------------------
    FormDialog {
        id: passwordDialog
        title: i18n("Change password")
        acceptText: i18n("Change")
        acceptEnabled: pw1.text !== "" && pw1.text === pw2.text
        onAboutToShow: { pw1.text = ""; pw2.text = ""; pw1.forceActiveFocus(); }
        onAccepted: if (root.user) AppsUsers.setPassword(root.user.path, pw1.text)
        QQC2.Label { text: i18n("New password") }
        QQC2.TextField { id: pw1; Layout.fillWidth: true; echoMode: TextInput.Password }
        QQC2.Label { text: i18n("Repeat the password") }
        QQC2.TextField { id: pw2; Layout.fillWidth: true; echoMode: TextInput.Password; onAccepted: if (passwordDialog.acceptEnabled) passwordDialog.accept() }
        QQC2.Label {
            visible: pw2.text !== "" && pw1.text !== pw2.text
            text: i18n("The passwords are not the same.")
            color: Style.negative
        }
    }

    // like KDE's users module: after changing the own password, offer to
    // change the wallet's too, so it still opens on its own at login
    // (pam_kwallet unlocks the default wallet with the login password).
    // kwalletd asks for the old and the new wallet password itself.
    readonly property string defaultWallet: String(Sys.read("kwalletrc", "Wallet", "Default Wallet", "kdewallet"))
    function walletInUse() {
        if (Sys.read("kwalletrc", "Wallet", "Enabled", true) !== true) return false;
        const list = Sys.call("session", "org.kde.kwalletd6", "/modules/kwalletd6", "org.kde.KWallet", "wallets") || [];
        return Array.isArray(list) && list.indexOf(defaultWallet) >= 0;
    }
    Connections {
        target: AppsUsers
        function onPasswordSet(path) {
            if (root.user && root.user.current && path === root.user.path && root.walletInUse()) walletDialog.open();
        }
    }
    FormDialog {
        id: walletDialog
        objectName: "walletPasswordDialog"
        title: i18n("Change the wallet password too?")
        acceptText: i18n("Change wallet password")
        onAccepted: Sys.callAsync("session", "org.kde.kwalletd6", "/modules/kwalletd6", "org.kde.KWallet", "changePassword", [root.defaultWallet, 0, "rebreeze-settings"])
        QQC2.Label {
            text: i18n("Your login password has changed. Give the wallet \"%1\" the same new password, so it keeps opening by itself when you log in.", root.defaultWallet)
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }

    property var deletingUid: null
    Timer { id: deleteGiveUp; interval: 30000; onTriggered: root.deletingUid = null }
    Connections {
        target: AppsUsers
        // the backend's answer: the page closes only when the account is gone;
        // after a refusal (password prompt cancelled) or an error it stays
        // (the error is shown by the page's notice)
        function onUserDeleteFinished(uid, ok, error) {
            if (root.deletingUid === null || uid !== root.deletingUid) return;
            root.deletingUid = null;
            deleteGiveUp.stop();
            if (ok) root.deleted();
        }
    }
    FormDialog {
        id: deleteDialog
        title: i18n("Delete %1?", root.displayName)
        acceptText: i18n("Delete")
        acceptIcon: "edit-delete"
        destructive: true
        onAboutToShow: keepFiles.checked = true
        onAccepted: {
            // the page closes when the account is really gone (the password
            // prompt can be cancelled), not right after the request
            root.deletingUid = root.user.uid;
            deleteGiveUp.restart();
            AppsUsers.deleteUser(root.user.uid, !keepFiles.checked);
        }
        QQC2.Label {
            text: root.user && root.user.loggedIn
                ? i18n("%1 is logged in. Deleting the account means they cannot log in again; their files can only be kept.", root.displayName)
                : i18n("%1 will not be able to log in any more.", root.displayName)
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        QQC2.CheckBox {
            id: keepFiles
            enabled: !!root.user && !root.user.loggedIn
            text: i18n("Keep the files in the home folder")
        }
    }

    AppsPicturePicker {
        id: pictureDialog
        name: root.displayName
        onPicked: file => { if (root.user) AppsUsers.setIcon(root.user.path, file); }
    }

    FormDialog {
        id: fingerDialog
        property string finger: ""
        title: i18n("Add a fingerprint")
        acceptText: AppsUsers.enrolling ? i18n("Stop") : i18n("Start")
        acceptEnabled: AppsUsers.enrolling || finger !== ""
        onAboutToShow: finger = ""
        onRejected: AppsUsers.stopEnrolling()
        // the dialog stays open while the finger is scanned
        onAccepted: {
            if (AppsUsers.enrolling) AppsUsers.stopEnrolling();
            else if (root.user) { AppsUsers.enroll(root.user.name, finger); open(); }
        }
        QQC2.ComboBox {
            Layout.fillWidth: true
            enabled: !AppsUsers.enrolling
            readonly property var free: Object.keys(root.fingerNames).filter(f => root.fingers.indexOf(f) < 0)
            model: free.map(f => root.fingerNames[f])
            currentIndex: -1
            displayText: currentIndex < 0 ? i18n("Choose a finger") : currentText
            onActivated: index => fingerDialog.finger = free[index]
            Accessible.name: i18n("Finger")
        }
        QQC2.Label {
            text: {
                const s = AppsUsers.enrollStatus;
                if (s === "") return "";
                if (s === "press") return i18n("Put the finger on the reader again and again.");
                if (s === "swipe") return i18n("Swipe the finger over the reader again and again.");
                if (s === "enroll-completed") return i18n("Done: the fingerprint is saved.");
                if (s === "enroll-stage-passed") return i18n("Good. Again.");
                if (s.indexOf("retry") >= 0 || s.indexOf("too-short") >= 0 || s.indexOf("not-centered") >= 0) return i18n("Not recognised, please try again.");
                if (s === "enroll-duplicate") return i18n("This finger is already saved.");
                if (s.indexOf("enroll-") === 0) return i18n("It did not work (%1).", s);
                return s;
            }
            visible: text !== ""
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        UsageBar {
            visible: AppsUsers.enrolling || AppsUsers.enrollStatus === "enroll-completed"
            value: AppsUsers.enrollStages > 0 ? AppsUsers.enrollStage / AppsUsers.enrollStages : 0
            warnAt: 2
            Layout.fillWidth: true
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
