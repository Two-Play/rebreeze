/*
    A font file: its name, the alphabet and figures, and a sample text in
    several sizes, in the font itself.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Item {
    id: root

    required property var info
    readonly property alias loader: font
    readonly property bool failed: font.status === FontLoader.Error
    readonly property string family: font.status === FontLoader.Ready ? font.name : ""
    readonly property size preferred: Qt.size(Kirigami.Units.gridUnit * 40, Kirigami.Units.gridUnit * 30)
    readonly property string detail: family
    readonly property string sample: i18nc("a sentence with (nearly) every letter of the language", "The quick brown fox jumps over the lazy dog.")

    FontLoader {
        id: font
        source: root.info.url
    }

    QQC2.ScrollView {
        anchors.fill: parent
        contentWidth: availableWidth
        visible: root.family !== ""
        ColumnLayout {
            width: parent.width
            spacing: Kirigami.Units.largeSpacing
            Item { implicitHeight: Kirigami.Units.largeSpacing }
            QQC2.Label {
                objectName: "fontFamily"
                text: root.family
                textFormat: Text.PlainText
                font.family: root.family
                font.pixelSize: Kirigami.Units.gridUnit * 2.4
                color: Style.text
                elide: Text.ElideRight
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.gridUnit
                Layout.rightMargin: Kirigami.Units.gridUnit
            }
            Text {
                text: "ABCDEFGHIJKLMNOPQRSTUVWXYZ\nabcdefghijklmnopqrstuvwxyz\n0123456789 .,;:!?&@()[]{}€$%"
                font.family: root.family
                font.pixelSize: Kirigami.Units.gridUnit * 1.2
                color: Style.text
                wrapMode: Text.Wrap
                lineHeight: 1.2
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.gridUnit
                Layout.rightMargin: Kirigami.Units.gridUnit
            }
            Rectangle {
                color: Style.separator
                implicitHeight: 1
                Layout.fillWidth: true
            }
            Repeater {
                model: [12, 16, 20, 28, 36, 48, 64]
                RowLayout {
                    required property int modelData
                    spacing: Kirigami.Units.largeSpacing
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.gridUnit
                    Layout.rightMargin: Kirigami.Units.gridUnit
                    QQC2.Label {
                        text: parent.modelData
                        color: Style.subText
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 1.5
                        Layout.alignment: Qt.AlignTop
                        Layout.topMargin: Kirigami.Units.smallSpacing
                    }
                    Text {
                        text: root.sample
                        textFormat: Text.PlainText
                        font.family: root.family
                        font.pixelSize: parent.modelData
                        color: Style.text
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }
            Item { implicitHeight: Kirigami.Units.largeSpacing }
        }
    }
}
