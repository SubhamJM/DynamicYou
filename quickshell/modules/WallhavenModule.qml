import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs
import qs.services
import "../"
import "./wallhaven"

FocusScope {
    id: wallhavenModule
    focus: true
    anchors.fill: parent

    readonly property real targetWidth: 820
    readonly property real targetHeight: Math.min(690, (displayScreen?.height ?? 900) - 84)
    readonly property var displayScreen: Quickshell.screens.find(screen => screen.name === Hyprland.focusedMonitor?.name)
        ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)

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
        if (wallhavenView && wallhavenView.saveThemePickerOpen) {
            wallhavenView.saveThemePickerOpen = false;
            event.accepted = true;
            return;
        }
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

    WallhavenView {
        id: wallhavenView
        anchors.fill: parent
        anchors.margins: 14
        onBackRequested: root.switchMode(root.previousExpandedMode === "wallpaper" ? "wallpaper" : "launcher", true)
        onPixivRequested: root.switchMode("pixiv", true)
        onCloseRequested: root.collapseToIdle()
        screenWidth: Hyprland.focusedMonitor?.width ?? (wallhavenModule.displayScreen ? wallhavenModule.displayScreen.width : 1920)
        screenHeight: Hyprland.focusedMonitor?.height ?? (wallhavenModule.displayScreen ? wallhavenModule.displayScreen.height : 1080)
        panelScreen: wallhavenModule.displayScreen
    }
}
