/*
    The pane on the right, with two tabs:

      Scene   light, background, floor (grid and shadow) and how the
              model is shown (shaded, wireframe, normals, UV check,
              textures)
      Info    the file, the numbers of the model and its animations

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.ModelViewer
import ReBreeze.Ui

Rectangle {
    id: pane
    objectName: "sidePane"
    // the 3D view (for the bounding box and the animations)
    property var view: null
    signal closeRequested()

    color: Style.surfaceBackground
    radius: Style.radiusLarge

    function number(n) { return Number(n).toLocaleString(Qt.locale(), "f", 0); }
    // a length with about four digits
    function length(x) {
        const digits = x >= 100 ? 0 : x >= 10 ? 1 : x >= 1 ? 2 : 3;
        return Number(x).toLocaleString(Qt.locale(), "f", digits);
    }
    function seconds(s) {
        return i18nc("length of an animation in seconds", "%1 s", Number(s).toLocaleString(Qt.locale(), "f", s < 10 ? 2 : 1));
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing
            PillTabs {
                objectName: "paneTabs"
                model: [{ value: "scene", text: i18n("Scene") }, { value: "info", text: i18n("Info") }]
                value: Viewer.pane
                onPicked: v => Viewer.pane = v
            }
            Item { Layout.fillWidth: true }
            BarButton {
                objectName: "closePane"
                icon.name: "window-close"
                text: i18n("Close the pane")
                onClicked: pane.closeRequested()
            }
        }

        QQC2.ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff

            Loader {
                width: scroll.availableWidth
                sourceComponent: Viewer.pane === "info" ? infoPage : scenePage
            }
        }
    }

    // ---- scene ---------------------------------------------------------------------
    Component {
        id: scenePage
        ColumnLayout {
            objectName: "scenePage"
            spacing: Kirigami.Units.smallSpacing * 2

            component Choice: PreviewTile {
                implicitHeight: Kirigami.Units.gridUnit * 4.6
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.smallSpacing * 2

                SectionLabel { text: i18n("Lighting"); first: true }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing * 2
                    Repeater {
                        model: [{ value: "studio", text: i18n("Studio"), top: "#f4f5f7", bottom: "#555a63", spot: "#ffffff" },
                                { value: "outdoor", text: i18n("Outdoor"), top: "#5d9be6", bottom: "#8f8a70", spot: "#fff1cc" },
                                { value: "neutral", text: i18n("Neutral"), top: "#b8b8b8", bottom: "#a4a4a4", spot: "#c4c4c4" }]
                        delegate: Choice {
                            required property var modelData
                            objectName: "light-" + modelData.value
                            name: modelData.text
                            current: Viewer.lighting === modelData.value
                            onClicked: Viewer.lighting = modelData.value
                            // a ball in that light
                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.min(parent.width, parent.height)
                                height: width
                                radius: width / 2
                                gradient: Gradient {
                                    GradientStop { position: 0; color: modelData.top }
                                    GradientStop { position: 1; color: modelData.bottom }
                                }
                                Rectangle {
                                    x: parent.width * 0.22; y: parent.height * 0.16
                                    width: parent.width * 0.28; height: width; radius: width / 2
                                    color: modelData.spot
                                    opacity: 0.8
                                }
                            }
                        }
                    }
                }

                SectionLabel { text: i18n("Background") }
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: Kirigami.Units.smallSpacing * 2
                    rowSpacing: Kirigami.Units.smallSpacing * 2
                    Repeater {
                        model: [{ value: "dark", text: i18n("Dark"), top: "#262626", bottom: "#1b1b1b" },
                                { value: "light", text: i18n("Light"), top: "#f3f3f3", bottom: "#e4e4e4" },
                                { value: "gradient", text: i18n("Gradient"), top: Style.dark ? "#3c434d" : "#f6f8fa", bottom: Style.dark ? "#121417" : "#bcc5cf" },
                                { value: "transparent", text: i18n("Window"), top: "transparent", bottom: "transparent" }]
                        delegate: Choice {
                            required property var modelData
                            objectName: "background-" + modelData.value
                            name: modelData.text
                            current: Viewer.background === modelData.value
                            onClicked: Viewer.background = modelData.value
                            implicitHeight: Kirigami.Units.gridUnit * 3.8
                            Rectangle {
                                anchors.fill: parent
                                radius: Style.radius
                                border.color: Style.cardBorder
                                gradient: Gradient {
                                    GradientStop { position: 0; color: modelData.top }
                                    GradientStop { position: 1; color: modelData.bottom }
                                }
                                // the window shows through: a checker
                                Grid {
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    visible: modelData.value === "transparent"
                                    clip: true
                                    columns: Math.ceil(width / 8)
                                    Repeater {
                                        model: Math.ceil(parent.width / 8) * Math.ceil(parent.height / 8)
                                        Rectangle {
                                            required property int index
                                            readonly property int cols: Math.ceil(parent.width / 8)
                                            width: 8; height: 8
                                            color: ((index % cols) + Math.floor(index / cols)) % 2 ? Style.alpha(Style.text, 0.12) : "transparent"
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                SectionLabel { text: i18n("Floor") }
                SwitchCard {
                    objectName: "gridCard"
                    Layout.fillWidth: true
                    iconName: "view-grid"
                    title: i18n("Grid")
                    isOn: Viewer.showGrid
                    onSwitched: on => Viewer.showGrid = on
                }
                SwitchCard {
                    objectName: "shadowCard"
                    Layout.fillWidth: true
                    iconName: "draw-halfcircle3"
                    title: i18n("Shadow")
                    isOn: Viewer.showShadow
                    onSwitched: on => Viewer.showShadow = on
                }

                SectionLabel { text: i18n("Display") }
                RadioCard {
                    objectName: "displayCard"
                    Layout.fillWidth: true
                    iconName: "view-visible"
                    title: i18n("Show the model")
                    model: pane.displayModes
                    value: Viewer.displayMode
                    onActivated: v => Viewer.displayMode = v
                }
                SwitchCard {
                    objectName: "texturesCard"
                    Layout.fillWidth: true
                    iconName: "texture"
                    title: i18n("Textures")
                    subtitle: i18n("The pictures on the surfaces")
                    enabled: Viewer.displayMode !== "uv"
                    isOn: Viewer.textures
                    onSwitched: on => Viewer.textures = on
                }
                Item { implicitHeight: Kirigami.Units.largeSpacing }
            }
        }
    }
    readonly property var displayModes: [
        { value: "shaded", text: i18n("Shaded"), subtitle: i18n("Lit, with its materials") },
        { value: "wireframe", text: i18n("Wireframe"), subtitle: i18n("Only the edges of the triangles") },
        { value: "shadedWireframe", text: i18n("Shaded with wireframe"), subtitle: i18n("The edges over the surface") },
        { value: "normals", text: i18n("Normals"), subtitle: i18n("The direction of each surface as a colour") },
        { value: "uv", text: i18n("UV check"), subtitle: i18n("A checker pattern shows how textures lie") }]

    // ---- info ---------------------------------------------------------------------------
    Component {
        id: infoPage
        ColumnLayout {
            objectName: "infoPage"
            spacing: Kirigami.Units.smallSpacing * 2

            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.smallSpacing * 2

                SectionLabel { text: i18n("File"); first: true }
                Card {
                    Layout.fillWidth: true
                    InfoRow { objectName: "info-name"; label: i18n("Name"); value: Viewer.fileName; labelWidth: Kirigami.Units.gridUnit * 5.5 }
                    InfoRow { objectName: "info-format"; label: i18n("Format"); value: Viewer.format; labelWidth: Kirigami.Units.gridUnit * 5.5 }
                    InfoRow { objectName: "info-size"; label: i18n("Size"); value: Viewer.fileSize; labelWidth: Kirigami.Units.gridUnit * 5.5 }
                    InfoRow { objectName: "info-modified"; label: i18n("Modified"); value: Viewer.modified; labelWidth: Kirigami.Units.gridUnit * 5.5 }
                }

                SectionLabel { text: i18n("Model") }
                Card {
                    Layout.fillWidth: true
                    id: modelCard
                    readonly property string waiting: Viewer.counting ? i18n("Counting…") : "–"
                    InfoRow { objectName: "info-vertices"; label: i18n("Vertices"); value: Viewer.hasStats ? pane.number(Viewer.vertices) : modelCard.waiting; labelWidth: Kirigami.Units.gridUnit * 5.5 }
                    InfoRow { objectName: "info-triangles"; label: i18n("Triangles"); value: Viewer.hasStats ? pane.number(Viewer.triangles) : modelCard.waiting; labelWidth: Kirigami.Units.gridUnit * 5.5 }
                    InfoRow { objectName: "info-meshes"; label: i18n("Meshes"); value: Viewer.hasStats ? pane.number(Viewer.meshes) : modelCard.waiting; labelWidth: Kirigami.Units.gridUnit * 5.5 }
                    InfoRow { objectName: "info-materials"; label: i18n("Materials"); value: Viewer.hasStats ? pane.number(Viewer.materials) : modelCard.waiting; labelWidth: Kirigami.Units.gridUnit * 5.5 }
                    InfoRow {
                        objectName: "info-bounds"
                        label: i18n("Size")
                        labelWidth: Kirigami.Units.gridUnit * 5.5
                        value: pane.view && pane.view.ready
                               ? i18nc("width × height × depth", "%1 × %2 × %3", pane.length(pane.view.modelSize.x), pane.length(pane.view.modelSize.y), pane.length(pane.view.modelSize.z))
                               : "–"
                    }
                }

                SectionLabel { text: i18n("Animations") }
                Card {
                    objectName: "animationsCard"
                    Layout.fillWidth: true
                    QQC2.Label {
                        visible: Viewer.animations.length === 0
                        text: Viewer.counting ? i18n("Counting…") : i18n("This model has no animations.")
                        color: Style.subText
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                    Repeater {
                        model: Viewer.animations
                        delegate: InfoRow {
                            required property var modelData
                            required property int index
                            objectName: "info-animation-" + index
                            label: modelData.name
                            value: pane.seconds(modelData.seconds)
                            labelWidth: Kirigami.Units.gridUnit * 8
                        }
                    }
                }
                Item { implicitHeight: Kirigami.Units.largeSpacing }
            }
        }
    }
}
