/*
    Find and replace, in the upper right corner of the text (Ctrl+F,
    Ctrl+H): the text, match case, whole word, regular expression, up and
    down, the count, mark all; with replace a second row for the new text,
    replace and replace all (in the selection if chosen).

    Every match is tinted while the bar is open. Enter finds the next match,
    Shift+Enter the previous one, Escape closes.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Editor
import ReBreeze.Ui

Rectangle {
    id: bar

    required property var view
    property alias text: field.text
    property alias replaceText: replaceField.text
    property bool replaceMode: false
    property bool caseSensitive: false
    property bool wholeWord: false
    property bool regex: false
    property bool inSelection: false
    // what the last action told: "", "wrapped", "notfound", "replaced:N", "marked:N"
    property string message: ""
    signal closed()

    readonly property int flags: (caseSensitive ? EditorView.CaseSensitive : 0) | (wholeWord ? EditorView.WholeWord : 0)
                                 | (regex ? EditorView.RegularExpression : 0)
    // where the search started: typing refines the match from there
    property int startPosition: 0

    function open(replace, initial) {
        replaceMode = !!replace;
        visible = true;
        if (initial && initial !== "" && initial.indexOf("\n") < 0) field.text = initial;
        startPosition = view.hasSelection ? Math.min(view.cursorPosition, view.cursorPosition - view.selectionLength) : view.cursorPosition;
        field.forceActiveFocus();
        field.selectAll();
        refresh();
    }
    function close() {
        if (!visible) return;
        visible = false;
        message = "";
        view.clearMatches();
        closed();
    }
    function refresh() {
        message = "";
        if (field.text === "") view.clearMatches();
        else view.highlightMatches(field.text, flags);
    }
    function next(forward) {
        if (field.text === "") return false;
        const found = view.find(field.text, flags | (forward ? 0 : EditorView.Backward));
        message = !found ? (view.patternError !== "" ? "" : "notfound") : view.wrapped ? "wrapped" : "";
        return found;
    }
    function replaceOne() {
        if (field.text === "") return false;
        const found = view.replace(field.text, replaceField.text, flags);
        refresh();
        message = found ? (view.wrapped ? "wrapped" : "") : "notfound";
        return found;
    }
    function replaceAll() {
        if (field.text === "") return 0;
        const n = view.replaceAll(field.text, replaceField.text, flags | (inSelection ? EditorView.InSelection : 0));
        refresh();
        message = "replaced:" + n;
        return n;
    }
    function markAll() {
        if (field.text === "") return 0;
        const n = view.markAll(field.text, flags);
        message = "marked:" + n;
        return n;
    }
    // typing: the first match from where the search began
    function findFromStart() {
        if (field.text === "") {
            view.clearMatches();
            return;
        }
        view.setCursorPosition(startPosition);
        refresh();
        next(true);
    }

    visible: false
    objectName: "findBar"
    width: Math.min(Kirigami.Units.gridUnit * 34, parent.width - Kirigami.Units.gridUnit * 2)
    height: layout.implicitHeight + Kirigami.Units.smallSpacing * 2
    radius: Style.radius * 1.4
    color: Style.raisedSolid
    border.color: Style.cardBorder
    z: 5

    // a soft shadow like the flyouts
    Rectangle {
        z: -1
        anchors.fill: parent
        anchors.topMargin: 2
        anchors.bottomMargin: -3
        radius: parent.radius
        color: Qt.rgba(0, 0, 0, Style.dark ? 0.35 : 0.12)
    }

    component Toggle: QQC2.ToolButton {
        property string tip
        checkable: true
        display: QQC2.AbstractButton.IconOnly
        Accessible.name: tip
        QQC2.ToolTip.text: tip
        QQC2.ToolTip.visible: hovered
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
    }
    component Tool: QQC2.ToolButton {
        property string tip
        display: QQC2.AbstractButton.IconOnly
        Accessible.name: tip
        QQC2.ToolTip.text: tip
        QQC2.ToolTip.visible: hovered
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
    }

    GridLayout {
        id: layout
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        columns: 3
        columnSpacing: Kirigami.Units.smallSpacing
        rowSpacing: Kirigami.Units.smallSpacing

        Tool {
            objectName: "replaceToggle"
            icon.name: bar.replaceMode ? "arrow-down" : "arrow-right"
            tip: bar.replaceMode ? i18n("Hide replace") : i18n("Replace (Ctrl+H)")
            onClicked: bar.replaceMode = !bar.replaceMode
            Layout.alignment: Qt.AlignTop
        }
        SearchField {
            id: field
            objectName: "findField"
            Layout.fillWidth: true
            placeholderText: i18n("Find")
            onTextChanged: if (bar.visible) bar.findFromStart()
            Keys.onReturnPressed: event => bar.next(!(event.modifiers & Qt.ShiftModifier))
            Keys.onEnterPressed: event => bar.next(!(event.modifiers & Qt.ShiftModifier))
            Keys.onEscapePressed: bar.close()
        }
        RowLayout {
            spacing: 0
            QQC2.Label {
                objectName: "findCount"
                Layout.leftMargin: Kirigami.Units.smallSpacing
                Layout.rightMargin: Kirigami.Units.smallSpacing
                text: bar.view.patternError !== "" ? i18n("Invalid expression")
                    : field.text === "" ? ""
                    : bar.view.findCount === 0 ? i18n("No results")
                    : bar.view.findIndex > 0 ? i18nc("match 3 of 12", "%1 of %2", bar.view.findIndex, bar.view.findCount)
                    : i18np("%1 match", "%1 matches", bar.view.findCount)
                color: (field.text !== "" && bar.view.findCount === 0) || bar.view.patternError !== "" ? Style.negative : Style.subText
                visible: text !== ""
                QQC2.ToolTip.text: bar.view.patternError
                QQC2.ToolTip.visible: bar.view.patternError !== "" && countHover.hovered
                HoverHandler { id: countHover }
            }
            Toggle {
                objectName: "caseToggle"
                icon.name: "format-text-uppercase"
                tip: i18n("Match case")
                checked: bar.caseSensitive
                onToggled: { bar.caseSensitive = checked; bar.refresh(); }
            }
            Toggle {
                objectName: "wordToggle"
                icon.name: "format-text-underline-squiggle"
                tip: i18n("Whole words")
                checked: bar.wholeWord
                onToggled: { bar.wholeWord = checked; bar.refresh(); }
            }
            Toggle {
                objectName: "regexToggle"
                icon.name: "code-context"
                tip: i18n("Regular expression")
                checked: bar.regex
                onToggled: { bar.regex = checked; bar.refresh(); }
            }
            Tool {
                icon.name: "go-up"
                tip: i18n("Previous match (Shift+Enter, Shift+F3)")
                enabled: bar.view.findCount > 0
                onClicked: bar.next(false)
            }
            Tool {
                icon.name: "go-down"
                tip: i18n("Next match (Enter, F3)")
                enabled: bar.view.findCount > 0
                onClicked: bar.next(true)
            }
            Tool {
                objectName: "markAll"
                icon.name: "draw-highlight"
                tip: i18n("Mark all matches")
                enabled: bar.view.findCount > 0
                onClicked: bar.markAll()
            }
            Tool {
                icon.name: "window-close-symbolic"
                tip: i18n("Close (Esc)")
                onClicked: bar.close()
            }
        }

        Item {
            visible: bar.replaceMode
            implicitWidth: 1
        }
        QQC2.TextField {
            id: replaceField
            objectName: "replaceField"
            visible: bar.replaceMode
            Layout.fillWidth: true
            placeholderText: bar.regex ? i18n("Replace with ($1 or \\1 for groups)") : i18n("Replace with")
            Keys.onReturnPressed: bar.replaceOne()
            Keys.onEnterPressed: bar.replaceOne()
            Keys.onEscapePressed: bar.close()
        }
        RowLayout {
            visible: bar.replaceMode
            spacing: 0
            Tool {
                objectName: "replaceOne"
                icon.name: "edit-find-replace"
                tip: i18n("Replace and find the next one (Enter)")
                enabled: field.text !== ""
                onClicked: bar.replaceOne()
            }
            Tool {
                objectName: "replaceAll"
                icon.name: "edit-select-all"
                tip: bar.inSelection ? i18n("Replace all in the selection") : i18n("Replace all")
                enabled: field.text !== ""
                onClicked: bar.replaceAll()
            }
            Toggle {
                objectName: "selectionToggle"
                icon.name: "select-rectangular"
                tip: i18n("Only in the selection")
                checked: bar.inSelection
                onToggled: {
                    // the selection is kept now: finding moves it away
                    bar.inSelection = checked && view.setSearchRegion(true);
                    if (!checked) view.setSearchRegion(false);
                }
            }
        }

        // what happened, for a moment
        QQC2.Label {
            Layout.columnSpan: 3
            Layout.leftMargin: Kirigami.Units.smallSpacing
            visible: text !== ""
            color: bar.message === "notfound" ? Style.negative : Style.subText
            text: bar.message === "wrapped" ? i18n("Went past the end and started again")
                : bar.message === "notfound" ? i18n("Not found")
                : bar.message.startsWith("replaced:") ? i18np("Replaced %1 time", "Replaced %1 times", parseInt(bar.message.substring(9)))
                : bar.message.startsWith("marked:") ? i18np("Marked %1 match", "Marked %1 matches", parseInt(bar.message.substring(7)))
                : ""
        }
    }
}
