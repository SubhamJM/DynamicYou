pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import "../matusnip" as Matus

// 1:1 Matus MatusFadeEffect (vertical edge fade mask for Flickable scroll views)
MultiEffect {
    id: root

    required property var view

    property real fadeAmount: 0.15
    property bool fadeTop: false
    property bool fadeBottom: true

    property real _startFadeOpacity: (root.fadeTop && root.view && root.view.visibleArea.yPosition > 0.0) ? 0.0 : 1.0
    property real _endFadeOpacity: (root.fadeBottom && root.view && (root.view.visibleArea.yPosition + root.view.visibleArea.heightRatio) < 0.999) ? 0.0 : 1.0

    maskEnabled: true
    maskThresholdMin: 0.5
    maskSpreadAtMin: 1.0
    maskSource: mask

    Rectangle {
        id: mask
        anchors.fill: parent
        visible: false
        layer.enabled: Boolean(root.view && root.view.visible && root.view.layer.enabled)

        gradient: Gradient {
            orientation: Gradient.Vertical

            GradientStop {
                position: 0.0
                color: Qt.rgba(0.0, 0.0, 0.0, root._startFadeOpacity)
            }
            GradientStop {
                position: root.fadeAmount
                color: Qt.rgba(0.0, 0.0, 0.0, 1.0)
            }
            GradientStop {
                position: 1.0 - root.fadeAmount
                color: Qt.rgba(0.0, 0.0, 0.0, 1.0)
            }
            GradientStop {
                position: 1.0
                color: Qt.rgba(0.0, 0.0, 0.0, root._endFadeOpacity)
            }
        }
    }

    Behavior on _startFadeOpacity {
        Matus.MatusAnim {
            type: Matus.MatusAnim.SlowEffects
        }
    }

    Behavior on _endFadeOpacity {
        Matus.MatusAnim {
            type: Matus.MatusAnim.SlowEffects
        }
    }
}
