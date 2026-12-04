/*
    Anthrazit – Anmeldebildschirm für SDDM (Qt 6).

    Aufbau: große, ruhige Uhr oben, darunter eine Acryl-Karte mit Benutzerbild,
    Name und Passwortfeld; unten links Sitzung und Tastaturlayout, unten
    rechts Bereitschaft/Neustart/Ausschalten.
    Animationen: Uhr und Karte gleiten beim Start herein, die Karte schüttelt
    sich bei falschem Passwort, bei Erfolg blendet alles ins Schwarze aus.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Effects
import "components"

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: "black"

    // ---- Einstellungen aus theme.conf --------------------------------------
    function cfg(key, fallback) {
        let v = config[key];
        // SDDM liest Werte mit Komma als Liste – wieder zusammensetzen
        if (Array.isArray(v) || (v && typeof v === "object" && v.length !== undefined)) v = Array.from(v).join(", ");
        return (v === undefined || v === null || v === "") ? fallback : v;
    }
    readonly property color accent: cfg("accent", "#8fb4ff")
    readonly property string fontFamily: cfg("font", "Inter")
    readonly property bool isPrimary: typeof primaryScreen === "undefined" ? true : primaryScreen
    readonly property real ui: Math.max(0.8, Math.min(1.4, height / 1080))   // Maßstab

    // ---- Benutzer und Sitzungen einsammeln ---------------------------------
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

    // ---- Anmelden ------------------------------------------------------------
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
            root.message = "Das Passwort ist falsch.";
            password.text = "";
            password.forceActiveFocus();
            shake.restart();
        }
        function onLoginSucceeded() {
            outro.start();
        }
        function onInformationMessage(msg) { root.message = msg; }
    }

    // ---- Uhrzeit ---------------------------------------------------------------
    property date now: new Date()
    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.now = new Date() }

    // ---- Hintergrund -----------------------------------------------------------
    Background {
        id: background
        anchors.fill: parent
        accent: root.accent
        image: root.cfg("background", "")
        blur: Number(root.cfg("blur", 1.0))
        dim: Number(root.cfg("dim", 0.3))
    }

    // ---- Start- und Endanimation ---------------------------------------------
    property real intro: 0
    NumberAnimation on intro { from: 0; to: 1; duration: 1100; easing.type: Easing.OutCubic; running: true }
    Rectangle {                       // Einblenden aus Schwarz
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

        // ---- Uhr ---------------------------------------------------------------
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
            y: parent.height * 0.13 - 24 * (1 - root.intro)
            opacity: root.intro
            spacing: 2 * root.ui

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(root.now, root.cfg("clockFormat", "HH:mm"))
                color: "#f4f4f5"
                font.family: root.fontFamily
                font.pixelSize: 120 * root.ui
                font.weight: Font.Bold
                font.letterSpacing: -4
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.locale().toString(root.now, root.cfg("dateFormat", "dddd, d. MMMM"))
                color: "#c8c9ce"
                font.family: root.fontFamily
                font.pixelSize: 20 * root.ui
                font.weight: Font.Medium
                font.letterSpacing: 0.3
            }
        }

        // ---- Anmeldekarte (nur auf dem Hauptbildschirm) -------------------------
        Item {
            id: card
            visible: root.isPrimary
            width: 380 * root.ui
            height: cardColumn.implicitHeight + 56 * root.ui
            x: (parent.width - width) / 2 + shakeOffset
            y: parent.height * 0.5 - height * 0.32 + 40 * (1 - root.intro)
            opacity: Math.max(0, root.intro * 1.3 - 0.3)
            property real shakeOffset: 0

            SequentialAnimation {
                id: shake
                NumberAnimation { target: card; property: "shakeOffset"; to: -14; duration: 50; easing.type: Easing.OutQuad }
                NumberAnimation { target: card; property: "shakeOffset"; to: 12; duration: 80; easing.type: Easing.InOutQuad }
                NumberAnimation { target: card; property: "shakeOffset"; to: -8; duration: 70; easing.type: Easing.InOutQuad }
                NumberAnimation { target: card; property: "shakeOffset"; to: 4; duration: 60; easing.type: Easing.InOutQuad }
                NumberAnimation { target: card; property: "shakeOffset"; to: 0; duration: 60; easing.type: Easing.OutQuad }
            }

            // Acryl: weichgezeichneter Hintergrund hinter der Karte
            ShaderEffectSource {
                id: behind
                sourceItem: background
                sourceRect: Qt.rect(card.x, card.y, card.width, card.height)
                visible: false
                live: true
            }
            Rectangle {
                id: cardMask
                anchors.fill: parent
                radius: 24 * root.ui
                visible: false
                layer.enabled: true
            }
            MultiEffect {
                anchors.fill: parent
                source: behind
                blurEnabled: true
                blur: 1.0
                blurMax: 64
                saturation: 0.35
                brightness: 0.04
                maskEnabled: true
                maskSource: cardMask
            }
            Rectangle {
                anchors.fill: parent
                radius: cardMask.radius
                color: Qt.rgba(0.11, 0.115, 0.13, 0.42)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.12)
            }

            Column {
                id: cardColumn
                anchors.horizontalCenter: parent.horizontalCenter
                y: 32 * root.ui
                spacing: 14 * root.ui

                Avatar {
                    id: avatar
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 104 * root.ui
                    height: width
                    source: root.user.icon
                    name: root.user.realName
                    accent: root.accent
                    fontFamily: root.fontFamily
                    ring: password.activeFocus ? 1 : 0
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

                // ---- Passwortfeld ----------------------------------------------
                Rectangle {
                    id: field
                    width: 300 * root.ui
                    height: 46 * root.ui
                    anchors.horizontalCenter: parent.horizontalCenter
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, password.activeFocus ? 0.09 : 0.06)
                    border.width: 1
                    border.color: root.message !== "" ? "#f2777a"
                                : password.activeFocus ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.85)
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
                        focus: root.isPrimary
                        enabled: !root.busy
                        onAccepted: root.login()
                        onTextEdited: { root.message = ""; typePulse.restart(); }
                        Keys.onEscapePressed: text = ""

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Passwort"
                            color: "#8e9096"
                            font.family: root.fontFamily
                            font.pixelSize: 15 * root.ui
                            visible: password.text === ""
                        }
                    }

                    // Anmelden-Knopf: Pfeil, beim Prüfen ein drehender Ring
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

                // Hinweise: Fehler, Feststelltaste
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
                            text: "Feststelltaste ist aktiv"
                            color: "#c8c9ce"
                            font.family: root.fontFamily
                            font.pixelSize: 13 * root.ui
                        }
                    }
                }
            }
        }

        // ---- Weitere Benutzer (nur wenn es mehrere gibt) ------------------------
        Row {
            visible: root.isPrimary && root.users.length > 1
            anchors.horizontalCenter: parent.horizontalCenter
            y: card.y + card.height + 28 * root.ui
            opacity: root.intro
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
                            root.message = "";
                            password.text = "";
                            password.forceActiveFocus();
                        }
                    }
                }
            }
        }

        // ---- Unten links: Sitzung und Tastaturlayout ---------------------------
        Row {
            visible: root.isPrimary
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: 28 * root.ui
            spacing: 10
            opacity: root.intro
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

        // ---- Unten rechts: Energie ------------------------------------------------
        Row {
            visible: root.isPrimary
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 24 * root.ui
            spacing: 6
            opacity: root.intro
            IconButton {
                icon: "suspend"; label: "Bereitschaft"; fontFamily: root.fontFamily
                visible: sddm.canSuspend
                onClicked: sddm.suspend()
            }
            IconButton {
                icon: "reboot"; label: "Neu starten"; fontFamily: root.fontFamily
                visible: sddm.canReboot
                onClicked: sddm.reboot()
            }
            IconButton {
                icon: "power"; label: "Ausschalten"; fontFamily: root.fontFamily
                visible: sddm.canPowerOff
                onClicked: sddm.powerOff()
            }
        }

        // Rechnername dezent unten mittig
        Text {
            visible: root.isPrimary
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 34 * root.ui
            text: sddm.hostName
            color: "#6f7177"
            font.family: root.fontFamily
            font.pixelSize: 12 * root.ui
            font.letterSpacing: 1
            opacity: root.intro
        }
    }

    // Klick ins Leere: Passwortfeld wieder fokussieren
    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: password.forceActiveFocus()
    }
}
