pragma ComponentBehavior: Bound

import "../ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "."

// Top-bar Screenshot Studio & Unified Area Picker.
// The capture toolbar and contextual tray follow the shell bar.
// Also powers OCR/Translate region picking when regionOnly is true (hint also at top edge).
PanelWindow {
    id: root

    // --- Public API ---
    property var host: null
    property bool liveDrawing: false
    readonly property bool pointerMode: liveDrawing && drawTool === "move"
    property bool freezeFrame: false
    property url engineUrl: ""
    property bool liveCrop: false
    readonly property bool crosshair: !regionOnly || liveCrop
    readonly property bool snapWindows: !regionOnly || liveCrop
    property int barGap: 0
    readonly property bool floating: barGap > 0
    property real cornerSize: 8
    property int editIndex: -1
    property color backgroundInk: Theming.surface
    property bool pickingBackground: false
    property bool showCropOptions: false
    readonly property bool annotating: !regionOnly && (selectionLocked || pickerMode === 1 || drawTool !== "move" || showKeys)
    readonly property var doc: engine.ready && engine.item ? engine.item.document : null
    readonly property bool hasMarks: doc ? !doc.empty : annotations.length > 0
    readonly property int toolIndex: tools.findIndex(t => t.id === drawTool)
    readonly property bool canUndo: doc ? doc.canUndo : annotations.length > 0
    readonly property bool canRedo: doc ? doc.canRedo : redoStack.length > 0
    property string saveError: ""
    onToolIndexChanged: if (doc) doc.tool = Math.max(0, toolIndex)
    Connections {
        target: root.doc
        function onTextEditRequested(index, pos, text) {
            root.openTextEdit(pos.x, pos.y)
            root.editIndex = index
            inlineTextInput.text = text
        }
    }
    property bool regionOnly: false
    property string windowNamespace: "matushell:snip"
    property int activeTool: root.freezeFrame ? 0 : 1
    property int pickerMode: 0 // 0 = Area (Window/Region), 1 = Fullscreen

    // --- Monitor & Coordinate Scaling ---
    readonly property var monitor: Hyprland.monitorFor(root.screen)
    readonly property string monitorName: root.monitor ? root.monitor.name : ""
    readonly property real monitorScale: root.monitor ? root.monitor.scale : 1

    readonly property real ipcMonW: (root.monitor && root.monitor.lastIpcObject && root.monitor.lastIpcObject.width > 0)
        ? (root.monitor.lastIpcObject.width / (root.monitorScale || 1))
        : (root.width > 0 ? root.width : 1920)
    readonly property real ipcMonH: (root.monitor && root.monitor.lastIpcObject && root.monitor.lastIpcObject.height > 0)
        ? (root.monitor.lastIpcObject.height / (root.monitorScale || 1))
        : (root.height > 0 ? root.height : 1200)
    readonly property real uiToLogX: root.width > 0 ? (ipcMonW / root.width) : 1.0
    readonly property real uiToLogY: root.height > 0 ? (ipcMonH / root.height) : 1.0
    readonly property real logToUiX: 1.0 / uiToLogX
    readonly property real logToUiY: 1.0 / uiToLogY
    readonly property real scaleX: root.uiToLogX * root.monitorScale
    readonly property real scaleY: root.uiToLogY * root.monitorScale
    readonly property real scaleAvg: (root.scaleX + root.scaleY) * 0.5

    // --- Frozen Backdrop Source ---
    readonly property bool useFrozenFile: Boolean(
        root.freezeFrame &&
        root.host &&
        root.host.frozenPath &&
        String(root.host.frozenPath).length > 0 &&
        (!root.host.lastSnipScreen || root.host.lastSnipScreen === root.screen)
    )
    readonly property bool backdropReady: !root.freezeFrame || (root.useFrozenFile ? frozenImg.status === Image.Ready : freezeFrameItem.hasContent)

    // --- Studio Theme Colors (always opaque so overlapping bar/sub-tray never shows a seam) ---
    readonly property color studioBg: Theming.surface
    readonly property color studioButtonBg: "transparent"
    readonly property color studioButtonHover: Theming.mix(Theming.surfaceOn, root.studioBg, 0.16)
    readonly property color studioDivider: Theming.withAlpha(Theming.surfaceOn, 0.14)
    readonly property color studioActiveBg: Theming.primary
    readonly property color studioActiveFg: Theming.primaryOn
    readonly property color studioText: Theming.surfaceOn
    readonly property color studioSubtext: Theming.surfaceVariantOn

    // --- Window / Selection State ---
    property var clients: []
    property bool onClient: false
    property var activeClient: null
    property bool selectionLocked: false

    property real targetX: 0
    property real targetY: 0
    property real targetW: 0
    property real targetH: 0

    property real animX: root.targetX
    property real animY: root.targetY
    property real animW: root.targetW
    property real animH: root.targetH

    // Drag operation state
    property string dragKind: "" // "", "new", "moveSel", "draw"
    property real dragStartX: 0
    property real dragStartY: 0
    property real origX: 0
    property real origY: 0
    property bool interacting: false

    // --- Annotation Studio State ---
    // "move" | "pen" | "highlighter" | "line" | "arrow" | "rect" | "circle" | "text" | "step" | "pixelate" | "blur"
    property string drawTool: "move"
    property color activeColor: Theming.primary
    readonly property var presetColors: [Theming.primary, Theming.secondary, Theming.tertiary, Theming.error]
    property var recentColors: []
    property real strokeWidth: 3
    property bool shapeFilled: false
    property bool textBgFill: true
    property real textSize: 24
    property real stepSize: 28
    property real redactStrength: 0.55
    property bool wheelOpen: false

    property var annotations: []
    property var redoStack: []
    property int stepCounter: 1
    property var draftAnn: null

    // Inline text editor state
    property bool textEditing: false
    property real textEditX: 0
    property real textEditY: 0

    readonly property bool toolHasColor: ["pen", "highlighter", "line", "arrow", "rect", "circle", "text", "step"].indexOf(root.drawTool) >= 0
    readonly property bool toolIsStroke: ["pen", "highlighter", "line", "arrow", "rect", "circle"].indexOf(root.drawTool) >= 0
    readonly property bool toolIsShape: root.drawTool === "rect" || root.drawTool === "circle"
    readonly property bool toolIsRedact: root.drawTool === "pixelate" || root.drawTool === "blur"
    readonly property bool hasSelection: root.pickerMode === 1 || (root.targetW > 4 && root.targetH > 4 && (root.selectionLocked || root.onClient || root.dragKind === "new"))
    readonly property bool showSubTray: root.annotating && (root.drawTool !== "move" || root.showCropOptions || root.showKeys || root.saveError !== "")

    readonly property var redactionItems: {
        const list = []
        for (let i = 0; i < root.annotations.length; i++) {
            const a = root.annotations[i]
            if (a.type === "pixelate" || a.type === "blur")
                list.push(a)
        }
        if (root.draftAnn && (root.draftAnn.type === "pixelate" || root.draftAnn.type === "blur"))
            list.push(root.draftAnn)
        return list
    }

    // --- Signals ---
    signal confirmed(var screenItem, string monitorName, int cropX, int cropY, int cropWidth, int cropHeight, int globalX, int globalY, var win)
    signal exportRequested(var job, var screenItem)
    signal cancelled

    // --- Helper Functions ---
    function colorToHex(c) {
        const col = Qt.color(c)
        const hx = v => Math.round(Math.max(0, Math.min(255, v * 255))).toString(16).padStart(2, "0")
        return ("#" + hx(col.r) + hx(col.g) + hx(col.b)).toUpperCase()
    }

    function contrastInk(c) {
        const col = Qt.color(c)
        return (0.2126 * col.r + 0.7152 * col.g + 0.0722 * col.b) > 0.56 ? "#121216" : "#ffffff"
    }

    function rememberColor(c) {
        const hex = root.colorToHex(c)
        const next = [hex]
        for (let i = 0; i < root.recentColors.length && next.length < 8; i++) {
            const prev = String(root.recentColors[i]).toUpperCase()
            if (prev !== hex)
                next.push(prev)
        }
        root.recentColors = next
    }

    property bool showKeys: false
    property bool keyboardCursor: false
    property real penX: 0
    property real penY: 0
    property int windowIndex: -1
    readonly property var tools: [
        { id: "move", icon: "drag_pan", name: "Select", key: "M" },
        { id: "pen", icon: "edit", name: "Pen", key: "P" },
        { id: "highlighter", icon: "ink_highlighter", name: "Highlight", key: "H" },
        { id: "line", icon: "diagonal_line", name: "Line", key: "L" },
        { id: "arrow", icon: "line_end_arrow", name: "Arrow", key: "D" },
        { id: "rect", icon: "rectangle", name: "Rectangle", key: "E" },
        { id: "circle", icon: "circle", name: "Ellipse", key: "O" },
        { id: "text", icon: "insert_text", name: "Text", key: "T" },
        { id: "step", icon: "counter_1", name: "Step", key: "N" },
        { id: "blur", icon: "blur_on", name: "Blur", key: "B" },
        { id: "pixelate", icon: "grain", name: "Pixelate", key: "X" }
    ]

    function lockCrop(x, y, w, h) {
        if (root.pickerMode !== 0 && root.host) root.host.currentMode = 0
        root.pickerMode = 0
        root.selectionLocked = true
        root.onClient = false
        root.activeClient = null
        root.targetW = Math.min(root.width, Math.max(8, w))
        root.targetH = Math.min(root.height, Math.max(8, h))
        root.targetX = Math.max(0, Math.min(root.width - root.targetW, x))
        root.targetY = Math.max(0, Math.min(root.height - root.targetH, y))
    }

    function cycleWindow(delta) {
        root.refreshClients()
        const list = root.clients
        if (!list.length) {
            root.lockCrop(root.width/4, root.height/4, root.width/2, root.height/2)
            return
        }
        const i = root.windowIndex < 0 && delta < 0 ? 0 : root.windowIndex
        root.windowIndex = (i + delta + list.length) % list.length
        const win = list[root.windowIndex]
        root.lockCrop(win.x, win.y, win.w, win.h)
    }

    function nudge(dx, dy, ctrl, alt) {
        if (root.drawTool !== "move") {
            if (!root.keyboardCursor) root.startCursor()
            const x = root.pickerMode === 1 ? 0 : root.targetX
            const y = root.pickerMode === 1 ? 0 : root.targetY
            root.penX = Math.max(x, Math.min(x + root.targetW - 1, root.penX + dx))
            root.penY = Math.max(y, Math.min(y + root.targetH - 1, root.penY + dy))
            if (root.draftAnn) root.updateMark(root.penX, root.penY)
            return
        }
        if (!root.hasSelection || root.pickerMode === 1)
            root.lockCrop(root.width/4, root.height/4, root.width/2, root.height/2)
        const x = root.targetX, y = root.targetY, w = root.targetW, h = root.targetH
        if (ctrl) {
            root.lockCrop(x, y, Math.min(root.width - x, w + dx), Math.min(root.height - y, h + dy))
        } else if (alt) {
            const left = Math.max(0, Math.min(x + w - 8, x + dx))
            const top = Math.max(0, Math.min(y + h - 8, y + dy))
            root.lockCrop(left, top, x + w - left, y + h - top)
        } else {
            root.lockCrop(x + dx, y + dy, w, h)
        }
    }

    function startCursor() {
        if (!root.hasSelection) root.setMode(1)
        root.penX = root.targetX + root.targetW / 2
        root.penY = root.targetY + root.targetH / 2
        root.keyboardCursor = true
    }

    function placeMark() {
        if (!root.keyboardCursor) root.startCursor()
        if (root.draftAnn) {
            root.finishMark()
        } else {
            root.dragStartX = root.penX
            root.dragStartY = root.penY
            root.beginMark(root.penX, root.penY)
        }
    }

    function adjustSize(step) {
        if (root.toolIsStroke) root.strokeWidth = Math.max(1, Math.min(10, root.strokeWidth + step))
        if (root.toolIsRedact) root.redactStrength = Math.max(0.1, Math.min(1, root.redactStrength + step * 0.05))
        if (root.drawTool === "step") root.stepSize = Math.max(20, Math.min(48, root.stepSize + step * 2))
        if (root.drawTool === "text") root.textSize = Math.max(8, Math.min(96, root.textSize + step * 2))
    }

    function handleKey(event) {
        if (!root.visible || root.host?.closing) return false
        if (root.textEditing) {
            if (event.key === Qt.Key_S && (event.modifiers & Qt.ControlModifier)) {
                root.buildExportJob(true)
                return true
            }
            return false
        }
        const k = event.key
        const ctrl = !!(event.modifiers & Qt.ControlModifier)
        const alt = !!(event.modifiers & Qt.AltModifier)
        const shift = !!(event.modifiers & Qt.ShiftModifier)
        const enter = k === Qt.Key_Return || k === Qt.Key_Enter
        if (k === Qt.Key_Escape) {
            if (event.isAutoRepeat) return true
            if (root.showKeys) root.showKeys = false
            else if (root.wheelOpen) root.wheelOpen = false
            else if (root.draftAnn) root.cancelMark()
            else if (root.doc && root.doc.selected >= 0) root.doc.deselect()
            else root.cancelled()
            return true
        }
        if (!root.backdropReady || root.interacting) return true
        if (!root.regionOnly && (k === Qt.Key_Question || k === Qt.Key_F1)) {
            if (!event.isAutoRepeat) {
                root.wheelOpen = false
                root.showKeys = !root.showKeys
            }
            return true
        }
        if (root.liveDrawing && !root.wheelOpen && !event.isAutoRepeat) {
            if (k === Qt.Key_Delete) { root.clearAnnotations(); return true }
            if (k === Qt.Key_Tab || k === Qt.Key_Backtab) {
                const delta = shift || k === Qt.Key_Backtab ? 7 : 1
                root.setDrawTool(root.tools[1 + (root.toolIndex - 1 + delta) % 8].id)
                return true
            }
            if (k === Qt.Key_F || k === Qt.Key_A || k === Qt.Key_R) return true
        }
        root.showKeys = false
        const dx = (k === Qt.Key_Right) - (k === Qt.Key_Left)
        const dy = (k === Qt.Key_Down) - (k === Qt.Key_Up)
        if (root.wheelOpen) {
            if (enter || k === Qt.Key_W) root.wheelOpen = false
            else if (dx || dy) {
                wheelPopover.adjust(dx, dy, shift)
            }
            return true
        }
        if (dx || dy) {
            const step = shift ? 20 : 1
            root.nudge(dx * step / root.scaleX, dy * step / root.scaleY, ctrl, alt)
            return true
        }
        if (k === Qt.Key_Equal || k === Qt.Key_Plus || k === Qt.Key_Minus) {
            root.adjustSize(k === Qt.Key_Minus ? -1 : 1)
            return true
        }
        if (event.isAutoRepeat) return true
        if (root.regionOnly) {
            if (enter) root.confirmRegion()
            else if (k === Qt.Key_R || k === Qt.Key_A) root.setMode(0)
            return true
        }
        if (root.doc && !root.draftAnn) {
            if (ctrl && k === Qt.Key_V) { root.doc.paste(); return true }
            if (root.doc.selected >= 0) {
                if (ctrl && k === Qt.Key_C) { root.doc.copy(); return true }
                if (ctrl && k === Qt.Key_D) { root.doc.duplicate(); return true }
                if (k === Qt.Key_Delete || k === Qt.Key_Backspace) { root.doc.deleteSelected(); return true }
            }
        }
        if (!ctrl && k >= Qt.Key_0 && k <= Qt.Key_9 && (!root.toolHasColor || alt || k < Qt.Key_1 || k > Qt.Key_4)) {
            root.setDrawTool(root.tools[k === Qt.Key_0 ? 10 : k - Qt.Key_0].id)
            root.startCursor()
            return true
        }
        if (ctrl && (k === Qt.Key_Z || k === Qt.Key_Y)) {
            if (root.draftAnn) root.cancelMark()
            else if (shift || k === Qt.Key_Y) root.redoAnnotation()
            else root.undoAnnotation()
        } else if (enter || (ctrl && (k === Qt.Key_C || k === Qt.Key_S))) {
            root.buildExportJob(k === Qt.Key_S || (enter && shift))
        } else if (ctrl || alt) {
            return false
        } else if (k === Qt.Key_Tab || k === Qt.Key_Backtab) {
            root.setDrawTool("move")
            root.cycleWindow(shift || k === Qt.Key_Backtab ? -1 : 1)
        } else if (k === Qt.Key_Space) {
            if (root.drawTool !== "move") root.placeMark()
            else if (root.hasSelection) root.lockCrop(root.targetX, root.targetY, root.targetW, root.targetH)
            else root.cycleWindow(1)
        } else if (k === Qt.Key_F || k === Qt.Key_R || k === Qt.Key_A) {
            root.setDrawTool("move")
            root.setMode(k === Qt.Key_F ? 1 : 0)
        } else if (k === Qt.Key_W && root.toolHasColor) {
            root.pickingBackground = false
            wheelPopover.syncFromColor(root.activeColor)
            root.wheelOpen = true
        } else if (k === Qt.Key_G) {
            if (root.toolIsShape) root.shapeFilled = !root.shapeFilled
            if (root.drawTool === "text") root.textBgFill = !root.textBgFill
        } else if (k >= Qt.Key_1 && k <= Qt.Key_4 && root.toolHasColor) {
            root.activeColor = root.presetColors[k - Qt.Key_1]
        } else {
            const key = k === Qt.Key_V ? "M" : String.fromCharCode(k)
            const tool = root.tools.find(item => item.key === key)
            if (!tool) return false
            root.setDrawTool(tool.id)
            if (tool.id !== "move" && !root.keyboardCursor) root.startCursor()
        }
        return true
    }

    function beginMark(x, y, constrain = false) {
        if (root.doc) {
            const d = root.doc
            d.tool = root.toolIndex
            d.color = root.activeColor
            d.strokeWidth = root.strokeWidth
            d.fill = root.shapeFilled
            d.textBackground = root.textBgFill
            d.backgroundColor = root.backgroundInk
            d.font = Qt.font({family: "Google Sans Flex", pixelSize: root.drawTool === "step" ? Math.round(root.stepSize / 2) : Math.round(root.textSize), weight: Font.DemiBold})
            d.radius = root.cornerSize
            d.effectStrength = root.redactStrength
            d.press(Qt.point(x,y), constrain)
            if (root.drawTool === "step" || root.drawTool === "text") {
                root.interacting = false
                if (root.drawTool === "step") d.release()
            } else {
                if (root.interacting) root.dragKind = "draw"
                root.draftAnn = {type: "native"}
            }
            return
        }
        if (root.drawTool === "text") {
            root.interacting = false
            root.openTextEdit(x, y)
            return
        }
        if (root.drawTool === "step") {
            root.interacting = false
            root.pushAnnotation({
                type: "step",
                num: root.stepCounter++,
                x: x,
                y: y,
                color: root.colorToHex(root.activeColor),
                size: root.stepSize
            })
            return
        }

        if (root.interacting) root.dragKind = "draw"
        const hex = root.colorToHex(root.activeColor)
        if (root.drawTool === "pen" || root.drawTool === "highlighter") {
            root.draftAnn = {
                type: root.drawTool,
                color: hex,
                width: root.effectiveStrokeWidth(root.drawTool),
                points: [[x, y]]
            }
        } else if (root.drawTool === "line" || root.drawTool === "arrow") {
            root.draftAnn = {
                type: root.drawTool,
                color: hex,
                width: root.strokeWidth,
                x1: x, y1: y, x2: x, y2: y
            }
        } else if (root.drawTool === "rect" || root.drawTool === "circle") {
            root.draftAnn = {
                type: root.drawTool,
                color: hex,
                width: root.strokeWidth,
                filled: root.shapeFilled,
                x: x, y: y, w: 0, h: 0
            }
        } else if (root.drawTool === "pixelate" || root.drawTool === "blur") {
            root.draftAnn = {
                type: root.drawTool,
                strength: root.redactStrength,
                x: x, y: y, w: 0, h: 0
            }
        }
        annotCanvas.requestPaint()
        return
    }

    function updateMark(x, y, constrain = false) {
        if (root.doc) { root.doc.move(Qt.point(x,y), constrain); return }
        const d = root.draftAnn
        if (d.type === "pen" || d.type === "highlighter") {
            const last = d.points[d.points.length - 1]
            if (Math.hypot(x - last[0], y - last[1]) >= (root.keyboardCursor ? 0.01 : 2)) {
                d.points.push([x, y])
                annotCanvas.requestPaint()
            }
        } else if (d.type === "line" || d.type === "arrow") {
            d.x2 = x
            d.y2 = y
            root.draftAnn = Object.assign({}, d)
            annotCanvas.requestPaint()
        } else {
            d.w = x - root.dragStartX
            d.h = y - root.dragStartY
            root.draftAnn = Object.assign({}, d)
            annotCanvas.requestPaint()
        }
        return
    }

    function finishMark() {
        if (root.doc) { root.doc.release(); root.draftAnn = null; return }
        const finished = root.draftAnn
        root.draftAnn = null
        let valid = true
        if (finished.type === "line" || finished.type === "arrow")
            valid = Math.hypot(finished.x2 - finished.x1, finished.y2 - finished.y1) >= 4
        else if (finished.type === "rect" || finished.type === "circle" || finished.type === "pixelate" || finished.type === "blur")
            valid = Math.abs(finished.w) >= 4 && Math.abs(finished.h) >= 4
        if (valid)
            root.pushAnnotation(finished)
        else
            annotCanvas.requestPaint()
        return
    }

    function confirmRegion() {
        const cropX = Math.max(0, Math.round(root.targetX * root.scaleX))
        const cropY = Math.max(0, Math.round(root.targetY * root.scaleY))
        const maxW = Math.round(root.width * root.scaleX)
        const maxH = Math.round(root.height * root.scaleY)
        const cropW = Math.min(Math.round(root.targetW * root.scaleX), maxW - cropX)
        const cropH = Math.min(Math.round(root.targetH * root.scaleY), maxH - cropY)
        if (cropW < 8 || cropH < 8)
            return
        const mx0 = (root.monitor && root.monitor.lastIpcObject) ? root.monitor.lastIpcObject.x : 0
        const my0 = (root.monitor && root.monitor.lastIpcObject) ? root.monitor.lastIpcObject.y : 0
        root.confirmed(
            root.screen, root.monitorName,
            cropX, cropY, cropW, cropH,
            Math.round(mx0 + root.targetX * root.uiToLogX),
            Math.round(my0 + root.targetY * root.uiToLogY),
            root.activeClient
        )
        return
    }

    function cancelMark() {
        if (root.doc) root.doc.cancelPreview()
        root.dragKind = ""
        root.interacting = false
        root.draftAnn = null
        if (!root.doc && !root.regionOnly) annotCanvas.requestPaint()
    }

    function setDrawTool(toolId) {
        if (root.liveDrawing && (toolId === "blur" || toolId === "pixelate")) return
        if (root.draftAnn) root.cancelMark()
        root.showKeys = false
        if (toolId === "move") root.keyboardCursor = false
        else if (root.onClient && !root.selectionLocked)
            root.lockCrop(root.targetX, root.targetY, root.targetW, root.targetH)

        if (root.textEditing)
            root.commitTextEdit()
        root.showCropOptions = !root.liveDrawing && toolId === "move" && root.annotating && !root.showCropOptions
        root.pickingBackground = false
        root.drawTool = toolId
        root.wheelOpen = false
    }

    function resetSessionState() {
        root.editIndex = -1
        root.saveError = ""
        root.showCropOptions = false
        root.pickingBackground = false
        root.annotations = []
        root.redoStack = []
        root.draftAnn = null
        root.stepCounter = 1
        root.wheelOpen = false
        root.textEditing = false
        root.selectionLocked = false
        root.onClient = false
        root.activeClient = null
        root.dragKind = ""
        root.interacting = false
        root.drawTool = "move"
        root.targetX = 0
        root.targetY = 0
        root.targetW = 0
        root.targetH = 0
        root.keyboardCursor = false
        root.showKeys = false
        root.windowIndex = -1
        if (annotCanvas && !root.doc && !root.regionOnly)
            annotCanvas.requestPaint()
    }

    function refreshClients() {
        if (!root.snapWindows || !root.monitor) {
            root.clients = []
            return
        }

        const mon = root.monitor
        const spWs = (mon.lastIpcObject && mon.lastIpcObject.specialWorkspace) ? mon.lastIpcObject.specialWorkspace : null
        const spWsName = (spWs && spWs.name) ? spWs.name : ""
        const activeWsId = (spWsName.length > 0 && spWs.id !== undefined)
            ? spWs.id
            : ((mon.activeWorkspace && mon.activeWorkspace.id !== undefined)
                ? mon.activeWorkspace.id
                : (mon.lastIpcObject && mon.lastIpcObject.activeWorkspace ? mon.lastIpcObject.activeWorkspace.id : -1))
        const activeWsName = spWsName.length > 0
            ? spWsName
            : ((mon.activeWorkspace && mon.activeWorkspace.name) ? mon.activeWorkspace.name : (mon.lastIpcObject && mon.lastIpcObject.activeWorkspace ? mon.lastIpcObject.activeWorkspace.name : ""))

        const mx0 = (mon.lastIpcObject && mon.lastIpcObject.x !== undefined) ? mon.lastIpcObject.x : 0
        const my0 = (mon.lastIpcObject && mon.lastIpcObject.y !== undefined) ? mon.lastIpcObject.y : 0

        const toplevels = Hyprland.toplevels
        if (!toplevels) {
            root.clients = []
            return
        }

        const all = (typeof toplevels.values === "function") ? Array.from(toplevels.values()) : (toplevels.values ? Array.from(toplevels.values) : [])
        const list = []
        for (let i = 0; i < all.length; i++) {
            const w = all[i]
            if (!w || !w.lastIpcObject)
                continue
            const ipc = w.lastIpcObject
            if (ipc.mapped === false || ipc.hidden === true)
                continue
            if (!ipc.at || !ipc.size)
                continue
            if (w.monitor && w.monitor.name && mon.name && w.monitor.name !== mon.name)
                continue
            const winWsId = (w.workspace && w.workspace.id !== undefined) ? w.workspace.id : (ipc.workspace && ipc.workspace.id !== undefined ? ipc.workspace.id : -1)
            const winWsName = (w.workspace && w.workspace.name) ? w.workspace.name : (ipc.workspace && ipc.workspace.name ? ipc.workspace.name : "")
            const matchesWs = spWsName.length > 0
                ? (winWsName === spWsName || (activeWsId !== -1 && winWsId === activeWsId))
                : (activeWsId === -1 || winWsId === activeWsId || (activeWsName.length > 0 && winWsName === activeWsName))
            if (!matchesWs && !ipc.pinned)
                continue
            // A scrolling workspace can include windows beyond either output edge.
            const left = Math.max(0, ipc.at[0] - mx0)
            const top = Math.max(0, ipc.at[1] - my0)
            const right = Math.min(root.ipcMonW, ipc.at[0] - mx0 + ipc.size[0])
            const bottom = Math.min(root.ipcMonH, ipc.at[1] - my0 + ipc.size[1])
            if (right - left < 8 || bottom - top < 8) continue
            list.push({
                x: left * root.logToUiX,
                y: top * root.logToUiY,
                w: (right - left) * root.logToUiX,
                h: (bottom - top) * root.logToUiY,
                floating: ipc.floating ? 1 : 0,
                pinned: ipc.pinned ? 1 : 0,
                fullscreen: ipc.fullscreen || 0,
                focusId: ipc.focusHistoryID !== undefined ? ipc.focusHistoryID : 999,
                clientClass: ipc.class || "",
                title: ipc.title || w.title || "",
                at: ipc.at,
                size: ipc.size
            })
        }

        list.sort(function (a, b) {
            if (b.pinned !== a.pinned)
                return b.pinned - a.pinned
            if (b.fullscreen !== a.fullscreen)
                return b.fullscreen - a.fullscreen
            if (b.floating !== a.floating)
                return b.floating - a.floating
            return a.focusId - b.focusId
        })
        root.clients = list
    }

    function setMode(mode) {
        root.showCropOptions = false
        if (root.textEditing)
            root.commitTextEdit()
        root.windowIndex = -1
        root.pickerMode = mode
        if (root.host) {
            if (mode === 1)
                root.host.currentMode = 2
            else if (root.host.currentMode === 2)
                root.host.currentMode = 0
        }
        if (mode === 1) {
            root.onClient = false
            root.activeClient = null
            root.selectionLocked = false
            root.targetX = 0
            root.targetY = 0
            root.targetW = root.width
            root.targetH = root.height
        } else {
            root.selectionLocked = false
            root.refreshClients()
            root.checkClientRects(inputArea.mouseX, inputArea.mouseY)
        }
    }

    function checkClientRects(x, y) {
        if (root.pickerMode === 1 || root.selectionLocked || root.drawTool !== "move")
            return
        for (let i = 0; root.snapWindows && i < root.clients.length; i++) {
            const c = root.clients[i]
            if (x >= c.x && y >= c.y && x < c.x + c.w && y < c.y + c.h) {
                root.onClient = true
                root.activeClient = c
                root.targetX = c.x
                root.targetY = c.y
                root.targetW = c.w
                root.targetH = c.h
                return
            }
        }
        root.onClient = false
        root.activeClient = null
        if (!root.interacting && !root.selectionLocked) {
            root.targetX = x
            root.targetY = y
            root.targetW = 0
            root.targetH = 0
        }
    }

    function pointInSelection(mx, my) {
        return root.selectionLocked && root.pickerMode === 0 &&
               mx >= root.targetX && mx <= root.targetX + root.targetW &&
               my >= root.targetY && my <= root.targetY + root.targetH
    }

    function pushAnnotation(ann) {
        const next = root.annotations.slice()
        next.push(ann)
        root.annotations = next
        root.redoStack = []
        annotCanvas.requestPaint()
    }

    function undoAnnotation() {
        if (root.doc) { root.cancelMark(); root.doc.undo(); return }
        if (root.textEditing) {
            root.cancelTextEdit()
            return
        }
        if (root.annotations.length === 0)
            return
        const next = root.annotations.slice()
        const popped = next.pop()
        root.annotations = next
        const redo = root.redoStack.slice()
        redo.push(popped)
        root.redoStack = redo
        if (popped.type === "step")
            root.stepCounter = Math.max(1, root.stepCounter - 1)
        annotCanvas.requestPaint()
    }

    function redoAnnotation() {
        if (root.doc) { root.cancelMark(); root.doc.redo(); return }
        if (root.redoStack.length === 0)
            return
        const redo = root.redoStack.slice()
        const item = redo.pop()
        root.redoStack = redo
        const next = root.annotations.slice()
        next.push(item)
        root.annotations = next
        if (item.type === "step")
            root.stepCounter = Math.max(root.stepCounter, item.num + 1)
        annotCanvas.requestPaint()
    }

    function clearAnnotations() {
        if (root.doc) { root.cancelMark(); root.doc.clear(); return }
        if (root.textEditing)
            root.cancelTextEdit()
        root.annotations = []
        root.redoStack = []
        root.draftAnn = null
        root.stepCounter = 1
        annotCanvas.requestPaint()
    }

    function openTextEdit(x, y) {
        if (root.textEditing)
            root.commitTextEdit()
        root.textEditX = x
        root.textEditY = y
        inlineTextInput.text = ""
        root.textEditing = true
        inlineTextInput.forceActiveFocus()
    }

    function commitTextEdit() {
        const txt = inlineTextInput.text.trim()
        root.textEditing = false
        if (root.doc) {
            root.doc.setText(root.editIndex, txt)
            root.editIndex = -1
        } else if (txt.length > 0) {
            root.pushAnnotation({
                type: "text",
                x: root.textEditX,
                y: root.textEditY,
                text: txt,
                color: root.colorToHex(root.activeColor),
                size: root.textSize,
                bgFill: root.textBgFill,
                bgColor: "#141318"
            })
        }
        inlineTextInput.text = ""
        fadeRoot.forceActiveFocus()
    }

    function cancelTextEdit() {
        root.textEditing = false
        inlineTextInput.text = ""
        fadeRoot.forceActiveFocus()
    }

    function effectiveStrokeWidth(tool) {
        return tool === "highlighter" ? root.strokeWidth * 4.5 : root.strokeWidth
    }

    function buildExportJob(doSave) {
        if (root.liveDrawing) return
        if (root.interacting || !root.backdropReady || root.host?.closing) return
        if (root.draftAnn) root.finishMark()
        if (!root.hasSelection) {
            // An empty area must never silently copy the entire desktop.
            if (!root.hasMarks && !root.textEditing) return
            root.setMode(1)
        }
        if (root.textEditing)
            root.commitTextEdit()

        const useFull = root.pickerMode === 1
        const uiX = useFull ? 0 : root.targetX
        const uiY = useFull ? 0 : root.targetY
        const uiW = useFull ? root.width : root.targetW
        const uiH = useFull ? root.height : root.targetH

        const maxW = Math.round(root.width * root.scaleX)
        const maxH = Math.round(root.height * root.scaleY)
        const cropX = Math.max(0, Math.round(uiX * root.scaleX))
        const cropY = Math.max(0, Math.round(uiY * root.scaleY))
        const cropW = Math.max(1, Math.min(maxW - cropX, Math.round(uiW * root.scaleX)))
        const cropH = Math.max(1, Math.min(maxH - cropY, Math.round(uiH * root.scaleY)))

        const mapped = []
        for (let i = 0; i < root.annotations.length; i++) {
            const a = root.annotations[i]
            if (a.type === "pen" || a.type === "highlighter") {
                const pts = []
                for (let j = 0; j < a.points.length; j++) {
                    pts.push([
                        (a.points[j][0] - uiX) * root.scaleX,
                        (a.points[j][1] - uiY) * root.scaleY
                    ])
                }
                mapped.push({
                    type: a.type,
                    color: a.color,
                    width: a.width * root.scaleAvg,
                    points: pts
                })
            } else if (a.type === "line" || a.type === "arrow") {
                mapped.push({
                    type: a.type,
                    color: a.color,
                    width: a.width * root.scaleAvg,
                    x1: (a.x1 - uiX) * root.scaleX,
                    y1: (a.y1 - uiY) * root.scaleY,
                    x2: (a.x2 - uiX) * root.scaleX,
                    y2: (a.y2 - uiY) * root.scaleY
                })
            } else if (a.type === "rect" || a.type === "circle") {
                mapped.push({
                    type: a.type,
                    color: a.color,
                    width: a.width * root.scaleAvg,
                    filled: Boolean(a.filled),
                    x: (a.x - uiX) * root.scaleX,
                    y: (a.y - uiY) * root.scaleY,
                    w: a.w * root.scaleX,
                    h: a.h * root.scaleY
                })
            } else if (a.type === "pixelate" || a.type === "blur") {
                mapped.push({
                    type: a.type,
                    strength: a.strength,
                    x: (a.x - uiX) * root.scaleX,
                    y: (a.y - uiY) * root.scaleY,
                    w: a.w * root.scaleX,
                    h: a.h * root.scaleY
                })
            } else if (a.type === "text") {
                mapped.push({
                    type: "text",
                    text: a.text,
                    color: a.color,
                    size: a.size * root.scaleAvg,
                    bgFill: Boolean(a.bgFill),
                    bgColor: a.bgColor || "#141318",
                    x: (a.x - uiX) * root.scaleX,
                    y: (a.y - uiY) * root.scaleY
                })
            } else if (a.type === "step") {
                mapped.push({
                    type: "step",
                    num: a.num,
                    color: a.color,
                    textColor: root.contrastInk(a.color),
                    size: a.size * root.scaleAvg,
                    x: (a.x - uiX) * root.scaleX,
                    y: (a.y - uiY) * root.scaleY
                })
            }
        }

        if (root.doc && !root.doc.empty && !engine.item.flatten()) {
            root.saveError = "Could not write the annotated frame. Try again."
            return
        }
        const job = {
            source: root.useFrozenFile ? String(root.host.frozenPath) : "",
            cleanupSource: root.useFrozenFile,
            monitor: root.monitorName,
            crop: [cropX, cropY, cropW, cropH],
            annotations: mapped,
            copy: true,
            save: Boolean(doSave)
        }
        root.exportRequested(job, root.screen)
    }

    function drawSingleAnnotation(ctx, ann) {
        if (!ann) return
        ctx.save()
        if (ann.type === "pen" || ann.type === "highlighter") {
            const pts = ann.points
            if (!pts || pts.length === 0) {
                ctx.restore()
                return
            }
            ctx.strokeStyle = ann.color
            ctx.fillStyle = ann.color
            ctx.lineWidth = ann.width
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            if (ann.type === "highlighter")
                ctx.globalAlpha = 0.42
            if (pts.length === 1) {
                ctx.beginPath()
                ctx.arc(pts[0][0], pts[0][1], ann.width / 2, 0, Math.PI * 2)
                ctx.fill()
            } else {
                ctx.beginPath()
                ctx.moveTo(pts[0][0], pts[0][1])
                for (let i = 1; i < pts.length; i++)
                    ctx.lineTo(pts[i][0], pts[i][1])
                ctx.stroke()
            }
        } else if (ann.type === "line" || ann.type === "arrow") {
            const dx = ann.x2 - ann.x1
            const dy = ann.y2 - ann.y1
            const len = Math.hypot(dx, dy)
            ctx.strokeStyle = ann.color
            ctx.fillStyle = ann.color
            ctx.lineWidth = ann.width
            ctx.lineCap = "round"
            if (ann.type === "arrow" && len > 1) {
                const headLen = Math.max(10, ann.width * 3.8)
                const headW = headLen * 0.52
                const ux = dx / len, uy = dy / len
                const bx = ann.x2 - ux * headLen * 0.78
                const by = ann.y2 - uy * headLen * 0.78
                ctx.beginPath()
                ctx.moveTo(ann.x1, ann.y1)
                ctx.lineTo(bx, by)
                ctx.stroke()
                const px = -uy, py = ux
                ctx.beginPath()
                ctx.moveTo(ann.x2, ann.y2)
                ctx.lineTo(ann.x2 - ux * headLen + px * headW, ann.y2 - uy * headLen + py * headW)
                ctx.lineTo(ann.x2 - ux * headLen - px * headW, ann.y2 - uy * headLen - py * headW)
                ctx.closePath()
                ctx.fill()
            } else {
                ctx.beginPath()
                ctx.moveTo(ann.x1, ann.y1)
                ctx.lineTo(ann.x2, ann.y2)
                ctx.stroke()
            }
        } else if (ann.type === "rect") {
            const x = Math.min(ann.x, ann.x + ann.w)
            const y = Math.min(ann.y, ann.y + ann.h)
            const w = Math.abs(ann.w)
            const h = Math.abs(ann.h)
            if (w >= 1 && h >= 1) {
                const r = Math.min(10, w / 4, h / 4)
                ctx.beginPath()
                ctx.moveTo(x + r, y)
                ctx.lineTo(x + w - r, y)
                ctx.quadraticCurveTo(x + w, y, x + w, y + r)
                ctx.lineTo(x + w, y + h - r)
                ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h)
                ctx.lineTo(x + r, y + h)
                ctx.quadraticCurveTo(x, y + h, x, y + h - r)
                ctx.lineTo(x, y + r)
                ctx.quadraticCurveTo(x, y, x + r, y)
                ctx.closePath()
                if (ann.filled) {
                    ctx.fillStyle = ann.color
                    ctx.fill()
                } else {
                    ctx.strokeStyle = ann.color
                    ctx.lineWidth = ann.width
                    ctx.stroke()
                }
            }
        } else if (ann.type === "circle") {
            const x = Math.min(ann.x, ann.x + ann.w)
            const y = Math.min(ann.y, ann.y + ann.h)
            const w = Math.abs(ann.w)
            const h = Math.abs(ann.h)
            if (w >= 1 && h >= 1) {
                ctx.beginPath()
                ctx.ellipse(x, y, w, h)
                if (ann.filled) {
                    ctx.fillStyle = ann.color
                    ctx.fill()
                } else {
                    ctx.strokeStyle = ann.color
                    ctx.lineWidth = ann.width
                    ctx.stroke()
                }
            }
        } else if (ann.type === "pixelate" || ann.type === "blur") {
            // Subtle dashed outline while dragging a redaction box
            if (ann === root.draftAnn) {
                const x = Math.min(ann.x, ann.x + ann.w)
                const y = Math.min(ann.y, ann.y + ann.h)
                const w = Math.abs(ann.w)
                const h = Math.abs(ann.h)
                ctx.setLineDash([4, 4])
                ctx.strokeStyle = "rgba(255,255,255,0.72)"
                ctx.lineWidth = 1.5
                ctx.strokeRect(x, y, w, h)
            }
        } else if (ann.type === "text") {
            const sz = Math.max(10, ann.size)
            ctx.font = "600 " + sz + "px \"Google Sans Flex\", sans-serif"
            ctx.textBaseline = "top"
            const lines = String(ann.text).split("\n")
            const lineH = sz * 1.18
            let maxW = 0
            for (let i = 0; i < lines.length; i++)
                maxW = Math.max(maxW, ctx.measureText(lines[i]).width)
            if (ann.bgFill) {
                const padX = Math.max(6, sz * 0.34)
                const padY = Math.max(3, sz * 0.22)
                const bx = ann.x - padX, by = ann.y - padY
                const bw = maxW + padX * 2, bh = lines.length * lineH + padY * 2
                const r = Math.max(6, Math.min(sz * 0.25, bh / 2))
                ctx.fillStyle = "rgba(20, 19, 24, 0.86)"
                ctx.beginPath()
                ctx.moveTo(bx + r, by)
                ctx.lineTo(bx + bw - r, by)
                ctx.quadraticCurveTo(bx + bw, by, bx + bw, by + r)
                ctx.lineTo(bx + bw, by + bh - r)
                ctx.quadraticCurveTo(bx + bw, by + bh, bx + bw - r, by + bh)
                ctx.lineTo(bx + r, by + bh)
                ctx.quadraticCurveTo(bx, by + bh, bx, by + bh - r)
                ctx.lineTo(bx, by + r)
                ctx.quadraticCurveTo(bx, by, bx + r, by)
                ctx.closePath()
                ctx.fill()
            }
            ctx.fillStyle = ann.color
            for (let i = 0; i < lines.length; i++)
                ctx.fillText(lines[i], ann.x, ann.y + i * lineH)
        } else if (ann.type === "step") {
            const r = Math.max(8, ann.size / 2)
            ctx.beginPath()
            ctx.arc(ann.x, ann.y, r, 0, Math.PI * 2)
            ctx.fillStyle = ann.color
            ctx.fill()
            ctx.lineWidth = 1.2
            ctx.strokeStyle = "rgba(255,255,255,0.28)"
            ctx.stroke()
            ctx.fillStyle = root.contrastInk(ann.color)
            ctx.font = "700 " + Math.round(ann.size * 0.54) + "px \"Google Sans Flex\", sans-serif"
            ctx.textAlign = "center"
            ctx.textBaseline = "middle"
            ctx.fillText(String(ann.num), ann.x, ann.y + 0.5)
        }
        ctx.restore()
    }

    // --- Window Settings ---
    visible: root.host !== null && root.host.isOpen
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: root.windowNamespace
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: !root.visible || root.host?.closing || root.pointerMode ? WlrKeyboardFocus.None
        : (root.regionOnly && root.monitor === Hyprland.focusedMonitor) || (!root.regionOnly && root.monitor === Hyprland.focusedMonitor) ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.OnDemand
    mask: root.host !== null && root.host.closing ? emptyRegion : root.pointerMode ? toolbarRegion : null

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    onVisibleChanged: {
        if (root.visible) {
            root.resetSessionState()
            fadeRoot.forceActiveFocus()
            Hyprland.refreshToplevels()
            const initMode = (root.host && (root.host.currentMode === 2 || root.host.currentMode === 3)) ? 1 : 0
            root.setMode(root.liveDrawing ? 1 : initMode)
            if (root.liveDrawing) root.setDrawTool("pen")
        }
    }

    onWidthChanged: {
        if (!root.visible) return
        if (root.pickerMode === 1) {
            root.targetW = root.width
        } else if (!root.selectionLocked) {
            root.refreshClients()
            root.checkClientRects(inputArea.mouseX, inputArea.mouseY)
        }
    }

    onHeightChanged: {
        if (!root.visible) return
        if (root.pickerMode === 1) {
            root.targetH = root.height
        } else if (!root.selectionLocked) {
            root.refreshClients()
            root.checkClientRects(inputArea.mouseX, inputArea.mouseY)
        }
    }

    Connections {
        function onRawEvent(event) {
            if (!root.visible || !root.snapWindows || root.pickerMode !== 0 || root.selectionLocked)
                return
            if (event.name === "openwindow" || event.name === "closewindow" || event.name === "movewindowv2" || event.name === "fullscreen" || event.name === "activewindowv2" || event.name === "workspace" || event.name === "workspacev2" || event.name === "activespecial" || event.name === "activespecialv2") {
                Hyprland.refreshToplevels()
                root.refreshClients()
            }
        }
        target: Hyprland
    }

    Region { id: emptyRegion }
    Region { id: toolbarRegion; item: topBar }

    Behavior on animX {
        enabled: !root.interacting && root.pickerMode === 0
        MatusAnim { type: MatusAnim.FastEffects }
    }
    Behavior on animY {
        enabled: !root.interacting && root.pickerMode === 0
        MatusAnim { type: MatusAnim.FastEffects }
    }
    Behavior on animW {
        enabled: !root.interacting && root.pickerMode === 0
        MatusAnim { type: MatusAnim.FastEffects }
    }
    Behavior on animH {
        enabled: !root.interacting && root.pickerMode === 0
        MatusAnim { type: MatusAnim.FastEffects }
    }

    Item {
        id: fadeRoot
        anchors.fill: parent
        focus: true
        opacity: (root.host !== null && root.host.isOpen && root.backdropReady && !root.host.closing) ? 1 : 0

        Behavior on opacity {
            MatusAnim { type: MatusAnim.FastEffects }
        }

        Keys.onPressed: event => { event.accepted = root.handleKey(event) }

        // --- Backdrop Layer (frozen PNG preferred for crisp live pixelate/blur previews) ---
        Item {
            id: backdropContainer
            anchors.fill: parent

            Image {
                id: frozenImg
                onStatusChanged: if (status === Image.Error && root.useFrozenFile) root.cancelled()
                anchors.fill: parent
                visible: root.useFrozenFile
                source: root.useFrozenFile ? ("file://" + String(root.host.frozenPath)) : ""
                fillMode: Image.Stretch
                asynchronous: false
                cache: false
                smooth: false
            }

            ScreencopyView {
                id: freezeFrameItem
                anchors.fill: parent
                visible: root.freezeFrame && !root.useFrozenFile
                captureSource: (root.freezeFrame && !root.useFrozenFile && root.host !== null && root.host.isOpen) ? root.screen : null
                live: false
            }
        }

        // --- Live Redaction Previews (pixelate + blur) ---
        Repeater {
            model: root.regionOnly ? [] : root.redactionItems
            delegate: Item {
                id: redactDelegate
                required property var modelData
                readonly property real rx: Math.max(0, Math.min(modelData.x, modelData.x + modelData.w))
                readonly property real ry: Math.max(0, Math.min(modelData.y, modelData.y + modelData.h))
                readonly property real rw: Math.max(1, Math.min(root.width - rx, Math.abs(modelData.w)))
                readonly property real rh: Math.max(1, Math.min(root.height - ry, Math.abs(modelData.h)))
                readonly property real strength: Math.max(0.05, Math.min(1.0, modelData.strength || 0.55))
                readonly property int pixelBlock: Math.max(4, Math.round(4 + strength * 28))

                x: rx
                y: ry
                width: rw
                height: rh
                clip: true
                z: 4

                ShaderEffectSource {
                    id: redactSrc
                    anchors.fill: parent
                    sourceItem: backdropContainer
                    sourceRect: Qt.rect(redactDelegate.rx, redactDelegate.ry, redactDelegate.rw, redactDelegate.rh)
                    live: false
                    hideSource: false
                    smooth: redactDelegate.modelData.type === "blur"
                    textureSize: redactDelegate.modelData.type === "pixelate"
                        ? Qt.size(Math.max(1, Math.round(redactDelegate.rw / redactDelegate.pixelBlock)), Math.max(1, Math.round(redactDelegate.rh / redactDelegate.pixelBlock)))
                        : Qt.size(Math.max(1, Math.round(redactDelegate.rw)), Math.max(1, Math.round(redactDelegate.rh)))
                    visible: redactDelegate.modelData.type === "pixelate"
                }

                MultiEffect {
                    anchors.fill: parent
                    visible: redactDelegate.modelData.type === "blur"
                    source: redactSrc
                    blurEnabled: true
                    autoPaddingEnabled: false
                    blur: redactDelegate.strength
                    blurMax: 44
                }
            }
        }

        // The native renderer is loaded only for an actual frozen shot. Keep the
        // QML path for screencopy, OCR, and machines without the optional build.
        Loader {
            id: engine
            property bool ready: false
            anchors.fill: parent
            z: 8
            active: root.useFrozenFile && !root.regionOnly && root.engineUrl.toString() !== ""
            source: root.engineUrl
            onLoaded: {
                ready = item.loadFrame(String(root.host.frozenPath))
                if (ready) item.document.tool = root.toolIndex
            }
            onItemChanged: if (!item) ready = false
        }
        Shape {
            z: 9
            id: markOutline
            visible: !!root.doc && root.doc.selected >= 0
            readonly property rect bounds: root.doc?.selectedBounds ?? Qt.rect(0,0,0,0)
            x: bounds.x - 12
            y: bounds.y - 12
            width: bounds.width + 24
            height: bounds.height + 24
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Theming.primary
                strokeWidth: 2
                strokeStyle: ShapePath.DashLine
                fillColor: "transparent"
                PathRectangle { radius: 12; width: markOutline.width; height: markOutline.height }
            }
        }

        // --- Live Vector Annotation Canvas ---
        Canvas {
            id: annotCanvas
            anchors.fill: parent
            z: 8
            visible: !root.regionOnly && !root.doc
            antialiasing: true
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                for (let i = 0; i < root.annotations.length; i++)
                    root.drawSingleAnnotation(ctx, root.annotations[i])
                if (root.draftAnn)
                    root.drawSingleAnnotation(ctx, root.draftAnn)
            }
        }

        SnipRegionSelection {
            anchors.fill: parent
            z: 33
            visible: root.pickerMode === 0
            rect: Qt.rect(root.animX, root.animY, root.animW, root.animH)
            empty: !root.hasSelection
            resizeMode: !root.regionOnly && root.selectionLocked && !root.textEditing
            onResizing: pressed => root.interacting = pressed
            onResized: (x, y, w, h) => root.lockCrop(x, y, w, h)
        }

        // --- Crosshair lines (move mode when hovering before locking selection) ---
        Rectangle {
            z: 18
            visible: root.crosshair && !root.interacting && inputArea.containsMouse && root.pickerMode === 0 && root.drawTool === "move" && !root.selectionLocked && !studioHeader.hovered && (root.host === null || !root.host.closing)
            opacity: 0.85
            x: inputArea.mouseX
            y: 0
            width: 1
            height: root.height
            color: Theming.primary
        }
        Rectangle {
            z: 18
            visible: root.crosshair && !root.interacting && inputArea.containsMouse && root.pickerMode === 0 && root.drawTool === "move" && !root.selectionLocked && !studioHeader.hovered && (root.host === null || !root.host.closing)
            opacity: 0.85
            x: 0
            y: inputArea.mouseY
            width: root.width
            height: 1
            color: Theming.primary
        }

        // Non-interactive keyboard cursor. It never enters the exported image.
        Item {
            visible: root.keyboardCursor && !root.textEditing
            z: 90
            x: root.penX - 10
            y: root.penY - 10
            width: 20
            height: 20
            Repeater {
                model: 4
                delegate: Item {
                    required property int index
                    anchors.fill: parent
                    rotation: index * 90
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 4
                        height: 8
                        color: root.draftAnn ? root.studioActiveBg : "white"
                        border.color: "#17171b"
                    }
                }
            }
        }

        // --- Canvas Pointer Input Area ---
        MouseArea {
            id: inputArea
            anchors.fill: parent
            z: 30
            hoverEnabled: true
            enabled: root.host !== null && !root.host.closing && root.backdropReady
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: {
                if (root.regionOnly || root.drawTool !== "move")
                    return root.drawTool === "text" ? Qt.IBeamCursor : Qt.CrossCursor
                if (root.pointInSelection(mouseX, mouseY)) return Qt.SizeAllCursor
                return Qt.CrossCursor
            }

            onEntered: {
                if (root.pickerMode === 0 && !pressed && !root.selectionLocked) {
                    root.refreshClients()
                    root.checkClientRects(mouseX, mouseY)
                }
            }

            onCanceled: root.cancelMark()
            onDoubleClicked: mouse => {
                if (root.doc && root.drawTool === "move") {
                    root.cancelMark()
                    root.doc.doubleClick(Qt.point(mouse.x, mouse.y))
                }
            }
            onPressed: function (mouse) {
                if (root.keyboardCursor && root.draftAnn) root.cancelMark()
                root.keyboardCursor = false
                root.showKeys = false
                root.windowIndex = -1
                if (mouse.button === Qt.RightButton) {
                    if (root.wheelOpen) {
                        root.wheelOpen = false
                    } else if (root.textEditing) {
                        root.cancelTextEdit()
                    } else {
                        root.cancelled()
                    }
                    return
                }

                if (root.wheelOpen) {
                    root.wheelOpen = false
                    return
                }
                if (root.textEditing) {
                    root.commitTextEdit()
                    return
                }

                root.interacting = true
                root.dragStartX = mouse.x
                root.dragStartY = mouse.y

                // OCR / Translate instant region pick
                if (root.regionOnly && !root.liveCrop) {
                    root.dragKind = "new"
                    root.targetX = mouse.x
                    root.targetY = mouse.y
                    root.targetW = 0
                    root.targetH = 0
                    return
                }

                if (root.selectionLocked && mouse.modifiers & Qt.ControlModifier) {
                    root.dragKind = "moveSel"
                    root.origX = root.targetX
                    root.origY = root.targetY
                    return
                }

                if (root.doc && root.drawTool === "move" && root.annotating) {
                    const point = Qt.point(mouse.x, mouse.y)
                    if (root.doc.shapeAt(point) >= 0) {
                        root.beginMark(mouse.x, mouse.y)
                        return
                    }
                    root.doc.deselect()
                }
                // Annotation tools
                if (root.drawTool !== "move") {
                    if (!root.hasSelection) root.setMode(1)
                    root.beginMark(mouse.x, mouse.y, !!(mouse.modifiers & Qt.ShiftModifier))
                    return
                }

                // Move / Select mode
                if (root.pickerMode === 1) {
                    root.interacting = false
                    return
                }

                if (root.pointInSelection(mouse.x, mouse.y)) {
                    root.dragKind = "moveSel"
                    root.origX = root.targetX
                    root.origY = root.targetY
                    return
                }

                root.dragKind = "new"
                root.origX = root.targetX
                root.origY = root.targetY
                if (!root.onClient) {
                    root.selectionLocked = false
                    root.targetX = mouse.x
                    root.targetY = mouse.y
                    root.targetW = 0
                    root.targetH = 0
                }
            }

            onPositionChanged: function (mouse) {
                if (!pressed) {
                    if (root.pickerMode === 0 && !root.selectionLocked && root.drawTool === "move") {
                        root.checkClientRects(mouse.x, mouse.y)
                    }
                    return
                }

                if (root.dragKind === "draw" && root.draftAnn) {
                    root.updateMark(mouse.x, mouse.y, !!(mouse.modifiers & Qt.ShiftModifier))
                    return
                }

                if (root.dragKind === "moveSel") {
                    const dx = mouse.x - root.dragStartX
                    const dy = mouse.y - root.dragStartY
                    root.targetX = Math.max(0, Math.min(root.width - root.targetW, root.origX + dx))
                    root.targetY = Math.max(0, Math.min(root.height - root.targetH, root.origY + dy))
                    return
                }

                if (root.dragKind === "new") {
                    const dx = Math.abs(mouse.x - root.dragStartX)
                    const dy = Math.abs(mouse.y - root.dragStartY)
                    if (dx > 4 || dy > 4 || !root.onClient) {
                        root.onClient = false
                        root.activeClient = null
                        root.targetX = Math.max(0, Math.min(root.dragStartX, mouse.x))
                        root.targetY = Math.max(0, Math.min(root.dragStartY, mouse.y))
                        root.targetW = Math.min(root.width - root.targetX, dx)
                        root.targetH = Math.min(root.height - root.targetY, dy)
                    }
                }
            }

            onReleased: function (mouse) {
                const kind = root.dragKind
                root.dragKind = ""
                root.interacting = false

                if (mouse.button === Qt.RightButton)
                    return

                if (kind === "draw" && root.draftAnn) {
                    if (root.drawTool !== "move" || mouse.x !== root.dragStartX || mouse.y !== root.dragStartY)
                        root.updateMark(mouse.x, mouse.y, !!(mouse.modifiers & Qt.ShiftModifier))
                    root.finishMark()
                    return
                }

                if (root.regionOnly) {
                    if (kind === "new") root.confirmRegion()
                    return
                }

                if (kind === "new") {
                    if (root.targetW >= 8 && root.targetH >= 8) {
                        root.selectionLocked = true
                    } else {
                        root.selectionLocked = false
                        root.targetW = 0
                        root.targetH = 0
                    }
                }
            }
        }

        // --- Inline Text Editor Overlay ---
        Rectangle {
            visible: root.textEditing
            z: 95
            // Keep the editor readable near edges without moving the exported label.
            readonly property real inset: root.textBgFill ? Math.max(9, root.textSize * 0.36) : 5
            x: Math.max(0, Math.min(root.width - width, root.textEditX - inset))
            y: Math.max(108, Math.min(root.height - height, root.textEditY - (root.textBgFill ? Math.max(5, root.textSize * 0.22) : 3)))
            width: Math.min(root.width, Math.max(96, inlineTextInput.contentWidth + 4 + inset * 2))
            height: inlineTextInput.contentHeight + (root.textBgFill ? Math.max(10, root.textSize * 0.44) : 6)
            radius: Math.max(6, root.textSize * 0.25)
            color: root.textBgFill ? (root.doc ? root.backgroundInk : "#141318") : "transparent"
            border.width: 1
            border.color: Theming.withAlpha(Theming.primary, 0.7)

            TextEdit {
                id: inlineTextInput
                anchors.centerIn: parent
                width: Math.max(1, parent.width - parent.inset * 2)
                clip: true
                font.family: "Google Sans Flex"
                font.pixelSize: root.textSize
                font.weight: Font.DemiBold
                color: root.activeColor
                selectByMouse: true
                Keys.onReturnPressed: event => { if (event.modifiers & Qt.ShiftModifier && root.doc) event.accepted = false; else root.commitTextEdit() }
                Keys.onEnterPressed: root.commitTextEdit()
                Keys.onEscapePressed: root.cancelTextEdit()
            }
        }

        // --- Screenshot Studio ---
        Item {
            id: studioHeader
            visible: (root.regionOnly && !root.liveCrop) || root.annotating
            anchors.topMargin: root.dragKind === "new" || root.dragKind === "moveSel" ? -height - 10 : root.barGap
            Behavior on anchors.topMargin { MatusAnim { type: MatusAnim.FastSpatial } }
            transformOrigin: Item.Top
            scale: Math.min(1, root.width / Math.max(1, width))
            z: 120
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.regionOnly ? regionHint.width : Math.max(topBar.width, subTray.width, wheelPopover.visible ? wheelPopover.width : 0)
            height: root.regionOnly
                ? regionHint.height
                : (topBar.height + (root.showSubTray ? subTray.height + (root.floating ? 6 : -1) : 0))
            readonly property bool hovered: topBarMa.containsMouse || subTrayMa.containsMouse

            // OCR/Translate top-attached hint pill (replaces old bottom pill)
            Item {
                id: regionHint
                visible: root.regionOnly
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                readonly property real shoulder: 14
                readonly property real bodyW: regionHintText.implicitWidth + 32
                readonly property real barH: 38
                width: bodyW + shoulder * 2
                height: barH

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: root.studioBg
                        strokeWidth: 0
                        startX: 0; startY: 0
                        PathArc { x: regionHint.shoulder; y: regionHint.shoulder; radiusX: regionHint.shoulder; radiusY: regionHint.shoulder; direction: PathArc.Clockwise }
                        PathLine { x: regionHint.shoulder; y: regionHint.barH - 14 }
                        PathArc { x: regionHint.shoulder + 14; y: regionHint.barH; radiusX: 14; radiusY: 14; direction: PathArc.Counterclockwise }
                        PathLine { x: regionHint.shoulder + regionHint.bodyW - 14; y: regionHint.barH }
                        PathArc { x: regionHint.shoulder + regionHint.bodyW; y: regionHint.barH - 14; radiusX: 14; radiusY: 14; direction: PathArc.Counterclockwise }
                        PathLine { x: regionHint.shoulder + regionHint.bodyW; y: regionHint.shoulder }
                        PathArc { x: regionHint.width; y: 0; radiusX: regionHint.shoulder; radiusY: regionHint.shoulder; direction: PathArc.Clockwise }
                        PathLine { x: 0; y: 0 }
                    }
                }

                Text {
                    id: regionHintText
                    anchors.centerIn: parent
                    text: "Drag or use arrows  ·  Ctrl + arrows to resize  ·  Enter to capture  ·  Esc to cancel"
                    font.family: "Google Sans Flex"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    renderType: Text.NativeRendering
                    color: root.studioText
                }
            }

            // Main capture and editor toolbar
            Item {
                id: topBar
                z: 2
                visible: !root.regionOnly
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                readonly property real shoulder: root.floating ? 0 : 18
                readonly property real cornerR: 18
                property real bodyW: topRow.implicitWidth + 28
                Behavior on bodyW { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                readonly property real barH: 48
                width: bodyW + shoulder * 2
                height: barH

                Rectangle {
                    visible: root.floating
                    anchors.fill: parent
                    radius: Math.min(22, height / 2)
                    color: root.studioBg
                }

                Shape {
                    visible: !root.floating
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: root.studioBg
                        strokeWidth: 0
                        startX: 0; startY: 0
                        PathArc { x: topBar.shoulder; y: topBar.shoulder; radiusX: topBar.shoulder; radiusY: topBar.shoulder; direction: PathArc.Clockwise }
                        PathLine { x: topBar.shoulder; y: topBar.barH - topBar.cornerR }
                        PathArc { x: topBar.shoulder + topBar.cornerR; y: topBar.barH; radiusX: topBar.cornerR; radiusY: topBar.cornerR; direction: PathArc.Counterclockwise }
                        PathLine { x: topBar.shoulder + topBar.bodyW - topBar.cornerR; y: topBar.barH }
                        PathArc { x: topBar.shoulder + topBar.bodyW; y: topBar.barH - topBar.cornerR; radiusX: topBar.cornerR; radiusY: topBar.cornerR; direction: PathArc.Counterclockwise }
                        PathLine { x: topBar.shoulder + topBar.bodyW; y: topBar.shoulder }
                        PathArc { x: topBar.width; y: 0; radiusX: topBar.shoulder; radiusY: topBar.shoulder; direction: PathArc.Clockwise }
                        PathLine { x: 0; y: 0 }
                    }
                }

                MouseArea {
                    id: topBarMa
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.AllButtons
                }

                RowLayout {
                    id: topRow
                    visible: root.annotating
                    opacity: Math.max(0, Math.min(1, (topBar.bodyW - implicitWidth + 64) / 92))
                    enabled: opacity > 0.9
                    anchors.centerIn: parent
                    spacing: 4

                    Repeater {
                        model: root.liveDrawing ? root.tools.slice(0, 9) : root.tools
                        delegate: StudioToolButton {
                            required property var modelData
                            iconName: root.liveDrawing && modelData.id === "move" ? "arrow_selector_tool" : modelData.icon
                            shortcut: modelData.key
                            Accessible.name: (root.liveDrawing && modelData.id === "move" ? "Interact with desktop" : modelData.name) + " (" + modelData.key + ")"
                            active: root.drawTool === modelData.id
                            onClicked: root.setDrawTool(modelData.id)
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 22
                        Layout.leftMargin: 5
                        Layout.rightMargin: 5
                        color: root.studioDivider
                    }

                    StudioToolButton {
                        iconName: "undo"
                        enabled: root.canUndo
                        onClicked: root.undoAnnotation()
                    }
                    StudioToolButton {
                        iconName: "redo"
                        enabled: root.canRedo
                        onClicked: root.redoAnnotation()
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 22
                        Layout.leftMargin: 5
                        Layout.rightMargin: 5
                        color: root.studioDivider
                    }

                    StudioToolButton {
                        iconName: "keyboard"
                        enabled: !root.pointerMode
                        active: root.showKeys
                        shortcut: "?"
                        Accessible.name: "Keyboard shortcuts"
                        onClicked: {
                            root.wheelOpen = false
                            root.showKeys = !root.showKeys
                        }
                    }
                    StudioToolButton {
                        iconName: "close"
                        onClicked: root.cancelled()
                    }

                    StudioActionPill {
                        visible: root.liveDrawing
                        label: "Clear"
                        iconName: "delete_sweep"
                        enabled: root.hasMarks
                        onClicked: root.clearAnnotations()
                    }
                    StudioActionPill {
                        visible: !root.liveDrawing
                        Layout.leftMargin: 2
                        iconName: "content_copy"
                        label: "Copy"
                        enabled: root.hasSelection && root.backdropReady
                        primary: true
                        onClicked: root.buildExportJob(false)
                    }

                    StudioActionPill {
                        Layout.leftMargin: 2
                        iconName: "check"
                        visible: !root.liveDrawing
                        label: "Save"
                        enabled: root.hasSelection && root.backdropReady
                        primary: false
                        onClicked: root.buildExportJob(true)
                    }
                }
            }

            // Contextual tray
            Item {
                id: subTray
                opacity: root.showSubTray ? 1 : 0
                visible: opacity > 0
                enabled: root.showSubTray
                Behavior on opacity { NumberAnimation { duration: 130 } }
                anchors.top: topBar.bottom
                anchors.topMargin: root.floating ? 6 - (1 - opacity) * 6 : -1 - (1 - opacity) * height
                anchors.horizontalCenter: parent.horizontalCenter
                readonly property real shoulder: root.floating ? 0 : 14
                readonly property real cornerR: 14
                readonly property real bodyW: root.wheelOpen ? wheelPopover.implicitWidth + 28 : root.showKeys ? topBar.bodyW - 48 : Math.max(196, subTrayContent.implicitWidth + 28)
                readonly property real barH: root.wheelOpen ? wheelPopover.implicitHeight + 16 : root.showKeys ? 92 : 48
                width: bodyW + shoulder * 2
                height: barH

                Rectangle {
                    visible: root.floating
                    anchors.fill: parent
                    radius: Math.min(22, height / 2)
                    color: root.studioBg
                }

                Shape {
                    visible: !root.floating
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: root.studioBg
                        strokeWidth: 0
                        startX: 0; startY: 0
                        PathArc { x: subTray.shoulder; y: subTray.shoulder; radiusX: subTray.shoulder; radiusY: subTray.shoulder; direction: PathArc.Clockwise }
                        PathLine { x: subTray.shoulder; y: subTray.barH - subTray.cornerR }
                        PathArc { x: subTray.shoulder + subTray.cornerR; y: subTray.barH; radiusX: subTray.cornerR; radiusY: subTray.cornerR; direction: PathArc.Counterclockwise }
                        PathLine { x: subTray.shoulder + subTray.bodyW - subTray.cornerR; y: subTray.barH }
                        PathArc { x: subTray.shoulder + subTray.bodyW; y: subTray.barH - subTray.cornerR; radiusX: subTray.cornerR; radiusY: subTray.cornerR; direction: PathArc.Counterclockwise }
                        PathLine { x: subTray.shoulder + subTray.bodyW; y: subTray.shoulder }
                        PathArc { x: subTray.width; y: 0; radiusX: subTray.shoulder; radiusY: subTray.shoulder; direction: PathArc.Clockwise }
                        PathLine { x: 0; y: 0 }
                    }
                }

                MouseArea {
                    id: subTrayMa
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.AllButtons
                }

                GridLayout {
                    visible: root.showKeys
                    anchors.centerIn: parent
                    columns: 3
                    columnSpacing: 24
                    rowSpacing: 6
                    Repeater {
                        model: root.liveDrawing ? [
                            ["Tab", "Next tool"], ["Arrows", "Move pen"], ["Space", "Start / finish mark"],
                            ["M", "Use desktop"], ["1–4 / W", "Color / wheel"], ["− / +", "Size"],
                            ["Delete", "Clear"], ["Ctrl + Z / Y", "Undo / redo"], ["Esc", "Exit"]
                        ] : [
                            ["Tab", "Cycle windows"], ["Arrows", "Move crop / pen"], ["Space", "Start / finish mark"],
                            ["F", "Full screen"], ["Ctrl / Alt + ↑↓←→", "Resize edges"], ["1–4 / W", "Color / wheel"],
                            ["Enter", "Copy"], ["Shift + ↑↓←→", "Fast move"], ["− / +", "Size / strength"],
                            ["Shift + Enter", "Save"], ["Ctrl + Z / Y", "Undo / redo"], ["G", "Fill / text backing"]
                        ]
                        delegate: Row {
                            required property var modelData
                            spacing: 8
                            Text {
                                text: modelData[0]
                                color: root.studioActiveBg
                                font.family: "Google Sans Flex"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: modelData[1]
                                color: root.studioText
                                font.family: "Google Sans Flex"
                                font.pixelSize: 12
                            }
                        }
                    }
                }
                RowLayout {
                    id: subTrayContent
                    visible: !root.showKeys && !root.wheelOpen
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 0
                    spacing: 8

                    Text {
                        visible: root.saveError !== ""
                        text: root.saveError
                        color: Theming.error
                    }
                    Text {
                        visible: root.keyboardCursor && !root.wheelOpen
                        text: root.textEditing ? "Enter  ·  Done" : root.draftAnn ? "Space  ·  Finish" : "Space  ·  Place"
                        color: root.studioSubtext
                        font.family: "Google Sans Flex"
                        font.pixelSize: 11
                    }
                    // --- Move / Mode Controls ---
                    RowLayout {
                        visible: root.drawTool === "move"
                        spacing: 6

                        StudioModeChip {
                            iconName: "crop"
                            label: "Area"
                            active: root.pickerMode === 0
                            onClicked: root.setMode(0)
                        }
                        StudioModeChip {
                            iconName: "fullscreen"
                            label: "Fullscreen"
                            active: root.pickerMode === 1
                            onClicked: root.setMode(1)
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 16
                            color: root.studioDivider
                        }

                        Text {
                            text: root.pickerMode === 1
                                ? (Math.round(root.width * root.scaleX) + " × " + Math.round(root.height * root.scaleY))
                                : (root.targetW >= 8 && root.targetH >= 8
                                    ? (Math.round(root.targetW * root.scaleX) + " × " + Math.round(root.targetH * root.scaleY))
                                    : "Drag to select")
                            font.family: Theming.fontFamilyMono
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            renderType: Text.NativeRendering
                            color: root.studioSubtext
                        }

                        Rectangle {
                            visible: root.hasMarks
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 16
                            color: root.studioDivider
                        }

                        Text {
                            text: root.selectionLocked ? "↑↓←→  Move   ·   Ctrl  Resize" : "Tab  ·  Windows"
                            font.family: "Google Sans Flex"
                            color: root.studioSubtext
                            font.pixelSize: 11
                        }
                        StudioModeChip {
                            visible: root.hasMarks
                            iconName: "delete_sweep"
                            label: "Clear"
                            active: false
                            onClicked: root.clearAnnotations()
                        }
                    }

                    ToolGlyph {
                        visible: !!root.doc && (root.drawTool === "text" || root.drawTool === "step")
                        text: "format_color_text"
                    }
                    InkChoices { visible: root.toolHasColor }
                    StudioToolButton {
                        visible: root.toolIsShape || root.drawTool === "text"
                        iconName: "texture"
                        Accessible.name: "Fill background"
                        active: root.toolIsShape ? root.shapeFilled : root.textBgFill
                        onClicked: {
                            if (root.toolIsShape) root.shapeFilled = !root.shapeFilled
                            else root.textBgFill = !root.textBgFill
                        }
                    }
                    ToolGlyph { visible: bgInks.visible; text: "format_color_fill" }
                    InkChoices {
                        id: bgInks
                        background: true
                        visible: !!root.doc && (root.drawTool === "step" || (root.drawTool === "text" && root.textBgFill))
                    }
                    RowLayout {
                        visible: root.toolIsStroke && !(root.toolIsShape && root.shapeFilled)
                        ToolGlyph { text: "line_weight" }
                        StudioSlider {
                            from: 1; to: 10; stepSize: 1
                            value: root.strokeWidth
                            onMoved: v => root.strokeWidth = v
                        }
                    }
                    RowLayout {
                        visible: !!root.doc && (root.drawTool === "rect" || (root.drawTool === "text" && root.textBgFill))
                        ToolGlyph { text: "rounded_corner" }
                        StudioSlider {
                            from: 0; to: 20; stepSize: 1
                            value: root.cornerSize
                            onMoved: v => root.cornerSize = v
                        }
                    }
                    RowLayout {
                        visible: root.drawTool === "step" || root.drawTool === "text"
                        ToolGlyph { text: "format_size" }
                        StudioSlider {
                            readonly property bool counter: root.drawTool === "step"
                            from: counter ? 20 : 8
                            to: counter ? 48 : 96
                            stepSize: 1
                            value: counter ? root.stepSize : root.textSize
                            onMoved: v => { if (counter) root.stepSize = v; else root.textSize = v }
                        }
                        Text {
                            visible: root.drawTool === "step"
                            color: root.studioText
                            text: root.doc ? root.doc.nextCounter : root.stepCounter
                        }
                    }
                    RowLayout {
                        visible: root.toolIsRedact
                        ToolGlyph { text: "wand_shine" }
                        StudioSlider {
                            from: 0.1; to: 1; stepSize: 0.05
                            value: root.redactStrength
                            onMoved: v => root.redactStrength = v
                        }
                    }
                }
            }

            SnipColorWheel {
                id: wheelPopover
                visible: !root.regionOnly && root.wheelOpen && root.toolHasColor
                anchors.top: subTray.top
                anchors.topMargin: 8
                anchors.horizontalCenter: parent.horizontalCenter
                selectedColor: root.pickingBackground ? root.backgroundInk : root.activeColor
                recentColors: root.recentColors
                onColorPicked: function (col) {
                    if (root.pickingBackground) root.backgroundInk = col
                    else root.activeColor = col

                }
                onCommitted: col => root.rememberColor(col)
                onClosed: root.wheelOpen = false
            }
        }
    }

    // --- Inline Studio Controls ---
    component ToolGlyph: Text {
        font.family: Theming.fontFamilyIcon
        font.pixelSize: 18
        color: root.studioText
    }

    component InkChoices: RowLayout {
        id: inks
        property bool background: false
        readonly property color ink: background ? root.backgroundInk : root.activeColor
        spacing: 4
        Repeater {
            model: inks.background ? [Theming.surface, Qt.alpha(Theming.surfaceContainerHighest, 1), Theming.primaryContainer, Theming.errorContainer] : root.presetColors
            delegate: Item {
                id: chip
                required property color modelData
                readonly property bool chosen: Qt.colorEqual(inks.ink, modelData)
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                MaterialShape {
                    anchors.fill: parent
                    color: chip.modelData
                    shape: chip.chosen ? MaterialShape.Shape.VerySunny : MaterialShape.Shape.Circle
                }
                ToolGlyph {
                    anchors.centerIn: parent
                    visible: chip.chosen
                    text: "check"
                    color: chip.modelData.hslLightness > 0.55 ? "black" : "white"
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (inks.background) root.backgroundInk = chip.modelData
                        else root.activeColor = chip.modelData
                        root.wheelOpen = false
                    }
                }
            }
        }
        StudioToolButton {
            iconName: "more_horiz"
            Accessible.name: inks.background ? "Background color" : "Drawing color"
            active: root.wheelOpen && root.pickingBackground === inks.background
            onClicked: {
                const open = !active
                root.pickingBackground = inks.background
                wheelPopover.syncFromColor(inks.ink)
                root.wheelOpen = open
            }
        }
    }

    component StudioToolButton: Rectangle {
        id: tb
        property string shortcut: ""
        readonly property bool keyVisible: shortcut !== "" && (root.showKeys || tbMa.containsMouse)
        Accessible.role: Accessible.Button
        Accessible.onPressAction: tb.clicked()
        Text {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 4
            anchors.bottomMargin: 2
            text: tb.shortcut
            visible: tb.keyVisible
            color: tb.active ? root.studioActiveFg : root.studioSubtext
            font.pixelSize: 10
            font.weight: Font.DemiBold
        }
        property string iconName: ""
        property bool active: false
        signal clicked

        Layout.preferredWidth: 36
        Layout.preferredHeight: 32
        radius: ButtonShape.radius(height, tbMa.containsPress, tb.active)
        color: tb.active
            ? root.studioActiveBg
            : (tbMa.containsMouse && tb.enabled ? root.studioButtonHover : root.studioButtonBg)
        opacity: tb.enabled ? 1.0 : 0.36

        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on radius { NumberAnimation { duration: 120 } }

        Text {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: tb.keyVisible ? -3 : 0
            anchors.verticalCenterOffset: tb.keyVisible ? -2 : 0
            text: tb.iconName
            font.family: Theming.fontFamilyIcon
            font.pixelSize: 18
            font.variableAxes: tb.active ? ({ "FILL": 1 }) : ({})
            renderType: Text.NativeRendering
            color: tb.active ? root.studioActiveFg : root.studioText
        }

        MouseArea {
            id: tbMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: tb.enabled
            cursorShape: tb.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: tb.clicked()
        }
    }

    component StudioActionPill: Rectangle {
        id: ap
        opacity: enabled ? 1 : 0.45
        property string iconName: ""
        property string label: ""
        property bool primary: false
        signal clicked

        implicitWidth: 86
        Layout.preferredHeight: 32
        radius: ButtonShape.radius(height, apMa.containsPress, false)
        Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        color: ap.primary
            ? (apMa.containsMouse ? Qt.lighter(root.studioActiveBg, 1.08) : root.studioActiveBg)
            : (apMa.containsMouse ? root.studioButtonHover : Theming.mix(Theming.surfaceOn, root.studioBg, 0.14))

        Behavior on color { ColorAnimation { duration: 120 } }

        RowLayout {
            id: apRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                text: ap.iconName
                font.family: Theming.fontFamilyIcon
                font.pixelSize: 16
                renderType: Text.NativeRendering
                color: ap.primary ? root.studioActiveFg : root.studioText
            }
            Text {
                text: ap.label
                font.family: "Google Sans Flex"
                font.pixelSize: 13
                font.weight: Font.DemiBold
                renderType: Text.NativeRendering
                color: ap.primary ? root.studioActiveFg : root.studioText
            }
        }

        MouseArea {
            id: apMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ap.clicked()
        }
    }

    component StudioModeChip: Rectangle {
        id: mc
        property string iconName: ""
        property string label: ""
        property bool active: false
        signal clicked

        implicitWidth: mcRow.implicitWidth + 24
        Layout.preferredHeight: 32
        radius: ButtonShape.radius(height, mcMa.containsPress, mc.active)
        Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        color: mc.active
            ? root.studioActiveBg
            : (mcMa.containsMouse ? root.studioButtonHover : root.studioButtonBg)

        RowLayout {
            id: mcRow
            anchors.centerIn: parent
            spacing: 4
            Text {
                text: mc.iconName
                font.family: Theming.fontFamilyIcon
                font.pixelSize: 14
                font.variableAxes: mc.active ? ({ "FILL": 1 }) : ({})
                renderType: Text.NativeRendering
                color: mc.active ? root.studioActiveFg : root.studioText
            }
            Text {
                text: mc.label
                font.family: "Google Sans Flex"
                font.pixelSize: 13
                font.weight: Font.Medium
                renderType: Text.NativeRendering
                color: mc.active ? root.studioActiveFg : root.studioText
            }
        }

        MouseArea {
            id: mcMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mc.clicked()
        }
    }

    component StudioSlider: Item {
        id: ss
        property real from: 0
        property real to: 1
        property real stepSize: 0.1
        property real value: 0
        signal moved(real value)

        readonly property real visualPosition: (to > from) ? Math.max(0, Math.min(1, (value - from) / (to - from))) : 0

        Layout.preferredWidth: 108
        Layout.preferredHeight: 22

        function updateFromX(mx) {
            const usable = Math.max(1, ss.width - handleRect.width)
            const ratio = Math.max(0, Math.min(1, (mx - handleRect.width / 2) / usable))
            let next = ss.from + ratio * (ss.to - ss.from)
            if (ss.stepSize > 0)
                next = ss.from + Math.round((next - ss.from) / ss.stepSize) * ss.stepSize
            next = Math.max(ss.from, Math.min(ss.to, next))
            if (Math.abs(next - ss.value) > 0.0001) {
                ss.moved(next)
            }
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 6
            radius: 3
            color: Theming.withAlpha(Theming.surfaceOn, 0.16)

            Rectangle {
                width: ss.visualPosition * parent.width
                height: parent.height
                radius: 3
                color: root.studioActiveBg
            }
        }

        Rectangle {
            id: handleRect
            x: ss.visualPosition * (parent.width - width)
            anchors.verticalCenter: parent.verticalCenter
            width: 6
            height: 16
            radius: 3
            color: Theming.surfaceOn
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: function (mouse) { ss.updateFromX(mouse.x) }
            onPositionChanged: function (mouse) { if (pressed) ss.updateFromX(mouse.x) }
        }
    }
}
