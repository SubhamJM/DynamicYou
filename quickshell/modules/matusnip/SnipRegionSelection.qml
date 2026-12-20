// SPDX-License-Identifier: GPL-3.0
// Adapted from Caelestia 435cc227 RegionSelection.qml. Local screen coordinates,
// bounded resize and shell palette. Dimensions appear in the top crop tools.
pragma ComponentBehavior: Bound
import QtQuick
import "."

Item {
    id: root
    required property rect rect
    required property bool empty
    required property bool resizeMode
    signal resized(real x, real y, real w, real h)
    signal resizing(bool pressed)
    readonly property real dim: Theming.surface.hslLightness > 0.5 ? 0.3 : 0.4

    readonly property int borderWidth: 1
    readonly property real handleSize: 12
    readonly property real handleLength: 24
    readonly property real handlePadding: 8
    readonly property real handleSpace: handleLength + handleSize + handlePadding * 4

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: selectionRect.top
        color: Qt.alpha("black", root.dim)
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: selectionRect.bottom
        anchors.bottom: parent.bottom
        color: Qt.alpha("black", root.dim)
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: selectionRect.left
        anchors.top: selectionRect.top
        anchors.bottom: selectionRect.bottom
        color: Qt.alpha("black", root.dim)
    }

    Rectangle {
        anchors.left: selectionRect.right
        anchors.right: parent.right
        anchors.top: selectionRect.top
        anchors.bottom: selectionRect.bottom
        color: Qt.alpha("black", root.dim)
    }

    Rectangle {
        id: selectionRect

        x: Math.round(root.rect.x)
        y: Math.round(root.rect.y)
        implicitWidth: Math.round(root.rect.width)
        implicitHeight: Math.round(root.rect.height)

        color: Qt.alpha("black", root.dim * (root.empty ? 1 : 0))
    }

    Rectangle {
        id: border

        opacity: root.empty ? 0 : 1
        color: "transparent"
        border.width: root.borderWidth
        border.color: Theming.primary

        x: selectionRect.x - root.borderWidth
        y: selectionRect.y - root.borderWidth
        implicitWidth: selectionRect.implicitWidth + root.borderWidth * 2
        implicitHeight: selectionRect.implicitHeight + root.borderWidth * 2

        Behavior on opacity {
            MatusAnim {
                type: MatusAnim.SlowEffects
            }
        }

        Behavior on border.color {
            ColorAnimation { duration: 150 }
        }

        ResizeHandle {
            anchors.horizontalCenter: parent.left
            anchors.verticalCenter: parent.verticalCenter
            cursorShape: Qt.SizeHorCursor
            innerHeight: root.handleLength
            xPoint: "start"
        }

        ResizeHandle {
            anchors.horizontalCenter: parent.left
            anchors.verticalCenter: parent.top
            cursorShape: Qt.SizeFDiagCursor
            xPoint: "start"
            yPoint: "start"
        }

        ResizeHandle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.top
            cursorShape: Qt.SizeVerCursor
            innerWidth: root.handleLength
            yPoint: "start"
        }

        ResizeHandle {
            anchors.horizontalCenter: parent.right
            anchors.verticalCenter: parent.top
            cursorShape: Qt.SizeBDiagCursor
            xPoint: "end"
            yPoint: "start"
        }

        ResizeHandle {
            anchors.horizontalCenter: parent.right
            anchors.verticalCenter: parent.verticalCenter
            cursorShape: Qt.SizeHorCursor
            innerHeight: root.handleLength
            xPoint: "end"
        }

        ResizeHandle {
            anchors.horizontalCenter: parent.right
            anchors.verticalCenter: parent.bottom
            cursorShape: Qt.SizeFDiagCursor
            xPoint: "end"
            yPoint: "end"
        }

        ResizeHandle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.bottom
            cursorShape: Qt.SizeVerCursor
            innerWidth: root.handleLength
            yPoint: "end"
        }

        ResizeHandle {
            anchors.horizontalCenter: parent.left
            anchors.verticalCenter: parent.bottom
            cursorShape: Qt.SizeBDiagCursor
            xPoint: "start"
            yPoint: "end"
        }
    }

    component ResizeHandle: MouseArea {
        property alias innerWidth: resizeInner.implicitWidth
        property alias innerHeight: resizeInner.implicitHeight
        property string xPoint
        property string yPoint
        readonly property bool fits: (xPoint && yPoint) || (xPoint ? root.rect.height : root.rect.width) >= root.handleSpace

        property point pressPos
        property rect initial
        property real startRatio
        enabled: root.resizeMode && !root.empty && fits
        preventStealing: true

        onPressed: event => {
            if (event.modifiers & Qt.ControlModifier) {
                event.accepted = false
                return
            }
            initial = root.rect
            pressPos = mapToItem(root, event.x, event.y)
            startRatio = initial.width > 0 ? initial.height / initial.width : 1
            root.resizing(true)
        }
        onReleased: root.resizing(false)
        onCanceled: root.resizing(false)
        onPositionChanged: event => {
            if (!pressed)
                return;

            const p = mapToItem(root, event.x, event.y);
            let dx = p.x - pressPos.x;
            let dy = p.y - pressPos.y;

            if (xPoint && yPoint && event.modifiers & Qt.ShiftModifier) {
                const diagX = xPoint === "start" ? -1 : 1;
                const diagY = (yPoint === "start" ? -1 : 1) * startRatio;
                const t = (dx * diagX + dy * diagY) / (diagX * diagX + diagY * diagY);
                dx = t * diagX;
                dy = t * diagY;
            }

            const left = xPoint === "start"
            const top = yPoint === "start"
            const fixedX = initial.x + (left ? initial.width : 0)
            const fixedY = initial.y + (top ? initial.height : 0)
            const limitW = left ? fixedX : root.width - fixedX
            const limitH = top ? fixedY : root.height - fixedY
            let w = initial.width + (xPoint ? (left ? -dx : dx) : 0)
            let h = initial.height + (yPoint ? (top ? -dy : dy) : 0)
            if (xPoint && yPoint && event.modifiers & Qt.ShiftModifier) {
                w = Math.min(limitW, limitH / startRatio, Math.max(8, 8 / startRatio, w))
                h = w * startRatio
            } else {
                w = Math.min(limitW, Math.max(8, w))
                h = Math.min(limitH, Math.max(8, h))
            }
            root.resized(left ? fixedX - w : fixedX, top ? fixedY - h : fixedY, w, h)
        }

        implicitWidth: resizeInner.implicitWidth + root.handlePadding * 2
        implicitHeight: resizeInner.implicitHeight + root.handlePadding * 2

        scale: root.resizeMode && !root.empty && fits ? 1 : 0

        Behavior on scale {
            MatusAnim {
                type: MatusAnim.FastSpatial
            }
        }

        Rectangle {
            id: resizeInner

            anchors.centerIn: parent
            color: Theming.primary
            radius: height / 2
            implicitWidth: root.handleSize
            implicitHeight: root.handleSize
        }
    }
}
