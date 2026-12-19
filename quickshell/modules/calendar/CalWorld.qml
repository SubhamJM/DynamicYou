import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import qs
import "../"
import "../matusnip" as Matus

Item {
    id: page
    readonly property var tone: Theme.toneFor("time")

    property var host: null
    property date now: Loc.now()
    readonly property var results: Zones.search(addInput.text, 6)
    readonly property int wheelStep: 190

    function pick(city) {
        addInput.text = "";
        Zones.addCity(city);
    }

    onVisibleChanged: {
        if (page.visible) Zones.loadAll();
    }

    Timer {
        interval: 1000
        repeat: true
        running: page.visible
        triggeredOnStart: true
        onTriggered: page.now = Loc.now()
    }

    Flickable {
        id: cards
        readonly property bool scrollable: cards.contentHeight > cards.height

        anchors.top: adder.bottom
        anchors.topMargin: 12
        anchors.bottom: parent.bottom
        width: parent.width
        contentHeight: grid.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickDeceleration: 6000
        maximumFlickVelocity: 9000

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: (event) => {
                event.accepted = true;
                const maxY = Math.max(0, cards.contentHeight - cards.height);
                const base = cardScroll.running ? cardScroll.to : cards.contentY;
                const target = Math.max(0, Math.min(maxY, base - (event.angleDelta.y / 120) * page.wheelStep));
                if (target === base) return;
                cardScroll.stop();
                cardScroll.from = cards.contentY;
                cardScroll.to = target;
                cardScroll.start();
            }
        }

        NumberAnimation {
            id: cardScroll
            target: cards
            property: "contentY"
            duration: 170
            easing.type: Easing.OutCubic
        }

        ScrollBar.vertical: ScrollBar {
            policy: cards.scrollable ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
            contentItem: Rectangle {
                implicitWidth: 3
                radius: 2
                color: page.tone.accent
                opacity: cards.scrollable ? 1 : 0
            }
            background: Item {}
        }

        Grid {
            id: grid
            width: cards.width - (cards.scrollable ? 10 : 0)
            columns: 3
            spacing: 12

            Repeater {
                model: Zones.cities

                delegate: Rectangle {
                    id: card
                    required property var modelData
                    readonly property date there: {
                        page.now;
                        return Zones.timeIn(card.modelData);
                    }
                    readonly property bool night: card.there.getHours() < 6 || card.there.getHours() >= 20

                    width: (grid.width - grid.spacing * 2) / 3
                    height: 148
                    radius: 14
                    color: cardHover.hovered ? Theme.glassHighest : Theme.glassLow
                    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                    CalIcon {
                        x: 14
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 14
                        text: card.night ? "dark_mode" : "light_mode"
                        font.pixelSize: 14
                        filled: true
                        color: card.night ? Theme.subtext : page.tone.accent
                    }

                    // Analog view follows the same local time as the digital readout.
                    Rectangle {
                        id: dialCircle
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.top: parent.top
                        anchors.topMargin: 14
                        width: 48
                        height: 48
                        radius: 12
                        color: Qt.alpha(card.night ? Theme.text : page.tone.accent, 0.12)

                        Repeater {
                            model: 4
                            Item {
                                required property int index
                                anchors.fill: parent
                                rotation: index * 90

                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: 5
                                    width: 2
                                    height: 3
                                    radius: 1
                                    color: Theme.subtext
                                }
                            }
                        }

                        Rectangle {
                            x: dialCircle.width / 2 - 1
                            y: dialCircle.height / 2 - 11
                            width: 2
                            height: 11
                            radius: 1
                            color: Theme.text
                            transformOrigin: Item.Bottom
                            rotation: (card.there.getHours() % 12 + card.there.getMinutes() / 60) * 30
                        }

                        Rectangle {
                            x: dialCircle.width / 2 - 1
                            y: dialCircle.height / 2 - 15
                            width: 2
                            height: 15
                            radius: 1
                            color: page.tone.accent
                            transformOrigin: Item.Bottom
                            rotation: card.there.getMinutes() * 6
                        }

                        Rectangle {
                            x: dialCircle.width / 2 - 0.5
                            y: dialCircle.height / 2 - 17
                            width: 1
                            height: 17
                            color: Qt.alpha(Theme.text, 0.45)
                            transformOrigin: Item.Bottom
                            rotation: page.now.getSeconds() * 6
                        }
                    }

                    Column {
                        x: 14
                        y: 14
                        spacing: 1

                        CalText {
                            font.pixelSize: 14
                            weightAxis: 620
                            width: card.width - 76
                            elide: Text.ElideRight
                            text: Zones.cityOf(card.modelData)
                        }

                        CalText {
                            font.pixelSize: 11
                            weightAxis: 480
                            color: Theme.subtext
                            text: Zones.regionOf(card.modelData)
                        }
                    }

                    CalText {
                        x: 14
                        anchors.bottom: subLine.top
                        anchors.bottomMargin: 2
                        font.pixelSize: 27
                        weightAxis: 660
                        tabular: true
                        text: card.there.toLocaleTimeString(I18n.locale, Prefs.clock24h ? I18n.tr("HH:mm") : I18n.tr("h:mm AP"))
                    }

                    CalText {
                        id: subLine
                        x: 34
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 14
                        font.pixelSize: 11
                        weightAxis: 500
                        color: Theme.subtext
                        tabular: true
                        text: Zones.dayText(card.modelData) + " · " + Zones.offsetText(card.modelData)
                    }

                    Matus.MatusIconButton {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 8
                        buttonSize: 32
                        iconSize: 14
                        iconName: "close"
                        flat: true
                        opacity: cardHover.hovered ? 1.0 : 0.0
                        Behavior on opacity { Matus.MatusAnim { type: Matus.MatusAnim.FastEffects } }
                        iconColor: Theme.subtext
                        hoverIconColor: Theme.colors.error || "#f38ba8"
                        rippleColor: Theme.colors.error || "#f38ba8"
                        onClicked: Zones.removeCity(card.modelData)
                    }

                    HoverHandler {
                        id: cardHover
                    }
                }
            }
        }
    }

    // Empty state
    Column {
        visible: Zones.cities.length === 0
        anchors.centerIn: parent
        width: parent.width - 80
        spacing: 8

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 50
            height: 50
            radius: 25
            color: Qt.alpha(page.tone.accent, 0.12)

            CalIcon {
                anchors.centerIn: parent
                text: "public"
                font.pixelSize: 24
                color: page.tone.accent
            }
        }

        CalText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: 15
            weightAxis: 620
            text: I18n.tr("No cities yet")
        }

        CalText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: 12
            weightAxis: 480
            color: Theme.subtext
            wrapMode: Text.Wrap
            text: I18n.tr("Search for a city to track its local time and offset.")
        }
    }

    Rectangle {
        id: localClock
        anchors.top: parent.top
        anchors.right: parent.right
        width: localTimeRow.implicitWidth + 28
        height: adder.height
        radius: 10
        color: Theme.glassCard

        Row {
            id: localTimeRow
            anchors.centerIn: parent
            spacing: 8

            CalIcon {
                anchors.verticalCenter: parent.verticalCenter
                text: "schedule"
                font.pixelSize: 17
                color: page.tone.accent
            }

            CalText {
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr("Local time")
                font.pixelSize: 12
                color: Theme.subtext
            }

            CalText {
                anchors.verticalCenter: parent.verticalCenter
                text: page.now.toLocaleTimeString(I18n.locale, Prefs.clock24h ? I18n.tr("HH:mm") : I18n.tr("h:mm AP"))
                font.pixelSize: 13
                weightAxis: 640
                tabular: true
            }
        }
    }

    Rectangle {
        id: adder
        anchors.top: parent.top
        width: parent.width - localClock.width - 10
        height: 42
        radius: 10
        color: addInput.activeFocus ? Theme.glassHighest : Theme.glassCard

        Behavior on color { ColorAnimation { duration: 120 } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 10

            CalIcon {
                text: "travel_explore"
                font.pixelSize: 18
                color: addInput.activeFocus ? page.tone.accent : Theme.subtext
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                CalText {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    visible: addInput.text === ""
                    font.pixelSize: 13
                    weightAxis: 480
                    color: Qt.alpha(Theme.text, 0.42)
                    text: I18n.tr("Add a city — Lisbon, Tokyo, São Paulo…")
                }

                TextInput {
                    id: addInput
                    anchors.fill: parent
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: "Google Sans Flex"
                    font.pixelSize: 13
                    font.weight: Font.Normal
                    renderType: Text.QtRendering
                    color: Theme.text
                    selectionColor: page.tone.accent
                    selectedTextColor: page.tone.onAccent
                    clip: true
                    onAccepted: {
                        if (page.results.length > 0) {
                            Zones.addCity(page.results[0]);
                            addInput.text = "";
                        }
                    }
                }
            }

            Matus.MatusIconButton {
                visible: addInput.text !== ""
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                buttonSize: 32
                iconSize: 14
                iconName: "close"
                flat: true
                iconColor: Theme.subtext
                hoverIconColor: Theme.text
                onClicked: {
                    addInput.text = "";
                    addInput.forceActiveFocus();
                }
            }
        }
    }

    // Floating city suggestions card
    Rectangle {
        visible: page.results.length > 0
        anchors.top: adder.bottom
        anchors.topMargin: 6
        width: adder.width
        height: suggCol.implicitHeight + 12
        radius: 10
        color: Theme.glassSurface(Theme.surfaceHighest, 0.90)
        z: 10

        Column {
            id: suggCol
            anchors.centerIn: parent
            width: parent.width - 12
            spacing: 2

            Repeater {
                model: page.results

                delegate: Rectangle {
                    required property var modelData
                    width: suggCol.width
                    height: 36
                    radius: 10
                    color: sMouse.containsMouse ? Qt.alpha(page.tone.accent, 0.14) : "transparent"
                    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        CalIcon {
                            text: "location_on"
                            font.pixelSize: 16
                            filled: true
                            color: page.tone.accent
                        }

                        CalText {
                            Layout.fillWidth: true
                            font.pixelSize: 13
                            weightAxis: 540
                            elide: Text.ElideRight
                            text: Zones.cityOf(modelData) + " · " + Zones.regionOf(modelData)
                        }
                    }

                    MouseArea {
                        id: sMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: page.pick(modelData)
                    }
                }
            }
        }
    }
}
