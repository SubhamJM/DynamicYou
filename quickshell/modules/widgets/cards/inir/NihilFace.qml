pragma ComponentBehavior: Bound
import QtQuick
import qs
import "../.."

Item {
    id: root
    required property var widget
    readonly property bool small: widget.small
    readonly property bool large: widget.large
    readonly property bool medium: !small && !large
    readonly property bool moving: widget.active
    readonly property real contentHeight: height
    readonly property real padding: widget.inset
    readonly property real radius: dp(widget.opts.cornerRadius ?? 14)
    readonly property bool clear: widget.opts.material === "clear"
    readonly property bool darkText: foreground.r + foreground.g + foreground.b < 1.5
    readonly property color foreground: widget.ink
    readonly property color foregroundSecondary: Qt.alpha(foreground, 0.66)
    readonly property color foregroundTertiary: Qt.alpha(foreground, 0.58)
    readonly property color accent: foreground
    readonly property color accentForeground: darkText ? "#f6f6f5" : "#18191b"
    readonly property color danger: Theme.m3.error ?? "#ed9aa3"
    readonly property color fill: Qt.alpha(foreground, 0.06)

    FontMetrics {
        id: figures
        font.family: NihilStyle.titleFontFamily
        font.pixelSize: 100
        font.weight: Font.Light
    }

    function dp(value: real): real { return WidgetStore.s(value) }
    function figureSize(text: string, width: real, maximum: real): real {
        return Math.max(1, Math.min(maximum, width * 100 / Math.max(1, figures.advanceWidth(text))));
    }
}
