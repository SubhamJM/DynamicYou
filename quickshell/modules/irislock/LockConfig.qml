pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool locked: false
    property bool editing: false
    property string selection: ""
    property string desktopWallpaper: ""
    property string avatarPath: ""

    readonly property string configDir: Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")
    readonly property string activeWallpaperTxtPath: configDir + "/active-theme/current-wallpaper.txt"

    function refreshEnvironment(): void {
        activeWallpaperFile.reload();
        if (root.desktopWallpaper === "" && !wallProc.running) wallProc.running = true;
        if (root.avatarPath === "" && !avatarProc.running) avatarProc.running = true;
    }

    Component.onCompleted: {
        activeWallpaperFile.reload();
        if (!wallProc.running) wallProc.running = true;
        if (!avatarProc.running) avatarProc.running = true;
    }

    FileView {
        id: activeWallpaperFile
        path: root.activeWallpaperTxtPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const p = text().trim();
            if (p.length > 0) root.desktopWallpaper = p;
        }
    }

    Process {
        id: wallProc
        running: false
        command: ["sh", "-c", "awww query 2>/dev/null | sed -n 's/.*image: //p' | head -n1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim();
                if (p.length > 0) root.desktopWallpaper = p;
            }
        }
    }

    Process {
        id: avatarProc
        running: false
        command: ["sh", "-c", "for p in \"$HOME/.face\" \"$HOME/.face.icon\" \"/var/lib/AccountsService/icons/$USER\"; do [ -f \"$p\" ] && { echo \"$p\"; break; }; done"]
        stdout: StdioCollector {
            onStreamFinished: root.avatarPath = text.trim()
        }
    }
}
