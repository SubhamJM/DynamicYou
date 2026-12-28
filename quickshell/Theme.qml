pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

QtObject {
    id: theme

    property url wallImage: ""
    readonly property FileView currentWall: FileView {
        path: theme.activeThemeDir + "/current-wallpaper.txt"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const file = text().trim()
            theme.wallImage = file.startsWith("/") && !/\.(webm|mp4|mkv|mov|m4v)$/i.test(file)
                ? "file://" + encodeURI(file).replace(/#/g,"%23").replace(/\?/g,"%3F") : ""
        }
        onLoadFailed: theme.wallImage = ""
    }
    readonly property color bannerColor: Prefs.bannerLook === "expressive" ? Qt.tint(bg,Qt.alpha(pigment,0.22))
        : Prefs.bannerLook === "glass" ? Qt.alpha(bg,0.82) : bg
    readonly property color wingBase: Prefs.wingPalette === "album" && mediaAccent ? mediaAccent : accent
    function wingColors(left) {
        const base = wingBase
        const hue = Math.max(0, base.hslHue)
        const saturation = Math.max(0.54, base.hslSaturation)
        const light = Math.max(0.55, Math.min(0.76, base.hslLightness))
        const palette = Prefs.wingPalette === "custom"
            ? [Prefs.wingColorA, Prefs.wingColorB, Prefs.wingColorC].map(h => Qt.hsla(h/360,0.76,0.72,1))
            : [Qt.tint(base,Qt.alpha("white",0.33)), base,
                Qt.hsla((hue+0.94)%1,saturation,light,1),
                Qt.hsla((hue+0.85)%1,saturation,light,1),
                Qt.hsla((hue+0.77)%1,saturation,light,1)]
        if (Prefs.wingDirection === "across") {
            const middle = Math.floor(palette.length/2)
            return left ? palette.slice(0,middle+1) : palette.slice(middle)
        }
        return left !== (Prefs.wingDirection === "in") ? palette.reverse() : palette
    }

    property string baseAccent: "#7aa2f7"
    property string mediaAccent: ""
    property string currentArtSource: ""

    readonly property color accent: Prefs.materialAccent === "auto" ? theme.baseAccent : actionAccent
    readonly property color onAccent: (accent.r * 0.2126 + accent.g * 0.7152 + accent.b * 0.0722) > 0.52 ? "#101014" : "#ffffff"

    function setMediaAccent(colorStr) {
        var next = (colorStr || "").trim();
        if (theme.mediaAccent !== next) {
            theme.mediaAccent = next;
        }
    }

    // Material preferences live independently of the selected palette.
    // The original obsidian ramp is the neutral setting for every preset.
    property var materialData: ({})
    readonly property color pigment: materialData.primary || baseAccent
    readonly property real contrast: Math.max(-1, Math.min(1, Prefs.materialContrast / 100))
    readonly property bool subtleControls: ["icons", "text", "cards"].includes(Prefs.materialAccent)
    readonly property color actionAccent: subtleControls ? Qt.tint(pigment, "#bbe1e2e6") : pigment
    readonly property color iconAccent: Prefs.materialAccent === "auto" || Prefs.materialAccent === "icons"
        ? pigment : Qt.tint(pigment, "#b8d3d4d9")
    readonly property bool customFinish: Prefs.materialTexture !== "clean" || !["auto", "none"].includes(Prefs.materialEdge)
    readonly property vector4d finish: Qt.vector4d(
        Math.max(0, ["auto", "none", "line", "glow", "inset"].indexOf(Prefs.materialEdge)),
        Math.max(0, ["clean", "grain", "paper", "frost"].indexOf(Prefs.materialTexture)), 0, 0)
    readonly property bool raised: ["raised", "pop"].includes(Prefs.materialElevation)
    readonly property var obsidianSurfaces: surfacesFor(pigment)

    function foreground(base: color, secondary: bool): color {
        const emphasis = Prefs.materialAccent === "text" ? Qt.tint(base, Qt.alpha(pigment, secondary ? 0.70 : 0.48)) : base
        const amount = contrast > 0 ? (secondary ? 0.65 : 0.85) * contrast : -0.085 * contrast
        return Qt.tint(emphasis, Qt.alpha(contrast > 0 ? "white" : "black", amount))
    }

    function surfacesFor(pigment) {
        const warmth = Math.max(-1, Math.min(1, Prefs.materialWarmth / 100))
        // At 20% the neutral preset surfaces retain their original tint levels.
        const tint = Math.max(0, Math.min(100, Prefs.materialTint)) / 20
        const emphasis = Prefs.materialAccent === "cards" ? 0.14 : 0
        const elevation = ({flat: -0.024, soft: 0, raised: 0.036, pop: 0.065})[Prefs.materialElevation] ?? 0
        function surface(base, level, amount) {
            const warm = Qt.tint(base, Qt.alpha(warmth > 0 ? "#f4ab72" : "#72b3ff", Math.abs(warmth) * (0.06 + level * 0.026)))
            const amountAboveDefault = Math.max(0, tint - 1)
            const pigmentMix = amount * Math.min(tint, 1) + amountAboveDefault * (0.024 + amount * 0.13)
                + emphasis * (0.38 + level * 0.62)
            const tinted = Qt.tint(warm, Qt.alpha(pigment, Math.min(0.24, pigmentMix)))
            const lift = level * elevation - contrast * (contrast > 0 ? 0.15 : 0.055)
            return Qt.tint(tinted, Qt.alpha(lift > 0 ? "white" : "black", Math.abs(lift) * (lift > 0 ? 0.42 : 1))).toString()
        }
        const base = surface("#0b0c0e", 0, 0)
        return {
            surface: base, bar_surface: base, background: base, surface_dim: base,
            surface_bright: surface("#282a2f", 0.9, 0.066),
            surface_variant: surface("#191a1e", 0.55, 0.04),
            surface_container_lowest: surface("#09090b", 0.12, 0.012),
            surface_container_low: surface("#191a1e", 0.43, 0.025),
            surface_container: surface("#202126", 0.68, 0.04),
            surface_container_high: surface("#282a2f", 0.84, 0.06),
            surface_container_highest: surface("#383a3f", 1, 0.08)
        }
    }

    property var rawThemeColors: ({})
    readonly property bool useRoleAccents: rawThemeColors.role_accents === true || rawThemeColors.control_role_accents === true
    readonly property var moduleRoles: ({
        connectivity: "primary",
        microphone: "secondary",
        notifications: "secondary",
        capture: "secondary",
        display: "tertiary",
        media: "tertiary",
        time: "primary",
        wallpapers: "tertiary",
        clipboard: "tertiary"
    })

    function toneFor(module: string): var {
        const role = useRoleAccents && Prefs.materialAccent === "auto" ? (moduleRoles[module] ?? "primary") : "primary";
        return {
            accent: m3[role] ?? theme.accent,
            onAccent: m3["on_" + role] ?? theme.onAccent,
            container: m3[role + "_container"] ?? theme.bgTile,
            onContainer: m3["on_" + role + "_container"] ?? theme.text
        };
    }
    readonly property var colors: {
        var activeAcc = theme.accent;
        var raw = theme.rawThemeColors || {};
        return {
            "bg": theme.obsidianSurfaces.surface,
            "card_bg": theme.obsidianSurfaces.surface_container_low,
            "hover_bg": theme.obsidianSurfaces.surface_container_high,
            "border": "transparent",
            "border_hover": raw.border_hover || activeAcc,
            "text_primary": foreground(raw.text_primary || "#f4f6fa", false).toString(),
            "text_secondary": foreground(raw.text_secondary || "#9aa3b2", true).toString(),
            "text_muted": foreground(raw.text_muted || "#6e7685", true).toString(),
            "accent": activeAcc,
            "accent_secondary": raw.secondary_accent || raw.border || activeAcc,
            "error": raw.error || "#ffb4ab",
            "warning": raw.warning || "#fbbf24"
        };
    }

    // --- Modular Design & Icon Tokens (Inspired by Matushell) ---
    readonly property string fontFamilyIcon: "Material Symbols Rounded"
    readonly property string fontFamilyNerd: "JetBrainsMono Nerd Font"
    function face(key) {
        return ({inter:"Inter",geist:"Geist",mono:"monospace",iris:"Geist"})[key] || "Google Sans Flex"
    }
    readonly property string uiFamily: face(Prefs.styleFamily)
    readonly property string fontFamilyBody: Prefs.styleFamily === "flex" ? "Noto Sans" : uiFamily
    readonly property string numericFamily: Prefs.styleNumbers === "mono" ? "monospace" : uiFamily
    readonly property real tracking: Prefs.styleTracking / 10
    readonly property var numberFeatures: ({"tnum": Prefs.styleNumbers === "tabular" ? 1 : 0})
    function styledAxes(source) {
        const axes = Object.assign({}, source ?? {})
        if (Prefs.styleWeight !== 400)
            axes.wght = Math.max(250, Math.min(800, (axes.wght ?? 400) + Prefs.styleWeight - 400))
        if (Prefs.styleFamily === "flex" && Prefs.styleRound) axes.ROND = Prefs.styleRound
        return axes
    }
    readonly property int fontIconGrad: -25

    // Standardized Icon Sizes
    readonly property int iconSizeXs: 14
    readonly property int iconSizeSm: 16
    readonly property int iconSize: 18
    readonly property int iconSizeMd: 20
    readonly property int iconSizeLg: 22
    readonly property int iconSizeXl: 26
    readonly property int iconSizeDisplay: 32

    // Standardized Button Dimensions
    readonly property int iconBtnSizeXs: 24
    readonly property int iconBtnSizeSm: 28
    readonly property int iconBtnSize: 34
    readonly property int iconBtnSizeLg: 40
    readonly property int iconBtnSizeXl: 48

    // Standardized Motion / Animation Durations
    readonly property int animFast: 100
    readonly property int animNormal: 180
    readonly property int animSlow: 280

    // --- Matushell Motion Curves (BezierSpline) ---
    readonly property var curveFastSpatial: [0.27, 1.06, 0.18, 1, 1, 1]
    readonly property var curveDefaultSpatial: [0.38, 1.21, 0.22, 1, 1, 1]
    readonly property var curveSlowSpatial: [0.39, 1.29, 0.35, 0.98, 1, 1]
    readonly property var curveFastEffects: [0.31, 0.94, 0.34, 1, 1, 1]
    readonly property var curveEmphasizedDecel: [0.05, 0.7, 0.1, 1, 1, 1]
    readonly property var curveGlide: [0.37, 0, 0.63, 1, 1, 1]

    readonly property string configDir: Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")
    readonly property string activeThemeDir: configDir + "/active-theme"
    readonly property string materialPalettePath: activeThemeDir + "/material.json"
    readonly property bool presetApplying: presetApplyProcess.running
    property string currentThemeName: "default"
    property string activeTransition: "crossfade"
    property var skwdCatalog: []
    readonly property string effectiveTransition: Prefs.wallTransitionEnabled
        ? (Prefs.wallTransitionShader || theme.activeTransition || "crossfade")
        : "none"
    readonly property bool wallpaperApplying: wallApplyProc.running

    function refreshSkwdCatalog(): void {
        if (skwdCatalogProc.running) return;
        skwdCatalogProc.running = true;
    }

    function setWallpaperTransition(shaderId: string): void {
        const clean = String(shaderId || "crossfade").trim() || "crossfade";
        Prefs.wallTransitionShader = clean;
        theme.activeTransition = clean;
        Quickshell.execDetached([
            "sh", "-c",
            "mkdir -p \"$1\" && printf '%s' \"$2\" > \"$1/wallpaper-transition.txt\"",
            "sh", theme.activeThemeDir, clean
        ]);
        theme.queueSkwdConfigSync();
    }

    function queueSkwdConfigSync(): void {
        skwdSyncTimer.restart();
    }

    function applyWallpaper(path: string, transitionOverride = "", customFolder = ""): void {
        if (!path || wallApplyProc.running) return;
        const trans = (transitionOverride && String(transitionOverride).trim())
            ? String(transitionOverride).trim()
            : theme.effectiveTransition;
        ++shadeRevision;
        wallApplyProc.revision = shadeRevision;
        shadeMatcher.queuedPath = "";
        wallApplyProc.selectedPath = path;
        wallApplyProc.command = [
            "bash",
            Quickshell.shellPath("scripts/apply_wallpaper.sh"),
            path,
            trans,
            customFolder || ""
        ];
        wallApplyProc.running = true;
    }

    function testWallpaperTransition(shaderId = ""): void {
        if (wallTestProc.running) return;
        const trans = (shaderId && String(shaderId).trim())
            ? String(shaderId).trim()
            : (Prefs.wallTransitionShader || theme.activeTransition || "crossfade");
        wallTestProc.command = [
            "python3", "-c",
            "import os, subprocess, sys\n"
            + "sys.path.insert(0, os.path.expanduser('~/.config/quickshell/scripts'))\n"
            + "import wallpaper_library as wl\n"
            + "cur = wl.active_wallpaper()\n"
            + "data = wl.scan('', '')\n"
            + "paths = [e['path'] for e in data['entries'] if not e['path'].lower().endswith(('.mp4','.webm','.mkv','.mov','.m4v'))]\n"
            + "if not paths: raise SystemExit(1)\n"
            + "target = paths[(paths.index(cur) + 1) % len(paths)] if cur in paths else paths[0]\n"
            + "script = os.path.expanduser('~/.config/quickshell/scripts/apply_wallpaper.sh')\n"
            + "subprocess.run(['bash', script, target, sys.argv[1], data['folder']], check=True)\n",
            trans
        ];
        wallTestProc.running = true;
    }

    readonly property var m3: {
        const roles = Object.assign({}, defaultPalette, materialData, obsidianSurfaces)
        roles.primary = actionAccent.toString()
        if (subtleControls) roles.on_primary = "#17181d"
        if (Prefs.materialAccent === "controls") {
            roles.secondary = roles.tertiary = roles.primary
            roles.on_secondary = roles.on_tertiary = roles.on_primary
        }
        for (const role of ["on_surface", "on_surface_variant", "on_background"])
            roles[role] = foreground(roles[role], role === "on_surface_variant").toString()
        return roles
    }
    readonly property var defaultPalette: Object.assign({
        "primary": "#00e5ff",
        "on_primary": "#101014",
        "primary_container": "#064a62",
        "on_primary_container": "#e0f8ff",
        "secondary": "#67e8f9",
        "on_secondary": "#030a16",
        "secondary_container": "#1b4057",
        "on_secondary_container": "#e0f8ff",
        "tertiary": "#00e5ff",
        "on_tertiary": "#101014",
        "tertiary_container": "#0b4567",
        "on_tertiary_container": "#e0f8ff",
        "on_surface": "#e0f8ff",
        "on_surface_variant": "#67e8f9",
        "outline": "#163a70",
        "outline_variant": "#0f2950",
        "inverse_surface": "#e0f8ff",
        "inverse_on_surface": "#030a16",
        "inverse_primary": "#00e5ff",
        "on_background": "#e0f8ff",
        "shadow": "#000000",
        "scrim": "#000000",
        "surface_tint": "#00e5ff",
        "error": "#ffb4ab",
        "on_error": "#390005",
        "error_container": "#93000a",
        "on_error_container": "#ffdad6"
    }, theme.obsidianSurfaces)

    signal themeReloaded()
    signal presetApplyFinished(bool success)

    // Coalesce rapid taps before refreshing external apps. Keep the final pick
    // alive even if the wallpaper panel closes while an earlier apply finishes.
    property string pendingShade: ""
    property string pendingPreset: ""
    function queueShade(name, shade) {
        ++shadeRevision;
        pendingPreset = name;
        pendingShade = shade;
        shadeDelay.restart();
    }
    property Timer shadeDelay: Timer {
        interval: 160
        onTriggered: {
            if (!theme.pendingShade || theme.presetApplying) return;
            const shade = theme.pendingShade;
            theme.pendingShade = "";
            theme.applyPreset(theme.pendingPreset, shade);
        }
    }

    function applyPreset(name, shade = "") {
        if (!name || presetApplying) return;
        if (!shade) { ++shadeRevision; pendingShade = ""; }
        presetApplyProcess.command = ["bash", configDir + "/hypr/scripts/apply-theme.sh", name, shade];
        presetApplyProcess.running = true;
    }

    // The apply keeps running if the notch closes or switches panels.
    property Process presetApplyProcess: Process {
        onExited: (code, status) => {
            const success = code === 0 && status === 0;
            if (success) theme.reload();
            theme.presetApplyFinished(success);
            if (theme.pendingShade) theme.shadeDelay.restart();
        }
    }

    function reload() {
        themeLoader.running = false;
        materialLoader.reload();
        themeNameLoader.running = false;
        transitionLoader.running = false;
        Qt.callLater(() => {
            themeLoader.running = true;
            themeNameLoader.running = true;
            transitionLoader.running = true;
        });
    }

    Component.onCompleted: {
        theme.reload();
        theme.refreshSkwdCatalog();
        theme.queueSkwdConfigSync();
    }

    // The palette writer atomically replaces this file after updating the preset.
    // Observe the file directly even if another shell instance receives the IPC.
    property FileView materialLoader: FileView {
        path: theme.materialPalettePath
        watchChanges: true
        onFileChanged: theme.reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                if (!parsed.primary || !parsed.on_primary) return;
                theme.materialData = parsed;
                theme.themeReloaded();
            } catch (error) {
                console.warn("[Quickshell Theme] Failed to parse material.json:", error);
            }
        }
    }

    property Process themeLoader: Process {
        running: false
        command: ["cat", theme.activeThemeDir + "/quickshell-colors.json"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!this.text || this.text.trim() === "") return;
                try {
                    var parsed = JSON.parse(this.text);
                    theme.rawThemeColors = parsed;
                    var acc = parsed.accent || "#7aa2f7";
                    theme.baseAccent = acc;
                    theme.themeReloaded();
                } catch(e) {
                    console.warn("[Quickshell Theme] Failed to parse JSON:", e);
                }
            }
        }
    }

    property Process themeNameLoader: Process {
        running: false
        command: ["cat", theme.activeThemeDir + "/theme-name.txt"]
        stdout: StdioCollector {
            onStreamFinished: {
                var name = this.text.trim();
                if (name !== "") {
                    theme.currentThemeName = name;
                    theme.themeReloaded();
                }
            }
        }
    }

    property Process transitionLoader: Process {
        running: false
        command: ["cat", theme.activeThemeDir + "/wallpaper-transition.txt"]
        stdout: StdioCollector {
            onStreamFinished: {
                var trans = this.text.trim();
                if (trans !== "") {
                    theme.activeTransition = trans;
                    if (Prefs.loaded && trans !== "none" && Prefs.wallTransitionShader === "crossfade" && trans !== "fade" && trans !== "simple") {
                        Prefs.wallTransitionShader = trans;
                    }
                }
            }
        }
    }

    property Process skwdCatalogProc: Process {
        running: false
        command: ["python3", Quickshell.shellPath("scripts/skwd_catalog.py"), "catalog"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!this.text || !this.text.trim()) return;
                try {
                    const parsed = JSON.parse(this.text);
                    if (Array.isArray(parsed) && parsed.length > 0)
                        theme.skwdCatalog = parsed;
                } catch (e) {
                    console.warn("[Quickshell Theme] Failed to parse skwd catalog:", e);
                }
            }
        }
    }

    property Process skwdSyncProc: Process {
        running: false
        command: ["python3", Quickshell.shellPath("scripts/skwd_catalog.py"), "sync-config"]
    }

    property Timer skwdSyncTimer: Timer {
        interval: 260
        repeat: false
        onTriggered: {
            if (!skwdSyncProc.running)
                skwdSyncProc.running = true;
        }
    }

    // A manual selection or newer wallpaper supersedes any outstanding match.
    property int shadeRevision: 0
    property Process shadeMatcher: Process {
        property int revision: -1
        property string preset: ""
        property string queuedPath: ""
        function startNext() {
            if (running || !queuedPath) return;
            const path = queuedPath;
            queuedPath = "";
            if (wallApplyProc.revision !== theme.shadeRevision) return;
            revision = theme.shadeRevision;
            preset = theme.currentThemeName;
            command = ["python3", Quickshell.shellPath("scripts/wallpaper_shade.py"), preset, path];
            running = true;
        }
        stdout: StdioCollector { id: matchedShade }
        onExited: (code, status) => {
            const label = matchedShade.text.trim();
            if (!code && !status && label && revision === theme.shadeRevision
                    && preset === theme.currentThemeName
                    && label !== (theme.rawThemeColors.scheme_id || "Original"))
                theme.queueShade(preset, label);
            if (queuedPath) Qt.callLater(() => theme.shadeMatcher.startNext());
        }
    }

    signal wallpaperApplied(string path)
    property Process wallApplyProc: Process {
        property int revision: -1
        property string selectedPath: ""
        stderr: StdioCollector { id: wallApplyErrors }
        onExited: (code, status) => {
            if (code !== 0 || status !== 0) {
                const detail = wallApplyErrors.text.trim().split("\n").pop();
                Quickshell.execDetached(["notify-send", "Could not apply wallpaper",
                    detail || "Check that the selected file is readable."]);
                return;
            }
            theme.shadeMatcher.queuedPath = wallApplyProc.selectedPath;
            theme.shadeMatcher.startNext();
            theme.wallpaperApplied(wallApplyProc.selectedPath);
        }
    }

    property Process wallTestProc: Process {
        onExited: (code, status) => {
            if (code !== 0 || status !== 0) {
                Quickshell.execDetached(["notify-send", "Could not preview transition",
                    "Make sure Skwd is running and the wallpaper folder has images."]);
            }
        }
    }

    property Connections skwdPrefsWatcher: Connections {
        target: Prefs
        function onWallTransitionEnabledChanged() { theme.queueSkwdConfigSync(); }
        function onWallTransitionShaderChanged() {
            theme.activeTransition = Prefs.wallTransitionShader;
            theme.queueSkwdConfigSync();
        }
        function onLoadedChanged() {
            if (Prefs.loaded) {
                theme.activeTransition = Prefs.wallTransitionShader || "crossfade";
                theme.queueSkwdConfigSync();
            }
        }
        function onWallTransitionDurationMsChanged() { theme.queueSkwdConfigSync(); }
        function onWallTransitionFpsChanged() { theme.queueSkwdConfigSync(); }
        function onWallTransitionSandFpsChanged() { theme.queueSkwdConfigSync(); }
        function onWallTransitionPresetTimingChanged() { theme.queueSkwdConfigSync(); }
        function onWallPauseOnFullscreenChanged() { theme.queueSkwdConfigSync(); }
    }

    // ==========================================
    // Lucid / Material 3 Design Token Compatibility
    // ==========================================
    function dp(px) { return px; }
    function rad(r) { return r; }
    function pill(h) { return h / 2; }
    function ms(t) { return Math.max(1,Math.round(t * 100 / Math.max(1,Prefs.stylePace))); }
    function alpha(c, a) {
        if (!c) return Qt.rgba(1, 1, 1, a !== undefined ? a : 1);
        if (typeof c === "string") {
            var col = Qt.color(c);
            return Qt.rgba(col.r, col.g, col.b, a !== undefined ? a : 1);
        }
        return Qt.rgba(c.r !== undefined ? c.r : 1, c.g !== undefined ? c.g : 1, c.b !== undefined ? c.b : 1, a !== undefined ? a : 1);
    }
    function withBlur(c) { return c; }
    function barType(role) { return typeSize(role); }
    function fs(px) { return dp(px); }
    function barDp(px) { return dp(px); }
    function barFs(px) { return dp(px); }
    function barMs(d) { return ms(d); }

    function typeSize(role) {
        switch (role) {
            case "displayLarge": return 57;
            case "displayMedium": return 45;
            case "displaySmall": return 36;
            case "headlineLarge": return 32;
            case "headlineMedium": return 28;
            case "headlineSmall": return 24;
            case "titleLarge": return 18;
            case "titleMedium": return 15;
            case "titleSmall": return 13;
            case "bodyLarge": return 15;
            case "bodyMedium": return 12;
            case "bodySmall": return 11;
            case "labelLarge": return 13;
            case "labelMedium": return 11;
            case "labelSmall": return 10;
            default: return 12;
        }
    }

    function typeWeight(role) {
        if (!role) return 400;
        if (role.indexOf("title") === 0 || role.indexOf("headline") === 0) return 560;
        if (role.indexOf("label") === 0) return 500;
        return 400;
    }

    function typeRound(role) { return 0; }
    function axes(s, w, r) { return ({ "wght": w || 400, "opsz": s || 12 }); }

    readonly property bool moduleGlassActive: typeof Prefs !== "undefined" && Boolean(Prefs.modulesGlassEnabled)
    function glassSurface(baseColor, alpha, lift = 0.09) {
        if (!theme.moduleGlassActive) return baseColor;
        const c = Qt.color(baseColor);
        const t = Qt.color(theme.text);
        if (Prefs.materialElevation === "flat") lift *= 0.28;
        if (Prefs.materialElevation === "raised") lift += 0.025;
        if (Prefs.materialElevation === "pop") lift += 0.045;
        lift = Math.max(0, lift - contrast * 0.025);
        const r = c.r + (t.r - c.r) * lift;
        const g = c.g + (t.g - c.g) * lift;
        const b = c.b + (t.b - c.b) * lift;
        return Qt.rgba(r, g, b, alpha);
    }

    // Separate adjacent elevations even when a bright window sits under the glass.
    readonly property color glassLowest: theme.glassSurface(theme.m3.surface_container_lowest ?? "#100f14", 0.62, 0)
    readonly property color glassLow: theme.glassSurface(theme.m3.surface_container_low ?? "#191a1e", 0.56, 0.01)
    readonly property color glassCard: theme.glassSurface(theme.m3.surface_container ?? "#202126", 0.64, 0.07)
    readonly property color glassHigh: theme.glassSurface(theme.m3.surface_container_high ?? "#282a2f", 0.68, 0.10)
    readonly property color glassHighest: theme.glassSurface(theme.m3.surface_container_highest ?? "#383a3f", 0.74, 0.13)

    readonly property color bg: theme.colors.bg
    readonly property color bgTile: theme.colors.card_bg
    readonly property color fgAccent: theme.onAccent
    readonly property color text: theme.colors.text_primary
    readonly property color subtext: theme.colors.text_secondary
    readonly property color subtextDim: theme.colors.text_muted
    readonly property color primary: theme.colors.accent
    readonly property color fgPrimary: theme.onAccent
    readonly property color primaryContainer: theme.m3.primary_container || theme.colors.card_bg
    readonly property color fgPrimaryContainer: theme.m3.on_primary_container || theme.colors.text_primary
    readonly property color secondary: theme.m3.secondary ?? theme.accent
    readonly property color fgSecondary: theme.m3.on_secondary ?? theme.onAccent
    readonly property color secondaryContainer: theme.m3.secondary_container || theme.colors.card_bg
    readonly property color fgSecondaryContainer: theme.m3.on_secondary_container || theme.colors.text_primary
    readonly property color tertiary: theme.m3.tertiary ?? theme.accent
    readonly property color fgTertiary: theme.m3.on_tertiary ?? theme.onAccent
    readonly property color tertiaryContainer: theme.m3.tertiary_container ?? theme.colors.hover_bg
    readonly property color fgTertiaryContainer: theme.m3.on_tertiary_container ?? theme.colors.text_primary
    readonly property color surfaceHigh: theme.colors.card_bg
    readonly property color surfaceHighest: theme.colors.hover_bg
    readonly property color outline: theme.rawThemeColors.border || (Qt.rgba(255, 255, 255, 0.12))
    readonly property color outlineStrong: theme.rawThemeColors.border_hover || theme.accent
    readonly property color divider: theme.rawThemeColors.border || (Qt.rgba(255, 255, 255, 0.12))
    readonly property color success: theme.colors.green || "#50fa7b"
    readonly property color error: theme.colors.error
    readonly property color errorContainer: Qt.rgba(0.4, 0.12, 0.14, 1)
    readonly property color fgErrorContainer: theme.colors.error
    readonly property real disabledContainer: 0.12
    readonly property real disabledContent: 0.38
    readonly property color inverseSurface: theme.colors.text_primary
    readonly property color fgInverseSurface: theme.colors.bg

    readonly property int shapeFull: 9999
    readonly property int shapeXlInc: 24
    readonly property int shapeXl: 20
    readonly property int shapeLgInc: 18
    readonly property int shapeLg: 16
    readonly property int shapeMd: 12
    readonly property int shapeSm: 8

    readonly property int durQuick: 120
    readonly property int durShort: 140
    readonly property int durMedium: 240
    readonly property int durLong: 350
    readonly property int durEnter: 260
    readonly property int durExit: 180
    readonly property int durFastEffects: 110
    readonly property int durDefaultEffects: 180
    readonly property int durSlowEffects: 260
    readonly property int durFastSpatial: 140
    readonly property int durDefaultSpatial: 240
    readonly property int durSlowSpatial: 380
    readonly property var curveEffects: [0.31, 0.94, 0.34, 1, 1, 1]
    readonly property var easeEmphasizedDecel: [0.05, 0.7, 0.1, 1, 1, 1]
    readonly property var curveStandard: [0.2, 0, 0, 1, 1, 1]

    readonly property real motionScale: 1
    readonly property real uiScale: 1.0
    readonly property real jelly: 1

    readonly property real stateHover: 0.08
    readonly property real statePressed: 0.16
    readonly property string fontFamily: "Noto Sans"
}
