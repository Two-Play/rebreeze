/*
    The navigation behind the ☰ button, as in Windows 11: it slides in
    over the calculator with the calculator modes, the date calculation,
    the converters and, at the bottom, the settings. A click outside or
    Escape closes it.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calculator
import ReBreeze.Ui

Item {
    id: nav

    property bool opened: false
    property string current: ""
    signal picked(string page)
    readonly property alias pane: pane

    function open() { opened = true; list.forceActiveFocus(); }
    function close() { opened = false; }

    visible: opened || pane.x > -pane.width
    z: 50

    // the calculator behind it goes dim; a click there closes
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, Style.dark ? 0.3 : 0.12)
        opacity: nav.opened ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.animDuration } }
        MouseArea {
            anchors.fill: parent
            enabled: nav.opened
            onClicked: nav.close()
        }
    }

    Rectangle {
        id: pane
        objectName: "navPane"
        width: Math.min(Kirigami.Units.gridUnit * 16, nav.width - Kirigami.Units.gridUnit * 2)
        height: parent.height
        x: nav.opened ? 0 : -width - 2
        Behavior on x { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
        color: Style.raisedSolid
        border.color: Style.cardBorder
        topRightRadius: Style.radiusLarge
        bottomRightRadius: Style.radiusLarge

        // the pane keeps clicks to itself
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.topMargin: Kirigami.Units.smallSpacing
            anchors.bottomMargin: Kirigami.Units.smallSpacing
            spacing: 0

            QQC2.ToolButton {
                objectName: "navClose"
                icon.name: "application-menu"
                display: QQC2.AbstractButton.IconOnly
                text: i18n("Close navigation")
                focusPolicy: Qt.NoFocus
                Layout.leftMargin: Kirigami.Units.smallSpacing * 2
                Layout.preferredWidth: Kirigami.Units.gridUnit * 2.2
                Layout.preferredHeight: Kirigami.Units.gridUnit * 2.2
                onClicked: nav.close()
            }

            QQC2.ScrollView {
                id: scroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: availableWidth
                QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff

                ColumnLayout {
                    id: list
                    width: scroll.availableWidth
                    spacing: 2
                    focus: true
                    Keys.onEscapePressed: nav.close()

                    Heading { text: i18n("Calculator") }
                    Repeater {
                        model: [
                            { id: "standard", text: i18n("Standard"), icon: "accessories-calculator", key: "Alt+1" },
                            { id: "scientific", text: i18n("Scientific"), icon: "applications-science", key: "Alt+2" },
                            { id: "programmer", text: i18n("Programmer"), icon: "code-context", key: "Alt+3" },
                            { id: "date", text: i18n("Date calculation"), icon: "view-calendar", key: "Alt+4" }]
                        delegate: Entry {}
                    }
                    Heading { text: i18n("Converter") }
                    Repeater {
                        model: Units.categories.map(c => ({ id: c.id, text: c.name, icon: c.icon, key: "" }))
                        delegate: Entry {}
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Style.separator
                Layout.bottomMargin: Kirigami.Units.smallSpacing
            }
            NavItem {
                objectName: "nav:settings"
                text: i18n("Settings")
                iconName: "configure"
                selected: nav.current === "settings"
                focusPolicy: Qt.NoFocus
                onClicked: nav.picked("settings")
            }
        }
    }

    component Heading: QQC2.Label {
        font.weight: Font.DemiBold
        color: Style.subText
        Layout.leftMargin: Kirigami.Units.largeSpacing * 2
        Layout.topMargin: Kirigami.Units.largeSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    component Entry: NavItem {
        id: entry
        required property var modelData
        objectName: "nav:" + modelData.id
        text: modelData.text
        iconName: modelData.icon
        selected: nav.current === modelData.id
        onClicked: nav.picked(modelData.id)
        QQC2.Label {
            visible: entry.modelData.key !== ""
            text: entry.modelData.key
            color: Style.subText
            font.pointSize: Kirigami.Theme.smallFont.pointSize
        }
    }
}
