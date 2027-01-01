import QtQuick
import QtQuick.Controls as Controls
import ".."
import "../modules/matusnip" as Matus

// The hit target stays fixed. Only the surface responds to hover and press.
Controls.AbstractButton {
    id: control
    property string iconName: ""
    property bool active: false
    property bool flat: false
    readonly property bool iconOnly: iconName !== ""
    readonly property color foreground: active ? Theme.onAccent
        : flat || (iconOnly && hovered) ? Theme.accent : Theme.text
    implicitWidth: iconOnly ? 32 : label.implicitWidth + 28
    implicitHeight: 32
    padding: 0
    hoverEnabled: true
    activeFocusOnTab: true
    opacity: enabled ? 1 : 0.45
    Accessible.name: text
    Keys.onReturnPressed: event => { if (!event.isAutoRepeat) click() }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    background: Rectangle {
        radius: control.down ? 10 : control.active ? 12 : 16
        color: control.active ? Theme.accent
            : control.iconOnly || control.flat ? "transparent" : Theme.glassHigh
        border.width: control.visualFocus ? 1 : 0
        border.color: control.active ? Theme.onAccent : Theme.accent
        Behavior on radius { NumberAnimation { duration: 135; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 115 } }
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: control.active ? Theme.onAccent : Theme.accent
            opacity: control.down ? 0.18 : control.hovered ? 0.1 : 0
            Behavior on opacity { NumberAnimation { duration: control.down ? 55 : 115 } }
        }
    }
    contentItem: Item {
        Text {
            id: label
            anchors.fill: parent
            visible: !control.iconOnly
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: control.text
            color: control.foreground
            font.family: "Google Sans Flex"
            font.pixelSize: 13
            font.weight: Font.Normal
            textFormat: Text.PlainText
            elide: Text.ElideRight
        }
        Matus.MatusIcon {
            anchors.centerIn: parent
            visible: control.iconOnly
            text: control.iconName
            font.pixelSize: 18
            color: control.foreground
        }
    }
}
