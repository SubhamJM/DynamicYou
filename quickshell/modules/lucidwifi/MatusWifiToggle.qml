pragma ComponentBehavior: Bound

import QtQuick
import "../matusnip" as Matus

// 1:1 Matus MatusToggleSwitch (47x29 track, 14->24 thumb, check glyph, FastSpatial thumb spring)
Rectangle {
    id: root

    property bool checked: false
    property color accentColor: Matus.Theming.primary
    property color accentFg: Matus.Theming.primaryOn
    property real _progress: root.checked ? 1 : 0

    readonly property real _leftMargin: 8
    readonly property real _rightMargin: 4
    readonly property real _minX: root._leftMargin
    readonly property real _maxX: root.width - thumb.checkedSize - root._rightMargin

    signal toggled
    activeFocusOnTab: true
    Keys.onPressed: event => {
        if (![Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) return;
        event.accepted = true;
        if (!event.isAutoRepeat) root.toggled();
    }
    Accessible.role: Accessible.CheckBox
    Accessible.checked: checked
    Accessible.onPressAction: if (enabled) root.toggled()

    width: 47
    height: 29
    implicitWidth: 47
    implicitHeight: 29
    radius: height / 2
    clip: true
    opacity: root.enabled ? 1.0 : Matus.Theming.opacityDisabled
    scale: (root.enabled && ma.containsPress) ? 0.95 : 1.0
    transformOrigin: Item.Center
    color: root.checked
        ? root.accentColor
        : Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.5)
    border.width: root.activeFocus ? 2 : root.checked ? 0 : 2
    border.color: root.activeFocus ? Matus.Theming.surfaceOn : Matus.Theming.withAlpha(Matus.Theming.outline, 0.5)

    Rectangle {
        id: thumb

        readonly property real uncheckedSize: 14
        readonly property real checkedSize: 24
        readonly property real clampedProgress: Math.min(1, Math.max(0, root._progress))
        readonly property real currentSize: uncheckedSize + (checkedSize - uncheckedSize) * clampedProgress
        readonly property string _icon: {
            if (root.checked && root._progress >= 0.85)
                return "check";
            if (root._progress > 0.1 && root._progress < 0.85)
                return "check_indeterminate_small";
            return "";
        }
        readonly property real _iconOpacity: Math.min(1, Math.max(0, (root._progress - 0.3) / 0.7))

        width: currentSize
        height: currentSize
        radius: height / 2
        anchors.verticalCenter: parent.verticalCenter
        x: root._minX + (root._maxX - root._minX) * root._progress
        color: root.checked
            ? root.accentFg
            : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.5)

        Matus.MatusIcon {
            anchors.centerIn: parent
            text: thumb._icon
            font.pixelSize: Math.round(thumb.currentSize * 0.65)
            color: root.accentColor
            opacity: thumb._iconOpacity
        }

        Behavior on color {
            Matus.MatusColorAnim {
                type: Matus.MatusAnim.FastEffects
            }
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: root.enabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.toggled()
    }

    Behavior on color {
        Matus.MatusColorAnim {
            type: Matus.MatusAnim.FastEffects
        }
    }

    Behavior on border.width {
        Matus.MatusAnim {
            type: Matus.MatusAnim.FastEffects
        }
    }

    Behavior on scale {
        NumberAnimation {
            duration: 140
            easing.type: Easing.OutCubic
        }
    }

    Behavior on _progress {
        Matus.MatusAnim {
            type: Matus.MatusAnim.FastSpatial
        }
    }
}
