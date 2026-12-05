pragma ComponentBehavior: Bound
import QtQuick
import "."
import qs
import ".."
import "inir" as Inir

FamilyFace {
    id: root
    tileId: "inirVitals"
    readonly property var readings: [
        {key: "Cpu", id: "cpu", name: "CPU", label: "CPU", value: Sys.cpu, history: Sys.cpuHistory},
        {key: "Memory", id: "mem", name: "Memory", label: "Memory", value: Sys.ram, history: Sys.ramHistory},
        {key: "Gpu", id: "gpu", name: "GPU", label: "GPU", value: WidgetTelemetry.hasGpu ? WidgetTelemetry.gpuPercent / 100 : -1, history: WidgetTelemetry.gpuHistory},
        {key: "Temp", id: "temp", name: "CPU heat", label: "CPU heat", value: Sys.temp / 100},
        {key: "GpuTemp", id: "gpuTemp", name: "GPU heat", label: "GPU heat", value: WidgetTelemetry.gpuTemp / 100},
        {key: "Disk", id: "disk", name: "Disk", label: "Disk", value: Sys.disk}
    ].filter((r, i) => root.opts["show" + r.key] ?? (i < 3))
    readonly property var _resourceModel: readings.map(reading => ({key: reading.id, label: reading.label}))
    readonly property bool showCpu: opts.showCpu ?? true
    readonly property bool showMemory: opts.showMemory ?? true
    readonly property bool showGpu: opts.showGpu ?? true
    readonly property bool showTemp: opts.showTemp ?? false
    readonly property bool showGpuTemp: opts.showGpuTemp ?? false
    readonly property bool showDisk: opts.showDisk ?? false
    function familyOption(key: string, fallback: var): var {
        if (key === "face")
            return face.toLowerCase();
        if (key === "lead")
            return readings.find(reading => reading.key === opts.lead)?.id ?? fallback;
        return opts[key] ?? fallback;
    }
    function _getValue(key: string): real { return readings.find(reading => reading.id === key)?.value ?? -1; }
    function _getDisplayText(key: string): string { return figure(readings.find(reading => reading.id === key)); }

    Loader {
        anchors.fill: parent
        active: root.nihil
        sourceComponent: Inir.NihilVitalsFace { widget: root }
    }
    Loader {
        anchors.fill: parent
        active: root.family === "Iris" && root.face !== "Prism"
        sourceComponent: Inir.IrisVitalsFace { widget: root }
    }

    Loader {
        anchors.fill: parent
        active: root.family === "Iris" && root.face === "Prism"
        sourceComponent: Inir.PrismVitals { widget: root }
    }

    function figure(r) {
        return !r || r.value < 0 ? "—" : Math.round(r.value * 100) + (r.key.includes("Temp") ? "°" : "%");
    }
}
