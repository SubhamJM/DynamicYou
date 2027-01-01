pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."
import "../modules/matusctrl" as MatusCtrl

MatusCtrl.MatusExpressiveButton {
    id: action
    buttonHeight: 32
    fontWeightAxis: 400
    chipIcon: false
    horizontalPadding: 10
    iconSize: 16
    accentColor: Theme.accent
    onAccentColor: Theme.onAccent
    inactiveColor: Theme.glassHigh
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: if (enabled) action.clicked()
    Keys.onPressed: event => {
        if (![Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) return
        event.accepted = true
        if (enabled && !event.isAutoRepeat) action.clicked()
    }
    border.width: activeFocus ? 1 : 0
    border.color: active ? onAccentColor : accentColor
}
