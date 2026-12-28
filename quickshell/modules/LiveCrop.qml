pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services
import "../"
import "CropGeometry.js" as Geometry
import "matusnip" as Matus

// Like WindowSwitcher, this lives inside the island's reveal frame. Only the
// selection and one cropped still survive closing the panel, never a stream.
Item {
    id: page
    required property bool expanded
    required property bool locked
    required property bool canSelect
    signal requested()
    signal dismissed()
    property var selection: null
    property var still: null
    property string error: ""
    property bool temporary: false
    property bool reopen: false
    readonly property bool choosing: delay.running || picker.running
    readonly property bool available: selection !== null
    readonly property var windowHandle: available ? ToplevelManager.toplevels.values.find(
        w => w === selection.window) ?? null : null
    readonly property var client: expanded && available ? HyprlandData.windowList.find(
        c => Geometry.address(c.address) === selection.address) : null
    readonly property bool onScreen: !!client && Geometry.intersects(client, HyprlandData.monitors)
    readonly property bool fresh: expanded && stream.item?.ready === true
    readonly property real fit: available ? Math.min(1.5, 640 / selection.width, 370 / selection.height) : 1
    implicitWidth: available ? Math.max(352, Math.round(selection.width * fit) + 28) : 404
    implicitHeight: available ? Math.max(90, Math.round(selection.height * fit)) + 68 : 152

    function clear(): void {
        stream.active = false
        selection = null
        still = null
        error = ""
        temporary = false
    }
    function peek(): void {
        if (locked || choosing || temporary) return
        if (expanded) { dismissed(); return }
        if (!available) { choose(); return }
        temporary = true
        requested()
    }
    function release(): void {
        if (temporary && expanded) dismissed()
        temporary = false
    }
    function choose(): void {
        if (locked || choosing) return
        delay.interval = expanded || !canSelect ? 310 : 30
        reopen = expanded && !temporary
        error = ""
        dismissed()
        delay.restart()
    }
    function finish(rect: string): void {
        if (locked || !canSelect) return
        if (!rect) {
            if (reopen) requested()
            return
        }
        const next = Geometry.select(rect.split(/\s+/).map(Number), HyprlandData.windowList, HyprlandData.monitors)
        const win = next && ToplevelManager.toplevels.values.find(
            w => Geometry.address(w?.HyprlandToplevel?.address) === next.address)
        if (win) {
            clear()
            next.window = win
            selection = next
        } else {
            error = "Select an area inside a visible app window."
            if (available) errorTimeout.restart()
        }
        requested()
    }
    onWindowHandleChanged: if (!windowHandle && available) Qt.callLater(sourceClosed)
    function sourceClosed(): void {
        if (windowHandle || !available) return
        clear()
        error = "The source window closed. Select another area."
    }
    Timer { id: errorTimeout; interval: 2400; onTriggered: if (page.available) page.error = "" }
    onLockedChanged: if (locked) {
        delay.stop()
        picker.running = false
        clear()
        if (expanded) dismissed()
    }
    Timer {
        id: delay
        interval: 310
        onTriggered: {
            if (page.locked || !page.canSelect) return
            HyprlandData.updateWindowList()
            HyprlandData.updateMonitors()
            picker.running = true
        }
    }
    Process {
        id: picker
        // As in screenshot_hub.sh, slurp treats a pipe as a list of rectangles.
        command: ["sh", "-c", 'exec slurp "$@" </dev/null', "live-crop",
                  "-d", "-b", "#090b1166", "-c", Theme.accent.toString(),
                  "-s", "#00000000", "-w", "2", "-f", "%x %y %w %h"]
        stdout: StdioCollector {
            onStreamFinished: page.finish(text.trim())
        }
    }

    // The compositor can stop exporting a window on another workspace. Keep
    // only the rendered crop in RAM and never redirect capture to the screen.
    function remember(): void {
        const view = stream.item
        const source = selection
        if (!view?.ready || !source || !view.width || !view.height) return
        view.grabToImage(result => {
            if (source === page.selection && !page.locked && result) page.still = result
        })
    }
    function startStream(): void {
        if (!expanded || !windowHandle || locked) return
        recheck.stop()
        stream.active = false
        stream.active = true
    }
    onExpandedChanged: {
        if (expanded) {
            HyprlandData.updateWindowList()
            Qt.callLater(startStream)
        } else {
            temporary = false
            remember()
        }
    }
    // Hyprland can export some off-workspace clients. Probe the same window
    // after a visibility change instead of assuming it has stopped updating.
    onOnScreenChanged: if (expanded && stream.active) {
        remember()
        recheck.restart()
    }
    Timer { id: recheck; interval: 100; onTriggered: page.startStream() }
    Timer {
        interval: 1500
        running: page.expanded && !!page.windowHandle && !page.fresh
        repeat: true
        onTriggered: page.startStream()
    }
    onVisibleChanged: if (!visible) stream.active = false

    component Label: Text {
        textFormat: Text.PlainText
        font.family: "Google Sans Flex"
        font.weight: Font.Normal
        font.pixelSize: 14
        color: Theme.text
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }

    RowLayout {
        id: header
        anchors { top: parent.top; topMargin: 10; left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14 }
        height: 32
        spacing: 4
        Matus.MatusIcon {
            text: "crop_free"
            font.pixelSize: 19
            color: Theme.accent
            Layout.rightMargin: 5
        }
        Label {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: page.selection?.name ?? "Live crop"
            font.pixelSize: 17
        }
        Label {
            visible: page.available
            Layout.rightMargin: 6
            text: page.fresh ? "Live" : page.still ? "Frozen" : "Waiting"
            color: page.fresh ? Theme.accent : Theme.subtext
            font.pixelSize: 12
        }
        MusicIconButton {
            visible: page.available && page.temporary
            iconName: "push_pin"
            hint: "Keep open after release"
            onClicked: page.temporary = false
        }
        MusicIconButton {
            visible: page.available
            iconName: "crop"
            hint: "Select another area"
            onClicked: page.choose()
        }
        MusicIconButton {
            visible: page.available
            iconName: "delete"
            hint: "Clear crop"
            onClicked: page.clear()
        }
        MusicIconButton { iconName: "close"; hint: "Close"; onClicked: page.dismissed() }
    }

    ColumnLayout {
        visible: !page.available
        anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom; margins: 14; topMargin: 6 }
        spacing: 10
        Label {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: page.error ? Theme.error : Theme.subtext
            wrapMode: Text.WordWrap
            text: page.error || "Draw a box around part of a window. Hold Super + C to peek while you work."
        }
        MusicActionButton {
            Layout.fillWidth: true
            text: "Select area"
            iconName: "select_all"
            active: true
            onClicked: page.choose()
        }
    }

    ClippingRectangle {
        id: preview
        color: Theme.glassLow
        radius: 11
        visible: page.available
        anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom; margins: 14; topMargin: 12 }
        Loader {
            id: stream
            anchors.centerIn: parent
            readonly property real ratio: {
                if (!page.available) return 1
                const size = stream.item?.frameSize
                if (size?.width > 0 && size.height > 0)
                    return size.width * page.selection.w / (size.height * page.selection.h)
                return page.selection.width / page.selection.height
            }
            width: Math.max(1, Math.round(Math.min(parent.width, parent.height * ratio)))
            height: Math.max(1, Math.round(Math.min(parent.height, parent.width / ratio)))
            active: false
            sourceComponent: Item {
                id: viewport
                clip: true
                readonly property bool ready: feed.hasContent
                readonly property size frameSize: feed.sourceSize
                readonly property var region: page.selection
                ScreencopyView {
                    id: feed
                    captureSource: page.windowHandle
                    live: false
                    width: viewport.region ? Math.round(viewport.width / viewport.region.w) : 0
                    height: viewport.region ? Math.round(viewport.height / viewport.region.h) : 0
                    x: viewport.region ? -Math.round(viewport.region.x * width) : 0
                    y: viewport.region ? -Math.round(viewport.region.y * height) : 0
                    onHasContentChanged: if (hasContent) initialStill.restart()
                }
                Timer { id: initialStill; interval: 120; onTriggered: page.remember() }
                Timer {
                    running: page.fresh && page.visible
                    interval: 66
                    repeat: true
                    onTriggered: feed.captureFrame()
                }
            }
        }
        Image {
            anchors.fill: parent
            visible: !stream.item?.ready
            fillMode: Image.PreserveAspectFit
            source: page.still?.url ?? ""
            cache: false
        }
        Label {
            anchors.centerIn: parent
            visible: !stream.item?.ready && !page.still
            text: page.onScreen ? "Waiting for a frame…" : "Bring the source window into view"
            color: Theme.subtext
        }
        Rectangle {
            anchors.fill: parent
            visible: page.error !== ""
            color: Theme.glassHigh
            radius: 12
            Label { anchors.centerIn: parent; text: page.error; font.pixelSize: 13 }
        }
    }
}
