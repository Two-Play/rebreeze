/*
    Own page "Default apps": which app opens web pages, mail, folders,
    pictures, music, videos, PDFs and text, and the terminal. Written to
    mimeapps.list and kdeglobals like the KDE module does.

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
    area: "apps"
    title: i18n("Default apps")

    // [title, icon, MIME types (the first decides the list of apps)]
    readonly property var kinds: [
        [i18n("Web browser"), "internet-services", ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"]],
        [i18n("Email"), "mail-message", ["x-scheme-handler/mailto"]],
        [i18n("File manager"), "folder", ["inode/directory"]],
        [i18n("Pictures"), "edit-image", ["image/png", "image/jpeg", "image/gif", "image/webp", "image/bmp", "image/tiff"]],
        [i18n("Music"), "audio-volume-high", ["audio/mpeg", "audio/flac", "audio/ogg", "audio/x-wav", "audio/mp4"]],
        [i18n("Videos"), "media-playback-start", ["video/mp4", "video/x-matroska", "video/webm", "video/x-msvideo", "video/quicktime"]],
        [i18n("PDF documents"), "document-open", ["application/pdf"]],
        [i18n("Text files"), "document-edit", ["text/plain"]]
    ]

    Repeater {
        model: page.kinds
        delegate: SettingCard {
            id: card
            required property var modelData
            readonly property var apps: { Sys.revision; return Sys.appsFor(modelData[2][0]); }
            readonly property string current: { Sys.revision; return Sys.defaultApp(modelData[2][0]); }
            iconName: modelData[1]
            title: modelData[0]
            subtitle: apps.length === 0 ? i18n("No app installed") : ""
            chevron: false
            QQC2.ComboBox {
                wheelEnabled: false
                width: Kirigami.Units.gridUnit * 14
                visible: card.apps.length > 0
                model: card.apps
                textRole: "name"
                valueRole: "id"
                currentIndex: card.apps.findIndex(a => a.id === card.current)
                displayText: currentIndex >= 0 ? currentText : i18n("Choose an app")
                delegate: QQC2.ItemDelegate {
                    required property var modelData
                    width: ListView.view ? ListView.view.width : implicitWidth
                    text: modelData.name
                    icon.name: modelData.icon
                }
                onActivated: index => Sys.setDefaultApp(card.modelData[2], card.apps[index].id)
                Accessible.name: card.title
            }
        }
    }
    SettingCard {
        id: terminal
        readonly property var apps: { Sys.revision; return Sys.appsFor("TerminalEmulator"); }
        readonly property string current: { Sys.revision; return Sys.defaultTerminal(); }
        iconName: "utilities-terminal"
        title: i18n("Terminal")
        chevron: false
        QQC2.ComboBox {
            wheelEnabled: false
            width: Kirigami.Units.gridUnit * 14
            model: terminal.apps
            textRole: "name"
            valueRole: "id"
            currentIndex: terminal.apps.findIndex(a => a.id === terminal.current)
            onActivated: index => Sys.setDefaultTerminal(terminal.apps[index].id)
            Accessible.name: terminal.title
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "document-open"
        title: i18n("Default apps by file type")
        subtitle: i18n("Every file type and the apps that open it")
        onClicked: page.moduleClicked("@filetypes")
    }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Maps, dialler and the complete KDE module")
        onClicked: page.moduleClicked("kcm_componentchooser")
    }
}
