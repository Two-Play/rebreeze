/*
    ReBreeze – lock screen for Plasma 6 (kscreenlocker_greet).

    The greeter loads this file as contents/lockscreen/LockScreen.qml of the
    shell package and sets the properties below on it. If this file or one
    it needs at load time (LockUi.qml, components/) has an error, the
    greeter shows its built-in lock screen instead: nothing here may be
    loaded in a way that hides such an error.

    What the greeter provides (context properties): authenticator (PAM),
    config (kscreenlockerrc, [Greeter][LnF]), wallpaper (the wallpaper
    item, put behind everything by the greeter), kscreenlocker_userName,
    kscreenlocker_userImage.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick

Item {
    id: root

    // properties the greeter looks for
    property bool viewVisible: false
    property bool locked: true
    // kept for parts of Plasma that expect them on the root
    property bool debug: false
    property string notification
    signal clearPassword()
    signal notificationRepeated()

    // The greeter of another Plasma version may offer another interface.
    // Ours needs these; without them Plasma's own lock screen is shown
    // (the files of the default shell), so that unlocking always works.
    readonly property bool interfaceFits: typeof authenticator !== "undefined" && authenticator !== null
        && typeof authenticator.respond === "function"
        && typeof authenticator.startAuthenticating === "function"
        && typeof authenticator.stopAuthenticating === "function"
        && typeof authenticator.unlocked === "boolean"

    LayoutMirroring.enabled: Application.layoutDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true

    implicitWidth: 800
    implicitHeight: 600

    LockUi {
        id: ui
        anchors.fill: parent
        visible: root.interfaceFits
        enabled: root.interfaceFits
        focus: root.interfaceFits
        viewVisible: root.viewVisible
    }

    Loader {
        id: stock
        anchors.fill: parent
        active: !root.interfaceFits
        focus: active
        // Plasma's own UI refers to "root" (this item) and to the context properties
        source: "file:///usr/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen/LockScreenUi.qml"
        onLoaded: console.warn("ReBreeze lock screen: the greeter's interface is not the one this lock screen was made for, showing Plasma's own lock screen")
        onStatusChanged: if (status === Loader.Error) console.warn("ReBreeze lock screen: the greeter's interface does not fit and Plasma's own lock screen could not be loaded")
    }
}
