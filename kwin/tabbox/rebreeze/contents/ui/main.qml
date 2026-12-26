/*
    ReBreeze window switcher (Alt+Tab), a layout for KWin's switcher
    (kwinrc, [TabBox] LayoutName=rebreeze; docs/windows.md).

    A panel in the middle of the screen in the look of the desktop's
    popups (the Plasma style draws it, KWin blurs what is behind), with a
    live picture of every window, its icon and title above it, and the
    chosen one framed in the accent colour.

    With many windows the pictures first get smaller, in steps, until all
    rows fit on the screen; below the smallest size the list scrolls and
    follows the chosen window.

    Keyboard and mouse are KWin's: it walks through the windows while
    the modifier is held, passes the arrow keys on to this file, activates
    on release, on Return and on a click, and closes on Escape.

    Parts are taken from KWin's "Thumbnail Grid" layout
    (SPDX-FileCopyrightText: 2020 Chris Holland, 2023 Nate Graham).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kwin as KWin
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.core as PlasmaCore

KWin.TabBoxSwitcher {
    id: tabBox

    Instantiator {
        active: tabBox.visible
        delegate: PlasmaCore.Dialog {
            title: "rebreeze-switcher"
            location: PlasmaCore.Types.Floating
            visible: true
            flags: Qt.ToolTip | Qt.X11BypassWindowManagerHint
            x: Math.round(tabBox.screenGeometry.x + (tabBox.screenGeometry.width - width) / 2)
            y: Math.round(tabBox.screenGeometry.y + (tabBox.screenGeometry.height - height) / 2)

            mainItem: FocusScope {
                id: panel

                focus: true

                readonly property int count: view.count
                readonly property real maxWidth: tabBox.screenGeometry.width * 0.9
                readonly property real maxHeight: tabBox.screenGeometry.height * 0.8

                // the size of one entry for a picture of that width
                readonly property real pad: Kirigami.Units.smallSpacing * 2
                readonly property real titleHeight: Math.max(Kirigami.Units.iconSizes.small, Kirigami.Units.gridUnit) + Kirigami.Units.smallSpacing
                function cellWidthFor(picture) {
                    return picture + 2 * pad;
                }
                function cellHeightFor(picture) {
                    return Math.round(picture * 0.6) + titleHeight + Kirigami.Units.smallSpacing + 2 * pad;
                }

                // The largest picture with which every window fits on the screen, down to
                // the smallest size (then the list scrolls); the rows are filled evenly.
                readonly property real largest: Kirigami.Units.gridUnit * 16
                readonly property real smallest: Kirigami.Units.gridUnit * 8
                readonly property var fit: {
                    const n = Math.max(1, count);
                    let picture = largest;
                    for (;;) {
                        const perRow = Math.max(1, Math.floor(maxWidth / cellWidthFor(picture)));
                        const rows = Math.ceil(n / perRow);
                        if (rows * cellHeightFor(picture) <= maxHeight || picture <= smallest) {
                            const visibleRows = Math.max(1, Math.min(rows, Math.floor(maxHeight / cellHeightFor(picture))));
                            return { picture: picture, columns: Math.min(n, Math.ceil(n / rows)), rows: rows, visibleRows: visibleRows };
                        }
                        picture = Math.max(smallest, picture - Kirigami.Units.gridUnit);
                    }
                }

                width: fit.columns * cellWidthFor(fit.picture)
                height: fit.visibleRows * cellHeightFor(fit.picture)

                GridView {
                    id: view

                    anchors.fill: parent
                    focus: true
                    clip: true
                    model: tabBox.model
                    currentIndex: tabBox.currentIndex
                    cellWidth: panel.cellWidthFor(panel.fit.picture)
                    cellHeight: panel.cellHeightFor(panel.fit.picture)
                    keyNavigationWraps: true
                    highlightMoveDuration: 0
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: MouseArea {
                        id: entry

                        required property int index
                        required property var model
                        readonly property bool current: GridView.isCurrentItem

                        width: view.cellWidth
                        height: view.cellHeight
                        focus: current
                        hoverEnabled: true

                        Accessible.name: model.caption
                        Accessible.role: Accessible.ListItem

                        onClicked: tabBox.model.activate(index)

                        // the chosen window: a frame in the accent colour
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 2
                            radius: 8
                            color: entry.current ? Qt.alpha(Kirigami.Theme.highlightColor, 0.20)
                                 : entry.containsMouse ? Qt.alpha(Kirigami.Theme.textColor, 0.08) : "transparent"
                            border.width: entry.current ? 2 : 0
                            border.color: Kirigami.Theme.highlightColor
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: panel.pad
                            spacing: Kirigami.Units.smallSpacing

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: panel.titleHeight
                                Layout.maximumHeight: panel.titleHeight
                                spacing: Kirigami.Units.smallSpacing

                                Kirigami.Icon {
                                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                                    source: entry.model.icon
                                }
                                PlasmaComponents3.Label {
                                    Layout.fillWidth: true
                                    text: entry.model.caption
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                    opacity: entry.model.minimized ? 0.7 : 1
                                }
                                PlasmaComponents3.ToolButton {
                                    id: closeButton
                                    Layout.preferredWidth: panel.titleHeight
                                    Layout.preferredHeight: panel.titleHeight
                                    // keeps its place, so the title does not jump when it shows
                                    opacity: entry.model.closeable && typeof tabBox.model.close !== "undefined"
                                             && (entry.containsMouse || closeButton.hovered) ? 1 : 0
                                    enabled: opacity > 0
                                    icon.name: "window-close-symbolic"
                                    onClicked: tabBox.model.close(entry.index)
                                }
                            }

                            // KWin.WindowThumbnail fits the window into its item and keeps its shape
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                KWin.WindowThumbnail {
                                    anchors.fill: parent
                                    wId: entry.model.windowId
                                    opacity: entry.model.minimized ? 0.6 : 1
                                }
                            }
                        }
                    }

                    onCurrentIndexChanged: tabBox.currentIndex = view.currentIndex
                }

                Kirigami.PlaceholderMessage {
                    anchors.centerIn: parent
                    width: parent.width - Kirigami.Units.largeSpacing * 2
                    icon.source: "edit-none"
                    text: i18ndc("kwin", "@info:placeholder no entries in the task switcher", "No open windows")
                    visible: view.count === 0
                }

                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Left) {
                        view.moveCurrentIndexLeft();
                    } else if (event.key === Qt.Key_Right) {
                        view.moveCurrentIndexRight();
                    } else if (event.key === Qt.Key_Up) {
                        view.moveCurrentIndexUp();
                    } else if (event.key === Qt.Key_Down) {
                        view.moveCurrentIndexDown();
                    } else {
                        return;
                    }
                    view.currentIndexChanged(view.currentIndex);
                }
            }

            onSceneGraphError: () => {
                // intentionally empty: otherwise QtQuick may end KWin with a fatal message on a graphics reset
            }
        }
    }
}
