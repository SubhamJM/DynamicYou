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

    // Safe margins respecting top bar and screen edges
    readonly property int edgePad: 10
    readonly property int topSafe: 52
    readonly property int bottomSafe: 14
    readonly property int snapThreshold: 52
    readonly property real dragThreshold: 4

    // Persisted placement across reloads ("free" | "left" | "right" | "top" | "bottom")
    PersistentProperties {
        id: props
        reloadableId: "pocket"
        property string edge: "right"
        property real xFrac: 1.0
        property real yFrac: 0.42
    }

    readonly property bool horizontal: props.edge === "top" || props.edge === "bottom"
    readonly property int capacity: Math.max(1, Math.floor(((pocket.horizontal ? screen.width : screen.height) - 128) / 56))
    readonly property int shown: Math.min(names.length, capacity)

    readonly property real rackLength: Math.max(48, pocket.shown * 56 - 8)
    readonly property real rackW: pocket.horizontal ? pocket.rackLength : 48
    readonly property real rackH: pocket.horizontal ? 48 : pocket.rackLength
    readonly property real rangeX: Math.max(0, pocket.width - pocket.rackW - pocket.edgePad * 2)
    readonly property real rangeY: Math.max(0, pocket.height - pocket.rackH - pocket.topSafe - pocket.bottomSafe)

    property bool dragging: false
    property real dragX: 0
    property real dragY: 0
    property string snapCandidate: "free"

    readonly property real restX: {
        if (props.edge === "left")
            return pocket.edgePad
        if (props.edge === "right")
            return pocket.width - pocket.rackW - pocket.edgePad
        return pocket.edgePad + Math.round(pocket.rangeX * Math.max(0, Math.min(1, props.xFrac)))
    }
    readonly property real restY: {
        if (props.edge === "top")
            return pocket.topSafe
        if (props.edge === "bottom")
            return pocket.height - pocket.rackH - pocket.bottomSafe
        return pocket.topSafe + Math.round(pocket.rangeY * Math.max(0, Math.min(1, props.yFrac)))
    }

    function computeSnapEdge(px: real, py: real): string {
        const dLeft = Math.abs(px - pocket.edgePad)
        const dRight = Math.abs((pocket.width - pocket.edgePad - pocket.rackW) - px)
        const dTop = Math.abs(py - pocket.topSafe)
        const dBottom = Math.abs((pocket.height - pocket.bottomSafe - pocket.rackH) - py)
        const best = Math.min(dLeft, dRight, dTop, dBottom)
        if (best > pocket.snapThreshold)
            return "free"
        if (best === dLeft)
            return "left"
        if (best === dRight)
            return "right"
        if (best === dTop)
            return "top"
        return "bottom"
    }

    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    visible: !locked && !suppressed && shown > 0
    color: "transparent"
    // Full-screen transparent overlay prevents Wayland surface resize jumps mid-drag;
    // Region mask restricts input strictly to rack when idle so underlying windows stay clickable.
    anchors { top: true; left: true; right: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "dynamic-you-pocket"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: pocket.dragging ? dragOverlay : rack }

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
    onVisibleChanged: {
        if (!visible) {
            dragging = false
            snapCandidate = "free"
        }
    }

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

    // Full-screen static coordinate reference & active-drag pointer catcher
    Item {
        id: dragOverlay
        anchors.fill: parent
    }

    // Subtle magnetic edge-snap preview indicator while dragging inside a snap zone
    Item {
        id: snapPreview
        readonly property bool showing: pocket.dragging && pocket.snapCandidate !== "free"
        readonly property bool isHoriz: pocket.snapCandidate === "top" || pocket.snapCandidate === "bottom"
        readonly property real span: 56

        opacity: showing ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }

        x: {
            if (pocket.snapCandidate === "left") return 4
            if (pocket.snapCandidate === "right") return pocket.width - 14
            return Math.max(pocket.edgePad, Math.min(pocket.width - pocket.edgePad - span, pocket.dragX + (pocket.rackW - span) / 2))
        }
        y: {
            if (pocket.snapCandidate === "top") return pocket.topSafe - 6
            if (pocket.snapCandidate === "bottom") return pocket.height - pocket.bottomSafe - 4
            return Math.max(pocket.topSafe, Math.min(pocket.height - pocket.bottomSafe - span, pocket.dragY + (pocket.rackH - span) / 2))
        }
        width: isHoriz ? span : 10
        height: isHoriz ? 10 : span

        Rectangle {
            anchors.fill: parent
            radius: 5
            color: Qt.alpha(Theme.accent, 0.22)
        }
        Rectangle {
            anchors.centerIn: parent
            width: snapPreview.isHoriz ? parent.width - 4 : 4
            height: snapPreview.isHoriz ? 4 : parent.height - 4
            radius: 2
            color: Theme.accent
        }
    }

    Item {
        id: rack
        width: pocket.rackW
        height: pocket.rackH
        x: pocket.dragging ? pocket.dragX : pocket.restX
        y: pocket.dragging ? pocket.dragY : pocket.restY

        // Crisp 1:1 tracking while dragging; silky settle easing on edge snap release
        Behavior on x {
            enabled: !pocket.dragging
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        Behavior on y {
            enabled: !pocket.dragging
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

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
                readonly property bool showTooltipRight: (rack.x + x + width / 2) < pocket.width / 2
                readonly property bool showTooltipBelow: (rack.y + y + height / 2) < pocket.height / 2

                x: pocket.horizontal ? index * 56 : 0
                y: pocket.horizontal ? 0 : index * 56
                width: 48
                height: 48

                // Context tooltip automatically flips away from nearest edge
                Rectangle {
                    width: 204
                    height: 48
                    radius: 16
                    x: pocket.horizontal
                        ? Math.max(pocket.edgePad - rack.x - bubble.x,
                            Math.min(pocket.width - pocket.edgePad - width - rack.x - bubble.x, (bubble.width - width) / 2))
                        : (bubble.showTooltipRight ? 58 : -214)
                    y: pocket.horizontal ? (bubble.showTooltipBelow ? 58 : -58) : 0
                    color: Theme.m3.surface_container
                    border.width: 1
                    border.color: Qt.alpha(Theme.m3.outline_variant, 0.35)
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
                        text: (bubble.expanded ? "Hide" : "Open") + "  ·  Drag  ·  Right-click restore"
                        color: Theme.subtext
                        font.family: "Google Sans Flex"; font.pixelSize: 11
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: bubble.expanded ? Theme.accent : Theme.m3.surface_container
                    border.width: (pocket.dragging && pocket.snapCandidate !== "free") ? 1.5 : 1
                    border.color: (bubble.hint || pocket.dragging) ? Theme.accent : Qt.alpha(Theme.accent, 0.42)
                    scale: pocket.dragging && pointer.pressed ? 1.08 : (pointer.pressed ? 0.92 : (bubble.hint ? 1.07 : 1))
                    Behavior on scale { NumberAnimation { duration: 145; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 160 } }
                    Behavior on border.color { ColorAnimation { duration: 140 } }
                    Image {
                        anchors.centerIn: parent
                        width: 30; height: 30
                        sourceSize: Qt.size(60, 60)
                        source: pocket.dock.iconFor(bubble.app?.id || bubble.appId, bubble.app)
                        fillMode: Image.PreserveAspectFit
                    }
                    transform: Translate {
                        id: entrySlide
                    }
                    NumberAnimation {
                        id: entryXAnim
                        target: entrySlide
                        property: "x"
                        from: props.edge === "left" ? -58 : 58
                        to: 0
                        duration: 280
                        easing.type: Easing.OutBack
                        easing.overshoot: 0.85
                    }
                    NumberAnimation {
                        id: entryYAnim
                        target: entrySlide
                        property: "y"
                        from: props.edge === "top" ? -58 : 58
                        to: 0
                        duration: 280
                        easing.type: Easing.OutBack
                        easing.overshoot: 0.85
                    }
                    Component.onCompleted: {
                        if (props.edge === "left" || props.edge === "right")
                            entryXAnim.start()
                        else if (props.edge === "top" || props.edge === "bottom")
                            entryYAnim.start()
                    }
                }

                MouseArea {
                    id: pointer
                    Accessible.role: Accessible.Button
                    Accessible.name: "Pocket " + (bubble.app?.name || bubble.appId)
                    Accessible.onPressAction: pocket.dispatch("peek", bubble.key)
                    anchors.fill: parent
                    cursorShape: pocket.dragging
                        ? Qt.ClosedHandCursor
                        : (containsMouse ? Qt.OpenHandCursor : Qt.ArrowCursor)
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    hoverEnabled: true

                    property point pressGlobal
                    property real startRackX: 0
                    property real startRackY: 0
                    property string pressedKey: ""
                    property bool movedPastThreshold: false

                    onPressed: mouse => {
                        pressGlobal = pointer.mapToItem(dragOverlay, mouse.x, mouse.y)
                        startRackX = rack.x
                        startRackY = rack.y
                        pressedKey = bubble.key
                        movedPastThreshold = false
                    }
                    onPositionChanged: mouse => {
                        if (!(pressedButtons & Qt.LeftButton)) return
                        const cur = pointer.mapToItem(dragOverlay, mouse.x, mouse.y)
                        const dx = cur.x - pressGlobal.x
                        const dy = cur.y - pressGlobal.y
                        if (!movedPastThreshold && Math.hypot(dx, dy) < pocket.dragThreshold) return
                        movedPastThreshold = true
                        const nx = Math.max(pocket.edgePad,
                            Math.min(pocket.width - pocket.rackW - pocket.edgePad, startRackX + dx))
                        const ny = Math.max(pocket.topSafe,
                            Math.min(pocket.height - pocket.rackH - pocket.bottomSafe, startRackY + dy))
                        pocket.dragX = nx
                        pocket.dragY = ny
                        pocket.snapCandidate = pocket.computeSnapEdge(nx, ny)
                        pocket.dragging = true
                    }
                    onReleased: mouse => {
                        if (movedPastThreshold && pocket.dragging) {
                            const target = pocket.snapCandidate
                            const finalW = (target === "top" || target === "bottom") ? pocket.rackLength : 48
                            const finalH = (target === "top" || target === "bottom") ? 48 : pocket.rackLength
                            const rx = Math.max(1, pocket.width - finalW - pocket.edgePad * 2)
                            const ry = Math.max(1, pocket.height - finalH - pocket.topSafe - pocket.bottomSafe)
                            props.edge = target
                            props.xFrac = target === "left" ? 0
                                : target === "right" ? 1
                                : Math.max(0, Math.min(1, (pocket.dragX - pocket.edgePad) / rx))
                            props.yFrac = target === "top" ? 0
                                : target === "bottom" ? 1
                                : Math.max(0, Math.min(1, (pocket.dragY - pocket.topSafe) / ry))
                            pocket.dragging = false
                            pocket.snapCandidate = "free"
                        } else if (pressedKey === bubble.key && containsMouse) {
                            pocket.dispatch(mouse.button === Qt.RightButton ? "release" : "peek", bubble.key)
                        }
                        movedPastThreshold = false
                    }
                    onCanceled: {
                        pocket.dragging = false
                        pocket.snapCandidate = "free"
                        movedPastThreshold = false
                    }
                    onWheel: event => {
                        pocket.first = Math.max(0, Math.min(pocket.names.length - pocket.capacity,
                            pocket.first + (event.angleDelta.y < 0 ? 1 : -1)))
                    }
                }
            }
        }
    }
}
