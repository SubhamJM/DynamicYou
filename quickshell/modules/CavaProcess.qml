import QtQuick
import Quickshell
import Quickshell.Io

// Luxury smoothed Cava audio visualizer process with Sekai-Pop asymmetric DSP filter
Item {
    id: root
    
    property bool active: false
    property bool wings: false
    property string inputSource: ""
    readonly property bool metering: inputSource !== ""
    readonly property bool running: cavaProc.running
    property real response: 0
    readonly property real attack: metering ? 0.72 : wings ? 0.28 + 0.72 * response : 0.48
    readonly property real release: metering ? 0.30 : wings ? 0.08 + 0.92 * response * response : 0.14
    property int bars: 5
    property var points: []
    property var peaks: []
    property real normalizationCeiling: 100
    property bool audioSignalActive: false

    // Internal smoothed buffer
    property var _smoothed: []
    property var _peaks: []
    property real lastAudioTime: 0
    property bool _zeroSent: false

    Process {
        id: cavaProc
        command: [
            Qt.resolvedUrl("../scripts/cava_runner.sh").toString().replace(/^file:\/\//, "") || (Quickshell.env("HOME") + "/.config/quickshell/scripts/cava_runner.sh"),
            root.bars.toString(), root.metering ? "finder" : root.wings ? "wings" : "standard",
            root.inputSource
        ]
        running: root.active
        
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: (data) => {
                if (!root.active) return;
                var raw = data.trim();
                if (raw.length === 0) return;
                
                var fields = raw.split(";");
                var pts = [];
                var rawPeak = 0;
                var sum = 0;
                
                for (var i = 0; i < fields.length; i++) {
                    if (fields[i] === "") continue;
                    var v = parseFloat(fields[i]);
                    if (!isNaN(v)) {
                        pts.push(v);
                        rawPeak = Math.max(rawPeak, v);
                        sum += v;
                    }
                }
                
                if (pts.length >= root.bars) {
                    var now = Date.now();
                    var isSignaled = (rawPeak >= 2) || ((sum / root.bars) >= 0.35);
                    if (isSignaled) {
                        if (root.metering) signalExpiry.restart();
                        root.lastAudioTime = now;
                        root.audioSignalActive = true;
                        root._zeroSent = false;
                    } else if (now - root.lastAudioTime > 2000) {
                        root.audioSignalActive = false;
                        if (rawPeak === 0 && root._zeroSent) return;
                    }

                    var newSmooth = [];
                    var newPeaks = [];
                    var curSmooth = root._smoothed || [];
                    var curPeaks = root._peaks || [];
                    var anyNonZero = false;

                    for (var b = 0; b < root.bars; b++) {
                        var target = pts[b] || 0;
                        var prev = (curSmooth.length > b) ? curSmooth[b] : 0;
                        var s = 0;
                        if (target > prev) {
                            s = prev + (target - prev) * root.attack;
                        } else {
                            s = prev + (target - prev) * root.release;
                        }
                        if (s < 0.05) s = 0;
                        else anyNonZero = true;
                        newSmooth.push(s);

                        var prevPk = (curPeaks.length > b) ? curPeaks[b] : 0;
                        var pk = Math.max(s, prevPk * 0.94);
                        if (pk < 0.05) pk = 0;
                        else anyNonZero = true;
                        newPeaks.push(pk);
                    }

                    root._smoothed = newSmooth;
                    root._peaks = newPeaks;
                    root.points = newSmooth;
                    root.peaks = newPeaks;
                    root._zeroSent = (!anyNonZero && rawPeak === 0);
                    
                    var targetCeil = Math.max(20, rawPeak * 1.15);
                    if (targetCeil >= root.normalizationCeiling) {
                        root.normalizationCeiling = targetCeil;
                    } else {
                        root.normalizationCeiling = Math.max(20, root.normalizationCeiling * 0.99);
                    }
                }
            }
        }
    }
    
    // Suspended Pulse sources can stop delivering frames without sending zeros.
    Timer {
        id: signalExpiry
        interval: 420
        onTriggered: root.audioSignalActive = false
    }

    // Clean reset when inactive
    onActiveChanged: {
        if (!active) {
            signalExpiry.stop();
            _smoothed = [];
            _peaks = [];
            points = [];
            peaks = [];
            normalizationCeiling = 100;
            audioSignalActive = false;
            _zeroSent = false;
        }
    }
}
