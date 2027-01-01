import "../wallpaper" as Wall
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Widgets
import qs
import "../../modules/pixiv"
import "../../modules/wallhaven"

FocusScope {
    id: gallery
    anchors.fill: parent
    focus: true
    readonly property var monitor: Hyprland.focusedMonitor
    readonly property real targetHeight: Math.min(700, (monitor?.height ?? 960) / (monitor?.scale || 1) - 84)
    readonly property color tile: Theme.glassLow
    property string mode: "Discover"
    property string query: ""
    property string period: "Daily"
    property string shape: "Wide"
    property bool hideAI: true
    property bool filters: false
    property bool accountMenu: false
    property bool saveThemePickerOpen: false
    property var savedInPreviewFolders: ({})
    readonly property var themeDestinations: [
        { name: "Abyss", color: "#7aa2f7", isGeneral: false },
        { name: "Afterglow", color: "#a78bfa", isGeneral: false },
        { name: "Crimson", color: "#fb7185", isGeneral: false },
        { name: "Frost", color: "#f8fafc", isGeneral: false },
        { name: "Solstice", color: "#d09c60", isGeneral: false },
        { name: "Verdant", color: "#34d399", isGeneral: false },
        { name: "Pixiv", color: "", isGeneral: true }
    ]
    readonly property string resolvedThemeName: {
        const raw = String(Theme.currentThemeName || "").trim()
        if (raw === "" || raw.toLowerCase() === "default") return ""
        return raw
    }
    function defaultTargetFolderLabel() {
        if (resolvedThemeName !== "") {
            const match = themeDestinations.find(d => !d.isGeneral && d.name.toLowerCase() === resolvedThemeName.toLowerCase())
            return match ? match.name : resolvedThemeName
        }
        return "Pixiv"
    }
    property int page: 1
    property var cursors: [null]
    property var more: false
    property var items: []
    property var thumbnails: ({})
    property bool loading: false
    property string failure: ""
    property var work: null
    property int part: 0
    property string large: ""
    readonly property var auditionEntry: {
        if (!work || action.occupied || saveThemePickerOpen) return null
        const image = large || (part === 0 ? thumbnails[work.id] : "")
        return image ? {key: "pixiv/" + work.id + "/" + part, source: image, id: work.id, part} : null
    }
    function openAudition(entry) {
        if (action.occupied || (work?.id === entry.id && part === entry.part)) return
        remember()
        showWork({id:entry.id}, entry.part)
    }
    property string status: ""
    property real resumeY: 0
    property bool dirty: false
    readonly property bool personal: ["For you", "Following", "Bookmarks"].includes(mode)

    component LabelText: Text {
        font.family: "Google Sans Flex"
        font.pixelSize: 13
        color: Theme.text
        textFormat: Text.PlainText
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }

    property bool ready: false
    property bool restoring: false
    property var history: []
    property var suggestions: []
    property string suggestionError: ""
    property bool suggestionsLoading: false
    property real readerOffset: 0
    property bool expanded: false
    property string storageError: ""
    readonly property string statePath: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/dynamic-you-pixiv.json"
    readonly property var view: mode === "Artists" ? artists : grid
    function offset() {
        return loading || restoring || failure ? resumeY : Math.max(0, view.contentY - view.originY)
    }
    function snapshot() {
        return {mode, query, shape, period, page, hideAI, cursors, filters, accountMenu,
            input:input.text, y:offset(), id:work?.id || "", part, expanded,
            scroll:suggestionsLoading || expanded ? readerOffset : Math.max(0, reader.contentY)}
    }
    function save() {
        if (!ready) return
        const session = {version:2, current:snapshot(), history}
        root.pixivSession = session
        sessionFile.setText(JSON.stringify(session))
    }
    function checkpoint() {
        if (ready) persist.restart()
    }
    function remember() {
        if (ready) history = history.slice(-39).concat([snapshot()])
    }
    function restore(s) {
        shape = s.shape
        hideAI = s.hideAI
        period = s.period
        filters = !!s.filters
        accountMenu = !!s.accountMenu
        cursors = s.cursors || [null]
        input.text = s.input || ""
        load(s.mode, s.query, s.page, false, s.y || 0, true)
        if (s.id) {
            showWork({id:s.id}, s.part || 0, s.scroll || 0)
            expanded = !!s.expanded
        }
    }
    function begin(session) {
        if (ready) return
        if (session?.version === 2 && session.current) {
            history = session.history || []
            restore(session.current)
        } else if (session?.mode) restore(session)
        else load("Discover", "", 1, false)
        ready = true
        if (!work) input.forceActiveFocus()
    }
    FileView {
        id: sessionFile
        path: gallery.statePath
        blockLoading: true
        atomicWrites: true
        blockWrites: true
        printErrors: false
        onSaveFailed: gallery.storageError = "Could not save position"
    }
    Timer { id: persist; interval: 250; onTriggered: gallery.save() }
    Component.onCompleted: {
        let session = root.pixivSession
        if (!session) {
            try { session = JSON.parse(sessionFile.text() || "null") }
            catch (_) { storageError = "Session could not be read" }
        }
        begin(session)
    }
    Component.onDestruction: save()
    Connections {
        target: root
        function onActiveModeChanged() {
            if (root.activeMode !== "pixiv") gallery.save()
        }
    }
    onExpandedChanged: {
        if (!expanded && ready) Qt.callLater(restoreReader)
        checkpoint()
    }
    function restoreReader() {
        if (!expanded) {
            reader.contentY = Math.min(readerOffset, Math.max(0, reader.contentHeight - reader.height))
            fetchNearby.restart()
        }
    }
    onFiltersChanged: checkpoint()
    onAccountMenuChanged: checkpoint()
    function params() {
        return {shape, hideAI, minWidth: monitor?.width ?? 1920, minHeight: monitor?.height ?? 1080}
    }
    function load(nextMode, term, number = 1, push = true, y = 0, resume = false, refresh = false) {
        if (action.occupied) return
        if (push) {
            remember()
            if (number === 1) cursors = [null]
            input.text = nextMode === "Artist" ? "@" + term : term
            accountMenu = false
            filters = false
        }
        loading = true
        restoring = false
        resumeY = y
        mode = nextMode
        query = term
        work = null
        dirty = false
        page = number
        failure = ""
        items = []
        thumbnails = {}
        more = false
        feed.submit(Object.assign(params(), {action:"browse", mode, query, period, page, resume, refresh,
            cursor:cursors[page - 1]}))
        checkpoint()
    }
    function search() {
        const term = input.text.trim()
        const user = term.match(/^(?:@|https?:\/\/www\.pixiv\.net\/(?:en\/)?users\/)(\d+)/)
        if (user) load("Artist", user[1])
        else if (term.startsWith("@") && term.length > 1) load("Artists", term)
        else load(term ? "Search" : "Discover", term)
    }
    function filter(name, value) {
        if (gallery[name] === value || action.occupied) return
        remember()
        gallery[name] = value
        cursors = [null]
        load(mode, query, 1, false)
    }
    function requestSuggestions() {
        if (!work) return
        suggestionsLoading = true
        pictures.cancel()
        fetchNearby.stop()
        restoreDelay.stop()
        suggestions = []
        suggestionError = ""
        related.submit(Object.assign(params(), {action:"related", id:work.id}))
    }
    function showWork(row, imageNumber = 0, y = 0) {
        gallery.forceActiveFocus()
        work = row
        suggestionsLoading = true
        readerOffset = y || 0
        reader.cancelFlick()
        reader.contentY = 0
        expanded = false
        saveThemePickerOpen = false
        savedInPreviewFolders = ({})
        tags.positionViewAtBeginning()
        showPage(imageNumber)
        requestSuggestions()
    }
    function openWork(row) {
        if (action.occupied || !row?.id) return
        remember()
        showWork(row)
    }
    function showPage(index) {
        if (!work || action.occupied) return
        part = index
        large = ""
        status = ""
        saveThemePickerOpen = false
        savedInPreviewFolders = ({})
        preview.submit({action:"preview", id:work.id, index:part})
        checkpoint()
    }
    function perform(command, explicitFolder) {
        if (!work || action.occupied) return
        save()
        if (command === "apply" || command === "download") {
            const folder = (explicitFolder && String(explicitFolder).trim() !== "")
                ? String(explicitFolder).trim()
                : defaultTargetFolderLabel()
            status = command === "apply" ? ("Saving & applying (" + folder + ")…") : ("Saving to " + folder + "…")
            action.submit({action:command, id:work.id, index:part, folder:folder})
            return
        }
        status = "Saving…"
        action.submit({action:command, id:work.id, index:part})
    }
    function back() {
        if (action.occupied) return
        if (work && saveThemePickerOpen) { saveThemePickerOpen = false; return }
        if (work && expanded) { expanded = false; return }
        if (!work && (filters || accountMenu)) { filters = false; accountMenu = false; return }
        if (!history.length) {
            if (!work) { root.navigateBack(); return }
            work = null
        } else {
            const s = history[history.length - 1]
            history = history.slice(0, -1)
            if (work && s.mode === mode && s.query === query && s.page === page) {
                if (s.id) {
                    showWork({id:s.id}, s.part, s.scroll)
                    expanded = s.expanded
                } else work = null
            } else restore(s)
        }
        if (!work) {
            if (dirty && mode === "Saved") load("Saved", "", page, false, offset())
            input.forceActiveFocus()
        }
        checkpoint()
    }
    Keys.onSpacePressed: event => {
        event.accepted = !!gallery.auditionEntry
        if (event.accepted && !event.isAutoRepeat) root.wallpaperAudition.open(true)
    }
    Keys.onEscapePressed: back()
    Keys.onLeftPressed: event => {
        if (work && part > 0) showPage(part - 1)
        else event.accepted = false
    }
    Keys.onRightPressed: event => {
        if (work && part + 1 < work.count) showPage(part + 1)
        else event.accepted = false
    }

    PixivWorker {
        id: related
        onMessage: data => {
            if (!gallery.work) return
            if (data.error) {
                gallery.suggestionsLoading = false
                gallery.suggestionError = data.error
            } else if (data.source === gallery.work.id && data.works) {
                gallery.suggestions = data.works
                restoreDelay.restart()
            }
        }
    }
    Timer {
        id: restoreDelay
        interval: 32
        onTriggered: {
            gallery.restoreReader()
            gallery.suggestionsLoading = false
        }
    }
    // Fetch only the visible rows plus two rows of look-ahead.
    Timer {
        id: fetchNearby
        interval: 65
        onTriggered: {
            if (!gallery.work || gallery.expanded || gallery.suggestionsLoading || !gallery.suggestions.length) return
            const rowHeight = similarGrid.cardHeight + similarGrid.spacing
            const start = Math.max(0, Math.floor((reader.contentY - similarGrid.y) / rowHeight) - 1)
            const end = Math.ceil((reader.contentY + reader.height - similarGrid.y) / rowHeight) + 2
            const missing = gallery.suggestions.slice(start * 2, end * 2)
                .filter(w => gallery.thumbnails[w.id] === undefined)
                .slice(0, 10).map(w => ({id:w.id, url:w.url}))
            if (!missing.length || (pictures.occupied && missing.some(w => pictures.requested.includes(w.id)))) return
            pictures.requested = missing.map(w => w.id)
            pictures.submit({action:"thumbs", rows:missing})
        }
    }
    PixivWorker {
        id: pictures
        property var requested: []
        property bool failed: false
        onMessage: data => {
            if (data.error) { failed = true; return }
            if (!data.id) return
            const cache = Object.assign({}, gallery.thumbnails)
            cache[data.id] = data.thumb
            gallery.thumbnails = cache
        }
        onOccupiedChanged: {
            if (occupied) failed = false
            else if (!failed) fetchNearby.restart()
        }
    }
    PixivWorker {
        id: feed
        onMessage: data => {
            if (data.error) {
                loading = false
                failure = data.error
            } else if (data.works) {
                restoring = true
                dirty = false
                items = data.works
                more = data.more
                if (personal) {
                    const history = cursors.slice(0, page)
                    if (more && Object.keys(more).length) history.push(more)
                    cursors = history
                }
                loading = false
                Qt.callLater(() => {
                    if (loading) return
                    view.forceLayout()
                    view.contentY = view.originY + Math.min(resumeY, Math.max(0, view.contentHeight - view.height))
                    restoring = false
                    checkpoint()
                })
            } else if (data.id) {
                const cache = Object.assign({}, thumbnails)
                cache[data.id] = data.thumb
                thumbnails = cache
            }
        }
    }
    PixivWorker {
        id: preview
        onMessage: data => {
            if (!gallery.work) return
            if (data.error) gallery.status = data.error
            else if (data.work?.id === gallery.work.id) gallery.work = data.work
            else if (data.id === work?.id && data.index === part) large = data.preview
        }
    }
    PixivWorker {
        id: action
        onMessage: data => {
            if (data.saved !== undefined) {
                if (work?.id === data.id) work = Object.assign({}, work, {saved:data.saved})
                const y = grid.contentY
                items = items.map(w => w.id === data.id ? Object.assign({}, w, {saved:data.saved}) : w)
                grid.forceLayout()
                grid.contentY = y
                dirty = true
                status = data.saved ? "Saved locally" : "Removed from Saved"

            } else {
                if (data.savedFolder) {
                    const nextSaved = Object.assign({}, gallery.savedInPreviewFolders)
                    nextSaved[data.savedFolder] = true
                    gallery.savedInPreviewFolders = nextSaved
                }
                status = data.error || data.status || ""
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 2
        spacing: 10
        visible: !gallery.work
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            GalleryButton {
                quiet: true
                iconName: "arrow_back"
                tooltip: gallery.history.length ? "Back" : (root.canNavigateBack ? "Back" : "Close")
                onClicked: gallery.history.length ? gallery.back() : root.navigateBack()
            }
            LabelText { text: "Pixiv"; font.pixelSize: 20; font.weight: Font.DemiBold }
            GalleryButton {
                iconName: "swap_horiz"
                text: "Wallhaven"
                tooltip: "Switch to Wallhaven"
                onClicked: root.switchMode("wallhaven", true)
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                implicitHeight: 36
                color: gallery.tile
                radius: 11
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 3
                    spacing: 8
                    LabelText { text: "search"; font.family: Theme.fontFamilyIcon; font.pixelSize: 18; color: Theme.accent }
                    TextField {
                        id: input
                        onTextEdited: gallery.checkpoint()
                        Layout.fillWidth: true
                        background: null
                        font.family: "Google Sans Flex"
                        font.pixelSize: 13
                        color: Theme.text
                        placeholderTextColor: Theme.subtext
                        placeholderText: "Search tags, artwork ID or @artist"
                        selectByMouse: true
                        onAccepted: gallery.search()
                    }
                    GalleryButton {
                        visible: input.text.length > 0
                        quiet: true
                        iconName: "close"
                        tooltip: "Clear search"
                        onClicked: gallery.load("Discover", "")
                    }
                }
            }
            GalleryButton {
                iconName: "person"
                tooltip: "Pixiv account"
                active: gallery.accountMenu || gallery.personal
                onClicked: { gallery.accountMenu = !gallery.accountMenu; gallery.filters = false }
            }
            GalleryButton { quiet: true; iconName: "close"; tooltip: "Close"; onClicked: root.collapseToIdle() }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: ["Discover", "Ranking", "Saved"]
                delegate: Item {
                    required property string modelData
                    implicitHeight: 36
                    implicitWidth: title.implicitWidth + 18
                    readonly property bool chosen: gallery.mode === modelData
                    LabelText {
                        id: title
                        anchors.centerIn: parent
                        text: parent.modelData
                        color: parent.chosen ? Theme.accent : tab.containsMouse ? Theme.text : Theme.subtext
                        font.weight: Font.Medium
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.chosen ? title.width : 0
                        height: 3
                        radius: 2
                        color: Theme.accent
                        Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    }
                    MouseArea {
                        id: tab
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!parent.chosen) gallery.load(parent.modelData, "")
                        }
                    }
                }
            }
            LabelText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                horizontalAlignment: Text.AlignRight
                color: Theme.subtext
                text: gallery.mode === "Artist" ? gallery.items[0]?.artist ?? "Artist"
                    : gallery.personal || gallery.mode === "Search" ? gallery.mode : ""
            }
            GalleryButton {
                visible: gallery.mode === "Ranking"
                text: gallery.period
                iconName: "date_range"
                tooltip: "Cycle daily, weekly and monthly"
                onClicked: {
                    gallery.filter("period", ({"Daily":"Weekly","Weekly":"Monthly","Monthly":"Daily"})[gallery.period])
                }
            }
            GalleryButton {
                text: gallery.shape === "All" ? "Filters" : gallery.shape
                iconName: "tune"
                active: gallery.filters
                onClicked: { gallery.filters = !gallery.filters; gallery.accountMenu = false }
            }
        }
        RowLayout {
            visible: gallery.filters
            Layout.fillWidth: true
            Repeater {
                model: ["All", "Wide", "Tall", "Desktop"]
                delegate: GalleryButton {
                    required property string modelData
                    Layout.fillWidth: true
                    text: modelData
                    active: gallery.shape === modelData
                    tooltip: modelData === "Desktop" ? "Landscape at least as large as your display" : ""
                    onClicked: { gallery.filter("shape", modelData) }
                }
            }
            GalleryButton {
                Layout.fillWidth: true
                text: "Hide AI"
                active: gallery.hideAI
                onClicked: { gallery.filter("hideAI", !gallery.hideAI) }
            }
        }
        RowLayout {
            visible: gallery.accountMenu
            Layout.fillWidth: true
            Repeater {
                model: ["For you", "Following", "Bookmarks"]
                delegate: GalleryButton {
                    required property string modelData
                    Layout.fillWidth: true
                    text: modelData
                    active: gallery.mode === modelData
                    tooltip: modelData === "Bookmarks" ? "Private Pixiv bookmarks" : ""
                    onClicked: { gallery.load(modelData, "") }
                }
            }
            GalleryButton {
                iconName: "open_in_new"
                text: "Sign in on Pixiv"
                tooltip: "Browser sign-in only. Connect separately for personal feeds."
                onClicked: Qt.openUrlExternally("https://accounts.pixiv.net/login")
            }
            GalleryButton {
                iconName: "key"
                text: "Connect feeds"
                tooltip: "Enter a Pixiv refresh token privately in Kitty"
                onClicked: Quickshell.execDetached(["kitty", "--hold", feed.python, feed.script, "connect"])
            }
        }
        LabelText {
            visible: gallery.accountMenu
            Layout.fillWidth: true
            text: "Browser sign-in is separate. For personal feeds, use Connect feeds and enter your refresh token in Kitty."
            font.pixelSize: 12
            color: Theme.subtext
        }
        RowLayout {
            Layout.fillWidth: true
            visible: !gallery.filters && !gallery.accountMenu && ["Discover","Search"].includes(gallery.mode)
            spacing: 6
            Repeater {
                model: [["Dusk","夕暮れ"], ["City lights","夜景"], ["Anime skies","空"], ["Silhouettes","シルエット"], ["Seaside","海"], ["Starry night","星空"]]
                delegate: GalleryButton {
                    required property var modelData
                    Layout.fillWidth: true
                    text: modelData[0]
                    tooltip: "#" + modelData[1]
                    active: gallery.query === modelData[1]
                    onClicked: if (!active) gallery.load("Search", modelData[1])
                }
            }
        }
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            GridView {
                id: grid
                onContentYChanged: gallery.checkpoint()
                anchors.fill: parent
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                cellWidth: width / 2
                cellHeight: Math.round((cellWidth - 5) * (gallery.shape === "Tall" ? 1.18 : 0.61)) + 10
                visible: gallery.mode !== "Artists"
                model: gallery.mode === "Artists" ? [] : gallery.items
                delegate: Item {
                    id: tileItem
                    required property var modelData
                    required property int index
                    width: grid.cellWidth
                    height: grid.cellHeight
                    ClippingRectangle {
                        x: tileItem.index % 2 ? 5 : 0
                        width: parent.width - 5
                        height: parent.height - 10
                        radius: 12
                        color: gallery.tile
                        LabelText {
                            anchors.centerIn: parent
                            text: gallery.thumbnails[tileItem.modelData.id] === "" ? "Preview unavailable" : "image"
                            font.family: text === "image" ? Theme.fontFamilyIcon : "Google Sans Flex"
                            color: Theme.subtext
                        }
                        Image {
                            anchors.fill: parent
                            asynchronous: true
                            source: gallery.thumbnails[tileItem.modelData.id] || ""
                            fillMode: Image.PreserveAspectCrop
                            opacity: status === Image.Ready ? 1 : 0
                            scale: hover.containsMouse ? 1.035 : 1
                            Behavior on scale { NumberAnimation { duration: 230; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: 86
                            gradient: Gradient {
                                GradientStop { position: 0; color: "transparent" }
                                GradientStop { position: 1; color: "#df08090d" }
                            }
                        }
                        Column {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 13
                            spacing: 3
                            LabelText {
                                width: parent.width
                                text: tileItem.modelData.title
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                color: "white"
                            }
                            LabelText {
                                width: parent.width
                                text: tileItem.modelData.artist + "   ·   " + tileItem.modelData.width + " × " + tileItem.modelData.height
                                color: "#dedfe6"
                                font.pixelSize: 12
                            }
                        }
                        Rectangle {
                            visible: tileItem.modelData.count > 1
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 10
                            color: "#ba101218"
                            width: countLabel.implicitWidth + 18
                            height: 24
                            radius: 8
                            LabelText {
                                id: countLabel
                                anchors.centerIn: parent
                                text: tileItem.modelData.count + " images"
                                color: "white"
                                font.pixelSize: 11
                            }
                        }
                        MouseArea {
                            id: hover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: gallery.openWork(tileItem.modelData)
                        }
                    }
                }
            }
            ListView {
                id: artists
                onContentYChanged: gallery.checkpoint()
                anchors.fill: parent
                visible: gallery.mode === "Artists"
                model: visible ? gallery.items : []
                spacing: 6
                clip: true
                delegate: GalleryButton {
                    required property var modelData
                    width: ListView.view.width
                    text: modelData.name + "  ·  @" + modelData.handle
                    iconName: "person"
                    onClicked: {
                        gallery.load("Artist", modelData.user)
                    }
                }
            }
            ColumnLayout {
                anchors.centerIn: parent
                visible: gallery.items.length === 0
                spacing: 12
                BusyIndicator { Layout.alignment: Qt.AlignHCenter; running: gallery.loading; visible: running }
                LabelText {
                    Layout.alignment: Qt.AlignHCenter
                    text: gallery.loading ? "Loading illustrations…" : gallery.failure ||
                        (gallery.mode === "Saved" ? "Save illustrations with the heart in the preview." : "No matches on this page. Try All or another page.")
                    color: Theme.subtext
                }
                GalleryButton {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !gallery.loading
                    text: gallery.failure ? "Retry" : "Show all sizes"
                    onClicked: {
                        if (!gallery.failure) gallery.filter("shape", "All")
                        else gallery.load(gallery.mode, gallery.query, gallery.page, false, gallery.resumeY)
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            LabelText {
                Layout.fillWidth: true
                color: Theme.subtext
                text: gallery.storageError || "Page " + gallery.page + "   ·   " + gallery.items.length + (gallery.mode === "Artists" ? " artists" : " illustrations")
            }
            GalleryButton {
                iconName: "refresh"
                tooltip: "Refresh this page"
                quiet: true
                enabled: !gallery.loading && !action.occupied
                onClicked: gallery.load(gallery.mode, gallery.query, gallery.page, false, gallery.offset(), false, true)
            }
            GalleryButton {
                text: "Previous"
                iconName: "arrow_back"
                enabled: gallery.page > 1 && !gallery.loading
                onClicked: gallery.load(gallery.mode, gallery.query, gallery.page - 1)
            }
            GalleryButton {
                text: "Next page"
                iconName: "arrow_forward"
                primary: true
                trailing: true
                enabled: !gallery.loading && (gallery.personal ? gallery.cursors.length > gallery.page : !!gallery.more)
                onClicked: gallery.load(gallery.mode, gallery.query, gallery.page + 1)
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 2
        visible: !!gallery.work
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            GalleryButton { iconName: "arrow_back"; tooltip: "Back"; onClicked: gallery.back() }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 1
                LabelText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: gallery.work?.title || "Pixiv"
                    font.pixelSize: 16
                    font.weight: Font.Normal
                }
                LabelText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    visible: !!gallery.work?.artist
                    text: (gallery.work?.artist || "") + "   ·   " + (gallery.work?.width || "") + " × " + (gallery.work?.height || "")
                    color: artistHover.containsMouse ? Theme.accent : Theme.subtext
                    font.pixelSize: 12
                    MouseArea {
                        id: artistHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: gallery.load("Artist", gallery.work.user)
                    }
                }
            }
            Wall.WallpaperAuditionActions { audition: root.wallpaperAudition }
            GalleryButton {
                visible: !!gallery.work?.user
                iconName: "person"
                text: "Artist"
                tooltip: "Browse this artist"
                onClicked: gallery.load("Artist", gallery.work.user)
            }
            GalleryButton {
                iconName: gallery.work?.saved ? "favorite" : "favorite_border"
                active: !!gallery.work?.saved
                tooltip: active ? "Remove from Saved" : "Save locally"
                enabled: !action.occupied && !!gallery.work?.id
                onClicked: gallery.perform("favorite")
            }
            GalleryButton {
                iconName: "bookmark_add"
                tooltip: "Private Pixiv bookmark"
                enabled: !action.occupied
                onClicked: gallery.perform("bookmark")
            }
            GalleryButton {
                iconName: gallery.expanded ? "close_fullscreen" : "open_in_full"
                tooltip: gallery.expanded ? "Show suggestions" : "Larger preview"
                onClicked: gallery.expanded = !gallery.expanded
            }
            GalleryButton {
                visible: reader.contentY > 150
                iconName: "vertical_align_top"
                tooltip: "Back to artwork"
                onClicked: { reader.cancelFlick(); reader.contentY = 0 }
            }
            GalleryButton { quiet: true; iconName: "close"; tooltip: "Close and resume later"; onClicked: root.collapseToIdle() }
        }
        Flickable {
            id: reader
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: body.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 5 }
            onContentYChanged: {
                if (!gallery.expanded && !gallery.suggestionsLoading && gallery.work) {
                    gallery.readerOffset = Math.max(0, contentY)
                    gallery.checkpoint()
                    if (!fetchNearby.running) fetchNearby.start()
                }
            }
            ColumnLayout {
                id: body
                width: reader.width
                spacing: 10
                ClippingRectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: gallery.expanded ? reader.height - 42 : Math.round(reader.height * 0.61)
                    radius: 14
                    color: gallery.tile
                    Image {
                        id: artwork
                        anchors.fill: parent
                        source: gallery.work ? gallery.large || (gallery.part === 0 ? gallery.thumbnails[gallery.work.id] || "" : "") : ""
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        sourceSize.width: 1700
                        retainWhileLoading: false
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: gallery.expanded = !gallery.expanded
                    }
                    BusyIndicator { anchors.centerIn: parent; running: preview.occupied && !gallery.large; visible: running }
                    GalleryButton {
                        anchors.centerIn: parent
                        visible: !!gallery.work && !preview.occupied && !action.occupied
                            && (!gallery.large || artwork.status === Image.Error)
                        text: "Retry preview"
                        iconName: "refresh"
                        onClicked: gallery.showPage(gallery.part)
                    }
                    Rectangle {
                        visible: (gallery.work?.count ?? 0) > 1
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 8
                        color: Theme.glassSurface(Theme.bgTile, 0.72)
                        radius: 11
                        width: imageNav.implicitWidth
                        height: 32
                        RowLayout {
                            id: imageNav
                            anchors.centerIn: parent
                            spacing: 0
                            GalleryButton {
                                quiet: true
                                iconName: "chevron_left"
                                tooltip: "Previous image"
                                enabled: gallery.part > 0
                                onClicked: gallery.showPage(gallery.part - 1)
                            }
                            LabelText { text: (gallery.part + 1) + " / " + (gallery.work?.count ?? 1) }
                            GalleryButton {
                                quiet: true
                                iconName: "chevron_right"
                                tooltip: "Next image"
                                enabled: gallery.part + 1 < (gallery.work?.count ?? 1)
                                onClicked: gallery.showPage(gallery.part + 1)
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    ListView {
                        id: tags
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        clip: true
                        orientation: ListView.Horizontal
                        spacing: 5
                        visible: !gallery.status
                        model: gallery.work?.tags ?? []
                        delegate: GalleryButton {
                            required property string modelData
                            width: Math.min(implicitWidth, 175)
                            text: "#" + modelData
                            tooltip: "Search " + modelData
                            horizontalPadding: 8
                            onClicked: gallery.load("Search", modelData)
                        }
                    }
                    LabelText {
                        visible: !!gallery.status
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: gallery.status
                        color: Theme.subtext
                        font.pixelSize: 12
                    }
                    GalleryButton {
                        visible: !!gallery.status && !action.occupied
                        iconName: "close"
                        quiet: true
                        tooltip: "Show tags"
                        onClicked: gallery.status = ""
                    }
                }

                // Collapsible Save-to-Theme Folder Picker
                Rectangle {
                    visible: gallery.saveThemePickerOpen
                    Layout.fillWidth: true
                    implicitHeight: pixivThemeCol.implicitHeight + 24
                    radius: 14
                    color: Theme.glassCard

                    ColumnLayout {
                        id: pixivThemeCol
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14; rightMargin: 14 }
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: "folder_copy"
                                font.family: Theme.fontFamilyIcon
                                font.pixelSize: 15
                                font.variableAxes: ({ "FILL": 1 })
                                renderType: Text.NativeRendering
                                color: Theme.accent
                            }
                            LabelText {
                                text: "Save copy to theme folder"
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: Theme.text
                            }
                            LabelText {
                                Layout.fillWidth: true
                                text: "~/Pictures/Wallpapers/<Theme>/"
                                font.pixelSize: 11
                                color: Theme.subtext
                                elide: Text.ElideLeft
                            }
                            GalleryButton {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                horizontalPadding: 0
                                iconName: "close"
                                quiet: true
                                tooltip: "Close folder picker"
                                onClicked: gallery.saveThemePickerOpen = false
                            }
                        }

                        Flow {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: gallery.themeDestinations
                                delegate: Rectangle {
                                    id: pixivDestChip
                                    required property var modelData
                                    readonly property bool isSaved: !!gallery.savedInPreviewFolders[modelData.name]
                                    readonly property bool isActiveTheme: !modelData.isGeneral && gallery.resolvedThemeName.toLowerCase() === modelData.name.toLowerCase()

                                    implicitHeight: 32
                                    implicitWidth: pixivDestRow.implicitWidth + 22
                                    radius: 10
                                    color: isSaved
                                        ? Theme.accent
                                        : (pixivDestMa.containsMouse ? Theme.glassHighest : Theme.glassHigh)
                                    border.width: isActiveTheme && !isSaved ? 1 : 0
                                    border.color: Qt.alpha(Theme.accent, 0.55)
                                    opacity: action.occupied ? 0.55 : 1.0
                                    Behavior on color { ColorAnimation { duration: 110 } }

                                    RowLayout {
                                        id: pixivDestRow
                                        anchors.centerIn: parent
                                        spacing: 7

                                        Rectangle {
                                            visible: !pixivDestChip.modelData.isGeneral && !pixivDestChip.isSaved
                                            Layout.preferredWidth: 9
                                            Layout.preferredHeight: 9
                                            radius: 4.5
                                            color: pixivDestChip.modelData.color || Theme.accent
                                        }
                                        Text {
                                            visible: pixivDestChip.isSaved || pixivDestChip.modelData.isGeneral
                                            text: pixivDestChip.isSaved ? "check" : "folder"
                                            font.family: Theme.fontFamilyIcon
                                            font.pixelSize: 14
                                            renderType: Text.NativeRendering
                                            color: pixivDestChip.isSaved ? Theme.onAccent : Theme.subtext
                                        }
                                        LabelText {
                                            text: pixivDestChip.modelData.name
                                            font.pixelSize: 12
                                            font.weight: (pixivDestChip.isSaved || pixivDestChip.isActiveTheme) ? Font.Medium : Font.Normal
                                            color: pixivDestChip.isSaved ? Theme.onAccent : Theme.text
                                        }
                                    }

                                    MouseArea {
                                        id: pixivDestMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: !action.occupied
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: gallery.perform("download", pixivDestChip.modelData.name)
                                    }
                                }
                            }
                        }
                    }
                }

                // Bottom Expressive Action Buttons (aligned with Wallhaven)
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    spacing: 8

                    GalleryButton {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        primary: true
                        text: "Set wallpaper"
                        iconName: "wallpaper"
                        tooltip: "Save to " + gallery.defaultTargetFolderLabel() + " and apply"
                        enabled: !action.occupied
                        onClicked: gallery.perform("apply")
                    }

                    GalleryButton {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        iconName: "download"
                        text: "Save to " + gallery.defaultTargetFolderLabel()
                        tooltip: "Save to ~/Pictures/Wallpapers/" + gallery.defaultTargetFolderLabel() + " without applying"
                        enabled: !action.occupied
                        onClicked: gallery.perform("download")
                    }

                    GalleryButton {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        iconName: "folder_copy"
                        text: "Save to theme"
                        active: gallery.saveThemePickerOpen
                        tooltip: "Pick any theme folder to save a copy"
                        enabled: !action.occupied
                        onClicked: gallery.saveThemePickerOpen = !gallery.saveThemePickerOpen
                    }

                    GalleryButton {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        iconName: "open_in_new"
                        text: "Open link"
                        tooltip: "Open on Pixiv"
                        onClicked: if (gallery.work?.id) Qt.openUrlExternally("https://www.pixiv.net/artworks/" + gallery.work.id)
                    }
                }

                RowLayout {
                    visible: !gallery.expanded
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    spacing: 9
                    LabelText {
                        text: "More like this"
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }
                    LabelText {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        color: Theme.subtext
                        font.pixelSize: 12
                        text: gallery.suggestionsLoading ? "Finding artwork…" : gallery.suggestionError ||
                            (gallery.suggestions.length ? gallery.suggestions.length + " illustrations" : "No matches with these filters")
                    }
                    GalleryButton {
                        visible: !gallery.suggestionsLoading && !gallery.suggestions.length
                        text: "Retry"
                        onClicked: gallery.requestSuggestions()
                    }
                }
                Grid {
                    id: similarGrid
                    visible: !gallery.expanded
                    Layout.fillWidth: true
                    columns: 2
                    spacing: 10
                    readonly property real cardWidth: Math.floor((reader.width - spacing) / 2)
                    readonly property int cardHeight: Math.round(cardWidth * (gallery.shape === "Tall" ? 1.08 : 0.58))
                    Repeater {
                        model: gallery.suggestions
                        delegate: ClippingRectangle {
                            id: suggestion
                            required property var modelData
                            width: similarGrid.cardWidth
                            height: similarGrid.cardHeight
                            radius: 12
                            color: gallery.tile
                            readonly property real itemTop: similarGrid.y + y
                            readonly property bool nearby: itemTop + height > reader.contentY - 2 * height &&
                                itemTop < reader.contentY + reader.height + 2 * height
                            LabelText {
                                anchors.centerIn: parent
                                text: gallery.thumbnails[suggestion.modelData.id] === "" ? "Preview unavailable" : "image"
                                font.family: text === "image" ? Theme.fontFamilyIcon : "Google Sans Flex"
                                color: Theme.subtext
                            }
                            Image {
                                anchors.fill: parent
                                source: suggestion.nearby ? gallery.thumbnails[suggestion.modelData.id] || "" : ""
                                sourceSize.width: 720
                                asynchronous: true
                                fillMode: Image.PreserveAspectCrop
                                opacity: status === Image.Ready ? 1 : 0
                                scale: suggestionHover.containsMouse ? 1.035 : 1
                                Behavior on opacity { NumberAnimation { duration: 130 } }
                                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            }
                            Rectangle {
                                width: parent.width
                                height: 88
                                anchors.bottom: parent.bottom
                                gradient: Gradient {
                                    GradientStop { position: 0; color: "transparent" }
                                    GradientStop { position: 1; color: "#ed07090c" }
                                }
                            }
                            Column {
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.margins: 13
                                spacing: 3
                                LabelText {
                                    width: parent.width
                                    color: "white"
                                    font.weight: Font.DemiBold
                                    font.pixelSize: 15
                                    text: suggestion.modelData.title
                                }
                                LabelText {
                                    width: parent.width
                                    text: suggestion.modelData.artist + "   ·   " + suggestion.modelData.width + " × " + suggestion.modelData.height
                                    color: "#dedfe6"
                                    font.pixelSize: 12
                                }
                            }
                            MouseArea {
                                id: suggestionHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: gallery.openWork(suggestion.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
