/*
    Facts about a device that hardly change (model, caches, driver, …):
    "label   value" lines in one or two columns, below the changing values.
    A value that cannot be read shows "Not available".

      DetailList { rows: [[i18n("Sockets"), "1"], [i18n("L3 cache"), ""]] }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

GridLayout {
    id: list
    // [[label, value], …]
    property var rows: []
    Layout.fillWidth: true
    Layout.topMargin: Kirigami.Units.smallSpacing
    columns: width > Kirigami.Units.gridUnit * 30 ? 4 : 2
    columnSpacing: Kirigami.Units.gridUnit
    rowSpacing: Kirigami.Units.smallSpacing
    Repeater {
        model: list.rows.length * 2
        delegate: QQC2.Label {
            required property int index
            readonly property var row: list.rows[index >> 1] || ["", ""]
            readonly property bool isValue: index % 2 === 1
            readonly property bool missing: isValue && (row[1] === "" || row[1] === undefined || row[1] === null)
            objectName: isValue ? "detailValue" : "detailLabel"
            text: isValue ? (missing ? i18n("Not available") : String(row[1])) : row[0]
            color: isValue && !missing ? Style.text : Style.subText
            font.features: { "tnum": 1 }
            elide: Text.ElideRight
            Layout.fillWidth: isValue
            Layout.preferredWidth: isValue ? Kirigami.Units.gridUnit * 6 : -1
            Layout.rightMargin: isValue && index % list.columns === list.columns - 1 ? 0 : Kirigami.Units.gridUnit
        }
    }
}
