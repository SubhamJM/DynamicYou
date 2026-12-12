pragma ComponentBehavior: Bound

import QtQuick
import QtCore
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import "./matusnip" as Matus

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

    readonly property var apps: {
        const groups = new Map()
        const entries = DesktopEntries.applications.values
        function add(raw, window) {
            if (!raw) return
            const key = raw.toLowerCase()
            const mapped = ({"dev.ardia.browser":"ardia", "spotify":"spotify", "zen-browser":"zen"})[key] || raw
            const entry = entries.find(e => e.id === mapped) ?? DesktopEntries.heuristicLookup(mapped)
            if (!window && !entry) return
            const id = entry?.id || mapped
            if (!groups.has(id))
                groups.set(id, { id, entry, windows: [], pinned: !window })
            if (window) groups.get(id).windows.push(window)
        }
        for (const id of preferences.pins) add(id, null)
        for (const win of ToplevelManager.toplevels.values) add(win.appId, win)
        return Array.from(groups.values()).filter(app => app.pinned || Prefs.dockShowRunning)
    }
    readonly property int pinCount: apps.filter(app => app.pinned).length
    readonly property bool divided: pinCount > 0 && pinCount < apps.length
    readonly property int bottomGap: Prefs.dockBottomMargin
    readonly property int step: Math.min(Prefs.dockIconSize + Prefs.dockSpacing,
        Math.floor((width - 48) / Math.max(1, apps.length)))
    readonly property int iconSize: Math.min(Prefs.dockIconSize, step - 6)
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
            duration: dock.shown ? 235 : NotchConfig.animContentEnter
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

    Rectangle {
        id: body
        anchors.horizontalCenter: parent.horizontalCenter
        width: row.width + 16
        height: dock.iconSize + 22
        y: dock.height - Math.round((height + dock.bottomGap) * dock.reveal)
        opacity: dock.reveal
        radius: Math.min(Prefs.dockRadius, height / 2)
        color: Matus.Theming.surface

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
                                sourceComponent: Image {
                                    cache: false
                                    sourceSize: Qt.size(96, 96)
                                    source: dock.iconFor(tile.app.id, tile.app.entry)
                                    fillMode: Image.PreserveAspectFit
                                }
                                scale: tile.lifted ? 1.12 : mouse.pressed ? 0.92 : tile.hovered && Prefs.dockMagnify ? 1.06 : 1
                                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                            }
                            Rectangle {
                                visible: Prefs.dockShowIndicators
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: parent.height - 9
                                width: tile.hovered ? 22 : tile.current ? 14 : tile.app.windows.length ? 4 : 0
                                height: 4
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
        readonly property var target: dock.hoveredItem ?? row
        readonly property var app: dock.hoveredItem?.app
        x: Math.max(4, Math.min(dock.width - width - 4, body.x + row.x + target.x + (target.width + (target.offset ?? 0) - width) / 2))
        y: body.y - height - 10
        visible: dock.shown && Prefs.dockShowTooltips && (!!dock.hoveredItem)
        width: label.width + 24
        height: 30
        radius: 12
        color: Matus.Theming.surface
        Text {
            id: label
            anchors.centerIn: parent
            text: parent.app ? (parent.app.entry?.name || parent.app.id)
                + (parent.app.windows.length > 1 ? "  ·  " + parent.app.windows.length : "") : ""
            font.family: Matus.Theming.fontFamily
            font.pixelSize: 13
            color: Matus.Theming.surfaceOn
        }
    }
}
