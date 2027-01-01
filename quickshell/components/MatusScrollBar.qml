// MatuShell 206e582f, adapted to Dynamic You. GPL-3.0, see licenses/MatuShell.txt.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import "../modules/matusnip"


// M3-style progress-indicator scrollbar with disconnected capsule tracks & handle and active-scroll fade.
// Pattern: latched active flag set on flickable motion, cleared by a hide
// timer; opacity ladder {0, opacitySecondary, 1.0} based on overflow/active/press.
// Usage: ScrollBar.vertical: MatusScrollBar { flickable: <hostFlickable> }
ScrollBar {
    id: root

    // --- Public API ---
    required property Flickable flickable

    property var tone: null
    property color handleColor: root.effTone ? root.effTone.acc : Theming.primary
    property color trackColor: Theming.withAlpha(handleColor, 0.2)
    property real thickness: Theming.spacingSm
    property real gapSize: 4 * Theming.spacingMultiplier
    property bool showTrack: true

    // --- Local State ---
    readonly property var effTone: root.tone
    property bool scrollActive: false
    readonly property real visualOpacity: {
        if (root.flickable.contentHeight <= root.flickable.height && root.flickable.contentWidth <= root.flickable.width)
            return 0
        if (root.pressed || root.hovered)
            return 1.0
        if (root.scrollActive)
            return Theming.opacitySecondary
        return 0
    }

    policy: ScrollBar.AsNeeded
    implicitWidth: thickness
    implicitHeight: thickness
    visible: flickable.contentHeight > flickable.height || flickable.contentWidth > flickable.width
    padding: 0
    // Single fade — opacity multiplies into the background and contentItem
    opacity: root.visualOpacity
    onHoveredChanged: {
        if (hovered)
            scrollActive = true
        else
            scrollActive = flickable.moving
    }

    // Disconnected inactive track capsules
    background: Item {
        id: backgroundItem

        readonly property real thumbStart: root.position * (root.orientation === Qt.Vertical ? height : width)
        readonly property real thumbEnd: thumbStart + root.size * (root.orientation === Qt.Vertical ? height : width)
        readonly property real gap: root.gapSize

        implicitWidth: root.thickness
        implicitHeight: root.thickness
        x: root.leftPadding
        y: root.topPadding
        width: root.availableWidth
        height: root.availableHeight

        // Before-thumb track capsule
        Rectangle {
            anchors.horizontalCenter: root.orientation === Qt.Vertical ? parent.horizontalCenter : undefined
            anchors.verticalCenter: root.orientation === Qt.Horizontal ? parent.verticalCenter : undefined
            width: root.orientation === Qt.Vertical ? root.thickness : Math.max(0, backgroundItem.thumbStart - backgroundItem.gap)
            height: root.orientation === Qt.Vertical ? Math.max(0, backgroundItem.thumbStart - backgroundItem.gap) : root.thickness
            radius: root.thickness / 2
            color: root.trackColor
            visible: root.showTrack && (root.orientation === Qt.Vertical ? height > 0 : width > 0)
        }

        // After-thumb track capsule
        Rectangle {
            anchors.horizontalCenter: root.orientation === Qt.Vertical ? parent.horizontalCenter : undefined
            anchors.verticalCenter: root.orientation === Qt.Horizontal ? parent.verticalCenter : undefined
            x: root.orientation === Qt.Horizontal ? (backgroundItem.thumbEnd + backgroundItem.gap) : 0
            y: root.orientation === Qt.Vertical ? (backgroundItem.thumbEnd + backgroundItem.gap) : 0
            width: root.orientation === Qt.Vertical ? root.thickness : Math.max(0, parent.width - x)
            height: root.orientation === Qt.Vertical ? Math.max(0, parent.height - y) : root.thickness
            radius: root.thickness / 2
            color: root.trackColor
            visible: root.showTrack && (root.orientation === Qt.Vertical ? height > 0 : width > 0)
        }
    }

    // Active thumb capsule
    contentItem: Item {
        implicitWidth: root.thickness
        implicitHeight: root.thickness

        Rectangle {
            anchors.centerIn: parent
            width: root.orientation === Qt.Vertical ? root.thickness : parent.width
            height: root.orientation === Qt.Vertical ? parent.height : root.thickness
            radius: root.thickness / 2
            color: root.handleColor
        }
    }

    Connections {
        function onMovingChanged() {
            if (root.flickable.moving) {
                hideTimer.stop()
                root.scrollActive = true
            } else {
                hideTimer.restart()
            }
        }

        target: root.flickable
    }

    Timer {
        id: hideTimer

        interval: MatusMotion.durationLong4
        onTriggered: root.scrollActive = root.flickable.moving
    }

    Behavior on opacity {
        MatusAnim {
            type: MatusAnim.FastEffects
        }
    }
}
