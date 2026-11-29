pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../"
import "../matusnip" as Matus

// Zenith + Matushell Expressive Quick Tile (Wi-Fi, Bluetooth, Audio Output, Screen Record):
// - Active state morphs to a solid accent squircle (radius 16) with onAccent ink
// - Standby/Inactive state morphs to a full pill (height / 2) with an inner rounded-square icon badge
//   (matching Zenith's Wi-Fi vs Bluetooth pill + accent square icon badge look)
// - Press squeezes corners to tight radius (9), scale 0.97, FastSpatial spring curve,
//   hover upward nudge (-1.5px), and shader MatusRipple
Rectangle {
    id: root

    // --- Public API ---
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property bool active: false     // Full accent squircle surface
    property bool chipLit: false    // When !active, highlights the left icon badge in accent (Standby)
    property bool splitAction: true
    property bool showChevron: false
    property string trailingIcon: showChevron ? "chevron_right" : ""
    property color accentColor: Matus.Theming.primary
    property color onAccentColor: Matus.Theming.primaryOn
    property color inactiveColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

    property real squareRadius: 18
    property real pressedRadius: 10
    property real hoverScale: 1.01
    property real pressScale: 0.985
    property real nudgeY: -0.75

    readonly property bool isPressed: bodyMouse.containsPress || iconMouse.containsPress
    readonly property bool isHovered: bodyMouse.containsMouse || iconMouse.containsMouse
    readonly property real targetRadius: {
        if (root.isPressed)
            return root.pressedRadius;
        if (root.active)
            return root.squareRadius;
        return root.height / 2;
    }

    signal clicked()
    signal iconClicked()

    implicitHeight: 52
    implicitWidth: 184
    topLeftRadius: targetRadius
    topRightRadius: targetRadius
    bottomLeftRadius: targetRadius
    bottomRightRadius: targetRadius

    color: root.active ? root.accentColor : root.inactiveColor
    border.width: 0

    scale: root.isPressed ? root.pressScale : (root.isHovered ? root.hoverScale : 1.0)
    transformOrigin: Item.Center

    transform: Translate {
        y: root.isPressed ? 0.5 : (root.isHovered ? root.nudgeY : 0)
        Behavior on y {
            Matus.MatusAnim {
                type: Matus.MatusAnim.FastSpatial
            }
        }
    }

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
    Behavior on topLeftRadius {
        Matus.MatusAnim {
            type: Matus.MatusAnim.FastSpatial
        }
    }
    Behavior on topRightRadius {
        Matus.MatusAnim {
            type: Matus.MatusAnim.FastSpatial
        }
    }
    Behavior on bottomLeftRadius {
        Matus.MatusAnim {
            type: Matus.MatusAnim.FastSpatial
        }
    }
    Behavior on bottomRightRadius {
        Matus.MatusAnim {
            type: Matus.MatusAnim.FastSpatial
        }
    }

    // M3 State Layer (hover / press tint)
    Rectangle {
        anchors.fill: parent
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
        readonly property color inkColor: root.active ? root.onAccentColor : Matus.Theming.surfaceOn
        readonly property real stateAlpha: root.isPressed ? Matus.Theming.opacityPress : (root.isHovered ? Matus.Theming.opacityHover : 0)
        color: Matus.Theming.withAlpha(inkColor, stateAlpha)

        Behavior on color {
            Matus.MatusColorAnim {
                type: Matus.MatusAnim.FastEffects
            }
        }
    }

    // Matushell GLSL Shader Ripple
    Matus.MatusRipple {
        id: ripple
        anchors.fill: parent
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
        rippleColor: root.active ? root.onAccentColor : root.accentColor
    }

    // Body hit area (left-click opens details, right-click toggles state)
    MouseArea {
        id: bodyMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: root.splitAction ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
        onPressed: (mouse) => {
            if (mouse.button === Qt.LeftButton || mouse.button === Qt.RightButton)
                ripple.triggerRipple(mouse.x, mouse.y);
        }
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton)
                root.iconClicked();
            else
                root.clicked();
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.active && root.splitAction ? 14 : 6
        anchors.rightMargin: 12
        spacing: root.active && root.splitAction ? 11 : 10
        z: 2

        Behavior on anchors.leftMargin {
            Matus.MatusAnim {
                type: Matus.MatusAnim.FastSpatial
            }
        }

        // Left: Circular Icon Badge / Power Hotspot (concentric with full-pill container)
        Rectangle {
            id: iconBadge
            readonly property real badgeSize: root.active ? Math.min(32, root.height - 12) : root.height - 12
            Layout.preferredWidth: badgeSize
            Layout.preferredHeight: badgeSize
            Layout.alignment: Qt.AlignVCenter
            radius: width / 2

            color: {
                if (root.active) {
                    return iconMouse.containsMouse
                        ? Matus.Theming.withAlpha(root.onAccentColor, 0.14)
                        : "transparent";
                }
                if (root.chipLit)
                    return root.accentColor;
                return Matus.Theming.withAlpha(
                    Matus.Theming.surfaceOn,
                    iconMouse.containsMouse ? 0.16 : 0.08
                );
            }

            scale: iconMouse.containsPress ? 0.95 : (iconMouse.containsMouse ? 1.02 : 1.0)
            Behavior on scale {
                Matus.MatusAnim {
                    type: Matus.MatusAnim.FastSpatial
                }
            }
            Behavior on radius {
                Matus.MatusAnim {
                    type: Matus.MatusAnim.FastSpatial
                }
            }
            Behavior on color {
                Matus.MatusColorAnim {
                    type: Matus.MatusAnim.FastEffects
                }
            }

                Matus.MatusIcon {
                anchors.centerIn: parent
                text: root.icon
                fill: (root.active || root.chipLit) ? 1 : 0
                font.pixelSize: Math.min(20, iconBadge.badgeSize - 4)
                color: (root.active || root.chipLit) ? root.onAccentColor : Matus.Theming.surfaceOn

                Behavior on fill {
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

            MouseArea {
                id: iconMouse
                anchors.fill: parent
                enabled: root.splitAction
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                preventStealing: true
                onPressed: (mouse) => {
                    var p = mapToItem(root, mouse.x, mouse.y);
                    ripple.triggerRipple(p.x, p.y);
                }
                onClicked: (mouse) => {
                    mouse.accepted = true;
                    root.iconClicked();
                }
            }
        }

        // Middle: Two-line label stack (Zenith non-bold clean hierarchy)
        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 1

            Matus.MatusText {
                Layout.fillWidth: true
                text: root.title
                size: 14
                weight: Matus.MatusText.Weight.Regular
                axes: ({ "wght": 460, "wdth": 100 })
                color: root.active ? root.onAccentColor : Matus.Theming.surfaceOn
                elide: Text.ElideRight
                maximumLineCount: 1

                Behavior on color {
                    Matus.MatusColorAnim {
                        type: Matus.MatusAnim.FastEffects
                    }
                }
            }

            Matus.MatusText {
                Layout.fillWidth: true
                visible: root.subtitle !== ""
                text: root.subtitle
                size: 12
                weight: Matus.MatusText.Weight.Regular
                axes: ({ "wght": 410, "wdth": 100 })
                color: root.active
                    ? Matus.Theming.withAlpha(root.onAccentColor, 0.86)
                    : Matus.Theming.surfaceVariantOn
                elide: Text.ElideRight
                maximumLineCount: 1

                Behavior on color {
                    Matus.MatusColorAnim {
                        type: Matus.MatusAnim.FastEffects
                    }
                }
            }
        }

        // Trailing indicator
        Matus.MatusIcon {
            visible: root.trailingIcon !== ""
            Layout.alignment: Qt.AlignVCenter
            text: root.trailingIcon
            font.pixelSize: 16
            opacity: root.active ? 0.72 : 0.65
            color: root.active ? root.onAccentColor : Matus.Theming.surfaceVariantOn

            Behavior on color {
                Matus.MatusColorAnim {
                    type: Matus.MatusAnim.FastEffects
                }
            }
        }
    }
}
