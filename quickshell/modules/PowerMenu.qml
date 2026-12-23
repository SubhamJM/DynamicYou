pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../"
import "matusnip" as Matus
import "widgets/cards" as Cards

FocusScope {
    id: powerMenu
    Layout.fillWidth: true
    Layout.fillHeight: true
    focus: true

    property int currentIndex: 1
    readonly property bool interactionReady: root.activeMode === "powermenu" && root.expandedContentReady

    onInteractionReadyChanged: if (!interactionReady) currentIndex = 1

    readonly property var actionsList: [
        {
            icon: "lock",
            label: "Lock",
            keyHint: "L",
            cmd: "qs ipc call lock lock >/dev/null 2>&1 || pidof hyprlock || hyprlock || swaylock || loginctl lock-session",
            role: "safe"
        },
        {
            icon: "bedtime",
            label: "Sleep",
            keyHint: "S",
            cmd: "systemctl suspend",
            role: "rest"
        },
        {
            icon: "logout",
            label: "Logout",
            keyHint: "E",
            cmd: "hyprctl dispatch exit || loginctl terminate-user $USER",
            role: "warn"
        },
        {
            icon: "restart_alt",
            label: "Reboot",
            keyHint: "R",
            cmd: "systemctl reboot",
            role: "warn"
        },
        {
            icon: "power_settings_new",
            label: "Power Off",
            keyHint: "P",
            cmd: "systemctl poweroff",
            role: "danger"
        }
    ]

    function colorForRole(role: string): color {
        if (role === "rest") return Theme.toneFor("time").accent;
        if (role === "danger") {
            return (Theme.colors && Theme.colors.error) ? Theme.colors.error : "#f38ba8";
        }
        if (role === "warn") {
            return (Theme.colors && Theme.colors.warning) ? Theme.colors.warning : "#e2b06b";
        }
        return Theme.accent || "#7aa2f7";
    }

    function triggerAction(idx: int): void {
        if (interactionReady && idx >= 0 && idx < actionsList.length) {
            Quickshell.execDetached(["sh", "-c", actionsList[idx].cmd]);
            root.collapseToIdle();
        }
    }

    Keys.onLeftPressed: (event) => {
        currentIndex = (currentIndex - 1 + actionsList.length) % actionsList.length;
        event.accepted = true;
    }
    Keys.onRightPressed: (event) => {
        currentIndex = (currentIndex + 1) % actionsList.length;
        event.accepted = true;
    }
    Keys.onReturnPressed: (event) => {
        triggerAction(currentIndex);
        event.accepted = true;
    }
    Keys.onSpacePressed: (event) => {
        triggerAction(currentIndex);
        event.accepted = true;
    }
    Keys.onEscapePressed: (event) => {
        root.collapseToIdle();
        event.accepted = true;
    }

    // Direct keyboard accelerators: L=Lock, S=Sleep, E=Logout, R=Reboot, P=Power Off
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_L) {
            triggerAction(0);
            event.accepted = true;
        } else if (event.key === Qt.Key_S) {
            triggerAction(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_E) {
            triggerAction(2);
            event.accepted = true;
        } else if (event.key === Qt.Key_R) {
            triggerAction(3);
            event.accepted = true;
        } else if (event.key === Qt.Key_P) {
            triggerAction(4);
            event.accepted = true;
        }
    }

    component PLabel: Text {
        color: Theme.text
        font.family: Theme.fontFamilyBody
        font.pixelSize: 12
        renderType: Text.NativeRendering
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Matus.MatusIconButton {
                buttonSize: 32
                iconSize: 16
                iconName: "arrow_back"
                enabled: powerMenu.interactionReady
                morphShape: Matus.MaterialShape.Shape.Circle
                engage: Matus.MatusIconButton.Engage.Morph
                nudgeOnHover: false
                bgColor: Theme.glassHigh
                hoverColor: Qt.alpha(Theme.accent, 0.22)
                iconColor: Theme.subtext
                hoverIconColor: Theme.text
                rippleColor: Theme.accent
                Accessible.name: "Back"
                onClicked: {
                    const target = root.powerMenuReturnMode;
                    if (target === "idle") root.collapseToIdle();
                    else root.switchMode(target, true);
                }
            }

            PLabel {
                text: "Power menu"
                font.pixelSize: 16
            }

            Item { Layout.fillWidth: true }

            PLabel {
                text: "Hold a button to activate"
                color: Theme.subtext
                font.pixelSize: 11
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                model: powerMenu.actionsList

                delegate: Item {
                    id: action
                    required property int index
                    required property var modelData

                    readonly property bool selected: powerMenu.currentIndex === index
                    readonly property color accent: powerMenu.colorForRole(modelData.role)
                    readonly property color buttonInk: selected ? Theme.text : Theme.subtext
                    readonly property bool holding: holdAnimation.running && holdMouse.pressed && holdMouse.containsMouse
                    property real holdProgress: 0

                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: content.implicitHeight
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.label
                    Accessible.selected: selected
                    Accessible.onPressAction: powerMenu.triggerAction(action.index)

                    ColumnLayout {
                        id: content
                        anchors.fill: parent
                        spacing: 4

                        // Lift the face against a fixed base without moving the label or hit area.
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 58

                            Cards.SekaiPill {
                                id: button
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: 52 + shadowDy
                                cornerRadius: 15
                                borderWidth: 0
                                ringWidth: 0
                                shadowDx: 2
                                shadowDy: action.selected ? 7 : 2
                                pressed: action.holding
                                Behavior on shadowDy { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                fillGradient: Gradient {
                                    GradientStop {
                                        position: 0
                                        color: Qt.tint(Theme.glassHigh, Qt.alpha(action.accent, action.selected ? 0.25 : 0.09))
                                        Behavior on color { ColorAnimation { duration: 150 } }
                                    }
                                    GradientStop {
                                        position: 1
                                        color: Qt.tint(Theme.glassLow,
                                            Qt.alpha(action.accent, action.selected ? 0.08 : 0.02))
                                        Behavior on color { ColorAnimation { duration: 150 } }
                                    }
                                }

                                ClippingRectangle {
                                    anchors.fill: parent
                                    visible: action.holdProgress > 0
                                    color: "transparent"
                                    radius: button.cornerRadius

                                    Rectangle {
                                        width: parent.width * action.holdProgress
                                        height: parent.height
                                        color: Qt.alpha(action.buttonInk, 0.23)
                                    }
                                }

                                Matus.MatusIcon {
                                    anchors.centerIn: parent
                                    text: action.modelData.icon
                                    font.pixelSize: 27
                                    fill: 1
                                    color: action.buttonInk
                                    scale: action.holding ? 0.94 : 1
                                    Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                                    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                                }
                            }

                        }
                        PLabel {
                            Layout.alignment: Qt.AlignHCenter
                            text: action.modelData.label
                        }

                        PLabel {
                            Layout.alignment: Qt.AlignHCenter
                            text: action.modelData.keyHint
                            color: Theme.subtext
                            font.pixelSize: 10
                        }
                    }

                    NumberAnimation on holdProgress {
                        id: holdAnimation
                        from: 0
                        to: 1
                        duration: 400
                        running: false
                        onFinished: {
                            if (holdMouse.pressed && holdMouse.containsMouse)
                                powerMenu.triggerAction(action.index);
                        }
                    }

                    NumberAnimation {
                        id: releaseAnimation
                        target: action
                        property: "holdProgress"
                        to: 0
                        duration: 120
                        easing.type: Easing.OutCubic
                    }

                    MouseArea {
                        id: holdMouse
                        anchors.fill: parent
                        enabled: powerMenu.interactionReady
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor

                        onPositionChanged: if (containsMouse && !pressed) powerMenu.currentIndex = action.index
                        onPressed: {
                            powerMenu.currentIndex = action.index;
                            releaseAnimation.stop();
                            action.holdProgress = 0;
                            holdAnimation.restart();
                        }
                        onContainsMouseChanged: {
                            if (!containsMouse) cancelHold();
                        }
                        onReleased: cancelHold()
                        onCanceled: cancelHold()
                        onEnabledChanged: {
                            if (!enabled) {
                                holdAnimation.stop();
                                releaseAnimation.stop();
                                action.holdProgress = 0;
                            }
                        }

                        function cancelHold(): void {
                            holdAnimation.stop();
                            if (action.holdProgress > 0) releaseAnimation.restart();
                        }
                    }
                }
            }
        }
    }
}
