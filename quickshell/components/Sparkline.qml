pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: plot
    property var values: []
    property real maximum: 100
    property color strokeColor: "#7aa2f7"
    property real strokeWidth: 1.8
    property bool fillArea: true
    property real fillOpacity: 0.28
    property bool showPeakDot: true
    property real peakDotSize: 4
    property int cursorIndex: -1
    property bool dashed: false
    property bool animateUpdates: false

    // Start each new point at the previous live reading. Nothing runs between samples.
    property var previous: []
    property real progress: 1
    readonly property real inset: 4
    implicitWidth: 64
    implicitHeight: 24

    function sampleAt(px) {
        if (!values.length) return -1;
        const t = (px - inset) / Math.max(1, width - 2 * inset);
        return Math.round(Math.min(1, Math.max(0, t)) * (values.length - 1));
    }

    onValuesChanged: {
        glide.stop();
        if (animateUpdates && visible && previous.length > 0 && values.length > 1)
            glide.start();
        else {
            progress = 1;
            previous = values;
        }
        curve.requestPaint();
    }
    NumberAnimation {
        id: glide
        target: plot
        property: "progress"
        from: 0
        to: 1
        duration: 300
        easing.type: Easing.OutCubic
        onFinished: plot.previous = plot.values
    }
    onProgressChanged: curve.requestPaint()
    onCursorIndexChanged: curve.requestPaint()
    onStrokeColorChanged: curve.requestPaint()
    onMaximumChanged: curve.requestPaint()
    onVisibleChanged: if (visible) curve.requestPaint()

    Canvas {
        id: curve
        anchors.fill: parent
        antialiasing: true
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            ctx.clearRect(0, 0, width, height);
            const n = plot.values.length;
            const pad = plot.inset;
            const span = width - 2 * pad;
            const h = height - 2 * pad;
            if (!n || span <= 0 || h <= 0) return;

            const ys = [];
            const step = span / Math.max(1, n - 1);
            const limit = Math.max(1, plot.maximum);
            for (let i = 0; i < n; ++i) {
                const value = plot.values[i] || 0;
                const from = plot.previous[Math.min(i, plot.previous.length - 1)] ?? value;
                const v = from + (value - from) * plot.progress;
                ys.push(pad + h * (1 - Math.max(0, Math.min(1, v / limit))));
            }

            // Limit tangents at local peaks so the curve never invents a spike.
            const slopes = [0];
            for (let i = 1; i < n - 1; ++i) {
                const a = ys[i] - ys[i - 1], b = ys[i + 1] - ys[i];
                slopes.push(a * b <= 0 ? 0 : 2 * a * b / (a + b));
            }
            slopes.push(0);
            ctx.beginPath();
            ctx.moveTo(pad, ys[0]);
            if (n === 1) ctx.lineTo(width - pad, ys[0]);
            for (let i = 1; i < n; ++i) {
                const x = pad + i * step;
                ctx.bezierCurveTo(x - 2 * step / 3, ys[i - 1] + slopes[i - 1] / 3,
                                  x - step / 3, ys[i] - slopes[i] / 3, x, ys[i]);
            }
            ctx.lineCap = "round";
            ctx.lineWidth = plot.strokeWidth;
            ctx.strokeStyle = plot.strokeColor;
            if (plot.dashed) ctx.setLineDash([3, 4]);
            ctx.stroke();
            if (plot.fillArea) {
                ctx.lineTo(width - pad, height);
                ctx.lineTo(pad, height);
                ctx.closePath();
                const wash = ctx.createLinearGradient(0, Math.min(...ys), 0, height);
                wash.addColorStop(0, Qt.alpha(plot.strokeColor, plot.fillOpacity));
                wash.addColorStop(1, Qt.alpha(plot.strokeColor, 0));
                ctx.fillStyle = wash;
                ctx.fill();
            }
            if (!plot.showPeakDot) return;
            const hovered = plot.cursorIndex >= 0 && plot.cursorIndex < n;
            const i = hovered ? plot.cursorIndex : n - 1;
            const x = n === 1 ? width - pad : pad + i * step;
            if (hovered) {
                ctx.beginPath();
                ctx.moveTo(x, 0);
                ctx.lineTo(x, height);
                ctx.strokeStyle = Qt.alpha(plot.strokeColor, 0.5);
                ctx.lineWidth = 1;
                ctx.stroke();
            }
            ctx.beginPath();
            ctx.arc(x, ys[i], hovered ? 3.5 : plot.peakDotSize / 2, 0, 2 * Math.PI);
            ctx.fillStyle = plot.strokeColor;
            ctx.fill();
        }
    }
}
