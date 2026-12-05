pragma Singleton
import QtQuick
import qs
import "../.."

QtObject {
    readonly property color text: Theme.text
    readonly property color subtext: Theme.subtext
    readonly property color onMedia: "#ffffff"
    readonly property color onMediaSecondary: Qt.alpha(onMedia, 0.72)
    readonly property color onMediaFill: Qt.alpha(onMedia, 0.2)
    readonly property color veilStrong: "#9e111216"
    readonly property real density: WidgetStore.s(1)
    readonly property int typeBody: Math.max(1, WidgetStore.si(14))
    readonly property real radiusTile: WidgetStore.s(16)
    readonly property string visualizerStyle: "capsules"
    readonly property int visualizerBars: 5
    readonly property bool motionEnabled: true
    readonly property int feedbackDuration: 100
    readonly property int feedbackEasing: Easing.OutCubic
    readonly property var prismStops: [Qt.color("#ff6487"), Qt.color("#ffad65"), Qt.color("#ffdf81"), Qt.color("#70dfbd"), Qt.color("#80c4ff"), Qt.color("#aa9aff"), Qt.color("#ee93dc")]

    function capsule(side: real): real { return side / 2; }
    function tileRadius(side: real): int { return Math.round(side * 0.2); }
    function tintFill(color: color): color { return Qt.alpha(color, 0.13); }
    function pressScale(scale: real): real { return scale; }
    function weight(base: int): int { return base; }
    function duration(ms: int): int { return ms; }
    function soundDeviceGlyph(device: var, input: bool): string {
        const name = String(device?.description ?? device?.name ?? "").toLowerCase();
        if (input)
            return "mic";
        return name.includes("headphone") || name.includes("headset") || name.includes("buds") ? "headphones" : "speaker";
    }
}
