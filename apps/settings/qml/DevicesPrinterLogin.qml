/*
    User name and password for a printer that wants a login (Windows/SMB
    shares, IPP servers with authentication). Like KDE's printer module
    they become part of the printer's address (smb://user:password@…),
    where CUPS' backends take them from.

    load(uri) fills the fields from an address and gives it back without
    the login; apply(uri) puts the login into an address.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

ColumnLayout {
    id: root
    // the address the login is for: decides whether it is offered
    property string uri: ""
    readonly property bool wanted: /^(smb|ipp|ipps|http|https):/i.test(uri)
    // there was a password, but CUPS does not show it: it has to be typed again
    property bool hadUser: false
    property alias user: userField.text
    property alias password: passwordField.text
    visible: wanted
    spacing: 4
    Layout.fillWidth: true

    readonly property var pattern: /^([a-z][a-z0-9+.-]*):\/\/(?:([^@\/]*)@)?(.*)$/i

    function load(full) {
        const m = pattern.exec(full || "");
        userField.text = ""; passwordField.text = ""; hadUser = false;
        if (!m || !m[2]) return full || "";
        const colon = m[2].indexOf(":");
        userField.text = decodeURIComponent(colon < 0 ? m[2] : m[2].substring(0, colon));
        const pw = colon < 0 ? "" : decodeURIComponent(m[2].substring(colon + 1));
        // CUPS hides passwords from everyone but root ("****" or left out)
        if (!/^\*+$/.test(pw)) passwordField.text = pw;
        hadUser = true;
        return m[1] + "://" + m[3];
    }
    function apply(full) {
        const m = pattern.exec(full || "");
        if (!m || !wanted || userField.text === "") return full;
        let login = encodeURIComponent(userField.text);
        if (passwordField.text !== "") login += ":" + encodeURIComponent(passwordField.text);
        return m[1] + "://" + login + "@" + m[3];
    }

    SettingCard {
        iconName: "user"
        title: i18n("User name")
        subtitle: i18n("Only if the printer or server asks for a login")
        chevron: false
        QQC2.TextField {
            id: userField
            Layout.preferredWidth: Kirigami.Units.gridUnit * 12
            Accessible.name: i18n("User name")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
        }
    }
    SettingCard {
        visible: userField.text !== ""
        iconName: "lock"
        title: i18n("Password")
        subtitle: root.hadUser && passwordField.text === "" ? i18n("Type it again if the printer needs one; it is not shown")
                                                            : i18n("Stored with the printer for everyone on this computer")
        chevron: false
        Kirigami.PasswordField {
            id: passwordField
            Layout.preferredWidth: Kirigami.Units.gridUnit * 12
            Accessible.name: i18n("Password")
        }
    }
}
