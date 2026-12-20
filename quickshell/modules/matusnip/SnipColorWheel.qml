// SPDX-License-Identifier: GPL-3.0
// Caelestia 435cc227 ColourPicker.qml and Scheme/colours.cpp adapted to
// Dynamic You. The original OKLCH shader uses the same gamut boundary.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import "."

Item {
    id: root
    required property color selectedColor
    required property var recentColors
    property real lightness: 0.72
    property real fraction: 0.5
    property real hue: 0
    readonly property real chroma: fraction * maxChroma(lightness, hue)
    signal colorPicked(color col)
    signal committed(color col)
    signal closed()
    implicitWidth: 680
    implicitHeight: 396

    function clamp(v) { return Math.max(0, Math.min(1, v)) }
    function linear(v) { return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
    function srgb(v) { return clamp(v < 0.0031308 ? v * 12.92 : 1.055 * Math.pow(v, 1 / 2.4) - 0.055) }

    function linearRgb(l, c, h) {
        const a = c * Math.cos(h * Math.PI / 180)
        const b = c * Math.sin(h * Math.PI / 180)
        const x = Math.pow(l + 0.3963377774 * a + 0.2158037573 * b, 3)
        const y = Math.pow(l - 0.1055613458 * a - 0.0638541728 * b, 3)
        const z = Math.pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)
        return [4.0767416621*x - 3.3077115913*y + 0.2309699292*z,
                -1.2684380046*x + 2.6097574011*y - 0.3413193965*z,
                -0.0041960863*x - 0.7034186147*y + 1.7076147010*z]
    }

    function maxChroma(l, h) {
        let lo = 0, hi = 0.4
        for (let i = 0; i < 16; ++i) {
            const mid = (lo + hi) / 2
            const rgb = linearRgb(l, mid, h)
            if (rgb.every(v => v >= 0 && v <= 1)) lo = mid
            else hi = mid
        }
        return lo
    }

    function oklch(l, c, h) {
        const rgb = linearRgb(l, c, h)
        return Qt.rgba(srgb(rgb[0]), srgb(rgb[1]), srgb(rgb[2]), 1)
    }

    function syncFromColor(col: color): void {
        const r = linear(col.r), g = linear(col.g), b = linear(col.b)
        const x = Math.cbrt(0.4122214708*r + 0.5363325363*g + 0.0514459929*b)
        const y = Math.cbrt(0.2119034982*r + 0.6806995451*g + 0.1073969566*b)
        const z = Math.cbrt(0.0883024619*r + 0.2817188376*g + 0.6299787005*b)
        lightness = clamp(0.2104542553*x + 0.793617785*y - 0.0040720468*z)
        const a = 1.9779984951*x - 2.428592205*y + 0.4505937099*z
        const bb = 0.0259040371*x + 0.7827717662*y - 0.808675766*z
        const c = Math.hypot(a, bb)
        if (c > 0.0001) hue = (Math.atan2(bb, a) * 180 / Math.PI + 360) % 360
        const limit = maxChroma(lightness, hue)
        fraction = limit > 0.0001 ? clamp(c / limit) : 0
    }

    function adjust(dx, dy, shift) {
        if (shift) fraction = clamp(fraction + dx * 0.05)
        else hue = (hue + dx * 6 + 360) % 360
        lightness = clamp(lightness - dy * 0.05)
        colorPicked(oklch(lightness, chroma, hue))
        keyCommit.restart()
    }

    Timer {
        id: keyCommit
        interval: 250
        onTriggered: root.committed(root.selectedColor)
    }
    onVisibleChanged: {
        if (visible) syncFromColor(selectedColor)
        else if (keyCommit.running) {
            keyCommit.stop()
            committed(selectedColor)
        }
    }

    MouseArea {
        id: wheel
        width: 380
        height: width
        anchors.verticalCenter: parent.verticalCenter
        readonly property real outerRadius: width / 2 - 4
        readonly property real ringWidth: 16
        readonly property real gap: 8
        readonly property real innerRadius: outerRadius - ringWidth
        readonly property real triRadius: innerRadius - gap
        readonly property real triHeight: triRadius * Math.sqrt(3)
        property bool inRing
        function rowWidth(l) { return triRadius * 1.5 * (1 - Math.abs(2*l - 1)) }
        function updatePoint(e) {
            const x = e.x - width / 2, y = height / 2 - e.y
            if (inRing) root.hue = (Math.atan2(y, x) * 180 / Math.PI + 360) % 360
            else {
                root.lightness = root.clamp(y / triHeight + 0.5)
                const w = rowWidth(root.lightness)
                if (w > 0) root.fraction = root.clamp((x + triRadius / 2) / w)
            }
            root.colorPicked(root.oklch(root.lightness, root.chroma, root.hue))
        }
        preventStealing: true
        onPressed: e => {
            inRing = Math.hypot(e.x - width / 2, e.y - height / 2) > innerRadius - gap / 2
            updatePoint(e)
        }
        onPositionChanged: e => { if (pressed) updatePoint(e) }
        onReleased: root.committed(root.selectedColor)

        ShaderEffect {
            anchors.fill: parent
            readonly property real dpr: Screen.devicePixelRatio
            readonly property vector2d size: Qt.vector2d(width * dpr, height * dpr)
            readonly property real ringWidth: wheel.ringWidth * dpr
            readonly property real gap: wheel.gap * dpr
            readonly property real hue: root.hue
            readonly property real cornerRadius: 4 * dpr
            readonly property real outerRadius: wheel.outerRadius * dpr
            readonly property real ringLightness: 0.72
            readonly property real ringChroma: 0.11
            fragmentShader: Qt.resolvedUrl("../../shaders/snip-oklch.frag.qsb")
        }
        Handle {
            x: wheel.width / 2 - wheel.triRadius / 2 + root.fraction * wheel.rowWidth(root.lightness) - width / 2
            y: wheel.height / 2 + wheel.triHeight * (0.5 - root.lightness) - height / 2
            color: root.selectedColor
            scale: wheel.pressed && !wheel.inRing ? 1.4 : 1
        }
        Handle {
            readonly property real orbit: wheel.outerRadius - wheel.ringWidth / 2
            x: wheel.width / 2 + orbit * Math.cos(root.hue * Math.PI / 180) - width / 2
            y: wheel.height / 2 - orbit * Math.sin(root.hue * Math.PI / 180) - height / 2
            color: root.oklch(0.72, 0.11, root.hue)
            scale: wheel.pressed && wheel.inRing ? 1.4 : 1
        }
    }

    component Handle: Rectangle {
        width: 16; height: 16; radius: 8
        border.width: 2
        border.color: color.hslLightness > 0.6 ? "black" : "white"
        Behavior on scale { MatusAnim { type: MatusAnim.FastSpatial } }
    }

    ColumnLayout {
        anchors.left: wheel.right
        anchors.leftMargin: 20
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        ValueRow { label: "Selected"; value: root.selectedColor.toString().toUpperCase(); large: true }
        ValueRow { label: "RGB"; value: [root.selectedColor.r, root.selectedColor.g, root.selectedColor.b].map(v => Math.round(v*255)).join(", ") }
        ValueRow {
            label: "HSL"
            value: Math.round(Math.max(0,root.selectedColor.hslHue)*360) + "°, " + Math.round(root.selectedColor.hslSaturation*100) + "%, " + Math.round(root.selectedColor.hslLightness*100) + "%"
        }
        ValueRow { label: "OKLCH"; value: root.lightness.toFixed(2) + ", " + root.chroma.toFixed(2) + ", " + Math.round(root.hue) + "°" }
        Text {
            Layout.topMargin: 6
            text: "Recent"
            color: Theming.secondaryContainerOn
            font.family: Theming.fontFamily
            font.pixelSize: 13
        }
        Row {
            spacing: 3
            Layout.preferredHeight: 32
            Repeater {
                model: root.recentColors
                delegate: Rectangle {
                    required property string modelData
                    width: 32; height: width; radius: width/2
                    color: modelData
                    border.width: Qt.colorEqual(root.selectedColor, color) ? 2 : 0
                    border.color: Theming.secondaryContainerOn
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { root.syncFromColor(parent.color); root.colorPicked(parent.color) }
                    }
                }
            }
            Text {
                visible: root.recentColors.length === 0
                text: "No recent colours"
                color: Theming.secondaryContainerOn
                opacity: 0.7
                font.pixelSize: 12
            }
        }
        Text {
            text: "← → Hue     ↑ ↓ Lightness     Shift + ← → Chroma"
            color: Theming.secondaryContainerOn
            font.pixelSize: 11
        }
    }

    component ValueRow: Rectangle {
        id: info
        required property string label
        required property string value
        property bool large: false
        readonly property color ink: large ? (root.lightness > 0.62 ? "#151419" : "#ffffff") : Theming.surfaceOn
        Layout.fillWidth: true
        implicitHeight: large ? 92 : 44
        radius: large ? 20 : 12
        color: large ? root.selectedColor : Qt.alpha(Theming.surfaceContainerHigh,1)
        Text {
            x: 14
            y: info.large ? 14 : (parent.height - height) / 2
            color: info.ink
            text: info.label
            font.family: Theming.fontFamily
            font.pixelSize: 13
            opacity: 0.8
        }
        Text {
            x: info.large ? 14 : 79
            y: info.large ? 36 : (parent.height - height) / 2
            color: info.ink
            text: info.value
            font.family: Theming.fontFamily
            font.pixelSize: info.large ? 27 : 13
            font.weight: Font.Medium
        }
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 32; height: 32; radius: 16
            color: Qt.alpha(info.ink, copyArea.containsMouse ? 0.15 : 0.06)
            Text {
                anchors.centerIn: parent
                font.family: Theming.fontFamilyIcon
                font.pixelSize: 16
                color: info.ink
                text: copied.running ? "check" : "content_copy"
            }
            Timer { id: copied; interval: 900 }
            MouseArea {
                id: copyArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { Quickshell.clipboardText = info.value; copied.restart() }
            }
        }
    }
}
