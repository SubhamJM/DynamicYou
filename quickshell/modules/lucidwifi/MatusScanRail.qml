pragma ComponentBehavior: Bound

import QtQuick
import "../matusnip" as Matus

// 1:1 Matus SidebarDialogHost header divider doubling as MDC disjoint linear scan rail
Item {
    id: root

    property bool running: false
    property color indicatorColor: Matus.Theming.primary
    property color trackColor: Matus.Theming.secondaryContainer
    property real barHeight: 4
    property real _progress: 0

    readonly property real _seg1Left: root._edge(1267, 533, 0.2, 0.0, 0.8, 1.0)
    readonly property real _seg1Right: root._edge(1000, 567, 0.4, 0.0, 1.0, 1.0)
    readonly property real _seg2Left: root._edge(333, 850, 0.0, 0.0, 0.65, 1.0)
    readonly property real _seg2Right: root._edge(0, 750, 0.1, 0.0, 0.45, 1.0)

    function _bezier(x1, y1, x2, y2, t) {
        const cx = 3 * x1;
        const bx = 3 * (x2 - x1) - cx;
        const ax = 1 - cx - bx;
        const cy = 3 * y1;
        const by = 3 * (y2 - y1) - cy;
        const ay = 1 - cy - by;
        let s = t;
        for (let i = 0; i < 8; ++i) {
            const cur = ((ax * s + bx) * s + cx) * s - t;
            if (Math.abs(cur) < 1e-6)
                break;
            const der = (3 * ax * s + 2 * bx) * s + cx;
            if (Math.abs(der) < 1e-6)
                break;
            s -= cur / der;
        }
        return ((ay * s + by) * s + cy) * s;
    }

    function _edge(delay, duration, x1, y1, x2, y2) {
        const elapsed = root._progress * 1800;
        const local = (elapsed - delay) / duration;
        if (local <= 0)
            return 0;
        if (local >= 1)
            return 1;
        return root._bezier(x1, y1, x2, y2, local);
    }

    implicitHeight: Math.max(root.barHeight, 1)
    implicitWidth: 200

    // Idle 1px divider
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 1
        color: Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.72)
        opacity: root.running ? 0 : 1

        Behavior on opacity {
            Matus.MatusAnim {
                type: Matus.MatusAnim.FastEffects
            }
        }
    }

    // Master 0->1 loop driving the two disjoint pills
    NumberAnimation on _progress {
        running: root.running && root.visible
        from: 0
        to: 1
        duration: 1800
        loops: Animation.Infinite
        easing.type: Easing.Linear
    }

    Item {
        anchors.fill: parent
        opacity: root.running ? 1 : 0

        Behavior on opacity {
            Matus.MatusAnim {
                type: Matus.MatusAnim.DefaultEffects
            }
        }

        Rectangle {
            id: track
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: root.barHeight
            radius: height / 2
            color: root.trackColor
        }

        Rectangle {
            anchors.verticalCenter: track.verticalCenter
            height: root.barHeight
            radius: height / 2
            color: root.indicatorColor
            visible: root._seg1Right > root._seg1Left
            x: root._seg1Left * track.width
            width: Math.max(0, (root._seg1Right - root._seg1Left) * track.width)
        }

        Rectangle {
            anchors.verticalCenter: track.verticalCenter
            height: root.barHeight
            radius: height / 2
            color: root.indicatorColor
            visible: root._seg2Right > root._seg2Left
            x: root._seg2Left * track.width
            width: Math.max(0, (root._seg2Right - root._seg2Left) * track.width)
        }
    }
}
