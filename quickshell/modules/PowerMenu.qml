import QtQuick
import QtQuick.Layouts
import Quickshell
import "../"
import "matusnip" as Matus

FocusScope {
    id: powerMenu
    Layout.fillWidth: true
    Layout.fillHeight: true
    focus: true

    property int currentIndex: 1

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
            role: "safe"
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

    function colorForRole(role) {
        if (role === "danger") {
            return (Theme.colors && Theme.colors.error) ? Theme.colors.error : "#f38ba8";
        }
        if (role === "warn") {
            return (Theme.colors && Theme.colors.warning) ? Theme.colors.warning : "#e2b06b";
        }
        return Theme.accent || "#7aa2f7";
    }

    function triggerAction(idx) {
        if (idx >= 0 && idx < actionsList.length) {
            Quickshell.execDetached(["sh", "-c", actionsList[idx].cmd]);
            root.collapseToIdle();
        }
    }

    function onColor(color) {
        function linear(channel) {
            return channel <= 0.04045 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4);
        }
        const luminance = 0.2126 * linear(color.r) + 0.7152 * linear(color.g) + 0.0722 * linear(color.b);
        return luminance > 0.179 ? "#000000" : "#ffffff";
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
                morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                engage: Matus.MatusIconButton.Engage.Morph
                bgColor: Theme.surfaceHigh
                hoverColor: Qt.alpha(Theme.accent, 0.22)
                iconColor: Theme.subtext
                hoverIconColor: Theme.text
                rippleColor: Theme.accent
                Accessible.name: "Back"
                onClicked: {
                    var target = (root.previousExpandedMode && root.previousExpandedMode !== "powermenu")
                        ? root.previousExpandedMode : "idle";
                    if (target === "idle") root.collapseToIdle();
                    else root.switchMode(target, true);
                }
            }

            PLabel {
                text: "Power menu"
                font.pixelSize: 16
                font.weight: Font.DemiBold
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
                    readonly property bool safeAction: modelData.role === "safe"
                    readonly property color accent: powerMenu.colorForRole(modelData.role)
                    readonly property color ink: selected || !safeAction ? accent : Theme.subtext
                    readonly property color buttonInk: selected ? powerMenu.onColor(accent) : ink
                    property real holdProgress: 0

                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: content.implicitHeight
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.label
                    Accessible.onPressAction: powerMenu.triggerAction(action.index)

                    ColumnLayout {
                        id: content
                        anchors.fill: parent
                        spacing: 4

                        Rectangle {
                            id: button
                            Layout.fillWidth: true
                            Layout.preferredHeight: 58
                            radius: holdMouse.pressed ? 12 : action.selected ? 26 : 15
                            color: action.selected ? action.accent : Theme.surfaceHigh
                            clip: true

                            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                            Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

                            Matus.MatusRipple {
                                id: ripple
                                anchors.fill: parent
                                cornerRadius: button.radius
                                rippleColor: action.buttonInk
                            }

                            Rectangle {
                                anchors.left: parent.left
                                height: parent.height
                                width: parent.width * action.holdProgress
                                color: Qt.alpha(action.buttonInk, 0.23)
                            }

                            Matus.MatusIcon {
                                anchors.centerIn: parent
                                text: action.modelData.icon
                                font.pixelSize: 27
                                fill: action.selected ? 1 : 0
                                color: action.buttonInk
                                scale: holdMouse.pressed ? 0.9 : 1
                                Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                            }
                        }

                        PLabel {
                            Layout.alignment: Qt.AlignHCenter
                            text: action.modelData.label
                            color: action.selected ? action.ink : Theme.text
                            font.pixelSize: 12
                            font.weight: action.selected ? Font.DemiBold : Font.Normal
                        }

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 18
                            Layout.preferredHeight: 14
                            radius: 4
                            color: Theme.surfaceHigh

                            PLabel {
                                anchors.centerIn: parent
                                text: action.modelData.keyHint
                                color: Theme.subtext
                                font.pixelSize: 9
                            }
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

                    MouseArea {
                        id: holdMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor

                        onEntered: powerMenu.currentIndex = action.index
                        onPressed: mouse => {
                            powerMenu.currentIndex = action.index;
                            ripple.triggerRipple(mouse.x, Math.min(mouse.y, button.height));
                            holdAnimation.restart();
                        }
                        onContainsMouseChanged: {
                            if (!containsMouse) cancelHold();
                        }
                        onReleased: cancelHold()
                        onCanceled: cancelHold()

                        function cancelHold() {
                            holdAnimation.stop();
                            action.holdProgress = 0;
                        }
                    }
                }
            }
        }
    }
}
