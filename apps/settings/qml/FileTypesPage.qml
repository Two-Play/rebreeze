/*
    Own page "Default apps by file type": search a file type by name or
    ending (".pdf") and choose the app that opens it. Common types are
    shown before searching. Written to mimeapps.list like everywhere in
    KDE.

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
    title: i18n("File types")

    property string query: ""
    readonly property var common: Sys.mimeTypesNamed([
        "application/pdf", "image/jpeg", "image/png", "image/webp", "image/svg+xml", "video/mp4", "video/x-matroska",
        "audio/mpeg", "audio/flac", "text/plain", "text/markdown", "text/html", "application/zip", "application/x-7z-compressed",
        "application/vnd.oasis.opendocument.text", "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "application/x-iso9660-image"
    ])
    readonly property var shown: query.trim() === "" ? common : Sys.mimeTypes(query.trim().replace(/^\*?\./, ""), 60)

    QQC2.TextField {
        Layout.fillWidth: true
        placeholderText: i18n("Search for a file type or an ending like .pdf")
        leftPadding: Kirigami.Units.gridUnit * 1.8
        onTextChanged: searchDelay.restart()
        Timer { id: searchDelay; interval: 250; onTriggered: page.query = parent.text }
        Kirigami.Icon {
            anchors.left: parent.left
            anchors.leftMargin: Kirigami.Units.smallSpacing * 2
            anchors.verticalCenter: parent.verticalCenter
            width: Kirigami.Units.iconSizes.small
            height: width
            source: "search"
            isMask: true
            color: Style.subText
        }
        Accessible.name: placeholderText
    }

    SectionLabel { text: page.query.trim() === "" ? i18n("Common file types") : i18n("File types") }
    QQC2.Label {
        visible: page.shown.length === 0
        text: i18n("No file type found.")
        color: Style.subText
    }
    Repeater {
        model: page.shown
        delegate: SettingCard {
            id: row
            required property var modelData
            readonly property var apps: Sys.appsFor(modelData.name)
            readonly property string current: { Sys.revision; return Sys.defaultApp(modelData.name); }
            iconName: modelData.icon || modelData.genericIcon || "unknown"
            maskIcon: false
            title: modelData.comment || modelData.name
            subtitle: modelData.patterns.length > 0 ? modelData.patterns.slice(0, 4).join("  ") : modelData.name
            chevron: false
            QQC2.ComboBox {
                wheelEnabled: false
                width: Kirigami.Units.gridUnit * 13
                enabled: row.apps.length > 0
                model: row.apps
                textRole: "name"
                valueRole: "id"
                currentIndex: row.apps.findIndex(a => a.id === row.current)
                displayText: row.apps.length === 0 ? i18n("No app installed") : currentIndex >= 0 ? currentText : i18n("Choose an app")
                onActivated: index => Sys.setDefaultApp([row.modelData.name], row.apps[index].id)
                Accessible.name: row.title
            }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Order of the apps, file endings and embedding in the complete KDE module")
        onClicked: page.moduleClicked("kcm_filetypes")
    }
}
