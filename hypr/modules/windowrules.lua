-- ==================================================
--  Base Window Rules & Transparency
-- ==================================================

hl.window_rule({
    name = "spotify-transparency",
    match = { class = "spotify" },
    opacity = "1.0 1.0"
})

hl.window_rule({
    name = "suppress-maximize",
    match = { class = ".*" },
    suppress_event = "maximize"
})

-- Keep window blur strictly limited to kitty.
hl.window_rule({
    name = "only-kitty-blur",
    match = { class = "negative:^(kitty|kitty-dropterm)$" },
    no_blur = true
})



-- ==================================================
--  Layer Rules (Blur)
-- ==================================================

-- Both Skwd renderers belong behind desktop widgets and must skip Hyprland popin/fade layer animations.
hl.layer_rule({ name = "skwd-paper-noanim", match = { namespace = "^skwd-paper.*" }, order = 2, no_anim = true, blur = false })
hl.layer_rule({ name = "skwd-wall-noanim", match = { namespace = "^skwd-wall.*" }, order = 2, no_anim = true, blur = false })
hl.layer_rule({ name = "dynamic-you-ruler-noanim", match = { namespace = "^dynamic-you-ruler$" }, no_anim = true, blur = false })
hl.layer_rule({ name = "dynamic-live-crop-noanim", match = { namespace = "^dynamic-live-crop$" }, no_anim = true, blur = false })
hl.layer_rule({ name = "dynamic-you-snip-noanim", match = { namespace = "^(dynamic-you-snip(-preview)?|matushell:(snip|snippreview))$" }, no_anim = true, blur = false })
hl.layer_rule({ name = "dynamic-you-radial-wall-noanim", match = { namespace = "^dynamic-you-radial-wall$" }, no_anim = true, blur = false })

hl.layer_rule({
    name = "quickshell-popups-no-blur",
    match = { namespace = "qs_popup" },
    blur = true
})

-- Read current glass toggles from Quickshell prefs so disabling glass cleanly excludes the layer
-- (preventing hyprglass bevel/fresnel rims from drawing a whitish border on solid dark bars).
local function read_glass_prefs()
    local res = { blur = 85, saturation = 100, bar = true, bar_behind = "compositor", dock = true, dock_behind = "compositor" }
    local path = (os.getenv("XDG_CONFIG_HOME") or ((os.getenv("HOME") or "") .. "/.config")) .. "/quickshell/lucidprefs/prefs.json"
    local f = io.open(path, "r")
    if not f then return res end
    local text = f:read("*a") or ""
    f:close()
    local function bool_key(key, default)
        local v = text:match('"' .. key .. '"%s*:%s*(%a+)')
        if v == "true" then return true end
        if v == "false" then return false end
        return default
    end
    local function str_key(key, default)
        return text:match('"' .. key .. '"%s*:%s*"([^"]*)"') or default
    end
    local function percent(key, default, maximum)
        local value = tonumber(text:match('"' .. key .. '"%s*:%s*(%-?%d+)'))
        return math.max(0, math.min(maximum, value or default))
    end
    res.blur = percent("dynamicGlassBlur", res.blur, 250)
    res.saturation = percent("glassSaturation", res.saturation, 175)
    res.bar = bool_key("barGlassEnabled", true)
    res.bar_behind = str_key("barGlassBehind", "compositor")
    res.dock = bool_key("dockGlassEnabled", true)
    res.dock_behind = str_key("dockGlassBehind", "compositor")
    return res
end

local glass_prefs = read_glass_prefs()
local dock_compositor_glass = glass_prefs.dock and glass_prefs.dock_behind == "compositor"
local bar_compositor_glass = glass_prefs.bar and glass_prefs.bar_behind == "compositor"

hl.layer_rule({
    name = "dynamic-you-dock-blur",
    match = { namespace = "dynamic-you-dock" },
    blur = dock_compositor_glass,
    ignore_alpha = 0.22
})

hl.layer_rule({
    name = "dynamic-you-bar-blur",
    match = { namespace = "quickshell" },
    blur = bar_compositor_glass,
    ignore_alpha = 0.22
})

