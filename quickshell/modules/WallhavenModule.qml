import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs
import qs.services
import "../"
import "./wallhaven"
import "./matusnip" as Matus

FocusScope {
    id: wallhavenModule
    focus: true
    anchors.fill: parent

    readonly property real targetWidth: 820
    readonly property real targetHeight: 860
    readonly property var displayScreen: Quickshell.screens.find(screen => screen.name === Hyprland.focusedMonitor?.name)
        ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)

    readonly property color cTileBg: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

    component HLabel: Text {
        property int weightAxis: 430
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        font.weight: weightAxis >= 500 ? Font.Medium : Font.Normal
        font.variableAxes: ({ "wght": Math.min(500, weightAxis) })
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
        color: Theme.text
    }

    Component.onCompleted: {
        if (typeof Wallhaven !== "undefined") {
            Wallhaven.viewActive = true;
        }
        if (wallhavenView && wallhavenView.inputField) {
            Qt.callLater(() => {
                if (wallhavenView && wallhavenView.inputField)
                    wallhavenView.inputField.forceActiveFocus();
            });
        }
    }

    Component.onDestruction: {
        if (typeof Wallhaven !== "undefined") {
            Wallhaven.viewActive = false;
        }
    }

    Keys.forwardTo: (wallhavenView && wallhavenView.inputField) ? [wallhavenView.inputField] : []

    Keys.onEscapePressed: (event) => {
        if (typeof Wallhaven !== "undefined" && Wallhaven.activePreview !== null) {
            Wallhaven.activePreview = null;
            event.accepted = true;
            return;
        }
        if (typeof root !== "undefined" && typeof root.collapseToIdle === "function") {
            root.collapseToIdle();
        }
        event.accepted = true;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 14

        // Unified Matushell + Zenith Top Header
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            spacing: 10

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
                bgColor: wallhavenModule.cTileBg
                hoverColor: Qt.alpha(Theme.accent, 0.20)
                iconColor: Theme.alpha(Theme.text, 0.85)
                hoverIconColor: Theme.text
                rippleColor: Theme.accent
                WToolTip {
                    visible: parent.hovered
                    text: "Back"
                }
                onClicked: {
                    if (typeof root !== "undefined" && typeof root.switchMode === "function") {
                        const backTo = (root.previousExpandedMode === "wallpaper") ? "wallpaper" : "launcher";
                        root.switchMode(backTo, true);
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 0

                HLabel {
                    Layout.fillWidth: true
                    text: "Wallhaven"
                    font.pixelSize: 15
                    weightAxis: 480
                    elide: Text.ElideRight
                }

                HLabel {
                    Layout.fillWidth: true
                    text: "Online wallpaper discovery · wallhaven.cc"
                    color: Theme.subtext
                    font.pixelSize: 11
                    weightAxis: 420
                    elide: Text.ElideRight
                }
            }

            Matus.MatusIconButton {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                Layout.alignment: Qt.AlignVCenter
                buttonSize: 34
                iconSize: 17
                iconName: "close"
                restShape: Matus.MaterialShape.Shape.Circle
                morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                engage: Matus.MatusIconButton.Engage.Leap
                bgColor: wallhavenModule.cTileBg
                hoverColor: Qt.alpha(Theme.accent, 0.20)
                iconColor: Theme.alpha(Theme.text, 0.85)
                hoverIconColor: Theme.text
                rippleColor: Theme.accent
                WToolTip {
                    visible: parent.hovered
                    text: "Close"
                }
                onClicked: {
                    if (typeof root !== "undefined" && typeof root.collapseToIdle === "function") {
                        root.collapseToIdle();
                    }
                }
            }
        }

        // Main Wallhaven view
        WallhavenView {
            id: wallhavenView
            Layout.fillWidth: true
            Layout.fillHeight: true
            screenWidth: Hyprland.focusedMonitor?.width ?? (wallhavenModule.displayScreen ? wallhavenModule.displayScreen.width : 1920)
            screenHeight: Hyprland.focusedMonitor?.height ?? (wallhavenModule.displayScreen ? wallhavenModule.displayScreen.height : 1080)
            panelScreen: wallhavenModule.displayScreen
        }
    }
}
