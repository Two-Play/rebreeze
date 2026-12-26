/*
    Adding a Bluetooth device (inner level of the Bluetooth page, instead
    of KDE's separate wizard): searches while it is shown, lists what is
    found and pairs, trusts and connects the chosen device. A code to
    compare or type is asked by the desktop's Bluetooth service
    (bluedevil), which is BlueZ's agent for the whole session.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kitemmodels as KItemModels
import org.kde.bluezqt as BluezQt
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root
    property bool active: false
    property var typeText: t => ""
    signal paired(var device)
    spacing: 4
    Layout.fillWidth: true

    readonly property var adapter: BluezQt.Manager.usableAdapter
    property var pairing: null      // the device being paired
    property string error: ""

    // search only while the level is shown (it costs battery and slows
    // other Bluetooth connections down)
    onActiveChanged: {
        if (!adapter) return;
        if (active) { error = ""; if (!adapter.discovering) adapter.startDiscovery(); }
        else if (adapter.discovering) adapter.stopDiscovery();
    }

    // leaving the page while the level is shown must stop the search too
    Component.onDestruction: if (active && adapter && adapter.discovering) adapter.stopDiscovery()

    KItemModels.KSortFilterProxyModel {
        id: found
        sourceModel: root.active ? devices : null
        filterRowCallback: (row, parent) => {
            const idx = sourceModel.index(row, 0, parent);
            const role = n => sourceModel.KItemModels.KRoleNames.role(n);
            return sourceModel.data(idx, role("Paired")) === false;
        }
        sortRoleName: "Name"
    }
    BluezQt.DevicesModel { id: devices }

    function pair(device) {
        error = "";
        pairing = device;
        const call = device.pair();
        call.finished.connect(c => {
            pairing = null;
            if (c.error) { error = c.errorText || i18n("Pairing failed."); return; }
            // like KDE's wizard: a paired device is trusted and connected
            device.trusted = true;
            device.connectToDevice();
            root.paired(device);
        });
    }

    Notice {
        type: "info"
        text: i18n("Turn the device on and make it ready for pairing (often by holding its Bluetooth button). If a code appears, check that it matches on both devices.")
    }
    Notice {
        visible: root.error !== ""
        type: "error"
        text: root.error
    }
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.smallSpacing
        SectionLabel { text: i18n("Devices nearby"); first: true; Layout.fillWidth: true }
        QQC2.BusyIndicator {
            visible: root.adapter && root.adapter.discovering
            running: visible
            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
        }
    }
    QQC2.Label {
        visible: found.count === 0
        text: root.adapter && root.adapter.discovering ? i18n("Searching…") : i18n("Nothing found.")
        color: Style.subText
    }
    Repeater {
        model: found
        delegate: SettingCard {
            id: card
            required property var model
            readonly property var device: model.Device
            iconName: device && device.icon ? device.icon : "network-bluetooth"
            title: model.Name || model.Address
            subtitle: {
                const parts = [];
                if (root.pairing === device) parts.push(i18n("Pairing…"));
                const t = root.typeText(model.Type);
                if (t) parts.push(t);
                if (model.Name) parts.push(model.Address);
                return parts.join(" · ");
            }
            chevron: false
            QQC2.Button {
                text: root.pairing === card.device ? i18n("Cancel") : i18n("Pair")
                enabled: !root.pairing || root.pairing === card.device
                onClicked: root.pairing === card.device ? card.device.cancelPairing() : root.pair(card.device)
            }
        }
    }
}
