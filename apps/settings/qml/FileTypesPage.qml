/*
    Own page "File types" (replaces KDE's "File Associations"): every
    file type, grouped by kind (application, image, text, …) or found by
    name or ending (".pdf"). A type has its own level: icon, description,
    file name patterns, the apps that open it in order, the viewers that
    show it inside other apps (KParts) and whether the file manager shows
    it inside or opens the app. Own types can be added and removed.
    Kept where KDE keeps it (mimeapps.list, filetypesrc, the user's MIME
    database), see AppsMime.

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

    // "" = groups or search; group = the types of one group; type = one type
    property string group: ""
    property string type: ""
    trail: type !== "" ? (group !== "" ? [group, type] : [type]) : (group !== "" ? [group] : [])
    function goToLevel(index) {
        if (index === 0) { type = ""; group = ""; }
        else if (index === 1 && group !== "") type = "";
    }
    onTypeChanged: contentItem.contentY = 0
    onGroupChanged: contentItem.contentY = 0

    property string query: ""
    readonly property var groups: { AppsMime.revision; return AppsMime.groups(); }
    readonly property var found: { AppsMime.revision; return query.trim() === "" ? [] : AppsMime.types("", query.trim()); }
    readonly property var groupTypes: { AppsMime.revision; return group === "" ? [] : AppsMime.types(group, groupFilter.text); }
    readonly property var groupIcons: ({
        application: "application-x-executable", audio: "audio-x-generic", font: "font-x-generic", image: "image-x-generic",
        inode: "inode-directory", message: "mail-message", model: "application-x-model", multipart: "package-x-generic",
        text: "text-x-generic", video: "video-x-generic", "x-content": "media-optical", "x-scheme-handler": "internet-services",
        chemical: "application-x-object", "x-epoc": "application-x-executable"
    })

    function typeCardSubtitle(t) {
        return t.patterns.length > 0 ? t.patterns.slice(0, 5).join("  ") : t.name;
    }

    // ---- Groups and search ---------------------------------------------
    ColumnLayout {
        visible: page.group === "" && page.type === ""
        spacing: 4
        Layout.fillWidth: true

        QQC2.TextField {
            id: searchField
            Layout.fillWidth: true
            placeholderText: i18n("Search for a file type or an ending like .pdf")
            leftPadding: Kirigami.Units.gridUnit * 1.8
            onTextChanged: searchDelay.restart()
            Timer { id: searchDelay; interval: 250; onTriggered: page.query = searchField.text }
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

        SectionLabel { text: page.query.trim() === "" ? i18n("Kinds of files") : i18n("Found") }
        QQC2.Label {
            visible: page.query.trim() !== "" && page.found.length === 0
            text: i18n("No file type found.")
            color: Style.subText
        }
        Repeater {
            model: page.query.trim() === "" ? page.groups : []
            delegate: SettingCard {
                required property var modelData
                iconName: page.groupIcons[modelData.name] || "unknown"
                maskIcon: false
                title: modelData.name
                subtitle: i18np("1 file type", "%1 file types", modelData.count)
                onClicked: page.group = modelData.name
            }
        }
        Repeater {
            model: page.found
            delegate: SettingCard {
                required property var modelData
                iconName: modelData.icon || modelData.genericIcon || "unknown"
                maskIcon: false
                title: modelData.comment || modelData.name
                subtitle: modelData.name + "  ·  " + page.typeCardSubtitle(modelData)
                onClicked: page.type = modelData.name
            }
        }
    }

    // ---- One group -----------------------------------------------------
    ColumnLayout {
        visible: page.group !== "" && page.type === ""
        spacing: 4
        Layout.fillWidth: true

        RadioCard {
            id: groupEmbed
            iconName: "system-file-manager"
            title: i18n("Clicking a file in the file manager")
            subtitle: i18n("For all types of this kind that have no own choice")
            model: [{ value: 1, text: i18n("Show it in the file manager") }, { value: 2, text: i18n("Open it in its app") }]
            value: { AppsMime.revision; return page.group !== "" ? AppsMime.embedding(page.group) : 2; }
            onActivated: v => AppsMime.setEmbedding(page.group, v)
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Add a file type")
            subtitle: i18n("A new type of the kind %1", page.group)
            onClicked: { addDialog.groupName = page.group; addDialog.open(); }
        }

        SectionLabel { text: i18n("File types") }
        QQC2.TextField {
            id: groupFilter
            Layout.fillWidth: true
            placeholderText: i18n("Filter")
            Accessible.name: placeholderText
        }
        Repeater {
            model: page.groupTypes
            delegate: SettingCard {
                required property var modelData
                iconName: modelData.icon || modelData.genericIcon || "unknown"
                maskIcon: false
                title: modelData.comment || modelData.name
                subtitle: modelData.name + "  ·  " + page.typeCardSubtitle(modelData)
                onClicked: page.type = modelData.name
            }
        }
    }

    // ---- One type ------------------------------------------------------
    AppsFileTypeDetails {
        visible: page.type !== ""
        name: page.type
        onRemoved: page.type = ""
    }

    FormDialog {
        id: addDialog
        property string groupName: ""
        property bool failed: false
        title: i18n("Add a file type")
        acceptText: i18n("Add")
        acceptEnabled: subField.text.trim() !== ""
        onAboutToShow: { subField.text = ""; failed = false; groupBox.currentIndex = Math.max(0, page.groups.findIndex(g => g.name === groupName)); subField.forceActiveFocus(); }
        onAccepted: {
            const g = page.groups[groupBox.currentIndex].name;
            if (AppsMime.addType(g, subField.text)) {
                page.group = g;
                page.type = g + "/" + subField.text.trim().toLowerCase();
            } else {
                failed = true;
                open();
            }
        }
        QQC2.Label { text: i18n("Kind") }
        QQC2.ComboBox {
            id: groupBox
            Layout.fillWidth: true
            model: page.groups.map(g => g.name)
        }
        QQC2.Label { text: i18n("Name (for example x-my-notes)") }
        QQC2.TextField { id: subField; Layout.fillWidth: true; onAccepted: addDialog.accept() }
        QQC2.Label {
            visible: addDialog.failed
            text: i18n("This type exists already or the name has characters that are not allowed.")
            color: Style.negative
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
}
