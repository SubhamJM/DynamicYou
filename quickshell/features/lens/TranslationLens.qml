pragma ComponentBehavior: Bound
import "../../components" as Ui
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import "../.."
import "../../modules/matusnip" as Matus

Item {
    id: lens
    required property Item viewport
    required property bool ready
    required property bool opened
    required property size captureSize
    property bool watching: false
    property string language: ""
    property string target: "en"
    property bool initialized: false
    property string output: ""
    property var lines: []
    property int highlight: -1
    property var pendingFrame: null
    property var matchedFrame: null
    property string error: ""
    property int picker: 0
    readonly property bool localOnly: target === ""
    readonly property var destinations: [{code: "", name: "Text only · local"}].concat(ShellTranslator.languages)
    readonly property var sources: ImageText.languages
    readonly property string sourceName: sources.find(it => it.code === language)?.name ?? "Select language"
    readonly property string targetName: localOnly ? "Text only" : ShellTranslator.languageName(target)
    readonly property bool canRead: sources.some(it => it.code === language)
    readonly property bool scanning: opened && watching && ready && !!viewport && canRead
    visible: opened
    implicitHeight: 260

    function stop(): void {
        watching = false
        picker = 0
        error = ""
        output = ""
        lines = []
        highlight = -1
        pendingFrame = null
        matchedFrame = null
        copied.stop()
    }
    function fail(message: string): void {
        watching = false
        error = message
    }
    function choose(which: int): void {
        watching = false
        picker = picker === which ? 0 : which
        if (picker === 1 && !sources.length) ImageText.loadLanguages(true)
        if (picker) {
            const code = picker === 1 ? language : target
            const list = picker === 1 ? sources : destinations
            choices.currentIndex = list.findIndex(it => it.code === code)
            if (choices.currentIndex >= 0) choices.positionViewAtIndex(choices.currentIndex, ListView.Contain)
        }
    }
    onOpenedChanged: {
        stop()
        if (opened) {
            if (!initialized) {
                language = ImageText.language
                target = ShellTranslator.targetLanguage
                initialized = true
            }
            ImageText.loadLanguages()
        }
    }
    Timer { id: copied; interval: 1400 }

    // Stop the worker explicitly on pause so it can unlink any pending frame.
    // Only one grab or request is in flight, including across rapid restarts.
    property int generation: 0
    function syncWorker(): void {
        if (scanning && !worker.running && !worker.stopping) {
            worker.stdinEnabled = true
            worker.command = ["python3", "-B", Quickshell.shellPath("scripts/live_lens.py"), language, target]
            worker.running = true
        }
    }
    onScanningChanged: {
        generation++
        pendingFrame = null
        sample.stop()
        if (!scanning && worker.running) {
            worker.stopping = true
            worker.running = false
        }
        if (scanning) Qt.callLater(syncWorker)
    }

    Process {
        id: worker
        property string framePath: ""
        property int intervalMs: 700
        property bool stopping: false
        onExited: {
            const stopped = stopping
            stopping = false
            framePath = ""
            intervalMs = 700
            if (!lens.scanning) return
            if (stopped) Qt.callLater(lens.syncWorker)
            else lens.fail("Lens stopped. Check the OCR installation and retry.")
        }
        stdout: SplitParser {
            onRead: line => {
                if (!lens.scanning || worker.stopping) return
                let msg
                try { msg = JSON.parse(line) }
                catch (_) { lens.fail("The lens returned an invalid result."); return }
                if (msg.error) { lens.fail(msg.error); return }
                if (msg.path) {
                    worker.framePath = msg.path
                    sample.interval = 100
                } else {
                    if (!msg.unchanged) {
                        lens.matchedFrame = lens.pendingFrame
                        const next = msg.lines ?? []
                        const changed = lens.output !== msg.text || next.length !== lens.lines.length
                        lens.output = msg.text ?? ""
                        if (JSON.stringify(lens.lines) !== JSON.stringify(next))
                            lens.lines = next
                        if (changed) {
                            lens.highlight = next.length ? 0 : -1
                            pairs.positionViewAtBeginning()
                            copied.stop()
                        }
                    }
                    lens.pendingFrame = null
                    worker.intervalMs = msg.unchanged ? Math.min(1800, worker.intervalMs + 200) : 700
                    sample.interval = worker.intervalMs
                }
                sample.restart()
            }
        }
    }
    Timer {
        id: sample
        onTriggered: {
            const view = lens.viewport
            const token = lens.generation
            if (!lens.scanning || !view || !worker.running || worker.stopping) return
            const size = lens.captureSize
            const scale = Math.min(2, 1600 / size.width, 960 / size.height)
            const pixels = Qt.size(Math.max(1, Math.round(size.width * scale)),
                                   Math.max(1, Math.round(size.height * scale)))
            const ok = view.grabToImage(result => {
                if (!lens.scanning || lens.generation !== token || !worker.running) return
                if (view !== lens.viewport) { sample.restart(); return }
                if (!result || !result.saveToFile(worker.framePath)) {
                    lens.fail("Could not read this crop. Try selecting it again.")
                    return
                }
                lens.pendingFrame = result
                worker.write("frame\n")
            }, pixels)
            if (!ok) sample.restart()
        }
    }

    component LensText: Text {
        textFormat: Text.PlainText
        font.family: Matus.Theming.fontFamily
        font.pixelSize: 13
        color: Theme.text
        verticalAlignment: Text.AlignVCenter
    }
    component LanguageButton: AbstractButton {
        id: choice
        required property int menu
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.minimumWidth: 0
        Layout.preferredHeight: 32
        hoverEnabled: true
        Accessible.name: (menu === 1 ? "Read " : "Translate to ") + text
        onClicked: lens.choose(menu)
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle {
            radius: 12
            color: lens.picker === choice.menu ? Theme.primaryContainer
                : choice.hovered ? Theme.glassHigh : Theme.glassLow
        }
        contentItem: RowLayout {
            spacing: 5
            LensText {
                Layout.leftMargin: 8
                text: choice.menu === 1 ? "From" : "To"
                font.pixelSize: 11
                color: lens.picker === choice.menu ? Theme.fgPrimaryContainer : Theme.subtext
            }
            LensText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                font.weight: Font.DemiBold
                text: choice.text
                elide: Text.ElideRight
                color: lens.picker === choice.menu ? Theme.fgPrimaryContainer : Theme.text
            }
            Matus.MatusIcon {
                Layout.rightMargin: 6
                text: lens.picker === choice.menu ? "expand_less" : "expand_more"
                font.pixelSize: 16
                color: lens.picker === choice.menu ? Theme.fgPrimaryContainer : Theme.subtext
            }
        }
    }

    RowLayout {
        id: languages
        width: parent.width
        height: 32
        spacing: 6
        LanguageButton { menu: 1; text: lens.sourceName }
        Matus.MatusIcon { text: "arrow_forward"; color: Theme.subtext; font.pixelSize: 16 }
        LanguageButton { menu: 2; text: lens.targetName }
    }
    ListView {
        id: choices
        visible: lens.picker !== 0
        anchors { top: languages.bottom; topMargin: 6; bottom: parent.bottom; left: parent.left; right: parent.right }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: lens.picker === 1 ? lens.sources : lens.destinations
        ScrollBar.vertical: ScrollBar {}
        delegate: AbstractButton {
            id: option
            required property var modelData
            width: choices.width
            height: 32
            hoverEnabled: true
            text: modelData.name
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            background: Rectangle {
                radius: 9
                color: option.highlightedOption ? Theme.primaryContainer : option.hovered ? Theme.glassHigh : "transparent"
            }
            readonly property bool highlightedOption: modelData.code === (lens.picker === 1 ? lens.language : lens.target)
            contentItem: LensText {
                leftPadding: 10
                text: option.text
                color: option.highlightedOption ? Theme.fgPrimaryContainer : Theme.text
            }
            onClicked: {
                if (lens.picker === 1) lens.language = modelData.code
                else lens.target = modelData.code
                lens.stop()
            }
        }
        LensText { anchors.centerIn: parent; visible: !choices.count; text: "No OCR packs found" }
    }

    // Only scroll to an explicit source selection. Incoming frames must not
    // move a reader back to the top when the recognized lines are unchanged.
    function revealLine(index: int): void {
        if (index < 0 || index >= lines.length) return
        highlight = index
        pairs.positionViewAtIndex(index, ListView.Contain)
    }

    ListView {
        id: pairs
        visible: !lens.picker && !lens.error && lens.lines.length > 0
        anchors { left: parent.left; right: parent.right; top: languages.bottom; bottom: actions.top; topMargin: 10; bottomMargin: 10 }
        clip: true
        model: lens.lines
        boundsBehavior: Flickable.StopAtBounds
        spacing: 4
        ScrollBar.vertical: ScrollBar { width: 4 }
        delegate: Rectangle {
            id: pair
            required property int index
            required property var modelData
            width: pairs.width - 6
            height: words.implicitHeight + 18
            radius: 13
            color: lens.highlight === index ? Qt.alpha(Theme.accent, 0.13) : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
            HoverHandler {
                onHoveredChanged: if (hovered) lens.highlight = pair.index
            }
            TapHandler { onTapped: lens.highlight = pair.index }
            Rectangle {
                x: 8; y: 10
                width: 24; height: 24; radius: 12
                color: lens.highlight === pair.index ? Theme.accent : Theme.glassHigh
                LensText {
                    anchors.centerIn: parent
                    text: pair.index + 1
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: lens.highlight === pair.index ? Theme.onAccent : Theme.subtext
                }
            }
            Column {
                id: words
                anchors { top: parent.top; topMargin: 9; left: parent.left; leftMargin: 42; right: parent.right; rightMargin: 10 }
                spacing: 4
                LensText {
                    width: parent.width
                    visible: !lens.localOnly
                    text: pair.modelData.source
                    wrapMode: Text.Wrap
                    color: Theme.subtext
                    lineHeight: 1.15
                    font.pixelSize: 15
                }
                LensText {
                    width: parent.width
                    text: pair.modelData.translation
                    wrapMode: Text.Wrap
                    lineHeight: 1.18
                    font.weight: Font.Medium
                    font.pixelSize: lens.width >= 510 ? 20 : 18
                }
            }
        }
    }

    LensText {
        visible: !lens.picker && !pairs.visible
        anchors { left: parent.left; right: parent.right; top: languages.bottom; bottom: actions.top; margins: 8 }
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        lineHeight: 1.2
        font.pixelSize: 14
        color: lens.error ? Theme.error : Theme.subtext
        text: lens.error || (!lens.canRead ? "Choose an installed OCR language."
            : lens.watching ? (lens.ready ? "Waiting for readable text…" : "Waiting for the source window…")
            : lens.localOnly ? "Read changing text on this device without sending it anywhere."
            : "Only recognized text goes to Google Translate. Images stay on this device.")
    }
    RowLayout {
        id: actions
        visible: !lens.picker
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 32
        spacing: 6
        Ui.MusicActionButton {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 1
            enabled: lens.canRead
            text: lens.watching ? "Pause" : lens.error ? "Retry" : lens.output ? "Resume" : lens.localOnly ? "Read" : "Translate"
            iconName: lens.watching ? "pause" : "play_arrow"
            active: !lens.watching
            onClicked: {
                lens.error = ""
                lens.watching = !lens.watching
            }
        }
        Ui.MusicActionButton {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 1
            enabled: !!lens.output && !lens.error
            text: copied.running ? "Copied" : lens.localOnly ? "Copy text" : "Copy translation"
            iconName: copied.running ? "check" : "content_copy"
            onClicked: {
                Quickshell.clipboardText = lens.output
                copied.restart()
            }
        }
    }
}
