/*
    The status bar: line and column, what is selected, and as buttons the
    zoom, insert or overwrite, the line endings, the encoding and the
    language – each opens its menu.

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

    // the editor page shown, or null
    property var page: null
    readonly property var view: page ? page.view : null
    readonly property var doc: page ? page.document : null
    signal menuRequested(string name, Item item)
    signal commandRequested(string id)

    readonly property string positionText: view ? i18n("Ln %1, Col %2", view.cursorLine, view.cursorColumn) : ""
    readonly property string selectionText: !view || !view.hasSelection ? ""
        : view.selectionLines > 1 ? i18n("%1 selected in %2 lines", view.selectionLength, view.selectionLines)
        : view.columnSelection ? i18n("%1 selected in a column", view.selectionLength)
        : i18np("%1 character selected", "%1 characters selected", view.selectionLength)
    readonly property string encodingText: {
        if (!doc) return "";
        switch (doc.encoding) {
        case "UTF-8-BOM": return i18n("UTF-8 with BOM");
        case "UTF-16LE": return "UTF-16 LE";
        case "UTF-16BE": return "UTF-16 BE";
        case "ISO-8859-1": return "Latin-1";
        }
        return doc.encoding;
    }

    implicitHeight: Kirigami.Units.gridUnit * 1.6
    color: "transparent"

    Rectangle {
        anchors.top: parent.top
        width: parent.width
        height: 1
        color: Style.separator
    }

    component Item_: QQC2.ToolButton {
        property string tip
        flat: true
        implicitHeight: bar.height - 2
        font.pointSize: Kirigami.Theme.smallFont.pointSize
        leftPadding: Kirigami.Units.smallSpacing * 2
        rightPadding: Kirigami.Units.smallSpacing * 2
        QQC2.ToolTip.text: tip
        QQC2.ToolTip.visible: hovered && tip !== ""
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.smallSpacing * 2
        anchors.rightMargin: Kirigami.Units.smallSpacing * 2
        spacing: 0
        visible: bar.view !== null

        Item_ {
            objectName: "position"
            text: bar.positionText
            tip: i18n("Go to line (Ctrl+G)")
            onClicked: bar.commandRequested("goToLine")
        }
        QQC2.Label {
            objectName: "selection"
            text: bar.selectionText
            color: Style.subText
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            visible: text !== ""
            Layout.leftMargin: Kirigami.Units.smallSpacing * 2
        }
        QQC2.Label {
            text: bar.view ? i18np("%1 line", "%1 lines", bar.view.lineCount) : ""
            color: Style.subText
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            Layout.leftMargin: Kirigami.Units.smallSpacing * 3
        }
        QQC2.Label {
            visible: bar.doc && bar.doc.readOnly
            text: i18n("Read-only")
            color: Style.neutral
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            Layout.leftMargin: Kirigami.Units.smallSpacing * 3
        }
        Item { Layout.fillWidth: true }

        Item_ {
            objectName: "zoom"
            text: Config.zoom + " %"
            tip: i18n("Zoom: Ctrl+Plus, Ctrl+Minus, Ctrl+0")
            onClicked: bar.commandRequested("zoomReset")
        }
        Item_ {
            objectName: "overwrite"
            text: bar.view && bar.view.overwrite ? i18nc("overwrite mode, short", "OVR") : i18nc("insert mode, short", "INS")
            tip: i18n("Insert or overwrite (Insert key)")
            onClicked: bar.commandRequested("overwrite")
        }
        Item_ {
            objectName: "lineEnding"
            text: bar.doc ? (bar.doc.mixedLineEndings ? i18nc("several kinds of line endings", "Mixed") : bar.doc.lineEnding) : ""
            tip: i18n("Line endings")
            onClicked: bar.menuRequested("lineEnding", this)
        }
        Item_ {
            objectName: "encoding"
            text: bar.encodingText
            tip: i18n("Encoding")
            onClicked: bar.menuRequested("encoding", this)
        }
        Item_ {
            objectName: "language"
            text: bar.page ? bar.page.languageTitle : ""
            tip: bar.doc && bar.doc.large ? i18n("Language (not highlighted: large file)") : i18n("Language")
            icon.name: bar.doc && bar.doc.large ? "dialog-information" : ""
            onClicked: bar.menuRequested("language", this)
        }
    }
}
