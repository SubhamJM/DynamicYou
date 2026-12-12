pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../"
import "matusnip" as Matus
import "matusctrl" as MatusCtrl

Rectangle {
    id: banner
    required property var notification
    required property bool active

    signal opened()
    signal dismissed()
    signal historyRequested()
    signal hoverChanged(bool hovered)

    property bool expanded: false
    property real blend: active ? 1 : 0
    readonly property real preferredWidth: 360
    readonly property bool isHovered: bannerHover.hovered
    readonly property string rawApp: notification?.app || "System"
    readonly property string rawTitle: notification?.summary || rawApp
    readonly property string message: notification?.body || ""
    readonly property bool isCritical: Boolean(notification?.critical)
    readonly property string appIconSource: {
        let hint = String(notification?.icon || notification?.desktopId || rawApp);
        if (hint.startsWith("image://icon/"))
            hint = decodeURIComponent(hint.slice("image://icon/".length));
        if (hint.startsWith("/") || hint.startsWith("file://") || hint.startsWith("data:"))
            return hint.startsWith("/") ? "file://" + hint : hint;
        const name = hint.toLowerCase().replace(/\s+/g, "-").replace(/\.desktop$/, "");
        if (Quickshell.hasThemeIcon(name))
            return Quickshell.iconPath(name);
        return String(notification?.notifObj?.image || "");
    }
    readonly property color ink: Theme.text
    readonly property color muted: Theme.subtext
    readonly property color accent: isCritical ? Theme.error : Theme.accent
    readonly property color surface: Matus.Theming.surface
    readonly property var actionButtons: Array.from(notification?.actions || [])
        .filter(action => action && action.identifier !== "default" && action.text).slice(0, 2)

    onNotificationChanged: {
        expanded = false;
        if (active) replacement.restart();
    }

    radius: 22
    color: surface
    border.width: 1
    border.color: Qt.alpha(isCritical ? Theme.error : ink, isCritical ? 0.55 : 0.09)
    implicitHeight: contents.implicitHeight + 28
    height: implicitHeight
    opacity: blend
    visible: blend > 0.001
    enabled: active
    transformOrigin: Item.Top

    Rectangle {
        anchors.fill: parent
        radius: banner.radius
        color: banner.surface
        z: -1
        visible: NotchConfig.shadowEnabled
        layer.enabled: visible
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#000000"
            shadowOpacity: 0.35
            shadowBlur: 0.28
            shadowVerticalOffset: 4
        }
    }

    Behavior on blend {
        NumberAnimation {
            duration: banner.active ? 280 : 190
            easing.type: Easing.BezierSpline
            easing.bezierCurve: NotchConfig.curveFloating
        }
    }
    Behavior on height {
        NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
    }

    HoverHandler {
        id: bannerHover
        blocking: false
        enabled: banner.active
        onHoveredChanged: banner.hoverChanged(hovered && banner.active)
    }

    Controls.AbstractButton {
        anchors.fill: parent
        background: null
        Accessible.name: banner.rawApp + ", " + banner.rawTitle
        Accessible.description: banner.message
        onClicked: banner.opened()
    }

    Item {
        anchors.fill: parent
        anchors.margins: 14
        clip: true
        ColumnLayout {
            id: contents
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 0
            spacing: 9
            property real arrival: 1
            opacity: arrival

            NumberAnimation {
                id: replacement
                target: contents
                property: "arrival"
                from: 0
                to: 1
                duration: 180
                easing.type: Easing.OutCubic
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item {
                    Layout.preferredWidth: 20
                    Layout.preferredHeight: 20
                    IconImage {
                        id: appIcon
                        anchors.fill: parent
                        source: banner.appIconSource
                        visible: status === Image.Ready
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: appIcon.status !== Image.Ready
                        text: banner.rawApp.toLowerCase() === "caffeine" ? "coffee"
                            : banner.isCritical ? "error" : "notifications"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 20
                        color: banner.accent
                    }
                }

                Text {

                    font.family: Theme.fontFamily
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.hintingPreference: Font.PreferVerticalHinting
                    Layout.fillWidth: true
                    text: banner.rawApp
                    color: banner.isCritical ? banner.accent : banner.muted
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }

                Text {

                    font.family: Theme.fontFamily
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    font.hintingPreference: Font.PreferVerticalHinting
                    visible: Boolean(banner.notification?.timestamp)
                    text: Qt.formatTime(new Date(banner.notification?.timestamp || Date.now()), "hh:mm")
                    font.pixelSize: 10
                    color: banner.muted
                    font.features: ({"tnum": 1})
                }

                Repeater {
                    model: ["expand", "close"]
                    Rectangle {
                        id: headerButton
                        required property string modelData
                        visible: true
                        implicitWidth: 32
                        implicitHeight: 32
                        radius: 10
                        color: headerMouse.containsMouse ? Matus.Theming.surfaceContainerHigh : "transparent"
                        Accessible.role: Accessible.Button
                        Accessible.name: modelData === "close" ? "Dismiss notification"
                            : banner.expanded ? "Collapse notification" : "Expand notification and actions"
                        Text {
                            anchors.centerIn: parent
                            text: headerButton.modelData === "close" ? "close"
                                : banner.expanded ? "expand_less" : "expand_more"
                            font.family: Theme.fontFamilyIcon
                            font.pixelSize: 16
                            color: headerMouse.containsMouse ? banner.ink : banner.muted
                        }
                        MouseArea {
                            id: headerMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (headerButton.modelData === "close") banner.dismissed();
                                else banner.expanded = !banner.expanded;
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 4
                Text {
                color: banner.ink
                font.family: Theme.fontFamily
                textFormat: Text.PlainText
                renderType: Text.NativeRendering
                font.hintingPreference: Font.PreferVerticalHinting
                    Layout.fillWidth: true
                    text: banner.rawTitle
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                Text {

                font.family: Theme.fontFamily
                textFormat: Text.PlainText
                renderType: Text.NativeRendering
                font.hintingPreference: Font.PreferVerticalHinting
                    id: bodyText
                    Layout.fillWidth: true
                    visible: banner.message !== ""
                    text: banner.message
                    color: banner.muted
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    maximumLineCount: banner.expanded ? 8 : 2
                    elide: Text.ElideRight
                }
            }

            RowLayout {
                Layout.fillWidth: true
                visible: banner.expanded && banner.actionButtons.length > 0
                spacing: 6
                Repeater {
                    model: banner.actionButtons
                    MatusCtrl.MatusExpressiveButton {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        buttonHeight: 32
                        fixedRounding: true
                        fixedRadius: 10
                        fontSize: 12
                        fontWeightAxis: 500
                        active: index === 0
                        inactiveColor: Matus.Theming.surfaceContainerHigh
                        text: modelData.text
                        onClicked: {
                            modelData.invoke();
                            banner.dismissed();
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: banner.expanded
                spacing: 6

                Repeater {
                    model: [
                        {id: "open", label: "Open", icon: "open_in_new"},
                        {id: "history", label: "History", icon: "notifications"},
                        {id: "dismiss", label: "Dismiss", icon: "close"}
                    ]
                    MatusCtrl.MatusExpressiveButton {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        buttonHeight: 32
                        fixedRounding: true
                        fixedRadius: 10
                        horizontalPadding: 8
                        fontSize: 11
                        iconSize: 15
                        active: modelData.id === "open"
                        inactiveColor: Matus.Theming.surfaceContainerHigh
                        text: modelData.label
                        iconName: modelData.icon
                        Accessible.name: modelData.id === "open" ? "Open notification"
                            : modelData.id === "history" ? "Open notification history" : "Dismiss notification"
                        onClicked: {
                            if (modelData.id === "open") banner.opened();
                            else if (modelData.id === "history") banner.historyRequested();
                            else banner.dismissed();
                        }
                    }
                }
            }
        }
    }

}
