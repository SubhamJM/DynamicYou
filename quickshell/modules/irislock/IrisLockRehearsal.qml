pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    property bool previewActive: false
    property bool recordingActive: false
    property var notifModel: null
    property bool dndEnabled: false

    signal toggleDndRequested()
    signal dismissNotificationRequested(int index, var notifObj)
    signal clearNotificationsRequested()

    component RehearsalContext: QtObject {
        signal shouldReFocus()
        signal unlocked()
        signal failed()
        property string currentText: ""
        property bool unlockInProgress: false
        property bool showFailure: false
        property bool fingerprintsConfigured: false
        function clearText(): void {
            currentText = "";
            showFailure = false;
        }
        function tryUnlock(): void {
            if (currentText.length === 0) return;
            unlockInProgress = true;
            fakeAuthTimer.restart();
        }
        property Timer fakeAuthTimer: Timer {
            interval: 380
            onTriggered: {
                unlockInProgress = false;
                root.previewActive = false;
                currentText = "";
                showFailure = false;
                unlocked();
            }
        }
    }

    RehearsalContext { id: rehearsalContext }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: window
            required property ShellScreen modelData
            screen: modelData
            visible: root.previewActive
            color: LockPalette.base
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell:iris-lock-rehearsal"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            anchors { left: true; right: true; top: true; bottom: true }

            Shortcut {
                sequence: "Escape"
                onActivated: root.previewActive = false
            }

            Loader {
                id: surfaceLoader
                anchors.fill: parent
                active: window.visible
                sourceComponent: IrisLockSurface {
                    context: rehearsalContext
                    previewMode: true
                    screenName: window.modelData?.name ?? ""
                    recordingActive: root.recordingActive
                    notifModel: root.notifModel
                    dndEnabled: root.dndEnabled
                    onToggleDndRequested: root.toggleDndRequested()
                    onDismissNotificationRequested: (index, notifObj) => root.dismissNotificationRequested(index, notifObj)
                    onClearNotificationsRequested: root.clearNotificationsRequested()
                    onClosePreviewRequested: root.previewActive = false
                }
            }
        }
    }
}
