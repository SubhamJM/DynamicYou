import "ButtonShape.js" as ButtonShape
import QtQuick
import "../"
import "matusnip" as Matus

// Modular expressive icon button powered by Matushell MaterialShape + MatusRipple
// Preserves full IrisIconButton API across Calendar, Notes, TaskManager, Notifications, ToolDeck, and Battery.
Item {
    id: root

    // --- Public API ---
    property string glyph: ""
    property string icon: glyph
    property real iconSize: (typeof Theme !== "undefined" && Theme.iconSize) ? Theme.iconSize : 18
    property real glyphSize: iconSize
    property real fill: 0
    property bool active: false
    property bool flat: false
    property bool clickable: true
    property bool enabled: clickable
    property bool spinning: false
    property int spinDuration: 900
    property string fallbackSymbol: ""

    property real buttonSize: (typeof Theme !== "undefined" && Theme.iconBtnSize) ? Theme.iconBtnSize : 34
    property real buttonRadius: height / 2

    // Color tokens
    property color iconColor: root.active && !root.flat
        ? Matus.Theming.primaryOn
        : Matus.Theming.surfaceOn
    property color activeIconColor: Matus.Theming.primaryOn
    property var hoverIconColor: null

    property color backgroundColor: root.flat
        ? "transparent"
        : (root.active ? Matus.Theming.primary : Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55))
    property color backgroundHoverColor: root.flat
        ? Qt.rgba(Matus.Theming.surfaceOn.r, Matus.Theming.surfaceOn.g, Matus.Theming.surfaceOn.b, 0.12)
        : (root.active ? Qt.lighter(Matus.Theming.primary, 1.08) : Matus.Theming.surfaceContainerHighest)
    property color backgroundPressedColor: root.flat
        ? Qt.rgba(Matus.Theming.surfaceOn.r, Matus.Theming.surfaceOn.g, Matus.Theming.surfaceOn.b, 0.20)
        : (root.active ? Qt.darker(Matus.Theming.primary, 1.08) : Matus.Theming.surfaceContainerHighest)

    readonly property bool useCookieShape: root.buttonRadius >= (height / 2 - 2) && (!root.flat || mouseArea.containsMouse || root.active)

    signal clicked()
    signal rightClicked()

    implicitWidth: buttonSize
    implicitHeight: buttonSize
    width: buttonSize
    height: buttonSize

    scale: (!root.clickable || !root.enabled) ? 1.0 : (mouseArea.pressed ? 0.96 : (mouseArea.containsMouse ? 1.015 : 1.0))
    Behavior on scale {
        Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial }
    }

    // Circular / Cookie9Sided Expressive Shape Backdrop
    Matus.MaterialShape {
        id: cookieBg
        anchors.centerIn: parent
        width: parent.width
        height: parent.height
        visible: root.useCookieShape
        shape: (mouseArea.containsMouse && root.clickable && root.enabled) || root.active
            ? Matus.MaterialShape.Shape.Cookie9Sided
            : Matus.MaterialShape.Shape.Circle
        color: {
            if (!root.clickable || !root.enabled) return Qt.rgba(1, 1, 1, 0.03);
            if (mouseArea.pressed) return root.backgroundPressedColor;
            if (mouseArea.containsMouse) return root.backgroundHoverColor;
            return root.backgroundColor;
        }
        Behavior on color {
            Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
        }
    }

    // Fallback Rounded Rect Backdrop (for callers passing non-circular buttonRadius)
    Rectangle {
        id: flatFace
        anchors.fill: parent
        radius: mouseArea.containsPress ? Math.min(root.buttonRadius, ButtonShape.pressed(height)) : root.buttonRadius
        Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
        visible: !root.useCookieShape
        color: {
            if (!root.clickable || !root.enabled) return Qt.rgba(1, 1, 1, 0.03);
            if (mouseArea.pressed) return root.backgroundPressedColor;
            if (mouseArea.containsMouse) return root.backgroundHoverColor;
            return root.backgroundColor;
        }
        Behavior on color {
            Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
        }
    }

    // GLSL Shader Ripple
    Matus.MatusRipple {
        id: ripple
        anchors.fill: parent
        cornerRadius: root.useCookieShape ? root.buttonRadius : flatFace.radius
        rippleColor: root.active ? root.activeIconColor : Matus.Theming.primary
        z: 1
    }

    // Smart Iris Icon child
    IrisIcon {
        id: iconItem
        z: 2
        anchors.centerIn: parent
        icon: root.icon !== "" ? root.icon : root.glyph
        iconSize: root.iconSize
        fill: root.fill > 0 ? root.fill : (root.active ? 1 : 0)
        color: {
            if (!root.clickable || !root.enabled) return Qt.rgba(255, 255, 255, 0.3);
            if (mouseArea.containsMouse && root.hoverIconColor !== null) return root.hoverIconColor;
            if (root.active && !root.flat) return root.activeIconColor;
            return root.iconColor;
        }
        spinning: root.spinning
        spinDuration: root.spinDuration
        fallbackSymbol: root.fallbackSymbol
    }

    MouseArea {
        id: mouseArea
        z: 3
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.clickable && root.enabled
        cursorShape: (root.clickable && root.enabled) ? Qt.PointingHandCursor : Qt.ArrowCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: (mouse) => {
            if (root.clickable && root.enabled)
                ripple.triggerRipple(mouse.x, mouse.y);
        }
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                root.rightClicked();
            } else {
                root.clicked();
            }
        }
    }
}
