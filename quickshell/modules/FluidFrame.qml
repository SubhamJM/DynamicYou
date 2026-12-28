pragma ComponentBehavior: Bound
import QtQuick

// One clock for the island silhouette and the transition between dash and panel.
// Content changes after opening can resize the surface without replaying entry.
FrameAnimation {
    id: frame
    required property vector3d destination
    required property bool active
    required property bool directHeight
    required property int durationMs
    property bool expanded: false

    property vector3d pose
    property vector3d velocity
    property real openness: 0
    property vector3d distance
    property vector3d tangent
    property real startOpen
    property real elapsed
    property real span
    property bool ready: false
    property bool pending: false
    running: false

    function settle(): void {
        stop()
        pending = false
        velocity = Qt.vector3d(0, 0, 0)
        pose = destination
        openness = expanded ? 1 : 0
    }

    function follow(): void {
        if (!ready || !active) {
            settle()
            return
        }
        // A settings disclosure owns its height throughout its own animation.
        if (directHeight) {
            pose.y = destination.y
            velocity.y = 0
            distance.y = 0
            tangent.y = 0
        }
        if (pose.fuzzyEquals(destination, 0.001) && openness === (expanded ? 1 : 0)) {
            settle()
            return
        }
        // Coalesce the size from the route and the loaded page in one frame.
        pending = true
        if (!running) start()
    }
    Component.onCompleted: { settle(); ready = true }
    onDestinationChanged: follow()
    onActiveChanged: follow()
    onExpandedChanged: follow()
    onDirectHeightChanged: follow()

    // A bounded cubic Hermite segment preserves speed toward a moving target.
    // A direction change brakes at the current edge, never beyond it.
    function slope(delta: real, speed: real): real {
        if (delta * speed <= 0) return 0
        return Math.sign(delta) * Math.min(3 * Math.abs(delta), Math.abs(speed) * span / 1.55)
    }

    onTriggered: {
        if (pending) {
            pending = false
            startOpen = openness
            span = Math.max(0.001, durationMs / 1000)
            elapsed = 0
            distance = destination.minus(pose)
            tangent = Qt.vector3d(slope(distance.x, velocity.x), slope(distance.y, velocity.y),
                                  slope(distance.z, velocity.z))
        }
        // A synchronous page load can take longer than a frame. Exclude that
        // stall from the first step so the first visible frame stays close.
        elapsed += Math.min(elapsed === 0 ? 1 / 60 : 0.04, frameTime)
        if (elapsed >= span) {
            settle()
            return
        }
        const t = elapsed / span
        const u = t * (1.55 - 0.55 * t)
        const v = 1 - u
        const remaining = v * v * (1 + 2 * u)
        const rate = (1.55 - 1.1 * t) / span
        velocity = distance.times(6 * u * v * rate).plus(tangent.times(v * (1 - 3 * u) * rate))
        pose = destination.minus(distance.times(remaining)).plus(tangent.times(u * v * v))
        openness = expanded ? 1 - (1 - startOpen) * remaining : startOpen * remaining
    }
}
