import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs
import "../matusnip" as Matus

Item {
    id: root

    property bool shown: true
    property string icon: ""
    property string text: ""
    property string explanation: ""
    property int shape: 0
    property Action helpfulAction
    property real maximumWidth: 360
    property string actionIcon: ""
    property string actionText: helpfulAction?.text ?? ""
    property int textHorizontalAlignment: Text.AlignHCenter
    property bool compact: false

    visible: shown
    implicitWidth: Math.min(maximumWidth, content.implicitWidth + 24)
    implicitHeight: content.implicitHeight

    ColumnLayout {
        id: content
        anchors.centerIn: parent
        width: Math.min(root.maximumWidth, root.parent ? root.parent.width - 24 : root.maximumWidth)
        spacing: root.compact ? 6 : 10

        Text {
            visible: root.icon !== ""
            Layout.alignment: Qt.AlignHCenter
            text: root.icon
            font.family: Theme.fontFamilyIcon
            font.pixelSize: root.compact ? 28 : 34
            font.variableAxes: ({
                "FILL": 1,
                "GRAD": Theme.fontIconGrad,
                "opsz": 24,
                "wght": 480
            })
            renderType: Text.CurveRendering
            font.hintingPreference: Font.PreferNoHinting
            color: Theme.accent
        }

        Text {
            visible: root.text !== ""
            Layout.fillWidth: true
            text: root.text
            horizontalAlignment: root.textHorizontalAlignment
            wrapMode: Text.Wrap
            font.family: "Google Sans Flex"
            font.pixelSize: root.compact ? 14 : 16
            font.weight: Font.Medium
            renderType: Text.QtRendering
            font.hintingPreference: Font.PreferNoHinting
            color: Theme.text
        }

        Text {
            visible: root.explanation !== ""
            Layout.fillWidth: true
            text: root.explanation
            horizontalAlignment: root.textHorizontalAlignment
            wrapMode: Text.Wrap
            font.family: "Google Sans Flex"
            font.pixelSize: 12
            renderType: Text.QtRendering
            font.hintingPreference: Font.PreferNoHinting
            color: Theme.subtext
        }
    }
}
