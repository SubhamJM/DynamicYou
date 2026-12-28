pragma ComponentBehavior: Bound
import QtQuick

// Fold adjacent bins when displaying a compact version of the island spectrum.
Row {
    id: meter
    required property var audio
    required property color tint
    property int bars: 32
    property int thickness: 4
    property bool listening: true
    readonly property bool hasSound: listening && !!audio?.audioSignalActive
    spacing: 4
    Repeater {
        model: meter.bars
        Rectangle {
            required property int index
            readonly property real level: {
                if (!meter.hasSound) return 0
                const points = meter.audio.points
                const step = points.length / meter.bars
                let peak = 0
                for (let i = Math.floor(index * step); i < Math.floor((index + 1) * step); ++i)
                    peak = Math.max(peak, points[i])
                return Math.sqrt(Math.min(1, peak / Math.max(1, meter.audio.normalizationCeiling)))
            }
            anchors.verticalCenter: parent.verticalCenter
            width: meter.thickness
            height: width + Math.round((meter.height - width) * level)
            radius: width / 2
            opacity: Math.min(1, .38 + level)
            color: meter.tint
        }
    }
}
