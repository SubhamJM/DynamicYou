import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Io
import "../"
import "matusnip" as Matus

FocusScope {
    id: page
    anchors.fill: parent
    focus: true
    component Label: Text {
        renderType: Text.NativeRendering
        textFormat: Text.PlainText
        font.family: "Google Sans Flex"
        font.pixelSize: 14
        color: Theme.text
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    component Btn: Controls.AbstractButton {
        id: action
        property bool active: false
        property bool flat: false
        required property string glyph
        implicitHeight: 32
        implicitWidth: labelRow.implicitWidth + 24
        padding: 0
        hoverEnabled: true
        Accessible.name: text
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle {
            radius: 10
            color: action.active ? Theme.accent : action.flat ? "transparent" : Theme.glassHigh
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Qt.alpha(action.active ? Theme.onAccent : Theme.accent,
                    action.down ? .17 : action.hovered || action.visualFocus ? .09 : 0)
                Behavior on color { ColorAnimation { duration: 110 } }
            }
        }
        contentItem: Item {
            Row {
                id: labelRow
                anchors.centerIn: parent
                spacing: 7
                Matus.MatusIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: action.glyph
                    color: actionLabel.color
                    font.pixelSize: 16
                }
                Label {
                    id: actionLabel
                    anchors.verticalCenter: parent.verticalCenter
                    text: action.text
                    font.pixelSize: 13
                    color: action.active ? Theme.onAccent : action.flat ? Theme.accent : Theme.text
                }
            }
        }
    }
    component Tool: Matus.MatusIconButton {
        buttonSize: 32
        iconSize: 18
        iconColor: Theme.text
        bgColor: Theme.glassHigh
    }
    property var dataSet: ({repos: [], ports: []})
    property string error: ""
    property bool showPorts: false
    readonly property string query: filterInput.text.toLowerCase().trim()
    property string copied: ""
    readonly property var ports: dataSet.ports ?? []
    readonly property var repos: dataSet.repos
    readonly property var items: {
        const all = showPorts ? ports : repos
        return !query ? all : all.filter(r => (showPorts
            ? [r.name, r.host, r.pid, r.project, ":" + r.port]
            : [r.name, r.branch, r.path]).join(" ").toLowerCase().includes(query))
    }
    property string repoKey: ""
    property string portKey: ""
    function keyFor(row: var): string {
        return row.path ?? (row.host + ":" + row.port + "/" + row.pid)
    }
    readonly property int selected: Math.max(0, items.findIndex(r => keyFor(r) === (showPorts ? portKey : repoKey)))
    readonly property var chosen: items[selected] ?? null
    readonly property string value: !chosen ? "" : showPorts ? address(chosen) : chosen.path
    function choose(i: int): void {
        if (!items[i]) return
        if (showPorts) portKey = keyFor(items[i])
        else repoKey = keyFor(items[i])
    }
    function back(): void {
        if (inspector.path) { inspector.back(); return }
        if (root.developerReturnMode === "idle") root.collapseToIdle()
        else root.switchMode(root.developerReturnMode, true)
    }
    function launch(): void {
        if (!chosen) return
        if (showPorts) openServer(chosen)
        else terminal(chosen.path)
    }

    Process {
        id: scan
        command: ["python3", Quickshell.shellPath("scripts/developer_dashboard.py")]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.dataSet = JSON.parse(text)
                    page.error = ""
                } catch (e) { page.error = "Refresh failed" }
            }
        }
        onExited: code => { if (code) page.error = "Refresh failed" }
    }
    Timer { id: resetCopy; interval: 1300; onTriggered: page.copied = "" }
    function copy(value: string): void {
        Quickshell.execDetached(["wl-copy", "--", value])
        copied = value
        resetCopy.restart()
    }
    function terminal(path: string): void {
        Quickshell.execDetached(["kitty", "--directory", path])
        root.collapseToIdle()
    }
    function address(row: var): string {
        const host = row.host === "[::]" ? "[::1]" : ["*", "0.0.0.0"].includes(row.host) ? "127.0.0.1" : row.host
        return host + ":" + row.port
    }
    function openServer(row: var): void {
        Qt.openUrlExternally("http://" + address(row))
        root.collapseToIdle()
    }
    Keys.onPressed: event => {
        if (inspector.path) return
        if ([Qt.Key_Tab, Qt.Key_Backtab].includes(event.key)) showPorts = !showPorts
        else if (!filterInput.activeFocus && [Qt.Key_Left, Qt.Key_Right].includes(event.key)) showPorts = event.key === Qt.Key_Right
        else if (event.key === Qt.Key_Down) choose(selected + 1)
        else if (event.key === Qt.Key_Up) choose(selected - 1)
        else if ([Qt.Key_Return, Qt.Key_Enter].includes(event.key)) launch()
        else if (!filterInput.activeFocus && event.key === Qt.Key_R && !scan.running) scan.running = true
        else if (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)) filterInput.forceActiveFocus()
        else return
        event.accepted = true
    }
    component Caption: Label { color: Theme.subtext; font.pixelSize: 12 }
    component Symbol: Matus.MatusIcon { color: Theme.accent; font.pixelSize: 18 }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12
        RowLayout {
            spacing: 10
            Tool { iconName: "arrow_back"; Accessible.name: "Back"; onClicked: page.back() }
            Label { Layout.fillWidth: true; text: inspector.path ? inspector.title : "Developer dashboard"; font.pixelSize: 19 }
            Rectangle {
                visible: !inspector.path
                Layout.preferredWidth: 232
                Layout.preferredHeight: 32
                radius: 16
                color: Theme.glassHigh
                Matus.MatusIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; text: "search"; font.pixelSize: 17; color: Theme.subtext }
                TextInput {
                    id: filterInput
                    anchors.fill: parent
                    anchors.leftMargin: 34
                    anchors.rightMargin: 12
                    clip: true
                    color: Theme.text
                    font.family: "Google Sans Flex"
                    font.pixelSize: 13
                    verticalAlignment: TextInput.AlignVCenter
                    selectByMouse: true
                    Accessible.name: "Filter projects and ports"
                    Label {
                        visible: !filterInput.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Filter projects and ports"
                        color: Theme.subtext
                        font.pixelSize: 13
                    }
                }
            }
            Label {
                visible: !!text
                text: inspector.path ? (inspector.busy ? "Loading…" : "") : page.error || (scan.running ? "Checking…" : page.dataSet.omitted ? "Latest 24" : "")
                color: Theme.subtext
                font.pixelSize: 12
            }
            Tool { visible: !inspector.path; iconName: "refresh"; Accessible.name: "Refresh"; enabled: !scan.running; onClicked: scan.running = true }
            Tool { iconName: "close"; flat: true; Accessible.name: "Close"; onClicked: root.collapseToIdle() }
        }
        DeveloperGit {
            id: inspector
            visible: !!path
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
        RowLayout {
            visible: !inspector.path
            spacing: 14
            ColumnLayout {
                spacing: 8
                Layout.preferredWidth: 304
                Layout.fillWidth: false
                Layout.maximumWidth: 304
                Layout.fillHeight: true
                Rectangle {
                    id: tabs
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    radius: 14
                    color: Theme.glassCard
                    readonly property real segW: (width - 6) / 2
                    Rectangle {
                        x: 3 + (page.showPorts ? tabs.segW : 0)
                        y: 3
                        width: tabs.segW
                        height: 32
                        radius: 11
                        color: Theme.accent
                        Behavior on x { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                    }
                    Row {
                        anchors.fill: parent
                        anchors.margins: 3
                        Repeater {
                            model: ["Projects","Ports"]
                            delegate: Rectangle {
                                id: segment
                                required property int index
                                required property string modelData
                                readonly property bool picked: page.showPorts === (index === 1)
                                width: tabs.segW
                                height: 32
                                radius: 11
                                color: tabHover.hovered && !picked ? Qt.alpha(Theme.text, .06) : "transparent"
                                Label {
                                    anchors.centerIn: parent
                                    text: segment.modelData + "   " + (segment.index ? page.ports.length : page.repos.length)
                                    font.weight: Font.Normal
                                    color: segment.picked ? Theme.onAccent : Theme.subtext
                                }
                                Accessible.name: modelData
                                Accessible.role: Accessible.PageTab
                                HoverHandler { id: tabHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: { page.showPorts = segment.index === 1; page.forceActiveFocus() } }
                            }
                        }
                    }
                }
                ListView {
                    id: list
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: page.items
                    currentIndex: page.selected
                    highlightMoveDuration: 110
                    highlightMoveVelocity: -1
                    delegate: Rectangle {
                        id: line
                        required property var modelData
                        required property int index
                        readonly property var entry: modelData
                        readonly property bool network: entry.port !== undefined
                        readonly property bool picked: index === page.selected
                        width: list.width
                        height: Math.round(list.height / 6)
                        radius: 13
                        color: picked ? Qt.alpha(Theme.accent,.15) : hover.hovered ? Theme.glassLow : "transparent"
                        Behavior on color { ColorAnimation { duration: 100 } }
                        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: { page.choose(line.index); page.forceActiveFocus() } }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 11
                            Symbol {
                                text: line.network ? (line.entry.dev ? "code" : "lan") : line.picked ? "folder_open" : "folder"
                                color: line.picked ? Theme.accent : Theme.subtext
                            }
                            Column {
                                Layout.fillWidth: true
                                spacing: 2
                                Label { width: parent.width; text: line.entry.name }
                                Caption { width: parent.width; text: line.network ? line.entry.host : line.entry.branch }
                            }
                            Caption {
                                color: line.network || line.entry.changes > 0 ? Theme.accent : Theme.subtext
                                text: line.network ? ":" + line.entry.port : line.entry.changes < 0 ? "—"
                                    : line.entry.changes ? line.entry.changes + " changed" : "Clean"
                            }
                        }
                    }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 414
                radius: 18
                color: Theme.glassLow
                Label {
                    anchors.centerIn: parent
                    visible: !page.chosen
                    text: page.error || (scan.running ? "Checking…" : page.query ? "No matches in " + (page.showPorts ? "ports" : "projects")
                        : page.showPorts ? (page.dataSet.ports === null ? "Couldn’t read ports" : "No TCP listeners")
                        : "No repositories in ~/git or ~/Projects")
                }
                ColumnLayout {
                    id: details
                    readonly property var row: page.chosen ?? ({})
                    visible: !!page.chosen
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 10
                    RowLayout {
                        spacing: 8
                        Symbol { text: page.showPorts ? "lan" : "account_tree" }
                        Label {
                            Layout.fillWidth: true
                            text: page.showPorts ? "TCP listener" : (details.row.branch ?? "")
                            color: Theme.accent
                        }
                        Caption {
                            text: page.showPorts ? (details.row.project || "")
                                : (details.row.ahead ? "↑ " + details.row.ahead : "") + (details.row.behind ? "   ↓ " + details.row.behind : "")
                        }
                        Btn {
                            visible: !page.showPorts
                            flat: true
                            glyph: "history"
                            text: "History"
                            onClicked: inspector.open(page.value, "")
                        }
                    }
                    ColumnLayout {
                        spacing: 3
                        Label {
                            Layout.fillWidth: true
                            text: page.showPorts ? page.value : (details.row.name ?? "")
                            font.pixelSize: 23
                            font.weight: Font.Normal
                        }
                        Caption {
                            Layout.fillWidth: true
                            elide: Text.ElideMiddle
                            text: page.showPorts ? details.row.name ?? "" : (page.value.replace(Quickshell.env("HOME") + "/", "~/"))
                        }
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: Qt.alpha(Theme.text,.09) }
                    RowLayout {
                        visible: !page.showPorts && details.row.changes >= 0
                        Repeater {
                            model: ["Staged","Unstaged","Untracked"]
                            Column {
                                required property string modelData
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                spacing: 1
                                Label {
                                    text: details.row[modelData.toLowerCase()] ?? 0
                                    font.pixelSize: 20
                                    font.weight: Font.Normal
                                    color: Number(text) ? Theme.accent : Theme.text
                                }
                                Caption { text: modelData }
                            }
                        }
                    }
                    ListView {
                        id: changes
                        visible: !page.showPorts
                        Layout.fillHeight: true
                        Layout.fillWidth: true
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: details.row.files ?? []
                        onModelChanged: positionViewAtBeginning()
                        Caption {
                            anchors.centerIn: parent
                            visible: !changes.count
                            text: details.row.changes < 0 ? "Git status unavailable" : "Working tree clean"
                        }
                        delegate: Rectangle {
                            id: change
                            required property var modelData
                            height: Math.floor(changes.height / 5)
                            width: changes.width
                            radius: 7
                            color: fileHover.hovered ? Theme.glassHighest : "transparent"
                            HoverHandler { id: fileHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: inspector.open(page.value, change.modelData.name) }
                            RowLayout {
                                anchors.fill: parent
                                spacing: 8
                                Caption { Layout.preferredWidth: 22; color: Theme.accent; text: change.modelData.code }
                                Label { Layout.fillWidth: true; text: change.modelData.name; elide: Text.ElideMiddle; font.pixelSize: 13 }
                                Symbol { text: "chevron_right"; font.pixelSize: 15; color: Theme.subtext }
                            }
                        }
                        footer: Caption { visible: details.row.changes > 100; text: "Showing the first 100 changes"; height: visible ? 24 : 0 }
                    }
                    ColumnLayout {
                        visible: page.showPorts
                        Layout.fillHeight: true
                        Repeater {
                            model: !page.showPorts || !page.chosen ? [] : [
                                ["Process ID",details.row.pid || "Unavailable"],
                                ["Bound to",details.row.host],
                                ["Port",details.row.port],
                                ["Scope",["0.0.0.0","*","[::]"].includes(details.row.host) ? "All interfaces"
                                    : /^(127\.|\[::1\])/.test(details.row.host) ? "Loopback" : "Specific interface"]
                            ]
                            RowLayout {
                                required property var modelData
                                Caption { Layout.fillWidth: true; text: modelData[0] }
                                Label { text: modelData[1] ?? "" }
                            }
                        }
                    }
                    RowLayout {
                        spacing: 8
                        Btn {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            glyph: page.copied && page.copied === page.value ? "check" : "content_copy"
                            text: page.copied && page.copied === page.value ? "Copied" : page.showPorts ? "Copy address" : "Copy path"
                            onClicked: page.copy(page.value)
                        }
                        Btn {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            glyph: page.showPorts ? "open_in_new" : "terminal"
                            text: page.showPorts ? "Open HTTP" : "Open terminal"
                            active: true
                            onClicked: page.launch()
                        }
                    }
                }
            }
        }
    }
}
