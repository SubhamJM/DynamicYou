pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import "../"
import "matusnip" as Matus

PanelWindow {
    id: arrival

    required property bool blocked
    required property bool edgeOccupied
    property string kind: ""
    property string filename: ""
    property string folder: ""
    property int count: 0
    property real travel: 0
    property real spin: 0
    readonly property bool showing: kind !== ""
    readonly property string headline: kind === "file"
        ? (count === 1 ? "File received" : count + " files received")
        : kind === "text" ? "Text received" : "Link received"

    visible: showing && !blocked
    color: "transparent"
    anchors.right: true
    implicitWidth: 344
    // Keep clear of the drop badge during simultaneous sends and receives.
    implicitHeight: edgeOccupied ? 278 : 98
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "dynamic-you-phone-arrival"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: arrival.travel > 0.96 ? card : null }

    function present(receipt, output): void {
        if (blocked) return
        const batch = showing && !leave.running && kind === "file" && receipt.kind === "file"
            && folder === receipt.folder
        if (!showing && output) screen = output
        leave.stop()
        count = batch ? count + 1 : 1
        filename = String(receipt.name || "").replace(/[\u0000-\u001f\u202a-\u202e\u2066-\u2069]/g, "")
        folder = receipt.folder || ""
        kind = receipt.kind
        if (!batch) {
            enter.restart()
            turn.restart()
        } else if (!turn.running) {
            bounce.restart()
        }
        if (!hover.hovered) hold.restart()
    }

    function dismiss(): void {
        hold.stop()
        enter.stop()
        leave.restart()
    }

    function clear(): void {
        hold.stop()
        enter.stop()
        turn.stop()
        bounce.stop()
        flower.scale = 1
        travel = 0
        kind = ""
        filename = ""
        folder = ""
    }

    onBlockedChanged: if (blocked && showing) { leave.stop(); clear() }

    Timer { id: hold; interval: 4500; onTriggered: arrival.dismiss() }
    NumberAnimation {
        id: enter
        target: arrival; property: "travel"; to: 1
        duration: 515; easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: turn
        target: arrival; property: "spin"; from: 0; to: 1
        duration: 550; easing.type: Easing.OutQuad
    }
    NumberAnimation {
        id: leave
        target: arrival; property: "travel"; to: 0
        duration: 225; easing.type: Easing.InCubic
        onFinished: arrival.clear()
    }

    Rectangle {
        id: card
        readonly property real finalWidth: arrival.implicitWidth - 28
        x: 14 + (1 - arrival.travel) * (finalWidth + 14)
        y: 14
        width: Math.max(height, finalWidth - (x - 14))
        height: 70
        radius: 24 + 11 * (1 - arrival.travel)
        opacity: Math.min(1, arrival.travel * 3)
        color: Theme.m3.surface_container
        border.color: Qt.alpha(Theme.accent, 0.24)

        HoverHandler {
            id: hover
            onHoveredChanged: {
                if (hovered) hold.stop()
                else if (arrival.showing && !leave.running) hold.restart()
            }
        }

        Item {
            id: seal
            anchors.verticalCenter: parent.verticalCenter
            x: 12
            width: 46; height: width
            rotation: (1 - arrival.spin) * 315
            scale: 0.55 + 0.45 * arrival.travel
            Matus.MaterialShape {
                id: flower
                anchors.fill: parent
                shape: Matus.MaterialShape.Shape.Cookie9Sided
                color: Theme.accent
            }
            Shape {
                anchors.centerIn: parent
                width: 24; height: 24
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Theme.onAccent
                    fillColor: "transparent"
                    strokeWidth: 2.3
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg {
                        path: arrival.spin < 0.68 ? "M12 3V15 M6 10L12 16L18 10 M5 20H19"
                                                : "M4.5 12.5L10 18L20 6.5"
                    }
                }
            }
            SequentialAnimation {
                id: bounce
                NumberAnimation { target: flower; property: "scale"; to: 0.84; duration: 80 }
                NumberAnimation { target: flower; property: "scale"; to: 1; duration: 200; easing.type: Easing.OutBack }
            }
        }

        // One short burst at landing. No particle system or idle frame clock.
        Repeater {
            model: 6
            Rectangle {
                required property int index
                anchors.centerIn: seal
                width: 3; height: 6
                radius: 1.5
                color: Theme.accent
                readonly property real phase: Math.max(0, (arrival.spin - 0.66) / 0.34)
                opacity: Math.sin(phase * Math.PI)
                transform: [
                    Translate { y: -21 - 10 * phase },
                    Rotation { origin.x: 1.5; origin.y: 3; angle: 60 * index }
                ]
            }
        }

        RowLayout {
            anchors.left: seal.right
            anchors.leftMargin: 12
            width: card.finalWidth - seal.x - seal.width - anchors.leftMargin - 10
            anchors.verticalCenter: parent.verticalCenter
            opacity: Math.max(0, (arrival.travel - 0.82) / 0.18)
            spacing: 3
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    text: arrival.headline
                    font.family: "Google Sans Flex"
                    font.pixelSize: 15
                    color: Theme.text
                }
                Text {
                    Layout.fillWidth: true
                    text: arrival.kind === "file" ? arrival.filename
                        : arrival.kind === "text" ? "Copied to clipboard" : "From your phone"
                    textFormat: Text.PlainText
                    elide: Text.ElideMiddle
                    font.family: "Google Sans Flex"
                    font.pixelSize: 12
                    color: Theme.subtext
                }
            }
            Matus.MatusIconButton {
                visible: arrival.folder !== ""
                buttonSize: 32; iconSize: 18; flat: true
                active: hovered
                iconName: "folder_open"
                Accessible.name: "Show in folder"
                onClicked: {
                    if (!arrival.blocked && arrival.folder.startsWith("/"))
                        Quickshell.execDetached(["xdg-open", arrival.folder])
                    arrival.dismiss()
                }
            }
            Matus.MatusIconButton {
                buttonSize: 32; iconSize: 18; flat: true
                active: hovered
                iconName: "close"
                Accessible.name: "Dismiss"
                onClicked: arrival.dismiss()
            }
        }
    }
}
