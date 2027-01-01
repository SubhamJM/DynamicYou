pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../.."
import "../../modules/matusnip" as Matus
import "../../modules/matusctrl" as MatusCtrl

FocusScope {
    id: sorter
    anchors.fill: parent
    focus: true

    readonly property var tone: Theme.toneFor("wallpaper")
    readonly property color cAccent: tone.accent
    readonly property color cOnAccent: tone.onAccent
    readonly property color cSurface: Theme.m3.surface ?? Theme.bg
    readonly property color cTile: Matus.Theming.mix(
        Matus.Theming.surfaceContainerHighest,
        Matus.Theming.surfaceContainerHigh,
        0.55
    )
    readonly property color cTileHover: Matus.Theming.surfaceContainerHighest
    readonly property color cInk: Matus.Theming.surfaceOn
    readonly property color cMuted: Matus.Theming.surfaceVariantOn
    readonly property color cError: Theme.error
    readonly property color cOk: "#34d399"

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string library: home + "/Pictures/Wallpapers"
    readonly property bool sorting: worker.running && !reviewing
    readonly property bool browsingFolder: chooserProc.running
    property bool reviewing: false
    property bool moving: false
    property bool cancelled: false
    property bool editingPath: false
    readonly property bool busy: sorting || browsingFolder

    // Ordered chromatically so the centerpiece reads as one continuous spectrum
    property var accents: ({})
    readonly property var themes: [
        { name: "Abyss",     fallback: "#78aeeb" },
        { name: "Verdant",   fallback: "#a6c981" },
        { name: "Solstice",  fallback: "#eeb46e" },
        { name: "Crimson",   fallback: "#f08189" },
        { name: "Afterglow", fallback: "#c39bea" },
        { name: "Frost",     fallback: "#b2d6ed" }
    ].map(t => {
        const top = sorter.accents[t.name] || t.fallback;
        return { name: t.name, top: top, bottom: Qt.darker(top, 1.55) };
    })

    Process {
        running: true
        command: ["python3", NotchConfig.scriptsDir + "/theme_scanner.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text.trim()) return;
                const colors = {};
                for (const preset of JSON.parse(text)) colors[preset.rawName] = preset.accentColor;
                sorter.accents = colors;
            }
        }
    }

    property int current: 0
    property int total: 0
    property string currentFile: ""
    property string failure: ""
    property var result: null

    readonly property bool hasCounts: !!sorter.result
    readonly property bool isDone: !!sorter.result && !sorter.reviewing && !sorter.sorting
    readonly property string displayPath: {
        const p = folderPath.text.trim();
        if (sorter.home && p.startsWith(sorter.home)) return "~" + p.slice(sorter.home.length);
        return p || "Choose a folder";
    }

    Keys.onEscapePressed: (event) => {
        if (editingPath) {
            editingPath = false;
            sorter.forceActiveFocus();
        } else if (!sorting && !browsingFolder) {
            root.navigateBack();
        }
        event.accepted = true;
    }

    function openInFileManager(rawPath) {
        const path = (rawPath || "").trim().replace(/^~\//, sorter.home + "/");
        if (!path) return;
        Quickshell.execDetached([
            "sh", "-c",
            'if command -v dolphin >/dev/null 2>&1; then exec dolphin "$1"; ' +
            'elif command -v nautilus >/dev/null 2>&1; then exec nautilus "$1"; ' +
            'elif command -v thunar >/dev/null 2>&1; then exec thunar "$1"; ' +
            'else exec xdg-open "$1"; fi',
            "sh", path
        ]);
    }

    function startSorting() {
        const source = folderPath.text.trim().replace(/^~\//, sorter.home + "/");
        if (busy || source === "") return;
        editingPath = false;
        if (reviewing) {
            current = 0;
            total = result.unique_added;
            moving = true;
            reviewing = false;
            result = null;
            worker.write("move\n");
            return;
        }
        cancelled = false;
        moving = false;
        current = 0;
        total = 0;
        currentFile = "";
        failure = "";
        result = null;
        worker.command = [
            "python3",
            Quickshell.shellPath("scripts/wallpaper_sorter.py"),
            "--json", "--in-place", "--review", "--", source
        ];
        worker.running = true;
    }

    Process {
        id: chooserProc
        running: false
        command: [
            "bash", "-c",
            "start_dir=\"$1\"; [ -d \"$start_dir\" ] || start_dir=\"$HOME\"; " +
            "if command -v zenity >/dev/null 2>&1; then " +
            "  zenity --file-selection --directory --filename=\"$start_dir/\" --title=\"Choose Wallpaper Folder\" 2>/dev/null; " +
            "elif command -v kdialog >/dev/null 2>&1; then " +
            "  kdialog --title \"Choose Wallpaper Folder\" --getexistingdirectory \"$start_dir\" 2>/dev/null; " +
            "else exit 127; fi",
            "sh",
            folderPath.text.trim().replace(/^~\//, sorter.home + "/") || sorter.home
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const picked = this.text.trim();
                if (picked.length > 0) folderPath.text = picked;
            }
        }
        onExited: code => {
            if (code === 127) sorter.failure = "Install Zenity to pick folders, or click the path to type one.";
        }
    }

    Process {
        id: worker
        stdinEnabled: true

        stdout: SplitParser {
            onRead: line => {
                try {
                    const event = JSON.parse(line);
                    if (event.type === "start") {
                        sorter.total = event.total_files;
                    } else if (event.type === "progress") {
                        sorter.current = event.current;
                        sorter.currentFile = event.filename;
                    } else if (event.type === "error") {
                        sorter.failure = event.message;
                    } else if (event.type === "preview") {
                        sorter.result = event;
                        sorter.reviewing = true;
                    } else if (event.type === "done") {
                        sorter.result = event;
                        if (event.unique_added > 0) root.refreshWallpaperCache();
                    }
                } catch (_) {}
            }
        }
        onExited: code => {
            sorter.reviewing = false;
            sorter.moving = false;
            if (sorter.cancelled) return;
            if ((code !== 0 || !sorter.result) && !sorter.failure)
                sorter.failure = "Could not finish sorting. Check Pillow and folder permissions.";
        }
    }

    // ========================================================
    // OPEN, UNBOXED LAYOUT (ONE BOLD SPECTRAL CENTERPIECE)
    // ========================================================
    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 14
        anchors.bottomMargin: 14
        spacing: 0

        // 1. Quiet Editorial Header + Inline Directory Control
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            MatusCtrl.MatusExpressiveButton {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 32
                buttonHeight: 32
                horizontalPadding: 0
                showText: false
                Accessible.name: "Back"
                Canvas {
                    anchors.centerIn: parent
                    width: 16
                    height: 16
                    z: 3
                    property color ink: sorter.cInk
                    onInkChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = ink
                        ctx.lineWidth = 1.6
                        ctx.lineCap = ctx.lineJoin = "round"
                        ctx.beginPath()
                        ctx.moveTo(8, 2.5)
                        ctx.lineTo(2.5, 8)
                        ctx.lineTo(8, 13.5)
                        ctx.moveTo(2.5, 8)
                        ctx.lineTo(13.5, 8)
                        ctx.stroke()
                    }
                }
                inactiveColor: Matus.Theming.surfaceContainerHigh
                accentColor: sorter.cAccent
                onAccentColor: sorter.cOnAccent
                enabled: !sorter.busy
                onClicked: root.navigateBack()
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Matus.MatusText {
                    Layout.fillWidth: true
                    text: "Sort wallpapers"
                    size: 20
                    weight: Matus.MatusText.Weight.Regular
                    axes: ({ "wght": 500, "wdth": 100 })
                    color: sorter.cInk
                    maximumLineCount: 1
                }

                // Quiet inline path row (click path to edit, click Change to browse)
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 20

                    RowLayout {
                        anchors.fill: parent
                        visible: !sorter.editingPath
                        spacing: 8

                        Matus.MatusText {
                            Layout.maximumWidth: parent.width - changeBtn.implicitWidth - 10
                            text: sorter.displayPath
                            size: 12
                            weight: Matus.MatusText.Weight.Regular
                            axes: ({ "wght": 430, "wdth": 100 })
                            color: pathMa.containsMouse ? sorter.cInk : sorter.cMuted
                            maximumLineCount: 1
                            elide: Text.ElideMiddle
                            Behavior on color { Matus.MatusColorAnim { type: Matus.MatusAnim.FastEffects } }

                            MouseArea {
                                id: pathMa
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !sorter.busy
                                cursorShape: Qt.IBeamCursor
                                onClicked: {
                                    sorter.editingPath = true;
                                    folderPath.forceActiveFocus();
                                    folderPath.selectAll();
                                }
                            }
                        }

                        Matus.MatusText {
                            id: changeBtn
                            text: sorter.browsingFolder ? "Choosing…" : "Change"
                            size: 12
                            weight: Matus.MatusText.Weight.Regular
                            axes: ({ "wght": 560, "wdth": 100 })
                            color: changeMa.containsMouse ? Qt.lighter(sorter.cAccent, 1.1) : sorter.cAccent
                            opacity: (!worker.running && !sorter.browsingFolder) ? 1.0 : 0.45

                            MouseArea {
                                id: changeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !worker.running && !sorter.browsingFolder
                                cursorShape: Qt.PointingHandCursor
                                onClicked: chooserProc.running = true
                            }
                        }

                        Item { Layout.fillWidth: true }
                    }

                    TextField {
                        id: folderPath
                        anchors.fill: parent
                        visible: sorter.editingPath
                        text: sorter.library
                        placeholderText: "Enter folder path"
                        selectByMouse: true
                        readOnly: worker.running || sorter.browsingFolder
                        color: sorter.cInk
                        placeholderTextColor: sorter.cMuted
                        font.family: Theme.fontFamilyBody
                        font.pixelSize: 12
                        leftPadding: 0
                        rightPadding: 0
                        topPadding: 0
                        bottomPadding: 0
                        verticalAlignment: TextInput.AlignVCenter
                        selectionColor: sorter.cAccent
                        selectedTextColor: sorter.cOnAccent
                        background: Rectangle {
                            anchors.bottom: parent.bottom
                            height: 1
                            width: parent.width
                            color: sorter.cAccent
                        }
                        onTextChanged: { sorter.failure = ""; sorter.result = null; }
                        onAccepted: {
                            sorter.editingPath = false;
                            if (!worker.running) sorter.startSorting();
                        }
                        onActiveFocusChanged: {
                            if (!activeFocus) sorter.editingPath = false;
                        }
                    }
                }
            }
        }

        Item { Layout.preferredHeight: 20 }

        // 2. THE ONE MEMORABLE CENTERPIECE: Continuous 6-Band Proportional Spectrum Bar
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 82

            // ClippingRectangle enforces true rounded-corner clipping (unlike Rectangle.clip)
            // so the scan shimmer follows the exact radius-20 ends of Abyss and Frost seamlessly.
            ClippingRectangle {
                id: spectrumFrame
                anchors.fill: parent
                radius: 20
                color: sorter.cSurface
                antialiasing: true

                RowLayout {
                    anchors.fill: parent
                    spacing: 3

                    Repeater {
                        model: sorter.themes
                        delegate: Rectangle {
                            id: band
                            required property var modelData
                            required property int index
                            readonly property int countVal: sorter.result?.by_theme?.[modelData.name] ?? 0
                            readonly property bool isFirst: index === 0
                            readonly property bool isLast: index === (sorter.themes.length - 1)
                            readonly property bool hasAny: sorter.hasCounts && countVal > 0
                            readonly property bool dimmed: sorter.hasCounts && countVal === 0

                            // Keep each count aligned with its label after scanning.
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 1

                            topLeftRadius: isFirst ? 20 : 5
                            bottomLeftRadius: isFirst ? 20 : 5
                            topRightRadius: isLast ? 20 : 5
                            bottomRightRadius: isLast ? 20 : 5

                            opacity: band.dimmed ? 0.24 : 1.0
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: band.modelData.top }
                                GradientStop { position: 1.0; color: band.modelData.bottom }
                            }

                            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                            // Crisp tabular count inside band when previewed/sorted and wide enough
                            Matus.MatusText {
                                anchors.centerIn: parent
                                visible: band.hasAny && band.width >= 30
                                text: String(band.countVal)
                                size: band.width >= 76 ? 24 : 16
                                weight: Matus.MatusText.Weight.Regular
                                axes: ({ "wght": 500, "wdth": 100 })
                                color: "#0b0c0e"
                                opacity: 0.88
                                font.features: ({ "tnum": 1 })
                            }
                        }
                    }
                }

                // Feathered scan sweep strictly clipped to the rounded spectrum silhouette
                Rectangle {
                    visible: sorter.sorting
                    y: 0
                    width: 112
                    height: parent.height
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.00; color: Qt.rgba(1, 1, 1, 0.00) }
                        GradientStop { position: 0.28; color: Qt.rgba(1, 1, 1, 0.09) }
                        GradientStop { position: 0.50; color: Qt.rgba(1, 1, 1, 0.28) }
                        GradientStop { position: 0.72; color: Qt.rgba(1, 1, 1, 0.09) }
                        GradientStop { position: 1.00; color: Qt.rgba(1, 1, 1, 0.00) }
                    }
                    SequentialAnimation on x {
                        running: sorter.sorting
                        loops: Animation.Infinite
                        NumberAnimation { from: -112; to: spectrumFrame.width; duration: 1180; easing.type: Easing.InOutQuad }
                    }
                }
            }
        }

        Item { Layout.preferredHeight: 9 }

        // Quiet legend directly below spectrum bar (no boxes, clean alignment)
        RowLayout {
            Layout.fillWidth: true
            spacing: 3

            Repeater {
                model: sorter.themes
                delegate: Item {
                    id: legItem
                    required property var modelData
                    readonly property int countVal: sorter.result?.by_theme?.[modelData.name] ?? 0
                    readonly property bool dimmed: sorter.hasCounts && countVal === 0

                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 18

                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        opacity: legItem.dimmed ? 0.36 : 1.0
                        Behavior on opacity { NumberAnimation { duration: 180 } }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7
                            height: 7
                            radius: 3.5
                            color: legItem.modelData.top
                        }

                        Matus.MatusText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: legItem.modelData.name
                            size: 11
                            weight: Matus.MatusText.Weight.Regular
                            axes: ({ "wght": sorter.hasCounts && !legItem.dimmed ? 500 : 450, "wdth": 100 })
                            color: (sorter.hasCounts && !legItem.dimmed) ? sorter.cInk : sorter.cMuted
                            maximumLineCount: 1
                        }
                    }
                }
            }
        }

        Item { Layout.fillHeight: true; Layout.minimumHeight: 8 }

        // 3. Single Calm Plain-English Status Line / Hairline Progress Track
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Matus.MatusText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    size: 12
                    weight: Matus.MatusText.Weight.Regular
                    axes: ({ "wght": sorter.reviewing || sorter.isDone ? 500 : 420, "wdth": 100 })
                    color: sorter.failure !== "" ? sorter.cError
                        : (sorter.isDone && (sorter.result?.unique_added ?? 0) > 0) ? sorter.cOk
                        : sorter.cMuted
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    text: {
                        if (sorter.failure !== "") return sorter.failure;
                        if (sorter.sorting) {
                            return (sorter.moving ? "Moving " : "Scanning ")
                                + (sorter.currentFile || "subfolders…");
                        }
                        const r = sorter.result;
                        if (!r) return "Scans subfolders first. Nothing moves until you confirm.";
                        if (!r.total_found && !sorter.reviewing) return "No unsorted images or videos in this folder.";
                        const skipped = (r.duplicates_skipped || 0) + (r.failed || 0);
                        const base = sorter.reviewing
                            ? ("Found " + r.unique_added + (r.unique_added === 1 ? " wallpaper ready to sort." : " wallpapers ready to sort."))
                            : ("Moved " + r.unique_added + (r.unique_added === 1 ? " wallpaper into its theme folder." : " wallpapers into theme folders."));
                        return skipped ? (base + " " + skipped + " skipped.") : base;
                    }
                }

                Matus.MatusText {
                    visible: sorter.sorting && sorter.total > 0
                    text: sorter.current + " / " + sorter.total
                    size: 11
                    weight: Matus.MatusText.Weight.Regular
                    axes: ({ "wght": 500, "wdth": 100 })
                    color: sorter.cInk
                    font.features: ({ "tnum": 1 })
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 3
                radius: 1.5
                visible: sorter.sorting
                color: Matus.Theming.withAlpha(Matus.Theming.surfaceOn, 0.10)

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    radius: 1.5
                    width: Math.max(8, parent.width * Math.min(1, sorter.current / Math.max(1, sorter.total)))
                    color: sorter.cAccent
                    Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                }
            }
        }

        Item { Layout.fillHeight: true; Layout.minimumHeight: 8 }

        // 4. Crisp Balanced Action Row (shell's native MatusExpressiveButton)
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            MatusCtrl.MatusExpressiveButton {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                buttonHeight: 32
                active: false
                fixedRounding: true
                fixedRadius: 11
                pressedRadius: 9
                fontSize: 13
                fontWeightAxis: 500
                iconSize: 16
                iconName: worker.running ? "close" : "folder_open"
                text: worker.running ? "Cancel" : "Open folder"
                accentColor: sorter.cAccent
                onAccentColor: sorter.cOnAccent
                inactiveColor: sorter.cTile
                enabled: !sorter.moving && !sorter.browsingFolder && folderPath.text.trim() !== ""
                onClicked: {
                    if (worker.running) {
                        sorter.cancelled = true;
                        sorter.result = null;
                        worker.running = false;
                    } else {
                        sorter.openInFileManager(folderPath.text);
                    }
                }
            }

            MatusCtrl.MatusExpressiveButton {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                buttonHeight: 32
                active: true
                spinning: sorter.sorting
                fixedRounding: true
                fixedRadius: 11
                pressedRadius: 9
                fontSize: 13
                fontWeightAxis: 500
                iconSize: 16
                iconName: sorter.sorting ? "sync"
                    : sorter.reviewing ? "drive_file_move"
                    : "palette"
                text: sorter.reviewing
                    ? ("Move " + sorter.result.unique_added + (sorter.result.unique_added === 1 ? " wallpaper" : " wallpapers"))
                    : sorter.sorting ? (sorter.moving ? "Moving…" : "Scanning…") : "Scan wallpapers"
                accentColor: sorter.cAccent
                onAccentColor: sorter.cOnAccent
                enabled: !sorter.busy && folderPath.text.trim() !== ""
                onClicked: sorter.startSorting()
            }
        }
    }
}
