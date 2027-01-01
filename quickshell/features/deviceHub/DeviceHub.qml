import "../../components" as Ui
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import qs
import "../../modules/wallhaven"

FocusScope {
    id: hub
    focus: true
    Keys.onEscapePressed: event => {
        if (root.canNavigateBack) root.navigateBack();
        else root.collapseToIdle();
        event.accepted = true;
    }
    property int page: 0
    property var usb: []
    property bool usbUnavailable: false
    readonly property bool opened: root.activeMode === "deviceHub"
    readonly property var battery: UPower.displayDevice
    readonly property bool laptop: !!battery?.ready && battery.isPresent
    readonly property bool powered: Bluetooth.defaultAdapter?.enabled ?? false
    readonly property var outputs: Pipewire.nodes.values.filter(n => n && n.isSink && !n.isStream && n.audio && !n.name.startsWith("output.") && n.name !== "auto_null")
    readonly property var radios: Bluetooth.devices.values.filter(d => d && (d.connected || d.paired))
    readonly property var connected: {
        const rows = radios.filter(d => d.connected).map(d => radio(d))
        for (const d of usb)
            rows.push({name:d.name, icon:d.icon, detail:"USB", level:-1})
        for (const power of UPower.devices.values) {
            if (!power?.ready || !power.isPresent || power.isLaptopBattery || power.powerSupply
                || power.type === UPowerDeviceType.LinePower || power === battery) continue
            const name = power.model?.trim() || UPowerDeviceType.toString(power.type)
            const found = rows.find(item => item.name.toLowerCase() === name.toLowerCase()
                || (item.bt && power.nativePath?.toLowerCase().includes(item.bt.address.toLowerCase().replace(/:/g,"_"))))
            if (found) {
                if (found.level < 0) found.level = percent(power.percentage)
            } else {
                rows.push({name, icon:iconFor(UPowerDeviceType.toString(power.type), name),
                    detail:power.state === UPowerDeviceState.Charging ? "Charging" : "Connected", level:percent(power.percentage)})
            }
        }
        return rows
    }
    readonly property var saved: radios.filter(d => !d.connected).map(d => radio(d))
    readonly property var audio: outputs.map(n => ({
        name:outputName(n), icon:iconFor(n.name, n.description), node:n,
        detail: n === Pipewire.defaultAudioSink ? "Current output" : "Audio output", level:-1
    })).sort((a,b) => Number(b.node === Pipewire.defaultAudioSink) - Number(a.node === Pipewire.defaultAudioSink) || a.name.localeCompare(b.name))
    readonly property var rows: page === 0 ? connected : page === 1 ? saved : audio
    readonly property var pages: [
        {name: "Connected", icon: "devices", count: connected.length},
        {name: "Saved", icon: "bookmark", count: saved.length},
        {name: "Audio", icon: "speaker", count: audio.length}
    ]
    readonly property int batteryLevel: laptop ? percent(battery.percentage) : -1
    readonly property bool charging: laptop && battery.state === UPowerDeviceState.Charging
    readonly property color surface: Theme.glassLow
    readonly property color raisedSurface: Theme.glassHigh
    readonly property int rowHeight: 60
    readonly property int rowGap: 3
    readonly property int inset: 14
    readonly property int sectionGap: 10
    readonly property int headerHeight: 36
    readonly property int overviewHeight: 158
    readonly property int visibleRows: Math.min(5, rows.length)
    readonly property int listHeight: visibleRows ? visibleRows * rowHeight + (visibleRows - 1) * rowGap : 92
    readonly property int targetHeight: 2 * (inset + sectionGap) + headerHeight + overviewHeight + listHeight
    onOpenedChanged: if (!opened) page = 0
    onPageChanged: list.positionViewAtBeginning()
    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab) return
        const back = event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier)
        page = (page + (back ? 2 : 1)) % 3
        event.accepted = true
    }

    function outputName(n) {
        const label = n.description || n.name || "Audio device"
        return label.replace(/^(Alder|Raptor)\s*Lake(-P\/U\/H)?\s*(cAVS|High Definition Audio Controller)?\s*/i, "")
            .replace(/HDMI\s*\/\s*DisplayPort\s*(\d+)\s*Output/i, "HDMI $1") || label
    }

    function percent(n) {
        return Number.isFinite(n) && n >= 0 ? Math.min(100,Math.round(n <= 1 ? n*100 : n)) : -1
    }
    function iconFor(kind, name) {
        const s = (kind + " " + name).toLowerCase()
        if (/game|gaming|controller|joystick|xbox|dualsense/.test(s)) return "sports_esports"
        if (/hdmi|displayport/.test(s)) return "monitor"
        if (/headphone|headset|buds|earphone|airpods/.test(s)) return "headphones"
        if (/phone|mobile|android/.test(s)) return "smartphone"
        if (/keyboard/.test(s)) return "keyboard"
        if (/mouse|pointer/.test(s)) return "mouse"
        if (/tablet/.test(s)) return "tablet"
        if (/speaker|audio|alsa|bluez/.test(s)) return "speaker"
        return "devices"
    }
    function radio(d) {
        const busy = d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting
        const name = d.name || d.deviceName || "Bluetooth device"
        return {name, icon:iconFor(d.icon,name), bt:d, busy,
            detail:busy ? (d.connected ? "Disconnecting…" : "Connecting…") : d.connected ? "Bluetooth" : d.blocked ? "Blocked" : "Paired",
            level:d.connected && d.batteryAvailable ? percent(d.battery) : -1}
    }
    Process {
        command: ["python3", Quickshell.shellPath("scripts/hub_usb.py")]
        running: hub.opened
        stdout: SplitParser {
            onRead: line => {
                try { hub.usb = JSON.parse(line); hub.usbUnavailable = false }
                catch (_) { hub.usbUnavailable = true }
            }
        }
        onExited: code => { if (hub.opened && code !== 0) hub.usbUnavailable = true }
    }

    component HubText: Text {
        color: Theme.text
        font.family: "Google Sans Flex"
        font.pixelSize: 14
        textFormat: Text.PlainText
        elide: Text.ElideRight
        maximumLineCount: 1
    }

    component Symbol: HubText {
        font.family: Theme.fontFamilyIcon
        font.pixelSize: 20
        renderType: Text.NativeRendering
    }

    component DeviceLevel: RowLayout {
        id: meter
        required property int value
        spacing: 6
        readonly property color ink: value <= 15 ? Theme.error : Theme.tertiary

        Rectangle {
            implicitWidth: 28
            implicitHeight: 4
            radius: height / 2
            color: Qt.alpha(meter.ink, 0.22)
            Rectangle {
                width: parent.width * Math.max(0, meter.value) / 100
                height: parent.height
                radius: height / 2
                color: meter.ink
                Behavior on width { NumberAnimation { duration: Theme.ms(200); easing.type: Easing.OutCubic } }
            }
        }
        HubText {
            text: meter.value + "%"
            font.pixelSize: 12
            font.features: ({ "tnum": 1 })
            color: meter.ink
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: hub.inset
        spacing: hub.sectionGap

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: hub.headerHeight
            spacing: 8

            Ui.IslandButton {
                visible: root.canNavigateBack
                iconName: "arrow_back"
                Accessible.name: "Back"
                onClicked: root.navigateBack()
            }
            HubText {
                Layout.fillWidth: true
                text: "Device Hub"
                font.pixelSize: 18
                font.weight: Font.Normal
                Accessible.role: Accessible.Heading
            }
            Ui.IslandButton {
                iconName: "close"
                Accessible.name: "Close Device Hub"
                onClicked: root.collapseToIdle()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: hub.overviewHeight
            Layout.maximumHeight: hub.overviewHeight
            spacing: hub.sectionGap

            AbstractButton {
                id: powerCard
                Layout.preferredWidth: Math.min(162, hub.width * 0.37)
                Layout.fillHeight: true
                padding: 0
                hoverEnabled: true
                Accessible.name: hub.batteryLevel >= 0 ? "Power settings, battery " + hub.batteryLevel + "%" : "Power settings"
                onClicked: root.switchMode("battery", false)
                HoverHandler { cursorShape: Qt.PointingHandCursor }

                background: Rectangle {
                    radius: 30
                    color: powerCard.down ? Theme.primaryContainer : powerCard.hovered ? hub.raisedSurface : hub.surface
                    border.width: powerCard.visualFocus ? 2 : 0
                    border.color: Theme.accent
                    Behavior on color { ColorAnimation { duration: Theme.ms(120) } }
                }
                contentItem: Item {
                    Item {
                        id: dial
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -6
                        width: 118
                        height: width
                        readonly property color ink: hub.batteryLevel >= 0 && hub.batteryLevel <= 15 ? Theme.error : Theme.accent
                        property real level: Math.max(0, hub.batteryLevel)
                        Behavior on level { NumberAnimation { duration: Theme.ms(280); easing.type: Easing.OutCubic } }

                        Repeater {
                            model: hub.batteryLevel >= 0 ? 41 : 0
                            delegate: Item {
                                required property int index
                                anchors.fill: parent
                                rotation: -120 + index * 6
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 3
                                    height: index % 5 === 0 ? 14 : 9
                                    radius: 1.5
                                    color: index < Math.round(dial.level * 0.41) ? dial.ink : Qt.alpha(dial.ink, 0.2)
                                }
                            }
                        }
                        Ui.VectorIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: hub.batteryLevel >= 0 ? 22 : 42
                            size: hub.batteryLevel >= 0 ? 19 : 32
                            ink: dial.ink
                            name: !hub.laptop ? "desktop_windows" : hub.charging ? "bolt" : UPower.onBattery ? "laptop_mac" : "power"
                        }
                        Row {
                            visible: hub.batteryLevel >= 0
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: 4
                            HubText {
                                id: number
                                text: hub.batteryLevel
                                font.pixelSize: hub.batteryLevel === 100 ? 34 : 40
                                font.weight: Font.Normal
                            }
                            HubText {
                                anchors.baseline: number.baseline
                                text: "%"
                                color: dial.ink
                                font.pixelSize: 16
                            }
                        }
                    }
                    HubText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 16
                        text: !hub.laptop ? "Power settings" : hub.charging ? "Charging" : UPower.onBattery ? "On battery" : "Plugged in"
                        color: Theme.subtext
                        font.pixelSize: 13
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 4
                Repeater {
                    model: hub.pages.length
                    delegate: AbstractButton {
                        id: tab
                        required property int index
                        readonly property var info: hub.pages[index]
                        readonly property bool selected: hub.page === index
                        readonly property color ink: selected ? Theme.onAccent : Theme.text
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredHeight: 1
                        padding: 0
                        hoverEnabled: true
                        Accessible.role: Accessible.PageTab
                        Accessible.name: info.name + ", " + info.count
                        Accessible.selected: selected
                        onClicked: hub.page = index
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        background: Rectangle {
                            radius: tab.down ? 12 : tab.selected ? 24 : 7
                            topLeftRadius: tab.index === 0 ? 24 : radius
                            topRightRadius: topLeftRadius
                            bottomLeftRadius: tab.index === 2 ? 24 : radius
                            bottomRightRadius: bottomLeftRadius
                            color: tab.selected ? Theme.accent : tab.hovered ? hub.raisedSurface : hub.surface
                            border.width: tab.visualFocus ? 2 : 0
                            border.color: tab.ink
                            Behavior on radius { NumberAnimation { duration: Theme.ms(170); easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: Theme.ms(120) } }
                        }
                        contentItem: Item {
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: hub.inset
                                anchors.rightMargin: hub.inset
                                spacing: 10
                                Ui.VectorIcon { name: tab.info.icon; size: 18; ink: tab.selected ? tab.ink : Theme.subtext }
                                HubText {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: tab.info.name
                                    color: tab.ink
                                    font.weight: Font.Normal
                                }
                                Rectangle {
                                    implicitWidth: Math.max(27, countLabel.implicitWidth + 12)
                                    implicitHeight: 23
                                    radius: 12
                                    color: Qt.alpha(tab.ink, tab.selected ? 0.14 : 0.07)
                                    HubText {
                                        id: countLabel
                                        anchors.centerIn: parent
                                        text: tab.info.count
                                        color: tab.ink
                                        font.pixelSize: 12
                                        font.weight: Font.Normal
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: hub.rows.length
            clip: true
            spacing: hub.rowGap
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width
                visible: !list.count
                spacing: 7

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 42
                    radius: 15
                    color: Theme.secondaryContainer
                    Ui.VectorIcon {
                        anchors.centerIn: parent
                        name: hub.pages[hub.page].icon
                        size: 20
                        ink: Theme.fgSecondaryContainer
                    }
                }
                HubText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    color: Theme.subtext
                    text: [
                        hub.usbUnavailable ? "USB detection unavailable" : "No peripherals connected",
                        hub.powered ? "No other paired devices" : "Turn on Bluetooth to reconnect",
                        "No audio outputs found"
                    ][hub.page]
                }
            }

            delegate: Rectangle {
                id: card
                required property int index
                readonly property var entry: hub.rows[index] ?? ({})
                readonly property var bt: entry.bt ?? null
                readonly property bool selected: !!entry.node && entry.node === Pipewire.defaultAudioSink
                width: list.width
                height: hub.rowHeight
                radius: 5
                topLeftRadius: index === 0 ? 17 : radius
                topRightRadius: topLeftRadius
                bottomLeftRadius: index === list.count - 1 ? 17 : radius
                bottomRightRadius: bottomLeftRadius
                color: selected ? Theme.secondaryContainer : hub.surface
                Behavior on color { ColorAnimation { duration: Theme.ms(130) } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: hub.inset
                    anchors.rightMargin: hub.inset
                    spacing: hub.sectionGap

                    Rectangle {
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        radius: 17
                        color: card.selected ? Theme.secondary : Theme.primaryContainer
                        Ui.VectorIcon {
                            anchors.centerIn: parent
                            name: card.entry.icon ?? "devices"
                            size: 18
                            ink: card.selected ? Theme.fgSecondary : Theme.fgPrimaryContainer
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 2
                        HubText {
                            Layout.fillWidth: true
                            text: card.entry.name ?? ""
                            color: card.selected ? Theme.fgSecondaryContainer : Theme.text
                            font.weight: Font.Normal
                        }
                        HubText {
                            Layout.fillWidth: true
                            visible: card.entry.detail !== "USB"
                            text: card.entry.detail ?? ""
                            color: card.selected ? Qt.alpha(Theme.fgSecondaryContainer, 0.8) : Theme.subtext
                            font.pixelSize: 12
                        }
                    }

                    RowLayout {
                        visible: card.entry.detail === "USB"
                        spacing: 4
                        Ui.VectorIcon { name: "usb"; ink: Theme.subtext; size: 15 }
                        HubText { text: "USB"; color: Theme.subtext; font.pixelSize: 12 }
                    }
                    DeviceLevel { value: card.entry.level ?? -1; visible: value >= 0 }

                    GalleryButton {
                        visible: !!card.bt
                        enabled: !!card.bt && !card.entry.busy && !card.bt.blocked && !!card.bt.adapter?.enabled
                        text: card.bt?.connected ? "Disconnect" : "Connect"
                        primary: !card.bt?.connected
                        onClicked: {
                            if (card.bt?.connected) card.bt.disconnect()
                            else card.bt?.connect()
                        }
                    }

                    GalleryButton {
                        visible: !!card.entry.node && !card.selected
                        text: "Use"
                        tooltip: "Switch audio output"
                        onClicked: if (card.entry.node && !card.selected) Pipewire.preferredDefaultAudioSink = card.entry.node
                    }

                    Ui.VectorIcon {
                        visible: card.selected
                        name: "check_circle"
                        size: 19
                        ink: Theme.fgSecondaryContainer
                    }
                }
            }
        }
    }
}
