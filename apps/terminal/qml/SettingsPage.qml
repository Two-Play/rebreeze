/*
    The settings, opened as a tab of their own:
    the shell of a new tab, font and size, colour scheme with a preview,
    the cursor, the scrollback and a few habits, and the shortcuts.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Terminal
import ReBreeze.Ui

Rectangle {
    id: page

    readonly property string title: i18n("Settings")
    readonly property color surfaceColor: Style.surfaceBackground
    function focusContent() { scroll.forceActiveFocus(); }
    function hasRunningProcess() { return false; }

    color: surfaceColor

    ScrollPage {
        id: scroll
        objectName: "settingsScroll"
        anchors.fill: parent

        PageTitle {
            title: i18n("Settings")
        }

        // ---- startup -------------------------------------------------------
        SectionLabel {
            text: i18n("Startup")
            first: true
        }
        ComboCard {
            objectName: "shellCard"
            iconName: "utilities-terminal"
            title: i18n("Shell")
            subtitle: i18n("What a new tab starts")
            model: Config.shells.map(s => ({ text: s.value === Config.loginShell ? i18nc("shell name (default)", "%1 (default)", s.text) : s.text,
                                              value: s.value }))
            value: Config.effectiveShell
            onActivated: v => Config.defaultShell = v
        }

        // ---- appearance ----------------------------------------------------
        SectionLabel {
            text: i18n("Appearance")
        }
        ComboCard {
            objectName: "schemeCard"
            iconName: "color-management"
            title: i18n("Colour scheme")
            subtitle: i18n("The colours of the text and the background")
            model: Config.schemes
            value: Config.colorScheme
            onActivated: v => Config.colorScheme = v
        }
        // how the chosen scheme looks
        Card {
            id: preview
            objectName: "schemePreview"
            Layout.fillWidth: true
            readonly property var scheme: Config.scheme(Config.colorScheme, Style.dark)
            readonly property color ground: scheme.automatic ? (Style.dark ? Style.content : Qt.tint(Style.window, Qt.rgba(1, 1, 1, 0.7))) : scheme.background
            readonly property color ink: scheme.automatic ? Style.text : scheme.foreground

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: sample.implicitHeight + Kirigami.Units.largeSpacing * 2
                radius: Style.radius
                color: preview.ground
                border.color: Style.cardBorder

                ColumnLayout {
                    id: sample
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.largeSpacing
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.Label {
                        textFormat: Text.StyledText
                        font.family: Config.fontFamily
                        font.pointSize: Config.fontSize
                        color: preview.ink
                        text: "<font color='" + preview.scheme.palette[2] + "'>user@rebreeze</font>:<font color='"
                              + preview.scheme.palette[4] + "'>~/Projekte</font>$ ls --color"
                    }
                    QQC2.Label {
                        textFormat: Text.StyledText
                        font.family: Config.fontFamily
                        font.pointSize: Config.fontSize
                        color: preview.ink
                        text: "<font color='" + preview.scheme.palette[12] + "'><b>docs</b></font>  <font color='"
                              + preview.scheme.palette[10] + "'><b>build.sh</b></font>  README.md  <font color='"
                              + preview.scheme.palette[9] + "'>error.log</font>"
                    }
                    Row {
                        spacing: 3
                        Layout.topMargin: Kirigami.Units.smallSpacing
                        Repeater {
                            model: 16
                            Rectangle {
                                required property int index
                                width: Kirigami.Units.gridUnit * 1.4
                                height: Kirigami.Units.gridUnit * 0.9
                                radius: Style.radiusSmall
                                color: preview.scheme.palette[index]
                                border.color: Style.cardBorder
                            }
                        }
                    }
                }
            }
        }
        SwitchCard {
            objectName: "titleBarCard"
            iconName: "window"
            title: i18n("Tabs in the title bar")
            subtitle: i18n("The terminal draws its own title bar with rounded corners, instead of the system's")
            isOn: Config.ownTitleBar
            // after the click: the window is made anew with the other frame
            onSwitched: on => Qt.callLater(() => Config.ownTitleBar = on)
        }
        ComboCard {
            objectName: "fontCard"
            iconName: "preferences-desktop-font"
            title: i18n("Font")
            subtitle: i18n("Only fonts with letters of equal width")
            model: Config.fonts
            value: Config.fontFamily
            comboWidth: Kirigami.Units.gridUnit * 13
            onActivated: v => Config.fontFamily = v
        }
        SliderCard {
            objectName: "fontSizeCard"
            iconName: "zoom-in"
            title: i18n("Font size")
            subtitle: i18n("Also Ctrl+Plus, Ctrl+Minus and Ctrl with the mouse wheel")
            from: 6
            to: 32
            stepSize: 1
            value: Config.fontSize
            valueText: i18nc("font size in points", "%1 pt", Math.round(Config.fontSize))
            onMoved: v => Config.fontSize = v
        }
        ComboCard {
            iconName: "edit-select-text"
            title: i18n("Cursor")
            model: [
                { text: i18n("Bar"), value: 1 },
                { text: i18n("Block"), value: 0 },
                { text: i18n("Underline"), value: 2 }
            ]
            value: Config.cursorShape
            onActivated: v => Config.cursorShape = v
        }
        SwitchCard {
            iconName: "chronometer"
            title: i18n("Blinking cursor")
            isOn: Config.cursorBlink
            onSwitched: on => Config.cursorBlink = on
        }
        SliderCard {
            iconName: "transform-browse"
            title: i18n("Background opacity")
            subtitle: Style.glass ? i18n("How much of the desktop shows through the terminal")
                                  : i18n("Only while windows are see-through")
            enabled: Style.glass
            from: 30
            to: 100
            stepSize: 5
            value: Math.round(Config.backgroundOpacity * 100)
            valueText: i18nc("percent", "%1 %", Math.round(Config.backgroundOpacity * 100))
            onMoved: v => Config.backgroundOpacity = v / 100
        }

        // ---- behaviour -----------------------------------------------------
        SectionLabel {
            text: i18n("Behaviour")
        }
        SpinCard {
            iconName: "view-history"
            title: i18n("Scrollback")
            subtitle: i18n("How many lines are kept above the screen")
            from: 0
            to: 100000
            stepSize: 1000
            value: Config.scrollbackLines
            suffix: i18nc("after the number of lines", " lines")
            onChanged: v => Config.scrollbackLines = v
        }
        SwitchCard {
            objectName: "copyOnSelectCard"
            iconName: "edit-copy"
            title: i18n("Copy on select")
            subtitle: i18n("Selected text goes to the clipboard at once")
            isOn: Config.copyOnSelect
            onSwitched: on => Config.copyOnSelect = on
        }
        SwitchCard {
            iconName: "dialog-warning"
            title: i18n("Ask before closing")
            subtitle: i18n("When a program still runs in a tab, or several tabs are open")
            isOn: Config.confirmClose
            onSwitched: on => Config.confirmClose = on
        }

        // ---- shortcuts -----------------------------------------------------
        SectionLabel {
            text: i18n("Keyboard shortcuts")
        }
        Card {
            Layout.fillWidth: true
            Repeater {
                model: [
                    [i18n("New tab"), "Ctrl+Shift+T"],
                    [i18n("Close tab"), "Ctrl+Shift+W"],
                    [i18n("Next and previous tab"), "Ctrl+Tab, Ctrl+Shift+Tab"],
                    [i18n("Go to tab 1 … 9"), "Ctrl+Alt+1 … 9"],
                    [i18n("Copy and paste"), "Ctrl+Shift+C, Ctrl+Shift+V"],
                    [i18n("Find"), "Ctrl+Shift+F"],
                    [i18n("Larger, smaller, normal text"), "Ctrl+Plus, Ctrl+Minus, Ctrl+0"],
                    [i18n("Scroll back"), "Shift+Page Up, Shift+Page Down"],
                    [i18n("Paste the selection"), "Shift+Insert"],
                    [i18n("Next and previous tab (alternative)"), "Ctrl+Page Down, Ctrl+Page Up"],
                    [i18n("Settings"), "Ctrl+,"]
                ]
                InfoRow {
                    required property var modelData
                    label: modelData[0]
                    value: modelData[1]
                    labelWidth: Kirigami.Units.gridUnit * 14
                }
            }
        }
    }
}
