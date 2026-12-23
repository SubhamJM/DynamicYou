import "../ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs

AbstractButton {
    id: button
    property string iconName: ""
    property string tooltip: ""
    property bool active: false
    property bool primary: false
    property bool quiet: false
    property bool trailing: false
    property color surface: Qt.alpha(Theme.text, 0.085)
    readonly property color ink: primary ? Theme.onAccent : active ? Theme.accent
        : quiet && !hovered ? Theme.subtext : Theme.text

    implicitHeight: 32
    implicitWidth: text.length ? content.implicitWidth + 2 * horizontalPadding : 32
    horizontalPadding: text.length ? 14 : 0
    verticalPadding: 0
    hoverEnabled: true
    Accessible.name: text || tooltip
    opacity: enabled ? 1 : 0.45
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    background: Rectangle {
        radius: ButtonShape.radius(height, button.down, button.active)
            Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        color: button.primary ? Theme.accent : button.active ? Qt.alpha(Theme.accent, 0.16)
            : button.quiet ? "transparent" : button.surface
        border.width: button.visualFocus ? 1 : 0
        border.color: button.primary ? Theme.onAccent : Theme.accent
        Behavior on color { ColorAnimation { duration: 110 } }
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: button.primary ? Theme.onAccent : Theme.text
            opacity: ButtonShape.state(button.down, button.hovered || button.visualFocus)
            Behavior on opacity { NumberAnimation { duration: 110 } }
        }
    }
    contentItem: Item {
        RowLayout {
            id: content
            anchors.centerIn: parent
            width: Math.min(parent.width, implicitWidth)
            layoutDirection: button.trailing ? Qt.RightToLeft : Qt.LeftToRight
            spacing: 7
            Text {
                visible: button.iconName.length > 0
                text: button.iconName
                font.family: Theme.fontFamilyIcon
                font.pixelSize: button.text ? 16 : 18
                renderType: Text.NativeRendering
                color: button.ink
                transform: Translate {
                    x: button.trailing && button.hovered && button.primary ? 2 : 0
                    Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                }
            }
            Text {
                visible: button.text.length > 0
                text: button.text
                textFormat: Text.PlainText
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                font.family: "Google Sans Flex"
                font.pixelSize: 13
                font.weight: Font.Medium
                color: button.ink
            }
        }
    }
    WToolTip {
        visible: button.hovered && button.tooltip.length > 0
        text: button.tooltip
    }
}
