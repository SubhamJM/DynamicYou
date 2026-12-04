-------------------
---- ANIMATIONS ---
-------------------

-- Cubic curves for window and layer fades.
-- Spatial curve for special workspaces and zoom.
hl.curve("smoothSpatial",    { type = "bezier", points = { { 0.25, 1.00 }, { 0.18, 1.00 } } })
-- 2. emphasizedDecel: Material 3 emphasized deceleration (clear, graceful window pop-ins and open animations)
hl.curve("emphasizedDecel",  { type = "bezier", points = { { 0.05, 0.70 }, { 0.10, 1.00 } } })
-- 3. emphasizedAccel: Decisive, clean acceleration curve for exits
hl.curve("emphasizedAccel",  { type = "bezier", points = { { 0.30, 0.00 }, { 0.80, 0.15 } } })
-- 4. standardEase: Soft, predictable curve for fades, borders, and general transitions
hl.curve("standardEase",     { type = "bezier", points = { { 0.20, 0.00 }, { 0.00, 1.00 } } })

-- Niri expresses damping as a ratio. Hyprland takes a coefficient:
-- damping = 2 * damping_ratio * sqrt(stiffness * mass).
hl.curve("workspaceSettle", { type = "spring", mass = 1, stiffness = 750, damping = 48.2 })
hl.curve("columnSettle",    { type = "spring", mass = 1, stiffness = 850, damping = 47.8 })

-- Global fallback
hl.animation({ leaf = "global",     enabled = true, speed = 5.0, bezier = "emphasizedDecel" })

-- A small scale change keeps text and edges steady during window open/close.
hl.animation({ leaf = "windowsIn",  enabled = true, speed = 1.85, bezier = "emphasizedDecel", style = "popin 98%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.55, bezier = "emphasizedAccel", style = "popin 99%" })
hl.animation({ leaf = "windows",     enabled = true, speed = 2.2, bezier = "emphasizedDecel" })

-- Scroll and settle into the focused column.
hl.animation({ leaf = "windowsMove", enabled = true, speed = 2.2, spring = "columnSettle" })

-- Borders
hl.animation({ leaf = "border",      enabled = true, speed = 1.2, bezier = "standardEase" })

-- Use the same release spring for entering and leaving a workspace.
hl.animation({ leaf = "workspaces",    enabled = true, speed = 2.5, spring = "workspaceSettle", style = "slidevert" })
hl.animation({ leaf = "workspacesIn",  enabled = true, speed = 2.5, spring = "workspaceSettle", style = "slidevert" })
hl.animation({ leaf = "workspacesOut", enabled = true, speed = 2.5, spring = "workspaceSettle", style = "slidevert" })

-- Special Workspace
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 2.5, bezier = "smoothSpatial", style = "slidefadevert 15%" })

-- Fades
hl.animation({ leaf = "fade",        enabled = true, speed = 3.5, bezier = "standardEase" })
hl.animation({ leaf = "fadeIn",      enabled = true, speed = 1.45, bezier = "standardEase" })
hl.animation({ leaf = "fadeOut",     enabled = true, speed = 1.25, bezier = "emphasizedAccel" })

-- Layers (Notch, Bar, Popups, Launcher)
hl.animation({ leaf = "layers",         enabled = true, speed = 4.0, bezier = "emphasizedDecel" })
hl.animation({ leaf = "layersIn",       enabled = true, speed = 3.8, bezier = "emphasizedDecel", style = "popin 90%" })
hl.animation({ leaf = "layersOut",      enabled = true, speed = 2.8, bezier = "emphasizedAccel", style = "popin 90%" })
hl.animation({ leaf = "fadeLayersIn",   enabled = true, speed = 3.0, bezier = "standardEase" })
hl.animation({ leaf = "fadeLayersOut",  enabled = true, speed = 2.6, bezier = "emphasizedAccel" })

-- Zoom factor
hl.animation({ leaf = "zoomFactor",  enabled = true, speed = 4.5, bezier = "smoothSpatial" })
