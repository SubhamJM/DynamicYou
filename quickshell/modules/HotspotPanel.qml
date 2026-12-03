import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../"
import "matusnip" as Matus
import "matusctrl" as MatusCtrl

ColumnLayout {
    id: panel
    required property var hotspot
    spacing: 8

    readonly property color cardBg: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
    readonly property string networkName: nameField.text.trim()
    readonly property bool validPassword: /^[ -~]{8,63}$/.test(passwordField.text) || /^[0-9a-fA-F]{64}$/.test(passwordField.text)
    readonly property bool validCredentials: networkName !== "" && validPassword
    readonly property bool edited: networkName !== hotspot.ssid || passwordField.text !== hotspot.password
    readonly property bool editable: hotspot.ready && !hotspot.busy

    function credentials() {
        return { ssid: networkName, password: passwordField.text, compatible: compatibility.checked };
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: settings.implicitHeight + 16
        radius: 10
        color: panel.cardBg

        GridLayout {
            columns: 2
            id: settings
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 8
            anchors.bottomMargin: 8
            columnSpacing: 16
            rowSpacing: 4

            FieldLabel { text: "Network name" }
            SettingsField {
                id: nameField
                text: panel.hotspot.ssid
                placeholderText: "Hotspot name"
                Accessible.name: "Network name"
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.columnSpan: 2
                implicitHeight: 1
                color: Qt.alpha(Theme.text, 0.12)
            }

            FieldLabel { text: "Password" }
            RowLayout {
                Layout.fillWidth: true
                SettingsField {
                    id: passwordField
                    text: panel.hotspot.password
                    echoMode: reveal.checked ? TextInput.Normal : TextInput.Password
                    placeholderText: "8–63 characters"
                    Accessible.name: "Hotspot password"
                }

                ToolButton {
                    id: reveal
                    implicitWidth: 32
                    implicitHeight: 32
                    checkable: true
                    enabled: panel.editable
                    Accessible.name: checked ? "Hide password" : "Show password"
                    background: Rectangle {
                        radius: 6
                        color: reveal.hovered ? Qt.alpha(Theme.accent, 0.12) : "transparent"
                    }
                    contentItem: MaterialSymbol {
                        text: reveal.checked ? "visibility_off" : "visibility"
                        iconSize: 18
                        color: reveal.checked ? Theme.accent : Theme.subtext
                    }
                }
            }
        }
    }

    CheckBox {
        id: compatibility
        text: "Use 2.4 GHz for older devices"
        enabled: panel.editable && !panel.hotspot.active
        font.family: Theme.fontFamilyBody
        font.pixelSize: 12
        palette.windowText: Theme.text
        palette.text: Theme.text
        palette.highlight: Theme.accent
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        MaterialSymbol {
            iconSize: 16
            text: "wifi_tethering"
            color: panel.hotspot.active ? Theme.accent : Theme.subtext
        }
        FieldLabel {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: {
                if (panel.hotspot.busy) return "Updating…";
                if (!panel.hotspot.ready) return panel.hotspot.statusError ? "Unavailable" : "Checking…";
                if (!panel.hotspot.active) return "Off";
                const count = panel.hotspot.clients;
                return count === null ? "Sharing" : count + (count === 1 ? " device connected" : " devices connected");
            }
        }
        ActionButton {
            visible: panel.edited
            text: "Save"
            enabled: panel.editable && panel.validCredentials
            onClicked: panel.hotspot.request("set-config", panel.credentials())
        }
        ActionButton {
            text: panel.hotspot.active ? "Stop hotspot" : "Start hotspot"
            active: true
            enabled: panel.editable && (panel.hotspot.active || (panel.validCredentials && panel.hotspot.sharingAvailable))
            onClicked: {
                if (panel.hotspot.active) panel.hotspot.request("stop");
                else panel.hotspot.request("start", panel.credentials());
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

    component ActionButton: MatusCtrl.MatusExpressiveButton {
        buttonHeight: 32
        fixedRounding: true
        fixedRadius: 8
        fontSize: 12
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
        leftPadding: 0
        rightPadding: 10
        font.family: Theme.fontFamilyBody
        font.pixelSize: 13
        color: Theme.text
        placeholderTextColor: Theme.subtext
        selectionColor: Theme.accent
        selectedTextColor: Theme.fgPrimary
        onTextEdited: panel.hotspot.feedback = ""
        background: Rectangle {
            color: "transparent"
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                visible: parent.parent.activeFocus
                color: Theme.accent
            }
        }
    }
}
