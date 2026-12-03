import QtQuick
import QtQuick.Layouts
import qs

LockCardFrame {
    id: kbd

    signal keyClicked(string key)
    signal backspaceClicked()
    signal enterClicked()
    signal closeRequested()

    property bool showSymbols: false
    property bool shifted: false

    height: 232
    cardRadius: 24

    readonly property var row1: showSymbols
        ? ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
        : ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"]
    readonly property var row2: showSymbols
        ? ["@", "#", "$", "%", "&", "-", "+", "(", ")"]
        : ["a", "s", "d", "f", "g", "h", "j", "k", "l"]
    readonly property var row3: showSymbols
        ? ["*", "\"", "'", ":", ";", "!", "?"]
        : ["z", "x", "c", "v", "b", "n", "m"]

    component KeyCap: Rectangle {
        property string label: ""
        property string iconGlyph: ""
        property bool accent: false
        property bool activeToggle: false
        signal triggered()

        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: 12
        color: accent
            ? LockPalette.ink
            : (activeToggle
                ? LockPalette.lavenderBg
                : (km.pressed
                    ? Theme.m3.surface_bright
                    : (km.containsMouse ? Theme.m3.surface_container_highest : Theme.m3.surface_container_high)))
        scale: km.pressed ? 0.94 : 1.0
        Behavior on scale { NumberAnimation { duration: 70 } }
        Behavior on color { ColorAnimation { duration: 90 } }

        Text {
            visible: iconGlyph === ""
            anchors.centerIn: parent
            text: label
            font.family: "Google Sans Flex"
            font.pixelSize: 15
            font.weight: Font.DemiBold
            renderType: Text.QtRendering
            font.hintingPreference: Font.PreferNoHinting
            color: accent ? (Theme.m3.surface_container_lowest ?? "#0c0d11") : (activeToggle ? LockPalette.lavender : LockPalette.ink)
        }

        Text {
            visible: iconGlyph !== ""
            anchors.centerIn: parent
            text: iconGlyph
            font.family: Theme.fontFamilyIcon
            font.pixelSize: 18
            font.variableAxes: ({ "FILL": 1, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
            renderType: Text.CurveRendering
            font.hintingPreference: Font.PreferNoHinting
            color: accent ? (Theme.m3.surface_container_lowest ?? "#0c0d11") : (activeToggle ? LockPalette.lavender : LockPalette.ink)
        }

        MouseArea {
            id: km
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: triggered()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6
            Repeater {
                model: kbd.row1
                delegate: KeyCap {
                    required property string modelData
                    label: (!kbd.showSymbols && kbd.shifted) ? modelData.toUpperCase() : modelData
                    onTriggered: {
                        kbd.keyClicked(label);
                        if (!kbd.showSymbols && kbd.shifted) kbd.shifted = false;
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            spacing: 6
            Repeater {
                model: kbd.row2
                delegate: KeyCap {
                    required property string modelData
                    label: (!kbd.showSymbols && kbd.shifted) ? modelData.toUpperCase() : modelData
                    onTriggered: {
                        kbd.keyClicked(label);
                        if (!kbd.showSymbols && kbd.shifted) kbd.shifted = false;
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6

            KeyCap {
                Layout.fillWidth: false
                Layout.preferredWidth: 58
                iconGlyph: kbd.showSymbols ? "" : "arrow_upward"
                label: kbd.showSymbols ? "ABC" : ""
                activeToggle: kbd.shifted && !kbd.showSymbols
                onTriggered: {
                    if (kbd.showSymbols) kbd.showSymbols = false;
                    else kbd.shifted = !kbd.shifted;
                }
            }

            Repeater {
                model: kbd.row3
                delegate: KeyCap {
                    required property string modelData
                    label: (!kbd.showSymbols && kbd.shifted) ? modelData.toUpperCase() : modelData
                    onTriggered: {
                        kbd.keyClicked(label);
                        if (!kbd.showSymbols && kbd.shifted) kbd.shifted = false;
                    }
                }
            }

            KeyCap {
                Layout.fillWidth: false
                Layout.preferredWidth: 58
                iconGlyph: "backspace"
                onTriggered: kbd.backspaceClicked()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6

            KeyCap {
                Layout.fillWidth: false
                Layout.preferredWidth: 68
                label: kbd.showSymbols ? "ABC" : "?123"
                onTriggered: kbd.showSymbols = !kbd.showSymbols
            }

            KeyCap {
                Layout.fillWidth: true
                label: "Space"
                onTriggered: kbd.keyClicked(" ")
            }

            KeyCap {
                Layout.fillWidth: false
                Layout.preferredWidth: 74
                accent: true
                iconGlyph: "arrow_forward"
                onTriggered: kbd.enterClicked()
            }

            KeyCap {
                Layout.fillWidth: false
                Layout.preferredWidth: 46
                iconGlyph: "keyboard_hide"
                onTriggered: kbd.closeRequested()
            }
        }
    }
}
