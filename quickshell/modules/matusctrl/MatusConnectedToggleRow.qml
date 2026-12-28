pragma ComponentBehavior: Bound

import "../ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import "../"
import "../matusnip" as Matus

// Zenith Row 3 + Matushell MatusConnectedButton Expressive Toggle Row:
// - Pill (height/2) when inactive -> Squircle (15px) filled with accent when active
// - Inactive text+icon pills render an inner circular icon badge (like Zenith "Silent")
// - Compact icon-only pills beside wide label pills (like Zenith "Airplane" & "Caffeine")
// - Neighbor squeeze & width-expand physics on press (MatusConnectedButton FastSpatial)
// - Hover nudge (-1.5px), scale bounce, corner squeeze (8px), and GLSL shader ripple
Item {
    id: root

    // Array of objects: { text, icon, active, iconOnly, tooltip, tint, onTint }
    property var model: []
    property real buttonHeight: 48
    property int spacing: 7
    property real bounceExpand: 5
    property real squareRadius: ButtonShape.selected(height)
    property real pressedRadius: ButtonShape.pressed(height)
    property bool fixedRounding: false
    property bool centerContent: false
    property real fixedRadius: 14
    property color inactiveColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

    signal toggled(int index)
    signal contextRequested(int index)

    readonly property real totalFlex: {
        var sum = 0;
        for (var i = 0; i < root.model.length; i++) {
            var item = root.model[i];
            sum += (item && item.iconOnly) ? 1.0 : 1.9;
        }
        return Math.max(1.0, sum);
    }

    implicitHeight: root.buttonHeight
    implicitWidth: 380

    Row {
        id: row
        property int pressedIndex: -1

        anchors.fill: parent
        spacing: root.spacing

        Repeater {
            model: root.model

            delegate: Rectangle {
                id: seg

                required property var modelData
                required property int index

                readonly property bool isActive: Boolean(modelData && modelData.active)
                readonly property bool isIconOnly: Boolean(modelData && modelData.iconOnly)
                readonly property string labelStr: (modelData && modelData.text) ? modelData.text : ""
                readonly property string iconStr: (modelData && modelData.icon) ? modelData.icon : "circle"
                readonly property string tipStr: (modelData && modelData.tooltip) ? modelData.tooltip : labelStr
                readonly property color tintColor: (modelData && modelData.tint) ? modelData.tint : Matus.Theming.primary
                readonly property color onTintColor: (modelData && modelData.onTint) ? modelData.onTint : Matus.Theming.primaryOn

                readonly property bool isPressed: row.pressedIndex === index
                readonly property bool isHovered: segMouse.containsMouse
                readonly property int count: root.model.length
                readonly property real myFlex: isIconOnly ? 1.0 : 1.9
                readonly property real availableW: Math.max(0, root.width - root.spacing * Math.max(0, count - 1))
                readonly property real baseWidth: availableW * (myFlex / root.totalFlex)

                // Exact zero-sum MatusConnectedButton width morph so row never overflows parent
                readonly property real widthDelta: {
                    if (row.pressedIndex < 0 || count <= 1)
                        return 0;
                    var p = row.pressedIndex;
                    var expand = root.bounceExpand;
                    if (index === p)
                        return expand;
                    var dist = Math.abs(index - p);
                    if (dist !== 1)
                        return 0;
                    var neighborCount = (p === 0 || p === count - 1) ? 1 : 2;
                    return -(expand / neighborCount);
                }

                readonly property real pillRadius: height / 2
                readonly property real targetRadius: Matus.Theming.buttonRadius(normalRadius, height, isPressed)
                readonly property real normalRadius: isPressed ? root.pressedRadius : root.fixedRounding ? root.fixedRadius : isActive ? root.squareRadius : pillRadius

                width: Math.max(36, baseWidth + widthDelta)
                height: root.height
                topLeftRadius: targetRadius
                topRightRadius: targetRadius
                bottomLeftRadius: targetRadius
                bottomRightRadius: targetRadius

                color: Matus.Theming.buttonFill(isActive ? tintColor : root.inactiveColor,isActive,isHovered)
                ButtonFinish { pressed: parent.isPressed; selected: parent.isActive; corner: parent.targetRadius }
                border.width: 0

                scale: isPressed ? 0.985 : (root.fixedRounding ? 1.0 : (Matus.Theming.buttonLift && isHovered ? 1.01 : 1.0))
                transformOrigin: Item.Center

                transform: Translate {
                    y: seg.isPressed ? 0.5 : ((Matus.Theming.buttonLift && !root.fixedRounding && seg.isHovered) ? -0.75 : 0)
                    Behavior on y {
                        Matus.MatusAnim {
                            type: Matus.MatusAnim.FastSpatial
                        }
                    }
                }

                Behavior on width {
                    Matus.MatusAnim {
                        type: Matus.MatusAnim.FastSpatial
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

                // M3 State Layer
                Rectangle {
                    anchors.fill: parent
                    topLeftRadius: seg.topLeftRadius
                    topRightRadius: seg.topRightRadius
                    bottomLeftRadius: seg.bottomLeftRadius
                    bottomRightRadius: seg.bottomRightRadius
                    readonly property color layerInk: seg.isActive ? seg.onTintColor : Matus.Theming.surfaceOn
                    readonly property real layerAlpha: seg.isPressed ? Matus.Theming.opacityPress : (seg.isHovered ? Matus.Theming.opacityHover : 0)
                    color: Matus.Theming.withAlpha(layerInk, layerAlpha)

                    Behavior on color {
                        Matus.MatusColorAnim {
                            type: Matus.MatusAnim.FastEffects
                        }
                    }
                }

                // GLSL Shader Ripple
                Matus.MatusRipple {
                    id: ripple
                    anchors.fill: parent
                    topLeftRadius: seg.topLeftRadius
                    topRightRadius: seg.topRightRadius
                    bottomLeftRadius: seg.bottomLeftRadius
                    bottomRightRadius: seg.bottomRightRadius
                    rippleColor: seg.isActive ? seg.onTintColor : seg.tintColor
                }

                // Inner content
                RowLayout {
                    readonly property real availableWidth: Math.max(0, parent.width - (seg.isIconOnly ? 0 : 21))
                    x: root.centerContent ? (parent.width - width) / 2 : (seg.isIconOnly ? 0 : 11)
                    width: root.centerContent && !seg.isIconOnly
                        ? Math.min(availableWidth, implicitWidth) : availableWidth
                    height: parent.height
                    spacing: 7
                    z: 2

                    // Normal icon for both inactive pills and active squircles (no green circle badge when off)
                    Rectangle {
                        id: circleBadge
                        visible: !seg.isIconOnly
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20
                        Layout.alignment: Qt.AlignVCenter
                        radius: width / 2
                        color: "transparent"

                        Matus.MatusIcon {
                            anchors.centerIn: parent
                            text: seg.iconStr
                            fill: seg.isActive ? 1 : 0
                            font.pixelSize: 19
                            color: seg.isActive ? seg.onTintColor : Matus.Theming.surfaceOn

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
                    }

                    // Text label for non-compact pills
                    Matus.MatusText {
                        visible: !seg.isIconOnly && seg.labelStr !== ""
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: seg.labelStr
                        size: 13
                        weight: Matus.MatusText.Weight.Regular
                        axes: ({ "wght": 460, "wdth": 100 })
                        color: seg.isActive ? seg.onTintColor : Matus.Theming.surfaceOn
                        elide: Text.ElideRight
                        maximumLineCount: 1

                        Behavior on color {
                            Matus.MatusColorAnim {
                                type: Matus.MatusAnim.FastEffects
                            }
                        }
                    }

                    // Icon-only centered glyph
                    Matus.MatusIcon {
                        visible: seg.isIconOnly
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: seg.iconStr
                        fill: seg.isActive ? 1 : 0
                        font.pixelSize: 20
                        color: seg.isActive ? seg.onTintColor : Matus.Theming.surfaceOn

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
                }

                MouseArea {
                    id: segMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    property bool holdTriggered: false
                    onPressed: (mouse) => {
                        holdTriggered = false;
                        if (mouse.button === Qt.LeftButton) {
                            row.pressedIndex = seg.index;
                            ripple.triggerRipple(mouse.x, mouse.y);
                        }
                    }
                    onPressAndHold: (mouse) => {
                        if (mouse.button === Qt.LeftButton) {
                            holdTriggered = true;
                            if (row.pressedIndex === seg.index)
                                row.pressedIndex = -1;
                            root.contextRequested(seg.index);
                        }
                    }
                    onReleased: {
                        if (row.pressedIndex === seg.index)
                            row.pressedIndex = -1;
                    }
                    onCanceled: {
                        if (row.pressedIndex === seg.index)
                            row.pressedIndex = -1;
                    }
                    onClicked: (mouse) => {
                        if (holdTriggered) {
                            holdTriggered = false;
                            return;
                        }
                        if (mouse.button === Qt.RightButton)
                            root.contextRequested(seg.index);
                        else
                            root.toggled(seg.index);
                    }
                }
            }
        }
    }
}
