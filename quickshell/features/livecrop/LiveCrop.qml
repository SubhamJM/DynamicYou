pragma ComponentBehavior: Bound
import "../lens" as Lens
import "../../components" as Ui
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services
import "../.."
import "CropGeometry.js" as Geometry
import "../../modules/matusnip" as Matus

// The island and floating panel share one crop and one capture stream.
Item {
    id: page
    required property bool expanded
    required property bool locked
    required property bool canSelect
    signal requested()
    signal dismissed()
    property var selection: null
    property var still: null
    property string error: ""
    property bool detached: false
    property bool lensOpen: false
    property bool lensRequested: false
    property bool menuOpen: false
    onAvailableChanged: menuOpen = false
    readonly property int lensSpace: lensOpen ? 326 : 0
    readonly property bool viewing: expanded || detached
    property bool temporary: false
    property bool reopen: false
    readonly property bool choosing: motion.pending === "choose" || delay.running || picker.isOpen
    readonly property bool available: selection !== null
    readonly property var windowHandle: available ? ToplevelManager.toplevels.values.find(
        w => w === selection.window) ?? null : null
    readonly property var client: viewing && available ? HyprlandData.windowList.find(
        c => Geometry.address(c.address) === selection.address) : null
    readonly property bool onScreen: !!client && Geometry.intersects(client, HyprlandData.monitors)
    readonly property bool fresh: viewing && stream.item?.ready === true
    readonly property real fit: available ? Math.min(1.5, 640 / selection.width, 370 / selection.height) : 1
    implicitWidth: available ? Math.max(lensOpen ? 432 : 352, Math.round(selection.width * fit) + 28) : 404
    implicitHeight: available ? (lensOpen ? Math.min(184, Math.max(112, Math.round(selection.height * fit))) : Math.max(90, Math.round(selection.height * fit))) + 70 + lensSpace : 152

    CropTransition {
        id: motion
        motionScale: Prefs.motionScale
        openCurve: NotchConfig.curvePanelOpen
        closeCurve: NotchConfig.curveAccel
        onExited: action => {
            if (action === "detach") {
                page.detached = true
                page.dismissed()
                enter(NotchConfig.animFloatingOpen)
            } else if (action === "clear") {
                page.resetCrop()
                if (page.expanded) enter(NotchConfig.animContentEnter)
                else reset()
            } else if (action === "dock") {
                page.requested()
                page.detached = false
                reset()
            } else {
                page.detached = false
                reset()
                if (action === "choose") page.beginSelection()
            }
        }
    }

    function clear(): void {
        if (!available || locked || !viewing) return
        motion.leave("clear", detached ? NotchConfig.animFloatingClose : NotchConfig.animContentExit)
    }
    function resetCrop(): void {
        lensOpen = false
        stream.active = false
        detached = false
        selection = null
        still = null
        error = ""
        temporary = false
    }
    function peek(): void {
        if (locked || choosing || temporary || motion.leaving) return
        if (detached) { dockCrop(); return }
        if (expanded) { dismissed(); return }
        if (!available) { choose(); return }
        temporary = true
        requested()
    }
    function release(): void {
        if (temporary && expanded) dismissed()
        temporary = false
    }
    function openLens(): void {
        if (locked || choosing || motion.leaving) return
        if (!available) {
            choose(true)
            return
        }
        menuOpen = false
        temporary = false
        lensOpen = true
        if (!viewing) requested()
    }
    function choose(withLens = false): void {
        if (locked || choosing || motion.leaving) return
        lensRequested = withLens
        reopen = viewing && !temporary
        if (detached) {
            remember()
            motion.leave("choose", NotchConfig.animContentExit)
            return
        }
        beginSelection()
    }
    function beginSelection(): void {
        lensOpen = false
        delay.interval = viewing || !canSelect ? 310 : 30
        error = ""
        dismissed()
        delay.restart()
    }
    function finish(rect: string): void {
        const showLens = lensRequested
        lensRequested = false
        if (locked || !canSelect) return
        if (!rect) {
            if (reopen) requested()
            return
        }
        const next = Geometry.select(rect.split(/\s+/).map(Number), HyprlandData.windowList, HyprlandData.monitors)
        const win = next && ToplevelManager.toplevels.values.find(
            w => Geometry.address(w?.HyprlandToplevel?.address) === next.address)
        if (win) {
            resetCrop()
            next.window = win
            selection = next
            lensOpen = showLens
        } else {
            error = "Select an area inside a visible app window."
            if (available) errorTimeout.restart()
        }
        requested()
    }
    onWindowHandleChanged: if (!windowHandle && available) Qt.callLater(sourceClosed)
    function sourceClosed(): void {
        if (windowHandle || !available) return
        motion.reset()
        resetCrop()
        error = "The source window closed. Select another area."
    }
    Timer { id: errorTimeout; interval: 2400; onTriggered: if (page.available) page.error = "" }
    onLockedChanged: if (locked) {
        lensRequested = false
        delay.stop()
        picker.isOpen = false
        motion.reset()
        resetCrop()
        if (expanded) dismissed()
    }
    Timer {
        id: delay
        interval: 310
        onTriggered: {
            if (page.locked || !page.canSelect) return
            HyprlandData.updateWindowList()
            HyprlandData.updateMonitors()
            Hyprland.refreshMonitors()
            Hyprland.refreshToplevels()
            picker.isOpen = true
        }
    }
    QtObject {
        id: picker
        property bool isOpen: false
        readonly property bool closing: false
        property int currentMode: 0
        readonly property string frozenPath: ""
        function done(rect: string): void {
            if (!isOpen) return
            isOpen = false
            page.finish(rect)
        }
    }
    Variants {
        model: picker.isOpen ? Quickshell.screens : []
        Matus.AreaPickerOverlay {
            required property var modelData
            screen: modelData
            host: picker
            windowNamespace: "matushell:snip"
            regionOnly: true
            liveCrop: true
            freezeFrame: true
            onCancelled: picker.done("")
            onConfirmed: (screenItem, monitorName, x, y, w, h, gx, gy) => {
                // ScreenSnip returns physical sizes but Hyprland uses logical coordinates.
                picker.done([gx, gy, Math.round(w / monitorScale), Math.round(h / monitorScale)].join(" "))
            }
        }
    }

    // The compositor can stop exporting a window on another workspace. Keep
    // only the rendered crop in RAM and never redirect capture to the screen.
    function remember(): void {
        const view = stream.item
        const source = selection
        if (!view?.ready || !source || !view.width || !view.height) return
        view.grabToImage(result => {
            if (source === page.selection && !page.locked && result) page.still = result
        })
    }
    function startStream(): void {
        if (!viewing || !windowHandle || locked) return
        recheck.stop()
        stream.active = false
        stream.active = true
    }
    onExpandedChanged: {
        if (expanded && detached) {
            detached = false
            motion.reset()
        } else if (!expanded && !detached) {
            motion.reset()
        }
    }
    onViewingChanged: {
        menuOpen = false
        if (viewing) {
            HyprlandData.updateWindowList()
            Qt.callLater(startStream)
        } else {
            lensOpen = false
            temporary = false
            remember()
        }
    }
    // Hyprland can export some off-workspace clients. Probe the same window
    // after a visibility change instead of assuming it has stopped updating.
    onOnScreenChanged: if (viewing && stream.active) {
        remember()
        recheck.restart()
    }
    Timer { id: recheck; interval: 100; onTriggered: page.startStream() }
    Timer {
        interval: 1500
        running: page.viewing && !!page.windowHandle && !page.fresh
        repeat: true
        onTriggered: page.startStream()
    }
    onVisibleChanged: if (!visible && !detached) stream.active = false
    onDetachedChanged: {
        menuOpen = false
        // Reparent the running stream without discarding its last frame.
        if (!viewing) stream.active = false
        else if (!stream.active) Qt.callLater(startStream)
    }

    function detachCrop(): void {
        if (!available || locked || detached || motion.leaving) return
        temporary = false
        remember()
        if (!cropPanel.placed) {
            cropFrame.preferredWidth = Math.max(432, implicitWidth)
            cropFrame.preferredHeight = implicitHeight - lensSpace
            cropPanel.placed = true
        }
        motion.leave("detach", NotchConfig.animContentExit)
    }
    function dockCrop(): void {
        if (!detached || motion.leaving) return
        temporary = false
        motion.leave("dock", NotchConfig.animContentExit)
    }
    function closeCrop(): void {
        if (motion.leaving) return
        if (detached) {
            remember()
            motion.leave("close", NotchConfig.animFloatingClose)
        } else dismissed()
    }

    PanelWindow {
        id: cropPanel
        // Map the transparent layer during the outgoing fade so the card starts at its final size.
        visible: (page.detached || motion.pending === "detach") && !page.locked && page.available
        screen: page.QsWindow.window?.screen ?? Quickshell.screens[0]
        WlrLayershell.namespace: "dynamic-live-crop"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        color: "transparent"
        anchors { top: true; right: true; bottom: true; left: true }
        exclusionMode: ExclusionMode.Ignore
        property bool placed: false
        // Everything outside the card stays clickable in the underlying app.
        Item { id: noInput; width: 0; height: 0 }
        mask: Region { item: page.detached ? cropFrame : noInput }

        CropFrame {
            id: cropFrame
            lensSpace: page.lensSpace
            opacity: page.detached ? motion.reveal : 0
            // Translate the rendered card only. Pointer movement stays in screen coordinates.
            transform: Translate {
                y: -10 * (1 - motion.reveal)
            }
            color: Theme.m3.surface_container ?? Theme.bg
            radius: 24
            border.width: 1
            border.color: Qt.alpha(Theme.text, 0.12)
        }
    }

    component Label: Text {
        textFormat: Text.PlainText
        font.family: Matus.Theming.fontFamily
        font.weight: Font.Normal
        font.pixelSize: 14
        color: Theme.text
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }

    Item {
        id: contents
        parent: page.detached ? cropFrame : page
        enabled: !motion.leaving
        opacity: page.detached ? 1 : motion.reveal
        anchors.fill: parent
        CropHandle {
            floating: cropFrame
            onPressedChanged: if (pressed && !motion.leaving) motion.reset()
            visible: page.detached
            anchors.fill: parent
            onDoubleClicked: page.dockCrop()
        }
        RowLayout {
            id: header
            anchors { top: parent.top; topMargin: 12; left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14 }
            height: 32
            spacing: 2
            Label {
                visible: !page.available
                Layout.fillWidth: true
                text: "Live crop"
                font.pixelSize: 17
                font.weight: Font.DemiBold
            }
            Rectangle {
                visible: page.available
                implicitHeight: 32
                implicitWidth: modes.implicitWidth
                radius: 16
                color: Theme.glassLow
                Row {
                    id: modes
                    CropTool {
                        glyph: "crop_free"
                        text: header.width >= 350 ? "Crop" : ""
                        hint: "Show crop"
                        chosen: !page.lensOpen
                        onClicked: { page.menuOpen = false; page.lensOpen = false }
                    }
                    CropTool {
                        glyph: "translate"
                        text: header.width >= 300 ? "Translate" : ""
                        hint: "Show translation lens"
                        chosen: page.lensOpen
                        onClicked: page.openLens()
                    }
                }
            }
            Item {
                visible: page.available
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 0
                Rectangle {
                    visible: page.detached && parent.width > 32
                    anchors.centerIn: parent
                    width: Math.min(34, parent.width - 10)
                    height: 4
                    radius: 2
                    color: Qt.alpha(Theme.subtext, 0.28)
                }
            }
            CropTool {
                visible: page.available && page.temporary
                glyph: "push_pin"
                hint: "Keep open after release"
                onClicked: page.temporary = false
            }
            CropTool {
                visible: page.available
                glyph: page.detached ? "vertical_align_top" : "open_in_new"
                hint: page.detached ? "Return to bar" : "Detach"
                onClicked: page.detached ? page.dockCrop() : page.detachCrop()
            }
            CropTool {
                visible: page.available
                glyph: "more_horiz"
                hint: "Crop options"
                chosen: page.menuOpen
                onClicked: page.menuOpen = !page.menuOpen
            }
            CropTool {
                glyph: "close"
                hint: "Close"
                danger: true
                onClicked: page.closeCrop()
            }
        }

        MouseArea {
            visible: page.menuOpen
            z: 5
            anchors.fill: parent
            onClicked: page.menuOpen = false
            Rectangle {
                anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 48 }
                width: menuItems.implicitWidth + 12
                height: 76
                radius: 16
                color: Theme.m3.surface_container_high ?? Theme.bg
                border.color: Qt.alpha(Theme.text, 0.14)
                Column {
                    id: menuItems
                    anchors.centerIn: parent
                    CropTool {
                        text: "Select new area"
                        glyph: "crop"
                        hint: text
                        onClicked: { page.menuOpen = false; page.choose() }
                    }
                    CropTool {
                        text: "Clear crop"
                        glyph: "delete"
                        danger: true
                        hint: text
                        onClicked: { page.menuOpen = false; page.clear() }
                    }
                }
            }
        }

        ColumnLayout {
            visible: !page.available
            anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom; margins: 14; topMargin: 6 }
            spacing: 10
            Label {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: page.error ? Theme.error : Theme.subtext
                wrapMode: Text.WordWrap
                text: page.error || "Draw a box around part of a window. Hold Super + Shift + C to peek while you work."
            }
            Ui.MusicActionButton {
                Layout.fillWidth: true
                text: "Select area"
                iconName: "select_all"
                active: true
                onClicked: page.choose()
            }
        }

        ClippingRectangle {
            id: preview
            color: Theme.glassLow
            radius: 11
            visible: page.available
            anchors { left: parent.left; right: parent.right; top: header.bottom; leftMargin: 14; rightMargin: 14; topMargin: 12 }
            // Grow the reading area too when resizing a detached lens.
            readonly property real space: Math.max(1, contents.height - y - 14)
            height: page.lensOpen ? Math.max(1, Math.min(space - page.lensSpace, space * 0.39)) : space
            Loader {
                id: stream
                anchors.centerIn: parent
                readonly property real ratio: {
                    if (!page.available) return 1
                    const size = stream.item?.frameSize
                    if (size?.width > 0 && size.height > 0)
                        return size.width * page.selection.w / (size.height * page.selection.h)
                    return page.selection.width / page.selection.height
                }
                width: Math.max(1, Math.round(Math.min(parent.width, parent.height * ratio)))
                height: Math.max(1, Math.round(Math.min(parent.height, parent.width / ratio)))
                active: false
                sourceComponent: Item {
                    id: viewport
                    clip: true
                    readonly property bool ready: feed.hasContent
                    readonly property size frameSize: feed.sourceSize
                    readonly property var region: page.selection
                    ScreencopyView {
                        id: feed
                        captureSource: page.windowHandle
                        live: false
                        width: viewport.region ? Math.round(viewport.width / viewport.region.w) : 0
                        height: viewport.region ? Math.round(viewport.height / viewport.region.h) : 0
                        x: viewport.region ? -Math.round(viewport.region.x * width) : 0
                        y: viewport.region ? -Math.round(viewport.region.y * height) : 0
                        onHasContentChanged: if (hasContent) initialStill.restart()
                    }
                    Timer { id: initialStill; interval: 120; onTriggered: page.remember() }
                    Timer {
                        running: page.fresh && page.viewing
                        interval: page.lensOpen ? 250 : 66
                        repeat: true
                        onTriggered: feed.captureFrame()
                    }
                }
            }
            // This overlay is a sibling of the OCR viewport. Nothing drawn here
            // is included in the next sample. Use the precise frame being read.
            Item {
                id: mapping
                anchors.fill: stream
                visible: page.lensOpen && !!lens.matchedFrame && lens.lines.length > 0
                    && !lens.picker && !lens.error
                Image {
                    anchors.fill: parent
                    source: mapping.visible ? lens.matchedFrame.url : ""
                    cache: false
                    smooth: true
                }
                Repeater {
                    model: mapping.visible ? lens.lines : []
                    Item {
                        id: region
                        required property var modelData
                        required property int index
                        readonly property bool highlighted: lens.highlight === index
                        x: modelData.box[0] * mapping.width
                        y: modelData.box[1] * mapping.height
                        width: modelData.box[2] * mapping.width
                        height: modelData.box[3] * mapping.height
                        Rectangle {
                            visible: region.highlighted
                            x: -5; y: -4
                            width: parent.width + 10; height: parent.height + 8
                            color: Qt.alpha(Theme.accent, 0.10)
                            border.color: Theme.accent
                            border.width: 2
                            radius: 4
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 2
                                radius: 3
                                color: "transparent"
                                border.color: Qt.alpha(Theme.onAccent, 0.8)
                            }
                        }
                        Rectangle {
                            visible: region.highlighted && (region.x >= 32 || region.x + region.width + 32 <= mapping.width)
                            x: region.x >= 32 ? -31 : region.width + 9
                            y: Math.max(-region.y, Math.min(mapping.height - region.y - height, (region.height - height) / 2))
                            width: 22; height: 22; radius: 11
                            color: Theme.accent
                            border.color: Qt.alpha(Theme.onAccent, 0.5)
                            Label {
                                anchors.centerIn: parent
                                text: region.index + 1
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: Theme.onAccent
                            }
                        }
                        HoverHandler {
                            cursorShape: Qt.PointingHandCursor
                            onHoveredChanged: if (hovered) lens.revealLine(region.index)
                        }
                    }
                }
            }
            Image {
                anchors.fill: parent
                visible: !stream.item?.ready && !mapping.visible
                fillMode: Image.PreserveAspectFit
                source: page.still?.url ?? ""
                cache: false
            }
            Label {
                anchors.centerIn: parent
                visible: !stream.item?.ready && !page.still && !mapping.visible
                text: page.onScreen ? "Waiting for a frame…" : "Bring the source window into view"
                color: Theme.subtext
            }
            Rectangle {
                anchors.fill: parent
                visible: page.error !== ""
                color: Theme.glassHigh
                radius: 12
                Label { anchors.centerIn: parent; text: page.error; font.pixelSize: 13 }
            }
        }
        Lens.TranslationLens {
            id: lens
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
            height: Math.max(0, preview.space - preview.height - 12)
            opened: page.lensOpen && page.viewing && page.available && !page.locked
            viewport: stream.item
            ready: page.fresh && !page.choosing
            captureSize: Qt.size(page.selection?.width ?? 1, page.selection?.height ?? 1)
        }
        CropHandle {
            floating: cropFrame
            onPressedChanged: if (pressed && !motion.leaving) motion.reset()
            visible: page.detached
            resize: true
            width: 16
            height: 16
            anchors { bottom: parent.bottom; right: parent.right }
            Repeater {
                model: 2
                Rectangle {
                    required property int index
                    width: index ? 5 : 9
                    height: 2
                    radius: 1
                    rotation: -45
                    x: 4 + index * 3 - width / 2
                    y: 5 + index * 3
                    color: Theme.subtext
                }
            }
        }
    }
}
