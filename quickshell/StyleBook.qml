pragma Singleton
import QtQuick
import Quickshell
import "./StyleCatalog.js" as Catalog

Singleton {
    id: book
    readonly property var groups: Catalog.sections()
    readonly property var keys: groups.reduce((all,g) => all.concat(g.rows.map(r => r.key)),
        ["glanceOrder"])
    readonly property var profiles: Catalog.identities
    readonly property var presets: {
        try {
            const items = JSON.parse(Prefs.savedStyles)
            return Array.isArray(items) ? items.filter(p => p && typeof p.name === "string" && p.settings) : []
        } catch (e) { return [] }
    }

    function snapshot() {
        const result = {}
        for (const key of keys) result[key] = Prefs[key]
        return result
    }
    function apply(values) {
        if (!values || typeof values !== "object") return
        // Ignore obsolete controls and malformed preset values on upgrades.
        for (const group of groups) {
            for (const row of group.rows) {
                const value = values[row.key]
                if (typeof value !== typeof Prefs.defaults[row.key]) continue
                if (row.kind === "choice" && !row.values.includes(value)) continue
                if (row.kind === "range" && (!Number.isFinite(value) || value < row.min || value > row.max)) continue
                Prefs.set(row.key, value)
            }
        }
        if (typeof values.glanceOrder === "string" && values.glanceOrder.split("").sort().join("") === "0123")
            Prefs.set("glanceOrder", values.glanceOrder)
        if (values.followIdentity === true) Prefs.lastIdentity = Theme.currentThemeName
    }
    function save(name) {
        const label = name.trim()
        if (!label || presets.some(p => p.name.toLowerCase() === label.toLowerCase())) return false
        const settings = snapshot()
        Prefs.savedStyles = JSON.stringify([{name: label, settings, accent:Theme.pigment.toString(),
            surface:Theme.bg.toString(), tile:Theme.bgTile.toString(), palette:Theme.currentThemeName}].concat(presets))
        return true
    }
    function remove(index) {
        Prefs.savedStyles = JSON.stringify(presets.filter((entry,i) => i !== index))
    }
    function applyIdentity(name) {
        const profile = profiles.find(p => p.name.toLowerCase() === name.toLowerCase())
        if (!profile) return
        apply(profile.values)
        Prefs.lastIdentity = Theme.currentThemeName
    }
    function followTheme() {
        if (Prefs.loaded && Prefs.followIdentity && Prefs.lastIdentity !== Theme.currentThemeName)
            applyIdentity(Theme.currentThemeName)
    }
    Component.onCompleted: Qt.callLater(followTheme)
    Connections {
        target: Theme
        function onCurrentThemeNameChanged() { book.followTheme() }
    }
    Connections {
        target: Prefs
        function onLoadedChanged() { book.followTheme() }
    }
}
