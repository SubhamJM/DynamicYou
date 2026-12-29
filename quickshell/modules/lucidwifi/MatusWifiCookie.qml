pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../matusnip" as Matus

// 1:1 Matus MaterialStateCookie (Cookie6Sided 190px + -35->0 spring leap)
Matus.MaterialShape {
    id: root

    property string iconName: "signal_wifi_off"
    property string labelText: "Wi-Fi off"
    property real spacing: 8
    property color containerColor: Matus.Theming.primaryContainer
    property color iconColor: Matus.Theming.primaryContainerOn
    property color textColor: Matus.Theming.primaryContainerOn
    property real size: 190

    property real leapRotation: 0
    property bool springSettled: true

    readonly property real stiffness: 180
    readonly property real dampingRatio: 0.99
    readonly property real visibilityThreshold: 0.005
    readonly property real leapStartAngle: -35
    readonly property real springWn: Math.sqrt(stiffness)
    readonly property real springWd: springWn * Math.sqrt(1 - dampingRatio * dampingRatio)
    readonly property real springZa: dampingRatio * springWn
    readonly property real springR: springZa / springWd
    readonly property real springDuration: Math.log(visibilityThreshold * Math.sqrt(1 - dampingRatio * dampingRatio)) / (-springZa)

    function triggerLeap() {
        root.leapRotation = root.leapStartAngle;
        root.springSettled = false;
        springClock.restart();
    }

    shape: Matus.MaterialShape.Shape.Cookie6Sided
    color: root.containerColor
    implicitSize: root.size
    width: root.size
    height: root.size
    transformOrigin: Item.Center
    rotation: root.leapRotation

    ElapsedTimer {
        id: springClock
    }

    FrameAnimation {
        running: !root.springSettled && root.visible
        onTriggered: {
            const t = springClock.elapsed();
            if (t >= root.springDuration) {
                root.leapRotation = 0;
                root.springSettled = true;
                return;
            }
            const decay = Math.exp(-root.springZa * t);
            const pos = 1 - decay * (Math.cos(root.springWd * t) + root.springR * Math.sin(root.springWd * t));
            root.leapRotation = root.leapStartAngle * (1 - pos);
        }
    }

    Column {
        anchors.centerIn: parent
        width: parent.width * 0.72
        transformOrigin: Item.Center
        rotation: -parent.rotation
        spacing: root.spacing

        Matus.MatusIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.iconName
            color: root.iconColor
            font.pixelSize: 28
            opacity: Matus.Theming.opacityNearFull
        }

        Matus.MatusText {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.labelText
            color: root.textColor
            size: 16
            axes: ({ "wght": 400, "opsz": 18 })
            opacity: Matus.Theming.opacityNearFull
        }
    }
}
