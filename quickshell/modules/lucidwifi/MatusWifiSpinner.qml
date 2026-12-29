pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../matusnip" as Matus

// 1:1 Matus MaterialLoadingIndicator (26px circular morphing M3 shape spinner)
Rectangle {
    id: root

    property bool loading: true
    property real implicitSize: 26
    property color containerColor: Matus.Theming.primaryContainer
    property color shapeColor: Matus.Theming.primary

    readonly property var shapes: [
        Matus.MaterialShape.Shape.SoftBurst,
        Matus.MaterialShape.Shape.Cookie9Sided,
        Matus.MaterialShape.Shape.Pill,
        Matus.MaterialShape.Shape.Sunny,
        Matus.MaterialShape.Shape.Cookie4Sided,
        Matus.MaterialShape.Shape.Oval
    ]

    readonly property real stiffness: 180
    readonly property real dampingRatio: 0.99
    readonly property real visibilityThreshold: 0.005
    readonly property real leapRotationAmount: 60
    readonly property real leapScaleAmount: 0.14
    readonly property int morphInterval: 650

    readonly property real springWn: Math.sqrt(stiffness)
    readonly property real springWd: springWn * Math.sqrt(1 - dampingRatio * dampingRatio)
    readonly property real springZa: dampingRatio * springWn
    readonly property real springR: springZa / springWd
    readonly property real springDuration: Math.log(visibilityThreshold * Math.sqrt(1 - dampingRatio * dampingRatio)) / (-springZa)
    readonly property real springMaxVel: {
        const z = dampingRatio;
        return springWn * Math.exp(-z * Math.acos(z) / Math.sqrt(1 - z * z));
    }

    property int shapeIndex: 0
    property real continuousRotation: 0
    property real bankedRotation: 0
    property real thisLeapRotation: 0
    property real leapScale: 1
    property bool springSettled: true

    readonly property bool effectiveVisible: root.visible && root.loading
        && (root.Window.window !== undefined && root.Window.window !== null ? root.Window.window.visible : false)

    implicitWidth: root.implicitSize
    implicitHeight: root.implicitSize
    width: root.implicitSize
    height: root.implicitSize
    radius: Math.min(width, height) / 2
    color: root.containerColor

    RotationAnimation on continuousRotation {
        running: root.effectiveVisible
        duration: 4666
        easing.type: Easing.Linear
        loops: Animation.Infinite
        from: 0
        to: 360
    }

    ElapsedTimer {
        id: springClock
    }

    Timer {
        interval: root.morphInterval
        running: root.effectiveVisible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.bankedRotation = (root.bankedRotation + root.thisLeapRotation) % 360;
            root.thisLeapRotation = 0;
            root.shapeIndex = (root.shapeIndex + 1) % root.shapes.length;
            root.leapScale = 1;
            root.springSettled = false;
            springClock.restart();
        }
    }

    FrameAnimation {
        running: root.effectiveVisible && !root.springSettled
        onTriggered: {
            const t = springClock.elapsed();
            if (t >= root.springDuration) {
                root.thisLeapRotation = root.leapRotationAmount;
                root.leapScale = 1;
                root.springSettled = true;
                return;
            }
            const decay = Math.exp(-root.springZa * t);
            const pos = 1 - decay * (Math.cos(root.springWd * t) + root.springR * Math.sin(root.springWd * t));
            const vel = decay * (root.springWn * root.springWn / root.springWd) * Math.sin(root.springWd * t);
            root.thisLeapRotation = pos * root.leapRotationAmount;
            root.leapScale = 1 + (vel / root.springMaxVel) * root.leapScaleAmount;
        }
    }

    Matus.MaterialShape {
        anchors.centerIn: parent
        shape: root.shapes[root.shapeIndex]
        color: root.shapeColor
        implicitSize: root.implicitSize * 0.7
        width: root.implicitSize * 0.7
        height: root.implicitSize * 0.7
        scale: root.leapScale
        rotation: root.continuousRotation + root.bankedRotation + root.thisLeapRotation
    }
}
