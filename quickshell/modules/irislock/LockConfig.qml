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
    property string avatarPath: ""

    Process {
        id: avatarProc
        running: true
        command: ["sh", "-c", "for p in \"$HOME/.face\" \"$HOME/.face.icon\" \"/var/lib/AccountsService/icons/$USER\"; do [ -f \"$p\" ] && { echo \"$p\"; break; }; done"]
        stdout: StdioCollector {
            onStreamFinished: root.avatarPath = text.trim()
        }
    }
}
