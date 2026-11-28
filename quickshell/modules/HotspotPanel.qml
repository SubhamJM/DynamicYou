import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../"
import "matusnip" as Matus
import "matusctrl" as MatusCtrl

ColumnLayout {
    id: panel
    required property var hotspot
    spacing: 10

    readonly property color cardBg: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
    readonly property string networkName: nameField.text.trim()
    readonly property bool validPassword: /^[ -~]{8,63}$/.test(passwordField.text) || /^[0-9a-fA-F]{64}$/.test(passwordField.text)
    readonly property bool validCredentials: networkName !== "" && validPassword
    readonly property bool edited: networkName !== hotspot.ssid || passwordField.text !== hotspot.password
    readonly property bool editable: hotspot.ready && !hotspot.busy

    function credentials() {
        return { ssid: networkName, password: passwordField.text };
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 62
        radius: 18
        color: panel.cardBg

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 12
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: width / 2
                color: panel.hotspot.active ? Theme.accent : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.08)

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "wifi_tethering"
                    fill: panel.hotspot.active ? 1 : 0
                    iconSize: 20
                    color: panel.hotspot.active ? Theme.onAccent : Theme.subtext
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: "Personal Hotspot"
                    color: Theme.text
                    font.family: Theme.fontFamilyBody
                    font.pixelSize: 14
                    font.weight: Font.Normal
                }
                Text {
                    Layout.fillWidth: true
                    text: {
                        if (panel.hotspot.busy) return "Updating hotspot…";
                        if (!panel.hotspot.ready) return panel.hotspot.statusError ? "Unavailable" : "Checking status…";
                        if (!panel.hotspot.active) return "Off";
                        const count = panel.hotspot.clients;
                        return count === null ? "Broadcasting" : count + (count === 1 ? " device connected" : " devices connected");
                    }
                    color: Theme.subtext
                    font.family: Theme.fontFamilyBody
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
            }

            ConnectivityToggle {
                powered: panel.hotspot.active
                enabled: panel.editable && (panel.hotspot.active || (panel.validCredentials && panel.hotspot.sharingAvailable))
                Accessible.name: "Personal Hotspot"
                onClicked: {
                    if (panel.hotspot.active) panel.hotspot.request("stop");
                    else panel.hotspot.request("start", panel.credentials());
                }
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: fields.implicitHeight + 24
        radius: 18
        color: panel.cardBg

        ColumnLayout {
            id: fields
            anchors.fill: parent
            anchors.topMargin: 12
            anchors.bottomMargin: 12
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 6

            FieldLabel { text: "Network name" }
            SettingsField {
                id: nameField
                text: panel.hotspot.ssid
                placeholderText: "Hotspot name"
                Accessible.name: "Network name"
            }

            FieldLabel {
                Layout.topMargin: 4
                text: "Password"
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingsField {
                    id: passwordField
                    text: panel.hotspot.password
                    echoMode: reveal.checked ? TextInput.Normal : TextInput.Password
                    placeholderText: "8–63 characters"
                    Accessible.name: "Hotspot password"
                }

                Matus.MatusIconButton {
                    id: reveal
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    buttonSize: 34
                    iconSize: 16
                    active: showPw
                    property bool showPw: false
                    iconName: showPw ? "visibility_off" : "visibility"
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Leap
                    bgColor: Theme.bg
                    hoverColor: Qt.alpha(Theme.accent, 0.22)
                    iconColor: Theme.subtext
                    hoverIconColor: Theme.text
                    enabled: panel.editable
                    Accessible.name: showPw ? "Hide password" : "Show password"
                    ToolTip.visible: reveal.hovered
                    ToolTip.text: Accessible.name
                    onClicked: {
                        passwordField.echoMode = (passwordField.echoMode === TextInput.Password) ? TextInput.Normal : TextInput.Password;
                        showPw = !showPw;
                    }
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: text !== ""
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: {
            if (panel.hotspot.statusError) return panel.hotspot.statusError;
            if (panel.hotspot.feedback) return panel.hotspot.feedback;
            if (!panel.hotspot.sharingAvailable) return "Install dnsmasq to share your connection.";
            if (passwordField.text !== "" && !panel.validPassword) return "Use 8–63 printable ASCII characters or 64 hex digits.";
            return "";
        }
        color: panel.hotspot.statusError || panel.hotspot.operationFailed ? Theme.error : Theme.subtext
        font.family: Theme.fontFamilyBody
        font.pixelSize: 11
    }

    MatusCtrl.MatusExpressiveButton {
        id: saveButton
        Layout.fillWidth: true
        Layout.preferredHeight: 40
        buttonHeight: 40
        fixedRounding: true
        fixedRadius: 14
        fontSize: 13
        fontWeightAxis: 480
        text: "Save Settings"
        active: panel.editable && panel.edited && panel.validCredentials
        enabled: panel.editable && panel.edited && panel.validCredentials
        onClicked: panel.hotspot.request("set-config", panel.credentials())
    }

    component FieldLabel: Text {
        color: Theme.subtext
        font.family: Theme.fontFamilyBody
        font.pixelSize: 12
        font.weight: Font.Normal
    }

    component SettingsField: TextField {
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        readOnly: !panel.editable
        selectByMouse: true
        leftPadding: 10
        rightPadding: 10
        font.family: Theme.fontFamilyBody
        font.pixelSize: 12
        color: Theme.text
        placeholderTextColor: Theme.subtext
        selectionColor: Theme.accent
        selectedTextColor: Theme.fgPrimary
        onTextEdited: panel.hotspot.feedback = ""
        background: Rectangle {
            radius: 8
            color: parent.activeFocus ? Theme.surfaceHighest : Theme.bg
        }
    }
}
