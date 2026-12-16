import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: worker
    visible: false
    readonly property string home: Quickshell.env("HOME")
    readonly property string python: home + "/.local/share/dynamic-you/pixiv-env/bin/python"
    readonly property string script: home + "/.config/quickshell/scripts/pixiv.py"
    property var pending: null
    property bool occupied: false
    signal message(var result)
    function submit(request) {
        pending = request
        if (occupied) {
            process.running = false
            return
        }
        launch()
    }
    function launch() {
        if (!pending || occupied) return
        process.command = ["bash", "-c",
            'if [[ ! -x "$1" ]]; then echo \'{"error":"Run ~/.config/quickshell/scripts/setup-pixiv.sh, then retry."}\'; exit 0; fi; exec "$1" "$2" "$3"',
            "pixiv", python, script, JSON.stringify(pending)]
        pending = null
        occupied = true
        process.running = true
    }
    Process {
        id: process
        stdout: SplitParser {
            onRead: line => {
                if (worker.pending || !line.trim()) return
                try {
                    worker.message(JSON.parse(line))
                } catch (e) {
                    console.warn("Pixiv worker response", e)
                }
            }
        }
        onExited: (code, status) => {
            worker.occupied = false
            if (worker.pending) Qt.callLater(worker.launch)
            else if (code !== 0) worker.message({error: "Worker unavailable. Check Pixiv setup."})
        }
    }
}
