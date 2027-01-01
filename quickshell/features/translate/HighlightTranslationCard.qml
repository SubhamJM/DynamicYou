pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import "../../modules/matusnip" as Matus

PanelWindow {
    id: card

    signal openRequested()

    readonly property bool activeCard: ShellTranslator.watching && !ShellTranslator.panelOpen
    property bool copied: false

    visible: card.activeCard
    anchors { right: true; bottom: true }
    margins { right: 18; bottom: 18 }
    implicitWidth: 356
    implicitHeight: content.implicitHeight + 28
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dynamic-you-highlight-translation"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Timer {
        id: copiedTimer
        interval: 1500
        onTriggered: card.copied = false
    }

    Rectangle {
        id: surface
        anchors.fill: parent
        radius: 18
        color: Theme.glassCard
        border.width: 1
        border.color: Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.32)
        opacity: card.activeCard ? 1 : 0
        transform: Translate {
            y: card.activeCard ? 0 : 8
            Behavior on y {
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }

        ColumnLayout {
            id: content
            anchors.fill: parent
            anchors.margins: 14
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Matus.MatusText {
                    Layout.fillWidth: true
                    text: {
                        const detected = ShellTranslator.sourceLanguage === "auto" && ShellTranslator.live.detectedSource
                            ? ShellTranslator.languageName(ShellTranslator.live.detectedSource) + " → "
                            : "";
                        return detected + ShellTranslator.targetName;
                    }
                    color: Theme.accent
                    size: 13
                    weight: Matus.MatusText.Weight.DemiBold
                    axes: ({ "wght": 550, "opsz": 13 })
                    elide: Text.ElideRight
                }

                // Copy button
                Item {
                    visible: !!ShellTranslator.live.translated
                    width: 30; height: 30
                    scale: copyArea.containsPress ? 0.90 : 1.0
                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    Accessible.role: Accessible.Button
                    Accessible.name: "Copy translation"
                    Rectangle {
                        anchors.fill: parent; radius: 15
                        color: Matus.Theming.withAlpha(Matus.Theming.surfaceOn, copyArea.containsPress ? 0.14 : (copyArea.containsMouse ? 0.09 : 0))
                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                    }
                    Matus.MatusIcon {
                        anchors.centerIn: parent
                        text: card.copied ? "check" : "content_copy"
                        font.pixelSize: 16
                        color: card.copied ? Theme.accent : (copyArea.containsMouse ? Matus.Theming.surfaceOn : Matus.Theming.surfaceVariantOn)
                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                    }
                    MouseArea {
                        id: copyArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Quickshell.clipboardText = ShellTranslator.live.translated;
                            card.copied = true;
                            copiedTimer.restart();
                        }
                    }
                }

                // Open translator button
                Item {
                    width: 30; height: 30
                    scale: openArea.containsPress ? 0.90 : 1.0
                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    Accessible.role: Accessible.Button
                    Accessible.name: "Open translator"
                    Rectangle {
                        anchors.fill: parent; radius: 15
                        color: Matus.Theming.withAlpha(Matus.Theming.surfaceOn, openArea.containsPress ? 0.14 : (openArea.containsMouse ? 0.09 : 0))
                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                    }
                    Matus.MatusIcon {
                        anchors.centerIn: parent
                        text: "open_in_new"
                        font.pixelSize: 16
                        color: openArea.containsMouse ? Matus.Theming.surfaceOn : Matus.Theming.surfaceVariantOn
                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                    }
                    MouseArea {
                        id: openArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: card.openRequested()
                    }
                }

                // Stop / Close button
                Item {
                    width: 30; height: 30
                    scale: stopArea.containsPress ? 0.90 : 1.0
                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    Accessible.role: Accessible.Button
                    Accessible.name: "Stop translating highlights"
                    Rectangle {
                        anchors.fill: parent; radius: 15
                        color: Matus.Theming.withAlpha(Theme.error, stopArea.containsPress ? 0.16 : (stopArea.containsMouse ? 0.10 : 0))
                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                    }
                    Matus.MatusIcon {
                        anchors.centerIn: parent
                        text: "close"
                        font.pixelSize: 16
                        color: stopArea.containsMouse ? Theme.error : Matus.Theming.surfaceVariantOn
                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                    }
                    MouseArea {
                        id: stopArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: ShellTranslator.stopWatching()
                    }
                }
            }

            ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(190, message.implicitHeight + 2)
                contentWidth: availableWidth
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                Matus.MatusText {
                    id: message
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: ShellTranslator.live.error
                        ? Theme.error
                        : (ShellTranslator.live.translated ? Matus.Theming.surfaceOn : Matus.Theming.surfaceVariantOn)
                    size: ShellTranslator.live.translated ? 15 : 13
                    axes: ({ "wght": 425, "opsz": ShellTranslator.live.translated ? 18 : 13 })
                    text: ShellTranslator.live.translated
                        || ShellTranslator.live.error
                        || (ShellTranslator.live.busy ? "Translating…" : "Select text in an app to translate it.")
                }
            }
        }
    }
}
