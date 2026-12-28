pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs
import qs.services
import Quickshell.Services.UPower
import "../" as Looks

Item {
    id: stage

    required property var context
    property url backgroundImage
    property real backgroundScale: 1
    readonly property bool networkVisible: ["network", "both"].includes(Prefs.lockDetails)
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
        // Realign to the next minute when the surface appears or resumes.
        interval: 60000 - (stage.now.getSeconds() * 1000 + stage.now.getMilliseconds())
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
    property var forecast: WeatherSource.report
    readonly property int notifications: notifModel?.count ?? 0

    property bool use24h: Prefs.clock24h
    readonly property string timeFormat: use24h ? "hh:mm" : "h:mm AP"
    readonly property string clockText: Qt.formatTime(now, timeFormat).split(" ")[0]
    readonly property int hour: now.getHours()
    readonly property int minute: hour * 60 + now.getMinutes()
    readonly property string today: Qt.formatDate(now, "yyyy-MM-dd")
    // Open-Meteo reports local wall time without a timezone suffix.
    function solarMinute(value) {
        if (typeof value !== "string" || !value.startsWith(today + "T")) return -1
        const date = new Date(value)
        return isNaN(date.getTime()) ? -1 : date.getHours() * 60 + date.getMinutes()
    }
    readonly property int dawn: solarMinute(forecast?.sunrise)
    readonly property int dusk: solarMinute(forecast?.sunset)
    readonly property bool solarTimes: dawn >= 0 && dusk > dawn
    readonly property bool night: solarTimes ? minute < dawn || minute >= dusk
        : forecast && forecast.days?.[0]?.date === today ? !forecast.isDay : hour < 6 || hour >= 19
    readonly property real daylight: solarTimes
        ? Math.max(0, Math.min(1, (minute - dawn + 35) / 70, (dusk - minute + 35) / 70))
        : night ? 0 : 1
    readonly property real twilight: solarTimes
        ? Math.max(0, 1 - Math.min(Math.abs(minute - dawn), Math.abs(minute - dusk)) / 85) : 0
    readonly property real overcast: Math.max(0, Math.min(1, (forecast?.cloudCover ?? 0) / 100))
    readonly property string weatherHint: {
        if (!forecast) return ""
        const current = weatherKind
        const wet = ["rain", "storm", "snow"]
        if (!wet.includes(current)) {
            for (const h of forecast.hours ?? []) {
                const at = new Date(h.time)
                const ahead = at.getTime() - now.getTime()
                if (!(ahead > 0 && ahead <= 3 * 3600000)) continue
                if (wet.includes(WeatherSource.kindFor(h.code, !h.day)) && h.pop >= 50)
                    return WeatherSource.descFor(h.code) + " around " + Qt.formatTime(at, timeFormat)
            }
        }
        if (!solarTimes || wet.includes(current)) return ""
        const next = minute < dawn ? dawn : dusk
        if (next <= minute || next - minute > 90) return ""
        return (next === dawn ? "Sunrise " : "Sunset ") + Qt.formatTime(
            new Date(next === dawn ? forecast.sunrise : forecast.sunset), timeFormat)
    }
    readonly property string weatherKind: forecast ? WeatherSource.kindFor(forecast.code, night) : (night ? "clear-night" : "")
    property string selectedApp: ""
    property var groups: []
    // Wait until ListModel has finished invalidating removed row objects.
    Connections {
        target: stage.notifModel
        function onCountChanged() { Qt.callLater(stage.rebuildGroups); }
        function onDataChanged() { Qt.callLater(stage.rebuildGroups); }
        function onRowsMoved() { Qt.callLater(stage.rebuildGroups); }
        function onModelReset() { Qt.callLater(stage.rebuildGroups); }
    }
    onNotifModelChanged: Qt.callLater(stage.rebuildGroups)
    Component.onCompleted: rebuildGroups()

    function rebuildGroups(): void {
        const apps = new Map();
        for (let i = 0; i < notifications; i++) {
            const entry = notifModel.get(i);
            const name = entry.appName || "System";
            const key = (entry.desktopId || name).toLowerCase();
            if (!apps.has(key))
                apps.set(key, { key, name, summary: entry.summary, indices: [] });
            apps.get(key).indices.push(i);
        }
        groups = Array.from(apps.values());
    }
    readonly property var selectedGroup: groups.find(g => g.key === selectedApp) ?? null
    onNotificationsOpenChanged: if (!notificationsOpen) selectedApp = ""
    onGroupsChanged: {
        if (selectedApp && !groups.some(g => g.key === selectedApp))
            notificationsOpen = false;
    }

    LockWeatherScene {
        anchors.fill: parent
        kind: stage.weatherKind
    }

    RowLayout {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: stage.inset
        spacing: 9
        Text {
            visible: stage.networkVisible
            font.family: Theme.fontFamilyIcon
            font.pixelSize: 18
            color: LockPalette.sky
            text: NetworkState.wiredConnected ? "lan" : NetworkState.wifiConnected ? "wifi" : "wifi_off"
        }
        Text {
            visible: stage.networkVisible
            color: LockPalette.ink
            font.family: "Google Sans Flex"
            font.pixelSize: 15
            textFormat: Text.PlainText
            elide: Text.ElideRight
            Layout.maximumWidth: Math.min(150, stage.width * 0.17)
            text: NetworkState.wiredConnected ? "Ethernet" : NetworkState.wifiConnected ? NetworkState.wifiNetworkName || "Wi-Fi" : "Offline"
        }
        Rectangle { visible: stage.networkVisible; implicitWidth: 1; implicitHeight: 15; color: LockPalette.inkSubtle; opacity: 0.4 }
        Text {
            visible: stage.networkVisible
            font.family: Theme.fontFamilyIcon
            font.pixelSize: 18
            color: LockPalette.sky
            text: BluetoothStatus.connected ? "bluetooth_connected" : "bluetooth"
        }
        Text {
            visible: stage.networkVisible
            color: LockPalette.ink
            font.family: "Google Sans Flex"
            font.pixelSize: 15
            textFormat: Text.PlainText
            elide: Text.ElideRight
            Layout.maximumWidth: Math.min(150, stage.width * 0.17)
            text: BluetoothStatus.connected ? BluetoothStatus.firstActiveDevice?.name || "Connected" : BluetoothStatus.enabled ? "On" : "Off"
        }
        Text {
            visible: ["battery", "both"].includes(Prefs.lockDetails) && !!UPower.displayDevice?.isPresent
            text: Math.round(100 * (UPower.displayDevice?.percentage ?? 0)) + "%"
            font.family: Theme.numericFamily
            font.pixelSize: 15
            color: LockPalette.ink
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

    Component {
        id: forecastLine
        RowLayout {
            spacing: 7
            Text {
                font.family: Theme.fontFamilyIcon
                font.pixelSize: 18
                color: LockPalette.sky
                text: ({
                    "clear": "sunny", "clear-night": "clear_night", "partly": "partly_cloudy_day",
                    "partly-night": "partly_cloudy_night", "fog": "foggy", "rain": "rainy",
                    "snow": "weather_snowy", "storm": "thunderstorm"
                })[stage.weatherKind] ?? "cloud"
            }
            Text {
                Layout.maximumWidth: stage.width - 64
                font.family: "Google Sans Flex"
                font.pixelSize: 15
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: stage.forecast ? [
                    Units.deg(stage.forecast.tempC, stage.forecast.tempF),
                    WeatherSource.descFor(stage.forecast.code),
                    stage.weatherHint || WeatherSource.place.split(",")[0]
                ].filter(Boolean).join("  ·  ") : ""
                color: Qt.alpha(LockPalette.ink, 0.9)
            }
        }
    }

    Item {
        id: main
        anchors.fill: parent
        anchors.topMargin: stage.inset + 32
        anchors.bottomMargin: stage.keyboardOpen ? oskLoader.height + 32 : Math.min(190, stage.height * 0.23)

        Column {
            id: clockColumn
            readonly property real inset: Math.min(Math.max(stage.inset, main.width * 0.085), Math.max(0,(main.width - width) / 2))
            x: Prefs.lockPosition === "left" ? inset : Prefs.lockPosition === "right" ? main.width - width - inset : (main.width - width) / 2
            y: Math.max(0, (authCard.y - height) * 0.55)
            spacing: 2
            visible: height + 12 <= authCard.y
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(stage.width - 32, implicitWidth)
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                elide: Text.ElideRight
                visible: main.height > 290
                text: {
                    const hour = stage.hour;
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
            Loader {
                anchors.horizontalCenter: parent.horizontalCenter
                active: Prefs.lockWeather === "above" && !!stage.forecast && main.height > 365
                visible: active
                sourceComponent: forecastLine
            }
            Text {
                id: clockDigits
                color: LockPalette.ink
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: stage.clockText
                readonly property real clockSize: Math.min(142 * Prefs.lockClockSize / 100,
                    Math.max(48, main.height * 0.2) * Prefs.lockClockSize / 100,
                    Math.max(36, (authCard.y - 128) / 1.35), (main.width - 48) / (3.8 * Prefs.lockWidth / 100))
                readonly property int weight: Math.max(100, Math.min(900,(stage.night ? 310 : stage.hour < 12 ? 440 : 510) + Prefs.lockWeight))
                font.family: Theme.face(Prefs.lockTypeface)
                font.weight: weight
                font.variableAxes: ({
                    "wght": weight, "wdth": Prefs.lockWidth + (stage.night ? 6 : -2),
                    "ROND": stage.night ? 90 : 45
                })
                font.pixelSize: clockSize
                font.letterSpacing: -clockSize * 0.04
                font.features: ({ "tnum": 1 })
                transform: Scale {
                    origin.x: clockDigits.width / 2
                    xScale: Prefs.lockTypeface === "flex" ? 1 : Prefs.lockWidth / 100
                }
                layer.enabled: Prefs.lockDepth && stage.backgroundImage.toString() !== ""
                layer.effect: Looks.LockDepth {
                    imageUrl: stage.backgroundImage
                    clockRect: Qt.vector4d(clockColumn.x + clockDigits.x,main.y + clockColumn.y + clockDigits.y,clockDigits.width,clockDigits.height)
                    frame: Qt.size(stage.width, stage.height)
                    imageScale: stage.backgroundScale
                }
            }
            Loader {
                anchors.horizontalCenter: parent.horizontalCenter
                active: Prefs.lockWeather === "below" && !!stage.forecast && main.height > 365
                visible: active
                sourceComponent: forecastLine
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(stage.width - 48, implicitWidth)
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                elide: Text.ElideRight
                visible: text.length > 0 && main.height > 435
                topPadding: 8
                color: LockPalette.sky
                font.family: "Google Sans Flex"
                font.pixelSize: 15
                text: {
                    if (Agenda.firing) return "Now  ·  " + Agenda.firing.name;
                    if (Chrono.anyTimerRunning) {
                        const timer = Chrono.headline;
                        if (timer?.kind === "timer")
                            return (timer.label || "Timer") + "  ·  " + Chrono.countdown(timer.left);
                    }
                    const next = Agenda.next;
                    return Agenda.soon && next ? Qt.formatDateTime(next.at, "ddd " + stage.timeFormat) + "  ·  " + next.item.name : "";
                }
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
            group: stage.notificationsOpen ? stage.selectedGroup : null
            dndEnabled: stage.dndEnabled
            onToggleDndRequested: stage.toggleDndRequested()
            onDismissNotificationRequested: (index, notifObj) => stage.dismissNotificationRequested(index, notifObj)
            onClearNotificationsRequested: stage.clearNotificationsRequested()
        }
        Item {
            width: parent.width
            height: list.height
            visible: !stage.notificationsOpen && stage.notifications > 0 && Prefs.lockAlerts !== "count"

            ListView {
                id: list
                width: parent.width
                readonly property int rowHeight: Prefs.lockAlerts === "compact" ? 28 : 48
                height: Math.min(stage.groups.length, stage.height < 650 ? 2 : 3) * rowHeight
                clip: true
                interactive: false
                model: stage.groups
                onCountChanged: positionViewAtBeginning()

                delegate: Column {
                    id: groupRow
                    required property var modelData
                    TapHandler {
                        onTapped: {
                            stage.selectedApp = groupRow.modelData.key;
                            stage.notificationsOpen = true;
                        }
                    }
                    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                    width: list.width
                    height: list.rowHeight
                    spacing: 2
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignRight
                        text: groupRow.modelData.name + "   ·   " + groupRow.modelData.indices.length + "   ⌃"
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
                        visible: Prefs.lockAlerts !== "compact"
                        text: groupRow.modelData.summary
                        opacity: hover.hovered ? 1 : 0.88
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
