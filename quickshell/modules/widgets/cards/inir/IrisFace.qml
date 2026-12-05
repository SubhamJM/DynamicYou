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
    readonly property bool live: widget.active
    readonly property bool moving: live
    readonly property bool clear: widget.opts.material === "clear"
    property real padding: 0
    readonly property real edgePad: dp(16)
    readonly property real innerRadius: Math.max(dp(6), radius - padding)
    readonly property bool lightBackdrop: ink.r + ink.g + ink.b < 1.5
    readonly property color plateColor: widget.plateColor ?? Qt.alpha(Theme.bg, 0.74)
    readonly property real radius: dp(widget.opts.cornerRadius ?? 22)
    readonly property color fill: fillQuiet
    readonly property color fillHover: Qt.alpha(ink, 0.12)
    readonly property color signal: accent
    readonly property bool nothing: false
    readonly property color ink: widget.ink
    readonly property color inkSecondary: widget.muted
    readonly property color inkTertiary: Qt.alpha(ink, 0.56)
    readonly property color accent: widget.accent
    readonly property color danger: Theme.m3.error ?? "#ed9aa3"
    readonly property color fillActive: Qt.alpha(ink, 0.18)
    readonly property color fillQuiet: Qt.alpha(ink, 0.08)
    readonly property color hairline: Qt.alpha(ink, 0.14)
    readonly property string fontMain: "Google Sans Flex"
    readonly property string fontNumbers: fontMain
    readonly property string fontLabel: "Geist Mono"
    readonly property int figureWeight: Font.DemiBold
    readonly property real contentWidth: content.width
    default property alias faceContent: content.data
    Item {
        id: content
        anchors.fill: parent
        anchors.margins: root.padding
    }

    function onFill(color: color): color {
        return color.r * 0.2126 + color.g * 0.7152 + color.b * 0.0722 > 0.54 ? "#101014" : "#ffffff";
    }
    function dp(value: real): real { return WidgetStore.s(value) }
    function px(value: real): int { return Math.max(1, WidgetStore.si(value)) }
}
