/*
    The settings as cards, like every ReBreeze app: the own title bar or
    the system's, the keyboard shortcuts, and what the app is.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calculator
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "settingsPage"

    SectionLabel { text: i18n("Appearance"); first: true }
    SwitchCard {
        objectName: "titleBarCard"
        iconName: "window"
        title: i18n("Own title bar")
        subtitle: i18n("The calculator draws its title bar with rounded corners, instead of the system's")
        isOn: Config.ownTitleBar
        // after the click: the window is made anew with the other frame
        onSwitched: on => Qt.callLater(() => Config.ownTitleBar = on)
    }

    SectionLabel { text: i18n("Keyboard") }
    Card {
        objectName: "shortcuts"
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        Repeater {
            model: [
                { label: i18n("Calculate"), value: i18n("Enter or =") },
                { label: i18n("Clear, clear entry"), value: i18n("Esc, Del") },
                { label: i18n("Copy, paste"), value: "Ctrl+C, Ctrl+V" },
                { label: i18n("Positive or negative"), value: "F9" },
                { label: i18n("Reciprocal, square, square root"), value: "R, Q, @" },
                { label: i18n("Memory store, recall, add, subtract, clear"), value: "Ctrl+M, Ctrl+R, Ctrl+P, Ctrl+Shift+M, Ctrl+L" },
                { label: i18n("Power, factorial, π, e"), value: "^, !, P, E" },
                { label: i18n("sin, cos, tan, log, ln"), value: "S, O, T, L, N" },
                { label: i18n("Degrees, radians, gradians"), value: "F3, F4, F5" },
                { label: i18n("HEX, DEC, OCT, BIN"), value: "F5, F6, F7, F8" },
                { label: i18n("AND, OR, XOR, NOT, shifts"), value: "&, |, ^, ~, <, >" },
                { label: i18n("Standard, Scientific, Programmer, Date calculation"), value: "Alt+1, Alt+2, Alt+3, Alt+4" },
                { label: i18n("History"), value: "Ctrl+H" }]
            // what and which keys; both wrap in a narrow window
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                QQC2.Label {
                    text: parent.modelData.label
                    color: Style.subText
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                    Layout.preferredWidth: 3
                    Layout.alignment: Qt.AlignTop
                }
                QQC2.Label {
                    text: parent.modelData.value.replace(/Ctrl/g, i18nc("the Control key", "Ctrl"))
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                    Layout.preferredWidth: 2
                    Layout.alignment: Qt.AlignTop
                }
            }
        }
    }

    SectionLabel { text: i18n("About") }
    SettingCard {
        iconName: "accessories-calculator"
        maskIcon: false
        title: i18n("Calculator")
        subtitle: i18n("ReBreeze calculator, version %1. Adds, subtracts, multiplies and divides exactly in decimal digits (32 significant digits).", Qt.application.version)
        chevron: false
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
