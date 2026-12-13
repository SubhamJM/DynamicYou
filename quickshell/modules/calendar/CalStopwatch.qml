import QtQuick
import QtQuick.Layouts
import qs
import "../"
import "../matusctrl" as MatusCtrl

Item {
    id: page
    readonly property var tone: Theme.toneFor("time")

    property var host: null
    property real frameNow: Date.now()
    readonly property real elapsed: Chrono.swRunning ? Chrono.swBank + Math.max(0, page.frameNow - Chrono.swStart) : Chrono.swBank

    Timer {
        interval: 33
        repeat: true
        running: page.visible && (!page.host || page.host.expanded) && Chrono.swRunning
        triggeredOnStart: true
        onTriggered: page.frameNow = Date.now()
    }

    readonly property var splits: {
        const out = [];
        let prev = 0;
        for (let i = 0; i < Chrono.laps.length; i++) {
            out.push({ "n": i + 1, "split": Chrono.laps[i] - prev, "total": Chrono.laps[i] });
            prev = Chrono.laps[i];
        }
        return out.reverse();
    }
    readonly property real best: page.splits.length ? Math.min.apply(null, page.splits.map((s) => s.split)) : -1
    readonly property real worst: page.splits.length > 1 ? Math.max.apply(null, page.splits.map((s) => s.split)) : -1

    RowLayout {
        anchors.fill: parent
        spacing: 12

        // Left: Borderless Stopwatch Ring Card
        Rectangle {
            Layout.preferredWidth: 342
            Layout.fillHeight: true
            radius: 15
            color: Theme.surfaceHigh

            CalText {
                x: 14
                y: 14
                font.pixelSize: 18
                weightAxis: 640
                text: I18n.tr("Stopwatch")
            }

            CalText {
                anchors.right: parent.right
                anchors.rightMargin: 14
                y: 19
                font.pixelSize: 12
                color: Chrono.swRunning ? page.tone.accent : Theme.subtext
                text: Chrono.swRunning ? I18n.tr("Running") : Chrono.swActive ? I18n.tr("Paused") : I18n.tr("Ready")
            }

            Item {
                anchors.fill: parent
                anchors.bottomMargin: 60
                clip: true

                Rectangle {
                    id: dial
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 56
                    width: parent.width + 26
                    height: width
                    radius: width / 2
                    color: page.tone.accent

                    Item {
                        anchors.fill: parent
                        rotation: page.elapsed % 60000 * 0.006
                        Repeater {
                            model: 90
                            delegate: Item {
                                required property int index
                                anchors.fill: parent
                                rotation: index * 4
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: 10
                                    width: 2
                                    height: index % 5 ? 15 : 26
                                    radius: 1
                                    antialiasing: true
                                    color: Qt.alpha(page.tone.onAccent, index % 5 ? 0.26 : 0.56)
                                }
                            }
                        }

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 9
                            width: 3
                            height: parent.height / 2 + 6
                            color: page.tone.onAccent
                            radius: 2
                            antialiasing: true
                        }
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: 14
                        height: width
                        radius: 7
                        color: page.tone.onAccent
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 74
                        width: digits.implicitWidth + 16
                        height: digits.implicitHeight + 4
                        color: page.tone.accent
                        radius: 12
                        CalText {
                            id: digits
                            anchors.centerIn: parent
                            font.pixelSize: page.elapsed >= 3600000 ? 34 : 44
                            font.variableAxes: ({ "wght": 720 })
                            renderType: Text.NativeRendering
                            color: page.tone.onAccent
                            tabular: true
                            text: Chrono.clock(page.elapsed, true)
                        }
                    }
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 60
                bottomLeftRadius: 15
                bottomRightRadius: 15
                color: Theme.surfaceHighest
            }

            RowLayout {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 14
                spacing: 8

                MatusCtrl.MatusExpressiveButton {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 92
                    inactiveColor: Theme.surfaceHigh
                    buttonHeight: 32
                    horizontalPadding: 8
                    iconSize: 16
                    iconName: "flag"
                    text: I18n.tr("Lap")
                    enabled: Chrono.swRunning
                    onClicked: Chrono.swLap()
                }

                MatusCtrl.MatusExpressiveButton {
                    Layout.fillWidth: true
                    Layout.minimumWidth: implicitWidth
                    Layout.preferredWidth: Math.max(104, implicitWidth)
                    buttonHeight: 32
                    horizontalPadding: 8
                    squareRadius: 10
                    active: true
                    accentColor: page.tone.accent
                    onAccentColor: page.tone.onAccent
                    iconName: Chrono.swRunning ? "pause" : "play_arrow"
                    text: Chrono.swRunning ? I18n.tr("Pause")
                        : Chrono.swActive ? I18n.tr("Resume") : I18n.tr("Start")
                    onClicked: Chrono.swToggle()
                }

                MatusCtrl.MatusExpressiveButton {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 92
                    inactiveColor: Theme.surfaceHigh
                    buttonHeight: 32
                    horizontalPadding: 8
                    iconSize: 16
                    iconName: "replay"
                    text: I18n.tr("Reset")
                    enabled: Chrono.swActive
                    onClicked: Chrono.swReset()
                }
            }
        }

        // Right: Borderless Laps Card
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 15
            color: Theme.surfaceHigh

            CalText {
                id: lapHead
                x: 14
                y: 14
                font.pixelSize: 18
                weightAxis: 640
                tabular: true
                text: page.splits.length
                    ? page.splits.length + (page.splits.length === 1 ? I18n.tr(" lap") : I18n.tr(" laps"))
                    : I18n.tr("Laps")
            }

            Rectangle {
                id: currentLap
                anchors.top: lapHead.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 14
                height: 84
                radius: 12
                color: page.tone.container

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    CalText {
                        color: page.tone.accent
                        font.pixelSize: 12
                        text: I18n.tr("Lap %1", page.splits.length + 1)
                    }
                    CalText {
                        color: page.tone.onContainer
                        font.pixelSize: 26
                        tabular: true
                        renderType: Text.NativeRendering
                        text: Chrono.clock(page.elapsed - (page.splits[0]?.total ?? 0), true)
                    }
                }

                Column {
                    visible: page.splits.length > 0
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    CalText {
                        anchors.right: parent.right
                        color: page.tone.accent
                        font.pixelSize: 12
                        text: I18n.tr("Best lap")
                    }
                    CalText {
                        anchors.right: parent.right
                        color: page.tone.onContainer
                        font.pixelSize: 16
                        renderType: Text.NativeRendering
                        tabular: true
                        text: Chrono.clock(page.best, true)
                    }
                }

                CalIcon {
                    visible: !page.splits.length
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: "flag"
                    font.pixelSize: 25
                    color: page.tone.accent
                }
            }

            Item {
                id: headings
                anchors.top: currentLap.bottom
                anchors.topMargin: 14
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 28
                anchors.rightMargin: 28
                height: 18
                visible: page.splits.length > 0
                CalText { text: I18n.tr("Lap"); font.pixelSize: 11; color: Theme.subtext }
                CalText { anchors.horizontalCenter: parent.horizontalCenter; text: I18n.tr("Split"); font.pixelSize: 11; color: Theme.subtext }
                CalText { anchors.right: parent.right; text: I18n.tr("Total"); font.pixelSize: 11; color: Theme.subtext }
            }

            CalText {
                visible: !page.splits.length
                anchors.horizontalCenter: parent.horizontalCenter
                y: (currentLap.y + currentLap.height + parent.height - height) / 2
                color: Theme.subtext
                font.pixelSize: 12
                text: Chrono.swRunning ? I18n.tr("Tap Lap to record a split") : I18n.tr("No laps recorded")
            }

            ListView {
                anchors.top: headings.bottom
                anchors.topMargin: 12
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.bottomMargin: 14
                clip: true
                spacing: 6
                model: page.splits
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isBest: page.best !== page.worst && page.splits.length > 1 && modelData.split === page.best
                    readonly property bool isWorst: page.best !== page.worst && modelData.split === page.worst
                    readonly property color bestColor: page.tone.accent
                    readonly property color worstColor: Theme.error

                    width: ListView.view.width
                    height: 44
                    radius: 12
                    color: isBest ? Qt.alpha(page.tone.accent, 0.13) : Theme.surfaceHighest

                    CalText {
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: 12
                        weightAxis: 560
                        color: Theme.subtext
                        tabular: true
                        text: I18n.tr("Lap %1", modelData.n)
                    }

                    Row {
                        anchors.centerIn: parent
                        spacing: 5

                        CalIcon {
                            visible: isBest || isWorst
                            anchors.verticalCenter: parent.verticalCenter
                            text: isBest ? "arrow_downward" : "arrow_upward"
                            font.pixelSize: 14
                            color: isBest ? bestColor : worstColor
                        }

                        CalText {
                            anchors.verticalCenter: parent.verticalCenter
                            font.pixelSize: 13
                            weightAxis: 640
                            tabular: true
                            color: isBest ? bestColor : (isWorst ? worstColor : Theme.text)
                            text: Chrono.clock(modelData.split, true)
                        }
                    }

                    CalText {
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: 12
                        weightAxis: 500
                        tabular: true
                        color: Theme.subtext
                        text: Chrono.clock(modelData.total, true)
                    }
                }
            }
        }
    }
}
