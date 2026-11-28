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

    function onColorFor(c) {
        return (c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722) > 0.52 ? "#101014" : "#ffffff";
    }

    function triggerAction(idx) {
        if (idx >= 0 && idx < actionsList.length) {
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

    component MatusIcon: Text {
        property bool filled: false
        property int weightAxis: 480
        font.family: Theme.fontFamilyIcon
        font.pixelSize: 19
        font.variableAxes: ({
            "FILL": filled ? 1 : 0,
            "GRAD": Theme.fontIconGrad,
            "opsz": 20,
            "wght": weightAxis
        })
        renderType: Text.CurveRendering
        font.hintingPreference: Font.PreferNoHinting
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    component PLabel: Text {
        property int weightAxis: 450
        font.family: "Google Sans Flex"
        font.pixelSize: 12
        font.weight: weightAxis >= 500 ? Font.Medium : Font.Normal
        font.variableAxes: ({ "wght": Math.min(500, weightAxis) })
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        // Expressive MatusIconButton Back Trigger
        Matus.MatusIconButton {
            Layout.preferredWidth: 34
            Layout.preferredHeight: 34
            Layout.alignment: Qt.AlignVCenter
            buttonSize: 34
            iconSize: 17
            iconName: "arrow_back"
            restShape: Matus.MaterialShape.Shape.Circle
            morphShape: Matus.MaterialShape.Shape.Cookie9Sided
            engage: Matus.MatusIconButton.Engage.Leap
            bgColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
            hoverColor: Qt.alpha(Theme.accent, 0.22)
            iconColor: Theme.alpha(Theme.text, 0.85)
            hoverIconColor: Theme.text
            rippleColor: Theme.accent
            onClicked: {
                var target = (root.previousExpandedMode && root.previousExpandedMode !== "powermenu")
                    ? root.previousExpandedMode : "idle";
                if (target === "idle") root.collapseToIdle();
                else root.switchMode(target, true);
            }
        }

        // 5 Zenith + Matushell expressive tiles (hold 400ms or Enter/shortcut to trigger)
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            Repeater {
                model: powerMenu.actionsList

                delegate: Rectangle {
                    id: tile
                    required property int index
                    required property var modelData

                    readonly property bool isFocused: powerMenu.currentIndex === index
                    readonly property bool isHot: isFocused || tileMouse.containsMouse
                    readonly property bool isDanger: modelData.role === "danger"
                    readonly property color roleColor: powerMenu.colorForRole(modelData.role)
                    readonly property color onRoleColor: powerMenu.onColorFor(roleColor)
                    property real progress: 0.0
                    readonly property bool isCharging: progress > 0.001

                    readonly property real targetRadius: tileMouse.pressed ? 11 : (isHot ? 18 : 24)
                    readonly property color baseTileBg: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    topLeftRadius: targetRadius
                    topRightRadius: targetRadius
                    bottomLeftRadius: targetRadius
                    bottomRightRadius: targetRadius
                    clip: true

                    color: tileMouse.pressed
                        ? Qt.alpha(roleColor, 0.24)
                        : (isHot
                            ? Qt.alpha(roleColor, 0.16)
                            : (isDanger ? Qt.alpha(roleColor, 0.11) : baseTileBg))
                    border.width: 0

                    scale: tileMouse.pressed ? 0.98 : (tileMouse.containsMouse ? 1.01 : 1.0)
                    transformOrigin: Item.Center

                    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                    Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on topLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on topRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on bottomLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on bottomRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

                    Matus.MatusRipple {
                        id: tileRipple
                        anchors.fill: parent
                        topLeftRadius: tile.topLeftRadius
                        topRightRadius: tile.topRightRadius
                        bottomLeftRadius: tile.bottomLeftRadius
                        bottomRightRadius: tile.bottomRightRadius
                        rippleColor: tile.roleColor
                    }

                    NumberAnimation on progress {
                        id: chargeAnim
                        from: 0.0
                        to: 1.0
                        duration: 400
                        running: false
                        onFinished: {
                            if (tile.progress >= 1.0) {
                                powerMenu.triggerAction(tile.index);
                            }
                        }
                    }

                    // Bottom-up tonal hold progress wash
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: parent.height * tile.progress
                        visible: tile.isCharging
                        color: Qt.alpha(tile.roleColor, 0.22)
                    }

                    // Bottom rounded progress indicator bar
                    Rectangle {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 8
                        anchors.bottomMargin: 5
                        height: 3
                        radius: 1.5
                        width: Math.max(0, (parent.width - 16) * tile.progress)
                        visible: tile.isCharging
                        color: tile.roleColor
                    }

                    // Subtle keycap accelerator letter in top-right corner
                    PLabel {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 9
                        anchors.rightMargin: 11
                        text: tile.modelData.keyHint
                        font.pixelSize: 9
                        weightAxis: 480
                        color: tile.isHot ? Qt.alpha(tile.roleColor, 0.90) : Qt.alpha(Theme.text, 0.36)

                        Behavior on color { ColorAnimation { duration: 130 } }
                    }

                    Column {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: 2
                        spacing: 6
                        z: 2

                        MatusIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: tile.modelData.icon
                            font.pixelSize: 22
                            filled: tile.isHot || tile.isCharging || tile.isDanger
                            weightAxis: 480
                            color: (tile.isHot || tile.isCharging || tile.isDanger)
                                ? tile.roleColor
                                : Qt.alpha(Theme.text, 0.88)
                            scale: tileMouse.pressed ? 0.94 : (tile.isHot ? 1.03 : 1.0)

                            Behavior on color { ColorAnimation { duration: 130 } }
                            Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        }

                        PLabel {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: tile.modelData.label
                            font.pixelSize: 11
                            weightAxis: tile.isHot ? 480 : 440
                            color: tile.isHot
                                ? Theme.text
                                : (tile.isDanger ? Qt.alpha(tile.roleColor, 0.92) : Qt.alpha(Theme.text, 0.78))

                            Behavior on color { ColorAnimation { duration: 130 } }
                        }
                    }

                    MouseArea {
                        id: tileMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: powerMenu.currentIndex = tile.index
                        onPressed: (mouse) => {
                            powerMenu.currentIndex = tile.index;
                            tile.progress = 0.0;
                            tileRipple.triggerRipple(mouse.x, mouse.y);
                            chargeAnim.restart();
                        }
                        onReleased: {
                            chargeAnim.stop();
                            tile.progress = 0.0;
                        }
                        onCanceled: {
                            chargeAnim.stop();
                            tile.progress = 0.0;
                        }
                    }
                }
            }
        }
    }
}
