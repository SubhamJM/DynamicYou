import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../.."
import "../../modules/matusnip" as Matus

Item {
    id: git
    property string path: ""
    property string file: ""
    property string revision: ""
    property var commits: []
    property var detail: ({})
    property var diff: ({})
    property string problem: ""
    property string wanted: ""
    readonly property bool busy: worker.running
    readonly property string title: file ? file.split("/").pop() : "History  ·  " + path.split("/").pop()

    function request(): void {
        problem = ""
        wanted = JSON.stringify({path, oid: revision, file})
        if (!worker.running) worker.startRequest()
    }
    function open(repo: string, name: string): void {
        path = repo
        diff = ({})
        file = name
        revision = ""
        commits = []
        detail = ({})
        focus = true
        forceActiveFocus()
        request()
    }
    function back(): void {
        if (file && revision) {
            file = ""
            wanted = ""
            problem = ""
        } else {
            wanted = ""
            path = ""
        }
    }
    function pick(index: int): void {
        if (!commits[index]) return
        history.currentIndex = index
        revision = commits[index].oid
        detail = ({})
        request()
    }
    function showFile(name: string): void {
        file = name
        diff = ({})
        request()
    }
    Keys.onPressed: event => {
        if (file || ![Qt.Key_Up,Qt.Key_Down].includes(event.key)) return
        pick(history.currentIndex + (event.key === Qt.Key_Up ? -1 : 1))
        event.accepted = true
    }
    Process {
        id: worker
        property string key
        function startRequest(): void {
            key = git.wanted
            running = true
        }
        command: ["python3", Quickshell.shellPath("scripts/developer_dashboard.py"), "inspect"]
        stdinEnabled: true
        onStarted: write(key + "\n")
        stdout: StdioCollector { id: result }
        onExited: {
            if (key === git.wanted) {
                try {
                    const data = JSON.parse(result.text)
                    if (data.error) git.problem = data.error
                    else if (git.file) git.diff = data
                    else if (git.revision) git.detail = data
                    else {
                        git.commits = data.rows
                        if (data.rows.length) git.pick(0)
                        else git.problem = "No commits yet"
                    }
                } catch (e) { git.problem = "Git preview unavailable" }
            }
            if (git.wanted && key !== git.wanted && !running) startRequest()
        }
    }
    component Label: Text {
        textFormat: Text.PlainText
        font.family: "Google Sans Flex"
        font.pixelSize: 14
        color: Theme.text
        renderType: Text.NativeRendering
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    component Minor: Label { color: Theme.subtext; font.pixelSize: 12 }
    RowLayout {
        anchors.fill: parent
        spacing: 14
        visible: !git.file
        ListView {
            id: history
            Layout.preferredWidth: 304
            Layout.fillHeight: true
            model: git.commits
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            highlightMoveDuration: 110
            highlightMoveVelocity: -1
            delegate: Rectangle {
                id: node
                required property int index
                required property var modelData
                width: history.width
                height: 52
                radius: 12
                color: ListView.isCurrentItem ? Qt.alpha(Theme.accent,.16) : over.hovered ? Theme.glassHigh : "transparent"
                HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: git.pick(node.index) }
                Canvas {
                    width: 80
                    height: parent.height
                    property color ink: Theme.accent
                    onInkChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d")
                        c.clearRect(0,0,width,height)
                        c.lineWidth = 1.6
                        const x = i => 14 + Math.min(i, 6) * 9
                        const lane = node.modelData.lane
                        c.strokeStyle = Qt.alpha(ink,.62)
                        for (const edge of node.modelData.edges) {
                            const a = x(edge[0]), b = x(edge[1])
                            c.beginPath()
                            c.moveTo(a, edge[0] === lane ? 26 : 0)
                            c.bezierCurveTo(a,42,b,34,b,height)
                            c.stroke()
                        }
                        const prev = git.commits[node.index-1]
                        if (prev && prev.edges.some(e => e[1] === lane)) {
                            c.beginPath(); c.moveTo(x(lane),0); c.lineTo(x(lane),26); c.stroke()
                        }
                        c.fillStyle = ink
                        c.beginPath(); c.arc(x(lane),26,4,0,Math.PI*2); c.fill()
                    }
                }
                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 31 + 9*Math.min(6,Math.max(node.modelData.lane,...node.modelData.edges.reduce((a,b) => a.concat(b),[])))
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    Label { width: parent.width; text: node.modelData.subject || "Untitled commit" }
                    Minor { text: node.modelData.oid.slice(0,8) + "   ·   " + node.modelData.date }
                }
            }
        }
        Rectangle {
            Layout.fillHeight: true
            Layout.fillWidth: true
            color: Theme.glassLow
            radius: 18
            ListView {
                anchors.fill: parent
                anchors.margins: 14
                clip: true
                model: git.detail.files ?? []
                onModelChanged: positionViewAtBeginning()
                boundsBehavior: Flickable.StopAtBounds
                header: Column {
                    width: ListView.view.width
                    visible: !!git.detail.author
                    spacing: 9
                    Label { width: parent.width; color: Theme.accent; text: (git.detail.author || "") + "  ·  " + (git.detail.date || "") }
                    Label {
                        width: parent.width
                        text: git.detail.message || ""
                        font.pixelSize: 16
                        wrapMode: Text.Wrap
                        elide: Text.ElideNone
                    }
                    Minor { height: 28; text: git.detail.total > 200 ? "First 200 of " + git.detail.total + " files" : (git.detail.total || 0) + " files changed" }
                }
                delegate: Rectangle {
                    id: change
                    required property var modelData
                    width: ListView.view.width
                    height: 32
                    radius: 8
                    color: hovered.hovered ? Theme.glassHighest : "transparent"
                    HoverHandler { id: hovered; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: git.showFile(change.modelData.name) }
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 4
                        Label { Layout.fillWidth: true; text: change.modelData.name; elide: Text.ElideMiddle; font.pixelSize: 13 }
                        Minor { text: change.modelData.count; color: Theme.accent }
                    }
                }
            }
        }
    }
    Rectangle {
        anchors.fill: parent
        visible: !!git.file
        radius: 16
        color: Theme.glassLow
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10
            Label {
                Layout.fillWidth: true
                text: (git.revision ? git.revision.slice(0,8) : "Working tree") + "  ·  " + git.file
                color: Theme.accent
                elide: Text.ElideMiddle
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: git.diff.lines ?? []
                onModelChanged: positionViewAtBeginning()
                delegate: Label {
                    required property string modelData
                    width: ListView.view.width
                    font.family: "monospace"
                    font.pixelSize: 13
                    wrapMode: Text.WrapAnywhere
                    elide: Text.ElideNone
                    text: modelData || " "
                    color: text.startsWith("+") ? Theme.success : text.startsWith("-") ? Theme.error
                         : text.startsWith("@@") || text.startsWith("diff ") ? Theme.accent : Theme.text
                }
                footer: Minor { text: git.diff.truncated ? "Preview truncated" : "" }
            }
        }
    }
    Label { anchors.centerIn: parent; visible: !!git.problem; text: git.problem }
}
