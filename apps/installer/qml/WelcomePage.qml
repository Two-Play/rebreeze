/*
    First page: what ReBreeze is, what this system already has (Plasma,
    Klassy, the sound tools, the toolbox for the apps, an earlier
    installation) and – once ReBreeze is installed – whether to change it
    or to remove it.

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
    objectName: "welcomePage"
    readonly property var sys: Installer.system

    PageTitle {
        title: page.sys.installed ? i18n("Welcome back") : i18n("Welcome to ReBreeze")
        subtitle: i18n("A modern, calm look for KDE Plasma – with its own apps in the same style.")
    }

    SchemePreview {
        Layout.fillWidth: true
        Layout.preferredHeight: width * 0.42
        accent: win.accent
        light: win.light
    }

    SectionLabel { text: i18n("Your system") }
    Card {
        objectName: "systemCard"
        spacing: Kirigami.Units.largeSpacing

        RowLayout {
            visible: Installer.detecting
            spacing: Kirigami.Units.largeSpacing
            QQC2.BusyIndicator { running: Installer.detecting; implicitWidth: Kirigami.Units.iconSizes.medium; implicitHeight: implicitWidth }
            QQC2.Label { text: i18n("Looking at your system …") }
        }

        ColumnLayout {
            visible: !Installer.detecting
            spacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true

            CheckRow {
                state: page.sys.plasma && page.sys.plasma.startsWith("6") ? "ok" : "missing"
                title: page.sys.plasma ? i18n("KDE Plasma %1", page.sys.plasma) : i18n("KDE Plasma not found")
                detail: state === "ok" ? "" : i18n("ReBreeze needs Plasma 6.")
            }
            CheckRow {
                objectName: "klassyRow"
                state: page.sys.klassy ? "ok" : "missing"
                title: page.sys.klassy ? i18n("Klassy is installed") : i18n("Klassy is missing")
                detail: page.sys.klassy ? i18n("Window decoration and control style")
                    : i18n("Needed for the window decoration. Install the package “klassy” (for example from the Store or with “sudo dnf install klassy”) and check again.")
            }
            CheckRow {
                state: page.sys.sounds ? "ok" : "optional"
                title: page.sys.sounds ? i18n("Sound tools are there") : i18n("No sound tools")
                detail: page.sys.sounds ? i18n("The three sound themes can be made")
                    : i18n("For the sound themes install python3-numpy and ffmpeg. Everything else works without them.")
            }
            CheckRow {
                state: page.sys.toolbox ? "ok" : "optional"
                title: page.sys.toolbox ? i18n("Toolbox “%1” for the apps", page.sys.toolboxName) : i18n("No toolbox for the apps")
                detail: page.sys.toolbox ? i18n("The ReBreeze apps can be built and installed")
                    : i18n("The apps are built in a toolbox; ./setup.sh can set it up. The theme works without it.")
            }
            CheckRow {
                visible: !!page.sys.installed
                state: "ok"
                title: i18n("ReBreeze is installed")
                detail: page.sys.scheme ? i18n("Colour scheme now: %1", page.sys.scheme) : ""
            }
            QQC2.Button {
                visible: !page.sys.klassy
                text: i18n("Check again")
                icon.name: "view-refresh"
                onClicked: Installer.detect()
            }
        }
    }

    SectionLabel {
        visible: !!page.sys.installed
        text: i18n("What would you like to do?")
    }
    RadioCard {
        objectName: "modeCard"
        visible: !!page.sys.installed
        model: [
            { value: "install", text: i18n("Change or update"), subtitle: i18n("Pick colours, panel and apps again; updates everything to this version") },
            { value: "remove", text: i18n("Remove ReBreeze"), subtitle: i18n("Restore the settings from before the first installation") }
        ]
        value: win.mode
        onActivated: v => win.mode = v
    }
}
