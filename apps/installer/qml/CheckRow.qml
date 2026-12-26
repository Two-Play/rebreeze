/*
    One fact about the system in the welcome card: a round mark (ok,
    missing but optional, missing and needed), what it is and what that
    means.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui
import ReBreeze.Ui.Native

RowLayout {
    id: row
    // "ok", "optional" (missing, works without) or "missing" (needed)
    property string state: "ok"
    property string title
    property string detail

    spacing: Kirigami.Units.largeSpacing
    Layout.fillWidth: true
    Accessible.role: Accessible.StaticText
    Accessible.name: title + (detail !== "" ? ", " + detail : "")

    Rectangle {
        Layout.alignment: Qt.AlignTop
        Layout.topMargin: 2
        implicitWidth: Kirigami.Units.iconSizes.smallMedium
        implicitHeight: implicitWidth
        radius: width / 2
        color: row.state === "ok" ? Style.positive : row.state === "optional" ? Style.neutral : Style.negative
        Kirigami.Icon {
            anchors.centerIn: parent
            width: parent.width * 0.7
            height: width
            source: Icons.symbolic(row.state === "ok" ? "checkmark" : row.state === "optional" ? "help-hint" : "dialog-close")
            isMask: true
            color: Style.luminance(parent.color) > 0.45 ? "#1a1a1a" : "white"
        }
    }
    ColumnLayout {
        spacing: 0
        Layout.fillWidth: true
        QQC2.Label {
            text: row.title
            Layout.fillWidth: true
            wrapMode: Text.Wrap
        }
        QQC2.Label {
            visible: text !== ""
            text: row.detail
            color: Style.subText
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }
}
