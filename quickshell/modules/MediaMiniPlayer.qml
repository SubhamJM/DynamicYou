pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Widgets
import qs
import qs.services
import "./matusnip" as Matus

PanelWindow {
    id: mini

    property bool locked: false
    property bool suppressed: false
    property real barLeftAnchorX: mini.width / 2 - 140
    property real barLeftCenterY: 22
    property int barLeftHeight: 32
    property real barLeftMaxWidth: 260
    property bool barVisible: false
    property bool barLeftHidden: false
    property color barSurfaceColor: "#1a1111"
    property bool glassActive: false
    property real glassTintOpacity: 0.57

    property bool barLeftSettled: false
    readonly property bool followBarExact: mini.isBarLeft && !mini.dragging && mini.barLeftSettled

    readonly property bool isOpen: props.open
    readonly property bool isCompact: props.compact
    readonly property bool isBarLeft: props.edge === "bar-left"
    readonly property bool isBarLeftDocked: props.open && props.edge === "bar-left"
    readonly property real barLeftWidth: mini.barLeftBaseW
    readonly property bool shouldShow: props.open && !locked && !suppressed && (!mini.isBarLeft || mini.barVisible)

    property bool _pendingResetEdge: false

    signal reattachRequested()
    signal openMusicRequested()

    function opaque(c: var, fb: string): color {
        const q = Qt.color(c ?? fb)
        return Qt.rgba(q.r, q.g, q.b, 1.0)
    }

    function open(pinnedDbusName = ""): void {
        mini._pendingResetEdge = false
        if (pinnedDbusName !== "") props.pinnedPlayer = String(pinnedDbusName)
        props.open = true
    }

    function close(): void {
        props.open = false
    }

    function toggle(pinnedDbusName = ""): void {
        if (props.open) close()
        else open(pinnedDbusName)
    }

    function toggleCompact(): void {
        if (props.edge === "bar-left") props.edge = "free"
        props.compact = !props.compact
    }

    function dockBarLeft(): void {
        mini._pendingResetEdge = false
        const alreadyOpen = props.open && mini.reveal > 0.05
        props.edge = "bar-left"
        props.compact = false
        props.open = true
        if (!alreadyOpen) {
            barLeftSettleTimer.stop()
            mini.barLeftSettled = true
        } else {
            mini.barLeftSettled = false
            barLeftSettleTimer.restart()
        }
    }

    Timer {
        id: barLeftSettleTimer
        interval: 230
        repeat: false
        onTriggered: {
            if (mini.isBarLeft && !mini.dragging) mini.barLeftSettled = true
        }
    }

    Component.onCompleted: {
        if (mini.isBarLeft) mini.barLeftSettled = true
    }

    onIsBarLeftChanged: {
        if (!mini.isBarLeft) {
            barLeftSettleTimer.stop()
            mini.barLeftSettled = false
        } else if (!mini.dragging && mini.reveal <= 0.05) {
            barLeftSettleTimer.stop()
            mini.barLeftSettled = true
        }
    }

    function backToBubble(): void {
        // Defer edge/compact reset until exit fade completes so the pill fades in place
        mini._pendingResetEdge = true
        props.open = false
    }

    function resetPosition(): void {
        mini._pendingResetEdge = false
        props.edge = "free"
        props.xFrac = 0.96
        props.yFrac = 0.90
        props.compact = false
    }

    function getState(): string {
        return JSON.stringify({
            open: props.open,
            edge: props.edge,
            compact: props.compact,
            x: Math.round(cardFrame.x),
            y: Math.round(cardFrame.y),
            w: Math.round(cardFrame.width),
            h: Math.round(cardFrame.height),
            reveal: Number(mini.reveal.toFixed(3)),
            barLeftDocked: mini.isBarLeftDocked
        })
    }

    // Safe margins (logical QML pixels; QT_SCALE_FACTOR=1.20 safe)
    readonly property int edgePad: 12
    readonly property int freeTopSafe: 8
    readonly property int topSafe: 52
    readonly property int bottomSafe: 14
    readonly property int snapThreshold: 52
    readonly property real dragThreshold: 4

    PersistentProperties {
        id: props
        reloadableId: "mediaMiniPlayer"
        property bool open: false
        property string edge: "free"
        property real xFrac: 0.96
        property real yFrac: 0.90
        property bool compact: false
        property string pinnedPlayer: ""
    }

    // Match shell.qml's hyprglass frosted tint when glassActive is enabled;
    // keep 100% opaque M3 elevation fallback when glass is off.
    readonly property var mediaTone: Theme.toneFor("media")
    readonly property real glassFillAlpha: Math.max(0.57, Math.min(0.95, mini.glassTintOpacity))
    readonly property color surfaceCard: mini.opaque(Theme.m3?.surface_container, "#271d1e")
    readonly property color surfaceNestedRaw: mini.opaque(Theme.m3?.surface_container_high, "#322828")
    readonly property color surfaceNested: mini.glassActive
        ? Qt.rgba(surfaceNestedRaw.r, surfaceNestedRaw.g, surfaceNestedRaw.b, 0.85)
        : surfaceNestedRaw
    readonly property color surfaceBarLeft: mini.opaque(mini.barSurfaceColor, "#1a1111")
    readonly property color cardSurface: {
        const base = mini.showBarLeftLayout ? mini.surfaceBarLeft : mini.surfaceCard
        return mini.glassActive
            ? Qt.rgba(base.r, base.g, base.b, mini.glassFillAlpha)
            : base
    }
    readonly property color cardBorder: mini.dragging
        ? mini.mediaTone.accent
        : (cardHover.hovered
            ? Qt.alpha(mini.mediaTone.accent, 0.48)
            : (mini.glassActive
                ? "transparent"
                : Qt.alpha(Matus.Theming.outlineVariant, mini.showBarLeftLayout ? 0.28 : 0.34)))
    readonly property color inkPrimary: Theme.text
    readonly property color inkMuted: Theme.subtext

    // Active player lookup: pinned if still alive, else MprisController.activePlayer
    readonly property MprisPlayer player: {
        const pinned = props.pinnedPlayer
        if (pinned) {
            const list = Mpris.players.values
            for (let i = 0; i < list.length; ++i) {
                const candidate = list[i]
                if (candidate && candidate.dbusName === pinned) return candidate
            }
        }
        return MprisController.activePlayer
    }

    readonly property bool hasPlayer: mini.player !== null
    readonly property bool isPlaying: !!(mini.player && mini.player.isPlaying)
    readonly property string trackTitle: {
        const t = mini.player?.trackTitle ?? ""
        return t !== "" ? String(t) : (mini.hasPlayer ? "Untitled track" : "Nothing playing")
    }
    readonly property string trackArtist: {
        if (!mini.hasPlayer) return "Open a player to control media"
        const a = mini.player?.trackArtists
        if (Array.isArray(a)) return a.filter(Boolean).join(", ")
        return a ? String(a) : String(mini.player?.identity ?? "")
    }
    readonly property string artUrl: mini.player ? MprisController.resolvedArtUrlFor(mini.player) : ""

    // Smooth appear/disappear reveal scalar (crisp non-overshooting curves matching mediaBubble)
    property real reveal: mini.shouldShow ? 1.0 : 0.0
    Behavior on reveal {
        NumberAnimation {
            duration: mini.isBarLeft
                ? (mini.shouldShow ? 210 : 135)
                : (mini.shouldShow ? 220 : 160)
            easing.type: mini.shouldShow ? Easing.OutCubic : Easing.InCubic
        }
    }
    onRevealChanged: {
        if (mini._pendingResetEdge && !mini.shouldShow && mini.reveal <= 0.005) {
            mini._pendingResetEdge = false
            props.edge = "free"
            props.compact = false
        }
    }

    // Event-driven progress poll (runs ONLY while visible & playing & not scrubbing)
    property int pollTick: 0
    property bool seekDragging: false
    property real seekPreviewFrac: 0

    Timer {
        id: progressTimer
        interval: 500
        repeat: true
        running: mini.visible && mini.isPlaying && !mini.seekDragging
        onTriggered: mini.pollTick = (mini.pollTick + 1) % 1000000
    }

    readonly property real trackLength: {
        void mini.pollTick
        return mini.player ? MprisController.trackLengthOf(mini.player) : 0
    }
    readonly property real trackPosition: {
        void mini.pollTick
        return mini.player ? MprisController.trackPositionOf(mini.player) : 0
    }
    readonly property real liveProgress: {
        void mini.pollTick
        return mini.player ? Math.max(0, Math.min(1, MprisController.trackProgressOf(mini.player))) : 0
    }
    readonly property real shownProgress: mini.seekDragging ? mini.seekPreviewFrac : mini.liveProgress
    readonly property bool canSeek: !!(mini.player && mini.player.canSeek && mini.trackLength > 0)

    function formatTime(sec: real): string {
        const s = Math.max(0, Math.floor(sec || 0))
        const m = Math.floor(s / 60)
        const r = s % 60
        const h = Math.floor(m / 60)
        return (h > 0 ? h + ":" : "") + String(m % 60).padStart(2, "0") + ":" + String(r).padStart(2, "0")
    }

    function _playerCtlName(): string {
        return String(mini.player?.identity || mini.player?.desktopEntry || "").toLowerCase()
    }

    function _runPlayerCtl(cmd: string): void {
        const pName = _playerCtlName()
        if (pName && !pName.includes("player"))
            Quickshell.execDetached(["playerctl", "-p", pName, cmd])
        else
            Quickshell.execDetached(["playerctl", cmd])
    }

    function togglePlaying(): void {
        if (mini.player && mini.player.canTogglePlaying) {
            mini.player.togglePlaying()
            return
        }
        _runPlayerCtl("play-pause")
    }

    function previous(): void {
        if (mini.player && mini.player.canGoPrevious) {
            mini.player.previous()
            return
        }
        _runPlayerCtl("previous")
    }

    function next(): void {
        if (mini.player && mini.player.canGoNext) {
            mini.player.next()
            return
        }
        _runPlayerCtl("next")
    }

    TextMetrics {
        id: barTitleMetrics
        font.family: Matus.Theming.fontFamily
        font.pixelSize: 12
        font.weight: Font.DemiBold
        text: mini.trackTitle
    }

    // Mode layout flags
    readonly property bool showBarLeftLayout: mini.isBarLeft && !mini.dragging
    readonly property bool showCompactLayout: !mini.showBarLeftLayout && props.compact
    readonly property bool showNormalLayout: !mini.showBarLeftLayout && !props.compact
    readonly property bool barHoverControls: mini.showBarLeftLayout && cardHover.hovered

    // Steady bar-left width (zero wing spectrum jitter on hover; micro-controls cross-fade inside)
    // Rest overhead: 4 (pad) + 24 (art) + 6 (gap) + 6 (gap) + 24 (play) + 4 (pad) = 68px
    readonly property real barLeftBaseW: Math.min(
        Math.max(168, mini.barLeftMaxWidth),
        Math.max(168, 68 + Math.min(192, Math.ceil(barTitleMetrics.advanceWidth) + 6))
    )

    readonly property real cardW: mini.showBarLeftLayout ? mini.barLeftBaseW
        : (props.compact ? 284 : 332)
    readonly property real cardH: mini.showBarLeftLayout ? mini.barLeftHeight
        : (props.compact ? 48 : 104)
    readonly property real cardRadius: mini.showBarLeftLayout ? mini.barLeftHeight / 2
        : (props.compact ? 24 : 24)

    readonly property real rangeX: Math.max(0, mini.width - mini.cardW - mini.edgePad * 2)
    readonly property real rangeY: Math.max(0, mini.height - mini.cardH - mini.freeTopSafe - mini.bottomSafe)

    property bool dragging: false
    property bool dragPressActive: false
    property real dragX: 0
    property real dragY: 0
    property string snapCandidate: "free"

    readonly property real restX: {
        if (props.edge === "bar-left") return mini.barLeftAnchorX - mini.cardW
        if (props.edge === "left") return mini.edgePad
        if (props.edge === "right") return mini.width - mini.cardW - mini.edgePad
        return mini.edgePad + Math.round(mini.rangeX * Math.max(0, Math.min(1, props.xFrac)))
    }
    readonly property real restY: {
        if (props.edge === "bar-left") return Math.round(mini.barLeftCenterY - mini.cardH / 2)
        if (props.edge === "top") return mini.topSafe
        if (props.edge === "bottom") return mini.height - mini.cardH - mini.bottomSafe
        return mini.freeTopSafe + Math.round(mini.rangeY * Math.max(0, Math.min(1, props.yFrac)))
    }

    function computeSnapEdge(px: real, py: real, w: real, h: real): string {
        const cx = px + w / 2
        const cy = py + h / 2
        // Generous magnetic drop zone next to the bar on the left (tall enough for 104px card)
        if (mini.barVisible
                && cy <= Math.max(96, mini.barLeftCenterY + 72)
                && cx <= mini.barLeftAnchorX + 28
                && cx >= Math.max(0, mini.barLeftAnchorX - mini.barLeftMaxWidth - 110)) {
            return "bar-left"
        }
        const dLeft = Math.abs(px - mini.edgePad)
        const dRight = Math.abs((mini.width - mini.edgePad - w) - px)
        const dTop = Math.abs(py - mini.topSafe)
        const dBottom = Math.abs((mini.height - mini.bottomSafe - h) - py)
        const best = Math.min(dLeft, dRight, dTop, dBottom)
        if (best > mini.snapThreshold) return "free"
        if (best === dLeft) return "left"
        if (best === dRight) return "right"
        if (best === dTop) return "top"
        return "bottom"
    }

    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    // Keep surface mapped while bar-left is docked to avoid Wayland/hyprglass openlayer pop on music toggle.
    visible: mini.shouldShow || mini.reveal > 0.005 || mini.dragging
        || (props.open && mini.isBarLeft && !mini.locked && !mini.barLeftHidden)
    color: "transparent"
    anchors { top: true; left: true; right: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "dynamic-you-mini-player"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {
        item: (!mini.shouldShow && !mini.dragging) ? emptyMask
            : ((mini.dragging || mini.dragPressActive) ? dragOverlay : cardFrame)
    }

    onVisibleChanged: {
        if (!visible) {
            dragging = false
            dragPressActive = false
            snapCandidate = "free"
            seekDragging = false
            if (mini._pendingResetEdge) {
                mini._pendingResetEdge = false
                props.edge = "free"
                props.compact = false
            }
        } else {
            mini.pollTick = (mini.pollTick + 1) % 1000000
        }
    }

    onShouldShowChanged: {
        if (!shouldShow) {
            dragging = false
            dragPressActive = false
            snapCandidate = "free"
            seekDragging = false
        }
    }

    Item { id: emptyMask; width: 0; height: 0 }

    component MiniIconBtn: AbstractButton {
        id: ibtn
        required property string iconName
        property int btnSize: 28
        property int iconSize: 16
        property bool primary: false
        property bool destructive: false
        property string tip: ""
        property color baseInk: Matus.Theming.surfaceOn

        Layout.preferredWidth: btnSize
        Layout.preferredHeight: btnSize
        implicitWidth: btnSize
        implicitHeight: btnSize
        padding: 0
        hoverEnabled: true
        Accessible.name: tip
        ToolTip.visible: tip !== "" && hovered && !down && !mini.dragging
        ToolTip.delay: 420
        ToolTip.text: tip
        HoverHandler { cursorShape: Qt.PointingHandCursor }

        scale: down ? 0.91 : 1.0
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        background: Rectangle {
            radius: height / 2
            color: ibtn.primary
                ? (ibtn.down ? Qt.darker(mini.mediaTone.accent, 1.08)
                    : ibtn.hovered ? Qt.lighter(mini.mediaTone.accent, 1.06)
                    : mini.mediaTone.accent)
                : (ibtn.down ? Qt.alpha(ibtn.destructive ? Theme.error : Matus.Theming.surfaceOn, 0.18)
                    : ibtn.hovered ? Qt.alpha(ibtn.destructive ? Theme.error : Matus.Theming.surfaceOn, ibtn.destructive ? 0.16 : 0.10)
                    : "transparent")
            Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
        }
        contentItem: Item {
            Matus.MatusIcon {
                anchors.centerIn: parent
                text: ibtn.iconName
                font.pixelSize: ibtn.iconSize
                fill: ibtn.primary ? 1 : 0
                color: ibtn.primary
                    ? mini.mediaTone.onAccent
                    : (ibtn.destructive && (ibtn.hovered || ibtn.down) ? Theme.error : ibtn.baseInk)
                opacity: ibtn.enabled ? (ibtn.primary || ibtn.hovered ? 1.0 : 0.84) : 0.42
                Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
            }
        }
    }

    // Full-screen static coordinate reference & active-drag pointer catcher
    Item {
        id: dragOverlay
        anchors.fill: parent
    }

    // Bar-left slot magnetic drop preview silhouette
    Rectangle {
        id: barLeftPreview
        readonly property bool showing: mini.dragging && mini.snapCandidate === "bar-left" && mini.barVisible
        width: mini.barLeftBaseW
        height: mini.barLeftHeight
        x: mini.barLeftAnchorX - width
        y: Math.round(mini.barLeftCenterY - height / 2)
        radius: height / 2
        color: Qt.alpha(mini.mediaTone.accent, 0.14)
        border.width: 2
        border.color: mini.mediaTone.accent
        opacity: showing ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    }

    // Edge-snap preview indicator (left/right/top/bottom floating edges)
    Item {
        id: snapPreview
        readonly property bool showing: mini.dragging && mini.snapCandidate !== "free" && mini.snapCandidate !== "bar-left"
        readonly property bool isHoriz: mini.snapCandidate === "top" || mini.snapCandidate === "bottom"
        readonly property real span: isHoriz ? Math.min(120, mini.cardW * 0.5) : Math.min(68, mini.cardH * 0.7)

        opacity: showing ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

        x: {
            if (mini.snapCandidate === "left") return 4
            if (mini.snapCandidate === "right") return mini.width - 14
            return Math.max(mini.edgePad, Math.min(mini.width - mini.edgePad - span, mini.dragX + (mini.cardW - span) / 2))
        }
        y: {
            if (mini.snapCandidate === "top") return mini.topSafe - 6
            if (mini.snapCandidate === "bottom") return mini.height - mini.bottomSafe - 4
            return Math.max(mini.freeTopSafe, Math.min(mini.height - mini.bottomSafe - span, mini.dragY + (mini.cardH - span) / 2))
        }
        width: isHoriz ? span : 10
        height: isHoriz ? 10 : span

        Rectangle {
            anchors.fill: parent
            radius: 5
            color: Qt.alpha(mini.mediaTone.accent, 0.18)
        }
        Rectangle {
            anchors.centerIn: parent
            width: snapPreview.isHoriz ? parent.width - 4 : 4
            height: snapPreview.isHoriz ? 4 : parent.height - 4
            radius: 2
            color: mini.mediaTone.accent
        }
    }

    // Outer frame carries geometry, reveal, and unclipped tonal shadow
    Item {
        id: cardFrame
        width: mini.cardW
        height: mini.cardH
        x: mini.dragging ? mini.dragX : mini.restX
        y: mini.dragging ? mini.dragY : mini.restY

        opacity: Math.max(0, Math.min(1, mini.reveal))
        transformOrigin: mini.isBarLeft ? Item.Right : Item.Center
        scale: mini.isBarLeft ? (0.88 + 0.12 * mini.reveal) : (0.90 + 0.10 * mini.reveal)
        transform: Translate {
            x: mini.isBarLeft ? (1 - mini.reveal) * 10 : 0
            y: mini.isBarLeft ? 0 : (1 - mini.reveal) * 10
        }

        Behavior on x {
            enabled: !mini.dragging && mini.reveal > 0.05 && !mini.followBarExact
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        Behavior on y {
            enabled: !mini.dragging && mini.reveal > 0.05 && !mini.followBarExact
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        Behavior on width {
            enabled: mini.reveal > 0.05 && !mini.followBarExact
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        Behavior on height {
            enabled: mini.reveal > 0.05 && !mini.followBarExact
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        // Subtle tonal elevation shadow when opaque; hidden under hyprglass so contour mask hugs pill edge.
        RectangularShadow {
            anchors.fill: card
            visible: NotchConfig.shadowEnabled && !mini.glassActive
            radius: card.radius
            blur: mini.showBarLeftLayout ? 10 : 22
            spread: 0
            offset: Qt.vector2d(0, mini.showBarLeftLayout ? 2 : 6)
            color: Qt.alpha(NotchConfig.shadowColor, mini.showBarLeftLayout ? 0.36 : 0.42)
        }

        Rectangle {
            id: card
            anchors.fill: parent
            radius: mini.cardRadius
            color: mini.cardSurface
            border.width: 1
            border.color: mini.cardBorder
            clip: true

            Behavior on radius {
                enabled: mini.reveal > 0.05 && !mini.followBarExact
                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
            }
            Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }

            HoverHandler { id: cardHover }

            // Drag surface covering cover/title/artist/timestamp/empty space on ALL 3 modes.
            // Mask switches to dragOverlay on press BEFORE moving 1px to prevent Wayland stutter.
            MouseArea {
                id: dragArea
                anchors.fill: parent
                z: 0
                acceptedButtons: Qt.LeftButton
                preventStealing: true
                cursorShape: mini.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property real startGlobalX: 0
                property real startGlobalY: 0
                property real startCardX: 0
                property real startCardY: 0
                property real grabOffsetX: 0
                property real grabOffsetY: 0
                property bool moved: false
                property bool startedInBarLeft: false
                property string prevEdge: "free"
                property bool prevCompact: false

                onPressed: mouse => {
                    mini.dragPressActive = true
                    const pt = dragArea.mapToItem(dragOverlay, mouse.x, mouse.y)
                    startGlobalX = pt.x
                    startGlobalY = pt.y
                    startCardX = cardFrame.x
                    startCardY = cardFrame.y
                    grabOffsetX = pt.x - cardFrame.x
                    grabOffsetY = pt.y - cardFrame.y
                    prevEdge = props.edge
                    prevCompact = props.compact
                    startedInBarLeft = (props.edge === "bar-left")
                    moved = false
                }
                onPositionChanged: mouse => {
                    if (!(mouse.buttons & Qt.LeftButton)) return
                    const pt = dragArea.mapToItem(dragOverlay, mouse.x, mouse.y)
                    const dx = pt.x - startGlobalX
                    const dy = pt.y - startGlobalY
                    if (!moved && Math.hypot(dx, dy) < mini.dragThreshold) return
                    if (!moved) {
                        moved = true
                        const floatW = props.compact ? 284 : 332
                        const floatH = props.compact ? 48 : 104
                        const offX = startedInBarLeft
                            ? Math.min(floatW - 16, Math.max(16, grabOffsetX))
                            : grabOffsetX
                        const offY = startedInBarLeft
                            ? Math.min(floatH - 12, Math.max(12, grabOffsetY))
                            : grabOffsetY
                        const maxX0 = Math.max(4, mini.width - floatW - 4)
                        const maxY0 = Math.max(4, mini.height - floatH - 4)
                        // Write dragX/dragY & dragging=true BEFORE flipping props.edge to avoid 1-frame (0,0) flash
                        mini.dragX = Math.max(4, Math.min(maxX0, pt.x - offX))
                        mini.dragY = Math.max(4, Math.min(maxY0, pt.y - offY))
                        grabOffsetX = offX
                        grabOffsetY = offY
                        mini.dragging = true
                        if (startedInBarLeft) {
                            barLeftSettleTimer.stop()
                            mini.barLeftSettled = false
                            props.edge = "free"
                        }
                    }
                    const w = mini.cardW
                    const h = mini.cardH
                    const maxX = Math.max(4, mini.width - w - 4)
                    const maxY = Math.max(4, mini.height - h - 4)
                    const nx = Math.max(4, Math.min(maxX, pt.x - grabOffsetX))
                    const ny = Math.max(4, Math.min(maxY, pt.y - grabOffsetY))
                    mini.dragX = nx
                    mini.dragY = ny
                    mini.snapCandidate = mini.computeSnapEdge(nx, ny, w, h)
                }
                onReleased: {
                    const wasMoved = moved
                    const wasBarLeft = startedInBarLeft
                    mini.dragPressActive = false
                    moved = false
                    if (!wasMoved) {
                        if (wasBarLeft) mini.openMusicRequested()
                        return
                    }
                    const edge = mini.snapCandidate
                    props.edge = edge
                    if (edge === "bar-left") {
                        props.compact = false
                        mini.barLeftSettled = false
                        barLeftSettleTimer.restart()
                    } else if (edge === "free") {
                        const rw = Math.max(0, mini.width - mini.cardW - mini.edgePad * 2)
                        const rh = Math.max(0, mini.height - mini.cardH - mini.freeTopSafe - mini.bottomSafe)
                        props.xFrac = rw > 0 ? Math.max(0, Math.min(1, (mini.dragX - mini.edgePad) / rw)) : 0
                        props.yFrac = rh > 0 ? Math.max(0, Math.min(1, (mini.dragY - mini.freeTopSafe) / rh)) : 0
                    }
                    mini.snapCandidate = "free"
                    mini.dragging = false
                }
                onCanceled: {
                    if (moved) {
                        props.edge = prevEdge
                        props.compact = prevCompact
                    }
                    mini.dragPressActive = false
                    mini.snapCandidate = "free"
                    mini.dragging = false
                    moved = false
                }
            }

            // ── 1. BAR-LEFT DOCKED PILL (height: 32, radius: 16) ─────
            Item {
                anchors.fill: parent
                z: 2
                opacity: mini.showBarLeftLayout ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 4
                    anchors.rightMargin: 4
                    spacing: 6

                    // 24×24 signature circular progress ring + inset 20×20 album art (4 + 12 = 16 concentric)
                    Item {
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24

                        Shape {
                            anchors.fill: parent
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: Qt.alpha(mini.inkPrimary, 0.16)
                                strokeWidth: 2
                                capStyle: ShapePath.RoundCap
                                PathAngleArc {
                                    centerX: 12; centerY: 12
                                    radiusX: 11; radiusY: 11
                                    startAngle: 0; sweepAngle: 360
                                }
                            }
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: mini.mediaTone.accent
                                strokeWidth: 2
                                capStyle: ShapePath.RoundCap
                                PathAngleArc {
                                    centerX: 12; centerY: 12
                                    radiusX: 11; radiusY: 11
                                    startAngle: -90
                                    sweepAngle: 360 * Math.max(0.01, mini.shownProgress)
                                }
                            }
                        }

                        ClippingRectangle {
                            anchors.centerIn: parent
                            width: 20
                            height: 20
                            radius: 10
                            color: mini.surfaceNested

                            Image {
                                id: barCover
                                anchors.fill: parent
                                source: mini.artUrl
                                sourceSize: Qt.size(40, 40)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                retainWhileLoading: true
                                smooth: true
                            }
                            Matus.MatusIcon {
                                anchors.centerIn: parent
                                visible: barCover.status !== Image.Ready
                                text: "music_note"
                                font.pixelSize: 12
                                color: mini.mediaTone.accent
                            }
                        }
                    }

                    // Title & hover micro-controls swap smoothly inside steady width (zero wing jitter)
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: mini.trackTitle
                            textFormat: Text.PlainText
                            font.family: Matus.Theming.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: mini.inkPrimary
                            elide: Text.ElideRight
                            opacity: mini.barHoverControls ? 0 : 1
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 4
                            opacity: mini.barHoverControls ? 1 : 0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                            MiniIconBtn {
                                btnSize: 22
                                iconSize: 15
                                iconName: "skip_previous"
                                tip: "Previous"
                                enabled: mini.hasPlayer
                                onClicked: mini.previous()
                            }
                            MiniIconBtn {
                                btnSize: 22
                                iconSize: 15
                                iconName: "skip_next"
                                tip: "Next"
                                enabled: mini.hasPlayer
                                onClicked: mini.next()
                            }
                            MiniIconBtn {
                                btnSize: 22
                                iconSize: 14
                                iconName: "album"
                                tip: "Back to bar bubble"
                                onClicked: mini.backToBubble()
                            }
                        }
                    }

                    // Always-visible 24×24 solid accent play/pause pill
                    MiniIconBtn {
                        btnSize: 24
                        iconSize: 15
                        primary: true
                        iconName: mini.isPlaying ? "pause" : "play_arrow"
                        tip: mini.isPlaying ? "Pause" : "Play"
                        enabled: mini.hasPlayer
                        onClicked: mini.togglePlaying()
                    }
                }
            }

            // ── 2. COMPACT FLOATING PILL (284×48, radius: 24) ────────
            Item {
                anchors.fill: parent
                z: 2
                opacity: mini.showCompactLayout ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 0

                    // 32×32 circular cover (8 + 16 = 24 concentric)
                    ClippingRectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 16
                        color: mini.surfaceNested

                        Image {
                            id: compactCover
                            anchors.fill: parent
                            source: mini.artUrl
                            sourceSize: Qt.size(64, 64)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            retainWhileLoading: true
                            smooth: true
                        }
                        Matus.MatusIcon {
                            anchors.centerIn: parent
                            visible: compactCover.status !== Image.Ready
                            text: "music_note"
                            font.pixelSize: 16
                            color: mini.mediaTone.accent
                        }
                    }

                    Item { Layout.preferredWidth: 8 }

                    Text {
                        Layout.fillWidth: true
                        text: mini.trackTitle
                        textFormat: Text.PlainText
                        font.family: Matus.Theming.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: mini.inkPrimary
                        elide: Text.ElideRight
                    }

                    Item { Layout.preferredWidth: 6 }

                    MiniIconBtn {
                        btnSize: 32
                        iconSize: 18
                        primary: true
                        iconName: mini.isPlaying ? "pause" : "play_arrow"
                        tip: mini.isPlaying ? "Pause" : "Play"
                        enabled: mini.hasPlayer
                        onClicked: mini.togglePlaying()
                    }

                    Item { Layout.preferredWidth: 3 }

                    MiniIconBtn {
                        btnSize: 22
                        iconSize: 14
                        iconName: "vertical_align_top"
                        tip: "Dock to bar left"
                        onClicked: mini.dockBarLeft()
                    }

                    Item { Layout.preferredWidth: 3 }

                    MiniIconBtn {
                        btnSize: 22
                        iconSize: 14
                        iconName: "unfold_more"
                        tip: "Expand player"
                        onClicked: props.compact = false
                    }

                    Item { Layout.preferredWidth: 3 }

                    MiniIconBtn {
                        btnSize: 22
                        iconSize: 14
                        destructive: true
                        iconName: "close"
                        tip: "Close mini player"
                        onClicked: mini.close()
                    }
                }
            }

            // ── 3. NORMAL FLOATING CARD (332×104, radius: 24) ────────
            Item {
                anchors.fill: parent
                z: 2
                opacity: mini.showNormalLayout ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                // Concentric 66×66 cover at (12, 12), radius 12 (12 + 12 = 24)
                ClippingRectangle {
                    id: normalCoverWrap
                    x: 12
                    y: 12
                    width: 66
                    height: 66
                    radius: 12
                    color: mini.surfaceNested

                    Image {
                        id: normalCover
                        anchors.fill: parent
                        source: mini.artUrl
                        sourceSize: Qt.size(132, 132)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        retainWhileLoading: true
                        smooth: true
                    }
                    Matus.MatusIcon {
                        anchors.centerIn: parent
                        visible: normalCover.status !== Image.Ready
                        text: "music_note"
                        font.pixelSize: 26
                        color: mini.mediaTone.accent
                    }
                }

                // Top row: metaCol + inline hover quickActions (title elides cleanly, zero overlap!)
                RowLayout {
                    x: 90
                    y: 12
                    width: parent.width - 102
                    spacing: 6

                    Column {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            width: parent.width
                            text: mini.trackTitle
                            textFormat: Text.PlainText
                            font.family: Matus.Theming.fontFamily
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: mini.inkPrimary
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            text: mini.trackArtist
                            textFormat: Text.PlainText
                            font.family: Matus.Theming.fontFamily
                            font.pixelSize: 12
                            color: mini.inkMuted
                            opacity: 0.88
                            elide: Text.ElideRight
                        }
                    }

                    Rectangle {
                        id: quickActions
                        readonly property bool showActions: cardHover.hovered && !mini.dragging
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredHeight: 24
                        Layout.preferredWidth: showActions ? quickActionsRow.implicitWidth + 4 : 0
                        visible: showActions
                        radius: 12
                        color: mini.surfaceNested
                        border.width: 1
                        border.color: Qt.alpha(Matus.Theming.outlineVariant, 0.26)
                        clip: true

                        RowLayout {
                            id: quickActionsRow
                            anchors.centerIn: parent
                            spacing: 1

                            MiniIconBtn {
                                btnSize: 22
                                iconSize: 14
                                iconName: "vertical_align_top"
                                tip: "Dock to bar left"
                                onClicked: mini.dockBarLeft()
                            }
                            MiniIconBtn {
                                btnSize: 22
                                iconSize: 14
                                iconName: "unfold_less"
                                tip: "Compact pill"
                                onClicked: props.compact = true
                            }
                            MiniIconBtn {
                                btnSize: 22
                                iconSize: 13
                                iconName: "open_in_full"
                                tip: "Re-attach to notch"
                                onClicked: mini.reattachRequested()
                            }
                            MiniIconBtn {
                                btnSize: 22
                                iconSize: 14
                                destructive: true
                                iconName: "close"
                                tip: "Close mini player"
                                onClicked: mini.close()
                            }
                        }
                    }
                }

                // Transport row (bottom y: 78 flush with art.bottom)
                RowLayout {
                    x: 86
                    y: 48
                    width: parent.width - 98
                    height: 30
                    spacing: 4

                    MiniIconBtn {
                        btnSize: 28
                        iconSize: 18
                        iconName: "skip_previous"
                        tip: "Previous"
                        enabled: mini.hasPlayer
                        onClicked: mini.previous()
                    }
                    MiniIconBtn {
                        btnSize: 30
                        iconSize: 18
                        primary: true
                        iconName: mini.isPlaying ? "pause" : "play_arrow"
                        tip: mini.isPlaying ? "Pause" : "Play"
                        enabled: mini.hasPlayer
                        onClicked: mini.togglePlaying()
                    }
                    MiniIconBtn {
                        btnSize: 28
                        iconSize: 18
                        iconName: "skip_next"
                        tip: "Next"
                        enabled: mini.hasPlayer
                        onClicked: mini.next()
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        visible: mini.trackLength > 0
                        text: mini.formatTime(mini.seekDragging ? mini.seekPreviewFrac * mini.trackLength : mini.trackPosition)
                            + " / " + mini.formatTime(mini.trackLength)
                        textFormat: Text.PlainText
                        font.family: Matus.Theming.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        color: mini.inkMuted
                        opacity: cardHover.hovered || mini.seekDragging ? 0.95 : 0.72
                        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    }
                }

                // Seek bar (12.5px clear air below art/transport, 3px → 4px track + 10px thumb on hover/scrub)
                Item {
                    id: seekWrap
                    x: 12
                    y: 86
                    width: parent.width - 24
                    height: 12
                    readonly property bool expanded: seekMouse.containsMouse || mini.seekDragging

                    Rectangle {
                        id: seekTrack
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: seekWrap.expanded ? 4 : 3
                        radius: height / 2
                        color: Qt.alpha(mini.inkPrimary, 0.14)
                        Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                        Rectangle {
                            id: seekFill
                            height: parent.height
                            width: Math.max(0, Math.min(parent.width, parent.width * mini.shownProgress))
                            radius: height / 2
                            color: mini.mediaTone.accent
                        }
                    }

                    Rectangle {
                        id: seekThumb
                        width: 10
                        height: 10
                        radius: 5
                        color: mini.mediaTone.accent
                        anchors.verticalCenter: seekTrack.verticalCenter
                        x: Math.max(0, Math.min(seekWrap.width - width, seekWrap.width * mini.shownProgress - width / 2))
                        scale: seekWrap.expanded && mini.canSeek ? 1.0 : 0.0
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    }

                    MouseArea {
                        id: seekMouse
                        anchors.fill: parent
                        enabled: mini.canSeek
                        hoverEnabled: true
                        cursorShape: mini.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor

                        function updateFrac(mx: real): real {
                            return Math.max(0, Math.min(1, mx / Math.max(1, width)))
                        }

                        onPressed: mouse => {
                            mouse.accepted = true
                            mini.seekDragging = true
                            mini.seekPreviewFrac = updateFrac(mouse.x)
                        }
                        onPositionChanged: mouse => {
                            if (!mini.seekDragging) return
                            mini.seekPreviewFrac = updateFrac(mouse.x)
                        }
                        onReleased: mouse => {
                            if (!mini.seekDragging) return
                            const frac = updateFrac(mouse.x)
                            mini.seekDragging = false
                            if (mini.player) MprisController.seekFraction(mini.player, frac)
                            mini.pollTick = (mini.pollTick + 1) % 1000000
                        }
                        onCanceled: {
                            mini.seekDragging = false
                        }
                    }
                }
            }
        }
    }
}
