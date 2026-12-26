/*
    The world clock: the local time on top, below a card for each place
    with an analogue face or the time in digits, the city and its
    country, today or tomorrow and the difference to the local time, and
    the sun or the moon. "Add city" searches the time zones.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Clock
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

ScrollPage {
    id: page
    objectName: "worldPage"
    maximumWidth: Kirigami.Units.gridUnit * 60

    readonly property alias dialog: dialog
    readonly property alias cards: cards
    readonly property bool analog: Config.worldFace === "analog"

    PageTitle {
        title: i18n("World clock")
        PillTabs {
            objectName: "faceTabs"
            model: [{ value: "analog", text: i18n("Analogue") }, { value: "digital", text: i18n("Digital") }]
            value: Config.worldFace
            onPicked: v => Config.worldFace = v
        }
        AccentButton {
            objectName: "addCity"
            text: i18n("Add city")
            icon.name: "list-add"
            onClicked: dialog.openSearch()
        }
    }

    // here
    Card {
        objectName: "localCard"
        Layout.fillWidth: true
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.gridUnit
            ColumnLayout {
                spacing: 0
                Layout.fillWidth: true
                QQC2.Label {
                    objectName: "localTime"
                    text: { Clock.nowMs; return Config.use24 ? Config.format(Clock.nowMs, "HH:mm:ss") : Config.format(Clock.nowMs, "h:mm:ss AP"); }
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 3.4
                    font.weight: Font.Light
                    font.features: { "tnum": 1 }
                }
                QQC2.Label {
                    text: Config.format(Clock.nowMs, "dddd, d MMMM yyyy")
                    color: Style.subText
                }
                QQC2.Label {
                    text: i18n("Local time: %1", World.local.city || "")
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                }
            }
            Kirigami.Icon {
                source: World.local.isDay ? "weather-clear" : "weather-clear-night"
                Layout.preferredWidth: Kirigami.Units.iconSizes.large
                Layout.preferredHeight: Kirigami.Units.iconSizes.large
            }
        }
    }

    GridLayout {
        objectName: "cityGrid"
        visible: World.count > 0
        Layout.fillWidth: true
        columns: Math.max(1, Math.floor((page.columnWidth + columnSpacing) / (Kirigami.Units.gridUnit * (page.analog ? 13 : 16) + columnSpacing)))
        columnSpacing: Kirigami.Units.smallSpacing * 2
        rowSpacing: Kirigami.Units.smallSpacing * 2
        Repeater {
            id: cards
            model: World
            delegate: Rectangle {
                id: city
                required property int index
                required property string zoneId
                required property string city
                required property string country
                required property string offsetText
                required property string timeText
                required property string dayText
                required property int hour
                required property int minute
                required property int second
                required property bool isDay
                objectName: "city-" + zoneId
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: content.implicitHeight + Kirigami.Units.gridUnit * 1.6
                radius: Style.radiusLarge
                color: hover.hovered ? Style.cardHover : Style.card
                border.color: Style.cardBorder
                HoverHandler { id: hover }
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: (point) => menu.popup(city, point.position.x, point.position.y, page.menuEntries(city.index))
                }

                ColumnLayout {
                    id: content
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Kirigami.Units.gridUnit * 0.8
                    spacing: Kirigami.Units.smallSpacing

                    ClockFace {
                        visible: page.analog
                        hour: city.hour
                        minute: city.minute
                        second: city.second
                        isDay: city.isDay
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 7
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 7
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing
                        ColumnLayout {
                            spacing: 0
                            Layout.fillWidth: true
                            QQC2.Label {
                                objectName: "time"
                                text: city.timeText
                                font.pointSize: Kirigami.Theme.defaultFont.pointSize * (page.analog ? 1.4 : 2.4)
                                font.weight: page.analog ? Font.DemiBold : Font.Light
                                font.features: { "tnum": 1 }
                            }
                            QQC2.Label {
                                objectName: "cityName"
                                text: city.city
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            QQC2.Label {
                                text: city.country
                                visible: text !== ""
                                color: Style.subText
                                font: Kirigami.Theme.smallFont
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            QQC2.Label {
                                objectName: "offset"
                                text: i18nc("day and difference to the local time: Today, +1 h", "%1, %2", city.dayText, city.offsetText)
                                color: Style.subText
                                font: Kirigami.Theme.smallFont
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                        Kirigami.Icon {
                            objectName: "dayNight"
                            source: city.isDay ? "weather-clear" : "weather-clear-night"
                            Layout.alignment: Qt.AlignTop
                            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                            QQC2.ToolTip.text: city.isDay ? i18n("Day") : i18n("Night")
                            QQC2.ToolTip.visible: dayHover.hovered
                            HoverHandler { id: dayHover }
                        }
                    }
                }
                QQC2.ToolButton {
                    id: moreCity
                    objectName: "moreCity"
                    anchors.top: parent.top
                    anchors.right: removeCity.left
                    anchors.topMargin: Kirigami.Units.smallSpacing
                    visible: hover.hovered || activeFocus || removeCity.activeFocus
                    icon.name: "view-more-symbolic"
                    display: QQC2.AbstractButton.IconOnly
                    text: i18n("More for %1", city.city)
                    QQC2.ToolTip.text: text
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                    onClicked: menu.popup(moreCity, 0, moreCity.height, page.menuEntries(city.index))
                }
                QQC2.ToolButton {
                    id: removeCity
                    objectName: "removeCity"
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: Kirigami.Units.smallSpacing
                    visible: hover.hovered || activeFocus || moreCity.activeFocus
                    icon.name: "edit-delete"
                    display: QQC2.AbstractButton.IconOnly
                    text: i18n("Remove %1", city.city)
                    QQC2.ToolTip.text: text
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                    onClicked: World.remove(city.zoneId)
                }
            }
        }
    }

    EmptyState {
        visible: World.count === 0
        iconName: "globe"
        title: i18n("No cities yet")
        text: i18n("Add cities to see their time next to yours.")
    }

    Item { implicitHeight: Kirigami.Units.gridUnit }

    function menuEntries(index) {
        return [
            { id: "left:" + index, text: i18n("Move to the front"), icon: "go-previous", enabled: index > 0 },
            { id: "right:" + index, text: i18n("Move to the back"), icon: "go-next", enabled: index < World.count - 1 },
            { separator: true },
            { id: "remove:" + index, text: i18n("Remove"), icon: "edit-delete" }];
    }
    Native.NativeMenu {
        id: menu
        onTriggered: key => {
            const what = key.split(":")[0], idx = parseInt(key.split(":")[1]);
            if (what === "left") World.move(idx, idx - 1);
            else if (what === "right") World.move(idx, idx + 1);
            else if (what === "remove" && cards.itemAt(idx)) World.remove(cards.itemAt(idx).zoneId);
        }
    }

    CityDialog {
        id: dialog
    }
}
