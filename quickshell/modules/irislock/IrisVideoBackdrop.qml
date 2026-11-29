import QtQuick
import QtMultimedia

Video {
    required property url videoSource
    property bool fitContain: false

    source: videoSource
    fillMode: fitContain ? VideoOutput.PreserveAspectFit : VideoOutput.PreserveAspectCrop
    loops: MediaPlayer.Infinite
    muted: true
    autoPlay: true
}
