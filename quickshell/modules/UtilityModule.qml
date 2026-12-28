import "ButtonShape.js" as ButtonShape
import QtQuick
import "AudioDevices.js" as AudioDevices
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import qs.modules.common
import qs.services
import "../"
import "matusnip" as Matus
import "matusctrl" as MatusCtrl
import "SkwdTransitions.js" as Skwd

Item {
    id: utilModule
    Layout.fillWidth: true
    Layout.fillHeight: true
    focus: true
    Keys.onEscapePressed: (event) => {
        if (utilModule.activeSection !== "") {
            utilModule.navigateBack();
        } else {
            root.collapseToIdle();
        }
        event.accepted = true;
    }

    // ========================================================
    // STATE PROPERTIES & CONTROLS
    // ========================================================
    property string activeSection: "" // "" (main), "settings", "audio", "vpn", "nightlight"
    property string quickDetail: ""
    function navigateBack() {
        if (quickDetail) quickDetail = "";
        else activeSection = "";
    }
    readonly property bool resizingRows: showingQuickSettings && !!quickSettingsContainer.item?.resizingRows
    property string dockTab: "icons" // "icons" | "glass"
    readonly property var dockGlassFactory: ({
        blur: 13, tint: 0, bevel: 64, depth: 210, ior: 152, dispersion: 40, bulge: 5, adapt: 35, rim: 100
    })
    readonly property var dockGlassPresets: ({
        liquid: ({}),
        clear: { blur: 4, tint: 16, adapt: 60 },
        soft: { blur: 30, tint: 44, dispersion: 20 },
        frosted: { blur: 48, tint: 54, depth: 140, dispersion: 0, bulge: 0 },
        drop: { blur: 8, bevel: 96, depth: 260, ior: 170, bulge: 9 }
    })
    function dockPresetValues(name) {
        return Object.assign({}, utilModule.dockGlassFactory, utilModule.dockGlassPresets[name] || ({}));
    }
    function applyDockGlassPreset(name) {
        const vals = utilModule.dockPresetValues(name);
        Prefs.dockGlassEnabled = true;
        Prefs.dockGlassBlur = vals.blur;
        Prefs.dockGlassTint = vals.tint;
        Prefs.dockGlassBevel = vals.bevel;
        Prefs.dockGlassDepth = vals.depth;
        Prefs.dockGlassIor = vals.ior;
        Prefs.dockGlassDispersion = vals.dispersion;
        Prefs.dockGlassBulge = vals.bulge;
        Prefs.dockGlassAdapt = vals.adapt;
        Prefs.dockGlassRim = vals.rim;
    }
    function isDockGlassPreset(name) {
        if (!Prefs.dockGlassEnabled) return false;
        const vals = utilModule.dockPresetValues(name);
        return Prefs.dockGlassBlur === vals.blur
            && Prefs.dockGlassTint === vals.tint
            && Prefs.dockGlassBevel === vals.bevel
            && Prefs.dockGlassDepth === vals.depth
            && Prefs.dockGlassIor === vals.ior
            && Prefs.dockGlassDispersion === vals.dispersion
            && Prefs.dockGlassBulge === vals.bulge
            && Prefs.dockGlassAdapt === vals.adapt
            && Prefs.dockGlassRim === vals.rim;
    }
    readonly property int quickHeight: 70 + (quickSettingsContainer.item?.contentHeight ?? 0)
    readonly property bool showingQuickSettings: activeSection === "settings"
    onActiveSectionChanged: {
        quickDetail = "";
        const page = activeSection === "audio" ? audioSubviewContainer
            : activeSection === "vpn" ? vpnSubviewContainer
            : activeSection === "nightlight" ? nightLightSubviewContainer
            : activeSection === "settings" ? quickSettingsContainer : mainViewContainer;
        if (page && visible) {
            sectionReveal.stop();
            sectionReveal.target = page;
            sectionReveal.restart();
        }
        if (activeSection === "audio") {
            fetchAudioDevices.running = true;
        } else if (activeSection === "vpn") {
            fetchVpnStatus.running = true;
        } else if (activeSection === "nightlight") {
            checkNightLight.running = true;
            fetchBrightnessProcess.running = true;
        }
    }

    NumberAnimation {
        id: sectionReveal
        property: "opacity"
        from: 0.12
        to: 1
        duration: Prefs.fluidMotion ? 160 : NotchConfig.animContentSwitch
        easing.type: Easing.OutCubic
    }

    Component.onCompleted: {
        // The main poll runs immediately. Audio names are also used on its tile.
        fetchAudioDevices.running = true;
    }
    property bool nightLightActive: false
    readonly property int savedNightLightTemp: Math.max(1200, Math.min(6500, Number((Config.options && Config.options.light && Config.options.light.night) ? Config.options.light.night.colorTemperature : 4500)))
    property int pendingNightLightTemp: -1
    readonly property int nightLightTemp: utilModule.pendingNightLightTemp >= 0 ? utilModule.pendingNightLightTemp : utilModule.savedNightLightTemp
    readonly property bool nightLightAuto: Boolean(Config.options && Config.options.light && Config.options.light.night && Config.options.light.night.automatic)
    readonly property string nightLightFrom: (Config.options && Config.options.light && Config.options.light.night && Config.options.light.night.from) ? String(Config.options.light.night.from) : "19:00"
    readonly property string nightLightTo: (Config.options && Config.options.light && Config.options.light.night && Config.options.light.night.to) ? String(Config.options.light.night.to) : "06:30"
    property int nightLightGamma: 100
    property int pendingNightLightGamma: -1
    readonly property int effectiveNightLightGamma: utilModule.pendingNightLightGamma >= 0 ? utilModule.pendingNightLightGamma : utilModule.nightLightGamma
    property bool isDraggingNightTemp: false
    property bool isDraggingNightGamma: false
    property var nightLightManualOverride: undefined
    property real nightLightManualAt: 0
    readonly property int nightLightPanelHeight: Math.ceil(nightLightSubviewContainer.implicitHeight) + 74
    property bool caffeineActive: false
    property bool audioMuted: false
    property real audioVolume: 0.5
    property bool audioMicMuted: false
    property real audioMicVolume: 0.5
    property real displayBrightness: 0.5
    property bool volumeReady: false
    property bool microphoneReady: false
    property bool brightnessReady: false

    property bool isDraggingVolume: false
    property bool isDraggingMic: false
    property bool isDraggingBrightness: false

    readonly property color colBg: (Theme.colors && Theme.colors.bg) ? Theme.colors.bg : "#1a120d"
    readonly property color colCard: (Theme.colors && Theme.colors.card_bg) ? Theme.colors.card_bg : "#271e19"
    readonly property color colCardHover: (Theme.colors && Theme.colors.hover_bg) ? Theme.colors.hover_bg : "#312823"
    readonly property color colCardActive: Qt.alpha(Theme.accent, 0.24)
    readonly property color colAccent: Theme.actionAccent
    readonly property var connectivityTone: Theme.toneFor("connectivity")
    readonly property var displayTone: Theme.toneFor("display")
    readonly property var notificationTone: Theme.toneFor("notifications")
    readonly property int feedbackDuration: 120
    readonly property real pressScale: 0.975
    readonly property color colText: (Theme.colors && Theme.colors.text_primary) ? Theme.colors.text_primary : "#f0dfd7"
    readonly property color colSubtext: (Theme.colors && Theme.colors.text_secondary) ? Theme.colors.text_secondary : "#d7c2b8"
    readonly property color colMuted: (Theme.colors && Theme.colors.text_muted) ? Theme.colors.text_muted : "#9f8d84"
    readonly property color colBorder: "transparent"
    readonly property color colBorderHover: "transparent"

    // Reactive Connectivity Data
    property bool wifiEnabled: true
    property bool isTogglingWifi: false
    readonly property bool btEnabled: typeof Bluetooth !== "undefined" && Bluetooth.defaultAdapter ? Bluetooth.defaultAdapter.enabled : false
    readonly property string activeNetName: typeof dashMod !== "undefined" ? dashMod.activeNetName : ""
    readonly property string activeNetType: typeof dashMod !== "undefined" ? dashMod.activeNetType : "wifi"
    readonly property string activeBtName: typeof dashMod !== "undefined" ? dashMod.btDeviceName : ""

    function forceNotesFocus() {}

    // ========================================================
    // HARDWARE ACTIONS & PROCESSES
    // ========================================================

    // 1. Wi-Fi Toggle & Monitoring
    Process {
        id: checkWifiRadio
        running: true
        command: ["nmcli", "radio", "wifi"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (utilModule.isTogglingWifi) return;
                var isEnabled = this.text.trim() === "enabled";
                utilModule.wifiEnabled = isEnabled;
                if (root.wifiMod) root.wifiMod.wifiEnabled = isEnabled;
            }
        }
    }

    Timer {
        id: wifiSettleTimer
        interval: 350
        repeat: false
        onTriggered: {
            utilModule.isTogglingWifi = false;
            checkWifiRadio.running = true;
            if (root.wifiMod) root.wifiMod.refreshStatus();
        }
    }

    function toggleWifi() {
        var targetState = !utilModule.wifiEnabled;
        utilModule.isTogglingWifi = true;
        utilModule.wifiEnabled = targetState;
        if (root.wifiMod) {
            root.wifiMod.wifiEnabled = targetState;
        }
        Quickshell.execDetached(["nmcli", "radio", "wifi", targetState ? "on" : "off"]);
        wifiSettleTimer.restart();
    }

    // 2. Bluetooth Toggle & Open
    function toggleBluetooth() {
        if (typeof Bluetooth !== "undefined" && Bluetooth.defaultAdapter) {
            Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled;
        } else {
            Quickshell.execDetached(["rfkill", "toggle", "bluetooth"]);
        }
    }

    // 3. Night Light, Warmth, Schedule & Gamma (hyprsunset / wlsunset)
    Process {
        id: checkNightLight
        running: false
        command: ["sh", "-c",
            "if pgrep -x hyprsunset >/dev/null; then " +
            "t=$(hyprctl hyprsunset temperature 2>/dev/null | head -n1 | tr -dc '0-9'); " +
            "g=$(hyprctl hyprsunset gamma 2>/dev/null | head -n1 | tr -dc '0-9'); " +
            "echo \"hyprsunset|${t:-0}|${g:-100}\"; " +
            "elif pgrep -x wlsunset >/dev/null; then " +
            "echo \"wlsunset|0|100\"; " +
            "else echo \"off|0|100\"; fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = this.text.trim();
                if (!raw) return;
                const parts = raw.split("|");
                const mode = parts[0] || "off";
                const temp = parseInt(parts[1], 10);
                const gamma = parseInt(parts[2], 10);
                if (!utilModule.isDraggingNightTemp) {
                    if (mode === "hyprsunset") {
                        utilModule.nightLightActive = (!isNaN(temp) && temp > 0 && temp < 6500);
                    } else {
                        utilModule.nightLightActive = (mode === "wlsunset");
                    }
                }
                if (!utilModule.isDraggingNightGamma && !isNaN(gamma)) {
                    utilModule.nightLightGamma = Math.max(25, Math.min(100, gamma));
                }
            }
        }
    }

    Timer {
        id: nightLightCheckTimer
        interval: 220
        repeat: false
        onTriggered: checkNightLight.running = true
    }

    Timer {
        id: nightTempApplyTimer
        interval: 36
        repeat: false
        onTriggered: utilModule.applyHyprsunsetState(false)
    }

    Timer {
        id: nightTempCommitTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (!utilModule.isDraggingNightTemp)
                utilModule.commitNightLightTemp();
        }
    }

    function kelvinColor(kelvin) {
        const k = Math.max(1200, Math.min(6500, kelvin)) / 100.0;
        let r, g, b;
        if (k <= 66) {
            r = 255;
            g = Math.max(0, Math.min(255, 99.4708025861 * Math.log(k) - 161.1195681661));
            b = k <= 19 ? 0 : Math.max(0, Math.min(255, 138.5177312231 * Math.log(k - 10) - 305.0447927307));
        } else {
            r = Math.max(0, Math.min(255, 329.698727446 * Math.pow(k - 60, -0.1332047592)));
            g = Math.max(0, Math.min(255, 288.1221695283 * Math.pow(k - 60, -0.0755148492)));
            b = 255;
        }
        return Qt.rgba(r / 255.0, g / 255.0, b / 255.0, 1.0);
    }

    function tempWarmthLabel(kelvin) {
        if (kelvin >= 6000) return "Neutral";
        if (kelvin >= 5000) return "Gentle";
        if (kelvin >= 4000) return "Evening";
        if (kelvin >= 3000) return "Warm";
        return "Candlelight";
    }

    function applyHyprsunsetState(notifyToggle = false) {
        const on = utilModule.nightLightActive ? 1 : 0;
        const temp = Math.max(1200, Math.min(6500, Math.round(utilModule.nightLightTemp)));
        const gamma = Math.max(25, Math.min(100, Math.round(utilModule.effectiveNightLightGamma)));
        const notifyCmd = notifyToggle
            ? (on
                ? `; notify-send -a 'Night Light' -i night-light 'Night Light On' 'Warm color temperature applied (${temp}K)'`
                : "; notify-send -a 'Night Light' -i night-light 'Night Light Off' 'Color temperature reset to normal'")
            : "";
        const script =
            `if [ "${on}" = "1" ]; then ` +
                `if pgrep -x hyprsunset >/dev/null; then ` +
                    `hyprctl hyprsunset temperature ${temp} >/dev/null 2>&1; ` +
                    `hyprctl hyprsunset gamma ${gamma} >/dev/null 2>&1; ` +
                `else ` +
                    `pkill -9 -x wlsunset 2>/dev/null; ` +
                    `(hyprsunset -t ${temp} -g ${gamma} >/dev/null 2>&1 || wlsunset -t ${temp} >/dev/null 2>&1) & ` +
                `fi; ` +
            `else ` +
                `if [ "${gamma}" -lt 100 ]; then ` +
                    `if pgrep -x hyprsunset >/dev/null; then ` +
                        `hyprctl hyprsunset identity >/dev/null 2>&1; ` +
                        `hyprctl hyprsunset gamma ${gamma} >/dev/null 2>&1; ` +
                    `else ` +
                        `pkill -9 -x wlsunset 2>/dev/null; ` +
                        `(hyprsunset -i -g ${gamma} >/dev/null 2>&1) & ` +
                    `fi; ` +
                `else ` +
                    `pkill -9 -x hyprsunset 2>/dev/null; pkill -9 -x wlsunset 2>/dev/null; ` +
                `fi; ` +
            `fi${notifyCmd}`;
        Quickshell.execDetached(["sh", "-c", script]);
    }

    function setNightLightTemp(temp, commitNow = false) {
        const clamped = Math.max(1200, Math.min(6500, Math.round(temp / 50) * 50));
        utilModule.pendingNightLightTemp = clamped;
        if (utilModule.nightLightActive) {
            nightTempApplyTimer.restart();
        }
        if (commitNow) {
            nightTempCommitTimer.stop();
            utilModule.commitNightLightTemp();
        } else {
            nightTempCommitTimer.restart();
        }
    }

    function commitNightLightTemp() {
        if (utilModule.pendingNightLightTemp < 0) return;
        const val = utilModule.pendingNightLightTemp;
        if (val !== utilModule.savedNightLightTemp && typeof Config !== "undefined") {
            Config.setNestedValue("light.night.colorTemperature", val);
        }
        utilModule.pendingNightLightTemp = -1;
        if (utilModule.nightLightActive) {
            utilModule.applyHyprsunsetState(false);
            nightLightCheckTimer.restart();
        }
    }

    function setNightLightGamma(gamma, commitNow = false) {
        const clamped = Math.max(25, Math.min(100, Math.round(gamma)));
        utilModule.pendingNightLightGamma = clamped;
        utilModule.nightLightGamma = clamped;
        if (commitNow) {
            utilModule.pendingNightLightGamma = -1;
            utilModule.applyHyprsunsetState(false);
            nightLightCheckTimer.restart();
        } else {
            nightTempApplyTimer.restart();
        }
    }

    function parseMinutes(hhmm) {
        const parts = String(hhmm || "00:00").split(":");
        const h = parseInt(parts[0], 10);
        const m = parseInt(parts[1], 10);
        return (isNaN(h) ? 0 : h) * 60 + (isNaN(m) ? 0 : m);
    }

    function timeInRange(nowMins, fromMins, toMins) {
        if (fromMins < toMins) return nowMins >= fromMins && nowMins <= toMins;
        if (fromMins > toMins) return nowMins >= fromMins || nowMins <= toMins;
        return false;
    }

    function crossedBoundary(startMins, nowMins, boundaryMins) {
        if (startMins === nowMins) return false;
        return boundaryMins !== startMins && utilModule.timeInRange(boundaryMins, startMins, nowMins);
    }

    function stepScheduleTime(field, deltaMinutes) {
        const current = field === "from" ? utilModule.nightLightFrom : utilModule.nightLightTo;
        const total = ((utilModule.parseMinutes(current) + deltaMinutes) % 1440 + 1440) % 1440;
        const hh = String(Math.floor(total / 60)).padStart(2, "0");
        const mm = String(total % 60).padStart(2, "0");
        if (typeof Config !== "undefined") {
            Config.setNestedValue(field === "from" ? "light.night.from" : "light.night.to", `${hh}:${mm}`);
        }
    }

    function setNightLightAuto(enabled) {
        utilModule.nightLightManualOverride = undefined;
        utilModule.nightLightManualAt = 0;
        if (typeof Config !== "undefined") {
            Config.setNestedValue("light.night.automatic", Boolean(enabled));
        }
    }

    function evaluateNightLightSchedule() {
        if (!utilModule.nightLightAuto) return;
        const nowDate = clock.date || new Date();
        const nowMins = nowDate.getHours() * 60 + nowDate.getMinutes();
        const fromMins = utilModule.parseMinutes(utilModule.nightLightFrom);
        const toMins = utilModule.parseMinutes(utilModule.nightLightTo);

        if (utilModule.nightLightManualOverride !== undefined && utilModule.nightLightManualAt > 0) {
            const elapsed = Date.now() - utilModule.nightLightManualAt;
            const dStart = new Date(utilModule.nightLightManualAt);
            const startMins = dStart.getHours() * 60 + dStart.getMinutes();
            if (elapsed >= 86400000 || utilModule.crossedBoundary(startMins, nowMins, fromMins) || utilModule.crossedBoundary(startMins, nowMins, toMins)) {
                utilModule.nightLightManualOverride = undefined;
                utilModule.nightLightManualAt = 0;
            }
        }
        if (utilModule.nightLightManualOverride !== undefined) return;
        const shouldBeOn = utilModule.timeInRange(nowMins, fromMins, toMins);
        if (shouldBeOn !== utilModule.nightLightActive) {
            utilModule.nightLightActive = shouldBeOn;
            utilModule.applyHyprsunsetState(false);
            nightLightCheckTimer.restart();
        }
    }

    onNightLightAutoChanged: utilModule.evaluateNightLightSchedule()
    onNightLightFromChanged: utilModule.evaluateNightLightSchedule()
    onNightLightToChanged: utilModule.evaluateNightLightSchedule()

    function toggleNightLight(explicitState) {
        const targetState = (explicitState !== undefined) ? Boolean(explicitState) : !utilModule.nightLightActive;
        if (utilModule.nightLightAuto) {
            utilModule.nightLightManualOverride = targetState;
            utilModule.nightLightManualAt = Date.now();
        }
        utilModule.nightLightActive = targetState;
        utilModule.applyHyprsunsetState(true);
        nightLightCheckTimer.restart();
    }

    // 4. Caffeine / Keep Me Awake (hypridle inhibitor)
    Process {
        id: caffeineInhibitor
        running: false
        command: ["systemd-inhibit", "--what=idle:sleep", "--who=quickshell", "--why=Keep Me Awake", "sleep", "infinity"]
    }

    Process {
        id: checkCaffeineState
        running: false
        command: ["sh", "-c", "([ -f /tmp/quickshell_keep_awake ] || ! pgrep -x hypridle >/dev/null) && echo 'active' || echo 'inactive'"]
        stdout: StdioCollector {
            onStreamFinished: {
                utilModule.caffeineActive = (this.text.trim() === "active");
            }
        }
    }

    Timer {
        id: caffeineCheckTimer
        interval: 250
        repeat: false
        onTriggered: checkCaffeineState.running = true
    }

    function toggleCaffeine() {
        var targetState = !utilModule.caffeineActive;
        utilModule.caffeineActive = targetState;
        if (targetState) {
            caffeineInhibitor.running = true;
            Quickshell.execDetached(["sh", "-c", "touch /tmp/quickshell_keep_awake; pkill -9 -x hypridle 2>/dev/null; notify-send -a 'Caffeine' 'Keep awake enabled' 'Automatic sleep and idle lock are paused.'"]);
        } else {
            caffeineInhibitor.running = false;
            Quickshell.execDetached(["sh", "-c", "rm -f /tmp/quickshell_keep_awake; pgrep -x hypridle >/dev/null || (hypridle &); notify-send -a 'Caffeine' 'Keep awake disabled' 'Automatic sleep and idle lock are back on.'"]);
        }
        caffeineCheckTimer.restart();
    }

    // 5. Do Not Disturb (DND)
    function toggleDnd() {
        if (typeof root !== "undefined") {
            root.dndEnabled = !root.dndEnabled;
            var isDnd = root.dndEnabled;
            if (isDnd) root.allowDndNoticeUntil = Date.now() + 2500;
            Quickshell.execDetached(["notify-send", "-a", "Do Not Disturb", "-i", isDnd ? "notifications-disabled" : "notifications", isDnd ? "Do Not Disturb On" : "Do Not Disturb Off", isDnd ? "Notifications and alerts are silenced" : "Notifications resumed"]);
        }
    }

    // 6. Color Picker (hyprpicker)
    function triggerColorPicker() {
        root.collapseToIdle();
        Quickshell.execDetached(["sh", "-c", "sleep 0.18; hyprpicker -a -n"]);
    }

    // 7. Area Screenshot Hub (grim + slurp -> Dynamic Island annotation hub)
    function triggerScreenshot() {
        root.collapseToIdle();
        if (typeof root.dismissScreenshotIsland === "function") {
            root.dismissScreenshotIsland();
        }
        var hubScript = Quickshell.env("HOME") + "/.config/quickshell/scripts/screenshot_hub.sh";
        Quickshell.execDetached(["bash", hubScript]);
    }

    // 8. Audio Volume & Mute (wpctl)
    Process {
        id: fetchVolumeProcess
        running: false
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
        stdout: StdioCollector {
            onStreamFinished: {
                var txt = this.text.trim();
                utilModule.audioMuted = txt.includes("[MUTED]");
                var parts = txt.split(/\s+/);
                if (parts.length >= 2 && !utilModule.isDraggingVolume) {
                    var v = parseFloat(parts[1]);
                    if (!isNaN(v)) {
                        utilModule.audioVolume = Math.max(0.0, Math.min(1.0, v));
                        utilModule.volumeReady = true;
                    }
                }
            }
        }
    }

    Process {
        id: fetchMicProcess
        running: false
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"]
        stdout: StdioCollector {
            onStreamFinished: {
                var txt = this.text.trim();
                utilModule.audioMicMuted = txt.includes("[MUTED]");
                if (!utilModule.isDraggingMic) {
                    var parts = txt.split(/\s+/);
                    if (parts.length >= 2) {
                        var v = parseFloat(parts[1]);
                        if (!isNaN(v)) {
                            utilModule.audioMicVolume = Math.max(0.0, Math.min(1.0, v));
                            utilModule.microphoneReady = true;
                        }
                    }
                }
            }
        }
    }

    function setVolume(ratio) {
        var v = Math.max(0.0, Math.min(1.0, ratio));
        utilModule.audioVolume = v;
        if (v > 0.001) {
            utilModule.audioMuted = false;
            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "0"]);
        } else {
            utilModule.audioMuted = true;
            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "1"]);
        }
        Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", v.toFixed(2)]);
    }

    function toggleMute() {
        var willMute = !utilModule.audioMuted;
        utilModule.audioMuted = willMute;
        Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", willMute ? "1" : "0"]);
        fetchVolumeProcess.running = true;
    }

    function toggleMicMute() {
        utilModule.audioMicMuted = !utilModule.audioMicMuted;
        Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"]);
        fetchMicProcess.running = true;
    }

    function setMicVolume(ratio) {
        var v = Math.max(0.0, Math.min(1.0, ratio));
        utilModule.audioMicVolume = v;
        if (v > 0 && utilModule.audioMicMuted) {
            utilModule.audioMicMuted = false;
            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "0"]);
        }
        Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SOURCE@", v.toFixed(2)]);
    }

    // 9. Display Brightness (brightnessctl)
    Process {
        id: fetchBrightnessProcess
        running: false
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                var val = parseInt(this.text.split(",")[3], 10);
                if (!isNaN(val) && !utilModule.isDraggingBrightness) {
                    utilModule.displayBrightness = Math.max(0.01, Math.min(1.0, val / 100.0));
                    utilModule.brightnessReady = true;
                }
            }
        }
    }

    function setBrightness(ratio) {
        var pct = Math.max(1, Math.min(100, Math.round(ratio * 100)));
        utilModule.displayBrightness = pct / 100.0;
        Quickshell.execDetached(["brightnessctl", "set", pct + "%"]);
    }

    // 10. Audio Devices Data (Sinks & Sources)
    property var audioSinks: []
    property var audioSources: []
    property bool audioDevicesReady: false
    readonly property int audioPanelHeight: Math.ceil(audioSubviewContainer.implicitHeight) + 70
    readonly property var defaultSink: {
        for (var i = 0; i < utilModule.audioSinks.length; i++) {
            if (utilModule.audioSinks[i].isDefault) return utilModule.audioSinks[i];
        }
        return utilModule.audioSinks.length > 0 ? utilModule.audioSinks[0] : null;
    }

    Process {
        id: fetchAudioDevices
        running: false
        command: ["wpctl", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = AudioDevices.parse(this.text);
                    const sinks = data.sinks || [];
                    const sources = data.sources || [];
                    if (!AudioDevices.equal(sinks, utilModule.audioSinks)) utilModule.audioSinks = sinks;
                    if (!AudioDevices.equal(sources, utilModule.audioSources)) utilModule.audioSources = sources;
                    utilModule.audioDevicesReady = true;
                } catch (e) {}
            }
        }
    }

    function cleanDeviceName(name, desc) {
        var d = (desc && desc.length > 0) ? desc : (name || "Audio Device");
        d = d.replace(/^(Alder|Raptor)\s*Lake(-P\/U\/H)?\s*(cAVS|High Definition Audio Controller)?\s*/i, "");
        d = d.replace(/\bHDMI\s*\/\s*DisplayPort\s*(\d+)\s*Output\b/i, "HDMI $1");
        return d.trim() || desc || name;
    }

    function getSinkIcon(name, desc) {
        var n = ((name || "") + " " + (desc || "")).toLowerCase();
        if (n.includes("bluez") || n.includes("buds") || n.includes("headset") || n.includes("headphone") || n.includes("ear")) return "headphones";
        if (n.includes("hdmi") || n.includes("displayport") || n.includes("tv")) return "tv";
        return "speaker";
    }

    function setDefaultSink(sinkName) {
        var updated = [];
        for (var i = 0; i < utilModule.audioSinks.length; i++) {
            var item = utilModule.audioSinks[i];
            updated.push({
                id: item.id,
                name: item.name,
                desc: item.desc,
                isDefault: (item.name === sinkName)
            });
        }
        utilModule.audioSinks = updated;

        Quickshell.execDetached(["python3", Qt.resolvedUrl("../scripts/audio_devices.py").toString().replace("file://", ""), "set-sink", sinkName]);
        Quickshell.execDetached(["pactl", "set-default-sink", sinkName]);
        audioRefreshTimer.restart();
    }

    function setDefaultSource(sourceName) {
        var updated = [];
        for (var i = 0; i < utilModule.audioSources.length; i++) {
            var item = utilModule.audioSources[i];
            updated.push({
                id: item.id,
                name: item.name,
                desc: item.desc,
                isDefault: (item.name === sourceName)
            });
        }
        utilModule.audioSources = updated;

        Quickshell.execDetached(["python3", Qt.resolvedUrl("../scripts/audio_devices.py").toString().replace("file://", ""), "set-source", sourceName]);
        Quickshell.execDetached(["pactl", "set-default-source", sourceName]);
        audioRefreshTimer.restart();
    }

    Timer {
        id: audioRefreshTimer
        interval: 350
        repeat: false
        running: false
        onTriggered: {
            fetchAudioDevices.running = true;
            fetchVolumeProcess.running = true;
            fetchMicProcess.running = true;
        }
    }

    // 11. VPN State & Management (Cloudflare WARP, Tailscale, WireGuard, NM VPNs)
    property bool vpnActive: false
    property bool vpnConnecting: false
    property string activeVpnName: "Disconnected"
    property string activeVpnId: "none"
    property string defaultVpnId: "warp"
    property var vpnProviders: []

    Process {
        id: fetchVpnStatus
        running: false
        command: ["python3", Qt.resolvedUrl("../scripts/vpn_manager.py").toString().replace("file://", ""), "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!this.text || this.text.trim() === "") return;
                try {
                    var data = JSON.parse(this.text.trim());
                    utilModule.vpnActive = data.connected || false;
                    utilModule.vpnConnecting = data.connecting || false;
                    utilModule.activeVpnName = data.active_name || (data.connecting ? "Connecting..." : "Disconnected");
                    utilModule.activeVpnId = data.active_id || "none";
                    utilModule.defaultVpnId = data.default_id || "warp";
                    utilModule.vpnProviders = data.providers || [];
                } catch (e) {}
            }
        }
    }

    function toggleVpn(providerId) {
        var isBusy = utilModule.vpnActive || utilModule.vpnConnecting;
        if (providerId) {
            var targetRunning = false;
            for (var i = 0; i < utilModule.vpnProviders.length; i++) {
                var p = utilModule.vpnProviders[i];
                if (p.id === providerId && (p.active || p.connecting)) {
                    targetRunning = true;
                    break;
                }
            }
            if (targetRunning || isBusy) {
                // User wants to turn off
                utilModule.vpnActive = false;
                utilModule.vpnConnecting = false;
                utilModule.activeVpnName = "Disconnected";
                Quickshell.execDetached(["python3", Qt.resolvedUrl("../scripts/vpn_manager.py").toString().replace("file://", ""), "disconnect", providerId]);
                if (providerId === "warp") {
                    Quickshell.execDetached(["warp-cli", "--accept-tos", "disconnect"]);
                }
            } else {
                // User wants to connect
                utilModule.vpnConnecting = true;
                utilModule.activeVpnName = "Connecting...";
                Quickshell.execDetached(["python3", Qt.resolvedUrl("../scripts/vpn_manager.py").toString().replace("file://", ""), "toggle", providerId]);
            }
        } else {
            // Main VPN toggle
            if (isBusy) {
                // Immediately turn off warp-cli regardless of whether it is connecting right now or already connected!
                utilModule.vpnActive = false;
                utilModule.vpnConnecting = false;
                utilModule.activeVpnName = "Disconnected";
                Quickshell.execDetached(["python3", Qt.resolvedUrl("../scripts/vpn_manager.py").toString().replace("file://", ""), "disconnect"]);
                Quickshell.execDetached(["warp-cli", "--accept-tos", "disconnect"]);
            } else {
                // Immediately show connecting visual cues!
                utilModule.vpnConnecting = true;
                utilModule.activeVpnName = "Connecting...";
                Quickshell.execDetached(["python3", Qt.resolvedUrl("../scripts/vpn_manager.py").toString().replace("file://", ""), "toggle"]);
            }
        }
        vpnPollTimer.ticks = 0;
        vpnPollTimer.restart();
    }

    Timer {
        id: vpnPollTimer
        interval: 400
        repeat: true
        running: false
        property int ticks: 0
        onTriggered: {
            fetchVpnStatus.running = true;
            ticks++;
            if (ticks > 8) {
                running = false;
                ticks = 0;
            }
        }
    }

    Timer {
        interval: 1000
        running: root.activeMode === "utility"
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            checkWifiRadio.running = true;
            checkNightLight.running = true;
            checkCaffeineState.running = true;
            fetchVolumeProcess.running = true;
            fetchMicProcess.running = true;
            fetchBrightnessProcess.running = true;
            if (utilModule.activeSection === "audio") fetchAudioDevices.running = true;
            if (utilModule.activeSection === "vpn") fetchVpnStatus.running = true;
        }
    }

    // ========================================================
    // MATUSHELL CRISP TYPOGRAPHY & ICON PRIMITIVES
    // ========================================================
    component CrispIcon: Text {
        id: cicon
        property real iconSize: 18
        property real fill: 0
        property int weightAxis: 400

        readonly property int truncatedFill: cicon.fill >= 0.5 ? 1 : 0
        readonly property int opticalSize: cicon.iconSize < 30 ? 20 : 40
        readonly property bool transformed: {
            for (let p = cicon; p; p = p.parent) {
                if (Math.abs(p.scale - 1) > 0.001 || p.rotation % 360 !== 0)
                    return true;
            }
            return false;
        }

        font.family: Theme.fontFamilyIcon
        font.pixelSize: Math.round(cicon.iconSize)
        font.weight: Font.Normal
        font.hintingPreference: Font.PreferFullHinting
        font.variableAxes: ({
            "FILL": cicon.truncatedFill,
            "wght": 400,
            "opsz": cicon.opticalSize
        })
        renderType: cicon.transformed ? Text.CurveRendering : Text.NativeRendering
        antialiasing: true
        smooth: true
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    component CrispText: Text {
        property int weightAxis: 500

        font.family: Theme.uiFamily
        font.letterSpacing: Theme.tracking
        font.variableAxes: Theme.styledAxes(({wght:weightAxis}))
        font.weight: weightAxis >= 580 ? Font.DemiBold : (weightAxis >= 480 ? Font.Medium : Font.Normal)
        font.hintingPreference: Font.PreferVerticalHinting
        renderType: Text.NativeRendering
        antialiasing: true
        smooth: true
    }

    // ========================================================
    // REUSABLE MATUSHELL CONTROL CENTER COMPONENTS
    // ========================================================

    // 1. Matushell Wide Action Plate (Wi-Fi, Bluetooth, Audio Output, Recorder)
    component IrisActionPlate: Rectangle {
        id: iplate
        property string glyph: ""
        property string title: ""
        property string subtitle: ""
        property bool lit: false
        property bool isSplit: true
        property color tint: utilModule.colAccent
        property bool showChevron: true
        signal clicked()
        signal iconClicked()

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 50
        radius: ButtonShape.radius(height, plateMouse.containsPress, iplate.lit)
        Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

        color: iplate.lit
            ? Qt.alpha(iplate.tint, plateMouse.containsMouse ? 0.18 : 0.12)
            : (plateMouse.containsMouse ? utilModule.colCardHover : utilModule.colCard)
        border.width: 0

        scale: plateMouse.pressed ? utilModule.pressScale : 1.0
        Behavior on scale { NumberAnimation { duration: utilModule.feedbackDuration; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 140 } }

        // Whole card click area (opens popup / details)
        MouseArea {
            id: plateMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: iplate.clicked()
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 12
            spacing: 9

            // Left: Circular Icon Disc (toggles state specifically)
            Rectangle {
                id: iplateDisc
                z: 10
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                radius: 17
                color: iplate.lit
                    ? iplate.tint
                    : (discMouse.containsMouse ? Qt.alpha(utilModule.colText, 0.16) : Qt.alpha(utilModule.colText, 0.08))
                scale: discMouse.pressed ? utilModule.pressScale : 1.0
                Behavior on scale { NumberAnimation { duration: utilModule.feedbackDuration; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 120 } }

                CrispIcon {
                    anchors.centerIn: parent
                    text: iplate.glyph
                    fill: iplate.lit ? 1 : 0
                    iconSize: 18
                    color: iplate.lit ? Theme.onAccent : utilModule.colText
                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                MouseArea {
                    id: discMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    preventStealing: true
                    onClicked: (mouse) => {
                        mouse.accepted = true;
                        iplate.iconClicked();
                    }
                }
            }

            // Middle: Text Area
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Layout.alignment: Qt.AlignVCenter

                CrispText {
                    Layout.fillWidth: true
                    text: iplate.title
                    font.pixelSize: 13
                    weightAxis: 580
                    color: utilModule.colText
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 10
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                CrispText {
                    Layout.fillWidth: true
                    text: iplate.subtitle
                    visible: iplate.subtitle !== ""
                    font.pixelSize: 11
                    weightAxis: 430
                    color: iplate.lit ? Qt.alpha(utilModule.colText, 0.78) : utilModule.colSubtext
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            // Right: Chevron / Status Indicator
            CrispIcon {
                visible: iplate.showChevron
                text: "chevron_right"
                iconSize: 16
                color: iplate.lit ? iplate.tint : utilModule.colMuted
                opacity: 0.85
            }
        }
    }

    // 2. Matushell Quick Action Tile (Hotspot, Caffeine, Night Light, DND, Color, Wallpapers)
    component IrisGridTile: Rectangle {
        id: gtile
        property string glyph: ""
        property string label: ""
        property bool lit: false
        property color tint: utilModule.colAccent
        property string contextHint: ""
        property bool grouped: false
        signal clicked()
        signal contextRequested()

        Accessible.name: label

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.fillHeight: true
        Layout.preferredHeight: 48
        implicitHeight: 48
        radius: 18

        color: gtile.grouped ? "transparent" : (gtile.lit
            ? Qt.alpha(gtile.tint, tileMouse.containsMouse ? 0.28 : 0.20)
            : (tileMouse.containsMouse ? utilModule.colCardHover : utilModule.colCard))
        border.width: 0

        scale: tileMouse.pressed ? utilModule.pressScale : 1.0
        Behavior on scale { NumberAnimation { duration: utilModule.feedbackDuration; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 120 } }

        Rectangle {
            anchors.centerIn: parent
            height: Math.min(parent.width - 4, parent.height)
            width: height
            radius: Math.min(width, height) / 2
            visible: gtile.grouped
            color: gtile.lit
                ? gtile.tint
                : Qt.alpha(utilModule.colText, tileMouse.containsMouse ? 0.14 : 0.08)
            Behavior on color { ColorAnimation { duration: 120 } }
        }

        CrispIcon {
            anchors.centerIn: parent
            text: gtile.glyph
            fill: gtile.lit ? 1 : 0
            iconSize: 20
            color: gtile.lit
                ? (gtile.grouped ? Theme.onAccent : gtile.tint)
                : (tileMouse.containsMouse ? utilModule.colText : utilModule.colSubtext)
            Behavior on color { ColorAnimation { duration: 120 } }
        }

        MouseArea {
            id: tileMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            preventStealing: true
            acceptedButtons: gtile.contextHint ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
            onClicked: (mouse) => {
                mouse.accepted = true;
                if (mouse.button === Qt.RightButton) gtile.contextRequested();
                else gtile.clicked();
            }
        }
    }

    // 3. Matushell Vertical MatusSlider Fader (Thick segmented track, pill handle, endDot)
    component IrisVerticalCapsuleSlider: Item {
        id: vslider
        property real value: 0.5
        property string icon: "volume_up"
        property string percentText: "50%"
        property bool muted: false
        required property bool valueReady
        property color activeColor: utilModule.colAccent
        signal moved(real val)
        signal iconClicked()

        property real dragVal: -1
        readonly property real currentRatio: Math.max(0.0, Math.min(1.0, vslider.dragVal >= 0 ? vslider.dragVal : vslider.value))
        readonly property color effectiveFill: vslider.muted ? (Theme.colors.error ?? "#ffb4ab") : vslider.activeColor

        property real fillRatio: valueReady && !muted ? currentRatio : 0
        Behavior on fillRatio {
            enabled: root.expandedContentReady && vslider.dragVal < 0
            NumberAnimation { duration: 140; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDefaultSpatial ?? [0.38, 1.21, 0.22, 1, 1, 1] }
        }

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.minimumWidth: 0
        Layout.fillHeight: true

        Rectangle {
            id: track
            anchors.fill: parent
            radius: 18
            color: vsliderMouse.containsMouse ? utilModule.colCardHover : utilModule.colCard
            border.width: 0
            clip: true
            Behavior on color { ColorAnimation { duration: 120 } }

            // MatusSlider-style Vertical Segmented Track
            Item {
                id: sliderRail
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.topMargin: 32
                anchors.bottomMargin: 42
                width: 18

                readonly property int barWidth: 10
                readonly property int handleHeight: 5
                readonly property int handleGap: 3
                readonly property real handleCenterY: Math.max(handleGap, Math.min(height - handleGap, (1 - vslider.fillRatio) * height))
                readonly property real topEmptyHeight: Math.max(0, handleCenterY - (handleHeight / 2 + handleGap))
                readonly property real bottomFillHeight: Math.max(0, (height - handleCenterY) - (handleHeight / 2 + handleGap))
                readonly property real topDotOpacity: Math.max(0, Math.min(1, (1 - vslider.fillRatio) / 0.08))

                // Top inactive track with Matushell endDot
                Rectangle {
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: sliderRail.barWidth
                    height: sliderRail.topEmptyHeight
                    topLeftRadius: width / 2
                    topRightRadius: width / 2
                    bottomLeftRadius: 2
                    bottomRightRadius: 2
                    color: Qt.alpha(utilModule.colText, 0.14)
                    visible: height > 1

                    Rectangle {
                        anchors.top: parent.top
                        anchors.topMargin: Math.round(4 * sliderRail.topDotOpacity)
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.round(4 * sliderRail.topDotOpacity)
                        height: width
                        radius: width / 2
                        color: vslider.effectiveFill
                        opacity: sliderRail.topDotOpacity
                        visible: opacity > 0.05
                    }
                }

                // Bottom active track
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: sliderRail.barWidth
                    height: sliderRail.bottomFillHeight
                    topLeftRadius: 2
                    topRightRadius: 2
                    bottomLeftRadius: width / 2
                    bottomRightRadius: width / 2
                    color: vslider.effectiveFill
                    visible: height > 1

                    Behavior on color { ColorAnimation { duration: 140 } }
                }

                // Horizontal pill handle
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.max(0, Math.min(parent.height - height, sliderRail.handleCenterY - height / 2))
                    width: 18
                    height: sliderRail.handleHeight
                    radius: height / 2
                    color: vslider.effectiveFill

                    Behavior on color { ColorAnimation { duration: 140 } }
                }
            }

            // Top Numeric Percentage Readout (Google Sans Flex)
            CrispText {
                anchors.top: parent.top
                anchors.topMargin: 10
                anchors.horizontalCenter: parent.horizontalCenter
                z: 5
                text: vslider.valueReady ? vslider.percentText : "—"
                font.pixelSize: 12
                weightAxis: 580
                font.features: ({ "tnum": 1 })
                color: vslider.muted
                    ? (Theme.colors.error ?? "#ffb4ab")
                    : utilModule.colText
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            // Bottom Icon Circle Pocket (Interactive Mute / Action)
            Rectangle {
                id: viconPocket
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                anchors.horizontalCenter: parent.horizontalCenter
                width: 32
                height: 32
                radius: 16
                z: 6
                color: viconMouse.containsMouse
                    ? Qt.alpha(utilModule.colText, 0.12)
                    : "transparent"
                scale: viconMouse.pressed ? utilModule.pressScale : 1.0
                Behavior on scale { NumberAnimation { duration: utilModule.feedbackDuration; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 120 } }

                CrispIcon {
                    anchors.centerIn: parent
                    text: vslider.icon
                    onTextChanged: soundPulse.restart()
                    SequentialAnimation on scale {
                        id: soundPulse
                        running: false
                        NumberAnimation { from: 0.82; to: 1.09; duration: 105; easing.type: Easing.OutCubic }
                        NumberAnimation { to: 1; duration: 115; easing.type: Easing.OutQuad }
                    }
                    fill: vslider.muted ? 1 : 0
                    iconSize: 18
                    color: vslider.muted
                        ? (Theme.colors.error ?? "#ffb4ab")
                        : utilModule.colText
                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                MouseArea {
                    id: viconMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    preventStealing: true
                    onClicked: (mouse) => {
                        mouse.accepted = true;
                        vslider.iconClicked();
                    }
                }
            }

            // Tactile Drag & Scroll Mouse Area
            MouseArea {
                id: vsliderMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                preventStealing: true

                function calcRatio(mouseY) {
                    return Math.max(0.0, Math.min(1.0, (height - 42 - mouseY) / Math.max(1, height - 74)));
                }

                onPressed: (mouse) => {
                    if (mouse.y >= height - 38) return; // Handled by icon pocket
                    vslider.dragVal = calcRatio(mouse.y);
                    vslider.moved(vslider.dragVal);
                }

                onPositionChanged: (mouse) => {
                    if (!pressed || vslider.dragVal < 0) return;
                    vslider.dragVal = calcRatio(mouse.y);
                    vslider.moved(vslider.dragVal);
                }

                function finishDrag() {
                    vslider.dragVal = -1;
                    utilModule.isDraggingBrightness = false;
                    utilModule.isDraggingVolume = false;
                    utilModule.isDraggingMic = false;
                }

                onReleased: finishDrag()
                onCanceled: finishDrag()

                onWheel: (wheel) => {
                    var step = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                    vslider.moved(Math.max(0.0, Math.min(1.0, vslider.currentRatio + step)));
                }
            }
        }
    }

    // ========================================================
    // REUSABLE MATERIAL YOU COMPONENTS
    // ========================================================

    // 1. Material You Pill Toggle (Wi-Fi, Bluetooth, Focus, Night Light)
    component MaterialPill: Rectangle {
        id: pill
        property string glyph: ""
        property string title: ""
        property string subtitle: ""
        property bool isActive: false
        property bool isSplit: false // If true, left circle toggles on/off, body opens detail
        property color activeColor: utilModule.colAccent
        signal toggleClicked()
        signal detailClicked()

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 44
        radius: ButtonShape.radius(height, pillBodyMouse.containsPress, pill.isActive)
        Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

        color: pill.isActive
            ? Qt.rgba(pill.activeColor.r, pill.activeColor.g, pill.activeColor.b, 0.16)
            : ((discMouse.containsMouse || pillBodyMouse.containsMouse) ? utilModule.colCardHover : utilModule.colCard)
        border.width: 0

        scale: pillBodyMouse.pressed ? 0.982 : ((discMouse.containsMouse || pillBodyMouse.containsMouse) ? 1.008 : 1.0)
        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 120 } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 10
            spacing: 8

            // Left: Circular Icon Disc
            Rectangle {
                id: discRect
                width: 32
                height: 32
                radius: 16
                color: pill.isActive ? pill.activeColor : (discMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.16) : Qt.rgba(255, 255, 255, 0.085))

                scale: discMouse.pressed ? 0.90 : 1.0
                Behavior on scale { NumberAnimation { duration: 90 } }
                Behavior on color { ColorAnimation { duration: 120 } }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: pill.glyph
                    fill: pill.isActive ? 1 : 0
                    iconSize: 18
                    color: pill.isActive ? "#101318" : utilModule.colText
                    Behavior on color { ColorAnimation { duration: 100 } }
                }

                MouseArea {
                    id: discMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: pill.toggleClicked()
                }
            }

            // Right: Text Content Area
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Layout.alignment: Qt.AlignVCenter

                Text {
                    Layout.fillWidth: true
                    text: pill.title
                    font.family: "Noto Sans"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: pill.isActive ? "#ffffff" : utilModule.colText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Text {
                    Layout.fillWidth: true
                    text: pill.subtitle
                    visible: pill.subtitle !== "" && pill.width >= 105
                    font.family: "Noto Sans"
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: pill.isActive ? pill.activeColor : utilModule.colSubtext
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            MaterialSymbol {
                visible: pill.isSplit && pill.width >= 120
                text: "chevron_right"
                iconSize: 16
                color: pill.isActive ? pill.activeColor : utilModule.colSubtext
                opacity: 0.65
            }
        }

        MouseArea {
            id: pillBodyMouse
            anchors.fill: parent
            anchors.leftMargin: 40
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (pill.isSplit) {
                    pill.detailClicked();
                } else {
                    pill.toggleClicked();
                }
            }
        }
    }

    // 2. Material You Circular Action Button (Lock, Power, etc.)
    component MaterialCircleBtn: Rectangle {
        id: cbtn
        property string glyph: ""
        property int fill: 0
        property color iconColor: utilModule.colText
        property color customBg: utilModule.colCard
        property color hoverBg: utilModule.colCardHover
        signal clicked()

        implicitWidth: 46
        implicitHeight: 46
        radius: ButtonShape.radius(height, cmouse.containsPress, false)
        Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        color: cmouse.containsMouse ? cbtn.hoverBg : cbtn.customBg
        border.width: 0

        scale: cmouse.pressed ? 0.90 : 1.0
        Behavior on scale { NumberAnimation { duration: 90 } }
        Behavior on color { ColorAnimation { duration: 110 } }

        MaterialSymbol {
            anchors.centerIn: parent
            text: cbtn.glyph
            fill: cbtn.fill
            iconSize: 20
            color: cbtn.iconColor
        }

        MouseArea {
            id: cmouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            onClicked: cbtn.clicked()
        }
    }

    // 3. Material 3 Unified Stadium Slider (split track, tactile icon button, auto-inverting labels, chevron routing)
    component MaterialSliderCard: Rectangle {
        id: scard
        property string title: ""
        property real value: 0.5
        property string icon: "volume_up"
        property string percentText: "50%"
        property bool muted: false
        property bool showChevron: false
        property color activeColor: utilModule.colAccent
        signal moved(real val)
        signal iconClicked()
        signal headerClicked()

        property real dragVal: -1
        readonly property real currentRatio: Math.max(0.0, Math.min(1.0, scard.dragVal >= 0 ? scard.dragVal : scard.value))

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 44
        radius: 14
        color: Qt.rgba(255, 255, 255, 0.08)
        border.width: 0

        scale: scardMouse.pressed ? 0.985 : (scardMouse.containsMouse ? 1.006 : 1.0)
        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

        // Dynamic Fill Stadium Track
        Item {
            anchors.fill: parent
            clip: true

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: scard.muted ? 0 : Math.max(0, Math.min(parent.width, parent.width * scard.currentRatio))
                radius: scard.radius
                color: scard.muted ? Qt.rgba(255, 255, 255, 0.15) : scard.activeColor

                Behavior on width {
                    enabled: scard.dragVal < 0
                    NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                }
            }
        }

        // Left Icon Interactive Button Circle
        Rectangle {
            id: iconBtn
            anchors.left: parent.left
            anchors.leftMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            width: 32
            height: 32
            radius: 16
            z: 6
            color: iconMouse.containsMouse ? (scard.currentRatio >= 0.14 ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(255, 255, 255, 0.10)) : "transparent"
            scale: iconMouse.pressed ? 0.90 : 1.0
            Behavior on scale { NumberAnimation { duration: 75 } }
            Behavior on color { ColorAnimation { duration: 120 } }

            MaterialSymbol {
                anchors.centerIn: parent
                text: scard.icon
                fill: 1
                iconSize: 18
                color: scard.muted
                    ? "#ff6961"
                    : (scard.currentRatio >= 0.12 ? "#101318" : utilModule.colText)
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            MouseArea {
                id: iconMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: scard.iconClicked()
            }
        }

        // Right Percentage Readout + Chevron Row
        RowLayout {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            z: 6

            Text {
                text: scard.percentText
                font.family: "Noto Sans"
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                color: scard.muted
                    ? "#ff6961"
                    : (scard.currentRatio >= 0.85 ? "#101318" : "#ffffff")
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            Rectangle {
                visible: scard.showChevron
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                radius: 11
                color: chevronMouse.containsMouse ? (scard.currentRatio >= 0.94 ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(255, 255, 255, 0.12)) : "transparent"
                scale: chevronMouse.pressed ? 0.88 : 1.0
                Behavior on scale { NumberAnimation { duration: 75 } }
                Behavior on color { ColorAnimation { duration: 120 } }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "chevron_right"
                    iconSize: 15
                    color: scard.currentRatio >= 0.94 ? "#101318" : (chevronMouse.containsMouse ? "#ffffff" : utilModule.colSubtext)
                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                MouseArea {
                    id: chevronMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    onClicked: scard.headerClicked()
                }
            }
        }

        // Tactile Drag & Wheel Handler for the whole slider
        MouseArea {
            id: scardMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            preventStealing: true

            function calcRatio(mouseX) {
                return Math.max(0.0, Math.min(1.0, mouseX / Math.max(1, width)));
            }

            onPressed: (mouse) => {
                if (mouse.x <= 40) return; // Handled by iconBtn
                if (scard.showChevron && mouse.x >= width - 36) return; // Handled by chevron
                scard.dragVal = calcRatio(mouse.x);
                scard.moved(scard.dragVal);
            }

            onPositionChanged: (mouse) => {
                if (!pressed || scard.dragVal < 0) return;
                scard.dragVal = calcRatio(mouse.x);
                scard.moved(scard.dragVal);
            }

            onReleased: {
                scard.dragVal = -1;
                utilModule.isDraggingBrightness = false;
                utilModule.isDraggingVolume = false;
            }

            onWheel: (wheel) => {
                var step = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                scard.moved(Math.max(0.0, Math.min(1.0, scard.currentRatio + step)));
            }
        }
    }

    // 5. Compact Tonal Squircle for Secondary Hardware Tools (Icon-only)
    component MaterialChipBtn: Rectangle {
        id: chip
        property string glyph: ""
        property bool lit: false
        property bool isSplit: true
        property color tint: utilModule.colAccent
        signal clicked()

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 36
        radius: ButtonShape.radius(height, chipMouse.containsPress, chip.lit)
        Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

        color: chip.lit
            ? Qt.rgba(chip.tint.r, chip.tint.g, chip.tint.b, 0.20)
            : (chipMouse.containsMouse ? utilModule.colCardHover : utilModule.colCard)
        border.width: 0

        scale: chipMouse.pressed ? 0.92 : 1.0
        Behavior on scale { NumberAnimation { duration: 90 } }
        Behavior on color { ColorAnimation { duration: 110 } }

        MaterialSymbol {
            anchors.centerIn: parent
            text: chip.glyph
            fill: chip.lit ? 1 : 0
            iconSize: 18
            color: chip.lit ? chip.tint : (chipMouse.containsMouse ? utilModule.colText : utilModule.colSubtext)
            Behavior on color { ColorAnimation { duration: 100 } }
        }

        MouseArea {
            id: chipMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            onClicked: chip.clicked()
        }
    }

    // 6. Compact Header Quick Action MatusIconButton (Circle <-> Cookie9Sided morph + spring leap + ripple)
    // Keep each shortcut’s full column clickable, including the inset around its highlight.
    // Keep readouts clear of the handle, even near maximum volume.
    component LevelRow: RowLayout {
        property alias slider: track
        Layout.fillWidth: true
        spacing: 6
        MatusCtrl.MatusSlider {
            id: track
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            animateValueChanges: false
            trackHeight: 30
            handleHeight: 36
            cornerRadius: 15
            inactiveColor: Matus.Theming.surfaceContainerHigh
        }
        CrispText {
            Layout.preferredWidth: 42
            horizontalAlignment: Text.AlignRight
            text: !track.valueReady ? "—" : track.muted ? "Muted" : Math.round(track.currentRatio * 100) + "%"
            color: track.muted ? Theme.error : utilModule.colSubtext
            font.pixelSize: 12
            weightAxis: 550
            font.features: ({ "tnum": 1 })
        }
    }

    readonly property int mainTileHeight: 56

    component ToolTile: MatusCtrl.MatusQuickTile {
        property bool upper: false
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: utilModule.mainTileHeight
        inactiveColor: Matus.Theming.surfaceContainer
        topLeftRadius: upper ? targetRadius : 6
        topRightRadius: upper ? targetRadius : 6
        bottomLeftRadius: upper ? 6 : targetRadius
        bottomRightRadius: upper ? 6 : targetRadius
        hoverScale: 1
        nudgeY: 0
    }

    component ControlTile: AbstractButton {
        id: tile
        required property string glyph
        property bool lit: false
        property string hint: ""
        property color tint: utilModule.colAccent
        property color onTint: Theme.onAccent
        readonly property color ink: lit ? onTint : Matus.Theming.surfaceOn
        signal secondary()

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.minimumWidth: 0
        Layout.preferredHeight: 52
        padding: 0
        hoverEnabled: true
        Accessible.name: text
        Accessible.description: hint
        ToolTip.visible: hovered && !down
        ToolTip.delay: 550
        ToolTip.text: text + (hint ? " · " + hint : "")
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: tile.secondary()
        }
        onPressed: ripple.triggerRipple(Math.max(0, Math.min(face.width, pressX - face.x)),
                                        Math.max(0, Math.min(face.height, pressY - face.y)))

        background: Item {
            Rectangle {
                id: face
                anchors.fill: parent
                radius: ButtonShape.radius(height, tile.down, tile.lit)
                Behavior on radius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                color: tile.lit ? tile.tint : tile.hovered || tile.visualFocus
                    ? Matus.Theming.surfaceContainerHighest : Matus.Theming.surfaceContainerHigh
                Behavior on color { ColorAnimation { duration: 120 } }
                Matus.MatusRipple {
                    id: ripple
                    anchors.fill: parent
                    cornerRadius: face.radius
                    rippleColor: tile.lit ? tile.onTint : tile.tint
                }
            }
        }
        contentItem: Item {
            VectorIcon {
                anchors.centerIn: parent
                name: tile.glyph
                size: 20
                ink: tile.ink
                progress: tile.lit || tile.hovered ? 1 : 0
                scale: tile.down ? 0.88 : (tile.hovered ? 1.06 : 1)
                Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                Behavior on progress { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            }
        }
    }

    component HeaderQuickBtn: AbstractButton {
        id: hbtn
        required property string glyph
        required property string hint
        required property int btnIndex
        property int hoveredIndex: -1
        property bool active: false
        property color accent: utilModule.colAccent
        property color ink: Matus.Theming.surfaceOn
        readonly property bool engaged: hovered || visualFocus
        readonly property bool anyHovered: hoveredIndex >= 0
        readonly property bool isNeighbor: anyHovered && Math.abs(hoveredIndex - btnIndex) === 1
        property real hoverProgress: engaged ? 1 : 0
        Behavior on hoverProgress {
            NumberAnimation {
                duration: hbtn.engaged ? 155 : 125
                easing.type: Easing.OutCubic
            }
        }

        Layout.preferredWidth: 28
        Layout.preferredHeight: 32
        padding: 0
        hoverEnabled: true
        Accessible.name: hint
        HoverHandler { cursorShape: Qt.PointingHandCursor }

        ToolTip {
            visible: hbtn.hovered && !hbtn.down
            delay: 360
            y: hbtn.height + 6
            x: {
                const centered = (hbtn.width - implicitWidth) / 2;
                if (hbtn.btnIndex === 0) return Math.max(centered, -6);
                if (hbtn.btnIndex >= 7) return Math.min(centered, hbtn.width - implicitWidth + 4);
                return centered;
            }
            padding: 0
            topPadding: 4
            bottomPadding: 4
            leftPadding: 9
            rightPadding: 9
            enter: Transition {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120; easing.type: Easing.OutCubic }
            }
            exit: Transition {
                NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 90 }
            }
            background: Rectangle {
                radius: 8
                color: Matus.Theming.surfaceContainerHighest
                border.width: 1
                border.color: Qt.alpha(utilModule.colText, 0.10)
            }
            contentItem: CrispText {
                text: hbtn.hint
                font.pixelSize: 11
                weightAxis: 500
                color: utilModule.colText
            }
        }

        background: Item {}
        contentItem: Item {
            HeaderActionIcon {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: hbtn.down ? 0.5 : -hbtn.hoverProgress
                name: hbtn.glyph
                progress: hbtn.hoverProgress
                active: hbtn.active
                ink: hbtn.active || hbtn.engaged ? hbtn.accent : hbtn.ink
                opacity: hbtn.down ? 0.78
                    : hbtn.engaged || hbtn.active ? 1.0
                    : hbtn.isNeighbor ? 0.84
                    : hbtn.anyHovered ? 0.76
                    : 0.86
                scale: hbtn.down ? 0.94 : 1 + 0.10 * hbtn.hoverProgress
                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Behavior on ink { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
            }

            // Crisp floating micro-bar indicator (never a background box behind the glyph)
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 2.0
                width: hbtn.down ? 6 : hbtn.engaged ? 10 : hbtn.active ? 3 : 0
                height: hbtn.engaged ? 2 : 3
                radius: height / 2
                color: hbtn.accent
                opacity: hbtn.engaged ? 1.0 : hbtn.active ? (hbtn.anyHovered ? 0.50 : 0.92) : 0
                Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 140 } }
            }
        }
    }

    component SettingsGroup: ColumnLayout {
        id: group
        property string heading: ""
        default property alias rows: groupRows.data
        Layout.fillWidth: true
        spacing: 5

        CrispText {
            visible: group.heading !== ""
            Layout.leftMargin: 4
            text: group.heading
            font.pixelSize: 12
            weightAxis: 590
            color: utilModule.colAccent
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: groupRows.implicitHeight + 8
            radius: 16
            color: Matus.Theming.surfaceContainer
            ColumnLayout {
                id: groupRows
                y: 4
                width: parent.width
                spacing: 0
            }
        }
    }

    component InlineOptions: Item {
        id: options
        required property bool expanded
        required property Component controls
        readonly property bool moving: resize.running
        readonly property real naturalHeight: (body.item?.implicitHeight ?? 0) + 20
        property real revealHeight: expanded ? naturalHeight : 0
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(revealHeight)
        Layout.minimumHeight: Layout.preferredHeight
        Layout.maximumHeight: Layout.preferredHeight
        clip: true
        enabled: expanded
        visible: expanded || revealHeight > 0

        Behavior on revealHeight {
            enabled: utilModule.showingQuickSettings
            NumberAnimation {
                id: resize
                duration: Prefs.fluidMotion ? (options.expanded ? 225 : 185) : (options.expanded ? 270 : 215)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: NotchConfig.curveMorph
            }
        }

        // Keep controls at their final size while the card reveals them.
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 8
            height: options.naturalHeight - 4
            radius: 12
            topLeftRadius: 4
            topRightRadius: 4
            color: Qt.alpha(utilModule.colAccent, 0.055)
            opacity: body.opacity
        }
        Loader {
            id: body
            active: false
            readonly property bool requested: options.expanded
            onRequestedChanged: if (requested) active = true
            Component.onCompleted: if (requested) active = true
            sourceComponent: options.controls
            x: 14
            y: 8
            width: parent.width - 28
            opacity: NotchConfig.revealBetween(options.revealHeight / Math.max(1, options.naturalHeight), 0.08, 0.72)
        }
    }

    component QuickSettingSwitch: Switch {
        id: setting
        required property string glyph
        property string detail: ""
        readonly property bool expanded: detail !== "" && utilModule.quickDetail === detail
        property string summary: ""
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        AbstractButton {
            visible: setting.detail !== ""
            z: 1
            anchors.fill: parent
            anchors.rightMargin: 64
            Accessible.name: setting.text + " options"
            onClicked: utilModule.quickDetail = setting.expanded ? "" : setting.detail
            MaterialSymbol {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                iconSize: 17
                text: "expand_more"
                rotation: setting.expanded ? 180 : 0
                Behavior on rotation {
                    NumberAnimation { duration: 185; easing.type: Easing.BezierSpline; easing.bezierCurve: NotchConfig.curveSpatial }
                }
                color: setting.expanded || parent.hovered || parent.visualFocus ? utilModule.colAccent : utilModule.colSubtext
            }
        }

        Layout.fillWidth: true
        Layout.preferredHeight: 40
        leftPadding: 14
        rightPadding: detail ? 88 : 64
        hoverEnabled: true

        background: Rectangle {
            x: 4
            width: setting.width - 8
            radius: 12
            bottomLeftRadius: setting.expanded ? 4 : 12
            bottomRightRadius: bottomLeftRadius
            color: setting.expanded ? Qt.alpha(utilModule.colAccent, 0.13)
                : setting.hovered || setting.visualFocus ? utilModule.colCardHover : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
        }

        contentItem: RowLayout {
            spacing: 10

            Matus.MatusIcon {
                text: setting.glyph
                font.pixelSize: 18
                fill: 0
                color: setting.checked || Prefs.materialAccent === "icons" ? Theme.iconAccent : utilModule.colSubtext
            }

            CrispText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: setting.text
                font.pixelSize: 14
                color: utilModule.colText
                elide: Text.ElideRight
            }
            CrispText {
                visible: setting.summary !== ""
                text: setting.summary
                font.pixelSize: 12
                weightAxis: 430
                color: utilModule.colSubtext
            }
        }

        indicator: Rectangle {
            x: setting.width - width - 14
            y: (setting.height - height) / 2
            width: 36
            height: 20
            radius: 10
            color: setting.checked ? utilModule.colAccent : Matus.Theming.surfaceContainerHighest
            Behavior on color { ColorAnimation { duration: 130 } }

            Rectangle {
                x: setting.checked ? 19 : 3
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                radius: 7
                color: setting.checked ? Theme.m3.on_primary : utilModule.colSubtext
                Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            }
        }
    }

    component AudioDeviceGroup: ColumnLayout {
        id: group
        required property string heading
        required property string emptyText
        required property var devices
        property bool input: false
        signal chosen(string name)

        Layout.fillWidth: true
        spacing: 4

        CrispText {
            Layout.leftMargin: 3
            text: group.heading
            color: Theme.alpha(Theme.text, 0.78)
            font.pixelSize: 12
            weightAxis: 580
        }

        CrispText {
            Layout.fillWidth: true
            Layout.leftMargin: 3
            Layout.preferredHeight: 24
            verticalAlignment: Text.AlignVCenter
            visible: group.devices.length === 0
            text: utilModule.audioDevicesReady ? group.emptyText : "Looking for devices…"
            color: Theme.alpha(Theme.text, 0.64)
            font.pixelSize: 12
            weightAxis: 430
        }

        Repeater {
            model: group.devices

            MatusCtrl.MatusQuickTile {
                id: device
                required property var modelData

                Layout.fillWidth: true
                Layout.preferredHeight: 32
                splitAction: false
                title: utilModule.cleanDeviceName(modelData.name, modelData.desc)
                icon: group.input ? "mic" : utilModule.getSinkIcon(modelData.name, modelData.desc)
                active: modelData.isDefault
                trailingIcon: active ? "check" : ""
                squareRadius: 11
                hoverScale: 1
                activeFocusOnTab: true
                border.width: activeFocus ? 1 : 0
                border.color: active ? onAccentColor : accentColor
                Accessible.role: Accessible.RadioButton
                Accessible.name: title
                Accessible.checkable: true
                Accessible.checked: active
                Accessible.onPressAction: clicked()
                Keys.onSpacePressed: clicked()
                Keys.onReturnPressed: clicked()

                onClicked: {
                    if (!active)
                        group.chosen(modelData.name);
                }
            }
        }
    }

    // ========================================================
    // MAIN LAYOUT
    // ========================================================
    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 14
        anchors.bottomMargin: 14
        spacing: 10

        // ── TOP HEADER BAR ─────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: utilModule.activeSection === "" ? 40 : 32
            spacing: 8

            Matus.MatusIconButton {
                visible: utilModule.activeSection !== ""
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                buttonSize: 30
                iconSize: 17
                iconFill: 1
                iconName: "arrow_back"
                restShape: Matus.MaterialShape.Shape.Circle
                morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                engage: Matus.MatusIconButton.Engage.Leap
                bgColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
                hoverColor: Qt.alpha(utilModule.colAccent, 0.22)
                iconColor: utilModule.colAccent
                hoverIconColor: utilModule.colAccent
                rippleColor: utilModule.colAccent
                onClicked: utilModule.navigateBack()
            }

            // Title & Date Subtitle
            ColumnLayout {
                spacing: 0
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredWidth: 120
                Layout.alignment: Qt.AlignVCenter

                CrispText {
                    Layout.fillWidth: true
                    text: utilModule.showingQuickSettings ? "Quick Settings"
                        : utilModule.activeSection === "audio" ? "Sound Devices"
                        : (utilModule.activeSection === "vpn" ? "VPN & Privacy"
                        : (utilModule.activeSection === "nightlight" ? "Night Light" : Qt.formatTime(clock.date, "hh:mm")))
                    font.pixelSize: utilModule.activeSection === "" ? 21 : utilModule.showingQuickSettings ? 17 : 14
                    weightAxis: 560
                    color: utilModule.colText
                    elide: Text.ElideRight
                }

                CrispText {
                    Layout.fillWidth: true
                    visible: !utilModule.showingQuickSettings
                    text: utilModule.activeSection === "audio" ? "Choose an output or microphone"
                        : (utilModule.activeSection === "vpn" ? "Select network provider or quick-connect"
                        : (utilModule.activeSection === "nightlight"
                            ? (utilModule.nightLightActive
                                ? (utilModule.nightLightTemp + "K · " + utilModule.tempWarmthLabel(utilModule.nightLightTemp))
                                : (utilModule.nightLightAuto
                                    ? ("Auto · " + utilModule.nightLightFrom + " – " + utilModule.nightLightTo)
                                    : "Warmth, gamma & schedule"))
                            : Qt.formatDate(clock.date, "ddd, MMM d")))
                    font.pixelSize: 11
                    weightAxis: 430
                    color: utilModule.colSubtext
                    elide: Text.ElideRight
                }
            }

            // Quick shortcuts and system actions
            Rectangle {
                id: shortcutPill
                property int hoveredIdx: -1
                Layout.preferredWidth: shortcuts.implicitWidth + 14
                Layout.preferredHeight: 32
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                visible: utilModule.activeSection === ""
                radius: 16
                color: Matus.Theming.surfaceContainer
                border.width: 1
                border.color: Qt.alpha(utilModule.colText, 0.07)

                RowLayout {
                    id: shortcuts
                    anchors.centerIn: parent
                    spacing: 2
                    HeaderQuickBtn {
                        btnIndex: 0
                        hoveredIndex: shortcutPill.hoveredIdx
                        glyph: "more"
                        hint: "More"
                        onHoveredChanged: shortcutPill.hoveredIdx = hovered ? btnIndex : (shortcutPill.hoveredIdx === btnIndex ? -1 : shortcutPill.hoveredIdx)
                        onClicked: root.switchMode("more", false)
                    }
                    HeaderQuickBtn {
                        btnIndex: 1
                        hoveredIndex: shortcutPill.hoveredIdx
                        glyph: "lyrics"
                        hint: Config.options.bar.showMediaLyrics ? "Hide bar lyrics" : "Show bar lyrics"
                        active: Config.options.bar.showMediaLyrics
                        Accessible.role: Accessible.Button
                        Accessible.checkable: true
                        Accessible.checked: active
                        onHoveredChanged: shortcutPill.hoveredIdx = hovered ? btnIndex : (shortcutPill.hoveredIdx === btnIndex ? -1 : shortcutPill.hoveredIdx)
                        onClicked: Config.options.bar.showMediaLyrics = !Config.options.bar.showMediaLyrics
                    }

                    HeaderQuickBtn {
                        btnIndex: 2
                        hoveredIndex: shortcutPill.hoveredIdx
                        glyph: "notes"
                        hint: "Notepad"
                        onHoveredChanged: shortcutPill.hoveredIdx = hovered ? btnIndex : (shortcutPill.hoveredIdx === btnIndex ? -1 : shortcutPill.hoveredIdx)
                        onClicked: root.switchMode("notes", false)
                    }

                    HeaderQuickBtn {
                        btnIndex: 3
                        hoveredIndex: shortcutPill.hoveredIdx
                        glyph: "palette"
                        hint: "Color Picker"
                        onHoveredChanged: shortcutPill.hoveredIdx = hovered ? btnIndex : (shortcutPill.hoveredIdx === btnIndex ? -1 : shortcutPill.hoveredIdx)
                        onClicked: utilModule.triggerColorPicker()
                    }

                    HeaderQuickBtn {
                        btnIndex: 4
                        hoveredIndex: shortcutPill.hoveredIdx
                        glyph: "wallsort"
                        hint: "Sort wallpapers by theme color"
                        onHoveredChanged: shortcutPill.hoveredIdx = hovered ? btnIndex : (shortcutPill.hoveredIdx === btnIndex ? -1 : shortcutPill.hoveredIdx)
                        onClicked: root.switchMode("wallsort", false)
                    }

                    HeaderQuickBtn {
                        btnIndex: 5
                        hoveredIndex: shortcutPill.hoveredIdx
                        glyph: "taskmanager"
                        hint: "Task Manager"
                        onHoveredChanged: shortcutPill.hoveredIdx = hovered ? btnIndex : (shortcutPill.hoveredIdx === btnIndex ? -1 : shortcutPill.hoveredIdx)
                        onClicked: root.switchMode("taskmanager", false)
                    }

                    HeaderQuickBtn {
                        btnIndex: 6
                        hoveredIndex: shortcutPill.hoveredIdx
                        glyph: "settings"
                        hint: "Quick Settings"
                        onHoveredChanged: shortcutPill.hoveredIdx = hovered ? btnIndex : (shortcutPill.hoveredIdx === btnIndex ? -1 : shortcutPill.hoveredIdx)
                        onClicked: utilModule.activeSection = "settings"
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 14
                        Layout.leftMargin: 4
                        Layout.rightMargin: 4
                        color: Qt.alpha(utilModule.colText, shortcutPill.hoveredIdx >= 0 ? 0.10 : 0.16)
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }

                    HeaderQuickBtn {
                        btnIndex: 7
                        hoveredIndex: shortcutPill.hoveredIdx
                        glyph: "lock"
                        hint: "Lock Screen"
                        onHoveredChanged: shortcutPill.hoveredIdx = hovered ? btnIndex : (shortcutPill.hoveredIdx === btnIndex ? -1 : shortcutPill.hoveredIdx)
                        onClicked: {
                            root.collapseToIdle();
                            Quickshell.execDetached(["sh", "-c", "qs ipc call lock lock >/dev/null 2>&1 || pidof hyprlock || hyprlock"]);
                        }
                    }

                    HeaderQuickBtn {
                        btnIndex: 8
                        hoveredIndex: shortcutPill.hoveredIdx
                        glyph: "power"
                        hint: "Power Menu"
                        accent: Theme.colors.error ?? "#ffb4ab"
                        ink: Qt.alpha(Theme.colors.error ?? "#ffb4ab", 0.85)
                        onHoveredChanged: shortcutPill.hoveredIdx = hovered ? btnIndex : (shortcutPill.hoveredIdx === btnIndex ? -1 : shortcutPill.hoveredIdx)
                        onClicked: root.switchMode("powermenu", false)
                    }
                }
            }

            // Quick Disconnect Button in Header when in VPN subview
            Rectangle {
                visible: utilModule.activeSection === "vpn" && (utilModule.vpnActive || utilModule.vpnConnecting)
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                width: headerDisconnectText.implicitWidth + 16
                height: 24
                radius: 12
                color: headerDiscMouse.containsMouse ? Qt.rgba(255, 105, 97, 0.25) : Qt.rgba(255, 105, 97, 0.14)
                border.width: 0

                CrispText {
                    id: headerDisconnectText
                    anchors.centerIn: parent
                    text: utilModule.vpnConnecting ? "Cancel" : "Disconnect"
                    font.pixelSize: 11
                    weightAxis: 580
                    color: Theme.colors.error ?? "#ff6961"
                }

                MouseArea {
                    id: headerDiscMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    onClicked: utilModule.toggleVpn()
                }
            }
        }

        // ── 1. MAIN CONTROL CENTER VIEW (ZENITH + MATUSHELL EXPRESSIVE) ──────────
        ColumnLayout {
            id: mainViewContainer
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: 10
            visible: utilModule.activeSection === ""

            // Connectivity
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: utilModule.mainTileHeight
                spacing: 8

                MatusCtrl.MatusQuickTile {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: utilModule.mainTileHeight
                    connectivity: true
                    squareRadius: 18
                    inactiveColor: Matus.Theming.surfaceContainerHigh
                    showChevron: true
                    nudgeY: 0
                    hoverScale: 1
                    icon: (utilModule.activeNetType === "eth") ? "lan" : (utilModule.wifiEnabled ? "wifi" : "wifi_off")
                    title: (utilModule.activeNetType === "eth") ? "Ethernet" : "Wi-Fi"
                    accentColor: utilModule.connectivityTone.accent
                    onAccentColor: utilModule.connectivityTone.onAccent
                    subtitle: {
                        if (utilModule.activeNetType === "eth") return "Connected";
                        if (!utilModule.wifiEnabled) return "Off";
                        if (utilModule.activeNetName !== "") {
                            return utilModule.activeNetName;
                        }
                        return "Disconnected";
                    }
                    active: (utilModule.activeNetType === "eth") || (utilModule.wifiEnabled && utilModule.activeNetName !== "")
                    chipLit: utilModule.wifiEnabled
                    onIconClicked: utilModule.toggleWifi()
                    onClicked: root.switchMode("wifi", false)
                }

                MatusCtrl.MatusQuickTile {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: utilModule.mainTileHeight
                    connectivity: true
                    squareRadius: 18
                    inactiveColor: Matus.Theming.surfaceContainerHigh
                    showChevron: true
                    nudgeY: 0
                    hoverScale: 1
                    icon: utilModule.btEnabled ? "bluetooth" : "bluetooth_disabled"
                    title: "Bluetooth"
                    accentColor: utilModule.connectivityTone.accent
                    onAccentColor: utilModule.connectivityTone.onAccent
                    subtitle: {
                        if (!utilModule.btEnabled) return "Off";
                        if (utilModule.activeBtName) return utilModule.activeBtName;
                        return "";
                    }
                    active: utilModule.btEnabled && utilModule.activeBtName !== ""
                    chipLit: utilModule.btEnabled
                    onIconClicked: utilModule.toggleBluetooth()
                    onClicked: root.switchMode("bluetooth", false)
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                LevelRow {
                    slider {
                        value: utilModule.audioVolume
                        valueReady: utilModule.volumeReady
                        icon: utilModule.audioMuted ? "volume_off" : (utilModule.audioVolume > 0.5 ? "volume_up" : (utilModule.audioVolume > 0 ? "volume_down" : "volume_mute"))
                        muted: utilModule.audioMuted
                        onMoved: (val, d) => {
                            utilModule.isDraggingVolume = d >= 0;
                            utilModule.setVolume(val);
                        }
                        onIconClicked: utilModule.toggleMute()
                    }
                }
                LevelRow {
                    slider {
                        value: utilModule.displayBrightness
                        valueReady: utilModule.brightnessReady
                        icon: "light_mode"
                        muted: false
                        onMoved: (val, d) => {
                            utilModule.isDraggingBrightness = d >= 0;
                            utilModule.setBrightness(val);
                        }
                        onIconClicked: utilModule.setBrightness(utilModule.displayBrightness > 0.5 ? 0.2 : 0.8)
                    }
                }
                LevelRow {
                    slider {
                        value: utilModule.audioMicVolume
                        valueReady: utilModule.microphoneReady
                        icon: utilModule.audioMicMuted ? "mic_off" : "mic"
                        muted: utilModule.audioMicMuted
                        onMoved: (val, d) => {
                            utilModule.isDraggingMic = d >= 0;
                            utilModule.setMicVolume(val);
                        }
                        onIconClicked: utilModule.toggleMicMute()
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                uniformCellSizes: true
                spacing: 8
                ControlTile {
                    text: "Hotspot"
                    glyph: "wifi_tethering"
                    lit: root.hotspot.active
                    hint: "Hotspot settings · Right-click to toggle"
                    onClicked: root.switchMode("hotspot", true)
                    onSecondary: root.hotspot.request("toggle")
                }
                ControlTile {
                    text: "Night Light"
                    glyph: utilModule.nightLightAuto ? "night_sight_auto" : "bedtime"
                    lit: utilModule.nightLightActive
                    tint: utilModule.displayTone.accent
                    onTint: utilModule.displayTone.onAccent
                    hint: (lit ? utilModule.nightLightTemp + " K · " : "") + "Right-click to adjust"
                    onClicked: utilModule.toggleNightLight()
                    onSecondary: utilModule.activeSection = "nightlight"
                }
                ControlTile {
                    text: "Wallhaven"
                    glyph: "landscape"
                    hint: "Right-click for Pixiv"
                    onSecondary: root.switchMode("pixiv", false)
                    onClicked: root.switchMode("wallhaven", false)
                }
                ControlTile {
                    text: "Anime"
                    glyph: "live_tv"
                    hint: "Watchlist and episode schedule"
                    onClicked: root.switchMode("anime", false)
                }
                ControlTile {
                    text: "Do not disturb"
                    glyph: lit ? "notifications_paused" : "notifications_off"
                    lit: root.dndEnabled
                    tint: utilModule.notificationTone.accent
                    onTint: utilModule.notificationTone.onAccent
                    onClicked: utilModule.toggleDnd()
                }
                ControlTile {
                    text: "Caffeine"
                    glyph: "coffee"
                    lit: utilModule.caffeineActive
                    hint: "Keep the screen awake"
                    onClicked: utilModule.toggleCaffeine()
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: utilModule.mainTileHeight
                    spacing: 8

                    ToolTile {
                        upper: true
                        icon: "translate"
                        title: "Translate"
                        subtitle: ShellTranslator.watching ? "Watching highlights" : "Text & highlights"
                        chipLit: ShellTranslator.watching
                        splitAction: false
                        onClicked: root.switchMode("translate", false)
                    }

                    ToolTile {
                        upper: true
                        icon: "document_scanner"
                        title: "Extract Text"
                        subtitle: ImageText.busy ? "Reading text…" : "Screen & clipboard"
                        chipLit: ImageText.busy
                        splitAction: false
                        onClicked: root.switchMode("imageText", false)
                    }
                }

                // Audio Output & Screen Record split tiles
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: utilModule.mainTileHeight
                    spacing: 8

                    ToolTile {
                        icon: utilModule.audioMuted ? "volume_off" : (utilModule.defaultSink ? utilModule.getSinkIcon(utilModule.defaultSink.name, utilModule.defaultSink.desc) : "speaker")
                        title: "Audio Output"
                        subtitle: utilModule.defaultSink ? utilModule.cleanDeviceName(utilModule.defaultSink.name, utilModule.defaultSink.desc) : "Default Device"
                        active: false
                        chipLit: !utilModule.audioMuted
                        onIconClicked: utilModule.toggleMute()
                        onClicked: {
                            utilModule.activeSection = "audio";
                            fetchAudioDevices.running = true;
                        }
                    }

                    ToolTile {
                        icon: root.isScreenRecording ? "stop_circle" : "radio_button_checked"
                        title: "Screen Record"
                        subtitle: root.isScreenRecording ? "Recording" : "Ready"
                        active: root.isScreenRecording
                        chipLit: false
                        accentColor: root.isScreenRecording ? (Theme.colors.error ?? "#ff453a") : utilModule.colAccent
                        onIconClicked: {
                            if (root.isScreenRecording) {
                                root.stopRecording();
                            } else {
                                root.startRecording(false);
                            }
                        }
                        onClicked: root.switchMode("recorder", false)
                    }
                }
            }
        }

        Loader {
            id: quickSettingsContainer
            readonly property bool selected: utilModule.showingQuickSettings
            visible: selected
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            active: false
            onSelectedChanged: if (selected) active = true
            Component.onCompleted: if (selected) active = true
            sourceComponent: Flickable {
                readonly property bool resizingRows: materialDetails.moving || dockDetails.moving || glassDetails.moving || visualizerDetails.moving || wallTransDetails.moving
                contentWidth: width
                contentHeight: quickSettingsRows.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height + 1
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                ColumnLayout {
                    id: quickSettingsRows
                    width: parent.width
                    spacing: 12

                    SettingsGroup {
                        heading: "Bar & dock"
                        QuickSettingSwitch {
                            glyph: "toolbar"
                            text: "Attached bar"
                            checked: Prefs.barAttached
                            onToggled: Prefs.barAttached = checked
                        }
                        QuickSettingSwitch {
                            glyph: "visibility_off"
                            text: "Auto-hide bar"
                            checked: Prefs.barAutoHide
                            onToggled: Prefs.barAutoHide = checked
                        }
                        QuickSettingSwitch {
                            glyph: "timer"
                            text: "Timers & stopwatch in bar"
                            summary: checked ? "Bar" : "Bubble"
                            checked: Prefs.clockInBar
                            onToggled: Prefs.clockInBar = checked
                        }
                        QuickSettingSwitch {
                            glyph: "dock_to_bottom"
                            id: dockRow
                            text: "Dock"
                            detail: text
                            summary: checked ? (Prefs.dockIconSize + " px") : ""
                            checked: Prefs.dockEnabled
                            onToggled: Prefs.dockEnabled = checked
                        }
                        InlineOptions {
                            id: dockDetails
                            expanded: dockRow.expanded
                            controls: ColumnLayout {
                                spacing: 8
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    Repeater {
                                        model: [
                                            ["icons", "Icons & layout"],
                                            ["glass", "Liquid glass"]
                                        ]
                                        MatusCtrl.MatusExpressiveButton {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            buttonHeight: 32
                                            text: modelData[1]
                                            active: utilModule.dockTab === modelData[0]
                                            onClicked: utilModule.dockTab = modelData[0]
                                        }
                                    }
                                }

                                // Icons & layout tab
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    visible: utilModule.dockTab === "icons"

                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: 3
                                        columnSpacing: 4
                                        rowSpacing: 4
                                        Repeater {
                                            model: [
                                                ["Auto-hide", "dockAutoHide"],
                                                ["Running apps", "dockShowRunning"],
                                                ["Dots", "dockShowIndicators"],
                                                ["Magnify", "dockMagnify"],
                                                ["Tooltips", "dockShowTooltips"],
                                                ["Icon tiles", "dockIconTiles"]
                                            ]
                                            MatusCtrl.MatusExpressiveButton {
                                                required property var modelData
                                                Layout.fillWidth: true
                                                Layout.preferredWidth: 1
                                                buttonHeight: 32
                                                horizontalPadding: 6
                                                fontSize: 12
                                                text: modelData[0]
                                                active: Boolean(Prefs[modelData[1]])
                                                onClicked: Prefs[modelData[1]] = !Prefs[modelData[1]]
                                            }
                                        }
                                    }

                                    Repeater {
                                        model: [
                                            ["Icon size", "dockIconSize", 28, 64, "px"],
                                            ["Icon padding", "dockIconPadding", 0, 14, "px"],
                                            ["Spacing", "dockSpacing", 2, 28, "px"],
                                            ["Radius", "dockRadius", 6, 44, "px"],
                                            ["Bottom gap", "dockBottomMargin", 0, 40, "px"]
                                        ]
                                        RowLayout {
                                            id: dockIconOpt
                                            required property var modelData
                                            Layout.fillWidth: true
                                            spacing: 8
                                            CrispText { Layout.preferredWidth: 88; text: dockIconOpt.modelData[0]; color: utilModule.colText; font.pixelSize: 13 }
                                            MatusCtrl.MatusSlider {
                                                Layout.fillWidth: true
                                                trackHeight: 22
                                                handleHeight: 30
                                                iconClickable: false
                                                icon: ""
                                                value: (Prefs[dockIconOpt.modelData[1]] - dockIconOpt.modelData[2]) / (dockIconOpt.modelData[3] - dockIconOpt.modelData[2])
                                                onMoved: val => Prefs[dockIconOpt.modelData[1]] = Math.round(dockIconOpt.modelData[2] + val * (dockIconOpt.modelData[3] - dockIconOpt.modelData[2]))
                                            }
                                            CrispText { Layout.preferredWidth: 46; horizontalAlignment: Text.AlignRight; text: Prefs[dockIconOpt.modelData[1]] + " " + dockIconOpt.modelData[4]; color: utilModule.colSubtext; font.pixelSize: 12 }
                                        }
                                    }
                                }

                                // 1:1 iNiR Liquid Glass tab (dock only)
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    visible: utilModule.dockTab === "glass"

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4
                                        Repeater {
                                            model: [
                                                ["compositor", "Dynamic"],
                                                ["wallpaper", "Wallpaper"]
                                            ]
                                            MatusCtrl.MatusExpressiveButton {
                                                required property var modelData
                                                Layout.fillWidth: true
                                                Layout.preferredWidth: 1
                                                buttonHeight: 32
                                                text: modelData[1]
                                                active: Prefs.dockGlassEnabled && Prefs.dockGlassBehind === modelData[0]
                                                onClicked: {
                                                    Prefs.dockGlassEnabled = true;
                                                    Prefs.dockGlassBehind = modelData[0];
                                                }
                                            }
                                        }
                                    }

                                    CrispText {
                                        Layout.fillWidth: true
                                        visible: Prefs.dockGlassEnabled && Prefs.dockGlassBehind === "compositor"
                                        text: "Blurs the content behind the dock."
                                        color: utilModule.colSubtext
                                        font.pixelSize: 12
                                        wrapMode: Text.Wrap
                                    }

                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: 3
                                        columnSpacing: 4
                                        rowSpacing: 4
                                        MatusCtrl.MatusExpressiveButton {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            buttonHeight: 32
                                            horizontalPadding: 6
                                            fontSize: 12
                                            text: "Solid"
                                            active: !Prefs.dockGlassEnabled
                                            onClicked: Prefs.dockGlassEnabled = false
                                        }
                                        Repeater {
                                            model: ["liquid", "clear", "soft", "frosted", "drop"]
                                            MatusCtrl.MatusExpressiveButton {
                                                required property string modelData
                                                Layout.fillWidth: true
                                                Layout.preferredWidth: 1
                                                buttonHeight: 32
                                                horizontalPadding: 6
                                                fontSize: 12
                                                text: modelData.charAt(0).toUpperCase() + modelData.slice(1)
                                                active: utilModule.isDockGlassPreset(modelData)
                                                onClicked: utilModule.applyDockGlassPreset(modelData)
                                            }
                                        }
                                    }

                                    Repeater {
                                        model: [
                                            ["Blur", "dockGlassBlur", 0, 64, "px", true],
                                            ["Tint", "dockGlassTint", 0, 95, "%", false],
                                            ["Bevel", "dockGlassBevel", 4, 160, "px", true],
                                            ["Depth", "dockGlassDepth", 0, 400, "", true],
                                            ["IOR", "dockGlassIor", 100, 250, "", true],
                                            ["Dispersion", "dockGlassDispersion", 0, 100, "%", true],
                                            ["Bulge", "dockGlassBulge", 0, 20, "%", true],
                                            ["Adapt", "dockGlassAdapt", 0, 100, "%", true],
                                            ["Rim", "dockGlassRim", 0, 200, "%", false]
                                        ]
                                        RowLayout {
                                            id: glassOpt
                                            required property var modelData
                                            visible: Prefs.dockGlassEnabled && (!glassOpt.modelData[5] || Prefs.dockGlassBehind === "wallpaper")
                                            Layout.fillWidth: true
                                            spacing: 8
                                            CrispText { Layout.preferredWidth: 74; text: glassOpt.modelData[0]; color: utilModule.colText; font.pixelSize: 13 }
                                            MatusCtrl.MatusSlider {
                                                Layout.fillWidth: true
                                                trackHeight: 22
                                                handleHeight: 30
                                                iconClickable: false
                                                icon: ""
                                                value: (Prefs[glassOpt.modelData[1]] - glassOpt.modelData[2]) / (glassOpt.modelData[3] - glassOpt.modelData[2])
                                                onMoved: val => Prefs[glassOpt.modelData[1]] = Math.round(glassOpt.modelData[2] + val * (glassOpt.modelData[3] - glassOpt.modelData[2]))
                                            }
                                            CrispText {
                                                Layout.preferredWidth: 46
                                                horizontalAlignment: Text.AlignRight
                                                text: {
                                                    const v = Prefs[glassOpt.modelData[1]];
                                                    if (glassOpt.modelData[1] === "dockGlassTint" && v === 0) return "Auto";
                                                    if (glassOpt.modelData[1] === "dockGlassIor") return (v / 100).toFixed(2);
                                                    return v + glassOpt.modelData[4];
                                                }
                                                color: utilModule.colSubtext
                                                font.pixelSize: 12
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    SettingsGroup {
                        heading: "Appearance"
                        MatusCtrl.MatusExpressiveButton {
                            Layout.fillWidth: true
                            Layout.leftMargin: 14
                            Layout.rightMargin: 14
                            Layout.topMargin: 6
                            Layout.bottomMargin: 4
                            buttonHeight: 32
                            text: "Customize appearance"
                            iconName: "tune"
                            active: true
                            onClicked: root.openSettings("appearance")
                        }
                        QuickSettingSwitch {
                            glyph: "motion_photos_on"
                            text: "Fluid motion"
                            checked: Prefs.fluidMotion
                            onToggled: Prefs.fluidMotion = checked
                        }
                        AbstractButton {
                            id: materialRow
                            readonly property bool expanded: utilModule.quickDetail === "material"
                            Layout.fillWidth: true
                            Layout.preferredHeight: 40
                            leftPadding: 14
                            rightPadding: 14
                            hoverEnabled: true
                            text: "Material & surfaces"
                            Accessible.name: text
                            Accessible.expanded: expanded
                            onClicked: utilModule.quickDetail = expanded ? "" : "material"
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            background: Rectangle {
                                x: 4
                                width: materialRow.width - 8
                                radius: 12
                                bottomLeftRadius: materialRow.expanded ? 4 : 12
                                bottomRightRadius: bottomLeftRadius
                                color: materialRow.expanded ? Qt.alpha(utilModule.colAccent, 0.13)
                                    : materialRow.hovered || materialRow.visualFocus ? utilModule.colCardHover : "transparent"
                                Behavior on color { ColorAnimation { duration: 120 } }
                            }
                            contentItem: RowLayout {
                                spacing: 10
                                Matus.MatusIcon {
                                    text: "palette"
                                    font.pixelSize: 18
                                    fill: 0
                                    color: materialRow.expanded || Prefs.materialAccent === "icons" ? Theme.iconAccent : utilModule.colSubtext
                                }
                                CrispText {
                                    Layout.fillWidth: true
                                    text: materialRow.text
                                    font.pixelSize: 14
                                    color: utilModule.colText
                                }
                                Row {
                                    spacing: 3
                                    Repeater {
                                        model: [Theme.bg, Theme.m3.surface_container_highest, Theme.pigment]
                                        Rectangle {
                                            required property var modelData
                                            width: 14
                                            height: 14
                                            radius: 7
                                            color: modelData
                                            border.color: Qt.alpha(utilModule.colText, 0.16)
                                        }
                                    }
                                }
                                Matus.MatusIcon {
                                    text: "expand_more"
                                    font.pixelSize: 17
                                    color: utilModule.colSubtext
                                    rotation: materialRow.expanded ? 180 : 0
                                    Behavior on rotation { NumberAnimation { duration: 185; easing.type: Easing.BezierSpline; easing.bezierCurve: NotchConfig.curveSpatial } }
                                }
                            }
                        }
                        InlineOptions {
                            id: materialDetails
                            expanded: materialRow.expanded
                            controls: MaterialOptions {}
                        }
                        QuickSettingSwitch {
                            glyph: "partly_cloudy_day"
                            text: "Desktop weather"
                            checked: Prefs.desktopWeather
                            onToggled: Prefs.desktopWeather = checked
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 14
                            Layout.rightMargin: 14
                            Layout.topMargin: 3
                            Layout.bottomMargin: 8
                            spacing: 6
                            MatusCtrl.MatusExpressiveButton {
                                Layout.fillWidth: true
                                buttonHeight: 32
                                text: "Arrange island"
                                onClicked: root.arrangeIsland()
                            }
                            MatusCtrl.MatusExpressiveButton {
                                Layout.fillWidth: true
                                buttonHeight: 32
                                text: "Reset order"
                                onClicked: Prefs.glanceOrder = "0123"
                            }
                        }
                        QuickSettingSwitch {
                            glyph: "blur_on"
                            id: glassRow
                            text: "Glass"
                            detail: text
                            summary: checked ? (Prefs.barGlassBehind === "compositor" ? "Dynamic" : "Wallpaper") : ""
                            checked: Prefs.barGlassEnabled
                            onToggled: Prefs.barGlassEnabled = checked
                        }
                        InlineOptions {
                            id: glassDetails
                            expanded: glassRow.expanded
                            controls: ColumnLayout {
                                spacing: 8
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    Repeater {
                                        model: [
                                            ["compositor", "Dynamic"],
                                            ["wallpaper", "Wallpaper"],
                                            ["solid", "Solid"]
                                        ]
                                        MatusCtrl.MatusExpressiveButton {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            buttonHeight: 32
                                            text: modelData[1]
                                            active: modelData[0] === "solid"
                                                ? !Prefs.barGlassEnabled
                                                : (Prefs.barGlassEnabled && Prefs.barGlassBehind === modelData[0])
                                            onClicked: {
                                                if (modelData[0] === "solid") {
                                                    Prefs.barGlassEnabled = false;
                                                } else {
                                                    Prefs.barGlassEnabled = true;
                                                    Prefs.barGlassBehind = modelData[0];
                                                }
                                            }
                                        }
                                    }
                                }

                                CrispText {
                                    Layout.fillWidth: true
                                    text: !Prefs.barGlassEnabled ? "The bar and its panels use solid surfaces."
                                        : "Shared with the dock when it uses glass."
                                    color: utilModule.colSubtext
                                    font.pixelSize: 12
                                    wrapMode: Text.Wrap
                                }
                                SurfaceSlider {
                                    visible: Prefs.barGlassEnabled && Prefs.barGlassBehind === "compositor"
                                    label: "Blur"
                                    preference: "dynamicGlassBlur"
                                    upper: 250
                                    unit: "×"
                                    commitOnRelease: true
                                }
                                SurfaceSlider {
                                    visible: Prefs.barGlassEnabled && Prefs.barGlassBehind === "wallpaper"
                                    label: "Blur"
                                    preference: "dockGlassBlur"
                                    upper: 64
                                    unit: " px"
                                }
                                SurfaceSlider {
                                    visible: Prefs.barGlassEnabled
                                    label: "Opacity"
                                    preference: "dockGlassTint"
                                    upper: 95
                                }
                                SurfaceSlider {
                                    visible: Prefs.barGlassEnabled
                                    label: "Saturation"
                                    preference: "glassSaturation"
                                    upper: 175
                                    commitOnRelease: Prefs.barGlassBehind === "compositor"
                                        || (Prefs.dockGlassEnabled && Prefs.dockGlassBehind === "compositor")
                                }
                                SurfaceSlider {
                                    visible: Prefs.barGlassEnabled && Prefs.materialEdge === "auto"
                                    label: "Rim"
                                    preference: "dockGlassRim"
                                    upper: 200
                                }
                                MatusCtrl.MatusExpressiveButton {
                                    visible: Prefs.barGlassEnabled
                                    Layout.fillWidth: true
                                    buttonHeight: 32
                                    fontWeightAxis: 400
                                    iconName: "restart_alt"
                                    text: "Reset glass adjustments"
                                    onClicked: Prefs.resetKeys(["dynamicGlassBlur", "dockGlassBlur",
                                        "dockGlassTint", "glassSaturation", "dockGlassRim"])
                                }
                            }
                        }
                        QuickSettingSwitch {
                            glyph: "graphic_eq"
                            id: visualizerRow
                            text: "Audio visualizer"
                            detail: text
                            summary: checked ? (Prefs.wingStyle === "hybrid" ? "Filled" : Prefs.wingStyle.charAt(0).toUpperCase() + Prefs.wingStyle.slice(1)) : ""
                            checked: Prefs.wingEnabled
                            onToggled: Prefs.wingEnabled = checked
                        }
                        InlineOptions {
                            id: visualizerDetails
                            expanded: visualizerRow.expanded
                            controls: ColumnLayout {
                                spacing: 8
                                RowLayout {
                                    spacing: 4
                                    Repeater {
                                        model: ["Bars", "Hybrid", "Mirror", "Ribbon", "Line"]
                                        MatusCtrl.MatusExpressiveButton {
                                            required property string modelData
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            buttonHeight: 32
                                            horizontalPadding: 4
                                            text: modelData === "Hybrid" ? "Filled" : modelData
                                            active: Prefs.wingStyle === modelData.toLowerCase()
                                            onClicked: Prefs.wingStyle = modelData.toLowerCase()
                                        }
                                    }
                                }
                                RowLayout {
                                    spacing: 4
                                    Repeater {
                                        model: ["bounded", "screen", "bleed"]
                                        MatusCtrl.MatusExpressiveButton {
                                            required property string modelData
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            buttonHeight: 32
                                            text: ({"bounded":"Bounded", "screen":"Full width", "bleed":"Behind pill"})[modelData]
                                            active: Prefs.wingSpan === modelData.toLowerCase()
                                            onClicked: Prefs.wingSpan = modelData.toLowerCase()
                                        }
                                    }
                                }
                                Repeater {
                                    model: [
                                        ["Response", "wingResponse", 0, 100, "%"],
                                        ["Smoothing", "wingSmoothing", 0, 6, ""],
                                        ["Length", "wingLength", 60, 520, "px"],
                                        ["Gap", "wingGap", 0, 64, "px"],
                                        ["Height", "wingHeight", 10, 100, "%"],
                                        ["Opacity", "wingOpacity", 10, 100, "%"],
                                        ["Edge fade", "wingFade", 0, 100, "%"],
                                        ["Spacing", "wingDensity", 4, 20, "px"]
                                    ]
                                    RowLayout {
                                        id: option
                                        required property var modelData
                                        visible: modelData[1] === "wingLength" ? Prefs.wingSpan === "bounded"
                                            : modelData[1] !== "wingGap" || Prefs.wingSpan !== "bleed"
                                        Layout.fillWidth: true
                                        spacing: 8
                                        CrispText { Layout.preferredWidth: 70; text: option.modelData[0]; color: utilModule.colText; font.pixelSize: 13 }
                                        MatusCtrl.MatusSlider {
                                            Layout.fillWidth: true
                                            trackHeight: 22
                                            handleHeight: 30
                                            iconClickable: false
                                            icon: ""
                                            value: (Prefs[option.modelData[1]] - option.modelData[2]) / (option.modelData[3] - option.modelData[2])
                                            onMoved: val => Prefs[option.modelData[1]] = Math.round(option.modelData[2] + val * (option.modelData[3] - option.modelData[2]))
                                        }
                                        CrispText { Layout.preferredWidth: 46; horizontalAlignment: Text.AlignRight; text: Prefs[option.modelData[1]] + option.modelData[4]; color: utilModule.colSubtext; font.pixelSize: 12 }
                                    }
                                }
                            }
                        }
                    }

                    SettingsGroup {
                        heading: "Wallpaper"
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 14
                            Layout.rightMargin: 14
                            Layout.topMargin: 6
                            Layout.bottomMargin: 6
                            spacing: 6
                            CrispText {
                                Layout.fillWidth: true
                                text: "Picker style"
                                color: utilModule.colText
                                font.pixelSize: 13
                            }
                            MatusCtrl.MatusExpressiveButton {
                                Layout.preferredWidth: 108
                                buttonHeight: 32
                                horizontalPadding: 12
                                fontSize: 11
                                text: "Carousel"
                                iconName: "view_carousel"
                                active: Prefs.wallPickerStyle !== "radial"
                                onClicked: Prefs.wallPickerStyle = "carousel"
                            }
                            MatusCtrl.MatusExpressiveButton {
                                Layout.preferredWidth: 116
                                buttonHeight: 32
                                horizontalPadding: 12
                                fontSize: 11
                                text: "Radial fan"
                                iconName: "donut_large"
                                active: Prefs.wallPickerStyle === "radial"
                                onClicked: Prefs.wallPickerStyle = "radial"
                            }
                        }
                        QuickSettingSwitch {
                            glyph: "transition_fade"
                            id: wallTransRow
                            text: "Wallpaper transitions"
                            detail: text
                            summary: Prefs.wallTransitionEnabled
                                ? Skwd.shaderLabel(Prefs.wallTransitionShader || Theme.activeTransition || "crossfade", Theme.skwdCatalog)
                                : "Off"
                            checked: Prefs.wallTransitionEnabled
                            onToggled: Prefs.wallTransitionEnabled = checked
                        }
                        InlineOptions {
                            id: wallTransDetails
                            expanded: wallTransRow.expanded
                            controls: ColumnLayout {
                                spacing: 8
                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 4
                                    columnSpacing: 4
                                    rowSpacing: 4
                                    Repeater {
                                        model: (Theme.skwdCatalog && Theme.skwdCatalog.length > 0) ? Theme.skwdCatalog : Skwd.families
                                        MatusCtrl.MatusExpressiveButton {
                                            required property var modelData
                                            readonly property string curFam: Skwd.familyFor(Prefs.wallTransitionShader || Theme.activeTransition || "crossfade", Theme.skwdCatalog)
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            buttonHeight: 32
                                            horizontalPadding: 4
                                            fontSize: 11
                                            text: modelData.label === "Break up" ? "Break" : modelData.label
                                            active: Prefs.wallTransitionEnabled && curFam === modelData.key
                                            onClicked: {
                                                Prefs.wallTransitionEnabled = true;
                                                if (modelData.key === "random") {
                                                    Theme.setWallpaperTransition("random");
                                                } else if (curFam !== modelData.key && modelData.shaders && modelData.shaders.length > 0) {
                                                    Theme.setWallpaperTransition(modelData.shaders[0].id);
                                                }
                                            }
                                        }
                                    }
                                    MatusCtrl.MatusExpressiveButton {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 1
                                        buttonHeight: 32
                                        horizontalPadding: 4
                                        fontSize: 11
                                        text: "Picker"
                                        iconName: "open_in_new"
                                        active: false
                                        onClicked: root.switchMode("transition", false)
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    visible: Prefs.wallTransitionEnabled
                                    CrispText { Layout.preferredWidth: 74; text: "Duration"; color: utilModule.colText; font.pixelSize: 13 }
                                    MatusCtrl.MatusSlider {
                                        Layout.fillWidth: true
                                        trackHeight: 22
                                        handleHeight: 30
                                        iconClickable: false
                                        icon: ""
                                        value: Math.max(0, Math.min(1, (Prefs.wallTransitionDurationMs - 200) / (2500 - 200)))
                                        onMoved: val => Prefs.wallTransitionDurationMs = Math.round((200 + val * (2500 - 200)) / 50) * 50
                                    }
                                    CrispText { Layout.preferredWidth: 50; horizontalAlignment: Text.AlignRight; text: Prefs.wallTransitionDurationMs + " ms"; color: utilModule.colSubtext; font.pixelSize: 12 }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    visible: Prefs.wallTransitionEnabled
                                    CrispText { Layout.preferredWidth: 74; text: "Sand FPS"; color: utilModule.colText; font.pixelSize: 13 }
                                    MatusCtrl.MatusSlider {
                                        Layout.fillWidth: true
                                        trackHeight: 22
                                        handleHeight: 30
                                        iconClickable: false
                                        icon: ""
                                        value: Math.max(0, Math.min(1, (Prefs.wallTransitionSandFps - 30) / (120 - 30)))
                                        onMoved: val => Prefs.wallTransitionSandFps = Math.round((30 + val * (120 - 30)) / 6) * 6
                                    }
                                    CrispText { Layout.preferredWidth: 50; horizontalAlignment: Text.AlignRight; text: Prefs.wallTransitionSandFps + " fps"; color: utilModule.colSubtext; font.pixelSize: 12 }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    visible: Prefs.wallTransitionEnabled
                                    Repeater {
                                        model: [60, 120, 144]
                                        MatusCtrl.MatusExpressiveButton {
                                            required property int modelData
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            buttonHeight: 32
                                            fontSize: 12
                                            text: modelData + " FPS"
                                            active: Prefs.wallTransitionFps === modelData
                                            onClicked: Prefs.wallTransitionFps = modelData
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    MatusCtrl.MatusExpressiveButton {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 1
                                        buttonHeight: 32
                                        fontSize: 12
                                        text: "Studio timing"
                                        active: Prefs.wallTransitionPresetTiming
                                        onClicked: Prefs.wallTransitionPresetTiming = !Prefs.wallTransitionPresetTiming
                                    }
                                    MatusCtrl.MatusExpressiveButton {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 1
                                        buttonHeight: 32
                                        fontSize: 12
                                        text: "Pause fullscreen"
                                        active: Prefs.wallPauseOnFullscreen
                                        onClicked: Prefs.wallPauseOnFullscreen = !Prefs.wallPauseOnFullscreen
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    MatusCtrl.MatusExpressiveButton {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 1
                                        buttonHeight: 32
                                        fontSize: 12
                                        text: "Test transition"
                                        iconName: "play_arrow"
                                        active: true
                                        onClicked: {
                                            Theme.testWallpaperTransition(Prefs.wallTransitionShader);
                                            root.collapseToIdle();
                                        }
                                    }
                                    MatusCtrl.MatusExpressiveButton {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 1
                                        buttonHeight: 32
                                        fontSize: 12
                                        text: "Rebuild thumbs"
                                        iconName: "refresh"
                                        active: false
                                        onClicked: Quickshell.execDetached([
                                            "python3",
                                            Quickshell.shellPath("scripts/skwd_catalog.py"),
                                            "scan"
                                        ])
                                    }
                                }
                            }
                        }
                    }

                    SettingsGroup {
                        heading: "General"
                        QuickSettingSwitch {
                            glyph: "lyrics"
                            text: "Bar lyrics"
                            checked: Config.options.bar.showMediaLyrics
                            onToggled: Config.options.bar.showMediaLyrics = checked
                        }
                        QuickSettingSwitch {
                            glyph: "notifications_off"
                            text: "Do not disturb"
                            checked: root.dndEnabled
                            onToggled: root.dndEnabled = checked
                        }
                        QuickSettingSwitch {
                            glyph: "schedule"
                            text: "24-hour calendar time"
                            checked: Prefs.clock24h
                            onToggled: Prefs.clock24h = checked
                        }
                    }
                }
            }
        }

        Loader {
            id: audioSubviewContainer
            Layout.fillWidth: true
            Layout.fillHeight: true
            readonly property bool selected: utilModule.activeSection === "audio"
            visible: selected
            active: false
            onSelectedChanged: if (selected) active = true
            Component.onCompleted: if (selected) active = true
            sourceComponent: ColumnLayout {
                spacing: 10

                AudioDeviceGroup {
                    heading: "Output"
                    emptyText: "No audio outputs found"
                    devices: utilModule.audioSinks
                    onChosen: name => utilModule.setDefaultSink(name)
                }

                AudioDeviceGroup {
                    heading: "Microphone"
                    emptyText: "No microphones found"
                    devices: utilModule.audioSources
                    input: true
                    onChosen: name => utilModule.setDefaultSource(name)
                }
            }
        }

        // ── 3. VPN & PRIVACY PROVIDERS SUBVIEW ─────────────────────────
        Loader {
            id: vpnSubviewContainer
            Layout.fillWidth: true
            Layout.fillHeight: true
            readonly property bool selected: utilModule.activeSection === "vpn"
            visible: selected
            active: false
            onSelectedChanged: if (selected) active = true
            Component.onCompleted: if (selected) active = true
            sourceComponent: Item {
                clip: true

                Flickable {
                    id: vpnScroll
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: vpnContentCol.implicitHeight + 14
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    WheelHandler {
                        onWheel: (event) => {
                            var maxY = Math.max(0, vpnScroll.contentHeight - vpnScroll.height);
                            vpnScroll.contentY = Math.max(0, Math.min(maxY, vpnScroll.contentY - event.angleDelta.y));
                        }
                    }

                    ColumnLayout {
                        id: vpnContentCol
                        width: vpnScroll.width
                        spacing: 8

                        Repeater {
                            model: utilModule.vpnProviders
                            delegate: Rectangle {
                                id: vpnCard
                                Layout.fillWidth: true
                                Layout.preferredHeight: 48
                                implicitHeight: 48
                                radius: 14
                                color: (modelData.active || modelData.connecting)
                                    ? Qt.rgba(utilModule.colAccent.r, utilModule.colAccent.g, utilModule.colAccent.b, cardMouse.containsMouse ? 0.24 : 0.18)
                                    : (cardMouse.containsMouse ? utilModule.colCardHover : utilModule.colCard)
                                border.width: 0

                                scale: cardMouse.pressed ? utilModule.pressScale : 1.0
                                Behavior on scale { NumberAnimation { duration: utilModule.feedbackDuration; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: 120 } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14; anchors.rightMargin: 14
                                    spacing: 12

                                    // Provider Icon Disc
                                    Rectangle {
                                        width: 32; height: 32; radius: 16
                                        color: (modelData.active || modelData.connecting) ? utilModule.colAccent : (modelData.installed ? Qt.rgba(255, 255, 255, 0.085) : Qt.rgba(255, 255, 255, 0.04))
                                        border.width: 0

                                        CrispIcon {
                                            anchors.centerIn: parent
                                            text: modelData.icon || "shield"
                                            fill: (modelData.active || modelData.connecting) ? 1 : 0
                                            iconSize: 17
                                            color: (modelData.active || modelData.connecting) ? Theme.onAccent : (modelData.installed ? utilModule.colText : utilModule.colMuted)
                                        }
                                    }

                                    // Provider Info
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        RowLayout {
                                            spacing: 6
                                            CrispText {
                                                text: modelData.name
                                                font.pixelSize: 13
                                                weightAxis: 580
                                                color: (modelData.active || modelData.connecting) ? utilModule.colAccent : utilModule.colText
                                            }

                                            Rectangle {
                                                visible: modelData.is_default && !modelData.active && !modelData.connecting
                                                width: defText.implicitWidth + 8
                                                height: 16
                                                radius: 8
                                                color: Qt.rgba(255, 255, 255, 0.08)
                                                border.width: 0

                                                CrispText {
                                                    id: defText
                                                    anchors.centerIn: parent
                                                    text: "Default"
                                                    font.pixelSize: 10
                                                    weightAxis: 450
                                                    color: utilModule.colMuted
                                                }
                                            }
                                        }

                                        CrispText {
                                            text: modelData.connecting ? "Connecting to network..." : (modelData.installed ? modelData.subtitle : "Not installed on system")
                                            font.pixelSize: 11
                                            weightAxis: 430
                                            color: (modelData.active || modelData.connecting) ? utilModule.colAccent : utilModule.colMuted
                                            elide: Text.ElideRight
                                        }
                                    }

                                    // Status Indicator / Connect Button
                                    Rectangle {
                                        width: statusLabel.implicitWidth + 14
                                        height: 26
                                        radius: 13
                                        color: (modelData.active || modelData.connecting) ? utilModule.colAccent : (modelData.installed ? Qt.rgba(255, 255, 255, 0.08) : "transparent")
                                        border.width: 0

                                        CrispText {
                                            id: statusLabel
                                            anchors.centerIn: parent
                                            text: modelData.connecting ? "Connecting..." : (modelData.active ? "Connected" : (modelData.installed ? "Connect" : "Install"))
                                            font.pixelSize: 11
                                            weightAxis: 580
                                            color: (modelData.active || modelData.connecting) ? Theme.onAccent : (modelData.installed ? utilModule.colText : utilModule.colMuted)
                                        }
                                    }
                                }

                                MouseArea {
                                    id: cardMouse
                                    anchors.fill: parent
                                    cursorShape: modelData.installed ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    hoverEnabled: true
                                    enabled: modelData.installed
                                    onClicked: {
                                        utilModule.toggleVpn(modelData.id);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── 4. NIGHT LIGHT & EYE PROTECTION SUBVIEW (INIR-INSPIRED) ────────────
        Loader {
            id: nightLightSubviewContainer
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            readonly property bool selected: utilModule.activeSection === "nightlight"
            visible: selected
            active: false
            onSelectedChanged: if (selected) active = true
            Component.onCompleted: if (selected) active = true
            sourceComponent: ColumnLayout {
                spacing: 8

                component NightLightSwitchPill: Rectangle {
                    id: nlSwitch
                    property bool checked: false
                    implicitWidth: 42
                    implicitHeight: 24
                    radius: 12
                    color: nlSwitch.checked ? utilModule.displayTone.accent : Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.35)
                    Behavior on color { ColorAnimation { duration: 140 } }

                    Rectangle {
                        id: thumb
                        width: nlSwitch.checked ? 18 : 14
                        height: nlSwitch.checked ? 18 : 14
                        radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        x: nlSwitch.checked ? (parent.width - width - 3) : 5
                        color: nlSwitch.checked ? utilModule.displayTone.onAccent : utilModule.colSubtext
                        Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        Behavior on width { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        Behavior on height { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }
                }

                component NightTimeStepperRow: Rectangle {
                    id: timeRow
                    property string glyph: "schedule"
                    property string label: ""
                    property string field: "from"
                    property string timeText: "19:00"

                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: 11
                    color: Qt.rgba(255, 255, 255, 0.045)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8

                        CrispIcon {
                            text: timeRow.glyph
                            iconSize: 16
                            fill: 1
                            color: utilModule.displayTone.accent
                        }

                        CrispText {
                            Layout.fillWidth: true
                            text: timeRow.label
                            font.pixelSize: 12
                            weightAxis: 500
                            color: utilModule.colText
                            elide: Text.ElideRight
                        }

                        RowLayout {
                            spacing: 4

                            Rectangle {
                                width: 26; height: 24; radius: 8
                                color: minusMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.14) : Qt.rgba(255, 255, 255, 0.07)
                                Behavior on color { ColorAnimation { duration: 110 } }
                                CrispIcon {
                                    anchors.centerIn: parent
                                    text: "remove"
                                    iconSize: 14
                                    color: utilModule.colText
                                }
                                MouseArea {
                                    id: minusMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: utilModule.stepScheduleTime(timeRow.field, -30)
                                }
                            }

                            Rectangle {
                                width: 58; height: 24; radius: 8
                                color: timeChipMouse.containsMouse ? Qt.alpha(utilModule.displayTone.accent, 0.16) : Qt.rgba(255, 255, 255, 0.06)
                                Behavior on color { ColorAnimation { duration: 110 } }
                                CrispText {
                                    anchors.centerIn: parent
                                    text: timeRow.timeText
                                    font.pixelSize: 12
                                    font.features: ({ "tnum": 1 })
                                    weightAxis: 580
                                    color: utilModule.colText
                                }
                                MouseArea {
                                    id: timeChipMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.NoButton
                                    onWheel: (wheel) => {
                                        utilModule.stepScheduleTime(timeRow.field, wheel.angleDelta.y > 0 ? 15 : -15);
                                    }
                                }
                            }

                            Rectangle {
                                width: 26; height: 24; radius: 8
                                color: plusMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.14) : Qt.rgba(255, 255, 255, 0.07)
                                Behavior on color { ColorAnimation { duration: 110 } }
                                CrispIcon {
                                    anchors.centerIn: parent
                                    text: "add"
                                    iconSize: 14
                                    color: utilModule.colText
                                }
                                MouseArea {
                                    id: plusMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: utilModule.stepScheduleTime(timeRow.field, 30)
                                }
                            }
                        }
                    }
                }

                // 1. Eye Protection Master Toggle Card
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 54
                    radius: 16
                    color: utilModule.nightLightActive
                        ? Qt.alpha(utilModule.displayTone.accent, masterCardMouse.containsMouse ? 0.22 : 0.16)
                        : (masterCardMouse.containsMouse ? utilModule.colCardHover : utilModule.colCard)
                    scale: masterCardMouse.pressed ? utilModule.pressScale : 1.0
                    Behavior on scale { NumberAnimation { duration: utilModule.feedbackDuration; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 140 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 12

                        Rectangle {
                            width: 34; height: 34; radius: 17
                            color: utilModule.nightLightActive ? utilModule.displayTone.accent : Qt.rgba(255, 255, 255, 0.08)
                            Behavior on color { ColorAnimation { duration: 140 } }

                            CrispIcon {
                                anchors.centerIn: parent
                                text: utilModule.nightLightAuto ? "night_sight_auto" : "bedtime"
                                fill: utilModule.nightLightActive ? 1 : 0
                                iconSize: 18
                                color: utilModule.nightLightActive ? utilModule.displayTone.onAccent : utilModule.colSubtext
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            CrispText {
                                text: "Eye protection"
                                font.pixelSize: 13
                                weightAxis: 580
                                color: utilModule.nightLightActive ? utilModule.displayTone.accent : utilModule.colText
                            }

                            CrispText {
                                text: utilModule.nightLightActive
                                    ? ("Active · Filtering blue light at " + utilModule.nightLightTemp + "K")
                                    : "Off · Click to warm display"
                                font.pixelSize: 11
                                weightAxis: 430
                                color: utilModule.colSubtext
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        NightLightSwitchPill {
                            checked: utilModule.nightLightActive
                        }
                    }

                    MouseArea {
                        id: masterCardMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: utilModule.toggleNightLight()
                    }
                }

                // 2. Color Temperature / Warmth Card + Quick Presets
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: warmthCardCol.implicitHeight + 24
                    radius: 16
                    color: utilModule.colCard

                    ColumnLayout {
                        id: warmthCardCol
                        anchors.fill: parent
                        anchors.margins: 14
                        anchors.topMargin: 12
                        anchors.bottomMargin: 12
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            CrispText {
                                Layout.fillWidth: true
                                text: "Color warmth"
                                font.pixelSize: 12
                                weightAxis: 580
                                color: utilModule.colText
                            }

                            Rectangle {
                                width: kelvinReadoutRow.implicitWidth + 14
                                height: 22
                                radius: 11
                                color: Qt.rgba(255, 255, 255, 0.07)

                                RowLayout {
                                    id: kelvinReadoutRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Rectangle {
                                        width: 8; height: 8; radius: 4
                                        color: utilModule.kelvinColor(utilModule.nightLightTemp)
                                    }

                                    CrispText {
                                        text: utilModule.nightLightTemp + "K · " + utilModule.tempWarmthLabel(utilModule.nightLightTemp)
                                        font.pixelSize: 11
                                        font.features: ({ "tnum": 1 })
                                        weightAxis: 560
                                        color: utilModule.colText
                                    }
                                }
                            }
                        }

                        MatusCtrl.MatusSlider {
                            id: nightTempSlider
                            animateValueChanges: false
                            Layout.fillWidth: true
                            Layout.preferredHeight: 40
                            trackHeight: 34
                            handleHeight: 40
                            cornerRadius: 14
                            showEndDot: false
                            value: Math.max(0.0, Math.min(1.0, (6500 - utilModule.nightLightTemp) / 5300))
                            valueReady: true
                            active: true
                            icon: "thermostat"
                            percentText: utilModule.nightLightTemp + "K"
                            onMoved: (val, d) => {
                                utilModule.isDraggingNightTemp = d >= 0;
                                const nextTemp = 6500 - val * 5300;
                                utilModule.setNightLightTemp(nextTemp, d < 0);
                            }
                            onIconClicked: utilModule.setNightLightTemp(4500, true)
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: [
                                    { label: "Gentle", temp: 5500 },
                                    { label: "Evening", temp: 4500 },
                                    { label: "Warm", temp: 3500 },
                                    { label: "Candle", temp: 2500 }
                                ]
                                delegate: Rectangle {
                                    id: presetBtn
                                    required property var modelData
                                    readonly property bool selected: Math.abs(utilModule.nightLightTemp - modelData.temp) <= 150

                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    Layout.preferredHeight: 32
                                    radius: 10
                                    color: selected
                                        ? utilModule.displayTone.accent
                                        : (presetMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.11) : Qt.rgba(255, 255, 255, 0.055))
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    CrispText {
                                        anchors.centerIn: parent
                                        text: presetBtn.modelData.label
                                        font.pixelSize: 11
                                        weightAxis: presetBtn.selected ? 600 : 480
                                        color: presetBtn.selected ? utilModule.displayTone.onAccent : utilModule.colSubtext
                                    }

                                    MouseArea {
                                        id: presetMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: utilModule.setNightLightTemp(presetBtn.modelData.temp, true)
                                    }
                                }
                            }
                        }
                    }
                }

                // 3. Display Levels Card (Gamma + Brightness, matching inir)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: levelsCardCol.implicitHeight + 24
                    radius: 16
                    color: utilModule.colCard

                    ColumnLayout {
                        id: levelsCardCol
                        anchors.fill: parent
                        anchors.margins: 14
                        anchors.topMargin: 12
                        anchors.bottomMargin: 12
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            CrispText {
                                Layout.fillWidth: true
                                text: "Display levels"
                                font.pixelSize: 12
                                weightAxis: 580
                                color: utilModule.colText
                            }

                            CrispText {
                                text: "Gamma " + utilModule.effectiveNightLightGamma + "% · Brightness " + Math.round(utilModule.displayBrightness * 100) + "%"
                                font.pixelSize: 11
                                font.features: ({ "tnum": 1 })
                                weightAxis: 450
                                color: utilModule.colSubtext
                            }
                        }

                        MatusCtrl.MatusSlider {
                            animateValueChanges: false
                            Layout.fillWidth: true
                            Layout.preferredHeight: 38
                            trackHeight: 32
                            handleHeight: 38
                            cornerRadius: 14
                            showEndDot: false
                            value: Math.max(0.0, Math.min(1.0, (utilModule.effectiveNightLightGamma - 25) / 75))
                            valueReady: true
                            icon: "tonality"
                            percentText: utilModule.effectiveNightLightGamma + "%"
                            onMoved: (val, d) => {
                                utilModule.isDraggingNightGamma = d >= 0;
                                const nextGamma = 25 + val * 75;
                                utilModule.setNightLightGamma(nextGamma, d < 0);
                            }
                            onIconClicked: utilModule.setNightLightGamma(100, true)
                        }

                        MatusCtrl.MatusSlider {
                            animateValueChanges: false
                            Layout.fillWidth: true
                            Layout.preferredHeight: 38
                            trackHeight: 32
                            handleHeight: 38
                            cornerRadius: 14
                            showEndDot: false
                            value: utilModule.displayBrightness
                            valueReady: utilModule.brightnessReady
                            icon: "light_mode"
                            percentText: Math.round(utilModule.displayBrightness * 100) + "%"
                            onMoved: (val, d) => {
                                utilModule.isDraggingBrightness = d >= 0;
                                utilModule.setBrightness(val);
                            }
                            onIconClicked: utilModule.setBrightness(utilModule.displayBrightness > 0.5 ? 0.2 : 0.8)
                        }
                    }
                }

                // 4. Automatic Schedule Card
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: scheduleCardCol.implicitHeight + 24
                    radius: 16
                    color: utilModule.colCard

                    ColumnLayout {
                        id: scheduleCardCol
                        anchors.fill: parent
                        anchors.margins: 14
                        anchors.topMargin: 12
                        anchors.bottomMargin: 12
                        spacing: 8

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 34

                            RowLayout {
                                anchors.fill: parent
                                spacing: 10

                                Rectangle {
                                    width: 32; height: 32; radius: 16
                                    color: utilModule.nightLightAuto ? utilModule.displayTone.accent : Qt.rgba(255, 255, 255, 0.08)
                                    Behavior on color { ColorAnimation { duration: 140 } }

                                    CrispIcon {
                                        anchors.centerIn: parent
                                        text: "night_sight_auto"
                                        fill: utilModule.nightLightAuto ? 1 : 0
                                        iconSize: 17
                                        color: utilModule.nightLightAuto ? utilModule.displayTone.onAccent : utilModule.colSubtext
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    CrispText {
                                        text: "Automatic schedule"
                                        font.pixelSize: 13
                                        weightAxis: 560
                                        color: utilModule.colText
                                    }

                                    CrispText {
                                        text: utilModule.nightLightAuto
                                            ? ("Daily from " + utilModule.nightLightFrom + " to " + utilModule.nightLightTo)
                                            : "Enable on a daily schedule"
                                        font.pixelSize: 11
                                        weightAxis: 430
                                        color: utilModule.colSubtext
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                NightLightSwitchPill {
                                    checked: utilModule.nightLightAuto
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: utilModule.setNightLightAuto(!utilModule.nightLightAuto)
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: utilModule.nightLightAuto
                            spacing: 6

                            NightTimeStepperRow {
                                glyph: "wb_twilight"
                                label: "Turn on at"
                                field: "from"
                                timeText: utilModule.nightLightFrom
                            }

                            NightTimeStepperRow {
                                glyph: "wb_sunny"
                                label: "Turn off at"
                                field: "to"
                                timeText: utilModule.nightLightTo
                            }
                        }
                    }
                }
            }
        }

    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
        onDateChanged: utilModule.evaluateNightLightSchedule()
    }
}
