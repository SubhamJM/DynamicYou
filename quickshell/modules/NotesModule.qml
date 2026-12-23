import "ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"
import "matusnip" as Matus
import "matusctrl" as MatusCtrl

FocusScope {
    id: notes
    anchors.fill: parent
    focus: true

    readonly property var store: root.notepadStore
    property int activeTab: 0 // 0: Scratchpad, 1: Tasks
    property bool isWideMode: false
    property bool isPinned: false
    property bool exportOpen: false
    property bool confirmingClear: false
    property string exportPath: "~/Documents/notes.txt"
    property string feedback: ""
    property bool actionFailed: false

    readonly property color panelColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHigh, Matus.Theming.surfaceContainer, 0.45)
    readonly property color rowColor: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

    // Word and character count statistics
    readonly property int charCount: editor ? editor.length : 0
    readonly property int wordCount: {
        if (!editor || !editor.text) return 0;
        var t = editor.text.trim();
        return t.length === 0 ? 0 : t.split(/\s+/).length;
    }

    component NLabel: Text {
        property int weightAxis: 430
        property bool tabular: false
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        font.weight: weightAxis >= 500 ? Font.Medium : Font.Normal
        font.variableAxes: ({ "wght": Math.min(500, weightAxis) })
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.NativeRendering
        font.hintingPreference: Font.PreferNoHinting
        color: Theme.text
    }

    function forceNotesFocus() {
        if (exportOpen) exportField.forceActiveFocus();
        else if (activeTab === 0) editor.forceActiveFocus();
        else newTask.forceActiveFocus();
    }

    function showExport() {
        exportOpen = true;
        Qt.callLater(forceNotesFocus);
    }

    function closeExport() {
        exportOpen = false;
        forceNotesFocus();
    }

    function close() {
        isPinned = false;
        root.collapseToIdle();
    }

    function submitTask() {
        if (store.addTask(newTask.text)) {
            newTask.clear();
            taskList.positionViewAtEnd();
        }
    }

    function runAction(action, path = "") {
        if (!store.loaded || transfer.running) return;
        const target = path.trim();
        if (action === "export-stdin") {
            if (target === "") return;
            exportPath = target;
        }
        feedback = "";
        actionFailed = false;
        transfer.action = action;
        transfer.payload = {
            path: target,
            text: activeTab === 0 ? editor.text : store.textForTasks(action === "export-stdin")
        };
        transfer.command = ["python3", store.script, action];
        transfer.running = true;
    }

    Component.onCompleted: store.ensureLoaded()

    Connections {
        target: root
        function onActiveModeChanged() {
            if (root.activeMode === "notes") notes.store.ensureLoaded();
            else {
                notes.store.flush();
                notes.exportOpen = false;
                notes.confirmingClear = false;
                notes.isPinned = false;
            }
        }
    }

    onActiveTabChanged: {
        confirmingClear = false;
        feedback = "";
        Qt.callLater(forceNotesFocus);
    }

    Keys.onEscapePressed: event => {
        if (confirmingClear) confirmingClear = false;
        else if (exportOpen) closeExport();
        else close();
        event.accepted = true;
    }

    Shortcut {
        sequence: "Ctrl+S"
        enabled: root.activeMode === "notes" && notes.store.loaded
        onActivated: notes.showExport()
    }

    FileDialog {
        id: picker
        title: "Export " + (notes.activeTab === 0 ? "note" : "tasks")
        fileMode: FileDialog.SaveFile
        nameFilters: ["Text files (*.txt)", "Markdown files (*.md)", "All files (*)"]
        defaultSuffix: selectedNameFilter.index === 1 ? "md" : "txt"
        currentFolder: "file://" + encodeURI((Quickshell.env("HOME") || "") + "/Documents")
        onAccepted: {
            const url = selectedFile.toString();
            if (url.startsWith("file://")) notes.runAction("export-stdin", decodeURIComponent(url.slice(7)));
        }
    }

    Process {
        id: transfer
        property string action: ""
        property var payload: null
        stdinEnabled: true
        onStarted: {
            write(JSON.stringify(payload) + "\n");
            payload = null;
        }
        onExited: code => {
            notes.actionFailed = code !== 0;
            notes.feedback = code === 0 ? (action === "copy-stdin" ? "Copied to clipboard" : "Exported successfully")
                : (action === "copy-stdin" ? "Couldn't copy to clipboard." : "Couldn't export to that path.");
            if (code === 0 && action === "export-stdin") notes.closeExport();
            feedbackTimer.restart();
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
        ToolTip.delay: 500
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
            MaterialSymbol {
                anchors.centerIn: parent
                text: actionButton.glyph
                iconSize: 17
                color: actionButton.selected ? Theme.onAccent : actionButton.hovered ? actionButton.tint : Theme.text
                scale: actionButton.down ? 0.86 : 1
                Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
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
                text: "Close notes"
                onClicked: notes.close()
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
                                notes.activeTab = index
                                notes.forceNotesFocus()
                            }
                            background: Rectangle {
                                radius: 11
                                color: tab.hovered && !tab.current ? Qt.alpha(Theme.text, 0.05) : "transparent"
                            }
                            contentItem: Item {
                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 6
                                    MaterialSymbol {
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
                        glyph: "content_copy"
                        text: notes.activeTab ? "Copy tasks" : "Copy note"
                        enabled: notes.store.loaded && !transfer.running
                        onClicked: notes.runAction("copy-stdin")
                    }
                    NoteAction {
                        glyph: "download"
                        text: "Export to file (Ctrl+S)"
                        selected: notes.exportOpen
                        enabled: notes.store.loaded && !transfer.running
                        onClicked: notes.exportOpen ? notes.closeExport() : notes.showExport()
                    }
                    NoteAction {
                        visible: !notes.confirmingClear
                        glyph: "delete_outline"
                        text: notes.activeTab ? "Clear completed tasks" : "Clear scratchpad"
                        danger: true
                        enabled: notes.store.loaded && (notes.activeTab ? notes.store.completedCount > 0 : editor.length > 0)
                        onClicked: {
                            notes.confirmingClear = true
                            confirmClearTimer.restart()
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
                            if (notes.activeTab === 0) editor.clear()
                            else notes.store.clearCompleted()
                            notes.confirmingClear = false
                            confirmClearTimer.stop()
                            notes.forceNotesFocus()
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

        // 3. Inline Export Bar (borderless tonal card + MatusExpressiveButton)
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

                MaterialSymbol {
                    text: "drive_file_move"
                    iconSize: 17
                    color: Theme.accent
                }

                TextField {
                    id: exportField
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    text: notes.exportPath
                    placeholderText: "Export path (e.g. ~/Documents/notes.txt)"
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

        // 4. Main Content Stack
        StackLayout {
            currentIndex: notes.activeTab
            Layout.fillWidth: true
            Layout.fillHeight: true

            // === TAB 0: SCRATCHPAD ===
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 18
                color: notes.panelColor

                // Decorative paper stack stays behind the text input.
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
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "edit"
                                iconSize: 16
                                color: Theme.fgPrimaryContainer
                            }
                        }
                    }
                    NLabel {
                        Layout.alignment: Qt.AlignHCenter
                        text: "Start typing a note"
                        font.pixelSize: 16
                        weightAxis: 500
                    }
                    NLabel {
                        Layout.alignment: Qt.AlignHCenter
                        text: "Your scratchpad saves automatically on this device."
                        font.pixelSize: 12
                        color: Theme.subtext
                    }
                }

                ScrollView {
                    anchors.fill: parent
                    anchors.margins: 4
                    clip: true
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
                        text: notes.store.scratchpad
                        readOnly: !notes.store.loaded
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        leftPadding: 14
                        rightPadding: 14
                        topPadding: 12
                        bottomPadding: 12
                        textFormat: TextEdit.PlainText
                        placeholderText: notes.store.loaded ? "" : "Loading note…"
                        placeholderTextColor: Theme.alpha(Theme.text, 0.36)
                        font.family: "Google Sans Flex"
                        font.pixelSize: 14
                        color: Theme.text
                        selectionColor: Qt.alpha(Theme.accent, 0.32)
                        selectedTextColor: Theme.text
                        background: null
                        renderType: Text.NativeRendering
                        onTextChanged: notes.store.edit(text)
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

                        MaterialSymbol {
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

                                    MaterialSymbol {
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
                                            var p = mapToItem(task, mouse.x, mouse.y);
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

                            MaterialSymbol {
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

        // Keep progress and save status in one place.
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            spacing: 7

            MaterialSymbol {
                text: notes.activeTab ? "task_alt" : "notes"
                iconSize: 15
                color: Theme.subtext
            }

            NLabel {
                text: notes.activeTab === 0
                    ? notes.charCount + (notes.charCount === 1 ? " char" : " chars") + (notes.wordCount > 0 ? "  ·  " + notes.wordCount + (notes.wordCount === 1 ? " word" : " words") : "")
                    : notes.store.completedCount + " of " + notes.store.tasks.count + " completed"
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
                Layout.maximumWidth: notes.width * 0.50
                Layout.fillWidth: false
                spacing: 6
                MaterialSymbol {
                    text: notes.store.error || (notes.feedback && notes.actionFailed) ? "error_outline"
                        : notes.store.saving || !notes.store.loaded ? "schedule" : "check_circle"
                    iconSize: 15
                    color: notes.store.error || (notes.feedback && notes.actionFailed) ? Theme.error : Theme.accent
                }
                NLabel {
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    text: notes.store.error || notes.feedback
                        || (!notes.store.loaded ? "Loading…" : notes.store.saving ? "Saving…" : "Saved locally")
                    font.pixelSize: 11
                    weightAxis: 420
                    color: notes.store.error || (notes.feedback && notes.actionFailed) ? Theme.error
                        : notes.feedback ? Theme.success
                        : notes.store.saving ? Theme.accent
                        : Theme.subtext
                }
            }
        }
    }
}
