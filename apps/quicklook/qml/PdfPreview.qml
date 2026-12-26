/*
    A PDF: its pages one below the other, fitted to the window's width,
    to scroll through; Page Up and Page Down turn pages. Only the pages
    in sight are drawn. The window takes
    the shape of the first page.

    QtQuick.Pdf is only needed when this is shown; without it the window
    shows the facts of the file instead.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Pdf
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

Item {
    id: root

    required property var info
    readonly property alias document: doc
    readonly property bool failed: doc.status === PdfDocument.Error
    readonly property bool ready: doc.status === PdfDocument.Ready
    readonly property int pages: ready ? doc.pageCount : 0
    readonly property int currentPage: view.currentPage
    // the first page at a comfortable size
    readonly property size pageSize: ready ? doc.pagePointSize(0) : Qt.size(0, 0)
    readonly property size preferred: pageSize.width > 0 ? Qt.size(pageSize.width * 1.3 + Kirigami.Units.gridUnit * 2, pageSize.height * 1.3 + Kirigami.Units.gridUnit * 2)
                                                         : Qt.size(Kirigami.Units.gridUnit * 34, Kirigami.Units.gridUnit * 40)
    readonly property string detail: pages > 0 ? i18np("1 page", "%1 pages", pages) : ""

    function page(step) {
        view.goToPage(Math.max(0, Math.min(pages - 1, view.currentPage + step)));
    }

    PdfDocument {
        id: doc
        source: root.info.url
    }
    // the pages one below the other, as wide as the window allows
    ListView {
        id: view
        objectName: "pages"
        anchors.fill: parent
        visible: root.ready
        model: root.pages
        spacing: Kirigami.Units.largeSpacing
        topMargin: Kirigami.Units.largeSpacing
        bottomMargin: Kirigami.Units.gridUnit * 2.5
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        cacheBuffer: height
        readonly property real pageWidth: Math.max(1, width - Kirigami.Units.gridUnit * 2)
        // the page in the middle of the view
        readonly property int currentPage: Math.max(0, indexAt(width / 2, contentY + height / 2))
        function goToPage(page) { positionViewAtIndex(page, ListView.Beginning) }
        QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
        delegate: Item {
            id: pageItem
            required property int index
            readonly property size points: doc.pagePointSize(index)
            width: ListView.view.width
            height: Math.round(ListView.view.pageWidth * points.height / Math.max(1, points.width))
            Rectangle {
                anchors.centerIn: page
                width: page.width + 2
                height: page.height + 2
                color: Style.cardBorder
            }
            PdfPageImage {
                id: page
                anchors.centerIn: parent
                width: pageItem.ListView.view.pageWidth
                height: pageItem.height
                document: doc
                currentFrame: pageItem.index
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                sourceSize.width: width * Screen.devicePixelRatio
                // white paper under pages without a background
                Rectangle { anchors.fill: parent; color: "white"; z: -1 }
            }
        }
    }
    QQC2.BusyIndicator {
        anchors.centerIn: parent
        running: doc.status === PdfDocument.Loading
        visible: running
    }

    // where one is
    Rectangle {
        objectName: "pageChip"
        visible: root.pages > 1
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Kirigami.Units.largeSpacing
        width: pageLabel.implicitWidth + Kirigami.Units.largeSpacing * 2
        height: pageLabel.implicitHeight + Kirigami.Units.smallSpacing * 2
        radius: height / 2
        color: Style.raised
        border.color: Style.cardBorder
        QQC2.Label {
            id: pageLabel
            anchors.centerIn: parent
            text: i18nc("page 2 of 5", "Page %1 of %2", root.currentPage + 1, root.pages)
            font.pointSize: Kirigami.Theme.smallFont.pointSize
        }
    }
}
