/*
    The overview: every mounted disk with its used and free space, what
    takes the space on the system disk (apps, system, snapshots, the home
    folder's documents, pictures, caches, …) and the largest folders and
    files, each with "Show in Files".

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Storage
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "overviewPage"
    signal openPage(string name)

    // the categories of the breakdown: their names and colours
    readonly property var names: ({
        rpm: i18n("Apps (RPM)"), flatpak: i18n("Apps (Flatpak)"), system: i18n("System"), snapshots: i18n("Btrfs snapshots"),
        documents: i18n("Documents"), pictures: i18n("Pictures"), videos: i18n("Videos"), music: i18n("Music"),
        downloads: i18n("Downloads"), caches: i18n("Caches"), trash: i18n("Trash"), other: i18n("Other")
    })
    readonly property var colors: ({
        rpm: "#3d8fd1", flatpak: "#62b6e8", system: "#8b95a1", snapshots: "#e0a040", documents: "#4caf7a",
        pictures: "#c070d0", videos: "#e06c75", music: "#d9b64a", downloads: "#3fb8a6", caches: "#9a7fd6",
        trash: "#b08a6a", other: "#6f7a86"
    })
    readonly property var parts: Storage.breakdown.filter(p => p.bytes > 0)
    readonly property real partsTotal: parts.reduce((s, p) => s + p.bytes, 0)

    function volumeName(v) {
        if (v.system) return i18n("System disk");
        if (v.label !== "") return v.label;
        return v.mountPoints[0];
    }
    function shortPath(p) {
        const home = Storage.homePath();
        return p.startsWith(home + "/") ? "~" + p.substring(home.length) : p;
    }

    PageTitle {
        title: i18n("Storage")
        subtitle: Storage.scanning ? i18n("Looking at your files… %1 so far", Storage.scannedFiles.toLocaleString(Qt.locale(), "f", 0))
                                   : i18n("What takes space on the disks")
        QQC2.Button {
            objectName: "refreshButton"
            visible: !Storage.scanning
            text: i18n("Look again")
            icon.name: "view-refresh"
            onClicked: { Storage.refresh(); Storage.scanAll(); }
        }
        QQC2.Button {
            visible: Storage.scanning
            text: i18n("Stop")
            icon.name: "process-stop"
            onClicked: Storage.cancel()
        }
    }

    Notice {
        objectName: "lowSpaceNotice"
        visible: Storage.spaceLevel > 0
        type: Storage.spaceLevel > 1 ? "error" : "warning"
        title: Storage.spaceLevel > 1 ? i18n("Almost no space left") : i18n("Little space left")
        text: i18n("Only %1 free on the system disk. Programs may fail when it is full.", Storage.formatSize(Storage.systemTotal - Storage.systemUsed))
        actionText: i18n("Clean up")
        onAction: page.openPage("cleanup")
    }

    // ---- disks ------------------------------------------------------------------------
    SectionLabel { text: i18n("Disks"); first: true }
    Repeater {
        model: Storage.volumes
        delegate: Card {
            required property var modelData
            required property int index
            objectName: "volume-" + index
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Layout.fillWidth: true
                Kirigami.Icon {
                    source: modelData.system ? "drive-harddisk-root" : modelData.home ? "user-home" : "drive-harddisk"
                    fallback: "drive-harddisk"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                }
                ColumnLayout {
                    spacing: Kirigami.Units.smallSpacing
                    Layout.fillWidth: true
                    RowLayout {
                        Layout.fillWidth: true
                        QQC2.Label {
                            text: page.volumeName(modelData)
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        QQC2.Label {
                            objectName: "freeText"
                            text: i18n("%1 free of %2", Storage.formatSize(modelData.free), Storage.formatSize(modelData.total))
                            color: modelData.freeRatio < 0.1 ? Style.negative : Style.subText
                        }
                    }
                    UsageBar {
                        value: modelData.total > 0 ? modelData.used / modelData.total : 0
                        warnAt: 0.9
                    }
                    QQC2.Label {
                        text: i18n("%1 used · %2 · %3", Storage.formatSize(modelData.used), modelData.mountPoints.join(", "), modelData.type)
                        color: Style.subText
                        font: Kirigami.Theme.smallFont
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }

    // ---- breakdown --------------------------------------------------------------------
    SectionLabel { text: i18n("What takes the space") }
    Card {
        objectName: "breakdown"
        spacing: Kirigami.Units.largeSpacing
        QQC2.Label {
            text: Storage.systemTotal > 0 ? i18n("%1 used of %2 on the disks of the system and your home folder", Storage.formatSize(Storage.systemUsed), Storage.formatSize(Storage.systemTotal))
                                          : ""
            color: Style.subText
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
        UsageBar {
            visible: page.parts.length === 0
            indeterminate: Storage.scanning
        }
        // one bar, a piece per category
        Row {
            id: stack
            visible: page.parts.length > 0
            Layout.fillWidth: true
            height: Kirigami.Units.gridUnit * 0.75
            spacing: 2
            Repeater {
                model: page.parts
                delegate: Rectangle {
                    required property var modelData
                    width: Math.max(2, (stack.width - (page.parts.length - 1) * 2) * modelData.bytes / Math.max(1, Storage.systemTotal))
                    height: stack.height
                    radius: 3
                    color: page.colors[modelData.id]
                    QQC2.ToolTip.text: page.names[modelData.id] + " · " + Storage.formatSize(modelData.bytes)
                    QQC2.ToolTip.visible: hover.hovered
                    HoverHandler { id: hover }
                }
            }
        }
        GridLayout {
            visible: page.parts.length > 0
            columns: page.width > Kirigami.Units.gridUnit * 36 ? 2 : 1
            columnSpacing: Kirigami.Units.gridUnit * 2
            rowSpacing: Kirigami.Units.smallSpacing
            Layout.fillWidth: true
            Repeater {
                model: Storage.breakdown
                delegate: RowLayout {
                    required property var modelData
                    objectName: "part-" + modelData.id
                    readonly property real bytes: modelData.bytes
                    spacing: Kirigami.Units.largeSpacing
                    Layout.fillWidth: true
                    Rectangle {
                        implicitWidth: Kirigami.Units.gridUnit * 0.6
                        implicitHeight: implicitWidth
                        radius: implicitWidth / 2
                        color: page.colors[modelData.id]
                    }
                    QQC2.Label {
                        text: page.names[modelData.id]
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                    QQC2.Label {
                        text: modelData.known ? Storage.formatSize(modelData.bytes) : i18nc("size not known", "unknown")
                        color: Style.subText
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }
        QQC2.Label {
            visible: Storage.breakdown.some(p => p.id === "snapshots" && !p.known)
            text: i18n("The size of the snapshots is known once they were read on the Snapshots page; until then it counts as System.")
            color: Style.subText
            font: Kirigami.Theme.smallFont
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }

    // ---- the largest ------------------------------------------------------------------
    component BigRow: SettingCard {
        id: row
        required property var modelData
        property bool folder: false
        flat: true
        chevron: false
        iconName: folder ? "folder" : "text-x-generic"
        title: modelData.name
        subtitle: page.shortPath(folder ? modelData.path : modelData.path.substring(0, modelData.path.lastIndexOf("/")))
        onClicked: Storage.showInFiles(modelData.path)
        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            QQC2.Label {
                text: Storage.formatSize(modelData.size)
                color: Style.subText
                font.features: { "tnum": 1 }
            }
            QQC2.ToolButton {
                objectName: "showButton"
                icon.name: "document-open-folder"
                display: QQC2.AbstractButton.IconOnly
                text: i18n("Show in Files")
                onClicked: Storage.showInFiles(row.modelData.path)
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
        }
    }

    SectionLabel { text: i18n("Largest folders"); visible: Storage.largeFolders.length > 0 }
    Card {
        objectName: "largeFolders"
        visible: Storage.largeFolders.length > 0
        padding: Kirigami.Units.smallSpacing
        spacing: 0
        Repeater {
            model: Storage.largeFolders.slice(0, 8)
            delegate: BigRow { folder: true; objectName: "folder-" + index; required property int index }
        }
    }
    SectionLabel { text: i18n("Largest files"); visible: Storage.largeFiles.length > 0 }
    Card {
        objectName: "largeFiles"
        visible: Storage.largeFiles.length > 0
        padding: Kirigami.Units.smallSpacing
        spacing: 0
        Repeater {
            model: Storage.largeFiles.slice(0, 8)
            delegate: BigRow { objectName: "file-" + index; required property int index }
        }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
