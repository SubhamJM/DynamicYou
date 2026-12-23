.pragma library

// Matus button sizes use the rendered height, never the label or container width.
// The face changes shape while layout and pointer bounds stay fixed.
function pressed(h) {
    return Math.min(h / 2, h <= 36 ? 4 : h <= 44 ? 6 : 8)
}

function selected(h) {
    return Math.min(h / 2, h <= 36 ? 8 : h <= 44 ? 10 : 12)
}

function radius(h, down, active) {
    return down ? pressed(h) : active ? selected(h) : h / 2
}

function state(down, hovered) {
    return down ? 0.12 : hovered ? 0.08 : 0
}
