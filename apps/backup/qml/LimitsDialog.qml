/*
    How many timeline snapshots snapper keeps: hourly, daily, weekly,
    monthly, yearly. Applied with "pkexec snapper set-config", so the
    administrator's password is asked for.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Backup
import ReBreeze.Ui

FormDialog {
    id: dialog

    property var limits: []
    property var values: ({})

    function openWith(settings) {
        const v = {};
        for (const l of limits) v[l.key] = parseInt(settings[l.key] || "0");
        values = v;
        open();
    }
    function set(key, value) {
        const v = Object.assign({}, values);
        v[key] = value;
        values = v;
    }
    // a small number each: few snapshots, little space
    function suggest() {
        values = { TIMELINE_LIMIT_HOURLY: 5, TIMELINE_LIMIT_DAILY: 7, TIMELINE_LIMIT_WEEKLY: 0, TIMELINE_LIMIT_MONTHLY: 0, TIMELINE_LIMIT_YEARLY: 0 };
    }

    title: i18n("Timeline limits")
    acceptText: i18n("Apply as administrator")
    acceptIcon: "security-high"
    otherText: i18n("Fewer")
    otherIcon: "go-down"
    onOther: suggest()
    onAccepted: Snapper.setLimits(values.TIMELINE_LIMIT_HOURLY, values.TIMELINE_LIMIT_DAILY, values.TIMELINE_LIMIT_WEEKLY,
                                  values.TIMELINE_LIMIT_MONTHLY, values.TIMELINE_LIMIT_YEARLY)

    QQC2.Label {
        text: i18n("How many snapshots of each kind are kept. Fewer snapshots hold less space.")
        wrapMode: Text.Wrap
        color: Style.subText
        Layout.fillWidth: true
    }
    Repeater {
        model: dialog.limits
        delegate: RowLayout {
            required property var modelData
            Layout.fillWidth: true
            QQC2.Label {
                text: modelData.name
                Layout.fillWidth: true
            }
            QQC2.SpinBox {
                objectName: "limit-" + modelData.key
                from: 0
                to: 100
                value: dialog.values[modelData.key] || 0
                onValueModified: dialog.set(modelData.key, value)
            }
        }
    }
    Notice {
        type: "warning"
        text: i18n("Changing the limits needs the administrator password.")
        Layout.fillWidth: true
    }
}
