// Stand-in for panel.sh look: no PulseAudio is touched.
import QtQuick
import QtQml.Models

Item {
    property var sink: ({})
    property int percent: 62
    property bool muted: false
    readonly property string icon: muted ? "audio-volume-muted" : percent > 66 ? "audio-volume-high" : percent > 33 ? "audio-volume-medium" : "audio-volume-low"
    readonly property alias sinks: sinkModel
    ListModel {
        id: sinkModel
        ListElement { Description: "Built-in speakers"; Default: true }
        ListElement { Description: "Test headphones"; Default: false }
        ListElement { Description: "HDMI output"; Default: false }
    }
    function setPercent(p) { percent = Math.max(0, Math.min(100, Math.round(p))); if (p > 0) muted = false; }
    function toggleMute() { muted = !muted; }
    function deviceIcon(o) { return "audio-card-symbolic"; }
}
