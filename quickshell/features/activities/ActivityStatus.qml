import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import qs

Item {
    id: status
    signal phoneReceived(var receipt)
    property var transfers: []
    property string folder: ""
    property int cursor: 0
    required property var notices
    required property bool stopwatchActive
    required property bool stopwatchRunning
    required property string stopwatchTime
    required property bool legacyTimer
    required property string legacyTime
    required property bool shown

    function bytes(value) {
        const units = ["B", "KB", "MB", "GB", "TB"]
        let i = 0
        while (value >= 1024 && i < units.length - 1) { value /= 1024; ++i }
        return value.toFixed(i && value < 10 ? 1 : 0) + " " + units[i]
    }

    Process {
        id: monitor
        command: ["python3", Quickshell.shellPath("scripts/live_transfers.py")]
        running: true
        stdout: SplitParser {
            onRead: line => {
                try {
                    const data = JSON.parse(line)
                    if (data.phoneReceipt) {
                        status.phoneReceived(data.phoneReceipt)
                        return
                    }
                    status.folder = data.folder
                    status.transfers = data.rows
                } catch (e) { console.warn("Invalid activity update") }
            }
        }
        onExited: {
            status.transfers = []
            retry.restart()
        }
    }
    Timer { id: retry; interval: 15000; onTriggered: monitor.running = true }

    readonly property var downloads: transfers.map(t => {
        const speed = t.speed > 0 ? bytes(t.speed) + "/s" : ""
        const value = t.progress >= 0 ? Math.min(99, Math.round(t.progress * 100)) + "%" : "Downloading"
        return {title:t.title, speed, received: t.size > 0 ? bytes(t.size) : "", glyph:t.app ? "sync" : "download", value:value,
            info:[t.app ? "App progress" : "Download", speed].filter(Boolean).join(" · "),
            progress:t.progress, mode:t.app ? "app" : "folder"}
    })
    readonly property var clocks: {
        const out = []
        for (const t of Chrono.timers) {
            const left = Chrono.remaining(t)
            if (left <= 0) continue
            out.push({title:t.label || "Timer", glyph:"hourglass_top", value:Chrono.countdown(left),
                info:t.running ? "Timer" : "Paused", progress:1-left/Math.max(1,t.total),
                mode:"timer", timerId:t.id, playing:t.running})
        }
        if (Chrono.pomoActive) out.push({title:Chrono.phaseLabel(Chrono.pomoPhase), glyph:"timelapse",
            value:Chrono.countdown(Chrono.pomoRemaining), info:Chrono.pomoRunning ? "Pomodoro" : "Paused",
            progress:1-Chrono.pomoRemaining/Math.max(1,Chrono.pomoTotal), mode:"pomodoro", playing:Chrono.pomoRunning})
        if (legacyTimer && !out.length) out.push({title:"Timer",glyph:"hourglass_top",value:legacyTime,info:"Countdown",mode:"timer",progress:-1})
        if (stopwatchActive) out.push({title:"Stopwatch", glyph:"timer", value:stopwatchTime,
            info:stopwatchRunning ? "Running" : "Paused", mode:"stopwatch", progress:-1, playing:Chrono.swActive ? stopwatchRunning : undefined})
        return out
    }
    readonly property var recording: root.isScreenRecording ? [{
        title:"Screen recording", glyph:"radio_button_checked", value:root.formatRecTime(root.screenRecordSeconds),
        info:root.isScreenRecordingPaused ? "Paused" : "Recording", progress:-1, mode:"recorder", playing:!root.isScreenRecordingPaused
    }] : []
    readonly property var items: downloads.filter(t => t.progress >= 0)
        .concat(notices ?? [], recording, downloads.filter(t => t.progress < 0), clocks)
    // Only filter the bar. The panel keeps every active transfer and its actions.
    property var hiddenTransfers: []
    function transferKey(item) {
        if (item?.mode === "notification") return "notice:" + item.record.notificationId
        if (item?.mode === "folder" || item?.mode === "app") return item.mode + ":" + item.title
        return ""
    }
    readonly property var transferKeys: items.map(transferKey).filter(key => key !== "")
    function isClock(item) {
        return item?.mode === "timer" || item?.mode === "pomodoro" || item?.mode === "stopwatch"
    }
    readonly property var bubbleItems: items.filter(item => !(Prefs.clockInBar && isClock(item)) && !hiddenTransfers.includes(transferKey(item)))
    readonly property bool transfersHidden: transferKeys.length > 0 && transferKeys.every(key => hiddenTransfers.includes(key))
    function toggleIndicators() {
        hiddenTransfers = transfersHidden ? [] : transferKeys.slice()
        cursor = 0
    }
    onTransferKeysChanged: {
        if (hiddenTransfers.length)
            hiddenTransfers = hiddenTransfers.filter(key => transferKeys.includes(key))
    }
    readonly property bool grouped: bubbleItems.length > 1 || !!transferKey(bubbleItems[0]) || isClock(bubbleItems[0])
    readonly property var current: bubbleItems[cursor] ?? null
    onGroupedChanged: cursor = 0
    onHoveredChanged: {
        if (hovered) resetSelection.stop()
        else resetSelection.restart()
    }
    Timer { id: resetSelection; interval: 3500; onTriggered: status.cursor = 0 }
    onBubbleItemsChanged: if (cursor >= bubbleItems.length) cursor = 0

    function open(item) {
        if (!item) return
        switch (item.mode) {
        case "folder":
            root.collapseToIdle()
            Quickshell.execDetached(["xdg-open", folder])
            break
        case "app":
            root.switchMode("taskmanager", true)
            break
        case "notification":
            root.collapseToIdle()
            root.openNotification(item.record)
            break
        case "recorder": root.switchMode("recorder", true); break
        default: root.openClockTab(item.mode === "stopwatch" ? "stopwatch" : "timer")
        }
    }
    function toggle(item) {
        switch (item.mode) {
        case "recorder": root.togglePauseRecording(); break
        case "timer": Chrono.toggle(item.timerId); break
        case "pomodoro": Chrono.pomoToggle(); break
        case "stopwatch": Chrono.swToggle(); break
        }
    }

    readonly property bool hovered: hover.containsMouse
    readonly property bool unknown: current?.mode === "folder" && current.progress < 0
    readonly property bool clockFace: isClock(current)
    readonly property real fraction: current?.mode === "stopwatch" && Chrono.swActive
        ? (Math.floor(Chrono.swElapsed / 1000) % 60) / 60 : current?.progress ?? -1
    readonly property color accent: clockFace ? Theme.toneFor("time").accent : current?.mode === "recorder" ? Theme.colors.error : Theme.accent
    readonly property string reading: transferKey(current) ? "" : (current?.value ?? "")
    implicitWidth: content.implicitWidth + (clockFace ? 11 : reading || bubbleItems.length > 1 ? 16 : 8)
    width: implicitWidth
    height: clockFace ? 28 : 32
    opacity: shown && grouped ? 1 : 0
    visible: opacity > 0.001
    enabled: shown && grouped
    scale: hover.pressed ? 0.95 : 0.92 + opacity * 0.08
    transformOrigin: Item.Left
    Behavior on scale { NumberAnimation { duration: Theme.ms(110) } }
    Behavior on opacity { NumberAnimation { duration: Theme.ms(165); easing.type: Easing.OutCubic } }
    Behavior on width { NumberAnimation { duration: Theme.ms(190); easing.type: Easing.OutCubic } }

    property color surface: Qt.tint(root.notchSurfaceColor,
        Qt.alpha(accent, hover.pressed ? 0.19 : hover.containsMouse ? 0.13 : clockFace ? 0 : 0.045))
    Behavior on surface { ColorAnimation { duration: Theme.ms(120) } }

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: status.clockFace ? status.height / 2 : 0
        radius: height / 2
        topLeftRadius: status.clockFace ? 0 : radius
        bottomLeftRadius: topLeftRadius
        color: status.surface
    }
    Row {
        id: content
        anchors.left: parent.left
        anchors.leftMargin: status.clockFace ? 0 : 4
        anchors.verticalCenter: parent.verticalCenter
        spacing: 7
        Item {
            width: status.clockFace ? status.height : 24
            height: width
            anchors.verticalCenter: parent.verticalCenter

            // Miniature of the Today dial. Only the hand changes each second.
            Rectangle {
                anchors.centerIn: parent
                visible: status.clockFace
                width: parent.width
                height: width
                radius: width / 2
                color: status.accent
                Item {
                    anchors.fill: parent
                    visible: status.current?.playing !== false
                    rotation: status.fraction * 360
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.verticalCenter
                        anchors.bottomMargin: -1
                        width: 2
                        height: 10
                        radius: 1
                        antialiasing: true
                        color: Theme.toneFor("time").onAccent
                    }
                }
                Rectangle {
                    anchors.centerIn: parent
                    visible: status.current?.playing !== false
                    width: 4
                    height: width
                    radius: 2
                    color: Theme.toneFor("time").onAccent
                }
                Row {
                    anchors.centerIn: parent
                    visible: status.current?.playing === false
                    spacing: 3
                    Repeater {
                        model: 2
                        Rectangle { width: 3; height: 12; radius: 1.5; color: Theme.toneFor("time").onAccent }
                    }
                }
            }
            Shape {
                id: dial
                anchors.fill: parent
                visible: !status.clockFace && (status.unknown || status.fraction >= 0)
                preferredRendererType: Shape.CurveRenderer
                property real sweep: status.unknown ? 100 : 360 * Math.max(0, Math.min(1, status.fraction))
                Behavior on sweep { enabled: status.current?.mode !== "stopwatch" || status.fraction > 0; NumberAnimation { duration: Theme.ms(340); easing.type: Easing.OutCubic } }
                RotationAnimator on rotation {
                    running: status.unknown && status.visible
                    from: 0; to: 360; duration: 1200; loops: Animation.Infinite
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeWidth: 2.2
                    strokeColor: Qt.alpha(status.accent, 0.22)
                    PathAngleArc { centerX: 12; centerY: 12; radiusX: 10.5; radiusY: 10.5; startAngle: -90; sweepAngle: 360 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeWidth: dial.sweep > 0 ? 2.2 : 0
                    strokeColor: status.accent
                    capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: 12; centerY: 12; radiusX: 10.5; radiusY: 10.5; startAngle: -90; sweepAngle: dial.sweep }
                }
            }
            Text {
                anchors.centerIn: parent
                visible: !status.clockFace
                text: status.current?.mode === "folder" ? "arrow_downward" : status.current?.glyph ?? ""
                font.family: Theme.fontFamilyIcon
                font.pixelSize: dial.visible ? 14 : 19
                color: status.accent
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: text.length > 0
            text: status.reading
            horizontalAlignment: Text.AlignHCenter
            width: Math.max(28, implicitWidth)
            font.family: "Google Sans Flex"
            font.pixelSize: status.clockFace ? 14 : 12
            font.features: ({ "tnum": 1 })
            font.weight: status.clockFace ? Font.Medium : Font.DemiBold
            color: status.clockFace ? (Theme.colors.text_primary ?? Theme.text) : Theme.text
            renderType: Text.NativeRendering
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: status.bubbleItems.length > 1
            width: extra.implicitWidth + 10
            height: 19
            radius: 10
            color: Theme.primaryContainer
            Text {
                id: extra
                anchors.centerIn: parent
                text: "+" + (status.bubbleItems.length - 1)
                font.family: "Google Sans Flex"
                font.pixelSize: 11
                color: Theme.fgPrimaryContainer
            }
        }
    }
    MouseArea {
        id: hover
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        onClicked: status.clockFace && status.bubbleItems.length === 1 ? status.open(status.current) : root.switchMode("activities", true)
        onWheel: event => {
            const count = status.bubbleItems.length
            if (count > 1 && event.angleDelta.y)
                status.cursor = (status.cursor + (event.angleDelta.y < 0 ? 1 : -1) + count) % count
        }
    }
}
