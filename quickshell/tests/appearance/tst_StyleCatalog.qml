import QtQuick
import QtTest
import "../../StyleCatalog.js" as Catalog

TestCase {
    name: "StyleCatalog"

    function test_pagesAndChoices() {
        const sections = Catalog.sections()
        const pages = new Set()
        const controls = new Set()
        for (const section of sections) {
            verify(!pages.has(section.id), section.id)
            pages.add(section.id)
            for (const row of section.rows) {
                verify(!controls.has(row.key), row.key)
                controls.add(row.key)
                verify(["choice", "range", "switch"].includes(row.kind), row.key)
                if (row.kind === "choice") {
                    compare(row.labels.length, row.values.length, row.key)
                    compare(new Set(row.values).size, row.values.length, row.key)
                } else if (row.kind === "range") {
                    verify(row.max > row.min, row.key)
                }
            }
        }
        // Saving a preset opens the last page. A snapshot must never include itself.
        compare(sections[sections.length - 1].id, "presets")
        verify(!controls.has("savedStyles"))
        verify(!controls.has("lastIdentity"))
    }

    function test_themeIdentities() {
        const rows = Catalog.sections().reduce((all, section) => all.concat(section.rows), [])
        const names = new Set()
        for (const profile of Catalog.identities) {
            const name = profile.name.toLowerCase()
            verify(!names.has(name), name)
            names.add(name)
            for (const key of Object.keys(profile.values)) {
                const value = profile.values[key]
                const row = rows.find(item => item.key === key)
                verify(!!row, name + " " + key)
                if (row.kind === "choice") verify(row.values.includes(value), name + " " + key)
                if (row.kind === "range") verify(value >= row.min && value <= row.max, name + " " + key)
                if (row.kind === "switch") compare(typeof value, "boolean")
            }
        }
        for (const theme of ["abyss", "afterglow", "crimson", "frost", "solstice", "verdant"])
            verify(names.has(theme), theme)
    }
}
