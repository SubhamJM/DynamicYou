pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import "../.."
import "../../modules/matusnip" as Matus

AbstractButton {
    id: tool
    required property string glyph
    required property string hint
    property bool chosen: false
    property bool danger: false
    implicitWidth: text ? Math.ceil(caption.implicitWidth) + 43 : 32
    implicitHeight: 32
    hoverEnabled: true
    padding: 0
    Accessible.name: hint
    ToolTip.visible: hovered && !down && !text
    ToolTip.text: hint
    ToolTip.delay: 550
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    background: Rectangle {
        radius: 16
        color: tool.chosen ? Theme.accent : tool.down || tool.hovered
            ? Qt.alpha(tool.danger ? Theme.error : Theme.text, tool.down ? 0.18 : 0.1) : "transparent"
        Behavior on color { ColorAnimation { duration: 110 } }
    }
    contentItem: Item {
        Row {
            anchors.centerIn: parent
            spacing: 5
            Matus.MatusIcon {
                text: tool.glyph
                font.pixelSize: tool.text ? 16 : 18
                anchors.verticalCenter: parent.verticalCenter
                color: tool.chosen ? Theme.onAccent : tool.danger && tool.hovered ? Theme.error : Theme.text
            }
            Text {
                id: caption
                font.family: Matus.Theming.fontFamily
                text: tool.text
                visible: !!text
                font.pixelSize: 13
                font.weight: Font.Medium
                color: tool.chosen ? Theme.onAccent : Theme.text
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
