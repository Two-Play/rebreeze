/*
    The settings of the 3D viewer as cards, like every ReBreeze app: the
    window (own title bar), animations, recent files. Light, background and
    display are chosen in the Scene pane next to the model.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.ModelViewer
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "settingsPage"
    signal back()

    PageTitle {
        title: i18n("Settings")
        QQC2.Button {
            objectName: "settingsBack"
            text: Viewer.source.toString() !== "" ? i18n("Back to the model") : i18n("Back")
            icon.name: "go-previous"
            onClicked: page.back()
        }
    }

    SectionLabel { text: i18n("Window"); first: true }
    SwitchCard {
        objectName: "titleBarCard"
        iconName: "window"
        title: i18n("Own title bar")
        subtitle: i18n("The tool bar takes the place of the title bar, with the window buttons on the right")
        isOn: Viewer.ownTitleBar
        // after the click: the window is shown again with the other frame
        onSwitched: on => Qt.callLater(() => Viewer.ownTitleBar = on)
    }

    SectionLabel { text: i18n("Animations") }
    SwitchCard {
        objectName: "autoPlayCard"
        iconName: "media-playback-start"
        title: i18n("Play animations at once")
        subtitle: i18n("A model with animations starts moving when it is opened")
        isOn: Viewer.autoPlay
        onSwitched: on => Viewer.autoPlay = on
    }

    SectionLabel { text: i18n("Recent files") }
    SwitchCard {
        objectName: "rememberCard"
        iconName: "document-open-recent"
        title: i18n("Remember opened files")
        subtitle: i18n("Shown with a small picture on the start page")
        isOn: Viewer.rememberRecent
        onSwitched: on => Viewer.rememberRecent = on
    }
    SettingCard {
        objectName: "clearRecentCard"
        iconName: "edit-clear-history"
        title: i18n("Clear the list of recent files")
        subtitle: Viewer.recentFiles.length > 0 ? i18np("One file", "%1 files", Viewer.recentFiles.length) : i18n("The list is empty")
        chevron: false
        QQC2.Button {
            objectName: "clearRecentButton"
            text: i18n("Clear")
            enabled: Viewer.recentFiles.length > 0
            onClicked: Viewer.clearRecent()
        }
    }

    SectionLabel { text: i18n("All settings") }
    SettingCard {
        objectName: "resetCard"
        iconName: "edit-reset"
        title: i18n("Reset the settings")
        subtitle: i18n("Light, background, display and the switches above as they were at the start")
        chevron: false
        QQC2.Button {
            objectName: "resetButton"
            text: i18n("Reset")
            onClicked: Viewer.resetSettings()
        }
    }
}
