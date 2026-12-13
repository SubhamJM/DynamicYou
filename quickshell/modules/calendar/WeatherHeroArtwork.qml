// Adapted from MatuShell WeatherHeroArtwork.qml (GPL-3.0) for the shared weather source.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import "../matusnip" as Matus

// Atmospheric particle artwork for the weather hero: night stars, drifting
// clouds, rain, snow and lightning flash, selected by weather effect and
// masked to the host card's rounded corners. Looping layers run only while
// the dashboard is open.
Item {
    id: root

    // --- Public API ---
    property bool isOpen: false

    // --- Local State ---
    required property bool isNight
    required property string effect
    required property color ink

    layer.enabled: true
    layer.smooth: true
    layer.effect: MultiEffect {
        maskEnabled: true
        maskSource: heroMask
        maskSpreadAtMin: 1.0
        maskThresholdMin: 0.5
    }

    Rectangle {
        id: heroMask
        anchors.fill: parent
        visible: false
        radius: 14
        layer.enabled: true
    }

    // Night stars
    Item {
        id: starsLayer

        anchors.fill: parent
        visible: root.isNight && (root.effect === "clear" || root.effect === "clouds" || root.effect === "fog")
        opacity: root.effect === "clear" ? 1.0 : 0.45

        Repeater {
            model: 28

            delegate: Rectangle {
                id: star

                required property int index

                property real fracX: ((index * 97 + 13) % 100) / 100.0
                property real fracY: ((index * 61 + 7) % 80) / 100.0
                property real starSize: Math.max(1.5, (1.5 + ((index * 3) % 4) * 0.5) * 1)

                x: fracX * starsLayer.width
                y: fracY * starsLayer.height
                width: starSize
                height: starSize
                radius: starSize / 2
                color: root.ink
                opacity: 0.2 + ((index * 19) % 50) / 100.0

                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    running: root.isOpen && starsLayer.visible

                    NumberAnimation {
                        to: 0.08
                        duration: Matus.MatusMotion.scaledMs(1200) + (star.index * 230) % Matus.MatusMotion.scaledMs(1800)
                        easing.type: Easing.InOutSine
                    }

                    NumberAnimation {
                        to: 0.8
                        duration: Matus.MatusMotion.scaledMs(1000) + (star.index * 310) % Matus.MatusMotion.scaledMs(1600)
                        easing.type: Easing.InOutSine
                    }
                }
            }
        }
    }

    // Start at different points along the path so the sky is populated on open.
    Item {
        id: cloudsLayer
        anchors.fill: parent
        readonly property bool clearSky: root.effect === "clear"
        readonly property real density: clearSky ? (root.isNight ? 0.42 : 0.78) : 1

        Repeater {
            model: cloudsLayer.clearSky ? 4 : 7
            delegate: Item {
                id: cloud
                required property int index
                readonly property bool distant: index % 2 === 0
                readonly property real start: [0.34, 0.68, 0.91, 0.14, 0.52, 0.79, 0.23][index]
                property real phase: 0
                width: cloudsLayer.width * (distant ? 0.34 : 0.23)
                height: Math.min(width * 0.38, cloudsLayer.height * 0.42)
                x: ((start + phase) % 1) * (cloudsLayer.width + width) - width
                y: cloudsLayer.height * [0.04, 0.53, 0.17, 0.72, 0.34, 0.02, 0.48][index]
                opacity: cloudsLayer.density * (distant ? 0.095 : 0.15)
                layer.enabled: true

                NumberAnimation on phase {
                    from: 0
                    to: 1
                    duration: Matus.MatusMotion.scaledMs((cloud.distant ? 32000 : 19000) + cloud.index * 1100)
                    running: root.isOpen && root.visible
                    loops: Animation.Infinite
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: parent.height * 0.42
                    radius: height / 2
                    color: root.ink
                }
                Repeater {
                    model: 3
                    delegate: Rectangle {
                        required property int index
                        height: cloud.height * [0.65, 1, 0.74][index]
                        width: height
                        radius: height / 2
                        anchors.bottom: parent.bottom
                        x: (cloud.width - width) * [0.18, 0.48, 0.78][index]
                        color: root.ink
                    }
                }
            }
        }
    }

    // Rain drops
    Item {
        id: rainLayer

        anchors.fill: parent
        visible: root.effect === "rain" || root.effect === "thunderstorm"

        Repeater {
            model: 32

            delegate: Rectangle {
                id: rainDrop

                required property int index

                property real fracX: ((index * 41 + 19) % 100) / 100.0
                property real fallSpeed: Matus.MatusMotion.scaledMs(460) + (index * 37) % Matus.MatusMotion.scaledMs(220)
                property int delay: (index * 67) % Matus.MatusMotion.scaledMs(900)

                x: fracX * rainLayer.width
                y: -Math.round(20 * 1)
                width: Math.max(1, Math.round(1.5 * 1))
                height: Math.round(14 * 1)
                radius: width / 2
                color: Qt.alpha(root.ink, 0.3)
                opacity: 0.8

                SequentialAnimation {
                    loops: Animation.Infinite
                    running: root.isOpen && rainLayer.visible

                    PauseAnimation {
                        duration: rainDrop.delay
                    }

                    NumberAnimation {
                        target: rainDrop
                        property: "y"
                        from: -Math.round(20 * 1)
                        to: rainLayer.height + Math.round(20 * 1)
                        duration: rainDrop.fallSpeed
                        easing.type: Easing.Linear
                    }

                    ScriptAction {
                        script: {
                            rainDrop.fracX = Math.random()
                        }
                    }
                }
            }
        }
    }

    // Snowflakes
    Item {
        id: snowLayer

        anchors.fill: parent
        visible: root.effect === "snow"

        Repeater {
            model: 24

            delegate: Rectangle {
                id: snowflake

                required property int index

                property real fracX: ((index * 59 + 11) % 100) / 100.0
                property real fallSpeed: Matus.MatusMotion.scaledMs(4500) + (index * 190) % Matus.MatusMotion.scaledMs(2200)
                property real flakeSize: Math.max(2, (2.5 + (index % 3) * 1.2) * 1)

                x: fracX * snowLayer.width
                y: -Math.round(10 * 1)
                width: flakeSize
                height: flakeSize
                radius: flakeSize / 2
                color: root.ink
                opacity: 0.4 + (index % 4) * 0.1

                transform: Translate {
                    id: snowSway
                }

                NumberAnimation on y {
                    from: -Math.round(15 * 1)
                    to: snowLayer.height + Math.round(15 * 1)
                    duration: snowflake.fallSpeed
                    loops: Animation.Infinite
                    running: root.isOpen && snowLayer.visible
                }

                SequentialAnimation {
                    loops: Animation.Infinite
                    running: root.isOpen && snowLayer.visible

                    NumberAnimation {
                        target: snowSway
                        property: "x"
                        to: Math.round(14 * 1)
                        duration: snowflake.fallSpeed / 2
                        easing.type: Easing.InOutSine
                    }

                    NumberAnimation {
                        target: snowSway
                        property: "x"
                        to: -Math.round(14 * 1)
                        duration: snowflake.fallSpeed / 2
                        easing.type: Easing.InOutSine
                    }
                }
            }
        }
    }

    // Lightning flash
    Rectangle {
        id: lightningFlash

        anchors.fill: parent
        color: root.ink
        opacity: 0.0
        visible: root.effect === "thunderstorm"

        SequentialAnimation {
            loops: Animation.Infinite
            running: root.isOpen && lightningFlash.visible

            PauseAnimation {
                duration: Matus.MatusMotion.scaledMs(4500)
            }

            NumberAnimation {
                target: lightningFlash
                property: "opacity"
                to: 0.18
                duration: Matus.MatusMotion.scaledMs(50)
            }

            NumberAnimation {
                target: lightningFlash
                property: "opacity"
                to: 0.0
                duration: Matus.MatusMotion.scaledMs(70)
            }

            NumberAnimation {
                target: lightningFlash
                property: "opacity"
                to: 0.28
                duration: Matus.MatusMotion.scaledMs(60)
            }

            NumberAnimation {
                target: lightningFlash
                property: "opacity"
                to: 0.0
                duration: Matus.MatusMotion.scaledMs(250)
            }

            PauseAnimation {
                duration: Matus.MatusMotion.scaledMs(3000)
            }
        }
    }
}
