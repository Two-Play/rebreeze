/*
    One line of facts: a grey label on the left, the value on the right.
    For a plain text set value; for anything else (links, buttons, a
    UsageBar) put it inside.

    InfoRow { label: i18n("Size"); value: "12 MB" }
    InfoRow { label: i18n("Opens with"); QQC2.ComboBox { … } }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

RowLayout {
    id: row

    property string label
    property string value
    property real labelWidth: Kirigami.Units.gridUnit * 8
    // top for long values; centred next to a field
    property int labelAlignment: Qt.AlignTop

    Layout.fillWidth: true
    spacing: Kirigami.Units.largeSpacing

    QQC2.Label {
        textFormat: Text.PlainText
        text: row.label
        color: Style.subText
        elide: Text.ElideRight
        Layout.preferredWidth: row.labelWidth
        Layout.alignment: row.labelAlignment
    }
    QQC2.Label {
        textFormat: Text.PlainText
        visible: row.value !== ""
        text: row.value
        color: Style.text
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        // right click: copy the value
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: copyMenu.popup()
        }
        TextEdit {
            id: clipboard
            visible: false
            text: row.value
        }
        QQC2.Menu {
            id: copyMenu
            QQC2.MenuItem {
                text: i18n("Copy")
                icon.name: "edit-copy"
                onTriggered: {
                    clipboard.selectAll();
                    clipboard.copy();
                }
            }
        }
    }
}
