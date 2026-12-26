/*
    The ways to unlock that are switched on besides the password
    (fingerprint, smart card, …): one button each, shown only when there is
    more than one. The greeter's model says which exist.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kscreenlocker as ScreenLocker
import "../components"

Row {
    id: part

    property color accent: "#60cdff"
    property real ui: 1
    // the method in use: whether it has a password field, asks at all, shows its prompt
    property bool passwordField: true
    property bool expectingPrompt: true
    property bool showPrompt: false
    signal picked()
    signal defunct()

    readonly property var icons: ["keyboard", "fingerprint", "smartcard", "eye", "lock"]

    visible: methods.count > 1
    spacing: 6

    Repeater {
        id: methods
        model: ScreenLocker.AuthenticatorModel

        IconButton {
            required property int type
            required property bool passwordField
            required property bool expectingPrompt
            required property string tooltip
            required property bool showPrompt
            required property bool functional

            function use() {
                part.passwordField = passwordField;
                part.expectingPrompt = expectingPrompt;
                part.showPrompt = showPrompt;
            }

            size: 38 * Math.max(0.85, part.ui)
            accent: part.accent
            labelAbove: false
            // Regular, Fingerprint, Smartcard, Face, Universal2Factor
            icon: part.icons[type] ?? "lock"
            label: tooltip
            enabled: functional
            checked: authenticator.authenticator === type
            Accessible.checkable: true
            Accessible.checked: checked
            onClicked: {
                authenticator.authenticator = type;
                use();
                part.picked();
            }
            onFunctionalChanged: if (!functional) part.defunct()
            Component.onCompleted: if (checked) use()
        }
    }
}
