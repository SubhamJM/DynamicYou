pragma ComponentBehavior: Bound
import QtQuick
import "../"
Item {
    id: mark
    required property int number
    required property bool selected
    required property color ink
    property real dot: 7
    property real length: 28
    readonly property string style: Prefs.islandWorkspace
    readonly property bool liquid: style === "liquid"
    readonly property bool numeric: style === "numbers"
    Rectangle {
        anchors.centerIn: parent
        width: mark.numeric ? 21 : mark.style === "dashes" ? (mark.selected ? 20 : 11)
            : mark.liquid ? (mark.selected ? 31 : 10) : mark.selected ? mark.length : mark.dot
        height: mark.numeric ? 21 : mark.style === "dashes" ? 3 : mark.liquid ? (mark.selected ? 13 : 7) : mark.dot
        radius: height / 2
        color: mark.numeric && !mark.selected ? "transparent" : mark.ink
        Behavior on width { NumberAnimation { duration: Theme.ms(184); easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: Theme.ms(180); easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 120 } }
        Rectangle {
            visible: mark.liquid && mark.selected
            anchors.top: parent.top; anchors.horizontalCenter: parent.horizontalCenter
            anchors.topMargin: 2
            width: parent.width*0.66; height: 2; radius: 1; color: "#85ffffff"
        }
    }
    Text {
        visible: mark.numeric
        anchors.centerIn: parent
        text: mark.number
        font.family: Theme.numericFamily
        font.pixelSize: 12
        color: mark.selected ? Theme.onAccent : mark.ink
        renderType: Text.NativeRendering
    }
}
