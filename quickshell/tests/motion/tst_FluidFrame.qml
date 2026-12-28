import QtQuick
import QtTest
import "../../modules" as Modules

TestCase {
    name: "FluidFrame"
    when: windowShown

    readonly property vector3d rest: Qt.vector3d(235, 36, 18)
    readonly property vector3d panel: Qt.vector3d(408, 762, 26)

    Modules.FluidFrame {
        id: frame
        active: false
        destination: Qt.vector3d(235, 36, 18)
        durationMs: 258
        directHeight: false
    }

    function init() {
        frame.active = false
        frame.directHeight = false
        frame.expanded = false
        frame.destination = rest
        frame.active = true
    }

    function test_changeDirection() {
        frame.destination = panel
        tryVerify(() => frame.pose.y > rest.y && frame.pose.y < panel.y)
        const previous = frame.pose
        const speed = frame.velocity
        frame.destination = rest
        compare(frame.pose, previous)
        compare(frame.velocity, speed)
        tryCompare(frame, "running", false)
        compare(frame.pose, rest)
        compare(frame.velocity.length(), 0)
    }

    function test_disableDuringMotion() {
        frame.destination = panel
        verify(frame.running)
        frame.active = false
        compare(frame.running, false)
        compare(frame.pose, panel)
        frame.destination = rest
        compare(frame.pose, rest)
        compare(frame.velocity.length(), 0)
    }

    function test_resizeKeepsPageVisible() {
        frame.expanded = true
        frame.destination = panel
        tryCompare(frame, "running", false)
        compare(frame.openness, 1)
        frame.destination = Qt.vector3d(408, 915, 26)
        tryVerify(() => frame.pose.y > panel.y)
        compare(frame.openness, 1)
        frame.expanded = false
        frame.destination = rest
        tryCompare(frame, "running", false)
        compare(frame.pose, rest)
        compare(frame.openness, 0)
    }

    function test_retargetWidthWhileMoving() {
        frame.destination = Qt.vector3d(305, rest.y, rest.z)
        tryVerify(() => frame.pose.x > rest.x && frame.pose.x < 305)
        const x = frame.pose.x
        frame.destination = Qt.vector3d(395, rest.y, rest.z)
        tryVerify(() => frame.pose.x > x)
        tryCompare(frame, "running", false)
        compare(frame.pose, frame.destination)
    }

    function test_measuredDisclosureHeight() {
        frame.directHeight = true
        frame.destination = panel
        compare(frame.pose.y, panel.y)
        compare(frame.pose.x, rest.x)
        compare(frame.velocity.y, 0)
        tryCompare(frame, "running", false)
        compare(frame.pose, panel)
    }
}
