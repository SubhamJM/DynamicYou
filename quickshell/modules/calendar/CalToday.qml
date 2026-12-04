import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.lucidbar
import "../"
import "../matusnip" as Matus
import "../matusctrl" as MatusCtrl

Item {
    id: page
    readonly property var tone: Theme.toneFor("time")

    property var host: null
    property date now: Loc.now()
    readonly property var wx: WeatherSource.report
    readonly property bool night: page.wx ? !page.wx.isDay : (page.now.getHours() < 6 || page.now.getHours() >= 20)
    readonly property var hours: {
        if (!page.wx || !page.wx.hours) return [];
        const out = [{
            code: page.wx.code,
            day: page.wx.isDay,
            tempC: page.wx.tempC,
            tempF: page.wx.tempF
        }];
        for (let i = 3; i < page.wx.hours.length && out.length < 8; i += 3)
            out.push(page.wx.hours[i]);
        return out;
    }

    readonly property var hourlyTemperatures: page.hours.map(hour => Number(hour.tempC))
    readonly property real hourlyLow: page.hourlyTemperatures.length ? Math.min(...page.hourlyTemperatures) : 0
    readonly property real hourlyHigh: page.hourlyTemperatures.length ? Math.max(...page.hourlyTemperatures) : 0

    readonly property string userName: Quickshell.env("USER") || ""
    readonly property string greeting: {
        var h = page.now.getHours();
        if (h < 5) return I18n.tr("Still up?");
        if (h < 12) return I18n.tr("Good morning");
        if (h < 18) return I18n.tr("Good afternoon");
        if (h < 22) return I18n.tr("Good evening");
        return I18n.tr("Good night");
    }

    signal addRequested()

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

            // Left: Lifted Borderless Clock Hero Card
            Rectangle {
                Layout.preferredWidth: 244
                Layout.fillHeight: true
                radius: 15
                color: Theme.surfaceHigh
                clip: true

                Matus.MaterialShape {
                    anchors.centerIn: parent
                    width: 178
                    height: 178
                    rotation: clockHover.hovered ? 0 : -12
                    shape: clockHover.hovered ? Matus.MaterialShape.Shape.Cookie4Sided : Matus.MaterialShape.Shape.Square
                    color: Qt.alpha(Theme.text, 0.065)
                    Behavior on rotation { Matus.MatusAnim { type: Matus.MatusAnim.DefaultSpatial } }
                }

                HoverHandler { id: clockHover }

                Column {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 2

                    CalText {
                        font.pixelSize: 19
                        weightAxis: 620
                        color: Theme.text
                        text: page.now.toLocaleDateString(I18n.locale, I18n.tr("dddd"))
                    }

                    CalText {
                        font.pixelSize: 12
                        weightAxis: 430
                        color: Theme.subtext
                        text: page.now.toLocaleDateString(I18n.locale, I18n.tr("d MMMM yyyy"))
                    }
                }

                // Giant stacked crisp clock
                Column {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -7
                    spacing: -14

                    CalText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        font.pixelSize: 64
                        weightAxis: 630
                        tabular: true
                        color: Theme.text
                        text: {
                            const h = page.now.getHours();
                            return Prefs.clock24h ? String(h).padStart(2, "0") : String(h % 12 === 0 ? 12 : h % 12).padStart(2, "0");
                        }
                    }

                    CalText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        font.pixelSize: 64
                        weightAxis: 630
                        tabular: true
                        color: page.tone.accent
                        text: String(page.now.getMinutes()).padStart(2, "0")
                    }
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 14
                    spacing: 6

                    Rectangle {
                        visible: !Prefs.clock24h
                        anchors.verticalCenter: parent.verticalCenter
                        width: ampmText.implicitWidth + 14
                        height: 22
                        radius: 6
                        color: page.tone.accent

                        CalText {
                            id: ampmText
                            anchors.centerIn: parent
                            font.pixelSize: 10
                            weightAxis: 480
                            color: page.tone.onAccent
                            text: page.now.getHours() < 12 ? I18n.tr("AM") : I18n.tr("PM")
                        }
                    }

                    CalText {
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: 12
                        weightAxis: 430
                        color: Theme.subtext
                        text: page.greeting + (page.userName !== "" ? ", " + page.userName : "")
                    }
                }
            }

            // Right: Borderless Weather Card
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 15
                color: Theme.surfaceHigh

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
                    spacing: 10

                    // Current Condition Header
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Matus.MaterialShape {
                            Layout.preferredWidth: 56
                            Layout.preferredHeight: 56
                            shape: weatherHover.hovered
                                ? Matus.MaterialShape.Shape.Cookie4Sided
                                : (page.night ? Matus.MaterialShape.Shape.Square : Matus.MaterialShape.Shape.Sunny)
                            color: Qt.alpha(page.tone.accent, 0.20)

                            HoverHandler { id: weatherHover }

                            WeatherIcon {
                                anchors.centerIn: parent
                                size: 36
                                kind: page.wx ? WeatherSource.kindFor(page.wx.code, page.night) : "clear"
                                tint: page.tone.accent
                                cloudColor: Theme.text
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                width: parent.width
                                spacing: 8

                                CalText {
                                    font.pixelSize: 34
                                    weightAxis: 650
                                    tabular: true
                                    text: page.wx ? Units.deg(page.wx.tempC, page.wx.tempF) : ""
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    visible: WeatherSource.place !== ""
                                    Layout.preferredHeight: 24
                                    Layout.preferredWidth: Math.min(180, placeRow.implicitWidth + 16)
                                    radius: 6
                                    color: Theme.surfaceHighest

                                    Row {
                                        id: placeRow
                                        anchors.centerIn: parent
                                        spacing: 4

                                        CalIcon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "location_on"
                                            font.pixelSize: 13
                                            filled: true
                                            color: page.tone.accent
                                        }

                                        CalText {
                                            anchors.verticalCenter: parent.verticalCenter
                                            font.pixelSize: 11
                                            weightAxis: 440
                                            color: Theme.subtext
                                            width: Math.min(implicitWidth, 140)
                                            elide: Text.ElideRight
                                            text: WeatherSource.place
                                        }
                                    }
                                }
                            }

                            CalText {
                                font.pixelSize: 12
                                weightAxis: 440
                                color: Theme.subtext
                                tabular: true
                                text: page.wx
                                    ? WeatherSource.descFor(page.wx.code)
                                        + (page.wx.days && page.wx.days.length
                                            ? "  ·  " + Units.deg(page.wx.days[0].maxC, page.wx.days[0].maxF) + " / " + Units.deg(page.wx.days[0].minC, page.wx.days[0].minF)
                                            : "")
                                    : ""
                            }
                        }
                    }

                    // Weather Metric Pills
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: page.wx ? [
                                ["thermostat", I18n.tr("Feels %1", Units.deg(page.wx.feelsC, page.wx.feelsF))],
                                ["water_drop", page.wx.humidity + "%"],
                                ["air", Units.wind(page.wx.windKmph, page.wx.windMph) + " " + (page.wx.windDir || "")],
                                ["umbrella", (page.wx.pop || 0) + "%"],
                                ["light_mode", "UV " + page.wx.uv]
                            ] : []

                            delegate: Rectangle {
                                required property var modelData
                                width: chipRow.implicitWidth + 16
                                height: 26
                                radius: 7
                                color: Theme.surfaceHighest

                                Row {
                                    id: chipRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    CalIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData[0]
                                        font.pixelSize: 14
                                        color: page.tone.accent
                                    }

                                    CalText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        font.pixelSize: 11
                                        weightAxis: 450
                                        tabular: true
                                        text: modelData[1]
                                    }
                                }
                            }
                        }
                    }

                    CalText {
                        visible: page.hours.length > 0
                        text: I18n.tr("Hourly forecast")
                        color: Theme.subtext
                        font.pixelSize: 11
                        weightAxis: 650
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        visible: page.hours.length > 0
                        Layout.preferredHeight: 92
                        radius: 10
                        color: Theme.surfaceHighest

                        Row {
                            anchors.fill: parent
                            anchors.margins: 6

                            Repeater {
                                model: page.hours

                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    width: parent.width / Math.max(1, page.hours.length)
                                    height: parent.height
                                    radius: 7
                                    color: Qt.alpha(page.tone.accent, index === 0 ? 0.16 : hourHover.hovered ? 0.10 : 0)
                                    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                                    HoverHandler { id: hourHover }

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 3

                                        CalText {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            font.pixelSize: 10
                                            weightAxis: index === 0 ? 480 : 430
                                            color: index === 0 ? page.tone.accent : Theme.subtext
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
                                            tint: page.tone.accent
                                            cloudColor: Theme.subtext
                                        }

                                        CalText {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            font.pixelSize: 12
                                            weightAxis: 460
                                            tabular: true
                                            text: Units.deg(modelData.tempC, modelData.tempF)
                                        }

                                        Item {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 24
                                            height: 12

                                            Rectangle {
                                                anchors.bottom: parent.bottom
                                                width: parent.width
                                                height: 3 + 9 * (modelData.tempC - page.hourlyLow)
                                                    / Math.max(1, page.hourlyHigh - page.hourlyLow)
                                                radius: 2
                                                color: Qt.alpha(page.tone.accent, hourHover.hovered || index === 0 ? 0.88 : 0.38)
                                                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    CalText {
                        visible: page.wx && page.wx.days && page.wx.days.length > 1
                        text: I18n.tr("Daily forecast")
                        color: Theme.subtext
                        font.pixelSize: 11
                        weightAxis: 650
                    }

                    Row {
                        Layout.fillWidth: true

                        Repeater {
                            model: page.wx && page.wx.days ? page.wx.days.slice(1, 6) : []

                            delegate: Item {
                                required property var modelData
                                width: parent.width / 5
                                height: 34

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 1

                                        CalText {
                                            font.pixelSize: 11
                                            weightAxis: 460
                                            text: new Date(modelData.date + "T12:00").toLocaleDateString(I18n.locale, I18n.tr("ddd"))
                                        }

                                        CalText {
                                            font.pixelSize: 10
                                            weightAxis: 430
                                            tabular: true
                                            color: Theme.subtext
                                            text: Units.deg(modelData.maxC, modelData.maxF) + " / " + Units.deg(modelData.minC, modelData.minF)
                                        }
                                    }

                                    WeatherIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        size: 20
                                        animate: false
                                        kind: WeatherSource.kindFor(modelData.code, false)
                                        tint: page.tone.accent
                                        cloudColor: Theme.subtext
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Bottom: Next Reminder Card
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 58
            radius: 12
            color: Theme.surfaceHigh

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

                MatusCtrl.MatusExpressiveButton {
                    Layout.preferredHeight: 32
                    buttonHeight: 32
                    squareRadius: 10
                    pressedRadius: 7
                    horizontalPadding: 12
                    fontSize: 12
                    fontWeightAxis: 460
                    iconSize: 15
                    iconName: "add"
                    text: I18n.tr("Reminder")
                    active: true
                    onAccentColor: page.tone.onAccent
                    onClicked: page.addRequested()
                }
            }
        }
    }
}
