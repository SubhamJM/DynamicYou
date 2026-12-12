local config = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
local colors = {}
local ok, result = pcall(dofile, config .. "/active-theme/hypr-colors.lua")
if ok and type(result) == "table" then
    colors = result
end

local fallbackBorder = {
    colors = { "rgba(91abc4ff)", "rgba(b3becaff)" },
    angle = 45,
}

hl.config({
    general = {
        -- Gaps and border
        -- Equal horizontal gaps keep adjacent full-width columns off-screen.
        -- Their sum stays 20, preserving the current window's edge spacing.
        gaps_in = { top = 6, right = 10, bottom = 6, left = 10 },
        gaps_out = { top = 14, right = 10, bottom = 14, left = 10 },

        border_size = 2,

        col = {
            active_border = colors.active_border or fallbackBorder,
            inactive_border = colors.inactive_border or "rgba(505761ff)",
        },
        resize_on_border = true,

        no_focus_fallback = true,
        allow_tearing = true, -- This just allows the `immediate` window rule to work
        -- snap = {
        --     enabled = true,
        --     window_gap = 4,
        --     monitor_gap = 5,
        --     respect_gaps = true
        -- }
    },
    decoration = {
        rounding_power = 2.0,
        rounding = 14,

        active_opacity = 1.00,
        inactive_opacity = 1.00,

        blur = {
            enabled = true,
            xray = false,
            special = false,
            new_optimizations = true,
            size = 20,
            passes = 4,
            brightness = 1,
            noise = 0.05,
            contrast = 0.89,
            vibrancy = 0.5,
            vibrancy_darkness = 0.5,
            popups = false,
            popups_ignorealpha = 0.6,
            input_methods = true,
            input_methods_ignorealpha = 0.8,
        },
        shadow = {
            enabled = false,
            range = 15,
            render_power = 4,
            color = "rgba(1a1a1aee)",
        },
        -- Dim
        dim_inactive = false,
        dim_strength = 0.0,
        dim_special = 0.0,
    },
    animations = {
        enabled = true,
    },
    dwindle = {
        preserve_split = true,
        smart_split = false,
        smart_resizing = false,
        -- precise_mouse_move = true,
    },
})
