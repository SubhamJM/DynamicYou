import QtQuick
import QtQuick.Shapes
import qs

Item {
    id: ring

    property real value: 0
    property real thickness: 8
    property bool dialMarks: false
    property color progressColor: Theme.accent
    property color trackColor: Qt.alpha(Theme.text, 0.08)

    readonly property real clamped: Math.max(0, Math.min(1, value))
    readonly property real radiusPx: Math.max(4, Math.min(width, height) / 2 - thickness / 2)

    Rectangle {
        visible: ring.dialMarks
        anchors.fill: parent
        radius: width / 2
        color: Qt.alpha(ring.progressColor, 0.085)
    }

    Repeater {
        model: ring.dialMarks ? 60 : 0

        Item {
            required property int index
            anchors.fill: parent
            rotation: index * 6

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: (ring.height - ring.radiusPx * 2) / 2 + ring.thickness + 4
                width: index % 5 ? 1 : 2
                height: index % 5 === 0 ? 9 : 3
                radius: 1
                color: index % 5 ? Qt.alpha(Theme.text, 0.26) : ring.progressColor
            }
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: ring.trackColor
            strokeWidth: ring.thickness
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: ring.radiusPx
                radiusY: ring.radiusPx
                startAngle: -90
                sweepAngle: 360
            }
        }

        ShapePath {
            strokeColor: ring.clamped > 0.001 ? ring.progressColor : "transparent"
            strokeWidth: ring.thickness
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: ring.radiusPx
                radiusY: ring.radiusPx
                startAngle: -90
                sweepAngle: 360 * ring.clamped
            }
        }
    }
}
