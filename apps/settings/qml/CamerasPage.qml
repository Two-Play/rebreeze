/*
    Own page "Cameras" (replaces kcm_kamera): digital cameras for the
    camera:/ file access. Cameras plugged in by USB show up by
    themselves; others (and serial ones) are added by model and port and
    kept in kamerarc like the KDE module does. Inner level for one
    camera: test the connection, its summary and the camera's own
    settings. See DevicesCameras (gPhoto2).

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
    area: "devices"
    title: i18n("Cameras")

    // "" = the page; "camera" (page.camera)
    property string level: ""
    property var camera: null
    trail: level === "camera" && camera ? [camera.name] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: {
        contentItem.contentY = 0;
        result = ""; summaryText = ""; settings = []; resultType = "info";
    }
    onVisibleChanged: if (visible) DevicesCameras.refresh()

    property string result: ""
    property string resultType: "info"
    property string summaryText: ""
    property var settings: []
    Connections {
        target: DevicesCameras
        function onFinished(op, error, value) {
            if (error !== "") { page.result = error; page.resultType = "error"; return; }
            if (op === "test") { page.result = i18n("The camera answers. It can be opened in the file manager as camera:/"); page.resultType = "positive"; }
            else if (op === "summary") page.summaryText = value;
            else if (op === "config") page.settings = value;
            else if (op === "set") { page.result = i18n("The camera took the settings."); page.resultType = "positive"; }
            else if (op === "press") { page.result = i18n("Done."); page.resultType = "positive"; }
        }
    }
    function setValue(name, value) {
        const v = {};
        v[name] = value;
        DevicesCameras.setConfig(camera.model, camera.path, v);
    }
    function portText(path) {
        if (path.startsWith("usb:")) return i18n("USB");
        if (path.startsWith("serial:")) return i18n("Serial port %1", path.substring(7));
        return path;
    }

    Notice {
        visible: !DevicesCameras.available
        type: "warning"
        text: i18n("gPhoto2 is not installed, so no camera can be used.")
    }

    // ---- The page itself ----------------------------------------------
    ColumnLayout {
        visible: page.level === "" && DevicesCameras.available
        spacing: 4
        Layout.fillWidth: true
        QQC2.Label {
            text: i18n("Cameras that are not shown as a drive when plugged in can be opened in the file manager through camera:/.")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
        SectionLabel { text: i18n("Cameras"); first: true }
        QQC2.Label {
            visible: DevicesCameras.cameras.length === 0
            text: i18n("No camera is plugged in or added.")
            color: Style.subText
        }
        Repeater {
            model: DevicesCameras.cameras
            delegate: SettingCard {
                id: card
                required property var modelData
                iconName: "camera-photo"
                title: modelData.name
                subtitle: [modelData.connected ? i18n("Plugged in") : i18n("Not plugged in"), page.portText(modelData.path),
                           modelData.saved ? "" : i18n("Not added")].filter(s => s).join(" · ")
                onClicked: { page.camera = modelData; page.level = "camera"; }
                QQC2.Button {
                    visible: !card.modelData.saved
                    text: i18n("Add")
                    onClicked: DevicesCameras.add(card.modelData.model, card.modelData.path)
                }
            }
        }
        SettingCard {
            iconName: "view-refresh"
            title: i18n("Look again")
            subtitle: i18n("After plugging in a camera")
            onClicked: DevicesCameras.refresh()
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Add a camera")
            subtitle: i18n("By model, for cameras that are not found by themselves")
            onClicked: addDialog.open()
        }
    }

    // ---- Level: one camera --------------------------------------------
    ColumnLayout {
        visible: page.level === "camera" && !!page.camera
        spacing: 4
        Layout.fillWidth: true
        Notice {
            visible: page.result !== ""
            type: page.resultType
            text: page.result
        }
        SettingCard {
            iconName: "camera-photo"
            title: page.camera ? page.camera.model : ""
            subtitle: page.camera ? page.portText(page.camera.path) : ""
            chevron: false
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                QQC2.BusyIndicator {
                    visible: DevicesCameras.busy
                    running: visible
                    Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                }
                QQC2.Button {
                    text: i18n("Test")
                    enabled: !DevicesCameras.busy
                    onClicked: { page.result = ""; DevicesCameras.test(page.camera.model, page.camera.path); }
                }
            }
        }
        SettingCard {
            iconName: "documentinfo"
            title: i18n("Information")
            subtitle: i18n("What the camera tells about itself")
            enabled: !DevicesCameras.busy
            onClicked: DevicesCameras.summary(page.camera.model, page.camera.path)
        }
        Card {
            visible: page.summaryText !== ""
            Layout.fillWidth: true
            QQC2.Label {
                text: page.summaryText
                font.family: "monospace"
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                Layout.fillWidth: true
            }
        }
        SettingCard {
            iconName: "configure"
            title: i18n("Camera settings")
            subtitle: i18n("The settings this camera offers (depends on the model)")
            enabled: !DevicesCameras.busy
            onClicked: DevicesCameras.config(page.camera.model, page.camera.path)
        }
        Repeater {
            model: page.settings
            delegate: Loader {
                id: setting
                required property var modelData
                required property int index
                readonly property bool newSection: index === 0 || page.settings[index - 1].section !== modelData.section
                Layout.fillWidth: true
                sourceComponent: modelData.type === "toggle" ? toggleCard
                               : modelData.type === "choice" ? choiceCard
                               : modelData.type === "range" ? rangeCard
                               : modelData.type === "text" ? textCard
                               : modelData.type === "button" ? buttonCard
                               : modelData.type === "date" && !modelData.readonly ? dateCard : infoCard
            }
        }
        Component {
            id: toggleCard
            SwitchCard {
                title: parent.modelData.label
                subtitle: parent.newSection ? parent.modelData.section : ""
                enabled: !parent.modelData.readonly
                isOn: parent.modelData.value
                onSwitched: on => page.setValue(parent.modelData.name, on ? 1 : 0)
            }
        }
        Component {
            id: choiceCard
            ComboCard {
                title: parent.modelData.label
                subtitle: parent.newSection ? parent.modelData.section : ""
                enabled: !parent.modelData.readonly
                model: parent.modelData.choices.map(c => ({ text: c, value: c }))
                value: parent.modelData.value
                onActivated: v => page.setValue(parent.modelData.name, v)
            }
        }
        Component {
            id: rangeCard
            SliderCard {
                title: parent.modelData.label
                subtitle: parent.newSection ? parent.modelData.section : ""
                enabled: !parent.modelData.readonly
                from: parent.modelData.min
                to: parent.modelData.max
                stepSize: parent.modelData.step || 1
                value: parent.modelData.value
                valueText: String(Math.round(value * 100) / 100)
                onChanged: v => page.setValue(parent.modelData.name, v)
            }
        }
        Component {
            id: textCard
            TextCard {
                title: parent.modelData.label
                subtitle: parent.newSection ? parent.modelData.section : ""
                enabled: !parent.modelData.readonly
                text: parent.modelData.value
                onAccepted: t => page.setValue(parent.modelData.name, t)
            }
        }
        // camera actions (autofocus, erase the card, …)
        Component {
            id: buttonCard
            SettingCard {
                id: bcard
                readonly property var item: parent.modelData
                title: item.label
                subtitle: parent.newSection ? item.section : ""
                chevron: false
                QQC2.Button {
                    text: i18n("Run")
                    enabled: !DevicesCameras.busy
                    Accessible.name: i18n("Run “%1”", bcard.item.label)
                    onClicked: DevicesCameras.press(page.camera.model, page.camera.path, bcard.item.name)
                }
            }
        }
        // the camera's clock: set it to the computer's time
        Component {
            id: dateCard
            SettingCard {
                id: dcard
                readonly property var item: parent.modelData
                title: item.label
                subtitle: item.value > 0 ? Qt.formatDateTime(new Date(item.value), Qt.locale().dateTimeFormat(Locale.ShortFormat)) : (parent.newSection ? item.section : "")
                chevron: false
                QQC2.Button {
                    text: i18n("Set to this computer's time")
                    enabled: !DevicesCameras.busy
                    onClicked: page.setValue(dcard.item.name, Math.floor(Date.now() / 1000))
                }
            }
        }
        Component {
            id: infoCard
            SettingCard {
                title: parent.modelData.label
                subtitle: parent.modelData.type === "date" && parent.modelData.value > 0 ? Qt.formatDateTime(new Date(parent.modelData.value), Qt.locale().dateTimeFormat(Locale.ShortFormat)) : ""
                chevron: false
            }
        }

        SettingCard {
            visible: page.camera && page.camera.saved
            Layout.topMargin: Kirigami.Units.largeSpacing
            iconName: "edit-delete"
            title: i18n("Remove camera")
            subtitle: i18n("No longer offer it in camera:/")
            onClicked: { DevicesCameras.remove(page.camera.name); page.level = ""; }
        }
    }

    FormDialog {
        id: addDialog
        title: i18n("Add a camera")
        acceptText: i18n("Add")
        acceptIcon: "list-add"
        contentWidth: Kirigami.Units.gridUnit * 26
        property var models: []
        property string filter: ""
        readonly property var shown: models.filter(m => filter === "" || m.model.toLowerCase().includes(filter.toLowerCase())).slice(0, 300)
        readonly property var chosen: modelBox.currentIndex >= 0 ? shown[modelBox.currentIndex] : null
        acceptEnabled: !!chosen && (useUsb.checked ? chosen.usb : (chosen.serial && portBox.currentIndex >= 0))
        onOpened: { if (models.length === 0) models = DevicesCameras.models(); filter = ""; filterField.text = ""; }
        onAccepted: DevicesCameras.add(chosen.model, useUsb.checked ? "usb:" : portBox.currentText)
        QQC2.TextField {
            id: filterField
            Layout.fillWidth: true
            placeholderText: i18n("Search a model, e.g. Canon EOS")
            onTextChanged: addDialog.filter = text
        }
        QQC2.ComboBox {
            id: modelBox
            Layout.fillWidth: true
            model: addDialog.shown.map(m => m.model)
            Accessible.name: i18n("Model")
        }
        QQC2.Label {
            visible: !!addDialog.chosen && addDialog.chosen.status > 0
            text: i18n("Support for this model is still being tested.")
            color: Style.subText
        }
        RowLayout {
            QQC2.RadioButton { id: useUsb; text: i18n("USB"); checked: true }
            QQC2.RadioButton { id: useSerial; text: i18n("Serial port") }
        }
        QQC2.ComboBox {
            id: portBox
            visible: useSerial.checked
            Layout.fillWidth: true
            model: useSerial.checked ? DevicesCameras.serialPorts() : []
            Accessible.name: i18n("Serial port")
        }
    }
}
