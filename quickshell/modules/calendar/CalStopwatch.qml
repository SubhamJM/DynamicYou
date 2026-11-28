import QtQuick
import QtQuick.Layouts
import qs
import "../"
import "../matusnip" as Matus
import "../matusctrl" as MatusCtrl

Item {
    id: page

    property var host: null
    property real frameNow: Date.now()
    readonly property real elapsed: Chrono.swRunning ? Chrono.swBank + (page.frameNow - Chrono.swStart) : Chrono.swBank

    Timer {
        interval: 33
        repeat: true
        running: page.visible && Chrono.swRunning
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
    readonly property real best: page.splits.length > 1 ? Math.min.apply(null, page.splits.map((s) => s.split)) : -1
    readonly property real worst: page.splits.length > 1 ? Math.max.apply(null, page.splits.map((s) => s.split)) : -1

    RowLayout {
        anchors.fill: parent
        spacing: 12

        // Left: Borderless Stopwatch Ring Card
        Rectangle {
            Layout.preferredWidth: 342
            Layout.fillHeight: true
            radius: 22
            color: Matus.Theming.mix(Matus.Theming.surfaceContainerHigh, Matus.Theming.surfaceContainer, 0.45)

            Item {
                id: dial
                anchors.horizontalCenter: parent.horizontalCenter
                y: 34
                width: 236
                height: 236

                CalRing {
                    anchors.fill: parent
                    thickness: 8
                    value: Chrono.swActive ? (page.elapsed % 60000) / 60000 : 0
                    progressColor: Theme.accent
                    trackColor: Qt.alpha(Theme.text, 0.09)
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 0

                    CalText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        font.pixelSize: page.elapsed >= 3600000 ? 38 : 48
                        weightAxis: 680
                        tabular: true
                        text: Chrono.clock(page.elapsed, false)
                    }

                    CalText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        font.pixelSize: 18
                        weightAxis: 620
                        tabular: true
                        color: Theme.accent
                        text: "." + String(Math.floor((page.elapsed % 1000) / 10)).padStart(2, "0")
                    }
                }
            }

            Row {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 20
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10

                // Lap Expressive Pill
                MatusCtrl.MatusExpressiveButton {
                    anchors.verticalCenter: parent.verticalCenter
                    buttonHeight: 38
                    height: 38
                    fixedRounding: true
                    fixedRadius: 19
                    horizontalPadding: 13
                    fontSize: 12
                    fontWeightAxis: 450
                    iconSize: 16
                    iconName: "flag"
                    text: I18n.tr("Lap")
                    enabled: Chrono.swRunning
                    onClicked: Chrono.swLap()
                }

                // Play/Pause Accent Pill (morphs pill <-> squircle + MatusRipple)
                Rectangle {
                    id: swPlayPill
                    anchors.verticalCenter: parent.verticalCenter
                    width: 72
                    height: 44
                    readonly property real targetRad: swPlayM.pressed ? 11 : (Chrono.swRunning ? 15 : 22)
                    topLeftRadius: targetRad
                    topRightRadius: targetRad
                    bottomLeftRadius: targetRad
                    bottomRightRadius: targetRad
                    color: Theme.accent
                    scale: swPlayM.pressed ? 0.985 : (swPlayM.containsMouse ? 1.015 : 1.0)
                    Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on topLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on topRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on bottomLeftRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    Behavior on bottomRightRadius { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

                    Matus.MatusRipple {
                        id: swPlayRipple
                        anchors.fill: parent
                        topLeftRadius: swPlayPill.topLeftRadius
                        topRightRadius: swPlayPill.topRightRadius
                        bottomLeftRadius: swPlayPill.bottomLeftRadius
                        bottomRightRadius: swPlayPill.bottomRightRadius
                        rippleColor: Theme.onAccent
                    }

                    CalIcon {
                        anchors.centerIn: parent
                        text: Chrono.swRunning ? "pause" : "play_arrow"
                        font.pixelSize: 24
                        filled: true
                        color: Theme.onAccent
                        z: 2
                    }

                    MouseArea {
                        id: swPlayM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: (mouse) => swPlayRipple.triggerRipple(mouse.x, mouse.y)
                        onClicked: Chrono.swToggle()
                    }
                }

                // Reset Expressive Pill
                MatusCtrl.MatusExpressiveButton {
                    anchors.verticalCenter: parent.verticalCenter
                    buttonHeight: 38
                    height: 38
                    fixedRounding: true
                    fixedRadius: 19
                    horizontalPadding: 13
                    fontSize: 12
                    fontWeightAxis: 450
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
            radius: 22
            color: Matus.Theming.mix(Matus.Theming.surfaceContainerHigh, Matus.Theming.surfaceContainer, 0.45)

            CalText {
                id: lapHead
                x: 18
                y: 16
                font.pixelSize: 15
                weightAxis: 480
                tabular: true
                text: page.splits.length
                    ? page.splits.length + (page.splits.length === 1 ? I18n.tr(" lap") : I18n.tr(" laps"))
                    : I18n.tr("Laps")
            }

            Column {
                visible: page.splits.length === 0
                anchors.centerIn: parent
                spacing: 10

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 48
                    height: 48
                    radius: 24
                    color: Qt.alpha(Theme.accent, 0.12)

                    CalIcon {
                        anchors.centerIn: parent
                        text: "flag"
                        font.pixelSize: 22
                        color: Theme.accent
                    }
                }

                CalText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    font.pixelSize: 13
                    weightAxis: 430
                    color: Theme.subtext
                    text: I18n.tr("Laps you take land here")
                }
            }

            ListView {
                anchors.top: lapHead.bottom
                anchors.topMargin: 12
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                anchors.bottomMargin: 12
                clip: true
                spacing: 6
                model: page.splits
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isBest: modelData.split === page.best
                    readonly property bool isWorst: modelData.split === page.worst
                    readonly property color bestColor: Theme.success || "#a6e3a1"
                    readonly property color worstColor: Theme.colors.error || "#f38ba8"

                    width: ListView.view.width
                    height: 44
                    radius: 12
                    color: Theme.surfaceHighest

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
