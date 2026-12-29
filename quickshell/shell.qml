//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1
//@ pragma DefaultEnv __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json
//@ pragma DefaultEnv QS_DROP_EXPENSIVE_FONTS=1
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
//@ pragma DefaultEnv QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
//@ pragma Env QSG_DISTANCEFIELD_ANTIALIASING=gray
//@ pragma DefaultEnv MALLOC_ARENA_MAX=2
//@ pragma DefaultEnv MALLOC_TRIM_THRESHOLD_=131072
//@ pragma DefaultEnv MALLOC_MMAP_THRESHOLD_=131072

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
import "./modules"
import "./modules" as DesktopModules
import "./modules/matusnip" as Matus
import "./modules/widgets"
import "./modules/common/widgets" as ShellWidgets
import "./" // Imports NotchConfig singleton
import qs
import qs.services
import qs.modules.irislock
import qs.modules.common as Common

ShellRoot {
    id: root

    ScreenSnip { id: screenSnip; barGap: root.barTopGap }
    readonly property var scrollShotScreen: panel.screen

    GlobalShortcut {
        name: "scrollingScreenshot"
        onPressed: {
            if (root.settingsOpen || LockConfig.locked || screenSnip.busy || liveInk.active) return
            if (root.activeMode === "scrollShot") moduleLoader.item?.send("add")
            else root.switchMode("scrollShot", true)
        }
    }

    // Live ink has no capture file or exporter. Destroy its canvas on exit.
    Loader {
        id: liveInk
        active: false
        property var output: null
        property int currentMode: 2
        readonly property bool isOpen: active
        readonly property bool closing: false
        sourceComponent: Matus.AreaPickerOverlay {
            screen: liveInk.output
            host: liveInk
            liveDrawing: true
            barGap: root.barTopGap
            windowNamespace: "dynamic-you-snip"
            onCancelled: liveInk.active = false
        }
    }

    function toggleAnnotation() {
        if (liveInk.active) {
            liveInk.active = false;
            return "CLOSED";
        }
        if (screenSnip.busy) return "BUSY";
        root.collapseToIdle();
        liveInk.output = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0];
        liveInk.active = true;
        return "OPEN";
    }

    property bool radialWallOpen: false
    property bool radialWallKeepAlive: false

    function openRadialWallpaper() {
        root.collapseToIdle();
        root.radialWallKeepAlive = true;
        root.radialWallOpen = true;
        Qt.callLater(() => {
            if (radialWallLoader.item) radialWallLoader.item.open = true;
        });
    }

    function toggleRadialWallpaper() {
        if (root.radialWallOpen && radialWallLoader.item) {
            radialWallLoader.item.closeOverlay();
        } else {
            root.openRadialWallpaper();
        }
    }

    function closeRadialWallpaperImmediate() {
        root.radialWallOpen = false;
        if (radialWallLoader.item) {
            radialWallLoader.item.open = false;
        }
        root.radialWallKeepAlive = false;
    }

    Binding {
        target: ShellTranslator
        property: "panelOpen"
        value: root.activeMode === "translate" || root.activeMode === "imageText" || ImageText.regionActive
    }
    Binding { target: ShellTranslator; property: "locked"; value: LockConfig.locked }
    Binding { target: ImageText; property: "locked"; value: LockConfig.locked }

    QtObject {
        id: imageTextPicker
        readonly property bool isOpen: ImageText.phase === "selecting" && !LockConfig.locked
        readonly property bool closing: false
        property int currentMode: 0
    }

    Variants {
        model: imageTextPicker.isOpen ? Quickshell.screens : []
        Matus.AreaPickerOverlay {
            id: ocrOverlay
            required property var modelData
            screen: modelData
            host: imageTextPicker
            regionOnly: true
            windowNamespace: "dynamic-you-image-text-picker"
            onCancelled: ImageText.cancelPicker()
            onConfirmed: (_screen, _monitor, _cropX, _cropY, width, height, x, y) => {
                const scale = ocrOverlay.monitorScale || 1;
                ImageText.captureRegion(x, y, Math.round(width / scale), Math.round(height / scale));
            }
        }
    }

    function openExtractedTranslation(text: string) {
        ImageText.showCard = false;
        if (text && text.length > 0) {
            ShellTranslator.manual.clear();
            ShellTranslator.draft = text;
        }
        if (root.activeMode !== "translate")
            root.switchMode("translate", true);
    }

    ImageTextCard {
        id: imageTextCard
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null
        visible: ImageText.showCard && !ImageText.busy && !LockConfig.locked
            && root.activeMode !== "imageText" && root.activeMode !== "translate"
        onSelectRequested: if (!root.isDashMode) root.collapseToIdle()
        onTranslateRequested: text => root.openExtractedTranslation(text)
    }

    HighlightTranslationCard {
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null
        margins.bottom: imageTextCard.visible ? 28 + imageTextCard.implicitHeight : 18
        onOpenRequested: root.switchMode("translate", true)
    }

    IpcHandler {
        target: "translate"
        function open(): void {
            if (!ShellTranslator.locked && root.activeMode !== "translate")
                root.switchMode("translate", true);
        }
        function toggleHighlights(): bool {
            if (ShellTranslator.watching) {
                ShellTranslator.stopWatching();
                return false;
            }
            const started = ShellTranslator.startWatching();
            if (started && root.activeMode === "translate")
                root.collapseToIdle();
            return started;
        }
        function stop(): void { ShellTranslator.stopWatching(); }
    }

    readonly property alias hotspot: hotspotController
    readonly property alias notepadStore: notesData
    property var externalNoteDraft: null // Keep unsaved work through panel unloads only.
    readonly property bool hotspotPanelOpen: activeMode === "hotspot"
    readonly property bool notesPinned: activeMode === "notes" && (notesMod?.isPinned ?? false)

    NotepadStore { id: notesData }

    HotspotController {
        id: hotspotController
        monitoring: root.hotspotPanelOpen || root.activeMode === "utility" || root.activeMode === "tooldeck"
        onOperationFailedChanged: {
            if (operationFailed && !root.hotspotPanelOpen)
                Quickshell.execDetached(["notify-send", "Hotspot", feedback]);
        }
    }

    property string activeMode: "idle"
    property bool arrangingIsland: false
    function arrangeIsland() {
        root.collapseToIdle();
        root.barHoverRevealed = true;
        root.arrangingIsland = true;
        arrangeTimeout.restart();
    }
    Timer {
        id: arrangeTimeout
        interval: 20000
        onTriggered: root.arrangingIsland = false
    }
    property bool settingsOpen: false
    property string initialSettingsPage: "keybinds"
    onSettingsOpenChanged: {
        if (!settingsOpen && initialSettingsPage === "appearance")
            initialSettingsPage = "keybinds"
    }
    // Keep identity matching active when the appearance window is closed.
    readonly property var appearanceBook: StyleBook
    property string previousExpandedMode: "theme"
    property string developerReturnMode: "idle"
    property string shortcutsReturnMode: "idle"
    property string translateReturnMode: "idle"
    property string imageTextReturnMode: "idle"
    DesktopModules.PhoneBridge {
        id: phoneEngine
        pageOpen: root.activeMode === "phone"
        locked: root.recognitionLocked
    }
    readonly property alias phoneBridge: phoneEngine
    DesktopModules.PhoneArrival {
        id: phoneArrival
        blocked: root.arrivalBlocked || root.dndEnabled || !root.isServerReady
        edgeOccupied: phoneEngine.sharing || phoneEngine.busy || !!phoneEngine.directRecipient
    }
    function showPhoneReceipt(receipt) {
        const output = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name)
        phoneArrival.present(receipt, output ?? Quickshell.screens[0])
    }
    property string phoneReturnMode: "idle"
    DesktopModules.AmbientMixer { id: ambientEngine }
    readonly property alias ambientMixer: ambientEngine
    property string ambientReturnMode: "idle"
    DesktopModules.SoundMixEngine { id: mixEngine; panelOpen: root.activeMode === "mixer" }
    readonly property alias soundMix: mixEngine
    property string mixerReturnMode: "idle"
    property string recognitionReturnMode: "idle"
    readonly property bool recognitionLocked: LockConfig.locked
    property string powerMenuReturnMode: "idle"
    property var navStack: []
    property int navDirection: 0
    readonly property bool canNavigateBack: navStack.length > 0
    property bool _resetNavNext: false
    property int _pendingNavDir: 0
    property string _pendingUtilitySection: ""
    property string _pendingUtilityDetail: ""
    property bool _pendingFromShortcut: false

    function isOverlayMode(mode) {
        return mode === "" || mode === "idle" || mode === "hover" || mode === "osd";
    }

    function isLateralPair(a, b) {
        return (a === "translate" && b === "imageText")
            || (a === "imageText" && b === "translate")
            || (a === "wallhaven" && b === "pixiv")
            || (a === "pixiv" && b === "wallhaven");
    }

    function _pushNav(mode) {
        if (root.isOverlayMode(mode)) return;
        const next = root.navStack.filter(m => m !== mode);
        next.push(mode);
        if (next.length > 6) next.splice(0, next.length - 6);
        root.navStack = next;
    }

    function _syncLegacyReturnModes() {
        const caller = root.navStack.length > 0 ? root.navStack[root.navStack.length - 1] : "idle";
        root.phoneReturnMode = ["more", "launcher"].includes(caller) ? caller : "idle";
        root.ambientReturnMode = ["more", "launcher"].includes(caller) ? caller : "idle";
        root.mixerReturnMode = ["more", "launcher", "music"].includes(caller) ? caller : "idle";
        root.recognitionReturnMode = ["more", "launcher", "music"].includes(caller) ? caller : "idle";
        root.developerReturnMode = ["more", "launcher", "taskmanager"].includes(caller) ? caller : "idle";
        root.shortcutsReturnMode = ["utility", "more", "launcher"].includes(caller) ? caller : "idle";
        root.translateReturnMode = ["utility", "more", "launcher"].includes(caller) ? caller : "idle";
        root.imageTextReturnMode = ["utility", "more", "launcher"].includes(caller) ? caller : "idle";
        root.powerMenuReturnMode = caller;
    }

    function launchMode(newMode) {
        root._resetNavNext = true;
        root.switchMode(newMode, true);
    }
    property bool isWorkspacePeeking: false
    property bool isScreenRecording: false
    property bool isScreenRecordingPaused: false
    property int screenRecordSeconds: 0
    property string recSaveDirectory: "~/Videos"
    property bool recAudioEnabled: false
    property bool recSoundEnabled: true
    property string recAudioSourceId: ""
    property string recAudioSourceName: "Default Microphone"

    // Fullscreen auto-hide state (true fullscreen mode 2 only, reactive via HyprlandData)
    readonly property bool isWindowFullscreen: HyprlandData.windowListLoaded
        ? HyprlandData.monitorHasTrueFullscreenWindow(
            Hyprland.focusedMonitor?.name ?? (panel.screen ? String(panel.screen.name) : "")
        )
        : false
    property bool barHoverRevealed: false

    onIsWindowFullscreenChanged: {
        root.barHoverRevealed = false;
        if (root.isWindowFullscreen) {
            root.isWorkspacePeeking = false;
            root.isNotifPopupActive = false;
            root.settingsOpen = false;
            if (typeof WidgetStore !== "undefined") {
                WidgetStore.closeSidebar();
                WidgetStore.closeDesktopMenu();
            }
            if (root.activeMode !== "idle") root.collapseToIdle();
        }
    }

    readonly property bool barDodgingWindow: Prefs.barAutoHide && HyprlandData.windowListLoaded
        && HyprlandData.monitorHasWindow(panel.screen?.name ?? Hyprland.focusedMonitor?.name ?? "")

    readonly property bool arrivalBlocked: LockConfig.locked || root.isWindowFullscreen
    readonly property bool notchHidden: (root.isWindowFullscreen || root.barDodgingWindow)
        && root.activeMode === "idle"
        && !root.barHoverRevealed
        && !root.settingsOpen
        && !root.notesPinned
        && !root.isScreenshotIslandActive
        && (root.arrivalBlocked || !root.dashMod?.arrivalActive)
        && !root.notificationIsland
        && !(dripNotifications.hasActive && !dripNotifications.suppressed)

    Timer {
        id: screenRecordTimer
        interval: 1000
        running: root.isScreenRecording && !root.isScreenRecordingPaused
        repeat: true
        onTriggered: root.screenRecordSeconds++
    }

    // The recorder writes its own state on start, pause and each elapsed second.
    // Read those changes directly. A process check also covers external recorders
    // and unexpected exits without invoking the recorder's state-writing script.
    FileView {
        id: recorderState
        path: Quickshell.env("HOME") + "/.local/state/quickshell/recorder-state.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let state
            try { state = JSON.parse(text()) } catch (_) { return }
            if (state?.active !== true) return
            if (!root.isScreenRecording) {
                if (!globalRecordChecker.running) globalRecordChecker.running = true
                return
            }
            root.isScreenRecordingPaused = state.paused === true
            if (Number.isFinite(state.seconds) && state.seconds >= 0)
                root.screenRecordSeconds = state.seconds
        }
    }

    Process {
        id: globalRecordChecker
        command: ["pgrep", "-x", "wf-recorder"]
        running: true
        onExited: code => {
            if (code === 0) {
                if (!root.isScreenRecording) {
                    root.isScreenRecording = true
                    recorderState.reload()
                }
            } else if (code === 1) {
                root.isScreenRecording = false
                root.isScreenRecordingPaused = false
                root.screenRecordSeconds = 0
            }
        }
    }

    Timer {
        interval: root.isScreenRecording ? 1000 : 8000
        running: true
        repeat: true
        onTriggered: if (!globalRecordChecker.running) globalRecordChecker.running = true
    }

    function formatRecTime(sec) {
        var s = sec || 0;
        var m = Math.floor(s / 60);
        var remSec = s % 60;
        return (m < 10 ? "0" : "") + m + ":" + (remSec < 10 ? "0" : "") + remSec;
    }

    Process {
        id: startRecordRunner
        running: false
        onExited: code => {
            if (code !== 0) {
                root.isScreenRecording = false;
                root.isScreenRecordingPaused = false;
                root.screenRecordSeconds = 0;
            }
            if (!globalRecordChecker.running) globalRecordChecker.running = true;
        }
    }

    Timer {
        id: startRecordDelay
        interval: 300
        property var pendingArgs: []
        onTriggered: {
            if (!startRecordRunner.running) {
                startRecordRunner.command = pendingArgs;
                startRecordRunner.running = true;
            }
        }
    }

    function startRecording(regionMode = false) {
        var script = Quickshell.shellPath("scripts/record.sh");
        var args = [script];
        if (regionMode) args.push("--region");
        if (root.recSoundEnabled) args.push("--sound");
        if (root.recAudioEnabled) args.push("--mic");
        root.collapseToIdle();
        if (regionMode) {
            if (!startRecordRunner.running) {
                startRecordRunner.command = args;
                startRecordRunner.running = true;
            }
        } else {
            startRecordDelay.pendingArgs = args;
            startRecordDelay.restart();
        }
    }

    function stopRecording() {
        var script = Quickshell.shellPath("scripts/record.sh");
        Quickshell.execDetached([script, "--stop"]);
        root.isScreenRecording = false;
        root.isScreenRecordingPaused = false;
        root.screenRecordSeconds = 0;
    }

    function togglePauseRecording() {
        var script = Quickshell.shellPath("scripts/record.sh");
        Quickshell.execDetached([script, "--pause"]);
        root.isScreenRecordingPaused = !root.isScreenRecordingPaused;
    }
    property bool openedViaShortcut: false

    // Persistent notifications store
    ListModel {
        id: globalNotifModel
    }

    property var notificationBanner: null
    property bool isNotifPopupActive: false
    property bool notificationBannerHovered: false
    readonly property bool notificationIsland: false

    function notificationPreview(text) {
        return text.replace(/<\/?(?:a|b|br|em|i|img|p|s|span|strong|u)(?:\s[^>]*?)?\s*\/?>/gi, " ")
            .replace(/&(?:amp|lt|gt|quot|apos);/g, token => ({
                "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": '"', "&apos;": "'"
            })[token])
            .replace(/\s+/g, " ").trim();
    }

    function openNotification(record) {
        if (!record) return;
        const action = record.notifObj?.actions?.find(a => a.identifier === "default");
        const desktopId = (record.desktopId || "").replace(/\.desktop$/, "");
        const appName = record.appName || "";
        const entry = (desktopId && DesktopEntries.byId(desktopId))
            || DesktopEntries.applications.values.find(e => e.name.toLowerCase() === appName.toLowerCase())
            || DesktopEntries.heuristicLookup(desktopId || appName);
        const ids = [desktopId, entry?.id, appName].filter(Boolean).map(id => id.toLowerCase());
        const window = ToplevelManager.toplevels.values.find(w => ids.includes(w.appId.toLowerCase()));
        if (root.notificationBanner?.notificationId === record.notificationId)
            root.dismissNotificationBanner();
        if (typeof dripNotifications !== "undefined" && dripNotifications)
            dripNotifications.dismissById(record.notificationId);
        if (action || window || entry) {
            if (root.activeMode === "notifications") root.collapseToIdle();
            if (action) action.invoke();
            else if (window) window.activate();
            else entry.execute();
        } else if (root.activeMode !== "notifications") {
            root.switchMode("notifications", true);
        }
    }

    function dismissNotificationBanner() {
        notifPopupTimer.stop();
        root.isNotifPopupActive = false;
        root.notificationBannerHovered = false;
        if (typeof dripNotifications !== "undefined" && dripNotifications)
            dripNotifications.dismissAll();
    }

    function setNotificationBannerHovered(hovered) {
        if (!root.isNotifPopupActive || hovered === root.notificationBannerHovered) return;
        root.notificationBannerHovered = hovered;
        if (hovered) notifPopupTimer.stop();
        else notifPopupTimer.restart();
    }

    Timer {
        id: notifPopupTimer
        interval: NotchConfig.timerNotifPopup
        onTriggered: root.dismissNotificationBanner()
    }

    // Screenshot Island State (Section 4.1 Screenshot Annotation Hub)
    property string screenshotIslandPath: ""
    property string screenshotIslandStatus: ""
    readonly property bool isScreenshotIslandActive: screenshotIslandPath !== ""

    Timer {
        id: screenshotIslandTimer
        interval: 8000
        repeat: false
        onTriggered: {
            root.screenshotIslandPath = "";
            root.screenshotIslandStatus = "";
            if (root.activeMode === "idle" && !notchHoverHandler.hovered) {
                root.collapseToIdle();
            }
        }
    }

    Timer {
        id: screenshotActionFeedbackTimer
        interval: 1400
        repeat: false
        onTriggered: {
            root.screenshotIslandPath = "";
            root.screenshotIslandStatus = "";
            if (root.activeMode === "idle" && !notchHoverHandler.hovered) {
                root.collapseToIdle();
            }
        }
    }

    function triggerScreenshotHub(filePath) {
        if (!filePath) return;
        // A new capture always clears the previous previews (snip thumbnail too),
        // so an old screenshot never lingers while the new one is shown.
        if (typeof screenSnip !== "undefined" && typeof screenSnip.dismissPreview === "function") {
            screenSnip.dismissPreview();
        }
        root.screenshotIslandStatus = "";
        root.screenshotIslandPath = filePath;
        screenshotIslandTimer.restart();
        if (root.activeMode !== "idle" && root.activeMode !== "hover") {
            root.collapseToIdle();
        }
    }

    // Dismiss the current screenshot island immediately, so starting another
    // capture never leaves the previous one lingering on screen.
    function dismissScreenshotIsland() {
        screenshotIslandTimer.stop();
        screenshotActionFeedbackTimer.stop();
        if (typeof screenSnip !== "undefined" && typeof screenSnip.dismissPreview === "function") {
            screenSnip.dismissPreview();
        }
        root.screenshotIslandPath = "";
        root.screenshotIslandStatus = "";
    }

    property bool isServerReady: false

    Timer {
        id: startupGraceTimer
        interval: NotchConfig.timerStartupGrace
        running: true
        repeat: false
        onTriggered: root.isServerReady = true
    }

    property bool dndEnabled: false
    property double allowDndNoticeUntil: 0
    readonly property alias activityStatus: liveStatus

    function transferProgress(n) {
        const value = n.hints?.value
        if (typeof value !== "number" || value < 0 || value >= 100 || n.urgency === NotificationUrgency.Critical) return -1
        const label = [n.hints?.category, n.summary, n.appName].join(" ")
        return /download|upload|transfer|copying|moving files|sending files|receiving files/i.test(label) ? value / 100 : -1
    }
    // Expire silent progress sources even if the sender leaves its notification in history.
    property var transferRecords: []
    readonly property var liveNotices: transferRecords.filter(t => t.record.notifObj
        && transferProgress(t.record.notifObj) >= 0)
    Timer {
        running: root.transferRecords.length > 0
        interval: 5000
        repeat: true
        onTriggered: root.transferRecords = root.liveNotices.filter(t => Date.now() - t.record.timestamp < 90000)
    }

    // Native D-Bus Notification Server
    NotificationServer {
        id: notifServer
        actionsSupported: true

        onNotification: (notification) => {
            notification.tracked = true;

            var summaryText = notification.summary || "";
            var bodyText = notification.body || "";
            var appNameText = notification.appName || "System";
            var appIconText = notification.appIcon || "";

            const record = {
                notificationId: notification.id,
                summary: summaryText, body: bodyText, appName: appNameText,
                appIcon: appIconText, desktopId: notification.desktopEntry || "",
                critical: notification.urgency === NotificationUrgency.Critical,
                timestamp: Date.now(),
                notifObj: notification
            };
            const progress = root.transferProgress(notification)
            if (progress >= 0 || root.transferRecords.length) {
                const others = root.transferRecords.filter(t => t.record.notificationId !== notification.id)
                if (progress >= 0) others.push({
                    mode: "notification", glyph: "sync", title: root.notificationPreview(summaryText) || appNameText,
                    info: appNameText, value: Math.round(progress * 100) + "%", progress, record
                })
                root.transferRecords = others
            }
            for (let i = 0; i < globalNotifModel.count; ++i) {
                if (globalNotifModel.get(i).notificationId === notification.id) {
                    globalNotifModel.remove(i);
                    break;
                }
            }
            globalNotifModel.insert(0, record);

            // Text shares are reported via KNotification, not the file completion
            // signal. Retain the notification's actions without duplicating its popup.
            const hints = notification.hints
            if (hints?.["x-kde-eventId"] === "textShareReceived"
                    && (hints["x-kde-appname"] === "kdeconnect" || appNameText === "KDE Connect"
                        || record.desktopId === "org.kde.kdeconnect.daemon")) {
                root.showPhoneReceipt({ kind: "text" })
                return
            }

            const dndSelfNotice = appNameText === "Do Not Disturb" && Date.now() < root.allowDndNoticeUntil;
            if (dndSelfNotice) root.allowDndNoticeUntil = 0;
            if (root.isServerReady && (!root.dndEnabled || dndSelfNotice) && root.activeMode !== "notifications" && progress < 0) {
                const app = root.notificationPreview(appNameText) || "System";
                const title = root.notificationPreview(summaryText) || app;
                const message = root.notificationPreview(bodyText);
                const dripRec = {
                    notificationId: record.notificationId, notifObj: notification,
                    timestamp: record.timestamp,
                    desktopId: record.desktopId, appName: appNameText,
                    summary: title,
                    body: message,
                    app,
                    icon: appIconText || notification.desktopEntry || "",
                    actions: notification.actions || [],
                    critical: record.critical
                };
                if (!root.isWindowFullscreen && !root.recognitionLocked && typeof dripNotifications !== "undefined" && dripNotifications) {
                    dripNotifications.push(dripRec);
                }
            }
        }
    }

    readonly property bool isDashMode: activeMode === "idle" || activeMode === "hover"
    readonly property bool isExpanding: !isDashMode && activeMode !== "osd"
    readonly property bool expandedContentReady: isExpanding && modulesContainer.contentBlend >= 0.98
        && modulesContainer.revealProgress >= 0.98 && modulesContainer.pageBlend >= 0.98
    readonly property color notchSurfaceColor: Theme.m3.surface ?? Theme.bg
    readonly property bool barGlassActive: Prefs.barGlassEnabled && (root.isDashMode || root.activeMode === "osd")
    readonly property bool modulesGlassActive: Prefs.modulesGlassEnabled && root.isExpanding
    readonly property bool surfaceGlassActive: root.barGlassActive || root.modulesGlassActive
    readonly property bool compositorGlassLayerActive: Prefs.barGlassEnabled && Prefs.barGlassBehind === "compositor"
    readonly property bool dockCompositorGlassActive: Prefs.dockGlassEnabled && Prefs.dockGlassBehind === "compositor"
    property bool _glassSyncReady: false
    function scheduleGlassTuning() {
        if (root._glassSyncReady && (root.compositorGlassLayerActive || root.dockCompositorGlassActive))
            hyprglassSyncTimer.restart()
    }
    Timer {
        id: hyprglassSyncTimer
        // Wait for the Prefs adapter to flush and coalesce a complete drag.
        interval: 420
        repeat: false
        onTriggered: Quickshell.execDetached(["hyprctl", "reload"])
    }
    Connections {
        target: Prefs
        function onDynamicGlassBlurChanged() { root.scheduleGlassTuning() }
        function onGlassSaturationChanged() { root.scheduleGlassTuning() }
        function onBarGlassEnabledChanged() { if (root._glassSyncReady) hyprglassSyncTimer.restart(); }
        function onBarGlassBehindChanged() { if (root._glassSyncReady) hyprglassSyncTimer.restart(); }
        function onDockGlassEnabledChanged() { if (root._glassSyncReady) hyprglassSyncTimer.restart(); }
        function onDockGlassBehindChanged() { if (root._glassSyncReady) hyprglassSyncTimer.restart(); }
    }
    Timer { interval: 800; running: true; repeat: false; onTriggered: root._glassSyncReady = true }
    readonly property real barGlassTintOpacity: {
        // Live backgrounds need more contrast behind dense panel text.
        if (root.compositorGlassLayerActive && Prefs.dockGlassTint === 0)
            return root.modulesGlassActive ? 0.77 : 0.48;
        const base = (Prefs.dockGlassTint > 0 ? Prefs.dockGlassTint : 22) / 100;
        return root.modulesGlassActive ? Math.max(0.22, base) : base;
    }
    readonly property bool isPopupMode: activeMode !== "idle" && activeMode !== "osd"

    // Set the exit timing before activeMode updates the geometry bindings.
    property bool closingPanel: false
    function collapseToIdle() {
        pageExit.stop();
        modulesContainer.pendingPage = "";
        modulesContainer.exitProgress = 0;
        modulesContainer.exitDirection = 0;
        root._resetNavNext = false;
        root._pendingNavDir = 0;
        root._pendingUtilitySection = "";
        root._pendingUtilityDetail = "";
        root.navStack = [];
        root.navDirection = 0;
        root._syncLegacyReturnModes();
        root.closingPanel = root.isExpanding;
        root.isWorkspacePeeking = false;
        root.openedViaShortcut = false;
        root.activeMode = "idle";
        if (typeof GlobalStates !== "undefined") {
            GlobalStates.overviewOpen = false;
        }
    }

    function navigateBack() {
        if (root.navStack.length === 0) {
            root.collapseToIdle();
            return;
        }
        const nextStack = root.navStack.slice();
        const target = nextStack.pop();
        root.navStack = nextStack;
        root._syncLegacyReturnModes();
        if (!target || root.isOverlayMode(target) || target === root.activeMode) {
            root.collapseToIdle();
            return;
        }
        pageExit.stop();
        modulesContainer.pendingPage = "";
        modulesContainer.exitProgress = 0;
        root._resetNavNext = false;
        root._pendingUtilitySection = "";
        root._pendingUtilityDetail = "";
        root.navDirection = -1;
        root._pendingNavDir = -1;
        root._pendingFromShortcut = false;
        if (root.isExpanding && !root.isOverlayMode(root.activeMode)) {
            modulesContainer.exitDirection = -1;
            modulesContainer.pendingPage = target;
            pageExit.start();
            return;
        }
        root.commitMode(target, false, -1);
    }

    function openSettings(page) {
        root.collapseToIdle();
        if (page && page.length > 0) {
            root.initialSettingsPage = page;
            if (settingsModalLoader.item && typeof settingsModalLoader.item.setPage === "function") {
                settingsModalLoader.item.setPage(page);
            }
        }
        root.settingsOpen = true;
    }

    function usesIslandControls(mode) {
        return ["more", "profiles", "liveCrop", "developer", "recognize", "mixer", "ambient", "phone"].includes(mode);
    }

    function switchMode(newMode, fromShortcut = false) {
        if (newMode === "engine") return;
        const isReset = root._resetNavNext;
        root._resetNavNext = false;
        if (newMode === "wallpaper" && Prefs.wallPickerStyle === "radial") {
            root.toggleRadialWallpaper();
            return;
        }
        if (root.radialWallOpen && newMode !== "idle") {
            root.closeRadialWallpaperImmediate();
        }
        if (root.isOverlayMode(newMode) || root.activeMode === newMode) {
            pageExit.stop();
            modulesContainer.pendingPage = "";
            modulesContainer.exitProgress = 0;
            modulesContainer.exitDirection = 0;
            root.commitMode(newMode, fromShortcut, 0);
            return;
        }

        const fromMode = root.activeMode;
        const lateral = root.isLateralPair(fromMode, newMode);
        let dir = 0;
        if (isReset || !root.isExpanding || root.isOverlayMode(fromMode)) {
            root.navStack = [];
            dir = 0;
        } else if (lateral) {
            // Preserve the underlying caller on navStack for lateral tab swaps.
            dir = 0;
        } else {
            const existingIdx = root.navStack.indexOf(newMode);
            if (existingIdx >= 0) {
                root.navStack = root.navStack.slice(0, existingIdx);
                dir = -1;
            } else {
                root._pushNav(fromMode);
                dir = 1;
            }
        }
        root._syncLegacyReturnModes();

        pageExit.stop();
        modulesContainer.pendingPage = "";
        modulesContainer.exitProgress = 0;
        root.navDirection = dir;
        root._pendingNavDir = dir;
        root._pendingFromShortcut = fromShortcut;
        root._pendingUtilitySection = "";
        root._pendingUtilityDetail = "";
        if (root.isExpanding && !root.isOverlayMode(fromMode) && (dir !== 0 || lateral)) {
            modulesContainer.exitDirection = dir;
            modulesContainer.pendingPage = newMode;
            pageExit.start();
            return;
        }
        root.commitMode(newMode, fromShortcut, dir);
    }

    function commitMode(newMode, fromShortcut, dir) {
        // An empty route would hide the dash and give an empty panel the full input mask.
        if (newMode === "liveCrop" && LockConfig.locked) return;
        if (newMode === "scrollShot" && (LockConfig.locked || screenSnip.busy || liveInk.active)) return;
        if (!["idle", "hover", "osd", "switcher", "liveCrop"].includes(newMode) && !root.getModuleSource(newMode)) {
            modulesContainer.exitProgress = 0;
            modulesContainer.exitDirection = 0;
            root.collapseToIdle();
            return;
        }
        if (dir !== undefined) root.navDirection = dir;
        root.isWorkspacePeeking = false;
        if (root.activeMode === newMode) {
            root.collapseToIdle();
        } else {
            if (newMode === "utility" && root._pendingUtilitySection !== "__none__") {
                if (root._pendingUtilitySection !== "" || root._pendingUtilityDetail !== "") {
                    root.requestedUtilitySection = root._pendingUtilitySection;
                    root.requestedDetail = root._pendingUtilityDetail;
                    if (root.utilMod) {
                        root.utilMod.activeSection = root._pendingUtilitySection;
                        root.utilMod.quickDetail = root._pendingUtilityDetail;
                        root.requestedDetail = "";
                    }
                    root._pendingUtilitySection = "";
                    root._pendingUtilityDetail = "";
                }
            }
            if (root.isOverlayMode(newMode)) {
                root.navStack = [];
                root.navDirection = 0;
            }
            root._syncLegacyReturnModes();
            root.openedViaShortcut = fromShortcut;
            root.activeMode = newMode;
            if (typeof GlobalStates !== "undefined")
                GlobalStates.overviewOpen = newMode === "launcher";
            if (root.isWindowFullscreen) {
                root.barHoverRevealed = true;
            }
        }
    }

    // Dynamic Module Lazy Loader & State
    property var shelfFiles: []
    property bool shelfDragOver: false
    function addShelfFiles(urls, reveal = true) {
        const incoming = []
        for (const url of urls) {
            const value = url.toString()
            if (!value.startsWith("file:///") || /[\r\n]/.test(value)) continue
            try { decodeURIComponent(value) } catch (_) { continue }
            incoming.push(value)
        }
        if (!incoming.length) return false
        shelfFiles = [...new Set(incoming.concat(shelfFiles))]
        if (reveal && activeMode !== "shelf") switchMode("shelf", true)
        return true
    }
    property string loadedExpandedMode: ""
    property string requestedUtilitySection: ""
    property string requestedDetail: ""
    property string requestedMusicPanel: ""
    readonly property bool audioSharing: outputMirror.running
    function stopAudioShare() { outputMirror.running = false; }
    function shareAudio(source, target) {
        if (!source || !target || source === target || outputMirror.running) return;
        outputMirror.command = ["python3", NotchConfig.scriptsDir + "/share_output.py", source, target];
        outputMirror.running = true;
    }
    Process {
        id: outputMirror
        onExited: code => {
            if (code !== 0 && code !== 15 && code !== 143)
                console.warn("Output sharing stopped", code);
        }
    }
    property string pendingSearchQuery: ""

    // Persistent caches for instant zero-latency module rendering across the entire shell
    property var cachedApps: []
    property bool desktopEntriesIndexed: false
    property var cachedWallpapers: []
    property string cachedActiveWallpaper: ""
    property var cachedBatteryTelemetry: null
    property var cachedThemes: []

    Timer {
        id: moduleUnloadTimer
        // Keep frequent entry points warm. Release large pages once the exit finishes.
        interval: ["launcher", "utility"].includes(root.loadedExpandedMode) ? 4000 : 800
        repeat: false
        onTriggered: {
            if (root.activeMode === "idle" || root.activeMode === "hover" || root.activeMode === "osd") {
                root.loadedExpandedMode = "";
                root.closingPanel = false;
            }
        }
    }

    // Native DesktopEntries sync (matching Caelestia architecture)
    Timer {
        id: deSyncDebounce
        interval: 60
        repeat: false
        onTriggered: root.syncDesktopEntries()
    }

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            deSyncDebounce.restart();
        }
    }

    Connections {
        target: (typeof GlobalStates !== "undefined") ? GlobalStates : null
        function onOverviewOpenChanged() {
            if (typeof GlobalStates !== "undefined" && !GlobalStates.overviewOpen && root.activeMode === "launcher") {
                root.collapseToIdle();
            }
        }
    }

    function appResult(app) {
        return {
            kind: "app",
            title: app.name || "",
            subtitle: app.comment || "",
            payload: app.exec || "",
            exec: app.exec || "",
            iconName: app.iconName || "",
            glyph: "apps",
            actionText: "",
            appId: app.id || "",
            rawEntry: app.rawEntry || null
        };
    }

    function syncDesktopEntries() {
        var rawApps = DesktopEntries.applications.values;
        if (!rawApps) return;
        var list = [];
        for (var i = 0; i < rawApps.length; i++) {
            var entry = rawApps[i];
            if (!entry || entry.noDisplay || !entry.name) continue;
            var cmdStr = "";
            if (typeof entry.execString === "string" && entry.execString.trim() !== "") {
                cmdStr = entry.execString.trim();
            } else if (entry.command) {
                if (typeof entry.command === "string") {
                    cmdStr = entry.command.trim();
                } else {
                    try {
                        cmdStr = Array.from(entry.command).join(" ").trim();
                    } catch (e) {
                        cmdStr = String(entry.command).trim();
                    }
                }
            } else if (entry.id) {
                cmdStr = "gtk-launch " + entry.id;
            }
            if (!cmdStr && typeof entry.execute !== "function") continue;
            var cleanExec = cmdStr.replace(/%[fFuUiDcnmk]/g, "").trim();
            const app = {
                name: String(entry.name),
                exec: String(cleanExec),
                iconName: (entry.icon ? String(entry.icon) : ""),
                comment: (entry.comment ? String(entry.comment) : (entry.genericName ? String(entry.genericName) : "")),
                id: (entry.id ? String(entry.id) : ""),
                rawEntry: entry
            };
            // Normalize once per desktop entry change, never per keystroke.
            app.searchName = app.name.toLowerCase();
            app.searchComment = app.comment.toLowerCase();
            app.searchExec = app.exec.toLowerCase();
            const words = app.searchName.split(/[\s\-_]+/);
            app.initials = words.length > 1 ? words.map(word => word.charAt(0)).join("") : "";
            app.result = appResult(app);
            list.push(app);
        }
        list.sort(function(a, b) { return a.name.localeCompare(b.name); });
        root.cachedApps = list;
        root.desktopEntriesIndexed = true;
    }

    // Let the engine compile common pages between interactions. Only definitions
    // are retained here. The module loader still owns every live page and its timers.
    Timer {
        id: warmModules
        property int nextIndex: 0
        // Precompile the two entry points. Resolve secondary pages on first use.
        readonly property var queue: ["launcher", "utility"]
        property var definitions: []
        interval: 450
        running: root.activeMode === "idle" && nextIndex < queue.length
        repeat: true
        onTriggered: {
            if (nextIndex && definitions[nextIndex - 1]?.status === Component.Loading) return;
            if (!root.desktopEntriesIndexed) root.syncDesktopEntries();
            definitions.push(Qt.createComponent(root.getModuleSource(queue[nextIndex]), Qt.Asynchronous, root));
            ++nextIndex;
        }
    }

    // Only cache the current preset. Custom directories belong to the picker.
    property string cachedWallpaperTheme: ""
    function refreshWallpaperCache() {
        root.cachedWallpaperTheme = "";
        root.cachedWallpapers = [];
        globalWallpaperScanTimer.restart();
    }

    Process {
        id: globalWallpaperScanner
        property string scanTheme: ""
        command: ["python3", Quickshell.shellPath("scripts/wallpaper_library.py"), scanTheme]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text.trim() || globalWallpaperScanner.scanTheme !== Theme.currentThemeName) return;
                const data = JSON.parse(text);
                root.cachedWallpapers = data.entries;
                root.cachedActiveWallpaper = data.active;
                root.cachedWallpaperTheme = globalWallpaperScanner.scanTheme;
            }
        }
    }

    Timer {
        id: globalWallpaperScanTimer
        interval: 250
        running: true
        onTriggered: {
            if (globalWallpaperScanner.running) {
                restart();
                return;
            }
            globalWallpaperScanner.scanTheme = Theme.currentThemeName;
            globalWallpaperScanner.running = true;
        }
    }

    Connections {
        target: Theme
        function onCurrentThemeNameChanged() { root.refreshWallpaperCache(); }
    }

    function getModuleSource(mode) {
        switch(mode) {
            case "launcher":      return Qt.resolvedUrl("modules/Launcher.qml");
            case "theme":         return Qt.resolvedUrl("modules/ThemeSelector.qml");
            case "wallpaper":     return Qt.resolvedUrl("modules/WallpaperSelector.qml");
            case "wallsort":      return Qt.resolvedUrl("modules/WallpaperSorterModule.qml");
            case "lockscreen":     return Qt.resolvedUrl("modules/ThemeWallpaperSelector.qml");
            case "transition":    return Qt.resolvedUrl("modules/TransitionSelector.qml");
            case "deviceHub":     return Qt.resolvedUrl("modules/DeviceHub.qml");
            case "anime":         return Qt.resolvedUrl("modules/AnimeTracker.qml");
            case "bluetooth":     return Qt.resolvedUrl("modules/BluetoothModule.qml");
            case "hotspot":       return Qt.resolvedUrl("modules/HotspotModule.qml");
            case "wifi":          return Qt.resolvedUrl("modules/WifiModule.qml");
            case "recorder":      return Qt.resolvedUrl("modules/RecorderModule.qml");
            case "battery":       return Qt.resolvedUrl("modules/BatteryModule.qml");
            case "powermenu":     return Qt.resolvedUrl("modules/PowerMenu.qml");
            case "calendar":      return Qt.resolvedUrl("modules/CalendarModule.qml");
            case "shelf":         return Qt.resolvedUrl("modules/FileShelf.qml");
            case "activities":    return Qt.resolvedUrl("modules/ActivityPanel.qml");
            case "clipboard":     return Qt.resolvedUrl("modules/ClipboardModule.qml");
            case "notifications": return Qt.resolvedUrl("modules/NotificationModule.qml");
            case "utility":       return Qt.resolvedUrl("modules/UtilityModule.qml");
            case "music":         return Qt.resolvedUrl("modules/MusicModule.qml");
            case "more":          return Qt.resolvedUrl("modules/MoreTools.qml");
            case "scrollShot":    return Qt.resolvedUrl("modules/ScrollShot.qml");
            case "developer":     return Qt.resolvedUrl("modules/DeveloperDashboard.qml");
            case "phone":         return Qt.resolvedUrl("modules/PhonePanel.qml");
            case "ambient":       return Qt.resolvedUrl("modules/AmbientSounds.qml");
            case "mixer":         return Qt.resolvedUrl("modules/SoundMixer.qml");
            case "recognize":     return Qt.resolvedUrl("modules/MusicRecognition.qml");
            case "profiles":      return Qt.resolvedUrl("modules/FocusProfiles.qml");
            case "notes":         return Qt.resolvedUrl("modules/NotesModule.qml");
            case "cheatsheet":    return Qt.resolvedUrl("modules/KeybindsModule.qml");
            case "pixiv":         return Qt.resolvedUrl("modules/PixivModule.qml");
            case "wallhaven":     return Qt.resolvedUrl("modules/WallhavenModule.qml");
            case "translate":     return Qt.resolvedUrl("modules/TranslateModule.qml");
            case "imageText":     return Qt.resolvedUrl("modules/ImageTextModule.qml");
            case "taskmanager":   return Qt.resolvedUrl("modules/TaskManagerModule.qml");
            default:              return "";
        }
    }

    // Dynamic Module Aliases (Null-safe; points to moduleLoader.item when active)
    readonly property var dashMod:       mainDash
    readonly property var launcherMod:   (root.loadedExpandedMode === "launcher") ? moduleLoader.item : null
    readonly property var themeMod:      (root.loadedExpandedMode === "theme") ? moduleLoader.item : null
    readonly property var wallMod:       (root.loadedExpandedMode === "wallpaper") ? moduleLoader.item : null
    readonly property var wallSortMod:   (root.loadedExpandedMode === "wallsort") ? moduleLoader.item : null
    readonly property var phoneMod: (root.activeMode === "phone" && root.loadedExpandedMode === "phone") ? moduleLoader.item : null
    readonly property var transMod:      (root.loadedExpandedMode === "transition") ? moduleLoader.item : null
    readonly property var btMod:         (root.loadedExpandedMode === "bluetooth") ? moduleLoader.item : null
    readonly property var wifiMod:       (root.loadedExpandedMode === "wifi") ? moduleLoader.item : null
    readonly property var recMod:        (root.loadedExpandedMode === "recorder") ? moduleLoader.item : null
    readonly property var battMod:       (root.loadedExpandedMode === "battery") ? moduleLoader.item : null
    readonly property var powerMod:      (root.loadedExpandedMode === "powermenu") ? moduleLoader.item : null
    readonly property var calMod:        (root.loadedExpandedMode === "calendar") ? moduleLoader.item : null
    readonly property var clipMod:       (root.loadedExpandedMode === "clipboard") ? moduleLoader.item : null
    readonly property var notifMod:      (root.loadedExpandedMode === "notifications") ? moduleLoader.item : null
    readonly property var utilMod:       (root.loadedExpandedMode === "utility") ? moduleLoader.item : null
    readonly property var musicMod:      (root.loadedExpandedMode === "music") ? moduleLoader.item : null
    readonly property var notesMod:      (root.loadedExpandedMode === "notes") ? moduleLoader.item : null
    readonly property var cheatsheetMod: (root.loadedExpandedMode === "cheatsheet") ? moduleLoader.item : null
    property var pixivSession: null
    readonly property alias wallpaperAudition: audition
    readonly property var wallhavenMod:  (root.loadedExpandedMode === "wallhaven") ? moduleLoader.item : null
    readonly property var taskMgrMod:    (root.loadedExpandedMode === "taskmanager") ? moduleLoader.item : null

    property string requestedClockTab: ""
    function openClockTab(tab) {
        root.requestedClockTab = tab || "calendar";
        if (root.activeMode !== "calendar") {
            root.switchMode("calendar", true);
        }
        if (root.calMod && typeof root.calMod.showTab === "function") {
            root.calMod.showTab(tab);
            root.requestedClockTab = "";
        }
    }

    function openUtility(section = "", fromShortcut = false, isBack = false) {
        const detail = section === "material" ? "material" : section === "glass" ? "Glass" : "";
        if (detail) section = "settings";
        if (section === "pomo") {
            root.openClockTab("timer");
            return;
        }
        if (root.radialWallOpen) {
            root.closeRadialWallpaperImmediate();
        }
        root.isWorkspacePeeking = false;
        if (root.activeMode === "utility") {
            if (root.utilMod && root.utilMod.activeSection === section && !detail) {
                root.collapseToIdle();
            } else {
                root.requestedUtilitySection = section;
                root.requestedDetail = detail;
                if (root.utilMod) {
                    root.utilMod.activeSection = section;
                    root.utilMod.quickDetail = detail;
                    root.requestedDetail = "";
                }
            }
            return;
        }

        const fromMode = root.activeMode;
        let dir = 0;
        if (fromShortcut || !root.isExpanding || root.isOverlayMode(fromMode)) {
            root.navStack = [];
            dir = 0;
        } else if (isBack) {
            const existingIdx = root.navStack.indexOf("utility");
            root.navStack = existingIdx >= 0 ? root.navStack.slice(0, existingIdx) : [];
            dir = -1;
        } else {
            const existingIdx = root.navStack.indexOf("utility");
            if (existingIdx >= 0) {
                root.navStack = root.navStack.slice(0, existingIdx);
                dir = -1;
            } else {
                root._pushNav(fromMode);
                dir = 1;
            }
        }
        root._syncLegacyReturnModes();

        pageExit.stop();
        modulesContainer.pendingPage = "";
        modulesContainer.exitProgress = 0;
        root.navDirection = dir;
        root._pendingNavDir = dir;
        root._pendingFromShortcut = fromShortcut;
        root._pendingUtilitySection = section;
        root._pendingUtilityDetail = detail;
        if (root.isExpanding && !root.isOverlayMode(fromMode) && dir !== 0) {
            modulesContainer.exitDirection = dir;
            modulesContainer.pendingPage = "utility";
            pageExit.start();
            return;
        }
        root.requestedUtilitySection = section;
        root.requestedDetail = detail;
        root._pendingUtilitySection = "";
        root._pendingUtilityDetail = "";
        if (root.utilMod) {
            root.utilMod.activeSection = section;
            root.utilMod.quickDetail = detail;
            root.requestedDetail = "";
        }
        root.commitMode("utility", fromShortcut, dir);
    }

	function regainFocus() {
        if (activeMode === "launcher" && root.launcherMod) root.launcherMod.searchInput.forceActiveFocus();
        else if (activeMode === "translate") moduleLoader.item?.focusEditor();
        else if (activeMode === "theme" && root.themeMod) root.themeMod.forceThemeFocus();
        else if (activeMode === "wallpaper" && root.wallMod) {
            if (root.wallMod.searchInput) root.wallMod.searchInput.forceActiveFocus();
            else if (typeof root.wallMod.forceActiveFocus === "function") root.wallMod.forceActiveFocus();
            else root.wallMod.focus = true;
        }
        else if (activeMode === "transition" && root.transMod) root.transMod.forceActiveFocus();
        else if (activeMode === "clipboard" && root.clipMod) root.clipMod.searchInput.forceActiveFocus();
        else if (activeMode === "powermenu" && root.powerMod) root.powerMod.forceActiveFocus();
        else if (activeMode === "notes" && root.notesMod) root.notesMod.forceNotesFocus();
        else if (activeMode === "cheatsheet" && root.cheatsheetMod) root.cheatsheetMod.forceSearchFocus();
        else if (activeMode === "taskmanager" && root.taskMgrMod) root.taskMgrMod.forceSearchFocus();
        else if (activeMode === "music" && root.musicMod) root.musicMod.forceActiveFocus();
        else if (typeof moduleLoader !== "undefined" && moduleLoader.item) moduleLoader.item.forceActiveFocus();
        else notchContainer.forceActiveFocus();
    }

    onActiveModeChanged: {
        if (activeMode !== "idle") arrangingIsland = false;
        pageExit.stop();
        modulesContainer.pendingPage = "";
        modulesContainer.exitProgress = 0;
        if (activeMode !== "idle") root.closingPanel = false;
        const launcherWasLoaded = root.launcherMod !== null;
        if (activeMode !== "idle" && activeMode !== "hover" && activeMode !== "osd") {
            root.previousExpandedMode = activeMode;
            moduleUnloadTimer.stop();
            if (root.loadedExpandedMode !== activeMode)
                modulesContainer.transitionToNextPage();
            else
                modulesContainer.pageBlend = 1;
            root.loadedExpandedMode = activeMode;
        } else {
            pageReveal.stop();
            if (root.loadedExpandedMode !== "") moduleUnloadTimer.restart();
        }

        if (activeMode === "idle") {
            root.openedViaShortcut = false;
        } else if (activeMode === "wifi") {
            if (root.wifiMod) {
                root.wifiMod.activeTab = "wifi";
                root.wifiMod.refreshStatus();
            }
        } else if (activeMode === "bluetooth") {
            if (root.btMod && typeof root.btMod.refreshStatus === "function") {
                root.btMod.refreshStatus();
            }
        }

        if (activeMode === "theme" && root.themeMod) {
            root.themeMod.resetSelection();
        } else if (activeMode === "launcher") {
            if (launcherWasLoaded && root.launcherMod) {
                root.launcherMod.searchInput.clear();
                root.launcherMod.onOpened();
            }
        } else if (activeMode === "lockscreen") {
            Qt.callLater(() => {
                if (root.activeMode === "lockscreen" && moduleLoader.item)
                    moduleLoader.item.switchTab("lockscreen");
            });
        }

        Qt.callLater(() => {
            root.regainFocus();
            // Keep the query stable while the launcher folds back into the bar.
            if (activeMode !== "clipboard" && root.clipMod) root.clipMod.searchInput.text = "";
            if (activeMode !== "taskmanager" && root.taskMgrMod) root.taskMgrMod.searchInput.text = "";
        });
    }

    // ========================================================
    // CENTRALIZED DIMENSIONS RESOLUTION (from NotchConfig)
    // ========================================================
    readonly property int targetWidth: {
        var calculatedWidth = NotchConfig.modeDimensions["idle"].width;
        if (isDashMode && typeof dashMod !== "undefined" && dashMod !== null) {
            calculatedWidth = dashMod.implicitWidth;
        } else if (activeMode === "notes" && root.notesMod && root.notesMod.isWideMode) {
            calculatedWidth = 820;
        } else if (activeMode === "utility" && root.utilMod && root.utilMod.activeSection === "vpn") {
            calculatedWidth = 420;
        } else if (activeMode === "launcher") {
            calculatedWidth = (root.launcherMod && root.launcherMod.targetWidth > 0)
                ? root.launcherMod.targetWidth
                : (NotchConfig.modeDimensions["launcher"] ? NotchConfig.modeDimensions["launcher"].width : 580);
        } else if (activeMode === "calendar") {
            calculatedWidth = (root.calMod && root.calMod.targetWidth > 0)
                ? root.calMod.targetWidth
                : (NotchConfig.modeDimensions["calendar"] ? NotchConfig.modeDimensions["calendar"].width : 720);
        } else if (activeMode === "clipboard") {
            calculatedWidth = (root.clipMod && root.clipMod.targetWidth > 0)
                ? root.clipMod.targetWidth
                : (NotchConfig.modeDimensions["clipboard"] ? NotchConfig.modeDimensions["clipboard"].width : 480);
        } else {
            var dim = NotchConfig.modeDimensions[activeMode];
            calculatedWidth = (dim && dim.width !== undefined) ? dim.width : NotchConfig.modeDimensions["idle"].width;
        }
        if (activeMode === "switcher") calculatedWidth = altTab.implicitWidth
        if (activeMode === "liveCrop") calculatedWidth = liveCrop.implicitWidth
        var maxW = (panel && panel.width > 32) ? (panel.width - 32) : 1920;
        return Math.min(maxW, calculatedWidth);
    }
    
    readonly property int targetHeight: {
        var calculatedHeight = NotchConfig.modeDimensions["idle"] ? NotchConfig.modeDimensions["idle"].height : 38;
        if (root.isScreenshotIslandActive && root.isDashMode) {
            calculatedHeight = 44;

        } else if (activeMode === "switcher") {
            calculatedHeight = altTab.implicitHeight;
        } else if (activeMode === "liveCrop") {
            calculatedHeight = liveCrop.implicitHeight;
        } else if (activeMode === "cheatsheet" && root.cheatsheetMod && root.cheatsheetMod.isAddingMode) {
            calculatedHeight = 500;
        } else if (activeMode === "launcher") {
            calculatedHeight = (root.launcherMod && root.launcherMod.targetHeight > 0)
                ? root.launcherMod.targetHeight
                : 500;
        } else if (activeMode === "calendar") {
            calculatedHeight = (root.calMod && root.calMod.targetHeight > 0)
                ? root.calMod.targetHeight
                : (NotchConfig.modeDimensions["calendar"] ? NotchConfig.modeDimensions["calendar"].height : 490);
        } else if (activeMode === "battery") {
            calculatedHeight = (root.battMod && root.battMod.calculatedHeight)
                ? root.battMod.calculatedHeight
                : (NotchConfig.modeDimensions["battery"] ? NotchConfig.modeDimensions["battery"].height : 382);
        } else if (activeMode === "profiles") {
            calculatedHeight = root.loadedExpandedMode === "profiles" && moduleLoader.item
                ? moduleLoader.item.targetHeight : NotchConfig.modeDimensions.profiles.height;
        } else if (activeMode === "notes") {
            calculatedHeight = (root.notesMod && root.notesMod.isWideMode) ? 520 : 480;
        } else if (activeMode === "transition" || activeMode === "powermenu" || activeMode === "cheatsheet") {
            var mDim = NotchConfig.modeDimensions[activeMode];
            calculatedHeight = (mDim && mDim.height !== undefined) ? mDim.height : 220;
        } else if (activeMode === "notifications") {
            calculatedHeight = NotchConfig.calculateNotificationsHeight(globalNotifModel.count);
        } else if (activeMode === "clipboard") {
            calculatedHeight = (root.clipMod && root.clipMod.calculatedHeight > 0)
                ? root.clipMod.calculatedHeight
                : NotchConfig.calculateClipboardHeight(root.clipMod ? root.clipMod.calculatedCount : 0);
        } else if (activeMode === "hotspot") {
            calculatedHeight = root.loadedExpandedMode === "hotspot" ? (moduleLoader.item?.calculatedHeight ?? 336) : 336;
        } else if (activeMode === "deviceHub") {
            calculatedHeight = root.loadedExpandedMode === "deviceHub" ? (moduleLoader.item?.targetHeight ?? 332) : 332;
        } else if (activeMode === "activities") {
            calculatedHeight = root.loadedExpandedMode === "activities" ? (moduleLoader.item?.targetHeight ?? 148) : 148;
        } else if (activeMode === "recorder") {
            calculatedHeight = root.recMod 
                ? root.recMod.calculatedHeight
                : 270;
        } else if (activeMode === "bluetooth") {
            calculatedHeight = (root.btMod && root.btMod.calculatedHeight)
                ? root.btMod.calculatedHeight
                : (NotchConfig.modeDimensions["bluetooth"] ? NotchConfig.modeDimensions["bluetooth"].height : 280);
        } else if (activeMode === "wifi") {
            calculatedHeight = (root.wifiMod && root.wifiMod.calculatedHeight)
                ? root.wifiMod.calculatedHeight
                : ((root.wifiMod && root.wifiMod.model)
                    ? NotchConfig.calculateWifiHeight(root.wifiMod.activeTab, root.wifiMod.wifiEnabled, root.wifiMod.model.count, root.wifiMod.listViewContentHeight, root.wifiMod.ethernetData !== null)
                    : 380);
        } else if (activeMode === "utility") {
            calculatedHeight = root.utilMod
                ? (root.utilMod.showingQuickSettings ? root.utilMod.quickHeight
                    : root.utilMod.activeSection === "audio" ? root.utilMod.audioPanelHeight
                    : (root.utilMod.activeSection === "nightlight" ? root.utilMod.nightLightPanelHeight
                        : NotchConfig.calculateUtilityHeight(root.utilMod.activeSection)))
                : 400;
        } else if (activeMode === "mixer") {
            calculatedHeight = root.loadedExpandedMode === "mixer" ? (moduleLoader.item?.calculatedHeight ?? 238) : 238;
        } else if (activeMode === "music") {
            calculatedHeight = (root.musicMod && root.musicMod.calculatedHeight) ? root.musicMod.calculatedHeight : NotchConfig.modeDimensions.music.height;
        } else if (activeMode === "pixiv") {
            calculatedHeight = root.loadedExpandedMode === "pixiv" ? (moduleLoader.item?.targetHeight ?? 700) : 700;
        } else if (activeMode === "wallhaven") {
            calculatedHeight = (root.wallhavenMod && root.wallhavenMod.targetHeight > 0) ? root.wallhavenMod.targetHeight : 860;
        } else if (activeMode === "taskmanager") {
            calculatedHeight = (root.taskMgrMod && root.taskMgrMod.calculatedHeight > 0)
                ? root.taskMgrMod.calculatedHeight
                : ((NotchConfig.modeDimensions["taskmanager"] && NotchConfig.modeDimensions["taskmanager"].height !== undefined)
                    ? NotchConfig.modeDimensions["taskmanager"].height
                    : 660);
        } else if (activeMode === "idle") {
            calculatedHeight = NotchConfig.modeDimensions["idle"] ? NotchConfig.modeDimensions["idle"].height : 38;
        } else if (activeMode === "hover") {
            calculatedHeight = NotchConfig.modeDimensions.hover.height;
        } else {
            var hDim = NotchConfig.modeDimensions[activeMode];
            calculatedHeight = (hDim && hDim.height !== undefined) ? hDim.height : NotchConfig.modeDimensions["idle"].height;
        }
        var maxH = (panel && panel.height > 48) ? (panel.height - 48) : 1080;
        return Math.min(maxH, calculatedHeight);
    } 

    readonly property int targetRadius: {
        if (root.isDashMode && Prefs.islandShape !== "capsule")
            return Prefs.islandShape === "squircle" ? 13 : 8;
        if (root.isWorkspacePeeking) return NotchConfig.modeDimensions.idle.radius;
        if ((dashMod && dashMod.isIslandActive) || (root.isScreenshotIslandActive && root.isDashMode)) {
            return 21;
        }
        if (activeMode === "idle") {
            return NotchConfig.modeDimensions["idle"] ? NotchConfig.modeDimensions["idle"].radius : 19;
        }
        if (activeMode === "hover") {
            return NotchConfig.modeDimensions["hover"].radius;
        }
        var rDim = NotchConfig.modeDimensions[activeMode];
        if (activeMode === "utility") return 28;
        if (activeMode === "music") return 26;
        return rDim?.radius ?? NotchConfig.modeDimensions.idle.radius;
    }
    readonly property bool barAttached: Prefs.barAttached
    readonly property int barTopGap: barAttached ? 0 : 8
    readonly property int cornerCurveRadius: root.barAttached ? Math.round(Math.min(18, notch.height * 0.38))
        : Math.max(20, Math.round(notch.bottomLeftRadius * 1.15))

    // OSD Engine
    property string osdType: "volume"
    property int osdValue: 50
    property string previousActiveMode: "idle"
    readonly property bool isOsdMode: activeMode === "osd" || previousActiveMode === "osd"

    function triggerOsd(type, val) {
        root.osdType = type;
        root.osdValue = Math.max(0, Math.min(100, val));
        if (root.utilMod && type === "brightness")
            root.utilMod.displayBrightness = Math.max(0.01, root.osdValue / 100.0);
        if (root.activeMode !== "osd") {
            root.previousActiveMode = root.activeMode;
            root.activeMode = "osd";
        }
        osdHideTimer.restart();
    }

    Timer {
        id: osdResetPrevModeTimer
        interval: 240
        onTriggered: {
            if (root.previousActiveMode === "osd" && root.activeMode !== "osd") {
                root.previousActiveMode = root.activeMode;
            }
        }
    }

    Timer {
        id: osdHideTimer
        interval: NotchConfig.timerOsdHide
        onTriggered: {
            if (root.activeMode === "osd") {
                root.previousActiveMode = "osd";
                root.collapseToIdle();
                osdResetPrevModeTimer.restart();
            }
        }
    }

    Timer {
        id: workspaceSwitchSettleTimer
        interval: NotchConfig.timerWorkspacePeek
        repeat: false
        onTriggered: {
            root.isWorkspacePeeking = false;
        }
    }

    Connections {
        target: typeof Hyprland !== "undefined" ? Hyprland : null
        function onRawEvent(event) {
            var evName = (typeof event === "object" && event !== null) ? event.name : event;
            if (evName === "configreloaded" && root.loadedExpandedMode === "more")
                moduleLoader.item?.refreshBindings()

            // HyprlandData owns fullscreen/focus refreshes, MainDash owns workspace IDs.
            if (evName === "workspace" || evName === "focusedmon" || evName === "workspacev2") {
                if (root.activeMode === "idle") {
                    root.isWorkspacePeeking = true;
                    workspaceSwitchSettleTimer.restart();
                } else if (root.isWorkspacePeeking) {
                    workspaceSwitchSettleTimer.restart();
                }
            }
        }
    }

    // Global Shortcuts
    GlobalShortcut {
        name: "selectLiveCrop"
        onPressed: if (!root.settingsOpen && !root.isScreenshotIslandActive) liveCrop.choose()
    }
    GlobalShortcut {
        name: "peekLiveCrop"
        onPressed: if (!root.settingsOpen && !root.isScreenshotIslandActive) liveCrop.peek()
        onReleased: liveCrop.release()
    }
    GlobalShortcut {
        name: "toggleNotchLauncher"
        onPressed: {
            if (root.activeMode === "launcher") {
                root.collapseToIdle();
            } else {
                root.launchMode("launcher");
            }
        }
    }
    GlobalShortcut { name: "toggleLockscreenNotch"; onPressed: root.launchMode("lockscreen") }
    GlobalShortcut { name: "toggleThemeNotch"; onPressed: root.launchMode("theme") }
    GlobalShortcut { name: "togglePixivNotch"; onPressed: root.launchMode("pixiv") }
    GlobalShortcut { name: "toggleWallpaperNotch"; onPressed: root.launchMode("wallpaper") }
    GlobalShortcut { name: "toggleTransitionNotch"; onPressed: root.launchMode("transition") }
    GlobalShortcut { name: "resetNotchToIdle"; onPressed: { altTab.finish(false); if (root.radialWallOpen && radialWallLoader.item) radialWallLoader.item.closeOverlay(); root.collapseToIdle() } }
    GlobalShortcut { name: "toggleBatteryNotch"; onPressed: root.launchMode("battery") }
    GlobalShortcut { name: "togglePowerMenuNotch"; onPressed: root.launchMode("powermenu") }
    GlobalShortcut { name: "toggleCalendarNotch"; onPressed: root.launchMode("calendar") }
    GlobalShortcut { name: "toggleDeviceHub"; onPressed: root.launchMode("deviceHub") }
    GlobalShortcut { name: "toggleShelfNotch"; onPressed: root.launchMode("shelf") }
    GlobalShortcut { name: "toggleClipboardNotch"; onPressed: root.launchMode("clipboard") }
    GlobalShortcut { name: "toggleNotificationsNotch"; onPressed: root.launchMode("notifications") }
    GlobalShortcut { name: "toggleDndNotch"; onPressed: root.dndEnabled = !root.dndEnabled }
    GlobalShortcut { 
        name: "toggleUtilityNotch"
        onPressed: root.openUtility("", true)
    }
    GlobalShortcut { 
        name: "toggleHoverNotch"
        onPressed: root.launchMode("hover")
    }
    GlobalShortcut { 
        name: "toggleMusicInfoNotch"
        onPressed: {
            if (root.activeMode === "music") {
                root.collapseToIdle();
            } else {
                root.launchMode("music");
            }
        }
    }
    GlobalShortcut { name: "toggleNotesNotch"; onPressed: root.launchMode("notes") }
    GlobalShortcut { name: "toggleCheatsheetNotch"; onPressed: root.launchMode("cheatsheet") }
    GlobalShortcut { name: "toggleTaskManagerNotch"; onPressed: root.launchMode("taskmanager") }
    GlobalShortcut { 
        name: "toggleWifiNotch"
        onPressed: root.launchMode("wifi")
    }
    GlobalShortcut { 
        name: "toggleBluetoothNotch"
        onPressed: root.launchMode("bluetooth")
    }
    GlobalShortcut { 
        name: "toggleRecorderNotch"
        onPressed: root.launchMode("recorder")
    }
    GlobalShortcut {
        name: "togglePomo"
        onPressed: Chrono.pomoToggle()
    }
    GlobalShortcut {
        name: "toggleSettings"
        onPressed: root.settingsOpen = !root.settingsOpen
    }

    GlobalShortcut {
        name: "toggleWidgetSidebar"
        onPressed: WidgetStore.toggleSidebar()
    }

    function openMoreWidgets(): void {
        root.collapseToIdle()
        WidgetStore.openSidebar()
    }
    function showWorkspaceOverview(): void {
        if (!LockConfig.locked) altTab.overview()
    }
    GlobalShortcut { name: "workspaceOverview"; onPressed: root.showWorkspaceOverview() }
    function cycleWindow(delta: int): void {
        if (altTab.standalone) altTab.standalone = false
        if (LockConfig.locked) return
        if (root.activeMode !== "idle" && root.activeMode !== "switcher") root.collapseToIdle()
        altTab.cycle(delta)
    }
    GlobalShortcut { name: "cycleWindowNext"; onPressed: root.cycleWindow(1) }
    GlobalShortcut { name: "cycleWindowPrev"; onPressed: root.cycleWindow(-1) }
    GlobalShortcut { name: "confirmAltRelease"; onPressed: altTab.finish(true) }

    IpcHandler {
        target: "workspaces"
        function overview(): void { root.showWorkspaceOverview() }

        function open(): void {
            if (root.activeMode !== "hover")
                root.switchMode("hover", true);
        }

        function close(): void {
            if (root.activeMode === "hover")
                root.collapseToIdle();
        }

        function toggle(): void {
            if (root.activeMode === "hover")
                close();
            else
                open();
        }
    }

    IpcHandler {
        target: "sidebar"

        function toggle(): string {
            return WidgetStore.toggleSidebar();
        }

        function open(): string {
            return WidgetStore.openSidebar();
        }

        function close(): string {
            return WidgetStore.closeSidebar();
        }
    }

    IpcHandler {
        target: "widgets"

        function toggle(): string {
            return WidgetStore.toggleSidebar();
        }

        function open(): string {
            return WidgetStore.openSidebar();
        }

        function close(): string {
            return WidgetStore.closeSidebar();
        }

        function pin(cardId: string): string {
            const screenName = widgetSidebar.screen ? String(widgetSidebar.screen.name || "") : "";
            return WidgetStore.pinToDesktop(cardId, screenName) ? "OK" : "ERROR";
        }

        function unpin(cardId: string): string {
            return WidgetStore.setContainer(cardId, "sidebar") ? "OK" : "ERROR";
        }

        function returnAll(): string {
            WidgetStore.returnAllToSidebar();
            return "OK";
        }

        function toggleClockStyle(): string {
            WidgetStore.toggleClockStyle();
            return WidgetStore.clockStyle;
        }

        function toggleMusicStyle(): string {
            WidgetStore.toggleMusicStyle();
            return WidgetStore.musicStyle;
        }

        function toggleSide(): string {
            WidgetStore.toggleSidebarSide();
            return WidgetStore.sidebarSide;
        }

        function scrollFraction(frac: real): string {
            return widgetSidebar.scrollDrawer(frac);
        }

        function setOption(cardId: string, key: string, val: string): string {
            let parsed = val;
            if (val === "true") parsed = true;
            else if (val === "false") parsed = false;
            return WidgetStore.setCardOption(cardId, key, parsed) ? "OK" : "ERROR";
        }

        function openMenu(cardId: string): string {
            return WidgetStore.openMenu(cardId);
        }

        function openDesktopMenu(xPos: real, yPos: real): string {
            return WidgetStore.openDesktopMenu(xPos, yPos);
        }
    }

    IpcHandler {
        target: "notch"
        function toggleSettings(): string {
            root.collapseToIdle();
            root.settingsOpen = !root.settingsOpen;
            return "OK";
        }
        function openSettings(): string {
            root.openSettings("");
            return "OK";
        }
        function openSettingsPage(page: string): string {
            root.openSettings(page);
            return "OK";
        }
        function checkSettings(): string {
            return "settingsOpen: " + root.settingsOpen + " page: " + root.initialSettingsPage;
        }
        function getActiveMode(): string {
            return root.activeMode;
        }
        function setCalendarTab(tabName: string): string {
            if (root.calMod) {
                root.calMod.showTab(tabName);
                return "OK: " + root.calMod.tab;
            }
            return "calMod null";
        }
        function openClockTab(tabName: string): string {
            root.openClockTab(tabName);
            return "OK";
        }
        function isOverviewOpen(): string {
            return "" + (typeof GlobalStates !== "undefined" ? GlobalStates.overviewOpen : false);
        }
        function replayPower(): string {
            return mainDash.replayPower();
        }
        function replayBluetooth(): string {
            return mainDash.replayBluetooth();
        }
        function getLauncherDebug(): string {
            var sm = root.launcherMod;
            var si = sm ? sm.searchInput : null;
            var ar = sm && sm.searchWidget ? sm.searchWidget.appResults : null;
            return "activeMode=" + root.activeMode
                 + " targetW=" + root.targetWidth
                 + " targetH=" + root.targetHeight
                 + " notchW=" + notch.width
                 + " notchH=" + notch.height
                 + " launcherMod=" + (sm ? "exists" : "null")
                 + " siFocus=" + (si ? si.focus : "null")
                 + " siActiveFocus=" + (si ? si.activeFocus : "null")
                 + " overviewOpen=" + (typeof GlobalStates !== "undefined" ? GlobalStates.overviewOpen : "null")
                 + " realResults=" + (sm && sm.searchWidget ? sm.searchWidget.realResultCount : "null")
                 + " arCount=" + (ar ? ar.count : "null")
                 + " arIndex=" + (ar ? ar.currentIndex : "null")
                 + " isFs=" + root.isWindowFullscreen
                 + " nh=" + root.notchHidden
                 + " hw=" + HyprlandData.monitorHasWindow(Hyprland.focusedMonitor?.name ?? "");
        }
        function activate(): string {
            if (root.activeMode === "clipboard" && root.clipMod && typeof root.clipMod.activateSelected === "function") {
                return "res=" + root.clipMod.activateSelected();
            }
            if (root.activeMode === "launcher" && root.launcherMod && typeof root.launcherMod.activateSelected === "function") {
                return "res=" + root.launcherMod.activateSelected();
            }
            return "no target";
        }
        function navDown(): string {
            if (root.activeMode === "clipboard" && root.clipMod && typeof root.clipMod.navDown === "function") {
                return "res=" + root.clipMod.navDown();
            }
            if (root.activeMode === "launcher" && root.launcherMod && root.launcherMod.searchWidget && root.launcherMod.searchWidget.searchKeyRouter) {
                return "res=" + root.launcherMod.searchWidget.searchKeyRouter.dispatch("navigateDown");
            }
            return "no router";
        }
        function navUp(): string {
            if (root.activeMode === "clipboard" && root.clipMod && typeof root.clipMod.navUp === "function") {
                return "res=" + root.clipMod.navUp();
            }
            if (root.activeMode === "launcher" && root.launcherMod && root.launcherMod.searchWidget && root.launcherMod.searchWidget.searchKeyRouter) {
                return "res=" + root.launcherMod.searchWidget.searchKeyRouter.dispatch("navigateUp");
            }
            return "no router";
        }
        function switchMode(mode: string): string {
            root.launchMode(mode);
            return "OK";
        }
        function navigateBack(): string {
            root.navigateBack();
            return "OK";
        }
        function collapse(): string {
            root.collapseToIdle();
            return "OK";
        }
        function collapseToIdle(): string {
            root.collapseToIdle();
            return "OK";
        }
        function triggerOsd(type: string, value: string): string {
            var v = parseInt(value);
            if (!isNaN(v)) {
                root.triggerOsd(type, v);
            }
            return "OK";
        }
        function openUtility(subpage: string): string {
            root.openUtility(subpage || "", true);
            return "OK";
        }
        function search(query: string): string {
            root.openedViaShortcut = true;
            var q = query || "";
            if (typeof GlobalStates !== "undefined") {
                GlobalStates.overviewOpen = true;
            }
            if (root.activeMode === "launcher" && root.launcherMod) {
                root.launcherMod.processSearch(q);
                root.launcherMod.searchInput.forceActiveFocus();
            } else {
                root.pendingSearchQuery = q;
                root.switchMode("launcher", true);
                if (root.pendingSearchQuery !== "" && root.launcherMod) {
                    root.launcherMod.processSearch(root.pendingSearchQuery);
                    root.pendingSearchQuery = "";
                }
            }
            return "OK";
        }
        function reloadShell(): string {
            // Reply before the current IPC handler is replaced.
            Qt.callLater(() => Quickshell.reload(false));
            return "OK";
        }
        function reloadTheme(): string {
            Theme.reload();
            return "OK";
        }
        function toggleMusic(): string {
            if (root.activeMode === "music") {
                root.collapseToIdle();
            } else {
                root.switchMode("music", true);
            }
            return "OK";
        }
        function toggleMiniPlayer(): bool {
            miniPlayer.toggle(MprisController.activePlayer?.dbusName ?? "");
            return miniPlayer.isOpen;
        }
        function openMiniPlayer(): string {
            miniPlayer.open(MprisController.activePlayer?.dbusName ?? "");
            if (root.activeMode === "music") root.collapseToIdle();
            return "OK";
        }
        function closeMiniPlayer(): string {
            miniPlayer.close();
            return "OK";
        }
        function resetMiniPlayer(): string {
            miniPlayer.resetPosition();
            return "OK";
        }
        function toggleMiniPlayerCompact(): bool {
            miniPlayer.toggleCompact();
            return miniPlayer.isCompact;
        }
        function dockMiniPlayerBarLeft(): string {
            miniPlayer.dockBarLeft();
            if (root.activeMode === "music") root.collapseToIdle();
            return "OK";
        }
        function backToMediaBubble(): string {
            miniPlayer.backToBubble();
            return "OK";
        }
        function getMiniPlayerState(): string {
            return miniPlayer.getState();
        }
        function toggleTaskExpand(pidStr: string): string {
            if (root.activeMode !== "taskmanager") root.switchMode("taskmanager", true);
            var pid = parseInt(pidStr);
            if (!isNaN(pid) && root.taskMgrMod) {
                root.taskMgrMod.toggleExpand(pid);
                return "OK";
            }
            return "ERROR";
        }
        function toggleTaskResource(idxStr: string): string {
            if (root.activeMode !== "taskmanager") root.switchMode("taskmanager", true);
            var idx = parseInt(idxStr);
            if (!isNaN(idx) && root.taskMgrMod) {
                root.taskMgrMod.toggleResourceDetail(idx);
                return "OK";
            }
            return "ERROR";
        }
        function toggleTaskDetail(pidStr: string): string {
            if (root.activeMode !== "taskmanager") root.switchMode("taskmanager", true);
            var pid = parseInt(pidStr);
            if (!isNaN(pid) && root.taskMgrMod) {
                root.taskMgrMod.toggleDetail(pid);
                return "OK";
            }
            return "ERROR";
        }
        function toggleBtExpand(address: string): string {
            if (root.activeMode !== "bluetooth") root.switchMode("bluetooth", true);
            if (root.btMod) {
                root.btMod.expandedKey = (root.btMod.expandedKey === address) ? "" : address;
                return "OK";
            }
            return "ERROR";
        }
        function searchTask(query: string): string {
            if (root.activeMode !== "taskmanager") root.switchMode("taskmanager", true);
            if (root.taskMgrMod && root.taskMgrMod.searchInput) {
                root.taskMgrMod.searchInput.text = query || "";
                return "OK";
            }
            return "ERROR";
        }
        function setTaskTab(tabStr: string): string {
            if (root.activeMode !== "taskmanager") root.switchMode("taskmanager", true);
            var t = parseInt(tabStr);
            if (!isNaN(t) && root.taskMgrMod) {
                root.taskMgrMod.activeTab = t;
                root.taskMgrMod.applyFilterAndSort(true);
                return "OK";
            }
            return "ERROR";
        }
        function setTaskSort(field: string): string {
            if (root.activeMode !== "taskmanager") root.switchMode("taskmanager", true);
            if (root.taskMgrMod) {
                if (root.taskMgrMod.sortField === field) {
                    root.taskMgrMod.sortAsc = !root.taskMgrMod.sortAsc;
                } else {
                    root.taskMgrMod.sortField = field;
                    root.taskMgrMod.sortAsc = (field === "name");
                }
                root.taskMgrMod.applyFilterAndSort(true);
                return "OK";
            }
            return "ERROR";
        }
        function getTargetHeight(): string {
            return "" + root.targetHeight + " mode: " + root.activeMode;
        }
        function toggleMusicPanel(panelName: string): string {
            if (root.activeMode !== "music") root.switchMode("music", true);
            if (root.musicMod) {
                root.musicMod.togglePanel(panelName);
            } else {
                root.requestedMusicPanel = panelName;
            }
            return "OK";
        }
        function toggleRecorder(): string {
            root.switchMode("recorder", true);
            return "OK";
        }
        function setScreenRecording(active: bool): string {
            if (active) {
                root.startRecording(false);
            } else {
                root.stopRecording();
            }
            return "OK";
        }
        function showScreenshot(filePath: string): string {
            root.triggerScreenshotHub(filePath);
            return "OK";
        }
        function arrangeIsland(): void { root.arrangeIsland(); }
        function annotate(): string { return root.toggleAnnotation(); }
        function showSnip(filePath: string, outputName: string): string {
            if (root.activeMode === "scrollShot") return "BUSY";
            root.dismissScreenshotIsland();
            if (liveInk.active) return "BUSY";
            return screenSnip.open(filePath, outputName) ? "OK" : "BUSY";
        }
        function dismissScreenshotIsland(): string {
            root.dismissScreenshotIsland();
            return "OK";
        }
        function toggleDnd(): string {
            root.dndEnabled = !root.dndEnabled;
            return root.dndEnabled ? "DND Enabled" : "DND Disabled";
        }
        function startPomo(minutes: int, mode: string): string {
            const phase = mode === "short_break" ? "short" : mode === "long_break" ? "long" : "focus";
            if (phase === "focus") Chrono.pomoRound = 0;
            Chrono.pomoBegin(phase, minutes > 0 ? minutes : Chrono.phaseMinutes(phase));
            return "OK";
        }
        function stopPomo(): string {
            Chrono.pomoStop();
            return "OK";
        }
        function pausePomo(): string {
            if (Chrono.pomoRunning) Chrono.pomoToggle();
            return "OK";
        }
        function resumePomo(): string {
            if (Chrono.pomoActive && !Chrono.pomoRunning) Chrono.pomoToggle();
            return "OK";
        }
        function togglePomo(): string {
            Chrono.pomoToggle();
            return "OK";
        }
    }

    // Native Hyprland focus grabber (disabled to prevent background window focus changes from collapsing popups)
    HyprlandFocusGrab {
        id: focusGrab
        active: false
        windows: [panel]
        onCleared: {
            root.collapseToIdle();
        }
    }

    readonly property alias appDock: desktopDock
    DesktopModules.Pocket {
        dock: desktopDock
        locked: root.recognitionLocked
        suppressed: root.isWindowFullscreen || root.isScreenshotIslandActive
    }
    DesktopModules.MediaMiniPlayer {
        id: miniPlayer
        locked: root.recognitionLocked
        barLeftAnchorX: Math.max(192, notchContainer.x + notch.x - panel.activityBubbleGap)
        barLeftCenterY: notchContainer.y + notch.y + Math.min(NotchConfig.hoverHeight, Math.max(NotchConfig.idleHeight, notch.height)) / 2
        barLeftHeight: 32
        barLeftMaxWidth: Math.max(168, Math.min(276, notchContainer.x + notch.x - panel.activityBubbleGap - 16))
        barVisible: root.isDashMode && !root.notchHidden && (!notch.panelMotion || modulesContainer.expansion < 0.18)
        barLeftHidden: root.notchHidden
        barSurfaceColor: root.notchSurfaceColor
        glassActive: root.compositorGlassLayerActive
        glassTintOpacity: root.barGlassTintOpacity
        suppressed: root.isWindowFullscreen || root.isScreenshotIslandActive || root.activeMode === "music"
        onReattachRequested: {
            miniPlayer.close();
            root.switchMode("music", true);
        }
        onOpenMusicRequested: {
            root.switchMode("music", true);
        }
    }
    DesktopDock {
        id: desktopDock
        visible: Prefs.dockEnabled && apps.length > 0 && !root.isWindowFullscreen && !LockConfig.locked
        suppressed: !visible
        occupied: HyprlandData.monitorHasWindow(screen?.name ?? Hyprland.focusedMonitor?.name ?? "")
    }

    // Keep the tiling gap at the top even when the bar dodges windows.
    // Scrolling windows otherwise reach the top edge when no bar is reserved.
    PanelWindow {
        id: reservationPanel
        visible: true
        readonly property int reservedHeight: root.isWindowFullscreen ? 0
            : Prefs.barAutoHide ? 14
            : NotchConfig.baseExclusiveZone + root.barTopGap + bottomGap
        // Hyprland already adds 6 physical pixels above tiled windows (5 at 1.2×).
        readonly property int bottomGap: Math.max(0, root.barTopGap - Math.round(6 / Screen.devicePixelRatio))
        anchors {
            top: true
            left: true
            right: true
        }
        implicitHeight: reservedHeight
        exclusiveZone: reservedHeight
        color: "transparent"
        WlrLayershell.namespace: "notch-reserve"
        mask: Region {}
    }

    // Modern hardware display rounded corners (Liquid Retina aesthetic, 100% click-through)
    // Variants {
    //     model: Quickshell.screens
    //
    //     ScreenCorners {
    //         required property var modelData
    //         screen: modelData
    //         cornerRadius: 16
    //         cornerColor: "#000000"
    //     }
    // }

    // Main Notch Panel
    PanelWindow {
        id: panel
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

        DesktopModules.WallpaperAudition {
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

        WlrLayershell.keyboardFocus: (root.activeMode === "liveCrop" || root.activeMode === "scrollShot") && !root.settingsOpen ? WlrKeyboardFocus.None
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
                    fragmentShader: Qt.resolvedUrl("shaders/MediaShoulder.frag.qsb")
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

                    DesktopModules.LiveCrop {
                        id: liveCrop
                        anchors.fill: parent
                        visible: root.loadedExpandedMode === "liveCrop"
                        expanded: root.activeMode === "liveCrop"
                        locked: LockConfig.locked
                        canSelect: root.isDashMode && !root.settingsOpen && !root.isScreenshotIslandActive
                        onRequested: root.switchMode("liveCrop", true)
                        onDismissed: root.collapseToIdle()
                    }
                    DesktopModules.WindowSwitcher {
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
                                        miniPlayer.open(bus);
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
                        source: (root.activeMode === "osd") ? Qt.resolvedUrl("modules/Osd.qml") : ""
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

        ActivityStatus {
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

                source: root.settingsOpen ? Qt.resolvedUrl(root.initialSettingsPage === "appearance"
                    ? "modules/AppearanceStudio.qml" : "modules/SettingsWindow.qml") : ""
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

    WidgetDesktopHost {
        id: widgetDesktopHost
        notchRoot: root
    }

    WidgetSidebarWindow {
        id: widgetSidebar
        notchRoot: root
    }

    LazyLoader {
        id: radialWallLoader
        active: root.radialWallOpen || root.radialWallKeepAlive
        RadialFanWallpaperPicker {
            shellRoot: root
            Component.onCompleted: {
                if (root.radialWallOpen) open = true;
            }
            onPickerClosed: {
                root.radialWallOpen = false;
                root.radialWallKeepAlive = false;
            }
            onSwitchToCarouselRequested: {
                root.radialWallOpen = false;
                root.radialWallKeepAlive = false;
                Qt.callLater(() => root.commitMode("wallpaper", true));
            }
        }
    }

    IrisLockManager {
        id: irisLock
        recordingActive: root.isScreenRecording
        notifModel: globalNotifModel
        dndEnabled: root.dndEnabled
        onToggleDndRequested: root.dndEnabled = !root.dndEnabled
        onDismissNotificationRequested: (index, notifObj) => {
            if (notifObj) notifObj.dismiss();
            if (index >= 0 && index < globalNotifModel.count) globalNotifModel.remove(index);
        }
        onClearNotificationsRequested: {
            for (let i = 0; i < globalNotifModel.count; ++i) {
                const item = globalNotifModel.get(i);
                if (item && item.notifObj) item.notifObj.dismiss();
            }
            globalNotifModel.clear();
        }
    }

    IpcHandler {
        target: "lock"
        function lock(): string {
            root.collapseToIdle();
            irisLock.lock();
            return "LOCKED";
        }
        function edit(): string {
            root.collapseToIdle();
            if (LockConfig.editing) {
                LockConfig.editing = false;
                LockConfig.selection = "";
                return "EDIT_CLOSED";
            }
            irisLock.openEditor();
            return "EDITING";
        }
        function preview(open: bool): string {
            root.collapseToIdle();
            irisLock.togglePreview(open);
            return open ? "PREVIEW_ON" : "PREVIEW_OFF";
        }
        function status(): string {
            return LockConfig.locked ? "locked" : (LockConfig.editing ? "editing" : "unlocked");
        }
    }
}
