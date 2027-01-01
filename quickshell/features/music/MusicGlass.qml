import QtQuick
import Quickshell
import Quickshell.Io
import "../.."

// Adapter for the local iNiR modules/common/widgets/LiquidGlass.frag shader.
// Only the backdrop is sampled. Controls remain in the normal scene graph.
ShaderEffect {
    id: glass
    required property real radius
    required property url artwork
    required property bool attached
    readonly property real screenWidth: album.status === Image.Ready ? width : Screen.width
    readonly property real screenHeight: album.status === Image.Ready ? height : Screen.height
    readonly property real screenY: album.status === Image.Ready || attached ? 0 : 8
    required property color tint
    readonly property bool ready: (album.status === Image.Ready || picture.status === Image.Ready) && status !== ShaderEffect.Error
    visible: ready

    readonly property vector4d finish: Theme.finish
    readonly property vector4d box: Qt.vector4d(width, height, 1 / Screen.devicePixelRatio, 38)
    readonly property vector4d radii: Qt.vector4d(attached ? 0 : radius, attached ? 0 : radius, radius, radius)
    readonly property vector4d lens: Qt.vector4d(94, 1 - 1 / 1.52, 0.025, 0.045)
    readonly property vector4d tone: Qt.vector4d(tint.r, tint.g, tint.b, 0.40)
    readonly property vector4d rim: Qt.vector4d(1, 1, 1, 0.15)
    readonly property vector4d place: Qt.vector4d((screenWidth - width) / 2, screenY, screenWidth, screenHeight)
    readonly property vector4d back: Qt.vector4d(1, album.status === Image.Ready ? 21 : 7, behind.sourceSize.width, behind.sourceSize.height)
    readonly property vector4d read: Qt.vector4d(0.36, 1, 0, 0)
    readonly property var behind: album.status === Image.Ready ? album : picture
    fragmentShader: Qt.resolvedUrl("../../shaders/LiquidGlass.frag.qsb")

    Image {
        id: album
        visible: false
        source: glass.artwork
        sourceSize.width: 384
        asynchronous: true
        mipmap: true
    }
    FileView {
        id: wallpaper
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/active-theme/current-wallpaper.txt"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const path = wallpaper.text().trim()
            picture.source = path.startsWith("/") && !/\.(webm|mp4|mkv|mov|m4v)$/i.test(path)
                ? "file://" + encodeURI(path).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
        }
    }
    Image {
        id: picture
        visible: false
        asynchronous: true
        mipmap: true
        cache: false
        sourceSize.width: Math.max(1, Math.round(Screen.width * 0.6))
    }
}
