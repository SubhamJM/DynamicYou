import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"
import "matusnip" as Matus
import "matusctrl" as MatusCtrl

FocusScope {
    id: clipboard
    readonly property var tone: Theme.toneFor("clipboard")
    focus: true

    readonly property int targetWidth: previewOpen ? 720 : 480
    readonly property int calculatedCount: results.count
    readonly property string scriptPath: Quickshell.shellPath("scripts/clipboard_manager.py")
    readonly property color errorColor: (Theme.colors && Theme.colors.error) ? Theme.colors.error : "#f38ba8"
    readonly property color cardSurface: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, Matus.Theming.surfaceContainerHigh, 0.55)
    readonly property color darkWell: Matus.Theming.surfaceContainer
    readonly property color stageSurface: Matus.Theming.surfaceContainerLowest

    readonly property int listContentTargetHeight: {
        const count = results.count;
        if (count === 0) return 124;
        var total = 0;
        const limit = Math.min(count, 10);
        for (var i = 0; i < limit; i++) {
            const item = results.get(i);
            total += delegateHeight(item);
            if (i < limit - 1) total += 8;
            if (total >= 412) break;
        }
        return Math.min(412, Math.max(124, total));
    }

    readonly property int calculatedHeight: previewOpen ? 500 : Math.min(600, Math.max(292,
        164 + listContentTargetHeight + (failure !== "" ? 24 : 0)))

    property alias searchInput: search
    property var clips: []
    property string filter: "all"
    property string copiedId: ""
    property string failure: ""
    property bool confirmClear: false
    property bool loaded: false
    property bool previewOpen: false
    property var previewItem: null
    property string previewText: ""
    property string previewImage: ""
    property var previewImages: []
    property int previewImageIndex: 0
    readonly property string previewPath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/dynamic-you-clipboard-preview-" + Quickshell.env("USER")

    readonly property var filterTabs: [
        { key: "all", label: "All", icon: "select_all" },
        { key: "text", label: "Text", icon: "notes" },
        { key: "image", label: "Images", icon: "image" },
        { key: "code", label: "Code", icon: "code" }
    ]

    readonly property int filterIndex: {
        for (var i = 0; i < filterTabs.length; i++) {
            if (filterTabs[i].key === filter) return i;
        }
        return 0;
    }

    component MLabel: Text {
        property int weightAxis: 430
        property bool tabular: false
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        font.weight: weightAxis >= 500 ? Font.Medium : Font.Normal
        font.variableAxes: ({ "wght": Math.min(600, weightAxis) })
        font.features: tabular ? ({ "tnum": 1 }) : ({})
        renderType: Text.NativeRendering
        font.hintingPreference: Font.PreferNoHinting
        color: Theme.text
    }

    component ActionGlyphButton: Rectangle {
        id: btn
        property string iconName: ""
        property bool filled: false
        property color iconColor: Theme.subtext
        property color hoverIconColor: Theme.text
        property color hoverBg: Qt.alpha(Theme.text, 0.12)
        property color restBg: "transparent"
        property bool btnEnabled: true
        signal triggered()

        width: 28
        height: 28
        radius: 14
        color: btnMouse.containsMouse && btnEnabled ? hoverBg : restBg
        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

        Matus.MatusIcon {
            anchors.fill: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: btn.iconName
            font.pixelSize: 15
            fill: btn.filled ? 1 : 0
            color: btnMouse.containsMouse && btnEnabled ? btn.hoverIconColor : btn.iconColor
        }

        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: btn.btnEnabled
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.triggered()
        }
    }

    function imageStageHeight(w, h) {
        const stageW = 428; // 480 - 28 outer margins - 12 card margins - 8 image margins
        if (w > 0 && h > 0) {
            const scaled = Math.round(stageW * (h / w)) + 8;
            return Math.max(92, Math.min(204, scaled));
        }
        return 148;
    }

    function delegateHeight(item) {
        if (!item) return 52;
        if (item.isImage) return imageStageHeight(item.imgWidth ?? 0, item.imgHeight ?? 0) + 44;
        return 52;
    }

    function closePreview() {
        previewOpen = false;
        previewImage = "";
        previewImages = [];
        previewText = "";
        previewItem = null;
        if (previewLoader.running) previewLoader.running = false;
        Quickshell.execDetached(["rm", "-f", "--", previewPath]);
        if (root.activeMode === "clipboard") search.forceActiveFocus();
    }

    function openPreview() {
        if (rows.currentIndex < 0 || rows.currentIndex >= results.count) return;
        const item = results.get(rows.currentIndex);
        if (!/^\d+$/.test(item.clipId)) return;
        previewItem = { clipId: item.clipId, isImage: item.isImage, binary: item.binary, imgPath: item.imgPath, title: item.title };
        previewText = "";
        previewImage = "";
        previewImages = [];
        previewImageIndex = 0;
        previewOpen = true;
        previewLoader.running = false;
        previewLoader.binary = item.isImage && item.binary;
        previewLoader.command = previewLoader.binary
            ? ["sh", "-c", 'umask 077; cliphist decode "$1" > "$2"', "clipboard-preview", item.clipId, previewPath]
            : ["cliphist", "decode", item.clipId];
        previewLoader.running = true;
        clipboard.forceActiveFocus();
    }

    onFilterChanged: rebuild()

    function refresh() {
        if (!scanner.running) scanner.running = true;
    }

    function rebuild() {
        const query = search.text.trim().toLowerCase();
        results.clear();
        for (const item of clips) {
            const code = ["code", "cmd", "json"].includes(item.type);
            if (filter === "image" && !item.isImage || filter === "text" && (item.isImage || code)
                    || filter === "code" && !code)
                continue;
            if (query && ![item.title, item.subtitle, item.description].some(value => (value || "").toLowerCase().includes(query)))
                continue;
            results.append(item);
        }
        rows.currentIndex = results.count ? 0 : -1;
        rows.positionViewAtBeginning();
    }

    function navDown() {
        if (rows.currentIndex >= results.count - 1) return false;
        rows.incrementCurrentIndex();
        rows.positionViewAtIndex(rows.currentIndex, ListView.Contain);
        return true;
    }

    function navUp() {
        if (rows.currentIndex <= 0) return false;
        rows.decrementCurrentIndex();
        rows.positionViewAtIndex(rows.currentIndex, ListView.Contain);
        return true;
    }

    function activateSelected() {
        if (rows.currentIndex < 0 || rows.currentIndex >= results.count) return false;
        return copyClip(results.get(rows.currentIndex).clipId);
    }

    function copyClip(id) {
        if (copier.running || copiedId !== "" || !/^\d+$/.test(id)) return false;
        failure = "";
        copier.command = ["bash", "-o", "pipefail", "-c", 'cliphist decode "$1" | wl-copy', "clipboard", id];
        copier.clipId = id;
        copier.running = true;
        return true;
    }

    function changeHistory(action, id, description) {
        if (mutation.running) return;
        failure = "";
        mutation.command = ["python3", scriptPath, action].concat(id ? [id] : [], description ? [description] : []);
        mutation.action = action;
        mutation.running = true;
    }

    function handleEscape() {
        if (previewOpen) {
            closePreview();
        } else if (confirmClear) {
            confirmClear = false;
            confirmTimer.stop();
        } else if (search.text !== "") {
            search.text = "";
        } else {
            root.collapseToIdle();
        }
    }

    Keys.onDownPressed: event => { navDown(); event.accepted = true; }
    Keys.onUpPressed: event => { navUp(); event.accepted = true; }
    Keys.onRightPressed: event => { if (!previewOpen) { openPreview(); event.accepted = true; } }
    Keys.onLeftPressed: event => { if (previewOpen) { closePreview(); event.accepted = true; } }
    Keys.onReturnPressed: event => { activateSelected(); event.accepted = true; }
    Keys.onEnterPressed: event => { activateSelected(); event.accepted = true; }
    Keys.onEscapePressed: event => { handleEscape(); event.accepted = true; }
    Keys.onDeletePressed: event => {
        if (event.modifiers & Qt.ShiftModifier && rows.currentIndex >= 0) {
            changeHistory("delete", results.get(rows.currentIndex).clipId);
            event.accepted = true;
        }
    }

    Component.onCompleted: refresh()
    Connections {
        target: root
        function onActiveModeChanged() {
            if (root.activeMode !== "clipboard") {
                if (clipboard.previewOpen) clipboard.closePreview();
                closeTimer.stop();
                clipboard.copiedId = "";
                clipboard.confirmClear = false;
                confirmTimer.stop();
                search.text = "";
                if (clipboard.filter !== "all") clipboard.filter = "all";
                return;
            }
            clipboard.failure = "";
            clipboard.refresh();
        }
    }

    ListModel { id: results }

    Process {
        id: previewLoader
        property bool binary: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (!clipboard.previewOpen || previewLoader.binary) return;
                const lines = text.trim().split(/\r?\n/).filter(line => line.trim() !== "");
                const images = lines.filter(line => /^(file:\/\/|\/)/i.test(line.trim()) && /\.(png|jpe?g|webp|gif|avif|bmp|svg)(?:\?.*)?$/i.test(line.trim()));
                if (images.length && images.length === lines.length) {
                    clipboard.previewImages = images.map(line => line.trim().startsWith("file://") ? line.trim() : "file://" + line.trim());
                    clipboard.previewImageIndex = 0;
                    clipboard.previewImage = clipboard.previewImages[0];
                } else clipboard.previewText = text;
            }
        }
        onExited: code => {
            if (!clipboard.previewOpen) return;
            if (code !== 0) clipboard.previewText = "Couldn’t load this item.";
            else if (binary) clipboard.previewImage = "file://" + clipboard.previewPath;
        }
    }

    Process {
        id: scanner
        command: ["python3", clipboard.scriptPath, "scan"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const entries = JSON.parse(text);
                    if (!Array.isArray(entries)) throw new Error("Expected a clipboard list");
                    clipboard.clips = entries;
                    clipboard.loaded = true;
                    clipboard.rebuild();
                } catch (_) {
                    clipboard.failure = "Couldn’t load clipboard history.";
                }
            }
        }
    }

    Process {
        id: copier
        property string clipId: ""
        onExited: code => {
            if (root.activeMode !== "clipboard") return;
            if (code === 0) {
                clipboard.copiedId = clipId;
                closeTimer.restart();
            } else {
                clipboard.failure = "Couldn’t copy this item.";
            }
        }
    }

    Process {
        id: mutation
        property string action: ""
        onExited: code => {
            if (code !== 0) {
                clipboard.failure = "Couldn’t update clipboard history.";
            } else if (action === "wipe") {
                clipboard.clips = [];
                clipboard.rebuild();
                if (root.activeMode === "clipboard") root.collapseToIdle();
            } else {
                Qt.callLater(clipboard.refresh);
            }
        }
    }

    Timer {
        id: closeTimer
        interval: 230
        onTriggered: {
            if (root.activeMode === "clipboard") root.collapseToIdle();
            clipboard.copiedId = "";
        }
    }
    Timer {
        id: confirmTimer
        interval: 3500
        onTriggered: clipboard.confirmClear = false
    }

    // Main History View
    ColumnLayout {
        visible: !clipboard.previewOpen
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        // Header Row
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
                bgColor: clipboard.cardSurface
                hoverColor: Qt.alpha(clipboard.tone.accent, 0.22)
                iconColor: Theme.alpha(Theme.text, 0.85)
                hoverIconColor: Theme.text
                rippleColor: clipboard.tone.accent
                onClicked: root.switchMode("utility", true)
            }

            MLabel {
                text: "Clipboard"
                font.pixelSize: 15
                weightAxis: 520
            }

            Rectangle {
                visible: results.count > 0
                Layout.preferredHeight: 22
                Layout.preferredWidth: countTxt.implicitWidth + 14
                radius: 11
                color: clipboard.darkWell

                MLabel {
                    id: countTxt
                    anchors.centerIn: parent
                    font.pixelSize: 11
                    weightAxis: 480
                    tabular: true
                    color: Theme.subtext
                    text: String(results.count)
                }
            }

            Item { Layout.fillWidth: true }

            MatusCtrl.MatusExpressiveButton {
                id: clearBtn
                readonly property bool canClear: clipboard.clips.length > 0 && !mutation.running
                Layout.preferredHeight: 32
                buttonHeight: 32
                fixedRounding: true
                fixedRadius: 16
                horizontalPadding: 12
                fontSize: 12
                fontWeightAxis: 460
                iconSize: 15
                iconName: clipboard.confirmClear ? "warning" : "delete_sweep"
                text: clipboard.confirmClear ? "Confirm clear" : "Clear"
                active: clipboard.confirmClear
                accentColor: clipboard.errorColor
                onAccentColor: "#101014"
                inactiveColor: clipboard.darkWell
                enabled: canClear
                onClicked: {
                    if (clipboard.confirmClear) {
                        clipboard.confirmClear = false;
                        confirmTimer.stop();
                        clipboard.changeHistory("wipe");
                    } else {
                        clipboard.confirmClear = true;
                        confirmTimer.restart();
                    }
                }
            }
        }

        // Solid Search Pill
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            radius: 19
            color: search.activeFocus
                ? Matus.Theming.mix(clipboard.darkWell, clipboard.tone.accent, 0.93)
                : clipboard.darkWell

            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 10
                spacing: 8

                Matus.MatusIcon {
                    Layout.alignment: Qt.AlignVCenter
                    text: "search"
                    font.pixelSize: 17
                    color: search.activeFocus ? clipboard.tone.accent : Theme.subtext
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    MLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        visible: search.text === ""
                        font.pixelSize: 13
                        weightAxis: 460
                        color: Qt.alpha(Theme.text, 0.44)
                        text: "Search clipboard…"
                    }

                    TextInput {
                        id: search
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        focus: true
                        selectByMouse: true
                        font.family: "Google Sans Flex"
                        font.pixelSize: 13
                        font.weight: Font.Normal
                        renderType: Text.NativeRendering
                        color: Theme.text
                        selectionColor: clipboard.tone.accent
                        selectedTextColor: clipboard.tone.onAccent
                        clip: true
                        Keys.forwardTo: [clipboard]
                        onTextChanged: clipboard.rebuild()
                    }
                }

                ActionGlyphButton {
                    visible: search.text !== ""
                    width: 24
                    height: 24
                    radius: 12
                    iconName: "close"
                    onTriggered: {
                        search.text = "";
                        search.forceActiveFocus();
                    }
                }
            }
        }

        // Solid Segmented Filter Track
        Rectangle {
            id: filterTrack
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            radius: 17
            color: clipboard.darkWell

            readonly property real segW: (width - 6) / Math.max(1, clipboard.filterTabs.length)

            Rectangle {
                x: 3 + clipboard.filterIndex * filterTrack.segW
                y: 3
                width: filterTrack.segW
                height: parent.height - 6
                radius: 14
                color: clipboard.tone.accent

                Behavior on x {
                    NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                }
            }

            Row {
                anchors.fill: parent
                anchors.margins: 3

                Repeater {
                    model: clipboard.filterTabs

                    delegate: Item {
                        required property var modelData
                        readonly property bool active: clipboard.filter === modelData.key
                        width: filterTrack.segW
                        height: filterTrack.height - 6

                        Row {
                            anchors.centerIn: parent
                            spacing: 5

                            Matus.MatusIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.icon
                                font.pixelSize: 14
                                fill: active ? 1 : 0
                                color: active ? clipboard.tone.onAccent : (fMouse.containsMouse ? Theme.text : Theme.subtext)
                                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                            }

                            MLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: 12
                                weightAxis: active ? 520 : 440
                                color: active ? clipboard.tone.onAccent : (fMouse.containsMouse ? Theme.text : Theme.subtext)
                                text: modelData.label
                                Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                            }
                        }

                        MouseArea {
                            id: fMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                clipboard.filter = modelData.key;
                                search.forceActiveFocus();
                            }
                        }
                    }
                }
            }
        }

        // Clips List (whole-image showcase cards + crisp text/code rows)
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: rows
                anchors.fill: parent
                clip: true
                spacing: 8
                cacheBuffer: 240
                boundsBehavior: Flickable.StopAtBounds
                model: results

                Controls.ScrollBar.vertical: Controls.ScrollBar {
                    id: vScroll
                    width: 3
                    policy: results.count > 4 ? Controls.ScrollBar.AsNeeded : Controls.ScrollBar.AlwaysOff
                    opacity: (rows.moving || hovered || pressed) ? 0.65 : 0.0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                    background: null
                    contentItem: Rectangle {
                        radius: 2
                        color: Qt.alpha(Theme.text, 0.45)
                    }
                }

                delegate: Rectangle {
                    id: row
                    required property int index
                    required property string clipId
                    required property string type
                    required property string icon
                    required property string imgPath
                    required property int imgWidth
                    required property int imgHeight
                    required property int imageCount
                    required property string title
                    required property string subtitle
                    required property string description
                    required property bool isImage
                    required property bool isPinned
                    required property bool binary

                    readonly property bool selected: ListView.isCurrentItem
                    readonly property bool hot: selected || pointer.hovered
                    readonly property bool copied: clipboard.copiedId === clipId

                    width: rows.width
                    height: clipboard.delegateHeight({
                        isImage: row.isImage,
                        imgWidth: row.imgWidth,
                        imgHeight: row.imgHeight
                    })
                    radius: row.isImage ? 14 : 13
                    color: row.selected
                        ? Matus.Theming.mix(clipboard.cardSurface, clipboard.tone.accent, 0.86)
                        : (pointer.hovered ? Matus.Theming.surfaceContainerHighest : clipboard.cardSurface)

                    Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                    HoverHandler { id: pointer }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            rows.currentIndex = row.index;
                            clipboard.copyClip(row.clipId);
                        }
                    }

                    // IMAGE CLIP: Full-width whole-image card
                    ColumnLayout {
                        visible: row.isImage
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 4

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 8
                            color: clipboard.stageSurface
                            clip: true

                            Matus.MatusIcon {
                                anchors.centerIn: parent
                                visible: thumbImg.status !== Image.Ready
                                text: "image"
                                font.pixelSize: 22
                                color: Qt.alpha(Theme.text, 0.30)
                            }

                            Image {
                                id: thumbImg
                                anchors.fill: parent
                                anchors.margins: 4
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                cache: false
                                smooth: true
                                mipmap: true
                                sourceSize: Qt.size(960, 560)
                                source: row.isImage && !row.binary && row.imgPath ? "file://" + row.imgPath : ""
                            }

                            Process {
                                command: ["python3", clipboard.scriptPath, "thumbnail", row.clipId, row.description]
                                running: row.isImage && row.binary
                                stdout: StdioCollector {
                                    onStreamFinished: {
                                        const path = text.trim();
                                        if (path) thumbImg.source = "file://" + path;
                                    }
                                }
                            }

                            Rectangle {
                                visible: row.imageCount > 1
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 6
                                width: multiTxt.implicitWidth + 12
                                height: 20
                                radius: 10
                                color: Qt.alpha(clipboard.stageSurface, 0.88)

                                MLabel {
                                    id: multiTxt
                                    anchors.centerIn: parent
                                    font.pixelSize: 10
                                    weightAxis: 580
                                    tabular: true
                                    text: "+" + (row.imageCount - 1)
                                }
                            }

                            Rectangle {
                                anchors.fill: parent
                                visible: row.copied
                                color: Qt.alpha(clipboard.stageSurface, 0.78)

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Matus.MatusIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "check_circle"
                                        fill: 1
                                        font.pixelSize: 18
                                        color: clipboard.tone.accent
                                    }

                                    MLabel {
                                        anchors.verticalCenter: parent.verticalCenter
                                        font.pixelSize: 13
                                        weightAxis: 580
                                        color: Theme.text
                                        text: "Copied"
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            Layout.leftMargin: 4
                            Layout.rightMargin: 2
                            spacing: 6

                            Matus.MatusIcon {
                                Layout.alignment: Qt.AlignVCenter
                                text: row.isPinned ? "push_pin" : "image"
                                fill: (row.selected || row.isPinned) ? 1 : 0
                                font.pixelSize: 15
                                color: (row.selected || row.isPinned) ? clipboard.tone.accent : Theme.subtext
                            }

                            MLabel {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                text: row.imgPath ? (row.title + (row.subtitle !== "" ? " · " + row.subtitle : "")) : (row.subtitle || row.title)
                                font.pixelSize: 11
                                weightAxis: 480
                                tabular: true
                                color: row.selected ? Theme.text : Theme.subtext
                                elide: Text.ElideRight
                            }

                            Row {
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 2

                                ActionGlyphButton {
                                    visible: row.hot && /^\d+$/.test(row.clipId)
                                    iconName: "open_in_full"
                                    onTriggered: {
                                        rows.currentIndex = row.index;
                                        clipboard.openPreview();
                                    }
                                }

                                ActionGlyphButton {
                                    visible: row.hot || row.isPinned
                                    iconName: "push_pin"
                                    filled: row.isPinned
                                    iconColor: row.isPinned ? clipboard.tone.accent : Theme.subtext
                                    hoverIconColor: row.isPinned ? clipboard.tone.accent : Theme.text
                                    btnEnabled: !mutation.running
                                    onTriggered: clipboard.changeHistory("pin", row.clipId, row.description)
                                }

                                ActionGlyphButton {
                                    visible: row.hot
                                    iconName: "delete"
                                    hoverIconColor: clipboard.errorColor
                                    hoverBg: Qt.alpha(clipboard.errorColor, 0.16)
                                    btnEnabled: !mutation.running
                                    onTriggered: clipboard.changeHistory("delete", row.clipId)
                                }
                            }
                        }
                    }

                    // TEXT / CODE / URL / FILE / COLOR CLIP: Compact crisp row
                    RowLayout {
                        visible: !row.isImage
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 10

                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            radius: row.type === "color" ? 10 : 16
                            color: row.type === "color"
                                ? row.title
                                : (row.selected ? clipboard.tone.accent : clipboard.darkWell)

                            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                            Matus.MatusIcon {
                                anchors.fill: parent
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                visible: row.type !== "color"
                                text: row.icon
                                font.pixelSize: 16
                                fill: row.selected ? 1 : 0
                                color: row.selected ? clipboard.tone.onAccent : Theme.subtext
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: row.title || row.description
                                textFormat: Text.PlainText
                                color: Theme.text
                                font.family: ["code", "cmd", "json", "color"].includes(row.type) ? Theme.fontFamilyNerd : "Google Sans Flex"
                                font.pixelSize: ["code", "cmd", "json", "color"].includes(row.type) ? 12 : 13
                                font.weight: Font.Normal
                                renderType: Text.NativeRendering
                                font.hintingPreference: Font.PreferNoHinting
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }

                            MLabel {
                                Layout.fillWidth: true
                                visible: row.subtitle !== ""
                                text: row.subtitle
                                textFormat: Text.PlainText
                                font.pixelSize: 10
                                weightAxis: 480
                                tabular: true
                                color: Theme.subtext
                                elide: Text.ElideRight
                            }
                        }

                        Row {
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 2

                            ActionGlyphButton {
                                visible: row.hot && /^\d+$/.test(row.clipId) && !row.copied
                                iconName: "visibility"
                                onTriggered: {
                                    rows.currentIndex = row.index;
                                    clipboard.openPreview();
                                }
                            }

                            ActionGlyphButton {
                                visible: (row.hot || row.isPinned) && !row.copied
                                iconName: "push_pin"
                                filled: row.isPinned
                                iconColor: row.isPinned ? clipboard.tone.accent : Theme.subtext
                                hoverIconColor: row.isPinned ? clipboard.tone.accent : Theme.text
                                btnEnabled: !mutation.running
                                onTriggered: clipboard.changeHistory("pin", row.clipId, row.description)
                            }

                            ActionGlyphButton {
                                visible: row.hot && !row.copied
                                iconName: "delete"
                                hoverIconColor: clipboard.errorColor
                                hoverBg: Qt.alpha(clipboard.errorColor, 0.16)
                                btnEnabled: !mutation.running
                                onTriggered: clipboard.changeHistory("delete", row.clipId)
                            }

                            Rectangle {
                                visible: row.copied
                                anchors.verticalCenter: parent.verticalCenter
                                width: copiedBadgeTxt.implicitWidth + 16
                                height: 24
                                radius: 12
                                color: clipboard.tone.accent

                                MLabel {
                                    id: copiedBadgeTxt
                                    anchors.centerIn: parent
                                    font.pixelSize: 11
                                    weightAxis: 540
                                    color: clipboard.tone.onAccent
                                    text: "Copied"
                                }
                            }
                        }
                    }
                }
            }

            // Empty / Loading / Error state
            Column {
                visible: results.count === 0
                anchors.centerIn: parent
                spacing: 8

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 44
                    height: 44
                    radius: 22
                    color: Qt.alpha(clipboard.failure ? clipboard.errorColor : clipboard.tone.accent, 0.14)

                    Matus.MatusIcon {
                        anchors.fill: parent
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: clipboard.failure ? "error" : (clipboard.filter === "image" ? "image" : (clipboard.filter === "code" ? "code" : "content_paste_off"))
                        font.pixelSize: 22
                        color: clipboard.failure ? clipboard.errorColor : clipboard.tone.accent
                    }
                }

                MLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    font.pixelSize: 13
                    weightAxis: 460
                    color: Theme.subtext
                    text: !clipboard.loaded && !clipboard.failure ? "Loading clipboard…"
                        : clipboard.failure ? "Clipboard unavailable"
                        : search.text.trim() || clipboard.filter !== "all" ? "No matching items" : "Clipboard history is empty"
                }
            }
        }

        MLabel {
            Layout.fillWidth: true
            visible: clipboard.failure !== ""
            text: clipboard.failure
            font.pixelSize: 11
            weightAxis: 540
            color: clipboard.errorColor
        }
    }

    // Expanded Preview View (720 x 500, solid surface)
    ColumnLayout {
        visible: clipboard.previewOpen
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12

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
                bgColor: clipboard.cardSurface
                hoverColor: Qt.alpha(clipboard.tone.accent, 0.22)
                iconColor: Theme.alpha(Theme.text, 0.85)
                hoverIconColor: Theme.text
                rippleColor: clipboard.tone.accent
                onClicked: clipboard.closePreview()
            }

            MLabel {
                Layout.fillWidth: true
                text: clipboard.previewItem?.isImage || clipboard.previewImages.length ? "Image preview" : "Text preview"
                font.pixelSize: 15
                weightAxis: 520
            }

            Row {
                visible: clipboard.previewImages.length > 1
                spacing: 6

                ActionGlyphButton {
                    iconName: "chevron_left"
                    restBg: clipboard.darkWell
                    btnEnabled: clipboard.previewImageIndex > 0
                    opacity: btnEnabled ? 1.0 : 0.35
                    onTriggered: {
                        clipboard.previewImageIndex--;
                        clipboard.previewImage = clipboard.previewImages[clipboard.previewImageIndex];
                    }
                }

                MLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    font.pixelSize: 12
                    weightAxis: 500
                    tabular: true
                    color: Theme.subtext
                    text: (clipboard.previewImageIndex + 1) + " / " + clipboard.previewImages.length
                }

                ActionGlyphButton {
                    iconName: "chevron_right"
                    restBg: clipboard.darkWell
                    btnEnabled: clipboard.previewImageIndex < clipboard.previewImages.length - 1
                    opacity: btnEnabled ? 1.0 : 0.35
                    onTriggered: {
                        clipboard.previewImageIndex++;
                        clipboard.previewImage = clipboard.previewImages[clipboard.previewImageIndex];
                    }
                }
            }

            MatusCtrl.MatusExpressiveButton {
                Layout.preferredHeight: 32
                buttonHeight: 32
                fixedRounding: true
                fixedRadius: 16
                horizontalPadding: 14
                fontSize: 12
                fontWeightAxis: 480
                iconSize: 15
                iconName: "content_copy"
                text: "Copy"
                active: true
                onClicked: if (clipboard.previewItem) clipboard.copyClip(clipboard.previewItem.clipId)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 16
            color: (clipboard.previewImage !== "") ? clipboard.stageSurface : clipboard.cardSurface
            clip: true

            Image {
                anchors.fill: parent
                anchors.margins: 14
                visible: clipboard.previewImage !== ""
                source: clipboard.previewImage
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
                smooth: true
            }

            Controls.ScrollView {
                anchors.fill: parent
                anchors.margins: 14
                visible: clipboard.previewImage === "" && (!clipboard.previewItem || !clipboard.previewItem.isImage || clipboard.previewText !== "")
                clip: true

                Controls.TextArea {
                    text: clipboard.previewText
                    textFormat: TextEdit.PlainText
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    color: Theme.text
                    font.family: "Google Sans Flex"
                    font.pixelSize: 13
                    renderType: Text.NativeRendering
                    background: null
                }
            }
        }
    }
}
