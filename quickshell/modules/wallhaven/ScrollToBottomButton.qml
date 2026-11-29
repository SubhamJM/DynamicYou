import QtQuick
import qs
import "../matusnip" as Matus

Matus.MatusIconButton {
    id: root
    required property ListView target
    property bool compact: true

    WToolTip {
        visible: root.hovered
        text: "Jump to bottom"
    }

    anchors {
        bottom: parent.bottom
        horizontalCenter: root.compact ? undefined : parent.horizontalCenter
        right: root.compact ? parent.right : undefined
        rightMargin: root.compact ? 10 : 0
        bottomMargin: root.compact ? 10 : 12
    }

    buttonSize: 36
    iconSize: 18
    iconName: "arrow_downward"
    restShape: Matus.MaterialShape.Shape.Circle
    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
    engage: Matus.MatusIconButton.Engage.Leap
    bgColor: Theme.colors.bg
    hoverColor: Matus.Theming.surfaceContainerHighest
    iconColor: Theme.text
    hoverIconColor: Theme.accent
    rippleColor: Theme.accent

    opacity: !target.atYEnd ? 1 : 0
    scale: !target.atYEnd ? 1 : 0.72
    visible: opacity > 0.01

    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

    onClicked: target.positionViewAtEnd()
}
