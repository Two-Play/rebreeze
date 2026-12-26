/*
    Picks a place on earth (Day and night page): a search over the cities
    of the time zone database (/usr/share/zoneinfo/zone.tab, which has the
    coordinates of each zone's main city) and a simple world map, drawn
    from those cities, where a click sets latitude and longitude.

    InputLocationPicker { latitude: …; longitude: …; onPicked: (lat, lon) => … }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

Card {
    id: picker

    property real latitude: 0
    property real longitude: 0
    signal picked(real latitude, real longitude)

    Layout.fillWidth: true
    padding: Kirigami.Units.largeSpacing

    // "+DDMM[SS]" or "+DDDMM[SS]" → degrees
    function degrees(s, width) {
        const sign = s[0] === "-" ? -1 : 1;
        const d = Number(s.substr(1, width)), m = Number(s.substr(1 + width, 2)), sec = Number(s.substr(3 + width, 2) || 0);
        return sign * (d + m / 60 + sec / 3600);
    }
    readonly property var cities: {
        const out = [];
        for (const line of String(Sys.readFile("/usr/share/zoneinfo/zone.tab") || "").split("\n")) {
            if (line === "" || line[0] === "#") continue;
            const f = line.split("\t");
            const m = (f[1] || "").match(/^([+-]\d+)([+-]\d+)$/);
            if (!m) continue;
            const zone = f[2] || "";
            out.push({
                country: f[0],
                name: zone.slice(zone.lastIndexOf("/") + 1).replace(/_/g, " "),
                lat: degrees(m[1], 2),
                lon: degrees(m[2], 3)
            });
        }
        return out;
    }
    function fold(s) {
        return String(s).normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();
    }
    function countryName(code) {
        const n = Qt.locale("und_" + code).nativeTerritoryName;
        return n || code;
    }
    readonly property var results: {
        const q = fold(search.text.trim());
        if (q.length < 2) return [];
        return cities.filter(c => fold(c.name).indexOf(q) >= 0 || fold(countryName(c.country)).indexOf(q) >= 0).slice(0, 8);
    }
    // the city closest to the chosen place
    readonly property var nearest: {
        let best = null, dist = Infinity;
        for (const c of cities) {
            const d = Math.pow(c.lat - latitude, 2) + Math.pow((c.lon - longitude) * Math.cos(latitude * Math.PI / 180), 2);
            if (d < dist) { dist = d; best = c; }
        }
        return best && dist < 4 ? best : null;
    }

    ColumnLayout {
        id: column
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        Kirigami.SearchField {
            id: search
            objectName: "citySearch"
            Layout.fillWidth: true
            placeholderText: i18n("Search a city or country")
        }
        Repeater {
            model: picker.results
            delegate: QQC2.ItemDelegate {
                required property var modelData
                Layout.fillWidth: true
                text: modelData.name + " · " + picker.countryName(modelData.country)
                onClicked: {
                    picker.picked(Math.round(modelData.lat * 100) / 100, Math.round(modelData.lon * 100) / 100);
                    search.text = "";
                }
            }
        }
        QQC2.Label {
            visible: search.text.trim().length >= 2 && picker.results.length === 0
            text: i18n("No city found. Click on the map instead.")
            color: Style.subText
        }

        // ---- the map: longitude left to right, latitude top to bottom ----
        Item {
            id: map
            objectName: "worldMap"
            Layout.fillWidth: true
            Layout.preferredHeight: width / 2
            function xOf(lon) { return (lon + 180) / 360 * width; }
            function yOf(lat) { return (90 - lat) / 180 * height; }
            Rectangle {
                anchors.fill: parent
                radius: Style.radius
                color: Style.chip
                border.color: Style.chipBorder
            }
            Canvas {
                id: canvas
                anchors.fill: parent
                onWidthChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    // lines every 30°, the equator a little stronger
                    ctx.strokeStyle = Style.chipBorder;
                    for (let lon = -150; lon < 180; lon += 30) {
                        ctx.lineWidth = 1;
                        ctx.beginPath(); ctx.moveTo(map.xOf(lon), 0); ctx.lineTo(map.xOf(lon), height); ctx.stroke();
                    }
                    for (let lat = -60; lat <= 60; lat += 30) {
                        ctx.lineWidth = lat === 0 ? 2 : 1;
                        ctx.beginPath(); ctx.moveTo(0, map.yOf(lat)); ctx.lineTo(width, map.yOf(lat)); ctx.stroke();
                    }
                    // the cities give the continents their shape
                    ctx.fillStyle = Style.subText;
                    for (const c of picker.cities) {
                        ctx.beginPath();
                        ctx.arc(map.xOf(c.lon), map.yOf(c.lat), 1.6, 0, 2 * Math.PI);
                        ctx.fill();
                    }
                }
            }
            // the chosen place
            Rectangle {
                x: map.xOf(picker.longitude) - width / 2
                y: map.yOf(picker.latitude) - height / 2
                width: 12; height: 12; radius: 6
                color: Style.accent
                border.color: "white"
                border.width: 2
            }
            HoverHandler { id: hover }
            QQC2.ToolTip {
                visible: hover.hovered
                text: i18n("%1°, %2°", (90 - hover.point.position.y / map.height * 180).toFixed(1), (hover.point.position.x / map.width * 360 - 180).toFixed(1))
            }
            TapHandler {
                onTapped: (point) => picker.picked(Math.round((90 - point.position.y / map.height * 180) * 100) / 100,
                                                   Math.round((point.position.x / map.width * 360 - 180) * 100) / 100)
            }
            Accessible.name: i18n("World map")
        }
        QQC2.Label {
            Layout.fillWidth: true
            color: Style.subText
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: picker.nearest ? i18n("Near %1 (%2)", picker.nearest.name, picker.countryName(picker.nearest.country))
                                 : i18n("Click on the map or search a city.")
        }
    }
}
