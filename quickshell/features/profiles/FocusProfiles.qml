import "../../components" as Ui
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../.."
import "../../modules/matusnip" as Matus

FocusScope {
    id: page
    anchors.fill: parent
    focus: true
    readonly property string script: Quickshell.shellPath("scripts/focus_profiles.py")
    property var profiles: []
    property int current: -1
    property var rows: []
    property string error: ""
    property int skipped: 0
    readonly property bool session: rows.some(r => r.window !== undefined)
    property bool ready: false
    property bool confirming: false
    property var nextProfiles: []
    readonly property bool searching: query.text.trim().length > 0
    readonly property bool dirty: current < 0 ? title.text.length > 0 || rows.length > 0
        : title.text !== profiles[current]?.name || JSON.stringify(rows) !== JSON.stringify(profiles[current]?.apps)
    readonly property int targetHeight: editing || !ready ? 410 + (session ? 44 : 0) : 88 + Math.min(4, Math.max(1, profiles.length)) * 74
    property bool editing: false
    property real _subpageReveal: 1.0
    property int _subpageDir: 1
    onEditingChanged: {
        _subpageDir = editing ? 1 : -1;
        _subpageReveal = 0.0;
        _subpageAnim.restart();
    }
    NumberAnimation {
        id: _subpageAnim
        target: page
        property: "_subpageReveal"
        from: 0.0
        to: 1.0
        duration: 150
        easing.type: Easing.OutCubic
    }
    Keys.onEscapePressed: event => {
        if (confirming) confirming = false;
        else if (customIndex >= 0) customIndex = -1;
        else back();
        event.accepted = true;
    }
    property bool selectedOnly: false
    onSelectedOnlyChanged: customIndex = -1
    property int customIndex: -1
    readonly property var available: {
        const pins = root.appDock.pinnedIds;
        const rank = a => {
            const idx = pins.indexOf(a.id.replace(/\.desktop$/, ""));
            return idx < 0 ? pins.length : idx;
        };
        return root.cachedApps.filter(a => a.id).sort((a,b) => rank(a)-rank(b));
    }
    readonly property var results: {
        if (selectedOnly) return rows;
        const q = query.text.trim().toLowerCase();
        if (!q) return available;
        return available.filter(a => a.searchName.includes(q) || a.id.toLowerCase().includes(q))
            .sort((a,b) => Number(b.searchName.startsWith(q))-Number(a.searchName.startsWith(q)));
    }
    function edit(i) {
        choose(i);
        editing = true;
        selectedOnly = i >= 0;
        Qt.callLater(() => { if (i < 0) title.forceActiveFocus(); else list.forceActiveFocus() });
    }
    function back() {
        if (editing && profiles.length) {
            editing = false;
            choose(-1);
        } else root.navigateBack();
    }
    function choose(i) {
        skipped = 0;
        current = i;
        selectedOnly = false;
        customIndex = -1;
        title.text = profiles[i]?.name ?? "";
        rows = profiles[i]?.apps ?? [];
        query.clear();
        confirming = false;
        error = "";
    }
    function restoreDraft(data: var): void {
        if (!data.apps.length) {
            error = "No supported windows on numbered workspaces";
            return;
        }
        if (!editing) edit(-1);
        const remaining = rows.slice();
        const captured = data.apps.map(item => {
            let i = remaining.findIndex(r => r.window && r.window === item.window);
            if (i < 0) i = remaining.findIndex(r => r.id === item.id
                && (!r.window || !data.apps.some(a => a.window === r.window)));
            if (i >= 0) remaining.splice(i, 1);
            return item;
        });
        rows = captured.concat(remaining);
        if (!title.text.trim()) {
            const base = "Session " + Qt.formatDateTime(new Date(), "dd MMM · HH:mm");
            let name = base;
            for (let n = 2; profiles.some(p => p.name === name); ++n) name = base + " (" + n + ")";
            title.text = name;
        }
        error = "";
        skipped = data.skipped;
        query.clear();
        selectedOnly = true;
        list.positionViewAtBeginning();
        title.forceActiveFocus();
        title.selectAll();
    }
    Process {
        id: snapshot
        command: ["python3", page.script, "capture"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { page.restoreDraft(JSON.parse(text)); }
                catch (e) { page.error = "Could not read open windows"; }
            }
        }
        onExited: code => { if (code) page.error = "Could not capture session" }
    }
    function assign(app, ws, index = -1) {
        const pos = selectedOnly && index >= 0 ? index : rows.findIndex(r => r.id === app.id);
        const old = rows[pos];
        const item = old ? Object.assign({}, old, {ws:ws})
                         : {id:app.id, name:app.name, icon:app.iconName || app.icon || "", ws:ws};
        if (ws > 5 && old?.ws === ws) ws = 0;
        if (!ws) rows = rows.filter((r,i) => i !== pos);
        else if (old) rows = rows.map((r,i) => i === pos ? item : r);
        else rows = rows.concat([item]);
        error = "";
        customIndex = -1;
        if (!rows.length) selectedOnly = false;
        if (searching && ws) {
            query.selectAll();
            query.forceActiveFocus();
        }
    }
    function persist(remove) {
        const updated = profiles.slice();
        const name = title.text.trim();
        if (remove) updated.splice(current, 1);
        else {
            if (updated.some((p,i) => i !== current && p.name.toLowerCase() === name.toLowerCase())) {
                error = "Choose a different name"; return;
            }
            updated[current < 0 ? updated.length : current] = {name:name, apps:rows};
        }
        nextProfiles = updated;
        writer.running = true;
    }
    Component.onCompleted: if (!root.desktopEntriesIndexed) root.syncDesktopEntries()
    Process {
        command: ["python3", page.script, "load"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text.trim()) return;
                page.profiles = JSON.parse(text);
                if (!page.profiles.length) page.edit(-1);
                page.ready = true;

            }
        }
        onExited: code => { if (code) page.error = "Could not load profiles" }
    }
    Process {
        id: writer
        command: ["python3", page.script, "save"]
        stdinEnabled: true
        onStarted: write(JSON.stringify(page.nextProfiles) + "\n")
        onExited: code => {
            if (code) { page.error = "Save failed"; return; }
            page.profiles = page.nextProfiles;
            page.choose(-1);
            if (page.profiles.length) page.editing = false;
            else page.edit(-1);
        }
    }
    component Label: Text {
        textFormat: Text.PlainText
        font.family: "Google Sans Flex"
        font.pixelSize: 14
        color: Theme.text
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    component Field: Rectangle {
        property alias input: field
        property string hint
        property string glyph
        Layout.fillWidth: true
        implicitHeight: 40
        radius: 13
        color: Theme.glassHigh
        Matus.MatusIcon {
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            text: parent.glyph
            font.pixelSize: 18
            color: field.activeFocus ? Theme.accent : Theme.subtext
        }
        TextInput {
            id: field
            anchors.fill: parent
            anchors.leftMargin: 38
            anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            font.family: "Google Sans Flex"
            font.pixelSize: 14
            color: Theme.text
            maximumLength: 80
            clip: true
            selectByMouse: true
            Label { anchors.verticalCenter: parent.verticalCenter; visible: !field.text; text: parent.parent.hint; color: Theme.subtext }
        }
    }
    readonly property alias title: nameField.input
    readonly property alias query: searchField.input
    component AppIcon: Image {
        required property var app
        source: Quickshell.iconPath(app.iconName || app.icon || "application-x-executable", "application-x-executable")
        sourceSize: Qt.size(28,28)
        width: 28
        height: 28
        asynchronous: true
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10
        enabled: !writer.running && !snapshot.running
        RowLayout {
            spacing: 10
            Ui.IslandButton { iconName: "arrow_back"; Accessible.name: "Back"; onClicked: page.back() }
            Label {
                Layout.fillWidth: true
                text: page.editing ? (page.current < 0 ? "New focus profile" : "Edit focus profile") : "Focus profiles"
                font.pixelSize: 19
                font.weight: Font.Normal
            }
            Ui.IslandButton {
                visible: page.ready && !page.confirming
                text: page.editing && page.rows.length ? "Merge desktop" : "Capture session"
                onClicked: snapshot.running = true
            }
            Ui.IslandButton { visible: !page.editing && page.ready; text: "New profile"; active: true; onClicked: page.edit(-1) }
            Ui.IslandButton { visible: page.editing && page.current >= 0; iconName: "delete"; Accessible.name: "Delete profile"; onClicked: page.confirming = !page.confirming }
            Ui.IslandButton { iconName: "close"; Accessible.name: "Close"; onClicked: root.collapseToIdle() }
        }
        Label { visible: !page.editing && !!page.error; text: page.error }
        ListView {
            visible: !page.editing
            opacity: page._subpageReveal
            transform: Translate { x: (1.0 - page._subpageReveal) * 8 * page._subpageDir }
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            model: page.profiles
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: ListView.view.width
                height: 68
                radius: 16
                color: Theme.glassLow
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 10
                    Column {
                        Layout.fillWidth: true
                        spacing: 3
                        Label { width: parent.width; text: modelData.name; font.pixelSize: 16; font.weight: Font.Medium }
                        Label { width: parent.width; text: "Workspaces  " + Array.from(new Set(modelData.apps.map(a => a.ws))).sort((a,b)=>a-b).join("  ·  "); color: Theme.subtext; font.pixelSize: 12 }
                    }
                    Row {
                        spacing: 5
                        Repeater {
                            model: modelData.apps.slice(0,4)
                            AppIcon { required property var modelData; app: modelData }
                        }
                    }
                    Label { visible: modelData.apps.length > 4; text: "+" + (modelData.apps.length-4); color: Theme.subtext }
                    Ui.IslandButton { iconName: "edit"; Accessible.name: "Edit profile"; onClicked: page.edit(index) }
                    Ui.IslandButton {
                        text: modelData.apps.some(a => a.window !== undefined) ? "Restore" : "Start"
                        active: true
                        onClicked: {
                            Quickshell.execDetached(["python3",page.script,"run",String(index)]);
                            root.collapseToIdle();
                        }
                    }
                }
            }
        }
        RowLayout {
            visible: page.editing
            opacity: page._subpageReveal
            transform: Translate { x: (1.0 - page._subpageReveal) * 8 * page._subpageDir }
            spacing: 8
            Field { id: nameField; glyph: "edit"; hint: "Name, e.g. Coding"; Layout.preferredWidth: 210; input.onAccepted: query.forceActiveFocus() }
            Field {
                id: searchField
                Layout.preferredWidth: 320
                glyph: "search"
                hint: "Search apps"
                input.onTextChanged: {
                    if (input.text) page.selectedOnly = false;
                    page.customIndex = -1;
                    list.positionViewAtBeginning();
                }
                input.onAccepted: if (page.results.length && page.searching) page.assign(page.results[0],1)
            }
        }
        RowLayout {
            visible: page.editing && page.session
            opacity: page._subpageReveal
            transform: Translate { x: (1.0 - page._subpageReveal) * 8 * page._subpageDir }
            Layout.preferredHeight: 34
            spacing: 9
            Matus.MatusIcon { text: "layers"; color: Theme.accent; font.pixelSize: 19 }
            Label {
                Layout.fillWidth: true
                text: page.rows.length + (page.rows.length === 1 ? " window" : " windows")
                    + "  ·  Workspaces  " + Array.from(new Set(page.rows.map(r => r.ws))).sort((a,b)=>a-b).join("  ·  ")
                color: Theme.accent
                font.pixelSize: 13
            }
            Label {
                visible: page.skipped > 0
                text: page.skipped + " special or unsupported"
                color: Theme.subtext
                font.pixelSize: 12
            }
        }
        Rectangle {
            visible: page.editing
            opacity: page._subpageReveal
            transform: Translate { x: (1.0 - page._subpageReveal) * 8 * page._subpageDir }
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 16
            color: Theme.glassLow
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 4
                RowLayout {
                    Layout.leftMargin: 6
                    Layout.rightMargin: 6
                    Layout.preferredHeight: 30
                    Label { Layout.fillWidth: true; text: page.selectedOnly ? "Selected apps" : "Applications"; color: Theme.subtext; font.pixelSize: 13 }
                    Label { Layout.preferredWidth: 240; text: "Choose workspace"; horizontalAlignment: Text.AlignHCenter; color: Theme.subtext; font.pixelSize: 13 }
                }
                ListView {
                    id: list
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: page.results
                    onMovementStarted: page.customIndex = -1
                    Label { visible: list.count === 0; anchors.centerIn: parent; text: "No matching apps"; color: Theme.subtext }
                    delegate: Rectangle {
                        id: row
                        required property int index
                        required property var modelData
                        readonly property int ws: page.selectedOnly ? modelData.ws : page.rows.find(r=> r.id === modelData.id)?.ws ?? 0
                        width: ListView.view.width
                        height: 44
                        radius: 11
                        color: ws ? Qt.alpha(Theme.accent,.085) : over.hovered ? Qt.alpha(Theme.text,.04) : "transparent"
                        Behavior on color { ColorAnimation { duration: 110 } }
                        HoverHandler { id: over }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 6
                            spacing: 10
                            AppIcon { app: row.modelData }
                            Label { Layout.fillWidth: true; text: row.modelData.name; color: row.ws ? Theme.accent : Theme.text }
                            Row {
                                spacing: 4
                                Repeater {
                                    model: 5
                                    Rectangle {
                                        required property int index
                                        readonly property bool picked: row.ws === index+1
                                        width: 36
                                        height: 32
                                        radius: 10
                                        color: picked ? Theme.accent : hover.hovered ? Theme.glassHighest : Theme.glassHigh
                                        Label { anchors.centerIn: parent; text: index+1; color: parent.picked ? Theme.onAccent : Theme.text }
                                        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                                        TapHandler { onTapped: page.assign(row.modelData, parent.picked ? 0 : parent.index+1, row.index) }
                                        Accessible.name: "Workspace " + (index+1)
                                    }
                                }
                                Rectangle {
                                    width: 40
                                    height: 32
                                    radius: 10
                                    color: row.ws > 5 ? Theme.accent : extra.hovered ? Theme.glassHighest : Theme.glassHigh
                                    HoverHandler { id: extra; cursorShape: Qt.PointingHandCursor }
                                    Label {
                                        visible: !custom.visible
                                        anchors.centerIn: parent
                                        text: row.ws > 5 ? row.ws : "…"
                                        color: row.ws > 5 ? Theme.onAccent : Theme.text
                                    }
                                    TapHandler {
                                        onTapped: {
                                            page.customIndex = row.index;
                                            custom.text = row.ws > 5 ? row.ws : "";
                                            custom.forceActiveFocus();
                                            custom.selectAll();
                                        }
                                    }
                                    TextInput {
                                        id: custom
                                        visible: page.customIndex === row.index
                                        anchors.centerIn: parent
                                        color: row.ws > 5 ? Theme.onAccent : Theme.text
                                        validator: IntValidator { bottom: 1; top: 999 }
                                        maximumLength: 3
                                        onAccepted: page.assign(row.modelData, Number(text), row.index)
                                        onActiveFocusChanged: if (!activeFocus && visible) page.customIndex = -1
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        RowLayout {
            visible: page.editing
            opacity: page._subpageReveal
            transform: Translate { x: (1.0 - page._subpageReveal) * 8 * page._subpageDir }
            spacing: 8
            Ui.IslandButton {
                visible: !page.confirming
                text: page.selectedOnly ? "All apps" : page.rows.length + " selected"
                enabled: page.rows.length > 0
                onClicked: { query.clear(); page.selectedOnly = !page.selectedOnly; list.positionViewAtBeginning() }
            }
            Label {
                Layout.fillWidth: true
                text: page.error || (page.confirming ? "Delete this profile?" : page.customIndex >= 0 ? "Type a number and press Enter" : page.rows.length ? "Tap again to remove" : "Pick a number to add an app")
                color: Theme.subtext
                font.pixelSize: 12
            }
            Ui.IslandButton { visible: page.confirming; text: "Cancel"; onClicked: page.confirming = false }
            Ui.IslandButton {
                active: true
                text: page.confirming ? "Delete" : page.current < 0 ? "Save profile" : "Save changes"
                enabled: page.confirming || (!!title.text.trim() && page.rows.length > 0 && page.dirty)
                onClicked: page.persist(page.confirming)
            }
        }
    }
}
