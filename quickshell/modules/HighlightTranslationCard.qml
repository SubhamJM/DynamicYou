pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import "matusnip" as Matus

PanelWindow {
    id: card

    signal openRequested()

    visible: ShellTranslator.watching && !ShellTranslator.panelOpen
    anchors { right: true; bottom: true }
    margins { right: 18; bottom: 18 }
    implicitWidth: 352
    implicitHeight: content.implicitHeight + 28
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dynamic-you-highlight-translation"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
        anchors.fill: parent
        radius: 18
        color: Theme.m3.surface_container
        border.width: 1
        border.color: Theme.outline

        ColumnLayout {
            id: content
            anchors.fill: parent
            anchors.margins: 14
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: "Highlighting to " + ShellTranslator.targetName
                    color: Theme.accent
                    font.family: "Google Sans Flex"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Matus.MatusIconButton {
                    buttonSize: 32
                    iconSize: 16
                    iconName: "content_copy"
                    flat: true
                    visible: !!ShellTranslator.live.translated
                    Accessible.name: "Copy translation"
                    onClicked: Quickshell.clipboardText = ShellTranslator.live.translated
                }
                Matus.MatusIconButton {
                    buttonSize: 32
                    iconSize: 17
                    iconName: "tune"
                    flat: true
                    Accessible.name: "Open translator"
                    onClicked: card.openRequested()
                }
                Matus.MatusIconButton {
                    buttonSize: 32
                    iconSize: 17
                    iconName: "stop"
                    Accessible.name: "Stop translating highlights"
                    onClicked: ShellTranslator.stopWatching()
                }
            }

            ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(190, message.implicitHeight + 2)
                contentWidth: availableWidth
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                Text {
                    id: message
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: ShellTranslator.live.translated ? Theme.text : Theme.subtext
                    font.family: "Google Sans Flex"
                    font.pixelSize: ShellTranslator.live.translated ? 15 : 13
                    text: ShellTranslator.live.translated || ShellTranslator.live.error
                        || (ShellTranslator.live.busy ? "Translating…" : "Select text in an app to translate it.")
                }
            }
        }
    }
}
