import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../"
import "matusnip" as Matus
import "matusctrl" as MatusCtrl

// Borderless solid Material 3 notification popup matching the Dynamic You notch surface
Rectangle {
    id: banner
    readonly property var notificationTone: Theme.toneFor("notifications")

    required property var notification
    required property bool active

    signal opened()
    signal dismissed()
    signal hoverChanged(bool hovered)

    readonly property string rawApp: (notification?.app && notification.app !== "") ? notification.app : "System"
    readonly property string rawTitle: notification?.summary ?? ""
    readonly property string message: notification?.body ?? ""
    readonly property bool isCritical: Boolean(notification?.critical)
    readonly property bool hasDistinctTitle: rawTitle !== "" && rawTitle.toLowerCase() !== rawApp.toLowerCase()
    readonly property string headline: hasDistinctTitle ? rawTitle : rawApp
    readonly property bool hasBody: message !== ""
    readonly property bool isHovered: bannerHover.hovered

    readonly property var actionButtons: {
        const list = notification?.actions ?? [];
        const out = [];
        for (let i = 0; i < list.length; ++i) {
            const a = list[i];
            if (a && a.identifier !== "default" && a.text) out.push(a);
            if (out.length >= 2) break;
        }
        return out;
    }

    readonly property color cardSurface: banner.isHovered
        ? Matus.Theming.surfaceContainerHigh
        : Matus.Theming.surfaceContainer
    readonly property color ink: Matus.Theming.surfaceOn
    readonly property color inkMuted: Matus.Theming.surfaceVariantOn
    readonly property color tint: isCritical ? Matus.Theming.error : banner.notificationTone.accent

    readonly property real preferredWidth: 400
    property real blend: active ? 1 : 0

    radius: 20
    color: cardSurface
    border.width: 1
    border.color: Qt.alpha(ink, 0.11)

    implicitHeight: layout.implicitHeight + 28
    height: implicitHeight
    opacity: Math.min(1, Math.max(0, blend))
    visible: opacity > 0.01
    enabled: active

    // Keep text and icons on the window surface; only the silhouette needs an effect.
    Rectangle {
        anchors.fill: parent
        z: -1
        visible: NotchConfig.shadowEnabled
        radius: banner.radius
        color: banner.cardSurface
        layer.enabled: visible
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: NotchConfig.shadowColor
            shadowOpacity: 0.42
            shadowBlur: 0.35
            shadowVerticalOffset: 4
        }
    }

    Behavior on height {
        NumberAnimation {
            duration: 210
            easing.type: Easing.OutCubic
        }
    }

    Behavior on blend {
        NumberAnimation {
            duration: banner.active ? 240 : 160
            easing.type: banner.active ? Easing.OutCubic : Easing.InCubic
        }
    }

    HoverHandler {
        id: bannerHover
        enabled: banner.active
        onHoveredChanged: banner.hoverChanged(hovered && banner.active)
    }

    Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }

    Controls.AbstractButton {
        anchors.fill: parent
        background: null
        Accessible.name: [banner.rawApp, banner.rawTitle].filter(Boolean).join(" · ")
        Accessible.description: banner.message
        onClicked: banner.opened()
    }

    ColumnLayout {
        id: layout
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            // Solid squircle app icon badge
            Rectangle {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                Layout.alignment: Qt.AlignTop
                radius: 12
                clip: true
                border.width: 0
                color: banner.isCritical ? Matus.Theming.errorContainer : banner.notificationTone.container

                IrisIcon {
                    anchors.centerIn: parent
                    symbolOverride: banner.rawApp.trim().toLowerCase() === "caffeine" ? "coffee" : ""
                    icon: (banner.notification?.icon && banner.notification.icon !== "")
                        ? banner.notification.icon
                        : (banner.notification?.desktopId || banner.rawApp.toLowerCase())
                    iconSize: 20
                    cornerRadius: 6
                    color: banner.isCritical ? Matus.Theming.errorContainerOn : banner.notificationTone.onContainer
                    fallbackSymbol: banner.isCritical ? "error_outline" : "notifications"
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    visible: banner.hasDistinctTitle || banner.isCritical
                    text: banner.hasDistinctTitle ? banner.rawApp : qsTr("Urgent")
                    textFormat: Text.PlainText
                    color: banner.isCritical ? banner.tint : banner.inkMuted
                    font.family: "Google Sans Flex"
                    font.pixelSize: 12
                    renderType: Text.NativeRendering
                    font.hintingPreference: Font.PreferVerticalHinting
                    elide: Text.ElideRight
                }

                // Primary Headline
                Text {
                    Layout.fillWidth: true
                    text: banner.headline
                    textFormat: Text.PlainText
                    color: banner.ink
                    font.family: "Google Sans Flex"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    renderType: Text.NativeRendering
                    font.hintingPreference: Font.PreferVerticalHinting
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                // Body Copy
                Text {
                    Layout.fillWidth: true
                    visible: banner.hasBody
                    text: banner.message
                    textFormat: Text.PlainText
                    color: banner.inkMuted
                    font.family: "Google Sans Flex"
                    font.pixelSize: 12
                    font.weight: Font.Normal
                    renderType: Text.NativeRendering
                    font.hintingPreference: Font.PreferVerticalHinting
                    wrapMode: Text.WordWrap
                    maximumLineCount: banner.isHovered ? 4 : 2
                    elide: Text.ElideRight
                }
            }

            // Solid top-right close button
            Rectangle {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                Layout.alignment: Qt.AlignTop
                radius: 9
                color: closeBtn.containsMouse ? Matus.Theming.surfaceContainerHighest : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text: "close"
                    color: closeBtn.containsMouse ? banner.ink : banner.inkMuted
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 15
                    font.variableAxes: ({ "FILL": 0, "opsz": 20, "wght": 500 })
                    renderType: Text.CurveRendering
                }

                MouseArea {
                    id: closeBtn
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: banner.dismissed()
                }
            }
        }

        // Full-width symmetric Expressive Action Row
        RowLayout {
            Layout.fillWidth: true
            visible: banner.actionButtons.length > 0
            spacing: 8

            Repeater {
                model: banner.actionButtons
                delegate: MatusCtrl.MatusExpressiveButton {
                    required property int index
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    buttonHeight: 32
                    fixedRounding: true
                    fixedRadius: 10
                    fontSize: 12
                    fontWeightAxis: 500
                    active: index === 0
                    inactiveColor: Matus.Theming.surfaceContainerHighest
                    text: modelData.text || ""
                    onClicked: {
                        if (modelData && typeof modelData.invoke === "function") modelData.invoke();
                        banner.dismissed();
                    }
                }
            }
        }
    }
}
