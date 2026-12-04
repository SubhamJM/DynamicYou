import QtQuick

Item {
    id: card
    default property alias content: face.data
    property real cardRadius: 16
    Rectangle {
        id: face
        anchors.fill: parent
        radius: card.cardRadius
        color: LockPalette.surface
        clip: true
    }
}
