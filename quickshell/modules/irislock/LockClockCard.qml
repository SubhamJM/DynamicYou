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
    readonly property string minStr: String(now.getMinutes()).padStart(2, "0")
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

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: 18
        anchors.bottomMargin: 18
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
                color: LockPalette.raised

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
                        renderType: Text.NativeRendering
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
                        renderType: Text.NativeRendering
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
                    ? (LockPalette.hover)
                    : (LockPalette.raised)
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
                        renderType: Text.NativeRendering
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

        Item { Layout.fillHeight: true }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 10
            Text {
                text: card.hour12 + ":" + card.minStr
                color: LockPalette.ink
                font.family: "Google Sans Flex"
                font.pixelSize: 92
                font.weight: Font.Medium
                font.letterSpacing: -4
                font.features: ({ "tnum": 1 })
            }
            Column {
                Layout.alignment: Qt.AlignVCenter
                spacing: 3
                Text {
                    text: card.meridiem
                    color: LockPalette.sky
                    font.family: "Google Sans Flex"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
                Text {
                    text: Qt.formatTime(card.now, "ss")
                    color: LockPalette.inkMuted
                    font.family: "Google Sans Flex"
                    font.features: ({ "tnum": 1 })
                    font.pixelSize: 14
                }
            }
        }
        Item { Layout.fillHeight: true }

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
                renderType: Text.NativeRendering
            }

            Rectangle {
                visible: card.nextEvent !== null || card.todayForecast !== null
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredHeight: 28
                Layout.preferredWidth: detailRow.implicitWidth + 20
                Layout.maximumWidth: col.width
                radius: 14
                color: card.nextEvent !== null ? LockPalette.lavenderBg : (LockPalette.raised)

                RowLayout {
                    id: detailRow
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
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
                        Layout.fillWidth: true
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
                        renderType: Text.NativeRendering
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
