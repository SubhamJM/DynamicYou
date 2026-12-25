pragma ComponentBehavior: Bound

import QtQuick
import Qt5Compat.GraphicalEffects as FX

Item {
    id: sky
    required property string kind
    readonly property bool wet: kind === "rain" || kind === "storm" || kind === "snow"
    readonly property bool snow: kind === "snow"
    clip: true

    // Stable positions across frames and across monitors. Only animate scene graph nodes.
    Repeater {
        model: sky.visible && sky.kind.endsWith("-night") ? 52 : 0
        delegate: Rectangle {
            required property int index
            x: ((index * 137 + 41) % 211) / 211 * sky.width
            y: ((index * index * 7 + 13) % 109) / 109 * sky.height * 0.44
            width: index % 5 ? 1.4 : 2.5
            height: width
            radius: width / 2
            color: LockPalette.ink
            SequentialAnimation on opacity {
                loops: Animation.Infinite
                OpacityAnimator { from: 0.16; to: 0.68; duration: 1800 + index * 53 }
                OpacityAnimator { from: 0.68; to: 0.16; duration: 1800 + index * 53 }
            }
        }
    }

    Repeater {
        model: sky.visible && sky.kind && !sky.kind.startsWith("clear") ? 5 : 0
        delegate: FX.RadialGradient {
            id: cloud
            required property int index
            width: sky.width * 0.58
            height: sky.height * (0.14 + 0.05 * (index % 3))
            horizontalRadius: width / 2
            verticalRadius: height / 2
            y: sky.height * (0.04 + ((index * 7) % 5) * 0.065)
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(LockPalette.ink, 0.105) }
                GradientStop { position: 1; color: Qt.alpha(LockPalette.ink, 0) }
            }
            readonly property real origin: sky.width * (index * 0.24 - 0.33)
            SequentialAnimation on x {
                loops: Animation.Infinite
                XAnimator { from: cloud.origin; to: cloud.origin + sky.width * 0.16; duration: 23000 + cloud.index * 3100 }
                XAnimator { from: cloud.origin + sky.width * 0.16; to: cloud.origin; duration: 23000 + cloud.index * 3100 }
            }
        }
    }

    Repeater {
        model: sky.visible && sky.wet ? 56 : 0
        delegate: Rectangle {
            id: drop
            required property int index
            width: sky.snow ? 2 + index % 3 : 1
            height: sky.snow ? width : 10 + index % 9
            radius: width / 2
            color: LockPalette.ink
            opacity: 0.09 + (index % 6) * 0.035
            x: sky.width * ((index * 37) % 57) / 57
            y: -height
            SequentialAnimation on y {
                PauseAnimation { duration: drop.index * (sky.snow ? 130 : 18) }
                YAnimator {
                    from: -drop.height
                    to: sky.height
                    duration: (sky.snow ? 8200 : 1050) + drop.index % 9 * (sky.snow ? 480 : 55)
                    loops: Animation.Infinite
                }
            }
        }
    }
}
