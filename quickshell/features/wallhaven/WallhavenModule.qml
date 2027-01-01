import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs
import qs.services
import "../.."
import "../../modules/wallhaven"

FocusScope {
    id: wallhavenModule
    focus: true
    anchors.fill: parent

    readonly property var auditionEntry: {
        const image = Wallhaven.activePreview
        if (!image || image.is_nsfw || wallhavenView.actionBusy || wallhavenView.saveThemePickerOpen) return null
        const sample = image.sample_url || image.preview_url || image.file_url
        if (!sample) return null
        const full = image.file_url || ""
        return {key: "wallhaven/" + image.id, source: sample, image,
                detail: full !== sample && /\.(?:jpe?g|png|webp|avif)(?:[?#]|$)/i.test(full) ? full : ""}
    }
    function openAudition(entry) {
        if (!wallhavenView.actionBusy && entry.image && !entry.image.is_nsfw)
            Wallhaven.activePreview = entry.image
    }
    readonly property real targetWidth: 820
    readonly property real targetHeight: Math.min(690, (displayScreen?.height ?? 900) - 84)
    readonly property var displayScreen: Quickshell.screens.find(screen => screen.name === Hyprland.focusedMonitor?.name)
        ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)

    Component.onCompleted: {
        if (typeof Wallhaven !== "undefined") {
            Wallhaven.viewActive = true;
        }
        Qt.callLater(focusView)
    }

    Component.onDestruction: {
        if (typeof Wallhaven !== "undefined") {
            Wallhaven.viewActive = false;
        }
    }

    function focusView(): void {
        if (root.activeMode !== "wallhaven" || root.wallpaperAudition.showing) return
        if (Wallhaven.activePreview) forceActiveFocus()
        else wallhavenView.inputField.forceActiveFocus()
    }
    Connections {
        target: Wallhaven
        function onActivePreviewChanged() { Qt.callLater(wallhavenModule.focusView) }
    }
    Keys.forwardTo: !Wallhaven.activePreview && wallhavenView.inputField ? [wallhavenView.inputField] : []
    Keys.onSpacePressed: event => {
        event.accepted = !!wallhavenModule.auditionEntry
        if (event.accepted && !event.isAutoRepeat) root.wallpaperAudition.open(true)
    }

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
        if (typeof root !== "undefined" && typeof root.navigateBack === "function") {
            root.navigateBack();
        } else if (typeof root !== "undefined" && typeof root.collapseToIdle === "function") {
            root.collapseToIdle();
        }
        event.accepted = true;
    }

    WallhavenView {
        id: wallhavenView
        audition: root.wallpaperAudition
        anchors.fill: parent
        anchors.margins: 14
        onBackRequested: root.navigateBack()
        onPixivRequested: root.switchMode("pixiv", true)
        onCloseRequested: root.collapseToIdle()
        screenWidth: Hyprland.focusedMonitor?.width ?? (wallhavenModule.displayScreen ? wallhavenModule.displayScreen.width : 1920)
        screenHeight: Hyprland.focusedMonitor?.height ?? (wallhavenModule.displayScreen ? wallhavenModule.displayScreen.height : 1080)
        panelScreen: wallhavenModule.displayScreen
    }
}
