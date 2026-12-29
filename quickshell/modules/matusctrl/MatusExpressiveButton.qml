pragma ComponentBehavior: Bound

import "../ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../"
import "../matusnip" as Matus

// Zenith + Matushell Expressive Action Button (for Scan, Connect, Forget, Tools):
// - Pill (height / 2) at rest -> Squircle (squareRadius) when active -> Tight (pressedRadius) on press
// - FastSpatial spring curves on corner morph, scale (1.02 / 0.97), and hover nudge (-1.5px)
// - M3 state layer + GLSL MatusRipple + clean non-bold Zenith typography
Rectangle {
    id: root

    property string iconName: ""
    property string text: ""
    property bool showText: true
    property string trailingText: ""
    property bool active: false
    property bool spinning: false
    property bool chipIcon: false    // Renders icon inside an inner rounded square when inactive
    property color accentColor: Matus.Theming.primary
    property color onAccentColor: Matus.Theming.primaryOn
    property color inactiveColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
    property color trailingColor: root.active ? root.onAccentColor : root.accentColor

    property real buttonHeight: 40
    property real squareRadius: ButtonShape.selected(height)
    property real pressedRadius: ButtonShape.pressed(height)
    property bool motionEnabled: true
    property bool fixedRounding: false
    property real fixedRadius: 14
    property int fontSize: 13
    property int fontWeightAxis: 460
    property int iconSize: 17
    property bool centered: true
    property real horizontalPadding: 14
    property bool acceptRightClick: false

    readonly property bool isPressed: ma.containsPress
    readonly property bool isHovered: ma.containsMouse
    readonly property real targetRadius: Matus.Theming.buttonRadius(baseRadius,height,isPressed)
    readonly property real baseRadius: {
        if (root.isPressed)
            return root.pressedRadius;
        if (root.fixedRounding)
            return root.fixedRadius;
        if (root.active)
            return root.squareRadius;
        return root.height / 2;
    }

    signal clicked()
    signal rightClicked()

    implicitHeight: root.buttonHeight
    implicitWidth: contentRow.implicitWidth + root.horizontalPadding * 2
    topLeftRadius: targetRadius
    topRightRadius: targetRadius
    bottomLeftRadius: targetRadius
    bottomRightRadius: targetRadius

    color: Matus.Theming.buttonFill(root.active ? root.accentColor : root.inactiveColor,root.active,root.isHovered)
    opacity: root.enabled ? 1.0 : Matus.Theming.opacityDisabled
    ButtonFinish {
        pressed: root.isPressed
        selected: root.active
        corner: root.targetRadius
    }
    border.width: 0

    // Radio panels keep the label stationary and use corner and color feedback.
    scale: root.enabled && root.motionEnabled ? (root.isPressed ? 0.985 : ((Matus.Theming.buttonLift && !root.fixedRounding && root.isHovered) ? 1.01 : 1.0)) : 1.0
    transformOrigin: Item.Center

    transform: Translate {
        y: root.enabled && root.motionEnabled ? (root.isPressed ? 0.5 : ((Matus.Theming.buttonLift && !root.fixedRounding && root.isHovered) ? -0.75 : 0)) : 0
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

    // M3 state layer
    Rectangle {
        anchors.fill: parent
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
        readonly property color inkColor: root.active ? root.onAccentColor : Matus.Theming.surfaceOn
        readonly property real layerAlpha: root.isPressed ? Matus.Theming.opacityPress : (root.isHovered ? Matus.Theming.opacityHover : 0)
        color: Matus.Theming.withAlpha(inkColor, layerAlpha)

        Behavior on color {
            Matus.MatusColorAnim {
                type: Matus.MatusAnim.FastEffects
            }
        }
    }

    // GLSL Ripple
    Matus.MatusRipple {
        id: ripple
        anchors.fill: parent
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
        rippleColor: root.active ? root.onAccentColor : root.accentColor
    }

    RowLayout {
        id: contentRow
        anchors.fill: parent
        anchors.leftMargin: (root.chipIcon && !root.active) ? 10 : root.horizontalPadding
        anchors.rightMargin: root.horizontalPadding
        spacing: 10
        z: 2

        Item {
            Layout.fillWidth: true
            visible: root.centered && root.trailingText === ""
        }

        // Optional circular icon badge (matching concentric curved pills)
        Rectangle {
            visible: root.iconName !== "" && root.chipIcon
            Layout.preferredWidth: 34
            Layout.preferredHeight: 34
            Layout.alignment: Qt.AlignVCenter
            radius: width / 2
            color: root.active
                ? Matus.Theming.withAlpha(root.onAccentColor, 0.16)
                : root.accentColor

            Behavior on color {
                Matus.MatusColorAnim {
                    type: Matus.MatusAnim.FastEffects
                }
            }

            Matus.MatusIcon {
                anchors.centerIn: parent
                text: root.iconName
                fill: 1
                font.pixelSize: root.iconSize
                color: root.onAccentColor

                RotationAnimator on rotation {
                    running: root.spinning
                    loops: Animation.Infinite
                    from: 0
                    to: 360
                    duration: Matus.MatusMotion.durationExtraLong4
                    onRunningChanged: {
                        if (!running)
                            parent.rotation = 0;
                    }
                }
            }
        }

        // Plain inline icon
        Matus.MatusIcon {
            visible: root.iconName !== "" && !root.chipIcon
            Layout.alignment: Qt.AlignVCenter
            text: root.iconName
            fill: root.active ? 1 : 0
            font.pixelSize: root.iconSize
            color: root.active ? root.onAccentColor : Matus.Theming.surfaceVariantOn

            RotationAnimator on rotation {
                running: root.spinning
                loops: Animation.Infinite
                from: 0
                to: 360
                duration: Matus.MatusMotion.durationExtraLong4
                onRunningChanged: {
                    if (!running)
                        rotation = 0;
                }
            }

            Behavior on color {
                Matus.MatusColorAnim {
                    type: Matus.MatusAnim.FastEffects
                }
            }
        }

        Matus.MatusText {
            visible: root.showText && root.text !== ""
            Layout.fillWidth: !root.centered || root.trailingText !== ""
            Layout.alignment: Qt.AlignVCenter
            text: root.text
            size: root.fontSize
            weight: Matus.MatusText.Weight.Regular
            axes: ({ "wght": root.fontWeightAxis, "wdth": 100 })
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
            visible: root.trailingText !== ""
            Layout.alignment: Qt.AlignVCenter
            text: root.trailingText
            size: 12
            weight: Matus.MatusText.Weight.Regular
            axes: ({ "wght": 500, "wdth": 100 })
            color: root.trailingColor

            Behavior on color {
                Matus.MatusColorAnim {
                    type: Matus.MatusAnim.FastEffects
                }
            }
        }

        Item {
            Layout.fillWidth: true
            visible: root.centered && root.trailingText === ""
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: root.acceptRightClick ? (Qt.LeftButton | Qt.RightButton) : Qt.LeftButton
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPressed: (mouse) => {
            if (root.enabled)
                ripple.triggerRipple(mouse.x, mouse.y);
        }
        onClicked: (mouse) => {
            if (!root.enabled)
                return;
            if (root.acceptRightClick && (mouse.button === Qt.RightButton || (mouse.modifiers & Qt.ShiftModifier) !== 0))
                root.rightClicked();
            else
                root.clicked();
        }
    }
}
