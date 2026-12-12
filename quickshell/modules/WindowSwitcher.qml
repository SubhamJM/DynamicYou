import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.services
import "./matusnip" as Matus

FocusScope {
    id: picker
    required property var dock
    property var windows: []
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
    readonly property int columns: Math.max(1, Math.min(3, windows.length, Math.floor((Screen.width - 84) / cellWidth)))
    readonly property int rows: Math.max(1, Math.min(3, Math.ceil(windows.length / columns), Math.floor((Screen.height - 150) / cellHeight)))
    readonly property int capacity: columns * rows
    readonly property int totalPages: Math.max(1, Math.ceil(windows.length / capacity))
    readonly property int page: Math.floor(selected / capacity)
    required property bool expanded
    signal requested()
    signal dismissed()

    implicitWidth: columns * cellWidth - 12 + 36
    implicitHeight: rows * cellHeight - 12 + 64 + (totalPages > 1 ? 18 : 0)
    visible: expanded

    onExpandedChanged: {
        if (!expanded && cycling)
            finish(false)
    }

    function normalizeAddr(addr: string): string {
        return String(addr || "").toLowerCase().replace(/^0x/, "")
    }

    function entryForClass(rawClass: string): var {
        const raw = String(rawClass || "")
        if (!raw) return null
        const mapped = ({
            "dev.ardia.browser": "ardia",
            "spotify": "spotify",
            "zen-browser": "zen"
        })[raw.toLowerCase()] || raw
        const entries = DesktopEntries.applications.values
        return entries.find(e => e.id === mapped) ?? DesktopEntries.heuristicLookup(mapped)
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
            const clients = HyprlandData.windowList
                .filter(c => c.mapped && !c.hidden && c.workspace?.id > 0)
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
            hold.restart()
        } else {
            selected = (selected + delta + windows.length) % windows.length
            hold.stop()
            if (!expanded)
                requested()
        }
    }

    function finish(commit: bool): void {
        if (!cycling)
            return
        const current = windows[0]
        const target = windows[selected]
        const win = target?.win
        const targetAddr = target?.info?.address ?? ""
        hold.stop()
        if (expanded)
            dismissed()
        selected = 0
        windows = []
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

        // Quiet editorial header: selected app • window title on left, subtle index at right
        RowLayout {
            id: headerBar
            anchors.top: parent.top
            anchors.topMargin: 13
            anchors.left: parent.left
            anchors.leftMargin: 20
            anchors.right: parent.right
            anchors.rightMargin: 20
            spacing: 8
            height: 24

            readonly property var activeTarget: picker.windows[picker.selected]
            readonly property var activeEntry: activeTarget ? picker.entryForClass(activeTarget.info.class) : null
            readonly property string appLabel: activeEntry?.name ?? activeTarget?.info?.class ?? ""
            readonly property string titleLabel: activeTarget?.info?.title ?? ""

            Image {
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                Layout.alignment: Qt.AlignVCenter
                visible: !!headerBar.activeTarget
                source: headerBar.activeTarget
                    ? picker.dock.iconFor(headerBar.activeEntry?.id ?? headerBar.activeTarget.info.class, headerBar.activeEntry)
                    : ""
                sourceSize: Qt.size(48, 48)
            }

            Matus.MatusText {
                Layout.alignment: Qt.AlignVCenter
                visible: headerBar.appLabel !== ""
                text: headerBar.appLabel
                size: 13
                weight: Matus.MatusText.Weight.Medium
                axes: ({ "wght": 560, "wdth": 100 })
                color: Matus.Theming.surfaceOn
            }

            Matus.MatusText {
                Layout.alignment: Qt.AlignVCenter
                visible: headerBar.appLabel !== "" && headerBar.titleLabel !== "" && headerBar.titleLabel !== headerBar.appLabel
                text: "•"
                size: 12
                color: Matus.Theming.outline
            }

            Matus.MatusText {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                visible: headerBar.titleLabel !== headerBar.appLabel
                text: headerBar.titleLabel
                size: 13
                weight: Matus.MatusText.Weight.Regular
                axes: ({ "wght": 420, "wdth": 100 })
                color: Matus.Theming.surfaceVariantOn
                elide: Text.ElideRight
            }

            Item {
                Layout.fillWidth: headerBar.titleLabel === headerBar.appLabel
                visible: headerBar.titleLabel === headerBar.appLabel
            }

            Matus.MatusText {
                Layout.alignment: Qt.AlignVCenter
                visible: picker.windows.length > 0
                text: (picker.selected + 1) + " / " + picker.windows.length
                size: 12
                weight: Matus.MatusText.Weight.Medium
                axes: ({ "wght": 480, "wdth": 100 })
                color: Matus.Theming.surfaceVariantOn
            }
        }

        Item {
            id: gridHost
            x: 18
            y: 48
            width: parent.width - 36
            height: parent.height - (picker.totalPages > 1 ? 80 : 62)

            Repeater {
                id: cards
                model: picker.visible
                    ? picker.windows.slice(picker.page * picker.capacity, (picker.page + 1) * picker.capacity)
                    : []

                delegate: Rectangle {
                    id: card
                    required property int index
                    required property var modelData
                    readonly property int slotIndex: picker.page * picker.capacity + index
                    readonly property bool chosen: picker.selected === slotIndex
                    readonly property bool hovered: cardArea.containsMouse
                    readonly property var entry: picker.entryForClass(modelData.info.class)
                    readonly property int rowStart: Math.floor(index / picker.columns) * picker.columns
                    readonly property int rowCount: Math.min(picker.columns, cards.count - rowStart)

                    x: (picker.columns - rowCount) * (picker.cellWidth / 2) + (index % picker.columns) * picker.cellWidth
                    y: Math.floor(index / picker.columns) * picker.cellHeight
                    width: picker.cardWidth
                    height: picker.cardHeight
                    radius: 16
                    border.width: 0
                    color: chosen
                        ? Matus.Theming.mix(picker.accentTone.accent, Matus.Theming.surfaceContainerHigh, 0.22)
                        : (hovered
                            ? Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.5)
                            : Matus.Theming.surfaceContainerLow)
                    scale: cardArea.containsPress ? 0.975 : (chosen ? 1.02 : 1.0)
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
                            text: card.entry?.name ?? card.modelData.info.class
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

                    // Minimal active indicator bar anchored cleanly at bottom edge
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 3
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: card.chosen ? 28 : 0
                        height: 3
                        radius: 1.5
                        color: picker.accentTone.accent
                        opacity: card.chosen ? 1.0 : 0.0

                        Behavior on width { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                    }

                    MouseArea {
                        id: cardArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onWheel: wheel => picker.cycle(wheel.angleDelta.y < 0 ? 1 : -1)
                        onClicked: {
                            picker.selected = card.slotIndex
                            picker.finish(true)
                        }
                    }
                }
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
