import QtQuick
import qs

Text {
    property bool filled: false
    property int weightAxis: 500

    font.family: Theme.fontFamilyIcon
    font.pixelSize: 18
    font.variableAxes: filled ? ({ "FILL": 1 }) : ({})
    renderType: Text.NativeRendering
    font.hintingPreference: Font.PreferNoHinting
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    color: Theme.text
}
