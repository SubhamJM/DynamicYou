import Quickshell
import Quickshell.Hyprland
import qs
import qs.modules.irislock
import "../modules/widgets"

Scope {
    required property var host
    required property var ink
    required property var snip
    required property var radial

    GlobalShortcut {
        name: "screenRuler"
        onPressed: host.toggleScreenRuler()
    }

    GlobalShortcut {
        name: "scrollingScreenshot"
        onPressed: {
            if (host.settingsOpen || LockConfig.locked || snip.busy || ink.active) return
            if (host.activeMode === "scrollShot") host.moduleLoader.item?.send("add")
            else host.switchMode("scrollShot", true)
        }
    }

    // Global Shortcuts
    GlobalShortcut {
        name: "selectLiveCrop"
        onPressed: if (!host.settingsOpen && !host.isScreenshotIslandActive) host.liveCrop.choose()
    }
    GlobalShortcut {
        name: "peekLiveCrop"
        onPressed: if (!host.settingsOpen && !host.isScreenshotIslandActive) host.liveCrop.peek()
        onReleased: host.liveCrop.release()
    }
    GlobalShortcut {
        name: "toggleNotchLauncher"
        onPressed: {
            if (host.activeMode === "launcher") {
                host.collapseToIdle();
            } else {
                host.launchMode("launcher");
            }
        }
    }
    GlobalShortcut { name: "toggleLockscreenNotch"; onPressed: host.launchMode("lockscreen") }
    GlobalShortcut { name: "toggleThemeNotch"; onPressed: host.launchMode("theme") }
    GlobalShortcut { name: "togglePixivNotch"; onPressed: host.launchMode("pixiv") }
    GlobalShortcut { name: "toggleWallpaperNotch"; onPressed: host.launchMode("wallpaper") }
    GlobalShortcut { name: "toggleWallpaperEngineNotch"; onPressed: if (!LockConfig.locked) host.toggleRadialWallpaper() }
    GlobalShortcut { name: "toggleTransitionNotch"; onPressed: host.launchMode("transition") }
    GlobalShortcut { name: "resetNotchToIdle"; onPressed: { host.altTab.finish(false); if (host.radialWallOpen && radial.item) radial.item.closeOverlay(); host.collapseToIdle() } }
    GlobalShortcut { name: "toggleBatteryNotch"; onPressed: host.launchMode("battery") }
    GlobalShortcut { name: "togglePowerMenuNotch"; onPressed: host.launchMode("powermenu") }
    GlobalShortcut { name: "toggleCalendarNotch"; onPressed: host.launchMode("calendar") }
    GlobalShortcut { name: "toggleDeviceHub"; onPressed: host.launchMode("deviceHub") }
    GlobalShortcut { name: "toggleShelfNotch"; onPressed: host.launchMode("shelf") }
    GlobalShortcut { name: "toggleClipboardNotch"; onPressed: host.launchMode("clipboard") }
    GlobalShortcut { name: "toggleNotificationsNotch"; onPressed: host.launchMode("notifications") }
    GlobalShortcut { name: "toggleDndNotch"; onPressed: host.dndEnabled = !host.dndEnabled }
    GlobalShortcut {
        name: "toggleUtilityNotch"
        onPressed: host.openUtility("", true)
    }
    GlobalShortcut {
        name: "toggleHoverNotch"
        onPressed: host.launchMode("hover")
    }
    GlobalShortcut {
        name: "toggleMusicInfoNotch"
        onPressed: {
            if (host.activeMode === "music") {
                host.collapseToIdle();
            } else {
                host.launchMode("music");
            }
        }
    }
    GlobalShortcut { name: "toggleNotesNotch"; onPressed: host.launchMode("notes") }
    GlobalShortcut { name: "toggleCheatsheetNotch"; onPressed: host.launchMode("cheatsheet") }
    GlobalShortcut { name: "toggleTaskManagerNotch"; onPressed: host.launchMode("taskmanager") }
    GlobalShortcut {
        name: "toggleWifiNotch"
        onPressed: host.launchMode("wifi")
    }
    GlobalShortcut {
        name: "toggleBluetoothNotch"
        onPressed: host.launchMode("bluetooth")
    }
    GlobalShortcut {
        name: "toggleRecorderNotch"
        onPressed: host.launchMode("recorder")
    }
    GlobalShortcut {
        name: "togglePomo"
        onPressed: Chrono.pomoToggle()
    }
    GlobalShortcut {
        name: "toggleSettings"
        onPressed: host.settingsOpen = !host.settingsOpen
    }

    GlobalShortcut {
        name: "toggleWidgetSidebar"
        onPressed: WidgetStore.toggleSidebar()
    }

    GlobalShortcut { name: "workspaceOverview"; onPressed: host.showWorkspaceOverview() }
    GlobalShortcut { name: "cycleWindowNext"; onPressed: host.cycleWindow(1) }
    GlobalShortcut { name: "cycleWindowPrev"; onPressed: host.cycleWindow(-1) }
    GlobalShortcut { name: "confirmAltRelease"; onPressed: host.altTab.finish(true) }
}
