pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: translator

    readonly property string helper: Quickshell.shellPath("scripts/shell_translate.py")
    readonly property int maxLength: 12000
    readonly property var languages: [
        { code: "ar", name: "Arabic" }, { code: "bn", name: "Bengali" },
        { code: "zh-CN", name: "Chinese (Simplified)" }, { code: "zh-TW", name: "Chinese (Traditional)" },
        { code: "nl", name: "Dutch" }, { code: "en", name: "English" },
        { code: "fr", name: "French" }, { code: "de", name: "German" },
        { code: "hi", name: "Hindi" }, { code: "id", name: "Indonesian" },
        { code: "it", name: "Italian" }, { code: "ja", name: "Japanese" },
        { code: "kn", name: "Kannada" }, { code: "ko", name: "Korean" },
        { code: "ml", name: "Malayalam" }, { code: "mr", name: "Marathi" },
        { code: "fa", name: "Persian" }, { code: "pl", name: "Polish" },
        { code: "pt", name: "Portuguese" }, { code: "pa", name: "Punjabi" },
        { code: "ru", name: "Russian" }, { code: "es", name: "Spanish" },
        { code: "ta", name: "Tamil" }, { code: "te", name: "Telugu" },
        { code: "th", name: "Thai" }, { code: "tr", name: "Turkish" },
        { code: "uk", name: "Ukrainian" }, { code: "ur", name: "Urdu" },
        { code: "vi", name: "Vietnamese" }
    ]
    readonly property var sourceLanguages: [{ code: "auto", name: "Detect language" }].concat(languages)

    property string sourceLanguage: "auto"
    property string targetLanguage: "en"
    property string draft: ""
    property bool watching: false
    property bool panelOpen: false
    property bool locked: false
    property bool waitingForBaseline: false
    property string lastSelection: ""
    property string watchError: ""
    readonly property string targetName: languages.find(lang => lang.code === targetLanguage)?.name ?? ""

    readonly property alias manual: manualJob
    readonly property alias live: liveJob

    function startWatching(): bool {
        if (locked)
            return false;
        if (watching)
            return true;
        watchError = "";
        lastSelection = "";
        waitingForBaseline = true;
        watching = true;
        if (!selectionWatcher.stopping)
            selectionWatcher.running = true;
        return true;
    }

    function stopWatching() {
        watching = false;
        if (selectionWatcher.running) {
            selectionWatcher.stopping = true;
            selectionWatcher.running = false;
        }
        selectionDelay.stop();
        lastSelection = "";
        liveJob.cancel();
    }

    function receiveSelection(line: string) {
        if (!watching || locked)
            return;
        let event;
        try {
            event = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (waitingForBaseline) {
            // wl-paste sends the selection already held when it subscribes.
            waitingForBaseline = false;
            return;
        }
        if (panelOpen)
            return;
        const text = event.text ?? "";
        if (text && text === lastSelection)
            return;
        selectionDelay.stop();
        lastSelection = text;
        if (event.tooLong) {
            liveJob.cancel();
            liveJob.error = "Select up to 12,000 characters at a time.";
        } else if (text) {
            liveJob.cancel();
            selectionDelay.restart();
        }
    }

    function translateDraft() {
        if (!locked && draft.trim())
            manualJob.submit(draft.trim());
    }

    onLockedChanged: if (locked) {
        stopWatching();
        manualJob.cancel();
        draft = "";
    }

    onPanelOpenChanged: if (panelOpen) {
        selectionDelay.stop();
        lastSelection = "";
    }

    onTargetLanguageChanged: liveJob.cancel()
    onSourceLanguageChanged: liveJob.cancel()

    Timer {
        id: selectionDelay
        interval: 300
        onTriggered: if (translator.watching && !translator.panelOpen && translator.lastSelection)
            liveJob.submit(translator.lastSelection)
    }

    Process {
        id: selectionWatcher
        property bool stopping: false
        command: ["wl-paste", "--primary", "--no-newline", "--type", "text",
            "--watch", "python3", translator.helper, "selection"]
        stdout: SplitParser { onRead: line => translator.receiveSelection(line) }
        stderr: SplitParser {
            onRead: {
                if (translator.watching)
                    translator.watchError = "Could not watch highlighted text in this session.";
            }
        }
        onExited: {
            if (stopping) {
                stopping = false;
                if (translator.watching)
                    Qt.callLater(() => { if (translator.watching) selectionWatcher.running = true; });
                return;
            }
            if (translator.watching) {
                translator.stopWatching();
                translator.watchError = "Could not watch highlighted text. Check that wl-clipboard is installed.";
            }
        }
    }

    component TranslationJob: QtObject {
        id: job

        property string translated: ""
        property string error: ""
        property bool busy: false
        property int revision: 0
        property var pending: null
        property var current: null

        function clear() {
            ++revision;
            pending = null;
            busy = false;
            translated = "";
            error = "";
        }

        function cancel() {
            clear();
            process.running = false;
        }

        function submit(text: string) {
            clear();
            if (text.length > translator.maxLength) {
                error = "Enter up to 12,000 characters at a time.";
                return;
            }
            pending = { text: text, source: translator.sourceLanguage, target: translator.targetLanguage, revision: revision };
            busy = true;
            startNext();
        }

        function startNext() {
            if (!pending || current)
                return;
            current = pending;
            pending = null;
            process.command = ["python3", translator.helper, "translate", current.source, current.target];
            process.stdinEnabled = true;
            process.running = true;
        }

        function finish(payload: string) {
            if (!current || current.revision !== revision)
                return;
            try {
                const result = JSON.parse(payload);
                translated = result.text ?? "";
                error = result.error ?? "";
            } catch (e) {
                error = "Could not read the translation. Try again.";
            }
        }

        property Process process: Process {
            onStarted: {
                if (job.current?.revision === job.revision)
                    this.write(job.current.text);
                this.stdinEnabled = false;
            }
            stdout: StdioCollector { onStreamFinished: job.finish(this.text) }
            onExited: {
                if (job.current?.revision === job.revision) {
                    job.busy = false;
                    if (!job.translated && !job.error)
                        job.error = "Could not run the translation helper.";
                }
                job.current = null;
                Qt.callLater(job.startNext);
            }
        }
    }

    TranslationJob { id: manualJob }
    TranslationJob { id: liveJob }
}
