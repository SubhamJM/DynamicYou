import QtQuick
import QtQuick.Shapes
import "../"

Item {
    id: arrival
    required property var devices
    required property bool ready
    required property bool blocked
    required property bool canShow
    required property bool presenting
    required property int holdTime
    readonly property bool showing: hold.running
    readonly property var connected: devices.filter(d => d && d.connected && d.address)
    readonly property var addresses: connected.map(d => d.address)
    property var known: []
    property var queue: []
    property string current: ""
    readonly property var device: connected.find(d => d.address === current) ?? null
    // Retain the presentation through the island's exit even if the device vanishes.
    property string label: ""
    property string symbol: "bluetooth"
    property int percent: -1
    readonly property string liveName: device?.name?.trim() || "Bluetooth device"
    readonly property int liveLevel: device?.batteryAvailable && device.battery >= 0 && device.battery <= 1
        ? Math.round(device.battery * 100) : -1
    onLiveNameChanged: if (device) label = liveName
    onLiveLevelChanged: if (device) percent = liveLevel

    function glyph(d: var): string {
        const hint = (d.name + " " + d.icon).toLowerCase()
        if (/bud|airpod|earphone|tws/.test(hint)) return "earbuds"
        if (/headphone|headset|wh-|audio-card/.test(hint)) return "headphones"
        if (/speaker|soundbar/.test(hint)) return "speaker"
        if (/mouse|trackball/.test(hint)) return "mouse"
        if (/keyboard/.test(hint)) return "keyboard"
        if (/gamepad|joystick|controller/.test(hint)) return "sports_esports"
        if (/phone|android/.test(hint)) return "smartphone"
        return "bluetooth"
    }
    onAddressesChanged: {
        const added = addresses.filter(a => !known.includes(a))
        known = addresses
        if (!ready || blocked) return
        const now = Date.now()
        queue = queue.filter(e => addresses.includes(e.address) && e.until > now)
            .concat(added.map(address => ({address, until: now + 45000})))
        if (current && !addresses.includes(current)) hold.stop()
        schedule()
    }
    onReadyChanged: if (ready) known = addresses
    onBlockedChanged: if (blocked) {
        queue = []
        settle.stop()
        hold.stop()
    }
    property double startedAt: 0
    onCanShowChanged: {
        if (canShow) schedule()
        else if (showing && !blocked && Date.now() - startedAt < 1100 && addresses.includes(current)) {
            // A volume OSD can arrive as the audio route changes.
            queue = [{address: current, until: Date.now() + 10000}].concat(queue)
            hold.stop()
        }
    }
    function replay(): string {
        if (blocked || !canShow || showing) return "Wait for the resting bar"
        if (!addresses.length) return "No Bluetooth device connected"
        queue = [{address: addresses[0], until: Date.now() + 5000}]
        schedule()
        return "Replaying connection"
    }
    function schedule(): void {
        if (ready && !blocked && canShow && !showing && queue.length && !settle.running)
            settle.start()
    }
    Timer {
        id: settle
        interval: 300
        onTriggered: {
            if (!arrival.canShow || arrival.blocked || !arrival.ready) return
            const pending = arrival.queue.filter(e => e.until > Date.now() && arrival.addresses.includes(e.address))
            arrival.queue = pending.slice(1)
            if (!pending.length) return
            arrival.current = pending[0].address
            const d = arrival.device
            if (!d) return
            arrival.label = arrival.liveName
            arrival.symbol = arrival.glyph(d)
            arrival.percent = arrival.liveLevel
            arrival.startedAt = Date.now()
            hold.start()
        }
    }
    Timer {
        id: hold
        interval: arrival.holdTime
        onRunningChanged: if (!running) Qt.callLater(arrival.schedule)
    }

    implicitWidth: face.item?.implicitWidth ?? 208
    implicitHeight: 32
    Loader {
        id: face
        active: arrival.presenting
        anchors.centerIn: parent
        sourceComponent: Item {
            id: strip
            implicitWidth: Math.max(208, Math.min(104, Math.ceil(name.implicitWidth / 2)) * 2 + 112)
            implicitHeight: 32
            readonly property color accent: Theme.toneFor("connectivity").accent
            readonly property bool hasBattery: arrival.percent >= 0
            property real progress: 0
            property real reveal: 0
            property real charge: 0
            SequentialAnimation {
                running: true
                PauseAnimation { duration: 90 }
                NumberAnimation { target: strip; property: "progress"; to: 1; duration: 290; easing.type: Easing.OutCubic }
                PauseAnimation { duration: 110 }
                NumberAnimation { target: strip; property: "reveal"; to: 1; duration: 310; easing.type: Easing.InOutCubic }
            }
            Binding on charge { value: Math.max(0, arrival.percent) / 100; when: strip.chargeShown }
            Behavior on charge { NumberAnimation { duration: 530; easing.type: Easing.OutCubic } }
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: 26
                height: 26
                scale: .48 + .52 * strip.progress
                opacity: strip.progress
                Repeater {
                    model: ["bluetooth", arrival.symbol]
                    Text {
                        required property int index
                        required property string modelData
                        anchors.centerIn: parent
                        text: modelData
                        color: strip.accent
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 21
                        opacity: index ? Math.max(0, strip.reveal * 2 - 1) : Math.max(0, 1 - strip.reveal * 2)
                        rotation: (index ? 20 : -20) * (1 - opacity)
                        scale: .55 + .45 * opacity
                    }
                }
            }
            Text {
                id: name
                anchors.left: parent.left
                anchors.leftMargin: 35
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 106
                opacity: strip.progress
                transform: Translate { y: Math.round(5 * (1 - strip.progress)) }
                text: arrival.label
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.text
                font.family: "Google Sans Flex"
                font.pixelSize: 14
                renderType: Text.NativeRendering
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 1
                anchors.verticalCenter: parent.verticalCenter
                text: "Connected"
                font.family: "Google Sans Flex"
                font.pixelSize: 12
                renderType: Text.NativeRendering
                color: strip.accent
                opacity: strip.hasBattery && strip.chargeShown ? 0 : strip.progress
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }
            property bool chargeShown: false
            Timer { interval: 1000; running: true; onTriggered: strip.chargeShown = true }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 7
                opacity: strip.chargeShown && strip.hasBattery ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 160 } }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.max(0,arrival.percent) + "%"
                    font.family: "Google Sans Flex"
                    font.pixelSize: 13
                    renderType: Text.NativeRendering
                    color: Theme.text
                }
                Item {
                    width: 22
                    height: 22
                    Rectangle {
                        anchors.fill: parent
                        radius: 11
                        color: "transparent"
                        border.width: 2
                        border.color: Qt.alpha(strip.accent,.18)
                    }
                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeWidth: 2
                            strokeColor: arrival.percent <= 15 ? Theme.error : strip.accent
                            capStyle: ShapePath.RoundCap
                            fillColor: "transparent"
                            PathAngleArc { centerX: 11; centerY: 11; radiusX: 10; radiusY: 10; startAngle: -90; sweepAngle: 359.9 * strip.charge }
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "check"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 13
                        color: strip.accent
                    }
                }
            }
        }
    }
}
