pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import "RulerMath.js" as Measure

Item {
    id: surface
    required property int pixelWidth
    required property int pixelHeight
    required property color paper
    required property color ink
    required property color accent
    required property color accentInk
    required property string family
    signal dismissed()
    signal copyRequested(string value)

    readonly property real sx: Math.max(1, pixelWidth) / Math.max(1, width)
    readonly property real sy: Math.max(1, pixelHeight) / Math.max(1, height)
    property bool layoutUnits: false
    property bool lineMode: false
    property bool toolbarAbove: true
    property var selection: null
    property var pinned: []
    property var cursor: ({x:0, y:0})
    property var original: null
    property var start: null
    property string operation: ""
    readonly property bool dragging: operation !== ""
    readonly property bool valid: !!selection && (selection.a.x !== selection.b.x || selection.a.y !== selection.b.y)
    readonly property string unit: layoutUnits ? "dp" : "px"
    readonly property real unitX: layoutUnits ? sx : 1
    readonly property real unitY: layoutUnits ? sy : 1
    readonly property string readout: valid ? describe(selection) : ""
    readonly property string hoveredPart: Measure.hit(selection, cursor, 7 * sx)
    readonly property real hair: 1 / Math.max(1, sx)
    readonly property bool compact: width < 510
    focus: true
    Component.onCompleted: forceActiveFocus()

    function describe(m: var): string {
        return Measure.label(m, unitX, unitY, unit)
    }
    function setMode(line: bool): void {
        lineMode = line
        if (selection) selection = { a: selection.a, b: selection.b, line: line }
    }
    function pin(): void {
        if (!valid || pinned.length >= 6 || dragging) return
        pinned = pinned.concat([selection])
        selection = null
    }
    function undo(): void {
        if (dragging) return
        if (selection) selection = null
        else if (pinned.length) {
            selection = pinned[pinned.length - 1]
            lineMode = selection.line
            pinned = pinned.slice(0, -1)
        }
    }
    function copy(): void {
        if (!valid && !pinned.length) return
        copyRequested(valid ? readout : pinned.map(m => describe(m)).join("\n"))
        copied.restart()
    }
    function point(x: real, y: real): var {
        return Measure.point(x, y, sx, sy, pixelWidth, pixelHeight)
    }
    function begin(p: var): void {
        cursor = p
        original = selection
        start = p
        operation = Measure.hit(original, p, sx * 7) || "new"
        if (operation === "new") selection = {a:p, b:p, line:lineMode}
    }
    function update(p: var, constrain: bool): void {
        cursor = p
        if (!dragging) return
        if (operation === "move") {
            selection = Measure.move(original, p.x-start.x, p.y-start.y, pixelWidth, pixelHeight)
            return
        }
        let anchor = start
        if (operation === "a") anchor = original.b
        if (operation === "b") anchor = original.a
        if (operation === "ab") anchor = {x:original.b.x, y:original.a.y}
        if (operation === "ba") anchor = {x:original.a.x, y:original.b.y}
        selection = {a:anchor, b:constrain ? Measure.axis(anchor,p) : p, line:lineMode}
    }
    function finish(cancel: bool): void {
        if (!dragging) return
        if (cancel || !valid) selection = original
        operation = ""
        original = null
        start = null
    }
    function nudge(dx: real, dy: real, resize: bool): void {
        if (!selection || dragging) return
        if (resize) {
            const b = selection.b
            selection = {a:selection.a, b:{x:Measure.clamp(b.x+dx,0,pixelWidth),
                y:Measure.clamp(b.y+dy,0,pixelHeight)}, line:lineMode}
        } else selection = Measure.move(selection,dx,dy,pixelWidth,pixelHeight)
    }

    Timer { id: copied; interval: 1100 }
    Keys.onPressed: event => {
        const key = event.key
        const amount = event.modifiers & Qt.ShiftModifier ? 10 : 1
        const dx = key === Qt.Key_Left ? -amount : key === Qt.Key_Right ? amount : 0
        const dy = key === Qt.Key_Up ? -amount : key === Qt.Key_Down ? amount : 0
        event.accepted = true
        if (key === Qt.Key_Escape) dismissed()
        else if (dragging) return
        else if (dx || dy) nudge(dx * unitX, dy * unitY, !!(event.modifiers & Qt.ControlModifier))
        else if (event.isAutoRepeat) return
        else if (event.matches(StandardKey.Copy) || key === Qt.Key_Return || key === Qt.Key_Enter) copy()
        else if (key === Qt.Key_Space) pin()
        else if (key === Qt.Key_Backspace || event.matches(StandardKey.Undo)) undo()
        else if (key === Qt.Key_Delete) { selection = null; pinned = [] }
        else if (key === Qt.Key_Tab) toolbarAbove = !toolbarAbove
        else if (key === Qt.Key_U) layoutUnits = !layoutUnits
        else if (key === Qt.Key_L) setMode(true)
        else if (key === Qt.Key_A) setMode(false)
        else event.accepted = false
    }

    component Writing: Text {
        font.family: surface.family
        font.pixelSize: 13
        font.weight: Font.Medium
        font.features: ({ "tnum": 1 })
        color: surface.ink
        textFormat: Text.PlainText
        verticalAlignment: Text.AlignVCenter
    }
    component Badge: Rectangle {
        property alias label: value.text
        property bool primary: false
        width: value.implicitWidth + 22
        height: 28
        radius: 9
        color: primary ? surface.accent : surface.paper
        border.color: Qt.alpha(primary ? surface.accentInk : surface.ink, 0.3)
        Writing {
            id: value
            anchors.centerIn: parent
            font.weight: Font.DemiBold
            color: parent.primary ? surface.accentInk : surface.ink
        }
    }
    component Guide: Rectangle {
        color: Qt.alpha(surface.ink, 0.68)
        Rectangle {
            z: -1
            anchors.fill: parent
            anchors.margins: -surface.hair
            color: Qt.alpha(surface.paper, 0.52)
        }
    }
    component Dot: Rectangle {
        required property real px
        required property real py
        x: px - width / 2
        y: py - height / 2
        width: 9; height: 9; radius: 5
        color: surface.accent
        border.width: 2
        border.color: surface.paper
    }
    component Mark: Item {
        required property var dataPoint
        property bool saved: false
        anchors.fill: parent
        readonly property real x1: dataPoint.a.x / surface.sx
        readonly property real x2: dataPoint.b.x / surface.sx
        readonly property real y1: dataPoint.a.y / surface.sy
        readonly property real y2: dataPoint.b.y / surface.sy
        readonly property real leftEdge: Math.min(x1,x2)
        readonly property real topEdge: Math.min(y1,y2)
        readonly property real rightEdge: Math.max(x1,x2)
        readonly property real bottomEdge: Math.max(y1,y2)
        readonly property bool straight: dataPoint.line || x1 === x2 || y1 === y2
        opacity: saved ? 0.78 : 1

        Item {
            visible: !saved && !straight
            anchors.fill: parent
            Guide { x: parent.parent.leftEdge; width: surface.hair; height: parent.height }
            Guide { x: parent.parent.rightEdge; width: surface.hair; height: parent.height }
            Guide { y: parent.parent.topEdge; height: surface.hair; width: parent.width }
            Guide { y: parent.parent.bottomEdge; height: surface.hair; width: parent.width }
        }
        Rectangle {
            visible: !parent.straight
            x: parent.leftEdge; y: parent.topEdge
            width: parent.rightEdge - x; height: parent.bottomEdge - y
            color: Qt.alpha(surface.accent, 0.09)
            border.color: surface.accent
            border.width: 1
            Rectangle {
                anchors.fill: parent
                anchors.margins: -1
                color: "transparent"
                border.color: Qt.alpha(surface.paper, 0.86)
            }
        }
        Item {
            id: segment
            x: parent.x1; y: parent.y1
            width: Math.hypot(parent.x2 - x, parent.y2 - y)
            transformOrigin: Item.TopLeft
            rotation: Math.atan2(parent.y2 - y, parent.x2 - x) * 180 / Math.PI
            visible: parent.straight
            Rectangle { width: parent.width; y: -2; height: 4; color: surface.paper }
            Rectangle { width: parent.width; y: -1; height: 2; color: surface.accent }
            Repeater {
                model: segment.visible && !segment.parent.saved ? Math.max(0, Math.floor((segment.width - 1) / segment.tick)) : 0
                Rectangle {
                    required property int index
                    x: (index+1) * segment.tick
                    y: -height/2
                    height: (index+1) % 5 === 0 ? 14 : 7
                    width: 1
                    color: surface.accent
                    Rectangle { z: -1; anchors.fill: parent; anchors.margins: -1; color: surface.paper }
                }
            }
            readonly property real tick: surface.layoutUnits ? 10 : 10 / surface.sx
        }
        Dot { px: parent.x1; py: parent.y1; visible: !parent.saved }
        Dot { px: parent.x2; py: parent.y2; visible: !parent.saved }
        Dot { px: parent.x2; py: parent.y1; visible: !parent.saved && !parent.straight }
        Dot { px: parent.x1; py: parent.y2; visible: !parent.saved && !parent.straight }
        Badge {
            label: surface.describe(parent.dataPoint)
            primary: !parent.saved
            x: Measure.clamp((parent.leftEdge + parent.rightEdge - width) / 2, 5, surface.width-width-5)
            y: {
                const below = parent.bottomEdge + 12
                const above = parent.topEdge - height - 12
                if (below + height < surface.height - 4) return below
                if (above >= 4) return above
                return surface.height - height - 14
            }
        }
    }

    Repeater {
        model: surface.pinned
        Mark { required property var modelData; dataPoint: modelData; saved: true }
    }
    Mark {
        visible: surface.valid
        dataPoint: surface.selection ?? ({a:{x:0,y:0}, b:{x:0,y:0}, line:false})
    }

    Item {
        anchors.fill: parent
        visible: pointer.containsMouse && !surface.dragging && surface.hoveredPart === ""
        readonly property real cx: surface.cursor.x / surface.sx
        readonly property real cy: surface.cursor.y / surface.sy
        Guide { x: parent.cx; width: surface.hair; height: parent.height }
        Guide { y: parent.cy; height: surface.hair; width: parent.width }
        Badge {
            label: "X  " + (surface.layoutUnits ? Measure.number(parent.cx) : Math.round(surface.cursor.x)) + "    Y  "
                + (surface.layoutUnits ? Measure.number(parent.cy) : Math.round(surface.cursor.y)) + "  " + surface.unit
            x: parent.cx + width + 20 < parent.width ? parent.cx + 14 : parent.cx - width - 14
            y: parent.cy + height + 22 < parent.height ? parent.cy + 18 : parent.cy - height - 14
        }
    }
    MouseArea {
        id: pointer
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        preventStealing: true
        hoverEnabled: true
        cursorShape: surface.operation === "move" ? Qt.ClosedHandCursor
            : !surface.dragging && surface.hoveredPart === "move" ? Qt.OpenHandCursor : Qt.CrossCursor
        onPressed: mouse => {
            surface.forceActiveFocus()
            if (mouse.button === Qt.RightButton) {
                if (surface.dragging) surface.finish(true)
                else if (surface.selection || surface.pinned.length) surface.undo()
                else surface.dismissed()
                return
            }
            surface.begin(surface.point(mouse.x, mouse.y))
        }
        onPositionChanged: mouse => surface.update(surface.point(mouse.x,mouse.y), !!(mouse.modifiers & Qt.ShiftModifier))
        onReleased: mouse => {
            if (mouse.button !== Qt.LeftButton || !surface.dragging) return
            surface.update(surface.point(mouse.x,mouse.y), !!(mouse.modifiers & Qt.ShiftModifier))
            surface.finish(false)
        }
        onCanceled: surface.finish(true)
    }

    component Tool: AbstractButton {
        id: tool
        required property string hint
        property string glyph: ""
        property bool selected: false
        property bool nativeIcon: glyph !== ""
        implicitHeight: 32
        implicitWidth: nativeIcon ? 32 : caption.implicitWidth + 22
        padding: 0
        focusPolicy: Qt.NoFocus
        hoverEnabled: true
        opacity: enabled ? 1 : 0.42
        Accessible.name: hint
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        ToolTip.visible: hovered && !down
        ToolTip.delay: 450
        ToolTip.text: hint
        background: Rectangle {
            color: tool.selected ? surface.accent : Qt.alpha(surface.ink, tool.down ? 0.2 : tool.hovered ? 0.12 : 0)
            radius: 16
            Behavior on color { ColorAnimation { duration: 100 } }
        }
        contentItem: Item {
            Text {
                id: caption
                anchors.centerIn: parent
                text: tool.nativeIcon ? tool.glyph : tool.text
                font.family: tool.nativeIcon ? "Material Symbols Rounded" : surface.family
                font.pixelSize: tool.nativeIcon ? 18 : 13
                font.weight: tool.nativeIcon ? Font.Normal : Font.DemiBold
                color: tool.selected ? surface.accentInk : surface.ink
            }
        }
    }
    component Divider: Rectangle {
        width: 1; height: 18; y: 7
        color: Qt.alpha(surface.ink, 0.23)
    }
    Item {
        id: hud
        anchors.horizontalCenter: parent.horizontalCenter
        y: surface.toolbarAbove ? 18 : surface.height - height - 18
        width: toolbar.width
        height: toolbar.height + instructions.height + 6
        opacity: surface.dragging ? 0 : 1
        enabled: !surface.dragging
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 100 } }
        Rectangle {
            id: toolbar
            y: surface.toolbarAbove ? 0 : parent.height - height
            anchors.horizontalCenter: parent.horizontalCenter
            width: tools.implicitWidth + 28
            height: 48
            radius: 24
            color: surface.paper
            border.color: Qt.alpha(surface.ink, 0.26)
            // Catch presses on the padding between controls.
            MouseArea { anchors.fill: parent; hoverEnabled: true }
            Row {
                id: tools
                anchors.centerIn: parent
                spacing: surface.compact ? 2 : 5
                Tool { text: "Area"; hint: "Measure a rectangle  ·  A"; selected: !surface.lineMode; onClicked: surface.setMode(false) }
                Tool { text: "Line"; hint: "Distance and angle  ·  L"; selected: surface.lineMode; onClicked: surface.setMode(true) }
                Divider {}
                Tool {
                    text: surface.unit
                    hint: surface.layoutUnits ? "QML layout units  ·  U for physical pixels" : "Physical pixels  ·  U for QML units"
                    onClicked: surface.layoutUnits = !surface.layoutUnits
                }
                Divider {}
                Tool {
                    glyph: "push_pin"
                    hint: "Pin measurement  ·  Space"
                    enabled: surface.valid && surface.pinned.length < 6
                    onClicked: surface.pin()
                }
                Tool {
                    glyph: copied.running ? "check" : "content_copy"
                    hint: surface.valid ? "Copy size  ·  Ctrl+C" : "Copy pinned measurements  ·  Ctrl+C"
                    enabled: surface.valid || surface.pinned.length > 0
                    onClicked: surface.copy()
                }
                Tool {
                    glyph: "undo"
                    hint: "Undo  ·  Backspace"
                    enabled: surface.valid || surface.pinned.length > 0
                    onClicked: surface.undo()
                }
                Tool { glyph: "close"; hint: "Close ruler  ·  Esc"; onClicked: surface.dismissed() }
            }
        }
        Badge {
            id: instructions
            anchors.horizontalCenter: parent.horizontalCenter
            y: surface.toolbarAbove ? toolbar.height + 6 : 0
            label: copied.running ? "Copied" : surface.compact
                ? (surface.valid ? "Space to pin   ·   Ctrl+C to copy" : "Drag to measure   ·   Esc to close")
                : surface.valid ? "Arrows move   ·   Ctrl + arrows resize   ·   Space pins"
                : surface.pinned.length ? surface.pinned.length + " pinned   ·   Drag to compare   ·   Delete clears"
                : "Drag to measure   ·   Shift locks axis   ·   Tab moves tools"
        }
    }
}
