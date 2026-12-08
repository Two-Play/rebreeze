/*
    Address bar like the Explorer's: the path as clickable parts, starting
    at the place it lies in (Home, Documents, a drive …). The arrow after a
    part lists its subfolders. A click on the free space (or Ctrl+L) turns
    it into a text field for typing a path; Esc goes back.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui.Native
import ReBreeze.Ui

Rectangle {
    id: bar

    property string url
    property bool isHome
    property string title
    property string iconName
    property bool editing: false
    signal navigateRequested(url url)
    signal newTabRequested(url url)
    // a typed path: not there, a file, or fine
    signal invalid(string message)
    signal fileRequested(url url)
    signal accepted()

    implicitHeight: Look.barHeight
    radius: Style.radius
    color: Style.field
    border.color: editing ? Style.accent : Style.fieldBorder
    Behavior on border.color { ColorAnimation { duration: Style.fast } }

    function edit() {
        editing = true;
        field.text = isHome ? "" : Files.displayPath(url);
        field.forceActiveFocus();
        field.selectAll();
    }

    function stripSlash(s) {
        return s.length > 1 && s.endsWith("/") && !s.endsWith(":///") ? s.substring(0, s.length - 1) : s;
    }
    function nameOf(u) {
        const s = stripSlash(u);
        const i = s.lastIndexOf("/");
        let n = i >= 0 ? s.substring(i + 1) : s;
        try { n = decodeURIComponent(n); } catch (e) {}
        if (n === "") {
            const m = s.match(/^([a-z+.-]+):\/*([^\/]*)/i);
            n = m ? (m[2] || m[1]) : s;
        }
        return n;
    }
    // [{name, url, icon}] from the place down to the folder
    readonly property var parts: {
        if (isHome) return [{ name: i18n("Home"), url: "rebreeze:home", icon: "go-home" }];
        if (url.startsWith("filenamesearch:") || url.startsWith("recentlyused:")) return [{ name: title, url: url, icon: iconName }];
        const out = [];
        let u = url;
        for (let guard = 0; guard < 64 && u !== ""; ++guard) {
            const place = Places.placeFor(u);
            if (place.url !== undefined && stripSlash(place.url.toString()) === stripSlash(u)) {
                out.unshift({ name: place.name, url: u, icon: place.iconName });
                break;
            }
            out.unshift({ name: nameOf(u), url: u, icon: "" });
            u = Files.parentUrl(u).toString();
        }
        if (out.length && out[0].icon === "") out[0].icon = Files.iconForUrl(out[0].url);
        return out;
    }

    // free space: edit the path
    MouseArea {
        anchors.fill: parent
        visible: !bar.editing
        cursorShape: Qt.IBeamCursor
        onClicked: bar.edit()
    }

    Item {
        id: crumbArea
        visible: !bar.editing
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.smallSpacing
        anchors.rightMargin: Kirigami.Units.smallSpacing
        clip: true

        RowLayout {
            id: crumbs
            spacing: 0
            height: parent.height
            // too long: the start is cut off, the folder itself stays visible
            x: Math.min(0, crumbArea.width - implicitWidth)
            Behavior on x { NumberAnimation { duration: Style.fast; easing.type: Easing.OutCubic } }

            Kirigami.Icon {
                source: bar.parts.length ? bar.parts[0].icon : ""
                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                Layout.preferredHeight: Kirigami.Units.iconSizes.small
                Layout.leftMargin: Kirigami.Units.smallSpacing
                Layout.rightMargin: Kirigami.Units.smallSpacing
            }

            Repeater {
                model: bar.parts
                delegate: RowLayout {
                    id: part
                    required property var modelData
                    required property int index
                    readonly property bool last: index === bar.parts.length - 1
                    spacing: 0

                    Crumb {
                        text: part.modelData.name
                        bold: false
                        onClicked: bar.navigateRequested(part.modelData.url)
                        onMiddleClicked: bar.newTabRequested(part.modelData.url)
                        dropUrl: part.modelData.url
                    }
                    Crumb {
                        id: arrow
                        visible: !bar.isHome && part.modelData.url.startsWith("file:")
                        chevron: true
                        open: subMenu.opened
                        onClicked: {
                            const current = part.last ? "" : bar.parts[part.index + 1].url;
                            const folders = Files.subfolders(part.modelData.url, Files.showHidden);
                            const entries = folders.map(f => ({ id: f.url.toString(), text: f.name, icon: "folder",
                                                                bold: f.url.toString() === current }));
                            if (!entries.length) entries.push({ id: "", text: i18n("No subfolders"), enabled: false });
                            subMenu.toggle(arrow, 0, arrow.height, entries);
                        }
                        Accessible.name: i18n("Subfolders of %1", part.modelData.name)
                    }
                    // the subfolders, as a real QMenu like the other menus
                    NativeMenu {
                        id: subMenu
                        translucent: Style.blur
                        onTriggered: u => { if (u !== "") bar.navigateRequested(u); }
                    }
                }
            }
        }
    }

    QQC2.TextField {
        id: field
        visible: bar.editing
        anchors.fill: parent
        background: null
        leftPadding: Kirigami.Units.largeSpacing
        Accessible.name: i18n("Address")
        onAccepted: {
            const u = Files.urlFromText(text, bar.isHome ? Files.homeUrl : bar.url);
            // a wrong path stays in the field to be corrected, the view stays
            const error = u.toString() !== "" ? Files.pathError(u) : "";
            if (error !== "") {
                bar.invalid(error);
                return;
            }
            bar.editing = false;
            bar.accepted();
            if (u.toString() === "") return;
            if (Files.isFolder(u)) bar.navigateRequested(u);
            else bar.fileRequested(u);
        }
        Keys.onEscapePressed: bar.editing = false
        onActiveFocusChanged: if (!activeFocus) bar.editing = false
    }

    // a part of the path: text or an arrow
    component Crumb: QQC2.AbstractButton {
        id: crumb
        // a chevron instead of text: the menu of subfolders
        property bool chevron: false
        property bool open: false
        property bool bold: false
        property string dropUrl: ""
        signal middleClicked()
        implicitHeight: Look.barHeight - 6
        implicitWidth: chevron ? implicitHeight * 0.8 : label.implicitWidth + Kirigami.Units.largeSpacing
        hoverEnabled: true
        Layout.alignment: Qt.AlignVCenter
        Accessible.name: text
        background: Rectangle {
            radius: Style.radius - 2
            color: crumb.down ? Style.navSelected : crumb.hovered || drop.containsDrag ? Style.navHover : "transparent"
        }
        contentItem: Item {
            QQC2.Label {
                id: label
                visible: !crumb.chevron
                anchors.centerIn: parent
                text: crumb.text
            }
            Chevron {
                visible: crumb.chevron
                anchors.centerIn: parent
                direction: "right"
                open: crumb.open
                size: Kirigami.Units.iconSizes.small * 0.75
            }
        }
        TapHandler {
            acceptedButtons: Qt.MiddleButton
            onTapped: crumb.middleClicked()
        }
        // files can be dropped onto a part of the path
        DropArea {
            id: drop
            anchors.fill: parent
            enabled: crumb.dropUrl !== "" && crumb.dropUrl.startsWith("file:")
            onEntered: d => { if (d.hasUrls) Files.dragOver(d.urls, crumb.dropUrl); }
            onExited: Files.dragEnd()
            onDropped: d => {
                Files.dragEnd();
                if (d.hasUrls) {
                    Files.drop(d.urls, crumb.dropUrl, "");
                    d.accept(Qt.CopyAction);
                }
            }
        }
    }
}
