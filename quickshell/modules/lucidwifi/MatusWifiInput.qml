pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import "../matusnip" as Matus

// 1:1 Matus StyledTextInput outlined field (40px h, 10px radius, real ShapePath gap cut, password eye toggle)
Item {
    id: root

    property string label: ""
    property alias text: input.text
    property bool isPassword: false
    property bool revealed: false
    property bool isError: false
    property real radius: 10
    property color accentColor: Matus.Theming.primary
    // Kept for caller compatibility; border gap is truly transparent via ShapePath.
    property color surfaceBg: Matus.Theming.surfaceContainerHigh
    readonly property alias inputActiveFocus: input.activeFocus

    signal accepted

    function focusInput(): void {
        input.forceActiveFocus();
    }

    function blurInput(): void {
        input.focus = false;
    }

    function clear(): void {
        input.text = "";
        root.revealed = false;
    }

    implicitHeight: 40
    height: 40

    readonly property bool _hasLabel: root.label.length > 0
    readonly property bool _floated: input.activeFocus || input.text.length > 0 || input.inputMethodComposing
    readonly property real _labelScale: 11 / 14
    readonly property real _hPad: 14
    readonly property real _clampedRadius: Math.max(0, Math.min(root.radius, (height - borderPath.strokeWidth) / 2, (width - borderPath.strokeWidth) / 2))
    readonly property real _gapX: Math.min(Math.max(0, width - root._clampedRadius - borderPath.strokeWidth), Math.max(8, root._clampedRadius + borderPath.inset))
    readonly property real _maxRestingLabelW: Math.max(0, root.width - root._hPad - (root.isPassword ? 40 : root._hPad))
    readonly property real _maxFloatedLabelW: Math.max(0, (root.width - root._gapX - root._clampedRadius - borderPath.strokeWidth - 8) / root._labelScale)
    property real _floatT: root._floated ? 1 : 0
    Behavior on _floatT {
        Matus.MatusAnim {
            type: Matus.MatusAnim.DefaultEffects
        }
    }
    readonly property real _effectiveMaxLabelW: root._maxRestingLabelW + (root._maxFloatedLabelW - root._maxRestingLabelW) * root._floatT
    readonly property real _gapWidth: root._hasLabel
        ? Math.min(
            Math.max(0, root.width - root._gapX - root._clampedRadius - borderPath.strokeWidth),
            Math.min(floatingLabel.implicitWidth, floatingLabel.width) * root._labelScale + 8
        )
        : 0
    readonly property color _borderColor: {
        if (root.isError)
            return Matus.Theming.error;
        if (input.activeFocus)
            return root.accentColor;
        if (hoverHandler.hovered)
            return Matus.Theming.outline;
        return Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.45);
    }

    // Outlined border stroke with animated top-edge gap cut (transparent fill, zero seam patch)
    Shape {
        id: borderShape
        anchors.fill: parent
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            id: borderPath

            readonly property real inset: strokeWidth / 2
            property real gapScale: (root._hasLabel && root._floated) ? 1 : 0

            strokeWidth: (input.activeFocus || root.isError) ? 2 : 1
            strokeColor: root._borderColor
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: root._gapX + root._gapWidth * gapScale
            startY: inset

            PathLine {
                x: root.width - borderPath.inset - root._clampedRadius
                y: borderPath.inset
            }

            PathArc {
                x: root.width - borderPath.inset
                y: borderPath.inset + root._clampedRadius
                radiusX: root._clampedRadius
                radiusY: root._clampedRadius
            }

            PathLine {
                x: root.width - borderPath.inset
                y: root.height - borderPath.inset - root._clampedRadius
            }

            PathArc {
                x: root.width - borderPath.inset - root._clampedRadius
                y: root.height - borderPath.inset
                radiusX: root._clampedRadius
                radiusY: root._clampedRadius
            }

            PathLine {
                x: borderPath.inset + root._clampedRadius
                y: root.height - borderPath.inset
            }

            PathArc {
                x: borderPath.inset
                y: root.height - borderPath.inset - root._clampedRadius
                radiusX: root._clampedRadius
                radiusY: root._clampedRadius
            }

            PathLine {
                x: borderPath.inset
                y: borderPath.inset + root._clampedRadius
            }

            PathArc {
                x: borderPath.inset + root._clampedRadius
                y: borderPath.inset
                radiusX: root._clampedRadius
                radiusY: root._clampedRadius
            }

            PathLine {
                x: root._gapX
                y: borderPath.inset
            }

            Behavior on gapScale {
                Matus.MatusAnim {
                    type: Matus.MatusAnim.DefaultEffects
                }
            }

            Behavior on strokeWidth {
                Matus.MatusAnim {
                    type: Matus.MatusAnim.DefaultEffects
                }
            }

            Behavior on strokeColor {
                Matus.MatusColorAnim {
                    type: Matus.MatusAnim.DefaultEffects
                }
            }
        }
    }

    HoverHandler {
        id: hoverHandler
    }

    // Clicking padding around the text focuses the input
    TapHandler {
        cursorShape: Qt.IBeamCursor
        onTapped: input.forceActiveFocus()
    }

    TextInput {
        id: input
        anchors.left: parent.left
        anchors.leftMargin: root._hPad
        anchors.right: parent.right
        anchors.rightMargin: root.isPassword ? 40 : root._hPad
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        verticalAlignment: Text.AlignVCenter
        echoMode: (root.isPassword && !root.revealed) ? TextInput.Password : TextInput.Normal
        passwordCharacter: "•"
        color: Matus.Theming.surfaceOn
        selectionColor: Matus.Theming.withAlpha(root.accentColor, 0.4)
        selectedTextColor: Matus.Theming.surfaceOn
        font.family: Matus.Theming.fontFamily
        font.pixelSize: 14
        font.variableAxes: Matus.Theming.textAxes({ "wght": 400, "opsz": 18 })
        selectByMouse: true
        clip: true
        cursorDelegate: Rectangle {
            width: 2
            radius: 1
            color: root.isError ? Matus.Theming.error : root.accentColor
            visible: input.cursorVisible
        }
        onAccepted: root.accepted()
    }

    // Floating label: rests as placeholder, glides into the top border gap when floated
    Matus.MatusText {
        id: floatingLabel
        anchors.left: parent.left
        anchors.leftMargin: root._floated ? (root._gapX + 4) : root._hPad
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 0
        width: Math.min(implicitWidth, root._effectiveMaxLabelW)
        transformOrigin: Item.Left
        z: 2
        visible: root._hasLabel
        text: root.label
        elide: Text.ElideRight
        renderType: Text.QtRendering
        size: 14
        weight: Matus.MatusText.Weight.Regular
        axes: ({ "wght": 400, "opsz": 18 })
        scale: root._floated ? root._labelScale : 1
        color: root.isError
            ? Matus.Theming.error
            : (input.activeFocus
                ? Matus.Theming.surfaceOn
                : (root._floated
                    ? Matus.Theming.surfaceVariantOn
                    : Matus.Theming.withAlpha(Matus.Theming.surfaceVariantOn, 0.72)))

        states: [
            State {
                name: "floated"
                when: root._hasLabel && root._floated

                AnchorChanges {
                    target: floatingLabel
                    anchors.verticalCenter: root.top
                }
                PropertyChanges {
                    floatingLabel.anchors.verticalCenterOffset: borderPath.inset
                }
            }
        ]

        transitions: [
            Transition {
                AnchorAnimation {
                    duration: Matus.MatusMotion.durationDefaultEffects
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Matus.MatusMotion.curveDefaultEffects
                }
            }
        ]

        Behavior on anchors.leftMargin {
            Matus.MatusAnim {
                type: Matus.MatusAnim.DefaultEffects
            }
        }

        Behavior on scale {
            Matus.MatusAnim {
                type: Matus.MatusAnim.DefaultEffects
            }
        }

        Behavior on color {
            Matus.MatusColorAnim {
                type: Matus.MatusAnim.DefaultEffects
            }
        }
    }

    // Password visibility toggle button with circular hover/press backdrop and uniform press scale
    Item {
        id: eyeBtn
        visible: root.isPassword
        z: 3
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        width: 28
        height: 28
        scale: eyeArea.containsPress ? 0.90 : 1.0

        Behavior on scale {
            NumberAnimation {
                duration: 140
                easing.type: Easing.OutCubic
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: eyeArea.containsPress
                ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.12)
                : (eyeArea.containsMouse
                    ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.08)
                    : "transparent")

            Behavior on color {
                Matus.MatusColorAnim {
                    type: Matus.MatusAnim.FastEffects
                }
            }
        }

        Matus.MatusIcon {
            anchors.centerIn: parent
            text: root.revealed ? "visibility_off" : "visibility"
            font.pixelSize: 16
            fill: 0
            color: eyeArea.containsMouse
                ? Matus.Theming.surfaceOn
                : Matus.Theming.surfaceVariantOn

            Behavior on color {
                Matus.MatusColorAnim {
                    type: Matus.MatusAnim.FastEffects
                }
            }
        }

        MouseArea {
            id: eyeArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: function (mouse) {
                mouse.accepted = true;
            }
            onClicked: function (mouse) {
                mouse.accepted = true;
                root.revealed = !root.revealed;
            }
        }
    }
}
