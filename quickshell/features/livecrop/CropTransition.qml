import QtQuick

// A transfer has one owner. Keep the outgoing layout alive until it is transparent.
NumberAnimation {
    id: motion
    required property real motionScale
    required property var openCurve
    required property var closeCurve
    property real reveal: 1
    property string pending: ""
    readonly property bool leaving: pending !== ""
    signal exited(string action)

    target: motion
    property: "reveal"
    easing.type: Easing.BezierSpline

    function playTo(value: real, milliseconds: int): void {
        from = reveal
        to = value
        duration = Math.round(milliseconds * motionScale * Math.abs(to - from))
        easing.bezierCurve = value === 1 ? openCurve : closeCurve
        if (duration > 0) start()
        else {
            reveal = value
            completeExit()
        }
    }
    function leave(action: string, milliseconds: int): void {
        if (leaving) return
        stop()
        pending = action
        playTo(0, milliseconds)
    }
    function enter(milliseconds: int): void {
        stop()
        pending = ""
        playTo(1, milliseconds)
    }
    function reset(): void {
        stop()
        pending = ""
        reveal = 1
    }
    function completeExit(): void {
        if (!leaving) return
        const action = pending
        exited(action)
        if (pending === action) pending = ""
    }
    onFinished: completeExit()
}
