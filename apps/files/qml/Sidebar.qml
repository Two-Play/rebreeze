/*
    Navigation pane: Home, then KDE's places in groups
    (quick access, drives, network, trash). Files can be dropped onto a
    place; drives that are not mounted are mounted on click and can be
    ejected with the button that shows on hover.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui.Native
import ReBreeze.Ui

Item {
    id: side

    required property Item tab

    // the first place that is the folder shown (never two at once)
    readonly property int currentRow: {
        if (tab.isHome) return -1;
        for (let i = 0; i < list.count; ++i) {
            const idx = Places.index(i, 0);
            if (same(tab.url, Places.data(idx, Qt.UserRole + 101))) return i;
        }
        return -1;
    }
    function same(a, b) {
        const s = x => { x = x.toString(); return x.length > 1 && x.endsWith("/") ? x.substring(0, x.length - 1) : x; };
        return s(a) === s(b);
    }

    // the start page, always on top
    PlaceItem {
        id: homeItem
        anchors.top: parent.top
        anchors.topMargin: Kirigami.Units.smallSpacing * 2
        width: parent.width
        name: i18n("Home")
        iconName: "go-home"
        current: side.tab.isHome
        onClicked: Qt.callLater(() => side.tab.navigate("rebreeze:home"))
    }

    ListView {
        id: list
        anchors.fill: parent
        anchors.topMargin: homeItem.y + homeItem.height
        clip: true
        currentIndex: -1
        QQC2.ScrollBar.vertical: QQC2.ScrollBar { id: scrollBar }
        // the entries make room for the scroll bar instead of lying under it
        readonly property real itemWidth: width - (scrollBar.size < 1 ? scrollBar.width : 0)
        model: Places
        bottomMargin: Kirigami.Units.smallSpacing * 2
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: false

        section.property: "section"
        section.criteria: ViewSection.FullString
        section.delegate: Item {
            required property string section
            width: list.itemWidth
            height: label.text ? label.implicitHeight + Kirigami.Units.largeSpacing * 1.6 : Kirigami.Units.largeSpacing * 1.6
            Rectangle {
                visible: !label.text
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.largeSpacing * 2
                height: 1
                color: Style.separator
            }
            QQC2.Label {
                id: label
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.leftMargin: Kirigami.Units.largeSpacing * 1.5
                anchors.bottomMargin: Kirigami.Units.smallSpacing
                text: parent.section === "quick" ? i18n("Quick access")
                    : parent.section === "drives" ? i18n("Drives")
                    : parent.section === "locked" ? i18n("Not mounted")
                    : parent.section === "network" ? i18n("Network") : ""
                color: Style.subText
                font: Kirigami.Theme.smallFont
            }
        }

        delegate: PlaceItem {
            id: place
            required property int index
            required property string url
            required property string section
            required property bool ejectable
            required property bool mounted
            required property var model
            width: list.itemWidth
            name: model.name
            iconName: model.iconName
            placeUrl: url
            current: !side.tab.isHome && side.currentRow === index
            canEject: ejectable && mounted
            dimmed: !mounted
            onClicked: { const i = index; Qt.callLater(() => side.tab.openPlace(i)); }
            onMiddleClicked: side.tab.openInNewTab(url, true)
            onEjectClicked: Places.eject(index)
            onMenuRequested: pos => {
                placeMenu.placeUrl = url;
                const e = [
                    { id: "newTab", text: i18n("Open in new tab"), icon: "tab-new" },
                    { id: "newWindow", text: i18n("Open in new window"), icon: "window-new" },
                    { separator: true }];
                if (ejectable && mounted) e.push({ id: "eject", text: i18n("Eject"), icon: "media-eject" });
                if (section === "quick" || section === "network") e.push({ id: "unpin", text: i18n("Unpin from Quick access"), icon: "window-unpin" });
                e.push({ id: "properties", text: i18n("Properties"), icon: "document-properties", enabled: url.startsWith("file:") });
                placeMenu.popup(place, pos.x, pos.y, e);
            }
        }
    }

    // a real QMenu like Dolphin's
    NativeMenu {
        id: placeMenu
        translucent: Style.blur
        property string placeUrl
        onTriggered: id => {
            // the list may have changed while the menu was open: find the place again
            const row = Places.rowOfUrl(placeUrl);
            switch (id) {
            case "newTab": return side.tab.openInNewTab(placeUrl, false);
            case "newWindow": return Files.newWindow(placeUrl);
            case "eject": return row >= 0 ? Places.eject(row) : undefined;
            case "unpin": return row >= 0 ? Places.removePlace(row) : undefined;
            case "properties": return Files.properties([placeUrl]);
            }
        }
    }

    component PlaceItem: QQC2.AbstractButton {
        id: item
        property string name
        property string iconName
        property string placeUrl: ""
        property bool current: false
        property bool canEject: false
        property bool dimmed: false
        signal middleClicked()
        signal ejectClicked()
        signal menuRequested(point pos)

        implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.9)
        hoverEnabled: true
        Accessible.name: name
        Accessible.role: Accessible.Button
        // the menu key and Shift+F10 open the same menu as the right button
        Keys.onMenuPressed: menuRequested(Qt.point(width / 2, height / 2))
        Keys.onPressed: e => { if (e.key === Qt.Key_F10 && (e.modifiers & Qt.ShiftModifier)) { menuRequested(Qt.point(width / 2, height / 2)); e.accepted = true; } }

        TapHandler {
            acceptedButtons: Qt.MiddleButton
            onTapped: item.middleClicked()
        }
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: point => item.menuRequested(point.position)
        }
        DropArea {
            id: drop
            anchors.fill: parent
            enabled: item.placeUrl !== ""
            onEntered: d => { if (d.hasUrls) Files.dragOver(d.urls, item.placeUrl); }
            onExited: Files.dragEnd()
            onDropped: d => {
                Files.dragEnd();
                if (!d.hasUrls) return;
                Files.drop(d.urls, item.placeUrl, "");
                d.accept(Qt.CopyAction);
            }
        }
        // hovering with files opens the place after a moment
        Timer {
            running: drop.containsDrag && !item.current
            interval: 900
            onTriggered: item.clicked()
        }

        background: Item {
            NavHighlight {
                anchors.fill: parent
                anchors.leftMargin: Kirigami.Units.smallSpacing * 1.5
                anchors.rightMargin: Kirigami.Units.smallSpacing * 1.5
                anchors.topMargin: 1
                anchors.bottomMargin: 1
                // the file manager shows hover at once
                animated: false
                selected: item.current
                hovered: item.hovered
                focused: item.visualFocus
                highlight: drop.containsDrag ? Style.dropTarget : "transparent"
            }
        }
        contentItem: RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Icon {
                source: item.iconName
                opacity: item.dimmed ? 0.55 : 1
                Layout.leftMargin: Kirigami.Units.largeSpacing * 1.8
                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                Layout.preferredHeight: Kirigami.Units.iconSizes.small
            }
            QQC2.Label {
                text: item.name
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: item.dimmed ? Style.subText : Style.text
                Layout.fillWidth: true
            }
            QQC2.ToolButton {
                visible: item.canEject && (item.hovered || item.current || item.visualFocus || activeFocus)
                icon.name: "media-eject"
                icon.width: Kirigami.Units.iconSizes.small
                icon.height: Kirigami.Units.iconSizes.small
                implicitWidth: Kirigami.Units.gridUnit * 1.4
                implicitHeight: implicitWidth
                Layout.rightMargin: Kirigami.Units.largeSpacing
                onClicked: item.ejectClicked()
                Accessible.name: i18n("Eject")
                QQC2.ToolTip.text: i18n("Eject")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
        }
    }
}
