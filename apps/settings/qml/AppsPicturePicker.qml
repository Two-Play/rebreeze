/*
    Choosing a user picture: the pictures that come with Plasma, the
    initials on a colour (like KDE's "Users" module) or a picture file.
    picked(file) with the file AccountsService should copy.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

FormDialog {
    id: dialog
    property string name
    signal picked(string file)
    property string chosen: ""
    readonly property var avatars: visible ? AppsUsers.avatars() : []
    readonly property var colors: ["#3DAEE9", "#926EE4", "#E93D58", "#E9643A", "#EF973C", "#E8CB2D", "#3DD425", "#00D485", "#00D3B8", "#232629"]

    title: i18n("Change picture")
    acceptText: i18n("Use picture")
    acceptEnabled: chosen !== ""
    contentWidth: Kirigami.Units.gridUnit * 26
    onAboutToShow: chosen = ""
    onAccepted: picked(chosen)

    QQC2.Label { text: i18n("Initials") }
    Flow {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        Repeater {
            model: dialog.colors
            delegate: QQC2.AbstractButton {
                id: swatch
                required property string modelData
                width: Kirigami.Units.gridUnit * 2.4
                height: width
                property string file: ""
                checked: dialog.chosen !== "" && dialog.chosen === file
                onClicked: { file = AppsUsers.initialsPicture(dialog.name, modelData); dialog.chosen = file; }
                Accessible.name: i18n("Initials on %1", modelData)
                contentItem: Rectangle {
                    radius: width / 2
                    color: swatch.modelData
                    border.width: swatch.checked ? 3 : 0
                    border.color: Style.accent
                    QQC2.Label {
                        anchors.centerIn: parent
                        text: dialog.name.split(" ").filter(w => w).slice(0, 2).map(w => w.charAt(0).toUpperCase()).join("")
                        color: Qt.color(swatch.modelData).hslLightness > 0.6 ? "#232629" : "white"
                        font.weight: Font.DemiBold
                    }
                }
            }
        }
    }
    QQC2.Label { text: i18n("Pictures"); visible: dialog.avatars.length > 0 }
    QQC2.ScrollView {
        visible: dialog.avatars.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: Kirigami.Units.gridUnit * 12
        GridView {
            id: grid
            clip: true
            cellWidth: Kirigami.Units.gridUnit * 4
            cellHeight: cellWidth
            model: dialog.avatars
            delegate: QQC2.AbstractButton {
                id: tile
                required property string modelData
                width: grid.cellWidth
                height: grid.cellHeight
                checked: dialog.chosen === modelData
                onClicked: dialog.chosen = modelData
                Accessible.name: modelData.split("/").pop().replace(/\.\w+$/, "")
                contentItem: Item {
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: width / 2
                        color: "transparent"
                        border.width: tile.checked ? 3 : 0
                        border.color: Style.accent
                    }
                    AppsAvatar {
                        anchors.centerIn: parent
                        size: parent.width - 10
                        source: tile.modelData
                        name: " "
                    }
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        QQC2.Button {
            text: i18n("Choose a file…")
            icon.name: "document-open"
            onClicked: fileDialog.open()
        }
        QQC2.Label {
            visible: dialog.chosen !== "" && dialog.avatars.indexOf(dialog.chosen) < 0 && dialog.chosen.indexOf("rebreeze-avatar-") < 0
            text: dialog.chosen.split("/").pop()
            elide: Text.ElideMiddle
            Layout.fillWidth: true
        }
    }
    FileDialog {
        id: fileDialog
        nameFilters: [i18n("Pictures (*.png *.jpg *.jpeg *.webp *.bmp *.gif)")]
        currentFolder: "file://" + Sys.homePath()
        onAccepted: dialog.chosen = decodeURIComponent(String(selectedFile).replace(/^file:\/\//, ""))
    }
}
