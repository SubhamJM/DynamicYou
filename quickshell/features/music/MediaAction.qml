pragma ComponentBehavior: Bound
import "../../components" as Ui
import QtQuick
import QtQuick.Layouts
import "../.."

Ui.IslandButton {
    id: action
    required property string glyph
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    contentItem: Item {
        RowLayout {
            anchors.centerIn: parent
            width: Math.min(implicitWidth, Math.max(0, parent.width - 24))
            spacing: 7
            Ui.MaterialSymbol {
                text: action.glyph
                iconSize: 17
                color: action.foreground
            }
            Text {
                text: action.text
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                font.family: "Google Sans Flex"
                font.pixelSize: 13
                textFormat: Text.PlainText
                renderType: Text.NativeRendering
                elide: Text.ElideRight
                color: action.foreground
            }
        }
    }
}
