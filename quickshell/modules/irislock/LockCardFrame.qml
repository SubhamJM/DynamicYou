import QtQuick
import QtQuick.Effects
import qs

Item {
    id: card

    default property alias content: face.data

    property real cardRadius: 26
    property color surfaceColor: Theme.m3.surface_container ?? "#181a20"
    property color rimColor: Qt.alpha(LockPalette.ink, 0.11)
    property color tintOverlay: "transparent"

    // Crisp opaque Sekai Pop shadow slab (separate from text content for razor-sharp fonts)
    Rectangle {
        id: shadowSlab
        anchors.fill: parent
        radius: card.cardRadius
        color: card.surfaceColor

        layer.enabled: card.visible && width > 1 && height > 1
        layer.smooth: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#000000"
            shadowOpacity: 0.44
            shadowBlur: 0.36
            shadowVerticalOffset: 5
            shadowHorizontalOffset: 0
            autoPaddingEnabled: true
        }
    }

    // Solid opaque raised card face with subtle rim & top highlight edge
    Rectangle {
        id: face
        anchors.fill: parent
        radius: card.cardRadius
        color: card.surfaceColor
        border.width: 1
        border.color: card.rimColor
        clip: true

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            height: 1
            z: 50
            color: Qt.alpha(LockPalette.ink, 0.09)
        }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            visible: card.tintOverlay !== "transparent"
            color: card.tintOverlay
        }
    }
}
