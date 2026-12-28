pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell.Widgets
import Quickshell.Services.UPower
import "../"

// Matushell Material battery capsule with embedded dual-contrast percentage
// Shared cleanly between resting Dynamic Island glances and expanded hover bar.
Item {
    id: root
    readonly property var tone: Theme.toneFor("battery")

    property bool batteryPresent: (typeof Battery !== "undefined" && Battery.available)
        || Boolean(upowerDev && (upowerDev.isLaptopBattery || upowerDev.isPresent))
    property int batteryPct: {
        if (typeof Battery !== "undefined" && Battery.available) return Battery.percent;
        if (upowerDev && upowerDev.percentage !== undefined) {
            return Math.round(Math.max(0, Math.min(1, upowerDev.percentage)) * 100);
        }
        return 100;
    }
    property bool batteryCharging: (typeof Battery !== "undefined" && Battery.available)
        ? Battery.isCharging
        : Boolean(upowerDev && upowerDev.state === UPowerDeviceState.Charging)

    readonly property var upowerDev: (typeof UPower !== "undefined") ? UPower.displayDevice : null
    readonly property color fgPrimary: Theme.colors.text_primary ?? "#f5f5f7"
    readonly property bool isLowBattery: !root.batteryCharging && root.batteryPct < 20
    readonly property color fillColor: root.isLowBattery ? (Theme.colors.error ?? "#ffb4ab") : root.tone.accent
    readonly property color onFillColor: root.isLowBattery ? "#101014" : root.tone.onAccent

    readonly property string style: Prefs.islandBattery
    readonly property int bodyWidth: style === "ring" ? 20 : style === "percent" ? 34 : 28
    readonly property int bodyHeight: 14
    readonly property int clampedPct: Math.max(0, Math.min(100, root.batteryPct))
    readonly property real fillWidth: Math.round(bodyWidth * (clampedPct / 100))

    implicitWidth: root.batteryPresent ? (bodyWidth + (root.batteryCharging ? 9 : 4)) : 16
    implicitHeight: root.batteryPresent ? (style === "ring" ? 20 : bodyHeight) : 16

    ClippingRectangle {
        id: batteryBody
        visible: root.batteryPresent && root.style === "capsule"
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: root.bodyWidth
        height: root.bodyHeight
        radius: 5
        color: Qt.alpha(root.fgPrimary, 0.22)

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: root.fillWidth
            color: root.fillColor

            Behavior on width {
                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
            }
            Behavior on color {
                ColorAnimation { duration: 150 }
            }
        }
    }

    Loader {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: root.bodyWidth; height: root.implicitHeight
        active: root.batteryPresent && root.style !== "capsule"
        sourceComponent: Item {
            Text {
                visible: root.style === "percent"
                anchors.centerIn: parent
                color: root.fillColor
                font.family: Theme.numericFamily
                font.pixelSize: 12
                text: root.clampedPct + "%"
            }
            Row {
                visible: root.style === "segments"
                spacing: 1.5; anchors.centerIn: parent
                Repeater {
                    model: 5
                    Rectangle {
                        required property int index
                        width: 4.4; height: 12; radius: 1.5
                        color: index*20 < root.clampedPct ? root.fillColor : Qt.alpha(root.fgPrimary,0.2)
                    }
                }
            }
            Shape {
                visible: root.style === "ring"
                anchors.centerIn: parent; width: 20; height: 20
                ShapePath {
                    strokeColor: Qt.alpha(root.fgPrimary,0.22); fillColor: "transparent"; strokeWidth: 3
                    PathAngleArc { centerX: 10; centerY: 10; radiusX: 8; radiusY: 8; startAngle: -90; sweepAngle: 360 }
                }
                ShapePath {
                    strokeColor: root.fillColor; fillColor: "transparent"; strokeWidth: 3; capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: 10; centerY: 10; radiusX: 8; radiusY: 8; startAngle: -90; sweepAngle: root.clampedPct * 3.6 }
                }
            }
        }
    }

    // Right terminal cap when not charging
    Rectangle {
        visible: root.batteryPresent && root.style === "capsule" && !root.batteryCharging
        anchors.left: batteryBody.right
        anchors.leftMargin: 1
        anchors.verticalCenter: batteryBody.verticalCenter
        width: 2
        height: 6
        radius: 1
        color: Qt.alpha(root.fgPrimary, 0.42)
    }

    // Charging bolt beside the capsule so embedded percentage remains clear
    Shape {
        id: chargingBolt
        onVisibleChanged: if (visible) chargePulse.restart()
        SequentialAnimation {
            id: chargePulse
            NumberAnimation { target: chargingBolt; property: "scale"; from: 0.6; to: 1.24; duration: 150; easing.type: Easing.OutCubic }
            NumberAnimation { target: chargingBolt; property: "scale"; to: 1; duration: 170; easing.type: Easing.InOutQuad }
        }
        visible: root.batteryPresent && root.batteryCharging
        anchors.left: batteryBody.right
        anchors.leftMargin: 2
        anchors.verticalCenter: batteryBody.verticalCenter
        width: 7
        height: 10
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            strokeColor: root.tone.accent
            strokeWidth: 1
            fillColor: root.tone.accent

            startX: chargingBolt.width * 0.65
            startY: 0

            PathLine { x: chargingBolt.width * 0.2; y: chargingBolt.height * 0.55 }
            PathLine { x: chargingBolt.width * 0.55; y: chargingBolt.height * 0.55 }
            PathLine { x: chargingBolt.width * 0.35; y: chargingBolt.height }
            PathLine { x: chargingBolt.width * 0.8; y: chargingBolt.height * 0.45 }
            PathLine { x: chargingBolt.width * 0.45; y: chargingBolt.height * 0.45 }
            PathLine { x: chargingBolt.width * 0.65; y: 0 }
        }
    }

    // Dual-contrast percentage centered inside battery capsule
    Item {
        id: percentageWrap
        visible: root.batteryPresent && root.style === "capsule"
        anchors.centerIn: batteryBody
        width: Math.ceil(pctUnderLabel.implicitWidth)
        height: Math.ceil(pctUnderLabel.implicitHeight)

        Text {
            id: pctUnderLabel
            anchors.fill: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: String(root.clampedPct)
            color: root.fgPrimary
            font.family: "Google Sans Flex"
            font.pixelSize: 10
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            font.hintingPreference: Font.PreferVerticalHinting
            renderType: Text.NativeRendering
            antialiasing: true
            smooth: true
        }

        Item {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            clip: true
            width: Math.max(0, Math.min(parent.width, root.fillWidth - (batteryBody.width - percentageWrap.width) / 2))

            Text {
                width: percentageWrap.width
                height: percentageWrap.height
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: pctUnderLabel.text
                color: root.onFillColor
                font: pctUnderLabel.font
                renderType: Text.NativeRendering
                antialiasing: true
                smooth: true
            }
        }
    }

    // Fallback AC cable icon if desktop has no battery
    Text {
        visible: !root.batteryPresent
        anchors.centerIn: parent
        text: "cable"
        color: root.tone.accent
        font.family: Theme.fontFamilyIcon
        font.pixelSize: 16
        font.hintingPreference: Font.PreferNoHinting
        renderType: Text.NativeRendering
        antialiasing: true
        smooth: true
    }
}
