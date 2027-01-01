import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: registry
    required property var host

    // One small local read per shell load. Opening a menu never launches a probe.
    readonly property FileView catalog: FileView {
        path: Quickshell.shellPath("core/features.json")
        blockLoading: true
    }
    readonly property var entries: JSON.parse(catalog.text()).filter(item => item.enabled !== false)
    readonly property var routes: {
        const result = Object.create(null)
        for (const item of entries) result[item.route] = item
        return result
    }
    readonly property var actions: {
        const result = Object.create(null)
        for (const item of entries)
            for (const action of item.shortcuts ?? []) result[action] = item
        return result
    }
    readonly property var launcherRows: entries.filter(item => item.keywords !== undefined).map(item => ({
        kind: "setting", title: item.title, payload: item.route, glyph: item.icon,
        iconName: "", subtitle: "Dynamic You", actionText: "Open",
        keywords: (item.title + " " + item.keywords).toLowerCase()
    }))

    function lookup(route: string): var {
        return routes[route]
    }

    function section(name: string): var {
        return entries.filter(item => item.section === name).sort((a, b) => a.order - b.order)
    }

    function shortcutSearch(command: string): string {
        const id = /quickshell:(\w+)/.exec(command)?.[1]
        const item = actions[id]
        return item ? item.title + " " + (item.keywords ?? "") : ""
    }

    function open(route: string, fromLauncher = false): void {
        if (!lookup(route)) return
        const [mode, section] = route.split("/")
        switch (mode) {
        case "calendar": host.openClockTab(section || "calendar"); break
        case "utility": host.openUtility(section || "", fromLauncher); break
        case "screenRuler": host.toggleScreenRuler(); break
        case "lens":
            if (host.liveCrop.detached) host.collapseToIdle()
            host.liveCrop.openLens()
            break
        case "annotate": host.toggleAnnotation(); break
        case "overview": host.showWorkspaceOverview(); break
        case "settings": host.openSettings(""); break
        case "appearance": host.openSettings("appearance"); break
        case "widgets": host.openMoreWidgets(); break
        case "radialWallpaper": host.toggleRadialWallpaper(); break
        case "capture":
            host.collapseToIdle()
            Quickshell.execDetached(["sh", "-c", 'sleep 0.35 && exec bash "$1" "$2"', "screenshot",
                (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/hypr/scripts/screenshot.sh", section])
            break
        default: host.switchMode(mode, fromLauncher)
        }
    }
}
