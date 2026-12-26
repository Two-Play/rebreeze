/*
    ReBreeze – login screen for SDDM (Qt 6).

    A lock screen in two steps: first a lock view with the sharp
    wallpaper, a large clock and small widgets (weather). A key press or click
    slides the clock away, blurs the background and brings up the sign-in:
    user picture, name and password field (no card); bottom left session and
    keyboard layout, bottom right suspend/restart/shut down. Escape or one
    minute without input returns to the lock view.
    With several screens the sign-in shows on all of them, with the same
    password field: typing works whichever screen has the keyboard (a
    screen that is connected but switched off may be SDDM's primary one).
    The sign-in shakes on a wrong password, on success everything fades to black.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Effects
import QtQuick.Window
import "components"

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: "black"

    // ---- Settings from theme.conf --------------------------------------
    function cfg(key, fallback) {
        let v = config[key];
        // SDDM reads comma-separated values as a list – join them back together
        if (Array.isArray(v) || (v && typeof v === "object" && v.length !== undefined)) v = Array.from(v).join(", ");
        return (v === undefined || v === null || v === "") ? fallback : v;
    }
    readonly property color accent: cfg("accent", "#8fb4ff")
    readonly property string fontFamily: cfg("font", "Inter")
    readonly property real ui: Math.max(0.8, Math.min(1.4, height / 1080))   // scale

    // ---- Collect users and sessions ---------------------------------
    property var users: []
    property var sessions: []
    property int userIndex: 0
    property int sessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0

    Item {
        visible: false
        Repeater {
            id: userRep
            model: userModel
            delegate: Item {
                readonly property var info: ({ name: model.name, realName: model.realName || model.name,
                                               icon: String(model.icon || ""), needsPassword: model.needsPassword !== false })
                Component.onCompleted: Qt.callLater(root.collect)
            }
        }
        Repeater {
            id: sessionRep
            model: sessionModel
            delegate: Item {
                readonly property string label: model.name
                Component.onCompleted: Qt.callLater(root.collect)
            }
        }
    }
    function collect() {
        const u = [];
        for (let i = 0; i < userRep.count; ++i) if (userRep.itemAt(i)) u.push(userRep.itemAt(i).info);
        users = u;
        const s = [];
        for (let i = 0; i < sessionRep.count; ++i) if (sessionRep.itemAt(i)) s.push(sessionRep.itemAt(i).label);
        sessions = s;
        if (userModel.lastIndex >= 0 && userModel.lastIndex < u.length) userIndex = userModel.lastIndex;
    }
    readonly property var user: users[userIndex] ?? ({ name: "", realName: "", icon: "", needsPassword: true })

    // ---- State shared by all screens -------------------------------------
    // SDDM opens one window per screen, each with its own QML engine, and
    // gives the keyboard to the primary one. A screen that is plugged in but
    // switched off counts too and may be that primary one. So the sign-in
    // is the same on every screen: whatever is typed, on whichever screen
    // has the keyboard, shows everywhere. The one object all windows share
    // is SDDM's `config` (a property map, writable): the keys shared* of
    // theme.conf hold the common state. Without them (an older theme.conf)
    // every screen keeps its own state.
    readonly property bool shared: config.sharedPassword !== undefined
    property bool ownLocked: true
    property string ownPassword: ""
    property int ownUser: -1
    readonly property bool locked: shared ? String(config.sharedLocked) !== "no" : ownLocked
    readonly property string typed: shared ? String(config.sharedPassword ?? "") : ownPassword
    readonly property int pickedUser: shared ? Number(config.sharedUser === "" ? -1 : config.sharedUser) : ownUser
    function setLocked(v) { if (shared) config.sharedLocked = v ? "yes" : "no"; else ownLocked = v; }
    function setTyped(t) { if (shared) config.sharedPassword = t; else ownPassword = t; }
    function pickUser(i) { if (shared) config.sharedUser = String(i); else ownUser = i; }
    // the password field follows the shared text (typed on another screen)
    onTypedChanged: {
        if (password.text !== typed) password.text = typed;
        root.touchIdle();
    }
    onPickedUserChanged: if (pickedUser >= 0 && pickedUser < users.length) userIndex = pickedUser
    onLockedChanged: {
        if (locked) {
            message = "";
            lockKeys.forceActiveFocus();
        } else {
            root.touchIdle();
            password.forceActiveFocus();
        }
    }

    // ---- Log in ------------------------------------------------------------
    property bool busy: false
    property string message: ""
    function login() {
        if (busy || !user.name) return;
        busy = true;
        message = "";
        sddm.login(user.name, password.text, sessionIndex);
    }
    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false;
            root.message = textConstants.loginFailed;
            root.setTyped("");
            password.forceActiveFocus();
            shake.restart();
        }
        function onLoginSucceeded() {
            outro.start();
        }
        function onInformationMessage(msg) { root.message = msg; }
    }

    // ---- Keyboard ------------------------------------------------------------
    // A click on a screen brings the keyboard there (if it was on another one)
    readonly property bool windowActive: Window.active
    // the field looks focused on every screen: the keyboard may be on another
    readonly property bool fieldFocused: password.activeFocus || (!windowActive && !locked)
    onWindowActiveChanged: if (windowActive && !locked) password.forceActiveFocus()
    function claim() {
        if (Window.window && !windowActive) Window.window.requestActivate();
    }

    // ---- Lock view / sign-in ----------------------------------------------------
    property real unlock: locked ? 0 : 1
    Behavior on unlock { NumberAnimation { duration: 520; easing.type: Easing.OutCubic } }
    function wake(text) {
        claim();
        setLocked(false);
        password.forceActiveFocus();
        if (text) setTyped(password.text + text);
        root.touchIdle();
    }
    function sleep() {
        if (busy) return;
        setTyped("");
        message = "";
        setLocked(true);
        lockKeys.forceActiveFocus();
    }
    // some input just now: the minute starts again
    property int idleRounds: 0
    function touchIdle() { idleRounds = 0; idle.restart(); }
    // a typed, unsent password does not stay for ever: after a few quiet minutes the field is
    // emptied and the lock view comes back
    Timer {
        id: idle
        interval: 60000
        onTriggered: {
            if (password.text === "" || ++root.idleRounds >= 3) root.sleep();
            else restart();
        }
    }
    Item {
        id: lockKeys
        focus: true
        Keys.onPressed: event => {
            if (!root.locked) return;
            const t = event.text;
            const printable = t.length === 1 && t.charCodeAt(0) > 32 && t.charCodeAt(0) !== 127;
            root.wake(printable ? t : "");
            event.accepted = true;
        }
    }

    // ---- Time ---------------------------------------------------------------
    property date now: new Date()
    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.now = new Date() }

    // ---- Background -----------------------------------------------------------
    Background {
        id: background
        anchors.fill: parent
        accent: root.accent
        image: root.cfg("background", "")
        blur: Number(root.cfg("blur", 1.0))
        dim: Number(root.cfg("dim", 0.3))
        reveal: 1 - root.unlock
    }

    // ---- Start and end animation ---------------------------------------------
    property real intro: 0
    NumberAnimation on intro { from: 0; to: 1; duration: 1100; easing.type: Easing.OutCubic; running: true }
    Rectangle {                       // Fade in from black
        anchors.fill: parent
        color: "black"
        opacity: 1 - Math.min(1, root.intro * 1.6)
        z: 50
    }
    Rectangle {
        id: fadeOut
        anchors.fill: parent
        color: "black"
        opacity: 0
        z: 60
    }
    ParallelAnimation {
        id: outro
        NumberAnimation { target: fadeOut; property: "opacity"; to: 1; duration: 600; easing.type: Easing.InCubic }
        NumberAnimation { target: content; property: "scale"; to: 1.04; duration: 600; easing.type: Easing.InCubic }
    }

    Item {
        id: content
        anchors.fill: parent

        // ---- Clock ---------------------------------------------------------------
        MultiEffect {
            source: clock
            anchors.fill: clock
            shadowEnabled: true
            shadowColor: "#000000"
            shadowOpacity: 0.45
            shadowBlur: 0.8
            shadowVerticalOffset: 2
            opacity: clock.opacity
        }
        Column {
            id: clock
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.14 - 24 * (1 - root.intro) - parent.height * 0.1 * root.unlock
            opacity: root.intro * (1 - root.unlock)
            visible: opacity > 0
            spacing: 2 * root.ui

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(root.now, root.cfg("clockFormat", "HH:mm"))
                color: "#f4f4f5"
                font.family: root.fontFamily
                font.pixelSize: 136 * root.ui
                font.weight: Font.DemiBold
                font.letterSpacing: -3
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.locale().toString(root.now, root.cfg("dateFormat", "dddd, d. MMMM"))
                color: "#c8c9ce"
                font.family: root.fontFamily
                font.pixelSize: 22 * root.ui
                font.weight: Font.Medium
                font.letterSpacing: 0.3
            }
        }

        // ---- Lock view: widgets and hint ------------------------------------
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.8 + parent.height * 0.06 * root.unlock
            opacity: root.intro * (1 - root.unlock)
            visible: opacity > 0
            spacing: 12 * root.ui
            Weather {
                location: root.cfg("weatherLocation", "")
                fontFamily: root.fontFamily
                ui: root.ui
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 34 * root.ui
            visible: opacity > 0
            text: "Press any key or click to sign in"
            color: "#c8c9ce"
            font.family: root.fontFamily
            font.pixelSize: 13 * root.ui
            font.letterSpacing: 0.5
            opacity: root.intro * (1 - root.unlock) * hintPulse.value
            QtObject { id: hintPulse; property real value: 0.75 }
            SequentialAnimation {
                running: root.locked
                loops: Animation.Infinite
                NumberAnimation { target: hintPulse; property: "value"; to: 0.35; duration: 1600; easing.type: Easing.InOutSine }
                NumberAnimation { target: hintPulse; property: "value"; to: 0.75; duration: 1600; easing.type: Easing.InOutSine }
            }
        }

        // ---- Sign-in (on every screen, the same) ---------------------
        Item {
            id: card
            visible: opacity > 0
            width: 380 * root.ui
            height: cardColumn.implicitHeight + 56 * root.ui
            x: (parent.width - width) / 2 + shakeOffset
            y: parent.height * 0.5 - height * 0.5 + 70 * root.ui * (1 - root.unlock)
            opacity: root.unlock
            property real shakeOffset: 0

            SequentialAnimation {
                id: shake
                NumberAnimation { target: card; property: "shakeOffset"; to: -14; duration: 50; easing.type: Easing.OutQuad }
                NumberAnimation { target: card; property: "shakeOffset"; to: 12; duration: 80; easing.type: Easing.InOutQuad }
                NumberAnimation { target: card; property: "shakeOffset"; to: -8; duration: 70; easing.type: Easing.InOutQuad }
                NumberAnimation { target: card; property: "shakeOffset"; to: 4; duration: 60; easing.type: Easing.InOutQuad }
                NumberAnimation { target: card; property: "shakeOffset"; to: 0; duration: 60; easing.type: Easing.OutQuad }
            }

            Column {
                id: cardColumn
                anchors.horizontalCenter: parent.horizontalCenter
                y: 32 * root.ui
                spacing: 14 * root.ui

                Avatar {
                    id: avatar
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 120 * root.ui
                    height: width
                    source: root.user.icon
                    name: root.user.realName
                    accent: root.accent
                    fontFamily: root.fontFamily
                    ring: root.fieldFocused ? 1 : 0
                    Behavior on ring { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                    SequentialAnimation on pulse {
                        id: typePulse
                        running: false
                        NumberAnimation { to: 1; duration: 70; easing.type: Easing.OutCubic }
                        NumberAnimation { to: 0; duration: 380; easing.type: Easing.OutCubic }
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.user.realName
                    color: "#f4f4f5"
                    font.family: root.fontFamily
                    font.pixelSize: 22 * root.ui
                    font.weight: Font.Normal
                    bottomPadding: 6 * root.ui
                }

                // ---- Password field ----------------------------------------------
                Rectangle {
                    id: field
                    width: 300 * root.ui
                    height: 46 * root.ui
                    anchors.horizontalCenter: parent.horizontalCenter
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, root.fieldFocused ? 0.09 : 0.06)
                    border.width: 1
                    border.color: root.message !== "" ? "#f2777a"
                                : root.fieldFocused ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.85)
                                : Qt.rgba(1, 1, 1, 0.12)
                    Behavior on border.color { ColorAnimation { duration: 220 } }
                    Behavior on color { ColorAnimation { duration: 220 } }

                    TextInput {
                        id: password
                        anchors.left: parent.left
                        anchors.right: submit.left
                        anchors.leftMargin: 20 * root.ui
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        echoMode: TextInput.Password
                        passwordCharacter: "●"
                        color: "#f4f4f5"
                        selectionColor: root.accent
                        font.family: root.fontFamily
                        font.pixelSize: 15 * root.ui
                        font.letterSpacing: 2
                        clip: true
                        enabled: !root.busy
                        onAccepted: root.login()
                        onTextEdited: { root.setTyped(text); root.message = ""; typePulse.restart(); root.touchIdle(); }
                        Keys.onEscapePressed: { if (text === "") root.sleep(); else root.setTyped(""); }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: textConstants.password
                            color: "#8e9096"
                            font.family: root.fontFamily
                            font.pixelSize: 15 * root.ui
                            visible: password.text === ""
                        }
                    }

                    // Log-in button: arrow, a rotating ring while checking
                    Rectangle {
                        id: submit
                        anchors.right: parent.right
                        anchors.rightMargin: 5 * root.ui
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.height - 10 * root.ui
                        height: width
                        radius: width / 2
                        color: password.text !== "" || root.busy ? root.accent : Qt.rgba(1, 1, 1, 0.08)
                        scale: submitArea.pressed ? 0.9 : 1
                        Behavior on color { ColorAnimation { duration: 220 } }
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }

                        Image {
                            anchors.centerIn: parent
                            width: parent.width * 0.5
                            height: width
                            sourceSize: Qt.size(width * 2, height * 2)
                            source: "icons/arrow.svg"
                            visible: !root.busy
                            layer.enabled: password.text !== ""
                            layer.effect: MultiEffect { colorization: 1; colorizationColor: "#111214" }
                            x: (parent.width - width) / 2 + (submitArea.containsMouse ? 2 : 0)
                            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        }
                        Item {
                            anchors.centerIn: parent
                            width: parent.width * 0.55
                            height: width
                            visible: root.busy
                            RotationAnimation on rotation { from: 0; to: 360; duration: 900; loops: Animation.Infinite; running: root.busy }
                            Repeater {
                                model: 3
                                Rectangle {
                                    required property int index
                                    width: 4; height: 4; radius: 2
                                    color: "#111214"
                                    x: parent.width / 2 - 2 + Math.cos(index * 2.094) * parent.width / 2.6
                                    y: parent.height / 2 - 2 + Math.sin(index * 2.094) * parent.height / 2.6
                                }
                            }
                        }
                        MouseArea {
                            id: submitArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.login()
                        }
                    }
                }

                // Hints: errors, Caps Lock
                Item {
                    width: field.width
                    height: 22 * root.ui
                    anchors.horizontalCenter: parent.horizontalCenter
                    Text {
                        anchors.centerIn: parent
                        text: root.message
                        color: "#f2777a"
                        font.family: root.fontFamily
                        font.pixelSize: 13 * root.ui
                        opacity: root.message !== "" ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                    }
                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        opacity: root.message === "" && keyboard.capsLock ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                        Image {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14; height: 14
                            sourceSize: Qt.size(28, 28)
                            source: "icons/capslock.svg"
                            opacity: 0.8
                        }
                        Text {
                            text: "Caps Lock is on"
                            color: "#c8c9ce"
                            font.family: root.fontFamily
                            font.pixelSize: 13 * root.ui
                        }
                    }
                }
            }
        }

        // ---- Other users (only if there are several) ------------------------
        Row {
            visible: root.users.length > 1
            anchors.horizontalCenter: parent.horizontalCenter
            y: card.y + card.height + 28 * root.ui
            opacity: root.intro * root.unlock
            enabled: root.unlock > 0.5
            spacing: 14 * root.ui
            Repeater {
                model: root.users
                delegate: Item {
                    required property int index
                    required property var modelData
                    width: 48 * root.ui
                    height: width
                    opacity: index === root.userIndex ? 1 : (switchArea.containsMouse ? 0.9 : 0.55)
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                    Avatar {
                        anchors.fill: parent
                        source: modelData.icon
                        name: modelData.realName
                        accent: root.accent
                        fontFamily: root.fontFamily
                        ring: index === root.userIndex ? 0.6 : 0
                    }
                    MouseArea {
                        id: switchArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.userIndex = index;
                            root.pickUser(index);
                            root.message = "";
                            root.setTyped("");
                            password.forceActiveFocus();
                        }
                    }
                }
            }
        }

        // ---- Bottom left: session and keyboard layout ---------------------------
        Row {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: 28 * root.ui
            spacing: 10
            opacity: root.intro * root.unlock
            enabled: root.unlock > 0.5
            Picker {
                icon: "session"
                entries: root.sessions
                currentIndex: root.sessionIndex
                accent: root.accent
                fontFamily: root.fontFamily
                onPicked: index => root.sessionIndex = index
            }
            Picker {
                icon: "keyboard"
                entries: {
                    const l = [];
                    for (let i = 0; i < keyboard.layouts.length; ++i)
                        l.push(keyboard.layouts[i].longName || keyboard.layouts[i].shortName);
                    return l;
                }
                currentIndex: keyboard.currentLayout
                accent: root.accent
                fontFamily: root.fontFamily
                onPicked: index => keyboard.currentLayout = index
            }
        }

        // ---- Bottom right: power ------------------------------------------------
        Row {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 24 * root.ui
            spacing: 6
            opacity: root.intro * root.unlock
            enabled: root.unlock > 0.5
            IconButton {
                icon: "suspend"; label: textConstants.suspend; fontFamily: root.fontFamily
                visible: sddm.canSuspend
                onClicked: sddm.suspend()
            }
            IconButton {
                icon: "reboot"; label: textConstants.reboot; fontFamily: root.fontFamily
                visible: sddm.canReboot
                onClicked: sddm.reboot()
            }
            IconButton {
                icon: "power"; label: textConstants.shutdown; fontFamily: root.fontFamily
                visible: sddm.canPowerOff
                onClicked: sddm.powerOff()
            }
        }

        // Host name, subtle, bottom center
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 34 * root.ui
            text: sddm.hostName
            color: "#6f7177"
            font.family: root.fontFamily
            font.pixelSize: 12 * root.ui
            font.letterSpacing: 1
            opacity: root.intro * root.unlock
            enabled: root.unlock > 0.5
        }
    }

    // Click: wake from the lock view (on this screen), otherwise focus the
    // password field again
    MouseArea {
        anchors.fill: parent
        z: root.locked ? 40 : -1
        onClicked: root.locked ? root.wake("") : (root.claim(), password.forceActiveFocus())
        onWheel: wheel => { if (root.locked) root.wake(""); }
    }
}
