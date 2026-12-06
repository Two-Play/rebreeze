/*
    Own page "File search": everything of the KDE module "File Search"
    (kcm_baloofile). What the indexer reads (nothing, names, contents),
    hidden files, its state and progress with pausing, the folders it
    indexes or skips, file types and name patterns it skips, deleting
    the index and indexing again. Changes go through balooctl6 into
    baloofilerc, and the running indexer re-reads them, like in KDE.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "privacy"
    title: i18n("File search")

    // "" = the page; "folders", "types" = the lists
    property string level: ""
    readonly property var levelTitles: ({ folders: i18n("Folders"), types: i18n("Skipped files") })
    trail: level !== "" ? [levelTitles[level]] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: contentItem.contentY = 0

    function get(group, key, fallback) {
        Sys.revision; PrivTools.revision;
        return Sys.read("baloofilerc", group, key, fallback);
    }
    readonly property bool indexing: get("Basic Settings", "Indexing-Enabled", true) === true
    readonly property bool contents: get("General", "only basic indexing", false) !== true
    // "off", "names" or "contents"
    readonly property string mode: !indexing ? "off" : contents ? "contents" : "names"
    function setMode(m) {
        if (m === "off") {
            Sys.run("balooctl6", ["disable"]);
        } else {
            PrivTools.balooSet("contentIndexing", m === "contents");
            if (!indexing) Sys.run("balooctl6", ["enable"]);
        }
        Sys.touch();
        later.restart();
    }

    // the indexer's state, refreshed while the page is shown
    property int tick: 0
    Timer { interval: 2000; repeat: true; running: page.visible && page.indexing; onTriggered: page.tick++ }
    Timer { id: later; interval: 1500; onTriggered: { Sys.touch(); page.tick++; } }
    readonly property var status: { tick; Sys.revision; return PrivTools.balooStatus(); }
    // Baloo's IndexerState
    readonly property int state: {
        tick;
        if (!status.running) return 10;
        const s = Sys.prop("session", "org.kde.baloo", "/scheduler", "org.kde.baloo.scheduler", "state");
        return s === undefined || s === null ? 10 : Number(s);
    }
    readonly property var stateNames: [i18n("Idle"), i18n("Paused"), i18n("Indexing for the first time"), i18n("Indexing new files"),
        i18n("Indexing changed files"), i18n("Indexing file attributes"), i18n("Indexing file contents"), i18n("Looking for files not yet indexed"),
        i18n("Checking for removed files"), i18n("Idle to save power"), i18n("Not running"), i18n("Starting")]
    readonly property string currentFile: {
        tick;
        return status.running ? String(Sys.prop("session", "org.kde.baloo", "/fileindexer", "org.kde.baloo.fileindexer", "currentFile") || "") : "";
    }
    readonly property real progress: status.indexed > 0 && status.waiting >= 0 ? status.indexed / (status.indexed + status.waiting) : 0
    // the indexer only tells the current file to registered monitors
    Component.onCompleted: if (status.running) Sys.callAsync("session", "org.kde.baloo", "/fileindexer", "org.kde.baloo.fileindexer", "registerMonitor")
    Component.onDestruction: if (status.running) Sys.callAsync("session", "org.kde.baloo", "/fileindexer", "org.kde.baloo.fileindexer", "unregisterMonitor")

    readonly property var included: { Sys.revision; PrivTools.revision; return level === "folders" ? PrivTools.balooList("includeFolders") : []; }
    readonly property var excluded: { Sys.revision; PrivTools.revision; return level === "folders" ? PrivTools.balooList("excludeFolders") : []; }
    readonly property var mimes: { Sys.revision; PrivTools.revision; return level === "types" ? PrivTools.balooList("excludeMimetypes") : []; }
    readonly property var filters: { Sys.revision; PrivTools.revision; return level === "types" ? PrivTools.balooList("excludeFilters") : []; }
    function local(url) { return decodeURIComponent(String(url).replace(/^file:\/\//, "")); }

    // ---- The page itself ----------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            text: i18n("File search finds your files by name, and by what is in them, from the start menu, the search and Dolphin.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        RadioCard {
            iconName: "edit-find"
            title: i18n("What to index")
            model: [
                { value: "off", text: i18n("Nothing"), subtitle: i18n("No file search in the start menu; apps show fewer details of files") },
                { value: "names", text: i18n("File names"), subtitle: i18n("Fast and small") },
                { value: "contents", text: i18n("File names and contents"), subtitle: i18n("Finds words inside documents; needs more space and time") }
            ]
            value: page.mode
            onActivated: v => page.setMode(v)
        }
        SwitchCard {
            visible: page.indexing
            iconName: "view-hidden"
            title: i18n("Index hidden files and folders")
            subtitle: i18n("Names that start with a dot")
            isOn: page.get("General", "index hidden folders", false) === true
            onSwitched: on => PrivTools.balooSet("hidden", on)
        }
        Notice {
            visible: !page.indexing && PrivTools.balooIndexFileSize() > 0
            type: "info"
            text: i18n("The index of earlier searches still takes %1. Deleting it frees the space; turning indexing on later starts from the beginning.", PrivTools.formatSize(PrivTools.balooIndexFileSize()))
            actionText: i18n("Delete index")
            onAction: purgeDialog.open()
        }

        // state and progress
        Card {
            visible: page.indexing
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.gridUnit * 0.8
                    Kirigami.Icon {
                        source: page.state === 1 ? "media-playback-pause" : "view-refresh"
                        isMask: true
                        color: Style.text
                        Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                        Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                    }
                    ColumnLayout {
                        spacing: 1
                        Layout.fillWidth: true
                        QQC2.Label {
                            objectName: "balooState"
                            text: page.stateNames[page.state] || ""
                            color: Style.text
                        }
                        QQC2.Label {
                            text: page.status.indexed >= 0
                                  ? i18n("%1 files indexed, %2 waiting, %3 % done", Number(page.status.indexed).toLocaleString(Qt.locale(), "f", 0),
                                         Number(Math.max(0, page.status.waiting)).toLocaleString(Qt.locale(), "f", 0), Math.floor(page.progress * 100))
                                  : i18n("No index yet")
                            color: Style.subText
                            font: Kirigami.Theme.smallFont
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                    }
                    QQC2.Button {
                        visible: page.status.running
                        text: page.state === 1 ? i18n("Resume") : i18n("Pause")
                        icon.name: page.state === 1 ? "media-playback-start" : "media-playback-pause"
                        onClicked: {
                            Sys.call("session", "org.kde.baloo", "/scheduler", "org.kde.baloo.scheduler", page.state === 1 ? "resume" : "suspend");
                            page.tick++;
                        }
                    }
                }
                UsageBar {
                    value: page.progress
                    warnAt: 2
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    visible: page.currentFile !== ""
                    text: i18n("Now: %1", page.currentFile)
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                    elide: Text.ElideMiddle
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    visible: page.status.size !== "" || page.status.failed > 0
                    text: page.status.failed > 0 ? i18np("Index size %2, %1 file could not be indexed", "Index size %2, %1 files could not be indexed", page.status.failed, page.status.size)
                                                 : i18n("Index size %1", page.status.size)
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                    Layout.fillWidth: true
                }
            }
        }

        SectionLabel { visible: page.indexing; text: i18n("What is searched") }
        SettingCard {
            visible: page.indexing
            iconName: "folder"
            title: i18n("Folders")
            subtitle: i18n("Which folders are indexed and which are left out")
            onClicked: page.level = "folders"
        }
        SettingCard {
            visible: page.indexing
            iconName: "document-close"
            title: i18n("Skipped files")
            subtitle: i18n("File types and name patterns that are never indexed")
            onClicked: page.level = "types"
        }

        SectionLabel { visible: page.indexing; text: i18n("Index") }
        SettingCard {
            visible: page.indexing
            iconName: "edit-find"
            title: i18n("Look for files not yet indexed")
            subtitle: i18n("For example after files were copied while indexing was off")
            chevron: false
            QQC2.Button {
                text: i18n("Check")
                onClicked: { Sys.start("balooctl6", ["check"]); later.restart(); }
            }
        }
        SettingCard {
            visible: page.indexing
            iconName: "view-refresh"
            title: i18n("Rebuild the index")
            subtitle: i18n("Deletes the index and indexes everything again; this takes a while")
            chevron: false
            QQC2.Button {
                text: i18n("Rebuild…")
                onClicked: purgeDialog.open()
            }
        }
    }

    // ---- Level: folders ---------------------------------------------------
    ColumnLayout {
        visible: page.level === "folders"
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { first: true; text: i18n("Indexed folders") }
        Repeater {
            model: page.included
            delegate: SettingCard {
                required property string modelData
                iconName: "folder"
                title: modelData.replace(/\/$/, "")
                chevron: false
                QQC2.ToolButton {
                    icon.name: "list-remove"
                    text: i18n("Remove")
                    display: QQC2.AbstractButton.IconOnly
                    QQC2.ToolTip.text: text
                    QQC2.ToolTip.visible: hovered
                    onClicked: PrivTools.balooListChange("includeFolders", modelData, false)
                }
            }
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Index a folder")
            onClicked: { folderPicker.include = true; folderPicker.open(); }
        }
        SectionLabel { text: i18n("Left out") }
        QQC2.Label {
            text: i18n("Folders inside the indexed ones that are never indexed.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        Repeater {
            model: page.excluded
            delegate: SettingCard {
                required property string modelData
                iconName: "folder-locked"
                title: modelData.replace(/\/$/, "")
                chevron: false
                QQC2.ToolButton {
                    icon.name: "list-remove"
                    text: i18n("Remove")
                    display: QQC2.AbstractButton.IconOnly
                    QQC2.ToolTip.text: text
                    QQC2.ToolTip.visible: hovered
                    onClicked: PrivTools.balooListChange("excludeFolders", modelData, false)
                }
            }
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Leave out a folder")
            onClicked: { folderPicker.include = false; folderPicker.open(); }
        }
    }

    // ---- Level: skipped file types and patterns -----------------------------
    ColumnLayout {
        visible: page.level === "types"
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { first: true; text: i18n("File types") }
        SettingCard {
            iconName: "list-add"
            title: i18n("Skip a file type")
            onClicked: mimeDialog.open()
        }
        Repeater {
            model: page.level === "types" ? Sys.mimeTypesNamed(page.mimes) : []
            delegate: SettingCard {
                required property var modelData
                iconName: modelData.icon || "unknown"
                maskIcon: false
                title: modelData.comment || modelData.name
                subtitle: modelData.name
                chevron: false
                QQC2.ToolButton {
                    icon.name: "list-remove"
                    text: i18n("Index again")
                    display: QQC2.AbstractButton.IconOnly
                    QQC2.ToolTip.text: text
                    QQC2.ToolTip.visible: hovered
                    onClicked: PrivTools.balooListChange("excludeMimetypes", modelData.name, false)
                }
            }
        }
        SectionLabel { text: i18n("Name patterns") }
        QQC2.Label {
            text: i18n("Files and folders with these names are skipped, * stands for any text.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Skip a name pattern")
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.TextField {
                    id: patternField
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                    placeholderText: "*.bak"
                    onAccepted: addPattern.clicked()
                    Accessible.name: i18n("Skip a name pattern")
                }
                QQC2.Button {
                    id: addPattern
                    text: i18n("Add")
                    enabled: patternField.text.trim() !== ""
                    onClicked: {
                        PrivTools.balooListChange("excludeFilters", patternField.text.trim(), true);
                        patternField.text = "";
                    }
                }
            }
        }
        Flow {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: page.filters
                delegate: QQC2.Button {
                    required property string modelData
                    text: modelData
                    icon.name: "edit-delete-remove"
                    flat: false
                    QQC2.ToolTip.text: i18n("Stop skipping %1", modelData)
                    QQC2.ToolTip.visible: hovered
                    onClicked: PrivTools.balooListChange("excludeFilters", modelData, false)
                }
            }
        }
    }

    FolderDialog {
        id: folderPicker
        property bool include: true
        title: include ? i18n("Index a folder") : i18n("Leave out a folder")
        onAccepted: PrivTools.balooListChange(include ? "includeFolders" : "excludeFolders", page.local(selectedFolder), true)
    }
    FormDialog {
        id: mimeDialog
        title: i18n("Skip a file type")
        acceptText: i18n("Skip")
        property string chosen: ""
        acceptEnabled: chosen !== ""
        onAboutToShow: { query.text = ""; chosen = ""; query.forceActiveFocus(); }
        onAccepted: PrivTools.balooListChange("excludeMimetypes", chosen, true)
        QQC2.TextField {
            id: query
            Layout.fillWidth: true
            placeholderText: i18n("Search, for example video or .iso")
        }
        ListView {
            id: matches
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 12
            clip: true
            model: query.text.trim().length > 1 ? Sys.mimeTypes(query.text.trim(), 30) : []
            delegate: QQC2.ItemDelegate {
                required property var modelData
                width: ListView.view.width
                text: (modelData.comment || modelData.name) + "  ·  " + modelData.name
                icon.name: modelData.icon || "unknown"
                highlighted: mimeDialog.chosen === modelData.name
                onClicked: mimeDialog.chosen = modelData.name
            }
        }
    }
    FormDialog {
        id: purgeDialog
        title: page.indexing ? i18n("Rebuild the index?") : i18n("Delete the index?")
        acceptText: page.indexing ? i18n("Rebuild") : i18n("Delete")
        destructive: true
        onAccepted: { Sys.start("balooctl6", ["purge"]); later.restart(); }
        QQC2.Label {
            text: page.indexing ? i18n("The index is deleted and all files are indexed again. Until that is done, search finds fewer files.")
                                : i18n("The saved index is deleted. This cannot be undone.")
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
}
