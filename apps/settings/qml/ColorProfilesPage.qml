/*
    Own page "Colour profiles" (replaces kcm_colord): the devices colour
    management knows (screens, printers, scanners, cameras) and, in inner
    levels, the profiles of one device (which one is used, adding and
    taking away profiles, colour management on or off) and all profiles
    with their details (removing imported ones, installing one for all
    users). Importing an ICC file. Everything through colord, see
    DevicesColord.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as QQD
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "devices"
    title: i18n("Colour profiles")

    // "" = the page; "device" (page.deviceObject); "profiles"; "profile"
    // (page.profileObject, opened from page.profileFrom: "device" or "profiles")
    property string level: ""
    property string deviceObject: ""
    property string profileObject: ""
    property string profileFrom: "profiles"
    readonly property var device: DevicesColord.devices.find(d => d.object === deviceObject) || null
    readonly property var shownProfile: profile(profileObject)
    trail: level === "device" ? [device ? device.title : ""]
         : level === "profiles" ? [i18n("All profiles")]
         : level === "profile" ? [profileFrom === "device" && device ? device.title : i18n("All profiles"), shownProfile ? shownProfile.title : ""]
         : []
    function goToLevel(index) {
        if (index === 0) level = "";
        else if (index === 1 && level === "profile") level = profileFrom;
    }
    function openProfile(object, from) { profileObject = object; profileFrom = from; level = "profile"; }
    onLevelChanged: contentItem.contentY = 0
    onDeviceChanged: if (level === "device" && !device) level = ""
    onShownProfileChanged: if (level === "profile" && !shownProfile) level = profileFrom
    onVisibleChanged: if (visible) DevicesColord.refresh()

    property string message: ""
    property string messageType: "error"
    Connections {
        target: DevicesColord
        function onDone(action, error) { if (error !== "") { page.message = error; page.messageType = "error"; } }
    }

    function profile(object) { return DevicesColord.profiles.find(p => p.object === object) || null; }
    function kindText(kind) {
        switch (kind) {
        case "display": return i18n("Screen");
        case "printer": return i18n("Printer");
        case "scanner": return i18n("Scanner");
        case "camera": case "webcam": return i18n("Camera");
        default: return kind;
        }
    }
    function kindIcon(kind) {
        switch (kind) {
        case "display": return "video-display";
        case "printer": return "printer";
        case "scanner": return "scanner";
        case "camera": case "webcam": return "camera-photo";
        default: return "color-management";
        }
    }
    function profileKindText(kind) {
        switch (kind) {
        case "display-device": return i18n("For screens");
        case "output-device": return i18n("For printers");
        case "input-device": return i18n("For scanners and cameras");
        case "colorspace-conversion": return i18n("Colour space conversion");
        case "abstract": return i18n("Abstract (effect)");
        case "named-color": return i18n("Named colours");
        case "device-link": return i18n("Device link");
        default: return kind;
        }
    }
    // the profile kind that fits a device kind
    function fits(deviceKind, profileKind) {
        const want = { display: "display-device", printer: "output-device", scanner: "input-device", camera: "input-device", webcam: "input-device" }[deviceKind];
        return !want || profileKind === want || profileKind === "colorspace-conversion";
    }
    function dateText(ms) { return ms > 0 ? Qt.formatDate(new Date(ms), Qt.locale().dateFormat(Locale.ShortFormat)) : ""; }

    Notice {
        visible: page.message !== ""
        type: page.messageType
        text: page.message
        actionText: i18n("Close")
        onAction: page.message = ""
    }
    Notice {
        visible: !DevicesColord.available
        type: "info"
        text: i18n("Colour management (colord) is not running on this computer.")
    }

    // ---- The page itself ----------------------------------------------
    ColumnLayout {
        visible: page.level === "" && DevicesColord.available
        spacing: 4
        Layout.fillWidth: true
        QQC2.Label {
            text: i18n("A colour profile describes how a device shows or prints colours, so they look the same everywhere.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        SectionLabel { text: i18n("Devices"); first: true }
        QQC2.Label {
            visible: DevicesColord.devices.length === 0
            text: i18n("No device with colour management found.")
            color: Style.subText
        }
        Repeater {
            model: DevicesColord.devices
            delegate: SettingCard {
                required property var modelData
                readonly property var current: modelData.profiles.length > 0 ? page.profile(modelData.profiles[0]) : null
                iconName: page.kindIcon(modelData.kind)
                title: modelData.title
                subtitle: [page.kindText(modelData.kind),
                           !modelData.enabled ? i18n("Colour management off") : current ? i18n("Uses “%1”", current.title) : i18n("No profile")].join(" · ")
                onClicked: { page.deviceObject = modelData.object; page.level = "device"; }
            }
        }
        SectionLabel { text: i18n("Profiles") }
        SettingCard {
            iconName: "color-management"
            title: i18n("All profiles")
            subtitle: i18np("1 profile", "%1 profiles", DevicesColord.profiles.length)
            onClicked: page.level = "profiles"
        }
        SettingCard {
            iconName: "document-import"
            title: i18n("Import a profile")
            subtitle: i18n("An ICC file, e.g. from the manufacturer or a calibration")
            onClicked: importDialog.open()
        }
    }

    // ---- Level: one device --------------------------------------------
    ColumnLayout {
        visible: page.level === "device" && !!page.device
        spacing: 4
        Layout.fillWidth: true
        SwitchCard {
            iconName: page.device ? page.kindIcon(page.device.kind) : ""
            title: i18n("Colour management")
            subtitle: i18n("Use the profile below to correct the colours of this device")
            isOn: page.device ? page.device.enabled : false
            onSwitched: on => { if (page.device) DevicesColord.setEnabled(page.device.object, on); }
        }
        SectionLabel { text: i18n("Profiles of this device") }
        QQC2.Label {
            visible: page.device && page.device.profiles.length === 0
            text: i18n("No profile is assigned.")
            color: Style.subText
        }
        Repeater {
            model: page.device ? page.device.profiles : []
            delegate: SettingCard {
                id: row
                required property string modelData
                required property int index
                readonly property var prof: page.profile(modelData)
                iconName: index === 0 ? "checkmark" : "color-management"
                title: prof ? prof.title : modelData
                subtitle: index === 0 ? i18n("In use") : (prof ? page.profileKindText(prof.kind) : "")
                onClicked: if (prof) page.openProfile(modelData, "device")
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.Button {
                        visible: row.index > 0
                        text: i18n("Use")
                        onClicked: DevicesColord.makeDefault(page.device.object, row.modelData)
                    }
                    QQC2.ToolButton {
                        icon.name: "list-remove"
                        onClicked: DevicesColord.unassign(page.device.object, row.modelData)
                        QQC2.ToolTip.text: i18n("Take away from this device")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                }
            }
        }
        ComboCard {
            readonly property var candidates: page.device ? DevicesColord.profiles.filter(p => !page.device.profiles.includes(p.object) && page.fits(page.device.kind, p.kind)) : []
            visible: candidates.length > 0
            iconName: "list-add"
            title: i18n("Add a profile")
            comboWidth: Kirigami.Units.gridUnit * 16
            model: candidates.map(p => ({ text: p.title, value: p.object }))
            value: ""
            onActivated: v => DevicesColord.assign(page.device.object, v)
        }
        SectionLabel { text: i18n("Calibration") }
        SettingCard {
            id: calib
            readonly property var state: page.level === "device" && page.device ? DevicesColord.calibration(page.device.kind) : ({})
            iconName: state.possible ? "measure" : "dialog-information"
            title: state.possible ? i18n("Ready to calibrate") : i18n("Calibration")
            subtitle: state.text || ""
            chevron: false
            QQC2.Button {
                visible: !!calib.state.tool && !!page.device && (page.device.kind === "display" || page.device.kind === "printer")
                text: i18n("Open DisplayCAL")
                icon.name: "color-management"
                onClicked: Sys.start(calib.state.tool)
            }
        }
        SectionLabel { text: i18n("Details") }
        Card {
            Layout.fillWidth: true
            InfoRow { label: i18n("Type"); value: page.device ? page.kindText(page.device.kind) : "" }
            InfoRow { label: i18n("Vendor"); value: page.device ? page.device.vendor : "" }
            InfoRow { label: i18n("Model"); value: page.device ? page.device.model : "" }
            InfoRow { visible: !!page.device && page.device.serial !== ""; label: i18n("Serial number"); value: page.device ? page.device.serial : "" }
            InfoRow { label: i18n("Colour space"); value: page.device ? page.device.colorspace : "" }
            InfoRow { label: i18n("Id"); value: page.device ? page.device.id : "" }
        }
    }

    // ---- Level: all profiles --------------------------------------------
    ColumnLayout {
        visible: page.level === "profiles"
        spacing: 4
        Layout.fillWidth: true
        Repeater {
            model: page.level === "profiles" ? DevicesColord.profiles.slice().sort((a, b) => a.title.localeCompare(b.title)) : []
            delegate: SettingCard {
                required property var modelData
                iconName: modelData.kind === "named-color" ? "color-picker" : "color-management"
                title: modelData.title
                subtitle: [page.profileKindText(modelData.kind), modelData.colorspace.toUpperCase(), modelData.removable ? i18n("Imported") : ""].filter(s => s).join(" · ")
                onClicked: page.openProfile(modelData.object, "profiles")
            }
        }
    }

    // ---- Level: one profile ---------------------------------------------
    DevicesColorProfile {
        visible: page.level === "profile" && !!page.shownProfile
        profile: page.level === "profile" ? page.shownProfile : null
        kindText: page.profileKindText
        onRemoveRequested: p => { removeDialog.prof = p; removeDialog.open(); }
    }

    QQD.FileDialog {
        id: importDialog
        title: i18n("Import a colour profile")
        nameFilters: [i18n("ICC profiles (*.icc *.icm *.ICC *.ICM)")]
        onAccepted: {
            const err = DevicesColord.importFile(decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, "")));
            page.message = err !== "" ? err : i18n("The profile was imported.");
            page.messageType = err !== "" ? "error" : "positive";
        }
    }
    FormDialog {
        id: removeDialog
        property var prof: null
        title: i18n("Remove profile?")
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        QQC2.Label {
            textFormat: Text.PlainText
            text: removeDialog.prof ? i18n("“%1” will be deleted and taken away from all devices.", removeDialog.prof.title) : ""
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        onAccepted: DevicesColord.removeProfile(prof.object)
    }
}
