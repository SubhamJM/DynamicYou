import "../../modules" as Shared
import "../../modules/ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import "../.."
import "../../modules/matusnip" as Matus
import "../../modules/matusctrl" as MatusCtrl

ColumnLayout {
    id: notifModule
    readonly property var notificationTone: Theme.toneFor("notifications")

    spacing: 12
    Layout.fillWidth: true
    Layout.fillHeight: true
    focus: true

    Keys.onEscapePressed: event => {
        root.collapseToIdle();
        event.accepted = true;
    }

    property bool confirmClear: false

    Timer {
        id: confirmClearTimer
        interval: 2800
        onTriggered: notifModule.confirmClear = false
    }

    readonly property int calculatedCount: globalNotifModel.count
    readonly property color ink: Matus.Theming.surfaceOn
    readonly property color inkMuted: Matus.Theming.surfaceVariantOn
    readonly property color cardSurface: Matus.Theming.surfaceContainer
    readonly property color cardHover: Matus.Theming.surfaceContainerHigh

    function formatAge(ts): string {
        if (!ts || ts <= 0) return "Now";
        const diffSec = Math.max(0, Math.floor((Date.now() - ts) / 1000));
        if (diffSec < 60) return "Now";
        const m = Math.floor(diffSec / 60);
        if (m < 60) return m + "m ago";
        const h = Math.floor(m / 60);
        if (h < 24) return h + "h ago";
        return Math.floor(h / 24) + "d ago";
    }

    // 1. Header Bar
    RowLayout {
        Layout.fillWidth: true
        Layout.preferredHeight: 34
        spacing: 8

        Shared.IrisIconButton {
            width: 28
            height: 28
            buttonSize: 28
            buttonRadius: 14
            flat: true
            icon: "arrow_back"
            iconSize: 16
            iconColor: notifModule.ink
            onClicked: {
                const target = (root.previousExpandedMode && root.previousExpandedMode !== "notifications")
                    ? root.previousExpandedMode
                    : "utility";
                root.switchMode(target, true);
            }
        }

        Text {
            text: "Notifications"
            font.family: "Google Sans Flex"
            font.pixelSize: 16
            font.weight: Font.DemiBold
            color: notifModule.ink
            renderType: Text.NativeRendering
        }

        Rectangle {
            visible: globalNotifModel.count > 0
            Layout.preferredHeight: 22
            Layout.preferredWidth: Math.max(22, countText.implicitWidth + 14)
            radius: 11
            border.width: 0
            color: notifModule.notificationTone.container

            Text {
                id: countText
                anchors.centerIn: parent
                text: globalNotifModel.count
                font.family: "Google Sans Flex"
                font.pixelSize: 11
                font.weight: Font.Bold
                font.features: ({ "tnum": 1 })
                color: notifModule.notificationTone.onContainer
                renderType: Text.NativeRendering
            }
        }

        Item { Layout.fillWidth: true }

        MatusCtrl.MatusExpressiveButton {
            Layout.preferredHeight: 32
            buttonHeight: 32
            fixedRounding: true
            fixedRadius: 10
            horizontalPadding: 12
            fontSize: 12
            fontWeightAxis: 480
            iconSize: 14
            iconName: root.dndEnabled ? "notifications_off" : "notifications"
            text: root.dndEnabled ? "DND On" : "DND"
            active: root.dndEnabled
            onClicked: root.dndEnabled = !root.dndEnabled
        }

        MatusCtrl.MatusExpressiveButton {
            visible: globalNotifModel.count > 0
            Layout.preferredHeight: 32
            buttonHeight: 32
            fixedRounding: true
            fixedRadius: 10
            horizontalPadding: 12
            fontSize: 12
            fontWeightAxis: 480
            iconSize: 15
            iconName: notifModule.confirmClear ? "warning" : "delete_sweep"
            text: notifModule.confirmClear ? "Confirm" : "Clear"
            active: notifModule.confirmClear
            accentColor: Matus.Theming.error
            onAccentColor: "#101014"
            onClicked: {
                if (notifModule.confirmClear) {
                    notifModule.confirmClear = false;
                    confirmClearTimer.stop();
                    for (let i = 0; i < globalNotifModel.count; i++) {
                        const item = globalNotifModel.get(i);
                        if (item && item.notifObj) item.notifObj.dismiss();
                    }
                    globalNotifModel.clear();
                } else {
                    notifModule.confirmClear = true;
                    confirmClearTimer.restart();
                }
            }
        }
    }

    // 2. Solid Cards ListView with Smooth Transitions
    ListView {
        id: notifList
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 10
        bottomMargin: 8
        model: globalNotifModel
        boundsBehavior: Flickable.DragAndOvershootBounds
        maximumFlickVelocity: 3500
        flickDeceleration: 2200

        add: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 0.95; to: 1.0; duration: 210; easing.type: Easing.OutCubic }
            }
        }

        remove: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; to: 0; duration: 150; easing.type: Easing.InCubic }
                NumberAnimation { property: "scale"; to: 0.95; duration: 150; easing.type: Easing.InCubic }
            }
        }

        displaced: Transition {
            NumberAnimation { properties: "x,y"; duration: 200; easing.type: Easing.OutCubic }
        }

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            width: 4
            contentItem: Rectangle {
                radius: 2
                color: Qt.alpha(notifModule.ink, 0.24)
            }
        }

        // Solid Empty State Card
        Rectangle {
            anchors.fill: parent
            anchors.bottomMargin: 6
            visible: globalNotifModel.count === 0
            radius: 18
            border.width: 0
            color: notifModule.cardSurface

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 8

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 46
                    Layout.preferredHeight: 46
                    radius: 16
                    border.width: 0
                    color: Matus.Theming.surfaceContainer

                    Text {
                        anchors.centerIn: parent
                        text: root.dndEnabled ? "notifications_paused" : "done_all"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 22
                        renderType: Text.NativeRendering
                        color: root.dndEnabled ? notifModule.notificationTone.accent : notifModule.inkMuted
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.dndEnabled ? "Do not disturb is on" : "All caught up"
                    font.family: "Google Sans Flex"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: notifModule.ink
                    renderType: Text.NativeRendering
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.dndEnabled ? "Incoming notifications are silenced" : "No unread notifications"
                    font.family: "Google Sans Flex"
                    font.pixelSize: 12
                    color: notifModule.inkMuted
                    renderType: Text.NativeRendering
                }
            }
        }

        delegate: Rectangle {
            id: notifCard

            readonly property int cardIndex: index
            readonly property var entry: globalNotifModel.get(cardIndex)
            readonly property bool isCritical: Boolean(entry?.critical)
            readonly property color badgeTint: isCritical ? Matus.Theming.error : notifModule.notificationTone.accent
            readonly property string rawApp: appName ? appName : "System"
            readonly property bool hasDistinctTitle: summary !== "" && summary.toLowerCase() !== rawApp.toLowerCase()
            readonly property string headline: hasDistinctTitle ? summary : rawApp
            readonly property var actionList: {
                const raw = entry?.notifObj?.actions ?? [];
                const out = [];
                for (let i = 0; i < raw.length; ++i) {
                    const a = raw[i];
                    if (a && a.identifier !== "default" && a.text) out.push(a);
                    if (out.length >= 2) break;
                }
                return out;
            }

            width: ListView.view.width
            implicitHeight: cardContent.implicitHeight + 28
            radius: 18
            color: cardMouse.containsMouse ? notifModule.cardHover : notifModule.cardSurface
            border.width: 0
            clip: true

            Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }

            MouseArea {
                id: cardMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openNotification(globalNotifModel.get(notifCard.cardIndex))
            }

            ColumnLayout {
                id: cardContent
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        Layout.alignment: Qt.AlignTop
                        radius: 12
                        clip: true
                        border.width: 0
                        color: notifCard.isCritical ? Matus.Theming.errorContainer : notifModule.notificationTone.container

                        Shared.IrisIcon {
                            anchors.centerIn: parent
                            symbolOverride: {
                                const a = notifCard.rawApp.trim().toLowerCase();
                                const s = String(summary || "").toLowerCase();
                                const b = String(body || "").toLowerCase();
                                if (a === "caffeine") return (/\b(disabled|off)\b/.test(s) || /\bback on\b/.test(b)) ? "bedtime" : "coffee";
                                if (a === "do not disturb") return (/\b(off|disabled)\b/.test(s) || /\bresumed\b/.test(b)) ? "notifications_active" : "notifications_off";
                                return "";
                            }
                            icon: {
                                const candidate = (appIcon && appIcon !== "") ? appIcon : ((desktopId && desktopId !== "") ? desktopId : notifCard.rawApp.toLowerCase());
                                if (!candidate) return "";
                                if (candidate.startsWith("/") || candidate.startsWith("file://") || candidate.startsWith("data:"))
                                    return candidate;
                                let name = candidate.startsWith("image://icon/") ? candidate.slice("image://icon/".length).split("?")[0] : candidate;
                                try { name = decodeURIComponent(name); } catch (e) {}
                                const clean = name.toLowerCase().replace(/\s+/g, "-").replace(/\.desktop$/, "");
                                if (Quickshell.hasThemeIcon(name) || (clean !== "" && Quickshell.hasThemeIcon(clean)))
                                    return candidate;
                                return "";
                            }
                            iconSize: 18
                            color: notifCard.isCritical ? Matus.Theming.errorContainerOn : notifModule.notificationTone.onContainer
                            fallbackSymbol: Shared.IconResolver.resolve(appName).fallbackSymbol || "notifications"
                            cornerRadius: 5
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                visible: notifCard.hasDistinctTitle
                                text: notifCard.rawApp
                                font.family: "Google Sans Flex"
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: notifCard.isCritical ? notifCard.badgeTint : notifModule.inkMuted
                                elide: Text.ElideRight
                                Layout.maximumWidth: 180
                                renderType: Text.NativeRendering
                            }

                            Text {
                                visible: notifCard.hasDistinctTitle
                                text: "·"
                                font.family: "Google Sans Flex"
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: notifModule.inkMuted
                                renderType: Text.NativeRendering
                            }

                            Text {
                                text: notifModule.formatAge(entry?.timestamp)
                                font.family: "Google Sans Flex"
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: notifCard.isCritical ? notifCard.badgeTint : notifModule.inkMuted
                                renderType: Text.NativeRendering
                            }

                            Item { Layout.fillWidth: true }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: notifCard.headline
                            textFormat: Text.PlainText
                            font.family: "Google Sans Flex"
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: notifModule.ink
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            renderType: Text.NativeRendering
                        }

                        Text {
                            visible: body !== ""
                            Layout.fillWidth: true
                            text: body
                            textFormat: Text.PlainText
                            font.family: "Google Sans Flex"
                            font.pixelSize: 12
                            color: notifModule.inkMuted
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            maximumLineCount: cardMouse.containsMouse ? 5 : 2
                            elide: Text.ElideRight
                            renderType: Text.NativeRendering
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        Layout.alignment: Qt.AlignTop
                        radius: ButtonShape.radius(height, dmsMa.containsPress, false)
                        Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        color: dmsMa.containsMouse ? Matus.Theming.surfaceContainerHighest : "transparent"
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            anchors.centerIn: parent
                            text: "close"
                            color: dmsMa.containsMouse ? notifModule.ink : notifModule.inkMuted
                            font.family: Theme.fontFamilyIcon
                            font.pixelSize: 14
                            renderType: Text.NativeRendering
                        }

                        MouseArea {
                            id: dmsMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (notifObj) notifObj.dismiss();
                                globalNotifModel.remove(notifCard.cardIndex);
                            }
                        }
                    }
                }

                // Symmetric Full-Width Expressive Action Row
                RowLayout {
                    Layout.fillWidth: true
                    visible: notifCard.actionList.length > 0
                    spacing: 8

                    Repeater {
                        model: notifCard.actionList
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
                                if (notifObj) notifObj.dismiss();
                                globalNotifModel.remove(notifCard.cardIndex);
                            }
                        }
                    }
                }
            }
        }
    }
}
