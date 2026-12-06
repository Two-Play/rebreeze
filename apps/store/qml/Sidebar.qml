/*
    Navigation: the store with its search, the pages, the categories and
    at the bottom what is being installed or updated right now.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui
import ReBreeze.Store

ColumnLayout {
    id: side

    // "home", "installed", "updates" or "cat:<id>"
    property string current: ""
    property alias searchField: search
    signal navigate(string id)
    signal searchChanged(string text)

    spacing: Kirigami.Units.smallSpacing

    SidebarHeader {
        title: i18n("Store")
        subtitle: Store.loading ? i18n("Reading the catalogue…") : i18np("%1 app", "%1 apps", Store.appCount)
        iconName: "plasmadiscover"
    }

    SearchField {
        id: search
        objectName: "search"
        placeholderText: i18n("Search apps")
        enabled: !Store.loading
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        Layout.bottomMargin: Kirigami.Units.largeSpacing
        onTextChanged: side.searchChanged(text)
    }

    NavItem {
        text: i18n("Home")
        iconName: "go-home"
        selected: side.current === "home"
        onClicked: side.navigate("home")
    }
    NavItem {
        text: i18n("Installed")
        iconName: "view-list-details"
        selected: side.current === "installed"
        onClicked: side.navigate("installed")
    }
    NavItem {
        objectName: "nav-updates"
        text: i18n("Updates")
        iconName: "update-none"
        selected: side.current === "updates"
        onClicked: side.navigate("updates")
        // how many are waiting
        Rectangle {
            visible: Store.updates.length > 0
            implicitWidth: Math.max(height, badge.implicitWidth + Kirigami.Units.smallSpacing * 2)
            implicitHeight: badge.implicitHeight + 2
            radius: height / 2
            color: Style.accent
            QQC2.Label {
                id: badge
                anchors.centerIn: parent
                text: Store.updates.length
                color: Kirigami.Theme.highlightedTextColor
                font: Kirigami.Theme.smallFont
            }
        }
    }

    QQC2.Label {
        text: i18n("Categories")
        color: Style.subText
        font: Kirigami.Theme.smallFont
        Layout.leftMargin: Kirigami.Units.largeSpacing * 1.5
        Layout.topMargin: Kirigami.Units.largeSpacing
    }
    // the categories scroll when the window is low
    QQC2.ScrollView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: availableWidth
        QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff
        ColumnLayout {
            width: parent.width
            spacing: Kirigami.Units.smallSpacing
            NavItem {
                objectName: "allApps"
                text: i18n("All apps")
                iconName: "view-app-grid"
                selected: side.current === "cat:all"
                onClicked: side.navigate("cat:all")
            }
            Repeater {
                model: Store.categories()
                delegate: NavItem {
                    required property var modelData
                    text: modelData.name
                    iconName: modelData.icon
                    maskIcon: false
                    selected: side.current === "cat:" + modelData.id
                    onClicked: side.navigate("cat:" + modelData.id)
                }
            }
        }
    }

    // ---- what is being done --------------------------------------------
    // kept in a ListModel that is updated in place: a running job keeps
    // its row (and its bar) instead of being built anew on every step
    ListModel { id: jobModel }
    // at most this many rows; the rest waits as one line ("+ 4 more")
    readonly property int maxJobRows: 3
    property int moreJobs: 0
    function syncJobs() {
        const jobs = Store.jobs.slice(0, maxJobRows);
        moreJobs = Math.max(0, Store.jobs.length - maxJobRows);
        // drop the ones that are done
        for (let i = jobModel.count - 1; i >= 0; --i) {
            const key = jobModel.get(i).key;
            if (!jobs.some(j => j.appId + "|" + j.action === key)) jobModel.remove(i);
        }
        jobs.forEach((j, i) => {
            const row = { key: j.appId + "|" + j.action, title: j.title, icon: j.icon, progress: j.progress, status: j.status, running: j.running };
            let at = -1;
            for (let k = 0; k < jobModel.count; ++k) if (jobModel.get(k).key === row.key) { at = k; break; }
            if (at < 0) jobModel.insert(Math.min(i, jobModel.count), row);
            else {
                if (at !== i && i < jobModel.count) jobModel.move(at, i, 1);
                jobModel.set(i, row);
            }
        });
    }
    Connections {
        target: Store
        function onJobsChanged() { side.syncJobs(); }
    }
    Component.onCompleted: syncJobs()

    Repeater {
        model: jobModel
        delegate: ColumnLayout {
            id: job
            required property string title
            required property string icon
            required property int progress
            required property string status
            required property bool running
            spacing: 3
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing
            // slides in from below
            opacity: 0
            Component.onCompleted: opacity = 1
            Behavior on opacity { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
            RowLayout {
                spacing: Kirigami.Units.smallSpacing * 2
                Kirigami.Icon {
                    source: job.icon
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                QQC2.Label {
                    text: job.title
                    elide: Text.ElideRight
                    font: Kirigami.Theme.smallFont
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    visible: job.progress >= 0
                    text: i18nc("percent", "%1 %", job.progress)
                    color: Style.subText
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                    font.features: { "tnum": 1 }
                }
            }
            UsageBar {
                value: job.progress >= 0 ? job.progress / 100 : 0
                indeterminate: job.progress < 0
                warnAt: 2
                visible: job.running
                duration: Style.animDuration * 2
            }
            QQC2.Label {
                text: job.status
                color: Style.subText
                font: Kirigami.Theme.smallFont
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }
    QQC2.Label {
        objectName: "moreJobs"
        visible: side.moreJobs > 0
        text: i18np("+ %1 more waiting", "+ %1 more waiting", side.moreJobs)
        color: Style.subText
        font: Kirigami.Theme.smallFont
        Layout.leftMargin: Kirigami.Units.largeSpacing
    }
    Item { implicitHeight: Kirigami.Units.largeSpacing }
}
