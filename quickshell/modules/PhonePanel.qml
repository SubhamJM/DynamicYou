pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import Quickshell
import "../"
import "matusctrl" as MatusCtrl
import "matusnip" as Matus

FocusScope {
    id: page
    anchors.fill: parent
    focus: true

    readonly property var link: root.phoneBridge
    // Warm D-Bus snapshot arrives during the morph. Avoid flashing a placeholder frame.
    Timer { id: fallback; running: true; interval: 185 }
    property real detailBlend: link.ready || !fallback.running ? 1 : 0
    Behavior on detailBlend { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

    readonly property var phone: link.device
    readonly property bool online: !!phone?.online
    readonly property bool connected: online && !!phone?.paired
    readonly property bool canSend: connected && !!phone.share && !link.busy && !link.locked
    readonly property bool pickingFiles: picker.visible
    // A native chooser needs the island to yield input. Qt's in-window fallback
    // instead needs the full panel mask and keyboard while its overlay is visible.
    readonly property bool embeddedPicker: pickingFiles && !!Overlay.overlay?.visible
    readonly property bool pairing: !!phone && !phone.paired && (!!phone.incoming || !!phone.pending)
    readonly property bool multiple: link.devices.length > 1
    readonly property bool hasCharge: connected && phone.battery >= 0
    readonly property bool hasSignal: connected && (phone.network || phone.strength >= 0)
    readonly property bool hasAlerts: connected && phone.alerts >= 0
    readonly property color panelColor: Theme.glassCard
    readonly property color chipColor: Qt.alpha(Theme.text, 0.065)

    readonly property string statusText: link.sharing ? "Sharing on"
        : page.connected ? "Connected"
        : page.pairing ? "Pairing request"
        : page.online ? "Nearby"
        : page.phone ? "Offline"
        : "Local network"

    readonly property color statusColor: link.sharing || page.connected ? Theme.accent
        : page.pairing ? Theme.accent
        : Theme.subtext

    readonly property string subtitleText: {
        if (!link.ready) return "Checking nearby devices…"
        if (!phone) return "Open KDE Connect on the same Wi-Fi"
        if (!online) return "Reconnect on the same Wi-Fi"
        if (pairing) return phone.code ? "Match this code on your phone" : "Check your phone"
        if (!connected) return "Pair to share files, links, and alerts"
        return ""
    }

    function back(): void {
        if (root.phoneReturnMode === "idle") root.collapseToIdle()
        else root.switchMode(root.phoneReturnMode, true)
    }

    function step(delta: int): void {
        if (!multiple || link.sharing || link.busy || !phone) return
        const list = link.devices
        const idx = list.findIndex(d => d.key === phone.key)
        link.choose(list[(idx + delta + list.length) % list.length].key)
    }

    function toggle(): void {
        if (link.sharing) link.disable()
        else if (link.arm()) root.collapseToIdle()
    }

    function pickFiles(): void {
        if (!canSend || picker.visible) return
        picker.recipient = phone.key
        picker.title = "Send files to " + phone.name
        picker.open()
    }

    FileDialog {
        id: picker
        property string recipient
        fileMode: FileDialog.OpenFiles
        acceptLabel: "Send"
        onAccepted: {
            const items = Array.from(selectedFiles, url => ({ kind: "url", value: String(url) }))
            if (root.activeMode === "phone") link.sendTo(recipient, items)
        }
    }

    Connections {
        target: root
        function onActiveModeChanged(): void {
            if (root.activeMode !== "phone" && picker.visible) picker.close()
        }
    }

    onCanSendChanged: if (!canSend && picker.visible) picker.close()

    Keys.onEscapePressed: if (picker.visible) picker.reject(); else if (link.busy) link.cancel(); else back()
    Keys.onLeftPressed: step(-1)
    Keys.onRightPressed: step(1)
    Keys.onPressed: event => {
        if (picker.visible) return
        if (event.matches(StandardKey.Open) && page.canSend) {
            page.pickFiles()
            event.accepted = true
        } else if (event.key === Qt.Key_R && !link.busy) {
            link.start()
            event.accepted = true
        }
    }

    Timer { id: copied; interval: 1800 }

    component Label: Text {
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        color: Theme.text
        elide: Text.ElideRight
        textFormat: Text.PlainText
    }

    // Matus controls provide their own pointer feedback. Keep keyboard activation
    // on the same clicked signal so a shortcut never sends a second command.
    function activateKey(button, event): void {
        if (event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter)
            return
        event.accepted = true
        if (button.enabled && !event.isAutoRepeat) button.clicked()
    }

    component PhoneIcon: Matus.MatusIconButton {
        id: tool
        buttonSize: 32
        iconSize: 18
        flat: true
        engage: Matus.MatusIconButton.Engage.Morph
        active: hovered || activeFocus
        opacity: enabled ? 1 : Matus.Theming.opacityDisabled
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.onPressAction: if (enabled) tool.clicked()
        Keys.onPressed: event => page.activateKey(tool, event)
        border.width: activeFocus ? 1 : 0
        border.color: Theme.accent
    }

    component PhoneAction: MatusCtrl.MatusExpressiveButton {
        id: action
        buttonHeight: 32
        fontSize: 13
        fontWeightAxis: 400
        iconSize: 16
        chipIcon: false
        horizontalPadding: 10
        accentColor: Theme.accent
        onAccentColor: Theme.onAccent
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: action.text
        Accessible.onPressAction: if (enabled) action.clicked()
        Keys.onPressed: event => page.activateKey(action, event)
        border.width: activeFocus ? 2 : 0
        border.color: active ? Theme.onAccent : Theme.accent
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: 32
    }

    component TelemetryChip: Rectangle {
        id: chip
        property string iconName: ""
        property string text: ""
        property bool accent: false
        implicitHeight: 22
        implicitWidth: chipRow.implicitWidth + 12
        radius: 7
        color: chip.accent ? Qt.alpha(Theme.accent, 0.16) : page.chipColor
        RowLayout {
            id: chipRow
            anchors.centerIn: parent
            spacing: 4
            Matus.MatusIcon {
                visible: chip.iconName !== ""
                text: chip.iconName
                font.pixelSize: 12
                color: chip.accent ? Theme.accent : Theme.subtext
            }
            Text {
                text: chip.text
                font.family: "Google Sans Flex"
                font.pixelSize: 10
                font.weight: Font.Normal
                font.features: ({ "tnum": 1 })
                color: chip.accent ? Theme.accent : Theme.text
                textFormat: Text.PlainText
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 9

        // Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            PhoneIcon {
                iconName: "arrow_back"
                Accessible.name: "Back"
                onClicked: page.back()
            }
            Label {
                text: "Phone Link"
                font.pixelSize: 18
                font.weight: Font.Normal
            }
            Rectangle {
                visible: page.online
                Layout.preferredHeight: 18
                Layout.preferredWidth: liveRow.implicitWidth + 10
                radius: 9
                color: Qt.alpha(page.statusColor, 0.16)
                RowLayout {
                    id: liveRow
                    anchors.centerIn: parent
                    spacing: 4
                    Rectangle {
                        id: statusDot
                        Layout.preferredWidth: 5
                        Layout.preferredHeight: 5
                        radius: 2.5
                        color: page.statusColor

                    }
                    Text {
                        text: page.statusText
                        font.family: "Google Sans Flex"
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: page.statusColor
                    }
                }
            }
            Item { Layout.fillWidth: true }
            PhoneIcon {
                iconName: "refresh"
                Accessible.name: "Refresh devices"
                enabled: !link.busy
                onClicked: link.start()
            }
            PhoneIcon {
                iconName: "close"
                Accessible.name: "Close"
                onClicked: root.collapseToIdle()
            }
        }

        // Hero Device Card
        Rectangle {
            id: card
            opacity: page.detailBlend
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 17
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: page.online ? Qt.tint(page.panelColor, Qt.alpha(page.statusColor, link.sharing ? 0.14 : 0.08)) : page.panelColor }
                GradientStop { position: 0.55; color: page.panelColor }
                GradientStop { position: 1.0; color: page.panelColor }
            }
            border.width: directDrop.containsDrag ? 2 : 1
            border.color: directDrop.containsDrag ? Theme.accent : page.online
                ? Qt.alpha(page.statusColor, link.sharing ? 0.42 : 0.22)
                : Qt.alpha(Theme.text, 0.08)
            clip: true

            DropArea {
                id: directDrop
                anchors.fill: parent
                enabled: page.canSend
                property string recipient
                onEntered: drag => {
                    if ((drag.supportedActions & Qt.CopyAction) && (drag.hasUrls || drag.hasText)) {
                        recipient = page.phone.key
                        drag.accept(Qt.CopyAction)
                    } else drag.accepted = false
                }
                onDropped: event => {
                    const items = event.hasUrls
                        ? Array.from(event.urls, url => ({kind: "url", value: String(url)}))
                        : event.hasText && event.text.trim() ? [{kind: "text", value: event.text}] : []
                    if ((event.supportedActions & Qt.CopyAction) && link.sendTo(recipient, items))
                        event.accept(Qt.CopyAction)
                    else event.accepted = false
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: chooser.visible ? 8 : 14
                spacing: 14

                // Radial Battery / State Dial
                Item {
                    id: dial
                    Layout.preferredWidth: 74
                    Layout.preferredHeight: 74
                    readonly property int filledTicks: page.hasCharge ? Math.round(page.phone.battery * 0.40) : 0

                    Repeater {
                        model: 40
                        Rectangle {
                            required property int index
                            readonly property bool lit: page.hasCharge && index < dial.filledTicks
                            x: 35.5
                            y: 1
                            width: 3
                            height: lit ? 8 : 6
                            radius: 1.5
                            color: lit
                                ? (page.phone.battery <= 15 && !page.phone.charging ? Theme.m3.error : Theme.accent)
                                : Qt.alpha(Theme.text, 0.16)
                            Behavior on color { ColorAnimation { duration: 180 } }
                            Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            transform: Rotation { origin.x: 1.5; origin.y: 36; angle: index * 360 / 40 }
                        }
                    }

                    // Battery percentage readout
                    Column {
                        anchors.centerIn: parent
                        visible: page.hasCharge
                        spacing: -1
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 1
                            Text {
                                text: page.hasCharge ? String(page.phone.battery) : ""
                                font.family: "Google Sans Flex"
                                font.pixelSize: 20
                                font.weight: Font.Normal
                                font.features: ({ "tnum": 1 })
                                color: Theme.text
                            }
                            Text {
                                anchors.baseline: parent.children[0].baseline
                                text: "%"
                                font.family: "Google Sans Flex"
                                font.pixelSize: 11
                                font.weight: Font.Normal
                                color: Theme.subtext
                            }
                        }
                        Matus.MatusIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: !!page.phone?.charging
                            text: "bolt"
                            font.pixelSize: 13
                            color: Theme.accent
                        }
                    }

                    // Non-charge state glyph
                    Matus.MatusIcon {
                        anchors.centerIn: parent
                        visible: !page.hasCharge
                        text: page.pairing ? "key" : page.online ? "smartphone" : "wifi_find"
                        color: page.online ? page.statusColor : Theme.subtext
                        font.pixelSize: 24
                    }
                }

                // Device Name + Telemetry Pills / Pairing Code
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    // Eyebrow status (when offline so header badge stays clean)
                    RowLayout {
                        visible: !page.online
                        spacing: 5
                        Rectangle {
                            Layout.preferredWidth: 5
                            Layout.preferredHeight: 5
                            radius: 2.5
                            color: Theme.subtext
                        }
                        Text {
                            text: page.statusText
                            font.family: "Google Sans Flex"
                            font.pixelSize: 11
                            font.weight: Font.Normal
                            color: Theme.subtext
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        font.pixelSize: 18
                        font.weight: Font.Normal
                        text: page.phone?.name ?? (link.ready ? "Find your phone" : "Phone link")
                    }

                    Label {
                        visible: page.pairing && !!page.phone?.code
                        Layout.fillWidth: true
                        text: page.phone?.code ?? ""
                        font.family: "monospace"
                        font.pixelSize: 15
                        minimumPixelSize: 10
                        fontSizeMode: Text.HorizontalFit
                        elide: Text.ElideNone
                        wrapMode: Text.WrapAnywhere
                        color: Theme.accent
                    }

                    // Subtitle when disconnected / pairing / unready
                    Label {
                        visible: page.subtitleText !== ""
                        Layout.fillWidth: true
                        font.pixelSize: 12
                        color: Theme.subtext
                        text: page.subtitleText
                    }

                    // Scannable telemetry chips when connected
                    Flow {
                        visible: page.connected
                        Layout.fillWidth: true
                        spacing: 5

                        TelemetryChip {
                            visible: !!page.phone?.charging
                            iconName: "bolt"
                            text: "Charging"
                            accent: true
                        }

                        // Custom 4-bar crisp signal chip
                        Rectangle {
                            visible: page.hasSignal
                            implicitHeight: 22
                            implicitWidth: sigRow.implicitWidth + 12
                            radius: 7
                            color: page.chipColor
                            RowLayout {
                                id: sigRow
                                anchors.centerIn: parent
                                spacing: 5
                                Row {
                                    visible: (page.phone?.strength ?? -1) >= 0
                                    spacing: 1.5
                                    height: 10
                                    Repeater {
                                        model: 4
                                        delegate: Rectangle {
                                            required property int index
                                            anchors.bottom: parent.bottom
                                            width: 2.5
                                            height: 3.5 + index * 2.1
                                            radius: 1
                                            color: index < (page.phone?.strength ?? 0)
                                                ? Theme.accent
                                                : Qt.alpha(Theme.text, 0.22)
                                        }
                                    }
                                }
                                Text {
                                    visible: !!page.phone?.network
                                    text: page.phone?.network ?? ""
                                    font.family: "Google Sans Flex"
                                    font.pixelSize: 10
                                    font.weight: Font.Normal
                                    color: Theme.text
                                }
                            }
                        }

                        TelemetryChip {
                            visible: page.hasAlerts
                            iconName: (page.phone?.alerts ?? 0) > 0 ? "notifications_active" : "notifications_none"
                            text: (page.phone?.alerts ?? 0) === 0 ? "No alerts"
                                : page.phone.alerts + (page.phone.alerts === 1 ? " alert" : " alerts")
                            accent: (page.phone?.alerts ?? 0) > 0
                        }
                    }
                }

                // Multi-device switcher
                ColumnLayout {
                    id: chooser
                    visible: page.multiple && !link.sharing && !link.busy
                    spacing: 4
                    PhoneIcon {
                        iconName: "keyboard_arrow_up"
                        Accessible.name: "Previous device"
                        onClicked: page.step(-1)
                    }
                    PhoneIcon {
                        iconName: "keyboard_arrow_down"
                        Accessible.name: "Next device"
                        onClicked: page.step(1)
                    }
                }
            }
        }

        // Subtle Tonal Guidance Strip
        Rectangle {
            opacity: page.detailBlend
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            radius: 12
            color: link.error ? Qt.alpha(Theme.m3.error, 0.10) : Qt.alpha(Theme.text, 0.045)
            border.width: 1
            border.color: link.error ? Qt.alpha(Theme.m3.error, 0.25) : Qt.alpha(Theme.text, 0.06)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 6
                spacing: 8

                Matus.MatusIcon {
                    text: link.error ? "error" : link.sharing ? "swipe_right" : page.connected ? "devices" : "computer"
                    font.pixelSize: 17
                    color: link.error ? Theme.m3.error : Theme.accent
                }

                Label {
                    Layout.fillWidth: true
                    color: link.error ? Theme.m3.error : Theme.subtext
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    text: directDrop.containsDrag ? "Release to send to " + page.phone.name
                        : link.status || (copied.running ? "Computer IP copied to clipboard"
                        : !page.online ? (link.address ? "Add " + link.host + " in KDE Connect  ·  " + link.address : "Open KDE Connect on the same Wi-Fi.")
                        : page.pairing ? "Confirm only if both pairing codes match."
                        : !page.connected ? "Pair with " + link.host + " to start sharing."
                        : !page.phone.share ? "Enable Share and receive in KDE Connect."
                        : link.sharing ? "Right edge ready for drops"
                        : "Drop files or text on the card")
                }

                PhoneAction {
                    visible: page.connected && !!page.phone.share && !link.busy
                    Layout.fillWidth: false
                    Layout.preferredWidth: 130
                    iconName: link.sharing ? "stop_circle" : "swipe_right"
                    text: link.sharing ? "Stop sharing" : "Edge drop"
                    active: link.sharing
                    Accessible.name: link.sharing ? "Turn off right-edge sharing" : "Enable right-edge sharing"
                    onClicked: page.toggle()
                }
            }
        }

        // Action Bar
        RowLayout {
            opacity: page.detailBlend
            Layout.fillWidth: true
            spacing: 6

            PhoneAction {
                visible: !page.online && !!link.address
                iconName: copied.running ? "check" : "content_copy"
                text: copied.running ? "Copied" : "Copy IP"
                Accessible.name: "Copy computer IP"
                onClicked: {
                    Quickshell.clipboardText = link.address
                    copied.restart()
                }
            }
            PhoneAction {
                visible: !page.online
                active: true
                iconName: "search"
                text: "Find devices"
                onClicked: link.start()
            }
            PhoneAction {
                visible: page.online && page.pairing
                iconName: "close"
                text: page.phone?.incoming ? "Decline" : "Cancel"
                onClicked: link.command("cancel")
            }
            PhoneAction {
                visible: !!page.phone?.online && !page.connected && (!page.pairing || page.phone.incoming)
                active: true
                iconName: page.phone?.incoming ? "check" : "link"
                text: page.phone?.incoming ? "Accept pairing" : "Pair device"
                onClicked: link.command(page.phone.incoming ? "accept" : "pair")
            }
            PhoneAction {
                visible: page.connected && !!page.phone.ping && !link.busy
                iconName: "cell_tower"
                text: "Ping"
                onClicked: link.command("ping")
            }
            PhoneAction {
                visible: page.connected && !!page.phone.ring && !link.busy
                iconName: "notifications_active"
                text: "Ring"
                onClicked: link.command("ring")
            }
            PhoneAction {
                visible: link.busy
                iconName: "cancel"
                text: "Cancel queue"
                onClicked: link.cancel()
            }
            PhoneAction {
                visible: page.canSend
                Layout.preferredWidth: page.phone?.ping && page.phone?.ring ? 1.6 : 1
                active: true
                iconName: "upload_file"
                text: "Send files"
                onClicked: page.pickFiles()
            }
            PhoneAction {
                visible: link.busy && link.sharing
                iconName: "stop_circle"
                text: "Stop sharing"
                onClicked: page.toggle()
            }
        }
    }
}
