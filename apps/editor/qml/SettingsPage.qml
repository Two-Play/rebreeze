/*
    The settings, opened as a tab of their own (Ctrl+,): font and size,
    tabs and indentation, what the text area shows, new documents, large
    files, the session, the title bar, and the keyboard shortcuts.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Editor
import ReBreeze.Ui

Rectangle {
    id: page

    readonly property string title: i18n("Settings")
    readonly property color surfaceColor: Style.surfaceBackground
    function focusContent() { scroll.forceActiveFocus(); }

    color: surfaceColor

    ScrollPage {
        id: scroll
        objectName: "settingsScroll"
        anchors.fill: parent

        PageTitle {
            title: i18n("Settings")
        }

        // ---- text ------------------------------------------------------------
        SectionLabel {
            text: i18n("Text")
            first: true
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
            subtitle: i18n("Zoom on top of it: Ctrl+Plus, Ctrl+Minus and Ctrl with the mouse wheel")
            from: 6
            to: 32
            stepSize: 1
            value: Config.fontSize
            valueText: i18nc("font size in points", "%1 pt", Math.round(Config.fontSize))
            onMoved: v => Config.fontSize = v
            // back to the font's own size, and the zoom to 100 %
            QQC2.Button {
                objectName: "fontSizeReset"
                text: i18n("Reset")
                icon.name: "edit-undo"
                QQC2.ToolTip.text: i18n("The standard size, without zoom")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                onClicked: Config.resetFontSize()
            }
        }
        SpinCard {
            objectName: "tabWidthCard"
            iconName: "format-indent-more"
            title: i18n("Tab width")
            subtitle: i18n("How many columns a tab takes")
            from: 1
            to: 16
            value: Config.tabWidth
            suffix: i18nc("after the number of columns", " columns")
            onChanged: v => Config.tabWidth = v
        }
        SwitchCard {
            objectName: "spacesCard"
            iconName: "format-text-blockquote"
            title: i18n("Indent with spaces")
            subtitle: i18n("The Tab key writes spaces up to the next tab stop")
            isOn: Config.insertSpaces
            onSwitched: on => Config.insertSpaces = on
        }
        SwitchCard {
            iconName: "format-indent-less"
            title: i18n("Keep the indentation")
            subtitle: i18n("A new line starts as far in as the one before, further after an opening bracket")
            isOn: Config.autoIndent
            onSwitched: on => Config.autoIndent = on
        }

        // ---- view ------------------------------------------------------------
        SectionLabel {
            text: i18n("View")
        }
        SwitchCard {
            objectName: "wrapCard"
            iconName: "format-text-direction-ltr"
            title: i18n("Wrap long lines")
            subtitle: i18n("At the edge of the window instead of scrolling sideways (Alt+Z)")
            isOn: Config.wordWrap
            onSwitched: on => Config.wordWrap = on
        }
        SwitchCard {
            objectName: "whitespaceCard"
            iconName: "format-text-symbol"
            title: i18n("Show spaces and tabs")
            subtitle: i18n("Spaces as dots, tabs as arrows")
            isOn: Config.showWhitespace
            onSwitched: on => Config.showWhitespace = on
        }
        SwitchCard {
            iconName: "format-text-direction-symbolic"
            title: i18n("Show line endings")
            subtitle: i18n("LF, CRLF or CR at the end of each line")
            isOn: Config.showLineEndings
            onSwitched: on => Config.showLineEndings = on
        }
        SwitchCard {
            iconName: "format-list-ordered"
            title: i18n("Line numbers")
            isOn: Config.showLineNumbers
            onSwitched: on => Config.showLineNumbers = on
        }
        SwitchCard {
            iconName: "format-justify-fill"
            title: i18n("Highlight the current line")
            isOn: Config.highlightCurrentLine
            onSwitched: on => Config.highlightCurrentLine = on
        }
        SwitchCard {
            iconName: "view-list-tree"
            title: i18n("Folding")
            subtitle: i18n("Arrows beside the line numbers fold the lines that are indented further")
            isOn: Config.folding
            onSwitched: on => Config.folding = on
        }

        // ---- files -----------------------------------------------------------
        SectionLabel {
            text: i18n("Files")
        }
        ComboCard {
            iconName: "text-plain"
            title: i18n("Encoding of new documents")
            model: [
                { text: i18n("UTF-8"), value: "UTF-8" },
                { text: i18n("UTF-8 with BOM"), value: "UTF-8-BOM" },
                { text: i18n("UTF-16 Little Endian"), value: "UTF-16LE" },
                { text: i18n("UTF-16 Big Endian"), value: "UTF-16BE" },
                { text: i18n("Latin-1 (ISO-8859-1)"), value: "ISO-8859-1" }
            ]
            value: Config.newEncoding
            onActivated: v => Config.newEncoding = v
        }
        ComboCard {
            iconName: "format-text-direction-symbolic"
            title: i18n("Line endings of new documents")
            model: [
                { text: i18n("LF (line feed)"), value: "LF" },
                { text: i18n("CRLF (carriage return and line feed)"), value: "CRLF" },
                { text: i18n("CR (carriage return)"), value: "CR" }
            ]
            value: Config.newLineEnding
            onActivated: v => Config.newLineEnding = v
        }
        SpinCard {
            objectName: "limitCard"
            iconName: "speedometer"
            title: i18n("Highlighting up to")
            subtitle: i18n("Larger files are shown without colours, so they stay fast")
            from: 1
            to: 64
            value: Config.highlightLimit
            suffix: i18nc("after a number of megabytes", " MB")
            onChanged: v => Config.highlightLimit = v
        }

        // ---- window ----------------------------------------------------------
        SectionLabel {
            text: i18n("Window")
        }
        SwitchCard {
            objectName: "sessionCard"
            iconName: "document-open-recent"
            title: i18n("Open the tabs of last time")
            subtitle: i18n("Also new documents that were not saved, with their text. Without it, the editor asks before closing.")
            isOn: Config.restoreSession
            onSwitched: on => {
                Config.restoreSession = on;
                // nothing of the kept texts stays behind
                if (!on) App.clearSession();
            }
        }
        SwitchCard {
            objectName: "titleBarCard"
            iconName: "window"
            title: i18n("Tabs in the title bar")
            subtitle: i18n("The editor draws its own title bar with rounded corners, instead of the system's")
            isOn: Config.ownTitleBar
            // after the click: the window is made anew with the other frame
            onSwitched: on => Qt.callLater(() => Config.ownTitleBar = on)
        }

        // ---- shortcuts -------------------------------------------------------
        SectionLabel {
            text: i18n("Keyboard shortcuts")
        }
        Card {
            Layout.fillWidth: true
            Repeater {
                model: [
                    [i18n("New, open, save, save as"), "Ctrl+N, Ctrl+O, Ctrl+S, Ctrl+Shift+S"],
                    [i18n("Save all"), "Ctrl+Alt+S"],
                    [i18n("Close tab, reopen closed tab"), "Ctrl+W, Ctrl+Shift+T"],
                    [i18n("Next and previous tab"), "Ctrl+Tab, Ctrl+Shift+Tab"],
                    [i18n("Find, replace, find next"), "Ctrl+F, Ctrl+H, F3"],
                    [i18n("Find in files"), "Ctrl+Shift+F"],
                    [i18n("Go to line, matching bracket"), "Ctrl+G, Ctrl+B"],
                    [i18n("Duplicate, delete line"), "Ctrl+D, Ctrl+Shift+L"],
                    [i18n("Move lines"), "Ctrl+Shift+Up, Ctrl+Shift+Down"],
                    [i18n("Comment or uncomment"), "Ctrl+/"],
                    [i18n("Upper and lower case"), "Ctrl+Shift+U, Ctrl+U"],
                    [i18n("Column selection"), i18n("Alt+drag, Alt+Shift+arrows")],
                    [i18n("Fold, fold all, unfold all"), "Ctrl+Shift+[, Ctrl+Alt+[, Ctrl+Alt+]"],
                    [i18n("Zoom"), "Ctrl+Plus, Ctrl+Minus, Ctrl+0"],
                    [i18n("Side panel, wrap"), "F9, Alt+Z"],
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
