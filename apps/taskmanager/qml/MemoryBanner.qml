/*
    Shown on every page while the memory is fuller than the warning limit.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager
import ReBreeze.Ui

Rectangle {
    id: banner

    property bool showButton: true
    signal memoryHogs()

    readonly property bool active: System.warnEnabled && System.memPercent >= System.warnThreshold
    readonly property color tone: Style.negative

    Layout.fillWidth: true
    visible: active
    implicitHeight: row.implicitHeight + Kirigami.Units.largeSpacing * 2
    radius: Style.radius
    color: Qt.rgba(tone.r, tone.g, tone.b, Style.dark ? 0.16 : 0.1)
    border.color: Qt.rgba(tone.r, tone.g, tone.b, 0.45)
    Layout.bottomMargin: Kirigami.Units.largeSpacing

    RowLayout {
        id: row
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        anchors.leftMargin: Kirigami.Units.gridUnit
        spacing: Kirigami.Units.gridUnit * 0.8
        Kirigami.Icon {
            source: "dialog-warning"
            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
        }
        ColumnLayout {
            spacing: 1
            Layout.fillWidth: true
            QQC2.Label {
                text: i18n("Memory almost full (%1 %)", Math.round(System.memPercent))
                font.weight: Font.DemiBold
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
            QQC2.Label {
                text: i18n("%1 of %2 in use. Close apps you do not need, or the computer may become slow.",
                           System.formatBytes(System.memUsed), System.formatBytes(System.memTotal))
                color: Style.subText
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
        QQC2.Button {
            visible: banner.showButton
            text: i18n("Show biggest apps")
            onClicked: banner.memoryHogs()
        }
    }
}