hl.layer_rule({
    name = "dynamic-you-mini-player-blur",
    match = { namespace = "dynamic-you-mini-player" },
    no_anim = true, -- the player animates its own card inside the transparent layer
    blur = bar_compositor_glass,
    ignore_alpha = 0.22
})

-- True dynamic refractive liquid glass (hyprnux/hyprglass) for dock, bar, and all shell modules.
-- Leaves regular app windows untouched and degrades gracefully to standard blur if the plugin is absent.
local hyprglass_so = (os.getenv("HOME") or "") .. "/.local/lib/hyprglass/hyprglass.so"
local hg_file = io.open(hyprglass_so, "r")
if hg_file then
    hg_file:close()
    pcall(hl.plugin.load, hyprglass_so)
end

if hl.plugin.hyprglass then
    local hg = hl.plugin.hyprglass
    hg.config({
        enabled = false,
        default_theme = "dark",
        default_preset = "dy_liquid",
        layers = {
            enabled = true,
            live_resample = true,
            live_resample_fps = 60,
            manage_blur = true,
            mask_threshold = 0.08,
            mask_feather = 0.04,
        },
    })

    -- True Snell-law liquid lens edge (edge_height > 0 cuts cleanly to 0 at bevelWidthPx — zero midline seam!)
    -- Tuned to match LiquidGlass.frag's deeper adaptive tone on bright pastel skies and stronger curved refraction.
    hg.preset("dy_liquid", {
        blur_strength = glass_prefs.blur / 100,
        blur_iterations = 3,
        noise_strength = 0.0,
        edge_height = 54,
        edge_thickness_px = 19.5,
        refraction_strength = 2.1,
        refraction_flow = 0.0,
        refraction_spread = 0.0,
        chromatic_aberration = 1.35,
        lens_distortion = 0.0,
        fresnel_strength = 0.52,
        fresnel_reflection = 0.46,
        fresnel_tint = 0.55,
        specular_strength = 0.38,
        specular_angle = 320,
        bevel_strength = 0.32,
        bevel_size = 1.6,
        bevel_angle = 315,
        bevel_tint = 0.50,
        bevel_shadow = 0.04,
        tint_color = 0x15121814,
        glass_opacity = 1.0,
        dark = {
            brightness = 0.98,
            contrast = 1.04,
            saturation = 1.12 * glass_prefs.saturation / 100,
            vibrancy = 0.36 * glass_prefs.saturation / 100,
            adaptive_dim = 0.38,
            adaptive_boost = 0.22,
        },
    })

    if dock_compositor_glass then
        hg.layer("dynamic-you-dock", { preset = "dy_liquid", mask_mode = "contour", mask_threshold = 0.08, mask_feather = 0.04 })
    else
        hg.layer("dynamic-you-dock", { exclude = true })
    end
    if bar_compositor_glass then
        hg.layer("quickshell", { preset = "dy_liquid", mask_mode = "contour", mask_threshold = 0.08, mask_feather = 0.04 })
    else
        hg.layer("quickshell", { exclude = true })
    end
    if bar_compositor_glass then
        hg.layer("dynamic-you-mini-player", { preset = "dy_liquid", mask_mode = "contour", mask_threshold = 0.08, mask_feather = 0.04 })
    else
        hg.layer("dynamic-you-mini-player", { exclude = true })
    end
end


-- ==================================================
--  Floating, Centering & Dialog Rules
-- ==================================================

hl.window_rule({
    name = "luciole-file-chooser",
    match = { class = "^dev[.]noctalia[.]luciole-chooser$" },
    float = true,
    center = true,
    size = { "(monitor_w*0.57)", "(monitor_h*0.60)" }
})

-- Grouped File Dialogs (Open, Save, etc)
hl.window_rule({
    match = { title = "^(Open File|Select a File|Open Folder|Save As|Library|File Upload|Add Folder to Workspace|Authentication [rR]equired)(.*)$" },
    float = true,
    center = true
})

hl.window_rule({
    match = { title = "^(.*)(wants to save|wants to open)$" },
    float = true,
    center = true
})

hl.window_rule({
    match = { title = "^(Choose wallpaper)(.*)$" },
    float = true,
    center = true,
    size = { "(monitor_w*0.60)", "(monitor_h*0.65)" }
})

