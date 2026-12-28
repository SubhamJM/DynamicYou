pragma ComponentBehavior: Bound

import "../ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../"
import "../matusnip" as Matus

// Zenith + Matushell Expressive Quick Tile (Wi-Fi, Bluetooth, Audio Output, Screen Record):
// - Active state morphs to a solid accent squircle (radius 16) with onAccent ink
// - Fixed icon and label positions across connection states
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
    property bool connectivity: false
    property bool splitAction: true
    property bool showChevron: false
    property string trailingIcon: showChevron ? "chevron_right" : ""
    property color accentColor: Matus.Theming.primary
    property color onAccentColor: Matus.Theming.primaryOn
    property color inactiveColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

    property real squareRadius: 18
    property real pressedRadius: ButtonShape.pressed(height)
    property real hoverScale: 1.01
    property real pressScale: 0.985
    property real nudgeY: -0.75

    readonly property bool isPressed: bodyMouse.containsPress || iconMouse.containsPress
    readonly property bool isHovered: bodyMouse.containsMouse || iconMouse.containsMouse
    readonly property real targetRadius: Matus.Theming.buttonRadius(baseRadius,height,isPressed)
    readonly property real baseRadius: {
        if (root.isPressed)
            return root.pressedRadius;
        return root.squareRadius;
    }

    signal clicked()
    signal iconClicked()

    implicitHeight: 52
    implicitWidth: 184
    topLeftRadius: targetRadius
    topRightRadius: targetRadius
    bottomLeftRadius: targetRadius
    bottomRightRadius: targetRadius

    color: root.connectivity
        ? "transparent"
        : (Matus.Theming.buttonFill(root.active ? root.accentColor : root.inactiveColor,root.active,root.isHovered))
    ButtonFinish {
        pressed: root.isPressed
        selected: root.active
        corner: root.targetRadius
        visible: !root.connectivity
    }
    border.width: 0

    scale: root.connectivity ? 1.0 : (root.isPressed ? root.pressScale : (Matus.Theming.buttonLift && root.isHovered ? root.hoverScale : 1.0))
    transformOrigin: Item.Center

    transform: Translate {
        y: root.isPressed ? 0.5 : (Matus.Theming.buttonLift && root.isHovered ? root.nudgeY : 0)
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
        visible: !root.connectivity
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
        visible: !root.connectivity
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
        visible: !root.connectivity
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
        visible: !root.connectivity
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: root.connectivity ? 10 : 12
        spacing: 10
        z: 2

        Rectangle {
            id: iconBadge
            readonly property real badgeSize: Math.min(36, root.height - 12)
            Layout.preferredWidth: badgeSize
            Layout.preferredHeight: badgeSize
            Layout.alignment: Qt.AlignVCenter
            radius: width / 2

            color: {
                if (root.active) {
                    return iconMouse.containsMouse
                        ? Matus.Theming.withAlpha(root.onAccentColor, root.connectivity ? 0.22 : 0.14)
                        : Matus.Theming.withAlpha(root.onAccentColor, root.connectivity ? 0.13 : 0.07);
                }
                if (root.chipLit) {
                    return iconMouse.containsMouse
                        ? Matus.Theming.mix(Matus.Theming.surfaceOn, root.accentColor, 0.12)
                        : root.accentColor;
                }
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
                color: root.active ? root.onAccentColor : root.chipLit
                    ? root.onAccentColor : (root.connectivity ? Matus.Theming.surfaceVariantOn : Matus.Theming.surfaceOn)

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
                size: root.connectivity ? 13 : 14
                weight: Matus.MatusText.Weight.Regular
                axes: ({ "wght": root.connectivity ? 560 : 530, "wdth": 100 })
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
                size: root.connectivity ? 11 : 12
                weight: Matus.MatusText.Weight.Regular
                axes: ({ "wght": 410, "wdth": 100 })
                color: root.active
                    ? Matus.Theming.withAlpha(root.onAccentColor, 0.86)
                    : (root.connectivity && root.chipLit
                        ? Matus.Theming.withAlpha(root.accentColor, 0.92)
                        : Matus.Theming.surfaceVariantOn)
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

    // ========================================================
    // CONNECTIVITY SPLIT-CAPSULE (Material 3 Expressive / ColorOS)
    // Left half = dedicated power toggle cap (morphs pill <-> squircle)
    // Right half = detail drawer trigger with 3px precision seam
    // ========================================================
    RowLayout {
        id: splitRow
        visible: root.connectivity
        anchors.fill: parent
        spacing: 3

        readonly property real restOuterR: root.active ? ButtonShape.selected(height) : (root.chipLit ? root.squareRadius : height / 2)

        // 1. Left Power Toggle Cap
        Rectangle {
            id: leftCap
            readonly property bool capPressed: capMouse.containsPress
            readonly property bool capHovered: capMouse.containsMouse
            readonly property real outerR: capPressed ? root.pressedRadius : splitRow.restOuterR
            readonly property real innerR: capPressed ? 5 : 6

            Layout.preferredWidth: 50
            Layout.fillHeight: true
            topLeftRadius: outerR
            bottomLeftRadius: outerR
            topRightRadius: innerR
            bottomRightRadius: innerR

            color: (root.active || root.chipLit) ? root.accentColor : root.inactiveColor
            scale: capPressed ? 0.96 : 1.0
            transformOrigin: Item.Center

            Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
            Behavior on topLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
            Behavior on bottomLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
            Behavior on topRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
            Behavior on bottomRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

            Rectangle {
                anchors.fill: parent
                topLeftRadius: leftCap.topLeftRadius
                bottomLeftRadius: leftCap.bottomLeftRadius
                topRightRadius: leftCap.topRightRadius
                bottomRightRadius: leftCap.bottomRightRadius
                readonly property color ink: (root.active || root.chipLit) ? root.onAccentColor : Matus.Theming.surfaceOn
                readonly property real alpha: leftCap.capPressed ? Matus.Theming.opacityPress : (leftCap.capHovered ? Matus.Theming.opacityHover : 0)
                color: Matus.Theming.withAlpha(ink, alpha)
                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
            }

            Matus.MatusRipple {
                id: capRipple
                anchors.fill: parent
                topLeftRadius: leftCap.topLeftRadius
                bottomLeftRadius: leftCap.bottomLeftRadius
                topRightRadius: leftCap.topRightRadius
                bottomRightRadius: leftCap.bottomRightRadius
                rippleColor: (root.active || root.chipLit) ? root.onAccentColor : root.accentColor
            }

            Matus.MatusIcon {
                anchors.centerIn: parent
                text: root.icon
                fill: (root.active || root.chipLit) ? 1 : 0
                font.pixelSize: 21
                color: (root.active || root.chipLit) ? root.onAccentColor : Matus.Theming.surfaceVariantOn

                Behavior on fill { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
            }

            MouseArea {
                id: capMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: (mouse) => capRipple.triggerRipple(mouse.x, mouse.y)
                onClicked: root.iconClicked()
            }
        }

        // 2. Right Details Body
        Rectangle {
            id: rightBody
            readonly property bool bodyPressed: detailMouse.containsPress
            readonly property bool bodyHovered: detailMouse.containsMouse
            readonly property real outerR: bodyPressed ? root.pressedRadius : splitRow.restOuterR
            readonly property real innerR: bodyPressed ? 5 : 6

            Layout.fillWidth: true
            Layout.fillHeight: true
            topLeftRadius: innerR
            bottomLeftRadius: innerR
            topRightRadius: outerR
            bottomRightRadius: outerR

            color: root.active
                ? Matus.Theming.mix(root.accentColor, root.inactiveColor, 0.90)
                : (root.chipLit
                    ? Matus.Theming.mix(root.accentColor, root.inactiveColor, 0.06)
                    : root.inactiveColor)
            border.width: (root.chipLit && !root.active) ? 1 : 0
            border.color: Matus.Theming.withAlpha(root.accentColor, 0.18)

            scale: bodyPressed ? 0.985 : 1.0
            transformOrigin: Item.Center

            Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
            Behavior on topLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
            Behavior on bottomLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
            Behavior on topRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
            Behavior on bottomRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

            Rectangle {
                anchors.fill: parent
                topLeftRadius: rightBody.topLeftRadius
                bottomLeftRadius: rightBody.bottomLeftRadius
                topRightRadius: rightBody.topRightRadius
                bottomRightRadius: rightBody.bottomRightRadius
                readonly property color ink: root.active ? root.onAccentColor : Matus.Theming.surfaceOn
                readonly property real alpha: rightBody.bodyPressed ? Matus.Theming.opacityPress : (rightBody.bodyHovered ? Matus.Theming.opacityHover : 0)
                color: Matus.Theming.withAlpha(ink, alpha)
                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
            }

            Matus.MatusRipple {
                id: detailRipple
                anchors.fill: parent
                topLeftRadius: rightBody.topLeftRadius
                bottomLeftRadius: rightBody.bottomLeftRadius
                topRightRadius: rightBody.topRightRadius
                bottomRightRadius: rightBody.bottomRightRadius
                rippleColor: root.active ? root.onAccentColor : root.accentColor
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 9
                spacing: 3
                z: 2

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 2

                    Matus.MatusText {
                        Layout.fillWidth: true
                        text: root.title
                        size: root.subtitle === "" ? 14 : 13
                        weight: Matus.MatusText.Weight.Regular
                        axes: ({ "wght": root.subtitle === "" ? 580 : 600, "wdth": 96 })
                        color: root.active ? root.onAccentColor : Matus.Theming.surfaceOn
                        elide: Text.ElideMiddle
                        maximumLineCount: 1
                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                    }

                    Matus.MatusText {
                        Layout.fillWidth: true
                        visible: root.subtitle !== ""
                        text: root.subtitle
                        size: 12
                        weight: Matus.MatusText.Weight.Regular
                        axes: ({ "wght": root.chipLit && !root.active ? 500 : (root.active ? 450 : 420), "wdth": 96 })
                        color: root.active
                            ? Matus.Theming.withAlpha(root.onAccentColor, 0.80)
                            : (root.chipLit
                                ? Matus.Theming.withAlpha(root.accentColor, 0.95)
                                : Matus.Theming.surfaceVariantOn)
                        elide: Text.ElideMiddle
                        maximumLineCount: 1
                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                    }
                }

                Matus.MatusIcon {
                    visible: root.trailingIcon !== ""
                    Layout.alignment: Qt.AlignVCenter
                    text: root.trailingIcon
                    font.pixelSize: 16
                    opacity: root.active ? 0.80 : (root.chipLit ? 0.78 : 0.55)
                    color: root.active
                        ? root.onAccentColor
                        : (root.chipLit
                            ? Matus.Theming.withAlpha(root.accentColor, 0.88)
                            : Matus.Theming.surfaceVariantOn)
                    transform: Translate {
                        x: rightBody.bodyHovered ? 1.5 : 0
                        Behavior on x { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    }
                    Behavior on opacity { Matus.MatusAnim { type: Matus.MatusAnim.FastEffects } }
                    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                }
            }

            MouseArea {
                id: detailMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: root.splitAction ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
                onPressed: (mouse) => {
                    if (mouse.button === Qt.LeftButton || mouse.button === Qt.RightButton)
                        detailRipple.triggerRipple(mouse.x, mouse.y);
                }
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton)
                        root.iconClicked();
                    else
                        root.clicked();
                }
            }
        }
    }
}
