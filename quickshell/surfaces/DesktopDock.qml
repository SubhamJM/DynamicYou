pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtCore
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import "../modules/matusnip" as Matus

PanelWindow {
    id: dock
    required property bool occupied
    required property bool suppressed

    anchors { bottom: true; left: true; right: true }
    exclusiveZone: -1
    color: "transparent"
    WlrLayershell.namespace: "dynamic-you-dock"
    implicitHeight: body.height + bottomGap + 52
    mask: Region { item: hitArea }

    Settings {
        id: preferences
        location: "file://" + Quickshell.env("HOME") + "/.config/dynamic-you-dock.ini"
        category: "DynamicYouDock"
        property var pins: ["org.gnome.Nautilus", "zen", "kitty", "dev.zed.Zed", "vesktop", "yt-music-gpui"]
    }

    function focusFromDock(win: var): void {
        const address = (win.HyprlandToplevel?.address ?? "").replace(/^0x/, "")
        if (!/^[0-9a-f]+$/i.test(address)) {
            win.activate()
            return
        }
        // Keep the override and restoration in the same compositor event.
        Quickshell.execDetached(["hyprctl", "eval", `
            local previous = hl.get_config("cursor.no_warps")
            hl.config({ cursor = { no_warps = true } })
            local ok, err = pcall(hl.dispatch, hl.dsp.focus({ window = "address:0x${address}" }))
            hl.config({ cursor = { no_warps = previous } })
            if not ok then error(err) end
        `])
    }

    readonly property var pinnedIds: preferences.pins
    function togglePin(id: string): void {
        if (!id) return
        preferences.pins = pinnedIds.includes(id)
            ? pinnedIds.filter(key => key !== id) : [...pinnedIds, id]
    }

    // Index the installed Papirus theme once, independent of Qt's icon theme.
    readonly property string iconDir: "/usr/share/icons/Papirus/48x48/apps/"
    property var icons: new Set()
    Process {
        running: true
        command: ["ls", "-1", dock.iconDir]
        stdout: StdioCollector {
            onStreamFinished: dock.icons = new Set(text.split("\n"))
        }
    }
    function iconFor(id: string, entry: var): string {
        const alias = {"zen":"zen-browser", "yt-music-gpui":"youtube-music", "spotify":"spotify"}
        const name = entry?.icon ?? ""
        for (const key of [alias[id], id, name, id.toLowerCase(), name.toLowerCase()]) {
            if (key && icons.has(key + ".svg"))
                return "file://" + iconDir + key + ".svg"
        }
        if (name.startsWith("/")) return "file://" + name
        if (name && Quickshell.hasThemeIcon(name)) return Quickshell.iconPath(name)
        return icons.size ? "file://" + iconDir + "application-default-icon.svg" : ""
    }

    // The desktop catalog changes infrequently. Share one index with Alt+Tab.
    readonly property var entriesById: {
        const index = new Map()
        for (const entry of DesktopEntries.applications.values)
            if (!index.has(entry.id)) index.set(entry.id, entry)
        return index
    }

    // The Oracle main frame publishes an empty XWayland app ID. Its Java
    // startup frame is transient and should never get a separate dock tile.
    function windowId(win: var): string {
        const raw = win.appId ?? win.class ?? ""
        if (raw === "oracle-ide-osgi-boot-OracleIdeLauncher" && win.title === "SQL Developer") return ""
        if (!raw && /^Oracle SQL Developer(?:$| : | - )/.test(win.initialTitle || win.title || "")) return "sqldeveloper"
        return raw
    }

    function mappedId(raw: string): string {
        switch (raw.toLowerCase()) {
        case "dev.ardia.browser": return "ardia"
        case "spotify": return "spotify"
        case "zen-browser": return "zen"
        default: return raw
        }
    }

    function lookup(mapped: string): var {
        return entriesById.get(mapped) ?? DesktopEntries.heuristicLookup(mapped)
    }

    readonly property var apps: {
        const groups = new Map()
        function add(raw, window) {
            if (!raw) return
            const mapped = dock.mappedId(raw)
            const entry = dock.lookup(mapped)
            if (!window && !entry) return
            const id = entry?.id || mapped
            if (!groups.has(id))
                groups.set(id, { id, entry, windows: [], pinned: !window })
            if (window) groups.get(id).windows.push(window)
        }
        for (const id of preferences.pins) add(id, null)
        for (const win of ToplevelManager.toplevels.values) add(dock.windowId(win), win)
        return Array.from(groups.values()).filter(app => app.pinned || Prefs.dockShowRunning)
    }
    readonly property int pinCount: apps.filter(app => app.pinned).length
    readonly property bool divided: pinCount > 0 && pinCount < apps.length
    readonly property int bottomGap: Prefs.dockPlacement === "attached" ? 0 : Prefs.dockBottomMargin
    readonly property int step: Math.min(Prefs.dockIconSize + Prefs.dockSpacing,
        Math.floor((width - 48) / Math.max(1, apps.length)))
    readonly property int iconSize: Math.min(Prefs.dockIconSize, step - 6)
    readonly property int iconInset: Math.max(0, Math.min(Prefs.dockIconPadding, Math.floor(iconSize / 2) - 6))
    readonly property real screenW: dock.screen?.width ?? dock.width ?? Screen.width
    readonly property real screenH: dock.screen?.height ?? Screen.height
    readonly property real dockTopOnScreen: screenH - dock.height

    // Shared mipmapped desktop wallpaper texture for iNiR's 1:1 LiquidGlass lens mode (dock only)
    FileView {
        id: wallpaperState
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/active-theme/current-wallpaper.txt"
        watchChanges: Prefs.dockGlassEnabled && Prefs.dockGlassBehind === "wallpaper"
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            if (!Prefs.dockGlassEnabled || Prefs.dockGlassBehind !== "wallpaper") {
                dockWallpaper.source = ""
                return
            }
            const raw = wallpaperState.text().trim()
            dockWallpaper.source = raw.startsWith("/") && !/\.(webm|mp4|mkv|mov|m4v)$/i.test(raw)
                ? "file://" + encodeURI(raw).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
        }
    }
    Connections {
        target: Prefs
        function onDockGlassBehindChanged() {
            if (Prefs.dockGlassBehind === "wallpaper") wallpaperState.reload()
            else dockWallpaper.source = ""
        }
        function onDockGlassEnabledChanged() {
            if (Prefs.dockGlassEnabled && Prefs.dockGlassBehind === "wallpaper") wallpaperState.reload()
            else dockWallpaper.source = ""
        }
    }
    Image {
        id: dockWallpaper
        visible: false
        asynchronous: true
        mipmap: true
        smooth: true
        cache: false
        sourceSize: Qt.size(Math.max(1, Math.round(dock.screenW)), Math.max(1, Math.round(dock.screenH)))
    }
    property int sourceSlot: -1
    property int dropSlot: -1
    property real dragOffset: 0
    readonly property bool dragging: sourceSlot >= 0

    function cancelDrag(): void {
        sourceSlot = -1
        dropSlot = -1
        dragOffset = 0
    }
    function finishDrag(): void {
        const app = apps[sourceSlot]
        const target = dropSlot
        const moved = target !== sourceSlot
        cancelDrag()
        if (!app || !moved || target < 0) return
        const pins = preferences.pins.filter(id => id !== app.id)
        const next = apps.filter(a => a.pinned && a.id !== app.id)[target]
        pins.splice(next ? pins.indexOf(next.id) : pins.length, 0, app.id)
        preferences.pins = pins
    }
    onAppsChanged: if (dragging) cancelDrag()
    readonly property bool interacting: dragging || pointer.hovered || !!hoveredItem
    readonly property bool shown: !suppressed && ((!occupied && !Prefs.dockAutoHide) || interacting || linger.running)
    onSuppressedChanged: if (suppressed) { cancelDrag(); linger.stop() }
    property real reveal: shown ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: Theme.ms(dock.shown ? 235 : NotchConfig.animContentEnter)
            easing.type: dock.shown ? Easing.OutCubic : Easing.InOutQuad
        }
    }
    onInteractingChanged: {
        if (interacting) linger.stop()
        else if (visible && !suppressed) linger.restart()
    }
    readonly property var hoveredItem: {
        for (let i = 0; i < buttons.count; ++i) {
            const item = buttons.itemAt(i)
            if (item?.hovered) return item
        }
        return null
    }
    Timer { id: linger; interval: 420 }
    Item {
        id: hitArea
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: body.width
        height: dock.suppressed ? 0 : dock.shown ? body.height + dock.bottomGap + 6 : 4
        HoverHandler {
            id: pointer
            blocking: false
        }
    }
    onVisibleChanged: if (!visible) linger.stop()

    RectangularShadow {
        anchors.fill: body
        visible: Prefs.dockPlacement !== "clear" && Theme.raised && body.opacity > 0
        opacity: body.opacity
        radius: body.radius
        offset: Qt.vector2d(0, NotchConfig.shadowVerticalOffset)
        blur: NotchConfig.surfaceShadowBlur
        color: Qt.alpha(NotchConfig.shadowColor, NotchConfig.shadowOpacity)
    }

    Rectangle {
        id: body
        anchors.horizontalCenter: parent.horizontalCenter
        width: row.width + 16
        height: dock.iconSize + 22
        readonly property real travel: Prefs.dockAnimation === "fade" ? 1
            : Prefs.dockAnimation === "rise" ? 0.7 + 0.3 * dock.reveal : dock.reveal
        y: dock.height - Math.round((height + dock.bottomGap) * travel)
        scale: Prefs.dockAnimation === "rise" ? 0.90 + 0.10 * dock.reveal : 1
        transformOrigin: Item.Bottom
        bottomLeftRadius: Prefs.dockPlacement === "attached" ? 0 : radius
        bottomRightRadius: bottomLeftRadius
        opacity: dock.reveal
        radius: Math.min(Prefs.dockRadius, height / 2)
        color: Prefs.dockPlacement === "clear" || Prefs.dockGlassEnabled ? "transparent" : Matus.Theming.surface

        Loader {
            anchors.fill: parent
            active: Prefs.dockPlacement !== "clear" && (Prefs.dockGlassEnabled || Theme.customFinish) && dock.visible && dock.reveal > 0.01
            sourceComponent: DockLiquidGlass {
                radius: body.radius
                bottomLeftRadius: body.bottomLeftRadius
                bottomRightRadius: body.bottomRightRadius
                solid: !Prefs.dockGlassEnabled
                compositorBacked: Prefs.dockGlassBehind === "compositor"
                screenX: body.x
                screenY: dock.dockTopOnScreen + body.y
                screenWidth: dock.screenW
                screenHeight: dock.screenH
                backdrop: dockWallpaper
                tint: Theme.m3?.surface ?? Matus.Theming.surface
                readable: true
            }
        }

        Row {
            id: row
            anchors.centerIn: parent
            Repeater {
                id: buttons
                model: dock.apps
                delegate: Item {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property var app: modelData
                    readonly property bool current: app.windows.some(w => w?.activated)
                    readonly property bool lifted: dock.sourceSlot === index
                    readonly property bool hovered: !dock.dragging && mouse.containsMouse
                    z: lifted ? 2 : 0
                    readonly property int offset: dock.divided && index === dock.pinCount ? 9 : 0
                    width: dock.step + offset
                    height: body.height
                    Rectangle {
                        visible: tile.offset > 0
                        anchors.verticalCenter: parent.verticalCenter
                        x: 4
                        width: 1
                        height: 22
                        color: Matus.Theming.outlineVariant
                    }
                    MouseArea {
                        id: mouse
                        x: tile.offset
                        width: dock.step
                        height: parent.height
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        property real startX: 0
                        property bool moved: false
                        onPressed: event => {
                            startX = event.x
                            moved = false
                        }
                        onPositionChanged: event => {
                            if (!(pressedButtons & Qt.LeftButton) || !tile.app.entry) return
                            const dx = event.x - startX
                            if (!moved && Math.abs(dx) < 7) return
                            if (moved && !tile.lifted) return
                            moved = true
                            dock.sourceSlot = tile.index
                            const step = dock.step
                            const last = tile.app.pinned ? dock.pinCount - 1 : tile.index
                            dock.dragOffset = Math.max(-tile.index * step, Math.min(dx, (last - tile.index) * step))
                            const slot = tile.index + Math.round(dock.dragOffset / step)
                            dock.dropSlot = slot < dock.pinCount ? slot : tile.index
                        }
                        onCanceled: if (tile.lifted) dock.cancelDrag()
                        onReleased: if (tile.lifted) dock.finishDrag()
                        onClicked: event => {
                            if (moved) return
                            const app = tile.app
                            if (event.button === Qt.RightButton) {
                                if (app.entry) dock.togglePin(app.id)
                            } else if (app.windows.length && event.button !== Qt.MiddleButton) {
                                const next = (app.windows.findIndex(w => w.activated) + 1) % app.windows.length
                                dock.focusFromDock(app.windows[next])
                            } else if (app.entry) app.entry.execute()
                        }
                        Item {
                            width: parent.width
                            height: parent.height
                            x: {
                                if (tile.lifted) return dock.dragOffset
                                if (tile.index > dock.sourceSlot && tile.index <= dock.dropSlot) return -dock.step
                                if (tile.index < dock.sourceSlot && tile.index >= dock.dropSlot) return dock.step
                                return 0
                            }
                            Behavior on x {
                                enabled: !tile.lifted
                                NumberAnimation { duration: 145; easing.type: Easing.OutCubic }
                            }
                            // Lock and fullscreen unmap the panel. Recreate its textures
                            // on remap, keeping normal hover reveals allocation-free.
                            Loader {
                                active: dock.visible
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: tile.lifted ? -10 : tile.hovered && !mouse.pressed ? -5 : -2
                                Behavior on anchors.verticalCenterOffset {
                                    NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
                                }
                                width: dock.iconSize
                                height: width
                                scale: tile.lifted ? 1.12 : mouse.pressed ? 0.92 : tile.hovered && Prefs.dockMagnify ? Prefs.dockZoom / 100 : 1
                                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                sourceComponent: Item {
                                    Rectangle {
                                        anchors.fill: parent
                                        visible: Prefs.dockIconTiles
                                        radius: Prefs.dockTileShape === "circle" ? width / 2 : Prefs.dockTileShape === "square"
                                            ? 4 : Math.max(6, Math.min(Prefs.dockRadius - 8, width * 0.3))
                                        color: Qt.alpha(Matus.Theming.surfaceOn, tile.hovered ? 0.16 : 0.08)
                                        border.width: 1
                                        border.color: Qt.alpha(Matus.Theming.surfaceOn, tile.hovered ? 0.18 : 0.10)
                                    }
                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: dock.iconInset
                                        cache: false
                                        sourceSize: Qt.size(96, 96)
                                        source: dock.iconFor(tile.app.id, tile.app.entry)
                                        fillMode: Image.PreserveAspectFit
                                    }
                                }
                            }
                            Rectangle {
                                visible: Prefs.dockShowIndicators
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: parent.height - 9
                                width: !tile.hovered && !tile.current && !tile.app.windows.length ? 0
                                    : Prefs.dockMark === "dots" ? 4
                                    : Prefs.dockMark === "underline" ? dock.iconSize * (tile.current ? 0.8 : 0.48)
                                    : tile.hovered ? 22 : tile.current ? 14 : 4
                                height: Prefs.dockMark === "underline" ? 2 : 4
                                Loader {
                                    anchors.fill: parent
                                    active: parent.visible && parent.width > 0 && Prefs.dockMark === "glow"
                                    sourceComponent: RectangularShadow {
                                        radius: 2; spread: 1; blur: 10
                                        color: Qt.alpha(Theme.pigment,0.78)
                                    }
                                }
                                radius: 2
                                color: tile.hovered || tile.current ? Matus.Theming.primary : Matus.Theming.surfaceVariantOn
                                Behavior on width { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: dockTooltip
        readonly property var target: dock.hoveredItem ?? row
        readonly property var app: dock.hoveredItem?.app
        x: Math.max(4, Math.min(dock.width - width - 4, body.x + row.x + target.x + (target.width + (target.offset ?? 0) - width) / 2))
        y: body.y - height - 10
        visible: dock.shown && Prefs.dockShowTooltips && (!!dock.hoveredItem)
        width: label.width + 24
        height: 30
        radius: 12
        color: Prefs.dockGlassEnabled ? "transparent" : Matus.Theming.surface
        Loader {
            anchors.fill: parent
            active: Prefs.dockGlassEnabled && dockTooltip.visible
            sourceComponent: DockLiquidGlass {
                radius: dockTooltip.radius
                compositorBacked: Prefs.dockGlassBehind === "compositor"
                screenX: dockTooltip.x
                screenY: dock.dockTopOnScreen + dockTooltip.y
                screenWidth: dock.screenW
                screenHeight: dock.screenH
                backdrop: dockWallpaper
                tint: Theme.m3?.surface ?? Matus.Theming.surface
                readable: true
            }
        }
        Text {
            id: label
            anchors.centerIn: parent
            z: 2
            text: parent.app ? (parent.app.entry?.name || parent.app.id)
                + (parent.app.windows.length > 1 ? "  ·  " + parent.app.windows.length : "") : ""
            font.family: Matus.Theming.fontFamily
            font.pixelSize: 13
            color: Matus.Theming.surfaceOn
        }
    }
}