hl.window_rule({
    match = { title = "(Open Files)" },
    float = true,
    size = { "(monitor_w*0.7)", "(monitor_h*0.6)" }
})

hl.window_rule({
    match = { class = "^(pavucontrol|org\\.pulseaudio\\.pavucontrol|com\\.saivert\\.pwvucontrol)$" },
    float = true,
    center = true,
    size = { "(monitor_w*0.45)", "(monitor_h*0.45)" }
})

hl.window_rule({
    match = { class = "^(nm-connection-editor)$" },
    float = true,
    center = true,
    size = { "(monitor_w*0.45)", "(monitor_h*0.45)" }
})

hl.window_rule({
    match = { class = "^(blueberry\\.py|guifetch|.*plasmawindowed.*|polkit-kde-authentication-agent-1)$" },
    float = true
})


-- ==================================================
--  Specific Utility Rules
-- ==================================================

hl.window_rule({
    match = { class = "^(plasma-changeicons)$" },
    float = true,
    no_initial_focus = true,
    move = { 999999, 999999 }
})

hl.window_rule({
    match = { title = "^(Copying — Dolphin)$" },
    move = { 40, 80 }
})

hl.window_rule({
    match = { class = "^dev\\.warp\\.Warp$" },
    tile = true
})

-- Master Picture-in-Picture Rule
hl.window_rule({
    name = "Master-PiP-Rule",
    match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" },
    float = true,
    pin = true,
    keep_aspect_ratio = true,
    move = { "72%", "7%" },
    size = { "(monitor_w*0.3)", "(monitor_h*0.3)" },
    opacity = "1.0 1.0"
})

hl.window_rule({
    match = { title = ".*is sharing (a window|your screen).*" },
    float = true,
    pin = true,
    move = { "(monitor_w*.5-window_w*.5)", "(monitor_h-window_h-12)" }
})


-- ==================================================
--  Gaming / Tearing
-- ==================================================

hl.window_rule({
    match = { title = ".*\\.exe|.*minecraft.*" },
    immediate = true
})

hl.window_rule({
    match = { class = "^(steam_app).*" },
    immediate = true
})


-- ==================================================
--  Workspaces
-- ==================================================

-- Keep background activation requests from revealing either special workspace.
for _, ws in ipairs({ "music", "comms" }) do
    hl.window_rule({
        name = "quiet-special-" .. ws,
        match = { workspace = "special:" .. ws },
        focus_on_activate = false
    })
end

-- Keep windows on hidden special workspaces from being auto-focused by Hyprland's
-- layer-release / refocusLastWindow fallback (FocusState.cpp calls changeWorkspace()
-- on a hidden special workspace unless no_focus is checked first). Explicit opens
-- via toggle_special or WindowSwitcher clear no_focus immediately.
local hidden_special_nofocus = {}

local function set_window_nofocus(addr, val)
    hl.dispatch(hl.dsp.window.set_prop({
        prop = "no_focus",
        value = val,
        window = "address:" .. addr
    }))
end

local function sync_hidden_special_focus()
    for _, w in ipairs(hl.get_windows() or {}) do
        local ws = w.workspace
        local addr = w.address
        if ws and addr and addr ~= "" then
            if ws.special and not ws.visible then
                if not hidden_special_nofocus[addr] then
                    hidden_special_nofocus[addr] = true
                    set_window_nofocus(addr, "true")
                end
            elseif hidden_special_nofocus[addr] then
                hidden_special_nofocus[addr] = nil
                set_window_nofocus(addr, "unset")
            end
        end
    end
end

