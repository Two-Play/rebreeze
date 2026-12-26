/*
    Title of a detail view (device and model) with the big number on the
    right.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

RowLayout {
    id: head
    property string title
    property string subtitle
    default property alias value: valueHost.data
    Layout.fillWidth: true
    ColumnLayout {
        spacing: 0
        Layout.fillWidth: true
        Kirigami.Heading {
            text: head.title
            level: 2
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        QQC2.Label {
            text: head.subtitle
            visible: text !== ""
            color: Style.subText
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }
    Item {
        id: valueHost
        implicitWidth: childrenRect.width
        implicitHeight: childrenRect.height
    }
}
