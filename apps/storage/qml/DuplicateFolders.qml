/*
    Where the duplicate files are looked for: the person's folders, each
    one on or off.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Storage
import ReBreeze.Ui

ColumnLayout {
    id: box
    spacing: 0
    readonly property var all: Storage.defaultDuplicateFolders()
    readonly property var chosen: (Config.revision, Config.options("duplicates").folders || all)

    QQC2.Label {
        text: i18n("Look in these folders:")
        Layout.fillWidth: true
    }
    Flow {
        spacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Repeater {
            model: box.all
            delegate: QQC2.CheckBox {
                required property string modelData
                objectName: "folder-" + modelData.substring(modelData.lastIndexOf("/") + 1)
                text: modelData.substring(modelData.lastIndexOf("/") + 1)
                checked: box.chosen.indexOf(modelData) >= 0
                onToggled: {
                    let list = box.chosen.filter(f => f !== modelData);
                    if (checked) list.push(modelData);
                    Storage.setDuplicateFolders(list);
                }
            }
        }
    }
}
