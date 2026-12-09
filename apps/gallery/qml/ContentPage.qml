/*
    Tiles and facts: plain cards, tiles, previews, facts and usage bars.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

ScrollPage {
    id: page

    property real usage: 0.42
    property string look: "ocean"
    property string place: "documents"

    PageTitle {
        title: i18n("Tiles and facts")
        subtitle: i18n("Surfaces for own content, tiles to choose from and facts to read")
    }

    Sample {
        title: "Card"
        description: i18n("A plain card without click behaviour; what is put inside is laid out in a column. padding and spacing set the room.")
        code: `
            Card {
                SectionLabel { first: true; text: i18n("Storage") }
                Label { text: … }
            }`
        Card {
            SectionLabel { first: true; text: i18n("Storage") }
            QQC2.Label {
                text: i18n("A card holds anything an app needs to show that is not a setting: a chart, a list of facts, a short text.")
                wrapMode: Text.Wrap
                color: Style.text
                Layout.fillWidth: true
            }
        }
    }

    Sample {
        title: "CardBackground"
        description: i18n("Only the card look of something clickable: hover, pressed, and an accent border when current or focused. For own buttons that should look like a card.")
        code: `
            AbstractButton {
                background: CardBackground { control: parent; current: chosen }
            }`
        row: true
        Repeater {
            model: [i18n("One"), i18n("Two"), i18n("Three")]
            delegate: QQC2.AbstractButton {
                id: own
                required property string modelData
                required property int index
                hoverEnabled: true
                implicitWidth: Kirigami.Units.gridUnit * 7
                implicitHeight: Kirigami.Units.gridUnit * 3
                text: modelData
                background: CardBackground { control: own; current: own.index === 1 }
                contentItem: QQC2.Label { text: own.text; color: Style.text; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            }
        }
        Item { Layout.fillWidth: true }
    }

    Sample {
        title: "InfoRow"
        description: i18n("A grey label and its value in a row, for facts in a card. Anything else (a link, a button, a usage bar) can be put inside.")
        code: `
            InfoRow { label: i18n("Size"); value: "12 MB" }
            InfoRow { label: i18n("Used"); UsageBar { value: 0.4 } }`
        InfoRow { label: i18n("Processor"); value: "Test CPU · 8 cores" }
        InfoRow { label: i18n("Memory"); value: "16 GB" }
        InfoRow {
            label: i18n("Long values wrap")
            value: i18n("A value that is longer than the room next to its label wraps onto the next line instead of being cut off.")
        }
        InfoRow {
            label: i18n("Opens with")
            labelAlignment: Qt.AlignVCenter
            QQC2.Button { text: i18n("Choose…"); icon.name: "document-open" }
        }
    }

    Sample {
        title: "UsageBar"
        description: i18n("How full something is: a thin bar on a quiet track that glides to every new value and turns red from warnAt on. indeterminate: busy, but how far is not known.")
        code: `
            UsageBar { value: 0.42 }
            UsageBar { value: 0.95; warnAt: 0.9 }     // red
            UsageBar { indeterminate: true }`
        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            UsageBar {
                objectName: "usageSample"
                value: page.usage
            }
            QQC2.Label { text: Math.round(page.usage * 100) + " %"; color: Style.subText; Layout.minimumWidth: Kirigami.Units.gridUnit * 2.5 }
        }
        QQC2.Slider {
            from: 0
            to: 1
            value: page.usage
            onMoved: page.usage = value
            Layout.preferredWidth: Kirigami.Units.gridUnit * 14
            Accessible.name: i18n("Usage")
        }
        QQC2.Label { text: i18n("Busy:"); color: Style.subText }
        UsageBar { indeterminate: true }
    }

    Sample {
        title: "Tile"
        description: i18n("A clickable tile with an icon, a name, a detail line and an optional usage bar – like the places and drives on the start page of the file manager. big: a larger icon.")
        code: `
            Tile { name: "Documents"; detail: "~/Documents"; iconName: "folder-documents" }
            Tile { name: "System"; iconName: "drive-harddisk"; usage: 0.72; detail: "…" }`
        GridLayout {
            columns: page.columnWidth > Kirigami.Units.gridUnit * 34 ? 3 : 2
            columnSpacing: Kirigami.Units.smallSpacing * 2
            rowSpacing: Kirigami.Units.smallSpacing * 2
            Layout.fillWidth: true
            Repeater {
                model: [{ id: "documents", name: i18n("Documents"), icon: "folder-documents", detail: "~/Documents" },
                        { id: "pictures", name: i18n("Pictures"), icon: "folder-pictures", detail: "~/Pictures" },
                        { id: "music", name: i18n("Music"), icon: "folder-music", detail: "~/Music" }]
                delegate: Tile {
                    required property var modelData
                    name: modelData.name
                    iconName: modelData.icon
                    detail: modelData.detail
                    current: page.place === modelData.id
                    onClicked: page.place = modelData.id
                    Layout.fillWidth: true
                }
            }
            Tile {
                name: i18n("System")
                iconName: "drive-harddisk"
                usage: 0.72
                detail: i18n("140 GB free of 500 GB")
                big: true
                Layout.fillWidth: true
            }
            Tile {
                name: i18n("Backup")
                iconName: "drive-removable-media"
                usage: 0.94
                detail: i18n("Nearly full")
                big: true
                Layout.fillWidth: true
            }
            Tile {
                name: i18n("Single-colour")
                iconName: "folder-cloud"
                maskIcon: true
                detail: "maskIcon: true"
                big: true
                Layout.fillWidth: true
            }
        }
    }

    Sample {
        title: "PreviewTile"
        description: i18n("A tile with a picture on top and the name below, for choosing one of several looks (themes, splash screens). The children are the picture.")
        code: `
            PreviewTile {
                name: "Ocean"; current: look === "ocean"
                onClicked: look = "ocean"
                Rectangle { anchors.fill: parent; gradient: … }
            }`
        RowLayout {
            spacing: Kirigami.Units.smallSpacing * 2
            Layout.fillWidth: true
            Repeater {
                model: [{ id: "ocean", name: i18n("Ocean"), a: "#1d4e89", b: "#4fb3d9" },
                        { id: "forest", name: i18n("Forest"), a: "#1e4d2b", b: "#8bc34a" },
                        { id: "sunset", name: i18n("Sunset"), a: "#7b2d26", b: "#f2a65a" },
                        { id: "slate", name: i18n("Slate"), a: "#2b2f36", b: "#8a94a6" }]
                delegate: PreviewTile {
                    required property var modelData
                    objectName: "look-" + modelData.id
                    name: modelData.name
                    current: page.look === modelData.id
                    onClicked: page.look = modelData.id
                    Rectangle {
                        anchors.fill: parent
                        radius: Style.radiusSmall
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: modelData.a }
                            GradientStop { position: 1; color: modelData.b }
                        }
                        // a window on the wallpaper
                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width * 0.55
                            height: parent.height * 0.5
                            radius: Style.radiusSmall
                            color: Qt.rgba(1, 1, 1, 0.85)
                            Rectangle { width: parent.width; height: parent.height * 0.22; topLeftRadius: Style.radiusSmall; topRightRadius: Style.radiusSmall; color: modelData.a; opacity: 0.6 }
                        }
                    }
                }
            }
        }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
