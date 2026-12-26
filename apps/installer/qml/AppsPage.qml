/*
    The ReBreeze apps: one switch each (on = installed or updated
    afterwards, off for an installed app = removed), and what is set up
    for them by itself: default apps and the file dialog.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Installer
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "appsPage"
    readonly property bool canBuild: !!Installer.system.toolbox

    PageTitle {
        title: i18n("Apps")
        subtitle: i18n("Each app is built on this computer; that takes a few minutes per app.")
        QQC2.Button {
            objectName: "allApps"
            visible: page.canBuild
            text: win.apps.length === win.appCatalog.length ? i18n("Select none") : i18n("Select all")
            onClicked: win.apps = win.apps.length === win.appCatalog.length ? [] : win.appCatalog.map(a => a.id)
        }
    }

    Notice {
        objectName: "noToolbox"
        visible: !page.canBuild
        type: "warning"
        title: i18n("No toolbox “%1”", Installer.system.toolboxName || "rebreeze-dev")
        text: i18n("The apps are built in a toolbox. Start the setup with ./setup.sh to create it, then come back. The theme can be installed without the apps.")
    }

    SectionLabel { text: i18n("ReBreeze apps"); first: true }
    Repeater {
        model: win.appCatalog
        SwitchCard {
            required property var modelData
            readonly property bool installed: win.installedApp(modelData.id)
            objectName: "app-" + modelData.id
            iconName: modelData.icon
            maskIcon: false
            title: modelData.name
            subtitle: installed ? (win.hasApp(modelData.id) ? i18n("Installed – will be updated") : i18n("Installed – will be removed"))
                : modelData.about
            enabled: page.canBuild
            isOn: win.hasApp(modelData.id)
            onSwitched: on => win.setApp(modelData.id, on)
        }
    }

    SectionLabel { text: i18n("Set up automatically") }
    SwitchCard {
        objectName: "defaultsCard"
        iconName: "preferences-desktop-default-applications"
        title: i18n("Make them the default apps")
        subtitle: {
            const names = win.defaultCapable.filter(a => win.hasApp(a)).map(a => win.appInfo(a).name);
            return names.length > 0 ? i18n("Opens with them from now on: %1", names.join(", "))
                : i18n("Pictures, music and videos, folders and the terminal – choose Photos, Media Player, Files or Terminal above");
        }
        enabled: page.canBuild && win.defaultCapable.some(a => win.hasApp(a))
        isOn: win.defaultApps && enabled
        onSwitched: on => win.defaultApps = on
    }
    SwitchCard {
        objectName: "pickerCard"
        iconName: "document-open"
        title: i18n("Files for open and save dialogs")
        subtitle: i18n("Firefox, Chromium and Flatpak apps show the Files dialog instead of KDE's")
        enabled: page.canBuild && win.hasApp("files")
        isOn: win.filePicker && enabled
        onSwitched: on => win.filePicker = on
    }
}
