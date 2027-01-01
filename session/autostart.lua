-- The session helper owns the shell, clipboard, idle, authentication and wallpaper startup.
local config = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
hl.env("DYNAMIC_YOU_HYPR_DIR", config .. "/@SESSION@")
hl.on("hyprland.start", function()
    hl.exec_cmd([=["${XDG_BIN_HOME:-$HOME/.local/bin}/dynamic-you" script startup.py]=])
end)
