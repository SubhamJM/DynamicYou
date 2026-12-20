pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "../"
import "matusnip" as Matus

// Fullscreen GPU-accelerated radial fan ("hand / iris wheel") wallpaper picker
// inspired by liixini/skwd-wall's README showcase. Shares Dynamic You's Skwd WebP
// thumbnail cache and wallpaper_library.py scanner with the notch carousel picker.
PanelWindow {
    id: fanWin

    // --- Public API ---
    property bool open: false
    property var shellRoot: null
    signal pickerClosed()
    signal switchToCarouselRequested()
    signal applied(string path)

    // --- Screen & Geometry ---
    readonly property var focusedMonitor: Hyprland.focusedMonitor
    readonly property real pivotX: width - 18
    readonly property real pivotY: height * 0.5
    readonly property real hubRadius: 58

    // --- Wallpaper Data ---
    property var entries: []
    property string activeScanDir: (Quickshell.env("HOME") || "") + "/Pictures/Wallpapers"
    property string lastAppliedWallpaper: ""
    property string sortMode: "recent" // recent | oldest | name_asc | name_desc | shuffle
    property bool sortOpen: false
    property bool folderOpen: false
    property string customPathDraft: ""
    readonly property string customBrowsePath: String((typeof Config !== "undefined" && Config.options && Config.options.wallpaperSelector)
        ? (Config.options.wallpaperSelector.activePath ?? "") : "")
    readonly property string folderLabel: fanWin.customBrowsePath
        ? "CUSTOM"
        : (fanWin.activeScanDir.split("/").pop() || "WALLPAPERS").toUpperCase()

    // --- Fan Scroll State ---
    property real scrollPos: 0
    property real targetScrollPos: 0
    property int hoveredDelta: -999
    property bool hoveredHub: false
    property real openProgress: 0 // 0 = closed, 1 = unfolded
    property bool closing: false
    property bool userScrolledThisOpen: false
    property bool hiResReady: false
    property real hiResMix: 0
    property string settledFullPath: ""
    readonly property int slotThumbW: 640
    readonly property int slotThumbH: Math.max(240, Math.round(640 * Math.max(1, fanWin.height) / Math.max(1, fanWin.width)))
    readonly property real fanSpread: 0.30 + 0.70 * fanWin.openProgress

    readonly property int count: fanWin.entries.length
    readonly property int slotCount: 15
    readonly property int activeRawIndex: fanWin.count > 0
        ? (((Math.round(fanWin.scrollPos) % fanWin.count) + fanWin.count) % fanWin.count)
        : 0
    readonly property var activeEntry: (fanWin.count > 0 && fanWin.activeRawIndex < fanWin.count)
        ? fanWin.entries[fanWin.activeRawIndex]
        : null
    readonly property int displayNumber: fanWin.count > 0 ? (fanWin.activeRawIndex + 1) : 0
    readonly property bool isActiveVideo: Boolean(fanWin.activeEntry && /\.(mp4|webm|mkv|mov|m4v|avi)$/i.test(fanWin.activeEntry.path))

    // Monotone cubic Hermite spline matching liixini/skwd-wall README proportions with zero slope kinks.
    readonly property var edgeXs: [0.0, 0.5, 1.5, 2.5, 3.5, 4.5, 5.5, 6.5, 7.5, 8.5]
    readonly property var edgeYs: [0.0, 0.37, 0.69, 0.95, 1.17, 1.35, 1.50, 1.63, 1.75, 1.86]
    readonly property var edgeMs: [0.74, 0.49, 0.29, 0.24, 0.20, 0.165, 0.14, 0.125, 0.115, 0.105]

    function edgeAngle(u: real): real {
        if (u < 0) return -fanWin.edgeAngle(-u)
        const xs = fanWin.edgeXs
        const ys = fanWin.edgeYs
        const ms = fanWin.edgeMs
        const last = xs.length - 1
        if (u >= xs[last])
            return ys[last] + (u - xs[last]) * ms[last]
        let i = 0
        while (i < last - 1 && u > xs[i + 1]) i++
        const h = xs[i + 1] - xs[i]
        const t = (u - xs[i]) / h
        const t2 = t * t
        const t3 = t2 * t
        return (2 * t3 - 3 * t2 + 1) * ys[i]
            + (t3 - 2 * t2 + t) * h * ms[i]
            + (-2 * t3 + 3 * t2) * ys[i + 1]
            + (t3 - t2) * h * ms[i + 1]
    }

    function slotDeltaFor(slotIndex: int): int {
        const curMod = (((Math.round(fanWin.scrollPos) % fanWin.slotCount) + fanWin.slotCount) % fanWin.slotCount)
        return ((slotIndex - curMod + fanWin.slotCount + 7) % fanWin.slotCount) - 7
    }

    function itemIndexForDelta(delta: int): int {
        if (fanWin.count <= 0) return -1
        const raw = Math.round(fanWin.scrollPos) + delta
        return ((raw % fanWin.count) + fanWin.count) % fanWin.count
    }

    function isDeltaVisible(delta: int): bool {
        if (fanWin.count <= 0) return false
        if (fanWin.count >= fanWin.slotCount) return true
        const maxPos = Math.floor(fanWin.count / 2)
        const maxNeg = -Math.floor((fanWin.count - 1) / 2)
        return delta >= maxNeg && delta <= maxPos
    }

    function hitDeltaAt(mx: real, my: real): int {
        const dx = mx - fanWin.pivotX
        const dy = my - fanWin.pivotY
        const r = Math.hypot(dx, dy)
        if (r <= fanWin.hubRadius) return 999 // hub marker
        const ang = Math.atan2(dy, -dx)
        const cur = fanWin.scrollPos
        const base = Math.round(cur)
        for (let k = -7; k <= 7; k++) {
            if (!fanWin.isDeltaVisible(k)) continue
            const d = (base + k) - cur
            const a0 = fanWin.edgeAngle(d - 0.5)
            const a1 = fanWin.edgeAngle(d + 0.5)
            if (ang >= a0 && ang <= a1)
                return k
        }
        return -999
    }

    function scrollTo(nextPos: real, animate: bool): void {
        if (fanWin.count <= 1) {
            fanWin.scrollPos = 0
            fanWin.targetScrollPos = 0
            return
        }
        fanWin.targetScrollPos = nextPos
        scrollAnim.stop()
        if (!animate) {
            fanWin.scrollPos = nextPos
            hiResTimer.restart()
            return
        }
        hiResTimer.stop()
        hiResFadeAnim.stop()
        scrollAnim.from = fanWin.scrollPos
        scrollAnim.to = nextPos
        scrollAnim.start()
    }

    function step(delta: int): void {
        if (fanWin.count <= 0) return
        fanWin.userScrolledThisOpen = true
        fanWin.scrollTo(Math.round(fanWin.targetScrollPos) + delta, true)
    }

    function applyCurrent(): void {
        if (!fanWin.activeEntry || Theme.wallpaperApplying) return
        const path = fanWin.activeEntry.path
        fanWin.lastAppliedWallpaper = path
        if (fanWin.shellRoot) fanWin.shellRoot.cachedActiveWallpaper = path
        Theme.applyWallpaper(path, Theme.effectiveTransition, fanWin.customBrowsePath)
        fanWin.applied(path)
        fanWin.closeOverlay()
    }

    function closeOverlay(): void {
        if (fanWin.closing) return
        fanWin.sortOpen = false
        fanWin.folderOpen = false
        fanWin.closing = true
        hiResTimer.stop()
        hiResFadeAnim.stop()
        scrollAnim.stop()
        openAnim.stop()
        closeAnim.restart()
    }

    function switchToCarousel(): void {
        Prefs.wallPickerStyle = "carousel"
        fanWin.open = false
        fanWin.closing = false
        fanWin.openProgress = 0
        fanWin.pickerClosed()
        fanWin.switchToCarouselRequested()
    }

    function normalizeDir(path: string): string {
        let p = String(path || "").trim()
        if (p.startsWith("file://")) p = decodeURIComponent(p.slice(7))
        const home = Quickshell.env("HOME") || ""
        if (p === "~") p = home
        else if (p.startsWith("~/")) p = home + p.slice(1)
        if (p !== "/") p = p.replace(/\/+$/, "")
        return p
    }

    function sortEntries(list: var): var {
        const copy = list.slice()
        if (fanWin.sortMode === "name_asc") {
            copy.sort((a, b) => String(a.name).localeCompare(String(b.name)))
        } else if (fanWin.sortMode === "name_desc") {
            copy.sort((a, b) => String(b.name).localeCompare(String(a.name)))
        } else if (fanWin.sortMode === "oldest") {
            copy.sort((a, b) => (a.mtime || 0) - (b.mtime || 0))
        } else if (fanWin.sortMode === "shuffle") {
            for (let i = copy.length - 1; i > 0; i--) {
                const r = Math.floor(Math.random() * (i + 1))
                const t = copy[i]; copy[i] = copy[r]; copy[r] = t
            }
        } else {
            copy.sort((a, b) => (b.mtime || 0) - (a.mtime || 0))
        }
        return copy
    }

    function scan(): void {
        if (fanScanner.running) return
        fanScanner.running = true
    }

    function findScreenForFocusedMonitor() {
        const fm = Hyprland.focusedMonitor
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++) {
                const s = Quickshell.screens[i]
                const m = Hyprland.monitorFor(s)
                if (m && m.name === fm.name) return s
            }
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    }

    // --- Window Configuration ---
    screen: fanWin.findScreenForFocusedMonitor()
    visible: fanWin.open || fanWin.closing
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "dynamic-you-radial-wall"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (fanWin.open && !fanWin.closing) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    onOpenChanged: {
        if (fanWin.open) {
            fanWin.closing = false
            fanWin.sortOpen = false
            fanWin.folderOpen = false
            fanWin.hoveredDelta = -999
            fanWin.hoveredHub = false
            fanWin.hiResReady = false
            fanWin.hiResMix = 0
            hiResFadeAnim.stop()
            fanWin.settledFullPath = ""
            fanWin.userScrolledThisOpen = false
            if (fanWin.entries.length === 0 && fanWin.shellRoot && fanWin.shellRoot.cachedWallpapers && fanWin.shellRoot.cachedWallpapers.length > 0 && !fanWin.customBrowsePath) {
                fanWin.entries = fanWin.sortEntries(fanWin.shellRoot.cachedWallpapers)
                fanWin.lastAppliedWallpaper = fanWin.shellRoot.cachedActiveWallpaper || ""
                const idx = fanWin.entries.findIndex(e => e.path === fanWin.lastAppliedWallpaper)
                fanWin.scrollTo(idx >= 0 ? idx : 0, false)
            }
            fanWin.scan()
            closeAnim.stop()
            openAnim.restart()
            Qt.callLater(() => keyHost.forceActiveFocus())
        } else if (!fanWin.closing) {
            fanWin.openProgress = 0
        }
    }

    onActiveRawIndexChanged: {
        hiResFadeAnim.stop()
        fanWin.hiResMix = 0
        fanWin.hiResReady = false
        hiResTimer.restart()
        hubCanvas.requestPaint()
    }

    onCountChanged: hubCanvas.requestPaint()

    NumberAnimation {
        id: openAnim
        target: fanWin
        property: "openProgress"
        from: 0
        to: 1
        duration: 240
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: closeAnim
        target: fanWin
        property: "openProgress"
        to: 0
        duration: 160
        easing.type: Easing.InCubic
        onFinished: {
            fanWin.closing = false
            fanWin.open = false
            fanWin.pickerClosed()
        }
    }

    NumberAnimation {
        id: scrollAnim
        target: fanWin
        property: "scrollPos"
        duration: 280
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.22, 0.10, 0.25, 1.0, 1.0, 1.0]
        onFinished: hiResTimer.restart()
    }

    NumberAnimation {
        id: hiResFadeAnim
        target: fanWin
        property: "hiResMix"
        to: 1
        duration: 200
        easing.type: Easing.OutCubic
    }

    // Load crisp native image for the settled center wedge only and cross-fade smoothly over the WebP thumb.
    Timer {
        id: hiResTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (!fanWin.open || !fanWin.activeEntry || fanWin.isActiveVideo) {
                hiResFadeAnim.stop()
                fanWin.hiResMix = 0
                fanWin.settledFullPath = ""
                fanWin.hiResReady = false
                return
            }
            const p = fanWin.activeEntry.path
            if (hiResImg.source.toString() === ("file://" + p) && hiResImg.status === Image.Ready) {
                fanWin.settledFullPath = p
                fanWin.hiResReady = true
                hiResSrc.scheduleUpdate()
                hiResFadeAnim.restart()
                return
            }
            hiResFadeAnim.stop()
            fanWin.hiResMix = 0
            fanWin.hiResReady = false
            fanWin.settledFullPath = p
        }
    }

    Process {
        id: fanScanner
        command: ["python3", Quickshell.shellPath("scripts/wallpaper_library.py"),
                  Theme.currentThemeName, fanWin.normalizeDir(fanWin.customBrowsePath)]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!this.text || !this.text.trim()) return
                try {
                    const data = JSON.parse(this.text)
                    fanWin.activeScanDir = data.folder || fanWin.activeScanDir
                    const sorted = fanWin.sortEntries(data.entries || [])
                    fanWin.entries = sorted
                    if (data.active) fanWin.lastAppliedWallpaper = data.active
                    if (!fanWin.customBrowsePath && fanWin.shellRoot) {
                        fanWin.shellRoot.cachedWallpapers = data.entries || []
                        fanWin.shellRoot.cachedWallpaperTheme = Theme.currentThemeName
                        fanWin.shellRoot.cachedActiveWallpaper = data.active || ""
                    }
                    const targetIdx = sorted.findIndex(e => e.path === fanWin.lastAppliedWallpaper)
                    if (targetIdx >= 0 && !fanWin.userScrolledThisOpen) {
                        fanWin.scrollTo(targetIdx, false)
                    } else if (sorted.length > 0 && fanWin.activeRawIndex >= sorted.length) {
                        fanWin.scrollTo(0, false)
                    }
                    hubCanvas.requestPaint()
                    if (sorted.some(e => !e.thumb) && !fanThumbsProc.running)
                        fanThumbsProc.running = true
                } catch (err) {
                    console.warn("[RadialFanPicker] Failed to parse library:", err)
                }
            }
        }
    }

    Process {
        id: fanThumbsProc
        command: [
            Quickshell.env("HOME") + "/.config/quickshell/scripts/wallpaper_thumbs.sh",
            fanWin.customBrowsePath || fanWin.activeScanDir || (Quickshell.env("HOME") + "/Pictures/Wallpapers")
        ]
        onExited: if (fanWin.open) fanWin.scan()
    }

    // --- Main Visual Surface ---
    Item {
        id: keyHost
        anchors.fill: parent
        focus: true
        opacity: fanWin.openProgress

        Keys.onPressed: function (event) {
            if (fanWin.folderOpen && customFolderInput.activeFocus) return
            if (event.key === Qt.Key_Escape) {
                if (fanWin.sortOpen || fanWin.folderOpen) {
                    fanWin.sortOpen = false
                    fanWin.folderOpen = false
                } else {
                    fanWin.closeOverlay()
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Left) {
                fanWin.step(-1); event.accepted = true
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Right) {
                fanWin.step(1); event.accepted = true
            } else if (event.key === Qt.Key_PageUp) {
                fanWin.step(-5); event.accepted = true
            } else if (event.key === Qt.Key_PageDown) {
                fanWin.step(5); event.accepted = true
            } else if (event.key === Qt.Key_Home) {
                fanWin.scrollTo(0, true); event.accepted = true
            } else if (event.key === Qt.Key_End) {
                fanWin.scrollTo(Math.max(0, fanWin.count - 1), true); event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                fanWin.applyCurrent(); event.accepted = true
            } else if (event.key === Qt.Key_R) {
                if (fanWin.count > 1)
                    fanWin.scrollTo(Math.floor(Math.random() * fanWin.count), true)
                event.accepted = true
            }
        }

        // Matte obsidian backdrop behind the fan wedges (fades in slightly faster so desktop never flashes through seams)
        Rectangle {
            anchors.fill: parent
            opacity: Math.min(1.0, fanWin.openProgress * 1.65)
            color: Qt.rgba(0.02, 0.024, 0.032, 0.94)
        }

        // Hidden single hi-res image loader for the settled hero wedge.
        // Keep visible: true and opacity: 1 so Qt 6 SceneGraph always renders into hiResSrc;
        // ShaderEffectSource.hideSource hides it from direct screen output.
        Image {
            id: hiResImg
            width: Math.max(64, fanWin.width)
            height: Math.max(64, fanWin.height)
            visible: true
            opacity: 1
            source: fanWin.settledFullPath ? ("file://" + fanWin.settledFullPath) : ""
            asynchronous: true
            cache: true
            smooth: true
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(Math.round(fanWin.width), Math.round(fanWin.height))
            onStatusChanged: {
                if (status === Image.Ready && fanWin.activeEntry && fanWin.settledFullPath === fanWin.activeEntry.path) {
                    hiResSrc.scheduleUpdate()
                    fanWin.hiResReady = true
                    hiResFadeAnim.restart()
                }
            }
            onSourceChanged: {
                Qt.callLater(() => {
                    if (hiResImg.status === Image.Ready && fanWin.activeEntry && fanWin.settledFullPath === fanWin.activeEntry.path) {
                        hiResSrc.scheduleUpdate()
                        fanWin.hiResReady = true
                        hiResFadeAnim.restart()
                    }
                })
            }
        }
        ShaderEffectSource {
            id: hiResSrc
            sourceItem: hiResImg
            live: false
            hideSource: true
            textureSize: Qt.size(Math.max(64, Math.round(fanWin.width)), Math.max(64, Math.round(fanWin.height)))
        }

        // 15 virtualized GPU wedge slots (mod-keyed so neighboring textures never reload during scroll)
        Repeater {
            model: fanWin.slotCount
            delegate: Item {
                id: wedgeSlot
                required property int index
                anchors.fill: parent

                readonly property int delta: fanWin.slotDeltaFor(wedgeSlot.index)
                readonly property int itemIdx: fanWin.itemIndexForDelta(wedgeSlot.delta)
                readonly property var entry: (itemIdx >= 0 && itemIdx < fanWin.count) ? fanWin.entries[itemIdx] : null
                readonly property bool isVideo: Boolean(entry && /\.(mp4|webm|mkv|mov|m4v|avi)$/i.test(entry.path))
                readonly property bool slotVisible: fanWin.isDeltaVisible(wedgeSlot.delta) && entry !== null

                readonly property real fracDelta: (Math.round(fanWin.scrollPos) + wedgeSlot.delta) - fanWin.scrollPos
                // Scale both boundaries together around straight-left so blades unfold as a seamless solid fan (no gaps).
                readonly property real a0: fanWin.edgeAngle(fracDelta - 0.5) * fanWin.fanSpread
                readonly property real a1: fanWin.edgeAngle(fracDelta + 0.5) * fanWin.fanSpread
                readonly property real centerAng: (a0 + a1) * 0.5
                readonly property real halfSpan: Math.max(0.002, (a1 - a0) * 0.5)
                readonly property real distAbs: Math.abs(fracDelta)
                readonly property real activeMix: Math.pow(Math.max(0.0, 1.0 - Math.min(1.0, distAbs)), 1.35)
                readonly property bool useHiRes: wedgeSlot.delta === 0
                    && fanWin.hiResReady
                    && !wedgeSlot.isVideo
                    && wedgeSlot.entry !== null
                    && fanWin.settledFullPath === wedgeSlot.entry.path
                    && hiResImg.status === Image.Ready

                property string loadedUrl: ""
                property bool fallbackTried: false
                readonly property string targetThumbUrl: {
                    if (!entry) return ""
                    if (!fallbackTried && entry.thumb) return "file://" + entry.thumb
                    return isVideo ? "" : ("file://" + entry.path)
                }

                onEntryChanged: {
                    fallbackTried = false
                }

                z: 100 - Math.round(wedgeSlot.distAbs * 10)
                visible: wedgeSlot.slotVisible

                Image {
                    id: slotImg
                    width: fanWin.slotThumbW
                    height: fanWin.slotThumbH
                    visible: true
                    opacity: 1
                    source: wedgeSlot.targetThumbUrl
                    asynchronous: true
                    cache: true
                    smooth: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(fanWin.slotThumbW, fanWin.slotThumbH)
                    onStatusChanged: {
                        if (status === Image.Ready) {
                            slotTex.scheduleUpdate()
                        } else if (status === Image.Error && !wedgeSlot.fallbackTried && !wedgeSlot.isVideo && wedgeSlot.entry && wedgeSlot.entry.thumb) {
                            wedgeSlot.fallbackTried = true
                        }
                    }
                    onSourceChanged: {
                        Qt.callLater(() => {
                            if (slotImg.status === Image.Ready) slotTex.scheduleUpdate()
                        })
                    }
                    Component.onCompleted: {
                        if (status === Image.Ready) slotTex.scheduleUpdate()
                    }
                }

                ShaderEffectSource {
                    id: slotTex
                    sourceItem: slotImg
                    live: false
                    hideSource: true
                    textureSize: Qt.size(fanWin.slotThumbW, fanWin.slotThumbH)
                }

                ShaderEffect {
                    anchors.fill: parent
                    blending: true
                    fragmentShader: Qt.resolvedUrl("../shaders/wedge_slice.frag.qsb")

                    property var sourceTex: slotTex
                    property var hiResTex: hiResSrc
                    property vector4d geom: Qt.vector4d(fanWin.width, fanWin.height, fanWin.pivotX, fanWin.pivotY)
                    property vector4d wedge: Qt.vector4d(
                        wedgeSlot.centerAng,
                        wedgeSlot.halfSpan,
                        fanWin.hubRadius,
                        1.0
                    )
                    property vector4d style: Qt.vector4d(
                        fanWin.width / Math.max(1, fanWin.height),
                        Math.max(0.32, 1.0 - wedgeSlot.distAbs * 0.12),
                        0.36 + wedgeSlot.activeMix * 0.48,
                        0.26
                    )
                    property vector4d state: Qt.vector4d(
                        wedgeSlot.activeMix,
                        fanWin.hoveredDelta === wedgeSlot.delta ? 1.0 : 0.0,
                        wedgeSlot.targetThumbUrl === "" ? 1.0 : 0.0,
                        wedgeSlot.useHiRes ? fanWin.hiResMix : 0.0
                    )
                    property vector4d accent: Qt.vector4d(Theme.accent.r, Theme.accent.g, Theme.accent.b, 1.0)
                }
            }
        }

        // Fullscreen pointer & wheel interaction layer (below hub & chrome pills)
        MouseArea {
            id: fanPointer
            anchors.fill: parent
            z: 140
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: fanWin.hoveredDelta !== -999 ? Qt.PointingHandCursor : Qt.ArrowCursor

            onPositionChanged: function (mouse) {
                const hit = fanWin.hitDeltaAt(mouse.x, mouse.y)
                fanWin.hoveredHub = (hit === 999)
                fanWin.hoveredDelta = (hit === 999) ? -999 : hit
            }
            onExited: {
                fanWin.hoveredDelta = -999
                fanWin.hoveredHub = false
            }
            onClicked: function (mouse) {
                if (mouse.button === Qt.RightButton) {
                    fanWin.closeOverlay()
                    return
                }
                if (fanWin.sortOpen || fanWin.folderOpen) {
                    fanWin.sortOpen = false
                    fanWin.folderOpen = false
                    return
                }
                const hit = fanWin.hitDeltaAt(mouse.x, mouse.y)
                if (hit === 0) {
                    fanWin.applyCurrent()
                } else if (hit >= -7 && hit <= 7) {
                    fanWin.userScrolledThisOpen = true
                    fanWin.scrollTo(Math.round(fanWin.targetScrollPos) + hit, true)
                } else if (hit === -999) {
                    fanWin.closeOverlay()
                }
            }
            onWheel: function (wheel) {
                const raw = Math.abs(wheel.angleDelta.y) >= Math.abs(wheel.angleDelta.x)
                    ? wheel.angleDelta.y : wheel.angleDelta.x
                if (raw === 0) return
                const stepDir = raw < 0 ? 1 : -1
                fanWin.userScrolledThisOpen = true
                fanWin.scrollTo(Math.round(fanWin.targetScrollPos) + stepDir, true)
                wheel.accepted = true
            }
        }

        // Right-edge Circular Hub Dial (exact skwd-wall README motif)
        Item {
            id: hubDial
            z: 180
            x: fanWin.pivotX - fanWin.hubRadius - 4
            y: fanWin.pivotY - fanWin.hubRadius - 4
            width: (fanWin.hubRadius + 4) * 2
            height: (fanWin.hubRadius + 4) * 2
            scale: 0.86 + 0.14 * fanWin.openProgress

            Canvas {
                id: hubCanvas
                anchors.fill: parent
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    const cx = width / 2
                    const cy = height / 2
                    const r = fanWin.hubRadius

                    // Dark matte core
                    ctx.beginPath()
                    ctx.arc(cx, cy, r, 0, Math.PI * 2)
                    ctx.fillStyle = "rgba(13, 15, 20, 0.94)"
                    ctx.fill()

                    // Radial tick marks around perimeter (brighter around active 9 o'clock side)
                    const totalTicks = 60
                    for (let i = 0; i < totalTicks; i++) {
                        const a = (i / totalTicks) * Math.PI * 2
                        const distToLeft = Math.abs(Math.atan2(Math.sin(a - Math.PI), Math.cos(a - Math.PI)))
                        const major = (i % 5 === 0)
                        const innerR = r - (major ? 7.5 : 4.5)
                        const outerR = r - 1.5
                        ctx.beginPath()
                        ctx.moveTo(cx + Math.cos(a) * innerR, cy + Math.sin(a) * innerR)
                        ctx.lineTo(cx + Math.cos(a) * outerR, cy + Math.sin(a) * outerR)
                        ctx.lineWidth = major ? 1.4 : 0.9
                        if (distToLeft < 0.22) {
                            ctx.strokeStyle = Theme.accent.toString()
                        } else if (distToLeft < 0.9) {
                            ctx.strokeStyle = "rgba(255,255,255,0.52)"
                        } else {
                            ctx.strokeStyle = "rgba(255,255,255,0.22)"
                        }
                        ctx.stroke()
                    }

                    // Crisp outer rim
                    ctx.beginPath()
                    ctx.arc(cx, cy, r, 0, Math.PI * 2)
                    ctx.lineWidth = 1.2
                    ctx.strokeStyle = "rgba(255,255,255,0.28)"
                    ctx.stroke()

                    // Active 9 o'clock diamond pointer
                    ctx.beginPath()
                    ctx.moveTo(cx - r - 3, cy)
                    ctx.lineTo(cx - r + 4, cy - 4)
                    ctx.lineTo(cx - r + 10, cy)
                    ctx.lineTo(cx - r + 4, cy + 4)
                    ctx.closePath()
                    ctx.fillStyle = Theme.accent.toString()
                    ctx.fill()
                }
            }

            Connections {
                target: Theme
                function onAccentChanged() { hubCanvas.requestPaint() }
            }

            Column {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: -10
                spacing: 1

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: String(fanWin.displayNumber)
                    font.family: Matus.Theming.fontFamilyMono
                    font.pixelSize: fanWin.displayNumber >= 100 ? 22 : 26
                    font.weight: Font.Medium
                    renderType: Text.QtRendering
                    color: "#f5f7ff"
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: fanWin.folderLabel.slice(0, 14)
                    font.family: Matus.Theming.fontFamily
                    font.pixelSize: 8
                    font.weight: Font.Medium
                    font.letterSpacing: 0.3
                    renderType: Text.QtRendering
                    color: Qt.rgba(1, 1, 1, 0.62)
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "/ " + fanWin.count
                    font.family: Matus.Theming.fontFamilyMono
                    font.pixelSize: 9
                    renderType: Text.QtRendering
                    color: Qt.rgba(1, 1, 1, 0.48)
                }
            }

            MouseArea {
                property real dragStartY: 0
                property real dragStartPos: 0
                property bool dragged: false
                anchors.fill: parent
                cursorShape: Qt.SizeVerCursor
                onPressed: function (mouse) {
                    dragStartY = mouse.y
                    dragStartPos = fanWin.targetScrollPos
                    dragged = false
                }
                onPositionChanged: function (mouse) {
                    if (!pressed) return
                    const dy = mouse.y - dragStartY
                    if (Math.abs(dy) > 4) {
                        dragged = true
                        fanWin.scrollTo(dragStartPos - dy / 20.0, false)
                    }
                }
                onReleased: {
                    if (dragged) {
                        fanWin.scrollTo(Math.round(fanWin.scrollPos), true)
                    } else {
                        fanWin.applyCurrent()
                    }
                }
                onWheel: function (wheel) {
                    const stepDir = wheel.angleDelta.y < 0 ? 1 : -1
                    fanWin.step(stepDir)
                    wheel.accepted = true
                }
            }
        }

        // Minimal top-left floating pill (keeps artwork completely unobstructed)
        Rectangle {
            id: topPill
            z: 200
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 18
            height: 36
            width: Math.min(fanWin.width - 140, topPillRow.implicitWidth + 16)
            radius: 18
            color: Qt.rgba(0.06, 0.065, 0.085, 0.80)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.14)

            RowLayout {
                id: topPillRow
                anchors.centerIn: parent
                spacing: 6

                // Folder toggle
                Rectangle {
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: folderRow.implicitWidth + 14
                    radius: 13
                    color: fanWin.folderOpen ? Qt.alpha(Theme.accent, 0.24) : (fMa.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06))
                    RowLayout {
                        id: folderRow
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            text: "folder_open"
                            font.family: Matus.Theming.fontFamilyIcon
                            font.pixelSize: 14
                            renderType: Text.NativeRendering
                            color: fanWin.folderOpen ? Theme.accent : "#e6e8f0"
                        }
                        Text {
                            text: fanWin.customBrowsePath ? "Custom" : (fanWin.activeScanDir.split("/").pop() || "Wallpapers")
                            font.family: Matus.Theming.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            renderType: Text.QtRendering
                            color: "#f2f4fa"
                        }
                    }
                    MouseArea {
                        id: fMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            fanWin.sortOpen = false
                            fanWin.folderOpen = !fanWin.folderOpen
                            if (fanWin.folderOpen) Qt.callLater(() => customFolderInput.forceActiveFocus())
                        }
                    }
                }

                // Sort cycle / dropdown
                Rectangle {
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: sortBtnRow.implicitWidth + 14
                    radius: 13
                    color: fanWin.sortOpen ? Qt.alpha(Theme.accent, 0.24) : (sMa.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06))
                    RowLayout {
                        id: sortBtnRow
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            text: "sort"
                            font.family: Matus.Theming.fontFamilyIcon
                            font.pixelSize: 14
                            renderType: Text.NativeRendering
                            color: fanWin.sortOpen ? Theme.accent : "#e6e8f0"
                        }
                        Text {
                            text: ({ recent: "Recent", oldest: "Oldest", name_asc: "A–Z", name_desc: "Z–A", shuffle: "Shuffle" })[fanWin.sortMode] || "Recent"
                            font.family: Matus.Theming.fontFamily
                            font.pixelSize: 11
                            renderType: Text.QtRendering
                            color: "#f2f4fa"
                        }
                    }
                    MouseArea {
                        id: sMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            fanWin.folderOpen = false
                            fanWin.sortOpen = !fanWin.sortOpen
                        }
                    }
                }

                Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 16; color: Qt.rgba(1, 1, 1, 0.16) }

                // Current wallpaper name
                Text {
                    Layout.maximumWidth: 260
                    text: fanWin.activeEntry ? fanWin.activeEntry.name : "No wallpapers"
                    font.family: Matus.Theming.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    renderType: Text.QtRendering
                    color: "#f5f7ff"
                    elide: Text.ElideMiddle
                }

                Rectangle {
                    visible: fanWin.isActiveVideo
                    Layout.preferredHeight: 18
                    Layout.preferredWidth: liveBadgeTxt.implicitWidth + 10
                    radius: 9
                    color: Theme.accent
                    Text {
                        id: liveBadgeTxt
                        anchors.centerIn: parent
                        text: "LIVE"
                        font.family: Matus.Theming.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Medium
                        renderType: Text.QtRendering
                        color: Theme.onAccent
                    }
                }

                Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 16; color: Qt.rgba(1, 1, 1, 0.16) }

                // Switch back to Notch Carousel mode
                Rectangle {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    radius: 13
                    color: carMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "view_carousel"
                        font.family: Matus.Theming.fontFamilyIcon
                        font.pixelSize: 16
                        renderType: Text.NativeRendering
                        color: "#e6e8f0"
                    }
                    MouseArea {
                        id: carMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: fanWin.switchToCarousel()
                    }
                }

                // Close button
                Rectangle {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    radius: 13
                    color: xMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "close"
                        font.family: Matus.Theming.fontFamilyIcon
                        font.pixelSize: 16
                        renderType: Text.NativeRendering
                        color: "#e6e8f0"
                    }
                    MouseArea {
                        id: xMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: fanWin.closeOverlay()
                    }
                }
            }
        }

        // Minimal Sort Popover
        Rectangle {
            z: 210
            visible: fanWin.sortOpen
            anchors.top: topPill.bottom
            anchors.topMargin: 8
            anchors.left: topPill.left
            width: 170
            height: sortListCol.implicitHeight + 12
            radius: 12
            color: Qt.rgba(0.08, 0.085, 0.11, 0.94)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.12)

            Column {
                id: sortListCol
                anchors.fill: parent
                anchors.margins: 6
                spacing: 2
                Repeater {
                    model: [
                        { mode: "recent", label: "Most Recent" },
                        { mode: "oldest", label: "Oldest First" },
                        { mode: "name_asc", label: "Name (A–Z)" },
                        { mode: "name_desc", label: "Name (Z–A)" },
                        { mode: "shuffle", label: "Shuffle" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool sel: fanWin.sortMode === modelData.mode
                        width: sortListCol.width
                        height: 28
                        radius: 8
                        color: sel ? Qt.alpha(Theme.accent, 0.22) : (srMa.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            text: parent.modelData.label
                            font.family: Matus.Theming.fontFamily
                            font.pixelSize: 12
                            font.weight: parent.sel ? Font.Medium : Font.Normal
                            renderType: Text.QtRendering
                            color: parent.sel ? Theme.accent : "#eef0f7"
                        }
                        MouseArea {
                            id: srMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                fanWin.sortMode = parent.modelData.mode
                                fanWin.entries = fanWin.sortEntries(fanWin.entries)
                                fanWin.scrollTo(0, false)
                                fanWin.sortOpen = false
                                keyHost.forceActiveFocus()
                            }
                        }
                    }
                }
            }
        }

        // Minimal Folder Popover
        Rectangle {
            z: 210
            visible: fanWin.folderOpen
            anchors.top: topPill.bottom
            anchors.topMargin: 8
            anchors.left: topPill.left
            width: 310
            height: folderPopCol.implicitHeight + 16
            radius: 12
            color: Qt.rgba(0.08, 0.085, 0.11, 0.94)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.12)

            ColumnLayout {
                id: folderPopCol
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    radius: 8
                    color: Qt.rgba(1, 1, 1, 0.07)
                    border.width: 1
                    border.color: customFolderInput.activeFocus ? Theme.accent : Qt.rgba(1, 1, 1, 0.10)
                    TextInput {
                        id: customFolderInput
                        anchors.fill: parent
                        anchors.leftMargin: 9
                        anchors.rightMargin: 9
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        selectByMouse: true
                        font.family: Matus.Theming.fontFamily
                        font.pixelSize: 12
                        color: "#f5f7ff"
                        text: fanWin.customPathDraft
                        onTextChanged: fanWin.customPathDraft = text
                        onAccepted: {
                            const norm = fanWin.normalizeDir(text)
                            if (norm && typeof Config !== "undefined") {
                                Config.options.wallpaperSelector.activePath = norm
                                fanWin.folderOpen = false
                                fanWin.scan()
                                keyHost.forceActiveFocus()
                            }
                        }
                        Keys.onEscapePressed: {
                            fanWin.folderOpen = false
                            keyHost.forceActiveFocus()
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        radius: 8
                        color: Qt.rgba(1, 1, 1, 0.08)
                        visible: fanWin.customBrowsePath.length > 0
                        Text {
                            anchors.centerIn: parent
                            text: "Reset to theme folder"
                            font.family: Matus.Theming.fontFamily
                            font.pixelSize: 11
                            renderType: Text.QtRendering
                            color: "#eef0f7"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (typeof Config !== "undefined") Config.options.wallpaperSelector.activePath = ""
                                fanWin.customPathDraft = ""
                                fanWin.folderOpen = false
                                fanWin.scan()
                                keyHost.forceActiveFocus()
                            }
                        }
                    }
                    Rectangle {
                        Layout.preferredWidth: 74
                        Layout.preferredHeight: 28
                        radius: 8
                        color: Theme.accent
                        Text {
                            anchors.centerIn: parent
                            text: "Open"
                            font.family: Matus.Theming.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            renderType: Text.QtRendering
                            color: Theme.onAccent
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const norm = fanWin.normalizeDir(fanWin.customPathDraft)
                                if (norm && typeof Config !== "undefined") {
                                    Config.options.wallpaperSelector.activePath = norm
                                    fanWin.folderOpen = false
                                    fanWin.scan()
                                    keyHost.forceActiveFocus()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
