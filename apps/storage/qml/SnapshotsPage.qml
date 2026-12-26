/*
    Btrfs snapshots (snapper): every configuration snapper has (never a
    fixed name) with its subvolume, its size and the limits of its
    timeline, and every snapshot with its date and description.
    Timeline snapshots are chosen; ones made by hand are marked and stay
    unless chosen. Deleting and changing the limits go through polkit.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Storage
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "snapshotsPage"
    readonly property var cat: Storage.category("snapshots")
    readonly property var configs: cat.info.configs || []
    readonly property alias confirm: confirm
    // limits that keep a short history: what is suggested
    readonly property var suggested: ({ hourly: 5, daily: 7, weekly: 2, monthly: 1, yearly: 0 })

    PageTitle {
        title: i18n("Btrfs snapshots")
        subtitle: page.cat.state === "ready" ? i18n("%1 chosen of %2", Storage.formatSize(page.cat.selectedSize), page.cat.sizeKnown ? Storage.formatSize(page.cat.size) : i18n("size not known"))
                                             : ""
        QQC2.Button {
            text: i18n("Look again")
            icon.name: "view-refresh"
            enabled: page.cat.state !== "scanning" && page.cat.state !== "cleaning"
            onClicked: page.cat.info.elevated ? Storage.readSnapshotsAsAdmin() : Storage.scanCategory("snapshots")
        }
        AccentButton {
            objectName: "deleteSnapshots"
            text: i18np("Delete %1 snapshot", "Delete %1 snapshots", page.cat.selectedCount)
            icon.name: "edit-delete"
            enabled: page.cat.state === "ready" && page.cat.selectedCount > 0 && Storage.cleaning === ""
            onClicked: confirm.ask(page.cat)
        }
    }

    QQC2.Label {
        text: page.cat.explanation
        color: Style.subText
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    Notice {
        visible: page.cat.state === "unavailable"
        text: i18n("Snapper is not set up on this computer, so there are no snapshots to clean up.")
    }
    Notice {
        objectName: "needsAuth"
        visible: page.cat.state === "needsAuth"
        type: "warning"
        title: i18n("Snapper does not let this user read the snapshots")
        text: page.cat.message !== "" ? page.cat.message : ""
        actionText: i18n("Read as administrator")
        onAction: Storage.readSnapshotsAsAdmin()
    }
    UsageBar {
        visible: page.cat.state === "scanning" || page.cat.state === "cleaning"
        indeterminate: true
    }

    // ---- per configuration ------------------------------------------------------------
    Repeater {
        model: page.configs
        delegate: ColumnLayout {
            id: conf
            required property var modelData
            objectName: "config-" + modelData.config
            readonly property var snaps: page.cat.items.filter(i => i.config === modelData.config)
            property var limits: Object.assign({}, modelData.limits)
            spacing: Kirigami.Units.smallSpacing
            Layout.fillWidth: true

            SectionLabel {
                text: i18n("%1 (configuration “%2”)", modelData.subvolume, modelData.config)
            }
            Card {
                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: i18np("%1 snapshot", "%1 snapshots", modelData.count) + " · "
                              + i18np("%1 from the timeline", "%1 from the timeline", modelData.timelineCount) + " · "
                              + (modelData.size >= 0 ? Storage.formatSize(modelData.size) : i18n("size not known"))
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }
                    QQC2.Label {
                        text: modelData.timeline ? i18n("Timeline on") : i18n("Timeline off")
                        color: Style.subText
                    }
                }
                QQC2.Label {
                    visible: modelData.size < 0
                    text: i18n("Snapper knows the size of a snapshot only when Btrfs quotas are on.")
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
                // the timeline's limits: how many of each it keeps
                QQC2.Label {
                    text: i18n("The timeline keeps at most:")
                    Layout.topMargin: Kirigami.Units.smallSpacing
                }
                Flow {
                    spacing: Kirigami.Units.largeSpacing
                    Layout.fillWidth: true
                    Repeater {
                        model: [
                            { key: "hourly", name: i18n("Hourly") }, { key: "daily", name: i18n("Daily") },
                            { key: "weekly", name: i18n("Weekly") }, { key: "monthly", name: i18n("Monthly") },
                            { key: "yearly", name: i18n("Yearly") }
                        ]
                        delegate: ColumnLayout {
                            required property var modelData
                            spacing: 0
                            QQC2.Label { text: modelData.name; color: Style.subText; font: Kirigami.Theme.smallFont }
                            QQC2.SpinBox {
                                objectName: "limit-" + modelData.key
                                from: 0
                                to: 100
                                editable: true
                                value: conf.limits[modelData.key] !== undefined && conf.limits[modelData.key] !== null ? conf.limits[modelData.key] : 0
                                onValueModified: {
                                    const l = Object.assign({}, conf.limits);
                                    l[modelData.key] = value;
                                    conf.limits = l;
                                }
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Button {
                        objectName: "suggestLimits"
                        text: i18n("Suggested limits")
                        onClicked: conf.limits = Object.assign({}, page.suggested)
                    }
                    Item { Layout.fillWidth: true }
                    QQC2.Button {
                        objectName: "applyLimits"
                        text: i18n("Apply limits")
                        icon.name: "security-high"
                        enabled: JSON.stringify(conf.limits) !== JSON.stringify(conf.modelData.limits)
                        onClicked: Storage.setTimelineLimits(conf.modelData.config, conf.limits)
                    }
                }
            }

            Card {
                visible: conf.snaps.length > 0
                padding: Kirigami.Units.largeSpacing
                spacing: 0
                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: i18n("Snapshots")
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }
                    QQC2.Button {
                        text: i18n("Choose the timeline's")
                        flat: true
                        onClicked: conf.snaps.forEach(s => page.cat.setChecked(s.key, s.cleanup === "timeline"))
                    }
                    QQC2.Button {
                        text: i18n("Choose none")
                        flat: true
                        onClicked: conf.snaps.forEach(s => page.cat.setChecked(s.key, false))
                    }
                }
                Repeater {
                    model: conf.snaps
                    delegate: RowLayout {
                        required property var modelData
                        objectName: "snap-" + modelData.key
                        spacing: Kirigami.Units.largeSpacing
                        Layout.fillWidth: true
                        QQC2.CheckBox {
                            objectName: "check"
                            checked: modelData.checked
                            onToggled: page.cat.setChecked(modelData.key, checked)
                            Accessible.name: modelData.name
                        }
                        QQC2.Label {
                            text: "#" + modelData.number
                            color: Style.subText
                            font.features: { "tnum": 1 }
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 2.5
                        }
                        ColumnLayout {
                            spacing: 0
                            Layout.fillWidth: true
                            QQC2.Label {
                                text: modelData.name
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            QQC2.Label {
                                text: (modelData.date > 0 ? new Date(modelData.date).toLocaleString(Qt.locale(), Locale.ShortFormat) : "")
                                color: Style.subText
                                font: Kirigami.Theme.smallFont
                                Layout.fillWidth: true
                            }
                        }
                        // the kind: timeline, around a software change, by hand
                        Rectangle {
                            objectName: "tag"
                            readonly property color tone: modelData.manual ? Style.neutral : modelData.cleanup === "timeline" ? Style.accent : Style.subText
                            implicitWidth: tagText.implicitWidth + Kirigami.Units.largeSpacing * 1.5
                            implicitHeight: tagText.implicitHeight + Kirigami.Units.smallSpacing
                            radius: height / 2
                            color: Style.alpha(tone, 0.15)
                            border.color: Style.alpha(tone, 0.5)
                            QQC2.Label {
                                id: tagText
                                anchors.centerIn: parent
                                text: modelData.manual ? i18n("Made by hand") : modelData.cleanup === "timeline" ? i18n("Timeline") : i18n("Software change")
                                font: Kirigami.Theme.smallFont
                                color: parent.tone
                            }
                        }
                        QQC2.Label {
                            text: modelData.size >= 0 ? Storage.formatSize(modelData.size) : ""
                            color: Style.subText
                            font.features: { "tnum": 1 }
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 4
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                }
            }
        }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }

    CleanConfirm { id: confirm; objectName: "confirm" }
}
