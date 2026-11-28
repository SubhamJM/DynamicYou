import QtQuick
import QtQuick.Layouts
import qs
import "matusctrl" as MatusCtrl

// Crisp Expressive Scan Action Bar with fixed rounding, aligned circular badge, and uniform padding
MatusCtrl.MatusExpressiveButton {
    id: control
    required property string glyph
    property bool scanning: false
    property string actionLabel: ""

    implicitHeight: 48
    buttonHeight: 48
    fixedRounding: true
    fixedRadius: 16
    horizontalPadding: 12
    fontSize: 13
    fontWeightAxis: 450
    iconSize: 18
    centered: false
    chipIcon: true

    iconName: control.glyph
    active: control.scanning
    spinning: false
    trailingText: control.actionLabel
}
