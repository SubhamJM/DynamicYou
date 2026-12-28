pragma Singleton
import QtQuick
import Quickshell
import qs

QtObject {
    id: config

    // ==========================================
    // 1. SHARED MOTION CURVES
    // ==========================================
    // Keep the panel inside its target bounds, including when reversing direction.
    readonly property var fluidCurve: [0.22, 0.76, 0.20, 1, 1, 1]
    readonly property var curveMorph: Prefs.fluidMotion ? fluidCurve : [0.22, 0.72, 0.24, 1, 1, 1]
    readonly property var curveAccel: [0.32, 0.0, 0.24, 1.0, 1, 1]

    // Emphasized deceleration for short effects.
    readonly property var curveDecel: [0.05, 0.7, 0.1, 1, 1, 1]

    // Gentle expressive spatial curve (for micro-controls like pills & indicators)
    readonly property var curveSpatial: Prefs.fluidMotion ? fluidCurve : [0.28, 1.12, 0.22, 1.0, 1, 1]

    // Non-overshooting smooth effects curve for fades, colors, and opacity transitions
    readonly property var curveEffects: [0.25, 0.1, 0.25, 1.0, 1, 1]

    // Backward-compatibility alias
    readonly property var motionCurve: curveMorph

    // ==========================================
    // 2. CONTEXTUAL & INTUITION-BASED ANIMATION DURATIONS (ms)
    // ==========================================
    // Opening / expansion.
    readonly property int animNotchEnter: 280

    readonly property var curveFloating: curveAccel
    readonly property var curveBarStretch: [0.22, 1.0, 0.36, 1.0, 1, 1]
    readonly property int animBarStretch: 230
    readonly property var curvePanelOpen: curveMorph
    readonly property var curvePanelSwitch: Prefs.fluidMotion ? fluidCurve : [0.26, 0.48, 0.20, 1, 1, 1]
    readonly property int animFloatingOpen: 295
    readonly property int animFloatingClose: 215
    readonly property int animFloatingSwitch: 255

    // Closing / collapse to idle.
    readonly property int animNotchExit: 215

    // Keep the frame and content on the same timing during a direct switch.
    readonly property int animNotchSwitch: 255
    readonly property int animContentSwitch: 220

    // OSD Toast mode: Snappy compact toast morph (180ms)
    readonly property int animOsdMorph: 185

    // Content fade-in when expanding: blooms smoothly alongside the frame
    readonly property int animContentEnter: 210

    // Content fade-out when closing: dissolves cleanly before the frame narrows
    readonly property int animContentExit: 105

    // Dash idle layer fade transitions
    readonly property int animDashEnter: 190
    readonly property int animDashExit: 100

    // Backward compatibility aliases
    readonly property int animNotchResize: 360
    readonly property int animDashFade: 120
    readonly property int animModulesFade: 220
    readonly property int animColor: 150
    readonly property int animScale: 140

    // ==========================================
    // 3. AUTO-COLLAPSE & POPUP TIMERS (ms)
    // ==========================================
    readonly property int timerAutoCollapse: 115    // Allow a brief pointer excursion across the shoulders
    readonly property int timerNotifPopup: 4000     // How long the notification popup island remains visible
    readonly property int timerStartupGrace: 600    // Grace window on startup to suppress notification replays
    readonly property int timerOsdSettle: 150       // OSD transition settle debounce
    readonly property int timerOsdHide: 1200        // Inactivity timeout to auto-hide OSD bar
    readonly property int timerWorkspacePeek: 900  // Duration to show workspaces on workspace switch
    readonly property int timerBtPopup: 2700        // Duration for Bluetooth connect island popup
    readonly property int timerPowerPopup: 2700     // Duration for Power/Charging connected island popup
    readonly property int timerNetPopup: 1500       // Duration for Network handoff island popup
    readonly property int timerIslandText: 3500     // Duration for Island textual info labels
    readonly property int timerFullscreenHideGrace: 250 // Duration before auto-hiding when leaving top hover in fullscreen
    readonly property string scriptsDir: {
        var localPath = Qt.resolvedUrl("scripts").toString().replace(/^file:\/\//, "");
        return (localPath && localPath.length > 0) ? localPath : ((Quickshell.env("HOME") || "") + "/.config/quickshell/scripts");
    }

    // ==========================================
    // 4. STATIC NOTCH BASE DIMENSIONS
    // ==========================================
    readonly property int idleHeight: Prefs.barAttached ? 40 : 36
    readonly property int hoverHeight: idleHeight + 4
    readonly property int baseExclusiveZone: modeDimensions.idle.height     // Wayland layer shell exclusive reservation

    readonly property var modeDimensions: ({
        "idle":          { width: 180, height: idleHeight, radius: idleHeight / 2 },
		"hover":         { width: 440, height: hoverHeight, radius: hoverHeight / 2 },
		"switcher":      { width: 800, height: 420, radius: 22 },
        "launcher":      { width: 476, height: 208, radius: 24 },
        "theme":         { width: 600, height: 184, radius: 24 },
        "wallpaper":     { width: 880, height: 453, radius: 24 },
        "wallsort":      { width: 488, height: 298, radius: 28 },
        "lockscreen":    { width: 880, height: 360, radius: 24 },
        "transition":    { width: 680, height: 386, radius: 26 },
        "osd":           { width: 340, height: 40,  radius: 20 },
        "hotspot":       { width: 460, height: 336, radius: 28 },
        "wifi":          { width: 408, height: 442, radius: 28 },
        "bluetooth":     { width: 408, height: 442, radius: 28 },
        "recorder":      { width: 408, height: 280, radius: 28 },
        "battery":       { width: 440, height: 320, radius: 18 },
        "powermenu":     { width: 536, height: 164, radius: 24 },
        "calendar":      { width: 740, height: 504, radius: 26 },
        "deviceHub":     { width: 462, height: 332, radius: 24 },
        "anime":         { width: 544, height: 616, radius: 24 },
        "activities":    { width: 428, height: 148, radius: 24 },
        "shelf":         { width: 650, height: 362, radius: 24 },
        "clipboard":     { width: 480, height: 500, radius: 24 },
        "translate":     { width: 680, height: 395, radius: 24 },
        "imageText":     { width: 480, height: 335, radius: 24 },
        "utility":       { width: 408, height: 452, radius: 28 },
        "music":         { width: 344, height: 586, radius: 26 },
        "scrollShot":    { width: 500, height: 62, radius: 23 },
        "more":          { width: 742, height: 616, radius: 22 },
        "developer":     { width: 760, height: 434, radius: 22 },
        "phone":         { width: 408, height: 274, radius: 22 },
        "mixer":         { width: 456, height: 402, radius: 22 },
        "ambient":       { width: 444, height: 402, radius: 22 },
        "recognize":     { width: 404, height: 288, radius: 22 },
        "profiles":      { width: 570, height: 410, radius: 22 },
        "notes":         { width: 680, height: 480, radius: 22 },
        "cheatsheet":    { width: 800, height: 440, radius: 22 },
        "notifications": { width: 440, height: 380, radius: 22 },
        "pixiv":         { width: 820, height: 700, radius: 24 },
        "wallhaven":     { width: 820, height: 860, radius: 24 },
        "taskmanager":   { width: 900, height: 660, radius: 22 }
    })

    function revealBetween(value, start, end) {
        const progress = Math.max(0, Math.min(1, (value - start) / (end - start)));
        return progress * progress * (3 - 2 * progress);
    }

    function popupOpenDuration(width, height) {
        const span = Math.max(height, width * 0.55);
        return Math.max(250, Math.min(320, animNotchEnter + Math.round((span - 380) * 0.10)));
    }

    function popupReveal(mode, width, height, inset, surfaceWidth, surfaceHeight) {
        const widthRatio = surfaceWidth / Math.max(1, width);
        const heightRatio = surfaceHeight / Math.max(1, height);
        switch (mode) {
        case "theme":
        case "wallpaper":
        case "lockscreen":
        case "transition":
        case "switcher":
            return Math.min(revealBetween(widthRatio, 0.50, 0.90), revealBetween(heightRatio, 0.40, 0.86));
        case "powermenu":
            return Math.min(revealBetween(widthRatio, 0.48, 0.88), revealBetween(heightRatio, 0.38, 0.84));
        default:
            const start = Math.min(height * 0.42, inset + 32);
            const end = Math.max(start + 1, Math.min(height * 0.82, inset + 125));
            return Math.min(revealBetween(widthRatio, 0.44, 0.88), revealBetween(surfaceHeight, start, end));
        }
    }

    function calculateUtilityHeight(activeSection) {
        if (activeSection === "settings") return 78 + 6 * 36;
        if (activeSection === "audio") return 400;
        if (activeSection === "vpn") return 300;
        if (activeSection === "nightlight") return 448;
        return modeDimensions.utility.height;
    }

    // ==========================================
    // 5. DYNAMIC HEIGHT CALCULATORS
    // ==========================================
    // Notification banner active in Dash mode
    readonly property int heightNotifBanner: 54

    // Dynamic Module Heights (Min / Max bounds and per-item multipliers)
    function calculateNotificationsHeight(count) {
        if (count === 0) return 220;
        return Math.min(540, Math.max(220, 82 + (count * 120)));
    }

    function calculateClipboardHeight(count) {
        if (count === 0) return 260;
        return Math.min(540, Math.max(280, 110 + (count * 64)));
    }

    function calculateLauncherHeight(count, allAppsLength, browsing = false) {
        if (browsing) return 215;
        if (count <= 0) return 140;
        if (count === 1) return 170;
        if (count === 2) return 236;
        if (count === 3) return 286;
        if (count === 4) return 336;
        if (count === 5) return 386;
        if (count === 6) return 416;
        return 436;
    }

    function calculateRecorderHeight(hasLastRecording, isRecording) {
        var base = isRecording ? 162 : 174;
        var cardH = hasLastRecording ? 68 : 38;
        return base + cardH + 28;
    }

    function calculateBluetoothHeight(devices, stateMap) {
        var btCount = devices ? (devices.count !== undefined ? devices.count : devices.length) : 0;
        if (btCount === 0) return 285;

        var listItemsHeight = 0;
        for (var i = 0; i < btCount; i++) {
            var dev = (devices.get) ? devices.get(i) : devices[i];
            var devMac = dev ? (dev.mac || "") : "";
            var expanded = devMac && stateMap && stateMap[devMac] && stateMap[devMac].isExpanded;
            listItemsHeight += (expanded ? 92 : 50) + 6;
        }
        return Math.min(540, Math.max(240, 140 + listItemsHeight + 12));
    }

    function calculateWifiHeight(activeTab, wifiEnabled, modelCount, listContentHeight, hasEthernet) {
        if (!wifiEnabled) return 220;
        if (modelCount === 0) return hasEthernet ? 280 : 230;
        var base = hasEthernet ? 120 : 80;
        var effectiveList = (listContentHeight > 0) ? listContentHeight : (modelCount * 56);
        var dynamicListHeight = Math.min(400, Math.max(120, effectiveList));
        return Math.min(520, Math.max(hasEthernet ? 300 : 260, base + dynamicListHeight));
    }

    function calculateTaskManagerHeight(activeTab, modelCount, listContentHeight) {
        return 620;
    }

    // ==========================================
    // 6. NOTCH SHADOW CONFIGURATION
    // ==========================================
    readonly property bool shadowEnabled: Prefs.materialElevation !== "flat"
    readonly property color shadowColor: Qt.tint("#000000", Qt.alpha(Theme.accent, 0.055))
    readonly property real shadowOpacity: Prefs.materialElevation === "pop" ? 0.68 : Theme.raised ? 0.43 : 0.32
    readonly property real surfaceShadowBlur: Prefs.materialElevation === "pop" ? 1 : Theme.raised ? 16 : 10
    readonly property real shadowBlur: 0.30
    readonly property real shadowVerticalOffset: Prefs.materialElevation === "pop" ? 5 : Theme.raised ? 4 : 2
    readonly property real shadowHorizontalOffset: 0
}

