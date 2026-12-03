pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes

Item {
    id: root

    property real value: 0.0
    property bool seekable: true
    property color fillColor: "#a8c7fa"
    property color trackColor: Qt.rgba(255, 255, 255, 0.16)
    signal seekRequested(real value)
    signal moved(real value)
    property bool knob: false
    property real stepSize: 0.05
    activeFocusOnTab: root.seekable

    // Material 3 / end-4 Expressive Wavy Slider configuration
    property bool wavy: false
    property bool isPlaying: false
    property real wavelength: 38
    readonly property real trackThickness: 4
    readonly property real trackInset: 6
    readonly property real handleGap: 6

    property real dragValue: -1
    readonly property bool engaged: root.seekable && (pointer.containsMouse || pointer.pressed || root.activeFocus)
    readonly property real shownValue: Math.max(0, Math.min(1, root.dragValue >= 0 ? root.dragValue : root.value))
    readonly property bool isDragging: pointer.pressed && root.dragValue >= 0

    implicitWidth: 200
    implicitHeight: 26
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight
    height: implicitHeight

    Accessible.role: Accessible.Slider
    Keys.onPressed: (event) => {
        if (!root.seekable) return;
        let next = root.shownValue;
        if (event.key === Qt.Key_Right || event.key === Qt.Key_Up) next += root.stepSize;
        else if (event.key === Qt.Key_Left || event.key === Qt.Key_Down) next -= root.stepSize;
        else if (event.key === Qt.Key_Home) next = 0;
        else if (event.key === Qt.Key_End) next = 1;
        else return;
        next = Math.max(0, Math.min(1, next));
        root.moved(next);
        root.seekRequested(next);
        event.accepted = true;
    }

    // ----------------------------------------------------
    // FLAT TRACK (Used when wavy === false, e.g. volume sliders)
    // ----------------------------------------------------
    Item {
        id: flatTrack
        visible: !root.wavy
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: root.engaged ? 6 : 4
        Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: root.trackColor
        }

        Item {
            width: Math.max(0, Math.min(flatTrack.width, flatTrack.width * root.shownValue))
            height: flatTrack.height
            clip: true
            Rectangle {
                width: flatTrack.width
                height: flatTrack.height
                radius: height / 2
                color: root.fillColor
            }
        }

        Rectangle {
            id: flatKnob
            visible: root.knob
            width: root.engaged ? 13 : 9
            height: width
            radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(flatTrack.width - width, flatTrack.width * root.shownValue - width / 2))
            color: "#ffffff"
            Behavior on width { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
        }
    }

    // ----------------------------------------------------
    // END-4 STYLE M3 WAVY TRACK (Used when wavy === true)
    // ----------------------------------------------------
    Item {
        id: end4Track
        anchors.fill: parent
        visible: root.wavy

        readonly property real usableWidth: Math.max(1, width - root.trackInset * 2)
        readonly property real handleX: root.trackInset + usableWidth * root.shownValue
        // end-4 circle at rest -> crisp vertical pill while hovered or pressed
        readonly property real handleW: root.engaged ? 3.5 : 11
        readonly property real handleH: pointer.pressed ? 22 : (root.engaged ? 19 : 11)
        readonly property real activeStartX: root.trackInset
        readonly property real activeEndX: Math.max(activeStartX, handleX - handleW / 2 - root.handleGap)
        readonly property real inactiveStartX: Math.min(width - root.trackInset, handleX + handleW / 2 + root.handleGap)
        readonly property real inactiveEndX: width - root.trackInset

        property real ampMult: (root.wavy && root.isPlaying) ? (root.engaged ? 0.62 : 0.56) : 0.0
        Behavior on ampMult {
            NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
        }

        property real wavePhase: 0.0
        Timer {
            interval: 48
            repeat: true
            running: root.wavy && root.visible && end4Track.ampMult > 0.01
            onTriggered: {
                end4Track.wavePhase += 0.14;
                if (end4Track.wavePhase > 6.2831853) end4Track.wavePhase -= 6.2831853;
            }
        }
        Connections {
            target: root
            function onIsPlayingChanged(): void {
                if (!root.isPlaying) end4Track.wavePhase = 0;
            }
        }

        // 1. Active Wavy Segment (Shape GeometryRenderer matching end-4 WavyLine)
        Item {
            id: waveClip
            x: end4Track.activeStartX
            y: 0
            width: Math.max(0, end4Track.activeEndX - end4Track.activeStartX)
            height: end4Track.height
            clip: true
            visible: width > 1

            readonly property var pts: {
                const w = waveClip.width;
                const h = waveClip.height;
                const out = [];
                if (w <= 1 || h <= 0) return out;
                const midY = h / 2;
                const amp = root.trackThickness * end4Track.ampMult;
                if (amp <= 0.02) {
                    out.push(Qt.point(2, midY));
                    out.push(Qt.point(Math.max(2, w - 2), midY));
                    return out;
                }
                const k = (2 * Math.PI) / Math.max(16, root.wavelength);
                const ph = end4Track.wavePhase;
                const startX = 2;
                const endX = Math.max(2, w - 2);
                const step = 2.0;
                for (let px = startX; px < endX; px += step) {
                    out.push(Qt.point(px, midY + amp * Math.sin(k * px - ph)));
                }
                out.push(Qt.point(endX, midY + amp * Math.sin(k * endX - ph)));
                return out;
            }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.GeometryRenderer
                asynchronous: false
                antialiasing: true
                layer.enabled: true
                layer.samples: 8
                layer.smooth: true

                ShapePath {
                    strokeWidth: root.trackThickness
                    strokeColor: root.fillColor
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin

                    PathPolyline {
                        path: waveClip.pts
                    }
                }
            }
        }

        // 2. Inactive Straight Remaining Segment (after gap)
        Rectangle {
            visible: end4Track.inactiveEndX - end4Track.inactiveStartX > 2
            x: end4Track.inactiveStartX
            width: Math.max(0, end4Track.inactiveEndX - end4Track.inactiveStartX)
            height: root.trackThickness
            radius: height / 2
            anchors.verticalCenter: parent.verticalCenter
            color: root.trackColor
        }

        // 3. End-of-Track Stop Dot (end-4 TrackDot)
        Rectangle {
            visible: root.shownValue < 0.96
            width: 3.5
            height: 3.5
            radius: 1.75
            anchors.verticalCenter: parent.verticalCenter
            x: end4Track.inactiveEndX - width
            color: Qt.alpha(root.fillColor, 0.72)
        }

        // 4. End-4 Morphing Handle (Circle at rest -> Vertical pill on hover/press)
        Rectangle {
            id: end4Handle
            width: end4Track.handleW
            height: end4Track.handleH
            radius: Math.min(width, height) / 2
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(parent.width - width, end4Track.handleX - width / 2))
            color: root.fillColor

            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutBack } }
            Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutBack } }
        }
    }

    // ----------------------------------------------------
    // POINTER INTERACTION
    // ----------------------------------------------------
    MouseArea {
        id: pointer
        anchors.fill: parent
        anchors.topMargin: -8
        anchors.bottomMargin: -8
        enabled: root.seekable
        hoverEnabled: true
        cursorShape: root.seekable ? Qt.PointingHandCursor : Qt.ArrowCursor

        function valueAt(px) {
            const inset = root.wavy ? root.trackInset : 0;
            const usable = Math.max(1, width - inset * 2);
            return Math.max(0, Math.min(1, (px - inset) / usable));
        }

        onPressed: (mouse) => {
            root.forceActiveFocus();
            root.dragValue = valueAt(mouse.x);
            root.moved(root.dragValue);
        }
        onPositionChanged: (mouse) => {
            if (pressed) {
                root.dragValue = valueAt(mouse.x);
                root.moved(root.dragValue);
            }
        }
        onReleased: (mouse) => {
            if (root.dragValue >= 0) {
                root.seekRequested(root.dragValue);
                root.moved(root.dragValue);
            }
            root.dragValue = -1;
        }
        onCanceled: root.dragValue = -1
        preventStealing: true

        property real wheelAccumulator: 0
        onWheel: (wheel) => {
            const delta = (wheel.angleDelta.y || wheel.angleDelta.x) || (wheel.pixelDelta.y || wheel.pixelDelta.x) * 4;
            pointer.wheelAccumulator += delta;
            const steps = Math.trunc(pointer.wheelAccumulator / 120);
            if (steps === 0) return;
            pointer.wheelAccumulator -= steps * 120;
            const next = Math.max(0, Math.min(1, root.shownValue + steps * root.stepSize));
            root.moved(next);
            root.seekRequested(next);
        }
    }
}
