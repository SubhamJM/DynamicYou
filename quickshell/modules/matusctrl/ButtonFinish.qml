pragma ComponentBehavior: Bound
import QtQuick
import "../matusnip" as Matus

Item {
    id: finish
    anchors.fill: parent
    required property bool pressed
    required property bool selected
    required property real corner
    property real topCorner: corner
    property real bottomCorner: corner
    Loader {
        anchors.fill: parent
        active: Matus.Theming.buttonStyle === "liquid" || Matus.Theming.buttonStyle === "pop"
        sourceComponent: Rectangle {
            readonly property bool pop: Matus.Theming.buttonStyle === "pop"
            topLeftRadius: finish.topCorner
            topRightRadius: finish.topCorner
            bottomLeftRadius: finish.bottomCorner
            bottomRightRadius: finish.bottomCorner
            border.width: 1
            border.color: pop ? "#85000000" : "#41ffffff"
            gradient: Gradient {
                GradientStop { position: 0; color: "#26ffffff" }
                GradientStop { position: 0.52; color: "transparent" }
                GradientStop { position: 0.88; color: "transparent" }
                GradientStop { position: 1; color: finish.pressed ? "#30000000" : Matus.Theming.buttonStyle === "pop" ? (finish.selected ? "#8c000000" : "#55000000") : "#1affffff" }
            }
        }
    }
}