hl.on("workspace.special_active", function(ws, _mon)
    sync_hidden_special_focus()
    -- Monitor.cpp emits special_active right after its focus attempt, so focus the
    -- newly shown special workspace's last window once no_focus has been cleared.
    if ws and ws.special and ws.visible and ws.last_window and ws.last_window.address then
        local action = hl.dsp.focus({ window = "address:" .. ws.last_window.address })
        local previous = hl.get_config("cursor.no_warps")
        hl.config({ cursor = { no_warps = true } })
        local ok, err = pcall(hl.dispatch, action)
        hl.config({ cursor = { no_warps = previous } })
        if not ok then
            error(err)
        end
    end
end)
hl.on("window.move_to_workspace", function() sync_hidden_special_focus() end)
hl.on("window.open", function() sync_hidden_special_focus() end)
hl.on("window.destroy", function(w)
    if w and w.address then
        hidden_special_nofocus[w.address] = nil
    end
end)
hl.on("config.reloaded", function()
    hidden_special_nofocus = {}
    for _, w in ipairs(hl.get_windows() or {}) do
        local ws = w.workspace
        local addr = w.address
        if ws and addr and addr ~= "" then
            if ws.special and not ws.visible then
                hidden_special_nofocus[addr] = true
                set_window_nofocus(addr, "true")
            else
                set_window_nofocus(addr, "unset")
            end
        end
    end
end)

hl.window_rule({
    match = { initial_class = "(?i)spotify" },
    workspace = "special:music silent"
})

hl.window_rule({
    match = { initial_class = "(?i)discord" },
    workspace = "special:comms silent"
})

hl.window_rule({
    match = { initial_class = "(?i)webcord" },
    workspace = "special:comms silent"
})

hl.window_rule({
    match = { initial_class = "(?i)vesktop" },
    workspace = "special:comms silent"
})

hl.window_rule({
    match = { initial_class = "(?i)karere" },
    workspace = "special:comms silent"
})

hl.window_rule({
    match = { initial_class = "(?i)zapzap" },
    workspace = "special:comms silent"
})


-- ==================================================
--  KoolDots Tagging System
-- ==================================================

local function apply_window_rule(rule)
    if hl.window_rule then
        hl.window_rule(rule)
    end
end

-- --- Tags ---
apply_window_rule({
    name = "tag-browser",
    match = { class = "^([Ff]irefox|org.mozilla.firefox|[Ff]irefox-esr|[Ff]irefox-bin|[Gg]oogle-chrome(-beta|-dev|-unstable)?|chrome-.+-Default|[Cc]hromium|[Mm]icrosoft-edge(-stable|-beta|-dev|-unstable)|[Bb]rave-browser(-beta|-dev|-unstable)?|[Tt]horium-browser|[Cc]achy-browser|zen-alpha|zen|[Hh]elium|[Hh]elium-browser)$" },
    tag = "+browser"
})

apply_window_rule({
    name = "tag-notifications-swaync",
    match = { class = "^(swaync-control-center|swaync-notification-window|swaync-client|class)$" },
    tag = "+notif"
})

apply_window_rule({
    name = "tag-terminal-emulators",
    match = { class = "^(ghostty|wezterm|Alacritty|kitty|kitty-dropterm)$" },
    tag = "+terminal"
})

apply_window_rule({
    name = "tag-email",
    match = { class = "^([Tt]hunderbird|org.mozilla.Thunderbird|eu.betterbird.Betterbird|org.gnome.Evolution)$" },
    tag = "+email"
})

apply_window_rule({
    name = "tag-projects",
    match = { class = "^(codium|codium-url-handler|VSCodium|VSCode|code|code-url-handler|jetbrains-.+|dev.zed.Zed|antigravity)$" },
    tag = "+projects"
})

apply_window_rule({
    name = "tag-screenshare-obs",
    match = { class = "^(com.obsproject.Studio)$" },
    tag = "+screenshare"
})

apply_window_rule({
    name = "tag-im",
    match = { class = "^([Dd]iscord|[Ww]ebCord|[Vv]esktop|[Ff]erdium|[Ww]hatsapp-for-linux|ZapZap|com.rtosta.zapzap|org.telegram.desktop|io.github.tdesktop_x64.TDesktop|teams-for-linux|im.riot.Riot|Element)$" },
    tag = "+im"
})

apply_window_rule({
    name = "tag-games",
    match = { class = "^(gamescope|steam_app_\\\\d+)$" },
    tag = "+games"
})

apply_window_rule({
    name = "tag-games-proton",
    match = { xdg_tag = "^(proton-game)$" },
    tag = "+games"
})

apply_window_rule({
    name = "tag-gamestore",
    match = { class = "^([Ss]team|com.heroicgameslauncher.hgl)$" },
    tag = "+gamestore"
})

