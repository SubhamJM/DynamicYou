import QtQuick
import QtQuick.Layouts
import qs
import "../matusnip" as Matus

Rectangle {
    id: button
    property string buttonText: ""
    property bool active: false
    signal clicked()

    implicitHeight: 28
    implicitWidth: cmdLbl.implicitWidth + 20
    radius: 14
    clip: true
    color: button.active
        ? Theme.accent
        : (cmdMa.containsMouse
            ? Matus.Theming.surfaceContainerHighest
            : Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55))
    scale: cmdMa.pressed ? 0.96 : 1.0

    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
    Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

    Matus.MatusRipple {
        id: cmdRipple
        anchors.fill: parent
        cornerRadius: parent.radius
        rippleColor: Theme.accent
    }

    Text {
        id: cmdLbl
        anchors.centerIn: parent
        text: button.buttonText
        color: button.active ? Theme.onAccent : Theme.text
        font.family: "Google Sans Flex"
        font.pixelSize: 12
        font.weight: button.active ? Font.Medium : Font.Normal
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
        z: 2
    }

    MouseArea {
        id: cmdMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: (mouse) => cmdRipple.triggerRipple(mouse.x, mouse.y)
        onClicked: button.clicked()
    }
}
