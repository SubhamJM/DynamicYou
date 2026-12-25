pragma ComponentBehavior: Bound

import "../ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Layouts
import qs
import ".."

LockCardFrame {
    id: card

    property var notifModel: null
    property var group: null
    property bool dndEnabled: false

    signal toggleDndRequested()
    signal dismissNotificationRequested(int index, var notifObj)
    signal clearNotificationsRequested()

    readonly property int notifCount: group ? group.indices.length : notifModel ? notifModel.count : 0

    function cleanText(raw): string {
        return String(raw || "")
            .replace(/<\/?(?:a|b|br|em|i|img|p|s|span|strong|u)(?:\s[^>]*?)?\s*\/?>/gi, " ")
            .replace(/&(?:amp|lt|gt|quot|apos);/g, token => ({
                "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": '"', "&apos;": "'"
            })[token] || token)
            .replace(/\s+/g, " ")
            .trim();
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12

        // Card Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: 12
                color: "transparent"

                Text {
                    anchors.centerIn: parent
                    text: card.dndEnabled ? "notifications_paused" : "notifications"
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 17
                    font.variableAxes: ({ "FILL": 1, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                    renderType: Text.CurveRendering
                    color: card.dndEnabled ? LockPalette.coral : LockPalette.lavender
                }
            }

            Text {
                text: card.group?.name ?? "Notifications"
                Layout.fillWidth: true
                elide: Text.ElideRight
                textFormat: Text.PlainText
                font.family: "Google Sans Flex"
                font.pixelSize: 17
                font.weight: Font.DemiBold
                color: LockPalette.ink
                renderType: Text.NativeRendering
            }

            Rectangle {
                visible: card.notifCount > 0
                Layout.preferredHeight: 22
                Layout.preferredWidth: cntText.implicitWidth + 14
                radius: 11
                color: LockPalette.lavenderBg

                Text {
                    id: cntText
                    anchors.centerIn: parent
                    text: card.notifCount
                    font.family: "Google Sans Flex"
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                    color: LockPalette.lavender
                    renderType: Text.NativeRendering
                }
            }



            // Matching DND icon button
            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: ButtonShape.radius(height, dndMa.containsPress, card.dndEnabled)
                Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                color: card.dndEnabled
                    ? LockPalette.coralBg
                    : (dndMa.containsMouse
                        ? (LockPalette.hover)
                        : (LockPalette.raised))
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text: card.dndEnabled ? "notifications_off" : "notifications_paused"
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 17
                    font.variableAxes: ({ "FILL": card.dndEnabled ? 1 : 0, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                    renderType: Text.CurveRendering
                    color: card.dndEnabled ? LockPalette.coral : LockPalette.inkMuted
                }

                MouseArea {
                    id: dndMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.toggleDndRequested()
                }
            }

            // Matching Clear icon button
            Rectangle {
                visible: !card.group && card.notifCount > 0
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: ButtonShape.radius(height, clrMa.containsPress, false)
                Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                color: clrMa.containsMouse
                    ? LockPalette.coralBg
                    : (LockPalette.raised)
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text: "delete_sweep"
                    font.family: Theme.fontFamilyIcon
                    font.pixelSize: 17
                    font.variableAxes: ({ "FILL": 0, "GRAD": Theme.fontIconGrad, "opsz": 20, "wght": 500 })
                    renderType: Text.CurveRendering
                    color: clrMa.containsMouse ? LockPalette.coral : LockPalette.inkMuted
                }

                MouseArea {
                    id: clrMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.clearNotificationsRequested()
                }
            }
        }

        // Scrollable Notifications List
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: notifList
                anchors.fill: parent
                visible: card.notifCount > 0
                clip: true
                spacing: 8
                boundsBehavior: Flickable.StopAtBounds
                model: card.group ? card.group.indices : card.notifModel

                delegate: Rectangle {
                    id: nItem
                    required property int index
                    readonly property int sourceIndex: card.group ? (card.group.indices[index] ?? -1) : index
                    readonly property var entry: sourceIndex >= 0 && sourceIndex < (card.notifModel?.count ?? 0)
                        ? card.notifModel.get(sourceIndex) : null
                    readonly property string summary: entry?.summary ?? ""
                    readonly property string body: entry?.body ?? ""
                    readonly property string appName: entry?.appName ?? ""
                    readonly property string appIcon: entry?.appIcon ?? ""
                    readonly property string desktopId: entry?.desktopId ?? ""
                    readonly property var notifObj: entry?.notifObj ?? null

                    readonly property color badgeColor: {
                        const opts = [LockPalette.sky, LockPalette.lavender, LockPalette.amber, LockPalette.coral];
                        return opts[Math.max(0, index) % opts.length];
                    }
                    readonly property color badgeBg: {
                        const opts = [LockPalette.skyBg, LockPalette.lavenderBg, LockPalette.amberBg, LockPalette.coralBg];
                        return opts[Math.max(0, index) % opts.length];
                    }

                    width: notifList.width
                    implicitHeight: itemRow.implicitHeight + 22
                    radius: 9
                    color: itemMa.containsMouse
                        ? (LockPalette.hover)
                        : (LockPalette.raised)
                    Behavior on color { ColorAnimation { duration: 120 } }

                    RowLayout {
                        id: itemRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: 2
                            radius: 11
                            color: nItem.badgeBg

                            IrisIcon {
                                isApp: true
                                anchors.centerIn: parent
                                icon: (nItem.appIcon && nItem.appIcon !== "")
                                    ? nItem.appIcon
                                    : ((nItem.desktopId && nItem.desktopId !== "") ? nItem.desktopId : (nItem.appName ? nItem.appName.toLowerCase() : "notifications"))
                                iconSize: 18
                                color: nItem.badgeColor
                                fallbackSymbol: IconResolver.resolve(nItem.appName).fallbackSymbol || "notifications"
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                Layout.fillWidth: true
                                text: card.cleanText(nItem.appName || "System")
                                font.family: "Google Sans Flex"
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: nItem.badgeColor
                                renderType: Text.NativeRendering
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                visible: text.length > 0 && text.toLowerCase() !== (nItem.appName || "").toLowerCase()
                                text: card.cleanText(nItem.summary)
                                font.family: "Google Sans Flex"
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: LockPalette.ink
                                renderType: Text.NativeRendering
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }

                            Text {
                                Layout.fillWidth: true
                                visible: text.length > 0
                                text: card.cleanText(nItem.body)
                                font.family: "Google Sans Flex"
                                font.pixelSize: 12
                                font.weight: Font.Normal
                                color: LockPalette.inkMuted
                                renderType: Text.NativeRendering
                                wrapMode: Text.Wrap
                                elide: Text.ElideRight
                                maximumLineCount: 2
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            Layout.alignment: Qt.AlignTop
                            radius: ButtonShape.radius(height, clsMa.containsPress, false)
                            Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                            color: clsMa.containsMouse ? LockPalette.coralBg : (LockPalette.surface)

                            Text {
                                anchors.centerIn: parent
                                text: "close"
                                font.family: Theme.fontFamilyIcon
                                font.pixelSize: 14
                                renderType: Text.CurveRendering
                                color: clsMa.containsMouse ? LockPalette.coral : LockPalette.inkMuted
                            }

                            MouseArea {
                                id: clsMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (nItem.entry) card.dismissNotificationRequested(nItem.sourceIndex, nItem.notifObj)
                            }
                        }
                    }

                    MouseArea {
                        id: itemMa
                        anchors.fill: parent
                        hoverEnabled: true
                        z: -1
                    }
                }
            }

            // Quiet Empty State
            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width - 24
                visible: card.notifCount === 0
                spacing: 8

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 48
                    Layout.preferredHeight: 48
                    radius: 24
                    color: card.dndEnabled ? LockPalette.coralBg : LockPalette.lavenderBg

                    Text {
                        anchors.centerIn: parent
                        text: card.dndEnabled ? "notifications_off" : "done_all"
                        font.family: Theme.fontFamilyIcon
                        font.pixelSize: 22
                        font.variableAxes: ({ "FILL": 0, "GRAD": Theme.fontIconGrad, "opsz": 24, "wght": 400 })
                        renderType: Text.CurveRendering
                        color: card.dndEnabled ? LockPalette.coral : LockPalette.lavender
                    }
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: card.dndEnabled ? "Do not disturb is on" : "All caught up"
                    font.family: "Google Sans Flex"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: LockPalette.ink
                    renderType: Text.NativeRendering
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: card.dndEnabled ? "Incoming alerts stay quiet" : "No unread notifications"
                    font.family: "Google Sans Flex"
                    font.pixelSize: 12
                    color: LockPalette.inkSubtle
                    renderType: Text.NativeRendering
                }
            }
        }
    }
}
