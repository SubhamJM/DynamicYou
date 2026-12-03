pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs

LockCardFrame {
    id: card

    required property date now

    readonly property var report: WeatherSource.report
    readonly property bool hasWeather: report !== null
    readonly property string place: WeatherSource.place || ""
    readonly property bool isDay: hasWeather ? Boolean(report.isDay) : (now.getHours() >= 6 && now.getHours() < 19)
    readonly property string tempStr: hasWeather ? Units.deg(report.tempC, report.tempF) : "--"
    readonly property string feelsStr: hasWeather ? Units.deg(report.feelsC, report.feelsF) : "--"
    readonly property string descStr: hasWeather ? WeatherSource.descFor(report.code) : (WeatherSource.busy ? "Updating..." : "Unavailable")

    function glyphFor(code, day): string {
        const c = parseInt(code);
        if (isNaN(c)) return "cloud";
        if (c === 0) return day ? "sunny" : "clear_night";
        if (c <= 3) return day ? "partly_cloudy_day" : "partly_cloudy_night";
        if (c <= 48) return "foggy";
        if (c <= 67) return "rainy";
        if (c <= 82) return "rainy";
        if (c <= 86) return "weather_snowy";
        return "thunderstorm";
    }

    function toneFor(code, day): color {
        const c = parseInt(code);
        if (!day && (isNaN(c) || c <= 3)) return LockPalette.lavender;
        if (!isNaN(c) && c <= 2 && day) return LockPalette.amber;
        if (!isNaN(c) && c >= 95) return LockPalette.coral;
        return LockPalette.sky;
    }

    function bgToneFor(code, day): color {
        const c = parseInt(code);
        if (!day && (isNaN(c) || c <= 3)) return LockPalette.lavenderBg;
        if (!isNaN(c) && c <= 2 && day) return LockPalette.amberBg;
        if (!isNaN(c) && c >= 95) return LockPalette.coralBg;
        return LockPalette.skyBg;
    }

    function sunTime(iso): string {
        if (!iso) return "--";
        const d = new Date(iso);
        if (isNaN(d.getTime())) return "--";
        return Qt.formatDateTime(d, "h:mm AP");
    }

    readonly property color heroColor: hasWeather ? toneFor(report.code, isDay) : LockPalette.sky
    readonly property color heroBg: hasWeather ? bgToneFor(report.code, isDay) : LockPalette.skyBg

    readonly property var upcomingHours: {
        if (!hasWeather || !report.hours || report.hours.length === 0) return [];
        const curMs = card.now.getTime();
        const picked = [];
        for (let i = 0; i < report.hours.length; i++) {
            const h = report.hours[i];
            const t = Date.parse(h.time);
            if (isNaN(t) || t <= curMs + 30 * 60000) continue;
            if (picked.length === 0 || (t - Date.parse(picked[picked.length - 1].time)) >= 3 * 3600000 - 60000) {
                picked.push(h);
                if (picked.length >= 4) break;
            }
        }
        return picked;
    }

    implicitHeight: mainCol.implicitHeight + 34

    // Soft atmospheric weather sheen
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(card.heroColor, 0.11) }
            GradientStop { position: 0.7; color: "transparent" }
        }
    }

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 17
        spacing: 10

        // Hero Current Condition Row
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 50
                Layout.preferredHeight: 50
                radius: 16
                color: card.heroBg

                Text {
                    anchors.centerIn: parent
                    text: card.hasWeather ? card.glyphFor(card.report.code, card.isDay) : "cloud"
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 26
                    font.variableAxes: ({ "FILL": 1, "GRAD": Theme.fontIconGrad, "opsz": 24, "wght": 500 })
                    renderType: Text.CurveRendering
                    color: card.heroColor
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: card.tempStr
                        font.family: "Google Sans Flex"
                        font.pixelSize: 26
                        font.weight: Font.Bold
                        font.features: ({ "tnum": 1 })
                        color: LockPalette.ink
                        renderType: Text.QtRendering
                    }

                    Text {
                        text: card.hasWeather ? ("Feels " + card.feelsStr) : ""
                        visible: text.length > 0
                        font.family: "Google Sans Flex"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: LockPalette.inkMuted
                        renderType: Text.QtRendering
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: card.place ? (card.descStr + " · " + card.place) : card.descStr
                    font.family: "Google Sans Flex"
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: LockPalette.inkMuted
                    renderType: Text.QtRendering
                    elide: Text.ElideRight
                }
            }
        }

        // Metrics Pills Row (Wind + Dir · Humidity · Rain / UV)
        RowLayout {
            Layout.fillWidth: true
            visible: card.hasWeather
            spacing: 6

            Repeater {
                model: card.hasWeather ? [
                    { icon: "air", val: (card.report.windKmph + " km/h" + (card.report.windDir ? " " + card.report.windDir : "")), tint: LockPalette.sky },
                    { icon: "water_drop", val: (card.report.humidity + "%"), tint: LockPalette.lavender },
                    { icon: (card.report.pop > 15 ? "rainy" : "wb_sunny"), val: (card.report.pop > 15 ? (card.report.pop + "%") : ("UV " + card.report.uv)), tint: (card.report.pop > 15 ? LockPalette.sky : LockPalette.amber) }
                ] : []

                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    radius: 12
                    color: Theme.m3.surface_container_high ?? "#21242d"

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 5
                        Text {
                            text: modelData.icon
                            font.family: Theme.fontFamilyIcon
                            font.pixelSize: 13
                            renderType: Text.CurveRendering
                            color: modelData.tint
                        }
                        Text {
                            text: modelData.val
                            font.family: "Google Sans Flex"
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            color: LockPalette.ink
                            renderType: Text.QtRendering
                        }
                    }
                }
            }
        }

        // Upcoming 4 x 3h forecast slots
        RowLayout {
            Layout.fillWidth: true
            visible: card.upcomingHours.length > 0
            spacing: 6

            Repeater {
                model: card.upcomingHours

                delegate: Rectangle {
                    required property var modelData
                    readonly property date slotDate: new Date(modelData.time)
                    readonly property string slotHour: Qt.formatDateTime(slotDate, "h AP")

                    Layout.fillWidth: true
                    Layout.preferredHeight: 62
                    radius: 14
                    color: Theme.m3.surface_container_high ?? "#21242d"

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 2

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: slotHour
                            font.family: "Google Sans Flex"
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            color: LockPalette.inkMuted
                            renderType: Text.QtRendering
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: card.glyphFor(modelData.code, modelData.day)
                            font.family: Theme.fontFamilyIcon
                            font.pixelSize: 16
                            font.variableAxes: ({ "FILL": 1, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                            renderType: Text.CurveRendering
                            color: card.toneFor(modelData.code, modelData.day)
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: Units.deg(modelData.tempC, modelData.tempF)
                            font.family: "Google Sans Flex"
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            color: LockPalette.ink
                            renderType: Text.QtRendering
                        }
                    }
                }
            }
        }

        // Sunrise · Sunset · Pressure Micro Strip
        Rectangle {
            visible: card.hasWeather
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            radius: 12
            color: Theme.m3.surface_container_high ?? "#21242d"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                Text {
                    text: "wb_twilight"
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 13
                    renderType: Text.CurveRendering
                    color: LockPalette.amber
                }
                Text {
                    text: card.hasWeather ? (card.sunTime(card.report.sunrise) + " – " + card.sunTime(card.report.sunset)) : ""
                    font.family: "Google Sans Flex"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    color: LockPalette.inkMuted
                    renderType: Text.QtRendering
                }

                Item { Layout.fillWidth: true }

                Text {
                    visible: card.hasWeather && (card.report.pressure ?? 0) > 0
                    text: card.hasWeather ? (card.report.pressure + " hPa") : ""
                    font.family: "Google Sans Flex"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    color: LockPalette.sky
                    renderType: Text.QtRendering
                }
            }
        }
    }
}
