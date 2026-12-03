pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs

LockCardFrame {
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

        // User identity row
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            ClippingRectangle {
                Layout.preferredWidth: 46
                Layout.preferredHeight: 46
                radius: 23
                color: LockPalette.lavenderBg

                Image {
                    id: avatarImg
                    anchors.fill: parent
                    visible: LockConfig.avatarPath !== "" && status === Image.Ready
                    source: LockConfig.avatarPath !== "" ? ("file://" + LockConfig.avatarPath) : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }

                Text {
                    anchors.centerIn: parent
                    visible: avatarImg.status !== Image.Ready
                    text: card.displayUser.charAt(0).toUpperCase()
                    font.family: "Google Sans Flex"
                    font.pixelSize: 19
                    font.weight: Font.Bold
                    color: LockPalette.lavender
                    renderType: Text.QtRendering
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 23
                    color: "transparent"
                    border.width: 1.5
                    border.color: Qt.alpha(LockPalette.lavender, 0.45)
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: card.displayUser
                    font.family: "Google Sans Flex"
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    color: LockPalette.ink
                    renderType: Text.QtRendering
                    elide: Text.ElideRight
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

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
                                    : (Sys.info?.host ? ("Locked · " + Sys.info.host) : "Session locked")))
                        font.family: "Google Sans Flex"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: card.hasFailure ? LockPalette.coral : LockPalette.inkMuted
                        renderType: Text.QtRendering
                        elide: Text.ElideRight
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
                Layout.preferredWidth: kmLabel.implicitWidth + 16
                radius: 13
                color: Theme.m3.surface_container_high ?? "#21242d"

                Text {
                    id: kmLabel
                    anchors.centerIn: parent
                    text: parent.compactLayout
                    font.family: "Google Sans Flex"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: LockPalette.inkMuted
                    renderType: Text.QtRendering
                }
            }
        }

        // Neutral Frosted Capsule Password Input (devoid of heavy green border)
        Rectangle {
            id: capsule
            Layout.fillWidth: true
            Layout.preferredHeight: 52
            radius: 26
            transform: Translate { x: card.shakeX }
            color: card.hasFailure
                ? LockPalette.coralBg
                : (Theme.m3.surface_container_highest ?? "#2d303c")
            border.width: card.hasFailure ? 1.5 : (pwdInput.activeFocus ? 1.5 : 1)
            border.color: card.hasFailure
                ? LockPalette.coral
                : (pwdInput.activeFocus ? Qt.alpha(LockPalette.ink, 0.34) : Qt.alpha(LockPalette.ink, 0.10))
            Behavior on color { ColorAnimation { duration: 150 } }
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
                        color: LockPalette.inkSubtle
                        renderType: Text.QtRendering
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
                        selectedTextColor: Theme.m3.surface_container_lowest ?? "#090a0d"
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
                    radius: submitMa.pressed ? 12 : 20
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
                            ? (Theme.m3.surface_container_lowest ?? "#0c0d11")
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
                        renderType: Text.QtRendering
                    }
                }
            }

            Item { Layout.fillWidth: true }

            Text {
                text: "Esc to clear"
                font.family: "Google Sans Flex"
                font.pixelSize: 11
                font.weight: Font.Medium
                color: Qt.alpha(LockPalette.inkMuted, 0.60)
                renderType: Text.QtRendering
            }
        }
    }
}
