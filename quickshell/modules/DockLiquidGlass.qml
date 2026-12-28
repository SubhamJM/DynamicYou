import QtQuick
import Quickshell
import "../"

// Shared iNiR lens and surface finish for the island and dock.
ShaderEffect {
    id: root

    property real radius: 20
    property real topLeftRadius: root.radius
    property real topRightRadius: root.radius
    property real bottomRightRadius: root.radius
    property real bottomLeftRadius: root.radius

    // Surface coordinates on screen so the lens bends the wallpaper directly underneath it.
    property real screenX: 0
    property real screenY: 0
    property real screenWidth: root.QsWindow?.window?.screen?.width ?? Quickshell.screens[0]?.width ?? 1920
    property real screenHeight: root.QsWindow?.window?.screen?.height ?? Quickshell.screens[0]?.height ?? 1080

    // 1:1 port of iNiR LiquidGlass.qml compositorBacked flag:
    // true = dynamic live compositor blur underneath (tint + rim only);
    // false = refract wallpaper Image through Snell-law lens.
    property bool compositorBacked: false
    property bool solid: false
    property bool finishOnly: false
    property real shoulder: 0
    readonly property vector4d finish: Qt.vector4d(Theme.finish.x, Theme.finish.y, shoulder, 0)

    // Shared mipmapped wallpaper Image owned by the host window so body and tooltip reuse one texture.
    property Image backdrop: null
    property real textureWidth: root.backdrop?.implicitWidth > 0 ? root.backdrop.implicitWidth : root.screenWidth
    property real textureHeight: root.backdrop?.implicitHeight > 0 ? root.backdrop.implicitHeight : root.screenHeight

    property bool light: false
    property color tint: Theme.m3?.surface ?? Theme.bg
    property int tintPercent: Prefs.dockGlassTint
    readonly property int autoTint: root.light ? 36 : 22
    readonly property real tintOpacity: (root.tintPercent > 0 ? root.tintPercent : root.autoTint) / 100
    property bool readable: true

    // Exact iNiR LiquidStyle.qml defaults/formulas
    property real blur: Prefs.dockGlassBlur
    property real bevel: Prefs.dockGlassBevel
    property real depth: Prefs.dockGlassDepth
    property real ior: Prefs.dockGlassIor / 100
    readonly property real strength: 1 - 1 / Math.max(1.0, root.ior)
    property real dispersion: Prefs.dockGlassDispersion / 100
    property real bulge: Prefs.dockGlassBulge / 100
    property real adapt: Prefs.dockGlassAdapt / 100
    property real rimStrength: root.compositorBacked ? 0 : Prefs.dockGlassRim / 100
    readonly property color rimBase: root.light
        ? (Theme.m3?.on_primary_fixed_variant ?? Theme.accent)
        : (Theme.m3?.primary_fixed ?? Theme.m3?.primary ?? Theme.accent)
    property color rimColor: Qt.rgba(root.rimBase.r, root.rimBase.g, root.rimBase.b, root.light ? 0.11 : 0.14)

    readonly property bool ready: !root.solid && !root.compositorBacked && root.backdrop !== null && root.backdrop.status === Image.Ready

    // Shader uniforms (1:1 match with shaders/LiquidGlass.frag)
    readonly property vector4d box: Qt.vector4d(
        root.width,
        root.height,
        1 / Math.max(0.5, root.QsWindow?.window?.devicePixelRatio ?? Screen.devicePixelRatio),
        root.bevel
    )
    readonly property vector4d radii: Qt.vector4d(
        root.topLeftRadius,
        root.topRightRadius,
        root.bottomRightRadius,
        root.bottomLeftRadius
    )
    readonly property vector4d lens: Qt.vector4d(root.depth, root.strength, root.dispersion, root.bulge)
    // Solid fallback while loading or on video wallpapers (never expose a transparent hole).
    readonly property vector4d tone: Qt.vector4d(
        root.tint.r,
        root.tint.g,
        root.tint.b,
        root.finishOnly ? 0 : root.solid ? 1 : (root.ready || root.compositorBacked) ? root.tintOpacity : Math.max(0.92, root.tintOpacity)
    )
    readonly property vector4d rim: Qt.vector4d(
        root.rimColor.r,
        root.rimColor.g,
        root.rimColor.b,
        root.solid || root.finishOnly ? 0 : root.rimColor.a * root.rimStrength
    )
    readonly property vector4d place: Qt.vector4d(root.screenX, root.screenY, root.screenWidth, root.screenHeight)
    readonly property vector4d back: Qt.vector4d(
        root.ready ? 1 : 0,
        root.blur / 3,
        root.textureWidth,
        root.textureHeight
    )
    readonly property vector4d read: Qt.vector4d(root.adapt, root.readable ? 1 : 0, root.light ? 1 : 0, Prefs.glassSaturation / 100 - 1)
    readonly property var behind: root.ready ? root.backdrop : emptyTexture

    fragmentShader: Qt.resolvedUrl("../shaders/LiquidGlass.frag.qsb?v=2")

    Item {
        id: emptyTexture
        width: 1
        height: 1
        visible: false
        layer.enabled: true
    }
}