apply_window_rule({
    name = "tag-gamestore-lutris",
    match = { title = "^([Ll]utris)$" },
    tag = "+gamestore"
})

apply_window_rule({
    name = "tag-file-manager",
    match = { class = "^([Tt]hunar|org.gnome.Nautilus|[Pp]cmanfm-qt|app.drey.Warp)$" },
    tag = "+file-manager"
})

apply_window_rule({
    name = "tag-wallpaper-waytrogen",
    match = { class = "^([Ww]aytrogen)$" },
    tag = "+wallpaper"
})

apply_window_rule({
    name = "tag-multimedia",
    match = { class = "^([Aa]udacious)$" },
    tag = "+multimedia"
})

apply_window_rule({
    name = "tag-multimedia-video",
    match = { class = "^([Mm]pv|vlc)$" },
    tag = "+multimedia_video"
})

apply_window_rule({
    name = "tag-settings",
    match = { class = "^(wihotspot(-gui)?|[Bb]aobab|org.gnome.[Bb]aobab|gnome-disks|file-roller|org.gnome.FileRoller|nm-applet|blueman-manager|qt5ct|qt6ct|xdg-desktop-portal-gtk|org.kde.polkit-kde-authentication-agent-1|[Rr]ofi|btrfs-assistant|timeshift-gtk)$" },
    tag = "+settings"
})

apply_window_rule({
    name = "tag-settings-rog",
    match = { title = "^(ROG Control|Kvantum Manager)$" },
    tag = "+settings"
})

apply_window_rule({
    name = "tag-viewer",
    match = { class = "^(gnome-system-monitor|org.gnome.SystemMonitor|io.missioncenter.MissionCenter|evince|eog|org.gnome.Loupe)$" },
    tag = "+viewer"
})


-- --- Tag Executions ---

apply_window_rule({
    match = { tag = "viewer" },
    float = true,
    center = true,
    opacity = "1.0 1.0"
})

apply_window_rule({
    match = { tag = "multimedia_video" },
    no_blur = true,
    opacity = 1.0
})

apply_window_rule({
    match = { tag = "games" },
    no_blur = true,
    fullscreen = 0
})


-- ==================================================
--  System Tools & Utilities
-- ==================================================

apply_window_rule({
    match = { class = "([Zz]oom|onedriver|onedriver-launcher|^mpv|com.github.rafostar.Clapper|^[Qq]alculate-gtk)$" },
    float = true
})

