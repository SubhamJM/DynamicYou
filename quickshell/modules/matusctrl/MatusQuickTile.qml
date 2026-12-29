pragma ComponentBehavior: Bound

import "../ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../"
import "../matusnip" as Matus

// Keep input on the layout slot while the painted faces lift independently.
Item {
    id: root
    property alias border: tileFace.border

    // --- Public API ---
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    readonly property bool subtitleTruncated: !connectivity && subtitleText.truncated
    property bool active: false     // Full accent squircle surface
    property bool chipLit: false    // When !active, highlights the left icon badge in accent (Standby)
    property bool connectivity: false
    property bool bareIcon: false
    property bool grouped: false
    readonly property bool powered: active || chipLit
    readonly property color splitColor: powered ? accentColor : inactiveColor
    readonly property color splitInk: powered ? onAccentColor : Matus.Theming.surfaceOn
    property bool splitAction: true
    property bool showChevron: false
    property string trailingIcon: showChevron ? "chevron_right" : ""
    property color accentColor: Matus.Theming.primary
    property color onAccentColor: Matus.Theming.primaryOn
    property color inactiveColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

    property real squareRadius: 18
    property real topRadius: targetRadius
    property real bottomRadius: targetRadius
    property real pressedRadius: ButtonShape.pressed(height)
    property bool hoverTint: true
    property real hoverScale: 1.01
    property real pressScale: 0.985
    property real nudgeY: bareIcon ? -1 : -0.75

    readonly property bool iconHovered: splitAction && (connectivity ? capMouse.containsMouse : iconMouse.containsMouse)
    readonly property bool isPressed: connectivity ? capMouse.containsPress || detailMouse.containsPress
        : bodyMouse.containsPress || iconMouse.containsPress
    readonly property bool isHovered: connectivity ? capMouse.containsMouse || detailMouse.containsMouse
        : bodyMouse.containsMouse || iconMouse.containsMouse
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
    Rectangle {
        id: tileFace
        anchors.fill: parent
        visible: !root.connectivity
        topLeftRadius: root.topRadius
        topRightRadius: root.topRadius
        bottomLeftRadius: root.bottomRadius
        bottomRightRadius: root.bottomRadius

        color: Matus.Theming.buttonFill(root.active ? root.accentColor : root.inactiveColor,
            root.active, root.isHovered && !root.bareIcon && root.hoverTint)
        ButtonFinish {
            pressed: root.isPressed
            selected: root.active
            corner: root.targetRadius
            topCorner: tileFace.topLeftRadius
            bottomCorner: tileFace.bottomLeftRadius
            visible: !root.connectivity
        }
        border.width: 0

        scale: root.connectivity ? 1.0 : (root.isPressed ? root.pressScale : (Matus.Theming.buttonLift && root.isHovered ? root.hoverScale : 1.0))
        transformOrigin: Item.Center

        transform: HoverLift {
            hovered: root.isHovered
            pressed: root.isPressed
            distance: -root.nudgeY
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
            topLeftRadius: tileFace.topLeftRadius
            topRightRadius: tileFace.topRightRadius
            bottomLeftRadius: tileFace.bottomLeftRadius
            bottomRightRadius: tileFace.bottomRightRadius
            readonly property color inkColor: root.active ? root.onAccentColor : Matus.Theming.surfaceOn
            readonly property real stateAlpha: root.isPressed ? Matus.Theming.opacityPress : (root.isHovered && !root.bareIcon && root.hoverTint ? Matus.Theming.opacityHover : 0)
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
            topLeftRadius: tileFace.topLeftRadius
            topRightRadius: tileFace.topRightRadius
            bottomLeftRadius: tileFace.bottomLeftRadius
            bottomRightRadius: tileFace.bottomRightRadius
            rippleColor: root.active ? root.onAccentColor : root.accentColor
        }

        RowLayout {
            visible: !root.connectivity
            id: contents
            anchors.centerIn: parent
            width: root.bareIcon ? Math.min(implicitWidth, parent.width - 24) : parent.width - 22
            height: parent.height
            spacing: root.bareIcon ? 6 : 10
            z: 2

            Rectangle {
                id: iconBadge
                readonly property real badgeSize: root.bareIcon ? 30 : Math.min(root.grouped ? 34 : 36, root.height - 12)
                Layout.preferredWidth: badgeSize
                Layout.preferredHeight: badgeSize
                Layout.alignment: Qt.AlignVCenter
                radius: width / 2

                color: {
                    if (root.bareIcon)
                        return "transparent";
                    if (root.grouped) {
                        if (root.active) return Matus.Theming.withAlpha(root.onAccentColor, 0.10);
                        if (root.chipLit) return root.accentColor;
                        return Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.09);
                    }
                    if (root.active) {
                        return root.hoverTint && iconMouse.containsMouse
                            ? Matus.Theming.withAlpha(root.onAccentColor, root.connectivity ? 0.22 : 0.14)
                            : Matus.Theming.withAlpha(root.onAccentColor, root.connectivity ? 0.13 : 0.07);
                    }
                    if (root.chipLit) {
                        return root.hoverTint && iconMouse.containsMouse
                            ? Matus.Theming.mix(Matus.Theming.surfaceOn, root.accentColor, 0.12)
                            : root.accentColor;
                    }
                    return Matus.Theming.withAlpha(
                        Matus.Theming.surfaceOn,
                        root.hoverTint && iconMouse.containsMouse ? 0.16 : 0.08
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

                Loader {
                    anchors.centerIn: parent
                    active: !root.connectivity
                    sourceComponent: root.bareIcon || root.grouped ? toolIcon : badgeIcon
                }
                Component {
                    id: toolIcon
                    HeaderActionIcon {
                        name: root.icon
                        size: 20
                        ink: root.active || (root.grouped && root.chipLit) ? root.onAccentColor
                            : root.chipLit ? root.accentColor : Matus.Theming.surfaceOn
                        Behavior on ink { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                    }
                }
                Component {
                    id: badgeIcon
                    Matus.MatusIcon {
                        text: root.icon
                        fill: (root.active || root.chipLit) ? 1 : 0
                        font.pixelSize: Math.min(20, iconBadge.badgeSize - 4)
                        color: root.active || root.chipLit ? root.onAccentColor : Matus.Theming.surfaceOn
                        Behavior on fill { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                    }
                }

                MouseArea {
                    id: iconMouse
                    parent: root
                    x: contents.x + iconBadge.x + (iconBadge.width - width) / 2
                    y: (root.height - height) / 2
                    width: root.bareIcon || root.grouped ? 36 : iconBadge.width
                    height: width
                    z: 2
                    visible: !root.connectivity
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
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter
                spacing: root.grouped ? 2 : 1

                Matus.MatusText {
                    Layout.fillWidth: true
                    text: root.title
                    size: 14
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 12
                    weight: Matus.MatusText.Weight.Regular
                    axes: root.grouped ? ({ "wght": 575, "wdth": 97 })
                        : ({ "wght": root.bareIcon ? 500 : 530, "wdth": root.bareIcon ? 97 : 100 })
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
                    id: subtitleText
                    Layout.fillWidth: true
                    visible: root.subtitle !== ""
                    text: root.subtitle
                    size: root.bareIcon || root.grouped ? 11 : 12
                    textFormat: Text.PlainText
                    weight: Matus.MatusText.Weight.Regular
                    axes: root.grouped ? ({ "wght": 440, "wdth": 96 })
                        : ({ "wght": root.bareIcon ? 440 : 410, "wdth": 100 })
                    color: root.active
                        ? Matus.Theming.withAlpha(root.onAccentColor, 0.86)
                        : root.bareIcon || root.grouped ? Matus.Theming.withAlpha(Matus.Theming.surfaceVariantOn, 0.92)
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

        readonly property real restOuterR: Matus.Theming.buttonRadius(root.squareRadius, height, false)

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

            color: root.splitColor
            transform: HoverLift { hovered: leftCap.capHovered; pressed: leftCap.capPressed }
            scale: capPressed ? 0.98 : 1.0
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
                readonly property color ink: root.splitInk
                readonly property real alpha: leftCap.capPressed ? Matus.Theming.opacityPress : 0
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
                rippleColor: root.splitInk
            }

            Loader {
                anchors.centerIn: parent
                active: root.connectivity
                sourceComponent: HeaderActionIcon {
                    name: root.icon
                    size: 22
                    ink: root.splitInk
                    Behavior on ink { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                }
            }

            MouseArea {
                id: capMouse
                parent: root
                visible: root.connectivity
                x: leftCap.x
                width: leftCap.width
                height: root.height
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: (mouse) => capRipple.triggerRipple(mouse.x, mouse.y)
                onClicked: root.splitAction ? root.iconClicked() : root.clicked()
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

            color: root.splitColor
            border.width: root.activeFocus ? 2 : 0
            border.color: root.powered ? root.onAccentColor : root.accentColor
            // The label and its hit target stay anchored while the surface responds.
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
                readonly property color ink: root.splitInk
                readonly property real alpha: rightBody.bodyPressed ? Matus.Theming.opacityPress : 0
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
                rippleColor: root.splitInk
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 1
                z: 2

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 2

                    Matus.MatusText {
                        Layout.fillWidth: true
                        text: root.title
                        size: 14
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 12
                        weight: Matus.MatusText.Weight.Regular
                        axes: ({ "wght": 575, "wdth": 97 })
                        color: root.splitInk
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                    }

                    Matus.MatusText {
                        Layout.fillWidth: true
                        visible: root.subtitle !== ""
                        text: root.subtitle
                        size: 11
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 10
                        textFormat: Text.PlainText
                        weight: Matus.MatusText.Weight.Regular
                        axes: ({ "wght": 440, "wdth": 96 })
                        color: Matus.Theming.withAlpha(root.splitInk, 0.82)
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                    }
                }

                Matus.MatusIcon {
                    visible: root.trailingIcon !== ""
                    Layout.alignment: Qt.AlignVCenter
                    text: root.trailingIcon
                    font.pixelSize: 16
                    opacity: 0.78
                    color: root.splitInk
                    transform: Translate {
                        x: Matus.Theming.buttonLift && rightBody.bodyHovered ? 0.75 : 0
                        Behavior on x { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    }
                    Behavior on opacity { Matus.MatusAnim { type: Matus.MatusAnim.FastEffects } }
                    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                }
            }

            MouseArea {
                id: detailMouse
                parent: root
                visible: root.connectivity
                x: rightBody.x
                width: rightBody.width
                height: root.height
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
