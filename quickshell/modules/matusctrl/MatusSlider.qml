pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../"
import "../matusnip" as Matus

// M3 Expressive Horizontal Slider ported from Matushell's MatusSlider + Zenith bar styling:
// - Split track by default, or a continuous rail beside the icon with insetHandle
// - Vertical pill handle that thins and widens gap during drag (FastSpatial)
// - Inset clickable icon with contrast adaptation
// - Trailing endDot and optional tabular percentage readout
Item {
    id: root

    // --- Public API ---
    property real value: 0.5
    property bool valueReady: true
    property bool animateValueChanges: true
    property string icon: "volume_up"
    property string percentText: ""
    property bool active: true
    property bool muted: false
    property bool iconClickable: true
    property bool showEndDot: false
    property bool insetHandle: false
    property real trackHeight: 36
    property real handleHeight: 44
    property real cornerRadius: 15
    property color accentColor: Matus.Theming.primary
    property color onAccentColor: Matus.Theming.primaryOn
    property color inactiveColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
    property color inactiveHoverColor: Matus.Theming.surfaceContainerHighest

    // Drag / interaction state
    property real dragVal: -1
    readonly property alias hovered: trackMouse.containsMouse
    readonly property bool isPressed: trackMouse.pressed || root.dragVal >= 0
    readonly property real currentRatio: Math.max(0.0, Math.min(1.0, root.dragVal >= 0 ? root.dragVal : root.value))

    signal moved(real val, real dragVal)
    signal iconClicked()

    // --- Geometry & Motion ---
    property real animPosition: (root.valueReady && !root.muted) ? root.currentRatio : 0.0

    Behavior on animPosition {
        enabled: root.animateValueChanges && !root.isPressed
        Matus.MatusAnim {
            type: Matus.MatusAnim.DefaultSpatial
        }
    }

    property real _handleThickness: insetHandle ? (isPressed ? 4 : 3) : (isPressed ? 2 : 4)
    Behavior on _handleThickness {
        Matus.MatusAnim {
            type: Matus.MatusAnim.DefaultSpatial
        }
    }

    // A fixed inset keeps the thumb under the pointer throughout the drag.
    property real _handleGap: insetHandle ? trackHeight / 2 : (isPressed ? 7 : 5)
    Behavior on _handleGap {
        Matus.MatusAnim {
            type: Matus.MatusAnim.DefaultSpatial
        }
    }

    property real _liveHandleHeight: root.isPressed ? (root.handleHeight + 2) : root.handleHeight
    Behavior on _liveHandleHeight {
        Matus.MatusAnim {
            type: Matus.MatusAnim.FastSpatial
        }
    }

    // Keep the handle and pointer mapping clear of the clickable leading icon.
    readonly property real _iconLane: iconClickable && icon !== "" && width >= 80 ? 36 : 0
    readonly property real _mainAvailable: Math.max(0, width - _iconLane - (_handleGap * 2))
    readonly property real _handlePos: _iconLane + _handleGap + (Math.max(0, Math.min(1, animPosition)) * _mainAvailable)
    readonly property real _filledLength: !valueReady ? 0 : insetHandle
        ? Math.min(width, _handlePos + _handleGap) - _iconLane
        : Math.max(0, _handlePos - (_handleThickness / 2 + _handleGap))
    readonly property real _emptyLength: root.valueReady
        ? Math.max(0, (width - _handlePos) - (_handleThickness / 2 + _handleGap)) : width
    readonly property real _remainingOpacity: Math.max(0, Math.min(1, _emptyLength / 14))

    readonly property color _errorColor: (typeof Theme !== "undefined" && Theme.colors && Theme.colors.error)
        ? Theme.colors.error
        : Matus.Theming.error
    readonly property color _effectiveActive: root.muted
        ? root._errorColor
        : (root.active ? root.accentColor : Matus.Theming.outlineVariant)
    readonly property color _effectiveEmptyBg: trackMouse.containsMouse ? root.inactiveHoverColor : root.inactiveColor

    implicitHeight: Math.max(root.trackHeight, root.handleHeight)
    implicitWidth: 180

    // Left filled bar
    Rectangle {
        id: filledTrack
        z: root.insetHandle ? 1 : 0
        anchors.left: parent.left
        anchors.leftMargin: root.insetHandle ? root._iconLane : 0
        anchors.verticalCenter: parent.verticalCenter
        width: root._filledLength
        height: root.trackHeight
        visible: width > 0.5
        color: root._effectiveActive

        topLeftRadius: root.cornerRadius
        bottomLeftRadius: root.cornerRadius
        topRightRadius: root.insetHandle ? root.cornerRadius : 2
        bottomRightRadius: topRightRadius

        Behavior on color {
            Matus.MatusColorAnim {
                type: Matus.MatusAnim.FastEffects
            }
        }
    }

    // Right unfilled bar
    Rectangle {
        id: emptyTrack
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: root.insetHandle ? parent.width - root._iconLane : root._emptyLength
        height: root.trackHeight
        visible: width > 0.5
        color: root._effectiveEmptyBg

        topLeftRadius: root.insetHandle ? root.cornerRadius : 2
        bottomLeftRadius: topLeftRadius
        topRightRadius: root.cornerRadius
        bottomRightRadius: root.cornerRadius

        Behavior on color {
            Matus.MatusColorAnim {
                type: Matus.MatusAnim.FastEffects
            }
        }
    }

    // Signature MatusSlider endDot inside the unfilled tail
    Rectangle {
        id: endDot
        visible: root.showEndDot && root.active && !root.muted && width >= 1
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: parent.right
        anchors.rightMargin: Math.round(5 * root._remainingOpacity)
        width: Math.round(4 * root._remainingOpacity)
        height: width
        radius: width / 2
        color: root._effectiveActive
        opacity: root._remainingOpacity
    }

    // Expressive vertical pill handle
    Rectangle {
        id: handlePill
        z: root.insetHandle ? 1 : 0
        visible: root.valueReady
        width: root._handleThickness
        height: root._liveHandleHeight
        radius: width / 2
        x: Math.max(0, Math.min(parent.width - width, root._handlePos - width / 2))
        y: (parent.height - height) / 2
        color: root.insetHandle ? (root.muted ? Matus.Theming.errorOn : root.onAccentColor) : root._effectiveActive
        opacity: root.insetHandle && !root.hovered && !root.isPressed ? 0.65 : 1
        Behavior on opacity { Matus.MatusAnim { type: Matus.MatusAnim.FastEffects } }

        Behavior on color {
            Matus.MatusColorAnim {
                type: Matus.MatusAnim.FastEffects
            }
        }
    }

    // Inset clickable icon pocket (left edge)
    Item {
        id: iconWrap
        z: 4
        anchors.left: parent.left
        anchors.leftMargin: root.insetHandle ? 2 : 6
        anchors.verticalCenter: parent.verticalCenter
        width: 28
        height: 28
        visible: root.icon !== ""

        readonly property bool onFill: !root.insetHandle && root._filledLength >= 30

        Rectangle {
            anchors.fill: parent
            radius: 14
            color: !root.insetHandle && iconMouse.containsMouse
                ? (iconWrap.onFill ? Matus.Theming.withAlpha(root.onAccentColor, 0.14) : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.12))
                : "transparent"
            scale: iconMouse.pressed ? 0.88 : (iconMouse.containsMouse ? 1.06 : 1.0)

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
        }

        Loader {
            anchors.centerIn: parent
            sourceComponent: root.insetHandle ? levelIcon : fillIcon
        }
        Component {
            id: levelIcon
            HeaderActionIcon {
                name: root.icon
                size: 19
                ink: root.muted ? root._errorColor : root.valueReady ? Matus.Theming.surfaceOn : Matus.Theming.surfaceVariantOn
                transform: HoverLift {
                    hovered: iconMouse.containsMouse
                    pressed: iconMouse.pressed
                    distance: 0.65
                }
                Behavior on ink { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
            }
        }
        Component {
            id: fillIcon
            Matus.MatusIcon {
                text: root.icon
                fill: (iconWrap.onFill || root.muted) ? 1 : 0
                font.pixelSize: 18
                color: root.muted ? (iconWrap.onFill ? Matus.Theming.errorOn : root._errorColor)
                    : iconWrap.onFill ? root.onAccentColor : Matus.Theming.surfaceVariantOn
                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                Behavior on fill { Matus.MatusAnim { type: Matus.MatusAnim.FastEffects } }
            }
        }

        MouseArea {
            id: iconMouse
            anchors.fill: parent
            enabled: root.iconClickable
            hoverEnabled: true
            cursorShape: root.iconClickable ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: (mouse) => {
                mouse.accepted = true;
                root.iconClicked();
            }
        }
    }

    // Right percentage readout (fades in cleanly on hover/drag/mute so resting bar matches Zenith)
    Matus.MatusText {
        id: readout
        z: 4
        visible: root.percentText !== ""
        anchors.right: parent.right
        anchors.rightMargin: root.animPosition > 0.86 ? 16 : 12
        anchors.verticalCenter: parent.verticalCenter
        text: root.valueReady ? root.percentText : "—"
        size: 11
        weight: Matus.MatusText.Weight.Regular
        axes: ({ "wght": 460, "wdth": 100 })
        features: ({ "tnum": 1 })
        opacity: (root.hovered || root.isPressed || root.muted) ? 0.95 : 0.0
        readonly property bool coveredByFill: !root.muted && (root._filledLength >= root.width - 38)
        color: root.muted
            ? root._errorColor
            : (coveredByFill ? root.onAccentColor : Matus.Theming.surfaceVariantOn)

        Behavior on opacity {
            Matus.MatusAnim {
                type: Matus.MatusAnim.FastEffects
            }
        }
        Behavior on anchors.rightMargin {
            Matus.MatusAnim {
                type: Matus.MatusAnim.FastSpatial
            }
        }
        Behavior on color {
            Matus.MatusColorAnim {
                type: Matus.MatusAnim.FastEffects
            }
        }
    }

    // Track drag + scroll interaction
    MouseArea {
        id: trackMouse
        z: 2
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor

        function calcRatio(mx) {
            return Math.max(0.0, Math.min(1.0, (mx - root._iconLane - root._handleGap) / Math.max(1, root._mainAvailable)));
        }

        onPressed: (mouse) => {
            if (root._iconLane > 0 && mouse.x <= root._iconLane) {
                mouse.accepted = false;
                return;
            }
            root.dragVal = calcRatio(mouse.x);
            root.moved(root.dragVal, root.dragVal);
        }

        onPositionChanged: (mouse) => {
            if (!pressed || root.dragVal < 0)
                return;
            root.dragVal = calcRatio(mouse.x);
            root.moved(root.dragVal, root.dragVal);
        }

        function endDrag() {
            root.dragVal = -1;
            root.moved(root.currentRatio, -1);
        }

        onReleased: endDrag()
        onCanceled: endDrag()

        onWheel: (wheel) => {
            var step = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
            var next = Math.max(0.0, Math.min(1.0, root.currentRatio + step));
            root.moved(next, -1);
        }
    }
}
