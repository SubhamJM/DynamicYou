pragma ComponentBehavior: Bound
import QtQuick

// Lives with the shell, independently of the island's disposable page loader.
Item {
    id: mix
    visible: false
    readonly property var tracks: [
        { name: "Rain", file: "rain", icon: "rainy" },
        { name: "Thunder", file: "storm", icon: "thunderstorm" },
        { name: "Forest birds", file: "birds", icon: "forest" },
        { name: "Café", file: "coffee-shop", icon: "local_cafe" },
        { name: "Fireplace", file: "fireplace", icon: "local_fire_department" },
        { name: "Summer night", file: "summer-night", icon: "bedtime" }
    ]
    property var layers: []
    property var levels: [45, 32, 35, 35, 40, 35]
    property bool paused: false
    property string errorMessage: ""
    property int minutes: 0
    property double deadline: 0
    property int remaining: 0
    readonly property bool playing: layers.length > 0 && !paused
    readonly property int loadedCount: {
        let total = 0
        for (let i = 0; i < voices.count; ++i)
            if (voices.itemAt(i)?.item?.audible) total++
        return total
    }

    function toggle(index) {
        errorMessage = ""
        layers = layers.includes(index) ? layers.filter(i => i !== index) : layers.concat(index)
        if (!layers.length) reset()
    }
    function setLevel(index, value) {
        const next = levels.slice()
        next[index] = Math.round(value)
        levels = next
    }
    function reset() {
        layers = []
        paused = false
        setTimer(0)
    }
    function setTimer(value) {
        minutes = value
        remaining = value * 60
        deadline = value && playing ? Date.now() + remaining * 1000 : 0
    }
    onPlayingChanged: {
        if (!minutes) return
        if (playing) deadline = Date.now() + remaining * 1000
        else if (deadline) remaining = Math.max(0, Math.ceil((deadline - Date.now()) / 1000))
    }
    Timer {
        interval: 1000
        running: mix.playing && mix.minutes > 0
        repeat: true
        onTriggered: {
            mix.remaining = Math.max(0, Math.ceil((mix.deadline - Date.now()) / 1000))
            if (!mix.remaining) {
                mix.paused = true
                mix.setTimer(0)
            }
        }
    }
    function failed(index) {
        if (!layers.includes(index)) return
        toggle(index)
        errorMessage = "Could not play " + tracks[index].name
    }
    Repeater {
        id: voices
        model: mix.tracks.length
        delegate: Loader {
            id: voice
            required property int index
            active: mix.playing && mix.layers.includes(index)
            source: "AmbientVoice.qml"
            onStatusChanged: if (status === Loader.Error) Qt.callLater(mix.failed, index)
            onLoaded: {
                item.failed.connect(() => Qt.callLater(mix.failed, voice.index))
                item.gain = Qt.binding(() => Math.pow(mix.levels[voice.index] / 100, 2)
                    / Math.sqrt(Math.max(1, mix.layers.length)))
                item.start(Qt.resolvedUrl("../../assets/ambient/" + mix.tracks[index].file + ".ogg"))
            }
        }
    }
}
