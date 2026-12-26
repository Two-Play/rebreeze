/*
    Markdown, shown as it reads: headings, lists, emphasis, code, tables
    and links (Qt's own Markdown), in a column of a comfortable width.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import ReBreeze.QuickLook
import ReBreeze.Ui

Item {
    id: root

    required property var info
    readonly property var content: Preview.readText(512 * 1024)
    readonly property bool failed: content.binary === true || content.error !== undefined
    readonly property alias text: edit.text
    readonly property alias document: edit
    readonly property size preferred: Qt.size(Kirigami.Units.gridUnit * 40, Kirigami.Units.gridUnit * 32)
    readonly property string detail: content.truncated ? i18n("only the beginning") : ""

    QQC2.ScrollView {
        anchors.fill: parent
        contentWidth: availableWidth
        TextEdit {
            id: edit
            objectName: "markdown"
            width: Math.min(parent.width, Kirigami.Units.gridUnit * 44)
            x: Math.max(0, (parent.width - width) / 2)
            padding: Kirigami.Units.gridUnit
            text: root.content.text || ""
            textFormat: TextEdit.MarkdownText
            readOnly: true
            selectByMouse: true
            activeFocusOnPress: false
            wrapMode: TextEdit.Wrap
            color: Style.text
            selectionColor: Style.selected
            selectedTextColor: Style.text
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.05
            onLinkActivated: link => { if (!testMode) Qt.openUrlExternally(link) }
            HoverHandler {
                cursorShape: edit.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.IBeamCursor
            }
        }
    }
}
