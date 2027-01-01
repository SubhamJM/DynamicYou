import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Shapes
import QtQuick.Shapes as TimerShapes
import Qt5Compat.GraphicalEffects
import Quickshell.Services.Notifications
import "../modules"
import "../modules" as DesktopModules
import "../modules/matusnip" as Matus
import "../modules/widgets"
import "../modules/common/widgets" as ShellWidgets
import "../" // Imports NotchConfig singleton
import qs
import qs.services
import qs.modules.irislock
import qs.modules.common as Common

import "../features/livecrop" as Crop
import "../features/wallpaper" as Wallpaper
import "../features/activities" as Activities
import "." as Surfaces

// Main Notch Panel
PanelWindow {
    id: panel
    required property var host
    required property var desktopDock
    required property var miniPlayer
    required property var rulerLoader
    readonly property var root: host

    readonly property alias altTabItem: altTab
    readonly property alias auditionItem: audition
    readonly property alias dripNotificationsItem: dripNotifications
    readonly property alias liveCropItem: liveCrop
    readonly property alias liveStatusItem: liveStatus
    readonly property alias mainDashItem: mainDash
    readonly property alias moduleLoaderItem: moduleLoader
    readonly property alias modulesContainerItem: modulesContainer
    readonly property alias notchItem: notch
    readonly property alias notchContainerItem: notchContainer
    readonly property alias notchHoverHandlerItem: notchHoverHandler
    readonly property alias pageExitItem: pageExit
    readonly property alias pageRevealItem: pageReveal
    readonly property alias settingsModalLoaderItem: settingsModalLoader

    // Measure from the straight sides of the bar, inside the rounded shoulders.
    readonly property int activityBubbleGap: 16
    // Keep the overlay surface mapped across fullscreen toggles to avoid
    // Qt 6.12 / QSG_RENDER_LOOP=threaded re-map crashes on fullscreen>>0.
    visible: true
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: -1
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell"

    Wallpaper.WallpaperAudition {
        id: audition
        onOpenRequested: entry => {
            const target = entry.key.startsWith("pixiv/") ? "pixiv" : "wallhaven"
            if (root.activeMode !== target) root.switchMode(target, true)
            Qt.callLater(() => {
                if (!locked && root.activeMode === target && root.loadedExpandedMode === target)
                    moduleLoader.item?.openAudition(entry)
            })
        }
        candidate: !root.settingsOpen && root.activeMode === root.loadedExpandedMode
            && (root.activeMode === "pixiv" || root.activeMode === "wallhaven")
            ? moduleLoader.item?.auditionEntry ?? null : null
        locked: LockConfig.locked
        dock: desktopDock
        dash: mainDash
        clocks: liveStatus.clocks
        recording: root.isScreenRecording
        topGap: root.barTopGap
        attached: root.barAttached
        surface: root.notchSurfaceColor
    }

    Item { id: emptyMaskItem; width: 0; height: 0 }

    Item {
        id: fullMaskArea
        anchors.fill: parent
    }

    Item {
        id: hoverMaskArea
        z: 0
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: Prefs.barAutoHide
            ? Math.max(560, notch.width + (root.cornerCurveRadius * 2) + 60)
            : notch.width + (root.cornerCurveRadius * 2) + 60
        height: notchContainer.y + notch.height + 40

        HoverHandler {
            id: popupHoverBuffer
            blocking: false
            enabled: Prefs.barAutoHide && !root.notchHidden && !root.settingsOpen
            onHoveredChanged: {
                if (hovered) {
                    autoCollapseTimer.stop();
                }
            }
        }
    }

    // Invisible top sensor strip for fullscreen autohide hover reveal
    Item {
        id: topHoverSensorArea
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(notch.width + (root.cornerCurveRadius * 2) + 160, 520)
        height: 4
    }

    mask: Region {
        item: {
            if (root.settingsOpen) {
                return fullMaskArea;
            }
            if (root.notesPinned || root.activeMode === "shelf" || root.activeMode === "liveCrop" || root.activeMode === "scrollShot") return notchContainer;
            // Leave the source app reachable when dragging into the phone card.
            if (root.phoneMod?.embeddedPicker) return fullMaskArea;
            if (root.phoneMod?.canSend || root.phoneMod?.pickingFiles) return notchContainer;
            if (root.wallSortMod && root.wallSortMod.browsingFolder) return notchContainer;
            if (root.activeMode !== "idle" && root.activeMode !== "hover" && root.activeMode !== "osd") {
                return fullMaskArea;
            }
            if (root.notchHidden) {
                return Prefs.barAutoHide ? topHoverSensorArea : emptyMaskItem;
            }
            if (root.activeMode === "hover") {
                return hoverMaskArea;
            }
            return Prefs.barAutoHide ? hoverMaskArea : notchContainer;
        }

        Region {
            item: (!root.notchHidden && root.isScreenRecording && recordingBubble.visible) ? recordingBubble : null
        }


        Region { item: liveStatus.enabled ? liveStatus : null }
        Region { item: dripNotifications.visible && dripNotifications.hit0.visible ? dripNotifications.hit0 : null }
        Region { item: dripNotifications.visible && dripNotifications.hit1.visible ? dripNotifications.hit1 : null }
        Region { item: dripNotifications.visible && dripNotifications.hit2.visible ? dripNotifications.hit2 : null }
        Region { item: dripNotifications.visible && dripNotifications.hitOverflow.visible ? dripNotifications.hitOverflow : null }

        Region {
            item: !root.notchHidden && !miniPlayer.isBarLeftDocked && mediaBubble.visible ? mediaBubble : null
        }
    }

    WlrLayershell.keyboardFocus: rulerLoader.active ? WlrKeyboardFocus.None
        : (root.activeMode === "liveCrop" || root.activeMode === "scrollShot") && !root.settingsOpen ? WlrKeyboardFocus.None
        : (root.notesPinned || root.activeMode === "shelf") && !root.settingsOpen ? WlrKeyboardFocus.OnDemand
        : root.phoneMod?.pickingFiles && !root.phoneMod.embeddedPicker ? WlrKeyboardFocus.None
        : root.phoneMod?.canSend && !root.phoneMod.pickingFiles ? WlrKeyboardFocus.OnDemand
        : (root.wallSortMod && root.wallSortMod.browsingFolder) ? WlrKeyboardFocus.None
        : (root.settingsOpen || (root.activeMode !== "idle" && root.activeMode !== "hover" && root.activeMode !== "compact" && root.activeMode !== "workspace_peek" && root.activeMode !== "dashboard_peek" && root.activeMode !== "osd" && (root.activeMode !== "switcher" || altTab.standalone)))
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None

    // The top edge remains a drop target even when the bar is dodging a window.
    DropArea {
        id: shelfDrop
        enabled: !root.settingsOpen && (root.isDashMode || root.activeMode === "shelf")
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.notchHidden ? topHoverSensorArea.width : notch.width
        height: root.notchHidden ? topHoverSensorArea.height : notch.height + root.barTopGap
        z: 8
        keys: ["text/uri-list"]
        onContainsDragChanged: root.shelfDragOver = containsDrag
        onEntered: drag => {
            if (!(drag.supportedActions & Qt.CopyAction)) drag.accepted = false
            else drag.accept(Qt.CopyAction)
        }
        onDropped: drop => {
            if (root.addShelfFiles(drop.urls)) drop.accept(Qt.CopyAction)
            else drop.accepted = false
        }
        Rectangle {
            readonly property bool showing: shelfDrop.containsDrag && root.activeMode !== "shelf"
            visible: opacity > 0.01
            opacity: showing ? 1 : 0
            scale: showing ? 1.0 : 0.94
            transformOrigin: Item.Center
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.barTopGap
            width: Math.max(216, dropRow.implicitWidth + 32)
            height: Math.max(34, notch.height)
            radius: height / 2
            color: Theme.accent
            border.width: 1
            border.color: Qt.alpha(Theme.onAccent, 0.25)

            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

            Row {
                id: dropRow
                anchors.centerIn: parent
                spacing: 8
                Matus.MatusIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "move_to_inbox"
                    font.pixelSize: 18
                    color: Theme.onAccent
                }
                Matus.MatusText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Drop on File Shelf"
                    size: 13
                    weight: Matus.MatusText.Weight.DemiBold
                    axes: ({ "wght": 550, "opsz": 13 })
                    color: Theme.onAccent
                }
            }
        }
    }

    // Top hover sensor disabled in fullscreen so shell disappears completely
    MouseArea {
        id: topHoverSensorMouse
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(notch.width + (root.cornerCurveRadius * 2) + 160, 520)
        height: 4
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        cursorShape: Qt.ArrowCursor
        z: 2
        enabled: Prefs.barAutoHide
        onEntered: {
            autoCollapseTimer.stop();
            root.barHoverRevealed = true;
            if (!root.arrangingIsland && root.activeMode === "idle") root.activeMode = "hover";
        }
    }

    Timer {
        id: fullscreenHideTimer
        interval: 900
        repeat: true
        // Auto-hide only ever applies to the idle/hover dash. An expanded popup
        // (launcher, wifi, calendar, ...) opened deliberately must stay until the
        // user closes it, even with a window under the bar and the mouse elsewhere.
        running: Prefs.barAutoHide && !root.arrangingIsland
            && !root.isExpanding
            && (root.barDodgingWindow || root.isWindowFullscreen || root.activeMode === "hover")
            && (root.barHoverRevealed || root.activeMode === "hover")
            && root.activeMode !== "osd"
            && !root.settingsOpen && !root.notesPinned
            && !root.wallSortMod?.browsingFolder
            && !liveStatus.hovered && !popupHoverBuffer.hovered
            && !topHoverSensorMouse.containsMouse
            && !notchHoverArea.containsMouse
            && !notchHoverHandler.hovered

        onTriggered: {
            const dragging = root.utilMod && (root.utilMod.isDraggingVolume
                || root.utilMod.isDraggingMic || root.utilMod.isDraggingBrightness
                || root.utilMod.isDraggingNightTemp || root.utilMod.isDraggingNightGamma)
                || root.musicMod?.isDraggingSeek;
            if (dragging)
                return;
            root.barHoverRevealed = false;
            root.collapseToIdle();
        }
    }

    DripNotifications {
        id: dripNotifications
        z: sideMode && !travelling ? 25 : 0
        anchorX: panel.width / 2
        anchorY: root.barTopGap
        anchorWidth: root.isDashMode ? notch.width : NotchConfig.modeDimensions.idle.width
        anchorHeight: root.activeMode === "hover" ? NotchConfig.hoverHeight : NotchConfig.idleHeight
        anchorRadius: root.isDashMode ? notch.bottomLeftRadius : Math.round(NotchConfig.modeDimensions.idle.height / 2)
        barAttached: root.barAttached
        sideMode: !root.isDashMode && root.activeMode !== "osd" && root.activeMode !== "notifications"
        anchorHidden: root.notchHidden
        sideTopY: Math.max(12, root.barTopGap)
        moduleWidth: root.targetWidth
        moduleHeight: root.targetHeight
        glass: root.compositorGlassLayerActive
        fillColor: glass
            ? Qt.rgba(root.notchSurfaceColor.r, root.notchSurfaceColor.g, root.notchSurfaceColor.b, Math.max(0.57, root.barGlassTintOpacity))
            : root.notchSurfaceColor
        suppressed: root.recognitionLocked || root.isWindowFullscreen || root.activeMode === "notifications" || root.activeMode === "scrollShot"
        onDripEnterPulse: dripSignal.play(false)
        onDripExitPulse: dripSignal.play(true)
        onOpenRequested: record => root.openNotification(record)
        onHistoryRequested: {
            if (root.activeMode !== "notifications")
                root.switchMode("notifications", true);
        }
    }

    // Click-away backdrop: collapses open popups/hover when clicking outside
    MouseArea {
        id: outsideClickCatcher
        anchors.fill: parent
        z: 0
        enabled: root.activeMode !== "idle" && root.activeMode !== "osd"
            && !(root.activeMode === "wallsort" && root.wallSortMod?.sorting)
            && !(root.wallSortMod && root.wallSortMod.browsingFolder)
            && !root.phoneMod?.pickingFiles
            && !root.notesPinned
        onClicked: {
            root.collapseToIdle();
            if (root.isWindowFullscreen) {
                root.barHoverRevealed = false;
            }
        }
    }

    Item {
        id: notchContainer
        z: 1
        anchors.horizontalCenter: parent.horizontalCenter
        width: notch.width + (root.cornerCurveRadius * 2)
        height: notch.height

        // A constant exit target avoids restarting the slide on every height change.
        y: root.notchHidden ? -50 : root.barTopGap
        opacity: root.notchHidden ? 0.0 : 1.0
        visible: opacity > 0.001

        Behavior on y {
            NumberAnimation {
                duration: root.notchHidden ? NotchConfig.animNotchExit : NotchConfig.animNotchEnter
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.notchHidden ? NotchConfig.curveAccel
                    : root.barAttached ? NotchConfig.curveMorph : NotchConfig.curveBarStretch
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: root.notchHidden ? NotchConfig.animContentExit : NotchConfig.animDashEnter
                easing.type: Easing.OutCubic
            }
        }

        focus: root.activeMode !== "idle" && root.activeMode !== "hover"
        Keys.forwardTo: root.activeMode === "switcher" ? [altTab] : (moduleLoader && moduleLoader.item) ? [moduleLoader.item] : []
        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Escape) {
                root.collapseToIdle();
                if (root.isWindowFullscreen) {
                    root.barHoverRevealed = false;
                }
                event.accepted = true;
            }
        }
        // Shared wallpaper texture loaded only when bar glass uses static wallpaper lens mode.
        FileView {
            id: barWallpaperState
            path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/active-theme/current-wallpaper.txt"
            watchChanges: Prefs.barGlassEnabled && Prefs.barGlassBehind === "wallpaper"
            printErrors: false
            onFileChanged: reload()
            onLoaded: {
                if (!Prefs.barGlassEnabled || Prefs.barGlassBehind !== "wallpaper") {
                    barWallpaper.source = "";
                    return;
                }
                const raw = barWallpaperState.text().trim();
                barWallpaper.source = raw.startsWith("/") && !/\.(webm|mp4|mkv|mov|m4v)$/i.test(raw)
                    ? "file://" + encodeURI(raw).replace(/#/g, "%23").replace(/\?/g, "%3F") : "";
            }
        }
        Connections {
            target: Prefs
            function onBarGlassBehindChanged() {
                if (Prefs.barGlassEnabled && Prefs.barGlassBehind === "wallpaper") barWallpaperState.reload();
                else barWallpaper.source = "";
            }
            function onBarGlassEnabledChanged() {
                if (Prefs.barGlassEnabled && Prefs.barGlassBehind === "wallpaper") barWallpaperState.reload();
                else barWallpaper.source = "";
            }
        }
        Image {
            id: barWallpaper
            visible: false
            asynchronous: true
            mipmap: true
            smooth: true
            cache: false
            sourceSize: Qt.size(Math.max(1, Math.round(panel.width)), Math.max(1, Math.round(panel.height)))
        }

        // One continuous falloff. Match the live radius throughout the morph.
        RectangularShadow {
            anchors.fill: barBgRect
            z: -3
            visible: NotchConfig.shadowEnabled && !root.barAttached
                && (Theme.raised || (!root.surfaceGlassActive && !root.compositorGlassLayerActive))
            radius: barBgRect.radius
            offset: Qt.vector2d(NotchConfig.shadowHorizontalOffset, NotchConfig.shadowVerticalOffset)
            blur: NotchConfig.surfaceShadowBlur
            color: Qt.alpha(NotchConfig.shadowColor, NotchConfig.shadowOpacity)
            cached: false
        }

        // One continuous surface, including the shoulders in attached mode.
        Rectangle {
            id: barBgRect
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.barAttached ? parent.width : notch.width
            height: notch.height
            z: -2
            radius: notch.bottomLeftRadius
            topLeftRadius: root.barAttached ? 0 : radius
            topRightRadius: topLeftRadius
            antialiasing: true
            color: root.surfaceGlassActive || root.barAttached ? "transparent" : root.notchSurfaceColor
            Behavior on color { ColorAnimation { duration: NotchConfig.animColor } }

            Loader {
                anchors.fill: parent
                active: root.barAttached || root.surfaceGlassActive || Theme.customFinish
                sourceComponent: DesktopModules.DockLiquidGlass {
                    radius: barBgRect.radius
                    topLeftRadius: barBgRect.topLeftRadius
                    topRightRadius: barBgRect.topRightRadius
                    solid: !root.surfaceGlassActive
                    shoulder: root.barAttached ? root.cornerCurveRadius : 0
                    compositorBacked: Prefs.barGlassBehind === "compositor"
                    screenX: notchContainer.x + barBgRect.x
                    screenY: notchContainer.y
                    screenWidth: panel.width
                    screenHeight: panel.height
                    backdrop: barWallpaper
                    tint: root.notchSurfaceColor
                    tintPercent: Math.round(root.barGlassTintOpacity * 100)
                    rimStrength: Prefs.dockGlassRim / 100
                    readable: true
                }
            }
        }

        // Continue the composited album edge outside the rectangular module clip.
        // Each side samples just one column, including the player's output sheet.
        Repeater {
            model: root.barAttached && root.loadedExpandedMode === "music"
                && moduleLoader.item && modulesContainer.visible ? 2 : 0
            delegate: ShaderEffect {
                required property int index
                readonly property real rightSide: index
                width: root.cornerCurveRadius
                height: width
                x: index ? notch.x + notch.width : notch.x - width
                opacity: modulesContainer.opacity * moduleLoader.opacity
                    * NotchConfig.revealBetween(notch.width / Math.max(1, moduleLoader.width), 0.95, 1)
                property var strip: ShaderEffectSource {
                    sourceItem: moduleLoader
                    sourceRect: Qt.rect(index ? moduleLoader.width - 1 : 0, 0, 1, root.cornerCurveRadius)
                    textureSize: Qt.size(1, root.cornerCurveRadius)
                    visible: false
                }
                fragmentShader: Qt.resolvedUrl("../shaders/MediaShoulder.frag.qsb")
            }
        }

        MouseArea {
            id: notchHoverArea
            // The shrinking panel can pass under a stationary pointer.
            // Wait for the actual bar before accepting a hover again.
            enabled: !notch.returningToBar
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            z: -1
            onEntered: {
                autoCollapseTimer.stop();
                if (root.isWindowFullscreen || Prefs.barAutoHide) root.barHoverRevealed = true;
                if (!root.arrangingIsland && root.activeMode === "idle") root.activeMode = "hover";
            }
            onExited: {
                if (root.activeMode === "hover" && !root.openedViaShortcut && !notchHoverHandler.hovered) {
                    autoCollapseTimer.restart();
                }
            }
        }

        // Notch Surface — plain Rectangle keeps glyphs razor-sharp at native DPR with zero FBO reallocations.
        Rectangle {
            id: notch
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            readonly property bool returningToBar: root.closingPanel && root.isDashMode
                && height > NotchConfig.modeDimensions.hover.height + 1
            readonly property bool directHeight: (root.activeMode === "utility" && !!root.utilMod?.resizingRows)
                || (root.activeMode === "wifi" && !!root.wifiMod?.resizingRows)
                || (root.activeMode === "hotspot" && !!moduleLoader.item?.resizingRows)
                || (root.activeMode === "bluetooth" && !!root.btMod?.resizingRows)
                || (root.activeMode === "music" && !!root.musicMod?.resizingRows)
            DesktopModules.FluidFrame {
                id: fluid
                active: Prefs.fluidMotion && (!initialLayout.running || !root.isDashMode)
                destination: Qt.vector3d(root.targetWidth, root.targetHeight, root.targetRadius)
                directHeight: notch.directHeight
                expanded: root.isExpanding
                durationMs: Theme.ms(root.isOsdMode ? 155
                    : root.activeMode === "launcher" && !launcherOpening.running ? 125
                    : root.isDashMode ? (openness > 0 ? 202 : 176)
                    : notch.isDirectSwitch || openness === 1 ? 205 : 258)
            }
            width: fluid.active ? fluid.pose.x : root.targetWidth
            height: fluid.active && !directHeight ? fluid.pose.y : root.targetHeight
            color: "transparent"
            border.width: 0
            border.color: "transparent"
            antialiasing: true
            clip: true

            // Consumes clicks on empty space inside notch so they do not fall through to click-away catcher
            MouseArea {
                anchors.fill: parent
                z: -1
            }

            // A short wave travels out from the contact point and back on return.
            Item {
                id: dripSignal
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 1
                width: Math.min(132, parent.width - 30)
                height: 7
                z: 30
                readonly property bool attached: root.isDashMode && !dripNotifications.detached
                    && !dripNotifications.suppressed && !root.notchHidden
                property real resting: attached && dripNotifications.liveCardCount > 0 ? 1 : 0
                property real phase: 1
                property bool returning: false
                visible: attached && (sweep.running || resting > 0.001)
                Behavior on resting { NumberAnimation { duration: 180 } }
                function play(exitPulse) {
                    if (!attached) return;
                    returning = exitPulse;
                    sweep.restart();
                }
                NumberAnimation {
                    id: sweep
                    target: dripSignal
                    property: "phase"
                    from: 0
                    to: 1
                    duration: dripSignal.returning ? 320 : 540
                    easing.type: Easing.InOutSine
                }
                // A single highlight travels along the island lip as
                // the liquid stretches out and springs back.
                Rectangle {
                    readonly property real t: dripSignal.returning ? 1 - dripSignal.phase : dripSignal.phase
                    readonly property real pulse: Math.sin(Math.PI * t)
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    width: 14 + 72 * pulse
                    height: 2 + pulse
                    radius: height / 2
                    color: Qt.tint(Theme.accent, Qt.rgba(1, 1, 1, 0.35 * pulse))
                    opacity: Math.max(0.45 * dripSignal.resting, pulse)
                }
            }

            radius: bottomLeftRadius
            topLeftRadius: root.barAttached ? 0 : bottomLeftRadius
            topRightRadius: topLeftRadius
            bottomLeftRadius: fluid.active ? fluid.pose.z : root.targetRadius
            bottomRightRadius: bottomLeftRadius

            // Share the shell entrance curve. Once open, only the results height
            // needs to follow fast changes in the query.
            Timer {
                id: launcherOpening
                interval: Theme.ms(265)
                running: root.activeMode === "launcher"
            }
            readonly property bool panelMotion: root.isExpanding ? root.activeMode !== "launcher"
                : root.closingPanel && root.loadedExpandedMode !== "launcher"
            readonly property bool isDirectSwitch: root.isExpanding && pageReveal.running
            readonly property bool islandMotion: root.usesIslandControls(root.closingPanel ? root.loadedExpandedMode : root.activeMode)
            readonly property int morphDuration: Theme.ms(baseMorphDuration)
            readonly property int baseMorphDuration: islandMotion ? (root.closingPanel ? 205 : isDirectSwitch ? 255 : 305)
                : (panelMotion || root.activeMode === "launcher") ? (root.closingPanel ? 215 : isDirectSwitch ? 220 : 265)
                : root.closingPanel ? NotchConfig.animNotchExit
                : root.isOsdMode ? NotchConfig.animOsdMorph
                : !root.barAttached && root.activeMode === "hover" ? NotchConfig.animBarStretch
                : !root.barAttached ? (root.isExpanding
                    ? (isDirectSwitch ? NotchConfig.animFloatingSwitch : NotchConfig.animFloatingOpen)
                    : NotchConfig.animFloatingClose)
                : isDirectSwitch ? NotchConfig.animNotchSwitch
                : root.isExpanding ? NotchConfig.popupOpenDuration(root.targetWidth, root.targetHeight)
                : NotchConfig.animNotchExit
            readonly property var morphCurve: islandMotion
                ? (root.closingPanel ? [0.34, 0, 0.23, 1, 1, 1] : [0.22, 0.04, 0.18, 1, 1, 1])
                : (panelMotion || root.activeMode === "launcher")
                ? (root.closingPanel ? [0.32, 0.08, 0.26, 1, 1, 1] : [0.27, 0.16, 0.18, 1, 1, 1])
                : root.closingPanel ? NotchConfig.curveAccel
                : !root.barAttached && root.isDashMode
                ? NotchConfig.curveBarStretch
                : !root.barAttached && root.isExpanding ? (isDirectSwitch
                    ? NotchConfig.curvePanelSwitch : NotchConfig.curvePanelOpen)
                : !root.barAttached ? NotchConfig.curveFloating
                : root.isExpanding ? NotchConfig.curveMorph : NotchConfig.curveAccel

            // Let the layer surface and glance row settle before animating resizes.
            Timer {
                id: initialLayout
                interval: NotchConfig.animDashEnter
                running: true
            }
            Behavior on width {
                enabled: !Prefs.fluidMotion && (!initialLayout.running || !root.isDashMode)
                NumberAnimation {
                    duration: notch.morphDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: notch.morphCurve
                }
            }
            Behavior on height {
                // The disclosure already animates the measured height for these panels.
                enabled: !Prefs.fluidMotion && (!initialLayout.running || !root.isDashMode) && !notch.directHeight
                NumberAnimation {
                    duration: root.activeMode === "launcher" && !launcherOpening.running ? Theme.ms(145) : notch.morphDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: notch.morphCurve
                }
            }
            Behavior on bottomLeftRadius {
                enabled: !Prefs.fluidMotion
                NumberAnimation {
                    duration: notch.morphDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: notch.morphCurve
                }
            }

            // Keep the clock and dash controls at bar height while the panel expands.
            Item {
                id: dashContainer
                property size dashSize: Qt.size(NotchConfig.modeDimensions.idle.width, NotchConfig.modeDimensions.idle.height)

                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(notch.width, dashSize.width)
                height: Math.min(notch.height, dashSize.height)
                z: 5

                Binding {
                    target: dashContainer
                    property: "dashSize"
                    value: Qt.size(root.targetWidth, root.targetHeight)
                    when: root.isDashMode && !root.notificationIsland
                    restoreMode: Binding.RestoreNone
                }

                property real dashBlend: root.isDashMode && !root.notificationIsland ? 1 : 0
                readonly property real surfaceReveal: fluid.active && (root.isDashMode || root.isExpanding)
                    ? 1 - NotchConfig.revealBetween(fluid.openness, 0.015, 0.26)
                    : !root.isDashMode ? 1
                    : notch.panelMotion ? 1 - NotchConfig.revealBetween(modulesContainer.expansion, 0.01, 0.27)
                    : Math.min(NotchConfig.revealBetween(root.targetHeight / Math.max(1, notch.height), 0.14, 0.85),
                        NotchConfig.revealBetween(root.targetWidth / Math.max(1, notch.width), 0.35, 0.90))
                opacity: dashBlend * surfaceReveal * (!fluid.active && notch.islandMotion && root.isExpanding
                    ? 1 - NotchConfig.revealBetween(modulesContainer.expansion, 0, 0.22) : 1)
                visible: opacity > 0.01
                Behavior on dashBlend {
                    NumberAnimation {
                        duration: root.notificationIsland ? 85 : root.isDashMode ? NotchConfig.animDashEnter
                            : root.barAttached ? NotchConfig.animDashExit : 85
                        easing.type: Easing.OutCubic
                    }
                }

                // The resting bar must be present on the first interactive frame.
                DesktopModules.MainDash {
                    id: mainDash
                    anchors.fill: parent
                    settingsOpen: root.settingsOpen
                    onSettingsRequested: {
                        root.collapseToIdle();
                        root.settingsOpen = !root.settingsOpen;
                    }
                }
            }

            // Lay out the panel at its destination size and let the surface reveal it.
            Item {
                id: modulesContainer
                property size layoutSize: Qt.size(0, 0)
                readonly property bool fullBleed: ["liveCrop", "more", "developer", "recognize", "mixer", "ambient", "phone", "switcher", "music", "battery", "launcher", "theme", "wallpaper", "wallsort", "utility", "powermenu", "calendar", "activities", "anime", "deviceHub", "clipboard", "shelf", "translate", "imageText", "recorder"].includes(root.loadedExpandedMode)
                readonly property int inset: fullBleed ? 0 : ["wifi", "hotspot", "bluetooth"].includes(root.loadedExpandedMode) ? 14 : 12
                readonly property real expansion: Math.max(0, Math.min(1,
                    (notch.height - NotchConfig.modeDimensions.idle.height)
                    / Math.max(1, layoutSize.height - NotchConfig.modeDimensions.idle.height)))
                readonly property real revealProgress: fluid.active
                    ? NotchConfig.revealBetween(fluid.openness, 0.10, 0.72)
                    : root.loadedExpandedMode === "launcher" ? 1
                    // Fade out before the shrinking panel crops its controls.
                    : notch.islandMotion ? Math.min(
                        NotchConfig.revealBetween(expansion, root.closingPanel ? 0.66 : 0.32, 0.97),
                        NotchConfig.revealBetween(notch.width / Math.max(1, layoutSize.width), 0.72, 0.98))
                    : notch.panelMotion
                    ? Math.min(NotchConfig.revealBetween(expansion, 0.12, 0.84),
                        NotchConfig.revealBetween(notch.width / Math.max(1, layoutSize.width), 0.68, 0.99))
                    : root.barAttached
                    ? NotchConfig.popupReveal(root.loadedExpandedMode,
                        layoutSize.width, layoutSize.height, inset, notch.width, notch.height)
                    : !root.isExpanding ? Math.min(
                        NotchConfig.revealBetween(notch.width / Math.max(1, layoutSize.width), 0.42, 0.86),
                        NotchConfig.revealBetween(notch.height / Math.max(1, layoutSize.height), 0.20, 0.78))
                    : Math.min(NotchConfig.revealBetween(notch.width / Math.max(1, layoutSize.width), 0.44, 0.90),
                        NotchConfig.revealBetween(notch.height / Math.max(1, layoutSize.height), 0.22, 0.84))
                property real contentBlend: root.isExpanding ? 1 : 0
                property real pageBlend: 1
                property real exitProgress: 0
                property int exitDirection: 0
                property string pendingPage: ""
                property int entryDirection: 0

                NumberAnimation {
                    id: pageExit
                    target: modulesContainer
                    property: "exitProgress"
                    to: 1
                    duration: fluid.active ? 60 : 80
                    easing.type: Easing.InQuad
                    onFinished: {
                        const next = modulesContainer.pendingPage;
                        const dir = root._pendingNavDir;
                        const fromShortcut = root._pendingFromShortcut;
                        modulesContainer.pendingPage = "";
                        modulesContainer.exitProgress = 0;
                        modulesContainer.exitDirection = 0;
                        if (next) root.commitMode(next, fromShortcut, dir);
                    }
                }

                function transitionToNextPage() {
                    const switching = root.loadedExpandedMode !== "" && contentBlend > 0.1;
                    pageReveal.stop();
                    entryDirection = switching ? root.navDirection : 0;
                    pageBlend = switching ? 0 : 1;
                    if (switching) pageReveal.start();
                }

                anchors.top: parent.top
                anchors.topMargin: inset
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(0, layoutSize.width - 2 * inset)
                height: Math.max(0, layoutSize.height - 2 * inset)
                z: 2

                Binding {
                    target: modulesContainer
                    property: "layoutSize"
                    value: Qt.size(root.targetWidth, root.targetHeight)
                    when: root.isExpanding
                    restoreMode: Binding.RestoreNone
                }

                readonly property real surfaceOpacity: fluid.active
                    ? Math.min(revealProgress, contentBlend)
                    : (notch.panelMotion ? 1 : contentBlend) * revealProgress
                opacity: surfaceOpacity * pageBlend * (1 - exitProgress)
                visible: opacity > 0.001
                enabled: root.isExpanding

                Behavior on contentBlend {
                    NumberAnimation {
                        duration: fluid.active ? (root.isExpanding ? 155 : 115)
                            : root.loadedExpandedMode === "launcher" ? Matus.MatusMotion.durationFastEffects
                            : root.isExpanding ? NotchConfig.animContentEnter : NotchConfig.animContentExit
                        easing.type: root.loadedExpandedMode === "launcher" ? Easing.BezierSpline : Easing.OutCubic
                        easing.bezierCurve: Matus.MatusMotion.curveFastEffects
                    }
                }

                NumberAnimation {
                    id: pageReveal
                    target: modulesContainer
                    property: "pageBlend"
                    to: 1
                    duration: fluid.active ? 165 : NotchConfig.animContentSwitch
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.barAttached ? NotchConfig.curveMorph : NotchConfig.curvePanelSwitch
                }

                Crop.LiveCrop {
                    id: liveCrop
                    anchors.fill: parent
                    visible: root.loadedExpandedMode === "liveCrop"
                    expanded: root.activeMode === "liveCrop"
                    locked: LockConfig.locked
                    canSelect: root.isDashMode && !root.settingsOpen && !root.isScreenshotIslandActive
                    onRequested: root.switchMode("liveCrop", true)
                    onDismissed: root.collapseToIdle()
                }
                Surfaces.WindowSwitcher {
                    id: altTab
                    anchors.fill: parent
                    dock: desktopDock
                    expanded: root.activeMode === "switcher"
                    onRequested: root.switchMode("switcher", true)
                    onDismissed: root.collapseToIdle()
                }
                Loader {
                    id: moduleLoader
                    anchors.fill: parent
                    // Keep the hinge on the top edge of the island during panel changes.
                    transformOrigin: Item.Top
                    // Native text stays at its final raster size while the frame opens.
                    scale: fluid.active ? 1
                        : notch.islandMotion ? 1 : 1 - 0.023 * (1 - modulesContainer.pageBlend) - 0.014 * modulesContainer.exitProgress
                    transform: Translate {
                        x: (fluid.active ? 10 : notch.islandMotion ? 0 : 18) * modulesContainer.entryDirection * (1 - modulesContainer.pageBlend)
                            - (fluid.active ? 6 : notch.islandMotion ? 0 : 10) * modulesContainer.exitDirection * modulesContainer.exitProgress
                        y: fluid.active ? 0
                            : notch.islandMotion ? 0 : modulesContainer.entryDirection ? 0 : 7 * (1 - modulesContainer.pageBlend)
                            + (notch.panelMotion ? 0 : 6 * (1 - modulesContainer.revealProgress))
                    }
                    asynchronous: false
                    source: root.getModuleSource(root.loadedExpandedMode)
                    onStatusChanged: {
                        if (status === Loader.Error && root.activeMode === root.loadedExpandedMode)
                            root.collapseToIdle();
                    }
                    onLoaded: {
                        if (!item) return;
                        if (root.loadedExpandedMode === "launcher") {
                            item.availableWidth = Qt.binding(() => notch.width);
                            if (!root.desktopEntriesIndexed) root.syncDesktopEntries();
                            if (typeof item.onOpened === "function") item.onOpened();
                            if (root.pendingSearchQuery !== "") {
                                item.processSearch(root.pendingSearchQuery);
                                root.pendingSearchQuery = "";
                            }
                        } else if (root.loadedExpandedMode === "theme") {
                            item.notch = root;
                        } else if (root.loadedExpandedMode === "translate") {
                            item.closeRequested.connect(() => root.navigateBack());
                            item.selectRequested.connect(() => root.collapseToIdle());
                            item.imageTextRequested.connect(() => root.switchMode("imageText", false));
                        } else if (root.loadedExpandedMode === "imageText") {
                            item.backRequested.connect(() => root.navigateBack());
                            item.selectRequested.connect(() => root.collapseToIdle());
                            item.translateRequested.connect(text => root.openExtractedTranslation(text));
                            if (typeof item.openTranslateRequested !== "undefined")
                                item.openTranslateRequested.connect(() => root.switchMode("translate", false));
                        } else if (root.loadedExpandedMode === "wifi" || root.loadedExpandedMode === "bluetooth") {
                            if (typeof item.refreshStatus === "function") item.refreshStatus();
                        } else if (root.loadedExpandedMode === "utility") {
                            if (root.requestedUtilitySection !== "") item.activeSection = root.requestedUtilitySection;
                            item.quickDetail = root.requestedDetail;
                            root.requestedDetail = "";
                        } else if (root.loadedExpandedMode === "music") {
                            if (item.detachRequested) {
                                item.detachRequested.connect(bus => {
                                    miniPlayer.detach(bus);
                                    if (root.activeMode === "music") root.collapseToIdle();
                                });
                            }
                            if (root.requestedMusicPanel !== "" && typeof item.togglePanel === "function") {
                                item.togglePanel(root.requestedMusicPanel);
                                root.requestedMusicPanel = "";
                            }
                        } else if (root.loadedExpandedMode === "calendar") {
                            if (root.requestedClockTab !== "" && typeof item.showTab === "function") {
                                item.showTab(root.requestedClockTab);
                                root.requestedClockTab = "";
                            }
                        }
                        root.regainFocus();
                    }
                }
            }

            // 3. Dedicated OSD HUD Layer
            Item {
                id: osdContainer
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.topMargin: 4
                anchors.bottomMargin: 4
                z: 10

                opacity: root.activeMode === "osd" ? 1.0 : 0.0
                visible: opacity > 0.001
                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutQuad } }

                Loader {
                    id: osdLoader
                    anchors.fill: parent
                    active: root.activeMode === "osd"
                    source: (root.activeMode === "osd") ? Qt.resolvedUrl("Osd.qml") : ""
                }
            }

            Timer {
                id: autoCollapseTimer
                interval: NotchConfig.timerAutoCollapse
                repeat: false
                onTriggered: {
                    if (!Prefs.barAutoHide && root.activeMode === "hover" && !root.openedViaShortcut && !liveStatus.hovered && !popupHoverBuffer.hovered && !notchHoverHandler.hovered && !notchHoverArea.containsMouse) {
                        root.collapseToIdle();
                    }
                }
            }

            HoverHandler {
                id: notchHoverHandler
                enabled: root.activeMode !== "osd" && !notch.returningToBar
                cursorShape: Qt.ArrowCursor
                onHoveredChanged: {
                    if (hovered) {
                        autoCollapseTimer.stop();
                        root.isWorkspacePeeking = false;
                        if (root.isWindowFullscreen || Prefs.barAutoHide) root.barHoverRevealed = true;
                        if (!root.arrangingIsland && root.activeMode === "idle") root.activeMode = "hover";
                    } else {
                        if (root.activeMode === "hover" && !root.openedViaShortcut && !notchHoverArea.containsMouse) {
                            autoCollapseTimer.restart();
                        }
                    }
                }
            }
        }
    }

    Loader {
        active: Prefs.wingEnabled && !root.notchHidden
        anchors.fill: parent
        sourceComponent: Item {
            id: wings
            readonly property var audio: root.dashMod?.cavaViz
            readonly property real barLeft: notchContainer.x + notch.x
            readonly property real barRight: barLeft + notch.width
            readonly property real leftClearance: (miniPlayer.isBarLeftDocked && miniPlayer.barVisible)
                ? miniPlayer.barLeftWidth + panel.activityBubbleGap
                : (mediaBubble.visible ? mediaBubble.width + panel.activityBubbleGap : 0)
            readonly property real rightClearance: Math.max(
                liveStatus.enabled ? liveStatus.width + panel.activityBubbleGap : 0,
                floatingRightBubbles.visible && floatingRightBubbles.width > 0 ? floatingRightBubbles.width + panel.activityBubbleGap : 0)
            readonly property bool bounded: Prefs.wingSpan === "bounded"
            readonly property real margin: bounded ? 8 : 24
            component Wing: PillSpectrum {
                required property bool leftSide
                readonly property real gap: Prefs.wingSpan === "bleed" ? -Math.min(28, notch.width / 2)
                    : (leftSide ? wings.leftClearance : wings.rightClearance) + Prefs.wingGap
                readonly property real availableWidth: (leftSide ? wings.barLeft : wings.width - wings.barRight) - gap - wings.margin
                width: Math.max(0, wings.bounded ? Math.min(Prefs.wingLength, availableWidth) : availableWidth)
                x: leftSide ? wings.barLeft - gap - width : wings.barRight + gap
                y: root.barTopGap - (["bars", "hybrid"].includes(Prefs.wingStyle) ? 8 : 0)
                height: NotchConfig.modeDimensions.idle.height
                active: width > 4 && !!wings.audio?.audioSignalActive
                points: wings.audio?.points ?? []
                normalizationCeiling: wings.audio?.normalizationCeiling ?? 100
                reverseFrequency: leftSide
                visualizerType: ["bars", "mirror"].includes(Prefs.wingStyle) ? "bars" : "wave"
                waveMode: Prefs.wingStyle === "hybrid" ? "fill" : Prefs.wingStyle
                barsOrigin: ["mirror", "ribbon"].includes(Prefs.wingStyle) ? "mirror" : "bottom"
                edgeInset: 6
                edgeSoftness: 0.36
                spectrumColors: Theme.wingColors(leftSide)
                smoothing: Prefs.wingSmoothing
                pixelsPerBar: Prefs.wingDensity
                spectrumColor: Theme.accent
                spectrumOpacity: Prefs.wingOpacity / 100
                fillRatio: Prefs.wingHeight / 100
                startOpacity: leftSide ? 1 - Prefs.wingFade / 100 : 1
                endOpacity: leftSide ? 1 : 1 - Prefs.wingFade / 100
                startTaper: leftSide ? Math.min(width / 2, 66) : 0
                endTaper: leftSide ? 0 : Math.min(width / 2, 66)
                threadedRendering: true
            }
            Wing { id: leftSpectrum; leftSide: true }
            Wing { id: rightSpectrum; leftSide: false }
            Repeater {
                model: [leftSpectrum, rightSpectrum]
                Rectangle {
                    required property var modelData
                    x: modelData.x + modelData.edgeInset
                    y: modelData.y + (modelData.barsOrigin === "mirror" ? modelData.height / 2 : modelData.height - 1)
                    width: Math.max(0, modelData.width - 2 * modelData.edgeInset)
                    height: 1
                    color: modelData.spectrumColors[0] ?? Theme.accent
                    opacity: !modelData.active && Prefs.wingRest === "line" ? modelData.spectrumOpacity : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.ms(180) } }
                }
            }
        }
    }

    Activities.ActivityStatus {
        id: liveStatus
        onPhoneReceived: receipt => root.showPhoneReceipt(receipt)
        z: 3
        x: notchContainer.x + notch.x + notch.width + panel.activityBubbleGap
        y: root.barTopGap + (NotchConfig.modeDimensions.idle.height - height) / 2
        shown: root.isDashMode && !root.notchHidden && !root.notificationIsland && !root.dashMod?.isIslandActive
        onHoveredChanged: {
            if (hovered) autoCollapseTimer.stop()
            else if (root.activeMode === "hover") autoCollapseTimer.restart()
        }
        notices: root.liveNotices ?? []
        stopwatchActive: Chrono.swActive || TimerService.stopwatchRunning || TimerService.stopwatchTime > 0
        stopwatchRunning: Chrono.swActive ? Chrono.swRunning : TimerService.stopwatchRunning
        stopwatchTime: Chrono.swActive ? Chrono.clock(Chrono.swElapsed, false)
            : Chrono.clock(TimerService.stopwatchTime * 10, false)
        readonly property var countdown: TimerService.countdowns.find(c => !c.notified) ?? null
        legacyTimer: !!countdown || TimerService.pomodoroRunning
        legacyTime: Chrono.countdown((countdown ? TimerService.countdownSecondsLeft(countdown)
            : TimerService.pomodoroSecondsLeft) * 1000)
    }


    // Inir-style Floating Activity Island Bubbles (Detached stadium pills floating next to the notch bar)
    Row {
        id: floatingRightBubbles
        z: 2
        x: notchContainer.x + notch.x + notch.width + panel.activityBubbleGap
        anchors.top: parent.top
        anchors.topMargin: root.notchHidden ? -50 : root.barAttached ? 4 : root.barTopGap + (NotchConfig.idleHeight - recordingBubble.bubbleHeight) / 2
        spacing: 6
        opacity: root.notchHidden || liveStatus.grouped ? 0.0 : 1.0
        visible: opacity > 0.001

        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        Behavior on anchors.topMargin {
            NumberAnimation {
                duration: root.notchHidden ? NotchConfig.animNotchExit : NotchConfig.animNotchEnter
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.notchHidden ? NotchConfig.curveAccel
                    : root.barAttached ? NotchConfig.curveMorph : NotchConfig.curveBarStretch
            }
        }

        // 1. Screen Recording Floating Bubble
        Item {
            id: recordingBubble
            readonly property int bubbleHeight: 30
            readonly property int bubbleRadius: 15

            visible: opacity > 0.001
            opacity: root.isScreenRecording ? 1.0 : 0.0
            scale: root.isScreenRecording ? 1.0 : 0.75
            transformOrigin: Item.Center

            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }

            width: root.isScreenRecording ? ((recBubbleLoader.item ? recBubbleLoader.item.contentWidth : 64) + 24) : 0
            height: bubbleHeight
            clip: true

            Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            Loader {
                id: recBubbleLoader
                anchors.fill: parent
                active: recordingBubble.visible
                sourceComponent: Item {
                    anchors.fill: parent
                    readonly property real contentWidth: recContentRow.implicitWidth

                    Rectangle {
                        id: recSilhouette
                        anchors.fill: parent
                        radius: recordingBubble.bubbleRadius
                        color: root.notchSurfaceColor
                        visible: false
                    }

                    MultiEffect {
                        anchors.fill: recSilhouette
                        source: recSilhouette
                        z: -1
                        shadowEnabled: NotchConfig.shadowEnabled
                        shadowColor: NotchConfig.shadowColor
                        shadowOpacity: 0.4
                        shadowBlur: 10
                        shadowVerticalOffset: 2
                    }

                    Rectangle {
                        id: recBg
                        anchors.fill: parent
                        radius: recordingBubble.bubbleRadius
                        color: root.notchSurfaceColor
                        border.width: 1
                        border.color: Qt.rgba(255, 255, 255, 0.12)

                        Rectangle {
                            anchors.fill: parent
                            radius: parent.radius
                            color: recMouse.containsMouse
                                ? (recMouse.pressed ? Qt.rgba(255, 84, 73, 0.22) : Qt.rgba(255, 84, 73, 0.14))
                                : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }
                    }

                    Row {
                        id: recContentRow
                        anchors.centerIn: parent
                        spacing: 6

                        Rectangle {
                            width: 8
                            height: 8
                            radius: 4
                            color: root.isScreenRecordingPaused
                                ? (Theme.colors.warning || "#fbbf24")
                                : (Theme.colors.error || "#ff5449")
                            anchors.verticalCenter: parent.verticalCenter

                            SequentialAnimation on opacity {
                                running: root.isScreenRecording && !root.isScreenRecordingPaused
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.25; duration: 600; easing.type: Easing.InOutQuad }
                                NumberAnimation { to: 1.0; duration: 600; easing.type: Easing.InOutQuad }
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.formatRecTime(root.screenRecordSeconds)
                            color: root.isScreenRecordingPaused
                                ? (Theme.colors.warning || "#fbbf24")
                                : (Theme.colors.error || "#ff5449")
                            font.family: "Google Sans Flex"
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            font.features: ({ "tnum": 1 })
                            renderType: Text.NativeRendering
                        }
                    }

                    MouseArea {
                        id: recMouse
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        hoverEnabled: true
                        onClicked: {
                            root.switchMode("recorder", true);
                        }
                    }
                }
            }
        }

    }

    // Inir-style Media Disc Bubble (circular album art + playback progress ring, left of the bar)
    Item {
        id: mediaBubble
        readonly property bool mediaActive: typeof MprisController !== "undefined" && !!MprisController.activePlayer
        readonly property string rawArtSource: {
            if (!mediaActive) return "";
            const ctrlUrl = MprisController.artUrl ? String(MprisController.artUrl) : "";
            if (ctrlUrl !== "") return ctrlUrl;
            return MprisController.rawArtUrlFor(MprisController.activePlayer);
        }
        readonly property string artSource: mediaActive ? CoverArt.source(rawArtSource) : ""
        readonly property string quantizerSource: artSource
        property color extractedArtColor: (typeof Theme !== "undefined") ? Theme.accent : "#25b4e5"
        readonly property color ringColor: mediaActive && quantizerSource !== "" ? extractedArtColor : ((typeof Theme !== "undefined") ? Theme.accent : "#25b4e5")
        property real trackProgress: 0

        onRawArtSourceChanged: {
            if (rawArtSource === "") extractedArtColor = (typeof Theme !== "undefined") ? Theme.accent : "#25b4e5";
        }

        ColorQuantizer {
            id: bubbleQuantizer
            source: mediaBubble.quantizerSource
            depth: 3
            rescaleSize: 48
            onColorsChanged: {
                if (!colors || colors.length === 0) return;
                let best = null;
                let bestScore = -1;
                for (let i = 0; i < colors.length; i++) {
                    const c = colors[i];
                    const score = Math.max(0, c.hslSaturation) * (1 - Math.abs(c.hslLightness - 0.5));
                    if (score > bestScore) { bestScore = score; best = c; }
                }
                if (best && best.hslSaturation >= 0.14 && best.hslHue >= 0) {
                    const extracted = Qt.hsla(best.hslHue, Math.max(0.55, best.hslSaturation),
                        Math.max(0.60, Math.min(0.76, best.hslLightness + 0.18)), 1);
                    mediaBubble.extractedArtColor = extracted;
                    if (typeof Theme !== "undefined") Theme.setMediaAccent(extracted.toString());
                } else if (colors[0]) {
                    const mono = colors[0];
                    mediaBubble.extractedArtColor = Qt.hsla(0, 0, Math.max(0.68, Math.min(0.86, mono.hslLightness + 0.25)), 1);
                }
            }
        }

        Timer {
            interval: 1000
            running: mediaBubble.mediaActive && mediaBubble.visible
            repeat: true
            triggeredOnStart: true
            onTriggered: mediaBubble.trackProgress = (MprisController.trackProgressOf(MprisController.activePlayer) ?? 0)
        }

        z: 4
        x: notchContainer.x + notch.x - width - panel.activityBubbleGap
        anchors.top: parent.top
        anchors.topMargin: root.notchHidden ? -50 : root.barTopGap + (NotchConfig.idleHeight - height) / 2
        width: 32
        height: 32

        Behavior on anchors.topMargin {
            NumberAnimation {
                duration: root.notchHidden ? NotchConfig.animNotchExit : NotchConfig.animNotchEnter
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.notchHidden ? NotchConfig.curveAccel
                    : root.barAttached ? NotchConfig.curveMorph : NotchConfig.curveBarStretch
            }
        }

        visible: opacity > 0.001
        opacity: mediaActive && !miniPlayer.isBarLeftDocked && root.isDashMode && !root.notchHidden
            && (!notch.panelMotion || modulesContainer.expansion < 0.18) ? 1.0 : 0.0
        scale: mediaActive && !miniPlayer.isBarLeftDocked ? 1.0 : 0.75
        transformOrigin: Item.Center

        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
        // A one-second tick usually moves the tiny ring less than a pixel.
        // Interpolate visible jumps such as seeks and track changes.
        Behavior on trackProgress {
            enabled: mediaBubble.visible && Math.abs(targetValue - mediaBubble.trackProgress) > 0.012
            NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
        }

        Loader {
            id: mediaBubbleLoader
            anchors.fill: parent
            active: mediaBubble.visible
            sourceComponent: Item {
                anchors.fill: parent

                Rectangle {
                    id: mediaSilhouette
                    anchors.fill: parent
                    radius: 16
                    color: root.notchSurfaceColor
                    visible: false
                }

                MultiEffect {
                    anchors.fill: mediaSilhouette
                    source: mediaSilhouette
                    z: -1
                    shadowEnabled: NotchConfig.shadowEnabled
                    shadowColor: NotchConfig.shadowColor
                    shadowOpacity: 0.4
                    shadowBlur: 10
                    shadowVerticalOffset: 2
                }

                ClippingRectangle {
                    id: mediaDisc
                    anchors.centerIn: parent
                    width: 27
                    height: 27
                    radius: 13.5
                    color: root.notchSurfaceColor
                    border.width: 1
                    border.color: Qt.rgba(255, 255, 255, 0.12)

                    scale: mediaHover.containsMouse ? (mediaHover.pressed ? 0.92 : 1.06) : 1.0
                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                    Image {
                        id: discArt
                        anchors.fill: parent
                        anchors.margins: 1
                        source: mediaBubble.artSource
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        sourceSize: Qt.size(64, 64)
                        visible: status === Image.Ready
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: discArt.status !== Image.Ready
                        text: "music_note"
                        iconSize: 14
                        color: (typeof Theme !== "undefined" && Theme.colors && Theme.colors.text_primary) ? Theme.colors.text_primary : "#ffffff"
                    }

                    Shape {
                        z: 2
                        x: -2.5
                        y: -2.5
                        width: 32
                        height: 32
                        preferredRendererType: Shape.CurveRenderer

                        ShapePath {
                            strokeColor: Qt.rgba(255, 255, 255, 0.22)
                            strokeWidth: 2
                            capStyle: ShapePath.RoundCap
                            fillColor: "transparent"

                            PathAngleArc {
                                centerX: 16
                                centerY: 16
                                radiusX: 14.5
                                radiusY: 14.5
                                startAngle: 0
                                sweepAngle: 360
                            }
                        }
                    }

                    Shape {
                        z: 2
                        visible: mediaBubble.trackProgress > 0.001
                        x: -2.5
                        y: -2.5
                        width: 32
                        height: 32
                        preferredRendererType: Shape.CurveRenderer

                        ShapePath {
                            strokeColor: mediaBubble.ringColor
                            strokeWidth: 2
                            capStyle: ShapePath.RoundCap
                            fillColor: "transparent"

                            Behavior on strokeColor {
                                ColorAnimation { duration: 280 }
                            }

                            PathAngleArc {
                                centerX: 16
                                centerY: 16
                                radiusX: 14.5
                                radiusY: 14.5
                                startAngle: -90
                                sweepAngle: Math.min(1, Math.max(0, mediaBubble.trackProgress)) * 360
                            }
                        }
                    }
                }

                MouseArea {
                    id: mediaHover
                    anchors.fill: parent
                    anchors.margins: -8
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    onEntered: {
                        autoCollapseTimer.stop();
                    }
                    onClicked: (mouse) => {
                        mouse.accepted = true;
                        Qt.callLater(() => root.switchMode("music", true));
                    }
                }
            }
        }
    }

    // Expressive Settings Modal Window (The Goat Architecture)
    Rectangle {
        id: settingsBackdrop
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.65)
        opacity: root.settingsOpen ? 1.0 : 0.0
        visible: opacity > 0.001
        z: 99

        Behavior on opacity {
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.settingsOpen = false
        }

        Loader {
            id: settingsModalLoader
            active: root.settingsOpen
            asynchronous: true
            anchors.centerIn: parent
            width: Math.min(panel.width - 48, 1040)
            height: Math.min(panel.height - 64, 680)
            scale: root.settingsOpen ? 1.0 : 0.95
            opacity: root.settingsOpen ? 1.0 : 0.0

            Behavior on scale {
                NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1, 0.3, 1, 1, 1] }
            }
            Behavior on opacity {
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }

            source: root.settingsOpen ? root.featureSource(root.initialSettingsPage === "appearance" ? "appearance" : "settings") : ""
            onLoaded: {
                if (item) {
                    item.activePageId = root.initialSettingsPage;
                    if (typeof item.closeRequested !== "undefined") {
                        item.closeRequested.connect(() => { root.settingsOpen = false; });
                    }
                }
            }
        }
    }
}
