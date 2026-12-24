/*
    The page of a document tab: the text with line numbers and highlighting,
    scroll bars, the find bar, notices (changed on disk, not saved, large
    file) and the context menu.

    The language comes from the user's choice, else from the file name, the
    MIME type (which also looks at the content) or a first line like
    "#!/usr/bin/env python3". Highlighting is off for files above the limit
    in the settings, so they stay fast.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.syntaxhighlighting
import ReBreeze.Editor
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

Rectangle {
    id: page

    readonly property alias document: doc
    readonly property alias view: editor
    readonly property alias findBar: findBar
    readonly property alias contextMenu: contextMenu
    readonly property string title: doc.title
    readonly property color surfaceColor: Style.glass ? Style.surfaceBackground : (Style.dark ? Style.content : Qt.tint(Style.window, Qt.rgba(1, 1, 1, 0.75)))
    signal commandRequested(string id)

    color: surfaceColor

    // ---- language ------------------------------------------------------------
    // the first line, for "#!…" and "<?xml"; read when the text is new
    property string firstLine: ""
    readonly property string autoLanguage: {
        const name = doc.fileName;
        if (name !== "") {
            const byName = Repository.definitionForFileName(name);
            if (byName.name && byName.name !== "None") return byName.name;
        }
        const byContent = App.languageFromContent(firstLine);
        if (byContent !== "") return byContent;
        if (doc.mimeType !== "text/plain" && doc.mimeType !== "application/octet-stream") {
            const byMime = Repository.definitionForMimeType(doc.mimeType);
            if (byMime.name && byMime.name !== "None") return byMime.name;
        }
        return "None";
    }
    // the language in use ("None": plain text)
    readonly property string language: doc.language !== "" ? doc.language : autoLanguage
    readonly property string languageTitle: {
        if (language === "None") return i18n("Plain text");
        const def = Repository.definitionForName(language);
        return def.translatedName ? def.translatedName : language;
    }
    readonly property bool highlighted: highlighterLoader.active

    Document {
        id: doc
        onReloaded: page.firstLine = editor.lineText(1)
    }
    // the highlighter of KSyntaxHighlighting, on the document's text; not
    // made at all for plain text and large files
    Loader {
        id: highlighterLoader
        active: !doc.large && page.language !== "None"
        sourceComponent: SyntaxHighlighter {
            textEdit: doc.holder
            definition: page.language
            theme: Style.dark ? "Breeze Dark" : "Breeze Light"
        }
    }

    function focusContent() { editor.forceActiveFocus(); }
    function openFind(replace) {
        findBar.open(replace, editor.searchTextAtCursor());
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // changed or deleted by another program: reload or keep
        NoticeBar {
            objectName: "diskNotice"
            visible: doc.changedOnDisk || doc.deletedOnDisk
            type: "warning"
            title: doc.deletedOnDisk ? i18n("“%1” was deleted or moved by another program.", doc.fileName)
                                     : i18n("“%1” was changed by another program.", doc.fileName)
            text: doc.deletedOnDisk ? i18n("Save it to write it again, or keep it open without saving.")
                 : doc.modified ? i18n("Reload it to see the new version (your changes here are lost), or keep your version.")
                                : i18n("Reload it to see the new version, or keep the text as it is here.")
            actions: doc.deletedOnDisk ? [{ id: "keep", text: i18n("Keep open") }]
                                       : [{ id: "reload", text: i18n("Reload"), icon: "view-refresh" }, { id: "keep", text: i18n("Keep my version") }]
            onTriggered: id => {
                if (id === "reload") doc.reload();
                else doc.keepChanges();
            }
        }
        // saving wrote one kind of line ending where the file had several
        NoticeBar {
            objectName: "unifiedNotice"
            visible: doc.unifiedLineEndings
            type: "info"
            text: i18n("The file had different kinds of line endings. Saving made them all %1; the kind can be changed in the status bar.", doc.lineEnding)
            actions: [{ id: "ok", text: i18n("OK") }]
            onTriggered: doc.acknowledgeLineEndings()
        }
        // typing into a write-protected file: the text can be changed, but not saved over it
        NoticeBar {
            objectName: "readOnlyNotice"
            visible: doc.readOnly && doc.modified && !closedByUser
            property bool closedByUser: false
            type: "warning"
            title: i18n("“%1” is write-protected.", doc.fileName)
            text: i18n("You can change the text here, but it cannot be saved over the file. Save it under another name instead.")
            actions: [{ id: "saveAs", text: i18n("Save as…"), icon: "document-save-as" }, { id: "ok", text: i18n("OK") }]
            onTriggered: id => {
                closedByUser = true;
                if (id === "saveAs") page.commandRequested("saveAs");
            }
        }
        NoticeBar {
            objectName: "largeNotice"
            visible: doc.large && page.language !== "None" && !closedByUser
            property bool closedByUser: false
            type: "info"
            text: i18n("This file is large (%1), so it is shown without colours to stay fast. The limit can be changed in the settings.", App.formatSize(doc.byteSize))
            actions: [{ id: "ok", text: i18n("OK") }]
            onTriggered: closedByUser = true
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            EditorView {
                id: editor
                objectName: "editor"
                Accessible.role: Accessible.EditableText
                Accessible.name: doc.fileName !== "" ? doc.fileName : i18n("Text")
                anchors.fill: parent
                anchors.rightMargin: vbar.visible ? vbar.width / 2 : 0
                anchors.bottomMargin: hbar.visible ? hbar.height / 2 : 0
                document: doc
                focus: true

                fontFamily: Config.fontFamily
                fontSize: Config.fontSize
                zoom: Config.zoom
                tabWidth: Config.tabWidth
                insertSpaces: Config.insertSpaces
                autoIndent: Config.autoIndent
                wordWrap: Config.wordWrap
                showWhitespace: Config.showWhitespace
                showLineEndings: Config.showLineEndings
                showLineNumbers: Config.showLineNumbers
                highlightCurrentLine: Config.highlightCurrentLine
                folding: Config.folding

                readonly property var marks: App.commentMarks(page.language)
                lineComment: marks.line
                blockCommentStart: marks.blockStart
                blockCommentEnd: marks.blockEnd

                backgroundColor: "transparent"
                textColor: Style.text
                gutterColor: "transparent"
                lineNumberColor: Style.alpha(Style.text, Style.dark ? 0.38 : 0.42)
                currentLineNumberColor: Style.text
                currentLineColor: Style.dark ? Qt.rgba(1, 1, 1, 0.045) : Qt.rgba(0, 0, 0, 0.04)
                selectionColor: Style.alpha(Style.accent, Style.dark ? 0.38 : 0.26)
                caretColor: Style.text
                whitespaceColor: Style.alpha(Style.text, 0.3)
                findColor: Style.alpha(Style.neutral, Style.dark ? 0.42 : 0.35)
                markColor: Style.alpha(Style.positive, Style.dark ? 0.4 : 0.3)
                bracketColor: Style.accent
                badBracketColor: Style.negative

                onZoomRequested: steps => Config.zoom = Config.zoom + steps * 10
                onContextMenuRequested: (x, y) => page.openContextMenu(x, y)
            }

            QQC2.ScrollBar {
                id: vbar
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.bottomMargin: hbar.visible ? hbar.height : 0
                orientation: Qt.Vertical
                visible: editor.contentHeight > editor.height + 1
                size: editor.height / Math.max(editor.contentHeight, 1)
                position: editor.contentY / Math.max(editor.contentHeight, 1)
                onPositionChanged: if (pressed) editor.contentY = position * editor.contentHeight
                policy: QQC2.ScrollBar.AsNeeded
            }
            QQC2.ScrollBar {
                id: hbar
                anchors.left: parent.left
                anchors.leftMargin: editor.gutterWidth
                anchors.right: parent.right
                anchors.rightMargin: vbar.visible ? vbar.width : 0
                anchors.bottom: parent.bottom
                orientation: Qt.Horizontal
                visible: !editor.wordWrap && editor.contentWidth > editor.textAreaWidth + 1
                size: editor.textAreaWidth / Math.max(editor.contentWidth, 1)
                position: editor.contentX / Math.max(editor.contentWidth, 1)
                onPositionChanged: if (pressed) editor.contentX = position * editor.contentWidth
                policy: QQC2.ScrollBar.AsNeeded
            }

            FindBar {
                id: findBar
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: Kirigami.Units.smallSpacing * 2
                anchors.rightMargin: Kirigami.Units.gridUnit
                view: editor
                onClosed: editor.forceActiveFocus()
            }
        }
    }

    // a message above the text with buttons, in the look of the library's Notice
    component NoticeBar: Rectangle {
        id: bar
        property string type: "info"
        property string title
        property string text
        // [{id, text, icon}]
        property var actions: []
        signal triggered(string id)
        readonly property color tone: type === "error" ? Style.negative : type === "warning" ? Style.neutral : Style.accent

        Layout.fillWidth: true
        Layout.margins: Kirigami.Units.smallSpacing * 2
        Layout.bottomMargin: 0
        implicitHeight: barRow.implicitHeight + Kirigami.Units.largeSpacing * 2
        radius: Style.radius
        color: Style.alpha(tone, Style.dark ? 0.16 : 0.1)
        border.color: Style.alpha(tone, 0.35)

        RowLayout {
            id: barRow
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            anchors.leftMargin: Kirigami.Units.gridUnit
            spacing: Kirigami.Units.gridUnit * 0.8
            Kirigami.Icon {
                source: bar.type === "error" ? "dialog-error" : bar.type === "warning" ? "dialog-warning" : "dialog-information"
                Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
            }
            ColumnLayout {
                spacing: 1
                Layout.fillWidth: true
                QQC2.Label {
                    visible: bar.title !== ""
                    text: bar.title
                    color: Style.text
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    text: bar.text
                    color: bar.title !== "" ? Style.subText : Style.text
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
            Repeater {
                model: bar.actions
                QQC2.Button {
                    required property var modelData
                    objectName: "notice-" + modelData.id
                    text: modelData.text
                    icon.name: modelData.icon || ""
                    onClicked: bar.triggered(modelData.id)
                }
            }
        }
    }

    // ---- context menu ----------------------------------------------------------
    function openContextMenu(x, y) {
        const sel = editor.hasSelection;
        contextMenu.popup(editor, x, y, [
            { id: "undo", text: i18n("Undo"), icon: "edit-undo", enabled: editor.canUndo, shortcut: "Ctrl+Z" },
            { id: "redo", text: i18n("Redo"), icon: "edit-redo", enabled: editor.canRedo, shortcut: "Ctrl+Shift+Z" },
            { separator: true },
            { id: "cut", text: i18n("Cut"), icon: "edit-cut", shortcut: "Ctrl+X" },
            { id: "copy", text: i18n("Copy"), icon: "edit-copy", shortcut: "Ctrl+C" },
            { id: "paste", text: i18n("Paste"), icon: "edit-paste", shortcut: "Ctrl+V" },
            { id: "delete", text: i18n("Delete"), icon: "edit-delete", enabled: sel },
            { id: "selectAll", text: i18n("Select all"), icon: "edit-select-all", shortcut: "Ctrl+A" },
            { separator: true },
            { id: "toggleComment", text: i18n("Comment or uncomment"), icon: "format-text-code", shortcut: "Ctrl+/" },
            { text: i18n("Lines"), icon: "format-justify-left", items: [
                { id: "duplicate", text: i18n("Duplicate"), icon: "edit-copy", shortcut: "Ctrl+D" },
                { id: "deleteLines", text: i18n("Delete lines"), icon: "edit-delete", shortcut: "Ctrl+Shift+L" },
                { id: "moveUp", text: i18n("Move up"), icon: "go-up", shortcut: "Ctrl+Shift+Up" },
                { id: "moveDown", text: i18n("Move down"), icon: "go-down", shortcut: "Ctrl+Shift+Down" }
            ] },
            { text: i18n("Case"), icon: "format-text-capitalize", items: [
                { id: "upper", text: i18n("UPPER CASE"), shortcut: "Ctrl+Shift+U" },
                { id: "lower", text: i18n("lower case"), shortcut: "Ctrl+U" },
                { id: "title", text: i18n("Title Case") }
            ] },
            { separator: true },
            { id: "markSelection", text: i18n("Mark all like this"), icon: "draw-highlight", enabled: editor.searchTextAtCursor() !== "" },
            { id: "find", text: i18n("Find…"), icon: "edit-find", shortcut: "Ctrl+F" }
        ]);
    }
    Native.NativeMenu {
        id: contextMenu
        onTriggered: id => page.commandRequested(id)
    }
}
