import QtQuick

// Only the card moves. Its parent is a stationary, screen-sized input surface.
Rectangle {
    property int lensSpace: 0
    property int preferredWidth: 480
    property int preferredHeight: 320
    property int preferredX: Math.round((parent.width - width) / 2)
    property int preferredY: 72
    readonly property int minimumWidth: lensSpace ? 390 : 320
    readonly property int minimumHeight: 164 + lensSpace

    width: Math.min(parent.width, Math.max(minimumWidth, preferredWidth))
    height: Math.min(parent.height, Math.max(minimumHeight, preferredHeight + lensSpace))
    x: Math.max(0, Math.min(preferredX, parent.width - width))
    y: Math.max(0, Math.min(preferredY, parent.height - height))

    function moveTo(left: real, top: real): void {
        preferredX = Math.round(Math.max(0, Math.min(left, parent.width - width)))
        preferredY = Math.round(Math.max(0, Math.min(top, parent.height - height)))
    }
    function resizeTo(w: real, h: real): void {
        // Keep the visible corner fixed even when opening the lens pushed the card up.
        preferredX = x
        preferredY = y
        preferredWidth = Math.round(Math.min(parent.width - x, Math.max(minimumWidth, w)))
        preferredHeight = Math.round(Math.min(parent.height - y, Math.max(minimumHeight, h))) - lensSpace
    }
}
