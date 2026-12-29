import QtQuick
import QtQuick.Shapes

// Shared 20-unit grid. Keep outlines static during hover so only the
// transform and color change, without rebuilding paths on each frame.
Item {
    id: icon
    required property string name
    property color ink: "#f5f5f7"
    property real progress: 0
    property bool active: false
    property int size: 18
    implicitWidth: size
    implicitHeight: size

    readonly property string outline: {
        switch (name) {
        case "more": return "M3 4.5Q3 3 4.5 3h2.4q1.5 0 1.5 1.5v2.4q0 1.5-1.5 1.5H4.5Q3 8.4 3 6.9Z M11.6 4.5q0-1.5 1.5-1.5h2.4Q17 3 17 4.5v2.4q0 1.5-1.5 1.5h-2.4q-1.5 0-1.5-1.5Z M3 13.1q0-1.5 1.5-1.5h2.4q1.5 0 1.5 1.5v2.4Q8.4 17 6.9 17H4.5Q3 17 3 15.5Z M12 14.3h4.6 M14.3 12v4.6"
        case "lyrics": return "M2 4.5h7 M2 8.5h5 M2 12.5h2 M12.8 13.6V3.1l4.7 1.7v3"
        case "notes": return "M16.7 11.6V5.2q0-2.7-2.7-2.7H6q-2.7 0-2.7 2.7v9.6q0 2.7 2.7 2.7h4.8z M10.8 17.5v-3.8q0-2.1 2.1-2.1h3.8 M6.8 6.5h6.4 M6.8 9.6h3.5"
        case "palette": return "M11 6 4.1 12.9l-1.6 4.6 4.6-1.6L14 9 M9.4 4.4l6.2 6.2 M11 6l3-3a2.12 2.12 0 0 1 3 3l-3 3"
        case "wallsort": return "M2.5 5h8 M2.5 10h6 M2.5 15h4 M14.3 3.5v13 M11 13.2l3.3 3.3 3.3-3.3"
        case "taskmanager": return "M2 10h3.2l2.6-6.6L11.6 17l2.9-9 1 2H18"
        case "settings": return "M2.5 6H5 M10 6h7.5 M2.5 14H10 M15 14h2.5 M10 6a2.5 2.5 0 1 1-5 0 2.5 2.5 0 1 1 5 0 M15 14a2.5 2.5 0 1 1-5 0 2.5 2.5 0 1 1 5 0"
        case "lock": return "M6.5 8V6a3.5 3.5 0 0 1 7 0v2 M6.7 8h6.6q3.2 0 3.2 3.2v3q0 3.2-3.2 3.2H6.7q-3.2 0-3.2-3.2v-3Q3.5 8 6.7 8Z M10 11.8v1.9"
        case "power": return "M10 2v7 M5.5 4.8a7 7 0 1 0 9 0"
        case "wifi_tethering": return "M4.5 15.4a7.7 7.7 0 1 1 11 0 M7 13.1a4.3 4.3 0 1 1 6 0 M10 10v7.5"
        case "bedtime": case "night_sight_auto": return "M16.9 12.2A7.3 7.3 0 1 1 7.8 3.1a6.9 6.9 0 0 0 9.1 9.1Z"
        case "landscape": return "M6.3 3h7.4q4 0 4 4v6q0 4-4 4H6.3q-4 0-4-4V7q0-4 4-4Z M2.6 13.9l3.8-4q1-1 2 0l4 4 2.1-2q.9-.9 1.8 0l1.3 1.3"
        case "live_tv": return "M5.5 3h9q3 0 3 3v6q0 3-3 3h-9q-3 0-3-3V6q0-3 3-3Z M7.6 17.8h4.8"
        case "notifications_off": return "M3 3l14 14 M8 4a5 5 0 0 1 7 4.5V11 M5.1 7.5L5 10q0 1.5-2 4h10.5 M8.5 17q1.5 1.4 3 0"
        case "notifications_paused": return "M17.5 10a7.5 7.5 0 1 1-15 0 7.5 7.5 0 1 1 15 0 M6.5 10h7"
        case "coffee": return "M2.7 8h11.6v3.6q0 5.6-5.6 5.6h-.4q-5.6 0-5.6-5.6Z M14.3 8.7h1.2a2.5 2.5 0 0 1 0 5h-1.4 M6.6 5.1q-1.2-1 0-2.8 M10.4 5.1q-1.2-1 0-2.8"
        case "wifi": return "M1.9 7a12.45 12.45 0 0 1 16.2 0 M4.8 10.1a8 8 0 0 1 10.4 0 M7.5 13a4 4 0 0 1 5 0"
        case "wifi_off": return "M2.1 2.1l15.8 15.8 M2 7q1-.9 2.5-1.5 M7.7 4.7Q13 3.4 18 7 M4.8 10.2q1.6-1.4 3.4-1.5 M12.7 9q1.5.4 2.5 1.2 M7.5 13a4 4 0 0 1 5 0"
        case "lan": return "M3 14V5q0-2 2-2h10q2 0 2 2v9h-4v3H7v-3Z M7 6v2 M10 6v2 M13 6v2"
        case "bluetooth": return "M5 5l9.6 9.1L10 18V2l4.6 3.9L5 15"
        case "bluetooth_disabled": return "M3 3l14 14 M5 15l5-5v8l4.3-3.7 M10 6.5V2l4.6 3.9-2.5 2.2"
        case "translate": return "M1.8 5h10.4 M7 2.4V5 M10.2 5Q9 11 2.6 14.1 M4 8q1.4 2.6 4.4 4.5 M9.9 17.4l4.1-9 4.1 9 M11.3 14.5h5.4"
        case "document_scanner": return "M2.5 7V5q0-2.5 2.5-2.5h2 M13 2.5h2q2.5 0 2.5 2.5v2 M17.5 13v2q0 2.5-2.5 2.5h-2 M7 17.5H5q-2.5 0-2.5-2.5v-2 M6.2 7h7.6 M6.2 10h7.6 M6.2 13h4.5"
        case "headphones": return "M2.5 12v-2a7.5 7.5 0 1 1 15 0v2 M2.5 12q0-1.5 1.5-1.5h1.3q1.3 0 1.3 1.3v4.1q0 1.3-1.3 1.3H5q-2.5 0-2.5-2.5Z M17.5 12q0-1.5-1.5-1.5h-1.3q-1.3 0-1.3 1.3v4.1q0 1.3 1.3 1.3h.3q2.5 0 2.5-2.5Z"
        case "tv": return "M4 3.5h12q2 0 2 2v7q0 2-2 2H4q-2 0-2-2v-7q0-2 2-2Z M7 17.5h6"
        case "speaker": return "M6.5 2h7Q16 2 16 4.5v11q0 2.5-2.5 2.5h-7Q4 18 4 15.5v-11Q4 2 6.5 2Z M13 12a3 3 0 1 1-6 0 3 3 0 1 1 6 0 M9.5 5.6h1"
        case "radio_button_checked": case "stop_circle": return "M5 3.5h10q3 0 3 3v7q0 3-3 3H5q-3 0-3-3v-7q0-3 3-3Z"
        case "volume_up": case "volume_down": case "volume_mute": case "volume_off":
            return "M2 7h3l5-4v14l-5-4H2Z" + (name === "volume_off" ? " M13 8l4.5 4.5 M13 12.5 17.5 8"
                : name === "volume_mute" ? "" : " M13.2 7a4.5 4.5 0 0 1 0 6" + (name === "volume_up" ? " M15.7 4.6a8 8 0 0 1 0 10.8" : ""))
        case "light_mode": return "M13.8 10a3.8 3.8 0 1 1-7.6 0 3.8 3.8 0 1 1 7.6 0 M10 1.5v1.6 M10 16.9v1.6 M1.5 10h1.6 M16.9 10h1.6 M4 4l1.2 1.2 M14.8 14.8 16 16 M4 16l1.2-1.2 M14.8 5.2 16 4"
        case "mic": return "M7 5a3 3 0 0 1 6 0v4a3 3 0 0 1-6 0Z M3.8 9a6.2 6.2 0 0 0 12.4 0 M10 15.2V18"
        case "mic_off": return "M2 2l16 16 M7 7v2a3 3 0 0 0 4.8 2.4 M7.6 3.3A3 3 0 0 1 13 5v3.5 M3.8 9a6.2 6.2 0 0 0 10.6 4.4 M16.2 9l-.3 1.8 M10 15.2V18"
        default: return ""
        }
    }

    Shape {
        anchors.centerIn: parent
        width: 20
        height: 20
        scale: icon.size / 20
        rotation: icon.progress * (icon.name === "settings" ? -6 : icon.name === "palette" ? -10 : 0)
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: icon.ink
            strokeWidth: icon.size <= 18 ? 1.65 : 1.5
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            fillColor: "transparent"
            PathSvg { path: icon.outline }
        }
        ShapePath {
            strokeWidth: -1
            fillColor: icon.ink
            PathSvg {
                path: {
                    switch (icon.name) {
                    case "wifi": case "wifi_off": return "M11.2 16a1.2 1.2 0 1 1-2.4 0 1.2 1.2 0 1 1 2.4 0"
                    case "radio_button_checked": return "M13 10a3 3 0 1 1-6 0 3 3 0 1 1 6 0"
                    case "stop_circle": return "M7.4 7.4h5.2v5.2H7.4Z"
                    case "lyrics": return "M13.5 13.7a3.2 2.8 0 1 1-6.4 0 3.2 2.8 0 1 1 6.4 0"
                    case "landscape": return "M14.6 7.5a1.45 1.45 0 1 1-2.9 0 1.45 1.45 0 1 1 2.9 0"
                    case "wifi_tethering": return "M11.7 10a1.7 1.7 0 1 1-3.4 0 1.7 1.7 0 1 1 3.4 0"
                    case "live_tv": return "M8.3 6.4v5.2q0 .55.5.25l4.3-2.6q.45-.25 0-.5L8.8 6.15q-.5-.3-.5.25Z"
                    case "night_sight_auto": case "bedtime": return "M14 2Q14.5 5.5 18 6Q14.5 6.5 14 10Q13.5 6.5 10 6Q13.5 5.5 14 2"
                    default: return ""
                    }
                }
            }
        }
    }
}
