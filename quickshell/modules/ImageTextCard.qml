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

    signal translateRequested(string text)
    signal selectRequested()

    anchors { right: true; bottom: true }
    margins { right: 18; bottom: 18 }
    implicitWidth: 352
    implicitHeight: content.implicitHeight + 28
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dynamic-you-image-text"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    component CardAction: Matus.MatusIconButton {
        buttonSize: 32
        iconSize: 17
        flat: true
    }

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
                    text: ImageText.error ? "Extract Text" : ImageText.copied ? "Text copied" : "Extracted text"
                    color: Theme.accent
                    font.family: "Google Sans Flex"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                CardAction {
                    iconName: "select_all"
                    Accessible.name: "Select another region"
                    onClicked: if (ImageText.selectRegion()) card.selectRequested()
                }
                CardAction {
                    iconName: "content_copy"
                    visible: !ImageText.error && !!ImageText.result
                    Accessible.name: "Copy extracted text"
                    onClicked: ImageText.copyResult()
                }
                CardAction {
                    iconName: "translate"
                    visible: !ImageText.error && !!ImageText.result
                    Accessible.name: "Open extracted text in Translate"
                    onClicked: card.translateRequested(ImageText.result)
                }
                CardAction {
                    iconName: "close"
                    flat: false
                    Accessible.name: "Dismiss extracted text"
                    onClicked: ImageText.showCard = false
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
                    text: ImageText.error || ImageText.result
                    color: Theme.text
                    font.family: "Google Sans Flex"
                    font.pixelSize: 14
                }
            }
        }
    }
}
