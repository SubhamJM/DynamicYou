import QtQuick
import QtTest
import "../../modules" as Modules

TestCase {
    name: "CropTransition"
    when: windowShown

    Modules.CropTransition {
        id: motion
        motionScale: 1
        openCurve: [0.22, 0.72, 0.24, 1, 1, 1]
        closeCurve: [0.32, 0, 0.24, 1, 1, 1]
        onExited: action => {
            if (action === "detach") enter(140)
            else reset()
        }
    }
    SignalSpy { id: spy; target: motion; signalName: "exited" }

    function init() {
        motion.reset()
        motion.motionScale = 1
        spy.clear()
    }
    function test_detach() {
        motion.leave("detach",100)
        compare(motion.pending, "detach")
        compare(spy.count, 0)
        tryCompare(spy, "count", 1)
        verify(!motion.leaving)
        tryCompare(motion, "reveal", 1)
        compare(spy.count, 1)
    }
    function test_clearWhileEntering() {
        motion.leave("detach", 50)
        tryCompare(spy, "count", 1)
        wait(30)
        const atClear = motion.reveal
        motion.leave("clear", 95)
        motion.leave("close", 95)
        if (atClear > 0) compare(motion.reveal, atClear)
        tryCompare(spy, "count", 2)
        compare(spy.signalArguments[1][0], "clear")
        compare(motion.reveal, 1)
    }
    function test_cancelOnLock() {
        motion.leave("dock", 60)
        motion.reset()
        wait(100)
        compare(motion.reveal, 1)
        compare(spy.count, 0)
        verify(!motion.leaving)
    }
    function test_zeroMotion() {
        motion.motionScale = 0
        motion.leave("detach", 90)
        compare(spy.count, 1)
        compare(motion.reveal, 1)
        verify(!motion.running)
    }
}
