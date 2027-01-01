.pragma library

// Endpoints are pixel boundaries, including the far (width, height) edge.
function clamp(n, min, max) {
    return Math.max(min, Math.min(max, n))
}

function outputSize(info, w, h, dpr) {
    if (!info || !info.width || !info.height)
        return { w: Math.round(w * dpr), h: Math.round(h * dpr) }
    return (info.transform & 1) ? { w: info.height, h: info.width }
                                : { w: info.width, h: info.height }
}

function point(x, y, sx, sy, w, h) {
    return { x: clamp(x * sx, 0, w), y: clamp(y * sy, 0, h) }
}

function axis(a, b) {
    return Math.abs(b.x - a.x) >= Math.abs(b.y - a.y)
        ? { x: b.x, y: a.y } : { x: a.x, y: b.y }
}

function move(m, dx, dy, w, h) {
    const x = clamp(dx, -Math.min(m.a.x, m.b.x), w - Math.max(m.a.x, m.b.x))
    const y = clamp(dy, -Math.min(m.a.y, m.b.y), h - Math.max(m.a.y, m.b.y))
    return { a: { x: m.a.x + x, y: m.a.y + y }, b: { x: m.b.x + x, y: m.b.y + y }, line: m.line }
}

function hit(m, p, tolerance) {
    if (!m) return ""
    const a = m.a, b = m.b
    if (Math.hypot(b.x - p.x, b.y - p.y) <= tolerance) return "b"
    if (Math.hypot(a.x - p.x, a.y - p.y) <= tolerance) return "a"
    if (m.line) {
        const dx = b.x - a.x, dy = b.y - a.y
        const t = clamp(((p.x - a.x) * dx + (p.y - a.y) * dy) / (dx*dx + dy*dy || 1), 0, 1)
        return Math.hypot(p.x - a.x - t*dx, p.y - a.y - t*dy) <= tolerance ? "move" : ""
    }
    if (Math.hypot(a.x - p.x, b.y - p.y) <= tolerance) return "ab"
    if (Math.hypot(b.x - p.x, a.y - p.y) <= tolerance) return "ba"
    return (p.x - a.x) * (p.x - b.x) <= 0 && (p.y - a.y) * (p.y - b.y) <= 0 ? "move" : ""
}

function number(n) {
    return String(Math.round(n * 10) / 10)
}

function label(m, sx, sy, unit) {
    // Round physical edges only for display. Keep fractional positions for dp.
    const dx = unit === "px" ? Math.round(m.b.x) - Math.round(m.a.x) : (m.b.x - m.a.x) / sx
    const dy = unit === "px" ? Math.round(m.b.y) - Math.round(m.a.y) : (m.b.y - m.a.y) / sy
    if (m.line) return number(Math.hypot(dx, dy)) + " " + unit + "   ·   "
        + number(Math.atan2(-dy, dx) * 180 / Math.PI) + "°"
    return number(Math.abs(dx)) + " × " + number(Math.abs(dy)) + " " + unit
}
