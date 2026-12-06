/*
    An app as a card in a grid: icon, name, two lines of what it does,
    where it comes from and whether it is installed.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

QQC2.AbstractButton {
    id: card

    property string appId
    property string name
    property string summary
    property string iconSource
    property string sources
    property bool installed: false
    property bool busy: false
    property int progress: -1

    implicitWidth: Kirigami.Units.gridUnit * 16
    implicitHeight: Kirigami.Units.gridUnit * 5.4
    hoverEnabled: true
    activeFocusOnTab: true
    Accessible.name: name
    Accessible.description: summary

    background: CardBackground { control: card }
    contentItem: RowLayout {
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            source: card.iconSource || "application-x-executable"
            fallback: "application-x-executable"
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: Kirigami.Units.largeSpacing
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.preferredWidth: Kirigami.Units.iconSizes.large
            Layout.preferredHeight: Kirigami.Units.iconSizes.large
            scale: card.down ? 0.94 : card.hovered ? 1.05 : 1
            Behavior on scale { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutBack } }
        }
        ColumnLayout {
            spacing: 2
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.largeSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing
            QQC2.Label {
                text: card.name
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: card.summary
                color: Style.subText
                font: Kirigami.Theme.smallFont
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Item { Layout.fillHeight: true }
            UsageBar {
                visible: card.busy
                value: card.progress >= 0 ? card.progress / 100 : 0
                warnAt: 2
            }
            RowLayout {
                visible: !card.busy
                spacing: Kirigami.Units.smallSpacing
                Kirigami.Icon {
                    visible: card.installed
                    source: "checkmark"
                    isMask: true
                    color: Style.accent
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small * 0.8
                    Layout.preferredHeight: Layout.preferredWidth
                }
                QQC2.Label {
                    text: card.installed ? i18n("Installed") : card.sources
                    color: card.installed ? Style.accent : Style.subText
                    font: Kirigami.Theme.smallFont
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }
    }
}
