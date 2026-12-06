/*
    An app as a row in a list (installed apps, updates): icon, name, a
    line below, and buttons on the right.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

QQC2.AbstractButton {
    id: row

    property string iconSource
    property string title
    property string subtitle
    default property alias trailing: trailingHost.data

    Layout.fillWidth: true
    implicitHeight: Math.max(Kirigami.Units.gridUnit * 3.4, content.implicitHeight + Kirigami.Units.largeSpacing * 2)
    hoverEnabled: true
    activeFocusOnTab: true
    Accessible.name: title
    Accessible.description: subtitle

    background: CardBackground { control: row }
    contentItem: RowLayout {
        id: content
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            source: row.iconSource || "application-x-executable"
            fallback: "application-x-executable"
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.preferredWidth: Kirigami.Units.iconSizes.medium
            Layout.preferredHeight: Kirigami.Units.iconSizes.medium
        }
        ColumnLayout {
            spacing: 1
            Layout.fillWidth: true
            QQC2.Label {
                text: row.title
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                visible: text !== ""
                text: row.subtitle
                color: Style.subText
                font: Kirigami.Theme.smallFont
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
        RowLayout {
            id: trailingHost
            spacing: Kirigami.Units.smallSpacing * 2
            Layout.rightMargin: Kirigami.Units.largeSpacing
        }
    }
}
