pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs
import qs.services

Item {
    id: stage

    required property var context
    property bool previewMode: false
    property bool recordingActive: false
    property var notifModel: null
    property bool dndEnabled: false
    property bool keyboardOpen: false

    property date now: new Date()
    property string kbdLayout: ""
    property bool capsLock: false

    signal submitted()
    signal toggleDndRequested()
    signal dismissNotificationRequested(int index, var notifObj)
    signal clearNotificationsRequested()
    signal closePreviewRequested()

    function focusPassword(): void {
        authCard.focusPassword();
    }

    Timer {
        interval: 1000
        repeat: true
        running: stage.visible
        triggeredOnStart: true
        onTriggered: stage.now = new Date()
    }

    Process {
        id: kbdProc
        running: stage.visible
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    const list = d.keyboards || [];
                    const kb = list.find(k => k.main) || list[0] || ({});
                    stage.kbdLayout = String(kb.active_keymap || "");
                    stage.capsLock = Boolean(kb.capsLock);
                } catch (_) {}
            }
        }
    }

    property bool notificationsOpen: false
    property bool powerOpen: false
    readonly property int inset: Math.max(16, Math.min(48, Math.round(width * 0.035)))
    readonly property var forecast: WeatherSource.report
    readonly property int notifications: notifModel?.count ?? 0

    RowLayout {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: stage.inset
        spacing: 9
        Text {
            font.family: Theme.fontFamilyIcon
            font.pixelSize: 18
            color: LockPalette.sky
            text: NetworkState.wiredConnected ? "lan" : NetworkState.wifiConnected ? "wifi" : "wifi_off"
        }
        Text {
            color: LockPalette.ink
            font.family: "Google Sans Flex"
            font.pixelSize: 15
            textFormat: Text.PlainText
            elide: Text.ElideRight
            Layout.maximumWidth: Math.min(150, stage.width * 0.17)
            text: NetworkState.wiredConnected ? "Ethernet" : NetworkState.wifiConnected ? NetworkState.wifiNetworkName || "Wi-Fi" : "Offline"
        }
        Rectangle { implicitWidth: 1; implicitHeight: 15; color: LockPalette.inkSubtle; opacity: 0.4 }
        Text {
            font.family: Theme.fontFamilyIcon
            font.pixelSize: 18
            color: LockPalette.sky
            text: BluetoothStatus.connected ? "bluetooth_connected" : "bluetooth"
        }
        Text {
            color: LockPalette.ink
            font.family: "Google Sans Flex"
            font.pixelSize: 15
            textFormat: Text.PlainText
            elide: Text.ElideRight
            Layout.maximumWidth: Math.min(150, stage.width * 0.17)
            text: BluetoothStatus.connected ? BluetoothStatus.firstActiveDevice?.name || "Connected" : BluetoothStatus.enabled ? "On" : "Off"
        }
        Text {
            font.family: Theme.fontFamilyIcon
            font.pixelSize: 18
            text: "power_settings_new"
            color: powerMouse.containsMouse ? LockPalette.sky : LockPalette.inkMuted
            horizontalAlignment: Text.AlignHCenter
            Layout.preferredWidth: 32
            MouseArea {
                id: powerMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: stage.powerOpen = !stage.powerOpen
            }
        }
    }
    Text {
        font.family: "Google Sans Flex"
        textFormat: Text.PlainText
        elide: Text.ElideRight
        visible: stage.previewMode
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.margins: stage.inset
        text: "Preview  ·  Esc"
        font.pixelSize: 12
        color: LockPalette.inkMuted
        MouseArea { anchors.fill: parent; onClicked: stage.closePreviewRequested() }
    }
    LockPowerCard {
        visible: stage.powerOpen
        z: 3
        width: Math.min(380, stage.width - 32)
        height: implicitHeight
        anchors.right: parent.right
        anchors.rightMargin: stage.inset
        y: stage.inset + 36
    }

    Item {
        id: main
        anchors.fill: parent
        anchors.topMargin: stage.inset + 32
        anchors.bottomMargin: stage.keyboardOpen ? oskLoader.height + 32 : Math.min(190, stage.height * 0.23)

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(0, (parent.height - (height + authCard.height)) * 0.27)
            spacing: 2
            visible: !stage.keyboardOpen || main.height > authCard.height + height + 18
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(stage.width - 32, implicitWidth)
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: {
                    const hour = stage.now.getHours();
                    const period = hour < 5 || hour >= 21 ? "night" : hour < 12 ? "morning" : hour < 17 ? "afternoon" : "evening";
                    return "Good " + period + ", " + authCard.displayUser;
                }
                color: LockPalette.ink
                font.family: "Google Sans Flex"
                font.pixelSize: 19
                font.weight: Font.Medium
                bottomPadding: 4
            }
            Text {
                font.family: "Google Sans Flex"
                textFormat: Text.PlainText
                elide: Text.ElideRight
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(stage.now, "dddd, d MMMM")
                color: LockPalette.sky
                font.pixelSize: 21
            }
            Text {
                color: LockPalette.ink
                font.family: "Google Sans Flex"
                textFormat: Text.PlainText
                elide: Text.ElideRight
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(stage.now, "h:mm AP").split(" ")[0]
                font.pixelSize: Math.min(126, Math.max(52, main.height * 0.18))
                font.weight: Font.Light
                font.letterSpacing: -5
                font.features: ({ "tnum": 1 })
            }
            Text {
                font.family: "Google Sans Flex"
                font.pixelSize: 15
                textFormat: Text.PlainText
                elide: Text.ElideRight
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(stage.width - 32, implicitWidth)
                horizontalAlignment: Text.AlignHCenter
                text: [WeatherSource.place.split(",")[0],
                    stage.forecast ? Units.deg(stage.forecast.tempC, stage.forecast.tempF) : "",
                    stage.forecast ? WeatherSource.descFor(stage.forecast.code) : ""].filter(Boolean).join("  ·  ")
                color: LockPalette.inkMuted
            }
        }

        LockAuthCard {
            id: authCard
            width: Math.min(360, parent.width - 32)
            height: implicitHeight
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(0, (parent.height - height) * (stage.keyboardOpen ? 0.92 : 0.69))
            context: stage.context
            kbdLayout: stage.kbdLayout
            capsLock: stage.capsLock
            keyboardOpen: stage.keyboardOpen
            onCapsLockToggled: stage.capsLock = !stage.capsLock
            onSubmitted: stage.submitted()
            onToggleKeyboardRequested: {
                stage.keyboardOpen = !stage.keyboardOpen;
                stage.focusPassword();
            }
        }
    }

    LockMediaCard {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: stage.inset
        width: Math.min(390, (stage.width - stage.inset * 2) * 0.48)
        height: implicitHeight
        visible: hasPlayer && !stage.keyboardOpen
    }

    Column {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: stage.inset
        width: Math.min(360, (stage.width - stage.inset * 2) * 0.48)
        visible: !stage.keyboardOpen
        spacing: 8

        LockNotifCard {
            visible: stage.notificationsOpen
            width: parent.width
            height: Math.min(310, stage.height * 0.39)
            notifModel: stage.notifModel
            dndEnabled: stage.dndEnabled
            onToggleDndRequested: stage.toggleDndRequested()
            onDismissNotificationRequested: (index, notifObj) => stage.dismissNotificationRequested(index, notifObj)
            onClearNotificationsRequested: stage.clearNotificationsRequested()
        }
        Item {
            width: parent.width
            height: list.height
            visible: !stage.notificationsOpen && stage.notifications > 0

            ListView {
                id: list
                width: parent.width
                readonly property int rowHeight: 48
                height: Math.min(stage.notifications, stage.height < 650 ? 2 : 3) * rowHeight
                clip: true
                interactive: false
                model: stage.notifModel
                onCountChanged: positionViewAtBeginning()

                delegate: Column {
                    required property string appName
                    required property string summary
                    width: list.width
                    height: list.rowHeight
                    spacing: 2
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignRight
                        text: parent.appName || "System"
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: LockPalette.lavender
                        font.family: "Google Sans Flex"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignRight
                        text: parent.summary
                        textFormat: Text.PlainText
                        maximumLineCount: 1
                        elide: Text.ElideRight
                        color: LockPalette.ink
                        font.family: "Google Sans Flex"
                        font.pixelSize: 15
                    }
                }
            }
        }
        Item {
            width: parent.width
            height: 32
            Row {
                id: notificationHeader
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Text {
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 18
                    color: LockPalette.sky
                    text: stage.dndEnabled ? "notifications_paused" : "notifications"
                }
                Text {
                    font.family: "Google Sans Flex"
                    font.pixelSize: 15
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    text: stage.notifications ? stage.notifications + (stage.notifications === 1 ? " notification" : " notifications") : "No notifications"
                    color: LockPalette.inkMuted
                }
                Text {
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 18
                    text: stage.notificationsOpen ? "expand_more" : "expand_less"; color: LockPalette.inkMuted
                }
            }
            MouseArea {
                anchors.right: parent.right
                width: notificationHeader.width
                height: parent.height
                cursorShape: Qt.PointingHandCursor
                onClicked: stage.notificationsOpen = !stage.notificationsOpen
            }
        }
        DragHandler {
            enabled: !stage.notificationsOpen
            target: null
            xAxis.enabled: false
            onActiveTranslationChanged: {
                if (active && activeTranslation.y < -28) stage.notificationsOpen = true;
            }
        }
        WheelHandler {
            enabled: !stage.notificationsOpen
            onWheel: event => {
                if (event.angleDelta.y || event.pixelDelta.y) {
                    stage.notificationsOpen = true;
                    event.accepted = true;
                }
            }
        }
    }
    // Lazy On-Screen Keyboard Drawer (zero startup overhead when closed)
    Loader {
        id: oskLoader
        active: stage.keyboardOpen
        asynchronous: false
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        width: Math.min(540, parent.width - 48)
        z: 15
        sourceComponent: IrisLockKeyboard {
            onKeyClicked: key => authCard.appendKey(key)
            onBackspaceClicked: authCard.backspace()
            onEnterClicked: stage.submitted()
            onCloseRequested: {
                stage.keyboardOpen = false;
                stage.focusPassword();
            }
        }
    }
}
