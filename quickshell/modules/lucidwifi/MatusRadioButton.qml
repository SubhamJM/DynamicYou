pragma ComponentBehavior: Bound

import QtQuick
import "../matusnip" as Matus

Rectangle {
    id: pill

    property string text: ""
    property color fillColor: Matus.Theming.primary
    property color textColor: Matus.Theming.primaryOn

    Accessible.name: text
    Accessible.role: Accessible.Button
    Accessible.onPressAction: if (enabled) pill.clicked()
    signal clicked

    height: 32
    implicitHeight: 32
    implicitWidth: Math.max(76, pillLabel.implicitWidth + 32)
    radius: (pill.enabled && pillArea.containsPress) ? 12 : height / 2
    color: pill.enabled
        ? pill.fillColor
        : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.10)

    Behavior on radius {
        NumberAnimation {
            duration: 140
            easing.type: Easing.OutCubic
        }
    }
    Behavior on color {
        Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
    }

    Rectangle {
        anchors.fill: parent
        radius: pill.radius
        color: Matus.Theming.withAlpha(
            pill.textColor,
            pill.enabled ? (pillArea.containsPress ? 0.12 : (pillArea.containsMouse ? 0.08 : 0)) : 0
        )

        Behavior on color {
            Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
        }
    }

    Matus.MatusRipple {
        id: pillRipple
        anchors.fill: parent
        cornerRadius: pill.radius
        enabled: pill.enabled
        rippleColor: pill.textColor
    }

    Matus.MatusText {
        id: pillLabel
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignHCenter
        text: pill.text
        color: pill.enabled
            ? pill.textColor
            : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.48)
        size: 14
        axes: ({ "wght": 400, "opsz": 18 })
        elide: Text.ElideRight
        z: 1

        Behavior on color {
            Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
        }
    }

    MouseArea {
        id: pillArea
        anchors.fill: parent
        hoverEnabled: true
        enabled: pill.enabled
        cursorShape: pill.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPressed: function (mouse) {
            pillRipple.triggerRipple(mouse.x, mouse.y);
        }
        onClicked: pill.clicked()
    }
}
