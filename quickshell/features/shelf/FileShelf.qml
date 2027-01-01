pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import qs
import "../../modules/matusnip" as Matus

FocusScope {
    id: shelf
    focus: true

    property var selected: []
    property var fileMeta: ({})
    property bool confirming: false
    property string feedback: ""
    property bool feedbackFailed: false
    property string busyLabel: ""
    property bool qrOpen: false
    property string qrUrl: ""
    property string qrImage: ""
    property string qrName: ""
    property string qrSize: ""
    property bool qrCopied: false

    readonly property string convertScript: Quickshell.shellPath("scripts/shelf_convert.py")
    readonly property var files: root.shelfFiles
    readonly property var batch: selected.length ? selected : files
    readonly property bool isBusy: convertProc.running
    readonly property bool dragOverShelf: typeof root !== "undefined" && !!root.shelfDragOver
    readonly property var batchMeta: {
        let img = 0, vid = 0, aud = 0, arc = 0;
        for (const u of batch) {
            if (isDirPath(u)) continue;
            const p = path(u).toLowerCase();
            if (/\.(png|jpe?g|webp|bmp|gif|avif|tiff)$/.test(p)) img++;
            else if (/\.(mp4|mkv|webm|mov|avi|m4v)$/.test(p)) vid++;
            else if (/\.(mp3|ogg|opus|flac|wav|m4a|aac)$/.test(p)) aud++;
            else if (/\.(zip|tar|gz|tgz|bz2|xz|7z|rar|zst)$/.test(p)) arc++;
        }
        return { img, vid, aud, arc, total: batch.length };
    }
    readonly property var quickActions: {
        const m = batchMeta;
        if (m.total === 0) return [];
        const acts = [];
        if (m.img > 0) {
            acts.push({ id: "to-webp", label: "WebP" });
            acts.push({ id: "compress-img", label: "Reduce" });
            acts.push({ id: "to-png", label: "PNG" });
            acts.push({ id: "to-jpg", label: "JPG" });
            acts.push({ id: "strip-meta", label: "Strip EXIF" });
        }
        if (m.vid > 0) {
            acts.push({ id: "to-mp4", label: "MP4" });
            acts.push({ id: "compress-vid", label: "Reduce video" });
            acts.push({ id: "to-gif", label: "GIF · 20s" });
            acts.push({ id: "to-mp3", label: "Audio MP3" });
        }
        if (m.aud > 0) {
            if (!m.vid) acts.push({ id: "to-mp3", label: "MP3" });
            acts.push({ id: "to-ogg", label: "OGG" });
            acts.push({ id: "to-wav", label: "WAV" });
        }
        if (m.arc > 0) acts.push({ id: "extract", label: "Extract" });
        acts.push({ id: "archive-zip", label: "Zip" });
        acts.push({ id: "archive-targz", label: "tar.gz" });
        return acts;
    }

    function path(url: string): string { return decodeURIComponent(String(url).slice(7)); }

    function metaTextFor(url: string, ext: string): string {
        const info = shelf.fileMeta[path(url)];
        if (info && info.exists) {
            if (info.isDir)
                return info.sizeText || "Folder";
            if (info.sizeText)
                return ext ? (ext.slice(0, 6).toUpperCase() + " · " + info.sizeText) : info.sizeText;
        }
        return ext ? ext.slice(0, 8).toUpperCase() : "Item";
    }

    function isDirPath(url: string): bool {
        const info = shelf.fileMeta[path(url)];
        return !!(info && info.isDir);
    }

    // A drop can fire several list changes in one frame. Coalesce them.
    Timer { id: statDelay; interval: 60; onTriggered: shelf.readStats() }

    function refreshStats(): void {
        statDelay.restart();
    }

    function copyBatch(): void {
        if (copyPaths.running || !batch.length) return;
        copyPaths.payload = batch.map(url => shelf.path(url)).join("\n");
        copyPaths.stdinEnabled = true;
        copyPaths.running = true;
    }

    function readStats(): void {
        if (!shelf.files.length) {
            shelf.fileMeta = ({});
            statProc.running = false;
            return;
        }
        statProc.running = false;
        statProc.payload = { paths: shelf.files.map(u => path(u)) };
        statProc.lastOutput = "";
        statProc.stdinEnabled = true;
        statProc.command = ["python3", convertScript, "stat"];
        statProc.running = true;
    }

    function toggle(url: string): void {
        selected = selected.includes(url)
            ? selected.filter(item => item !== url)
            : selected.concat(url);
    }

    function remove(urls: var): void {
        root.shelfFiles = files.filter(item => !urls.includes(item));
    }

    function setFeedback(msg: string, failed = false): void {
        feedback = msg;
        feedbackFailed = failed;
        clearFeedback.restart();
    }

    function runConvert(action: string, label: string): void {
        if (isBusy || !batch.length) return;
        busyLabel = label + "…";
        feedback = "";
        feedbackFailed = false;
        convertProc.cancelled = false;
        convertProc.payload = { paths: batch.map(u => path(u)) };
        convertProc.lastOutput = "";
        convertProc.stdinEnabled = true;
        convertProc.command = ["python3", convertScript, action];
        convertProc.running = true;
    }

    function cancelConvert(): void {
        if (!convertProc.running) return;
        convertProc.cancelled = true;
        convertProc.running = false;
        busyLabel = "";
        setFeedback("Cancelled", false);
    }

    function startQrShare(): void {
        if (batch.length !== 1 || qrProc.running) return;
        stopQrShare();
        const targetPath = path(batch[0]);
        qrUrl = "";
        qrImage = "";
        qrName = targetPath.split("/").filter(Boolean).pop() || "file";
        qrSize = "";
        qrCopied = false;
        qrOpen = true;
        qrProc.command = ["python3", convertScript, "qr-serve", targetPath];
        qrProc.running = true;
    }

    function stopQrShare(): void {
        qrOpen = false;
        qrProc.running = false;
        qrUrl = "";
        qrImage = "";
        qrCopied = false;
    }

    function sendToPhone(): void {
        if (!batch.length || !root.phoneBridge?.device?.online) return;
        const phone = root.phoneBridge;
        if (!phone.sharing) return;
        const items = batch.map(u => ({ kind: "url", value: String(u) }));
        if (phone.enqueue(items))
            setFeedback("Queued for " + (phone.device.name || "phone"), false);
        else
            setFeedback(phone.error || "Phone queue busy", true);
    }

    onFilesChanged: {
        confirming = false;
        confirmTimer.stop();
        selected = selected.filter(item => files.includes(item));
        refreshStats();
    }
    onSelectedChanged: {
        confirming = false;
        confirmTimer.stop();
    }
    onConfirmingChanged: {
        if (confirming)
            confirmTimer.restart();
        else
            confirmTimer.stop();
    }
    Component.onCompleted: refreshStats()

    Connections {
        target: root
        function onActiveModeChanged(): void {
            shelf.confirming = false;
            shelf.selected = [];
            if (root.activeMode !== "shelf") {
                picker.close();
                shelf.stopQrShare();
            } else {
                shelf.refreshStats();
            }
        }
    }

    Keys.onEscapePressed: event => {
        event.accepted = true;
        if (qrOpen)
            stopQrShare();
        else if (confirming)
            confirming = false;
        else if (selected.length > 0)
            selected = [];
        else
            root.navigateBack();
    }

    Keys.onPressed: event => {
        if (qrOpen) return;
        if (event.matches(StandardKey.Copy) && batch.length) {
            copyBatch();
            event.accepted = true;
        } else if (event.matches(StandardKey.SelectAll)) {
            selected = files.slice();
            event.accepted = true;
        } else if ((event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) && !qrOpen && selected.length > 0) {
            remove(selected.slice());
            event.accepted = true;
        }
    }

    FileDialog {
        id: picker
        fileMode: FileDialog.OpenFiles
        title: "Add to File Shelf"
        onAccepted: root.addShelfFiles(selectedFiles)
    }

    Process {
        id: statProc
        property var payload: null
        property string lastOutput: ""
        stdinEnabled: true
        stdout: StdioCollector {
            onStreamFinished: statProc.lastOutput = text
        }
        onStarted: {
            if (payload)
                write(JSON.stringify(payload) + "\n");
            payload = null;
            stdinEnabled = false;
        }
        onExited: code => {
            if (code !== 0) return;
            try {
                const res = JSON.parse(statProc.lastOutput.trim() || "{}");
                if (res.status === "ok" && Array.isArray(res.items)) {
                    const next = {};
                    for (const item of res.items) {
                        if (item && item.path)
                            next[item.path] = item;
                    }
                    shelf.fileMeta = next;
                }
            } catch (_) {}
        }
    }

    Process {
        id: copyPaths
        property string payload: ""
        command: ["wl-copy", "--type", "text/plain;charset=utf-8"]
        stdinEnabled: true
        onStarted: {
            write(payload);
            stdinEnabled = false;
        }
        onExited: code => {
            payload = "";
            shelf.setFeedback(code === 0 ? "Paths copied" : "Copy failed", code !== 0);
        }
    }

    Process {
        id: convertProc
        property var payload: null
        property string lastOutput: ""
        property bool cancelled: false
        stdinEnabled: true
        stdout: StdioCollector {
            onStreamFinished: convertProc.lastOutput = text
        }
        onStarted: {
            if (payload)
                write(JSON.stringify(payload) + "\n");
            payload = null;
            stdinEnabled = false;
        }
        onExited: code => {
            const wasCancelled = convertProc.cancelled;
            convertProc.cancelled = false;
            if (wasCancelled) return;
            Qt.callLater(() => {
                shelf.busyLabel = "";
                try {
                    const res = JSON.parse(convertProc.lastOutput.trim() || "{}");
                    if (code === 0 && res.status === "ok") {
                        if (Array.isArray(res.outputs) && res.outputs.length > 0)
                            root.addShelfFiles(res.outputs, false);
                        shelf.setFeedback(res.message || "Done", !!res.failures?.length);
                    } else {
                        shelf.setFeedback(res.message || "Conversion failed", true);
                    }
                } catch (_) {
                    shelf.setFeedback(code === 0 ? "Done" : "Conversion failed", code !== 0);
                }
            });
        }
    }

    Process {
        id: qrProc
        onExited: code => {
            if (!shelf.qrOpen) return;
            shelf.stopQrShare();
            shelf.setFeedback(code ? "Could not share this file" : "QR link expired", code !== 0);
        }
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                if (!shelf.qrOpen) return;
                try {
                    const info = JSON.parse(line);
                    if (info.status === "ready") {
                        shelf.qrUrl = info.url || "";
                        shelf.qrImage = info.qr || "";
                        shelf.qrName = info.name || shelf.qrName;
                        shelf.qrSize = info.size || "";
                    } else if (info.status === "error") {
                        shelf.stopQrShare();
                        shelf.setFeedback(info.message || "QR share failed", true);
                    }
                } catch (_) {}
            }
        }
    }

    Timer { id: clearFeedback; interval: 2800; onTriggered: { shelf.feedback = ""; shelf.feedbackFailed = false; } }
    Timer { id: qrCopyReset; interval: 1600; onTriggered: shelf.qrCopied = false }
    Timer { id: confirmTimer; interval: 4000; onTriggered: shelf.confirming = false }

    // Unified Shared Motion Contract primitives (y: 0, 140ms OutCubic, zero static colors)
    component PillButton: Rectangle {
        id: pill
        property string text: ""
        property string iconName: ""
        property bool primary: false
        property bool accentTonal: false
        property bool danger: false
        property real btnHeight: 32
        property real hPad: 13

        signal clicked

        height: btnHeight
        implicitHeight: btnHeight
        implicitWidth: pillRow.implicitWidth + hPad * 2
        radius: (pill.enabled && pillArea.containsPress) ? 11 : btnHeight / 2
        color: {
            if (!pill.enabled)
                return Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.10);
            if (pill.danger)
                return Matus.Theming.error;
            if (pill.primary)
                return Theme.accent;
            if (pill.accentTonal)
                return Theme.primaryContainer;
            return Matus.Theming.surfaceContainerHigh;
        }
        readonly property color fg: {
            if (!pill.enabled)
                return Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.48);
            if (pill.danger)
                return Matus.Theming.errorOn;
            if (pill.primary)
                return Theme.onAccent;
            if (pill.accentTonal)
                return Theme.fgPrimaryContainer;
            return Matus.Theming.surfaceOn;
        }
        scale: (pill.enabled && pillArea.containsPress) ? 0.97 : 1.0
        transformOrigin: Item.Center
        Accessible.role: Accessible.Button
        Accessible.name: pill.text
        Accessible.onPressAction: if (pill.enabled) pill.clicked()

        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Behavior on radius { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

        Rectangle {
            anchors.fill: parent
            radius: pill.radius
            color: Matus.Theming.withAlpha(
                pill.fg,
                pill.enabled ? (pillArea.containsPress ? 0.12 : (pillArea.containsMouse ? 0.08 : 0)) : 0
            )
            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
        }

        Matus.MatusRipple {
            id: pillRipple
            anchors.fill: parent
            cornerRadius: pill.radius
            enabled: pill.enabled
            rippleColor: pill.fg
        }

        Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: 6
            z: 1

            Matus.MatusIcon {
                visible: pill.iconName !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: pill.iconName
                font.pixelSize: 16
                color: pill.fg
            }

            Matus.MatusText {
                anchors.verticalCenter: parent.verticalCenter
                text: pill.text
                size: 13
                weight: Matus.MatusText.Weight.DemiBold
                axes: ({ "wght": 550, "opsz": 13 })
                color: pill.fg
            }
        }

        MouseArea {
            id: pillArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: pill.enabled
            cursorShape: pill.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onPressed: mouse => pillRipple.triggerRipple(mouse.x, mouse.y)
            onClicked: pill.clicked()
        }
    }

    component ActionChip: Rectangle {
        id: chip
        property string label: ""
        property string iconName: ""
        property bool accent: false

        signal clicked

        height: 30
        implicitHeight: 30
        implicitWidth: chipRow.implicitWidth + 20
        radius: (chip.enabled && chipArea.containsPress) ? 10 : 15
        color: !chip.enabled
            ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.08)
            : (chip.accent ? Theme.primaryContainer : Matus.Theming.surfaceContainerHigh)
        readonly property color fg: !chip.enabled
            ? Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.42)
            : (chip.accent ? Theme.fgPrimaryContainer : Matus.Theming.surfaceOn)
        scale: (chip.enabled && chipArea.containsPress) ? 0.96 : 1.0
        transformOrigin: Item.Center
        Accessible.role: Accessible.Button
        Accessible.name: chip.label
        Accessible.onPressAction: if (chip.enabled) chip.clicked()

        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Behavior on radius { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

        Rectangle {
            anchors.fill: parent
            radius: chip.radius
            color: Matus.Theming.withAlpha(
                chip.fg,
                chip.enabled ? (chipArea.containsPress ? 0.12 : (chipArea.containsMouse ? 0.08 : 0)) : 0
            )
            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
        }

        Matus.MatusRipple {
            id: chipRipple
            anchors.fill: parent
            cornerRadius: chip.radius
            enabled: chip.enabled
            rippleColor: chip.fg
        }

        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 5
            z: 1
            Matus.MatusIcon {
                visible: chip.iconName !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: chip.iconName
                font.pixelSize: 15
                color: chip.fg
            }
            Matus.MatusText {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.label
                size: 12
                weight: chip.accent ? Matus.MatusText.Weight.DemiBold : Matus.MatusText.Weight.Medium
                axes: ({ "wght": chip.accent ? 550 : 500, "opsz": 13 })
                color: chip.fg
            }
        }

        MouseArea {
            id: chipArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: chip.enabled
            cursorShape: chip.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onPressed: mouse => chipRipple.triggerRipple(mouse.x, mouse.y)
            onClicked: chip.clicked()
        }
    }

    component CloseCircle: Item {
        id: cc
        property string iconName: "close"
        property string accessibleName: "Close"
        property bool tonal: true

        signal clicked

        width: 36
        height: 36
        implicitWidth: 36
        implicitHeight: 36
        scale: ccArea.containsPress ? 0.94 : 1.0
        transformOrigin: Item.Center
        Accessible.role: Accessible.Button
        Accessible.name: cc.accessibleName
        Accessible.onPressAction: cc.clicked()

        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        Matus.MaterialShape {
            anchors.fill: parent
            shape: ccArea.containsMouse
                ? Matus.MaterialShape.Shape.Cookie9Sided
                : Matus.MaterialShape.Shape.Circle
            color: cc.tonal
                ? (ccArea.containsPress
                    ? Matus.Theming.mix(Matus.Theming.primaryContainerOn, Matus.Theming.primaryContainer, 0.12)
                    : (ccArea.containsMouse
                        ? Matus.Theming.mix(Matus.Theming.primaryContainerOn, Matus.Theming.primaryContainer, 0.08)
                        : Matus.Theming.primaryContainer))
                : Matus.Theming.withAlpha(Matus.Theming.surfaceOn, ccArea.containsPress ? 0.14 : (ccArea.containsMouse ? 0.08 : 0))
            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
        }

        Matus.MatusRipple {
            id: ccRipple
            anchors.fill: parent
            cornerRadius: 18
            rippleColor: cc.tonal ? Matus.Theming.primaryContainerOn : Matus.Theming.surfaceOn
        }

        Matus.MatusIcon {
            anchors.centerIn: parent
            text: cc.iconName
            font.pixelSize: 16
            color: cc.tonal ? Matus.Theming.primaryContainerOn : Matus.Theming.surfaceOn
        }

        MouseArea {
            id: ccArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => ccRipple.triggerRipple(mouse.x, mouse.y)
            onClicked: cc.clicked()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        // Unified header
        RowLayout {
            Layout.fillWidth: true
            height: 36
            spacing: 10

            CloseCircle {
                iconName: "close"
                accessibleName: "Close shelf"
                onClicked: root.collapseToIdle()
            }

            Matus.MatusText {
                text: "File Shelf"
                color: Matus.Theming.surfaceOn
                size: 17
                weight: Matus.MatusText.Weight.DemiBold
                axes: ({ "wght": 550, "opsz": 18 })
                elide: Text.ElideRight
            }

            Rectangle {
                visible: shelf.files.length > 0
                height: 22
                width: countLbl.implicitWidth + 14
                radius: 11
                color: Matus.Theming.surfaceContainerHigh
                Matus.MatusText {
                    id: countLbl
                    anchors.centerIn: parent
                    text: shelf.selected.length > 0
                        ? (shelf.selected.length + " / " + shelf.files.length)
                        : String(shelf.files.length)
                    size: 11
                    weight: Matus.MatusText.Weight.DemiBold
                    axes: ({ "wght": 550, "opsz": 13 })
                    color: shelf.selected.length > 0 ? Theme.accent : Matus.Theming.surfaceVariantOn
                }
            }

            Item { Layout.fillWidth: true }

            PillButton {
                btnHeight: 32
                iconName: "add"
                text: "Add files"
                primary: true
                onClicked: picker.open()
            }
        }

        // Empty drop state
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !shelf.files.length
            radius: 16
            color: shelf.dragOverShelf
                ? Qt.tint(Theme.glassCard, Qt.alpha(Theme.accent, 0.14))
                : Theme.glassLow
            border.width: shelf.dragOverShelf ? 2 : 1
            border.color: shelf.dragOverShelf
                ? Theme.accent
                : Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.24)
            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
            Behavior on border.color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 8

                Matus.MaterialShape {
                    Layout.alignment: Qt.AlignHCenter
                    implicitSize: 64
                    shape: shelf.dragOverShelf
                        ? Matus.MaterialShape.Shape.Cookie6Sided
                        : Matus.MaterialShape.Shape.Circle
                    color: Matus.Theming.primaryContainer
                    Matus.MatusIcon {
                        anchors.centerIn: parent
                        text: "move_to_inbox"
                        font.pixelSize: 28
                        color: Matus.Theming.primaryContainerOn
                    }
                }

                Matus.MatusText {
                    Layout.alignment: Qt.AlignHCenter
                    text: shelf.dragOverShelf ? "Release to add files" : "Drop files here or on the bar"
                    size: 16
                    weight: Matus.MatusText.Weight.DemiBold
                    axes: ({ "wght": 550, "opsz": 18 })
                    color: Matus.Theming.surfaceOn
                }

                Matus.MatusText {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Convert, zip, QR-share, or drag out to any app."
                    size: 12
                    color: Matus.Theming.surfaceVariantOn
                }
            }
        }

        // File tiles grid (3x2 visible, smooth scroll + subtle bottom fade)
        Item {
            visible: shelf.files.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true

            GridView {
                id: grid
                anchors.fill: parent
                clip: true
                model: shelf.files
                cellWidth: width / 3
                cellHeight: height / 2
                boundsBehavior: Flickable.StopAtBounds
                onCountChanged: if (count) positionViewAtBeginning()

                ScrollBar.vertical: ScrollBar {
                    width: 4
                    policy: ScrollBar.AsNeeded
                    contentItem: Rectangle { radius: 2; color: Qt.alpha(Theme.text, 0.24) }
                }

                delegate: Item {
                    id: tile
                    required property string modelData
                    readonly property string name: shelf.path(modelData).split("/").filter(Boolean).pop() || "/"
                    readonly property string ext: name.includes(".") && !shelf.isDirPath(modelData)
                        ? name.split(".").pop().toLowerCase() : ""
                    readonly property bool isDir: shelf.isDirPath(modelData)
                    readonly property bool isImg: !isDir && /^(png|jpe?g|gif|webp|bmp|avif)$/.test(ext)
                    readonly property bool isArc: !isDir && /^(zip|gz|tgz|tar|bz2|xz|rar|7z|zst)$/.test(ext)
                    readonly property bool isVid: !isDir && /^(mp4|mkv|webm|mov|avi|m4v)$/.test(ext)
                    readonly property bool isAud: !isDir && /^(mp3|ogg|flac|wav|opus|m4a|aac)$/.test(ext)
                    readonly property bool chosen: shelf.selected.includes(modelData)
                    readonly property bool stacked: tile.chosen && shelf.selected.length > 1
                    readonly property var urls: chosen ? shelf.selected : [modelData]
                    width: grid.cellWidth
                    height: grid.cellHeight

                    // Subtle fanned backing cards when multiple items are selected
                    Rectangle {
                        visible: tile.stacked
                        anchors.fill: face
                        anchors.margins: 1
                        radius: 14
                        rotation: -2.4
                        opacity: 0.42
                        color: Matus.Theming.surfaceContainerHigh
                        border.width: 1
                        border.color: Qt.alpha(Theme.accent, 0.28)
                    }
                    Rectangle {
                        visible: tile.stacked
                        anchors.fill: face
                        anchors.margins: 1
                        radius: 14
                        rotation: 2.2
                        opacity: 0.28
                        color: Matus.Theming.surfaceContainerHighest
                        border.width: 1
                        border.color: Qt.alpha(Theme.accent, 0.22)
                    }

                    Rectangle {
                        id: face
                        anchors.fill: parent
                        anchors.margins: 4
                        radius: 14
                        color: tile.chosen
                            ? Qt.tint(Theme.glassCard, Qt.alpha(Theme.accent, 0.16))
                            : (hover.hovered ? Theme.glassHigh : Theme.glassLow)
                        border.width: tile.chosen ? 1.5 : 1
                        border.color: tile.chosen
                            ? Theme.accent
                            : (hover.hovered ? Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.42) : Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.18))
                        scale: grip.active ? 1.04 : 1.0
                        opacity: grip.active ? 0.88 : 1.0
                        transformOrigin: Item.Center

                        Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                        Behavior on border.color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                        HoverHandler { id: hover; cursorShape: grip.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor }
                        TapHandler { onTapped: shelf.toggle(tile.modelData) }
                        DragHandler { id: grip; target: null; acceptedButtons: Qt.LeftButton }
                        Drag.active: grip.active
                        Drag.dragType: Drag.Automatic
                        Drag.supportedActions: Qt.CopyAction
                        Drag.proposedAction: Qt.CopyAction
                        Drag.mimeData: ({ "text/uri-list": tile.urls.join("\r\n") + "\r\n" })
                        Drag.imageSource: preview.status === Image.Ready ? preview.source : Quickshell.iconPath("text-x-generic")
                        Drag.imageSourceSize: Qt.size(64, 64)
                        Drag.hotSpot: Qt.point(24, 24)

                        // Large crisp thumbnail / category icon
                        Item {
                            id: mediaBox
                            anchors.top: parent.top
                            anchors.topMargin: 8
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            anchors.bottom: labelCol.top
                            anchors.bottomMargin: 5

                            Image {
                                id: preview
                                anchors.fill: parent
                                asynchronous: true
                                sourceSize: Qt.size(320, 180)
                                fillMode: Image.PreserveAspectFit
                                autoTransform: true
                                source: tile.isImg ? tile.modelData : ""
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                visible: preview.status !== Image.Ready
                                width: 46
                                height: 46
                                radius: 14
                                color: tile.chosen
                                    ? Matus.Theming.withAlpha(Theme.accent, 0.22)
                                    : Matus.Theming.surfaceContainerHigh

                                Matus.MatusIcon {
                                    anchors.centerIn: parent
                                    font.pixelSize: 26
                                    fill: 1
                                    color: Theme.accent
                                    text: tile.isArc ? "folder_zip"
                                        : tile.isVid ? "movie"
                                        : tile.isAud ? "music_note"
                                        : tile.isDir ? "folder"
                                        : "description"
                                }
                            }
                        }

                        // Name + live size / item-count metadata
                        Column {
                            id: labelCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            anchors.bottomMargin: 7
                            spacing: 1

                            Matus.MatusText {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideMiddle
                                size: 12
                                weight: Matus.MatusText.Weight.Medium
                                axes: ({ "wght": 500, "opsz": 13 })
                                color: Matus.Theming.surfaceOn
                                text: tile.name
                            }

                            Matus.MatusText {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                size: 10
                                color: tile.chosen ? Theme.accent : Matus.Theming.surfaceVariantOn
                                text: shelf.metaTextFor(tile.modelData, tile.ext)
                            }
                        }

                        // Selection check / multi-file stack count badge
                        Rectangle {
                            x: 7; y: 7
                            visible: tile.chosen
                            height: 20
                            width: tile.stacked ? stackBadgeLbl.implicitWidth + 12 : 20
                            radius: 10
                            color: Theme.accent

                            Matus.MatusIcon {
                                anchors.centerIn: parent
                                visible: !tile.stacked
                                text: "check"
                                font.pixelSize: 13
                                color: Theme.onAccent
                            }

                            Matus.MatusText {
                                id: stackBadgeLbl
                                anchors.centerIn: parent
                                visible: tile.stacked
                                text: String(shelf.selected.length)
                                size: 11
                                weight: Matus.MatusText.Weight.DemiBold
                                axes: ({ "wght": 600, "opsz": 13 })
                                color: Theme.onAccent
                            }
                        }

                        // Remove tile button
                        Item {
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 5
                            width: 24
                            height: 24
                            visible: hover.hovered || rmArea.containsMouse
                            scale: rmArea.containsPress ? 0.88 : 1.0
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                            Accessible.role: Accessible.Button
                            Accessible.name: "Remove from shelf"

                            Rectangle {
                                anchors.fill: parent
                                radius: 12
                                color: rmArea.containsMouse
                                    ? Matus.Theming.withAlpha(Theme.error, 0.20)
                                    : Matus.Theming.withAlpha(Matus.Theming.surfaceContainerLowest, 0.72)
                            }
                            Matus.MatusIcon {
                                anchors.centerIn: parent
                                text: "close"
                                font.pixelSize: 14
                                color: rmArea.containsMouse ? Theme.error : Matus.Theming.surfaceOn
                            }
                            MouseArea {
                                id: rmArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: shelf.remove([tile.modelData])
                            }
                        }
                    }
                }
            }

            // Soft bottom fade when grid overflows past 6 items
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 18
                visible: grid.contentHeight > grid.height + 2
                    && (grid.visibleArea.yPosition + grid.visibleArea.heightRatio) < 0.995
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: Matus.Theming.withAlpha(Matus.Theming.surface, 0.85) }
                }
            }

            // Live drop-over ring when shelf already has files
            Rectangle {
                anchors.fill: parent
                radius: 16
                visible: opacity > 0.01
                opacity: shelf.dragOverShelf ? 1 : 0
                color: Matus.Theming.withAlpha(Matus.Theming.surfaceContainerLow, 0.88)
                border.width: 2
                border.color: Theme.accent
                z: 5
                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                Column {
                    anchors.centerIn: parent
                    spacing: 6
                    Matus.MatusIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "move_to_inbox"
                        font.pixelSize: 32
                        color: Theme.accent
                    }
                    Matus.MatusText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Drop files to add"
                        size: 15
                        weight: Matus.MatusText.Weight.DemiBold
                        axes: ({ "wght": 550, "opsz": 18 })
                        color: Matus.Theming.surfaceOn
                    }
                }
            }
        }

        // Contextual Quick-Convert & Archive Bar
        Rectangle {
            visible: shelf.files.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: 42
            radius: 14
            color: Matus.Theming.surfaceContainerLow
            border.width: 1
            border.color: Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.22)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                spacing: 6

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Flickable {
                        id: actionStrip
                        anchors.fill: parent
                        contentWidth: actionRow.implicitWidth
                        flickableDirection: Flickable.HorizontalFlick
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        WheelHandler {
                            onWheel: event => {
                                const pixels = event.pixelDelta.y || event.pixelDelta.x || (event.angleDelta.y || event.angleDelta.x) / 2;
                                actionStrip.contentX = Math.max(0, Math.min(Math.max(0, actionStrip.contentWidth - actionStrip.width), actionStrip.contentX - pixels));
                            }
                        }
                        Row {
                            id: actionRow
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 5
                            Repeater {
                                model: shelf.quickActions
                                delegate: ActionChip {
                                    required property var modelData
                                    label: modelData.label
                                    enabled: !shelf.isBusy
                                    onClicked: shelf.runConvert(modelData.id, modelData.label)
                                }
                            }
                        }
                    }

                    // Soft edge scroll hints
                    Rectangle {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 22
                        visible: actionStrip.contentWidth > actionStrip.width + 2
                            && (actionStrip.contentX + actionStrip.width) < actionStrip.contentWidth - 2
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 1.0; color: Matus.Theming.surfaceContainerLow }
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 18
                    color: Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.35)
                }

                ActionChip {
                    visible: !!root.phoneBridge?.sharing
                    iconName: "send_to_mobile"
                    label: "Phone"
                    accent: true
                    enabled: !shelf.isBusy && !!root.phoneBridge && !root.phoneBridge.busy
                    onClicked: shelf.sendToPhone()
                }

                ActionChip {
                    iconName: "qr_code"
                    label: "QR"
                    accent: true
                    enabled: !shelf.isBusy && !qrProc.running && shelf.batch.length === 1
                    ToolTip.visible: qrHover.hovered
                    ToolTip.text: shelf.batch.length === 1
                        ? "Share over local HTTP for up to 10 minutes"
                        : "Select one file to share via QR"
                    HoverHandler { id: qrHover }
                    onClicked: shelf.startQrShare()
                }
            }
        }

        // Bottom status & actions row
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 8

            Matus.MatusIcon {
                visible: shelf.isBusy
                text: "progress_activity"
                font.pixelSize: 16
                color: Theme.accent
                RotationAnimator on rotation {
                    running: shelf.isBusy
                    loops: Animation.Infinite
                    from: 0
                    to: 360
                    duration: 900
                    onRunningChanged: { if (!running) rotation = 0; }
                }
            }

            Matus.MatusText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                size: 12
                color: shelf.feedbackFailed
                    ? Theme.error
                    : (shelf.busyLabel !== "" ? Theme.accent : Matus.Theming.surfaceVariantOn)
                text: shelf.busyLabel || shelf.feedback
                    || (shelf.selected.length
                        ? (shelf.selected.length === 1 ? "1 selected · Del to remove" : shelf.selected.length + " selected · Drag moves all")
                        : (shelf.files.length ? "Click to select · Drag out to any app" : "Temporary until shell restart · Originals stay in place"))
            }

            PillButton {
                visible: shelf.isBusy
                btnHeight: 30
                text: "Cancel"
                onClicked: shelf.cancelConvert()
            }

            PillButton {
                visible: shelf.files.length > 0 && !shelf.isBusy
                btnHeight: 30
                text: shelf.selected.length ? "Deselect" : "Select all"
                onClicked: shelf.selected = shelf.selected.length ? [] : shelf.files.slice()
            }

            PillButton {
                visible: shelf.files.length > 0 && !shelf.isBusy
                btnHeight: 30
                iconName: "content_copy"
                text: "Copy paths"
                enabled: !copyPaths.running
                onClicked: shelf.copyBatch()
            }

            PillButton {
                visible: shelf.files.length > 0 && !shelf.isBusy
                btnHeight: 30
                danger: shelf.confirming
                text: shelf.confirming ? "Confirm clear" : (shelf.selected.length ? "Remove" : "Clear shelf")
                onClicked: {
                    if (shelf.selected.length || shelf.confirming) shelf.remove(shelf.batch);
                    else shelf.confirming = true;
                }
            }
        }
    }

    // Animated Inline Ephemeral QR LAN Share Overlay
    Rectangle {
        id: qrScrim
        anchors.fill: parent
        visible: opacity > 0.01
        opacity: shelf.qrOpen ? 1 : 0
        color: Matus.Theming.withAlpha(Matus.Theming.scrim, 0.72)
        radius: 24
        z: 20

        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        MouseArea {
            anchors.fill: parent
            enabled: shelf.qrOpen
            onClicked: shelf.stopQrShare()
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 56, 360)
            height: qrCol.implicitHeight + 28
            radius: 18
            color: Theme.glassHigh
            border.width: 1
            border.color: Matus.Theming.withAlpha(Matus.Theming.outlineVariant, 0.38)
            scale: shelf.qrOpen ? 1.0 : 0.94
            transformOrigin: Item.Center

            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: qrCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 16
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Matus.MatusIcon { text: "qr_code"; font.pixelSize: 18; color: Theme.accent }
                    Matus.MatusText {
                        Layout.fillWidth: true
                        elide: Text.ElideMiddle
                        text: shelf.qrName + (shelf.qrSize ? "  ·  " + shelf.qrSize : "")
                        size: 13
                        weight: Matus.MatusText.Weight.DemiBold
                        axes: ({ "wght": 550, "opsz": 13 })
                        color: Matus.Theming.surfaceOn
                    }
                    CloseCircle {
                        width: 30; height: 30; implicitWidth: 30; implicitHeight: 30
                        tonal: false
                        accessibleName: "Stop sharing"
                        onClicked: shelf.stopQrShare()
                    }
                }

                // Optical high-contrast QR paper tile
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 164
                    Layout.preferredHeight: 164
                    radius: 14
                    color: "#ffffff"
                    Image {
                        anchors.fill: parent
                        anchors.margins: 8
                        source: shelf.qrImage
                        fillMode: Image.PreserveAspectFit
                        smooth: false
                    }
                    Matus.MatusText {
                        anchors.centerIn: parent
                        visible: shelf.qrImage === ""
                        text: "Starting…"
                        color: "#000000"
                        opacity: 0.6
                        size: 12
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    visible: shelf.qrUrl !== ""
                    height: 28
                    radius: 8
                    color: Matus.Theming.surfaceContainerLow
                    Matus.MatusText {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideMiddle
                        text: shelf.qrUrl
                        size: 11
                        color: Matus.Theming.surfaceVariantOn
                    }
                }

                Matus.MatusText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: shelf.qrUrl ? "Local HTTP · Anyone with the link · 10 min" : "Preparing local link…"
                    color: Matus.Theming.surfaceVariantOn
                    size: 10
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    PillButton {
                        Layout.fillWidth: true
                        btnHeight: 34
                        iconName: shelf.qrCopied ? "check" : "content_copy"
                        text: shelf.qrCopied ? "Copied" : "Copy link"
                        enabled: shelf.qrUrl !== ""
                        onClicked: {
                            Quickshell.clipboardText = shelf.qrUrl;
                            shelf.qrCopied = true;
                            qrCopyReset.restart();
                        }
                    }
                    PillButton {
                        Layout.fillWidth: true
                        btnHeight: 34
                        primary: true
                        text: "Stop & close"
                        onClicked: shelf.stopQrShare()
                    }
                }
            }
        }
    }
}
