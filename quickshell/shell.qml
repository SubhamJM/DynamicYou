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
import "features/ruler" as Ruler
import "core" as Core
import "surfaces" as Surfaces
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

    Ruler.Controller {
        id: rulerLoader
        blocked: LockConfig.locked || screenSnip.busy || liveInk.active
            || ImageText.regionActive || liveCrop.choosing || root.activeMode === "scrollShot"
        onBeforeOpen: if (root.activeMode === "launcher" || root.activeMode === "more") root.collapseToIdle()
    }

    function toggleScreenRuler(): string { return rulerLoader.toggle() }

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
    readonly property alias activityStatus: panel.liveStatusItem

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
        // The caller is popped before the outgoing page finishes its exit.
        if (pageExit.running && modulesContainer.exitDirection === -1) return;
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
        if (pageExit.running && modulesContainer.pendingPage === newMode) return;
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

    readonly property Core.FeatureRegistry features: Core.FeatureRegistry { host: root }

    function featureSource(route) {
        const path = features.lookup(route)?.source
        return path ? Qt.resolvedUrl(path) : ""
    }

    function getModuleSource(mode) {
        const path = features.lookup(mode)?.page
        return path ? Qt.resolvedUrl(path) : ""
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
    readonly property alias wallpaperAudition: panel.auditionItem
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

    Core.Shortcuts {
        host: root
        ink: liveInk
        snip: screenSnip
        radial: radialWallLoader
    }

    function openMoreWidgets(): void {
        root.collapseToIdle()
        WidgetStore.openSidebar()
    }
    function showWorkspaceOverview(): void {
        if (!LockConfig.locked) altTab.overview()
    }
    function cycleWindow(delta: int): void {
        if (altTab.standalone) altTab.standalone = false
        if (LockConfig.locked) return
        if (root.activeMode !== "idle" && root.activeMode !== "switcher") root.collapseToIdle()
        altTab.cycle(delta)
    }

    ShellIpc {
        host: root
        ink: liveInk
        snip: screenSnip
        sidebar: widgetSidebar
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
    // Keep reloadable state under ShellRoot. In Quickshell 0.3.2, reloading
    // PersistentProperties inside a layer window can crash during window handoff.
    PersistentProperties {
        id: pocketPlacement
        reloadableId: "pocket"
        property string edge: "right"
        property real xFrac: 1.0
        property real yFrac: 0.42
    }
    DesktopModules.Pocket {
        props: pocketPlacement
        dock: desktopDock
        locked: root.recognitionLocked
        suppressed: root.isWindowFullscreen || root.isScreenshotIslandActive
    }
    PersistentProperties {
        id: playerPlacement
        reloadableId: "mediaMiniPlayer"
        property bool open: false
        property string edge: "free"
        property real xFrac: 0.96
        property real yFrac: 0.90
        property bool compact: false
        property bool desktopOnly: false
        property int pinHome: 0
        property bool lyrics: false
        property int preferredWidth: 384
        property string pinnedPlayer: ""
    }
    DesktopModules.MediaMiniPlayer {
        props: playerPlacement
        id: miniPlayer
        locked: root.recognitionLocked
        barLeftAnchorX: Math.max(192, notchContainer.x + notch.x - panel.activityBubbleGap)
        barLeftCenterY: notchContainer.y + notch.y + Math.min(NotchConfig.hoverHeight, Math.max(NotchConfig.idleHeight, notch.height)) / 2
        barLeftHeight: 32
        barLeftMaxWidth: Math.max(168, Math.min(276, notchContainer.x + notch.x - panel.activityBubbleGap - 16))
        // Keep the pill on the same animated edge through Music open/close.
        barVisible: !root.notchHidden && (root.isDashMode || root.activeMode === "music")
            && notchContainer.x + notch.x - panel.activityBubbleGap >= 184
        barLeftHidden: root.notchHidden
        barSurfaceColor: root.notchSurfaceColor
        glassActive: root.compositorGlassLayerActive
        glassTintOpacity: root.barGlassTintOpacity
        suppressed: root.isWindowFullscreen || root.isScreenshotIslandActive
            || (root.activeMode === "music" && !miniPlayer.isBarLeft)
        onReattachRequested: {
            miniPlayer.close();
            root.switchMode("music", true);
        }
        onOpenMusicRequested: {
            if (root.activeMode === "music") root.collapseToIdle();
            else root.switchMode("music", true);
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

    Surfaces.NotchPanel {
        id: panel
        host: root
        desktopDock: root.appDock
        miniPlayer: root.playerWindow
        rulerLoader: root.measurement
    }

    readonly property alias playerWindow: miniPlayer
    readonly property alias measurement: rulerLoader
    readonly property alias altTab: panel.altTabItem
    readonly property alias dripNotifications: panel.dripNotificationsItem
    readonly property alias liveCrop: panel.liveCropItem
    readonly property alias mainDash: panel.mainDashItem
    readonly property alias moduleLoader: panel.moduleLoaderItem
    readonly property alias modulesContainer: panel.modulesContainerItem
    readonly property alias notch: panel.notchItem
    readonly property alias notchContainer: panel.notchContainerItem
    readonly property alias notchHoverHandler: panel.notchHoverHandlerItem
    readonly property alias pageExit: panel.pageExitItem
    readonly property alias pageReveal: panel.pageRevealItem
    readonly property alias settingsModalLoader: panel.settingsModalLoaderItem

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
