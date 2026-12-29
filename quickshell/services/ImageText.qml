pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: ocr

    readonly property string helper: Quickshell.shellPath("scripts/image_text.py")
    readonly property string lastCapturePath: {
        const rt = Quickshell.env("XDG_RUNTIME_DIR");
        return rt ? rt + "/dynamic-you-ocr-last.png" : "";
    }
    property var languages: []
    property string language: "eng"
    property string result: ""
    property string engine: ""
    property string error: ""
    property string phase: ""
    property bool locked: false
    property bool copied: false
    property bool hasLastCapture: false
    property bool showCard: false
    readonly property bool busy: phase !== ""
    readonly property bool regionActive: phase === "preparing" || phase === "selecting" || phase === "capture"

    function purgeLastCapture(): void {
        hasLastCapture = false;
        if (lastCapturePath !== "")
            Quickshell.execDetached(["rm", "-f", lastCapturePath]);
    }

    function loadLanguages(force = false): void {
        if ((force || !languages.length) && !languageProbe.running)
            languageProbe.running = true;
    }

    function selectRegion(): bool {
        if (busy || recognizer.running || locked || !languages.length)
            return false;
        error = "";
        copied = false;
        phase = "preparing";
        showPicker.restart();
        return true;
    }

    function captureRegion(x: int, y: int, width: int, height: int): void {
        if (phase !== "selecting" || locked || width < 1 || height < 1)
            return;
        phase = "capture";
        const geometry = x + "," + y + " " + width + "x" + height;
        recognizer.command = lastCapturePath !== ""
            ? ["python3", helper, "region", language, geometry, lastCapturePath]
            : ["python3", helper, "region", language, geometry];
        captureDelay.restart();
    }

    function cancelPicker(): void {
        if (phase === "selecting")
            phase = "";
    }

    function readClipboard(): void {
        if (busy || recognizer.running || locked || !languages.length)
            return;
        error = "";
        copied = false;
        phase = "clipboard";
        recognizer.command = lastCapturePath !== ""
            ? ["python3", helper, "clipboard", language, "", lastCapturePath]
            : ["python3", helper, "clipboard", language];
        recognizer.running = true;
    }

    function retryLast(): void {
        if (busy || recognizer.running || locked || !languages.length || !hasLastCapture || lastCapturePath === "")
            return;
        error = "";
        copied = false;
        phase = "retry";
        recognizer.command = ["python3", helper, "file", language, lastCapturePath];
        recognizer.running = true;
    }

    function clearResult(): void {
        showPicker.stop();
        captureDelay.stop();
        recognizer.running = false;
        clipboardWriter.running = false;
        phase = "";
        result = "";
        engine = "";
        error = "";
        copied = false;
        showCard = false;
        purgeLastCapture();
    }

    function copyResult(): void {
        if (!result || locked || clipboardWriter.running)
            return;
        copied = false;
        clipboardWriter.stdinEnabled = true;
        clipboardWriter.running = true;
    }

    function finish(response: var): void {
        if (!busy || locked)
            return;
        phase = "";
        error = response.error ?? "";
        if (response.saved !== undefined)
            hasLastCapture = !!response.saved;
        showCard = true;
        if (response.text) {
            result = response.text;
            engine = response.engine ?? "";
            copyResult();
        } else if (response.engine !== undefined) {
            engine = response.engine ?? "";
        }
    }

    Component.onDestruction: purgeLastCapture()

    onLockedChanged: if (locked) {
        phase = "";
        result = "";
        engine = "";
        copied = false;
        showCard = false;
        error = "";
        showPicker.stop();
        captureDelay.stop();
        recognizer.running = false;
        clipboardWriter.running = false;
        purgeLastCapture();
    }

    Timer {
        id: showPicker
        interval: 260
        onTriggered: ocr.phase = "selecting"
    }

    Timer {
        id: captureDelay
        interval: 120
        onTriggered: recognizer.running = true
    }

    Process {
        id: languageProbe
        command: ["python3", ocr.helper, "languages"]
        stdout: StdioCollector { id: languageOutput }
        onExited: {
            try {
                const response = JSON.parse(languageOutput.text);
                ocr.languages = response.languages ?? [];
                if (!ocr.languages.some(item => item.code === ocr.language))
                    ocr.language = ocr.languages[0]?.code ?? "";
                if (!ocr.languages.length)
                    ocr.error = response.error ?? "Install a Tesseract language pack to extract text.";
                else if (!ocr.result)
                    ocr.error = "";
            } catch (e) {
                ocr.error = "Could not load OCR languages.";
            }
        }
    }

    Process {
        id: recognizer
        stdout: StdioCollector { id: resultOutput }
        onExited: {
            if (!ocr.busy || ocr.locked)
                return;
            try {
                ocr.finish(JSON.parse(resultOutput.text));
            } catch (e) {
                ocr.finish({ error: "Could not run text recognition." });
            }
        }
    }

    Process {
        id: clipboardWriter
        command: ["wl-copy", "--type", "text/plain;charset=utf-8"]
        onStarted: {
            if (!ocr.locked)
                this.write(ocr.result);
            this.stdinEnabled = false;
        }
        onExited: code => {
            if (!ocr.locked) {
                ocr.copied = code === 0;
                if (!ocr.copied)
                    ocr.error = "Text was recognized, but copying failed.";
            }
        }
    }
}
