import QtQuick
import QtTest
import "../../modules/ButtonShape.js" as ButtonShape

TestCase {
    name: "ButtonShape"

    function test_heights_data() {
        return [
            { tag: "compact", h: 26, active: 8, down: 4 },
            { tag: "action", h: 32, active: 8, down: 4 },
            { tag: "small", h: 36, active: 8, down: 4 },
            { tag: "medium", h: 40, active: 10, down: 6 },
            { tag: "large", h: 48, active: 12, down: 8 },
            { tag: "tile", h: 56, active: 12, down: 8 }
        ]
    }

    function test_heights(data) {
        compare(ButtonShape.radius(data.h, false, false), data.h / 2)
        compare(ButtonShape.radius(data.h, false, true), data.active)
        compare(ButtonShape.radius(data.h, true, false), data.down)
        compare(ButtonShape.radius(data.h, true, true), data.down)
    }

    function test_pressOverridesHover() {
        compare(ButtonShape.state(false, false), 0)
        compare(ButtonShape.state(false, true), 0.08)
        compare(ButtonShape.state(true, true), 0.12)
        compare(ButtonShape.state(true, false), 0.12)
    }
}
