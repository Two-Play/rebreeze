/*
    One app: icon, name and what it does with the install button, the
    screenshots, the description and the facts (version, source, licence).
    Where it comes from both as a package and as a Flatpak, the source can
    be chosen before installing.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui
import ReBreeze.Store

ScrollPage {
    id: page

    property string appId
    signal back()
    signal removeRequested()
    signal openCategory(string id)

    maximumWidth: Kirigami.Units.gridUnit * 58
    property var info: Store.app(appId)
    Connections {
        target: Store
        function onInstalledChanged() { page.info = Store.app(page.appId); }
    }
    readonly property var offers: info.offers || []
    readonly property var chosen: offers[info.installed ? info.installedOffer : source.currentIndex] || ({})

    QQC2.ToolButton {
        text: i18n("Back")
        icon.name: "go-previous"
        Layout.topMargin: Kirigami.Units.largeSpacing
        Layout.leftMargin: -Kirigami.Units.smallSpacing
        onClicked: page.back()
    }

    // ---- header ----------------------------------------------------------
    RowLayout {
        spacing: Kirigami.Units.gridUnit
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.smallSpacing
        Kirigami.Icon {
            source: page.info.icon || "application-x-executable"
            fallback: "application-x-executable"
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: Kirigami.Units.gridUnit * 5.5
            Layout.preferredHeight: Kirigami.Units.gridUnit * 5.5
        }
        ColumnLayout {
            spacing: 2
            Layout.fillWidth: true
            QQC2.Label {
                objectName: "appName"
                text: page.info.name || ""
                font.pointSize: Style.titleSize
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            QQC2.Label {
                visible: text !== ""
                text: page.info.developer || ""
                color: Style.accent
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: page.info.summary || ""
                color: Style.subText
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Layout.topMargin: Kirigami.Units.largeSpacing
                ActionButton {
                    appId: page.appId
                    installed: page.info.installed === true
                    offer: source.currentIndex
                    onRemoveRequested: page.removeRequested()
                }
                // where to get it from, when there is a choice
                QQC2.ComboBox {
                    id: source
                    objectName: "source"
                    visible: page.offers.length > 1 && page.info.installed !== true
                    model: page.offers.map(o => o.label + (o.version ? " – " + o.version : ""))
                    currentIndex: 0
                    Accessible.name: i18n("Source")
                }
                QQC2.Label {
                    visible: !source.visible
                    text: {
                        const i = page.info.installed ? page.info.installedOffer : 0;
                        const o = page.offers[i];
                        return o ? o.label : "";
                    }
                    color: Style.subText
                }
            }
        }
    }

    // ---- screenshots -----------------------------------------------------
    ListView {
        id: shots
        objectName: "screenshots"
        visible: count > 0
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.gridUnit
        implicitHeight: Kirigami.Units.gridUnit * 14
        orientation: ListView.Horizontal
        spacing: Kirigami.Units.largeSpacing
        clip: true
        model: page.info.screenshots || []
        QQC2.ScrollBar.horizontal: QQC2.ScrollBar {}
        delegate: QQC2.AbstractButton {
            id: shotItem
            required property string modelData
            required property int index
            height: shots.height - Kirigami.Units.largeSpacing
            width: img.status === Image.Ready ? height * img.implicitWidth / Math.max(1, img.implicitHeight) : height * 16 / 9
            hoverEnabled: true
            onClicked: { viewer.index = index; viewer.open(); }
            Accessible.name: i18n("Screenshot %1", index + 1)
            background: Rectangle {
                radius: Style.radius
                color: Style.card
                border.color: shotItem.hovered ? Style.accent : Style.cardBorder
            }
            contentItem: Item {
                // the picture with rounded corners
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: Style.radius
                    color: "transparent"
                    clip: true
                    Image {
                        id: img
                        anchors.fill: parent
                        source: shotItem.modelData
                        asynchronous: true
                        fillMode: Image.PreserveAspectFit
                        opacity: status === Image.Ready ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Style.animDuration } }
                    }
                }
                QQC2.BusyIndicator {
                    anchors.centerIn: parent
                    running: img.status === Image.Loading
                    visible: running
                }
            }
        }
    }

    // ---- description -----------------------------------------------------
    SectionLabel {
        visible: (page.info.description || "") !== ""
        text: i18n("About this app")
    }
    Card {
        visible: (page.info.description || "") !== ""
        QQC2.Label {
            id: description
            property bool expanded: false
            text: page.info.description || ""
            textFormat: Text.RichText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            // long texts start folded
            Layout.maximumHeight: expanded || implicitHeight < Kirigami.Units.gridUnit * 10 ? implicitHeight : Kirigami.Units.gridUnit * 8
            clip: true
            onLinkActivated: link => Qt.openUrlExternally(link)
        }
        QQC2.Button {
            visible: description.implicitHeight >= Kirigami.Units.gridUnit * 10
            text: description.expanded ? i18n("Show less") : i18n("Show more")
            flat: true
            onClicked: description.expanded = !description.expanded
        }
    }

    // ---- facts -----------------------------------------------------------
    SectionLabel { text: i18n("Information") }
    Card {
        spacing: Kirigami.Units.smallSpacing * 2
        InfoRow {
            label: i18n("Version")
            value: page.chosen.version || i18n("Unknown")
        }
        InfoRow {
            label: i18n("Source")
            value: page.chosen.label || ""
        }
        InfoRow {
            visible: (page.info.developer || "") !== ""
            label: i18n("Developer")
            value: page.info.developer || ""
        }
        InfoRow {
            visible: (page.info.license || "") !== ""
            label: i18n("Licence")
            value: (page.info.license || "").replace(/LicenseRef-proprietary.*/, i18n("Proprietary"))
        }
        InfoRow {
            visible: page.info.released !== undefined && page.info.released !== null
            label: i18n("Released")
            value: page.info.released ? Qt.formatDate(page.info.released, Qt.locale().dateFormat(Locale.LongFormat)) : ""
        }
        InfoRow {
            visible: (page.info.categories || []).length > 0
            label: i18n("Category")
            Flow {
                spacing: Kirigami.Units.largeSpacing
                Layout.fillWidth: true
                Repeater {
                    model: page.info.categories || []
                    delegate: QQC2.Label {
                        required property string modelData
                        text: Store.categories().find(c => c.id === modelData)?.name ?? modelData
                        color: area.containsMouse ? Style.accent : Style.text
                        font.underline: area.containsMouse
                        MouseArea {
                            id: area
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.openCategory(parent.modelData)
                        }
                    }
                }
            }
        }
        InfoRow {
            visible: (page.info.homepage || "") !== ""
            label: i18n("Website")
            QQC2.Label {
                text: page.info.homepage || ""
                color: Style.accent
                elide: Text.ElideRight
                font.underline: web.containsMouse
                Layout.fillWidth: true
                MouseArea {
                    id: web
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Qt.openUrlExternally(page.info.homepage)
                }
            }
        }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit * 2 }

    // ---- a screenshot in large -------------------------------------------
    QQC2.Popup {
        id: viewer
        property int index: 0
        parent: QQC2.Overlay.overlay
        anchors.centerIn: parent
        width: parent ? parent.width * 0.86 : 0
        height: parent ? parent.height * 0.86 : 0
        modal: true
        padding: Kirigami.Units.largeSpacing
        background: Rectangle {
            radius: Style.radiusLarge
            color: Style.window
            border.color: Style.cardBorder
        }
        contentItem: Item {
            Image {
                id: big
                anchors.fill: parent
                source: viewer.opened ? (page.info.screenshotsFull || [])[viewer.index] || "" : ""
                asynchronous: true
                fillMode: Image.PreserveAspectFit
            }
            QQC2.BusyIndicator {
                anchors.centerIn: parent
                running: big.status === Image.Loading
            }
            QQC2.RoundButton {
                visible: viewer.index > 0
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                icon.name: "go-previous"
                onClicked: viewer.index--
                Accessible.name: i18n("Previous")
            }
            QQC2.RoundButton {
                visible: viewer.index < shots.count - 1
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                icon.name: "go-next"
                onClicked: viewer.index++
                Accessible.name: i18n("Next")
            }
            QQC2.RoundButton {
                anchors.right: parent.right
                anchors.top: parent.top
                icon.name: "window-close"
                onClicked: viewer.close()
                Accessible.name: i18n("Close")
            }
        }
    }
}
