/*
    The password prompt for one polkit request, laid out as a
    calm credential prompt: the app's icon and what it wants to
    do on top, the details folded away, who authenticates, the password
    field, and the buttons in a band at the bottom.

    Created by the agent (agent.cpp) with the request; it closes the
    window when the request is finished.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.PolkitAgent
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: win

    required property Request request
    // the details are open (tests)
    property alias detailsOpen: detailsButton.checked
    readonly property var identities: request.identities
    // without an open question (the helper gave up early) a new attempt can be started with "Authenticate"
    readonly property bool canAnswer: !request.busy && request.result === ""

    title: i18n("Authentication required")
    flags: Qt.Dialog | Qt.WindowStaysOnTopHint
    visible: true
    color: Style.windowBackground
    WindowGlass { window: win }

    width: Kirigami.Units.gridUnit * 27
    // as tall as the content (never 0: Wayland refuses an empty window)
    readonly property int contentHeight: Math.max(Kirigami.Units.gridUnit * 8, Math.ceil(layout.implicitHeight))
    height: contentHeight
    minimumWidth: Kirigami.Units.gridUnit * 27
    maximumWidth: Kirigami.Units.gridUnit * 27
    minimumHeight: contentHeight
    maximumHeight: contentHeight

    function submit() {
        if (!canAnswer || (field.text === "" && !request.echo)) return;
        request.authenticate(field.text);
    }

    onClosing: request.cancel()
    Shortcut {
        sequences: [StandardKey.Cancel]
        onActivated: win.request.cancel()
    }
    Connections {
        target: win.request
        // a wrong password: empty the field and shake it, like a sign-in screen
        function onFailed() {
            field.clear();
            shake.restart();
        }
        function onStateChanged() {
            if (win.canAnswer) field.forceActiveFocus();
        }
    }
    Component.onCompleted: {
        requestActivate();
        field.forceActiveFocus();
    }

    ColumnLayout {
        id: layout
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        // ---- the body -------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: body.implicitHeight + body.anchors.margins * 2
            color: Style.raised

            ColumnLayout {
                id: body
                anchors.fill: parent
                anchors.margins: Kirigami.Units.gridUnit * 1.25
                spacing: Kirigami.Units.largeSpacing

                // a band with the name of the request on top
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing * 1.5
                    Kirigami.Icon {
                        source: "security-high-symbolic"
                        color: Style.accent
                        isMask: true
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    }
                    QQC2.Label {
                        text: i18n("Authentication required")
                        color: Style.subText
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        Layout.fillWidth: true
                    }
                }

                // what wants to do what
                RowLayout {
                    spacing: Kirigami.Units.gridUnit
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.smallSpacing
                    Kirigami.Icon {
                        objectName: "actionIcon"
                        source: win.request.iconName !== "" ? win.request.iconName : "dialog-password"
                        fallback: "dialog-password"
                        Layout.preferredWidth: Kirigami.Units.iconSizes.large
                        Layout.preferredHeight: Kirigami.Units.iconSizes.large
                        Layout.alignment: Qt.AlignTop
                    }
                    ColumnLayout {
                        spacing: Kirigami.Units.smallSpacing
                        Layout.fillWidth: true
                        QQC2.Label {
                            objectName: "message"
                            text: win.request.message
                            textFormat: Text.PlainText
                            color: Style.text
                            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3
                            font.weight: Font.DemiBold
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }
                        QQC2.Label {
                            text: win.request.echo ? i18n("Answer the question below to allow this.")
                                                   : i18n("Enter the password to allow this.")
                            textFormat: Text.PlainText
                            color: Style.subText
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }
                        // who asks, and what to run: always in view (the message is written by the asking program)
                        QQC2.Label {
                            objectName: "program"
                            visible: win.request.program !== ""
                            text: i18n("Program: %1", win.request.program)
                            textFormat: Text.PlainText
                            color: Style.text
                            wrapMode: Text.WrapAnywhere
                            Layout.fillWidth: true
                        }
                        QQC2.Label {
                            objectName: "commandLine"
                            visible: win.request.commandLine !== ""
                            text: i18n("Command line: %1", win.request.commandLine)
                            textFormat: Text.PlainText
                            color: Style.text
                            wrapMode: Text.WrapAnywhere
                            Layout.fillWidth: true
                        }
                    }
                }

                // ---- details, folded away ----
                QQC2.AbstractButton {
                    id: detailsButton
                    objectName: "detailsButton"
                    checkable: true
                    hoverEnabled: true
                    activeFocusOnTab: true
                    padding: Kirigami.Units.smallSpacing
                    leftPadding: Kirigami.Units.smallSpacing
                    Layout.leftMargin: -Kirigami.Units.smallSpacing
                    Accessible.name: checked ? i18n("Hide details") : i18n("Show details")
                    background: Rectangle {
                        radius: Style.radius
                        color: detailsButton.down ? Style.cardPressed : detailsButton.hovered ? Style.navHover : "transparent"
                        border.width: detailsButton.visualFocus ? 2 : 0
                        border.color: Style.accent
                    }
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.smallSpacing
                        QQC2.Label {
                            text: detailsButton.checked ? i18n("Hide details") : i18n("Show details")
                            color: Style.accent
                        }
                        Chevron {
                            open: detailsButton.checked
                            color: Style.accent
                        }
                    }
                }
                Rectangle {
                    objectName: "details"
                    visible: detailsButton.checked
                    Layout.fillWidth: true
                    implicitHeight: facts.implicitHeight + Kirigami.Units.largeSpacing * 2
                    radius: Style.radius
                    color: Style.card
                    border.color: Style.cardBorder
                    ColumnLayout {
                        id: facts
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.largeSpacing
                        spacing: Kirigami.Units.smallSpacing
                        InfoRow {
                            visible: win.request.program !== ""
                            label: i18n("Program")
                            value: win.request.program
                            labelWidth: Kirigami.Units.gridUnit * 6
                        }
                        InfoRow {
                            visible: win.request.description !== ""
                            label: i18n("Action")
                            value: win.request.description
                            labelWidth: Kirigami.Units.gridUnit * 6
                        }
                        InfoRow {
                            objectName: "actionId"
                            label: i18n("Action ID")
                            value: win.request.actionId
                            labelWidth: Kirigami.Units.gridUnit * 6
                        }
                        InfoRow {
                            visible: win.request.vendor !== ""
                            label: i18n("Vendor")
                            value: win.request.vendor
                            labelWidth: Kirigami.Units.gridUnit * 6
                        }
                        Repeater {
                            model: win.request.details
                            InfoRow {
                                required property var modelData
                                label: modelData.key
                                value: modelData.value
                                labelWidth: Kirigami.Units.gridUnit * 6
                            }
                        }
                    }
                }

                // ---- who authenticates ----
                RowLayout {
                    visible: win.identities.length === 1
                    spacing: Kirigami.Units.largeSpacing
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.smallSpacing
                    Kirigami.Avatar {
                        readonly property var who: win.identities[0] ?? {}
                        name: who.name ?? ""
                        source: (who.icon ?? "").startsWith("file:") ? who.icon : ""
                        // Kirigami's default is no size (a warning)
                        sourceSize: Qt.size(Kirigami.Units.gridUnit * 5, Kirigami.Units.gridUnit * 5)
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 2.5
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 2.5
                    }
                    ColumnLayout {
                        spacing: 0
                        Layout.fillWidth: true
                        QQC2.Label {
                            objectName: "identityName"
                            text: win.identities.length > 0 ? win.identities[0].name : ""
                            textFormat: Text.PlainText
                            color: Style.text
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        QQC2.Label {
                            text: win.identities.length > 0 ? win.identities[0].userName : ""
                            textFormat: Text.PlainText
                            color: Style.subText
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }
                ColumnLayout {
                    visible: win.identities.length > 1
                    spacing: Kirigami.Units.smallSpacing
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.smallSpacing
                    QQC2.Label {
                        text: i18n("Authenticate as")
                        color: Style.text
                    }
                    QQC2.ComboBox {
                        id: identityBox
                        objectName: "identities"
                        model: win.identities
                        textRole: "label"
                        iconRole: "icon"
                        Accessible.name: i18n("Authenticate as")
                        currentIndex: win.request.identity
                        enabled: !win.request.busy
                        Layout.fillWidth: true
                        onActivated: index => win.request.identity = index
                    }
                }

                // ---- the password ----
                Kirigami.PasswordField {
                    id: field
                    objectName: "password"
                    Accessible.name: placeholderText
                    Layout.fillWidth: true
                    // a visible answer when PAM asks for one (a user name, a code)
                    showPassword: win.request.echo
                    placeholderText: {
                        const p = win.request.prompt.replace(/[:\s]+$/, "");
                        return p !== "" ? p : i18n("Password");
                    }
                    enabled: win.request.result === ""
                    readOnly: win.request.busy
                    onAccepted: win.submit()
                    transform: Translate { id: nudge }
                    SequentialAnimation {
                        id: shake
                        loops: 1
                        NumberAnimation { target: nudge; property: "x"; to: -10; duration: 45; easing.type: Easing.OutQuad }
                        NumberAnimation { target: nudge; property: "x"; to: 9; duration: 70; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: nudge; property: "x"; to: -6; duration: 60; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: nudge; property: "x"; to: 3; duration: 50; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: nudge; property: "x"; to: 0; duration: 40; easing.type: Easing.InQuad }
                    }
                }
                RowLayout {
                    objectName: "capsLock"
                    visible: Keyboard.capsLock && !win.request.echo
                    spacing: Kirigami.Units.smallSpacing
                    Layout.topMargin: -Kirigami.Units.smallSpacing
                    Kirigami.Icon {
                        source: "data-warning-symbolic"
                        color: Style.neutral
                        isMask: true
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    }
                    QQC2.Label {
                        text: i18n("Caps Lock is on")
                        color: Style.subText
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                    }
                }

                Notice {
                    objectName: "error"
                    visible: win.request.error !== ""
                    type: "error"
                    text: win.request.error
                }
                Notice {
                    objectName: "info"
                    visible: win.request.info !== "" && win.request.error === ""
                    type: "info"
                    text: win.request.info
                }
            }
        }

        // ---- the buttons, in a band of their own ----
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: footer.implicitHeight + Kirigami.Units.gridUnit * 1.5
            color: "transparent"
            Rectangle {
                anchors.top: parent.top
                width: parent.width
                height: 1
                color: Style.separator
            }
            RowLayout {
                id: footer
                anchors.fill: parent
                anchors.leftMargin: Kirigami.Units.gridUnit * 1.25
                anchors.rightMargin: Kirigami.Units.gridUnit * 1.25
                spacing: Kirigami.Units.largeSpacing
                readonly property real buttonWidth: Math.max(Kirigami.Units.gridUnit * 7, okButton.implicitWidth, cancelButton.implicitWidth)

                QQC2.BusyIndicator {
                    objectName: "busy"
                    running: win.request.busy && win.request.result === ""
                    visible: running
                    Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                }
                QQC2.Label {
                    visible: win.request.busy && win.request.result === ""
                    text: win.request.prompt === "" ? i18n("Please wait…") : i18n("Checking…")
                    color: Style.subText
                }
                Item { Layout.fillWidth: true }
                AccentButton {
                    id: okButton
                    objectName: "authenticate"
                    text: i18n("Authenticate")
                    enabled: win.canAnswer && (field.text !== "" || win.request.echo)
                    Layout.preferredWidth: footer.buttonWidth
                    onClicked: win.submit()
                }
                QQC2.Button {
                    id: cancelButton
                    objectName: "cancel"
                    text: i18n("Cancel")
                    Layout.preferredWidth: footer.buttonWidth
                    onClicked: win.request.cancel()
                }
            }
        }
    }
}
