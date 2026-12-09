/*
    The facts of the picture on the right, like the info pane of the
    Windows 11 Photos app: one card for the file, one for the picture and,
    when the camera wrote them, one for the camera (EXIF).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.ImageViewer
import ReBreeze.Ui

Rectangle {
    id: pane
    objectName: "infoPane"
    signal closeRequested()

    color: Style.surfaceBackground
    radius: Style.radiusLarge

    // the groups in the order the viewer gives them
    readonly property var groups: {
        const out = [];
        for (const d of Viewer.details) {
            let g = out.find(x => x.name === d.group);
            if (!g) { g = { name: d.group, rows: [] }; out.push(g); }
            g.rows.push(d);
        }
        return out;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            Layout.leftMargin: Kirigami.Units.gridUnit
            Kirigami.Heading {
                text: i18n("Info")
                level: 3
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            BarButton {
                icon.name: "window-close"
                text: i18n("Close info")
                shortcut: "Ctrl+I"
                onClicked: pane.closeRequested()
            }
        }

        QQC2.ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff

            ColumnLayout {
                width: scroll.availableWidth
                spacing: Kirigami.Units.smallSpacing * 2

                Repeater {
                    model: pane.groups
                    delegate: ColumnLayout {
                        id: group
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.leftMargin: Kirigami.Units.largeSpacing
                        Layout.rightMargin: Kirigami.Units.largeSpacing
                        spacing: Kirigami.Units.smallSpacing
                        SectionLabel { text: group.modelData.name }
                        Card {
                            objectName: "infoCard-" + group.modelData.name
                            Layout.fillWidth: true
                            Repeater {
                                model: group.modelData.rows
                                delegate: InfoRow {
                                    required property var modelData
                                    objectName: "info-" + modelData.label
                                    label: modelData.label
                                    value: modelData.value
                                    labelWidth: Kirigami.Units.gridUnit * 6
                                }
                            }
                        }
                    }
                }
                Item { implicitHeight: Kirigami.Units.largeSpacing }
            }
        }
    }
}
