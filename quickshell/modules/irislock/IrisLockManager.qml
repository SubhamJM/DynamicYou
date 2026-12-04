pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    property bool recordingActive: false
    property var notifModel: null
    property bool dndEnabled: false
    property bool receding: false
    property int recedeDuration: 160

    signal toggleDndRequested()
    signal dismissNotificationRequested(int index, var notifObj)
    signal clearNotificationsRequested()

    function lock(): void {
        LockConfig.editing = false;
        rehearsal.previewActive = false;
        if (LockConfig.desktopWallpaper === "") LockConfig.refreshEnvironment();
        lockContext.reset();
        recedeRelease.stop();
        root.receding = false;
        LockConfig.locked = true;
    }

    function openEditor(): void {
        if (LockConfig.desktopWallpaper === "") LockConfig.refreshEnvironment();
        rehearsal.previewActive = !rehearsal.previewActive;
    }

    function togglePreview(open: bool): void {
        if (LockConfig.desktopWallpaper === "") LockConfig.refreshEnvironment();
        rehearsal.previewActive = open;
    }

    IrisLockContext {
        id: lockContext

        onUnlocked: {
            root.receding = true;
            recedeRelease.restart();
        }
    }

    Timer {
        id: recedeRelease
        interval: root.recedeDuration + 40
        repeat: false
        onTriggered: {
            LockConfig.locked = false;
            root.receding = false;
            lockContext.reset();
            Quickshell.execDetached(["bash", "-lc", "sleep 0.15; hyprctl dispatch dpms on >/dev/null 2>&1 || true"]);
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: LockConfig.locked

        WlSessionLockSurface {
            id: lockSurface
            color: LockPalette.base

            Loader {
                id: surfaceLoader
                active: LockConfig.locked
                asynchronous: false
                anchors.fill: parent
                sourceComponent: IrisLockSurface {
                    context: lockContext
                    screenName: lockSurface.screen?.name ?? ""
                    leaving: root.receding
                    recordingActive: root.recordingActive
                    notifModel: root.notifModel
                    dndEnabled: root.dndEnabled
                    onToggleDndRequested: root.toggleDndRequested()
                    onDismissNotificationRequested: (index, notifObj) => root.dismissNotificationRequested(index, notifObj)
                    onClearNotificationsRequested: root.clearNotificationsRequested()
                }

                onLoaded: {
                    if (item) {
                        root.recedeDuration = item.recedeDuration;
                        item.forceActiveFocus();
                    }
                }
            }
        }
    }

    IrisLockRehearsal {
        id: rehearsal
        recordingActive: root.recordingActive
        notifModel: root.notifModel
        dndEnabled: root.dndEnabled
        onToggleDndRequested: root.toggleDndRequested()
        onDismissNotificationRequested: (index, notifObj) => root.dismissNotificationRequested(index, notifObj)
        onClearNotificationsRequested: root.clearNotificationsRequested()
    }
}
