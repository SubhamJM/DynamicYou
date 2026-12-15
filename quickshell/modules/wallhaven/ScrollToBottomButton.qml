import QtQuick
import qs

GalleryButton {
    id: root
    required property ListView target
    property bool compact: true

    tooltip: "Jump to bottom"

    anchors {
        bottom: parent.bottom
        horizontalCenter: root.compact ? undefined : parent.horizontalCenter
        right: root.compact ? parent.right : undefined
        rightMargin: root.compact ? 10 : 0
        bottomMargin: root.compact ? 10 : 12
    }

    iconName: "arrow_downward"
    surface: Theme.colors.bg

    opacity: !target.atYEnd ? 1 : 0
    visible: opacity > 0.01

    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

    onClicked: target.positionViewAtEnd()
}
