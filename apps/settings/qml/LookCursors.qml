/*
    Pointer themes of the "Themes" page, each shown with its own pointer
    pictures (read from the theme's cursor files). A click applies it
    with plasma-apply-cursortheme, like KDE's pointer module. With full
    on (its own level) also the size, installing and removing themes and
    the launch feedback (busy pointer and task manager animation).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root

    property bool full: false
    signal openLevel()

    spacing: 4
    Layout.fillWidth: true

    readonly property var themes: { LookThemes.revision; return LookThemes.cursorThemes(); }
    readonly property string current: { Sys.revision; LookThemes.revision; return Sys.read("kcminputrc", "Mouse", "cursorTheme", "breeze_cursors"); }
    readonly property int size: { Sys.revision; return Sys.read("kcminputrc", "Mouse", "cursorSize", 24); }
    readonly property var currentInfo: themes.find(t => t.id === current) || ({ sizes: [24] })
    function apply(id, size) {
        Sys.write("kcminputrc", "Mouse", "cursorSize", size);
        if (LookThemes.dryRun) { Sys.write("kcminputrc", "Mouse", "cursorTheme", id); return; }
        Sys.start("plasma-apply-cursortheme", ["--size", String(size), id]);
        later.restart();
    }
    Timer { id: later; interval: 1500; onTriggered: Sys.touch() }

    GridLayout {
        objectName: "cursorGrid"
        columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 11)))
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Repeater {
            model: root.themes
            delegate: PreviewTile {
                id: tile
                required property var modelData
                implicitHeight: Kirigami.Units.gridUnit * 5
                name: modelData.name
                current: modelData.id === root.current
                onClicked: root.apply(modelData.id, root.size)
                Row {
                    anchors.centerIn: parent
                    spacing: Kirigami.Units.smallSpacing
                    Repeater {
                        model: tile.modelData.previews.slice(0, 4)
                        delegate: Image {
                            required property string modelData
                            width: Kirigami.Units.iconSizes.medium
                            height: width
                            fillMode: Image.PreserveAspectFit
                            source: Nav.fileUrl(modelData)
                            smooth: true
                            asynchronous: true
                        }
                    }
                }
                QQC2.RoundButton {
                    visible: root.full && tile.modelData.removable && !tile.current && (tile.hovered || tile.visualFocus || tile.activeFocus || hovered || activeFocus)
                    anchors.top: parent.top
                    anchors.right: parent.right
                    icon.name: "edit-delete"
                    width: Kirigami.Units.gridUnit * 1.5; height: width
                    onClicked: { removeDialog.theme = tile.modelData; removeDialog.open(); }
                    QQC2.ToolTip.text: i18n("Remove")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
    }
    ComboCard {
        objectName: "cursorSize"
        Layout.topMargin: Kirigami.Units.smallSpacing * 2
        iconName: "zoom-in"
        title: i18n("Pointer size")
        subtitle: i18n("The sizes the theme comes with")
        model: {
            const list = root.currentInfo.sizes.slice();
            if (list.indexOf(root.size) < 0) list.push(root.size);
            return list.sort((a, b) => a - b).map(s => ({ value: s, text: i18n("%1 pixels", s) }));
        }
        value: root.size
        onActivated: v => root.apply(root.current, v)
    }
    SettingCard {
        visible: !root.full
        objectName: "cursorsEntry"
        iconName: "input-mouse"
        title: i18n("More pointer settings")
        subtitle: i18n("Busy pointer when apps start, install and remove themes")
        onClicked: root.openLevel()
    }

    // ---- Launch feedback (full) ----------------------------------------
    ColumnLayout {
        visible: root.full
        spacing: 4
        Layout.fillWidth: true
        function get(group, key, fallback) { Sys.revision; return Sys.read("klaunchrc", group, key, fallback); }
        function set(group, key, value) { Sys.write("klaunchrc", group, key, value); }
        id: feedback
        readonly property bool busy: get("FeedbackStyle", "BusyCursor", true)
        readonly property string style: !busy ? "none" : get("BusyCursorSettings", "Blinking", false) ? "blinking"
                                      : get("BusyCursorSettings", "Bouncing", true) ? "bouncing" : "static"

        SectionLabel { text: i18n("When an app starts") }
        ComboCard {
            objectName: "busyCursor"
            iconName: "chronometer"
            title: i18n("Pointer feedback")
            subtitle: i18n("An animation next to the pointer while the app opens")
            model: [
                { value: "none", text: i18n("None") },
                { value: "static", text: i18n("Static") },
                { value: "blinking", text: i18n("Blinking") },
                { value: "bouncing", text: i18n("Bouncing") }
            ]
            value: feedback.style
            onActivated: v => {
                feedback.set("FeedbackStyle", "BusyCursor", v !== "none");
                feedback.set("BusyCursorSettings", "Blinking", v === "blinking");
                feedback.set("BusyCursorSettings", "Bouncing", v === "bouncing");
            }
        }
        SwitchCard {
            objectName: "taskbarFeedback"
            iconName: "window"
            title: i18n("Animation in the task manager")
            isOn: feedback.get("FeedbackStyle", "TaskbarButton", true)
            onSwitched: on => feedback.set("FeedbackStyle", "TaskbarButton", on)
        }
        SpinCard {
            objectName: "feedbackTimeout"
            iconName: "chronometer-pause"
            title: i18n("Stop the animations after")
            suffix: " " + i18n("s")
            from: 1; to: 60
            value: feedback.get("BusyCursorSettings", "Timeout", 5)
            // KDE keeps one value for both
            onChanged: v => { feedback.set("BusyCursorSettings", "Timeout", v); feedback.set("TaskbarButtonSettings", "Timeout", v); }
        }

        SectionLabel { text: i18n("Themes") }
        SettingCard {
            iconName: "document-import"
            title: i18n("Install from a file")
            subtitle: i18n("A pointer theme archive (.tar.gz, .tar.bz2, .tar.xz)")
            onClicked: installDialog.open()
        }
        Notice { id: message; visible: text !== ""; text: "" }
    }
    FileDialog {
        id: installDialog
        title: i18n("Install a pointer theme")
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Theme archives (*.tar.gz *.tgz *.tar.bz2 *.tar.xz)")]
        onAccepted: {
            // unpacked in a thread; LookThemes.archiveInstalled tells how it went
            message.type = "info";
            message.text = i18n("Installing the archive …");
            LookThemes.installArchiveAsync(String(selectedFile), "cursors");
        }
        property var archiveDone: Connections {
            target: LookThemes
            function onArchiveInstalled(kind, err) {
                if (kind !== "cursors") return;
                message.type = err === "" ? "positive" : "error";
                message.text = err === "" ? i18n("The pointer theme was installed.") : i18n("The pointer theme could not be installed: %1", err);
            }
        }
    }
    FormDialog {
        id: removeDialog
        property var theme: null
        title: i18n("Remove pointer theme")
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: LookThemes.removeFolderTheme("cursors", theme.id)
        QQC2.Label {
            textFormat: Text.PlainText
            text: removeDialog.theme ? i18n("“%1” is moved to the trash.", removeDialog.theme.name) : ""
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
}
