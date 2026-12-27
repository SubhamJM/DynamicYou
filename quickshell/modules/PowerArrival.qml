import QtQuick
import QtQuick.Shapes
import "../"

Item {
    id: power
    required property bool online
    required property bool present
    required property bool charging
    required property bool full
    required property int level
    required property bool blocked
    required property bool canShow
    required property bool presenting
    required property int holdTime
    readonly property bool showing: hold.running
    readonly property bool eligible: present && online && !blocked
    readonly property string status: charging ? "Charging" : full && level === 100 ? "Fully charged" : "Plugged in"
    property bool initialized: false
    property bool pending: false
    property string caption: ""
    property int displayedLevel: 0

    implicitWidth: 238
    implicitHeight: 32
    // Only a transition from battery to AC counts. Ignore service startup and charge-state changes.
    onOnlineChanged: if (initialized && online && present && !blocked) enqueue()
    onEligibleChanged: if (!eligible) {
        pending = false
        settle.stop()
        hold.stop()
    }
    onCanShowChanged: if (canShow && pending) settle.restart()
    onStatusChanged: if (showing && eligible) caption = status
    onLevelChanged: if (showing && eligible) displayedLevel = level
    Timer { interval: 1800; running: power.present && !power.initialized; onTriggered: power.initialized = true }
    function enqueue(): void {
        pending = true
        expiry.restart()
        if (canShow) settle.restart()
    }
    function replay(): string {
        if (!eligible) return "Connect your charger and leave fullscreen first"
        if (!canShow || showing) return "Wait for the resting bar"
        enqueue()
        return "Replaying power connection"
    }
    Timer { id: expiry; interval: 15000; onTriggered: power.pending = false }
    Timer {
        id: settle
        interval: 260
        onTriggered: {
            if (!power.eligible || !power.pending || !power.canShow) return
            power.pending = false
            expiry.stop()
            power.displayedLevel = power.level
            power.caption = power.status
            hold.restart()
        }
    }
    Timer { id: hold; interval: power.holdTime }
    Loader {
        anchors.fill: parent
        active: power.presenting
        sourceComponent: Item {
            id: strip
            readonly property color ink: Theme.toneFor("battery").accent
            property real reveal: 0
            property real fill: 0
            property real surge: 0
            SequentialAnimation {
                running: true
                PauseAnimation { duration: 95 }
                NumberAnimation { target: strip; property: "reveal"; to: 1; duration: 260; easing.type: Easing.OutCubic }
            }
            SequentialAnimation {
                running: true
                PauseAnimation { duration: 165 }
                ParallelAnimation {
                    NumberAnimation { target: strip; property: "fill"; to: 1; duration: 920; easing.type: Easing.InOutCubic }
                    SequentialAnimation {
                        NumberAnimation { target: strip; property: "surge"; to: 1; duration: 420; easing.type: Easing.OutCubic }
                        NumberAnimation { target: strip; property: "surge"; to: 0; duration: 560; easing.type: Easing.InOutCubic }
                    }
                }
            }
            Shape {
                x: 3
                width: 16
                height: 20
                anchors.verticalCenter: parent.verticalCenter
                preferredRendererType: Shape.CurveRenderer
                opacity: strip.reveal
                scale: .5 + .5 * strip.reveal + .13 * strip.surge
                rotation: -18 * (1 - strip.reveal)
                ShapePath {
                    strokeWidth: -1
                    fillColor: strip.ink
                    startX: 10
                    startY: 1
                    PathQuad { controlX: 11; controlY: 0; x: 10.8; y: 1.5 }
                    PathLine { x: 9; y: 8 }
                    PathLine { x: 14; y: 8 }
                    PathQuad { controlX: 15; controlY: 8; x: 14.3; y: 9 }
                    PathLine { x: 6; y: 19 }
                    PathQuad { controlX: 5; controlY: 20; x: 5.2; y: 18.5 }
                    PathLine { x: 7; y: 12 }
                    PathLine { x: 2; y: 12 }
                    PathQuad { controlX: 1; controlY: 12; x: 1.7; y: 11 }
                    PathLine { x: 10; y: 1 }
                }
            }
            Text {
                x: 27
                anchors.verticalCenter: parent.verticalCenter
                text: power.caption
                color: Theme.text
                font.family: "Google Sans Flex"
                font.pixelSize: 14
                renderType: Text.NativeRendering
                opacity: strip.reveal
                transform: Translate { y: Math.round(4 * (1 - strip.reveal)) }
            }
            Item {
                id: meter
                x: 126
                anchors.verticalCenter: parent.verticalCenter
                width: 64
                height: 12
                opacity: strip.reveal
                readonly property real endX: width * strip.fill * Math.max(0, Math.min(1, power.displayedLevel / 100))
                readonly property real bend: Math.min(7 * strip.surge, endX, width - endX)
                Rectangle { anchors.fill: parent; radius: 6; color: Qt.alpha(strip.ink,.2) }
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    visible: meter.endX > 0
                    ShapePath {
                        strokeWidth: -1
                        fillColor: strip.ink
                        readonly property real left: Math.min(6, meter.endX / 2)
                        startX: left
                        startY: 0
                        PathLine { x: meter.endX - Math.max(0, meter.endX - 58); y: 0 }
                        PathQuad { controlX: meter.endX; controlY: 0; x: meter.endX; y: Math.max(0, meter.endX - 58) }
                        PathCubic {
                            control1X: meter.endX + meter.bend
                            control1Y: 4
                            control2X: meter.endX - meter.bend
                            control2Y: 8
                            x: meter.endX
                            y: 12 - Math.max(0, meter.endX - 58)
                        }
                        PathQuad { controlX: meter.endX; controlY: 12; x: Math.min(58, meter.endX); y: 12 }
                        PathLine { x: Math.min(6, meter.endX / 2); y: 12 }
                        PathCubic {
                            control1X: -Math.min(2, meter.endX / 6); control1Y: 12
                            control2X: -Math.min(2, meter.endX / 6); control2Y: 0
                            x: Math.min(6, meter.endX / 2); y: 0
                        }
                    }
                }
            }
            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: power.displayedLevel + "%"
                font.family: "Google Sans Flex"
                font.pixelSize: 14
                font.features: ({ "tnum": 1 })
                color: strip.ink
                renderType: Text.NativeRendering
                opacity: strip.reveal
            }
        }
    }
}
