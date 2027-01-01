import QtQuick

MouseArea {
    required property CropFrame floating
    property bool resize: false
    property point pressPoint
    property rect startBounds
    preventStealing: true
    cursorShape: resize ? Qt.SizeFDiagCursor : pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor

    onPressed: mouse => {
        pressPoint = mapToItem(floating.parent, mouse.x, mouse.y)
        startBounds = Qt.rect(floating.x, floating.y, floating.width, floating.height)
    }
    onPositionChanged: mouse => {
        if (!pressed) return
        // Derive every frame from the original press, including after clamping at an edge.
        const point = mapToItem(floating.parent, mouse.x, mouse.y)
        const dx = point.x - pressPoint.x
        const dy = point.y - pressPoint.y
        if (resize) floating.resizeTo(startBounds.width + dx, startBounds.height + dy)
        else floating.moveTo(startBounds.x + dx, startBounds.y + dy)
    }
}
