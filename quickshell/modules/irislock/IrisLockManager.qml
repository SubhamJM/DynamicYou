pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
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
        lockContext.reset();
        recedeRelease.stop();
        root.receding = false;
        LockConfig.locked = true;
    }

    function openEditor(): void {
        rehearsal.previewActive = !rehearsal.previewActive;
    }

    function togglePreview(open: bool): void {
        rehearsal.previewActive = open;
    }

    // logind emits this pair for suspend from the menu, a sleep key, or a lid.
    // Keep the compositor lock mapped while withholding its visual contents.
    property bool preparingForSleep: false
    Process {
        id: sleepMonitor
        command: ["stdbuf", "-oL", "gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1",
            "--object-path", "/org/freedesktop/login1"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                const signal = line.match(/org\.freedesktop\.login1\.Manager\.PrepareForSleep \((true|false),\)/);
                if (signal) root.preparingForSleep = signal[1] === "true";
            }
        }
        onExited: {
            root.preparingForSleep = false;
            reconnect.restart();
        }
    }
    Timer {
        id: reconnect
        interval: 2000
        onTriggered: sleepMonitor.running = true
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
            color: root.preparingForSleep ? "black" : LockPalette.base

            Loader {
                id: surfaceLoader
                active: LockConfig.locked && !root.preparingForSleep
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
