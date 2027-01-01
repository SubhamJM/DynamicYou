pragma ComponentBehavior: Bound
import "../../surfaces" as Surface
import "../../modules" as Shared
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../.."
import "../../modules/matusnip" as Matus
import "../../modules/matusctrl" as MatusCtrl

ClippingRectangle {
    id: stage
    required property string section
    radius: 18
    color: Theme.m3.surface_container_high
    property date now: new Date()
    Timer {
        interval: 60000 - (stage.now.getSeconds()*1000 + stage.now.getMilliseconds())
        repeat: true
        running: stage.visible
        onTriggered: stage.now = new Date()
    }
    readonly property bool lock: section === "lock"
    readonly property bool island: ["island","identities","surface"].includes(section)
    readonly property int gap: Prefs.islandDensity === "compact" ? 5 : Prefs.islandDensity === "spacious" ? 13 : 8
    Image {
        id: scenery
        anchors.fill: parent
        source: stage.lock && Prefs.lockScene === "mountains" ? Qt.resolvedUrl("../../modules/irislock/mountain-dusk.jpg")
            : Theme.wallImage
        sourceSize: Qt.size(880,480)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#55070a10" }
            GradientStop { position: 1; color: "#a70a0b11" }
        }
    }
    component Label: Matus.MatusText { size: 14; color: Theme.text }
    component Icon: Matus.MatusIcon { font.pixelSize: 18; fill: 0; color: Theme.iconAccent }
    component Plate: Rectangle {
        radius: 22
        color: Qt.alpha(Theme.bg,0.93)
        anchors.horizontalCenter: parent.horizontalCenter
    }
    Loader {
        anchors.fill: parent
        active: stage.visible
        sourceComponent: stage.island ? islandFace : stage.lock ? lockFace : stage.section === "audio" ? spectrum
            : stage.section === "dock" ? dockFace : stage.section === "notifications" ? banner
            : stage.section === "type" ? fontFace : buttons
    }
    Component {
        id: islandFace
        Item {
            Rectangle {
                id: bar
                anchors.horizontalCenter: parent.horizontalCenter
                y: Prefs.barAttached ? 0 : Math.max(4,Math.round((parent.height-86)/2))
                scale: Math.min(1,(stage.width-16)/width)
                readonly property int shoulder: Prefs.barAttached ? Math.round(height * 0.38) : 0
                width: row.implicitWidth + 32 + 2 * shoulder
                height: Prefs.barAttached ? 40 : 36
                radius: Prefs.islandShape === "capsule" ? height/2 : Prefs.islandShape === "squircle" ? 13 : 8
                topLeftRadius: Prefs.barAttached ? 0 : radius
                topRightRadius: topLeftRadius
                color: "transparent"
                Surface.DockLiquidGlass {
                    anchors.fill: parent
                    radius: bar.radius
                    shoulder: bar.shoulder
                    topLeftRadius: bar.topLeftRadius
                    topRightRadius: bar.topRightRadius
                    solid: !Prefs.barGlassEnabled
                    backdrop: scenery
                    screenX: bar.x; screenY: bar.y
                    screenWidth: stage.width; screenHeight: stage.height
                }
                RowLayout {
                    id: row; anchors.centerIn: parent; spacing: stage.gap
                    Icon { text: "partly_cloudy_day" }
                    Label { text: "22°" }
                    Label { text: Qt.formatDate(stage.now,"ddd, MMM d") }
                    Label { text: "·" }
                    Shared.StyleClock { text: Qt.formatTime(stage.now,"hh:mm") }
                    Icon { text: "wifi" }
                    Shared.MatusBatteryCapsule { batteryPresent: true; batteryPct: 76; batteryCharging: false }
                }
                Behavior on width { NumberAnimation { duration: Theme.ms(175); easing.type: Easing.OutCubic } }
            }
            Plate {
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 24
                width: rail.implicitWidth+32; height: 40
                radius: Prefs.islandShape === "capsule" ? 20 : bar.radius
                scale: Math.min(1,(stage.width-16)/width)
                color: Theme.m3.surface_container_low
                RowLayout {
                    id: rail; anchors.centerIn: parent; spacing: stage.gap
                    Icon { text: "auto_awesome" }
                    Repeater {
                        model: 4
                        Shared.WorkspaceMark {
                            required property int index
                            implicitWidth: Prefs.islandWorkspace === "numbers" ? 22 : selected ? 30 : 12
                            implicitHeight: 22; number: index+1; selected: index === 1
                            ink: selected ? Theme.accent : Theme.subtext
                        }
                    }
                    Rectangle { color: Qt.alpha(Theme.text,0.2); width: 1; height: 15 }
                    Shared.StyleClock { text: Qt.formatTime(stage.now,"hh:mm"); pixelSize: 16 }
                    Icon { text: "tune" }
                    Icon { text: "power_settings_new" }
                }
            }
        }
    }
    Component {
        id: buttons
        Item {
            Plate {
                property int picked: 0
                width: Math.min(stage.width-28,456); height: 66
                anchors.verticalCenter: parent.verticalCenter
                RowLayout {
                    anchors.fill: parent; anchors.margins: 14; spacing: 6
                    Repeater {
                        model: [["wifi","Wi-Fi"],["bluetooth","Bluetooth"],["flight","Flight"]]
                        MatusCtrl.MatusExpressiveButton {
                            required property int index
                            required property var modelData
                            Layout.fillWidth: true; Layout.preferredWidth: 1
                            iconName: modelData[0]; text: modelData[1]
                            buttonHeight: 32; horizontalPadding: 0
                            fontWeightAxis: 400
                            active: parent.parent.picked === index
                            onClicked: parent.parent.picked = index
                        }
                    }
                }
            }
        }
    }
    Component {
        id: fontFace
        Item {
            Plate {
                width: Math.min(stage.width-28,410); height: 110; anchors.verticalCenter: parent.verticalCenter
                Column {
                    anchors.centerIn: parent; spacing: 7
                    Label { text: "The quick brown fox"; size: 21; anchors.horizontalCenter: parent.horizontalCenter }
                    Label { text: "0123456789"; family: Theme.numericFamily; font.features: Theme.numberFeatures; color: Theme.subtext; anchors.horizontalCenter: parent.horizontalCenter }
                    Label { text: "Lyrics in the island"; family: Theme.face(Prefs.lyricFamily); size: Prefs.lyricSize; color: Theme.accent; anchors.horizontalCenter: parent.horizontalCenter }
                }
            }
        }
    }
    Component {
        id: lockFace
        Item {
            Column {
                id: previewClock
                y: 14
                x: Prefs.lockPosition === "left" ? 24 : Prefs.lockPosition === "right" ? parent.width-width-24 : (parent.width-width)/2
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDate(stage.now,"dddd, d MMMM"); color: "white"; size: 12 }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: "22°   Clear"; visible: Prefs.lockWeather === "above"; color: "white"; size: 12 }
                Text {
                    id: digits
                    layer.enabled: Prefs.lockDepth
                    layer.effect: Shared.LockDepth {
                        imageUrl: scenery.source
                        frame: Qt.size(stage.width, stage.height)
                        clockRect: Qt.vector4d(previewClock.x + digits.x,previewClock.y + digits.y,digits.width,digits.height)
                    }
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(stage.now,"hh:mm"); color: "white"
                    font.family: Theme.face(Prefs.lockTypeface)
                    font.pixelSize: Math.min(Math.round(43*Prefs.lockClockSize/100), Math.max(24,(stage.height - 84)*0.8))
                    font.variableAxes: ({wght: 440+Prefs.lockWeight, wdth: Prefs.lockWidth})
                    transform: Scale { origin.x: digits.width/2; xScale: Prefs.lockTypeface === "flex" ? 1 : Prefs.lockWidth/100 }
                }
                Label { anchors.horizontalCenter: parent.horizontalCenter; visible: Prefs.lockWeather === "below"; text: "22°   Clear"; color: "white"; size: 12 }
            }
            Label { x: 16; y: parent.height-28; color: "white"; size: 12; text: ({"both":"Wi-Fi    76%","battery":"76%","network":"Wi-Fi","hidden":""})[Prefs.lockDetails] }
            Label { anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 14; size: 12; color: "white"; text: Prefs.lockAlerts === "stack" ? "Messages  ·  See you soon" : Prefs.lockAlerts === "compact" ? "Messages  ·  2" : "2 notifications" }
        }
    }
    Component {
        id: spectrum
        Item {
            id: sampleAudio
            property real phase: 0
            readonly property var levels: Array.from({length:80},(_,i) =>
                24 + Math.sin(i*0.27 + phase)*19 + Math.pow(Math.sin(i*0.09 - phase*0.6),4)*50)
            Timer {
                interval: 40
                repeat: true
                running: sampleAudio.visible && Prefs.wingEnabled
                onTriggered: sampleAudio.phase += 0.025 + 0.0015 * Prefs.wingResponse
            }
            Repeater {
                model: 2
                Item {
                    id: wing
                    required property int index
                    readonly property bool leftSide: index === 0
                    readonly property int gap: Prefs.wingSpan === "bleed" ? -18 : Prefs.wingGap
                    readonly property real available: (stage.width-pill.width)/2 - gap - 10
                    width: Math.max(0,Prefs.wingSpan === "bounded" ? Math.min(Prefs.wingLength,available) : available)
                    height: 52
                    x: leftSide ? pill.x-gap-width : pill.x+pill.width+gap
                    anchors.verticalCenter: parent.verticalCenter
                    Shared.PillSpectrum {
                        anchors.fill: parent
                        active: Prefs.wingEnabled
                        points: sampleAudio.levels
                        normalizationCeiling: 100
                        reverseFrequency: wing.leftSide
                        spectrumOpacity: Prefs.wingOpacity/100
                        fillRatio: Prefs.wingHeight/100
                        smoothing: Prefs.wingSmoothing
                        spectrumColors: Theme.wingColors(wing.leftSide)
                        startOpacity: wing.leftSide ? 1-Prefs.wingFade/100 : 1
                        endOpacity: wing.leftSide ? 1 : 1-Prefs.wingFade/100
                        edgeInset: 6; pixelsPerBar: Prefs.wingDensity
                        visualizerType: ["bars","mirror"].includes(Prefs.wingStyle) ? "bars" : "wave"
                        waveMode: Prefs.wingStyle === "hybrid" ? "fill" : Prefs.wingStyle
                        barsOrigin: ["mirror","ribbon"].includes(Prefs.wingStyle) ? "mirror" : "bottom"
                    }
                    Rectangle {
                        width: parent.width; height: 1
                        color: Theme.wingBase; opacity: 0.6
                        visible: !Prefs.wingEnabled && Prefs.wingRest === "line"
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
            Plate {
                id: pill
                anchors.verticalCenter: parent.verticalCenter
                width: 134; height: 44
                Shared.StyleClock { anchors.centerIn: parent; text: Qt.formatTime(stage.now,"hh:mm") }
            }
        }
    }
    Component {
        id: banner
        Item {
            id: demo
            readonly property var style: [Prefs.bannerLook, Prefs.bannerWidth, Prefs.bannerSeconds]
            onStyleChanged: replay.restart()
            Timer {
                id: replay
                interval: 100
                onTriggered: {
                    sample.active = false
                    sample.active = true
                }
            }
            Loader {
                id: sample
                anchors.fill: parent
                sourceComponent: Shared.DripNotifications {
                    width: Math.min(540,stage.width)
                    height: stage.height
                    anchorX: stage.width/2
                    anchorY: 13
                    anchorHeight: 32
                    anchorRadius: 16
                    anchorWidth: 156
                    fillColor: Theme.bg
                    Component.onCompleted: push({app:"Messages",summary:"Messages",body:"See you soon",notificationId:1})
                }
            }
            Plate {
                y: 13; width: 156; height: 32; radius: 16
                color: Theme.bg
                Label { text: Qt.formatTime(stage.now,"hh:mm"); anchors.centerIn: parent }
            }
            MatusCtrl.MatusExpressiveButton {
                anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 12
                iconName: "replay"; text: "Replay"; buttonHeight: 32
                onClicked: replay.restart()
            }
        }
    }
    Component {
        id: dockFace
        Item {
            Plate {
                id: dock
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Prefs.dockPlacement === "attached" ? 0 : Prefs.dockBottomMargin + 12
                width: dockRow.implicitWidth+24; height: Prefs.dockIconSize+24; radius: Math.min(height/2,Prefs.dockRadius)
                bottomLeftRadius: Prefs.dockPlacement === "attached" ? 0 : radius
                bottomRightRadius: bottomLeftRadius
                color: Prefs.dockPlacement === "clear" ? "transparent" : Qt.alpha(Theme.bg,Prefs.dockGlassEnabled ? .75 : 1)
                Row {
                    id: dockRow; anchors.centerIn: parent; spacing: Prefs.dockSpacing
                    Repeater {
                        model: ["folder","terminal","music_note","language","photo_library"]
                        Item {
                            id: demoIcon
                            required property int index
                            required property string modelData
                            width: Math.min(Prefs.dockIconSize,(stage.width-40-Prefs.dockSpacing*4)/5); height: width
                            HoverHandler { id: hover }
                            Rectangle {
                                anchors.fill: parent
                                radius: Prefs.dockTileShape === "circle" ? width/2 : Prefs.dockTileShape === "square" ? 4 : 12
                                color: Prefs.dockIconTiles ? Theme.m3.surface_container_highest : "transparent"
                                scale: Prefs.dockMagnify && hover.hovered ? Prefs.dockZoom/100 : 1
                                Behavior on scale { NumberAnimation { duration: Theme.ms(140) } }
                                Icon { anchors.centerIn: parent; text: demoIcon.modelData; font.pixelSize: Math.max(10, (parent.width-2*Prefs.dockIconPadding)*0.65); color: demoIcon.index === 2 ? Theme.accent : Theme.text }
                            }
                            Rectangle {
                                visible: Prefs.dockShowIndicators && demoIcon.index < 3
                                anchors.horizontalCenter: parent.horizontalCenter; y: parent.height+3
                                width: Prefs.dockMark === "dots" ? 4 : Prefs.dockMark === "underline" ? 24 : 14
                                height: Prefs.dockMark === "underline" ? 2 : 4; radius: 2
                                color: Theme.accent
                                border.width: Prefs.dockMark === "glow" ? 1 : 0; border.color: "#aaffffff"
                            }
                        }
                    }
                }
            }
        }
    }
}
