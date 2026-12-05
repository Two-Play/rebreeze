/*
    Weather widget for the lock view (like the Windows 11 lock screen).
    Data from Open-Meteo (no account, no key). The location is a city name
    from theme.conf (weatherLocation); empty = widget stays hidden and
    nothing is requested.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Effects

Item {
    id: weather

    property string location: ""
    property string fontFamily: "Inter"
    property real ui: 1

    property real lat: NaN
    property real lon: NaN
    property string place: ""
    property real temperature: NaN
    property int code: -1
    readonly property bool ready: !isNaN(temperature) && code >= 0

    implicitWidth: row.implicitWidth + 28 * ui
    implicitHeight: 44 * ui
    visible: location !== "" && ready

    function get(url, done) {
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (xhr.status !== 200) { retry.start(); return; }
            try { done(JSON.parse(xhr.responseText)); } catch (e) { retry.start(); }
        };
        xhr.open("GET", url);
        xhr.send();
    }
    function refresh() {
        if (location === "") return;
        if (isNaN(lat)) {
            get("https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(location), data => {
                if (!data.results || data.results.length === 0) return;
                lat = data.results[0].latitude;
                lon = data.results[0].longitude;
                place = data.results[0].name;
                refresh();
            });
            return;
        }
        get("https://api.open-meteo.com/v1/forecast?current=temperature_2m,weather_code&timezone=auto"
            + "&latitude=" + lat + "&longitude=" + lon, data => {
            temperature = data.current.temperature_2m;
            code = data.current.weather_code;
        });
    }
    // The network is often not up yet when the greeter starts
    Timer { id: retry; interval: 20000; onTriggered: weather.refresh() }
    Timer { interval: 15 * 60 * 1000; repeat: true; running: weather.location !== ""; onTriggered: weather.refresh() }
    Timer { interval: 1500; running: weather.location !== ""; onTriggered: weather.refresh() }

    // WMO weather codes → icon and short text
    readonly property var kind: {
        const c = code;
        if (c === 0) return ["sun", "Clear"];
        if (c <= 2) return ["cloud-sun", "Partly cloudy"];
        if (c === 3) return ["cloud", "Cloudy"];
        if (c === 45 || c === 48) return ["fog", "Fog"];
        if ((c >= 51 && c <= 67) || (c >= 80 && c <= 82)) return ["rain", "Rain"];
        if ((c >= 71 && c <= 77) || c === 85 || c === 86) return ["snow", "Snow"];
        if (c >= 95) return ["storm", "Thunderstorm"];
        return ["cloud", ""];
    }

    Rectangle {
        anchors.fill: parent
        radius: 14 * weather.ui
        color: Qt.rgba(0.08, 0.085, 0.1, 0.45)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.1)
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 10 * weather.ui
        Image {
            anchors.verticalCenter: parent.verticalCenter
            width: 22 * weather.ui
            height: width
            sourceSize: Qt.size(width * 2, height * 2)
            source: "../icons/weather-" + weather.kind[0] + ".svg"
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(weather.temperature) + "°"
            color: "#f4f4f5"
            font.family: weather.fontFamily
            font.pixelSize: 17 * weather.ui
            font.weight: Font.DemiBold
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: [weather.kind[1], weather.place].filter(s => s !== "").join(" · ")
            color: "#c8c9ce"
            font.family: weather.fontFamily
            font.pixelSize: 14 * weather.ui
        }
    }
}
