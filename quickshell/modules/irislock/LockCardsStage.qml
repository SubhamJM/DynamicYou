pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs

Item {
    id: stage

    required property var context
    property bool previewMode: false
    property bool recordingActive: false
    property var notifModel: null
    property bool dndEnabled: false
    property bool keyboardOpen: false

    property date now: new Date()
    property string kbdLayout: ""
    property bool capsLock: false

    signal submitted()
    signal toggleDndRequested()
    signal dismissNotificationRequested(int index, var notifObj)
    signal clearNotificationsRequested()
    signal closePreviewRequested()

    function focusPassword(): void {
        authCard.focusPassword();
    }

    Timer {
        interval: 500
        repeat: true
        running: stage.visible
        triggeredOnStart: true
        onTriggered: stage.now = new Date()
    }

    Process {
        id: kbdProc
        running: stage.visible
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    const list = d.keyboards || [];
                    const kb = list.find(k => k.main) || list[0] || ({});
                    stage.kbdLayout = String(kb.active_keymap || "");
                    stage.capsLock = Boolean(kb.capsLock);
                } catch (_) {}
            }
        }
    }

    // Preview indicator pill (shown only when previewing outside real session lock)
    Rectangle {
        visible: stage.previewMode
        anchors.top: parent.top
        anchors.topMargin: 22
        anchors.horizontalCenter: parent.horizontalCenter
        width: prevRow.implicitWidth + 24
        height: 32
        radius: 16
        z: 20
        color: Qt.alpha(Theme.m3.surface_container_high ?? "#21242d", 0.92)
        border.width: 0

        RowLayout {
            id: prevRow
            anchors.centerIn: parent
            spacing: 8
            Text {
                text: "visibility"
                font.family: Theme.fontFamilyIcon
                font.pixelSize: 15
                renderType: Text.CurveRendering
                color: LockPalette.lavender
            }
            Text {
                text: "Lock Screen Preview · Esc to exit"
                font.family: "Google Sans Flex"
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Theme.m3.on_surface ?? "#ffffff"
                renderType: Text.QtRendering
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: stage.closePreviewRequested()
        }
    }

    // Responsive Caelestia 3-Column Bento Grid
    readonly property real naturalWidth: 1148
    readonly property real naturalHeight: rightCol.implicitHeight
    readonly property real fitScale: Math.min(1.0, (stage.width - 72) / naturalWidth, (stage.height - 72) / Math.max(1, naturalHeight))

    RowLayout {
        id: board
        anchors.centerIn: parent
        anchors.verticalCenterOffset: stage.keyboardOpen ? -104 : 0
        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        width: stage.naturalWidth
        height: Math.max(leftCol.implicitHeight, centerCol.implicitHeight, rightCol.implicitHeight)
        spacing: 14
        transform: Scale {
            origin.x: board.width / 2
            origin.y: board.height / 2
            xScale: Math.max(0.55, stage.fitScale)
            yScale: xScale
        }

        // LEFT COLUMN: Notifications Card + Now Playing Media Card
        ColumnLayout {
            id: leftCol
            Layout.preferredWidth: 356
            Layout.fillHeight: true
            spacing: 14

            LockNotifCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 240
                notifModel: stage.notifModel
                dndEnabled: stage.dndEnabled
                onToggleDndRequested: stage.toggleDndRequested()
                onDismissNotificationRequested: (index, notifObj) => stage.dismissNotificationRequested(index, notifObj)
                onClearNotificationsRequested: stage.clearNotificationsRequested()
            }

            LockMediaCard {
                Layout.fillWidth: true
            }
        }

        // CENTER COLUMN: Hero Stacked Clock Card + Auth Sign-In Card
        ColumnLayout {
            id: centerCol
            Layout.preferredWidth: 408
            Layout.fillHeight: true
            spacing: 14

            LockClockCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                now: stage.now
                recordingActive: stage.recordingActive
            }

            LockAuthCard {
                id: authCard
                Layout.fillWidth: true
                context: stage.context
                kbdLayout: stage.kbdLayout
                capsLock: stage.capsLock
                keyboardOpen: stage.keyboardOpen
                onCapsLockToggled: stage.capsLock = !stage.capsLock
                onSubmitted: stage.submitted()
                onToggleKeyboardRequested: {
                    stage.keyboardOpen = !stage.keyboardOpen;
                    stage.focusPassword();
                }
            }
        }

        // RIGHT COLUMN: Weather Card + System Fetch/Resources Card + Connectivity & Power Card
        ColumnLayout {
            id: rightCol
            Layout.preferredWidth: 356
            Layout.fillHeight: true
            spacing: 14

            LockWeatherCard {
                Layout.fillWidth: true
                now: stage.now
            }

            LockSystemCard {
                Layout.fillWidth: true
            }

            LockPowerCard {
                Layout.fillWidth: true
            }
        }
    }

    // Lazy On-Screen Keyboard Drawer (zero startup overhead when closed)
    Loader {
        id: oskLoader
        active: stage.keyboardOpen
        asynchronous: false
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        width: Math.min(540, parent.width - 48)
        z: 15
        sourceComponent: IrisLockKeyboard {
            onKeyClicked: key => authCard.appendKey(key)
            onBackspaceClicked: authCard.backspace()
            onEnterClicked: stage.submitted()
            onCloseRequested: {
                stage.keyboardOpen = false;
                stage.focusPassword();
            }
        }
    }
}
