pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import QtCore
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import "./matusnip" as Matus

PanelWindow {
    id: dock
    required property bool occupied
    required property bool suppressed
    signal launcherRequested()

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
        Math.floor((width - 48) / (apps.length + 1)))
    readonly property int iconSize: Math.min(Prefs.dockIconSize, step - 6)
    readonly property bool interacting: pointer.hovered || launcher.containsMouse || !!hoveredItem
    readonly property bool shown: !suppressed && ((!occupied && !Prefs.dockAutoHide) || interacting || linger.running)
    onSuppressedChanged: if (suppressed) linger.stop()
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
            MouseArea {
                id: launcher
                width: dock.step
                height: body.height
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: dock.launcherRequested()
                Shape {
                    id: kitsune
                    anchors.centerIn: parent
                    width: 48
                    height: 48
                    preferredRendererType: Shape.CurveRenderer
                    scale: dock.iconSize / 48 * (launcher.pressed ? 0.92 : launcher.containsMouse ? 1.09 : 1)
                    rotation: launcher.containsMouse ? -6 : 0
                    Behavior on rotation { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                    ShapePath {
                        strokeWidth: -1
                        fillColor: Matus.Theming.surfaceOn
                        PathSvg { path: "M4 3 Q12 5 18 12 Q24 10 30 12 Q36 5 44 3 Q45 12 41 22 L44 30 Q35 33 29 41 Q24 47 19 41 Q13 33 4 30 L7 22 Q3 12 4 3Z" }
                    }
                    ShapePath {
                        strokeWidth: -1
                        fillColor: Matus.Theming.primaryContainer
                        PathSvg { path: "M7 8 L15 14 L10 19 Z M41 8 L33 14 L38 19 Z M24 13 L27 18 L24 23 L21 18 Z M7 29 L15 27 L18 31 Z M41 29 L33 27 L30 31 Z M12 32 L19 33 L20 36 Z M36 32 L29 33 L28 36 Z" }
                    }
                    ShapePath {
                        strokeWidth: -1
                        fillColor: Matus.Theming.surface
                        PathSvg { path: "M9 19 Q17 21 21 28 Q12 28 9 19 Z M39 19 Q31 21 27 28 Q36 28 39 19 Z M20 35 Q24 33 28 35 L24 39 Z" }
                    }
                }
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 22
                color: Matus.Theming.outlineVariant
            }
            Repeater {
                id: buttons
                model: dock.apps
                delegate: Item {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property var app: modelData
                    readonly property bool current: app.windows.some(w => w?.activated)
                    readonly property bool hovered: mouse.containsMouse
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
                        onClicked: event => {
                            const app = tile.app
                            if (event.button === Qt.RightButton) {
                                if (app.entry) preferences.pins = app.pinned
                                    ? preferences.pins.filter(id => id !== app.id)
                                    : [...preferences.pins, app.id]
                            } else if (app.windows.length && event.button !== Qt.MiddleButton) {
                                const next = (app.windows.findIndex(w => w.activated) + 1) % app.windows.length
                                app.windows[next].activate()
                            } else if (app.entry) app.entry.execute()
                        }
                        Image {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: tile.hovered && !mouse.pressed ? -5 : -2
                            Behavior on anchors.verticalCenterOffset {
                                NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
                            }
                            width: dock.iconSize
                            height: width
                            sourceSize: Qt.size(96, 96)
                            source: dock.iconFor(tile.app.id, tile.app.entry)
                            fillMode: Image.PreserveAspectFit
                            scale: mouse.pressed ? 0.92 : tile.hovered && Prefs.dockMagnify ? 1.06 : 1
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

    Rectangle {
        readonly property var target: dock.hoveredItem ?? launcher
        readonly property var app: dock.hoveredItem?.app
        x: Math.max(4, Math.min(dock.width - width - 4, body.x + row.x + target.x + (target.width - width) / 2))
        y: body.y - height - 10
        visible: dock.shown && Prefs.dockShowTooltips && (launcher.containsMouse || !!dock.hoveredItem)
        width: label.width + 24
        height: 30
        radius: 12
        color: Matus.Theming.surface
        Text {
            id: label
            anchors.centerIn: parent
            text: parent.app ? (parent.app.entry?.name || parent.app.id)
                + (parent.app.windows.length > 1 ? "  ·  " + parent.app.windows.length : "") : "Applications"
            font.family: Matus.Theming.fontFamily
            font.pixelSize: 13
            color: Matus.Theming.surfaceOn
        }
    }
}
