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
    readonly property color iconBtnBg: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)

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
        renderType: Text.QtRendering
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

    // ========================================================
    // MAIN UI LAYOUT
    // ========================================================
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        // 1. Borderless Matushell Top Header
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            spacing: 10

            Matus.MatusIconButton {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                buttonSize: 32
                iconSize: 17
                iconName: "arrow_back"
                restShape: Matus.MaterialShape.Shape.Circle
                morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                engage: Matus.MatusIconButton.Engage.Leap
                bgColor: notes.iconBtnBg
                hoverColor: Qt.alpha(Theme.accent, 0.22)
                iconColor: Theme.alpha(Theme.text, 0.85)
                hoverIconColor: Theme.text
                rippleColor: Theme.accent
                Accessible.role: Accessible.Button
                Accessible.name: "Close Notes"
                onClicked: notes.close()
            }

            ColumnLayout {
                spacing: 0
                Layout.alignment: Qt.AlignVCenter

                NLabel {
                    text: "Notes"
                    font.pixelSize: 15
                    weightAxis: 480
                }

                NLabel {
                    text: {
                        if (notes.store.error) return notes.store.error;
                        if (notes.feedback) return notes.feedback;
                        if (!notes.store.loaded) return "Loading notes…";
                        if (notes.store.saving) return "Saving…";
                        return notes.activeTab === 0 ? "Quick scratchpad" : "Task checklist";
                    }
                    font.pixelSize: 10
                    weightAxis: 430
                    color: {
                        if (notes.store.error || (notes.feedback && notes.actionFailed)) return Theme.error;
                        if (notes.feedback) return Theme.success;
                        if (notes.store.saving) return Theme.accent;
                        return Theme.subtext;
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // Expressive Circular Action Toolbar
            RowLayout {
                spacing: 6

                Matus.MatusIconButton {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    buttonSize: 32
                    iconSize: 16
                    iconName: "content_copy"
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Morph
                    clickable: notes.store.loaded && !transfer.running
                    opacity: clickable ? 1.0 : 0.40
                    bgColor: notes.iconBtnBg
                    hoverColor: Qt.alpha(Theme.accent, 0.22)
                    iconColor: Theme.alpha(Theme.text, 0.85)
                    hoverIconColor: Theme.text
                    rippleColor: Theme.accent
                    ToolTip.visible: hovered
                    ToolTip.text: "Copy " + (notes.activeTab === 0 ? "note" : "tasks")
                    ToolTip.delay: 450
                    onClicked: notes.runAction("copy-stdin")
                }

                Matus.MatusIconButton {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    buttonSize: 32
                    iconSize: 16
                    iconName: "download"
                    active: notes.exportOpen
                    iconFill: notes.exportOpen ? 1 : 0
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Morph
                    clickable: notes.store.loaded && !transfer.running
                    opacity: clickable ? 1.0 : 0.40
                    bgColor: notes.exportOpen ? Theme.accent : notes.iconBtnBg
                    hoverColor: notes.exportOpen ? Theme.accent : Qt.alpha(Theme.accent, 0.22)
                    iconColor: notes.exportOpen ? Theme.onAccent : Theme.alpha(Theme.text, 0.85)
                    hoverIconColor: notes.exportOpen ? Theme.onAccent : Theme.text
                    rippleColor: notes.exportOpen ? Theme.onAccent : Theme.accent
                    ToolTip.visible: hovered
                    ToolTip.text: "Export (Ctrl+S)"
                    ToolTip.delay: 450
                    onClicked: notes.exportOpen ? notes.closeExport() : notes.showExport()
                }

                Matus.MatusIconButton {
                    visible: !notes.confirmingClear
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    buttonSize: 32
                    iconSize: 16
                    iconName: "delete_sweep"
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Morph
                    clickable: notes.store.loaded && (notes.activeTab === 0 ? editor.length > 0 : notes.store.completedCount > 0)
                    opacity: clickable ? 1.0 : 0.40
                    bgColor: notes.iconBtnBg
                    hoverColor: Qt.alpha(Theme.error, 0.22)
                    iconColor: Theme.alpha(Theme.text, 0.85)
                    hoverIconColor: Theme.error
                    rippleColor: Theme.error
                    ToolTip.visible: hovered
                    ToolTip.text: notes.activeTab === 0 ? "Clear note" : "Clear completed"
                    ToolTip.delay: 450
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
                    fixedRadius: 16
                    horizontalPadding: 11
                    fontSize: 12
                    fontWeightAxis: 440
                    iconSize: 15
                    iconName: "warning"
                    text: "Clear?"
                    active: true
                    accentColor: Theme.error
                    onAccentColor: "#101014"
                    onClicked: {
                        if (notes.activeTab === 0) editor.clear();
                        else notes.store.clearCompleted();
                        notes.confirmingClear = false;
                        confirmClearTimer.stop();
                        notes.forceNotesFocus();
                    }
                }

                Matus.MatusIconButton {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    buttonSize: 32
                    iconSize: 16
                    iconName: "push_pin"
                    active: notes.isPinned
                    iconFill: notes.isPinned ? 1 : 0
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Morph
                    bgColor: notes.isPinned ? Theme.accent : notes.iconBtnBg
                    hoverColor: notes.isPinned ? Theme.accent : Qt.alpha(Theme.accent, 0.22)
                    iconColor: notes.isPinned ? Theme.onAccent : Theme.alpha(Theme.text, 0.85)
                    hoverIconColor: notes.isPinned ? Theme.onAccent : Theme.text
                    rippleColor: notes.isPinned ? Theme.onAccent : Theme.accent
                    ToolTip.visible: hovered
                    ToolTip.text: notes.isPinned ? "Unpin panel" : "Pin panel open"
                    ToolTip.delay: 450
                    onClicked: notes.isPinned = !notes.isPinned
                }

                Matus.MatusIconButton {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    buttonSize: 32
                    iconSize: 16
                    iconName: notes.isWideMode ? "close_fullscreen" : "open_in_full"
                    active: notes.isWideMode
                    iconFill: notes.isWideMode ? 1 : 0
                    restShape: Matus.MaterialShape.Shape.Circle
                    morphShape: Matus.MaterialShape.Shape.Cookie9Sided
                    engage: Matus.MatusIconButton.Engage.Morph
                    bgColor: notes.isWideMode ? Theme.accent : notes.iconBtnBg
                    hoverColor: notes.isWideMode ? Theme.accent : Qt.alpha(Theme.accent, 0.22)
                    iconColor: notes.isWideMode ? Theme.onAccent : Theme.alpha(Theme.text, 0.85)
                    hoverIconColor: notes.isWideMode ? Theme.onAccent : Theme.text
                    rippleColor: notes.isWideMode ? Theme.onAccent : Theme.accent
                    ToolTip.visible: hovered
                    ToolTip.text: notes.isWideMode ? "Standard width" : "Wide view"
                    ToolTip.delay: 450
                    onClicked: notes.isWideMode = !notes.isWideMode
                }
            }
        }

        // 2. Animated Sliding Pill Segmented Bar + Task Progress
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            spacing: 10

            Rectangle {
                id: navTrack
                Layout.preferredHeight: 34
                Layout.preferredWidth: 248
                radius: 17
                color: Qt.alpha(Theme.text, 0.055)

                readonly property real segW: (width - 6) / 2

                Rectangle {
                    x: 3 + notes.activeTab * navTrack.segW
                    y: 3
                    width: navTrack.segW
                    height: parent.height - 6
                    radius: 14
                    color: Theme.accent

                    Behavior on x {
                        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                    }
                }

                Row {
                    anchors.fill: parent
                    anchors.margins: 3

                    // Tab 0: Scratchpad
                    Item {
                        width: navTrack.segW
                        height: navTrack.height - 6
                        readonly property bool active: notes.activeTab === 0

                        Row {
                            anchors.centerIn: parent
                            spacing: 6

                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "edit_note"
                                iconSize: 15
                                fill: parent.parent.active ? 1 : 0
                                color: parent.parent.active ? Theme.onAccent : (scratchM.containsMouse ? Theme.text : Theme.subtext)
                                Behavior on color { ColorAnimation { duration: 110 } }
                            }

                            NLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Scratchpad"
                                font.pixelSize: 12
                                weightAxis: parent.parent.active ? 480 : 420
                                color: parent.parent.active ? Theme.onAccent : (scratchM.containsMouse ? Theme.text : Theme.subtext)
                                Behavior on color { ColorAnimation { duration: 110 } }
                            }
                        }

                        MouseArea {
                            id: scratchM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: notes.activeTab = 0
                        }
                    }

                    // Tab 1: Tasks
                    Item {
                        width: navTrack.segW
                        height: navTrack.height - 6
                        readonly property bool active: notes.activeTab === 1
                        readonly property int taskTotal: notes.store.tasks ? notes.store.tasks.count : 0

                        Row {
                            anchors.centerIn: parent
                            spacing: 5

                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "checklist"
                                iconSize: 15
                                fill: parent.parent.active ? 1 : 0
                                color: parent.parent.active ? Theme.onAccent : (tasksM.containsMouse ? Theme.text : Theme.subtext)
                                Behavior on color { ColorAnimation { duration: 110 } }
                            }

                            NLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Tasks"
                                font.pixelSize: 12
                                weightAxis: parent.parent.active ? 480 : 420
                                color: parent.parent.active ? Theme.onAccent : (tasksM.containsMouse ? Theme.text : Theme.subtext)
                                Behavior on color { ColorAnimation { duration: 110 } }
                            }

                            Rectangle {
                                visible: parent.parent.taskTotal > 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(18, taskBadgeTxt.implicitWidth + 8)
                                height: 16
                                radius: 8
                                color: parent.parent.active ? Qt.alpha(Theme.onAccent, 0.20) : Qt.alpha(Theme.text, 0.10)

                                NLabel {
                                    id: taskBadgeTxt
                                    anchors.centerIn: parent
                                    text: String(parent.parent.parent.taskTotal)
                                    font.pixelSize: 10
                                    weightAxis: 450
                                    tabular: true
                                    color: parent.parent.parent.active ? Theme.onAccent : Theme.subtext
                                }
                            }
                        }

                        MouseArea {
                            id: tasksM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: notes.activeTab = 1
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // Linear Task Progress Indicator
            RowLayout {
                visible: notes.activeTab === 1 && notes.store.tasks && notes.store.tasks.count > 0
                spacing: 8

                NLabel {
                    text: notes.store.completedCount + " / " + notes.store.tasks.count + " done"
                    font.pixelSize: 11
                    weightAxis: 430
                    tabular: true
                    color: Theme.subtext
                }

                Rectangle {
                    Layout.preferredWidth: 74
                    Layout.preferredHeight: 6
                    radius: 3
                    color: Qt.alpha(Theme.text, 0.10)

                    Rectangle {
                        height: parent.height
                        radius: 3
                        color: Theme.accent
                        width: Math.max(0, Math.min(parent.width, parent.width * (notes.store.completedCount / Math.max(1, notes.store.tasks.count))))
                        Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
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
                    Layout.preferredHeight: 30
                    buttonHeight: 30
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
                    Layout.preferredHeight: 30
                    buttonHeight: 30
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
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    buttonSize: 28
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
                        placeholderText: notes.store.loaded ? "Take a note…" : "Loading note…"
                        placeholderTextColor: Theme.alpha(Theme.text, 0.36)
                        font.family: "Google Sans Flex"
                        font.pixelSize: 14
                        color: Theme.text
                        selectionColor: Qt.alpha(Theme.accent, 0.32)
                        selectedTextColor: Theme.text
                        background: null
                        renderType: Text.QtRendering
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
                    Layout.preferredHeight: 40
                    radius: 20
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
                            placeholderText: "Add a task… (Press Enter)"
                            selectByMouse: true
                            enabled: notes.store.loaded
                            color: Theme.text
                            placeholderTextColor: Theme.alpha(Theme.text, 0.40)
                            font.family: "Google Sans Flex"
                            font.pixelSize: 13
                            background: Item {}
                            renderType: Text.QtRendering
                            onAccepted: notes.submitTask()
                        }

                        MatusCtrl.MatusExpressiveButton {
                            visible: newTask.text.trim().length > 0
                            Layout.preferredHeight: 28
                            buttonHeight: 28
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
                        spacing: 5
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
                            radius: 14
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
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 28
                                    buttonSize: 28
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

        // 5. Clean Footer Telemetry Bar
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 18
            spacing: 8

            NLabel {
                text: notes.activeTab === 0
                    ? notes.charCount + (notes.charCount === 1 ? " char" : " chars") + (notes.wordCount > 0 ? "  ·  " + notes.wordCount + (notes.wordCount === 1 ? " word" : " words") : "")
                    : notes.store.completedCount + " of " + notes.store.tasks.count + " completed"
                font.pixelSize: 11
                weightAxis: 420
                tabular: true
                color: Theme.subtext
            }

            Item { Layout.fillWidth: true }

            RowLayout {
                spacing: 6

                Rectangle {
                    width: 6
                    height: 6
                    radius: 3
                    color: notes.store.error || (notes.feedback && notes.actionFailed) ? Theme.error
                        : notes.feedback ? Theme.success
                        : notes.store.saving ? Theme.accent
                        : Theme.alpha(Theme.accent, 0.65)
                }

                NLabel {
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
