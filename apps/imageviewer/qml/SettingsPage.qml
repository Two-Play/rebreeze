/*
    The settings of the viewer as cards, like every ReBreeze app: how the
    mouse wheel and pictures behave, the slide show, the order of the
    folder, and what the window shows.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.ImageViewer
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "settingsPage"
    signal back()

    PageTitle {
        title: i18n("Settings")
        QQC2.Button {
            objectName: "settingsBack"
            text: i18n("Back to the picture")
            icon.name: "go-previous"
            onClicked: page.back()
        }
    }

    SectionLabel { text: i18n("Viewing"); first: true }
    ComboCard {
        objectName: "wheelCard"
        iconName: "input-mouse"
        title: i18n("Mouse wheel")
        subtitle: i18n("Ctrl and the wheel always zoom")
        model: [{ text: i18n("Zoom"), value: true }, { text: i18n("Next or previous picture"), value: false }]
        value: Viewer.wheelZooms
        onActivated: v => Viewer.wheelZooms = v
    }
    SwitchCard {
        objectName: "enlargeCard"
        iconName: "zoom-fit-best"
        title: i18n("Enlarge small pictures")
        subtitle: i18n("Fill the window with pictures that are smaller than it")
        isOn: Viewer.enlargeSmall
        onSwitched: on => Viewer.enlargeSmall = on
    }
    ComboCard {
        objectName: "backgroundCard"
        iconName: "color-management"
        title: i18n("Background")
        subtitle: i18n("Behind the picture")
        model: [{ text: i18n("Like the window"), value: "window" }, { text: i18n("Black"), value: "black" }]
        value: Viewer.background
        onActivated: v => Viewer.background = v
    }

    SectionLabel { text: i18n("Folder") }
    ComboCard {
        objectName: "sortCard"
        iconName: "view-sort"
        title: i18n("Order of the pictures")
        model: [{ text: i18n("Name"), value: "name" }, { text: i18n("Date modified"), value: "date" }]
        value: Viewer.sortOrder
        onActivated: v => Viewer.sortOrder = v
    }
    SwitchCard {
        objectName: "wrapCard"
        iconName: "media-playlist-repeat"
        title: i18n("Start over after the last picture")
        subtitle: i18n("Going on from the last picture shows the first one")
        isOn: Viewer.wrapAround
        onSwitched: on => Viewer.wrapAround = on
    }
    SwitchCard {
        objectName: "filmstripCard"
        iconName: "view-list-icons"
        title: i18n("Film strip")
        subtitle: i18n("The pictures of the folder below the picture")
        isOn: Viewer.showFilmstrip
        onSwitched: on => Viewer.showFilmstrip = on
    }
    SwitchCard {
        objectName: "confirmCard"
        iconName: "edit-delete"
        title: i18n("Ask before deleting")
        subtitle: i18n("Deleted pictures go to the trash")
        isOn: Viewer.confirmDelete
        onSwitched: on => Viewer.confirmDelete = on
    }

    SectionLabel { text: i18n("Slide show") }
    SliderCard {
        objectName: "intervalCard"
        iconName: "media-playback-start"
        title: i18n("Time per picture")
        from: 1
        to: 20
        value: Viewer.slideshowInterval
        valueText: i18nc("seconds", "%1 s", Viewer.slideshowInterval)
        onChanged: v => Viewer.slideshowInterval = Math.round(v)
    }

    SectionLabel { text: i18n("About") }
    SettingCard {
        objectName: "resetCard"
        iconName: "edit-undo"
        title: i18n("Restore the default settings")
        chevron: false
        QQC2.Button {
            text: i18n("Restore")
            onClicked: Viewer.resetSettings()
        }
    }
    SettingCard {
        iconName: "help-about"
        title: i18n("Photos")
        subtitle: i18n("ReBreeze image viewer, version %1", Qt.application.version)
        chevron: false
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
