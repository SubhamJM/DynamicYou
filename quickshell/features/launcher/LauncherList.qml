// MatuShell 206e582f, adapted to Dynamic You. GPL-3.0, see licenses/MatuShell.txt.
pragma ComponentBehavior: Bound

import "../../components" as Ui
import QtQuick
import QtQuick.Controls
import "../../modules/matusnip"


// Scrollable results list capped to maxVisibleItems rows — shared by all
// launcher views.
Rectangle {
    id: root

    // --- Public API ---
    property var model
    property Component delegate
    property int maxVisibleItems: 8
    property int rowHeight: Theming.rowHeightTall

    property alias currentIndex: listViewRef.currentIndex
    property alias count: listViewRef.count
    property alias contentY: listViewRef.contentY
    property alias contentHeight: listViewRef.contentHeight
    property alias listView: listViewRef

    function incrementCurrentIndex() {
        if (listViewRef.count > 0) {
            listViewRef.incrementCurrentIndex()
            listViewRef.positionViewAtIndex(listViewRef.currentIndex, ListView.Contain)
        }
    }

    function decrementCurrentIndex() {
        if (listViewRef.count > 0) {
            listViewRef.decrementCurrentIndex()
            listViewRef.positionViewAtIndex(listViewRef.currentIndex, ListView.Contain)
        }
    }

    function positionViewAtIndex(index, mode) {
        listViewRef.positionViewAtIndex(index, mode)
    }

    height: (model && model.count > 0) ? Math.min(maxVisibleItems * rowHeight, listViewRef.contentHeight) : 0
    visible: height > 0
    radius: 16
    color: "transparent"
    clip: true

    ListView {
        id: listViewRef

        anchors.fill: parent
        model: root.model
        delegate: root.delegate
        currentIndex: -1
        keyNavigationEnabled: false
        clip: true
        reuseItems: true
        cacheBuffer: Math.max(320, root.rowHeight * 4)
        // A result can move several screens during filtering. Position it
        // immediately so it never flies across another row or fades out mid-query.
        spacing: 0
        highlightMoveDuration: MatusMotion.durationShort2
        highlightMoveVelocity: -1

        // scrollbar
        ScrollBar.vertical: Ui.MatusScrollBar {
            flickable: listViewRef
        }
    }
}
