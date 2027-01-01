pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import "../../modules/matusnip" as Matus
import "../../modules/matusctrl" as MatusCtrl
import Quickshell
import Quickshell.Io
import "../.."

FocusScope {
    id: cheatsheetRoot
    anchors.fill: parent
    focus: true

    anchors.leftMargin: 2
    anchors.rightMargin: 2

    Keys.onEscapePressed: event => {
        event.accepted = true
        if (recording) stopRecording()
        else if (pendingRemoval) pendingRemoval = ""
        else if (isAddingMode) isAddingMode = false
        else if (searchQuery) searchField.clear()
        else root.navigateBack()
    }
    Keys.onPressed: event => {
        if (!isAddingMode && event.key === Qt.Key_N && (event.modifiers & Qt.ControlModifier)) {
            event.accepted = true
            startAdding()
        }
    }

    property string currentCategory: "All"
    property string searchQuery: ""
    property var allBinds: []
    property bool justCopied: false
    property string copiedItemKey: ""
    property var filteredBinds: []

    // Add Keybind view state (checked by shell.qml for height 500)
    property bool isAddingMode: false
    property real _viewReveal: 1.0
    property int _viewDir: 1
    NumberAnimation {
        id: _viewAnim
        target: cheatsheetRoot
        property: "_viewReveal"
        from: 0.0
        to: 1.0
        duration: 150
        easing.type: Easing.OutCubic
    }
    property bool modSuper: true
    property bool modShift: false
    property bool modCtrl: false
    property bool modAlt: false
    property string newKeyText: ""
    property string newCmdText: ""
    property string newDescText: ""
    property string newCatText: "Launchers"
    property string formError: ""

    // Toast feedback state
    property string toastMessage: ""
    property bool toastIsError: false

    readonly property color surface: Matus.Theming.surfaceContainer
    readonly property color raised: Matus.Theming.surfaceContainerHigh
    readonly property color highest: Matus.Theming.surfaceContainerHighest
    readonly property bool busy: addProcess.running || removeProcess.running || parserProcess.running
    property string pendingRemoval: ""
    property bool recording: false
    property var counts: ({})
    readonly property var categories: ["All", "Launchers", "Window", "Workspaces", "Media", "System", "Custom"]
    readonly property var editableCategories: ["Launchers", "Window", "Workspaces", "Media", "System", "Custom"]
    readonly property var categoryIcons: ["keyboard", "apps", "web_asset", "view_carousel", "music_note", "tune", "person"]
    readonly property var conflict: newKeyText.trim()
        ? (allBinds.find(b => signature(b.key) === signature(fullKeyCombo)) ?? null)
        : null
    readonly property bool canSaveNew: !busy && !recording && !conflict
        && newKeyText.trim().length > 0 && newCmdText.trim().length > 0

    readonly property string fullKeyCombo: {
        var parts = [];
        if (modSuper) parts.push("SUPER");
        if (modCtrl) parts.push("CONTROL");
        if (modAlt) parts.push("ALT");
        if (modShift) parts.push("SHIFT");
        var k = newKeyText.trim();
        if (k !== "") parts.push(k);
        return parts.join(" + ");
    }

    readonly property var previewTokens: {
        var parts = [];
        if (modSuper) parts.push("SUPER");
        if (modCtrl) parts.push("CONTROL");
        if (modAlt) parts.push("ALT");
        if (modShift) parts.push("SHIFT");
        var k = newKeyText.trim();
        if (k !== "") parts.push(k);
        return parts;
    }

    function forceSearchFocus(): void {
        if (recording) {
            recordSink.forceActiveFocus();
            return;
        }
        if (isAddingMode) {
            keyField.forceActiveFocus();
        } else {
            searchField.forceActiveFocus();
        }
    }

    function refreshBindings(): void { refreshTimer.restart() }
    Timer {
        id: refreshTimer
        interval: 120
        onTriggered: if (cheatsheetRoot.busy) restart(); else parserProcess.running = true
    }

    onVisibleChanged: {
        if (visible) {
            if (allBinds.length === 0) {
                parserProcess.running = true;
            } else {
                cheatsheetRoot.applyFilter();
            }
            Qt.callLater(forceSearchFocus);
        } else {
            recording = false;
            pendingRemoval = "";
            isAddingMode = false;
            toastMessage = "";
        }
    }

    onIsAddingModeChanged: {
        _viewDir = isAddingMode ? 1 : -1;
        _viewReveal = 0.0;
        _viewAnim.restart();
        recording = false;
        pendingRemoval = "";
        if (!isAddingMode)
            formError = "";
        Qt.callLater(forceSearchFocus);
    }
    onCurrentCategoryChanged: applyFilter()
    onSearchQueryChanged: applyFilter()
    Component.onCompleted: {
        Qt.callLater(forceSearchFocus);
        parserProcess.running = true;
    }

    function showToast(msg: string, isErr: bool): void {
        toastMessage = msg;
        toastIsError = isErr;
        toastTimer.restart();
    }

    Timer {
        id: toastTimer
        interval: 2600
        repeat: false
        onTriggered: cheatsheetRoot.toastMessage = ""
    }

    // Parser process to fetch keybinds
    Process {
        id: parserProcess
        running: false
        command: ["python3", NotchConfig.scriptsDir + "/keybinds_parser.py", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(this.text);
                    if (!Array.isArray(data)) throw new Error("Invalid shortcut list");
                    for (const bind of data) {
                        bind.search = cheatsheetRoot.normalized([bind.key, bind.desc, bind.cmd, bind.cat, root.features?.shortcutSearch(bind.cmd || "") ?? ""].join(" "));
                    }
                    cheatsheetRoot.allBinds = data;
                    cheatsheetRoot.applyFilter();
                } catch (e) {
                    cheatsheetRoot.showToast("Could not load shortcuts", true);
                }
            }
        }
    }

    // Add keybind process
    Process {
        id: addProcess
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var res = JSON.parse(this.text.trim());
                    if (res.status === "ok") {
                        cheatsheetRoot.showToast(res.message || "Shortcut added", false);
                        cheatsheetRoot.isAddingMode = false;
                        cheatsheetRoot.clearAddForm();
                        searchField.clear();
                        cheatsheetRoot.currentCategory = "All";
                        parserProcess.running = true;
                    } else {
                        cheatsheetRoot.formError = res.message || "Failed to add keybinding";
                    }
                } catch (e) {
                    cheatsheetRoot.formError = "Could not save shortcut";
                    parserProcess.running = true;
                }
            }
        }
    }

    // Remove keybind process
    Process {
        id: removeProcess
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var res = JSON.parse(this.text.trim());
                    if (res.status === "ok") {
                        cheatsheetRoot.showToast(res.message || "Shortcut removed", false);
                        parserProcess.running = true;
                    } else {
                        cheatsheetRoot.showToast(res.message || "Failed to remove shortcut", true);
                    }
                } catch (e) {
                    cheatsheetRoot.showToast("Could not remove shortcut", true);
                    parserProcess.running = true;
                }
            }
        }
    }

    function clearAddForm(): void {
        modSuper = true;
        modShift = false;
        modCtrl = false;
        modAlt = false;
        newKeyText = "";
        newCmdText = "";
        newDescText = "";
        newCatText = "Launchers";
        formError = "";
        if (cmdField) cmdField.text = "";
        if (descField) descField.text = "";
    }

    function submitNewKeybind(): void {
        formError = "";
        var k = fullKeyCombo.trim();
        var c = newCmdText.trim();
        var d = newDescText.trim();
        var cat = newCatText.trim() || "Custom";

        if (newKeyText.trim() === "") {
            formError = "Enter or record a key (e.g. K, Return, F12)";
            keyField.forceActiveFocus();
            return;
        }
        if (/[|\r\n]/.test(k) || /[\r\n]/.test(c) || /[\r\n]/.test(d)) {
            formError = "Shortcuts cannot contain line breaks or | characters";
            return;
        }
        if (c === "") {
            formError = "Enter a command or Lua dispatcher to run";
            cmdField.forceActiveFocus();
            return;
        }
        if (busy || conflict || recording) return;
        addProcess.command = [
            "python3",
            NotchConfig.scriptsDir + "/keybinds_parser.py",
            "add",
            "--key", k,
            "--cmd", c,
            "--desc", d,
            "--cat", cat
        ];
        addProcess.running = true;
    }

    function removeKeybind(item): void {
        if (!item?.canDelete || busy) return;
        pendingRemoval = "";
        var args = [
            "python3",
            NotchConfig.scriptsDir + "/keybinds_parser.py",
            "remove"
        ];
        if (item.lineNum && item.lineNum > 0)
            args.push("--line", String(item.lineNum));
        if (item.key)
            args.push("--key", item.key);
        if (item.rawLine)
            args.push("--raw", item.rawLine);
        removeProcess.command = args;
        removeProcess.running = true;
    }

    function normalized(str: string): string {
        return str.toLowerCase().replace(/\bcontrol\b/g, "ctrl").replace(/\benter\b/g, "return")
            .replace(/\bwin\b/g, "super").replace(/[+_]/g, " ").trim();
    }

    function signature(str: string): string {
        return normalized(str).split(/\s+/).sort().join("|");
    }

    function applyFilter(): void {
        pendingRemoval = "";
        const q = normalized(searchQuery);
        const words = q.length > 0 ? q.split(/\s+/) : [];
        const groups = {};
        for (const cat of categories) groups[cat] = [];
        for (const b of allBinds) {
            if (words.every(w => b.search.includes(w)))
                (categories.indexOf(b.cat) > 0 ? groups[b.cat] : groups.Custom).push(b);
        }
        const list = [];
        for (const cat of categories.slice(1)) {
            for (const item of groups[cat])
                list.push(item);
        }
        const sizes = {};
        for (const cat of categories) sizes[cat] = groups[cat].length;
        sizes.All = list.length;
        counts = sizes;
        filteredBinds = currentCategory === "All" ? list : groups[currentCategory];
        if (results) {
            results.currentIndex = -1;
            results.positionViewAtBeginning();
        }
    }

    function copyBind(keyText: string): void {
        Quickshell.clipboardText = keyText;
        copiedItemKey = keyText;
        justCopied = true;
        copiedTimer.restart();
    }
    Timer {
        id: copiedTimer
        interval: 1300
        onTriggered: cheatsheetRoot.justCopied = false
    }

    function startAdding(): void {
        if (busy) return;
        clearAddForm();
        if (currentCategory !== "All") newCatText = currentCategory;
        isAddingMode = true;
    }

    function back(): void {
        if (isAddingMode)
            isAddingMode = false;
        else
            root.navigateBack();
    }

    function keyLabel(k: string): string {
        const labels = {
            "MOUSE:272": "Left click", "MOUSE:273": "Right click", "GRAVE": "`",
            "SUPER": "Super", "SHIFT": "Shift", "ALT": "Alt", "CTRL": "Ctrl", "CONTROL": "Ctrl",
            "RETURN": "Enter", "KP_ENTER": "Enter", "TAB": "Tab", "SPACE": "Space",
            "ESCAPE": "Esc", "BACKSPACE": "⌫", "DELETE": "Del", "PRINT": "Print",
            "LEFT": "←", "UP": "↑", "DOWN": "↓", "RIGHT": "→",
            "BRACKETLEFT": "[", "BRACKETRIGHT": "]", "SLASH": "/", "BACKSLASH": "\\",
            "MINUS": "−", "EQUAL": "=", "COMMA": ",", "PERIOD": ".", "SEMICOLON": ";", "APOSTROPHE": "'",
            "MOUSE_UP": "Wheel ↑", "MOUSE_DOWN": "Wheel ↓", "PAGE_UP": "PgUp", "PAGE_DOWN": "PgDn"
        };
        return labels[k.toUpperCase()] || k.replace(/^XF86/, "").replace(/([a-z])([A-Z])/g, "$1 $2");
    }

    function startRecording(): void {
        recording = true;
        formError = "";
        Qt.callLater(() => recordSink.forceActiveFocus());
    }

    function stopRecording(): void {
        recording = false;
        Qt.callLater(() => keyField.forceActiveFocus());
    }

    function recordKey(event): void {
        event.accepted = true;
        const k = event.key;
        if (event.isAutoRepeat || [Qt.Key_Control, Qt.Key_Meta, Qt.Key_Shift, Qt.Key_Alt, Qt.Key_Super_L, Qt.Key_Super_R].includes(k))
            return;
        if (k === Qt.Key_Escape) {
            stopRecording();
            return;
        }
        const special = {
            [Qt.Key_Return]: "Return", [Qt.Key_Enter]: "KP_Enter", [Qt.Key_Space]: "Space",
            [Qt.Key_Tab]: "Tab", [Qt.Key_Backtab]: "Tab", [Qt.Key_Backspace]: "BackSpace", [Qt.Key_Delete]: "Delete",
            [Qt.Key_Up]: "Up", [Qt.Key_Down]: "Down", [Qt.Key_Left]: "Left", [Qt.Key_Right]: "Right",
            [Qt.Key_Print]: "Print", [Qt.Key_Home]: "Home", [Qt.Key_End]: "End", [Qt.Key_PageUp]: "Page_Up",
            [Qt.Key_PageDown]: "Page_Down", [Qt.Key_Insert]: "Insert", [Qt.Key_BracketLeft]: "bracketleft",
            [Qt.Key_BracketRight]: "bracketright", [Qt.Key_Slash]: "slash", [Qt.Key_Backslash]: "backslash",
            [Qt.Key_Minus]: "minus", [Qt.Key_Equal]: "equal", [Qt.Key_Comma]: "comma", [Qt.Key_Period]: "period",
            [Qt.Key_QuoteLeft]: "grave", [Qt.Key_Semicolon]: "semicolon", [Qt.Key_Apostrophe]: "apostrophe"
        };
        let key = special[k];
        if (k >= Qt.Key_F1 && k <= Qt.Key_F35) key = "F" + (k - Qt.Key_F1 + 1);
        if ((k >= Qt.Key_A && k <= Qt.Key_Z) || (k >= Qt.Key_0 && k <= Qt.Key_9)) key = String.fromCharCode(k);
        if (key) {
            modSuper = !!(event.modifiers & Qt.MetaModifier);
            modCtrl = !!(event.modifiers & Qt.ControlModifier);
            modAlt = !!(event.modifiers & Qt.AltModifier);
            modShift = !!(event.modifiers & Qt.ShiftModifier);
            newKeyText = key;
            formError = "";
        } else {
            formError = "Enter this key by name in the field below";
        }
        stopRecording();
    }

    function activate(button, event): void {
        if (![Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) return;
        event.accepted = true;
        if (button.enabled && !event.isAutoRepeat) button.clicked();
    }

    function navigate(delta: int): void {
        if (!results.count) return;
        results.currentIndex = Math.max(0, Math.min(results.count - 1, results.currentIndex + delta));
        results.positionViewAtIndex(results.currentIndex, ListView.Contain);
    }

    // Hidden key-capture target for live shortcut recording
    Item {
        id: recordSink
        width: 0; height: 0
        focus: cheatsheetRoot.recording
        Keys.onPressed: event => {
            if (cheatsheetRoot.recording)
                cheatsheetRoot.recordKey(event);
        }
    }

    component LabelText: Text {
        font.family: Theme.uiFamily
        font.pixelSize: 13
        color: Theme.text
        textFormat: Text.PlainText
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }

    component Action: MatusCtrl.MatusExpressiveButton {
        id: control
        buttonHeight: 32
        fontSize: 13
        fontWeightAxis: 480
        iconSize: 17
        chipIcon: false
        motionEnabled: false
        horizontalPadding: 12
        accentColor: enabled ? Theme.accent : Matus.Theming.surfaceContainerHighest
        onAccentColor: enabled ? Theme.onAccent : Matus.Theming.surfaceOn
        inactiveColor: enabled ? cheatsheetRoot.raised : Matus.Theming.surfaceContainerHighest
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: if (enabled) clicked()
        Keys.onPressed: e => cheatsheetRoot.activate(control, e)
        border.width: activeFocus ? 1 : 0
        border.color: active ? Theme.onAccent : Theme.accent
    }

    // Calm circular icon button (y: 0, no jump, crisp hover/press halo, uniform 140ms OutCubic)
    component Tool: Item {
        id: tool
        property string iconName: ""
        property color iconColor: Theme.subtext
        property color hoverIconColor: Theme.text
        property color haloColor: Theme.text

        signal clicked

        width: 32
        height: 32
        implicitWidth: 32
        implicitHeight: 32
        activeFocusOnTab: true
        scale: (tool.enabled && toolArea.containsPress) ? 0.92 : 1.0
        transformOrigin: Item.Center
        Accessible.role: Accessible.Button
        Accessible.onPressAction: if (tool.enabled) tool.clicked()
        Keys.onPressed: e => cheatsheetRoot.activate(tool, e)

        Behavior on scale {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }

        Rectangle {
            anchors.fill: parent
            radius: 16
            color: Matus.Theming.withAlpha(
                tool.haloColor,
                toolArea.containsPress ? 0.14 : (toolArea.containsMouse ? 0.08 : 0)
            )
            border.width: tool.activeFocus ? 1 : 0
            border.color: Theme.accent

            Behavior on color {
                Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
            }
        }

        Matus.MatusIcon {
            anchors.centerIn: parent
            text: tool.iconName
            font.pixelSize: 17
            fill: 0
            color: (toolArea.containsMouse || tool.activeFocus) ? tool.hoverIconColor : tool.iconColor

            Behavior on color {
                Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
            }
        }

        MouseArea {
            id: toolArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: tool.enabled
            cursorShape: tool.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: tool.clicked()
        }
    }

    component Field: TextField {
        id: input
        property string symbol: ""
        implicitHeight: 36
        leftPadding: symbol ? 36 : 12
        rightPadding: 12
        font.family: Theme.uiFamily
        font.pixelSize: 13
        color: Theme.text
        placeholderTextColor: Theme.subtext
        selectionColor: Qt.alpha(Theme.accent, 0.40)
        selectedTextColor: Theme.text
        verticalAlignment: TextInput.AlignVCenter
        Accessible.name: placeholderText
        background: Rectangle {
            radius: 12
            color: cheatsheetRoot.raised
            border.width: input.activeFocus ? 1 : 0
            border.color: Qt.alpha(Theme.accent, 0.65)
            Behavior on border.color {
                Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
            }
            Matus.MatusIcon {
                visible: input.symbol !== ""
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                text: input.symbol
                font.pixelSize: 17
                color: input.activeFocus ? Theme.accent : Theme.subtext
            }
        }
    }

    component ModChip: Rectangle {
        id: modChip
        property string label: ""
        property bool checked: false

        signal toggled

        height: 30
        implicitWidth: modText.implicitWidth + 22
        width: implicitWidth
        radius: checked ? 10 : 15
        color: checked ? Theme.accent : cheatsheetRoot.highest
        scale: modArea.containsPress ? 0.96 : 1.0
        transformOrigin: Item.Center

        Behavior on scale {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }
        Behavior on radius {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }
        Behavior on color {
            Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
        }

        Rectangle {
            anchors.fill: parent
            radius: modChip.radius
            color: Matus.Theming.withAlpha(
                modChip.checked ? Theme.onAccent : Theme.text,
                modArea.containsPress ? 0.12 : (modArea.containsMouse ? 0.08 : 0)
            )
        }

        LabelText {
            id: modText
            anchors.centerIn: parent
            text: modChip.label
            font.pixelSize: 12
            font.weight: modChip.checked ? Font.DemiBold : Font.Medium
            color: modChip.checked ? Theme.onAccent : Theme.text
        }

        MouseArea {
            id: modArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: modChip.toggled()
        }
    }

    component Combo: Row {
        id: combo
        property var tokens: []
        property bool highlighted: false
        spacing: 4
        Repeater {
            model: combo.tokens
            delegate: Rectangle {
                id: capOuter
                required property string modelData
                height: 25
                width: Math.max(26, Math.min(136, cap.implicitWidth + 14))
                color: Qt.alpha(Theme.text, 0.18)
                radius: 7
                Rectangle {
                    width: parent.width
                    height: parent.height - 2
                    radius: 7
                    color: combo.highlighted ? Theme.accent : cheatsheetRoot.highest
                    border.width: 1
                    border.color: combo.highlighted ? Qt.alpha(Theme.onAccent, 0.14) : Qt.alpha(Theme.text, 0.09)
                    LabelText {
                        id: cap
                        anchors.centerIn: parent
                        width: parent.width - 8
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: combo.highlighted ? Theme.onAccent : Theme.text
                        text: cheatsheetRoot.keyLabel(capOuter.modelData)
                    }
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        // Header bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Tool {
                iconName: "arrow_back"
                iconColor: Matus.Theming.primaryContainerOn
                hoverIconColor: Matus.Theming.primaryContainerOn
                haloColor: Matus.Theming.primaryContainerOn
                Accessible.name: "Back"
                onClicked: cheatsheetRoot.back()

                Rectangle {
                    z: -1
                    anchors.fill: parent
                    radius: 16
                    color: Matus.Theming.primaryContainer
                }
            }
            LabelText {
                Layout.fillWidth: true
                font.pixelSize: 17
                font.weight: Font.DemiBold
                text: cheatsheetRoot.isAddingMode ? "New shortcut" : "Keyboard shortcuts"
            }
            Field {
                id: searchField
                visible: !cheatsheetRoot.isAddingMode
                Layout.preferredWidth: 278
                placeholderText: "Search keys, actions or commands"
                symbol: "search"
                rightPadding: text ? 36 : 12
                onTextChanged: cheatsheetRoot.searchQuery = text
                Keys.onDownPressed: cheatsheetRoot.navigate(1)
                Keys.onUpPressed: cheatsheetRoot.navigate(-1)
                onAccepted: {
                    const bind = cheatsheetRoot.filteredBinds[Math.max(0, results.currentIndex)];
                    if (bind) cheatsheetRoot.copyBind(bind.key);
                }
                Tool {
                    visible: searchField.text.length > 0
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "close"
                    Accessible.name: "Clear search"
                    onClicked: { searchField.clear(); searchField.forceActiveFocus(); }
                }
            }
            Action {
                visible: !cheatsheetRoot.isAddingMode
                enabled: !cheatsheetRoot.busy
                iconName: "add"
                text: "New shortcut"
                active: true
                onClicked: cheatsheetRoot.startAdding()
            }
            Tool {
                iconName: "close"
                Accessible.name: "Close shortcuts"
                onClicked: root.collapseToIdle()
            }
        }

        // Main browse view
        RowLayout {
            visible: !cheatsheetRoot.isAddingMode
            opacity: cheatsheetRoot._viewReveal
            transform: Translate { x: (1.0 - cheatsheetRoot._viewReveal) * 8 * cheatsheetRoot._viewDir }
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            // Category rail
            ColumnLayout {
                Layout.preferredWidth: 180
                Layout.minimumWidth: 180
                Layout.maximumWidth: 180
                Layout.fillWidth: false
                Layout.fillHeight: true
                spacing: 4
                Repeater {
                    model: cheatsheetRoot.categories
                    delegate: Rectangle {
                        id: category
                        required property string modelData
                        required property int index
                        readonly property bool selected: cheatsheetRoot.currentCategory === modelData
                        readonly property color ink: selected ? Theme.onAccent : Theme.text
                        Layout.fillWidth: true
                        implicitHeight: 38
                        radius: 13
                        color: selected ? Theme.accent : catArea.containsMouse ? cheatsheetRoot.raised : "transparent"
                        scale: catArea.containsPress ? 0.98 : 1.0
                        transformOrigin: Item.Center
                        border.width: activeFocus ? 1 : 0
                        border.color: ink
                        activeFocusOnTab: true
                        Accessible.name: modelData
                        Accessible.role: Accessible.RadioButton
                        Accessible.checked: selected
                        Accessible.onPressAction: clicked()
                        function clicked(): void { cheatsheetRoot.currentCategory = modelData }
                        Keys.onPressed: event => cheatsheetRoot.activate(category, event)

                        Behavior on scale {
                            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                        }
                        Behavior on color {
                            Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 11
                            anchors.rightMargin: 11
                            spacing: 9
                            Matus.MatusIcon {
                                text: cheatsheetRoot.categoryIcons[category.index]
                                font.pixelSize: 17
                                fill: category.selected ? 1 : 0
                                color: category.ink
                            }
                            LabelText {
                                Layout.fillWidth: true
                                font.weight: category.selected ? Font.DemiBold : Font.Normal
                                color: category.ink
                                text: category.modelData
                            }
                            LabelText {
                                font.pixelSize: 12
                                color: Qt.alpha(category.ink, 0.78)
                                text: cheatsheetRoot.counts[category.modelData] ?? 0
                            }
                        }
                        MouseArea {
                            id: catArea
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            hoverEnabled: true
                            onClicked: category.clicked()
                        }
                    }
                }
                Item { Layout.fillHeight: true }
                LabelText {
                    Layout.fillWidth: true
                    leftPadding: 10
                    bottomPadding: 4
                    color: Theme.subtext
                    font.pixelSize: 12
                    text: "Click a shortcut to copy"
                }
            }

            // Shortcut list surface
            Rectangle {
                Layout.fillHeight: true
                Layout.fillWidth: true
                color: cheatsheetRoot.surface
                radius: 16
                ListView {
                    id: results
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    pixelAligned: true
                    model: cheatsheetRoot.filteredBinds
                    currentIndex: -1
                    keyNavigationEnabled: true
                    activeFocusOnTab: true
                    Keys.onPressed: e => {
                        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(e.key) && count) {
                            e.accepted = true;
                            cheatsheetRoot.copyBind(cheatsheetRoot.filteredBinds[Math.max(0, currentIndex)].key);
                        }
                    }
                    onActiveFocusChanged: if (activeFocus && currentIndex < 0 && count) currentIndex = 0
                    ScrollBar.vertical: ScrollBar {
                        width: 4
                        policy: ScrollBar.AsNeeded
                        contentItem: Rectangle {
                            radius: 2
                            color: Qt.alpha(Theme.text, 0.24)
                        }
                    }
                    delegate: Rectangle {
                        id: row
                        required property int index
                        required property var modelData
                        readonly property bool confirming: cheatsheetRoot.pendingRemoval === modelData.id
                        readonly property bool copied: cheatsheetRoot.justCopied && cheatsheetRoot.copiedItemKey === modelData.key
                        readonly property bool selected: hovered.hovered || ListView.isCurrentItem || confirming
                        width: results.width
                        height: 44
                        radius: 11
                        color: selected ? cheatsheetRoot.raised : "transparent"
                        Accessible.name: modelData.desc + ", " + modelData.key
                        Accessible.role: Accessible.Button
                        Accessible.onPressAction: cheatsheetRoot.copyBind(modelData.key)
                        Behavior on color {
                            Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
                        }
                        HoverHandler { id: hovered }
                        MouseArea {
                            anchors.fill: parent
                            enabled: !row.confirming
                            cursorShape: Qt.PointingHandCursor
                            onClicked: cheatsheetRoot.copyBind(row.modelData.key)
                        }
                        Rectangle {
                            visible: row.index > 0 && !row.selected
                            anchors.top: parent.top
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: parent.width - 24
                            height: 1
                            color: Qt.alpha(Theme.text, 0.07)
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 6
                            LabelText {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                text: (row.confirming ? "Remove \"" : "") + row.modelData.desc + (row.confirming ? "\"?" : "")
                                ToolTip.visible: hovered.hovered && truncated && !row.confirming
                                ToolTip.delay: 400
                                ToolTip.text: row.modelData.desc
                            }
                            Combo {
                                visible: !row.confirming
                                tokens: row.modelData.keys
                                highlighted: row.copied
                            }
                            Item {
                                visible: !row.confirming
                                implicitWidth: 32
                                implicitHeight: 32
                                Matus.MatusIcon {
                                    anchors.centerIn: parent
                                    visible: row.copied || (row.selected && !row.modelData.canDelete)
                                    text: row.copied ? "check" : "lock"
                                    font.pixelSize: 15
                                    color: row.copied ? Theme.accent : Theme.subtext
                                }
                                Tool {
                                    visible: !row.copied && row.modelData.canDelete && (row.selected || activeFocus)
                                    iconName: "delete"
                                    hoverIconColor: Theme.error
                                    haloColor: Theme.error
                                    Accessible.name: "Remove " + row.modelData.key
                                    onClicked: cheatsheetRoot.pendingRemoval = row.modelData.id
                                }
                            }
                            Action {
                                visible: row.confirming
                                text: "Cancel"
                                onClicked: cheatsheetRoot.pendingRemoval = ""
                            }
                            Action {
                                visible: row.confirming
                                text: "Remove"
                                enabled: !cheatsheetRoot.busy
                                active: true
                                accentColor: Theme.error
                                onAccentColor: Theme.m3.on_error
                                onClicked: cheatsheetRoot.removeKeybind(row.modelData)
                            }
                        }
                    }
                }
                Column {
                    visible: results.count === 0
                    anchors.centerIn: parent
                    spacing: 10
                    Matus.MatusIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "keyboard"
                        font.pixelSize: 32
                        color: Theme.subtext
                    }
                    LabelText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: parserProcess.running ? "Loading shortcuts…" : "No matching shortcuts"
                    }
                    Action {
                        visible: !parserProcess.running && (searchField.text || cheatsheetRoot.currentCategory !== "All")
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Show all shortcuts"
                        onClicked: { searchField.clear(); cheatsheetRoot.currentCategory = "All"; searchField.forceActiveFocus(); }
                    }
                }
            }
        }

        // New shortcut form view (500px notch height)
        RowLayout {
            visible: cheatsheetRoot.isAddingMode
            opacity: cheatsheetRoot._viewReveal
            transform: Translate { x: (1.0 - cheatsheetRoot._viewReveal) * 8 * cheatsheetRoot._viewDir }
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            // Left column: Key combo preview, recorder & modifiers
            Rectangle {
                Layout.preferredWidth: 278
                Layout.minimumWidth: 278
                Layout.maximumWidth: 278
                Layout.fillWidth: false
                Layout.fillHeight: true
                radius: 16
                color: cheatsheetRoot.surface

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 12

                    LabelText {
                        text: "Shortcut keys"
                        font.weight: Font.DemiBold
                        color: Theme.subtext
                        font.pixelSize: 12
                    }

                    // Keycap preview well
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 84
                        radius: 12
                        color: cheatsheetRoot.raised
                        border.width: cheatsheetRoot.recording ? 1.5 : (cheatsheetRoot.conflict ? 1 : 0)
                        border.color: cheatsheetRoot.recording
                            ? Theme.accent
                            : (cheatsheetRoot.conflict ? Theme.error : "transparent")

                        Behavior on border.color {
                            Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects }
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 6

                            Combo {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: !cheatsheetRoot.recording && cheatsheetRoot.previewTokens.length > 0
                                tokens: cheatsheetRoot.previewTokens
                            }

                            LabelText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: cheatsheetRoot.recording
                                    ? "Press any key combination… (Esc cancels)"
                                    : (cheatsheetRoot.previewTokens.length === 0 ? "Choose modifiers and a key" : "Click to record a new combo")
                                font.pixelSize: 11
                                color: cheatsheetRoot.recording ? Theme.accent : Theme.subtext
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (cheatsheetRoot.recording)
                                    cheatsheetRoot.stopRecording();
                                else
                                    cheatsheetRoot.startRecording();
                            }
                        }
                    }

                    Action {
                        Layout.fillWidth: true
                        buttonHeight: 34
                        active: cheatsheetRoot.recording
                        iconName: cheatsheetRoot.recording ? "stop_circle" : "fiber_manual_record"
                        text: cheatsheetRoot.recording ? "Stop recording" : "Record shortcut"
                        onClicked: {
                            if (cheatsheetRoot.recording)
                                cheatsheetRoot.stopRecording();
                            else
                                cheatsheetRoot.startRecording();
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        ModChip {
                            Layout.fillWidth: true
                            label: "Super"
                            checked: cheatsheetRoot.modSuper
                            onToggled: cheatsheetRoot.modSuper = !cheatsheetRoot.modSuper
                        }
                        ModChip {
                            Layout.fillWidth: true
                            label: "Ctrl"
                            checked: cheatsheetRoot.modCtrl
                            onToggled: cheatsheetRoot.modCtrl = !cheatsheetRoot.modCtrl
                        }
                        ModChip {
                            Layout.fillWidth: true
                            label: "Alt"
                            checked: cheatsheetRoot.modAlt
                            onToggled: cheatsheetRoot.modAlt = !cheatsheetRoot.modAlt
                        }
                        ModChip {
                            Layout.fillWidth: true
                            label: "Shift"
                            checked: cheatsheetRoot.modShift
                            onToggled: cheatsheetRoot.modShift = !cheatsheetRoot.modShift
                        }
                    }

                    Field {
                        id: keyField
                        Layout.fillWidth: true
                        placeholderText: "Key name (e.g. K, Return, F12)"
                        symbol: "keyboard"
                        text: cheatsheetRoot.newKeyText
                        onTextChanged: if (text !== cheatsheetRoot.newKeyText) cheatsheetRoot.newKeyText = text
                        Keys.onReturnPressed: cmdField.forceActiveFocus()
                    }

                    // Conflict warning card
                    Rectangle {
                        visible: !!cheatsheetRoot.conflict
                        Layout.fillWidth: true
                        implicitHeight: conflictCol.implicitHeight + 16
                        radius: 11
                        color: Matus.Theming.withAlpha(Theme.error, 0.14)
                        border.width: 1
                        border.color: Matus.Theming.withAlpha(Theme.error, 0.35)

                        RowLayout {
                            id: conflictCol
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 8
                            Matus.MatusIcon {
                                text: "warning"
                                font.pixelSize: 16
                                color: Theme.error
                                Layout.alignment: Qt.AlignTop
                            }
                            LabelText {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                font.pixelSize: 12
                                color: Theme.error
                                text: cheatsheetRoot.conflict
                                    ? ("Already assigned to " + (cheatsheetRoot.conflict.desc || cheatsheetRoot.conflict.cmd))
                                    : ""
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }
                }
            }

            // Right column: Description, Command, Category, Presets, Actions
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 16
                color: cheatsheetRoot.surface

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 10

                    LabelText {
                        text: "Action"
                        font.weight: Font.DemiBold
                        color: Theme.subtext
                        font.pixelSize: 12
                    }

                    Field {
                        id: descField
                        Layout.fillWidth: true
                        placeholderText: "Description (e.g. Open Audio Mixer)"
                        symbol: "label"
                        onTextChanged: cheatsheetRoot.newDescText = text
                        Keys.onReturnPressed: cmdField.forceActiveFocus()
                    }

                    Field {
                        id: cmdField
                        Layout.fillWidth: true
                        placeholderText: "Command or Lua dispatcher (e.g. pavucontrol)"
                        symbol: "terminal"
                        font.family: Theme.fontFamilyNerd
                        font.pixelSize: 12
                        onTextChanged: cheatsheetRoot.newCmdText = text
                        Keys.onReturnPressed: cheatsheetRoot.submitNewKeybind()
                    }

                    LabelText {
                        text: "Category"
                        font.weight: Font.DemiBold
                        color: Theme.subtext
                        font.pixelSize: 12
                        topPadding: 2
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: cheatsheetRoot.editableCategories
                            delegate: ModChip {
                                required property string modelData
                                label: modelData
                                checked: cheatsheetRoot.newCatText === modelData
                                onToggled: cheatsheetRoot.newCatText = modelData
                            }
                        }
                    }

                    LabelText {
                        text: "Quick fill"
                        font.weight: Font.DemiBold
                        color: Theme.subtext
                        font.pixelSize: 12
                        topPadding: 2
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: [
                                { label: "Kitty", cmd: "kitty", desc: "Launch Kitty Terminal", cat: "Launchers" },
                                { label: "Browser", cmd: "zen-browser", desc: "Launch Web Browser", cat: "Launchers" },
                                { label: "Audio", cmd: "pavucontrol", desc: "Open Volume Mixer", cat: "Media" },
                                { label: "Snip", cmd: "grimblast --notify copysave area", desc: "Snip Screenshot", cat: "Media" },
                                { label: "Yazi", cmd: "kitty --class yazi -e yazi", desc: "Terminal File Manager", cat: "Launchers" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                height: 28
                                width: presetLbl.implicitWidth + 20
                                radius: 14
                                color: presetArea.containsMouse ? cheatsheetRoot.highest : cheatsheetRoot.raised
                                scale: presetArea.containsPress ? 0.96 : 1.0
                                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                                LabelText {
                                    id: presetLbl
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    font.pixelSize: 12
                                    color: Theme.subtext
                                }
                                MouseArea {
                                    id: presetArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        cmdField.text = modelData.cmd;
                                        descField.text = modelData.desc;
                                        cheatsheetRoot.newCatText = modelData.cat;
                                    }
                                }
                            }
                        }
                    }

                    LabelText {
                        visible: cheatsheetRoot.formError !== ""
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        font.pixelSize: 12
                        color: Theme.error
                        text: cheatsheetRoot.formError
                    }

                    Item { Layout.fillHeight: true }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Item { Layout.fillWidth: true }

                        Action {
                            text: "Cancel"
                            onClicked: cheatsheetRoot.isAddingMode = false
                        }

                        Action {
                            active: true
                            enabled: cheatsheetRoot.canSaveNew
                            iconName: "check"
                            text: addProcess.running ? "Saving…" : "Save shortcut"
                            onClicked: cheatsheetRoot.submitNewKeybind()
                        }
                    }
                }
            }
        }
    }

    // Bottom toast feedback pill
    Rectangle {
        visible: cheatsheetRoot.toastMessage !== ""
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8
        anchors.horizontalCenter: parent.horizontalCenter
        height: 36
        width: Math.min(parent.width - 40, toastRow.implicitWidth + 28)
        radius: 18
        color: cheatsheetRoot.highest
        border.width: 1
        border.color: cheatsheetRoot.toastIsError
            ? Matus.Theming.withAlpha(Theme.error, 0.40)
            : Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.40)
        z: 20

        RowLayout {
            id: toastRow
            anchors.centerIn: parent
            spacing: 8
            Matus.MatusIcon {
                text: cheatsheetRoot.toastIsError ? "error" : "check_circle"
                font.pixelSize: 17
                color: cheatsheetRoot.toastIsError ? Theme.error : Theme.accent
            }
            LabelText {
                text: cheatsheetRoot.toastMessage
                font.pixelSize: 13
                color: cheatsheetRoot.toastIsError ? Theme.error : Theme.text
            }
        }
    }
}
