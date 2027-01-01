import QtQuick
import QtQuick.Layouts
import "../.."
import "../../modules/matusnip" as Matus
import "../../modules/matusctrl" as MatusCtrl

MatusCtrl.MatusExpressiveButton {
    id: action
    readonly property var tone: Theme.toneFor("notifications")
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    Layout.minimumWidth: 0
    buttonHeight: 32
    fixedRounding: true
    fixedRadius: 12
    horizontalPadding: 8
    showText: false
    accentColor: action.tone.accent
    onAccentColor: action.tone.onAccent
    inactiveColor: isHovered ? Qt.tint(Matus.Theming.surfaceContainerHigh, Qt.alpha(accentColor, 0.14))
        : Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

    Text {
        anchors.centerIn: parent
        z: 2
        width: Math.max(0, action.width - 16)
        horizontalAlignment: Text.AlignHCenter
        text: action.text
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.family: Theme.fontFamilyBody
        font.pixelSize: 12
        font.variableAxes: ({ "wght": action.active ? 560 : 470 })
        renderType: Text.NativeRendering
        color: action.active ? action.onAccentColor : Theme.text
    }
}
