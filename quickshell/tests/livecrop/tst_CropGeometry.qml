import QtQuick
import QtTest
import "../../modules/CropGeometry.js" as Geometry

TestCase {
    name: "CropGeometry"
    readonly property var outputs: [{
        id: 1, x: -960, y: 0, width: 1920, height: 1080, scale: 2,
        activeWorkspace: { id: 4 }, specialWorkspace: { name: "" }
    }]
    function window(overrides) {
        return Object.assign({
            mapped: true, monitor: 1, workspace: { id: 4 }, address: "0xABC",
            at: [-900, 30], size: [800, 500], focusHistoryID: 0
        }, overrides)
    }

    function test_logicalCoordinates() {
        const c = Geometry.select([-700, 80, 400, 100], [window()], outputs)
        compare(c.address, "abc")
        compare([c.x, c.y, c.w, c.h], [0.25, 0.1, 0.5, 0.2])
    }

    function test_clampToWindow() {
        const c = Geometry.select([-930, 15, 180, 80], [window()], outputs)
        compare([c.x, c.y, c.width, c.height], [0, 0, 150, 65])
    }

    function test_orderAndVisibility() {
        const wins = [window(), window({ floating: true, address: "0xdef", focusHistoryID: 1 }),
                      window({ hidden: true, floating: true }), window({ workspace: {id: 7}, floating: true })]
        compare(Geometry.select([-800, 90, 80, 60], wins, outputs).address, "def")
        verify(!Geometry.intersects(window({ at: [-1760, 30] }), outputs))
        verify(Geometry.intersects(window({ pinned: true, workspace: {id: 8} }), outputs))
    }

    function test_badSelection() {
        for (const box of [[], [NaN, 80, 50, 50], [-400, 60, 2, 5], [100, 30, 100, 50]])
            compare(Geometry.select(box, [window()], outputs), null)
    }
}
