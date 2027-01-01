import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.services
import "../modules/matusnip" as Matus

FocusScope {
    id: picker
    required property var dock
    property var windows: []
    property bool standalone: false
    property int filterId: 0
    property int dropId: -1
    property string dragIcon: ""
    property point dragPoint
    property bool dragging: false
    readonly property var shown: filterId ? windows.filter(w => w.info.workspace.id === filterId) : windows
    readonly property var selectedWindow: windows[selected]
    readonly property int selectedWorkspace: selectedWindow?.info.workspace.id ?? 0
    readonly property var workspaceIds: {
        if (!expanded) return []
        const ids = new Set([1, 2, 3, 4, 5])
        for (const w of windows) ids.add(w.info.workspace.id)
        for (const ws of HyprlandData.workspaceIds) if (ws > 0) ids.add(ws)
        return Array.from(ids).sort((a,b) => a-b)
    }

    function indexFor(list, item) {
        return item ? list.findIndex(w => w.info.address === item.info.address) : -1
    }

    function overview() {
        if (expanded) { finish(false); return }
        hold.stop()
        standalone = true
        if (!cycling) cycle(0)
        hold.stop()
        requested()
    }

    function filterWorkspace(id) {
        const index = windows.findIndex(w => w.info.workspace.id === id)
        if (id && index < 0) {
            finish(false)
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + id + " })")
            return
        }
        filterId = id === filterId ? 0 : id
        if (filterId && selectedWorkspace !== id) selected = index
    }

    function moveWindow(item, id) {
        const address = normalizeAddr(item.info.address)
        if (!/^[0-9a-f]+$/.test(address) || id <= 0 || item.info.workspace.id === id) return
        Hyprland.dispatch('hl.dsp.window.move({ workspace = ' + id + ', follow = false, window = "address:0x' + address + '" })')
        const updated = windows.slice()
        const index = indexFor(windows, item)
        if (index < 0) return
        const workspace = { id: id, name: String(id) }
        updated[index] = { win: item.win, info: Object.assign({}, item.info, {workspace}) }
        filterId = 0
        selected = index
        windows = updated
        HyprlandData.updateWindowList()
    }

    function stopDrag() {
        dragging = false
        dropId = -1
        dragIcon = ""
    }

    Keys.onPressed: event => {
        if (!standalone) return
        if (event.key === Qt.Key_Escape) finish(false)
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) finish(true)
        else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) cycle(-1)
        else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) cycle(1)
        else if (event.key === Qt.Key_Up) cycle(-columns)
        else if (event.key === Qt.Key_Down) cycle(columns)
        else if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9) filterWorkspace(event.key - Qt.Key_0)
        else return
        event.accepted = true
    }
    property int selected: 0
    property string lastFocusedAddress: ""
    property string previousFocusedAddress: ""
    property double lastSwitchMs: 0
    readonly property var accentTone: Theme.toneFor("primary")
    readonly property bool cycling: windows.length > 0
    readonly property int cardWidth: 252
    readonly property int cardHeight: 184
    readonly property int cellWidth: 264
    readonly property int cellHeight: 196
    readonly property int columns: Math.max(1, Math.min(3, windows.length === 4 ? 2 : Math.max(2,windows.length), Math.floor((Screen.width - 84) / cellWidth)))
    readonly property int rows: Math.max(1, Math.min(3, Math.ceil(shown.length / columns), Math.floor((Screen.height - 210) / cellHeight)))
    readonly property int capacity: columns * rows
    readonly property int totalPages: Math.max(1, Math.ceil(shown.length / capacity))
    readonly property int page: Math.floor(Math.max(0,indexFor(shown, selectedWindow)) / capacity)
    required property bool expanded
    signal requested()
    signal dismissed()

    implicitWidth: columns * cellWidth - 12 + 28
    implicitHeight: rows * cellHeight - 12 + 126 + (totalPages > 1 ? 18 : 0)
    visible: expanded

    onExpandedChanged: {
        if (!expanded && (cycling || standalone))
            finish(false)
    }

    function normalizeAddr(addr: string): string {
        return String(addr || "").toLowerCase().replace(/^0x/, "")
    }

    function entryForWindow(info: var): var {
        const raw = dock.windowId(info)
        if (!raw) return null
        return dock.lookup(dock.mappedId(raw))
    }

    function currentActiveAddress(list: var): string {
        const activatedItem = list.find(item => item.win?.activated)
        if (activatedItem)
            return normalizeAddr(activatedItem.info.address)
        const activeFromData = normalizeAddr(HyprlandData._activeWindowAddress)
        if (activeFromData && list.some(item => normalizeAddr(item.info.address) === activeFromData))
            return activeFromData
        if (lastFocusedAddress && (Date.now() - lastSwitchMs) < 500
                && list.some(item => normalizeAddr(item.info.address) === lastFocusedAddress))
            return lastFocusedAddress
        return list.length > 0 ? normalizeAddr(list[0].info.address) : ""
    }

    function focusTarget(address: string, win: var): void {
        const hex = normalizeAddr(address)
        if (/^[0-9a-f]+$/i.test(hex)) {
            // Single atomic compositor focus call: switches workspace, scrolls into view,
            // and restores cursor.no_warps without racing a separate workspace dispatch.
            Quickshell.execDetached(["hyprctl", "eval", `
                local previous = hl.get_config("cursor.no_warps")
                hl.config({ cursor = { no_warps = true } })
                local ok, err = pcall(hl.dispatch, hl.dsp.focus({ window = "address:0x${hex}" }))
                hl.config({ cursor = { no_warps = previous } })
                if not ok then error(err) end
            `])
            return
        }
        if (win)
            dock.focusFromDock(win)
    }

    function cycle(delta: int): void {
        if (!cycling) {
            if (expanded) return
            const clients = HyprlandData.windowList
                .filter(c => c.mapped && !c.hidden && c.workspace?.id > 0
                    && !(c.initialClass === "oracle-ide-osgi-boot-OracleIdeLauncher" && c.initialTitle === "SQL Developer"))
                .sort((a, b) => a.focusHistoryID - b.focusHistoryID)
            const byAddress = new Map(
                ToplevelManager.toplevels.values
                    .filter(w => w?.HyprlandToplevel?.address)
                    .map(w => [normalizeAddr(w.HyprlandToplevel.address), w])
            )
            const rawList = clients
                .map(c => ({ info: c, win: byAddress.get(normalizeAddr(c.address)) }))
                .filter(item => item.win)
            if (!rawList.length)
                return

            const activeAddr = currentActiveAddress(rawList)
            // Keep active window at index 0 and previous MRU window at index 1 even if
            // HyprlandData's async client refresh is still in flight between rapid Alt+Tabs.
            const ordered = []
            const activeItem = rawList.find(item => normalizeAddr(item.info.address) === activeAddr)
            if (activeItem)
                ordered.push(activeItem)
            if ((Date.now() - lastSwitchMs) < 500 && previousFocusedAddress && previousFocusedAddress !== activeAddr) {
                const prevItem = rawList.find(item => normalizeAddr(item.info.address) === previousFocusedAddress)
                if (prevItem)
                    ordered.push(prevItem)
            }
            for (const item of rawList) {
                if (!ordered.includes(item))
                    ordered.push(item)
            }

            windows = ordered
            selected = ordered.length > 1
                ? ((0 + delta + ordered.length) % ordered.length)
                : 0
            if (!standalone) hold.restart()
        } else {
            if (!shown.length) return
            const next = (indexFor(shown, selectedWindow) + delta + shown.length * (columns + 1)) % shown.length
            selected = indexFor(windows, shown[next])
            hold.stop()
            if (!expanded)
                requested()
        }
    }

    function finish(commit: bool): void {
        if (!cycling && !standalone && !expanded)
            return
        const current = windows[0]
        const target = windows[selected]
        const win = target?.win
        const targetAddr = target?.info?.address ?? ""
        hold.stop()
        stopDrag()
        standalone = false
        filterId = 0
        selected = 0
        windows = []
        if (expanded) dismissed()
        if (commit && (targetAddr || win)) {
            previousFocusedAddress = normalizeAddr(current?.info?.address)
            lastFocusedAddress = normalizeAddr(targetAddr || win?.HyprlandToplevel?.address)
            lastSwitchMs = Date.now()
            focusTarget(targetAddr, win)
            HyprlandData.updateWindowList()
        }
    }

    // Keep one frozen frame per visited window. Scrolled-out columns cannot
    // produce a fresh frame until the compositor makes them visible again.
    Instantiator {
        id: frames
        model: ToplevelManager.toplevels
        delegate: ScreencopyView {
            id: frame
            required property var modelData
            property bool visited: false
            visible: false
            parent: picker
            live: false
            width: 236
            height: 138
            captureSource: visited ? modelData : null
            readonly property bool active: modelData?.activated ?? false
            onActiveChanged: if (active) refresh.restart()
            Component.onCompleted: if (active) refresh.restart()
            Timer {
                id: refresh
                interval: 120
                onTriggered: {
                    if (!frame.active) return
                    if (frame.visited) frame.captureFrame()
                    else frame.visited = true
                }
            }
        }
    }

    function cachedFrame(win) {
        for (let i = 0; i < frames.count; ++i) {
            const frame = frames.objectAt(i)
            if (frame?.modelData === win)
                return frame
        }
        return null
    }

    Timer {
        id: hold
        interval: 155
        onTriggered: if (picker.cycling) picker.requested()
    }

    Rectangle {
        anchors.fill: parent
        color: "transparent"

        RowLayout {
            id: heading
            x: 14
            y: 12
            width: parent.width - 28
            height: 32
            spacing: 10
            Text {
                text: "Workspaces"
                font.family: Theme.fontFamilyBody
                font.pixelSize: 18
                font.weight: Font.Medium
                color: Theme.text
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                text: picker.dragging ? "Drop on a workspace" : picker.standalone ? "Drag a window to move it" : "Release Alt to switch"
                font.family: Theme.fontFamilyBody
                font.pixelSize: 12
                color: Theme.subtext
                elide: Text.ElideRight
            }
            Matus.MatusIconButton {
                iconName: "close"
                iconColor: Theme.text
                buttonSize: 32
                iconSize: 16
                Accessible.name: "Cancel"
                onClicked: picker.finish(false)
            }
        }

        RowLayout {
            x: 14
            y: 54
            width: parent.width - 28
            height: 46
            spacing: 6
            Rectangle {
                Layout.preferredWidth: 62
                Layout.fillHeight: true
                radius: 14
                color: !picker.filterId ? Theme.accent : Theme.glassHigh
                Text {
                    anchors.centerIn: parent
                    text: "All  " + picker.windows.length
                    font.family: Theme.fontFamilyBody
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: !picker.filterId ? Theme.onAccent : Theme.text
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: picker.filterWorkspace(0)
                }
            }
            ListView {
                id: rail
                Layout.fillWidth: true
                Layout.fillHeight: true
                orientation: ListView.Horizontal
                clip: true
                spacing: 6
                boundsBehavior: Flickable.StopAtBounds
                model: picker.workspaceIds
                currentIndex: picker.workspaceIds.indexOf(picker.selectedWorkspace)
                highlightMoveDuration: 120
                readonly property int fit: Math.max(1,Math.min(7, count, Math.floor((width+spacing)/76)))
                delegate: Rectangle {
                    id: tile
                    required property int index
                    required property int modelData
                    readonly property var items: picker.windows.filter(w => w.info.workspace.id === modelData)
                    readonly property bool marked: modelData === picker.selectedWorkspace
                    readonly property bool hot: modelData === picker.dropId || modelData === picker.filterId
                    height: rail.height
                    width: Math.floor((rail.width + rail.spacing) / rail.fit) - rail.spacing
                    radius: 14
                    color: hot ? Theme.accent : marked ? Qt.alpha(Theme.accent,0.19)
                        : tileMouse.containsMouse ? Theme.glassHighest : Theme.glassLow
                    border.width: marked && !hot ? 1 : 0
                    border.color: Qt.alpha(Theme.accent,0.65)
                    Behavior on color { ColorAnimation { duration: 130 } }
                    Row {
                        anchors.centerIn: parent
                        spacing: 7
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: tile.modelData
                            font.family: Theme.fontFamilyBody
                            font.pixelSize: 14
                            font.weight: Font.Medium
                            color: tile.hot ? Theme.onAccent : tile.marked ? Theme.accent : Theme.text
                        }
                        Matus.MatusIcon {
                            visible: !tile.items.length
                            text: "add"
                            color: tile.hot ? Theme.onAccent : Theme.subtext
                            font.pixelSize: 16
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: -3
                            Repeater {
                                model: tile.items.slice(0, 3)
                                Image {
                                    required property var modelData
                                    readonly property var app: picker.entryForWindow(modelData.info)
                                    width: 18; height: 18
                                    sourceSize: Qt.size(36,36)
                                    source: picker.dock.iconFor(app?.id ?? modelData.info.class, app)
                                }
                            }
                        }
                    }
                    MouseArea {
                        id: tileMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: picker.filterWorkspace(tile.modelData)
                        onWheel: wheel => {
                            const dx = wheel.angleDelta.x || wheel.angleDelta.y
                            rail.contentX = Math.max(0, Math.min(rail.contentWidth-rail.width, rail.contentX - dx))
                        }
                    }
                }
            }
        }
        Text {
            visible: !picker.windows.length
            anchors.centerIn: gridHost
            text: "No open windows"
            font.family: Theme.fontFamilyBody
            color: Theme.subtext
        }
        Rectangle {
            visible: picker.dragging
            z: 5
            x: picker.dragPoint.x-22
            y: picker.dragPoint.y-22
            width: 44; height: 44; radius: 16
            color: Theme.glassHighest
            border.color: Theme.accent
            Image { anchors.centerIn: parent; width: 28; height: 28; source: picker.dragIcon }
        }

        Item {
            id: gridHost
            x: 14
            y: 112
            width: parent.width - 28
            height: parent.height - (picker.totalPages > 1 ? 144 : 126)

            Repeater {
                id: cards
                model: picker.visible
                    ? picker.shown.slice(picker.page * picker.capacity, (picker.page + 1) * picker.capacity)
                    : []

                delegate: Rectangle {
                    id: card
                    required property int index
                    required property var modelData
                    readonly property int slotIndex: picker.indexFor(picker.windows, modelData)
                    readonly property bool chosen: picker.selected === slotIndex && slotIndex >= 0
                    readonly property bool hovered: cardArea.containsMouse
                    readonly property var entry: picker.entryForWindow(modelData.info)
                    readonly property int rowStart: Math.floor(index / picker.columns) * picker.columns
                    readonly property int rowCount: Math.min(picker.columns, cards.count - rowStart)

                    x: (picker.columns - rowCount) * (picker.cellWidth / 2) + (index % picker.columns) * picker.cellWidth
                    y: Math.floor(index / picker.columns) * picker.cellHeight
                    width: picker.cardWidth
                    height: picker.cardHeight
                    radius: 16
                    border.width: chosen ? 2 : 0
                    border.color: picker.accentTone.accent
                    color: chosen
                        ? Matus.Theming.mix(picker.accentTone.accent, Matus.Theming.surfaceContainerHigh, 0.22)
                        : (hovered
                            ? Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.5)
                            : Matus.Theming.surfaceContainerLow)
                    scale: cardArea.containsPress ? 0.975 : 1.0
                    transformOrigin: Item.Center

                    Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                    // Hero live preview container (image-first, clean symmetric 8px inset)
                    ClippingRectangle {
                        id: previewFrame
                        x: 8
                        y: 8
                        width: card.width - 16
                        height: 138
                        radius: 11
                        color: Matus.Theming.surfaceContainerLowest
                        opacity: card.chosen ? 1.0 : (card.hovered ? 0.88 : 0.62)

                        Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                        ScreencopyView {
                            id: preview
                            anchors.centerIn: parent
                            readonly property real ratio: card.modelData.info.size[0] / Math.max(1, card.modelData.info.size[1])
                            width: Math.min(parent.width, parent.height * ratio)
                            height: Math.min(parent.height, parent.width / ratio)
                            captureSource: card.modelData.win ?? null
                            live: picker.expanded
                        }

                        ShaderEffectSource {
                            id: cached
                            readonly property var snapshot: picker.cachedFrame(card.modelData.win)
                            visible: !preview.hasContent && !!snapshot?.hasContent
                            sourceItem: visible ? snapshot : null
                            anchors.fill: preview
                        }

                        // Soft fallback aura for unvisited off-screen windows
                        Rectangle {
                            visible: !preview.hasContent && !cached.visible
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: -10
                            width: 54
                            height: 54
                            radius: 27
                            color: card.chosen
                                ? Theme.alpha(picker.accentTone.accent, 0.16)
                                : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.06)

                            Image {
                                anchors.centerIn: parent
                                width: 34
                                height: 34
                                source: icon.source
                                sourceSize: Qt.size(64, 64)
                            }
                        }

                        Matus.MatusText {
                            visible: !preview.hasContent && !cached.visible
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 16
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: parent.width - 28
                            horizontalAlignment: Text.AlignHCenter
                            text: card.modelData.info.title
                            size: 11
                            weight: Matus.MatusText.Weight.Regular
                            color: Matus.Theming.surfaceVariantOn
                            elide: Text.ElideRight
                        }
                    }

                    // Compact metadata footer below preview
                    RowLayout {
                        anchors.left: parent.left
                        anchors.leftMargin: 11
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.top: previewFrame.bottom
                        anchors.topMargin: 6
                        height: 24
                        spacing: 7

                        Image {
                            id: icon
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            Layout.alignment: Qt.AlignVCenter
                            opacity: card.chosen ? 1.0 : 0.78
                            source: picker.dock.iconFor(card.entry?.id ?? card.modelData.info.class, card.entry)
                            sourceSize: Qt.size(48, 48)
                        }

                        Matus.MatusText {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            text: card.modelData.info.title || card.entry?.name || card.modelData.info.class
                            textFormat: Text.PlainText
                            size: 12
                            weight: Matus.MatusText.Weight.Medium
                            axes: ({ "wght": card.chosen ? 560 : 450, "wdth": 100 })
                            color: card.chosen ? Matus.Theming.surfaceOn : Matus.Theming.surfaceVariantOn
                            elide: Text.ElideRight
                        }

                        Matus.MatusText {
                            Layout.alignment: Qt.AlignVCenter
                            text: "ws " + card.modelData.info.workspace.name
                            size: 11
                            weight: Matus.MatusText.Weight.Regular
                            axes: ({ "wght": 460, "wdth": 100 })
                            color: card.chosen ? picker.accentTone.accent : Matus.Theming.outline
                        }
                    }

                    MouseArea {
                        id: cardArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onWheel: wheel => picker.cycle(wheel.angleDelta.y < 0 ? 1 : -1)
                        property point origin
                        preventStealing: true
                        onPressed: mouse => origin = Qt.point(mouse.x, mouse.y)
                        onPositionChanged: mouse => {
                            if (!pressed || (!picker.dragging && Math.hypot(mouse.x-origin.x,mouse.y-origin.y) < 9)) return
                            picker.dragging = true
                            picker.dragIcon = icon.source.toString()
                            picker.dragPoint = mapToItem(picker, mouse.x, mouse.y)
                            const p = mapToItem(rail, mouse.x, mouse.y)
                            const i = p.x >= 0 && p.x < rail.width ? rail.indexAt(p.x+rail.contentX,p.y) : -1
                            picker.dropId = picker.workspaceIds[i] ?? -1
                        }
                        onCanceled: picker.stopDrag()
                        onReleased: mouse => {
                            const dest = picker.dropId
                            const dragged = picker.dragging
                            picker.stopDrag()
                            if (dragged) {
                                if (dest > 0) picker.moveWindow(card.modelData, dest)
                            } else if (containsMouse) {
                                picker.selected = card.slotIndex
                                picker.finish(true)
                            }
                        }
                    }
                }
            }
        }

        Timer {
            interval: 45
            repeat: true
            running: picker.dragging && rail.contentWidth > rail.width
            onTriggered: {
                const p = rail.mapFromItem(picker, picker.dragPoint.x, picker.dragPoint.y)
                if (p.y < 0 || p.y > rail.height) return
                const step = p.x < 20 ? -12 : p.x > rail.width - 20 ? 12 : 0
                if (!step) return
                rail.contentX = Math.min(rail.contentWidth - rail.width, Math.max(0,rail.contentX + step))
                picker.dropId = picker.workspaceIds[rail.indexAt(p.x+rail.contentX,p.y)] ?? -1
            }
        }

        // Page indicator pills when window count exceeds grid capacity
        Row {
            visible: picker.totalPages > 1
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6

            Repeater {
                model: picker.totalPages
                delegate: Rectangle {
                    required property int index
                    readonly property bool activePage: index === picker.page
                    width: activePage ? 16 : 6
                    height: 6
                    radius: 3
                    color: activePage
                        ? picker.accentTone.accent
                        : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.25)

                    Behavior on width { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                }
            }
        }
    }
}
