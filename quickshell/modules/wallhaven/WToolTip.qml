import QtQuick
import QtQuick.Controls
import qs
import "../matusnip" as Matus

ToolTip {
    id: tip
    delay: 480
    padding: 0
    topPadding: 0
    bottomPadding: 0
    leftPadding: 0
    rightPadding: 0
    topInset: 0
    bottomInset: 0
    leftInset: 0
    rightInset: 0
    background: null

    contentItem: Item {
        implicitWidth: Math.min(260, bubbleText.implicitWidth + 20)
        implicitHeight: bubbleText.implicitHeight + 10

        Rectangle {
            anchors.fill: parent
            radius: 10
            color: Matus.Theming.surfaceContainerHighest
            border.width: 0

            Text {
                id: bubbleText
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: 10
                    rightMargin: 10
                }
                text: tip.text
                font.family: "Google Sans Flex"
                font.pixelSize: 11
                font.weight: Font.Normal
                renderType: Text.QtRendering
                font.hintingPreference: Font.PreferNoHinting
                color: Theme.text
                elide: Text.ElideRight
            }
        }
    }
}
