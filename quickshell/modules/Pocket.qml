pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.services

PanelWindow {
    id: pocket

    required property var dock
    required property bool locked
    required property bool suppressed
    readonly property string prefix: "special:dy-pocket-"
    readonly property string openName: HyprlandData.monitors.find(m => m.name === screen?.name)?.specialWorkspace?.name ?? ""
    property var names: []
    property var windows: ({})
    property string last: ""
    readonly property string current: openName.startsWith(prefix) ? openName : last
    property int first: 0
    readonly property int capacity: Math.max(1, Math.floor((screen.height - 128) / 56))
    readonly property int shown: Math.min(names.length, capacity)

    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    visible: !locked && !suppressed && shown > 0
    color: "transparent"
    anchors { top: true; left: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "dynamic-you-pocket"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // Only allocate the full drag surface while the pointer is down.
    implicitWidth: dragging ? screen.width : Math.min(280, screen.width)
    margins.left: dragging || leftEdge ? 0 : screen.width - implicitWidth
    mask: Region { item: rack }

    // Keep the delegates stable across title changes, and group child dialogs
    // with their parent. Hyprland is the sole source of truth on reload.
    function reconcile(): void {
        const current = {}
        for (const w of HyprlandData.windowList) {
            const name = String(w.workspace?.name ?? "")
            if (!w.mapped || !name.startsWith(prefix)) continue
            if (!current[name] || name.endsWith("-" + w.stableId)) current[name] = w
        }
        const kept = names.filter(name => current[name])
        const added = Object.keys(current).filter(name => !names.includes(name))
        windows = current
        if (added.length || kept.length !== names.length) {
            names = kept.concat(added)
            if (added.length || !current[last]) last = names[names.length - 1] ?? ""
            first = Math.max(0, added.length ? names.length - capacity : Math.min(first, names.length - capacity))
        }
    }
    Component.onCompleted: reconcile()
    Connections {
        target: HyprlandData
        function onWindowListChanged() { pocket.reconcile() }
    }
    onCapacityChanged: first = Math.max(0, Math.min(first, names.length - capacity))
    onOpenNameChanged: if (openName.startsWith(prefix)) last = openName
    onVisibleChanged: if (!visible) dragging = false

    function dispatch(action: string, name: string): void {
        if (locked || (action !== "stash" && !/^special:dy-pocket-[ft]-[a-f0-9]+$/i.test(name))) return
        if (action === "peek") last = name
        const path = JSON.stringify(Quickshell.shellPath("scripts/pocket.lua"))
        Quickshell.execDetached(["hyprctl", "eval", "dofile(" + path + ")('" + action + "','" + name + "')"])
    }
    GlobalShortcut {
        name: "pocketWindow"
        description: "Pocket the focused window or tuck its preview away"
        onPressed: pocket.dispatch("stash", "")
    }
    GlobalShortcut {
        name: "peekPocket"
        description: "Show or hide the last Pocket window"
        onPressed: pocket.dispatch("peek", pocket.current)
    }

    GlobalShortcut {
        name: "restorePocket"
        description: "Restore the last Pocket window to this workspace"
        onPressed: pocket.dispatch("release", pocket.current)
    }

    property bool leftEdge: false
    property real fraction: 0.42
    property bool dragging: false
    property real dragX: 0
    property real dragY: 0
    readonly property int rangeY: Math.max(0, height - rack.height - 128)
    Item {
        id: rack
        width: 48
        height: Math.max(0, pocket.shown * 56 - 8)
        x: pocket.dragging ? pocket.dragX : pocket.leftEdge ? 10 : pocket.width - width - 10
        y: pocket.dragging ? pocket.dragY : 64 + Math.round(pocket.rangeY * pocket.fraction)

        Repeater {
            model: pocket.shown
            delegate: Item {
                id: bubble
                required property int index
                readonly property string key: pocket.names[index + pocket.first] ?? ""
                readonly property var win: pocket.windows[key]
                readonly property string appId: pocket.dock.mappedId(win?.class || win?.initialClass || "")
                readonly property var app: appId ? pocket.dock.lookup(appId) : null
                readonly property bool expanded: key === pocket.openName
                readonly property bool hint: pointer.containsMouse && !pointer.pressed && !pocket.dragging
                y: index * 56
                width: 48
                height: 48
                Rectangle {
                    width: 204
                    height: 48
                    radius: 16
                    x: pocket.leftEdge ? 58 : -214
                    color: Theme.m3.surface_container
                    opacity: bubble.hint ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 125 } }
                    Text {
                        x: 14; y: 6; width: parent.width - 28
                        text: bubble.win?.title || bubble.app?.name || bubble.appId
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: Theme.text
                        font.family: "Google Sans Flex"; font.pixelSize: 13
                    }
                    Text {
                        x: 14; y: 25
                        text: (bubble.expanded ? "Hide" : "Open") + "  ·  Right-click to restore"
                        color: Theme.subtext
                        font.family: "Google Sans Flex"; font.pixelSize: 11
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: bubble.expanded ? Theme.accent : Theme.m3.surface_container
                    border.width: 1
                    border.color: bubble.hint ? Theme.accent : Qt.alpha(Theme.accent, 0.42)
                    scale: pointer.pressed ? 0.92 : bubble.hint ? 1.07 : 1
                    Behavior on scale { NumberAnimation { duration: 145; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 160 } }
                    Image {
                        anchors.centerIn: parent
                        width: 30; height: 30
                        sourceSize: Qt.size(60, 60)
                        source: pocket.dock.iconFor(bubble.app?.id || bubble.appId, bubble.app)
                        fillMode: Image.PreserveAspectFit
                    }
                    transform: Translate {
                        id: slide
                        NumberAnimation on x {
                            from: pocket.leftEdge ? -58 : 58; to: 0
                            duration: 280; easing.type: Easing.OutBack; easing.overshoot: 0.85
                        }
                    }
                }
                MouseArea {
                    id: pointer
                    Accessible.role: Accessible.Button
                    Accessible.name: "Pocket " + (bubble.app?.name || bubble.appId)
                    Accessible.onPressAction: pocket.dispatch("peek", bubble.key)
                    anchors.fill: parent
                    cursorShape: pocket.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    hoverEnabled: true
                    property point origin
                    property string pressedKey
                    onPressed: mouse => {
                        origin = Qt.point(mouse.x, mouse.y)
                        pressedKey = bubble.key
                    }
                    onPositionChanged: mouse => {
                        if (!(pressedButtons & Qt.LeftButton)) return
                        const dx = mouse.x - origin.x, dy = mouse.y - origin.y
                        if (!pocket.dragging && Math.hypot(dx, dy) < 6) return
                        pocket.dragX = Math.max(10, Math.min(pocket.screen.width - 58, pocket.margins.left + rack.x + dx))
                        pocket.dragY = Math.max(64, Math.min(64 + pocket.rangeY, rack.y + dy))
                        pocket.dragging = true
                    }
                    onReleased: mouse => {
                        if (pocket.dragging) {
                            pocket.leftEdge = pocket.dragX + 24 < pocket.screen.width / 2
                            pocket.fraction = (pocket.dragY - 64) / Math.max(1, pocket.rangeY)
                            pocket.dragging = false
                        } else if (pressedKey === bubble.key && containsMouse) {
                            pocket.dispatch(mouse.button === Qt.RightButton ? "release" : "peek", bubble.key)
                        }
                    }
                    onCanceled: pocket.dragging = false
                    onWheel: event => {
                        pocket.first = Math.max(0, Math.min(pocket.names.length - pocket.capacity,
                            pocket.first + (event.angleDelta.y < 0 ? 1 : -1)))
                    }
                }
            }
        }
    }
}
