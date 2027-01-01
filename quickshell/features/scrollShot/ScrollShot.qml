pragma ComponentBehavior: Bound
import "../../components" as Ui
import "../music" as Music
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../.."
import "../../modules/matusnip" as Matus

// Reuse LiveCrop's selector and the island's existing annotation hand-off.
// Only a deliberate Add takes another picture. The app keeps keyboard focus.
Item {
    id: shot
    anchors.fill: parent
    readonly property bool opened: root.activeMode === "scrollShot" && !root.recognitionLocked
    property int count: 0
    property int pixels: 0
    property string error: ""
    property string geometry: ""
    property string operation: ""
    property bool complete: false
    readonly property bool busy: operation !== ""

    function begin(): void {
        if (!opened || busy || worker.running || picker.running) return
        root.dismissScreenshotIsland()
        count = 0
        pixels = 0
        error = ""
        geometry = ""
        complete = false
        operation = "select"
        settle.restart()
    }
    function send(command: string): void {
        if (!opened || busy) return
        if (!worker.running) {
            begin()
            return
        }
        error = ""
        operation = command
        worker.write(command + "\n")
    }
    function acceptRegion(text: string): void {
        if (!opened || operation !== "select") return
        if (!text) {
            root.collapseToIdle()
            return
        }
        const [x, y, w, h] = text.split(" ").map(Number)
        const output = root.scrollShotScreen
        const center = output.x + output.width / 2
        const overlaps = x < center + root.targetWidth / 2 + 20 && x + w > center - root.targetWidth / 2 - 20
            && y < output.y + root.barTopGap + root.targetHeight + 6 && y + h > output.y
        if (!(w >= 90 && h >= 100) || overlaps) {
            error = overlaps ? "Select an area below the bar." : "Select a larger area."
            operation = ""
            return
        }
        geometry = x + "," + y + " " + w + "x" + h
        operation = "add"
        unmap.restart()
    }
    function receive(data): void {
        if (!opened) return
        operation = ""
        if (data.path) {
            complete = true
            root.triggerScreenshotHub(data.path)
            if (!data.copied) root.screenshotIslandStatus = "Saved · clipboard unavailable"
            return
        }
        count = data.count
        pixels = data.height
        error = data.error
    }
    function stop(): void {
        settle.stop()
        unmap.stop()
        operation = ""
        picker.running = false
        worker.running = false
    }
    Component.onCompleted: begin()
    onOpenedChanged: {
        if (opened) Qt.callLater(begin)
        else {
            stop()
            if (root.recognitionLocked) Qt.callLater(() => {
                if (root.activeMode === "scrollShot") root.collapseToIdle()
            })
        }
    }
    Timer {
        id: settle
        interval: 340
        onTriggered: if (shot.opened) picker.running = true
    }
    Process {
        id: picker
        command: ["sh", "-c", 'exec slurp "$@" </dev/null', "scroll-shot",
                  "-d", "-b", "#090b1166", "-c", Theme.accent.toString(),
                  "-s", "#00000000", "-w", "2", "-f", "%x %y %w %h"]
        stdout: StdioCollector {
            onStreamFinished: shot.acceptRegion(text.trim())
        }
    }
    Timer {
        id: unmap
        interval: 150
        onTriggered: if (shot.opened) worker.running = true
    }
    Process {
        id: worker
        command: ["python3", "-B", Quickshell.shellPath("scripts/scrollshot.py"), shot.geometry]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                if (line.trim()) shot.receive(JSON.parse(line))
            }
        }
        onExited: (code, status) => {
            if (shot.complete || !shot.opened) return
            shot.operation = ""
            if (!shot.error)
                shot.error = code === 0 ? "Session expired. Select again." : "Capture stopped. Try again."
            shot.count = 0
            shot.pixels = 0
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        spacing: 6
        Matus.MatusIcon {
            text: shot.error ? "info" : "screenshot_region"
            font.pixelSize: 21
            color: Theme.accent
            Layout.rightMargin: 4
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 1
            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: shot.count ? shot.count + (shot.count === 1 ? " capture" : " captures") + "  ·  " + shot.pixels + " px" : "Scrolling screenshot"
                color: Theme.text
                font.family: "Google Sans Flex"
                font.pixelSize: 14
            }
            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: shot.error || (shot.operation === "finish" ? "Saving…" : shot.operation === "add" ? "Matching…"
                    : !shot.count ? "Drag across the scrolling area" : "Scroll half a page, then add")
                color: shot.error ? Theme.accent : Theme.subtext
                font.family: "Google Sans Flex"
                font.pixelSize: 12
            }
        }
        Music.MusicIconButton {
            iconName: "undo"
            hint: "Remove the last capture"
            visible: shot.count > 1
            enabled: !shot.busy
            onClicked: shot.send("undo")
        }
        Ui.MusicActionButton {
            visible: shot.count > 0 || !!shot.error
            enabled: !shot.busy
            text: shot.count ? "Add" : "Select again"
            iconName: shot.count ? "add" : "crop_free"
            active: !shot.count
            onClicked: shot.send("add")
        }
        Ui.MusicActionButton {
            text: "Finish"
            active: true
            enabled: !shot.busy
            visible: shot.count > 0
            onClicked: shot.send("finish")
        }
        Music.MusicIconButton {
            iconName: "close"
            hint: "Discard capture"
            enabled: shot.operation !== "finish"
            onClicked: root.collapseToIdle()
        }
    }
}
