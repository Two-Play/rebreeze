/*
    Own page "Window scripts": everything of KDE's module "KWin scripts"
    (kcm_kwin_scripts). The installed scripts with a switch each; a click
    opens a script's level with its details, its options (from its
    config/main.xml, labels from its config.ui) and, for scripts the user
    installed, removing it. Installing from a .kwinscript file goes through
    KDE's package tool like in the module. The choice is kept in kwinrc
    [Plugins], options in [Script-<id>]; KWin loads or unloads the script
    at once.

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
    area: "workspace"
    title: i18n("Window scripts")

    // the script shown on the inner level, or ""
    property string level: ""
    readonly property var current: scripts.find(s => s.id === level) || null
    trail: current ? [current.name] : []
    function goToLevel(index) { if (index === 0) level = ""; }

    property int listRevision: 0
    readonly property var scripts: { listRevision; return KWinTools.scripts(); }
    // result of the last install or removal: {type, text}
    property var message: null

    function isOn(s) {
        Sys.revision;
        return Sys.read("kwinrc", "Plugins", s.id + "Enabled", s.byDefault) === true;
    }
    function loaded(s) {
        Sys.revision;
        return Sys.call("session", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "isScriptLoaded", [s.id]) === true;
    }
    function setOn(s, on) {
        if (!s) return;
        Sys.write("kwinrc", "Plugins", s.id + "Enabled", on);
        if (on) Sys.call("session", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "start");
        else Sys.call("session", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "unloadScript", [s.id]);
        Sys.touch();
    }
    // a running script reads its options when it starts: start it again
    function reloadScript(s) {
        if (!loaded(s)) return;
        Sys.call("session", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "unloadScript", [s.id]);
        Sys.call("session", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", "start");
        Sys.touch();
    }
    function install(file) {
        const error = KWinTools.installScript(file);
        listRevision++;
        message = error === "" ? { type: "positive", text: i18n("The script was installed. Turn it on below.") }
                               : { type: "error", text: i18n("The script could not be installed: %1", error) };
    }
    function remove(s) {
        if (isOn(s)) setOn(s, false);
        const error = KWinTools.removeScript(s.id);
        Sys.reset("kwinrc", "Plugins", s.id + "Enabled");
        listRevision++;
        level = "";
        message = error === "" ? { type: "positive", text: i18n("“%1” was removed.", s.name) }
                               : { type: "error", text: i18n("The script could not be removed: %1", error) };
    }

    // =====================================================================
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        QQC2.Label {
            text: i18n("Small add-ons that change how windows behave.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        Notice {
            visible: page.message !== null
            type: page.message ? page.message.type : "info"
            text: page.message ? page.message.text : ""
            actionText: i18n("Close")
            onAction: page.message = null
        }
        QQC2.Label {
            visible: page.scripts.length === 0
            text: i18n("No window script is installed.")
            color: Style.subText
        }
        Repeater {
            model: page.scripts
            delegate: SettingCard {
                id: card
                required property var modelData
                iconName: modelData.icon || "code-context"
                title: modelData.name
                subtitle: modelData.description
                onClicked: page.level = modelData.id
                QQC2.Switch {
                    checked: page.isOn(card.modelData)
                    onToggled: page.setOn(card.modelData, checked)
                    Accessible.name: card.title
                }
            }
        }

        SectionLabel { text: i18n("Add scripts") }
        SettingCard {
            iconName: "document-import"
            title: i18n("Install from a file")
            subtitle: i18n("A script package (.kwinscript)")
            onClicked: picker.open()
        }
        SettingCard {
            visible: Sys.hasProgram("knewstuff-dialog6")
            iconName: "get-hot-new-stuff"
            title: i18n("Get new scripts")
            subtitle: i18n("Scripts shared by other people in the KDE store")
            onClicked: Sys.start("knewstuff-dialog6", ["kwinscripts.knsrc"])
        }
        SettingCard {
            iconName: "view-refresh"
            title: i18n("Refresh the list")
            subtitle: i18n("After installing scripts somewhere else")
            onClicked: page.listRevision++
        }
    }

    // ===================================================================== one script
    ColumnLayout {
        visible: page.current !== null
        spacing: 4
        Layout.fillWidth: true

        SwitchCard {
            iconName: page.current ? (page.current.icon || "code-context") : ""
            title: page.current ? page.current.name : ""
            subtitle: page.current ? page.current.description : ""
            isOn: page.current ? page.isOn(page.current) : false
            onSwitched: on => page.setOn(page.current, on)
        }

        SectionLabel {
            visible: options.count > 0
            text: i18n("Options")
        }
        Repeater {
            id: options
            model: page.current && page.current.hasConfig ? KWinTools.scriptOptions(page.current.id) : []
            delegate: KwinScriptOption {
                group: "Script-" + page.current.id
                onEdited: page.reloadScript(page.current)
            }
        }

        SectionLabel { text: i18n("About") }
        Card {
            InfoRow { visible: value !== ""; label: i18n("Version"); value: page.current ? page.current.version : "" }
            InfoRow { visible: value !== ""; label: i18n("Made by"); value: page.current ? page.current.authors : "" }
            InfoRow { visible: value !== ""; label: i18n("Licence"); value: page.current ? page.current.license : "" }
            InfoRow {
                id: webRow
                // only web addresses; the text of a script is not markup
                readonly property string site: page.current && /^https?:\/\/\S+$/i.test(page.current.website) ? page.current.website : ""
                visible: site !== ""
                label: i18n("Website")
                QQC2.Label {
                    readonly property string safe: webRow.site.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;")
                    text: "<a href=\"" + safe + "\">" + safe + "</a>"
                    textFormat: Text.StyledText
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    onLinkActivated: link => { if (/^https?:\/\//i.test(link)) Qt.openUrlExternally(link); }
                }
            }
            InfoRow { label: i18n("Name"); value: page.current ? page.current.id : "" }
        }
        SettingCard {
            visible: page.current !== null && page.current.user
            iconName: "edit-delete"
            title: i18n("Remove this script")
            subtitle: i18n("You installed it yourself")
            chevron: false
            onClicked: removeDialog.open()
            QQC2.Button {
                text: i18n("Remove")
                icon.name: "edit-delete"
                onClicked: removeDialog.open()
            }
        }
    }

    FileDialog {
        id: picker
        title: i18n("Choose a window script")
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Window scripts (*.kwinscript)"), i18n("All files (*)")]
        onAccepted: page.install(String(selectedFile))
    }

    FormDialog {
        id: removeDialog
        title: i18n("Remove “%1”?", page.current ? page.current.name : "")
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: if (page.current) page.remove(page.current)
        QQC2.Label {
            text: i18n("The script is deleted from your user folder.")
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
}
