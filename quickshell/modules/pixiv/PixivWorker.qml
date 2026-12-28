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
    property bool cancelling: false
    property bool answered: false
    property bool timedOut: false
    property string job: ""
    property int idleLimit: 30000
    signal message(var result)
    function cancel() {
        pending = null
        if (!occupied || cancelling) return
        cancelling = true
        deadline.interval = 1000
        deadline.restart()
        process.running = false
    }
    function submit(request) {
        if (occupied) cancel()
        pending = request
        launch()
    }
    function launch() {
        if (!pending || occupied) return
        process.command = ["bash", "-c",
            'if [[ ! -x "$1" ]]; then echo \'{"error":"Run ~/.config/quickshell/scripts/setup-pixiv.sh, then retry."}\'; exit 0; fi; exec "$1" "$2" "$3"',
            "pixiv", python, script, JSON.stringify(pending)]
        job = pending.action
        pending = null
        answered = false
        timedOut = false
        cancelling = false
        occupied = true
        deadline.interval = ["download", "apply"].includes(job) ? 90000 : idleLimit
        deadline.restart()
        process.running = true
    }
    function finish(error) {
        if (!occupied) return
        deadline.stop()
        if (!pending && !cancelling && error && !(job === "browse" && answered))
            message({error: error})
        occupied = false
        if (pending) Qt.callLater(launch)
    }
    // Per-response deadline. Browsing emits the page first, then each thumbnail.
    Timer {
        id: deadline
        onTriggered: {
            worker.timedOut = true
            if (process.running) process.signal(9)
            else worker.finish("Pixiv did not start. Try again.")
        }
    }
    Process {
        id: process
        stdout: SplitParser {
            onRead: line => {
                if (!worker.occupied || worker.cancelling || worker.timedOut || !line.trim()) return
                let data
                try {
                    data = JSON.parse(line)
                } catch (_) { return }
                if (!data || typeof data !== "object") return
                if (data.error || Array.isArray(data.works) || data.preview || data.status
                        || data.saved !== undefined || (worker.job === "thumbs" && data.thumb !== undefined))
                    worker.answered = true
                deadline.restart()
                worker.message(data)
            }
        }
        onExited: (code, status) => {
            worker.finish(worker.timedOut ? "Pixiv timed out. Try again."
                : code !== 0 ? "Worker unavailable. Check Pixiv setup."
                : worker.answered ? "" : "Pixiv returned no result. Try again.")
        }
    }
}
