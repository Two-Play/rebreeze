/*
    One item of a clean-up category: a check box (none when it must stay),
    its name, what it is or why it stays, its date and size, and "Show in
    Files" where it is a file of the person's own.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Storage
import ReBreeze.Ui

RowLayout {
    id: row
    required property var modelData
    property bool showPath: false
    signal toggled(bool on)

    objectName: "item-" + modelData.key
    spacing: Kirigami.Units.largeSpacing
    Layout.fillWidth: true
    implicitHeight: Math.max(Kirigami.Units.gridUnit * 2.2, texts.implicitHeight + Kirigami.Units.smallSpacing * 2)
    opacity: modelData.kept ? 0.75 : 1

    QQC2.CheckBox {
        objectName: "check"
        checked: modelData.checked
        enabled: !modelData.kept
        onToggled: row.toggled(checked)
        Accessible.name: modelData.name
    }
    ColumnLayout {
        id: texts
        spacing: 0
        Layout.fillWidth: true
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            Layout.fillWidth: true
            QQC2.Label {
                text: modelData.name
                elide: Text.ElideMiddle
                Layout.fillWidth: true
            }
        }
        QQC2.Label {
            readonly property string when: modelData.date > 0 ? new Date(modelData.date).toLocaleDateString(Qt.locale(), Locale.ShortFormat) : ""
            text: [modelData.reason !== "" ? modelData.reason : modelData.detail, when].filter(s => s !== "").join(" · ")
            visible: text !== ""
            color: modelData.reason !== "" && !modelData.kept ? Style.neutral : Style.subText
            font: Kirigami.Theme.smallFont
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }
    QQC2.Label {
        text: modelData.size >= 0 ? Storage.formatSize(modelData.size) : ""
        color: Style.subText
        font.features: { "tnum": 1 }
    }
    QQC2.ToolButton {
        visible: row.showPath && modelData.path !== undefined && modelData.path !== ""
        icon.name: "document-open-folder"
        display: QQC2.AbstractButton.IconOnly
        text: i18n("Show in Files")
        onClicked: Storage.showInFiles(modelData.path)
        QQC2.ToolTip.text: text
        QQC2.ToolTip.visible: hovered
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
    }
}
