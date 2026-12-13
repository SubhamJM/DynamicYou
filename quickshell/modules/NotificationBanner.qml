pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../"
import "matusnip" as Matus

Rectangle {
    id: banner
    required property var notification
    required property bool active

    signal opened()
    signal dismissed()
    signal historyRequested()
    signal hoverChanged(bool hovered)

    required property bool integrated
    required property real availableWidth
    property bool expanded: false
    property real blend: active ? 1 : 0
    readonly property real detailWidth: Math.min(364, availableWidth)
    readonly property real preferredWidth: expanded ? detailWidth : Math.min(availableWidth, 320,
        Math.ceil(compactRow.implicitWidth) + 28)
    readonly property real preferredHeight: expanded ? contents.implicitHeight + 28 : 40
    readonly property int count: notification?.recent?.length ?? 1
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

    onNotificationChanged: if (active) replacement.restart()
    onActiveChanged: {
        if (!active) {
            expandDelay.stop()
            collapseDelay.stop()
            expanded = false
            hoverChanged(false)
        }
    }

    radius: expanded ? 22 : 20
    color: integrated ? "transparent" : surface
    clip: true
    opacity: blend
    visible: blend > 0.001
    enabled: active
    Behavior on blend { NumberAnimation { duration: banner.active ? 200 : 95; easing.type: Easing.OutCubic } }
    Behavior on width { enabled: !banner.integrated; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    Behavior on height { enabled: !banner.integrated; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    Timer {
        id: expandDelay
        interval: 145
        onTriggered: if (banner.active && bannerHover.hovered) banner.expanded = true
    }
    Timer {
        id: collapseDelay
        interval: 180
        onTriggered: if (!bannerHover.hovered) banner.expanded = false
    }
    HoverHandler {
        id: bannerHover
        blocking: false
        enabled: banner.active
        onHoveredChanged: {
            banner.hoverChanged(hovered && banner.active)
            if (hovered) {
                collapseDelay.stop()
                expandDelay.restart()
            } else {
                expandDelay.stop()
                collapseDelay.restart()
            }
        }
    }

    Controls.AbstractButton {
        anchors.fill: parent
        background: null
        Accessible.name: banner.rawApp + ", " + banner.rawTitle
        Accessible.description: banner.message
        onClicked: banner.opened()
    }

    RowLayout {
        id: compactRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        y: 0
        height: 40
        spacing: 7
        opacity: banner.expanded ? 0 : NotchConfig.revealBetween(banner.width / Math.max(1, banner.preferredWidth), 0.55, 0.98)
        Behavior on opacity { NumberAnimation { duration: 100 } }
        Item {
            implicitWidth: 20
            implicitHeight: 20
            IconImage {
                id: compactIcon
                anchors.fill: parent
                source: banner.appIconSource
                visible: status === Image.Ready
            }
            Text {
                anchors.centerIn: parent
                visible: compactIcon.status !== Image.Ready
                text: banner.isCritical ? "error" : "notifications"
                font.family: Theme.fontFamilyIcon
                font.pixelSize: 19
                color: banner.accent
            }
        }
        Text {
            id: compactApp
            Layout.maximumWidth: 106
            text: banner.rawApp
            color: banner.isCritical ? banner.accent : banner.ink
            font.family: Theme.fontFamilyBody
            font.pixelSize: 13
            font.weight: Font.DemiBold
            renderType: Text.NativeRendering
            textFormat: Text.PlainText
            elide: Text.ElideRight
        }
        Text {
            id: compactTitle
            visible: text.length > 0
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: banner.count > 1 ? banner.count + " notifications"
                : banner.rawTitle === banner.rawApp ? banner.message : banner.rawTitle
            color: banner.muted
            font.family: Theme.fontFamilyBody
            font.pixelSize: 12
            renderType: Text.NativeRendering
            textFormat: Text.PlainText
            elide: Text.ElideRight
        }
        Text {
            Layout.preferredWidth: 20
            horizontalAlignment: Text.AlignHCenter
            text: "expand_more"
            font.family: Theme.fontFamilyIcon
            font.pixelSize: 16
            color: banner.accent
        }
    }

    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 14
        width: Math.max(0, banner.detailWidth - 28)
        height: contents.implicitHeight
        enabled: banner.expanded
        visible: opacity > 0
        opacity: banner.expanded ? NotchConfig.revealBetween(banner.height / banner.preferredHeight, 0.32, 0.9) : 0
        Behavior on opacity { NumberAnimation { duration: 95; easing.type: Easing.OutCubic } }
        ColumnLayout {
            id: contents
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 0
            spacing: 10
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
                    text: banner.rawApp + (banner.count > 1 ? " · " + banner.count : "")
                    color: banner.isCritical ? banner.accent : banner.muted
                    font.pixelSize: 12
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
                    font.pixelSize: 11
                    color: banner.muted
                    font.features: ({"tnum": 1})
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
                    Layout.fillWidth: true
                    visible: banner.message !== ""
                    text: banner.message
                    color: banner.muted
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    maximumLineCount: 8
                    elide: Text.ElideRight
                }
                Text {
                    readonly property var earlier: banner.notification?.recent?.[1]
                    visible: !!earlier
                    Layout.fillWidth: true
                    text: !earlier ? "" : earlier.title === banner.rawTitle
                        ? earlier.message || earlier.title
                        : earlier.title + (earlier.message ? " · " + earlier.message : "")
                    textFormat: Text.PlainText
                    color: banner.muted
                    font.family: Theme.fontFamilyBody
                    font.pixelSize: 12
                    renderType: Text.NativeRendering
                    elide: Text.ElideRight
                }
            }

            RowLayout {
                Layout.fillWidth: true
                visible: banner.actionButtons.length > 0
                spacing: 6
                Repeater {
                    model: banner.actionButtons
                    NotificationActionButton {
                        required property var modelData
                        Accessible.name: modelData.text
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
                spacing: 6

                Repeater {
                    model: [
                        {id: "open", label: "Open"},
                        {id: "history", label: "History"},
                        {id: "dismiss", label: "Dismiss"}
                    ]
                    NotificationActionButton {
                        required property var modelData
                        active: modelData.id === "open"
                        text: modelData.label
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
