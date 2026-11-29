import QtQuick
import qs
import "../matusctrl" as MatusCtrl

MatusCtrl.MatusExpressiveButton {
    property string buttonText: ""

    text: buttonText
    buttonHeight: 36
    squareRadius: 15
    pressedRadius: 11
    horizontalPadding: 14
    fontSize: 12
    fontWeightAxis: active ? 500 : 430
    accentColor: Theme.accent
    onAccentColor: Theme.onAccent
    inactiveColor: Theme.colors.card_bg
}
