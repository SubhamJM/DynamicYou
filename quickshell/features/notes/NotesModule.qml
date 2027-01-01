pragma ComponentBehavior: Bound

import "../../components" as Ui
import "../../modules/ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../.."
import "../../modules/matusnip" as Matus
import "../../modules/matusctrl" as MatusCtrl

FocusScope {
    id: notes
    anchors.fill: parent
    focus: true

    readonly property var store: root.notepadStore
    property int activeTab: 0 // 0: Scratchpad, 1: Tasks
    property int viewMode: 0 // 0: Write, 1: Split, 2: Preview
    property bool isWideMode: false
    property bool isPinned: false
    property bool exportOpen: false
    property bool codeMenuOpen: false
    property bool confirmingClear: false
    property bool confirmingCloseFile: false
    property bool pendingEndFocus: true
    property bool switchingDoc: false
    property bool isDropTarget: false
    property string exportPath: "~/Documents/README.md"
    property string openedFilePath: ""
    property string openedFileName: ""
    property string openedFileText: ""
    property bool openedFileDirty: false
    property string diskText: ""
    function rememberDraft(): void {
        root.externalNoteDraft = openedFilePath && openedFileDirty
            ? { path: openedFilePath, name: openedFileName, text: openedFileText,
                original: diskText, cursor: editor.cursorPosition, mode: viewMode } : null
    }
    property var importQueue: []
    property string feedback: ""
    property bool actionFailed: false

    readonly property string openedFileDir: {
        if (openedFilePath === "") return "";
        const idx = openedFilePath.lastIndexOf("/");
        return idx > 0 ? openedFilePath.slice(0, idx) : "";
    }
    readonly property bool isMarkdownView: openedFilePath !== "" || viewMode === 1
    readonly property color panelColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHigh, Matus.Theming.surfaceContainer, 0.45)
    readonly property color rowColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

    // Live statistics
    readonly property int charCount: editor ? editor.length : 0
    readonly property int wordCount: {
        if (!editor || !editor.text) return 0;
        const t = editor.text.trim();
        return t.length === 0 ? 0 : t.split(/\s+/).length;
    }
    readonly property int imageCount: {
        if (!editor || !editor.text) return 0;
        const matches = editor.text.match(/!\[[^\]]*\]\([^)]+\)/g);
        return matches ? matches.length : 0;
    }

    component NLabel: Text {
        property int weightAxis: 430
        property bool tabular: false
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        font.weight: Font.Normal
        font.variableAxes: ({ "wght": Math.min(500, weightAxis) })
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.NativeRendering
        font.hintingPreference: Font.PreferNoHinting
        color: Theme.text
    }

    function showFeedback(message: string, failed: bool): void {
        feedback = message;
        actionFailed = failed;
        feedbackTimer.restart();
    }

    function scrollEditorToBottom(): void {
        if (!editorScroll || !editorScroll.contentItem) return;
        const flick = editorScroll.contentItem;
        flick.contentY = Math.max(0, flick.contentHeight - flick.height);
    }

    function focusScratchpadEnd(): void {
        if (activeTab !== 0 || viewMode === 2) return;
        editor.forceActiveFocus();
        editor.cursorPosition = editor.length;
        Qt.callLater(() => {
            if (openedFilePath !== "" || root.activeMode !== "notes") return;
            editor.cursorPosition = editor.length;
            scrollEditorToBottom();
        });
        endScrollTimer.restart();
    }

    function syncScratchpadToEditor(moveToEnd: bool): void {
        switchingDoc = true;
        editor.text = store.scratchpad;
        switchingDoc = false;
        if (moveToEnd && activeTab === 0 && viewMode !== 2) {
            pendingEndFocus = false;
            focusScratchpadEnd();
        }
    }

    function forceNotesFocus(): void {
        if (exportOpen) {
            exportField.forceActiveFocus();
        } else if (activeTab === 0) {
            if (viewMode === 2) return;
            if (pendingEndFocus && openedFilePath === "" && store.loaded) {
                pendingEndFocus = false;
                focusScratchpadEnd();
            } else {
                editor.forceActiveFocus();
            }
        } else {
            newTask.forceActiveFocus();
        }
    }

    function setViewMode(mode: int): void {
        viewMode = mode;
        if (mode === 1 && !isWideMode) isWideMode = true;
        if (mode !== 2 && activeTab === 0) Qt.callLater(() => editor.forceActiveFocus());
    }

    function showExport(): void {
        if (activeTab === 1) exportPath = "~/Documents/Tasks.md";
        else if (openedFilePath !== "") exportPath = openedFilePath;
        else if (exportPath === "~/Documents/Tasks.md") exportPath = "~/Documents/README.md";
        exportOpen = true;
        Qt.callLater(forceNotesFocus);
    }

    function closeExport(): void {
        exportOpen = false;
        forceNotesFocus();
    }

    function saveShortcut(): void {
        if (openedFilePath !== "" && activeTab === 0) {
            runAction("export-stdin", openedFilePath);
        } else {
            showExport();
        }
    }

    function close(): void {
        isPinned = false;
        root.collapseToIdle();
    }

    function submitTask(): void {
        if (store.addTask(newTask.text)) {
            newTask.clear();
            taskList.positionViewAtEnd();
        }
    }

    function runAction(action: string, path = "", customText = null): void {
        if (!store.loaded || transfer.running) return;
        const target = path.trim();
        if (action === "export-stdin") {
            if (target === "") return;
            exportPath = target;
        }
        feedback = "";
        actionFailed = false;
        transfer.action = action;
        transfer.savedExternalPath = (action === "export-stdin" && activeTab === 0 && target === openedFilePath) ? target : "";
        transfer.payload = {
            path: target,
            original: transfer.savedExternalPath ? diskText : null,
            text: customText !== null
                ? customText
                : (activeTab === 0 ? editor.text : store.textForTasks(action === "export-stdin"))
        };
        transfer.command = ["python3", store.script, action];
        transfer.running = true;
    }

    function copyCodeBlock(code: string): void {
        if (transfer.running) return;
        feedback = "";
        actionFailed = false;
        transfer.action = "copy-code";
        transfer.savedExternalPath = "";
        transfer.payload = { path: "", text: code };
        transfer.command = ["python3", store.script, "copy-stdin"];
        transfer.running = true;
    }

    function wrapSelection(before: string, after: string, placeholder: string): void {
        if (activeTab !== 0 || viewMode === 2 || !store.loaded) return;
        const start = editor.selectionStart;
        const end = editor.selectionEnd;
        const selected = editor.text.slice(start, end);
        const inner = selected.length > 0 ? selected : placeholder;
        editor.remove(start, end);
        editor.insert(start, before + inner + after);
        if (selected.length > 0) {
            editor.select(start + before.length, start + before.length + inner.length);
        } else {
            editor.select(start + before.length, start + before.length + placeholder.length);
        }
        editor.forceActiveFocus();
    }

    function toggleLinePrefix(prefix: string): void {
        if (activeTab !== 0 || viewMode === 2 || !store.loaded) return;
        const pos = editor.cursorPosition;
        const lineStart = editor.text.lastIndexOf("\n", Math.max(0, pos - 1)) + 1;
        const lineText = editor.text.slice(lineStart);
        if (lineText.startsWith(prefix)) {
            editor.remove(lineStart, lineStart + prefix.length);
            editor.cursorPosition = Math.max(lineStart, pos - prefix.length);
        } else {
            editor.insert(lineStart, prefix);
            editor.cursorPosition = pos + prefix.length;
        }
        editor.forceActiveFocus();
    }

    function insertCodeSnippet(): void {
        if (activeTab !== 0 || viewMode === 2 || !store.loaded) return;
        const selected = editor.text.slice(editor.selectionStart, editor.selectionEnd);
        if (selected.includes("\n")) {
            wrapSelection("\n```\n", "\n```\n", selected);
        } else {
            wrapSelection("`", "`", "code");
        }
    }

    function insertCodeBlock(lang: string): void {
        if (activeTab !== 0 || viewMode === 2 || !store.loaded) return;
        codeMenuOpen = false;
        const pos = editor.cursorPosition;
        const start = editor.selectionStart;
        const end = editor.selectionEnd;
        const selected = editor.text.slice(start, end);
        const before = editor.text.slice(0, start);
        const lead = before.length === 0 || before.endsWith("\n") ? "" : "\n";
        const body = selected.length > 0 ? selected : "";
        const snippet = lead + "```" + lang + "\n" + body + "\n```\n";
        editor.remove(start, end);
        editor.insert(start, snippet);
        editor.cursorPosition = start + lead.length + 3 + lang.length + 1 + body.length;
        editor.forceActiveFocus();
    }

    function handleEditorEnter(): bool {
        if (editor.selectionStart !== editor.selectionEnd) return false;
        const pos = editor.cursorPosition;
        const lineStart = editor.text.lastIndexOf("\n", Math.max(0, pos - 1)) + 1;
        const line = editor.text.slice(lineStart, pos);
        const taskM = /^(\s*[-*+]\s+\[)[ xX](\]\s+)(.*)$/.exec(line);
        if (taskM) {
            if (taskM[3].trim() === "") {
                editor.remove(lineStart, pos);
                return true;
            }
            editor.insert(pos, "\n" + taskM[1] + " " + taskM[2]);
            return true;
        }
        const bulletM = /^(\s*[-*+]\s+)(.*)$/.exec(line);
        if (bulletM) {
            if (bulletM[2].trim() === "") {
                editor.remove(lineStart, pos);
                return true;
            }
            editor.insert(pos, "\n" + bulletM[1]);
            return true;
        }
        const ordM = /^(\s*)(\d+)(\.\s+)(.*)$/.exec(line);
        if (ordM) {
            if (ordM[4].trim() === "") {
                editor.remove(lineStart, pos);
                return true;
            }
            editor.insert(pos, "\n" + ordM[1] + (Number(ordM[2]) + 1) + ordM[3]);
            return true;
        }
        return false;
    }

    function handleEditorTab(dedent: bool): void {
        const pos = editor.cursorPosition;
        const lineStart = editor.text.lastIndexOf("\n", Math.max(0, pos - 1)) + 1;
        if (!dedent) {
            editor.insert(lineStart, "  ");
            editor.cursorPosition = pos + 2;
        } else {
            const prefix = editor.text.slice(lineStart, lineStart + 2);
            const removeCount = prefix === "  " ? 2 : (prefix.startsWith(" ") || prefix.startsWith("\t") ? 1 : 0);
            if (removeCount > 0) {
                editor.remove(lineStart, lineStart + removeCount);
                editor.cursorPosition = Math.max(lineStart, pos - removeCount);
            }
        }
    }

    function insertImageMarkdown(name: string, url: string): void {
        if (activeTab !== 0 || !store.loaded) return;
        if (viewMode === 2) viewMode = 1;
        const pos = editor.cursorPosition;
        const before = editor.text.slice(0, pos);
        const after = editor.text.slice(pos);
        const lead = before.length === 0 ? "" : (before.endsWith("\n\n") ? "" : (before.endsWith("\n") ? "\n" : "\n\n"));
        const trail = after.length === 0 ? "\n" : (after.startsWith("\n\n") ? "" : (after.startsWith("\n") ? "\n" : "\n\n"));
        const label = (name || "image").replace(/[\[\]]/g, "");
        const snippet = lead + "![" + label + "](" + url + ")" + trail;
        editor.insert(pos, snippet);
        editor.cursorPosition = pos + snippet.length;
        editor.forceActiveFocus();
    }

    function toggleMarkdownTask(lineIndex: int): void {
        const lines = editor.text.split("\n");
        if (lineIndex < 0 || lineIndex >= lines.length) return;
        const match = /^(\s*[-*+]\s+\[)([ xX])(\]\s+.*)$/.exec(lines[lineIndex]);
        if (!match) return;
        lines[lineIndex] = match[1] + (match[2].toLowerCase() === "x" ? " " : "x") + match[3];
        const savedPos = editor.cursorPosition;
        editor.text = lines.join("\n");
        editor.cursorPosition = Math.min(savedPos, editor.length);
    }

    function requestPasteImage(fallbackTextPaste: bool): void {
        if (!store.loaded || mediaProc.running) {
            if (fallbackTextPaste) editor.paste();
            return;
        }
        mediaProc.action = "paste-image";
        mediaProc.fallbackTextPaste = fallbackTextPaste;
        mediaProc.payload = null;
        mediaProc.lastOutput = "";
        mediaProc.command = ["python3", store.script, "paste-image"];
        mediaProc.running = true;
    }

    function importImagePath(filePath: string): void {
        if (!store.loaded) return;
        if (mediaProc.running) {
            importQueue = [...importQueue, filePath];
            return;
        }
        mediaProc.action = "import-image-stdin";
        mediaProc.fallbackTextPaste = false;
        mediaProc.payload = { path: filePath };
        mediaProc.lastOutput = "";
        mediaProc.command = ["python3", store.script, "import-image-stdin"];
        mediaProc.running = true;
    }

    function openTextFile(filePath: string): void {
        if (openFileProc.running || transfer.running) return;
        if (openedFileDirty) {
            showFeedback("Save or close the current file before opening another.", true);
            return;
        }
        openFileProc.payload = { path: filePath };
        openFileProc.lastOutput = "";
        openFileProc.command = ["python3", store.script, "read-file-stdin"];
        openFileProc.running = true;
    }

    function closeOpenedFile(force: bool): void {
        if (openedFileDirty && !force) {
            confirmingCloseFile = true;
            confirmCloseFileTimer.restart();
            return;
        }
        confirmingCloseFile = false;
        confirmCloseFileTimer.stop();
        openedFilePath = "";
        openedFileName = "";
        openedFileText = "";
        diskText = "";
        openedFileDirty = false;
        root.externalNoteDraft = null;
        exportPath = "~/Documents/README.md";
        syncScratchpadToEditor(true);
        showFeedback("Returned to scratchpad", false);
    }

    Component.onCompleted: {
        pendingEndFocus = true;
        store.ensureLoaded();
        const draft = root.externalNoteDraft;
        if (draft) {
            switchingDoc = true;
            openedFilePath = draft.path;
            openedFileName = draft.name;
            openedFileText = draft.text;
            diskText = draft.original;
            openedFileDirty = true;
            exportPath = draft.path;
            editor.text = draft.text;
            editor.cursorPosition = Math.min(draft.cursor, editor.length);
            switchingDoc = false;
            pendingEndFocus = false;
            setViewMode(draft.mode);
        } else if (store.loaded && openedFilePath === "") {
            syncScratchpadToEditor(true);
        }
    }

    Connections {
        target: root
        function onActiveModeChanged(): void {
            if (root.activeMode === "notes") {
                notes.pendingEndFocus = true;
                notes.store.ensureLoaded();
                if (notes.store.loaded && notes.openedFilePath === "" && notes.activeTab === 0 && notes.viewMode !== 2) {
                    Qt.callLater(notes.forceNotesFocus);
                }
            } else {
                notes.rememberDraft();
                notes.store.flush();
                notes.exportOpen = false;
                notes.confirmingClear = false;
                notes.confirmingCloseFile = false;
                notes.isPinned = false;
            }
        }
    }

    Connections {
        target: notes.store
        function onLoadedChanged(): void {
            if (notes.store.loaded && notes.openedFilePath === "") {
                notes.syncScratchpadToEditor(notes.pendingEndFocus && root.activeMode === "notes");
            }
        }
    }

    onActiveTabChanged: {
        confirmingClear = false;
        confirmingCloseFile = false;
        feedback = "";
        Qt.callLater(forceNotesFocus);
    }

    Keys.onEscapePressed: event => {
        if (mdPreview && mdPreview.lightboxOpen) mdPreview.closeLightbox();
        else if (codeMenuOpen) codeMenuOpen = false;
        else if (mdPreview && mdPreview.outlineOpen) mdPreview.outlineOpen = false;
        else if (confirmingClear) confirmingClear = false;
        else if (confirmingCloseFile) confirmingCloseFile = false;
        else if (exportOpen) closeExport();
        else close();
        event.accepted = true;
    }

    Shortcut {
        sequence: "Ctrl+Shift+S"
        enabled: root.activeMode === "notes" && notes.store.loaded
        onActivated: notes.showExport()
    }

    Shortcut {
        sequence: "Ctrl+S"
        enabled: root.activeMode === "notes" && notes.store.loaded
        onActivated: notes.saveShortcut()
    }

    Shortcut {
        sequence: "Ctrl+O"
        enabled: root.activeMode === "notes" && notes.store.loaded
        onActivated: openFilePicker.open()
    }

    Shortcut {
        sequence: "Ctrl+E"
        enabled: root.activeMode === "notes" && notes.activeTab === 0
        onActivated: notes.setViewMode(notes.viewMode === 2 ? 0 : 2)
    }

    FileDialog {
        id: picker
        title: "Export " + (notes.activeTab === 0 ? (notes.openedFileName || "README") : "tasks")
        fileMode: FileDialog.SaveFile
        nameFilters: ["Markdown files (*.md)", "Text files (*.txt)", "All files (*)"]
        defaultSuffix: selectedNameFilter.index === 1 ? "txt" : "md"
        currentFolder: "file://" + encodeURI(notes.openedFileDir !== "" ? notes.openedFileDir : ((Quickshell.env("HOME") || "") + "/Documents"))
        onAccepted: {
            const url = selectedFile.toString();
            if (url.startsWith("file://")) notes.runAction("export-stdin", decodeURIComponent(url.slice(7)));
        }
    }

    FileDialog {
        id: openFilePicker
        title: "Open Markdown or text file"
        fileMode: FileDialog.OpenFile
        nameFilters: ["Markdown & text (*.md *.markdown *.txt)", "Markdown files (*.md *.markdown)", "All files (*)"]
        currentFolder: "file://" + encodeURI((Quickshell.env("HOME") || "") + "/Documents")
        onAccepted: {
            const url = selectedFile.toString();
            if (url.startsWith("file://")) notes.openTextFile(decodeURIComponent(url.slice(7)));
        }
    }

    FileDialog {
        id: imagePicker
        title: "Insert image"
        fileMode: FileDialog.OpenFile
        nameFilters: ["Images (*.png *.jpg *.jpeg *.webp *.gif *.svg *.bmp)", "All files (*)"]
        currentFolder: "file://" + encodeURI((Quickshell.env("HOME") || "") + "/Pictures")
        onAccepted: {
            const url = selectedFile.toString();
            if (url.startsWith("file://")) notes.importImagePath(decodeURIComponent(url.slice(7)));
        }
    }

    Process {
        id: transfer
        property string action: ""
        property string savedExternalPath: ""
        property string submittedText: ""
        property var payload: null
        stdinEnabled: true
        onStarted: {
            submittedText = savedExternalPath ? payload.text : "";
            write(JSON.stringify(payload) + "\n");
            payload = null;
        }
        onExited: code => {
            if (code === 0) {
                if (action === "copy-code") {
                    notes.showFeedback("Code copied", false);
                } else if (action === "copy-stdin") {
                    notes.showFeedback("Copied to clipboard", false);
                } else if (savedExternalPath !== "" && savedExternalPath === notes.openedFilePath) {
                    notes.diskText = submittedText;
                    notes.openedFileDirty = notes.openedFileText !== submittedText;
                    notes.rememberDraft();
                    notes.showFeedback(notes.openedFileDirty ? "Newer edits still unsaved" : "Saved " + notes.openedFileName, false);
                } else {
                    notes.showFeedback("Exported successfully", false);
                    notes.closeExport();
                }
            } else {
                notes.showFeedback(code === 3 ? "File changed on disk. Export a copy before reopening." : action.startsWith("copy-") ? "Couldn't copy to clipboard." : "Couldn't save to that path.", true);
            }
            savedExternalPath = "";
            submittedText = "";
        }
    }

    Process {
        id: mediaProc
        property string action: ""
        property bool fallbackTextPaste: false
        property var payload: null
        property string lastOutput: ""
        stdinEnabled: true
        stdout: StdioCollector {
            onStreamFinished: mediaProc.lastOutput = text
        }
        onStarted: {
            if (payload !== null) {
                write(JSON.stringify(payload) + "\n");
                payload = null;
            }
        }
        onExited: code => {
            Qt.callLater(() => {
                if (code === 0) {
                    try {
                        const info = JSON.parse(mediaProc.lastOutput.trim());
                        notes.insertImageMarkdown(info.name || "image", info.url || "");
                        notes.showFeedback("Image inserted", false);
                    } catch (_) {
                        notes.showFeedback("Couldn't read image result.", true);
                    }
                } else if (code === 2 && mediaProc.fallbackTextPaste) {
                    editor.paste();
                } else if (code === 2) {
                    notes.showFeedback("No image in clipboard.", true);
                } else {
                    notes.showFeedback("Couldn't insert image.", true);
                }
                if (notes.importQueue.length > 0) {
                    const next = notes.importQueue[0];
                    notes.importQueue = notes.importQueue.slice(1);
                    notes.importImagePath(next);
                }
            });
        }
    }

    Process {
        id: openFileProc
        property var payload: null
        property string lastOutput: ""
        stdinEnabled: true
        command: ["python3", notes.store.script, "read-file-stdin"]
        stdout: StdioCollector {
            onStreamFinished: openFileProc.lastOutput = text
        }
        onStarted: {
            write(JSON.stringify(payload) + "\n");
            payload = null;
        }
        onExited: code => {
            Qt.callLater(() => {
                if (code !== 0) {
                    notes.showFeedback("Couldn't open that file.", true);
                    return;
                }
                try {
                    if (notes.openedFileDirty) {
                        notes.showFeedback("Save the current edits first.", true);
                        return;
                    }
                    const info = JSON.parse(openFileProc.lastOutput);
                    notes.store.flush();
                    notes.switchingDoc = true;
                    notes.openedFilePath = info.path || "";
                    notes.openedFileName = info.name || "file.md";
                    notes.openedFileText = info.text || "";
                    notes.diskText = notes.openedFileText;
                    notes.openedFileDirty = false;
                    editor.text = notes.openedFileText;
                    notes.switchingDoc = false;
                    notes.exportPath = notes.openedFilePath;
                    notes.activeTab = 0;
                    const lower = notes.openedFileName.toLowerCase();
                    if (lower.endsWith(".md") || lower.endsWith(".markdown")) {
                        notes.setViewMode(1);
                    } else {
                        notes.setViewMode(0);
                    }
                    Qt.callLater(() => {
                        editor.cursorPosition = 0;
                        if (editorScroll.contentItem) editorScroll.contentItem.contentY = 0;
                        editor.forceActiveFocus();
                    });
                    notes.showFeedback("Opened " + notes.openedFileName, false);
                } catch (_) {
                    notes.switchingDoc = false;
                    notes.showFeedback("Couldn't parse file contents.", true);
                }
            });
        }
    }

    Timer {
        id: endScrollTimer
        interval: 45
        onTriggered: {
            if (notes.activeTab === 0 && notes.viewMode !== 2 && notes.openedFilePath === "") {
                notes.scrollEditorToBottom();
            }
        }
    }

    Timer {
        id: feedbackTimer
        interval: 3400
        onTriggered: notes.feedback = ""
    }

    Timer {
        id: confirmClearTimer
        interval: 3500
        onTriggered: notes.confirmingClear = false
    }

    Timer {
        id: confirmCloseFileTimer
        interval: 3500
        onTriggered: notes.confirmingCloseFile = false
    }

    component NoteAction: AbstractButton {
        id: actionButton
        required property string glyph
        property bool selected: false
        property bool danger: false
        readonly property color tint: danger ? Theme.error : Theme.accent
        Layout.preferredHeight: 32
        Layout.preferredWidth: 32
        padding: 0
        hoverEnabled: true
        Accessible.name: text
        ToolTip.visible: hovered && !down
        ToolTip.delay: 480
        ToolTip.text: text
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        opacity: enabled ? 1 : 0.36
        background: Rectangle {
            radius: ButtonShape.radius(height, actionButton.down, actionButton.selected)
            Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            color: actionButton.selected ? actionButton.tint
                : actionButton.hovered || actionButton.visualFocus ? Qt.alpha(actionButton.tint, 0.15) : "transparent"
            Behavior on color { ColorAnimation { duration: 125 } }
        }
        contentItem: Item {
            Ui.MaterialSymbol {
                anchors.centerIn: parent
                text: actionButton.glyph
                iconSize: 17
                color: actionButton.selected ? Theme.onAccent : actionButton.hovered ? actionButton.tint : Theme.text
                scale: actionButton.down ? 0.86 : 1
                Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
            }
        }
    }

    component MdToolBtn: AbstractButton {
        id: mdBtn
        property string glyph: ""
        property string label: ""
        property string tip: ""
        Layout.preferredHeight: 26
        Layout.preferredWidth: label !== "" && glyph === "" ? Math.max(26, labelText.implicitWidth + 10) : 26
        padding: 0
        hoverEnabled: true
        Accessible.name: tip
        ToolTip.visible: hovered && !down && tip !== ""
        ToolTip.delay: 420
        ToolTip.text: tip
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        opacity: enabled ? 1 : 0.36
        background: Rectangle {
            radius: 8
            color: mdBtn.down ? Qt.alpha(Theme.accent, 0.22)
                : mdBtn.hovered ? Qt.alpha(Theme.text, 0.10) : "transparent"
            Behavior on color { ColorAnimation { duration: 110 } }
        }
        contentItem: Item {
            Ui.MaterialSymbol {
                anchors.centerIn: parent
                visible: mdBtn.glyph !== ""
                text: mdBtn.glyph
                iconSize: 15
                color: mdBtn.hovered ? Theme.accent : Theme.subtext
            }
            Text {
                id: labelText
                anchors.centerIn: parent
                visible: mdBtn.glyph === ""
                text: mdBtn.label
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11
                font.weight: Font.Normal
                color: mdBtn.hovered ? Theme.accent : Theme.subtext
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        // The shell loader already provides a 12dp inset.
        anchors.margins: 2
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            NoteAction {
                glyph: "arrow_back"
                text: (typeof root !== "undefined" && root.canNavigateBack) ? "Back" : "Close notes"
                onClicked: {
                    if (typeof root !== "undefined" && root.canNavigateBack) {
                        notes.isPinned = false;
                        root.navigateBack();
                    } else {
                        notes.close();
                    }
                }
            }

            Rectangle {
                id: nav
                Layout.preferredWidth: 254
                Layout.preferredHeight: 38
                radius: 14
                color: notes.panelColor
                Rectangle {
                    x: 3 + notes.activeTab * width
                    y: 3
                    height: 32
                    width: (nav.width - 6) / 2
                    radius: 11
                    color: Theme.accent
                    Behavior on x { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                }
                Row {
                    anchors.fill: parent
                    anchors.margins: 3
                    Repeater {
                        model: ["Scratchpad", "Tasks"]
                        delegate: AbstractButton {
                            id: tab
                            required property int index
                            required property string modelData
                            readonly property bool current: notes.activeTab === index
                            readonly property color ink: current ? Theme.onAccent : hovered ? Theme.text : Theme.subtext
                            width: (nav.width - 6) / 2
                            height: 32
                            padding: 0
                            hoverEnabled: true
                            Accessible.name: modelData
                            Accessible.role: Accessible.PageTab
                            Accessible.selected: current
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            onClicked: {
                                notes.activeTab = index;
                                notes.forceNotesFocus();
                            }
                            background: Rectangle {
                                radius: 11
                                color: tab.hovered && !tab.current ? Qt.alpha(Theme.text, 0.05) : "transparent"
                            }
                            contentItem: Item {
                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Ui.MaterialSymbol {
                                        text: tab.index ? "checklist" : "sticky_note_2"
                                        iconSize: 16
                                        color: tab.ink
                                    }
                                    NLabel {
                                        text: tab.modelData
                                        font.pixelSize: 12
                                        weightAxis: 500
                                        color: tab.ink
                                    }
                                    NLabel {
                                        visible: tab.index === 1 && notes.store.tasks.count > 0
                                        text: notes.store.tasks.count
                                        tabular: true
                                        font.pixelSize: 11
                                        color: tab.ink
                                        opacity: 0.8
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                Layout.preferredWidth: tools.implicitWidth + 6
                Layout.preferredHeight: 38
                radius: 14
                color: notes.panelColor
                RowLayout {
                    id: tools
                    anchors.centerIn: parent
                    spacing: 2
                    NoteAction {
                        glyph: "file_open"
                        text: "Open Markdown / text file (Ctrl+O)"
                        enabled: notes.store.loaded && !openFileProc.running
                        onClicked: openFilePicker.open()
                    }
                    NoteAction {
                        glyph: "content_copy"
                        text: notes.activeTab ? "Copy tasks" : "Copy note"
                        enabled: notes.store.loaded && !transfer.running
                        onClicked: notes.runAction("copy-stdin")
                    }
                    NoteAction {
                        glyph: notes.openedFilePath !== "" && notes.activeTab === 0 ? "save" : "download"
                        text: notes.openedFilePath !== "" && notes.activeTab === 0
                            ? "Save " + notes.openedFileName + " (Ctrl+S)"
                            : "Export to file (Ctrl+S)"
                        selected: notes.exportOpen
                        enabled: notes.store.loaded && !transfer.running
                        onClicked: {
                            if (notes.openedFilePath !== "" && notes.activeTab === 0) notes.saveShortcut();
                            else notes.exportOpen ? notes.closeExport() : notes.showExport();
                        }
                    }
                    NoteAction {
                        visible: !notes.confirmingClear
                        glyph: "delete_outline"
                        text: notes.activeTab ? "Clear completed tasks" : (notes.openedFilePath !== "" ? "Clear file text" : "Clear scratchpad")
                        danger: true
                        enabled: notes.store.loaded && (notes.activeTab ? notes.store.completedCount > 0 : editor.length > 0)
                        onClicked: {
                            notes.confirmingClear = true;
                            confirmClearTimer.restart();
                        }
                    }
                    MatusCtrl.MatusExpressiveButton {
                        visible: notes.confirmingClear
                        Layout.preferredHeight: 32
                        buttonHeight: 32
                        fixedRounding: true
                        fixedRadius: 10
                        text: "Clear?"
                        accentColor: Theme.error
                        active: true
                        onClicked: {
                            if (notes.activeTab === 0) editor.clear();
                            else notes.store.clearCompleted();
                            notes.confirmingClear = false;
                            confirmClearTimer.stop();
                            notes.forceNotesFocus();
                        }
                    }
                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 15
                        Layout.leftMargin: 3
                        Layout.rightMargin: 3
                        color: Qt.alpha(Theme.text, 0.14)
                    }
                    NoteAction {
                        glyph: "push_pin"
                        text: notes.isPinned ? "Unpin notes" : "Keep notes open"
                        selected: notes.isPinned
                        onClicked: notes.isPinned = !notes.isPinned
                    }
                    NoteAction {
                        glyph: notes.isWideMode ? "close_fullscreen" : "open_in_full"
                        text: notes.isWideMode ? "Compact view" : "Wide view"
                        selected: notes.isWideMode
                        onClicked: notes.isWideMode = !notes.isWideMode
                    }
                }
            }
        }

        // Inline Export Bar
        Rectangle {
            id: exportCard
            visible: notes.exportOpen
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? 46 : 0
            radius: 16
            color: notes.panelColor
            clip: true

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: 8

                Ui.MaterialSymbol {
                    text: "drive_file_move"
                    iconSize: 17
                    color: Theme.accent
                }

                TextField {
                    id: exportField
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    text: notes.exportPath
                    placeholderText: "Export path (e.g. ~/Documents/README.md)"
                    selectByMouse: true
                    color: Theme.text
                    placeholderTextColor: Theme.alpha(Theme.text, 0.40)
                    font.family: "Google Sans Flex"
                    font.pixelSize: 12
                    background: Rectangle {
                        color: Qt.alpha(Theme.text, 0.06)
                        radius: 10
                    }
                    onAccepted: notes.runAction("export-stdin", text)
                }

                MatusCtrl.MatusExpressiveButton {
                    Layout.preferredHeight: 32
                    buttonHeight: 32
                    fixedRounding: true
                    fixedRadius: 15
                    horizontalPadding: 11
                    fontSize: 12
                    fontWeightAxis: 440
                    iconSize: 15
                    iconName: "folder_open"
                    text: "Browse"
                    onClicked: picker.open()
                }

                MatusCtrl.MatusExpressiveButton {
                    Layout.preferredHeight: 32
                    buttonHeight: 32
                    fixedRounding: true
                    fixedRadius: 15
                    horizontalPadding: 12
                    fontSize: 12
                    fontWeightAxis: 450
                    iconSize: 15
                    iconName: "save"
                    text: "Save"
                    active: true
                    enabled: !transfer.running && exportField.text.trim() !== ""
                    onClicked: notes.runAction("export-stdin", exportField.text)
                }

                Matus.MatusIconButton {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    buttonSize: 32
                    iconSize: 15
                    iconName: "close"
                    flat: true
                    iconColor: Theme.subtext
                    hoverIconColor: Theme.text
                    onClicked: notes.closeExport()
                }
            }
        }

        // Main Content Stack
        StackLayout {
            currentIndex: notes.activeTab
            Layout.fillWidth: true
            Layout.fillHeight: true

            // === TAB 0: SCRATCHPAD / MARKDOWN & README ===
            Rectangle {
                id: scratchCard
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 18
                color: notes.panelColor
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // Sub-toolbar: Markdown formatting + image tools | Write / Split / Preview
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38

                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Qt.alpha(Theme.text, 0.08)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 6

                            // Opened file pill chip
                            Rectangle {
                                visible: notes.openedFilePath !== ""
                                Layout.preferredHeight: 26
                                Layout.maximumWidth: notes.isWideMode ? 220 : 126
                                Layout.preferredWidth: Math.min(Layout.maximumWidth, fileChipRow.implicitWidth + 12)
                                radius: 9
                                color: notes.confirmingCloseFile
                                    ? Qt.alpha(Theme.error, 0.18)
                                    : Qt.alpha(Theme.accent, 0.14)

                                RowLayout {
                                    id: fileChipRow
                                    anchors.fill: parent
                                    anchors.leftMargin: 7
                                    anchors.rightMargin: 4
                                    spacing: 4

                                    Ui.MaterialSymbol {
                                        text: "description"
                                        iconSize: 13
                                        color: notes.confirmingCloseFile ? Theme.error : Theme.accent
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: notes.confirmingCloseFile ? "Discard?" : notes.openedFileName
                                        elide: Text.ElideMiddle
                                        font.family: "Google Sans Flex"
                                        font.pixelSize: 11
                                        font.weight: Font.Normal
                                        color: notes.confirmingCloseFile ? Theme.error : Theme.text
                                    }
                                    Rectangle {
                                        visible: notes.openedFileDirty && !notes.confirmingCloseFile
                                        Layout.preferredWidth: 5
                                        Layout.preferredHeight: 5
                                        radius: 2.5
                                        color: Theme.accent
                                    }
                                    AbstractButton {
                                        Layout.preferredWidth: 18
                                        Layout.preferredHeight: 18
                                        padding: 0
                                        hoverEnabled: true
                                        ToolTip.visible: hovered && !down
                                        ToolTip.delay: 400
                                        ToolTip.text: notes.confirmingCloseFile ? "Discard unsaved edits" : "Close file & return to scratchpad"
                                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                                        onClicked: notes.closeOpenedFile(notes.confirmingCloseFile)
                                        background: Rectangle {
                                            radius: 9
                                            color: parent.hovered ? Qt.alpha(Theme.text, 0.12) : "transparent"
                                        }
                                        contentItem: Ui.MaterialSymbol {
                                            text: "close"
                                            iconSize: 12
                                            color: notes.confirmingCloseFile ? Theme.error : Theme.subtext
                                        }
                                    }
                                }
                            }

                            // Formatting + image insertion actions (when editing is visible)
                            RowLayout {
                                visible: notes.viewMode !== 2
                                spacing: 2

                                MdToolBtn {
                                    label: "H"
                                    tip: "Heading"
                                    enabled: notes.store.loaded
                                    onClicked: notes.toggleLinePrefix("## ")
                                }
                                MdToolBtn {
                                    label: "B"
                                    tip: "Bold (Ctrl+B)"
                                    enabled: notes.store.loaded
                                    onClicked: notes.wrapSelection("**", "**", "bold")
                                }
                                MdToolBtn {
                                    label: "I"
                                    tip: "Italic (Ctrl+I)"
                                    enabled: notes.store.loaded
                                    onClicked: notes.wrapSelection("*", "*", "italic")
                                }
                                MdToolBtn {
                                    label: "</>"
                                    tip: "Inline code (wrap selection)"
                                    enabled: notes.store.loaded
                                    onClicked: notes.insertCodeSnippet()
                                }
                                MdToolBtn {
                                    glyph: "data_object"
                                    tip: "Insert syntax-highlighted code block"
                                    enabled: notes.store.loaded
                                    onClicked: notes.codeMenuOpen = !notes.codeMenuOpen
                                }
                                MdToolBtn {
                                    glyph: "check_box"
                                    tip: "Markdown checkbox"
                                    enabled: notes.store.loaded
                                    onClicked: notes.toggleLinePrefix("- [ ] ")
                                }

                                Rectangle {
                                    Layout.preferredWidth: 1
                                    Layout.preferredHeight: 14
                                    Layout.leftMargin: 3
                                    Layout.rightMargin: 3
                                    color: Qt.alpha(Theme.text, 0.12)
                                }

                                MdToolBtn {
                                    glyph: "add_photo_alternate"
                                    tip: "Insert image file"
                                    enabled: notes.store.loaded && !mediaProc.running
                                    onClicked: imagePicker.open()
                                }
                                MdToolBtn {
                                    glyph: "content_paste"
                                    tip: "Paste image from clipboard (Ctrl+V)"
                                    enabled: notes.store.loaded && !mediaProc.running
                                    onClicked: notes.requestPasteImage(false)
                                }
                            }

                            // Subtle label when in full Preview without an opened file
                            RowLayout {
                                visible: notes.viewMode === 2 && notes.openedFilePath === ""
                                spacing: 6
                                Ui.MaterialSymbol {
                                    text: "article"
                                    iconSize: 15
                                    color: Theme.accent
                                }
                                NLabel {
                                    text: "Markdown Preview"
                                    font.pixelSize: 12
                                    weightAxis: 500
                                    color: Theme.subtext
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Segmented Write | Split | Preview control
                            Rectangle {
                                id: modeSeg
                                Layout.preferredWidth: 174
                                Layout.preferredHeight: 26
                                radius: 9
                                color: Qt.alpha(Theme.text, 0.06)

                                Rectangle {
                                    x: 2 + notes.viewMode * width
                                    y: 2
                                    width: (modeSeg.width - 4) / 3
                                    height: 22
                                    radius: 7
                                    color: Theme.accent
                                    Behavior on x { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                                }

                                Row {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    Repeater {
                                        model: ["Write", "Split", "Preview"]
                                        delegate: AbstractButton {
                                            id: segBtn
                                            required property int index
                                            required property string modelData
                                            readonly property bool current: notes.viewMode === index
                                            width: (modeSeg.width - 4) / 3
                                            height: 22
                                            padding: 0
                                            hoverEnabled: true
                                            ToolTip.visible: hovered && !down && index === 2
                                            ToolTip.delay: 500
                                            ToolTip.text: "Toggle preview (Ctrl+E)"
                                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                                            onClicked: notes.setViewMode(segBtn.index)
                                            background: Rectangle {
                                                radius: 7
                                                color: segBtn.hovered && !segBtn.current ? Qt.alpha(Theme.text, 0.06) : "transparent"
                                            }
                                            contentItem: Text {
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
                                                text: segBtn.modelData
                                                font.family: "Google Sans Flex"
                                                font.pixelSize: 11
                                                font.weight: Font.Normal
                                                color: segBtn.current ? Theme.onAccent : (segBtn.hovered ? Theme.text : Theme.subtext)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Quick syntax-highlighted code block language picker strip
                    Rectangle {
                        visible: notes.codeMenuOpen && notes.viewMode !== 2
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        color: Qt.alpha(Theme.text, 0.035)

                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Qt.alpha(Theme.text, 0.08)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 4
                            Text {
                                text: "Block:"
                                font.family: "Google Sans Flex"
                                font.pixelSize: 10
                                color: Theme.subtext
                                Layout.rightMargin: 2
                            }
                            Flickable {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                contentWidth: langRow.implicitWidth
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                Row {
                                    id: langRow
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 4
                                    Repeater {
                                        model: ["rust", "python", "js", "ts", "qml", "bash", "c", "json", "toml", "sql", "diff"]
                                        delegate: AbstractButton {
                                            id: langChip
                                            required property string modelData
                                            height: 22
                                            width: langTxt.implicitWidth + 18
                                            padding: 0
                                            hoverEnabled: true
                                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                                            onClicked: notes.insertCodeBlock(langChip.modelData)
                                            background: Rectangle {
                                                radius: 6
                                                color: langChip.hovered ? Qt.alpha(Theme.accent, 0.20) : Qt.alpha(Theme.text, 0.06)
                                            }
                                            contentItem: Row {
                                                anchors.centerIn: parent
                                                spacing: 4
                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 6; height: 6; radius: 3
                                                    color: mdPreview.langDotColor(langChip.modelData)
                                                }
                                                Text {
                                                    id: langTxt
                                                    text: langChip.modelData
                                                    font.family: "JetBrainsMono Nerd Font"
                                                    font.pixelSize: 10
                                                    color: langChip.hovered ? Theme.accent : Theme.text
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            AbstractButton {
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                padding: 0
                                hoverEnabled: true
                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                onClicked: notes.codeMenuOpen = false
                                background: Rectangle {
                                    radius: 10
                                    color: parent.hovered ? Qt.alpha(Theme.text, 0.12) : "transparent"
                                }
                                contentItem: Ui.MaterialSymbol { anchors.centerIn: parent; text: "close"; iconSize: 12; color: Theme.subtext }
                            }
                        }
                    }

                    // Body: Write / Split / Preview
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0

                        // Editor Pane
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 1
                            visible: notes.viewMode !== 2

                            // Empty state overlay behind editor text
                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 8
                                visible: notes.store.loaded && editor.length === 0 && !editor.inputMethodComposing
                                Item {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.preferredWidth: 84
                                    Layout.preferredHeight: 82
                                    Rectangle {
                                        anchors.centerIn: parent
                                        anchors.horizontalCenterOffset: -6
                                        width: 48
                                        height: 57
                                        radius: 10
                                        rotation: -14
                                        color: Qt.alpha(Theme.accent, 0.27)
                                    }
                                    Rectangle {
                                        anchors.centerIn: parent
                                        anchors.horizontalCenterOffset: 4
                                        width: 48
                                        height: 57
                                        radius: 10
                                        rotation: 7
                                        color: Theme.accent
                                        Column {
                                            x: 10
                                            y: 13
                                            spacing: 6
                                            Repeater {
                                                model: [20, 28, 24, 12]
                                                delegate: Rectangle {
                                                    required property int modelData
                                                    width: modelData
                                                    height: 3
                                                    radius: 2
                                                    color: Qt.alpha(Theme.onAccent, 0.68)
                                                }
                                            }
                                        }
                                    }
                                    Matus.MaterialShape {
                                        anchors.bottom: parent.bottom
                                        anchors.right: parent.right
                                        implicitSize: 34
                                        shape: Matus.MaterialShape.Shape.Cookie9Sided
                                        color: Theme.primaryContainer
                                        Ui.MaterialSymbol {
                                            anchors.centerIn: parent
                                            text: "edit"
                                            iconSize: 16
                                            color: Theme.fgPrimaryContainer
                                        }
                                    }
                                }
                                NLabel {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: notes.openedFilePath !== "" ? "Empty file" : "Start typing a note"
                                    font.pixelSize: 16
                                    weightAxis: 500
                                }
                                NLabel {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "Supports Markdown, pasted images (Ctrl+V), and README files."
                                    font.pixelSize: 12
                                    color: Theme.subtext
                                }
                            }

                            ScrollView {
                                id: editorScroll
                                anchors.fill: parent
                                anchors.margins: 4
                                clip: true
                                contentWidth: availableWidth
                                ScrollBar.vertical: ScrollBar {
                                    policy: ScrollBar.AsNeeded
                                    width: 5
                                    contentItem: Rectangle {
                                        radius: 2.5
                                        color: Qt.alpha(Theme.text, 0.24)
                                    }
                                }

                                TextArea {
                                    id: editor
                                    width: editorScroll.availableWidth
                                    readOnly: !notes.store.loaded
                                    selectByMouse: true
                                    wrapMode: TextEdit.Wrap
                                    leftPadding: 12
                                    rightPadding: 12
                                    topPadding: 10
                                    bottomPadding: 14
                                    textFormat: TextEdit.PlainText
                                    placeholderText: notes.store.loaded ? "" : "Loading note…"
                                    placeholderTextColor: Theme.alpha(Theme.text, 0.36)
                                    font.family: notes.isMarkdownView ? "JetBrainsMono Nerd Font" : "Google Sans Flex"
                                    font.pixelSize: notes.isMarkdownView ? 13 : 14
                                    // Live color-only syntax highlighting renders underneath via editorHighlight
                                    // so selection, editing, and caret remain 100% native with zero glyph drift.
                                    readonly property bool highlight: editor.length <= 65536 && notes.viewMode !== 2
                                    color: highlight ? "transparent" : Theme.text
                                    selectionColor: Qt.alpha(Theme.accent, 0.30)
                                    selectedTextColor: editor.highlight ? "transparent" : Theme.text
                                    background: null
                                    renderType: Text.NativeRendering
                                    cursorDelegate: Rectangle {
                                        id: caret
                                        width: 1.5
                                        radius: 0.75
                                        color: Theme.accent
                                        visible: editor.activeFocus && !editor.readOnly
                                        Connections {
                                            target: editor
                                            function onCursorPositionChanged() {
                                                caretBlink.restart();
                                            }
                                        }
                                        SequentialAnimation on opacity {
                                            id: caretBlink
                                            running: editor.activeFocus && !editor.readOnly
                                            loops: Animation.Infinite
                                            NumberAnimation { from: 1; to: 1; duration: 520 }
                                            NumberAnimation { from: 0; to: 0; duration: 520 }
                                        }
                                    }

                                    Text {
                                        id: editorHighlight
                                        z: -1
                                        x: editor.leftPadding
                                        y: editor.topPadding
                                        width: Math.max(0, editor.width - editor.leftPadding - editor.rightPadding)
                                        wrapMode: Text.Wrap
                                        textFormat: Text.StyledText
                                        text: editor.highlight ? mdPreview.highlightMarkdownSource(editor.text) : ""
                                        font.family: editor.font.family
                                        font.pixelSize: editor.font.pixelSize
                                        font.weight: editor.font.weight
                                        font.features: editor.font.features
                                        font.hintingPreference: editor.font.hintingPreference
                                        renderType: editor.renderType
                                        color: Theme.text
                                    }

                                    onTextChanged: {
                                        if (notes.switchingDoc) return;
                                        if (notes.openedFilePath !== "") {
                                            notes.openedFileText = text;
                                            notes.openedFileDirty = text !== notes.diskText;
                                            notes.rememberDraft();
                                        } else {
                                            notes.store.edit(text);
                                        }
                                    }

                                    Keys.onPressed: event => {
                                        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                                            && !(event.modifiers & Qt.ControlModifier)
                                            && !(event.modifiers & Qt.ShiftModifier)) {
                                            if (notes.handleEditorEnter()) {
                                                event.accepted = true;
                                                return;
                                            }
                                        }
                                        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                                            event.accepted = true;
                                            notes.handleEditorTab(event.key === Qt.Key_Backtab || !!(event.modifiers & Qt.ShiftModifier));
                                            return;
                                        }
                                        const ctrlOnly = (event.modifiers & Qt.ControlModifier)
                                            && !(event.modifiers & Qt.ShiftModifier)
                                            && !(event.modifiers & Qt.AltModifier);
                                        if (!ctrlOnly) return;
                                        if (event.key === Qt.Key_V) {
                                            event.accepted = true;
                                            notes.requestPasteImage(true);
                                        } else if (event.key === Qt.Key_B) {
                                            event.accepted = true;
                                            notes.wrapSelection("**", "**", "bold");
                                        } else if (event.key === Qt.Key_I) {
                                            event.accepted = true;
                                            notes.wrapSelection("*", "*", "italic");
                                        }
                                    }
                                }
                            }
                        }

                        // Split divider
                        Rectangle {
                            visible: notes.viewMode === 1
                            Layout.fillHeight: true
                            Layout.preferredWidth: 1
                            Layout.topMargin: 8
                            Layout.bottomMargin: 8
                            color: Qt.alpha(Theme.text, 0.10)
                        }

                        // Markdown / README Preview Pane
                        MarkdownPreview {
                            id: mdPreview
                            visible: notes.viewMode !== 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 1
                            markdown: visible ? editor.text : ""
                            baseDir: notes.openedFileDir
                            onToggleTaskLine: lineIndex => notes.toggleMarkdownTask(lineIndex)
                            onCopyRequested: code => notes.copyCodeBlock(code)
                        }
                    }
                }

                // Drag-and-drop handler for images and Markdown files
                DropArea {
                    anchors.fill: parent
                    keys: ["text/uri-list"]
                    onEntered: drag => {
                        if (drag.hasUrls && notes.store.loaded) {
                            notes.isDropTarget = true;
                            drag.acceptProposedAction();
                        }
                    }
                    onExited: notes.isDropTarget = false
                    onDropped: drop => {
                        notes.isDropTarget = false;
                        if (!drop.hasUrls || !notes.store.loaded) return;
                        const imgRe = /\.(png|jpe?g|webp|gif|svg|bmp)$/i;
                        const docRe = /\.(md|markdown|txt)$/i;
                        for (let i = 0; i < drop.urls.length; i++) {
                            const url = drop.urls[i].toString();
                            if (!url.startsWith("file://")) continue;
                            const path = decodeURIComponent(url.slice(7));
                            if (imgRe.test(path)) notes.importImagePath(path);
                            else if (docRe.test(path)) notes.openTextFile(path);
                        }
                    }
                }

                // Drop overlay cue
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 6
                    radius: 14
                    visible: notes.isDropTarget
                    color: Qt.alpha(Theme.accent, 0.10)
                    border.width: 1.5
                    border.color: Qt.alpha(Theme.accent, 0.58)
                    z: 10

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 8
                        Ui.MaterialSymbol {
                            text: "upload_file"
                            iconSize: 20
                            color: Theme.accent
                        }
                        NLabel {
                            text: "Drop image or Markdown file"
                            font.pixelSize: 13
                            weightAxis: 500
                            color: Theme.accent
                        }
                    }
                }
            }

            // === TAB 1: TASKS CHECKLIST ===
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8

                // Borderless Task Input Pill
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: 14
                    color: newTask.activeFocus ? Qt.alpha(Theme.text, 0.085) : Qt.alpha(Theme.text, 0.055)
                    Behavior on color { ColorAnimation { duration: 120 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 6
                        spacing: 8

                        Ui.MaterialSymbol {
                            text: "add_task"
                            iconSize: 17
                            color: newTask.activeFocus ? Theme.accent : Theme.subtext
                        }

                        TextField {
                            id: newTask
                            Layout.fillWidth: true
                            Layout.preferredHeight: 34
                            placeholderText: "Add a task…"
                            selectByMouse: true
                            enabled: notes.store.loaded
                            color: Theme.text
                            placeholderTextColor: Theme.alpha(Theme.text, 0.40)
                            font.family: "Google Sans Flex"
                            font.pixelSize: 13
                            background: Item {}
                            renderType: Text.NativeRendering
                            onAccepted: notes.submitTask()
                        }

                        MatusCtrl.MatusExpressiveButton {
                            enabled: newTask.text.trim().length > 0
                            Layout.preferredHeight: 32
                            buttonHeight: 32
                            fixedRounding: true
                            fixedRadius: 14
                            horizontalPadding: 12
                            fontSize: 12
                            fontWeightAxis: 450
                            iconSize: 15
                            iconName: "add"
                            text: "Add"
                            active: true
                            onClicked: notes.submitTask()
                        }
                    }
                }

                // Tonal Tasks Card Container
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 18
                    color: notes.panelColor

                    ListView {
                        id: taskList
                        anchors.fill: parent
                        anchors.margins: 8
                        clip: true
                        spacing: 3
                        boundsBehavior: Flickable.StopAtBounds
                        model: notes.store.tasks
                        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                            width: 5
                            contentItem: Rectangle {
                                radius: 2.5
                                color: Qt.alpha(Theme.text, 0.24)
                            }
                        }

                        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 150 } }
                        displaced: Transition { NumberAnimation { property: "y"; duration: 160; easing.type: Easing.OutCubic } }

                        delegate: Rectangle {
                            id: task
                            required property int index
                            required property string text
                            required property bool done

                            width: taskList.width
                            height: 44
                            radius: 10
                            color: taskHover.hovered
                                ? Qt.alpha(Theme.text, 0.085)
                                : (task.done ? Qt.alpha(Theme.text, 0.025) : notes.rowColor)
                            Behavior on color { ColorAnimation { duration: 110 } }

                            HoverHandler { id: taskHover }

                            Matus.MatusRipple {
                                id: taskRipple
                                anchors.fill: parent
                                cornerRadius: task.radius
                                rippleColor: task.done ? Theme.subtext : Theme.accent
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 8
                                spacing: 10
                                z: 2

                                // Circular M3 Animated Checkbox
                                Rectangle {
                                    id: chkBox
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    radius: 11
                                    color: task.done ? Theme.accent : Qt.alpha(Theme.text, 0.10)
                                    scale: chkMouse.pressed ? 0.88 : (chkMouse.containsMouse ? 1.06 : 1.0)
                                    Behavior on color { ColorAnimation { duration: 130 } }
                                    Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }

                                    Ui.MaterialSymbol {
                                        anchors.centerIn: parent
                                        visible: task.done
                                        text: "check"
                                        iconSize: 14
                                        color: Theme.onAccent
                                    }

                                    MouseArea {
                                        id: chkMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: notes.store.toggleTask(task.index)
                                    }
                                }

                                // Task Label (clickable whole row)
                                NLabel {
                                    Layout.fillWidth: true
                                    text: task.text
                                    textFormat: Text.PlainText
                                    font.pixelSize: 13
                                    weightAxis: 430
                                    font.strikeout: task.done
                                    color: task.done ? Theme.alpha(Theme.text, 0.42) : Theme.text
                                    elide: Text.ElideRight

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onPressed: (mouse) => {
                                            const p = mapToItem(task, mouse.x, mouse.y);
                                            taskRipple.triggerRipple(p.x, p.y);
                                        }
                                        onClicked: notes.store.toggleTask(task.index)
                                    }
                                }

                                // Hover Delete Action
                                Matus.MatusIconButton {
                                    visible: taskHover.hovered
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    buttonSize: 32
                                    iconSize: 15
                                    iconName: "delete_outline"
                                    flat: true
                                    iconColor: Theme.alpha(Theme.error, 0.85)
                                    hoverIconColor: Theme.error
                                    rippleColor: Theme.error
                                    onClicked: notes.store.removeTask(task.index)
                                }
                            }
                        }
                    }

                    // Empty State
                    ColumnLayout {
                        anchors.centerIn: parent
                        visible: notes.store.loaded && notes.store.tasks.count === 0
                        spacing: 10

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            width: 48
                            height: 48
                            radius: 24
                            color: Qt.alpha(Theme.accent, 0.14)

                            Ui.MaterialSymbol {
                                anchors.centerIn: parent
                                text: "checklist_rtl"
                                iconSize: 24
                                color: Theme.accent
                            }
                        }

                        NLabel {
                            Layout.alignment: Qt.AlignHCenter
                            text: "All caught up"
                            font.pixelSize: 13
                            weightAxis: 460
                            color: Theme.text
                        }

                        NLabel {
                            Layout.alignment: Qt.AlignHCenter
                            text: "Add a task above to build your checklist"
                            font.pixelSize: 11
                            weightAxis: 420
                            color: Theme.subtext
                        }
                    }
                }
            }
        }

        // Footer: stats + save state
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            spacing: 7

            Ui.MaterialSymbol {
                text: notes.activeTab ? "task_alt" : (notes.openedFilePath !== "" ? "description" : "notes")
                iconSize: 15
                color: Theme.subtext
            }

            NLabel {
                text: {
                    if (notes.activeTab !== 0) {
                        return notes.store.completedCount + " of " + notes.store.tasks.count + " completed";
                    }
                    const prefix = notes.openedFileName !== "" ? (notes.openedFileName + "  ·  ") : "";
                    const chars = notes.charCount + (notes.charCount === 1 ? " char" : " chars");
                    const words = notes.wordCount > 0 ? ("  ·  " + notes.wordCount + (notes.wordCount === 1 ? " word" : " words")) : "";
                    const imgs = notes.imageCount > 0 ? ("  ·  " + notes.imageCount + (notes.imageCount === 1 ? " img" : " imgs")) : "";
                    return prefix + chars + words + imgs;
                }
                font.pixelSize: 11
                weightAxis: 420
                tabular: true
                color: Theme.subtext
            }

            Rectangle {
                visible: notes.activeTab === 1 && notes.store.tasks.count > 0
                Layout.preferredWidth: 88
                Layout.preferredHeight: 5
                radius: 3
                color: notes.rowColor
                Rectangle {
                    height: parent.height
                    radius: 3
                    width: parent.width * notes.store.completedCount / Math.max(1, notes.store.tasks.count)
                    color: Theme.accent
                    Behavior on width { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                }
            }

            Item { Layout.fillWidth: true }

            RowLayout {
                Layout.maximumWidth: notes.width * 0.45
                Layout.fillWidth: false
                spacing: 6
                Ui.MaterialSymbol {
                    text: notes.store.error || (notes.feedback && notes.actionFailed) ? "error_outline"
                        : notes.openedFilePath !== "" && notes.openedFileDirty ? "edit"
                        : notes.store.saving || !notes.store.loaded ? "schedule" : "check_circle"
                    iconSize: 15
                    color: notes.store.error || (notes.feedback && notes.actionFailed) ? Theme.error : Theme.accent
                }
                NLabel {
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    text: notes.store.error || notes.feedback
                        || (notes.openedFilePath !== ""
                            ? (notes.openedFileDirty ? "Unsaved changes" : "Saved file")
                            : (!notes.store.loaded ? "Loading…" : notes.store.saving ? "Saving…" : "Saved locally"))
                    font.pixelSize: 11
                    weightAxis: 420
                    color: notes.store.error || (notes.feedback && notes.actionFailed) ? Theme.error
                        : notes.feedback ? Theme.success
                        : notes.openedFilePath !== "" && notes.openedFileDirty ? Theme.accent
                        : notes.store.saving ? Theme.accent
                        : Theme.subtext
                }
            }
        }
    }
}
