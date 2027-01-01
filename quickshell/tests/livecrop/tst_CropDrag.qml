import QtQuick
import QtTest
import "../../modules" as Modules

TestCase {
    id: screen
    name: "DetachedCrop"
    when: windowShown
    visible: true
    width: 960
    height: 720

    Modules.CropFrame {
        id: card
        Modules.CropHandle { anchors.fill: parent; floating: card }
        Modules.CropHandle {
            floating: card
            anchors { bottom: parent.bottom; right: parent.right }
            width: 16; height: 16
            resize: true
        }
    }
    function init() {
        card.lensSpace = 0
        card.preferredWidth = 432
        card.preferredHeight = 240
        card.moveTo(150, 100)
    }
    function test_followPointer() {
        mousePress(screen, 230, 154)
        for (const delta of [1, 5, 30, 145, 145, 146, 140, 20, -50, 0]) {
            mouseMove(screen, 230 + delta, 154 + delta)
            compare([card.x, card.y], [150 + delta, 100 + delta])
        }
        mouseRelease(screen, 230, 154)
    }
    function test_edges() {
        mousePress(screen, 230, 154)
        mouseMove(screen, 955, 715)
        compare([card.x,card.y], [528,480])
        mouseMove(screen, 2, 2)
        compare([card.x,card.y], [0,0])
        mouseMove(screen, 230, 154)
        compare([card.x,card.y], [150,100])
        mouseRelease(screen, 230, 154)
    }
    function test_resizeLens() {
        card.moveTo(460, 450)
        card.lensSpace = 326
        compare([card.x,card.y], [460,154])
        mousePress(screen, 884, 712)
        mouseMove(screen, 850, 671)
        compare([card.width,card.height], [398,525])
        mouseMove(screen, 760, 500)
        compare([card.width,card.height], [390,490])
        mouseMove(screen, 955, 717)
        compare([card.width,card.height], [500,566])
        mouseRelease(screen, 955, 717)
        compare([card.x, card.y], [460,154])
        card.lensSpace = 0
        compare(card.height, 240)
    }
}
