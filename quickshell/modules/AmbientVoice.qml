import QtQuick
import QtMultimedia

Item {
    id: voice
    property real gain: 0
    readonly property bool audible: player.playbackState === MediaPlayer.PlayingState
    signal failed()
    function start(url) {
        player.source = url
        player.play()
    }
    MediaPlayer {
        id: player
        loops: MediaPlayer.Infinite
        audioOutput: AudioOutput {
            volume: voice.gain
            Behavior on volume { NumberAnimation { duration: 140 } }
        }
        onErrorOccurred: voice.failed()
    }
}
