pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// Use the state directory so cache cleanup and shell upgrades leave the library alone.
FileView {
    id: store
    required property string fileName
    required property var validate
    property var rows: []
    property bool ready: false
    property string errorMessage: ""
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
        + "/dynamic-you/" + fileName + ".json"
    atomicWrites: true
    blockWrites: true
    printErrors: false
    onLoaded: {
        if (ready) return
        try {
            const data = JSON.parse(text())
            if (!Array.isArray(data) || !data.every(validate)) throw Error()
            rows = data
            ready = true
        } catch (_) {
            errorMessage = "Couldn’t read " + fileName + ". Original file kept."
        }
    }
    onLoadFailed: code => {
        if (code === FileViewError.FileNotFound) ready = true
        else errorMessage = "Can’t open " + fileName + "."
    }
    onSaveFailed: errorMessage = "Couldn’t save changes to " + fileName + "."
    function commit(next: var): bool {
        if (!ready) return false
        errorMessage = ""
        setText(JSON.stringify(next))
        if (errorMessage) return false
        rows = next
        return true
    }
}
