import QtQuick
import QtQuick.Shapes

// Bespoke 18x18 GPU-vector icons for the Control Center header shortcut pill.
// Uses Shape.CurveRenderer + exact Rectangle primitives so every icon stays
// razor-sharp at any DPR, scale, or rotation with zero font blur.
Item {
    id: icon

    required property string name
    property color ink: "#f5f5f7"
    property real progress: 0 // 0 = rest, 1 = hovered
    property bool active: false

    implicitWidth: 18
    implicitHeight: 18
    width: 18
    height: 18

    readonly property real stroke: 1.55
    readonly property real p: Math.max(0, Math.min(1, icon.progress))
    readonly property real pulse: icon.active ? 1 : 0

    Loader {
        anchors.fill: parent
        sourceComponent: {
            switch (icon.name) {
                case "more": return drawMore;
                case "lyrics": return drawLyrics;
                case "notes": return drawNotes;
                case "palette": return drawPalette;
                case "wallsort": return drawWallsort;
                case "taskmanager": return drawTaskmanager;
                case "settings": return drawSettings;
                case "lock": return drawLock;
                case "power": return drawPower;
                default: return null;
            }
        }
    }

    // 1. MORE — 3 dots that ripple symmetrically into staggered capsule bars
    Component {
        id: drawMore
        Item {
            anchors.fill: parent
            Rectangle {
                height: 3.0 + 2.0 * icon.p
                width: 3.0
                x: 2.0 - 0.4 * icon.p
                y: 9.0 - height / 2 - 0.5 * icon.p
                radius: 1.5
                color: icon.ink
            }
            Rectangle {
                height: 3.0 + 4.4 * icon.p
                width: 3.0
                x: 7.5
                y: 9.0 - height / 2 - 0.3 * icon.p
                radius: 1.5
                color: icon.ink
            }
            Rectangle {
                height: 3.0 + 2.8 * icon.p
                width: 3.0
                x: 13.0 + 0.4 * icon.p
                y: 9.0 - height / 2 + 0.2 * icon.p
                radius: 1.5
                color: icon.ink
            }
        }
    }

    // 2. LYRICS — clean lyric bars + floating eighth note with open breathing room
    Component {
        id: drawLyrics
        Item {
            anchors.fill: parent
            Rectangle {
                x: 1.8
                y: 4.5
                width: 5.8 + 1.1 * icon.pulse - 0.6 * icon.p
                height: 1.55
                radius: 0.78
                color: icon.ink
            }
            Rectangle {
                x: 1.8
                y: 8.4
                width: 6.8 + 1.0 * icon.p
                height: 1.55
                radius: 0.78
                color: icon.ink
            }
            Rectangle {
                x: 1.8
                y: 12.3
                width: 4.2 + 1.2 * icon.pulse + 1.2 * icon.p
                height: 1.55
                radius: 0.78
                color: icon.ink
            }
            Item {
                x: 10.6
                y: 2.4 - 1.6 * icon.p
                width: 7
                height: 13
                transformOrigin: Item.Bottom
                rotation: -12 * icon.p
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: icon.ink
                        strokeWidth: icon.stroke
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        fillColor: "transparent"
                        startX: 3.6; startY: 10.0
                        PathLine { x: 3.6; y: 1.8 }
                        PathQuad { controlX: 6.5; controlY: 2.7; x: 6.3; y: 5.4 }
                    }
                }
                Rectangle {
                    x: 0.2
                    y: 8.9
                    width: 4.2
                    height: 3.2
                    radius: 1.6
                    rotation: -18
                    color: icon.ink
                }
            }
        }
    }

    // 3. NOTES — folded-corner document that tilts & extends its ink lines
    Component {
        id: drawNotes
        Item {
            anchors.fill: parent
            rotation: -7 * icon.p
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink
                    strokeWidth: icon.stroke
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    fillColor: "transparent"
                    startX: 3.2; startY: 2.2
                    PathLine { x: 10.6; y: 2.2 }
                    PathLine { x: 14.8; y: 6.4 }
                    PathLine { x: 14.8; y: 15.8 }
                    PathLine { x: 3.2; y: 15.8 }
                    PathLine { x: 3.2; y: 2.2 }
                }
                ShapePath {
                    strokeColor: icon.ink
                    strokeWidth: 1.4
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    fillColor: "transparent"
                    startX: 10.6; startY: 2.2
                    PathLine { x: 10.6; y: 6.4 }
                    PathLine { x: 14.8; y: 6.4 }
                }
            }
            Rectangle {
                x: 5.8
                y: 8.9
                width: 4.6 + 1.8 * icon.p
                height: 1.5
                radius: 0.75
                color: icon.ink
            }
            Rectangle {
                x: 5.8
                y: 12.1
                width: 3.0 + 3.2 * icon.p
                height: 1.5
                radius: 0.75
                color: icon.ink
            }
        }
    }

    // 4. PALETTE / COLOR PICKER — sleek eyedropper pipette that dips & emits a droplet
    Component {
        id: drawPalette
        Item {
            anchors.fill: parent
            Item {
                width: parent.width
                height: parent.height
                x: -0.9 * icon.p
                y: 0.7 * icon.p
                rotation: -8 * icon.p
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: icon.ink
                        strokeWidth: icon.stroke
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        fillColor: "transparent"
                        startX: 10.5; startY: 5.0
                        PathLine { x: 4.2; y: 11.3 }
                        PathLine { x: 3.2; y: 14.6 }
                        PathLine { x: 6.5; y: 13.6 }
                        PathLine { x: 12.8; y: 7.3 }
                    }
                    ShapePath {
                        strokeColor: icon.ink
                        strokeWidth: icon.stroke
                        capStyle: ShapePath.RoundCap
                        fillColor: "transparent"
                        startX: 9.2; startY: 3.7
                        PathLine { x: 14.1; y: 8.6 }
                    }
                    ShapePath {
                        strokeColor: icon.ink
                        strokeWidth: icon.stroke
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        fillColor: icon.ink
                        startX: 11.0; startY: 5.4
                        PathLine { x: 12.9; y: 3.5 }
                        PathArc { x: 14.3; y: 4.9; radiusX: 1.05; radiusY: 1.05; useLargeArc: false; direction: PathArc.Clockwise }
                        PathLine { x: 12.4; y: 6.8 }
                    }
                }
            }
            Rectangle {
                width: 2.8 * icon.p
                height: 2.8 * icon.p
                x: 2.2 - width / 2
                y: 15.0 - height / 2 + 0.8 * icon.p
                radius: height / 2
                opacity: icon.p
                color: icon.ink
            }
        }
    }

    // 5. WALLSORT — 3-tile bento mosaic whose right tiles shuffle heights
    Component {
        id: drawWallsort
        Item {
            anchors.fill: parent
            Rectangle {
                x: 2.0
                y: 2.2 - 0.35 * icon.p
                width: 6.0
                height: 13.6
                radius: 1.8
                color: "transparent"
                border.width: icon.stroke
                border.color: icon.ink
            }
            Rectangle {
                x: 10.0
                y: 2.2
                width: 6.0
                height: 7.0 - 2.4 * icon.p
                radius: 1.8
                color: "transparent"
                border.width: icon.stroke
                border.color: icon.ink
            }
            Rectangle {
                x: 10.0
                y: 11.2 - 2.4 * icon.p
                width: 6.0
                height: 4.6 + 2.4 * icon.p
                radius: 1.8
                color: icon.ink
                opacity: 0.90 + 0.10 * icon.p
            }
        }
    }

    // 6. TASKMANAGER — 3 dynamic pulse bars that invert heights on hover
    Component {
        id: drawTaskmanager
        Item {
            anchors.fill: parent
            readonly property real base: 15.6
            Rectangle {
                x: 2.7
                width: 2.6
                height: 5.8 + 6.2 * icon.p
                y: parent.base - height
                radius: 1.3
                color: icon.ink
            }
            Rectangle {
                x: 7.7
                width: 2.6
                height: 12.6 - 6.0 * icon.p
                y: parent.base - height
                radius: 1.3
                color: icon.ink
            }
            Rectangle {
                x: 12.7
                width: 2.6
                height: 8.8 + 4.4 * icon.p
                y: parent.base - height
                radius: 1.3
                color: icon.ink
            }
        }
    }

    // 7. SETTINGS — symmetrical 6-tooth gear with open center hub ring
    Component {
        id: drawSettings
        Item {
            anchors.fill: parent
            rotation: 60 * icon.p
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink
                    strokeWidth: icon.stroke
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    fillColor: "transparent"
                    PathSvg {
                        path: "M 7.8 2.2 L 10.2 2.2 L 10.6 4.1 A 5.2 5.2 0 0 1 12.1 5.0 L 13.9 4.4 L 15.1 6.5 L 13.7 7.8 A 5.2 5.2 0 0 1 13.7 10.2 L 15.1 11.5 L 13.9 13.6 L 12.1 13.0 A 5.2 5.2 0 0 1 10.6 13.9 L 10.2 15.8 L 7.8 15.8 L 7.4 13.9 A 5.2 5.2 0 0 1 5.9 13.0 L 4.1 13.6 L 2.9 11.5 L 4.3 10.2 A 5.2 5.2 0 0 1 4.3 7.8 L 2.9 6.5 L 4.1 4.4 L 5.9 5.0 A 5.2 5.2 0 0 1 7.4 4.1 Z"
                    }
                }
            }
            Rectangle {
                anchors.centerIn: parent
                width: 5.4 + 0.5 * icon.p
                height: width
                radius: width / 2
                color: "transparent"
                border.width: icon.stroke
                border.color: icon.ink
            }
        }
    }

    // 8. LOCK — padlock whose shackle sits open at rest and snaps shut on hover
    Component {
        id: drawLock
        Item {
            anchors.fill: parent
            Shape {
                width: parent.width
                height: parent.height
                y: -1.4 * (1 - icon.p)
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink
                    strokeWidth: icon.stroke
                    capStyle: ShapePath.RoundCap
                    fillColor: "transparent"
                    startX: 6.0; startY: 8.4
                    PathLine { x: 6.0; y: 5.8 }
                    PathArc { x: 12.0; y: 5.8; radiusX: 3.0; radiusY: 3.0; useLargeArc: false; direction: PathArc.Clockwise }
                    PathLine { x: 12.0; y: 8.4 }
                }
            }
            Rectangle {
                x: 3.2
                y: 8.0
                width: 11.6
                height: 8.0
                radius: 2.2
                color: "transparent"
                border.width: icon.stroke
                border.color: icon.ink
            }
            Rectangle {
                x: 7.9
                y: 10.5 + 0.25 * icon.p
                width: 2.2
                height: 3.0 - 0.3 * icon.p
                radius: 1.1
                color: icon.ink
            }
        }
    }

    // 9. POWER — signature MainDash power ring that closes to 360° on hover
    Component {
        id: drawPower
        Item {
            anchors.fill: parent
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink
                    strokeWidth: 1.6
                    capStyle: ShapePath.RoundCap
                    fillColor: "transparent"
                    PathAngleArc {
                        centerX: 9.0
                        centerY: 9.8
                        radiusX: 5.8
                        radiusY: 5.8
                        startAngle: -50 - 40 * icon.p
                        sweepAngle: 280 + 80 * icon.p
                    }
                }
            }
            Rectangle {
                x: 8.2
                y: 1.8 + 4.3 * icon.p
                width: 1.6
                height: 7.3 - 2.6 * icon.p
                radius: 0.8
                color: icon.ink
            }
        }
    }
}
