import QtQuick

MouseArea {
    required property var floating
    property bool resize: false
    cursorShape: resize ? Qt.SizeFDiagCursor : pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
    property point grab
    onPressed: mouse => {
        grab = Qt.point(mouse.x, mouse.y)
        floating.left = floating.margins.left
        floating.top = floating.margins.top
    }
    onPositionChanged: mouse => {
        if (pressed) dragBy(mouse.x - grab.x, mouse.y - grab.y)
    }
    function dragBy(dx: real, dy: real): void {
        if (resize) {
            floating.w = Math.max(300, Math.min(floating.sw - floating.left, floating.width + dx))
            floating.h = Math.max(156, Math.min(floating.sh - floating.top, floating.height + dy))
        } else {
            floating.left = floating.margins.left + dx
            floating.top = floating.margins.top + dy
        }
    }
}
