pragma ComponentBehavior: Bound
import "../music" as Music
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// The island page is disposable. Keep app preferences and hotplug handling here.
Item {
    id: mix
    visible: false
    required property bool panelOpen
    readonly property alias rules: store.rows
    readonly property alias storageError: store.errorMessage
    readonly property bool watching: panelOpen || rules.length > 0
    Music.MediaStore {
        id: store
        fileName: "sound-mixer"
        validate: r => typeof r?.key === "string" && typeof r.name === "string"
            && (r.volume === undefined || (Number.isFinite(r.volume) && r.volume >= 0 && r.volume <= 1))
            && (r.muted === undefined || typeof r.muted === "boolean")
            && (r.device === undefined || typeof r.device === "string")
        onReadyChanged: if (ready) restore.restart()
    }

    readonly property var nodes: watching ? Pipewire.nodes.values.filter(n => n?.isSink && n.audio
        && !n.name.includes("DynamicYouShare") && !n.name.startsWith("output.ii_multi_output")) : []
    PwObjectTracker { objects: mix.nodes }
    readonly property var outputs: nodes.filter(n => n.ready && !n.isStream && n.name && serial(n))
    readonly property var applications: {
        const list = []
        for (const n of nodes) {
            if (!n.ready || !n.isStream || !serial(n)) continue
            const app = identity(n)
            const group = list.find(g => g.key === app.key)
            if (group) group.nodes.push(n)
            else list.push(Object.assign(app, {nodes: [n]}))
        }
        return list.sort((a, b) => a.name.localeCompare(b.name))
    }

    function serial(node) { return Number(node?.properties?.["object.serial"] || 0) }
    function identity(node) {
        const props = node.properties || {}
        const name = String(props["application.name"] || node.name || node.description || "Audio")
        const binary = props["application.process.binary"] || ""
        const key = String(props["application.id"] || (binary + "/" + name)).toLowerCase()
        const icon = props["application.icon-name"] || props["application.id"] || binary || name.toLowerCase()
        return {key, name, icon}
    }
    function deviceName(node) {
        if (!node) return "System default"
        const label = node.description || node.nickname || node.name
        if (/speaker/i.test(label) && !/usb|bluez/i.test(node.name)) return "Speakers"
        return label.replace(/\s*Output\s*\(Stereo\)$/i, "").replace(/.*HDMI\s*\/\s*DisplayPort\s*(\d+).*/i, "HDMI $1")
    }
    function outputFor(stream) {
        return Pipewire.links.values.find(link => link.source === stream && link.target?.isSink)?.target
    }
    function ruleFor(key) { return rules.find(r => r.key === key) }
    function save(app, change) {
        const base = {key: app.key, name: app.name, icon: app.icon}
        const record = Object.assign(base, ruleFor(app.key) || {}, change)
        if (JSON.stringify(record) === JSON.stringify(ruleFor(app.key))) return
        store.commit([record].concat(rules.filter(r => r.key !== app.key)))
    }
    function updateRemembered(stream, change) {
        if (!stream || !rules.length) return
        const app = identity(stream)
        if (ruleFor(app.key)) save(app, change)
    }
    function setLevel(app, value, commit) {
        const volume = Math.max(0, Math.min(1, value))
        for (const stream of app.nodes)
            if (stream?.audio) stream.audio.volume = volume
        if (commit) save(app, {volume})
    }
    function mute(app, muted) {
        for (const stream of app.nodes)
            if (stream?.audio) stream.audio.muted = muted
        save(app, {muted})
    }
    function move(stream, output) {
        // Node ids can be reused. Only ever address a live playback stream, never id 0.
        if (!(stream?.id > 0) || !stream.isStream || !stream.isSink || !serial(stream)) return
        const id = String(stream.id)
        if (output) {
            if (!(serial(output) > 0)) return
            Quickshell.execDetached(["pw-metadata", "-n", "default", id, "target.object", String(serial(output)), "Spa:Id"])
        } else {
            for (const key of ["target.node", "target.object"])
                Quickshell.execDetached(["pw-metadata", "-n", "default", "-d", id, key])
        }
    }
    function route(app, device) {
        for (const stream of app.nodes) move(stream, device)
        save(app, {device: device?.name || "", label: deviceName(device)})
    }
    function forget(rule) {
        if (!store.commit(rules.filter(r => r.key !== rule.key))) return
        if (rule.device) {
            const app = applications.find(a => a.key === rule.key)
            for (const stream of app?.nodes || []) move(stream, null)
        }
    }

    // Restore once per stream, and once per reconnected destination. Never
    // fight a live volume change from an application or the system controls.
    property var applied: ({})
    onApplicationsChanged: restore.restart()
    onOutputsChanged: restore.restart()
    Timer {
        id: restore
        interval: 100
        onTriggered: {
            if (!store.ready) return
            const next = {}
            for (const app of mix.applications) {
                const rule = mix.ruleFor(app.key)
                const output = rule?.device ? mix.outputs.find(n => n.name === rule.device) : null
                for (const stream of app.nodes) {
                    const id = mix.serial(stream)
                    if (!id || !stream?.audio) continue
                    const old = mix.applied[id]
                    if (rule && !old) {
                        if (rule.muted === true) stream.audio.muted = true
                        if (rule.volume !== undefined) stream.audio.volume = rule.volume
                    }
                    if (output && old?.target !== mix.serial(output) && mix.outputFor(stream) !== output)
                        mix.move(stream, output)
                    next[id] = {target: mix.serial(output)}
                }
            }
            mix.applied = next
        }
    }
}
