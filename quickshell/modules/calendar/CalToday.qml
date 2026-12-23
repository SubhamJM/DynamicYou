import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.lucidbar
import "../"
import "../matusnip" as Matus

Item {
    id: page
    readonly property var tone: Theme.toneFor("time")

    property var host: null
    readonly property bool live: visible && !!host?.expanded && host.tab === "today"
    property date now: Loc.now()
    readonly property var wx: WeatherSource.report
    readonly property var forecast: page.wx?.days?.slice(1, 6) ?? []
    readonly property bool night: page.wx ? !page.wx.isDay : (page.now.getHours() < 6 || page.now.getHours() >= 20)
    // Compare local hour labels so half-hour UTC offsets stay aligned with the clock.
    readonly property string currentHour: Qt.formatDateTime(page.now, "yyyy-MM-ddTHH")
    readonly property var hours: {
        if (!page.wx || !page.wx.hours) return [];
        const out = [{
            code: page.wx.code,
            day: page.wx.isDay,
            tempC: page.wx.tempC,
            tempF: page.wx.tempF
        }];
        for (let i = 0; i < page.wx.hours.length && out.length < 24; ++i)
            if (page.wx.hours[i].time.slice(0, 13) > page.currentHour)
                out.push(page.wx.hours[i]);
        return out;
    }

    readonly property string userName: Quickshell.env("USER") || ""
    readonly property string greeting: {
        var h = page.now.getHours();
        if (h < 5) return I18n.tr("Still up?");
        if (h < 12) return I18n.tr("Good morning");
        if (h < 18) return I18n.tr("Good afternoon");
        if (h < 22) return I18n.tr("Good evening");
        return I18n.tr("Good night");
    }


    Timer {
        interval: 1000
        repeat: true
        running: page.visible
        triggeredOnStart: true
        onTriggered: page.now = Loc.now()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 190
                Layout.fillHeight: true
                radius: 15
                color: Theme.glassLow

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 8

                    CalText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: page.greeting + (page.userName ? ", " + page.userName : "")
                        color: Theme.subtext
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Rectangle {
                            id: dial
                            anchors.centerIn: parent
                            width: Math.min(parent.width, parent.height)
                            height: width
                            radius: width / 2
                            color: page.tone.container

                            Repeater {
                                model: 60
                                delegate: Item {
                                    required property int index
                                    anchors.fill: parent
                                    rotation: index * 6
                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: 9
                                        width: index % 5 ? 1 : 2
                                        height: index % 5 ? 2 : 7
                                        radius: 1
                                        color: Qt.alpha(page.tone.onContainer, index % 5 ? 0.38 : 0.85)
                                    }
                                }
                            }
                            Repeater {
                                model: 3
                                delegate: Item {
                                    required property int index
                                    anchors.fill: parent
                                    rotation: index === 0 ? page.now.getHours() * 30 + page.now.getMinutes() / 2
                                        : index === 1 ? page.now.getMinutes() * 6 + page.now.getSeconds() / 10
                                        : page.now.getSeconds() * 6
                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.verticalCenter
                                        anchors.bottomMargin: index === 2 ? -10 : 0
                                        width: [6, 4, 1.5][index]
                                        height: dial.width * [0.24, 0.36, 0.44][index]
                                        radius: width / 2
                                        color: Qt.alpha(page.tone.onContainer, [1, 0.82, 0.62][index])
                                    }
                                }
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                width: 9
                                height: 9
                                radius: 5
                                color: page.tone.onContainer
                            }
                        }
                    }

                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 5
                        CalText {
                            id: clockDigits
                            text: Prefs.clock24h ? Qt.formatTime(page.now, "HH:mm") : (page.now.getHours() % 12 || 12) + Qt.formatTime(page.now, ":mm")
                            font.pixelSize: 40
                            tabular: true
                            weightAxis: 480
                            renderType: Text.NativeRendering
                        }
                        CalText {
                            visible: !Prefs.clock24h
                            anchors.baseline: clockDigits.baseline
                            text: page.now.getHours() < 12 ? I18n.tr("AM") : I18n.tr("PM")
                            font.pixelSize: 12
                            color: page.tone.accent
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Qt.alpha(Theme.text, 0.1)
                    }

                    Column {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 2
                        CalText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            font.pixelSize: 18
                            color: page.tone.accent
                            text: page.now.toLocaleDateString(I18n.locale, I18n.tr("dddd"))
                        }
                        CalText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            font.pixelSize: 12
                            color: Theme.subtext
                            text: page.now.toLocaleDateString(I18n.locale, I18n.tr("d MMMM yyyy"))
                        }
                    }
                }
            }

            // Right: Borderless Weather Card
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 15
                color: Theme.glassLow

                Column {
                    visible: page.wx === null
                    anchors.centerIn: parent
                    spacing: 8

                    CalIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: WeatherSource.busy ? "sync" : "cloud_off"
                        font.pixelSize: 28
                        color: Theme.subtext
                    }

                    CalText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        font.pixelSize: 13
                        weightAxis: 440
                        color: Theme.subtext
                        text: WeatherSource.lastError !== ""
                            ? I18n.tr("Weather unavailable — %1", WeatherSource.lastError)
                            : I18n.tr("Fetching forecast…")
                    }
                }

                ColumnLayout {
                    visible: page.wx !== null
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: Agenda.next ? 5 : 10

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 84
                        radius: 14
                        color: page.tone.container

                        WeatherHeroArtwork {
                            anchors.fill: parent
                            isOpen: page.live
                            isNight: page.night
                            ink: page.tone.onContainer
                            effect: {
                                const code = page.wx?.code ?? 0;
                                if (code === 0) return "clear";
                                if (code <= 3) return "clouds";
                                return ({"storm":"thunderstorm"})[WeatherSource.kindFor(code, false)] ?? WeatherSource.kindFor(code, false);
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 12
                            WeatherIcon {
                                size: 48
                                animate: false
                                kind: WeatherSource.kindFor(page.wx?.code ?? 0, page.night)
                                tint: Qt.alpha(page.tone.onContainer, 0.78)
                                cloudColor: page.tone.onContainer
                            }
                            Column {
                                Layout.fillWidth: true
                                spacing: 1
                                Row {
                                    spacing: 12
                                    CalText {
                                        font.pixelSize: 32
                                        weightAxis: 620
                                        text: page.wx ? Units.deg(page.wx.tempC, page.wx.tempF) : ""
                                        color: page.tone.onContainer
                                    }
                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        Repeater {
                                            model: page.wx?.days?.[0] ? [true, false] : []
                                            delegate: CalText {
                                                required property bool modelData
                                                readonly property var day: page.wx?.days?.[0]
                                                text: !day ? "" : modelData ? "↑ " + Units.deg(day.maxC, day.maxF) : "↓ " + Units.deg(day.minC, day.minF)
                                                font.pixelSize: 11
                                                color: page.tone.onContainer
                                            }
                                        }
                                    }
                                }
                                CalText {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    font.pixelSize: 12
                                    color: page.tone.onContainer
                                    text: page.wx ? WeatherSource.descFor(page.wx.code) + "  ·  " + WeatherSource.place : ""
                                }
                            }
                            Column {
                                spacing: 7
                                Repeater {
                                    model: [page.wx?.sunrise, page.wx?.sunset]
                                    delegate: Row {
                                        required property var modelData
                                        required property int index
                                        spacing: 6
                                        CalIcon {
                                            text: index ? "nights_stay" : "wb_twilight"
                                            font.pixelSize: 15
                                            color: page.tone.onContainer
                                        }
                                        CalText {
                                            width: 46
                                            text: index ? I18n.tr("Sunset") : I18n.tr("Sunrise")
                                            font.pixelSize: 11
                                            color: page.tone.onContainer
                                        }
                                        CalText {
                                            text: modelData ? new Date(modelData).toLocaleTimeString(I18n.locale, Prefs.clock24h ? "HH:mm" : "h:mm AP") : "—"
                                            font.pixelSize: 11
                                            tabular: true
                                            color: page.tone.onContainer
                                        }
                                    }
                                }
                            }
                        }
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 4
                        columnSpacing: 10
                        rowSpacing: 8
                        Repeater {
                            model: page.wx ? [
                                ["thermostat", I18n.tr("Feels %1", Units.deg(page.wx.feelsC, page.wx.feelsF))],
                                ["water_drop", page.wx.humidity + "%"],
                                ["air", Units.wind(page.wx.windKmph, page.wx.windMph) + " " + (page.wx.windDir || "")],
                                ["light_mode", "UV " + page.wx.uv],
                                ["umbrella", page.wx.pop + "%"],
                                ["rainy", page.wx.precip + " mm"],
                                ["cloud", page.wx.cloudCover == null ? "—" : page.wx.cloudCover + "%"],
                                ["speed", page.wx.pressure ? page.wx.pressure + " hPa" : "—"]
                            ] : []
                            delegate: Row {
                                required property var modelData
                                Layout.preferredWidth: 100
                                Layout.fillWidth: true
                                spacing: 6
                                CalIcon { text: modelData[0]; font.pixelSize: 16; color: page.tone.accent }
                                CalText { text: modelData[1]; font.pixelSize: 12; tabular: true }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        visible: page.hours.length > 0
                        CalText {
                            Layout.fillWidth: true
                            text: I18n.tr("Hourly forecast")
                            color: Theme.subtext
                            font.pixelSize: 12
                            weightAxis: 480
                        }
                        Rectangle {
                            visible: hoursView.contentWidth > hoursView.width
                            implicitWidth: 68
                            implicitHeight: 3
                            radius: 2
                            color: Qt.alpha(Theme.text, 0.12)
                            Rectangle {
                                x: parent.width * hoursView.visibleArea.xPosition
                                width: parent.width * hoursView.visibleArea.widthRatio
                                height: parent.height
                                radius: 2
                                color: page.tone.accent
                            }
                        }
                    }

                    Flickable {
                        id: hoursView
                        Layout.fillWidth: true
                        visible: page.hours.length > 0
                        Layout.preferredHeight: Agenda.next ? 70 : 82
                        clip: true
                        contentWidth: hourRow.implicitWidth
                        contentHeight: height
                        boundsBehavior: Flickable.StopAtBounds
                        flickableDirection: Flickable.HorizontalFlick
                        onVisibleChanged: if (visible) contentX = 0
                        WheelHandler {
                            target: null
                            onWheel: event => {
                                hoursView.contentX = Math.max(0, Math.min(hoursView.contentWidth - hoursView.width,
                                    hoursView.contentX - (event.pixelDelta.x || event.pixelDelta.y || (event.angleDelta.x || event.angleDelta.y) / 120 * (hoursView.width + 4) / 8)));
                                event.accepted = true;
                            }
                        }

                        Row {
                            id: hourRow
                            height: hoursView.height
                            spacing: 4

                            Repeater {
                                model: page.hours

                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    width: (hoursView.width + hourRow.spacing) / Math.max(1, Math.min(8, page.hours.length)) - hourRow.spacing
                                    opacity: page.live ? 1 : 0
                                    Behavior on opacity {
                                        enabled: page.live
                                        SequentialAnimation {
                                            PauseAnimation { duration: Math.min(index, 8) * 26 }
                                            NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                                        }
                                    }
                                    height: parent.height
                                    radius: 7
                                    color: index === 0 ? page.tone.container : hourHover.hovered ? Theme.glassHighest : Qt.alpha(Theme.text, modelData.day ? 0.065 : 0.035)
                                    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                                    HoverHandler { id: hourHover }

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 3

                                        CalText {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            font.pixelSize: 10
                                            weightAxis: index === 0 ? 480 : 430
                                            color: index === 0 ? page.tone.onContainer : Theme.subtext
                                            tabular: true
                                            text: index === 0
                                                ? I18n.tr("Now")
                                                : new Date(modelData.time).toLocaleTimeString(I18n.locale, Prefs.clock24h ? I18n.tr("HH") : I18n.tr("h AP")).replace(":00", "")
                                        }

                                        WeatherIcon {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            size: 22
                                            animate: false
                                            kind: WeatherSource.kindFor(modelData.code, !modelData.day)
                                            tint: index === 0 ? page.tone.onContainer : page.tone.accent
                                            cloudColor: index === 0 ? Qt.alpha(page.tone.onContainer, 0.8) : Theme.subtext
                                        }

                                        CalText {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            font.pixelSize: 12
                                            weightAxis: index === 0 ? 600 : 460
                                            color: index === 0 ? page.tone.onContainer : Theme.text
                                            tabular: true
                                            text: Units.deg(modelData.tempC, modelData.tempF)
                                        }

                                    }
                                }
                            }
                        }
                    }

                    CalText {
                        visible: page.forecast.length > 0
                        text: I18n.tr("Daily forecast")
                        color: Theme.subtext
                        font.pixelSize: 12
                        weightAxis: 480
                    }

                    Row {
                        visible: page.forecast.length > 0
                        Layout.fillWidth: true
                        spacing: 4
                        Repeater {
                            model: page.forecast
                            delegate: Item {
                                required property var modelData
                                width: (parent.width + parent.spacing) / page.forecast.length - parent.spacing
                                height: 54
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 3
                                    Row {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        spacing: 6
                                        CalText {
                                            text: new Date(modelData.date + "T12:00").toLocaleDateString(I18n.locale, I18n.tr("ddd"))
                                            font.pixelSize: 12
                                        }
                                        CalText { text: modelData.pop + "%"; color: Theme.subtext; font.pixelSize: 11 }
                                    }
                                    Row {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        spacing: 4
                                        WeatherIcon {
                                            size: 20
                                            animate: false
                                            kind: WeatherSource.kindFor(modelData.code, false)
                                            tint: page.tone.accent
                                            cloudColor: Theme.subtext
                                        }
                                        CalText {
                                            anchors.verticalCenter: parent.verticalCenter
                                            font.pixelSize: 11
                                            tabular: true
                                            text: Units.deg(modelData.maxC, modelData.maxF) + " / " + Units.deg(modelData.minC, modelData.minF)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Only reserve space for a scheduled reminder.
        Rectangle {
            visible: !!Agenda.next
            Layout.fillWidth: true
            Layout.preferredHeight: 58
            radius: 12
            color: Theme.glassCard

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 10
                    color: Agenda.next ? Qt.alpha(page.tone.accent, 0.16) : Qt.alpha(Theme.text, 0.07)

                    CalIcon {
                        anchors.centerIn: parent
                        text: Agenda.next ? "notifications_active" : "event_available"
                        font.pixelSize: 18
                        filled: true
                        color: Agenda.next ? page.tone.accent : Theme.subtext
                    }
                }

                Column {
                    Layout.fillWidth: true
                    spacing: 1

                    CalText {
                        width: parent.width
                        font.pixelSize: 13
                        weightAxis: 460
                        elide: Text.ElideRight
                        text: Agenda.next ? Agenda.next.item.name : I18n.tr("Nothing coming up")
                    }

                    CalText {
                        width: parent.width
                        font.pixelSize: 11
                        weightAxis: 420
                        color: Theme.subtext
                        elide: Text.ElideRight
                        tabular: true
                        text: Agenda.next
                            ? Agenda.next.at.toLocaleDateString(I18n.locale, I18n.tr("ddd d MMM"))
                                + "  ·  " + Agenda.timeText(Agenda.next.item)
                                + "  ·  " + Agenda.untilText(Agenda.next.at)
                            : I18n.tr("Reminders you add show up here")
                    }
                }


            }
        }
    }
}
