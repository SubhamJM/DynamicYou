pragma ComponentBehavior: Bound

import "../ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs

Item {
    id: card

    required property var context
    property string kbdLayout: ""
    property bool capsLock: false
    property bool keyboardOpen: false
    property bool revealPassword: false

    signal submitted()
    signal toggleKeyboardRequested()
    signal capsLockToggled()

    readonly property string rawUser: String(card.context?.username || Quickshell.env("USER") || "kuro")
    readonly property string displayUser: rawUser.length > 0 ? (rawUser.charAt(0).toUpperCase() + rawUser.slice(1)) : "User"
    readonly property bool authenticating: Boolean(card.context?.unlockInProgress ?? false)
    readonly property bool hasFailure: Boolean(card.context?.showFailure ?? false)
    readonly property bool hasFingerprint: Boolean(card.context?.fingerprintsConfigured ?? false)

    function focusPassword(): void {
        pwdInput.forceActiveFocus();
    }

    function appendKey(k: string): void {
        if (!card.context || card.authenticating) return;
        card.context.currentText = card.context.currentText + k;
        pwdInput.cursorPosition = pwdInput.text.length;
        focusPassword();
    }

    function backspace(): void {
        if (!card.context || card.authenticating) return;
        const cur = card.context.currentText;
        if (cur.length > 0) {
            card.context.currentText = cur.slice(0, cur.length - 1);
            pwdInput.cursorPosition = pwdInput.text.length;
        }
        focusPassword();
    }

    implicitHeight: mainCol.implicitHeight + 36

    property real shakeX: 0
    SequentialAnimation {
        id: shakeAnim
        NumberAnimation { target: card; property: "shakeX"; to: -10; duration: 48; easing.type: Easing.OutQuad }
        NumberAnimation { target: card; property: "shakeX"; to: 10; duration: 56; easing.type: Easing.InOutQuad }
        NumberAnimation { target: card; property: "shakeX"; to: -7; duration: 50; easing.type: Easing.InOutQuad }
        NumberAnimation { target: card; property: "shakeX"; to: 6; duration: 48; easing.type: Easing.InOutQuad }
        NumberAnimation { target: card; property: "shakeX"; to: 0; duration: 52; easing.type: Easing.OutCubic }
    }

    Connections {
        target: card.context
        function onFailed(): void { shakeAnim.restart(); }
    }

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 18
        spacing: 14

        RowLayout {
            Layout.fillWidth: true
            spacing: 5
            visible: card.hasFingerprint || card.hasFailure || card.authenticating

            Text {
                visible: card.hasFingerprint
                text: "fingerprint"
                font.family: Theme.fontFamilyIcon
                font.pixelSize: 14
                font.variableAxes: ({ "FILL": 0, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                renderType: Text.CurveRendering
                color: LockPalette.sky
            }

            Text {
                Layout.fillWidth: true
                text: card.authenticating
                    ? "Verifying..."
                    : (card.hasFailure
                        ? "Incorrect password"
                        : (card.hasFingerprint
                            ? "Touch sensor or enter password"
                            : ""))
                font.family: "Google Sans Flex"
                font.pixelSize: 12
                font.weight: Font.Medium
                color: card.hasFailure ? LockPalette.coral : LockPalette.inkMuted
                renderType: Text.NativeRendering
                elide: Text.ElideRight
            }
        }

        Rectangle {
            id: capsule
            Layout.fillWidth: true
            Layout.preferredHeight: 48
            radius: 24
            transform: Translate { x: card.shakeX }
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: Qt.alpha(card.hasFailure ? LockPalette.coral : LockPalette.lavender, 0.17)
                }
                GradientStop {
                    position: 1
                    color: Qt.alpha(LockPalette.surface, 0.28)
                }
            }
            border.width: 1
            border.color: card.hasFailure ? LockPalette.coral
                : Qt.alpha(LockPalette.ink, pwdInput.activeFocus ? 0.38 : 0.17)
            Behavior on border.color { ColorAnimation { duration: 150 } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 6
                spacing: 8

                Text {
                    text: card.hasFailure ? "error" : (card.hasFingerprint ? "fingerprint" : "lock")
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 18
                    font.variableAxes: ({ "FILL": 1, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                    renderType: Text.CurveRendering
                    color: card.hasFailure
                        ? LockPalette.coral
                        : (pwdInput.activeFocus ? LockPalette.ink : LockPalette.inkMuted)
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        visible: pwdInput.text.length === 0
                        text: card.authenticating ? "Unlocking..." : "Enter password"
                        font.family: "Google Sans Flex"
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        color: Qt.alpha(LockPalette.ink, 0.90)
                        renderType: Text.NativeRendering
                        elide: Text.ElideRight
                    }

                    TextInput {
                        id: pwdInput
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        text: card.context ? card.context.currentText : ""
                        enabled: !card.authenticating
                        echoMode: card.revealPassword ? TextInput.Normal : TextInput.Password
                        passwordCharacter: "•"
                        passwordMaskDelay: 0
                        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                        font.family: "Google Sans Flex"
                        font.pixelSize: 15
                        font.weight: Font.Medium
                        font.letterSpacing: card.revealPassword ? 0 : 2
                        color: LockPalette.ink
                        selectionColor: LockPalette.lavender
                        selectedTextColor: LockPalette.surface
                        cursorVisible: activeFocus
                        clip: true

                        onTextEdited: {
                            if (card.context) card.context.currentText = text;
                        }
                        onAccepted: card.submitted()

                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_CapsLock) {
                                card.capsLockToggled();
                            }
                        }
                    }
                }

                // Reveal Password button
                Rectangle {
                    visible: pwdInput.text.length > 0
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 16
                    color: eyeMa.containsMouse ? Qt.alpha(LockPalette.ink, 0.12) : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: card.revealPassword ? "visibility_off" : "visibility"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 17
                        font.variableAxes: ({ "FILL": 0, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                        renderType: Text.CurveRendering
                        color: LockPalette.inkMuted
                    }
                    MouseArea {
                        id: eyeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            card.revealPassword = !card.revealPassword;
                            card.focusPassword();
                        }
                    }
                }

                // Keymap badge
                Rectangle {
                    visible: card.kbdLayout.length > 0
                    readonly property string compactLayout: {
                        const raw = card.kbdLayout.trim();
                        const m = raw.match(/\(([^)]+)\)/);
                        if (m && m[1].length <= 6) return m[1];
                        return raw.length > 8 ? raw.slice(0, 2).toUpperCase() : raw;
                    }
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: kmLabel.implicitWidth + 2
                    radius: 13
                    color: "transparent"

                    Text {
                        id: kmLabel
                        anchors.centerIn: parent
                        text: parent.compactLayout
                        font.family: "Google Sans Flex"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: LockPalette.inkMuted
                        renderType: Text.NativeRendering
                    }
                }

                // Virtual Keyboard drawer button
                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 16
                    color: card.keyboardOpen
                        ? LockPalette.skyBg
                        : (kbdMa.containsMouse ? Qt.alpha(LockPalette.ink, 0.12) : "transparent")

                    Text {
                        anchors.centerIn: parent
                        text: "keyboard"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 17
                        font.variableAxes: ({ "FILL": card.keyboardOpen ? 1 : 0, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                        renderType: Text.CurveRendering
                        color: card.keyboardOpen ? LockPalette.sky : LockPalette.inkMuted
                    }
                    MouseArea {
                        id: kbdMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.toggleKeyboardRequested()
                    }
                }

                // Crisp Neutral / Pearl Unlock CTA Pill
                Rectangle {
                    id: submitBtn
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    radius: ButtonShape.radius(height, submitMa.containsPress, false)
                    Behavior on radius { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    color: (pwdInput.text.length > 0 && !card.authenticating)
                        ? (submitMa.containsMouse ? LockPalette.sky : LockPalette.ink)
                        : Qt.alpha(LockPalette.ink, 0.10)
                    scale: submitMa.pressed ? 0.92 : 1.0
                    Behavior on scale { NumberAnimation { duration: 90 } }

                    Text {
                        anchors.centerIn: parent
                        text: card.authenticating ? "hourglass_top" : "arrow_forward"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 19
                        font.variableAxes: ({ "FILL": 1, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 600 })
                        renderType: Text.CurveRendering
                        color: (pwdInput.text.length > 0 && !card.authenticating)
                            ? (LockPalette.surface)
                            : Qt.alpha(LockPalette.ink, 0.45)
                    }

                    MouseArea {
                        id: submitMa
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: pwdInput.text.length > 0 && !card.authenticating
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: card.submitted()
                    }
                }
            }
        }

        // CapsLock warning chip & escape hint
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 22
            spacing: 8

            Rectangle {
                visible: card.capsLock
                Layout.preferredHeight: 22
                Layout.preferredWidth: capsRow.implicitWidth + 14
                radius: 11
                color: LockPalette.amberBg

                RowLayout {
                    id: capsRow
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        text: "keyboard_capslock"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 13
                        renderType: Text.CurveRendering
                        color: LockPalette.amber
                    }
                    Text {
                        text: "Caps Lock is on"
                        font.family: "Google Sans Flex"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: LockPalette.amber
                        renderType: Text.NativeRendering
                    }
                }
            }

            Item { Layout.fillWidth: true }

            Text {
                visible: pwdInput.text.length > 0
                text: "Esc to clear"
                font.family: "Google Sans Flex"
                font.pixelSize: 11
                font.weight: Font.Medium
                color: Qt.alpha(LockPalette.inkMuted, 0.60)
                renderType: Text.NativeRendering
            }
        }
    }
}
