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
import "../../modules/matusnip" as Matus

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
    readonly property bool desktopOnly: props.desktopOnly && !mini.isBarLeft
    // A pin keeps its home workspace even when an application is open there.
    // The same player also follows the user onto any empty desktop.
    // Do not read the layer's own screen here. Mapping it can change screen
    // and feed a visibility decision back into itself.
    readonly property string monitorName: Hyprland.focusedMonitor?.name ?? Quickshell.screens[0]?.name ?? ""
    readonly property int workspaceId: props.open
        ? (HyprlandData.monitors.find(m => m.name === monitorName)?.activeWorkspace?.id ?? 0) : 0
    readonly property bool pinNeedsHome: desktopOnly && !props.pinHome && workspaceId !== 0
    function adoptPin(): void {
        if (pinNeedsHome) props.pinHome = workspaceId
    }
    // Recover pins created before pinHome existed, including during shell reload.
    onPinNeedsHomeChanged: Qt.callLater(adoptPin)
    readonly property bool allowedOnWorkspace: !desktopOnly || !workspaceId || !props.pinHome
        || HyprlandData.sameWorkspace(workspaceId, props.pinHome)
        || !HyprlandData.windowListLoaded || !HyprlandData.monitorHasWindow(monitorName)
    readonly property bool shouldShow: props.open && !locked && !suppressed
        && allowedOnWorkspace && (!mini.isBarLeft || mini.barVisible)

    property bool optionsOpen: false
    readonly property bool wantsLyrics: !locked && (shouldShow || reveal > 0.005)
        && !isBarLeft && (isCompact || props.lyrics)
    readonly property bool lyricMatch: wantsLyrics && hasPlayer && LyricsService.activePlayer === player
    readonly property bool synced: lyricMatch && LyricsService.hasSyncedLines
    readonly property bool plain: lyricMatch && !synced && LyricsService.hasPlainLyrics
    // Untimed transcripts stay manual. Never estimate a lyric from the song duration.
    readonly property var plainLines: plain && isCompact
        ? LyricsService.plainLyrics.split(/\r?\n/).map(line => line.trim()).filter(Boolean) : []
    property int plainIndex: 0
    onPlainLinesChanged: plainIndex = 0
    readonly property string currentLine: synced
        ? String(LyricsService.syncedLines[LyricsService.currentIndex]?.text ?? "").trim() : ""
    readonly property string lyricLabel: {
        if (!wantsLyrics || !hasPlayer || !lyricMatch) return trackTitle
        if (currentLine) return currentLine
        if (synced) return "♪"
        if (plain) return plainLines[plainIndex] ?? ""
        if (isCompact) return trackTitle
        if (!LyricsService.lyricsEnabled) return "Lyrics disabled"
        if (LyricsService.instrumental) return "Instrumental"
        return LyricsService.searching ? "Looking for lyrics…" : "No lyrics found"
    }
    function prepareLyrics(): void {
        if (lyricMatch && !LyricsService.isInitialized) LyricsService.initiliazeLyrics()
    }
    onLyricMatchChanged: prepareLyrics()
    onShowNormalLayoutChanged: optionsOpen = false
    property bool _pendingResetEdge: false

    signal reattachRequested()
    signal openMusicRequested()

    function opaque(c: var, fb: string): color {
        const q = Qt.color(c ?? fb)
        return Qt.rgba(q.r, q.g, q.b, 1.0)
    }

    function open(pinnedDbusName = ""): void {
        mini._pendingResetEdge = false
        if (!props.open && props.desktopOnly) props.pinHome = 0
        props.pinnedPlayer = String(pinnedDbusName || "")
        props.open = true
    }

    // Explicit pop-out must recover a player hidden on an occupied desktop.
    function detach(bus: string): void {
        optionsOpen = false
        props.desktopOnly = false
        props.edge = "free"
        props.compact = false
        open(bus)
    }

    function toggleDesktop(): bool {
        if (mini.isBarLeft) props.edge = "free"
        if (!props.desktopOnly) props.pinHome = mini.workspaceId
        props.desktopOnly = !props.desktopOnly
        return props.desktopOnly
    }

    function toggleLyrics(): bool {
        if (mini.isBarLeft) props.edge = "free"
        props.compact = false
        props.lyrics = !props.lyrics
        return props.lyrics
    }

    function resizePlayer(px: int): int {
        props.preferredWidth = Math.min(560, Math.max(336, px))
        return props.preferredWidth
    }

    function close(): void {
        props.open = false
    }

    function toggle(pinnedDbusName = ""): void {
        if (props.open && mini.desktopOnly && !mini.allowedOnWorkspace) detach(pinnedDbusName)
        else if (props.open) close()
        else open(pinnedDbusName)
    }

    function toggleCompact(): void {
        if (props.edge === "bar-left") props.edge = "free"
        props.compact = !props.compact
    }

    function dockBarLeft(): void {
        mini._pendingResetEdge = false
        const alreadyOpen = props.open && mini.reveal > 0.05
        props.desktopOnly = false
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
        prepareLyrics()
        Qt.callLater(adoptPin)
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
        mini._pendingResetEdge = mini.reveal > 0.005
        props.open = false
        props.desktopOnly = false
        if (!mini._pendingResetEdge) {
            props.edge = "free"
            props.compact = false
        }
    }

    function resetPosition(): void {
        mini._pendingResetEdge = false
        props.edge = "free"
        props.desktopOnly = false
        props.preferredWidth = 384
        props.xFrac = 0.96
        props.yFrac = 0.90
        props.compact = false
    }

    function getState(): string {
        return JSON.stringify({
            open: props.open,
            edge: props.edge,
            compact: props.compact,
            desktopOnly: mini.desktopOnly,
            pinnedWorkspace: mini.desktopOnly ? props.pinHome : 0,
            lyrics: props.lyrics,
            shown: mini.shouldShow,
            preferredWidth: props.preferredWidth,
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

    required property var props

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
        if (Array.isArray(a) && a.length) return a.filter(Boolean).join(", ")
        return String(a || "") || String(mini.player?.identity ?? "")
    }
    readonly property string artUrl: mini.player ? MprisController.resolvedArtUrlFor(mini.player) : ""

    // The compositor skips layer animations. One reversible fade drives the glide.
    property real reveal: mini.shouldShow ? 1.0 : 0.0
    Behavior on reveal {
        NumberAnimation {
            duration: Math.round((mini.shouldShow ? 230 : 175) * Prefs.motionScale)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: NotchConfig.curveEffects
        }
    }
    onRevealChanged: {
        if (reveal <= 0.005 && !shouldShow) optionsOpen = false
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
        running: mini.shouldShow && !mini.showCompactLayout && mini.isPlaying && !mini.seekDragging
        onTriggered: mini.pollTick = (mini.pollTick + 1) % 1000000
    }

    readonly property real trackLength: {
        return mini.player ? MprisController.trackLengthOf(mini.player) : 0
    }
    readonly property real trackPosition: {
        void mini.pollTick
        return mini.player ? MprisController.trackPositionOf(mini.player) : 0
    }
    readonly property real liveProgress: mini.trackLength > 0
        ? Math.max(0, Math.min(1, mini.trackPosition / mini.trackLength)) : 0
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

    readonly property int inset: 14
    readonly property int normalW: Math.min(props.preferredWidth, Math.max(300, mini.width - 2 * mini.edgePad))
    readonly property int coverSize: Math.round(56 + (normalW - 336) * 0.12)
    readonly property int lyricHeight: props.lyrics ? (plain ? 90 : Math.ceil(verse.implicitHeight) + 12) : 0
    readonly property int normalH: 2 * inset + coverSize + lyricHeight + 24 + 32
    readonly property int captionWidth: Math.max(220, normalW - 100)
    readonly property int floatW: props.compact ? captionWidth : normalW
    readonly property int floatH: props.compact ? Math.max(40, Math.ceil(caption.contentHeight) + 16) : normalH
    readonly property real cardW: mini.showBarLeftLayout ? mini.barLeftBaseW : floatW
    readonly property real cardH: mini.showBarLeftLayout ? mini.barLeftHeight : floatH
    readonly property real cardRadius: mini.showBarLeftLayout ? mini.barLeftHeight / 2
        : (props.compact ? mini.floatH / 2 : 24)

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
        // Generous magnetic drop zone next to the bar on the left (independent of lyric height)
        if (mini.barVisible
                && py <= mini.barLeftCenterY + 28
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

    screen: Quickshell.screens.find(s => s.name === mini.monitorName) ?? Quickshell.screens[0]
    // No surface remapping on workspace switches. Hidden cards have an empty input mask.
    visible: !mini.locked && (mini.shouldShow || mini.reveal > 0.005 || mini.dragging)
        || (props.open && !mini.locked && (mini.desktopOnly || (mini.isBarLeft && !mini.barLeftHidden)))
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
        if (shouldShow) mini.pollTick++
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
        property int btnSize: 32
        property int iconSize: 19
        property bool primary: false
        property bool selected: false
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
        ToolTip {
            visible: ibtn.tip !== "" && ibtn.hovered && !ibtn.down && !mini.dragging
            delay: 600
            text: ibtn.tip
            margins: 8
            padding: 7
            font.family: Matus.Theming.fontFamily
            font.pixelSize: 11
            contentItem: Text {
                text: ibtn.tip
                font.family: Matus.Theming.fontFamily
                font.pixelSize: 11
                color: mini.inkPrimary
            }
            background: Rectangle {
                color: mini.surfaceNestedRaw
                radius: 9
                border.color: Qt.alpha(mini.inkMuted, 0.24)
            }
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }

        scale: down ? 0.91 : 1.0
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        background: Rectangle {
            radius: height / 2
            color: ibtn.primary || ibtn.selected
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
                fill: ibtn.primary || ibtn.selected ? 1 : 0
                color: ibtn.primary || ibtn.selected
                    ? mini.mediaTone.onAccent
                    : (ibtn.destructive && (ibtn.hovered || ibtn.down) ? Theme.error : ibtn.baseInk)
                opacity: ibtn.enabled ? (ibtn.primary || ibtn.selected || ibtn.hovered ? 1.0 : 0.84) : 0.42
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
        transform: Translate {
            x: mini.isBarLeft ? (1 - mini.reveal) * 5 : 0
            y: mini.isBarLeft ? 0 : (1 - mini.reveal) * (props.yFrac < 0.5 ? -6 : 6)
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
            enabled: !mini.dragging && mini.reveal > 0.05 && !mini.followBarExact
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        Behavior on height {
            enabled: !mini.dragging && mini.reveal > 0.05 && !mini.followBarExact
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
                enabled: !mini.dragging && mini.reveal > 0.05 && !mini.followBarExact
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
                        const floatW = mini.floatW
                        const floatH = mini.floatH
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
                        else if (mini.showCompactLayout) mini.toggleCompact()
                        return
                    }
                    const edge = mini.snapCandidate
                    props.edge = edge
                    if (edge === "bar-left") {
                        props.desktopOnly = false
                        props.compact = false
                        mini.barLeftSettled = false
                        barLeftSettleTimer.restart()
                    } else {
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
                width: mini.barLeftBaseW
                height: mini.barLeftHeight
                enabled: mini.showBarLeftLayout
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
                                source: mini.visible && mini.showBarLeftLayout ? mini.artUrl : ""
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

            // The entire caption is a drag handle. A tap restores transport controls.
            Text {
                id: caption
                z: 2
                anchors.centerIn: parent
                width: mini.captionWidth - 32
                text: mini.showCompactLayout ? mini.lyricLabel : ""
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                color: mini.inkPrimary
                font.family: Matus.Theming.fontFamily
                font.pixelSize: Math.round(14 + (mini.normalW - 336) / 48)
                font.weight: Font.Medium
                opacity: mini.showCompactLayout ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.InOutQuad } }
                Accessible.name: text
                Accessible.role: Accessible.Button
                Accessible.onPressAction: mini.toggleCompact()
            }

            WheelHandler {
                enabled: mini.showCompactLayout
                target: null
                onWheel: event => {
                    const step = Math.sign(event.angleDelta.y || event.pixelDelta.y)
                    if (mini.plain && (event.modifiers & Qt.ShiftModifier))
                        mini.plainIndex = Math.max(0, Math.min(mini.plainLines.length - 1, mini.plainIndex - step))
                    else
                        mini.resizePlayer(props.preferredWidth + step * 24)
                }
            }

            // Lay out at the destination size while the outer frame reveals it.
            Item {
                id: expanded
                x: mini.inset
                y: mini.inset
                width: mini.normalW - 2 * mini.inset
                height: mini.normalH - 2 * mini.inset
                z: 2
                enabled: mini.showNormalLayout
                opacity: mini.showNormalLayout ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                Rectangle {
                    id: cover
                    width: mini.coverSize
                    height: width
                    radius: 12
                    color: mini.surfaceNested
                    ClippingRectangle {
                        anchors.fill: parent
                        radius: cover.radius
                        visible: art.status === Image.Ready
                        Image {
                            id: art
                            anchors.fill: parent
                            source: mini.visible && expanded.visible ? mini.artUrl : ""
                            sourceSize: Qt.size(240, 240)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            retainWhileLoading: true
                        }
                    }
                    // A static record sleeve keeps the no-art state inexpensive.
                    Rectangle {
                        id: disc
                        visible: art.status !== Image.Ready
                        anchors.centerIn: parent
                        width: parent.width * 0.81
                        height: width
                        radius: width / 2
                        color: mini.surfaceCard
                        border.color: Qt.alpha(mini.mediaTone.accent, 0.32)
                        Repeater {
                            model: 4
                            Rectangle {
                                required property int index
                                anchors.centerIn: parent
                                width: disc.width * (0.88 - index * 0.12)
                                height: width
                                radius: width / 2
                                color: "transparent"
                                border.color: Qt.alpha(mini.mediaTone.accent, 0.14)
                            }
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            width: disc.width * 0.40
                            height: width
                            radius: width / 2
                            color: mini.mediaTone.accent
                            Rectangle {
                                anchors.centerIn: parent
                                width: 6
                                height: width
                                radius: 3
                                color: mini.mediaTone.onAccent
                            }
                        }
                    }
                }

                Item {
                    anchors.left: cover.right
                    anchors.leftMargin: mini.inset
                    anchors.right: headerActions.left
                    anchors.rightMargin: 6
                    height: mini.coverSize
                    Column {
                        width: parent.width
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            width: parent.width
                            text: mini.trackTitle
                            textFormat: Text.PlainText
                            font.family: Matus.Theming.fontFamily
                            font.pixelSize: Math.round(15 + (mini.coverSize - 56) / 8)
                            font.weight: Font.DemiBold
                            color: mini.inkPrimary
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            text: mini.trackArtist
                            textFormat: Text.PlainText
                            font.family: Matus.Theming.fontFamily
                            font.pixelSize: mini.normalW >= 440 ? 14 : 12
                            color: mini.inkMuted
                            elide: Text.ElideRight
                        }
                    }
                }

                Row {
                    id: headerActions
                    anchors.right: parent.right
                    y: (mini.coverSize - height) / 2
                    MiniIconBtn {
                        iconName: "unfold_less"
                        tip: "Lyrics only · click the line to expand"
                        onClicked: mini.toggleCompact()
                    }
                    MiniIconBtn {
                        iconName: "close"
                        tip: "Close player"
                        destructive: true
                        onClicked: mini.close()
                    }
                }

                Text {
                    id: verse
                    y: mini.coverSize + 12
                    width: parent.width
                    visible: props.lyrics && !mini.plain
                    text: mini.lyricLabel
                    textFormat: Text.PlainText
                    font.family: Matus.Theming.fontFamily
                    font.pixelSize: Math.round(16 + (mini.normalW - 336) / 44)
                    font.weight: Font.Medium
                    color: mini.currentLine ? mini.inkPrimary : mini.inkMuted
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                }

                Flickable {
                    id: scroll
                    y: mini.coverSize + 12
                    height: 78
                    width: parent.width
                    visible: props.lyrics && mini.plain
                    contentHeight: transcript.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    ScrollBar.vertical: ScrollBar {}
                    Text {
                        id: transcript
                        width: scroll.width
                        text: scroll.visible ? LyricsService.plainLyrics : ""
                        onTextChanged: scroll.contentY = 0
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        horizontalAlignment: Text.AlignHCenter
                        color: mini.inkPrimary
                        font.family: Matus.Theming.fontFamily
                        font.pixelSize: 15
                        lineHeight: 1.3
                    }
                }

                Item {
                    id: seekWrap
                    y: mini.coverSize + mini.lyricHeight
                    width: parent.width
                    height: 24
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

                RowLayout {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 32
                    spacing: 2
                    MiniIconBtn {
                        iconName: "lyrics"
                        selected: props.lyrics
                        tip: selected ? "Hide lyrics" : "Show lyrics"
                        onClicked: mini.toggleLyrics()
                    }
                    Item { Layout.fillWidth: true }
                    Row {
                        visible: !mini.optionsOpen
                        spacing: 8
                        MiniIconBtn {
                            iconName: "skip_previous"
                            tip: "Previous"
                            enabled: mini.hasPlayer
                            onClicked: mini.previous()
                        }
                        MiniIconBtn {
                            primary: true
                            width: 48
                            iconSize: 21
                            iconName: mini.isPlaying ? "pause" : "play_arrow"
                            tip: mini.isPlaying ? "Pause" : "Play"
                            enabled: mini.hasPlayer
                            onClicked: mini.togglePlaying()
                        }
                        MiniIconBtn {
                            iconName: "skip_next"
                            tip: "Next"
                            enabled: mini.hasPlayer
                            onClicked: mini.next()
                        }
                    }
                    Row {
                        visible: mini.optionsOpen
                        spacing: 6
                        MiniIconBtn {
                            iconName: "push_pin"
                            selected: props.desktopOnly
                            tip: selected ? "Show everywhere" : "Pin here and on empty workspaces"
                            onClicked: mini.toggleDesktop()
                        }
                        MiniIconBtn {
                            iconName: "aspect_ratio"
                            tip: "Resize · click or scroll"
                            onClicked: mini.resizePlayer([384, 480, 560].find(px => px > props.preferredWidth) ?? 336)
                            WheelHandler {
                                target: null
                                onWheel: event => mini.resizePlayer(props.preferredWidth + Math.sign(event.angleDelta.y) * 16)
                            }
                        }
                        MiniIconBtn {
                            iconName: "vertical_align_top"
                            tip: "Dock left of the bar"
                            onClicked: mini.dockBarLeft()
                        }
                        MiniIconBtn {
                            iconName: "open_in_full"
                            tip: "Return to Music"
                            onClicked: mini.reattachRequested()
                        }
                    }
                    Item { Layout.fillWidth: true }
                    MiniIconBtn {
                        iconName: mini.optionsOpen ? "arrow_back" : "more_horiz"
                        selected: mini.optionsOpen || mini.desktopOnly
                        tip: mini.optionsOpen ? "Playback controls" : "Pin, resize or dock"
                        onClicked: mini.optionsOpen = !mini.optionsOpen
                    }
                }

                Rectangle {
                    anchors.centerIn: seekWrap
                    visible: mini.seekDragging
                    color: mini.surfaceNestedRaw
                    radius: 10
                    width: timestamp.implicitWidth + 16
                    height: 22
                    Text {
                        id: timestamp
                        anchors.centerIn: parent
                        text: mini.formatTime(mini.seekPreviewFrac * mini.trackLength) + " / " + mini.formatTime(mini.trackLength)
                        font.family: Matus.Theming.fontFamily
                        font.pixelSize: 11
                        color: mini.inkPrimary
                    }
                }
            }
        }
    }
}
