import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../.."
import "../../modules/matusnip" as Matus

Scope {
    id: link
    required property bool pageOpen
    required property bool locked
    property var devices: []
    property string selected: ""
    property string host: ""
    property string address: ""
    property string target: ""
    property string note: ""
    property string error: ""
    property bool ready: false
    property bool lost: false
    readonly property var device: devices.find(d => d.key === selected) ?? null
    readonly property bool sharing: target !== ""
    // A one-off send can outlive the panel, but must never arm the edge.
    readonly property bool wanted: !locked && (pageOpen || sharing || busy)
    property string batchTarget: ""
    property string directRecipient: ""
    property var queue: []
    property int handed: 0
    property real undoFraction: 0
    property int generation: 0
    readonly property bool busy: queue.length > 0
    readonly property string status: error || (busy ? (handed === 0 && delay.running ? "Sending " + queue.length + (queue.length === 1 ? " item" : " items") + " in " + Math.ceil(undoFraction*3) + "s" : "Sending " + (handed+1) + " of " + queue.length) : note)

    onWantedChanged: {
        if (wanted) {
            retire.stop()
            if (!worker.running) start()
        } else if (locked) retireNow()
        else retire.restart()
    }
    // Keep the last frame stable until the island has collapsed.
    Timer { id: retire; interval: 420; onTriggered: if (!link.wanted) link.retireNow() }
    function retireNow() {
        worker.running = false
        devices = []
        ready = false
        if (!directRecipient) {
            note = ""
            error = ""
        }
    }
    onLockedChanged: if (locked) { directRecipient = ""; disable(); retireNow(); host = ""; address = ""; selected = "" }
    function start() {
        lost = false
        error = ""
        note = ""
        if (!worker.running) {
            ready = false
            worker.running = true
        } else command("refresh")
    }
    function command(op, item) {
        if (!worker.running || (busy && op !== "send")) return
        error = ""
        note = op === "refresh" ? "Looking for devices…" : ""
        worker.write(JSON.stringify({op, key: op === "send" ? batchTarget : selected, code:device?.code ?? "",
                                     kind:item?.kind, value:item?.value, token:generation}) + "\n")
    }
    function choose(key) {
        if (!busy && selected !== key) {
            directRecipient = ""
            disable()
            selected = key
        }
    }
    function arm() {
        if (busy || locked || !device?.online || !device.paired || !device.share || !worker.running) return false
        directRecipient = ""
        lost = false
        target = selected
        error = ""
        note = "Drop at the right edge"
        feedback.restart()
        return true
    }
    function cancel() {
        delay.stop()
        countdown.stop()
        generation++
        note = busy ? (handed ? "Stopped · " + handed + " handed off" : "Queue cancelled") : ""
        queue = []
        batchTarget = ""
        handed = 0
        feedback.restart()
    }
    function disable(disconnected = false) {
        lost = disconnected && (sharing || busy)
        cancel()
        target = ""
        error = ""
    }
    function enqueue(items) {
        return sharing && sendTo(target, items)
    }
    function sendTo(key, items) {
        if (busy || locked || !items.length) return false
        if (!key || key !== selected || (sharing && key !== target) ||
                !worker.running || !device?.online || !device.paired || !device.share) {
            error = "Device changed or disconnected. Select your phone again."
            feedback.restart()
            return false
        }
        error = ""
        if (items.length > 100) {
            error = "Send up to 100 items at once"
            feedback.restart()
            return false
        }
        feedback.stop()
        lost = false
        note = ""
        batchTarget = key
        directRecipient = sharing ? "" : (device.name || "Phone")
        generation++
        queue = items
        handed = 0
        countdown.restart()
        delay.interval = 3000
        delay.restart()
        return true
    }
    function receive(msg) {
        if (msg.devices) {
            if (ready && device && msg.devices.some(d => d.key === selected && d.paired !== device.paired)) note = ""
            ready = true
            devices = msg.devices
            host = msg.host ?? ""
            address = msg.address ?? ""
            if ((sharing || busy) && (!device?.online || !device.paired || !device.share ||
                    (sharing && selected !== target) || (busy && selected !== batchTarget))) {
                disable(true)
                error = "Sharing stopped · device unavailable"
            }
            if (!device || (!device.online && devices[0]?.online && !sharing))
                selected = devices[0]?.key ?? ""
        }
        if (msg.token !== undefined && msg.token !== null && msg.token !== generation) return
        if (msg.error) {
            cancel()
            error = msg.error
            feedback.restart()
        } else if (msg.done === "send" && busy) {
            handed++
            if (handed < queue.length) {
                delay.interval = 500
                delay.restart()
            } else {
                note = handed + " handed to KDE Connect"
                queue = []
                batchTarget = ""
                feedback.restart()
            }
        } else if (msg.done) {
            note = ({pair:"Check the code on your phone", ping:"Ping requested", ring:"Ring requested",
                     refresh:"Discovery refreshed", cancel:"Request cancelled", accept:"Pairing accepted"})[msg.done] ?? ""
            feedback.restart()
        }
    }
    NumberAnimation {
        id: countdown
        target: link
        property: "undoFraction"
        from: 1; to: 0; duration: 3000
    }
    Timer {
        id: delay
        onTriggered: if (link.busy && !link.locked) link.command("send",link.queue[link.handed])
    }
    Timer {
        id: feedback
        interval: 3800
        onTriggered: {
            link.note = ""
            link.lost = false
            link.directRecipient = ""
        }
    }
    Process {
        id: worker
        command: ["python3","-B",Quickshell.shellPath("scripts/phone_bridge.py")]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: data => { if ((link.wanted || retire.running) && data) link.receive(JSON.parse(data)) }
        }
        onExited: (code, status) => {
            if (!link.wanted) return
            if (status && !link.ready && link.pageOpen && !worker.running) {
                // A rapid reopen may overlap teardown of the previous helper.
                if (code === 15) { link.start(); return }
            }
            const reason = link.error || "Connection lost. Refresh to retry."
            link.disable(true)
            link.ready = true
            link.devices = []
            link.error = reason
        }
    }
    Variants {
        model: (link.sharing || link.lost || (link.directRecipient && !link.pageOpen)) && !link.locked ? Quickshell.screens : []
        PanelWindow {
            id: edge
            required property ShellScreen modelData
            screen: modelData
            color: "transparent"
            anchors { right:true; top:true; bottom:true }
            implicitWidth: 270
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "dynamic-you-phone"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            readonly property bool expanded: drop.containsDrag || link.busy || feedback.running || hover.hovered
            mask: Region {
                item: link.sharing ? drop : null
                Region { item: badge }
            }
            Rectangle {
                anchors.right: parent.right
                height: parent.height
                visible: link.sharing
                width: drop.containsDrag ? 180 : 36
                Behavior on width { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position:0; color:Qt.alpha(Theme.accent,0) }
                    GradientStop { position:0.78; color:Qt.alpha(Theme.accent,0.19) }
                    GradientStop { position:1; color:Qt.alpha(Theme.accent,0.84) }
                }
            }
            DropArea {
                id: drop
                enabled: link.sharing
                anchors.right: parent.right
                height: parent.height
                width: containsDrag ? parent.width : 10
                onEntered: drag => {
                    if (!link.busy && (drag.supportedActions & Qt.CopyAction) && (drag.hasUrls || drag.hasText)) drag.accept(Qt.CopyAction)
                    else drag.accepted = false
                }
                onDropped: event => {
                    const items = []
                    if (event.hasUrls) {
                        for (const url of event.urls) items.push({kind:"url",value:String(url)})
                    } else if (event.hasText && event.text.trim()) items.push({kind:"text",value:event.text})
                    if ((event.supportedActions & Qt.CopyAction) && link.enqueue(items)) event.accept(Qt.CopyAction)
                    else event.accepted = false
                }
            }
            Rectangle {
                id: badge
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: edge.expanded ? 254 : 36
                height: edge.expanded ? 68 : 52
                radius: 18
                color: Theme.m3.surface_container
                border.color: Qt.alpha(Theme.accent,0.64)
                Behavior on width { NumberAnimation { duration: 140; easing.type:Easing.OutCubic } }
                HoverHandler { id:hover }
                Matus.MatusIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 8
                    text: drop.containsDrag ? "download" : "phonelink"
                    font.pixelSize: 20
                    color: Theme.accent
                }
                Column {
                    x: 36
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 84
                    visible: width > 160
                    spacing: 3
                    Text { width: parent.width; elide:Text.ElideRight; textFormat:Text.PlainText; color:Theme.text; font.family:"Google Sans Flex"; font.pixelSize:14; text:link.lost ? "Sharing off" : link.directRecipient || link.device?.name || "" }
                    Text {
                        width:parent.width; wrapMode:Text.WordWrap; maximumLineCount:2; elide:Text.ElideRight
                        color:Theme.subtext; font.family:"Google Sans Flex"; font.pixelSize:12
                        text:drop.containsDrag ? "Release to share" : link.busy || feedback.running ? link.status : "Sharing on · Drop here"
                    }
                    Rectangle {
                        visible: link.busy
                        width: parent.width; height:3; radius:2; color:Theme.glassHigh
                        Rectangle {
                            height: 3; radius:2; color:Theme.accent
                            width: parent.width * (link.handed ? link.handed / Math.max(1,link.queue.length) : link.undoFraction)
                        }
                    }
                }
                Matus.MatusIconButton {
                    anchors.right: parent.right; anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    visible: parent.width > 244
                    iconName: link.busy ? "cancel" : link.sharing ? "power_settings_new" : "close"
                    Accessible.name: link.busy ? "Cancel queue" : link.sharing ? "Turn off sharing" : "Dismiss"
                    buttonSize: 32; iconSize: 18; flat: true
                    onClicked: {
                        if (link.busy) link.cancel()
                        else if (link.sharing) link.disable()
                        else { link.directRecipient = ""; link.lost = false }
                    }
                }
            }
        }
    }
}
