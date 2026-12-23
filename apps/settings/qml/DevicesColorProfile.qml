/*
    One colour profile (inner level of the Colour profiles page), like
    the KDE module's tabs Information, Metadata and Named Colors: what
    the profile is for, its file and white point, everything stored in
    it, the named colours of a colour list profile with their colour,
    installing it for all users and removing an imported one.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root
    property var profile: null              // an entry of DevicesColord.profiles
    property var kindText: k => k           // the page's words for a kind
    signal removeRequested(var profile)
    spacing: 4
    Layout.fillWidth: true

    // read the file only once per profile
    readonly property var info: profile ? DevicesColord.fileInfo(profile.filename) : ({})
    readonly property var named: info.namedColors || []
    readonly property var metadata: profile ? Object.keys(profile.metadata).sort().map(k => ({ key: k, value: profile.metadata[k] })) : []
    // long colour lists (thousands of colours) are filtered, not all shown
    readonly property int shownMax: 200
    readonly property var namedShown: {
        const f = filter.text.trim().toLowerCase();
        const list = f === "" ? named : named.filter(c => c.name.toLowerCase().includes(f));
        return list.slice(0, shownMax);
    }

    function sizeText(bytes) {
        return bytes >= 1048576 ? i18n("%1 MB", (bytes / 1048576).toFixed(1)) : i18n("%1 KB", Math.max(1, Math.round(bytes / 1024)));
    }
    function whiteText() {
        if (!info.whitePoint) return "";
        return i18n("%1 K", info.whitePoint);
    }

    SectionLabel { text: i18n("Information"); first: true }
    Card {
        Layout.fillWidth: true
        InfoRow { label: i18n("Kind"); value: root.profile ? root.kindText(root.profile.kind) : "" }
        InfoRow { label: i18n("Colour space"); value: root.profile ? root.profile.colorspace.toUpperCase() : "" }
        InfoRow { visible: !!root.info.description && root.info.description !== (root.profile ? root.profile.title : ""); label: i18n("Description"); value: root.info.description || "" }
        InfoRow { visible: !!root.profile && root.profile.created > 0; label: i18n("Created"); value: root.profile && root.profile.created > 0 ? Qt.formatDateTime(new Date(root.profile.created), Qt.locale().dateTimeFormat(Locale.ShortFormat)) : "" }
        InfoRow { visible: !!root.info.version; label: i18n("ICC version"); value: root.info.version || "" }
        InfoRow { visible: !!(root.info.model || (root.profile && root.profile.metadata.EDID_model)); label: i18n("Made for"); value: root.info.model || (root.profile ? root.profile.metadata.EDID_model || "" : "") }
        InfoRow { label: i18n("Corrects the display curves"); value: root.profile && root.profile.hasVcgt ? i18n("Yes") : i18n("No") }
        InfoRow { visible: root.whiteText() !== ""; label: i18n("White point"); value: root.whiteText() }
        InfoRow { visible: !!(root.info.copyright || (root.profile && root.profile.metadata.LICENSE)); label: i18n("License"); value: (root.profile && root.profile.metadata.LICENSE) || root.info.copyright || "" }
        InfoRow { visible: !!root.info.size; label: i18n("File size"); value: root.info.size ? root.sizeText(root.info.size) : "" }
        InfoRow { label: i18n("File"); value: root.profile ? root.profile.filename : "" }
        InfoRow { label: i18n("For"); value: root.profile && root.profile.systemWide ? i18n("All users") : i18n("Only you") }
        InfoRow { visible: !!root.profile && root.profile.warnings.length > 0; label: i18n("Warnings"); value: root.profile ? root.profile.warnings.join(", ") : "" }
    }

    // ---- Metadata ---------------------------------------------------------
    SectionLabel { visible: root.metadata.length > 0; text: i18n("Stored in the profile") }
    Card {
        visible: root.metadata.length > 0
        Layout.fillWidth: true
        Repeater {
            model: root.metadata
            delegate: InfoRow {
                required property var modelData
                label: modelData.key
                value: modelData.value
            }
        }
    }

    // ---- Named colours ----------------------------------------------------
    SectionLabel { visible: root.named.length > 0; text: i18np("1 named colour", "%1 named colours", root.named.length) }
    SettingCard {
        visible: root.named.length > root.shownMax
        iconName: "search"
        title: i18n("Find a colour")
        subtitle: i18n("Shows at most %1 colours at a time", root.shownMax)
        chevron: false
        QQC2.TextField {
            id: filter
            Layout.preferredWidth: Kirigami.Units.gridUnit * 12
            placeholderText: i18n("Name")
            Accessible.name: i18n("Find a colour")
        }
    }
    Repeater {
        model: root.namedShown
        delegate: SettingCard {
            required property var modelData
            title: modelData.name
            subtitle: modelData.color.toUpperCase() + " · " + modelData.values
            chevron: false
            Rectangle {
                implicitWidth: Kirigami.Units.gridUnit * 3
                implicitHeight: Kirigami.Units.gridUnit * 1.5
                radius: Kirigami.Units.cornerRadius
                color: modelData.color
                border.color: Style.chipBorder
                Accessible.name: modelData.color
            }
        }
    }

    // ---- Actions ----------------------------------------------------------
    SettingCard {
        visible: !!root.profile && root.profile.removable && !root.profile.systemWide
        Layout.topMargin: Kirigami.Units.largeSpacing
        iconName: "system-users"
        title: i18n("Install for all users")
        subtitle: i18n("Needs an administrator password")
        onClicked: DevicesColord.installSystemWide(root.profile.object)
    }
    SettingCard {
        visible: !!root.profile && root.profile.removable
        iconName: "edit-delete"
        title: i18n("Remove profile")
        onClicked: root.removeRequested(root.profile)
    }
}
