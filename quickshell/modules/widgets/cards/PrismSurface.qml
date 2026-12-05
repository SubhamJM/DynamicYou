// Adapted from iNiR Iris PrismBody and PrismCut.
import QtQuick
import qs
import ".."

Item {
    id: body
    required property var options
    required property real radius
    required property color tint
    property Item frost: null
    readonly property bool lightBackdrop: tint.hslLightness > 0.55
    readonly property bool small: options.sizeMode === "1x1"
    readonly property bool large: options.sizeMode === "2x2"
    function dp(v) { return WidgetStore.s(v) }
    function pick(s, m, l) { return dp(small ? s : large ? l : m) }
    function v4(a) { return Qt.vector4d(a[0], a[1], a[2], a[3]) }
    readonly property string form: String(options.prismCut || "Quiet").toLowerCase()
    readonly property real room: pick(12,16,20)
    readonly property real paneTop: pick(37,36,65)
    readonly property real paneBottom: height * 0.76
    readonly property real lean: pick(18,20,34)
    readonly property real tabRight: width * 0.56
    readonly property real tabRadius: radius
    readonly property real flapTop: paneTop / 3
    readonly property real flapRight: width * 0.92
    readonly property real flapRadius: radius
    readonly property real paneRadius: radius * 0.75
    readonly property point prism: Qt.point(width * 0.86, 2)
    readonly property point entry: Qt.point(-0.22 * width, height * 1.1)
    readonly property real fanAngle: -0.4
    readonly property real fanSpread: 0.28
    readonly property real lightPass: 1
    readonly property color shelf: Theme.accent
    readonly property bool white: options.prismLight !== "Spectrum"
    readonly property bool sheets: stack !== null
    readonly property bool slab: !sheets && form !== "folder"
    readonly property real slabRadius: radius
    readonly property real beamPass: form === "beam" ? 0.8 : 0
    readonly property real grainScale: Number(options.grain ?? 100)/100
    readonly property real shadow: Number(options.shadow ?? 0)/100
    readonly property var baseRect: stack?.base ?? [0,0,0,0]
    readonly property var baseStep: stack?.baseStep ?? [0,0,0,0]
    readonly property var litRect: stack?.lit ?? [0,0,0,0]
    readonly property var litStep: stack?.litStep ?? [0,0,0,0]
    readonly property var frontRect: stack?.front ?? [0,0,0,0]
    readonly property var frontStep: stack?.frontStep ?? [0,0,0,0]
    readonly property real baseShade: stack?.shade ?? 0
    readonly property var stack: {
        const W = body.width, h = body.height, H = body.paneTop, R = body.radius, L = body.lean
        const at = share => Math.round(H * share)
        const across = (small, other) => Math.round(W * (body.small ? small : other))
        const flat = y => [y, y, 0, 0]
        if (body.form === "pocket") {
            // A lit sheet with its tab on the right, behind a glass pocket with its tab on the left.
            return { lit: [0, W, H + R, R], litStep: [at(0.36), 0, across(0.62, 0.6), L],
                front: [0, W, h, R], frontStep: [at(0.3), at(0.64), across(0.44, 0.4), L],
                nameY: at(0.65), nameLit: false, factY: at(0.32), factLit: true, side: 0 }
        }
        if (body.form === "smoked") {
            // A lit card out at the top left, over a smoked pocket whose tab rises on the right.
            const top = body.pick(3, 3, 5)
            return { lit: [body.dp(4), W - body.dp(4), H + R, Math.max(0, R - body.dp(3))], litStep: flat(top),
                front: [0, W, h, R], frontStep: [at(0.82), at(0.3), across(0.56, 0.46), L],
                nameY: Math.round((top + at(0.82)) / 2), nameLit: true, factY: at(0.65), factLit: false, side: 0 }
        }
        if (body.form === "archive") {
            // Glass shoulders, a lit sheet standing up between them, a glass pocket in front.
            const side = Math.round(W * 0.11), top = body.pick(3, 3, 6), row = Math.round((top + at(0.6)) / 2)
            return { base: [0, W, h, R], baseStep: flat(at(0.34)), shade: 0.3,
                lit: [side, W - side, H + R, body.pick(12, 14, 16)], litStep: flat(top),
                front: [0, W, h, R], frontStep: [at(0.6), at(0.84), across(0.56, 0.46), L],
                nameY: row, nameLit: true, factY: row, factLit: true, side: side }
        }
        if (body.form === "board") {
            // A darker tray, a lit header inside it, a glass sheet with its tab on the left.
            const b = body.pick(5, 6, 7), r = Math.max(0, R - b), row = Math.round((b + at(0.54)) / 2)
            return { base: [0, W, h, R], baseStep: flat(0), shade: 0.5,
                lit: [b, W - b, H + R, r], litStep: flat(b),
                front: [b, W - b, h - b, r], frontStep: [at(0.54), at(0.86), across(0.56, 0.46), L],
                nameY: row, nameLit: true, factY: row, factLit: true, side: b }
        }
        return null
    }
    Item {
        id: noFrost
        visible: false
        width: 1
        height: 1
        layer.enabled: true
    }

    ShaderEffect {
        id: glass
        x: -body.room
        y: -body.room
        width: body.width + 2 * body.room
        height: body.height + 2 * body.room
        fragmentShader: Qt.resolvedUrl("shaders/PrismGlass.frag.qsb")
        // Background off means no glass at all, as on every other widget (his 11-07: the shelf's "hide every background"
        // left Prism's folders standing as smoked glass): the face's ink stands on the wallpaper with Lume's shadow.
        readonly property bool light: body.lightBackdrop
        readonly property color tint: body.tint
        readonly property vector4d frame: Qt.vector4d(body.width, body.height, body.room, body.lean)
        readonly property vector4d folder: Qt.vector4d(body.flapRight, body.tabRight, body.flapTop,
            1 / Math.max(0.5, Screen.devicePixelRatio))
        readonly property vector4d radii: Qt.vector4d(body.radius, body.tabRadius, body.flapRadius, body.paneRadius)
        readonly property vector4d pane: Qt.vector4d(0, body.paneTop, body.width, body.paneBottom)
        readonly property vector4d beam: Qt.vector4d(body.entry.x, body.entry.y, body.prism.x, body.prism.y)
        readonly property vector4d fan: Qt.vector4d(body.fanAngle, body.fanSpread, body.lightPass, body.white ? 1 : 0)
        readonly property vector4d tone: Qt.vector4d(glass.tint.r, glass.tint.g, glass.tint.b, glass.tint.a)
        readonly property vector4d shelf: Qt.vector4d(body.shelf.r, body.shelf.g, body.shelf.b, 0)
        readonly property vector4d look: Qt.vector4d(glass.light ? 1 : 0, body.frost !== null ? 1 : 0,
            (glass.light ? 0.022 : 0.04) * body.grainScale, body.shadow)
        readonly property vector4d form: Qt.vector4d(body.sheets ? 2 : body.slab ? 1 : 0, body.slabRadius, body.beamPass, body.baseShade)
        readonly property vector4d baseRect: body.v4(body.baseRect)
        readonly property vector4d baseStep: body.v4(body.baseStep)
        readonly property vector4d litRect: body.v4(body.litRect)
        readonly property vector4d litStep: body.v4(body.litStep)
        readonly property vector4d frontRect: body.v4(body.frontRect)
        readonly property vector4d frontStep: body.v4(body.frontStep)
        readonly property Item frost: body.frost ?? noFrost
        // Prism's light, the shell's one source of it ([Qt.color("#ff6487"), Qt.color("#ffad65"), Qt.color("#ffdf81"), Qt.color("#70dfbd"), Qt.color("#80c4ff"), Qt.color("#aa9aff"), Qt.color("#ee93dc")]).
        readonly property var stops: [Qt.color("#ff6487"), Qt.color("#ffad65"), Qt.color("#ffdf81"), Qt.color("#70dfbd"), Qt.color("#80c4ff"), Qt.color("#aa9aff"), Qt.color("#ee93dc")]
        readonly property vector4d s0: Qt.vector4d(stops[0].r, stops[0].g, stops[0].b, 1)
        readonly property vector4d s1: Qt.vector4d(stops[1].r, stops[1].g, stops[1].b, 1)
        readonly property vector4d s2: Qt.vector4d(stops[2].r, stops[2].g, stops[2].b, 1)
        readonly property vector4d s3: Qt.vector4d(stops[3].r, stops[3].g, stops[3].b, 1)
        readonly property vector4d s4: Qt.vector4d(stops[4].r, stops[4].g, stops[4].b, 1)
        readonly property vector4d s5: Qt.vector4d(stops[5].r, stops[5].g, stops[5].b, 1)
        readonly property vector4d s6: Qt.vector4d(stops[6].r, stops[6].g, stops[6].b, 1)
    }

}
