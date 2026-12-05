// Adapted from the iNiR NiHiL glass renderer.
import QtQuick
import qs
Item {
    id: root
    required property real effectiveRadius
    required property var options
    required property color shownTint
    readonly property real pad: shadow > 0 ? 24 : 3
    readonly property real edgeLight: 0.55
    readonly property real edgeGlow: 0.3
    readonly property real grain: Number(options.grain ?? 100) * 0.00045
    readonly property real activeGlow: 0
    readonly property real shadow: Number(options.shadow ?? 0)/100
    readonly property int material: Math.max(0, ["Smoke","Frost","Fluted","Prism"].indexOf(options.texture || "Smoke"))
    readonly property point lightPosition: Qt.point(width * 0.5,-height * 0.4)
    ShaderEffect {
        x: -root.pad
        y: -root.pad
        width: root.width + root.pad * 2
        height: root.height + root.pad * 2
        visible: root.width > 0 && root.height > 0 && root.opacity > 0
        fragmentShader: Qt.resolvedUrl("shaders/glass.frag.qsb")

        readonly property size box: Qt.size(root.width, root.height)
        readonly property point lightPosition: root.lightPosition
        readonly property real pad: root.pad
        readonly property real radius: root.effectiveRadius
        readonly property real edgeLight: root.edgeLight
        readonly property real edgeGlow: root.edgeGlow
        readonly property real grain: root.grain
        readonly property real activeGlow: root.activeGlow
        readonly property real shadow: root.shadow
        readonly property real material: root.material
        readonly property real ribWidth: 12
        readonly property color tint: root.shownTint
        readonly property color highlight: Theme.text
        readonly property color highlightTint: Theme.accent
    }
}
