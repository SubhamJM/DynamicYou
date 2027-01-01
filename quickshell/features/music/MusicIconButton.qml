pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import "../.."
import "../../modules/matusnip" as Matus

Matus.MatusIconButton {
    id: tool
    required property string hint
    buttonSize: 32
    iconSize: 18
    flat: true
    engage: Matus.MatusIconButton.Engage.Morph
    iconColor: active ? Theme.accent : Theme.text
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: hint
    Accessible.onPressAction: if (enabled) tool.clicked()
    Controls.ToolTip.visible: hovered
    Controls.ToolTip.delay: 550
    Controls.ToolTip.text: hint
    Keys.onPressed: event => {
        if (![Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) return
        event.accepted = true
        if (enabled && !event.isAutoRepeat) tool.clicked()
    }
    border.width: activeFocus ? 1 : 0
    border.color: Theme.accent
}
