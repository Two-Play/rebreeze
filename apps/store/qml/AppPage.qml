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
import ReBreeze.Ui.Native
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
    readonly property int chosenIndex: info.installed ? info.installedOffer : source.currentIndex
    readonly property var chosen: offers[chosenIndex] || ({})

    // permissions and sizes come a moment later
    property var details: ({})
    property bool detailsLoading: false
    function askDetails() {
        if (!appId || chosenIndex < 0 || offers.length === 0) return;
        details = {};
        detailsLoading = true;
        Store.requestDetails(appId, chosenIndex);
    }
    onChosenIndexChanged: askDetails()
    Component.onCompleted: askDetails()
    Connections {
        target: Store
        function onDetailsReady(id, offer, d) {
            if (id !== page.appId || offer !== page.chosenIndex) return;
            page.details = d;
            page.detailsLoading = false;
        }
    }
    function scrollTo(item) {
        const flick = page.contentItem;
        flick.contentY = Math.max(0, Math.min(item.mapToItem(flick.contentItem, 0, 0).y - Kirigami.Units.gridUnit, flick.contentHeight - flick.height));
    }
    readonly property int sandbox: details.sandbox !== undefined ? details.sandbox : -1

    // a fact below the header: big value, small label, may lead further.
    // The tiles slide in one after another; a value that is still being
    // looked up shows a soft pulsing bar and fades in once it is there.
    component Fact: QQC2.AbstractButton {
        id: fact
        property string iconName
        property color tint: Style.text
        property string value
        property string label
        property bool link: false
        property bool loading: false
        property int order: 0
        hoverEnabled: link
        implicitWidth: Kirigami.Units.gridUnit * 7
        implicitHeight: Kirigami.Units.gridUnit * 4.2
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        padding: Kirigami.Units.largeSpacing

        // coming in
        opacity: 0
        transform: Translate { id: rise; y: Kirigami.Units.gridUnit * 0.8 }
        SequentialAnimation {
            id: enter
            PauseAnimation { duration: fact.order * 55 }
            ParallelAnimation {
                NumberAnimation { target: fact; property: "opacity"; to: 1; duration: Style.animDuration * 1.4; easing.type: Easing.OutCubic }
                NumberAnimation { target: rise; property: "y"; to: 0; duration: Style.animDuration * 1.4; easing.type: Easing.OutCubic }
            }
        }
        Component.onCompleted: enter.start()

        // part of one strip: no box of its own, a thin line to the one before
        background: Rectangle {
            radius: Style.radius
            color: fact.link && fact.down ? Style.cardPressed : fact.link && fact.hovered ? Style.cardHover : "transparent"
            Behavior on color { ColorAnimation { duration: Style.animDuration / 2 } }
            Rectangle {
                visible: fact.order > 0
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: parent.height * 0.55
                color: Style.separator
            }
        }
        contentItem: Item {
            implicitHeight: column.implicitHeight
            ColumnLayout {
                id: column
                anchors.centerIn: parent
                width: parent.width
                spacing: 2
                Item {
                    Layout.fillWidth: true
                    implicitHeight: valueRow.implicitHeight
                    // the value, once known
                    RowLayout {
                        id: valueRow
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Kirigami.Units.smallSpacing
                        opacity: fact.loading ? 0 : 1
                        transform: Translate { y: fact.loading ? Kirigami.Units.smallSpacing * 2 : 0
                            Behavior on y { NumberAnimation { duration: Style.animDuration * 1.4; easing.type: Easing.OutCubic } } }
                        Behavior on opacity { NumberAnimation { duration: Style.animDuration * 1.4; easing.type: Easing.OutCubic } }
                        Kirigami.Icon {
                            visible: fact.iconName !== ""
                            source: fact.iconName
                            color: fact.tint
                            // tinted only when single-coloured (a colourful one would be a square)
                            isMask: Icons.monochrome(fact.iconName)
                            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                        }
                        QQC2.Label {
                            text: fact.value
                            color: fact.tint
                            font.weight: Font.DemiBold
                            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.15
                            elide: Text.ElideRight
                            Layout.maximumWidth: fact.availableWidth - Kirigami.Units.iconSizes.smallMedium - Kirigami.Units.smallSpacing
                            Behavior on color { ColorAnimation { duration: Style.animDuration * 1.4 } }
                        }
                    }
                    // still looking
                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(parent.width * 0.7, Kirigami.Units.gridUnit * 5)
                        height: Kirigami.Units.gridUnit * 0.7
                        radius: height / 2
                        color: Style.track
                        opacity: fact.loading ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: Style.animDuration } }
                        SequentialAnimation on color {
                            running: fact.loading
                            loops: Animation.Infinite
                            ColorAnimation { to: Style.alpha(Style.text, 0.16); duration: 650; easing.type: Easing.InOutSine }
                            ColorAnimation { to: Style.track; duration: 650; easing.type: Easing.InOutSine }
                        }
                    }
                }
                QQC2.Label {
                    text: fact.label
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }
    }

    QQC2.ToolButton {
        text: i18n("Back")
        icon.name: "go-previous"
        Layout.topMargin: Kirigami.Units.largeSpacing
        Layout.leftMargin: -Kirigami.Units.smallSpacing
        onClicked: page.back()
    }

    // ---- header ----------------------------------------------------------
    // once the header has scrolled away: back, the app and its button stay
    // at the top
    PinnedHeader {
        objectName: "pinnedHeader"
        view: page
        leftMargin: page.columnX
        contentWidth: page.columnWidth
        shown: page.contentItem.contentY > appHeader.y + appHeader.height - Kirigami.Units.gridUnit * 2
        QQC2.ToolButton {
            icon.name: "go-previous"
            display: QQC2.AbstractButton.IconOnly
            text: i18n("Back")
            onClicked: page.back()
            QQC2.ToolTip.text: text
            QQC2.ToolTip.visible: hovered
        }
        Kirigami.Icon {
            source: page.info.icon || "application-x-executable"
            fallback: "application-x-executable"
            Layout.preferredWidth: Kirigami.Units.iconSizes.medium
            Layout.preferredHeight: Kirigami.Units.iconSizes.medium
        }
        Kirigami.Heading {
            text: page.info.name || ""
            level: 2
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            Layout.fillWidth: true
            Accessible.ignored: true
        }
        ActionButton {
            appId: page.appId
            installed: page.info.installed === true
            offer: source.currentIndex
            onRemoveRequested: page.removeRequested()
        }
    }
    RowLayout {
        id: appHeader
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
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                Layout.fillWidth: true
                QQC2.Label {
                    visible: text !== ""
                    text: page.info.developer || ""
                    color: Style.accent
                    elide: Text.ElideRight
                    Layout.maximumWidth: Kirigami.Units.gridUnit * 16
                }
                Kirigami.Icon {
                    visible: page.info.verified === true
                    source: "checkmark"
                    isMask: true
                    color: Style.accent
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    QQC2.ToolTip.visible: verifiedHover.hovered
                    QQC2.ToolTip.text: i18n("The developer has confirmed this app on Flathub")
                    HoverHandler { id: verifiedHover }
                }
                QQC2.Label {
                    visible: page.info.verified === true
                    text: i18n("Verified")
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                }
                QQC2.Label {
                    visible: (page.info.projectGroup || "") !== ""
                    text: "· " + i18n("Part of %1", page.info.projectGroup || "")
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                }
                Item { Layout.fillWidth: true }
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


    // ---- facts at a glance -----------------------------------------------
    Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.gridUnit
        implicitHeight: facts.implicitHeight + Kirigami.Units.smallSpacing * 2
        radius: Style.radius
        color: Style.card
        border.color: Style.cardBorder
        RowLayout {
            id: facts
            objectName: "facts"
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing
            spacing: 0
            Fact {
                objectName: "factSize"
                order: 0
                loading: page.detailsLoading
                iconName: "download"
                value: (page.info.installed ? page.details.installedSize : page.details.downloadSize) || page.details.installedSize || i18n("Unknown")
                label: page.info.installed ? i18n("Installed size") : i18n("Download")
            }
            Fact {
                objectName: "factSafety"
                order: 1
                loading: page.detailsLoading
                link: true
                iconName: page.sandbox === 0 ? "security-high" : page.sandbox === 1 ? "security-medium" : page.sandbox === 2 ? "security-low" : ""
                tint: page.sandbox === 0 ? Style.positive : page.sandbox === 1 ? Style.neutral : page.sandbox === 2 ? Style.negative : Style.text
                value: page.sandbox === 0 ? i18n("Sandboxed")
                    : page.sandbox === 1 ? i18n("Some access")
                    : page.sandbox === 2 ? i18n("Wide access") : i18n("Unknown")
                label: i18n("Permissions")
                onClicked: page.scrollTo(permissionsLabel)
            }
            Fact {
                order: 2
                iconName: "im-user"
                value: page.info.age === undefined || page.info.age < 0 ? i18n("Not rated")
                    : i18n("%1+", Math.max(0, page.info.age < 3 ? 0 : page.info.age))
                label: i18n("Age rating")
                link: (page.info.ratingNotes || []).length > 0
                QQC2.ToolTip.visible: link && hovered
                QQC2.ToolTip.text: (page.info.ratingNotes || []).join("\n")
            }
            Fact {
                order: 3
                iconName: page.info.freeLicense ? "license" : "emblem-locked"
                value: (page.info.license || "") === "" ? i18n("Unknown") : page.info.freeLicense ? i18n("Free") : i18n("Proprietary")
                label: i18n("Licence")
            }
            Fact {
                order: 4
                visible: (page.info.languages || 0) > 0
                iconName: "globe"
                value: page.info.localized ? i18n("Translated") : i18n("English")
                label: i18np("%1 language", "%1 languages", page.info.languages || 0)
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

    // ---- what is new -----------------------------------------------------
    readonly property var releases: page.info.releases || []
    SectionLabel {
        visible: page.releases.length > 0
        text: i18n("What's new")
    }
    Card {
        id: newsCard
        objectName: "releases"
        visible: page.releases.length > 0
        property bool history: false
        Repeater {
            model: newsCard.history ? page.releases : page.releases.slice(0, 1)
            delegate: ColumnLayout {
                required property var modelData
                required property int index
                spacing: Kirigami.Units.smallSpacing
                Layout.fillWidth: true
                Layout.topMargin: index > 0 ? Kirigami.Units.largeSpacing : 0
                Rectangle {
                    visible: index > 0
                    color: Style.separator
                    implicitHeight: 1
                    Layout.fillWidth: true
                    Layout.bottomMargin: Kirigami.Units.largeSpacing
                }
                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: i18n("Version %1", modelData.version)
                        font.weight: Font.DemiBold
                    }
                    QQC2.Label {
                        visible: !!modelData.date
                        text: modelData.date ? Qt.formatDate(modelData.date, Qt.locale().dateFormat(Locale.LongFormat)) : ""
                        color: Style.subText
                    }
                    Item { Layout.fillWidth: true }
                    QQC2.ToolButton {
                        visible: (modelData.url || "") !== ""
                        text: i18n("Release notes")
                        icon.name: "internet-services"
                        display: QQC2.AbstractButton.TextBesideIcon
                        onClicked: Qt.openUrlExternally(modelData.url)
                    }
                }
                QQC2.Label {
                    text: modelData.description || i18n("No details for this version.")
                    color: modelData.description ? Style.text : Style.subText
                    textFormat: Text.RichText
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                    onLinkActivated: link => Qt.openUrlExternally(link)
                }
            }
        }
        QQC2.Button {
            visible: page.releases.length > 1
            text: newsCard.history ? i18n("Show less") : i18n("Version history")
            flat: true
            onClicked: newsCard.history = !newsCard.history
        }
    }

    // ---- permissions -----------------------------------------------------
    SectionLabel {
        id: permissionsLabel
        text: i18n("Permissions")
    }
    Card {
        objectName: "permissions"
        spacing: 0
        verticalPadding: Kirigami.Units.smallSpacing
        // while looking: three soft pulsing rows in the shape of the real ones
        Repeater {
            model: page.detailsLoading ? 3 : 0
            delegate: RowLayout {
                required property int index
                spacing: Kirigami.Units.largeSpacing
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing * 1.5
                Layout.bottomMargin: Kirigami.Units.smallSpacing * 1.5
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.45; duration: 650; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 650; easing.type: Easing.InOutSine }
                }
                Rectangle {
                    color: Style.track
                    radius: Style.radiusSmall
                    Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                }
                ColumnLayout {
                    spacing: Kirigami.Units.smallSpacing
                    Rectangle {
                        color: Style.track
                        radius: height / 2
                        Layout.preferredWidth: Kirigami.Units.gridUnit * (7 - index * 1.5)
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 0.6
                    }
                    Rectangle {
                        color: Style.track
                        radius: height / 2
                        Layout.preferredWidth: Kirigami.Units.gridUnit * (14 - index * 2)
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 0.45
                    }
                }
            }
        }
        Repeater {
            model: page.detailsLoading ? [] : (page.details.permissions || [])
            delegate: RowLayout {
                id: permRow
                required property var modelData
                required property int index
                spacing: Kirigami.Units.largeSpacing
                Layout.fillWidth: true
                // one after another
                opacity: 0
                transform: Translate { id: permShift; x: Kirigami.Units.gridUnit * 0.6 }
                SequentialAnimation {
                    running: true
                    PauseAnimation { duration: permRow.index * 45 }
                    ParallelAnimation {
                        NumberAnimation { target: permRow; property: "opacity"; to: 1; duration: Style.animDuration * 1.3; easing.type: Easing.OutCubic }
                        NumberAnimation { target: permShift; property: "x"; to: 0; duration: Style.animDuration * 1.3; easing.type: Easing.OutCubic }
                    }
                }
                Layout.topMargin: Kirigami.Units.smallSpacing * 1.5
                Layout.bottomMargin: Kirigami.Units.smallSpacing * 1.5
                Kirigami.Icon {
                    source: modelData.icon
                    isMask: Icons.monochrome(modelData.icon)
                    color: modelData.level === 2 ? Style.negative : modelData.level === 1 ? Style.neutral : Style.text
                    Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                }
                ColumnLayout {
                    spacing: 1
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: modelData.title
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                    }
                    QQC2.Label {
                        visible: text !== ""
                        text: modelData.detail || ""
                        color: Style.subText
                        font: Kirigami.Theme.smallFont
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                }
            }
        }
        QQC2.Label {
            visible: !page.detailsLoading && (page.details.permissions || []).length === 0
            text: i18n("The permissions could not be read.")
            color: Style.subText
            Layout.topMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
    }

    // ---- links -----------------------------------------------------------
    readonly property var links: page.info.links || []
    SectionLabel {
        visible: page.links.length > 0
        text: i18n("Links")
    }
    Card {
        objectName: "links"
        visible: page.links.length > 0
        verticalPadding: Kirigami.Units.largeSpacing
        Flow {
            spacing: Kirigami.Units.smallSpacing
            Layout.fillWidth: true
            Repeater {
                model: page.links
                delegate: QQC2.ToolButton {
                    required property var modelData
                    text: modelData.name
                    icon.name: modelData.icon
                    display: QQC2.AbstractButton.TextBesideIcon
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.text: modelData.url
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                    onClicked: Qt.openUrlExternally(modelData.url)
                }
            }
        }
    }

    // ---- facts -----------------------------------------------------------
    SectionLabel { text: i18n("Information") }
    Card {
        objectName: "information"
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
            value: (page.info.developer || "") + (page.info.verified ? " · " + i18n("Verified") : "")
        }
        InfoRow {
            visible: (page.info.projectGroup || "") !== ""
            label: i18n("Project")
            value: page.info.projectGroup || ""
        }
        InfoRow {
            visible: (page.info.license || "") !== ""
            label: i18n("Licence")
            value: (page.info.license || "").replace(/LicenseRef-proprietary[^ ]*/g, i18n("Proprietary"))
                + (page.info.freeLicense ? " · " + i18n("Free software") : "")
        }
        InfoRow {
            visible: page.info.released !== undefined && page.info.released !== null
            label: i18n("Released")
            value: page.info.released ? Qt.formatDate(page.info.released, Qt.locale().dateFormat(Locale.LongFormat)) : ""
        }
        InfoRow {
            visible: !!page.details.downloadSize
            label: i18n("Download")
            value: page.details.downloadSize || ""
        }
        InfoRow {
            visible: !!page.details.installedSize
            label: i18n("Installed size")
            value: page.details.installedSize || ""
        }
        InfoRow {
            visible: (page.info.languages || 0) > 0
            label: i18n("Languages")
            value: i18np("%1 language", "%1 languages", page.info.languages || 0)
                + " · " + (page.info.localized ? i18n("also in your language") : i18n("not in your language"))
        }
        InfoRow {
            visible: page.info.age !== undefined && page.info.age >= 0
            label: i18n("Age rating")
            value: (page.info.age < 3 ? i18n("All ages") : i18n("From %1 years", page.info.age))
                + ((page.info.ratingNotes || []).length > 0 ? " · " + page.info.ratingNotes.join(", ") : "")
        }
        InfoRow {
            visible: (page.info.categories || []).length > 0
            label: i18n("Category")
            Flow {
                spacing: Kirigami.Units.smallSpacing
                Layout.fillWidth: true
                Repeater {
                    model: (page.info.categories || []).map(c => ({ id: c, sub: "", name: Store.categories().find(x => x.id === c)?.name ?? c }))
                        .concat((page.info.subcategories || []).map(c => ({ id: c.category, sub: c.id, name: c.name })))
                    delegate: QQC2.Button {
                        required property var modelData
                        text: modelData.name
                        flat: false
                        font: Kirigami.Theme.smallFont
                        onClicked: page.openCategory(modelData.id + (modelData.sub ? "/" + modelData.sub : ""))
                    }
                }
            }
        }
        InfoRow {
            label: i18n("App ID")
            value: page.info.id || ""
        }
        InfoRow {
            visible: page.chosen.kind === "package"
            label: i18n("Package")
            value: page.chosen.ref || ""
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
