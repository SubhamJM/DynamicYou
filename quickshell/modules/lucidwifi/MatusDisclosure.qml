pragma ComponentBehavior: Bound

import QtQuick
import "../matusnip" as Matus

// The drawer alone drives panel geometry. A new target always starts from
// the rendered height, including a reversal while the row is still moving.
Item {
    id: disclosure

    required property bool expanded
    required property real contentHeight
    required property var panel
    readonly property real openProgress: contentHeight > 0 ? Math.min(1, height / contentHeight) : 0
    readonly property real contentY: 0
    property real contentOpacity: 0
    property bool ready: false
    property bool counted: false
    property bool settled: false
    signal settledOpen
    signal settledClosed

    height: 0
    visible: height > 0 || expanded
    clip: true

    function track(moving) {
        if (counted === moving) return;
        counted = moving;
        if (panel) panel.resizingRows += moving ? 1 : -1;
    }

    function finish() {
        if (motion.running || Math.abs(height - (expanded ? contentHeight : 0)) > 0.01) return;
        if (settled !== expanded) {
            settled = expanded;
            if (expanded) settledOpen();
            else settledClosed();
        }
        // Let Column polish propagate its final implicitHeight to the shell.
        Qt.callLater(release);
    }

    function release() {
        if (!motion.running) track(false);
    }

    function sync() {
        const target = expanded ? Math.max(0, contentHeight) : 0;
        if (motion.running && motion.to === target) return;
        motion.stop();
        if (Math.abs(height - target) < 0.01) {
            finish();
            return;
        }
        track(true);
        motion.from = height;
        motion.to = target;
        motion.duration = Matus.MatusMotion.scaledMs(target > height ? 235 : 180);
        motion.start();
    }

    Component.onCompleted: {
        height = expanded ? contentHeight : 0;
        contentOpacity = expanded ? 1 : 0;
        settled = expanded;
        ready = true;
    }
    Component.onDestruction: track(false)
    onExpandedChanged: {
        if (!ready) return;
        track(true);
        settled = !expanded;
        contentOpacity = expanded ? 1 : 0;
        Qt.callLater(sync);
    }
    onContentHeightChanged: if (ready && expanded) Qt.callLater(sync)

    Behavior on contentOpacity {
        enabled: disclosure.ready
        NumberAnimation {
            duration: Matus.MatusMotion.scaledMs(disclosure.expanded ? 165 : 105)
            easing.type: Easing.OutCubic
        }
    }
    NumberAnimation {
        id: motion
        target: disclosure
        property: "height"
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.22, 0, 0.18, 1, 1, 1]
        onFinished: disclosure.finish()
    }
}
