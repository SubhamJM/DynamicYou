import QtQuick
import QtTest
import "../../modules" as Modules

TestCase {
    id: suite
    name: "RulerInput"
    when: windowShown
    width: 800; height: 500
    visible: true
    property string copied
    Modules.RulerSurface {
        id: ruler
        anchors.fill: parent
        pixelWidth: 1000; pixelHeight: 625
        ink: "#ffffff"; paper: "#202124"; accent: "#bfc7d5"; accentInk: "#1e242d"
        family: "Google Sans Flex"
        onCopyRequested: value => suite.copied = value
    }
    SignalSpy { id: closeSpy; target: ruler; signalName: "dismissed" }
    function init() {
        ruler.selection = null
        ruler.pinned = []
        ruler.layoutUnits = false
        ruler.lineMode = false
        ruler.toolbarAbove = true
        ruler.forceActiveFocus()
    }
    function test_rectangle_controls() {
        mouseDrag(ruler,120,200,160,80,Qt.LeftButton)
        compare(ruler.readout, "200 × 100 px")
        keyClick(Qt.Key_C, Qt.ControlModifier)
        compare(suite.copied, "200 × 100 px")
        keyClick(Qt.Key_U)
        compare(ruler.readout, "160 × 80 dp")
        keyClick(Qt.Key_Right, Qt.ControlModifier)
        compare(ruler.readout, "161 × 80 dp")
        keyClick(Qt.Key_Left, Qt.ControlModifier)
        keyClick(Qt.Key_Space)
        compare(ruler.pinned.length,1)
        verify(!ruler.valid)
        keyClick(Qt.Key_Backspace)
        compare(ruler.readout, "160 × 80 dp")
        keyClick(Qt.Key_Tab)
        compare(ruler.toolbarAbove,false)
        keyClick(Qt.Key_Escape)
        compare(closeSpy.count,1)
    }
    function test_line() {
        keyClick(Qt.Key_L)
        mouseDrag(ruler,100,220,200,30,Qt.LeftButton,Qt.ShiftModifier)
        compare(ruler.readout,"250 px   ·   0°")
        keyClick(Qt.Key_Right,Qt.ControlModifier)
        compare(ruler.readout,"251 px   ·   0°")
        keyClick(Qt.Key_Up,Qt.ShiftModifier)
        compare(ruler.selection.a.y,265)
        keyClick(Qt.Key_Delete)
        verify(!ruler.valid)
    }
    function test_drag_resize() {
        mouseDrag(ruler,100,200,120,120,Qt.LeftButton)
        mouseDrag(ruler,100,320,-20,40,Qt.LeftButton)
        compare(ruler.readout, "175 × 200 px")
        mouseDrag(ruler,150,240,40,40,Qt.LeftButton)
        compare(ruler.readout, "175 × 200 px")
    }
}
