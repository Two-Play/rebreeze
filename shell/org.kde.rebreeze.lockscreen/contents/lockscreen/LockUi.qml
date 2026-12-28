/*
    ReBreeze – the lock screen itself, in two steps like the sign-in screen
    (sddm/rebreeze): a lock view with the sharp wallpaper, a large clock,
    the date and the media controls; a key press, click or swipe moves on
    to the sign-in view: blurred and dimmed wallpaper, user picture, name
    and password field, bottom left the keyboard layout, bottom right
    switch user and the power actions the session allows.

    Unlocking is the greeter's business: this file only passes the typed
    password to its `authenticator` (PAM) and leaves when that one says
    "unlocked". There is no other way out of here.

    Everything this file needs to load is plain Qt Quick. What comes from
    Plasma's private modules lives in parts/ and is loaded with a Loader:
    if a part fails after a Plasma update, the rest still works.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Effects
import "components"

FocusScope {
    id: ui

    // set by LockScreen.qml once the first frame is on screen
    property bool viewVisible: false

    // ---- Look ---------------------------------------------------------------
    readonly property real s: Math.max(0.6, Math.min(1.4, height / 1080))
    SystemPalette { id: palette; colorGroup: SystemPalette.Active }
    // the accent of the colour scheme, light enough for the dark, dimmed background
    readonly property color accent: {
        const c = palette.highlight;
        return Qt.hsla(c.hslHue, c.hslSaturation, Math.max(c.hslLightness, 0.64), 1);
    }
    readonly property color textColor: "#ffffff"
    readonly property color subtleColor: "#e3e4e8"
    readonly property color errorColor: "#ffb3b5"
    readonly property string domain: "rebreeze-lockscreen"

    // ---- State ----------------------------------------------------------------
    // false: lock view (clock), true: sign-in view (password)
    property bool prompt: false
    property real unlock: prompt ? 1 : 0
    Behavior on unlock { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }

    property string message: ""        // an error, e.g. the wrong password
    property string note: ""           // what PAM has to say (plain text)
    property int failures: 0
    property bool promptPending: false // PAM waits for an answer
    property string queued: ""         // typed before PAM asked: sent as soon as it does
    property bool noPassword: false    // unlocked without a question: only a button
    property int delayLeft: 0          // seconds of PAM's pause after failures
    property string confirm: ""        // "reboot" | "shutdown": asks first
    property bool sent: false          // an answer is with PAM, its verdict is not in yet
    readonly property bool checking: queued !== "" || sent
    readonly property bool inDelay: delayLeft > 0  // PAM pauses, nothing can be tried

    // optional parts (see parts/README.md); a test may put stand-ins here
    property var sessions: sessionsLoader.item
    property var capsLock: capsLoader.item
    property var keyboard: keyboardLoader.item
    readonly property var methods: methodsLoader.item
    readonly property bool passwordWanted: methods ? methods.passwordField : true
    readonly property bool expectingPrompt: methods ? methods.expectingPrompt : true
    readonly property bool showPamPrompt: methods ? methods.showPrompt : false

    Loader { id: sessionsLoader; source: "parts/Sessions.qml" }
    Loader { id: capsLoader; source: "parts/CapsLock.qml" }
    Loader { id: keyboardLoader; source: "parts/Keyboard.qml" }
    Loader {
        id: screenLoader
        source: "parts/ActiveScreen.qml"
        // the pointer went to another screen: back to the lock view here
        readonly property bool active_: item ? item.active : true
        onActive_Changed: if (!active_ && Shared.password === "") ui.sleep()
    }
    Connections {
        target: ui.sessions
        ignoreUnknownSignals: true
        function onAboutToSuspend() { ui.sleep(); }
    }

    // ---- Unlocking (the greeter's authenticator) ------------------------------
    property bool noteIsError: false
    function setNote(text, isError) {
        if (!text) return;
        note = text;
        noteIsError = isError === true;
    }
    function submit() {
        if (confirm !== "" || noPassword || !passwordWanted) return;
        const typed = Shared.password;
        field.reveal = false;
        message = "";
        note = "";
        touch();
        if (promptPending && !inDelay) {
            promptPending = false;
            sent = true;
            authenticator.respond(typed);
        } else {
            // PAM has not asked yet (or pauses after failures): keep it until it does
            queued = typed;
            authenticator.startAuthenticating();
        }
    }
    function sendQueued() {
        if (queued === "" || !promptPending || inDelay) return;
        const typed = queued;
        queued = "";
        promptPending = false;
        sent = true;
        authenticator.respond(typed);
    }
    onInDelayChanged: if (!inDelay) Qt.callLater(sendQueued)
    // PAM's pause, counted here: the greeter does not announce its end
    Timer {
        interval: 1000
        repeat: true
        running: ui.delayLeft > 0
        onTriggered: ui.delayLeft -= 1
    }

    property bool failureShown: false
    function wrongPassword() {
        failures += 1;
        sent = false;
        queued = "";
        Shared.password = "";
        message = failures < 3
            ? i18nd(domain, "Wrong password. Try again.")
            : i18nd(domain, "Wrong password. Check Caps Lock and the keyboard layout.");
        shake.restart();
        wake("");
    }

    Connections {
        target: authenticator
        ignoreUnknownSignals: true

        function onFailed(kind) {
            if (kind != 0)      // fingerprint, smart card, …: they report on their own line
                return;
            // after a pause of PAM's the failure was shown when the pause began
            if (!ui.failureShown) ui.wrongPassword();
            ui.failureShown = false;
            ui.promptPending = false;
            authenticator.startAuthenticating();
        }
        function onSucceeded() {
            // stops every authentication still running (fingerprint reader, time-outs)
            authenticator.stopAuthenticating();
            if (!ui.expectingPrompt || authenticator.hadPrompt) {
                Qt.quit();      // the greeter leaves only if PAM really unlocked
            } else {
                // an account without a password: PAM agreed without asking. Not
                // unlocked by showing the screen alone, a button has to be pressed.
                ui.noPassword = true;
                ui.wake("");
            }
        }
        function onInfoMessageChanged() { ui.setNote(authenticator.infoMessage); }
        function onErrorMessageChanged() { ui.setNote(authenticator.errorMessage, true); }
        function onPromptChanged() {
            if (!authenticator.prompt) return;
            ui.sent = false;
            ui.promptPending = true;
            ui.setNote(authenticator.prompt);
            Qt.callLater(ui.sendQueued);
        }
        function onPromptForSecretChanged() {
            if (!authenticator.promptForSecret) return;
            ui.sent = false;
            ui.promptPending = true;
            field.reveal = false;
            if (ui.showPamPrompt) ui.setNote(authenticator.promptForSecret);
            // not from inside this signal: the greeter accepts an answer only
            // once it has finished announcing the question
            Qt.callLater(ui.sendQueued);
        }
        function onLoginFailedDelayStarted(kind, which, microseconds) {
            if (kind != 0) return;
            // PAM pauses after a wrong password and reports the failure only
            // afterwards: say so now, and for how long nothing can be tried
            ui.delayLeft = Math.ceil(microseconds / 1000000);
            if (ui.sent) {
                ui.wrongPassword();
                ui.failureShown = true;
            }
        }
        // only of a method this computer has (as Plasma's own lock screen does)
        function onNoninteractiveInfo(kind, which) { if (authenticator.authenticatorTypes & kind) other.say(which ? which.infoMessage : "", false); }
        function onNoninteractiveError(kind, which) { if (authenticator.authenticatorTypes & kind) other.say(which ? which.errorMessage : "", true); }
    }
    // keeps the authentication going for as long as the sign-in view shows
    Timer {
        interval: 1000
        repeat: true
        running: ui.prompt && ui.viewVisible && !authenticator.unlocked
        onTriggered: authenticator.startAuthenticating()
    }
    onPromptChanged: {
        if (prompt) {
            authenticator.startAuthenticating();
        } else {
            authenticator.stopAuthenticating();
            promptPending = false;
            sent = false;
            failureShown = false;
        }
    }

    // ---- Lock view <-> sign-in view ---------------------------------------------
    function wake(text) {
        if (Window.window) Window.window.requestActivate();
        prompt = true;
        if (confirm === "") focusMain();
        if (text && passwordWanted && !noPassword && !checking) Shared.password += text;
        touch();
    }
    function focusMain() {
        if (noPassword) unlockButton.forceActiveFocus();
        else if (passwordWanted) field.input.forceActiveFocus();
        else card.forceActiveFocus();
    }
    function sleep() {
        Shared.password = "";
        queued = "";
        message = "";
        note = "";
        confirm = "";
        field.reveal = false;
        prompt = false;
        lockKeys.forceActiveFocus();
    }
    // a typed, unsent password does not stay for ever
    property int idleRounds: 0
    function touch() { idleRounds = 0; idle.restart(); }
    Timer {
        id: idle
        interval: 30000
        onTriggered: {
            if (!ui.prompt) return;
            if (ui.checking) { restart(); return; }
            if ((Shared.password === "" && ui.confirm === "") || ++ui.idleRounds >= 4) ui.sleep();
            else restart();
        }
    }

    Item {
        id: lockKeys
        focus: true
        Accessible.role: Accessible.Pane
        Accessible.name: i18nd(ui.domain, "Screen locked. Press a key to sign in.")
        Accessible.focusable: true
        Keys.onPressed: event => {
            if (ui.prompt) {
                // focus was lost (e.g. the last focused control went away)
                if (event.key === Qt.Key_Escape) ui.sleep(); else ui.focusMain();
                return;
            }
            if (event.key === Qt.Key_Escape)   // the greeter switches the screen off
                return;
            const t = event.text;
            const printable = t.length === 1 && t.charCodeAt(0) > 32 && t.charCodeAt(0) !== 127;
            ui.wake(printable ? t : "");
            event.accepted = true;
        }
    }

    // ---- Background ---------------------------------------------------------------
    // The greeter puts the wallpaper item behind everything. Without one: our own
    // dark gradient.
    readonly property Item wallpaperItem: (typeof wallpaper !== "undefined" && wallpaper) ? wallpaper : null
    Rectangle {
        anchors.fill: parent
        visible: ui.wallpaperItem === null
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#1b1c20" }
            GradientStop { position: 1.0; color: "#0b0c0e" }
        }
    }
    ShaderEffectSource {
        id: wallpaperTexture
        anchors.fill: parent
        sourceItem: ui.wallpaperItem
        visible: false
        live: true
        // the blur needs no detail: a small texture is enough and quick
        textureSize: Qt.size(Math.max(64, Math.round(ui.width / 3)), Math.max(64, Math.round(ui.height / 3)))
    }
    MultiEffect {
        anchors.fill: parent
        source: wallpaperTexture
        visible: ui.wallpaperItem !== null && ui.unlock > 0
        opacity: ui.unlock
        blurEnabled: true
        blur: 1.0
        blurMax: 64
        blurMultiplier: 1.4
        saturation: 0.2
        autoPaddingEnabled: false
    }
    Rectangle {
        anchors.fill: parent
        color: "#0b0c0e"
        opacity: 0.18 + 0.37 * ui.unlock
    }

    // Click, wheel or swipe: wake from the lock view; on the sign-in view put
    // the keyboard back into the password field
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: ui.prompt || moved ? Qt.ArrowCursor : Qt.BlankCursor
        property bool moved: false
        onPositionChanged: moved = true
        onPressed: {
            if (!ui.prompt) ui.wake("");
            else if (ui.confirm === "") { ui.focusMain(); ui.touch(); }
        }
        onWheel: wheel => { if (!ui.prompt) ui.wake(""); }
    }

    // ---- Lock view: clock, date, media, hint ---------------------------------------
    property date now: new Date()
    Timer {
        interval: 1000
        running: ui.viewVisible
        repeat: true
        triggeredOnStart: true
        onTriggered: ui.now = new Date()
    }
    readonly property bool clockWanted: config.alwaysShowClock !== false && !(config.hideClockWhenIdle === true)

    MultiEffect {
        source: clock
        anchors.fill: clock
        shadowEnabled: true
        shadowColor: "#000000"
        shadowOpacity: 0.6
        shadowBlur: 0.9
        shadowVerticalOffset: 2
        opacity: clock.opacity
        visible: clock.visible
    }
    Column {
        id: clock
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.14 - parent.height * 0.1 * ui.unlock
        opacity: ui.clockWanted ? 1 - ui.unlock : 0
        visible: opacity > 0
        spacing: 2 * ui.s

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(ui.now, Qt.locale().timeFormat(Locale.ShortFormat))
            textFormat: Text.PlainText
            color: ui.textColor
            font.pixelSize: 136 * ui.s
            font.weight: Font.DemiBold
            font.letterSpacing: -3 * ui.s
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDate(ui.now, Qt.locale(), Locale.LongFormat)
            textFormat: Text.PlainText
            color: ui.textColor
            font.pixelSize: Math.max(14, 22 * ui.s)
            font.weight: Font.Medium
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }
    }

    Loader {
        id: mediaLoader
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.76 + parent.height * 0.05 * ui.unlock
        active: config.showMediaControls !== false
        source: "parts/Media.qml"
        opacity: 1 - ui.unlock
        visible: opacity > 0 && status === Loader.Ready
        enabled: !ui.prompt
        onLoaded: { item.ui = Qt.binding(() => ui.s); item.accent = Qt.binding(() => ui.accent); }
        Connections {
            target: mediaLoader.item
            ignoreUnknownSignals: true
            function onUsed() { ui.touch(); }
        }
    }

    Text {
        id: hint
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.max(18, 34 * ui.s)
        visible: opacity > 0
        text: i18nd(ui.domain, "Press any key or click to sign in")
        textFormat: Text.PlainText
        color: ui.textColor
        style: Text.Raised
        styleColor: "#99000000"
        font.pixelSize: Math.max(12, 13 * ui.s)
        font.letterSpacing: 0.5
        opacity: (1 - ui.unlock) * pulse.value
        QtObject { id: pulse; property real value: 0.9 }
        SequentialAnimation {
            running: !ui.prompt && ui.viewVisible
            loops: Animation.Infinite
            NumberAnimation { target: pulse; property: "value"; to: 0.55; duration: 1600; easing.type: Easing.InOutSine }
            NumberAnimation { target: pulse; property: "value"; to: 0.9; duration: 1600; easing.type: Easing.InOutSine }
        }
    }

    // ---- Sign-in view ---------------------------------------------------------------
    FocusScope {
        id: card
        visible: opacity > 0
        enabled: ui.prompt && ui.confirm === ""
        width: Math.min(parent.width - 32, Math.max(300, 380 * ui.s))
        height: column.implicitHeight
        x: (parent.width - width) / 2 + shakeOffset
        // centred, and never under the bottom row of buttons
        y: Math.max(8, Math.min(parent.height * 0.5 - height * 0.5, footerTop - height - 8)) + 50 * ui.s * (1 - ui.unlock)
        opacity: ui.unlock
        property real shakeOffset: 0
        readonly property real footerTop: powerRow.y

        Accessible.role: Accessible.Pane
        Accessible.name: i18nd(ui.domain, "Sign in")

        SequentialAnimation {
            id: shake
            NumberAnimation { target: card; property: "shakeOffset"; to: -14; duration: 50; easing.type: Easing.OutQuad }
            NumberAnimation { target: card; property: "shakeOffset"; to: 12; duration: 80; easing.type: Easing.InOutQuad }
            NumberAnimation { target: card; property: "shakeOffset"; to: -8; duration: 70; easing.type: Easing.InOutQuad }
            NumberAnimation { target: card; property: "shakeOffset"; to: 4; duration: 60; easing.type: Easing.InOutQuad }
            NumberAnimation { target: card; property: "shakeOffset"; to: 0; duration: 60; easing.type: Easing.OutQuad }
        }

        Column {
            id: column
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            spacing: Math.max(8, 14 * ui.s)

            Avatar {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(64, 120 * ui.s)
                height: width
                // test for a picture first: no broken image for a missing file
                source: kscreenlocker_userImage
                        ? "file://" + String(kscreenlocker_userImage).split("/").map(encodeURIComponent).join("/") : ""
                name: String(kscreenlocker_userName)
                accent: ui.accent
                ring: field.fieldFocused ? 1 : 0
                Behavior on ring { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, parent.width)
                elide: Text.ElideRight
                text: String(kscreenlocker_userName)
                textFormat: Text.PlainText
                color: ui.textColor
                font.pixelSize: Math.max(16, 22 * ui.s)
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }

            PasswordField {
                id: field
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, Math.max(260, 300 * ui.s))
                ui: ui.s
                accent: ui.accent
                visible: ui.passwordWanted && !ui.noPassword
                focus: visible
                enabled: !ui.checking
                busy: ui.checking
                error: ui.message !== ""
                placeholder: i18nd(ui.domain, "Password")
                showLabel: i18nd(ui.domain, "Show password")
                hideLabel: i18nd(ui.domain, "Hide password")
                submitLabel: i18nd(ui.domain, "Unlock")
                text: Shared.password
                onTextChanged: if (Shared.password !== text) Shared.password = text
                onEdited: { ui.message = ""; ui.note = ""; ui.touch(); }
                onAccepted: ui.submit()
                onEscapePressed: { if (text === "") ui.sleep(); else { Shared.password = ""; ui.message = ""; } }
            }

            // a way to unlock without a password field (fingerprint, …)
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: !ui.passwordWanted && !ui.noPassword
                text: i18nd(ui.domain, "Waiting for the chosen way to unlock …")
                textFormat: Text.PlainText
                color: ui.subtleColor
                font.pixelSize: Math.max(13, 14 * ui.s)
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }

            // an account without a password
            Rectangle {
                id: unlockButton
                anchors.horizontalCenter: parent.horizontalCenter
                visible: ui.noPassword
                width: Math.max(160, unlockText.implicitWidth + 48)
                height: Math.max(36, 44 * ui.s)
                radius: height / 2
                color: unlockArea.pressed ? Qt.darker(ui.accent, 1.15) : ui.accent
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: unlockText.text
                Accessible.onPressAction: Qt.quit()
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -4
                    radius: height / 2
                    color: "transparent"
                    border.width: 2
                    border.color: "#ffffff"
                    visible: unlockButton.activeFocus
                }
                Text {
                    id: unlockText
                    anchors.centerIn: parent
                    text: i18nd(ui.domain, "Unlock")
                    textFormat: Text.PlainText
                    color: "#111214"
                    font.pixelSize: Math.max(13, 15 * ui.s)
                    font.weight: Font.DemiBold
                }
                MouseArea { id: unlockArea; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.quit() }
                Keys.onReturnPressed: Qt.quit()
                Keys.onEnterPressed: Qt.quit()
                Keys.onSpacePressed: Qt.quit()
                Keys.onEscapePressed: ui.sleep()
            }

            // ---- Messages: error, PAM's own words, caps lock ---------------------
            Column {
                id: messages
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                spacing: 4

                Text {
                    id: errorText
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    visible: text !== ""
                    text: ui.message
                    textFormat: Text.PlainText
                    color: ui.errorColor
                    font.pixelSize: Math.max(13, 14 * ui.s)
                    font.weight: Font.Medium
                    Accessible.role: Accessible.AlertMessage
                    Accessible.name: text
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    // the usual short pause after a wrong password needs no countdown
                    visible: ui.delayLeft >= 3
                    text: i18ndp(ui.domain, "You can try again in %1 second.", "You can try again in %1 seconds.", ui.delayLeft)
                    textFormat: Text.PlainText
                    color: ui.errorColor
                    font.pixelSize: Math.max(13, 14 * ui.s)
                    Accessible.role: Accessible.AlertMessage
                    Accessible.name: text
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    visible: text !== ""
                    text: ui.note
                    textFormat: Text.PlainText     // PAM's text
                    color: ui.noteIsError ? ui.errorColor : ui.textColor
                    font.pixelSize: Math.max(13, 14 * ui.s)
                    Accessible.role: ui.noteIsError ? Accessible.AlertMessage : Accessible.StaticText
                    Accessible.name: text
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    visible: ui.capsLock ? ui.capsLock.on === true : false
                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14; height: 14
                        sourceSize: Qt.size(28, 28)
                        source: "icons/capslock.svg"
                    }
                    Text {
                        text: i18nd(ui.domain, "Caps Lock is on")
                        textFormat: Text.PlainText
                        color: ui.textColor
                        font.pixelSize: Math.max(13, 13 * ui.s)
                        Accessible.role: Accessible.StaticText
                        Accessible.name: text
                    }
                }
                // fingerprint reader, smart card: what the greeter reports about them
                Row {
                    id: other
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    property string said: ""
                    property bool failed: false
                    function say(text, isError) {
                        if (!text) return;
                        said = text; failed = isError;
                        if (isError) forget.restart(); else forget.stop();
                    }
                    readonly property bool fingerprint: (authenticator.authenticatorTypes & 1) !== 0
                    // a method that has gone takes its words with it. Without
                    // a reader the stack for the fingerprint starts, says
                    // something (Fedora: pam_debug's "auth=authinfo_unavail")
                    // and ends; that line stood below the field for good.
                    // A failure stays for its five seconds.
                    readonly property int methods: authenticator.authenticatorTypes
                    onMethodsChanged: if (methods === 0 && !failed) said = ""
                    visible: fingerprint || (said !== "" && (failed || methods !== 0))
                    Timer { id: forget; interval: 5000; onTriggered: { other.said = ""; other.failed = false; } }
                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16; height: 16
                        sourceSize: Qt.size(32, 32)
                        source: "icons/fingerprint.svg"
                        visible: other.fingerprint
                    }
                    Text {
                        width: Math.min(implicitWidth, messages.width - 24)
                        wrapMode: Text.WordWrap
                        text: other.said !== "" ? other.said : i18nd(ui.domain, "or put your finger on the reader")
                        textFormat: Text.PlainText     // may be PAM's text
                        color: other.failed ? ui.errorColor : ui.subtleColor
                        font.pixelSize: Math.max(13, 13 * ui.s)
                        Accessible.role: other.failed ? Accessible.AlertMessage : Accessible.StaticText
                        Accessible.name: text
                    }
                }
            }

            Loader {
                id: methodsLoader
                anchors.horizontalCenter: parent.horizontalCenter
                source: "parts/AuthMethods.qml"
                visible: status === Loader.Ready && item.visible
                height: visible ? implicitHeight : 0
                onLoaded: { item.ui = Qt.binding(() => ui.s); item.accent = Qt.binding(() => ui.accent); }
                Connections {
                    target: methodsLoader.item
                    ignoreUnknownSignals: true
                    function onPicked() {
                        ui.message = ""; ui.note = ""; ui.queued = ""; ui.promptPending = false; ui.sent = false;
                        Shared.password = "";
                        ui.focusMain(); ui.touch();
                    }
                    function onDefunct() {
                        ui.message = i18nd(ui.domain, "This way to unlock does not work at the moment. Choose another one.");
                    }
                }
            }
        }
    }

    // ---- Bottom left: keyboard layout, battery -----------------------------------
    Row {
        id: leftRow
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: Math.max(12, 24 * ui.s)
        spacing: 10
        opacity: ui.unlock
        visible: opacity > 0
        enabled: ui.prompt && ui.confirm === ""

        IconButton {
            id: layoutButton
            anchors.verticalCenter: parent.verticalCenter
            visible: ui.keyboard ? ui.keyboard.count > 1 : false
            accent: ui.accent
            icon: "keyboard"
            label: ui.keyboard ? i18nd(ui.domain, "Keyboard layout: %1. Switch to the next one", ui.keyboard.longName) : ""
            onClicked: { ui.keyboard.next(); ui.touch(); }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: layoutButton.visible
            text: ui.keyboard ? String(ui.keyboard.shortName).toUpperCase() : ""
            textFormat: Text.PlainText
            color: ui.textColor
            font.pixelSize: Math.max(12, 13 * ui.s)
            font.weight: Font.Medium
        }
        Loader {
            anchors.verticalCenter: parent.verticalCenter
            source: "parts/Battery.qml"
            onLoaded: item.ui = Qt.binding(() => ui.s)
        }
    }

    // ---- Bottom right: switch user, power -------------------------------------------
    Row {
        id: powerRow
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Math.max(12, 24 * ui.s)
        spacing: 6
        opacity: ui.unlock
        visible: opacity > 0
        enabled: ui.prompt && ui.confirm === ""

        IconButton {
            icon: "switch-user"; accent: ui.accent
            label: i18nd(ui.domain, "Switch user")
            visible: ui.sessions ? ui.sessions.canSwitchUser === true : false
            onClicked: { ui.touch(); ui.sessions.switchUser(); }
        }
        IconButton {
            icon: "suspend"; accent: ui.accent
            label: i18nd(ui.domain, "Sleep")
            visible: ui.sessions ? ui.sessions.canSuspend === true : false
            onClicked: ui.sessions.suspend()
        }
        IconButton {
            icon: "hibernate"; accent: ui.accent
            label: i18nd(ui.domain, "Hibernate")
            visible: ui.sessions ? ui.sessions.canHibernate === true : false
            onClicked: ui.sessions.hibernate()
        }
        IconButton {
            id: rebootButton
            icon: "reboot"; accent: ui.accent
            label: i18nd(ui.domain, "Restart")
            visible: ui.sessions ? ui.sessions.canReboot === true : false
            onClicked: ui.ask("reboot")
        }
        IconButton {
            id: shutdownButton
            icon: "power"; accent: ui.accent
            label: i18nd(ui.domain, "Shut down")
            visible: ui.sessions ? ui.sessions.canShutdown === true : false
            onClicked: ui.ask("shutdown")
        }
    }

    // ---- Restart / shut down: asks first ---------------------------------------------
    // The session is locked, programs are still open in it: no restart on one click.
    function ask(what) {
        confirm = what;
        touch();
        cancelButton.forceActiveFocus();
    }
    function answer(yes) {
        const what = confirm;
        confirm = "";
        if (yes && sessions) {
            if (what === "reboot") sessions.reboot();
            else if (what === "shutdown") sessions.shutdown();
        }
        (what === "reboot" ? rebootButton : shutdownButton).forceActiveFocus();
    }
    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: ui.confirm !== "" ? 0.45 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        MouseArea { anchors.fill: parent; hoverEnabled: true; onPressed: cancelButton.forceActiveFocus() }
    }
    FocusScope {
        id: confirmBox
        visible: ui.confirm !== ""
        enabled: visible
        anchors.centerIn: parent
        width: Math.min(parent.width - 32, 420)
        height: confirmColumn.implicitHeight + 44
        Accessible.role: Accessible.AlertMessage
        Accessible.name: confirmTitle.text + " " + confirmText.text

        Rectangle {
            anchors.fill: parent
            radius: 14
            color: "#f01c1d21"
            border.width: 1
            border.color: "#33ffffff"
        }
        Column {
            id: confirmColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 22
            spacing: 10
            Text {
                id: confirmTitle
                width: parent.width
                wrapMode: Text.WordWrap
                text: ui.confirm === "reboot" ? i18nd(ui.domain, "Restart the computer?") : i18nd(ui.domain, "Shut down the computer?")
                textFormat: Text.PlainText
                color: ui.textColor
                font.pixelSize: 18
                font.weight: Font.DemiBold
            }
            Text {
                id: confirmText
                width: parent.width
                wrapMode: Text.WordWrap
                text: i18nd(ui.domain, "The session is locked and programs may still be open in it. Changes that were not saved are lost.")
                textFormat: Text.PlainText
                color: ui.subtleColor
                font.pixelSize: 14
            }
            Row {
                anchors.right: parent.right
                spacing: 8
                topPadding: 6
                component DialogButton: Rectangle {
                    id: dialogButton
                    property string text
                    property bool primary: false
                    signal clicked()
                    width: Math.max(96, buttonText.implicitWidth + 32)
                    height: 36
                    radius: 6
                    color: primary ? (buttonArea.pressed ? Qt.darker(ui.accent, 1.15) : ui.accent)
                                   : (buttonArea.pressed ? "#40ffffff" : buttonArea.containsMouse ? "#33ffffff" : "#24ffffff")
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: text
                    Accessible.onPressAction: dialogButton.clicked()
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -3
                        radius: 9
                        color: "transparent"
                        border.width: 2
                        border.color: dialogButton.primary ? "#ffffff" : ui.accent
                        visible: dialogButton.activeFocus
                    }
                    Text {
                        id: buttonText
                        anchors.centerIn: parent
                        text: dialogButton.text
                        textFormat: Text.PlainText
                        color: dialogButton.primary ? "#111214" : ui.textColor
                        font.pixelSize: 14
                        font.weight: dialogButton.primary ? Font.DemiBold : Font.Normal
                    }
                    MouseArea { id: buttonArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: dialogButton.clicked() }
                    Keys.onReturnPressed: clicked()
                    Keys.onEnterPressed: clicked()
                    Keys.onSpacePressed: clicked()
                    Keys.onEscapePressed: ui.answer(false)
                }
                DialogButton {
                    id: cancelButton
                    text: i18nd(ui.domain, "Cancel")
                    onClicked: ui.answer(false)
                    KeyNavigation.tab: okButton
                    KeyNavigation.backtab: okButton
                    KeyNavigation.right: okButton
                }
                DialogButton {
                    id: okButton
                    primary: true
                    text: ui.confirm === "reboot" ? i18nd(ui.domain, "Restart") : i18nd(ui.domain, "Shut down")
                    onClicked: ui.answer(true)
                    KeyNavigation.tab: cancelButton
                    KeyNavigation.backtab: cancelButton
                    KeyNavigation.left: cancelButton
                }
            }
        }
    }

    // ---- Volume / brightness display ---------------------------------------------------
    Loader {
        z: 2
        active: ui.viewVisible
        source: "parts/Osd.qml"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.max(60, 90 * ui.s)
    }

    // fade in from black when the screen locks
    Rectangle {
        anchors.fill: parent
        color: "black"
        z: 50
        opacity: ui.viewVisible ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
    }
}
