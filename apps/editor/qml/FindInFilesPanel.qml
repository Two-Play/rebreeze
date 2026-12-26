/*
    "Find in files" (Ctrl+Shift+F), below the text: what to look for, in
    which folder and which files, the options, then every matching line
    grouped by file. A click on a line opens the file there.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Editor
import ReBreeze.Ui

Rectangle {
    id: panel

    property string defaultFolder
    property string folder: ""
    property bool caseSensitive: false
    property bool wholeWord: false
    property bool regex: false
    property alias text: findField.text
    property alias filters: filterField.text
    readonly property alias search: search
    readonly property alias results: resultList
    signal resultActivated(string path, int line, int column, int length)
    signal browseRequested()

    function open(initial) {
        visible = true;
        if (folder === "") folder = defaultFolder;
        if (initial && initial !== "" && initial.indexOf("\n") < 0) findField.text = initial;
        findField.forceActiveFocus();
        findField.selectAll();
    }
    function close() {
        search.cancel();
        visible = false;
    }
    function start() {
        if (findField.text === "") return;
        const flags = (caseSensitive ? EditorView.CaseSensitive : 0) | (wholeWord ? EditorView.WholeWord : 0) | (regex ? EditorView.RegularExpression : 0);
        search.start(folder !== "" ? folder : defaultFolder, findField.text, flags, filterField.text);
    }

    visible: false
    objectName: "findInFiles"
    implicitHeight: Math.max(Kirigami.Units.gridUnit * 8, height_)
    property real height_: Kirigami.Units.gridUnit * 14
    color: Style.glass ? Style.alpha(Style.window, 0.3) : Style.window

    FindInFiles { id: search }

    // the top edge: drag to change the height
    Rectangle {
        anchors.top: parent.top
        width: parent.width
        height: 1
        color: Style.separator
        MouseArea {
            anchors.fill: parent
            anchors.topMargin: -3
            anchors.bottomMargin: -3
            cursorShape: Qt.SplitVCursor
            property real startY
            property real startHeight
            onPressed: mouse => { startY = mapToItem(null, 0, mouse.y).y; startHeight = panel.height_; }
            onPositionChanged: mouse => panel.height_ = Math.max(Kirigami.Units.gridUnit * 8, startHeight - (mapToItem(null, 0, mouse.y).y - startY))
        }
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

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing * 2
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            QQC2.Label {
                text: i18n("Find in files")
                font.weight: Font.DemiBold
                Layout.rightMargin: Kirigami.Units.smallSpacing * 2
            }
            SearchField {
                id: findField
                objectName: "filesFindField"
                Layout.fillWidth: true
                Layout.preferredWidth: Kirigami.Units.gridUnit * 14
                placeholderText: i18n("Find")
                Keys.onReturnPressed: panel.start()
                Keys.onEnterPressed: panel.start()
                Keys.onEscapePressed: panel.close()
            }
            Toggle {
                icon.name: "format-text-uppercase"
                tip: i18n("Match case")
                checked: panel.caseSensitive
                onToggled: panel.caseSensitive = checked
            }
            Toggle {
                icon.name: "format-text-underline-squiggle"
                tip: i18n("Whole words")
                checked: panel.wholeWord
                onToggled: panel.wholeWord = checked
            }
            Toggle {
                icon.name: "code-context"
                tip: i18n("Regular expression")
                checked: panel.regex
                onToggled: panel.regex = checked
            }
            QQC2.TextField {
                id: filterField
                objectName: "filterField"
                Layout.preferredWidth: Kirigami.Units.gridUnit * 8
                placeholderText: i18n("Files: *.cpp *.h")
                Keys.onReturnPressed: panel.start()
                Keys.onEnterPressed: panel.start()
            }
            QQC2.Button {
                text: App.fileName(panel.folder !== "" ? panel.folder : panel.defaultFolder)
                icon.name: "folder"
                Layout.maximumWidth: Kirigami.Units.gridUnit * 10
                onClicked: panel.browseRequested()
                QQC2.ToolTip.text: i18n("Search in %1 – click for another folder", panel.folder !== "" ? panel.folder : panel.defaultFolder)
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
            QQC2.Button {
                objectName: "filesSearch"
                text: search.running ? i18n("Stop") : i18n("Search")
                icon.name: search.running ? "process-stop" : "edit-find"
                highlighted: !search.running
                enabled: findField.text !== ""
                onClicked: search.running ? search.cancel() : panel.start()
            }
            QQC2.ToolButton {
                icon.name: "window-close-symbolic"
                display: QQC2.AbstractButton.IconOnly
                onClicked: panel.close()
                QQC2.ToolTip.text: i18n("Close (Esc)")
                Accessible.name: i18n("Close (Esc)")
                QQC2.ToolTip.visible: hovered
            }
        }

        QQC2.Label {
            objectName: "filesSummary"
            Layout.fillWidth: true
            color: search.error !== "" ? Style.negative : Style.subText
            elide: Text.ElideRight
            text: search.error === "folder" ? i18n("The folder does not exist.")
                : search.error !== "" ? i18n("Invalid expression: %1", search.error)
                : search.pattern === "" ? i18n("Searches the text files in a folder and the folders in it. Hidden folders are left out.")
                : search.running ? i18n("Searching… %1 matches so far in %2 files", search.matchCount, search.searchedFiles)
                : search.matchCount === 0 ? i18n("No matches for “%1” in %2 files.", search.pattern, search.searchedFiles)
                : (i18np("%1 match", "%1 matches", search.matchCount) + " " + i18np("in %1 file", "in %1 files", search.fileCount)
                   + (search.truncated ? " " + i18n("(stopped at the limit)") : ""))
        }

        ListView {
            id: resultList
            objectName: "filesResults"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: search
            boundsBehavior: Flickable.StopAtBounds
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
            section.property: "relativePath"
            section.delegate: RowLayout {
                required property string section
                width: resultList.width
                height: Style.rowHeight
                spacing: Kirigami.Units.smallSpacing * 2
                Kirigami.Icon {
                    source: App.iconFor(section)
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    Layout.leftMargin: Kirigami.Units.smallSpacing
                }
                QQC2.Label {
                    text: section
                    textFormat: Text.PlainText
                    font.weight: Font.DemiBold
                    elide: Text.ElideMiddle
                    Layout.fillWidth: true
                }
            }
            delegate: QQC2.ItemDelegate {
                id: hit
                required property int index
                required property string filePath
                required property int line
                required property int column
                required property int length
                required property string preview
                required property int previewStart
                width: resultList.width
                height: Style.rowHeight
                background: NavHighlight {
                    hovered: hit.hovered
                    selected: resultList.currentIndex === hit.index
                }
                onClicked: {
                    resultList.currentIndex = index;
                    panel.resultActivated(filePath, line, column, length);
                }
                function escapeHtml(s) {
                    return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
                }
                contentItem: RowLayout {
                    spacing: Kirigami.Units.smallSpacing * 2
                    QQC2.Label {
                        text: hit.line
                        color: Style.subText
                        font.family: Config.fontFamily
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 3
                    }
                    QQC2.Label {
                        textFormat: Text.StyledText
                        font.family: Config.fontFamily
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        text: hit.escapeHtml(hit.preview.substring(0, hit.previewStart))
                              + "<b><font color='" + Style.accent + "'>" + hit.escapeHtml(hit.preview.substr(hit.previewStart, hit.length)) + "</font></b>"
                              + hit.escapeHtml(hit.preview.substring(hit.previewStart + hit.length))
                    }
                }
            }
        }
    }
}
