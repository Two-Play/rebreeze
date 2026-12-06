/*
    Own page "Default apps" (replaces KDE's "Default Applications"): which
    app opens web pages, mail, calendars, phone numbers, pictures, music,
    videos, text, PDFs, folders, archives and map links, and the terminal.
    Every kind lists the apps that can do it and "Other app…". Written to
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

    // [section, [kind]]; a kind: see AppsDefaultAppCard
    readonly property var sections: [
        [i18n("Internet"), [
            { key: "browser", title: i18n("Web browser"), icon: "internet-services", main: "x-scheme-handler/http",
              mimes: ["x-scheme-handler/http", "x-scheme-handler/https", "text/html", "application/xhtml+xml"] },
            { key: "email", title: i18n("Email"), icon: "mail-message", main: "x-scheme-handler/mailto", mimes: ["x-scheme-handler/mailto"] },
            { key: "calendar", title: i18n("Calendar"), icon: "view-calendar", main: "text/calendar", mimes: ["text/calendar"] },
            { key: "tel", title: i18n("Phone numbers"), icon: "call-start", main: "x-scheme-handler/tel", mimes: ["x-scheme-handler/tel"] }
        ]],
        [i18n("Media"), [
            { key: "image", title: i18n("Pictures"), icon: "edit-image", main: "image/png", family: "image/",
              mimes: ["image/png", "image/jpeg", "image/gif", "image/webp", "image/bmp", "image/tiff", "image/svg+xml", "image/avif", "image/heif", "image/jxl"] },
            { key: "music", title: i18n("Music"), icon: "audio-volume-high", main: "audio/mpeg", family: "audio/",
              mimes: ["audio/mpeg", "audio/flac", "audio/ogg", "audio/x-vorbis+ogg", "audio/x-opus+ogg", "audio/x-wav", "audio/mp4", "audio/aac"] },
            { key: "video", title: i18n("Videos"), icon: "media-playback-start", main: "video/mp4", family: "video/",
              mimes: ["video/mp4", "video/x-matroska", "video/webm", "video/x-msvideo", "video/quicktime", "video/mpeg", "video/ogg"] }
        ]],
        [i18n("Documents"), [
            { key: "text", title: i18n("Text editor"), icon: "document-edit", main: "text/plain", mimes: ["text/plain"] },
            { key: "pdf", title: i18n("PDF documents"), icon: "application-pdf", main: "application/pdf", mimes: ["application/pdf"] }
        ]],
        [i18n("Tools"), [
            { key: "files", title: i18n("File manager"), icon: "folder", main: "inode/directory", mimes: ["inode/directory"] },
            { key: "terminal", title: i18n("Terminal"), icon: "utilities-terminal", terminal: true },
            { key: "archive", title: i18n("Archive manager"), icon: "application-zip", main: "application/zip",
              mimes: ["application/zip", "application/x-tar", "application/x-compressed-tar", "application/x-bzip-compressed-tar",
                      "application/x-xz-compressed-tar", "application/x-zstd-compressed-tar", "application/x-7z-compressed", "application/vnd.rar"] },
            { key: "geo", title: i18n("Maps"), icon: "map-flat", main: "x-scheme-handler/geo", mimes: ["x-scheme-handler/geo"] }
        ]]
    ]

    QQC2.Label {
        text: i18n("The apps that open links and files of each kind.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }

    Repeater {
        model: page.sections
        delegate: ColumnLayout {
            required property var modelData
            required property int index
            spacing: 4
            Layout.fillWidth: true
            SectionLabel { text: modelData[0]; first: index === 0 }
            Repeater {
                model: modelData[1]
                delegate: AppsDefaultAppCard {
                    required property var modelData
                    objectName: "default-" + modelData.key
                    kind: modelData
                    picker: otherApp
                }
            }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "document-open"
        title: i18n("Default apps by file type")
        subtitle: i18n("Every file type and the apps that open it")
        onClicked: page.moduleClicked("@filetypes")
    }

    AppsAppPicker {
        id: otherApp
        // the card that asked
        property var target: null
        onPicked: id => { if (target) target.choose(id); }
    }
}
