pragma ComponentBehavior: Bound

import "ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import "matusnip" as Matus

FocusScope {
    id: panel

    signal closeRequested()
    signal selectRequested()

    function focusEditor() { sourceText.forceActiveFocus(); }

    component Action: Button {
        id: action
        property bool primary: false

        Layout.preferredHeight: 32
        leftPadding: 12
        rightPadding: 12
        contentItem: Text {
            text: action.text
            font.family: "Google Sans Flex"
            font.pixelSize: 13
            color: action.primary ? Theme.fgPrimary : Theme.text
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: ButtonShape.radius(height, action.down, false)
            Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            opacity: action.enabled ? 1 : 0.45
            color: action.primary ? Qt.tint(Theme.accent, Qt.alpha(Theme.onAccent, ButtonShape.state(action.down, action.hovered)))
                : action.down || action.hovered ? Theme.glassHighest : Theme.glassCard
            Behavior on color { ColorAnimation { duration: 110 } }
            border.width: action.visualFocus ? 1 : 0
            border.color: action.primary ? Theme.fgPrimary : Theme.accent
        }
        opacity: enabled ? 1 : 0.55
    }

    component LanguagePicker: ComboBox {
        id: picker
        textRole: "name"
        valueRole: "code"
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        palette.buttonText: Theme.text
        palette.text: Theme.text
        palette.base: Theme.glassSurface(Theme.bgTile, 0.90)
        palette.window: Theme.glassSurface(Theme.bgTile, 0.90)
        palette.highlight: Theme.primaryContainer
        palette.highlightedText: Theme.fgPrimaryContainer
        rightPadding: 34
        leftPadding: 10
        indicator: Matus.MatusIcon {
            x: picker.width - width - 10
            y: (picker.height - height) / 2
            text: "expand_more"
            font.pixelSize: 17
            color: Theme.subtext
        }
        background: Rectangle {
            radius: ButtonShape.radius(height, picker.pressed, picker.popup.visible)
            Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            color: picker.hovered ? Theme.glassHighest : Theme.glassCard
            border.width: picker.visualFocus ? 1 : 0
            border.color: Theme.accent
        }
        delegate: ItemDelegate {
            id: languageDelegate
            required property var modelData
            required property int index
            width: picker.width
            height: 32
            text: modelData.name
            font: picker.font
            highlighted: picker.highlightedIndex === index
            contentItem: Text {
                text: languageDelegate.text
                font: languageDelegate.font
                color: Theme.text
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
            background: Rectangle {
                color: languageDelegate.highlighted ? Theme.primaryContainer : "transparent"
            }
        }
        popup: Popup {
            y: picker.height + 4
            width: picker.width
            implicitHeight: Math.min(224, options.contentHeight + 8)
            padding: 4
            contentItem: ListView {
                id: options
                clip: true
                implicitHeight: contentHeight
                model: picker.popup.visible ? picker.delegateModel : null
                currentIndex: picker.highlightedIndex
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
            }
            background: Rectangle {
                radius: 11
                color: Theme.glassSurface(Theme.bgTile, 0.90)
                border.width: 1
                border.color: Theme.outline
            }
        }
    }

    component TextPane: Rectangle {
        radius: 16
        color: Theme.glassLow
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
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
                iconSize: 18
                iconName: "arrow_back"
                Accessible.name: "Back to Control Center"
                onClicked: panel.closeRequested()
            }
            Text {
                Layout.fillWidth: true
                text: "Translate"
                color: Theme.text
                font.family: "Google Sans Flex"
                font.pixelSize: 19
                font.weight: Font.Medium
            }
            Action {
                text: ShellTranslator.watching ? "Stop highlighting" : "Translate highlights"
                primary: ShellTranslator.watching
                onClicked: {
                    if (ShellTranslator.watching)
                        ShellTranslator.stopWatching();
                    else if (ShellTranslator.startWatching())
                        panel.selectRequested();
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            LanguagePicker {
                Accessible.name: "Source language"
                model: ShellTranslator.sourceLanguages
                currentIndex: ShellTranslator.sourceLanguages.findIndex(lang => lang.code === ShellTranslator.sourceLanguage)
                onActivated: {
                    ShellTranslator.sourceLanguage = currentValue;
                    ShellTranslator.manual.clear();
                }
            }
            Matus.MatusIcon {
                text: "arrow_forward"
                font.pixelSize: 18
                color: Theme.subtext
            }
            LanguagePicker {
                Accessible.name: "Target language"
                model: ShellTranslator.languages
                currentIndex: ShellTranslator.languages.findIndex(lang => lang.code === ShellTranslator.targetLanguage)
                onActivated: {
                    ShellTranslator.targetLanguage = currentValue;
                    ShellTranslator.manual.clear();
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            TextPane {
                ScrollView {
                    anchors.fill: parent
                    anchors.margins: 12
                    clip: true
                    contentWidth: availableWidth
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    TextArea {
                        id: sourceText
                        Accessible.name: "Text to translate"
                        text: ShellTranslator.draft
                        placeholderText: "Type or paste text"
                        placeholderTextColor: Theme.subtext
                        textFormat: TextEdit.PlainText
                        wrapMode: TextEdit.Wrap
                        selectByMouse: true
                        padding: 0
                        color: Theme.text
                        selectionColor: Theme.primaryContainer
                        selectedTextColor: Theme.fgPrimaryContainer
                        font.family: "Google Sans Flex"
                        font.pixelSize: 15
                        background: null
                        onTextChanged: if (ShellTranslator.draft !== text) {
                            ShellTranslator.draft = text;
                            ShellTranslator.manual.clear();
                        }
                        Keys.onPressed: event => {
                            if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                                    && (event.modifiers & Qt.ControlModifier)) {
                                ShellTranslator.translateDraft();
                                event.accepted = true;
                            }
                        }
                    }
                }
            }

            TextPane {
                color: Theme.glassCard
                ScrollView {
                    anchors.fill: parent
                    anchors.margins: 12
                    clip: true
                    contentWidth: availableWidth
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    TextArea {
                        Accessible.name: "Translation result"
                        readOnly: true
                        textFormat: TextEdit.PlainText
                        wrapMode: TextEdit.Wrap
                        selectByMouse: true
                        padding: 0
                        text: ShellTranslator.manual.translated || ShellTranslator.manual.error
                            || (ShellTranslator.manual.busy ? "Translating…" : "Translation appears here")
                        color: ShellTranslator.manual.translated ? Theme.text : Theme.subtext
                        selectionColor: Theme.primaryContainer
                        selectedTextColor: Theme.fgPrimaryContainer
                        font.family: "Google Sans Flex"
                        font.pixelSize: 15
                        background: null
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Action {
                text: "Clear"
                enabled: !!ShellTranslator.draft
                onClicked: {
                    sourceText.clear();
                    panel.focusEditor();
                }
            }
            Action {
                text: "Translate"
                primary: true
                enabled: !!ShellTranslator.draft.trim() && !ShellTranslator.manual.busy
                onClicked: ShellTranslator.translateDraft()
            }
            Item { Layout.fillWidth: true }
            Action {
                text: "Copy translation"
                enabled: !!ShellTranslator.manual.translated
                onClicked: Quickshell.clipboardText = ShellTranslator.manual.translated
            }
        }

        Text {
            Layout.fillWidth: true
            text: ShellTranslator.watchError || "Google Translate receives text you submit or highlight while highlight mode is on."
            color: Theme.subtext
            font.family: "Google Sans Flex"
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }
    }
}
