pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs

LockCardFrame {
    id: card

    required property date now
    property bool recordingActive: false

    readonly property int hour24: now.getHours()
    readonly property int hour12: hour24 % 12 || 12
    readonly property string hourStr: String(hour12).padStart(2, "0")
    readonly property string minStr: String(now.getMinutes()).padStart(2, "0")
    readonly property string secStr: String(now.getSeconds()).padStart(2, "0")
    readonly property string meridiem: hour24 >= 12 ? "PM" : "AM"
    readonly property string greeting: {
        if (hour24 < 5) return "Good night";
        if (hour24 < 12) return "Good morning";
        if (hour24 < 17) return "Good afternoon";
        if (hour24 < 21) return "Good evening";
        return "Good night";
    }
    readonly property string dateStr: Qt.formatDate(now, "dddd, d MMMM")
    readonly property var nextEvent: {
        Agenda.checkedDay;
        card.now;
        return Agenda.next;
    }
    readonly property var todayForecast: WeatherSource.report?.days?.[0] ?? null

    function sunTime(iso): string {
        if (!iso) return "";
        const d = new Date(iso);
        if (isNaN(d.getTime())) return "";
        return Qt.formatDateTime(d, "h:mm AP");
    }

    implicitHeight: col.implicitHeight + 44

    // Subtle multi-hue ambient wash
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(LockPalette.lavender, 0.09) }
            GradientStop { position: 0.55; color: "transparent" }
            GradientStop { position: 1.0; color: Qt.alpha(LockPalette.sky, 0.06) }
        }
    }

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 22
        anchors.rightMargin: 22
        spacing: 14

        // Greeting + Interactive Power Profile Pill + Recording status
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.preferredHeight: 28
                Layout.preferredWidth: greetRow.implicitWidth + 20
                Layout.maximumWidth: 190
                radius: 14
                color: Theme.m3.surface_container_high ?? "#21242d"

                RowLayout {
                    id: greetRow
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: card.hour24 >= 6 && card.hour24 < 19 ? "wb_twilight" : "nights_stay"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 15
                        font.variableAxes: ({ "FILL": 1, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                        renderType: Text.CurveRendering
                        color: (card.hour24 >= 6 && card.hour24 < 19) ? LockPalette.amber : LockPalette.sky
                    }

                    Text {
                        text: card.greeting
                        font.family: "Google Sans Flex"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: LockPalette.ink
                        renderType: Text.QtRendering
                        elide: Text.ElideRight
                    }
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                visible: card.recordingActive
                Layout.preferredHeight: 28
                Layout.preferredWidth: recRow.implicitWidth + 16
                radius: 14
                color: LockPalette.coralBg

                RowLayout {
                    id: recRow
                    anchors.centerIn: parent
                    spacing: 5
                    Rectangle {
                        width: 7; height: 7; radius: 3.5
                        color: LockPalette.coral
                    }
                    Text {
                        text: "Recording"
                        font.family: "Google Sans Flex"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: LockPalette.coral
                        renderType: Text.QtRendering
                    }
                }
            }

            // Clickable Power Profile Cycler Pill
            Rectangle {
                visible: !card.recordingActive
                Layout.preferredHeight: 28
                Layout.preferredWidth: profRow.implicitWidth + 18
                radius: 14
                color: profMa.containsMouse
                    ? (Theme.m3.surface_container_highest ?? "#2d303c")
                    : (Theme.m3.surface_container_high ?? "#21242d")
                Behavior on color { ColorAnimation { duration: 120 } }

                RowLayout {
                    id: profRow
                    anchors.centerIn: parent
                    spacing: 5

                    Text {
                        text: Power.symbol(Power.profile)
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 14
                        renderType: Text.CurveRendering
                        color: Power.symbol(Power.profile) === "bolt"
                            ? LockPalette.amber
                            : (Power.symbol(Power.profile) === "eco" ? LockPalette.mint : LockPalette.sky)
                    }

                    Text {
                        text: Power.name(Power.profile)
                        font.family: "Google Sans Flex"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: LockPalette.inkMuted
                        renderType: Text.QtRendering
                    }
                }

                MouseArea {
                    id: profMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Power.cycle()
                }
            }
        }

        // Monumental Caelestia Stacked Two-Tone Clock
        Item {
            Layout.fillWidth: true
            implicitHeight: clockColumn.implicitHeight

            Column {
                id: clockColumn
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: -8

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: card.hourStr
                    font.family: "Google Sans Flex"
                    font.pixelSize: 94
                    font.weight: Font.Bold
                    font.variableAxes: ({ "wght": 760 })
                    font.features: ({ "tnum": 1 })
                    font.letterSpacing: -3
                    lineHeight: 0.90
                    renderType: Text.QtRendering
                    font.hintingPreference: Font.PreferNoHinting
                    color: LockPalette.ink
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: card.minStr
                    font.family: "Google Sans Flex"
                    font.pixelSize: 94
                    font.weight: Font.Light
                    font.variableAxes: ({ "wght": 340 })
                    font.features: ({ "tnum": 1 })
                    font.letterSpacing: -3
                    lineHeight: 0.90
                    renderType: Text.QtRendering
                    font.hintingPreference: Font.PreferNoHinting
                    color: Qt.tint(Qt.alpha(LockPalette.ink, 0.78), Qt.alpha(LockPalette.lavender, 0.35))
                }
            }

            Column {
                anchors.left: clockColumn.right
                anchors.leftMargin: 12
                anchors.bottom: clockColumn.bottom
                anchors.bottomMargin: 16
                spacing: 2

                Text {
                    text: card.meridiem
                    font.family: "Google Sans Flex"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: LockPalette.amber
                    renderType: Text.QtRendering
                }

                Text {
                    text: card.secStr
                    font.family: "Google Sans Flex"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    color: LockPalette.inkSubtle
                    renderType: Text.QtRendering
                }
            }
        }

        // Date + High/Low + Sunset Summary / Calendar Event
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: card.dateStr
                font.family: "Google Sans Flex"
                font.pixelSize: 15
                font.weight: Font.Medium
                color: LockPalette.ink
                renderType: Text.QtRendering
            }

            Rectangle {
                visible: card.nextEvent !== null || card.todayForecast !== null
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredHeight: 28
                Layout.preferredWidth: detailRow.implicitWidth + 20
                Layout.maximumWidth: 356
                radius: 14
                color: card.nextEvent !== null ? LockPalette.lavenderBg : (Theme.m3.surface_container_high ?? "#21242d")

                RowLayout {
                    id: detailRow
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: card.nextEvent !== null ? "event" : "wb_sunny"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 14
                        font.variableAxes: ({ "FILL": 1, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                        renderType: Text.CurveRendering
                        color: card.nextEvent !== null ? LockPalette.lavender : LockPalette.amber
                    }

                    Text {
                        text: card.nextEvent !== null
                            ? (card.nextEvent.item.name + " · " + Agenda.untilText(card.nextEvent.at))
                            : (card.todayForecast
                                ? ("H " + Units.deg(card.todayForecast.maxC, card.todayForecast.maxF)
                                    + "  L " + Units.deg(card.todayForecast.minC, card.todayForecast.minF)
                                    + (WeatherSource.report?.sunset ? ("  ·  Sunset " + card.sunTime(WeatherSource.report.sunset)) : ""))
                                : "")
                        font.family: "Google Sans Flex"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        color: LockPalette.inkMuted
                        renderType: Text.QtRendering
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
