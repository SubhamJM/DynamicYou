pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs
import qs.services
import "matusnip" as Matus
import "matusctrl" as Controls

FocusScope {
    id: panel

    signal backRequested()
    signal selectRequested()
    signal translateRequested(string text)

    Component.onCompleted: ImageText.loadLanguages()

    component Action: Controls.MatusExpressiveButton {
        buttonHeight: 32
        Layout.preferredHeight: 32
        fontSize: 12
        accentColor: Theme.accent
        onAccentColor: Theme.fgPrimary
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Matus.MatusIconButton {
                buttonSize: 32
                iconName: "arrow_back"
                iconSize: 18
                Accessible.name: "Back to Control Center"
                onClicked: panel.backRequested()
            }

            Text {
                Layout.fillWidth: true
                text: "Extract text"
                color: Theme.text
                font.family: "Google Sans Flex"
                font.pixelSize: 19
                font.weight: Font.Medium
            }

            ComboBox {
                id: languagePicker
                Layout.preferredWidth: 140
                Layout.preferredHeight: 32
                model: ImageText.languages
                textRole: "name"
                valueRole: "code"
                enabled: count > 0 && !ImageText.busy
                currentIndex: ImageText.languages.findIndex(item => item.code === ImageText.language)
                onActivated: ImageText.language = currentValue
                Accessible.name: "Recognition language"
                font.family: "Google Sans Flex"
                font.pixelSize: 12
                palette.buttonText: Theme.text
                palette.text: Theme.text
                palette.base: Theme.glassSurface(Theme.bgTile, 0.90)
                palette.window: Theme.glassSurface(Theme.bgTile, 0.90)
                palette.highlight: Theme.primaryContainer
                palette.highlightedText: Theme.fgPrimaryContainer
                background: Rectangle {
                    radius: 9
                    color: Theme.glassCard
                    border.width: languagePicker.visualFocus ? 1 : 0
                    border.color: Theme.accent
                }
                popup.height: Math.min(200, popup.implicitHeight)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Action {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: "Select screen region"
                iconName: "select_all"
                active: true
                enabled: !ImageText.busy && ImageText.languages.length > 0
                onClicked: if (ImageText.selectRegion()) panel.selectRequested()
            }
            Action {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: "Read clipboard image"
                iconName: "content_paste"
                enabled: !ImageText.busy && ImageText.languages.length > 0
                onClicked: ImageText.readClipboard()
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: Theme.glassLow
            radius: 14

            ScrollView {
                anchors.fill: parent
                anchors.margins: 12
                contentWidth: availableWidth
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                TextArea {
                    Accessible.name: "Extracted text"
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    padding: 0
                    background: null
                    text: ImageText.result
                    placeholderText: "Select part of the screen or read an image you’ve copied."
                    color: Theme.text
                    placeholderTextColor: Theme.subtext
                    selectionColor: Theme.primaryContainer
                    selectedTextColor: Theme.fgPrimaryContainer
                    font.family: "Google Sans Flex"
                    font.pixelSize: 15
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: ImageText.busy ? "Reading text…" : ImageText.error
                || (ImageText.copied ? "Text copied to clipboard" : "Text recognition runs on your device.")
            color: Theme.subtext
            font.family: "Google Sans Flex"
            font.pixelSize: 12
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Item { Layout.fillWidth: true }
            Action {
                text: "Copy text"
                enabled: !!ImageText.result && !ImageText.busy
                onClicked: ImageText.copyResult()
            }
            Action {
                text: "Open in Translate"
                iconName: "translate"
                enabled: !!ImageText.result && !ImageText.busy
                onClicked: panel.translateRequested(ImageText.result)
            }
        }
    }
}
