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

    signal translateRequested(string text)
    signal selectRequested()

    property bool copyFeedback: false
    property real _reveal: visible ? 1.0 : 0.0
    property bool _dismissing: false

    Behavior on _reveal {
        NumberAnimation {
            duration: 160
            easing.type: Easing.OutCubic
        }
    }

    readonly property string engineLabel: {
        if (ImageText.engine === "rapid")
            return "RapidOCR";
        if (ImageText.engine === "tesseract")
            return "Tesseract";
        return "";
    }

    function triggerCopyFeedback(): void {
        copyFeedback = true;
        copyResetTimer.restart();
    }

    function dismissSmooth(): void {
        if (_dismissing)
            return;
        _dismissing = true;
        _reveal = 0.0;
        dismissTimer.restart();
    }

    onVisibleChanged: {
        if (visible) {
            _dismissing = false;
            dismissTimer.stop();
            _reveal = 0.0;
            Qt.callLater(() => {
                if (card.visible && !card._dismissing)
                    card._reveal = 1.0;
            });
        } else {
            _dismissing = false;
            dismissTimer.stop();
            copyFeedback = false;
            copyResetTimer.stop();
            _reveal = 0.0;
        }
    }

    Timer {
        id: copyResetTimer
        interval: 1800
        onTriggered: card.copyFeedback = false
    }

    Timer {
        id: dismissTimer
        interval: 165
        onTriggered: {
            card._dismissing = false;
            ImageText.showCard = false;
        }
    }

    anchors { right: true; bottom: true }
    margins { right: 18; bottom: 18 }
    implicitWidth: 356
    implicitHeight: content.implicitHeight + 28
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dynamic-you-image-text"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    component CardAction: Item {
        id: act
        property string iconName: ""
        property color iconColor: Theme.subtext
        property color hoverIconColor: Theme.text
        property string accessibleName: ""
        signal clicked()

        width: 28
        height: 28
        implicitWidth: 28
        implicitHeight: 28
        Accessible.name: act.accessibleName
        Accessible.role: Accessible.Button
        scale: actArea.containsPress ? 0.90 : 1.0
        transformOrigin: Item.Center

        Behavior on scale {
            NumberAnimation {
                duration: 140
                easing.type: Easing.OutCubic
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: 14
            color: Matus.Theming.withAlpha(
                Matus.Theming.surfaceOn,
                actArea.containsPress ? 0.12 : (actArea.containsMouse ? 0.08 : 0)
            )

            Behavior on color {
                Matus.MatusColorAnim {
                    type: Matus.MatusAnim.FastEffects
                }
            }
        }

        Matus.MatusRipple {
            id: actRipple
            anchors.fill: parent
            cornerRadius: 14
            rippleColor: Matus.Theming.surfaceOn
        }

        Matus.MatusIcon {
            anchors.centerIn: parent
            text: act.iconName
            font.pixelSize: 16
            color: (actArea.containsMouse || actArea.containsPress) ? act.hoverIconColor : act.iconColor
            z: 1

            Behavior on color {
                Matus.MatusColorAnim {
                    type: Matus.MatusAnim.FastEffects
                }
            }
        }

        MouseArea {
            id: actArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: (mouse) => actRipple.triggerRipple(mouse.x, mouse.y)
            onClicked: act.clicked()
        }
    }

    Rectangle {
        id: cardFrame
        anchors.fill: parent
        radius: 18
        color: Theme.glassCard
        border.width: 1
        border.color: Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.32)
        opacity: card._reveal
        transform: Translate {
            y: (1.0 - card._reveal) * 8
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
                    text: ImageText.error
                        ? "Extract text"
                        : (card.copyFeedback ? "Text copied" : "Extracted text")
                    color: ImageText.error ? Theme.error : Theme.accent
                    size: 13
                    weight: Matus.MatusText.Weight.DemiBold
                    axes: ({ "wght": 550, "opsz": 14 })
                    elide: Text.ElideRight
                }

                Rectangle {
                    visible: !ImageText.error && card.engineLabel !== ""
                    implicitHeight: 18
                    Layout.preferredHeight: 18
                    implicitWidth: engineText.implicitWidth + 10
                    radius: 9
                    color: Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.08)

                    Matus.MatusText {
                        id: engineText
                        anchors.centerIn: parent
                        text: card.engineLabel
                        color: Theme.subtext
                        size: 10
                        weight: Matus.MatusText.Weight.Medium
                        axes: ({ "wght": 500, "opsz": 12 })
                    }
                }

                Item { Layout.fillWidth: true }

                CardAction {
                    iconName: "select_all"
                    accessibleName: "Select another region"
                    onClicked: if (ImageText.selectRegion()) card.selectRequested()
                }
                CardAction {
                    iconName: card.copyFeedback ? "check" : "content_copy"
                    iconColor: card.copyFeedback ? Theme.accent : Theme.subtext
                    hoverIconColor: card.copyFeedback ? Theme.accent : Theme.text
                    visible: !ImageText.error && !!ImageText.result
                    accessibleName: "Copy extracted text"
                    onClicked: {
                        ImageText.copyResult();
                        card.triggerCopyFeedback();
                    }
                }
                CardAction {
                    iconName: "translate"
                    visible: !ImageText.error && !!ImageText.result
                    accessibleName: "Open extracted text in Translate"
                    onClicked: card.translateRequested(ImageText.result)
                }
                CardAction {
                    iconName: "close"
                    accessibleName: "Dismiss extracted text"
                    onClicked: card.dismissSmooth()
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
                    verticalAlignment: Text.AlignTop
                    text: ImageText.error || ImageText.result
                    color: ImageText.error ? Theme.error : Theme.text
                    size: 14
                    weight: Matus.MatusText.Weight.Regular
                }
            }
        }
    }
}
