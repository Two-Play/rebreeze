/*
    The password of an encrypted backup: typed twice, kept in the password
    store (KWallet), never in a file. Says plainly that a lost password
    means lost backups.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Backup
import ReBreeze.Ui

FormDialog {
    id: dialog

    readonly property alias first: first
    readonly property alias second: second
    property string error: ""
    signal done(bool ok)

    title: i18n("Password for the backup")
    acceptText: i18n("Keep password")
    acceptIcon: "lock"
    acceptEnabled: first.text.length >= 8 && first.text === second.text
    onOpened: { first.text = ""; second.text = ""; error = ""; first.forceActiveFocus(); }
    onAccepted: {
        const ok = Backups.setPassword(first.text);
        first.text = "";
        second.text = "";
        done(ok);
    }

    QQC2.Label {
        text: i18n("The backup is encrypted with this password. It is kept in the password store, so backups run without asking.")
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }
    Kirigami.PasswordField {
        id: first
        objectName: "password"
        placeholderText: i18n("Password (at least 8 characters)")
        Layout.fillWidth: true
    }
    Kirigami.PasswordField {
        id: second
        objectName: "repeat"
        placeholderText: i18n("The same again")
        Layout.fillWidth: true
        onAccepted: if (dialog.acceptEnabled) dialog.accept()
    }
    QQC2.Label {
        visible: second.text !== "" && first.text !== second.text
        text: i18n("The passwords are not the same.")
        color: Style.negative
    }
    Notice {
        type: "warning"
        text: i18n("If the password is lost, the backup cannot be restored by anyone. Write it down and keep it in a safe place.")
        Layout.fillWidth: true
    }
    QQC2.Label {
        visible: !Backups.secretsAvailable
        text: i18n("No password store was found (secret-tool is missing).")
        color: Style.negative
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }
}
