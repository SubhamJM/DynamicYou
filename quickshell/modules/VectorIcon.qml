import QtQuick
import QtQuick.Shapes

// Unified crisp GPU-vector icon library (Shape.CurveRenderer + exact primitives).
// Used across IslandIdleGlances, DeviceHub, UtilityModule quick toggles, and FileShelf
// so glyphs stay razor-sharp at any size, DPR, or animation progress with zero font blur.
Item {
    id: icon

    required property string name
    property color ink: "#f5f5f7"
    property real size: 18
    property real progress: 0 // 0 = rest, 1 = hovered / active

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    readonly property real s: size / 18.0
    readonly property real stroke: 1.55
    readonly property real p: Math.max(0, Math.min(1, progress))

    Item {
        width: 18
        height: 18
        scale: icon.s
        transformOrigin: Item.TopLeft

        Loader {
            anchors.fill: parent
            sourceComponent: {
                switch (icon.name) {
                    case "sunny": return drawSunny;
                    case "clear_night": return drawClearNight;
                    case "cloud": case "foggy": return drawCloud;
                    case "partly_cloudy_day": case "partly_cloudy_night": return drawPartlyCloudyDay;
                    case "rainy": case "weather_snowy": case "thunderstorm": return drawRainy;
                    case "cell_full": case "cell_med": case "cell_off": return drawCellFull;
                    case "lan": return drawLan;
                    case "check": case "check_circle": return drawCheck;
                    case "devices": return drawDevices;
                    case "bookmark": return drawBookmark;
                    case "speaker": return drawSpeaker;
                    case "headphones": return drawHeadphones;
                    case "smartphone": case "tablet": return drawSmartphone;
                    case "keyboard": return drawKeyboard;
                    case "mouse": return drawMouse;
                    case "monitor": case "desktop_windows": case "laptop_mac": return drawMonitor;
                    case "sports_esports": return drawSportsEsports;
                    case "usb": return drawUsb;
                    case "bolt": case "power": return drawBolt;
                    case "wifi_tethering": return drawWifiTethering;
                    case "bedtime": case "night_sight_auto": return drawBedtime;
                    case "notifications_off": case "notifications_paused": return drawNotificationsOff;
                    case "coffee": return drawCoffee;
                    case "landscape": case "live_tv": return drawLandscape;
                    case "toolbar": case "visibility_off": case "timer": case "dock_to_bottom": return drawToolbar;
                    case "inventory_2": case "move_to_inbox": case "folder_zip": case "qr_code": return drawInventory2;
                    default: return null;
                }
            }
        }

        // ---- WEATHER (IslandIdleGlances) ----
        Component {
            id: drawSunny
            Item {
                anchors.fill: parent
                rotation: 22 * icon.p
                Shape {
                    anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: icon.ink; strokeWidth: icon.stroke; fillColor: "transparent"
                        PathAngleArc { centerX: 9; centerY: 9; radiusX: 3.3; radiusY: 3.3; startAngle: 0; sweepAngle: 360 }
                    }
                    ShapePath {
                        strokeColor: icon.ink; strokeWidth: 1.45; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                        PathSvg { path: "M 9 1.9 L 9 3.4 M 9 14.6 L 9 16.1 M 1.9 9 L 3.4 9 M 14.6 9 L 16.1 9 M 4 4 L 5.1 5.1 M 12.9 12.9 L 14 14 M 14 4 L 12.9 5.1 M 5.1 12.9 L 4 14" }
                    }
                }
            }
        }

        Component {
            id: drawClearNight
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: "M 13.6 11.7 A 5.6 5.6 0 1 1 6.3 4.4 A 4.5 4.5 0 0 0 13.6 11.7 Z" }
                }
            }
        }

        Component {
            id: drawCloud
            Item {
                anchors.fill: parent
                Shape {
                    anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                        PathSvg { path: icon.name === "foggy"
                            ? "M 5.2 10.6 H 13.2 A 2.6 2.6 0 0 0 12.8 5.4 A 3.8 3.8 0 0 0 5.6 6.2 A 2.4 2.4 0 0 0 5.2 10.6 Z M 3.5 13.2 H 14.5 M 5.2 15.6 H 12.8"
                            : "M 5.2 12.6 H 13.2 A 2.7 2.7 0 0 0 12.8 7.2 A 3.9 3.9 0 0 0 5.4 8.1 A 2.4 2.4 0 0 0 5.2 12.6 Z" }
                    }
                }
            }
        }

        Component {
            id: drawPartlyCloudyDay
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: 1.35; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                    PathSvg { path: icon.name === "partly_cloudy_day"
                        ? "M 12.2 6.8 A 2.5 2.5 0 0 0 8.5 5.4 M 10.6 2.0 L 10.6 3.1 M 15.2 5.4 L 14.2 5.8 M 14.0 2.7 L 13.2 3.5"
                        : "M 14.6 7.5 A 2.9 2.9 0 0 0 10.4 3.4 A 2.4 2.4 0 0 1 13.2 6.6" }
                }
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: "M 4.6 13.6 H 11.8 A 2.3 2.3 0 0 0 11.4 9.0 A 3.4 3.4 0 0 0 5.0 9.8 A 2.1 2.1 0 0 0 4.6 13.6 Z" }
                }
            }
        }

        Component {
            id: drawRainy
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: "M 5.0 10.8 H 13.2 A 2.5 2.5 0 0 0 12.8 5.8 A 3.7 3.7 0 0 0 5.6 6.6 A 2.3 2.3 0 0 0 5.0 10.8 Z" }
                }
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: 1.45; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: icon.name === "thunderstorm"
                        ? "M 9.6 11.6 L 7.8 14.2 H 10.0 L 8.4 16.5"
                        : icon.name === "rainy"
                        ? "M 6.0 13.2 L 5.2 15.6 M 9.3 13.2 L 8.5 15.6 M 12.6 13.2 L 11.8 15.6"
                        : "M 6.0 13.8 L 6.0 15.2 M 9.0 14.2 L 9.0 15.8 M 12.0 13.8 L 12.0 15.2" }
                }
            }
        }

        // ---- NETWORK / SIGNAL (IslandIdleGlances) ----
        Component {
            id: drawCellFull
            Item {
                anchors.fill: parent
                Repeater {
                    model: 4
                    delegate: Rectangle {
                        required property int index
                        x: 2.3 + index * 3.7
                        width: 2.5
                        height: 4.0 + index * 2.9
                        y: 15.0 - height
                        radius: 1.25
                        color: icon.ink
                        opacity: icon.name === "cell_off" ? 0.25
                            : (icon.name === "cell_med" && index >= 2 ? 0.28 : 1.0)
                    }
                }
                Shape {
                    visible: icon.name === "cell_off"
                    anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: icon.ink; strokeWidth: 1.5; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                        PathSvg { path: "M 3.0 3.0 L 15.0 15.0" }
                    }
                }
            }
        }

        Component {
            id: drawLan
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: "M 7 3 H 11 V 6.6 H 7 Z M 2.5 11.4 H 6.5 V 15 H 2.5 Z M 11.5 11.4 H 15.5 V 15 H 11.5 Z M 9 6.6 V 9.2 M 4.5 11.4 V 9.2 H 13.5 V 11.4" }
                }
            }
        }

        // ---- COMMON / CHECK / DEVICES (DeviceHub & UtilityModule) ----
        Component {
            id: drawCheck
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.name === "check_circle" ? icon.ink : "transparent"; strokeWidth: icon.stroke; fillColor: "transparent"
                    PathAngleArc { centerX: 9; centerY: 9; radiusX: 6.6; radiusY: 6.6; startAngle: 0; sweepAngle: 360 }
                }
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: 1.7; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: icon.name === "check_circle" ? "M 6.0 9.2 L 8.1 11.3 L 12.2 6.8" : "M 3.8 9.4 L 7.4 13.0 L 14.4 5.4" }
                }
            }
        }

        Component {
            id: drawDevices
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: "M 3 12.2 V 4.8 A 1.4 1.4 0 0 1 4.4 3.4 H 14.2 M 1.8 14.2 H 9.6 M 11.4 7.6 H 15.6 A 1 1 0 0 1 16.6 8.6 V 14.2 A 1 1 0 0 1 15.6 15.2 H 11.4 A 1 1 0 0 1 10.4 14.2 V 8.6 A 1 1 0 0 1 11.4 7.6 Z" }
                }
            }
        }

        Component {
            id: drawBookmark
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: "M 4.6 3.0 H 13.4 V 15.4 L 9 12.3 L 4.6 15.4 Z" }
                }
            }
        }

        Component {
            id: drawSpeaker
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: "M 4.2 2.4 H 13.8 A 1 1 0 0 1 14.8 3.4 V 14.6 A 1 1 0 0 1 13.8 15.6 H 4.2 A 1 1 0 0 1 3.2 14.6 V 3.4 A 1 1 0 0 1 4.2 2.4 Z" }
                }
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: 1.45; fillColor: "transparent"
                    PathAngleArc { centerX: 9; centerY: 11.0; radiusX: 2.8; radiusY: 2.8; startAngle: 0; sweepAngle: 360 }
                    PathAngleArc { centerX: 9; centerY: 5.5; radiusX: 0.85; radiusY: 0.85; startAngle: 0; sweepAngle: 360 }
                }
            }
        }

        Component {
            id: drawHeadphones
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: "M 3.0 11.6 V 9.0 A 6 6 0 0 1 15.0 9.0 V 11.6 M 3.0 10.6 H 5.0 A 1 1 0 0 1 6.0 11.6 V 14.4 A 1 1 0 0 1 5.0 15.4 H 4.0 A 1 1 0 0 1 3.0 14.4 Z M 15.0 10.6 H 13.0 A 1 1 0 0 0 12.0 11.6 V 14.4 A 1 1 0 0 0 13.0 15.4 H 14.0 A 1 1 0 0 0 15.0 14.4 Z" }
                }
            }
        }

        Component {
            id: drawSmartphone
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: icon.name === "smartphone"
                        ? "M 5.6 2.2 H 12.4 A 1.2 1.2 0 0 1 13.6 3.4 V 14.6 A 1.2 1.2 0 0 1 12.4 15.8 H 5.6 A 1.2 1.2 0 0 1 4.4 14.6 V 3.4 A 1.2 1.2 0 0 1 5.6 2.2 Z M 8.0 13.2 H 10.0"
                        : "M 3.4 3.2 H 14.6 A 1.2 1.2 0 0 1 15.8 4.4 V 13.6 A 1.2 1.2 0 0 1 14.6 14.8 H 3.4 A 1.2 1.2 0 0 1 2.2 13.6 V 4.4 A 1.2 1.2 0 0 1 3.4 3.2 Z M 8.2 12.6 H 9.8" }
                }
            }
        }

        Component {
            id: drawKeyboard
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: "M 2.4 4.8 H 15.6 A 1.2 1.2 0 0 1 16.8 6.0 V 12.6 A 1.2 1.2 0 0 1 15.6 13.8 H 2.4 A 1.2 1.2 0 0 1 1.2 12.6 V 6.0 A 1.2 1.2 0 0 1 2.4 4.8 Z M 4.8 7.8 H 5.8 M 8.4 7.8 H 9.6 M 12.2 7.8 H 13.2 M 5.8 11.0 H 12.2" }
                }
            }
        }

        Component {
            id: drawMouse
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                    PathSvg { path: "M 9 2.2 A 4.4 4.4 0 0 1 13.4 6.6 V 11.4 A 4.4 4.4 0 0 1 4.6 11.4 V 6.6 A 4.4 4.4 0 0 1 9 2.2 Z M 9 5.4 V 8.0" }
                }
            }
        }

        Component {
            id: drawMonitor
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: icon.name === "laptop_mac"
                        ? "M 3.2 4.2 H 14.8 A 1 1 0 0 1 15.8 5.2 V 12.2 H 2.2 V 5.2 A 1 1 0 0 1 3.2 4.2 Z M 1.4 13.8 H 16.6"
                        : "M 2.2 3.2 H 15.8 A 1 1 0 0 1 16.8 4.2 V 11.8 A 1 1 0 0 1 15.8 12.8 H 2.2 A 1 1 0 0 1 1.2 11.8 V 4.2 A 1 1 0 0 1 2.2 3.2 Z M 6.4 15.2 H 11.6 M 9 12.8 V 15.2" }
                }
            }
        }

        Component {
            id: drawSportsEsports
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: "M 4.4 5.2 H 13.6 A 3.4 3.4 0 0 1 16.6 10.6 L 15.6 13.2 A 1.8 1.8 0 0 1 12.6 13.6 L 11.0 11.8 H 7.0 L 5.4 13.6 A 1.8 1.8 0 0 1 2.4 13.2 L 1.4 10.6 A 3.4 3.4 0 0 1 4.4 5.2 Z M 5.8 7.5 V 10.1 M 4.5 8.8 H 7.1 M 12.2 8.2 H 12.3 M 13.6 9.5 H 13.7" }
                }
            }
        }

        Component {
            id: drawUsb
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: "M 9 15.2 V 3.4 M 7.1 5.3 L 9 3.2 L 10.9 5.3 M 9 11.8 L 5.2 9.4 V 7.2 M 9 10.4 L 12.8 8.0 V 6.0" }
                }
            }
        }

        Component {
            id: drawBolt
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: icon.name === "bolt"
                        ? "M 10.2 2.0 L 4.4 10.0 H 8.8 L 7.8 16.0 L 13.6 8.0 H 9.2 Z"
                        : "M 6.5 2.4 V 6.2 M 11.5 2.4 V 6.2 M 4.8 6.2 H 13.2 V 8.8 A 4.2 4.2 0 0 1 9 13.0 A 4.2 4.2 0 0 1 4.8 8.8 Z M 9 13.0 V 15.8" }
                }
            }
        }

        // ---- UTILITY QUICK TOGGLES ----
        Component {
            id: drawWifiTethering
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: 1.5; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                    PathAngleArc { centerX: 9; centerY: 10.2; radiusX: 1.2; radiusY: 1.2; startAngle: 0; sweepAngle: 360 }
                    PathAngleArc { centerX: 9; centerY: 10.2; radiusX: 3.9; radiusY: 3.9; startAngle: -215; sweepAngle: 250 }
                    PathAngleArc { centerX: 9; centerY: 10.2; radiusX: 6.4; radiusY: 6.4; startAngle: -220; sweepAngle: 260 }
                }
            }
        }

        Component {
            id: drawBedtime
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: "M 13.6 11.7 A 5.6 5.6 0 1 1 6.3 4.4 A 4.5 4.5 0 0 0 13.6 11.7 Z" }
                }
                ShapePath {
                    strokeColor: icon.name === "night_sight_auto" ? icon.ink : "transparent"; strokeWidth: 1.3; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                    PathSvg { path: "M 13.8 2.5 V 5.7 M 12.2 4.1 H 15.4" }
                }
            }
        }

        Component {
            id: drawNotificationsOff
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: "M 4.4 13.0 H 13.6 L 12.4 11.0 V 8.0 A 3.4 3.4 0 0 0 5.6 8.0 V 11.0 Z M 7.6 14.8 A 1.4 1.4 0 0 0 10.4 14.8" }
                }
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: 1.5; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                    PathSvg { path: icon.name === "notifications_off" ? "M 3.0 3.0 L 15.0 15.0" : "M 7.8 8.0 H 10.4 L 7.8 10.4 H 10.4" }
                }
            }
        }

        Component {
            id: drawCoffee
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: "M 3.2 6.8 H 12.2 V 11.6 A 3.2 3.2 0 0 1 9.0 14.8 H 6.4 A 3.2 3.2 0 0 1 3.2 11.6 Z M 12.2 7.8 H 13.8 A 1.8 1.8 0 0 1 13.8 11.4 H 12.2 M 6.0 2.6 V 4.6 M 9.2 2.6 V 4.6" }
                }
            }
        }

        Component {
            id: drawLandscape
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: icon.name === "landscape"
                        ? "M 2.0 14.0 L 6.8 6.4 L 10.2 11.4 L 12.2 8.8 L 16.0 14.0 Z M 12.8 4.6 A 1.4 1.4 0 1 0 12.8 4.59"
                        : "M 2.6 5.2 H 15.4 A 1 1 0 0 1 16.4 6.2 V 14.0 A 1 1 0 0 1 15.4 15.0 H 2.6 A 1 1 0 0 1 1.6 14.0 V 6.2 A 1 1 0 0 1 2.6 5.2 Z M 6.8 2.4 L 9.0 5.2 L 11.2 2.4 M 7.8 8.2 V 12.0 L 11.2 10.1 Z" }
                }
            }
        }

        Component {
            id: drawToolbar
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: icon.name === "toolbar"
                        ? "M 2.4 4.0 H 15.6 A 1 1 0 0 1 16.6 5.0 V 13.0 A 1 1 0 0 1 15.6 14.0 H 2.4 A 1 1 0 0 1 1.4 13.0 V 5.0 A 1 1 0 0 1 2.4 4.0 Z M 1.4 7.6 H 16.6"
                        : icon.name === "dock_to_bottom"
                        ? "M 2.4 4.0 H 15.6 A 1 1 0 0 1 16.6 5.0 V 13.0 A 1 1 0 0 1 15.6 14.0 H 2.4 A 1 1 0 0 1 1.4 13.0 V 5.0 A 1 1 0 0 1 2.4 4.0 Z M 4.4 11.2 H 13.6"
                        : icon.name === "timer"
                        ? "M 7.0 2.0 H 11.0 M 9 9.8 L 11.6 7.4 M 9 15.6 A 5.4 5.4 0 1 1 9.01 15.6"
                        : "M 2.2 9.0 C 4.2 5.4 13.8 5.4 15.8 9.0 C 13.8 12.6 4.2 12.6 2.2 9.0 Z M 3.0 3.0 L 15.0 15.0" }
                }
            }
        }

        // ---- FILESHELF & ARCHIVE ----
        Component {
            id: drawInventory2
            Shape {
                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: icon.ink; strokeWidth: icon.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"
                    PathSvg { path: icon.name === "inventory_2"
                        ? "M 2.4 4.0 H 15.6 V 7.2 H 2.4 Z M 3.6 7.2 V 14.4 A 1 1 0 0 0 4.6 15.4 H 13.4 A 1 1 0 0 0 14.4 14.4 V 7.2 M 7.2 10.4 H 10.8"
                        : icon.name === "move_to_inbox"
                        ? "M 3.0 10.4 L 4.6 3.6 H 13.4 L 15.0 10.4 V 14.4 H 3.0 Z M 3.0 10.4 H 6.6 L 7.6 12.2 H 10.4 L 11.4 10.4 H 15.0 M 9.0 5.4 V 9.4 M 7.2 7.8 L 9.0 9.6 L 10.8 7.8"
                        : icon.name === "folder_zip"
                        ? "M 2.2 5.0 H 7.2 L 8.8 6.8 H 15.8 V 14.6 H 2.2 Z M 9.6 9.2 H 11.4 M 10.6 11.0 H 12.4 M 9.6 12.8 H 11.4"
                        : "M 2.4 2.4 H 7.6 V 7.6 H 2.4 Z M 10.4 2.4 H 15.6 V 7.6 H 10.4 Z M 2.4 10.4 H 7.6 V 15.6 H 2.4 Z M 10.4 10.4 H 12.6 V 12.6 H 10.4 Z M 13.4 13.4 H 15.6 V 15.6 H 13.4 Z M 13.4 10.4 H 15.6 M 10.4 13.4 H 12.6" }
                }
            }
        }
    }
}
