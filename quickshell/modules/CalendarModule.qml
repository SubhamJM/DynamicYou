import QtQuick
import QtQuick.Layouts
import qs
import "../"
import "calendar"
import "matusnip" as Matus

FocusScope {
    id: calRoot
    readonly property var tone: Theme.toneFor("time")
    Layout.fillWidth: true
    Layout.fillHeight: true
    focus: true

    readonly property real targetWidth: 740
    readonly property real targetHeight: tab === "calendar" ? (calendarPage.composerOpen ? 426 : 396) : 504

    property string tab: "calendar"
    property bool tabSwitching: false
    readonly property bool expanded: visible && (typeof root === "undefined" || root.activeMode === "calendar")

    readonly property var tabs: [
        { "key": "today", "label": I18n.tr("Today"), "icon": "wb_sunny" },
        { "key": "calendar", "label": I18n.tr("Calendar"), "icon": "calendar_month" },
        { "key": "timer", "label": I18n.tr("Timer"), "icon": "hourglass_top" },
        { "key": "stopwatch", "label": I18n.tr("Stopwatch"), "icon": "timer" },
        { "key": "world", "label": I18n.tr("World"), "icon": "public" }
    ]

    readonly property int tabIndex: {
        for (var i = 0; i < calRoot.tabs.length; i++) {
            if (calRoot.tabs[i].key === calRoot.tab) return i;
        }
        return 1;
    }

    function showTab(t) {
        if (t === calRoot.tab) return;
        calRoot.tabSwitching = true;
        tabSwitchTimer.restart();
        calRoot.tab = t;
    }

    function openTab(t) {
        showTab(t);
    }

    Timer {
        id: tabSwitchTimer
        interval: 320
        onTriggered: calRoot.tabSwitching = false
    }

    Keys.onEscapePressed: {
        if (typeof root !== "undefined") root.collapseToIdle();
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        anchors.topMargin: 12
        spacing: 12

        // Zenith + Matushell Top Bar: Back Circle + Borderless Sliding Pill Tabs
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            spacing: 10

            Matus.MatusIconButton {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                buttonSize: 32
                iconSize: 17
                iconName: "arrow_back"
                restShape: Matus.MaterialShape.Shape.Circle
                morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                engage: Matus.MatusIconButton.Engage.Leap
                bgColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
                hoverColor: Qt.alpha(calRoot.tone.accent, 0.22)
                iconColor: Theme.alpha(Theme.text, 0.85)
                hoverIconColor: Theme.text
                rippleColor: calRoot.tone.accent
                onClicked: {
                    if (typeof root !== "undefined") root.collapseToIdle();
                }
            }

            Rectangle {
                id: tabBar
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                radius: 13
                color: Theme.surfaceHigh

                readonly property real segW: (width - 6) / Math.max(1, calRoot.tabs.length)

                Rectangle {
                    id: tabIndicator
                    x: 3 + calRoot.tabIndex * tabBar.segW
                    y: 3
                    width: tabBar.segW
                    height: parent.height - 6
                    radius: 10
                    color: calRoot.tone.accent

                    Behavior on x {
                        Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial }
                    }
                }

                Row {
                    id: tabRow
                    anchors.fill: parent
                    anchors.margins: 3

                    Repeater {
                        model: calRoot.tabs

                        delegate: Item {
                            required property var modelData
                            required property int index
                            readonly property bool active: calRoot.tab === modelData.key

                            width: tabBar.segW
                            height: tabBar.height - 6

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 2
                                radius: 8
                                color: Qt.alpha(calRoot.tone.accent, !active && tabM.containsMouse ? 0.12 : 0)
                                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                            }

                            Matus.MatusRipple {
                                id: tabRipple
                                anchors.fill: parent
                                cornerRadius: 10
                                rippleColor: active ? calRoot.tone.onAccent : calRoot.tone.accent
                            }

                            Row {
                                anchors.centerIn: parent
                                spacing: 6

                                CalIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.icon
                                    font.pixelSize: 16
                                    filled: active
                                    color: active ? calRoot.tone.onAccent : (tabM.containsMouse ? Theme.text : Theme.subtext)
                                    Behavior on color { ColorAnimation { duration: 110 } }
                                }

                                CalText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    font.pixelSize: 12
                                    weightAxis: active ? 480 : 420
                                    color: active ? calRoot.tone.onAccent : (tabM.containsMouse ? Theme.text : Theme.subtext)
                                    text: modelData.label
                                    Behavior on color { ColorAnimation { duration: 110 } }
                                }
                            }

                            MouseArea {
                                id: tabM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onPressed: mouse => tabRipple.triggerRipple(mouse.x, mouse.y)
                                onClicked: calRoot.showTab(modelData.key)
                            }
                        }
                    }
                }
            }
        }

        // Slideable Viewport
        Item {
            id: viewport
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            Item {
                id: pages
                x: -calRoot.tabIndex * viewport.width
                width: viewport.width * calRoot.tabs.length
                height: viewport.height

                Behavior on x {
                    enabled: calRoot.tabSwitching
                    NumberAnimation {
                        duration: 280
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Matus.MatusMotion.curveEmphasized
                    }
                }

                CalToday {
                    x: 0 * viewport.width
                    width: viewport.width
                    height: viewport.height
                    host: calRoot
                    visible: calRoot.tabIndex === 0 || calRoot.tabSwitching
                    onAddRequested: {
                        calRoot.showTab("calendar");
                        calendarPage.selectToday();
                        calendarPage.focusName();
                    }
                }

                CalCalendar {
                    id: calendarPage
                    x: 1 * viewport.width
                    width: viewport.width
                    height: viewport.height
                    host: calRoot
                    visible: calRoot.tabIndex === 1 || calRoot.tabSwitching
                }

                CalTimers {
                    x: 2 * viewport.width
                    width: viewport.width
                    height: viewport.height
                    host: calRoot
                    visible: calRoot.tabIndex === 2 || calRoot.tabSwitching
                }

                CalStopwatch {
                    x: 3 * viewport.width
                    width: viewport.width
                    height: viewport.height
                    host: calRoot
                    visible: calRoot.tabIndex === 3 || calRoot.tabSwitching
                }

                CalWorld {
                    x: 4 * viewport.width
                    width: viewport.width
                    height: viewport.height
                    host: calRoot
                    visible: calRoot.tabIndex === 4 || calRoot.tabSwitching
                }
            }
        }
    }

    Component.onCompleted: {
        if (calendarPage) calendarPage.startVisit();
    }
}
