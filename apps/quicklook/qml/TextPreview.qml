/*
    Text and code: the beginning of the file (up to 512 KiB) in a fixed
    font with line numbers, in colour by its language (KDE's syntax
    highlighting, the same as in Kate). A file that turns out to be
    binary gives way to the facts.

    The colours need org.kde.syntaxhighlighting at run time; without it
    the text shows plain.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.QuickLook
import ReBreeze.Ui

Item {
    id: root

    required property var info
    readonly property var content: Preview.readText(512 * 1024)
    readonly property bool failed: content.binary === true || content.error !== undefined
    readonly property int lines: content.text ? content.text.split("\n").length - (content.text.endsWith("\n") ? 1 : 0) : 0
    readonly property alias text: edit.text
    // the language it is coloured as ("" without colours)
    property string language: ""
    property var highlighter: null
    readonly property size preferred: Qt.size(Kirigami.Units.gridUnit * 44, Kirigami.Units.gridUnit * 32)
    readonly property string detail: {
        const parts = [i18np("1 line", "%1 lines", lines)];
        if (language !== "" && language !== "None") parts.push(language);
        if (content.truncated) parts.push(i18n("only the beginning"));
        return parts.join(" · ");
    }

    QQC2.ScrollView {
        id: scroll
        anchors.fill: parent
        QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AsNeeded

        Row {
            spacing: Kirigami.Units.largeSpacing
            padding: Kirigami.Units.largeSpacing
            // line numbers
            Text {
                id: numbers
                text: {
                    const n = Math.min(root.lines, 100000), out = [];
                    for (let i = 1; i <= n; ++i) out.push(i);
                    return out.join("\n");
                }
                font: edit.font
                color: Style.subText
                horizontalAlignment: Text.AlignRight
                topPadding: edit.topPadding
                opacity: 0.7
            }
            TextEdit {
                id: edit
                objectName: "textEdit"
                text: root.content.text || ""
                textFormat: TextEdit.PlainText
                readOnly: true
                selectByMouse: true
                // the keys stay with the window (arrows go to the next file)
                activeFocusOnPress: false
                font: Kirigami.Theme.fixedWidthFont
                color: Style.text
                selectionColor: Style.selected
                selectedTextColor: Style.text
                wrapMode: TextEdit.NoWrap
            }
        }
    }

    // the colours, if KDE's syntax highlighting is there
    Component.onCompleted: {
        if (failed) return;
        try {
            highlighter = Qt.createQmlObject(`
                import org.kde.syntaxhighlighting
                SyntaxHighlighter {
                    property string fileName
                    property string mimeType
                    property bool dark
                    readonly property string language: definition.name
                    definition: {
                        let d = Repository.definitionForFileName(fileName);
                        if (d.name === "") d = Repository.definitionForMimeType(mimeType);
                        return d.name === "" ? Repository.definitionForName("None") : d;
                    }
                    theme: Repository.defaultTheme(dark ? Repository.DarkTheme : Repository.LightTheme)
                }`, root, "highlighter");
            highlighter.fileName = info.name;
            highlighter.mimeType = info.mime;
            highlighter.dark = Qt.binding(() => Style.dark);
            highlighter.textEdit = edit;
            language = Qt.binding(() => highlighter.language);
        } catch (e) {
            console.warn("no syntax highlighting:", e);
        }
    }
}
