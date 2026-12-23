import "ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Controls as Controls
import qs

Row {
    id: readouts
    required property var clocks
    readonly property var current: clocks.find(c => c.playing) ?? clocks[0] ?? null

    signal openRequested(string tab)

    visible: Prefs.clockInBar && current !== null
    spacing: 6

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 1
        height: 12
        color: Theme.alpha(Theme.text, 0.25)
    }

    component Readout: Controls.AbstractButton {
        id: button
        required property string glyph
        required property string label

        implicitWidth: contentItem.implicitWidth + 6
        implicitHeight: 24
        anchors.verticalCenter: parent.verticalCenter
        leftPadding: 3
        rightPadding: 3
        hoverEnabled: true
        Accessible.name: label + " · " + text
        background: Rectangle {
            radius: ButtonShape.radius(height, button.down, false)
            color: Qt.alpha(Theme.accent, ButtonShape.state(button.down, button.hovered || button.visualFocus))
            Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 110 } }
        }

        contentItem: Row {
            spacing: 4

            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                text: button.glyph
                iconSize: 15
                color: Theme.accent
                renderType: Text.CurveRendering
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: button.text
                color: button.hovered || button.visualFocus ? Theme.accent : (Theme.colors.text_primary ?? "#f5f5f7")
                font.family: "Google Sans Flex"
                font.pixelSize: 13
                font.weight: Font.Medium
                font.variableAxes: ({ "wght": 500, "wdth": 100 })
                font.features: ({ "tnum": 1 })
                renderType: Text.NativeRendering
                font.hintingPreference: Font.PreferNoHinting
                antialiasing: true
                smooth: true
            }
        }
    }

    Readout {
        glyph: readouts.current?.playing === false ? "pause" : readouts.current?.glyph ?? ""
        label: readouts.current?.title ?? ""
        text: (readouts.current?.value ?? "") + (readouts.clocks.length > 1 ? " +" + (readouts.clocks.length - 1) : "")
        onClicked: readouts.openRequested(readouts.clocks.length > 1 ? "activities"
            : readouts.current?.mode === "stopwatch" ? "stopwatch" : "timer")
    }
}