apply_window_rule({
    match = { class = "^(xfce-polkit|mate-polkit|polkit-mate-authentication-agent-1)$", title = "^(Authentication required|Authentication Required)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.35) (monitor_h*0.35)"
})

apply_window_rule({
    match = { class = "(codium|codium-url-handler|VSCodium)", title = "negative:(.*codium.*|.*VSCodium.*)" },
    float = true
})

apply_window_rule({
    match = { class = "^(com.heroicgameslauncher.hgl)$", title = "negative:(Heroic Games Launcher)" },
    float = true
})

apply_window_rule({
    match = { class = "^([Ss]team)$", title = "negative:^([Ss]team)$" },
    float = true
})

-- Centered Modals
apply_window_rule({
    match = { title = "^(SDDM Background)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.16) (monitor_h*0.12)"
})

apply_window_rule({
    match = { class = "^(yad)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.2) (monitor_h*0.2)"
})

apply_window_rule({
    match = { class = "^(hyprland-donate-screen)$" },
    float = true,
    center = true
})

apply_window_rule({
    match = { class = "^(nm-applet)$", title = "^(Wi-Fi Network Authentication Required)$" },
    center = true
})


-- Idle Inhibit
apply_window_rule({
    match = { fullscreen = true },
    idle_inhibit = "fullscreen"
})

apply_window_rule({
    match = { fullscreen = 1 },
    idle_inhibit = "fullscreen"
})

apply_window_rule({
    match = { class = ".*" },
    idle_inhibit = "fullscreen"
})

-- Opacities
apply_window_rule({
    match = { class = "^(gedit|org.gnome.TextEditor|mousepad)$" },
    opacity = "1.0 1.0"
})

apply_window_rule({
    match = { class = "^(deluge|seahorse)$" },
    opacity = "1.0 1.0"
})


-- Focus Rules
apply_window_rule({
    match = { class = "^(jetbrains-.*)$" },
    no_initial_focus = true
})

apply_window_rule({
    match = { title = "^(wind.*)$" },
    no_initial_focus = true
})


-- CachyOS & System Apps (Safer 2-condition match)
apply_window_rule({
    match = { class = "^(org.cachyos.KernelManager)$", title = "^(CachyOS Kernel Manager)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.6)"
})

apply_window_rule({
    match = { class = "^(mainline-gtk)$", title = "^(Mainline Kernels)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.6)"
})

apply_window_rule({
    match = { class = "^(org.kde.kwalletmanager)$", title = "^(Wallet Manager)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.6)"
})

apply_window_rule({
    match = { class = "^(nvidia-settings)$", title = "^(NVIDIA Settings)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.6)"
})

apply_window_rule({
    match = { class = "^(org.cachyos.cachyos-pi)$", title = "^(CachyOS Package Installer)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.6)"
})

apply_window_rule({
    match = { class = "^(com.shellyorg.shelly)$", title = "^(Shelly)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.6)"
})

apply_window_rule({
    match = { class = "^(CachyOSHello)$", title = "^(CachyOS Hello)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.6)"
})

apply_window_rule({
    match = { class = "^(octopi-cachecleaner)$", title = "^(Cache Cleaner - Octopi)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.6)"
})

apply_window_rule({
    match = { class = "^(octopi)$", title = "^(Octopi)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.6)"
})

apply_window_rule({
    match = { class = "^(octopi-repoeditor)$", title = "^(Repository Editor - Octopi)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.6)"
})

apply_window_rule({
    match = { class = "^(Bitwarden)$", title = "^(Bitwarden)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.6)"
})

apply_window_rule({
    match = { class = "^(hyprpwcenter)$", title = "^(Pipewire Control Center)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.6)"
})

apply_window_rule({
    match = { class = "^(garuda-assistant)$", title = "^(Garuda Assistant)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.6)"
})

apply_window_rule({
    match = { class = "^(com.github.hyprmod)$", title = "^(HyprMod)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.6)"
})

apply_window_rule({
    match = { class = "^(com.github.wwmm.easyeffects)$", title = "^(Easy Effects)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.6)"
})

-- Leftover Generic Apps
apply_window_rule({
    match = { class = "([Tt]hunar)", title = "negative:(.*[Tt]hunar.*)" },
    float = true,
    center = true
})

apply_window_rule({
    match = { class = "(org.gnome.Calculator|qalculate-gtk)" },
    float = true,
    center = true,
    size = "(monitor_w*0.55) (monitor_h*0.45)"
})

apply_window_rule({
    match = { class = "^(io.github.amit9838.mousam)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.7) (monitor_h*0.75)"
})

apply_window_rule({
    match = { class = "^([Ff]erdium)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.6) (monitor_h*0.7)"
})

apply_window_rule({
    match = { class = "^(nz\\.co\\.mega\\.megasync)$" },
    float = true,
    center = true,
    size = "(monitor_w*0.1) (monitor_h*0.2)"
})

apply_window_rule({
    match = { class = "kitty-dropterm" },
    float = true
})

-- Oracle maps a temporary Java frame before its main editor. Keep it
-- out of the scrolling columns without matching any connection dialogs.
hl.window_rule({
    name = "oracle-sql-startup",
    match = { initial_class = "^oracle-ide-osgi-boot-OracleIdeLauncher$", initial_title = "^SQL Developer$" },
    float = true,
    center = true,
    workspace = "+0 silent",
    no_initial_focus = true,
    no_focus = true,
    focus_on_activate = false,
    suppress_event = "maximize activate activatefocus"
})

-- The editor clears WM_CLASS. +0 selects the current regular workspace
-- even when a special workspace is displayed over it.
hl.window_rule({
    name = "oracle-sql-developer",
    match = { initial_title = "^Oracle SQL Developer$" },
    workspace = "+0",
    suppress_event = "maximize activate activatefocus",
    focus_on_activate = false,
    no_blur = true,
    opacity = "1.0 override 1.0 override"
})
