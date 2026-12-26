/*
    Password field as on the ReBreeze sign-in screen: a pill with the
    password, a button that shows it while wanted, and the round submit
    button (an arrow; three turning dots while the password is checked).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Effects

FocusScope {
    id: field

    property alias text: input.text
    property string placeholder
    property string showLabel
    property string hideLabel
    property string submitLabel
    property color accent: "#60cdff"
    property real ui: 1
    property bool busy: false
    property bool error: false
    property bool reveal: false
    readonly property alias input: input
    readonly property bool fieldFocused: input.activeFocus

    signal accepted()
    signal edited()
    signal escapePressed()

    implicitWidth: 300 * ui
    implicitHeight: Math.max(36, 46 * ui)

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Qt.rgba(0.08, 0.08, 0.09, field.fieldFocused ? 0.62 : 0.5)
        border.width: field.fieldFocused || field.error ? 2 : 1
        border.color: field.error ? "#ff8f92"
                    : field.fieldFocused ? field.accent
                    : Qt.rgba(1, 1, 1, 0.28)
        Behavior on border.color { ColorAnimation { duration: 180 } }
        Behavior on color { ColorAnimation { duration: 180 } }
    }

    TextInput {
        id: input
        anchors.left: parent.left
        anchors.right: eye.left
        anchors.leftMargin: field.height * 0.42
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        focus: true
        activeFocusOnTab: true
        echoMode: field.reveal ? TextInput.Normal : TextInput.Password
        passwordCharacter: "●"
        // a password is never offered to input methods, word completion or the clipboard
        inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        color: "#ffffff"
        selectionColor: field.accent
        selectedTextColor: "#111214"
        font.pixelSize: Math.max(13, 15 * field.ui)
        font.letterSpacing: field.reveal ? 0 : 2
        clip: true
        enabled: !field.busy
        cursorVisible: activeFocus && field.visible
        onAccepted: field.accepted()
        onTextEdited: field.edited()
        Keys.onEscapePressed: field.escapePressed()

        Accessible.role: Accessible.EditableText
        Accessible.name: field.placeholder
        // Qt gives a hidden password field no name of its own: the description says what it is
        Accessible.description: field.placeholder
        Accessible.passwordEdit: !field.reveal
        Accessible.focusable: true

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: field.placeholder
            textFormat: Text.PlainText
            color: "#c4c6cc"
            font.pixelSize: input.font.pixelSize
            visible: input.text === "" && input.preeditText === ""
        }
    }

    // show the password while this is switched on
    Item {
        id: eye
        anchors.right: submit.left
        anchors.rightMargin: 2
        anchors.verticalCenter: parent.verticalCenter
        width: submit.width
        height: width
        visible: input.text !== "" && !field.busy
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.checkable: true
        Accessible.checked: field.reveal
        Accessible.name: field.reveal ? field.hideLabel : field.showLabel
        Accessible.onPressAction: field.reveal = !field.reveal
        Accessible.onToggleAction: field.reveal = !field.reveal
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "#ffffff"
            opacity: eyeArea.pressed ? 0.2 : (eyeArea.containsMouse || eye.activeFocus ? 0.12 : 0)
        }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            visible: eye.activeFocus
            border.width: 2
            border.color: field.accent
        }
        Image {
            anchors.centerIn: parent
            width: Math.round(parent.width * 0.52)
            height: width
            sourceSize: Qt.size(width * 2, height * 2)
            source: "../icons/" + (field.reveal ? "eye-off" : "eye") + ".svg"
            opacity: 0.9
        }
        MouseArea {
            id: eyeArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { field.reveal = !field.reveal; input.forceActiveFocus(); }
        }
        Keys.onReturnPressed: field.reveal = !field.reveal
        Keys.onEnterPressed: field.reveal = !field.reveal
        Keys.onSpacePressed: field.reveal = !field.reveal
        Keys.onEscapePressed: field.escapePressed()
    }

    Rectangle {
        id: submit
        anchors.right: parent.right
        anchors.rightMargin: Math.round(5 * field.ui)
        anchors.verticalCenter: parent.verticalCenter
        width: parent.height - 2 * Math.round(5 * field.ui)
        height: width
        radius: width / 2
        color: input.text !== "" || field.busy ? field.accent : Qt.rgba(1, 1, 1, 0.14)
        scale: submitArea.pressed ? 0.9 : 1
        activeFocusOnTab: true
        Behavior on color { ColorAnimation { duration: 180 } }
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }

        Accessible.role: Accessible.Button
        Accessible.name: field.submitLabel
        Accessible.onPressAction: field.accepted()

        Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            radius: width / 2
            color: "transparent"
            visible: submit.activeFocus
            border.width: 2
            border.color: "#ffffff"
        }
        Image {
            id: arrow
            anchors.centerIn: parent
            width: Math.round(parent.width * 0.5)
            height: width
            sourceSize: Qt.size(width * 2, height * 2)
            source: "../icons/arrow.svg"
            visible: !field.busy
            mirror: field.LayoutMirroring.enabled
            layer.enabled: input.text !== ""
            layer.effect: MultiEffect { colorization: 1; colorizationColor: "#111214" }
        }
        Item {
            anchors.centerIn: parent
            width: parent.width * 0.55
            height: width
            visible: field.busy
            RotationAnimation on rotation { from: 0; to: 360; duration: 900; loops: Animation.Infinite; running: field.busy && field.visible }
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
            onClicked: field.accepted()
        }
        Keys.onReturnPressed: field.accepted()
        Keys.onEnterPressed: field.accepted()
        Keys.onSpacePressed: field.accepted()
        Keys.onEscapePressed: field.escapePressed()
    }
}
