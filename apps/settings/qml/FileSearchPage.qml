/*
    Own page "File search": whether files are indexed for the search
    (Baloo) and whether their contents are searched too; the state as
    balooctl reports it. Folders to leave out are in the KDE module.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "privacy"
    title: i18n("File search")

    function get(group, key, fallback) {
        Sys.revision;
        return Sys.read("baloofilerc", group, key, fallback);
    }
    readonly property bool indexing: get("Basic Settings", "Indexing-Enabled", true)
    readonly property bool contents: !get("General", "only basic indexing", false)
    readonly property string status: { Sys.revision; return Sys.run("balooctl6", ["status"]).split("\n").filter(l => l.trim() !== "").slice(0, 3).join("\n"); }
    Timer { id: later; interval: 1500; onTriggered: Sys.touch() }

    SwitchCard {
        iconName: "edit-find"
        title: i18n("Index files")
        subtitle: i18n("Finds files by name from the start menu and in Dolphin")
        isOn: page.indexing
        onSwitched: on => { Sys.run("balooctl6", [on ? "enable" : "disable"]); later.restart(); Sys.touch(); }
    }
    SwitchCard {
        visible: page.indexing
        iconName: "document-open"
        title: i18n("Search file contents too")
        subtitle: i18n("Needs more disk space and time")
        isOn: page.contents
        onSwitched: on => { Sys.run("balooctl6", ["config", "set", "contentIndexing", on ? "yes" : "no"]); later.restart(); Sys.touch(); }
    }
    QQC2.Label {
        visible: page.indexing && page.status !== ""
        text: page.status
        color: Style.subText
        font: Kirigami.Theme.smallFont
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Folders to leave out, hidden files and the complete KDE module")
        onClicked: page.moduleClicked("kcm_baloofile")
    }
}
