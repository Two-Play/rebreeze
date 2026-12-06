/*
    A list in a card whose order matters (apps for a file type, languages):
    each row with buttons to move it up, down and remove it; changed(ids)
    with the new order. The first row is marked (e.g. "Default").

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

Rectangle {
    id: root
    // [{id, name, icon, subtitle}]
    property var items: []
    property string firstLabel: ""
    property string emptyText: ""
    property bool removable: true
    property bool maskIcons: false
    signal changed(var ids)

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight
    radius: Style.radius
    color: Style.card
    border.color: Style.cardBorder

    function moved(from, to) {
        const ids = items.map(i => i.id);
        const [x] = ids.splice(from, 1);
        ids.splice(to, 0, x);
        changed(ids);
    }

    ColumnLayout {
        id: column
        width: parent.width
        spacing: 0
        QQC2.Label {
            visible: root.items.length === 0 && root.emptyText !== ""
            text: root.emptyText
            color: Style.subText
            Layout.margins: Kirigami.Units.gridUnit
        }
        Repeater {
            model: root.items
            delegate: SettingCard {
                id: row
                required property var modelData
                required property int index
                flat: index === 0
                nested: index > 0
                chevron: false
                leftPadding: Kirigami.Units.gridUnit
                iconName: modelData.icon || ""
                maskIcon: root.maskIcons
                title: modelData.name
                subtitle: index === 0 && root.firstLabel !== "" ? root.firstLabel : (modelData.subtitle || "")
                RowLayout {
                    spacing: 0
                    QQC2.ToolButton {
                        icon.name: "go-up"
                        enabled: row.index > 0
                        onClicked: root.moved(row.index, row.index - 1)
                        QQC2.ToolTip.text: i18n("Move up")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: i18n("Move %1 up", row.title)
                    }
                    QQC2.ToolButton {
                        icon.name: "go-down"
                        enabled: row.index < root.items.length - 1
                        onClicked: root.moved(row.index, row.index + 1)
                        QQC2.ToolTip.text: i18n("Move down")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: i18n("Move %1 down", row.title)
                    }
                    QQC2.ToolButton {
                        visible: root.removable
                        icon.name: "list-remove"
                        onClicked: root.changed(root.items.filter((_, i) => i !== row.index).map(i => i.id))
                        QQC2.ToolTip.text: i18n("Remove")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: i18n("Remove %1", row.title)
                    }
                }
            }
        }
    }
}
