import QtQuick
import qs
import "../matusctrl" as MatusCtrl

MatusCtrl.MatusExpressiveButton {
    property string buttonText: ""

    text: buttonText
    buttonHeight: 32
    squareRadius: 8
    pressedRadius: 6
    horizontalPadding: 9
    fontSize: 11
    fontWeightAxis: active ? 500 : 430
    accentColor: Theme.accent
    onAccentColor: Theme.onAccent
    inactiveColor: Theme.colors.card_bg
}
