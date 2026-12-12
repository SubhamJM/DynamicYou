import QtQuick
import "matusnip" as Matus
import qs
import "matusctrl" as MatusCtrl


MatusCtrl.MatusExpressiveButton {
    id: control
    required property string glyph
    property bool scanning: false
    property string actionLabel: ""

    buttonHeight: 32
    fixedRounding: true
    fixedRadius: 10
    horizontalPadding: 14
    fontSize: 13
    fontWeightAxis: 450
    iconSize: 18
    centered: false
    chipIcon: false

    iconName: control.glyph
    color: scanning ? Matus.Theming.mix(accentColor, inactiveColor, 0.14) : inactiveColor

    Rectangle {
        visible: control.scanning
        width: parent.width * 0.20
        height: 2
        radius: 1
        color: control.accentColor
        anchors.bottom: parent.bottom
        property real phase: 0
        x: 12 + phase * (parent.width - width - 24)
        SequentialAnimation on phase {
            running: control.scanning && control.visible
            loops: Animation.Infinite
            NumberAnimation { to: 1; duration: 950; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0; duration: 950; easing.type: Easing.InOutSine }
        }
    }
    trailingText: control.actionLabel
}
