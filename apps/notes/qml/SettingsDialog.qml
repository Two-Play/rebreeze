/*
    The settings: the colour of new notes, the text size, the shortcut
    for a new note, whether the notes start with the session, and where
    they are kept.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Notes
import ReBreeze.Ui
import "colors.js" as Colors

FormDialog {
    id: dialog

    property var hub
    title: i18n("Settings")
    acceptText: i18n("Close")
    acceptIcon: "dialog-close"
    cancelVisible: false
    contentWidth: Kirigami.Units.gridUnit * 26

    QQC2.Label {
        text: i18n("Colour of new notes")
        font.weight: Font.DemiBold
    }
    Row {
        objectName: "defaultColor"
        spacing: Kirigami.Units.smallSpacing
        Repeater {
            model: Colors.names
            delegate: QQC2.AbstractButton {
                id: swatch
                required property string modelData
                objectName: "default-" + modelData
                width: Kirigami.Units.gridUnit * 1.6
                height: width
                hoverEnabled: true
                Accessible.name: dialog.hub ? dialog.hub.colorLabel(modelData) : modelData
                QQC2.ToolTip.text: Accessible.name
                QQC2.ToolTip.visible: hovered
                onClicked: Settings.defaultColor = modelData
                background: Rectangle {
                    radius: width / 2
                    color: Colors.background(swatch.modelData, Style.dark)
                    border.width: Settings.defaultColor === swatch.modelData ? 2 : 1
                    border.color: Settings.defaultColor === swatch.modelData ? Style.accent : Colors.border(Style.dark)
                }
                contentItem: Item {}
            }
        }
    }

    QQC2.Label {
        Layout.topMargin: Kirigami.Units.largeSpacing
        text: i18n("Text size")
        font.weight: Font.DemiBold
    }
    RowLayout {
        Layout.fillWidth: true
        QQC2.Slider {
            id: scale
            objectName: "textScale"
            Layout.fillWidth: true
            from: 80
            to: 160
            stepSize: 10
            value: Settings.textScale
            onMoved: Settings.textScale = value
        }
        QQC2.Label {
            text: i18n("%1 %", Math.round(scale.value))
            Layout.preferredWidth: Kirigami.Units.gridUnit * 3
        }
    }

    QQC2.Label {
        Layout.topMargin: Kirigami.Units.largeSpacing
        text: i18n("Shortcut")
        font.weight: Font.DemiBold
    }
    QQC2.CheckBox {
        objectName: "globalShortcut"
        Layout.fillWidth: true
        text: i18n("%1 starts a new note anywhere", Desktop.shortcutKeys)
        checked: Desktop.globalShortcut
        onToggled: Desktop.globalShortcut = checked
    }
    QQC2.Label {
        Layout.fillWidth: true
        text: i18n("Takes effect after the next sign-in. The keys can be changed in the system settings under Shortcuts.")
        color: Style.subText
        wrapMode: Text.Wrap
        font: Kirigami.Theme.smallFont
    }

    QQC2.Label {
        Layout.topMargin: Kirigami.Units.largeSpacing
        text: i18n("Start")
        font.weight: Font.DemiBold
    }
    QQC2.Label {
        objectName: "autostart"
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: Desktop.autostart ? i18n("The notes come back on the desktop with every sign-in.")
                                : i18n("The notes show only when this program is started. Installed with “notes.sh install”, they come back with every sign-in.")
        color: Style.subText
    }

    QQC2.Label {
        Layout.topMargin: Kirigami.Units.largeSpacing
        text: i18n("Where the notes are kept")
        font.weight: Font.DemiBold
    }
    RowLayout {
        Layout.fillWidth: true
        QQC2.Label {
            Layout.fillWidth: true
            text: Notes.folder
            textFormat: Text.PlainText
            color: Style.subText
            elide: Text.ElideMiddle
        }
        QQC2.Button {
            text: i18n("Open")
            icon.name: "folder-open"
            onClicked: Qt.openUrlExternally(Notes.folderUrl)
        }
    }
    QQC2.Label {
        Layout.fillWidth: true
        text: i18n("One Markdown file per note: other programs and sync folders can read and change them.")
        color: Style.subText
        wrapMode: Text.Wrap
        font: Kirigami.Theme.smallFont
    }
}
