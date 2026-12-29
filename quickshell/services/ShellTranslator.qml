pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: translator

    readonly property string helper: Quickshell.shellPath("scripts/shell_translate.py")
    readonly property int maxLength: 12000
    readonly property int maxCacheEntries: 64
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
    readonly property string targetName: languageName(targetLanguage)
    readonly property string detectedName: languageName(manualJob.detectedSource)

    // Simple in-memory LRU cache keyed by source + target + trimmed text
    property var _cacheOrder: []
    property var _cacheMap: ({})

    readonly property alias manual: manualJob
    readonly property alias live: liveJob

    function languageName(code: string): string {
        if (!code)
            return "";
        const found = languages.find(lang => lang.code === code || lang.code.toLowerCase() === code.toLowerCase());
        return found ? found.name : code.toUpperCase();
    }

    function canSwap(): bool {
        if (sourceLanguage !== "auto")
            return sourceLanguage !== targetLanguage;
        const det = manualJob.detectedSource;
        return !!det && det !== targetLanguage && languages.some(lang => lang.code === det);
    }

    function swapLanguages(): bool {
        if (!canSwap())
            return false;
        const nextTarget = sourceLanguage === "auto" ? manualJob.detectedSource : sourceLanguage;
        const prevTarget = targetLanguage;
        const prevTranslated = manualJob.translated;
        sourceLanguage = prevTarget;
        targetLanguage = nextTarget;
        if (prevTranslated && prevTranslated.trim()) {
            draft = prevTranslated;
            manualJob.clear();
            translateDraft();
        } else {
            manualJob.clear();
        }
        return true;
    }

    function _cacheKey(source: string, target: string, text: string): string {
        return source + "\u0000" + target + "\u0000" + text;
    }

    function _cacheGet(source: string, target: string, text: string): var {
        const key = _cacheKey(source, target, text);
        const entry = _cacheMap[key];
        if (!entry)
            return null;
        const nextOrder = _cacheOrder.filter(k => k !== key);
        nextOrder.push(key);
        _cacheOrder = nextOrder;
        return entry;
    }

    function _cachePut(source: string, target: string, text: string, translated: string, detectedSource: string): void {
        if (!translated)
            return;
        const key = _cacheKey(source, target, text);
        const nextMap = Object.assign({}, _cacheMap);
        const nextOrder = _cacheOrder.filter(k => k !== key);
        nextMap[key] = { text: translated, detectedSource: detectedSource || "" };
        nextOrder.push(key);
        while (nextOrder.length > maxCacheEntries) {
            const oldest = nextOrder.shift();
            delete nextMap[oldest];
        }
        _cacheMap = nextMap;
        _cacheOrder = nextOrder;
    }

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

    function clearManual() {
        draft = "";
        manualJob.cancel();
    }

    function translateDraft() {
        if (!locked && draft.trim())
            manualJob.submit(draft.trim());
    }

    onLockedChanged: if (locked) {
        stopWatching();
        manualJob.cancel();
        draft = "";
        _cacheMap = ({});
        _cacheOrder = [];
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
        property string detectedSource: ""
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
            detectedSource = "";
            error = "";
        }

        function cancel() {
            clear();
            process.running = false;
        }

        function submit(text: string) {
            clear();
            const trimmed = text.trim();
            if (!trimmed)
                return;
            if (trimmed.length > translator.maxLength) {
                error = "Enter up to 12,000 characters at a time.";
                return;
            }
            const cached = translator._cacheGet(translator.sourceLanguage, translator.targetLanguage, trimmed);
            if (cached) {
                translated = cached.text;
                detectedSource = cached.detectedSource || "";
                return;
            }
            pending = { text: trimmed, source: translator.sourceLanguage, target: translator.targetLanguage, revision: revision };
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
                detectedSource = result.detectedSource ?? "";
                error = result.error ?? "";
                if (translated && !error)
                    translator._cachePut(current.source, current.target, current.text, translated, detectedSource);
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
