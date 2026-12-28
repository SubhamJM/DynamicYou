pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import qs
import "./wallhaven"

FocusScope {
    id: shelf
    focus: true

    property var selected: []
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
    readonly property var batchMeta: {
        let img = 0, vid = 0, aud = 0, arc = 0;
        for (const u of batch) {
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
            acts.push({ id: "compress-img", label: "Reduce image" });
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

    function path(url: string): string { return decodeURIComponent(String(url).slice(7)) }

    function toggle(url: string): void {
        selected = selected.includes(url) ? selected.filter(item => item !== url) : selected.concat(url);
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
        convertProc.payload = { paths: batch.map(u => path(u)) };
        convertProc.lastOutput = "";
        convertProc.command = ["python3", convertScript, action];
        convertProc.running = true;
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
        if (phone.enqueue(items)) setFeedback("Queued for " + (phone.device.name || "phone"), false);
        else setFeedback(phone.error || "Phone queue busy", true);
    }

    onFilesChanged: {
        confirming = false;
        selected = selected.filter(item => files.includes(item));
    }
    onSelectedChanged: confirming = false

    Connections {
        target: root
        function onActiveModeChanged(): void {
            shelf.confirming = false;
            shelf.selected = [];
            if (root.activeMode !== "shelf") {
                picker.close();
                shelf.stopQrShare();
            }
        }
    }

    Keys.onEscapePressed: event => {
        if (qrOpen) {
            stopQrShare();
            event.accepted = true;
        }
    }

    Keys.onPressed: event => {
        if (event.matches(StandardKey.SelectAll)) {
            selected = files.slice();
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
        stdinEnabled: true
        stdout: StdioCollector {
            onStreamFinished: convertProc.lastOutput = text
        }
        onStarted: {
            write(JSON.stringify(payload) + "\n");
            payload = null;
        }
        onExited: code => {
            Qt.callLater(() => {
                shelf.busyLabel = "";
                try {
                    const res = JSON.parse(convertProc.lastOutput.trim() || "{}");
                    if (code === 0 && res.status === "ok") {
                        if (Array.isArray(res.outputs) && res.outputs.length > 0) {
                            root.addShelfFiles(res.outputs, false);
                        }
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

    Timer { id: clearFeedback; interval: 2800; onTriggered: { shelf.feedback = ""; shelf.feedbackFailed = false } }
    Timer { id: qrCopyReset; interval: 1600; onTriggered: shelf.qrCopied = false }

    component Label: Text {
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        color: Theme.text
        textFormat: Text.PlainText
        elide: Text.ElideMiddle
    }

    component Symbol: Label {
        font.family: Theme.fontFamilyIcon
        font.variableAxes: ({ "FILL": 1 })
        font.pixelSize: 22
        color: Theme.accent
    }

    component ActionChip: AbstractButton {
        id: chip
        property string label: ""
        property bool accent: false
        implicitHeight: 32
        implicitWidth: chipTxt.implicitWidth + 16
        padding: 0
        hoverEnabled: true
        opacity: enabled ? 1 : 0.42
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle {
            radius: 12
            color: chip.accent ? Qt.alpha(Theme.accent, chip.hovered ? 0.28 : 0.18)
                : (chip.down ? Qt.alpha(Theme.accent, 0.22) : chip.hovered ? Qt.alpha(Theme.text, 0.12) : Qt.alpha(Theme.text, 0.065))
            border.width: chip.accent ? 1 : 0
            border.color: Qt.alpha(Theme.accent, 0.35)
            Behavior on color { ColorAnimation { duration: 110 } }
        }
        contentItem: Text {
            id: chipTxt
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: chip.label
            font.family: "Google Sans Flex"
            font.pixelSize: 12
            font.weight: Font.Normal
            color: chip.accent ? Theme.accent : (chip.hovered ? Theme.text : Theme.subtext)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            VectorIcon { name: "inventory_2"; size: 20; ink: Theme.accent }
            Label { text: "File Shelf"; font.pixelSize: 18; font.weight: Font.Normal }
            Label {
                Layout.fillWidth: true
                color: Theme.subtext
                text: shelf.files.length ? "·  " + shelf.files.length : ""
            }
            IslandButton { text: "Add files"; active: true; onClicked: picker.open() }
            IslandButton { iconName: "close"; Accessible.name: "Close shelf"; onClicked: root.collapseToIdle() }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !shelf.files.length
            radius: 16
            color: Theme.glassLow
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 8
                VectorIcon { Layout.alignment: Qt.AlignHCenter; name: "move_to_inbox"; size: 42; ink: Theme.accent }
                Label { Layout.alignment: Qt.AlignHCenter; text: "Drop files on the bar"; font.pixelSize: 18; font.weight: Font.Normal }
                Label { Layout.alignment: Qt.AlignHCenter; text: "Convert, zip, QR-share, or drag out to any app."; color: Theme.subtext; font.pixelSize: 12 }
            }
        }

        GridView {
            id: grid
            visible: shelf.files.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: shelf.files
            cellWidth: width / 3
            cellHeight: height / 2
            boundsBehavior: Flickable.StopAtBounds
            onCountChanged: if (count) positionViewAtBeginning()
            delegate: Item {
                id: tile
                required property string modelData
                readonly property string name: shelf.path(modelData).split("/").filter(Boolean).pop() || "/"
                readonly property string ext: name.includes(".") ? name.split(".").pop().toLowerCase() : ""
                readonly property bool chosen: shelf.selected.includes(modelData)
                readonly property var urls: chosen ? shelf.selected : [modelData]
                width: grid.cellWidth
                height: grid.cellHeight
                Rectangle {
                    id: face
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: 14
                    color: tile.chosen ? Qt.tint(Theme.glassCard, Qt.alpha(Theme.accent, 0.18))
                        : hover.hovered ? Theme.glassHigh : Theme.glassLow
                    Behavior on color { ColorAnimation { duration: 120 } }
                    HoverHandler { id: hover; cursorShape: Qt.OpenHandCursor }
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
                    Image {
                        id: preview
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        anchors.topMargin: 8
                        width: parent.width - 72
                        height: parent.height - 42
                        asynchronous: true
                        sourceSize: Qt.size(260, 150)
                        fillMode: Image.PreserveAspectFit
                        autoTransform: true
                        source: /^(png|jpe?g|gif|webp|bmp|avif)$/.test(tile.ext) ? tile.modelData : ""
                    }
                    Column {
                        anchors.centerIn: preview
                        visible: preview.status !== Image.Ready
                        spacing: 3
                        VectorIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: /^(zip|gz|tgz|tar|rar|7z)$/.test(tile.ext)
                            name: "folder_zip"
                            size: 28
                            ink: Theme.accent
                        }
                        Symbol {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: !/^(zip|gz|tgz|tar|rar|7z)$/.test(tile.ext)
                            font.pixelSize: 28
                            text: /^(mp4|mkv|webm|mov)$/.test(tile.ext) ? "movie"
                                : /^(mp3|ogg|flac|wav|opus)$/.test(tile.ext) ? "music_note"
                                : tile.ext ? "description" : "folder"
                        }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: tile.ext.slice(0, 8).toUpperCase(); font.pixelSize: 10; color: Theme.subtext }
                    }
                    Label {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 8
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 20
                        font.pixelSize: 12
                        text: tile.name
                        horizontalAlignment: Text.AlignHCenter
                    }
                    VectorIcon { x: 8; y: 8; size: 17; ink: Theme.accent; visible: tile.chosen; name: "check_circle" }
                    GalleryButton {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 3
                        visible: hover.hovered || hovered
                        iconName: "close"
                        quiet: true
                        tooltip: "Remove from shelf"
                        onClicked: shelf.remove([tile.modelData])
                    }
                }
            }
        }

        // Contextual Quick-Convert & Archive Bar
        Rectangle {
            visible: shelf.files.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            radius: 11
            color: Qt.alpha(Theme.text, 0.045)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 6
                spacing: 5

                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    id: actionStrip
                    contentWidth: actionRow.implicitWidth
                    flickableDirection: Flickable.HorizontalFlick
                    WheelHandler {
                        onWheel: event => {
                            const pixels = event.pixelDelta.y || event.pixelDelta.x || (event.angleDelta.y || event.angleDelta.x) / 2;
                            actionStrip.contentX = Math.max(0, Math.min(actionStrip.contentWidth - actionStrip.width, actionStrip.contentX - pixels));
                        }
                    }
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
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

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 16
                    color: Qt.alpha(Theme.text, 0.12)
                }

                ActionChip {
                    visible: !!root.phoneBridge?.sharing
                    label: "Phone"
                    accent: true
                    enabled: !shelf.isBusy && !root.phoneBridge.busy
                    onClicked: shelf.sendToPhone()
                }

                AbstractButton {
                    Layout.preferredHeight: 32
                    Layout.preferredWidth: qrBtnRow.implicitWidth + 12
                    padding: 0
                    hoverEnabled: true
                    enabled: !shelf.isBusy && !qrProc.running && shelf.batch.length === 1
                    Accessible.name: "Share one file via QR code"
                    ToolTip.visible: hovered
                    ToolTip.text: "Share one file over local HTTP for up to 10 minutes"
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: shelf.startQrShare()
                    background: Rectangle {
                        radius: 8
                        color: parent.hovered ? Qt.alpha(Theme.accent, 0.24) : Qt.alpha(Theme.accent, 0.14)
                    }
                    contentItem: Item {
                        RowLayout {
                            id: qrBtnRow
                            anchors.centerIn: parent
                            spacing: 4
                            VectorIcon { name: "qr_code"; size: 13; ink: Theme.accent }
                            Text {
                                text: "QR"
                                font.family: "Google Sans Flex"
                                font.pixelSize: 12
                                font.weight: Font.Normal
                                color: Theme.accent
                            }
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            spacing: 8
            Label {
                Layout.fillWidth: true
                color: shelf.feedbackFailed ? Theme.error : (shelf.busyLabel !== "" ? Theme.accent : Theme.subtext)
                font.pixelSize: 12
                text: shelf.busyLabel || shelf.feedback
                    || (shelf.selected.length ? shelf.selected.length === 1 ? "1 selected" : shelf.selected.length + " selected · QR needs one file"
                        : shelf.files.length ? "Select one file for QR · Scroll for more" : "Temporary until shell restart  ·  Originals stay in place")
            }
            GalleryButton {
                visible: shelf.files.length > 0
                text: shelf.selected.length ? "Deselect" : "Select all"
                quiet: true
                onClicked: shelf.selected = shelf.selected.length ? [] : shelf.files.slice()
            }
            GalleryButton {
                visible: shelf.files.length > 0
                text: "Copy paths"
                enabled: !copyPaths.running
                onClicked: {
                    copyPaths.payload = shelf.batch.map(url => shelf.path(url)).join("\n");
                    copyPaths.stdinEnabled = true;
                    copyPaths.running = true;
                }
            }
            GalleryButton {
                visible: shelf.files.length > 0
                text: shelf.confirming ? "Confirm clear" : shelf.selected.length ? "Remove" : "Clear shelf"
                onClicked: {
                    if (shelf.selected.length || shelf.confirming) shelf.remove(shelf.batch);
                    else shelf.confirming = true;
                }
            }
        }
    }

    // Inline Ephemeral QR LAN Share Overlay
    Rectangle {
        anchors.fill: parent
        visible: shelf.qrOpen
        color: Qt.rgba(0.05, 0.06, 0.08, 0.88)
        radius: 22
        z: 20

        MouseArea {
            anchors.fill: parent
            onClicked: shelf.stopQrShare()
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 56, 360)
            height: qrCol.implicitHeight + 28
            radius: 18
            color: Theme.m3.surface_container_high
            border.width: 1
            border.color: Qt.alpha(Theme.accent, 0.25)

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
                    VectorIcon { name: "qr_code"; size: 18; ink: Theme.accent }
                    Label {
                        Layout.fillWidth: true
                        text: shelf.qrName + (shelf.qrSize ? "  ·  " + shelf.qrSize : "")
                        font.weight: Font.Normal
                        font.pixelSize: 13
                    }
                    IslandButton { iconName: "close"; Accessible.name: "Stop sharing"; onClicked: shelf.stopQrShare() }
                }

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
                    Label {
                        anchors.centerIn: parent
                        visible: shelf.qrImage === ""
                        text: "Starting…"
                        color: "#333333"
                        font.pixelSize: 12
                    }
                }

                Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: shelf.qrUrl ? "Local HTTP · Anyone with the link · 10 min" : "Preparing local link…"
                    color: Theme.subtext
                    font.family: "Google Sans Flex"
                    font.pixelSize: 10
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    GalleryButton {
                        Layout.fillWidth: true
                        text: shelf.qrCopied ? "Copied" : "Copy link"
                        enabled: shelf.qrUrl !== ""
                        onClicked: {
                            Quickshell.clipboardText = shelf.qrUrl;
                            shelf.qrCopied = true;
                            qrCopyReset.restart();
                        }
                    }
                    GalleryButton {
                        Layout.fillWidth: true
                        primary: true
                        text: "Stop & close"
                        onClicked: shelf.stopQrShare()
                    }
                }
            }
        }
    }
}
