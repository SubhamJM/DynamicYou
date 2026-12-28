pragma ComponentBehavior: Bound
import QtQuick

// Applied only to the clock layer. Never draws over lock or login controls.
ShaderEffect {
    id: effect
    property var source
    required property url imageUrl
    required property vector4d clockRect
    required property size frame
    property real imageScale: 1
    readonly property vector4d scene: Qt.vector4d(frame.width, frame.height, imageScale, photo.status === Image.Ready ? 1 : 0)
    readonly property vector2d pixels: Qt.vector2d(photo.implicitWidth,photo.implicitHeight)
    readonly property var photo: Image {
        visible: false
        asynchronous: true
        source: effect.imageUrl
        sourceSize.width: 720
    }
    fragmentShader: Qt.resolvedUrl("../shaders/lock_depth.frag.qsb")
}
