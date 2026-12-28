// slurp and hyprctl both use logical desktop coordinates, including negative
// output offsets. Store fractions of the client, never screen coordinates.
function intersects(client, monitors) {
    if (!client?.mapped || client.hidden || !client.size || !client.at) return false
    return monitors.some(m => {
        if (m.disabled || m.id !== client.monitor) return false
        const special = m.specialWorkspace?.name
        if (!client.pinned && !(special && special === client.workspace?.name)
                && (client.workspace?.id == null || client.workspace.id !== m.activeWorkspace?.id)) return false
        const rotated = (m.transform & 1) !== 0
        const w = (rotated ? m.height : m.width) / (m.scale || 1)
        const h = (rotated ? m.width : m.height) / (m.scale || 1)
        return client.at[0] < m.x + w && client.at[0] + client.size[0] > m.x
            && client.at[1] < m.y + h && client.at[1] + client.size[1] > m.y
    })
}

function address(value) {
    return String(value || "").toLowerCase().replace(/^0x/, "")
}

function select(rect, clients, monitors) {
    if (rect.length !== 4 || !rect.every(Number.isFinite)) return null
    const [x, y, w, h] = rect
    const cx = x + w / 2, cy = y + h / 2
    const candidates = clients.filter(c => intersects(c, monitors)
        && cx >= c.at[0] && cx < c.at[0] + c.size[0]
        && cy >= c.at[1] && cy < c.at[1] + c.size[1])
    function rank(c) {
        if (c.workspace?.name?.startsWith("special:")) return 3
        if (c.fullscreen === 2 && c.focusHistoryID === 0) return 2
        return c.floating ? 1 : 0
    }
    const client = candidates.sort((a,b) => rank(b) - rank(a) || a.focusHistoryID - b.focusHistoryID)[0]
    if (!client) return null
    const [left, top] = client.at, [width, height] = client.size
    const l = Math.max(x - left, 0), t = Math.max(y - top, 0)
    const cw = Math.min(width, x + w - left) - l
    const ch = Math.min(height, y + h - top) - t
    if (cw < 16 || ch < 12) return null
    return { address: address(client.address), x: l / width, y: t / height,
             w: cw / width, h: ch / height, width: cw, height: ch,
             name: client.class || client.initialClass || "Window" }
}
