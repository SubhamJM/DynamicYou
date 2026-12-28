-- Run on the compositor thread. The workspace name carries the original
-- layout, so a shell reload can't strand the window or forget it was tiled.
return function(action, name)
    local mon = hl.get_active_monitor()
    if not mon or not mon.active_workspace then return end
    local function move(w, dest)
        hl.dispatch(hl.dsp.window.move({
            workspace = dest, window = "address:" .. w.address, follow = false
        }))
    end
    local function toggle(ws)
        hl.dispatch(hl.dsp.workspace.toggle_special(ws:sub(9)))
    end
    local function layout(ws)
        return ws and ws:match("^special:dy%-pocket%-([tf])%-%x+$")
    end
    if action == "stash" then
        local w = hl.get_active_window()
        if not w or not w.mapped or not w.workspace then return end
        if layout(w.workspace.name) then
            toggle(w.workspace.name)
            return
        end
        -- Never pull an app out of another scratchpad or split a tab group.
        if w.workspace.special or w.group or w.pinned or (w.fullscreen or 0) ~= 0 then return end
        local kind = w.floating and "f" or "t"
        move(w, "special:dy-pocket-" .. kind .. "-" .. w.stable_id)
        return
    end

    local kind = layout(name)
    if not kind then return end
    local members = {}
    for _, w in ipairs(hl.get_windows()) do
        if w.mapped and w.workspace and w.workspace.name == name then
            table.insert(members, w)
        end
    end
    if #members == 0 then return end
    if action == "release" then
        local target = tostring(mon.active_workspace.id)
        if members[1].workspace.visible then toggle(name) end
        for _, w in ipairs(members) do
            move(w, target)
            if kind == "t" and w.floating and name:sub(-#w.stable_id) == w.stable_id then
                hl.dispatch(hl.dsp.window.float({ action = "unset", window = "address:" .. w.address }))
            end
        end
    elseif action == "peek" then
        local opening = not members[1].workspace.visible
        toggle(name)
        if not opening or kind ~= "t" then return end
        -- Only size the very first opening. Respect subsequent user resizes.
        for _, w in ipairs(members) do
            if not w.floating and name:sub(-#w.stable_id) == w.stable_id then
                local selector = "address:" .. w.address
                hl.dispatch(hl.dsp.window.float({ action = "set", window = selector }))
                hl.dispatch(hl.dsp.window.resize({ window = selector, relative = false,
                    x = math.floor(mon.width / mon.scale * 0.57),
                    y = math.floor(mon.height / mon.scale * 0.68) }))
                hl.dispatch(hl.dsp.window.center({ window = selector }))
            end
        end
    end
end
