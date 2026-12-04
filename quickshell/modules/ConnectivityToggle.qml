import QtQuick
import QtQuick.Controls as Controls
import qs
import "matusnip" as Matus

// Matushell MatusToggleSwitch port (chunky morphing thumb + inline check + FastSpatial spring slide, borderless)
Controls.AbstractButton {
    id: toggle
    required property bool powered
    property var tone: Theme.toneFor("connectivity")

    property real _progress: powered ? 1 : 0
    onPoweredChanged: _progress = powered ? 1 : 0

    Behavior on _progress {
        Matus.MatusAnim {
            type: Matus.MatusAnim.FastSpatial
        }
    }

    implicitWidth: 50
    implicitHeight: 32
    hoverEnabled: true
    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: powered

    background: Rectangle {
        id: track
        anchors.centerIn: parent
        width: 48
        height: 26
        radius: 13
        clip: true
        border.width: 0
        color: toggle.powered
            ? toggle.tone.accent
            : (toggle.hovered
                ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.24)
                : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.16))
        opacity: toggle.enabled ? 1 : 0.45
        scale: toggle.down ? 0.94 : (toggle.hovered ? 1.03 : 1.0)

        Behavior on scale {
            Matus.MatusAnim {
                type: Matus.MatusAnim.FastSpatial
            }
        }
        Behavior on color {
            Matus.MatusColorAnim {
                type: Matus.MatusAnim.FastEffects
            }
        }

        Rectangle {
            id: thumb
            readonly property real clampedProgress: Math.min(1, Math.max(0, toggle._progress))
            readonly property real uncheckedSize: 14
            readonly property real checkedSize: 20
            readonly property real currentSize: uncheckedSize + (checkedSize - uncheckedSize) * clampedProgress
            readonly property real minX: 6
            readonly property real maxX: track.width - checkedSize - 3

            width: currentSize
            height: currentSize
            radius: height / 2
            anchors.verticalCenter: parent.verticalCenter
            x: minX + (maxX - minX) * toggle._progress
            color: toggle.powered ? toggle.tone.onAccent : Theme.alpha(Theme.text, 0.68)

            Matus.MatusIcon {
                anchors.centerIn: parent
                text: (toggle.powered && thumb.clampedProgress >= 0.85) ? "check" : (thumb.clampedProgress > 0.15 && thumb.clampedProgress < 0.85 ? "remove" : "")
                font.pixelSize: Math.round(thumb.currentSize * 0.68)
                fill: 1
                color: toggle.tone.accent
                opacity: Math.min(1, Math.max(0, (thumb.clampedProgress - 0.3) / 0.7))
            }

            Behavior on color {
                Matus.MatusColorAnim {
                    type: Matus.MatusAnim.FastEffects
                }
            }
        }
    }
}
