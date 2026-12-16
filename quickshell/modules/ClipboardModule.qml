import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs
import qs.services as Services
import qs.modules.common as Common
import "./wallhaven"

FocusScope {
    id: panelClip
    focus: true
    readonly property int targetWidth: 812
    readonly property int calculatedHeight: 510
    readonly property int calculatedCount: filtered.length
    property alias searchInput: search
    property var entries: []
    readonly property var filters: ["All", "Text", "Images", "Links", "Code", "Files", "Pinned"]
    property string filter: "All"
    property string collection: ""
    property bool paused: false
    property bool settings: false
    property bool pinning: false
    property bool editing: false
    property bool qr: false
    property bool extracted: false
    property string confirm: ""
    property string notice: ""
    property var detail: ({})
    property int part: 0
    property bool busy: false
    property var pending: null
    property var task: ({})
    readonly property var kinds: ({text:"Text",image:"Images",link:"Links",code:"Code",file:"Files",time:"Time",color:"Colors"})
    readonly property var icons: ({text:"notes",image:"image",link:"link",code:"code",file:"description",time:"schedule",color:"palette"})
    readonly property var groups: [...new Set(entries.filter(e => e.group).map(e => e.group))]
    readonly property var filtered: {
        const q = search.text.toLowerCase().trim().split(/\s+/)
        return entries.filter(e => (filter === "All" || (filter === "Pinned" ? e.group && (!collection || e.group === collection)
            : filter === "Text" ? ["text","color","time"].includes(e.kind) : kinds[e.kind] === filter))
            && q.every(word => (e.title + " " + e.group + " " + e.kind).toLowerCase().includes(word)))
    }
    readonly property var current: filtered[list.currentIndex] ?? null
    readonly property bool hasText: detail.text !== undefined
    readonly property color surface: Theme.colors.card_bg
    readonly property var retention: Common.Config.options.search.clipboard.autoDelete

    component Caption: Text {
        color: Theme.text
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        textFormat: Text.PlainText
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    component Action: GalleryButton {
        enabled: !panelClip.busy
    }

    component HeaderButton: GalleryButton {
        id: control
        focusPolicy: Qt.NoFocus
        background: Rectangle {
            radius: width / 2
            color: control.active ? Theme.accent : control.down ? Qt.alpha(Theme.text, 0.2)
                : control.hovered ? Qt.alpha(Theme.text, 0.13) : panelClip.surface
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        contentItem: Text {
            text: control.iconName
            font.variableAxes: ({ "FILL": 1, "opsz": 20, "wght": 500 })
            font.family: Theme.fontFamilyIcon
            font.pixelSize: 20
            renderType: Text.CurveRendering
            color: control.active ? Theme.onAccent : Theme.text
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            scale: control.down ? 0.88 : 1
            Behavior on scale { NumberAnimation { duration: 100 } }
        }
    }

    function chooseFilter(name) {
        collection = ""
        filter = name
        search.forceActiveFocus()
    }
    function filterKey(event) {
        if (editing || pinning || (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) return
        if (event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab) return
        event.accepted = true
        const step = event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier) ? -1 : 1
        chooseFilter(filters[(filters.indexOf(filter) + step + filters.length) % filters.length])
    }

    function run(action, extra = {}) {
        const next = Object.assign({action:action, key: current?.key ?? "", index:part}, extra)
        if (busy) {
            if (action === "preview" || action === "scan") pending = next
            return
        }
        busy = true
        notice = ""
        task = next
        worker.running = true
    }
    function resetPreview() {
        editing = false
        pinning = false
        qr = false
        extracted = false
        part = 0
        confirm = ""
        notice = ""
        detail = {}
        editor.text = ""
        if (current) delay.restart()
        else delay.stop()
    }
    function select(index) {
        list.currentIndex = index
        if (index >= 0) list.positionViewAtIndex(index, ListView.Contain)
        resetPreview()
    }
    function navDown() {
        if (!filtered.length || editing || pinning) return false
        select((list.currentIndex + 1) % filtered.length)
        return true
    }
    function navUp() {
        if (!filtered.length || editing || pinning) return false
        select((list.currentIndex + filtered.length - 1) % filtered.length)
        return true
    }
    function activateSelected() {
        if (!current || editing || pinning || busy) return false
        copy(false)
        return true
    }
    function copy(paste) {
        const params = {paste:paste}
        if (editing || extracted) params.text = editor.text
        run("copy", params)
    }
    function finish(data) {
        const job = task
        task = {}
        busy = false
        if (root.activeMode !== "clipboard") return
        if (data.error) notice = data.error
        else if (data.rows) {
            paused = data.paused
            entries = data.rows
            if (collection && !groups.includes(collection)) collection = ""
            const index = filtered.findIndex(e => e.key === (data.selected || job.key))
            select(index < 0 ? (filtered.length ? 0 : -1) : index)
        } else if (data.copied) {
            root.collapseToIdle()
            if (job.paste) pasteDelay.restart()
        } else if (job.key === current?.key && job.index === part) {
            if (job.action === "qr") {
                qr = true
                qrView.source = data.image
            } else {
                detail = data
                editor.text = detail.text ?? ""
                extracted = ["format","ocr"].includes(job.action)
                editing = extracted
                if (editing) editor.forceActiveFocus()
            }
        }
        if (pending) {
            const request = pending
            pending = null
            Qt.callLater(() => run(request.action, request))
        }
    }
    function refresh() {
        settings = false
        filter = "All"
        collection = ""
        search.clear()
        search.forceActiveFocus()
        if (retention.enable) Services.Cliphist.refresh()
        run("scan")
    }
    function cancel() {
        if (settings) settings = false
        else if (editing || qr || pinning || confirm) resetPreview()
        else if (search.text.length) search.clear()
        else root.collapseToIdle()
    }
    onFilteredChanged: select(filtered.length ? 0 : -1)
    Component.onCompleted: refresh()
    Connections {
        target: root
        function onActiveModeChanged() {
            if (root.activeMode === "clipboard") panelClip.refresh()
            else {
                delay.stop()
                panelClip.entries = []
                panelClip.pending = null
                panelClip.resetPreview()
                qrView.source = ""
            }
        }
    }
    Timer { id: delay; interval: 75; onTriggered: if (panelClip.current) panelClip.run("preview") }
    Timer {
        id: pasteDelay
        interval: 180
        onTriggered: if (root.activeMode === "idle") Quickshell.execDetached(["wtype","-M","ctrl","-k","v","-m","ctrl"])
    }
    Process {
        id: worker
        command: ["python3", Quickshell.shellPath("scripts/clipboard_manager.py")]
        stdinEnabled: true
        onStarted: write(JSON.stringify(panelClip.task) + "\n")
        stdout: StdioCollector {
            onStreamFinished: {
                let data
                try { data = JSON.parse(text) } catch (_) { data = {error:"Clipboard service unavailable"} }
                panelClip.finish(data)
            }
        }
    }
    Keys.onPressed: event => panelClip.filterKey(event)
    Keys.onEscapePressed: cancel()
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Caption { text: "Clipboard"; font.pixelSize: 18; font.weight: Font.DemiBold }
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                implicitHeight: 36
                radius: 11
                color: panelClip.surface
                Caption { x: 12; anchors.verticalCenter: parent.verticalCenter; text: "search"; font.family: Theme.fontFamilyIcon; color: Theme.accent; font.pixelSize: 18 }
                TextField {
                    id: search
                    anchors.fill: parent
                    anchors.leftMargin: 34
                    background: null
                    font.family: "Google Sans Flex"
                    font.pixelSize: 13
                    color: Theme.text
                    placeholderTextColor: Theme.subtext
                    placeholderText: "Search history and collections"
                    selectByMouse: true
                    Keys.onPressed: event => panelClip.filterKey(event)
                    Keys.onUpPressed: panelClip.navUp()
                    Keys.onDownPressed: panelClip.navDown()
                    Keys.onEscapePressed: panelClip.cancel()
                    onAccepted: panelClip.activateSelected()
                }
            }
            RowLayout {
                spacing: 6
                HeaderButton {
                    iconName: panelClip.paused ? "play_arrow" : "pause"
                    active: panelClip.paused
                    enabled: !panelClip.busy
                    tooltip: panelClip.paused ? "Resume history" : "Pause history"
                    onClicked: panelClip.run("pause")
                }
                HeaderButton {
                    iconName: "settings"
                    active: panelClip.settings
                    tooltip: "Privacy and history"
                    onClicked: panelClip.settings = !panelClip.settings
                }
                HeaderButton {
                    iconName: "close"
                    tooltip: "Close"
                    onClicked: root.collapseToIdle()
                }
            }
        }
        RowLayout {
            spacing: 4
            Repeater {
                model: panelClip.filters
                delegate: GalleryButton {
                    required property string modelData
                    text: modelData
                    active: panelClip.filter === modelData
                    quiet: !active
                    onClicked: panelClip.chooseFilter(modelData)
                }
            }
            Item { Layout.fillWidth: true }
            Caption { text: panelClip.paused ? "History paused" : panelClip.filtered.length + " items"; color: panelClip.paused ? Theme.accent : Theme.subtext }
        }
        RowLayout {
            visible: panelClip.settings
            Layout.fillWidth: true
            Caption { text: "Auto-delete"; color: Theme.subtext }
            Repeater {
                model: [0,1,7,30]
                delegate: GalleryButton {
                    required property int modelData
                    text: modelData ? modelData + "d" : "Off"
                    active: panelClip.retention.enable ? panelClip.retention.retentionDays === modelData : !modelData
                    onClicked: {
                        if (modelData) Common.Config.setNestedValue("search.clipboard.autoDelete.retentionDays",modelData)
                        Common.Config.setNestedValue("search.clipboard.autoDelete.enable",modelData > 0)
                        if (modelData) Services.Cliphist.refresh()
                    }
                }
            }
            Item { Layout.fillWidth: true }
            Action {
                text: panelClip.confirm === "clear" ? "Confirm clear" : "Clear history"
                tooltip: "Keep saved pins"
                onClicked: {
                    if (panelClip.confirm === "clear") panelClip.run("clear")
                    else panelClip.confirm = "clear"
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
            ColumnLayout {
                Layout.preferredWidth: 305
                Layout.minimumWidth: 305
                Layout.maximumWidth: 305
                Layout.fillHeight: true
                ComboBox {
                    visible: panelClip.filter === "Pinned" && panelClip.groups.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    model: ["All collections", ...panelClip.groups]
                    currentIndex: panelClip.groups.indexOf(panelClip.collection) + 1
                    onActivated: i => panelClip.collection = i ? model[i] : ""
                }
                ListView {
                    id: list
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    model: panelClip.filtered
                    clip: true
                    spacing: 4
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        required property int index
                        width: list.width
                        height: 55
                        radius: 11
                        color: ListView.isCurrentItem ? Qt.alpha(Theme.accent,0.17) : mouse.containsMouse ? panelClip.surface : "transparent"
                        Behavior on color { ColorAnimation { duration: 115 } }
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 11
                            spacing: 10
                            Caption {
                                text: panelClip.icons[row.modelData.kind] ?? "notes"
                                font.family: Theme.fontFamilyIcon
                                font.pixelSize: 19
                                color: row.ListView.isCurrentItem ? Theme.accent : Theme.subtext
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Caption { Layout.fillWidth: true; Layout.minimumWidth: 0; text: row.modelData.title; font.weight: Font.Medium }
                                Caption { Layout.fillWidth: true; Layout.minimumWidth: 0; text: row.modelData.group || panelClip.kinds[row.modelData.kind]; color: Theme.subtext; font.pixelSize: 11 }
                            }
                            Caption { visible: !!row.modelData.group; font.family: Theme.fontFamilyIcon; text: "push_pin"; color: Theme.accent }
                        }
                        MouseArea {
                            id: mouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: panelClip.select(row.index)
                            onDoubleClicked: panelClip.activateSelected()
                        }
                    }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 15
                color: panelClip.surface
                Caption {
                    anchors.centerIn: parent
                    visible: !panelClip.current
                    text: panelClip.notice || (panelClip.busy ? "Loading history…" : search.text ? "No matching items" : "Nothing here yet")
                    color: Theme.subtext
                }
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    visible: !!panelClip.current
                    spacing: 10
                    RowLayout {
                        Layout.fillWidth: true
                        Caption {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            text: panelClip.notice || (panelClip.busy ? "Working…" : panelClip.qr ? "QR code" : panelClip.detail.info ?? "Preview")
                            color: panelClip.notice ? Theme.colors.error : Theme.subtext
                        }
                        Action {
                            iconName: panelClip.qr ? "close" : "qr_code_2"
                            visible: panelClip.hasText && !panelClip.detail.truncated
                            tooltip: "QR code"
                            onClicked: {
                                if (panelClip.qr) panelClip.qr = false
                                else panelClip.run("qr",{text:editor.text})
                            }
                        }
                        Action {
                            iconName: "edit"
                            visible: panelClip.hasText && !panelClip.detail.truncated && !panelClip.qr
                            active: panelClip.editing
                            tooltip: "Edit a copy"
                            onClicked: { panelClip.editing = true; editor.forceActiveFocus() }
                        }
                        Action {
                            visible: panelClip.hasText && !panelClip.qr && !panelClip.detail.truncated && /^[\[{]/.test(editor.text.trim())
                            text: "Format"
                            onClicked: panelClip.run("format",{text:editor.text})
                        }
                        Action {
                            visible: !!panelClip.detail.image
                            text: "Extract text"
                            onClicked: panelClip.run("ocr")
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 10
                        color: Qt.alpha(Theme.bg,0.62)
                        Image {
                            anchors.fill: parent
                            anchors.margins: 6
                            visible: !!panelClip.detail.image
                            source: panelClip.detail.image ?? ""
                            cache: false
                            fillMode: Image.PreserveAspectFit
                        }
                        Image {
                            id: qrView
                            anchors.fill: parent
                            anchors.margins: 10
                            visible: panelClip.qr
                            cache: false
                            smooth: false
                            fillMode: Image.PreserveAspectFit
                        }
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            visible: panelClip.hasText && !panelClip.qr
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 65
                                visible: panelClip.current?.kind === "color"
                                radius: 8
                                color: visible ? (panelClip.detail.text ?? "transparent").trim() : "transparent"
                            }
                            ScrollView {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                visible: !!panelClip.detail.rich && !panelClip.editing
                                Text {
                                    id: rich
                                    textFormat: Text.RichText
                                    text: panelClip.detail.rich ?? ""
                                    color: Theme.text
                                    font.family: "monospace"
                                    font.pixelSize: 13
                                }
                            }
                            ScrollView {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                visible: !panelClip.detail.rich || panelClip.editing
                                TextArea {
                                    id: editor
                                    selectByMouse: true
                                    readOnly: !panelClip.editing
                                    wrapMode: TextEdit.Wrap
                                    textFormat: TextEdit.PlainText
                                    color: Theme.text
                                    font.family: panelClip.current?.kind === "code" ? "monospace" : "Google Sans Flex"
                                    font.pixelSize: 14
                                    background: null
                                    Keys.onEscapePressed: panelClip.cancel()
                                }
                            }
                        }
                    }
                    RowLayout {
                        visible: panelClip.detail.count > 1
                        Layout.alignment: Qt.AlignHCenter
                        Action { iconName: "chevron_left"; enabled: panelClip.part > 0; onClicked: { panelClip.part--; panelClip.run("preview") } }
                        Caption { text: (panelClip.part + 1) + " / " + panelClip.detail.count }
                        Action { iconName: "chevron_right"; enabled: panelClip.part + 1 < panelClip.detail.count; onClicked: { panelClip.part++; panelClip.run("preview") } }
                    }
                    RowLayout {
                        visible: panelClip.pinning
                        Layout.fillWidth: true
                        TextField {
                            id: group
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            placeholderText: "Collection name"
                            maximumLength: 32
                            color: Theme.text
                            background: Rectangle { color: Theme.bg; radius: 8 }
                            onAccepted: savePin.clicked()
                        }
                        Action {
                            id: savePin
                            text: "Save pin"
                            primary: true
                            onClicked: {
                                const params = {group:group.text}
                                if (panelClip.editing || panelClip.extracted) params.text = editor.text
                                panelClip.run("pin",params)
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Action {
                            Layout.fillWidth: true
                            text: panelClip.current?.key.startsWith("p") ? "Move" : "Pin"
                            tooltip: "Save in a collection"
                            onClicked: {
                                panelClip.pinning = !panelClip.pinning
                                group.text = panelClip.current.group || "Favorites"
                                group.forceActiveFocus()
                                group.selectAll()
                            }
                        }
                        Action {
                            Layout.fillWidth: true
                            text: panelClip.confirm === "delete" ? "Confirm" : panelClip.current?.key.startsWith("p") ? "Unpin" : "Delete"
                            onClicked: {
                                if (panelClip.confirm === "delete") panelClip.run("delete")
                                else panelClip.confirm = "delete"
                            }
                        }
                        Action { Layout.fillWidth: true; text: "Paste"; onClicked: panelClip.copy(true) }
                        Action { Layout.fillWidth: true; text: "Copy"; primary: true; onClicked: panelClip.copy(false) }
                    }
                }
            }
        }
    }
}
