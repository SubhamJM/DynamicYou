import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import "./cards"
import Quickshell.Services.UPower
import "../../"
import "../"
import "WidgetCatalog.js" as Catalog

Item {
    id: root

    required property string tileId
    property bool active: true
    property bool interactive: true
    property bool onDesktop: false
    property var notchRoot: null
    property bool useShellManagedSurface: true
    readonly property bool draggingLocked: !!(cardLoader.item && cardLoader.item.resizing === true)

    readonly property var catalogEntry: Catalog.definitionFor(root.tileId)
    readonly property bool preserveDefaultSurface: root.catalogEntry !== null
        && root.catalogEntry.preserveDefaultSurface === true
    readonly property bool shellManagedSurface: root.useShellManagedSurface && !root.preserveDefaultSurface
    readonly property bool hasRoundedRectFrame: [
        "cpu", "gpu", "memoryUsed", "wifi", "network", "storage", "storageCapacity", "calendar"
    ].indexOf(root.tileId) >= 0

    readonly property var options: WidgetStore.cardOptions(tileId)
    readonly property string material: String(options.material || (catalogEntry?.families ? "glass" : "original"))
    readonly property real widgetScale: Math.max(0.5, Math.min(2, Number(options.widgetScale ?? 100) / 100))
    readonly property real corner: WidgetStore.s(Number(options.cornerRadius ?? (options.family === "Nihil" ? 14 : 22)))
    opacity: Number(options.widgetOpacity ?? 100) / 100

    readonly property bool prism: catalogEntry?.families !== undefined && options.family === "Iris" && options.face === "Prism"
    readonly property bool prismOwnPlate: root.prism && root.tileId === "inirPlayer"
    readonly property bool nihilGlass: options.family === "Nihil" && material === "glass"
    readonly property color plateTint: options.tone === "Dark" ? Qt.darker(Theme.bgTile, 1.65)
        : options.tone === "Light" ? Qt.tint(Theme.bgTile, Qt.alpha(Theme.text, 0.30))
        : material === "tinted" ? Qt.tint(Theme.bgTile, Qt.alpha(Theme.accent, 0.22)) : Theme.bgTile

    // Telemetry lookups
    readonly property var selectedNetItem: {
        const list = WidgetTelemetry.netInterfaces || [];
        const pref = WidgetStore.preferredNetInterface || "";
        if (pref === "__all__") {
            let dl = 0, ul = 0;
            for (let i = 0; i < list.length; i++) {
                dl += Number(list[i].downloadBps) || 0;
                ul += Number(list[i].uploadBps) || 0;
            }
            return { name: "__all__", downloadBps: dl, uploadBps: ul };
        }
        for (let i = 0; i < list.length; i++) {
            if (list[i].name === pref) return list[i];
        }
        const def = WidgetTelemetry.defaultInterface || "";
        for (let i = 0; i < list.length; i++) {
            if (list[i].name === def) return list[i];
        }
        return list.length > 0 ? list[0] : { name: "", downloadBps: 0, uploadBps: 0 };
    }

    readonly property var netDownloadHistory: {
        const name = selectedNetItem.name || "";
        if (name === "__all__") {
            return (typeof Sys !== "undefined" && Array.isArray(Sys.downHistory)) ? Sys.downHistory : [];
        }
        return (WidgetTelemetry.downloadHistories && WidgetTelemetry.downloadHistories[name]) || [];
    }

    readonly property var netUploadHistory: {
        const name = selectedNetItem.name || "";
        if (name === "__all__") {
            return (typeof Sys !== "undefined" && Array.isArray(Sys.upHistory)) ? Sys.upHistory : [];
        }
        return (WidgetTelemetry.uploadHistories && WidgetTelemetry.uploadHistories[name]) || [];
    }

    readonly property var selectedDiskItem: {
        const list = WidgetTelemetry.disks || [];
        const pref = WidgetStore.preferredDiskDevice || "";
        for (let i = 0; i < list.length; i++) {
            if (list[i].device === pref) return list[i];
        }
        return list.length > 0 ? list[0] : { device: "", readBps: 0, writeBps: 0 };
    }

    readonly property var diskReadHistory: {
        const dev = selectedDiskItem.device || "";
        return (WidgetTelemetry.readHistories && WidgetTelemetry.readHistories[dev]) || [];
    }

    readonly property var diskWriteHistory: {
        const dev = selectedDiskItem.device || "";
        return (WidgetTelemetry.writeHistories && WidgetTelemetry.writeHistories[dev]) || [];
    }

    function cycleNetInterface() {
        const names = (WidgetTelemetry.netInterfaces || []).map(x => x.name);
        names.push("__all__");
        if (names.length === 0) return;
        const cur = selectedNetItem.name || names[0];
        const idx = names.indexOf(cur);
        const next = names[(idx + 1) % names.length];
        WidgetStore.setPreferredNetInterface(next);
    }

    function cycleDiskDevice() {
        const devs = (WidgetTelemetry.disks || []).map(x => x.device);
        if (devs.length <= 1) return;
        const cur = selectedDiskItem.device || devs[0];
        const idx = devs.indexOf(cur);
        const next = devs[(idx + 1) % devs.length];
        WidgetStore.setPreferredDiskDevice(next);
    }

    function cpuDetailText() {
        if (typeof Sys === "undefined") return "Processor";
        const cores = (Sys.info && Sys.info.cores) ? (Sys.info.cores + " threads") : "";
        const load = (Sys.load1 >= 0) ? ("Load " + Sys.load1.toFixed(2)) : "";
        if (cores && load) return cores + " · " + load;
        return cores || load || "Overall utilization";
    }

    function cpuSupportingText() {
        if (typeof Sys === "undefined") return "";
        const freq = Sys.cpuMhz > 0 ? (Math.round(Sys.cpuMhz) + " MHz") : "";
        const model = (Sys.info && Sys.info.cpuModel)
            ? String(Sys.info.cpuModel).split(/\s+/).slice(0, 3).join(" ")
            : "";
        if (freq && model) return freq + " · " + model;
        return freq || model;
    }

    function gpuSupportingText() {
        if (!WidgetTelemetry.hasGpu) return "Idle or integrated";
        if (WidgetTelemetry.gpuVramTotalMb > 0) {
            return "VRAM " + Math.round(WidgetTelemetry.gpuVramUsedMb) + " / " + Math.round(WidgetTelemetry.gpuVramTotalMb) + " MB";
        }
        return WidgetTelemetry.gpuName || "Active GPU";
    }

    readonly property var _cardFiles: ({
        "inirVitals": "FamilyVitals.qml",
        "inirLyrics": "FamilyLyrics.qml",
        "inirPlayer": "FamilyPlayer.qml",
        "time": "ClockCard.qml",
        "battery": "BatteryTankCard.qml",
        "cpu": "ExpressiveMetricTileCard.qml",
        "gpu": "ExpressiveMetricTileCard.qml",
        "memoryUsed": "LiquidWaveCard.qml",
        "wifi": "LiquidWaveCard.qml",
        "network": "DualChartWideCard.qml",
        "storage": "DualChartWideCard.qml",
        "storageCapacity": "LiquidWaveCard.qml",
        "calendar": "CalendarCard.qml",
        "weather": "WeatherPillCard.qml",
        "music": "MusicLyricsCard.qml",
        "media": "MediaCard.qml",
        "resources": "ResourcesCard.qml",
        "usercard": "UserCard.qml",
        "image": "ImageCard.qml",
        "end4Weather": "End4WeatherCard.qml",
        "end4Media": "End4MediaCard.qml",
        "end4Resources": "End4ResourcesCard.qml",
        "end4User": "End4UserCard.qml",
        "end4Image": "End4ImageCard.qml",
        "github": "GithubCard.qml",
        "nothingBuds": "NothingBudsCard.qml",
        "nothingGreeting": "NothingGreetingCard.qml",
        "nothingResources": "NothingResourcesCard.qml",
        "nothingPlayer": "NothingPlayerCard.qml",
        "bgVisualiser": "MatusBackgroundVisualiser.qml"
    })

    function _loadCurrentCard() {
        const file = root._cardFiles[root.tileId];
        if (!file) {
            cardLoader.source = "";
            return;
        }
        const url = Qt.resolvedUrl("cards/" + file);
        const initProps = {};
        if (root.tileId === "memoryUsed") {
            initProps.iconName = "memory_alt";
            initProps.valueText = "—";
            initProps.supportingText = "Memory";
            initProps.level = 0;
        } else if (root.tileId === "wifi") {
            initProps.iconName = "wifi";
            initProps.valueText = "Off";
            initProps.supportingText = "Wi-Fi";
            initProps.level = 0;
        } else if (root.tileId === "storageCapacity") {
            initProps.iconName = "data_usage";
            initProps.valueText = "—";
            initProps.supportingText = "Root /";
            initProps.level = 0;
        }
        cardLoader.setSource(url, initProps);
    }

    function _bindLoadedCard(item, id) {
        if (!item) return;
        const assignBinding = (prop, fn) => {
            if (prop in item) item[prop] = Qt.binding(fn);
        };
        assignBinding("nativeBackground", () => root.material === "original");
        if (id === "cpu") {
            item.label = "CPU";
            item.iconName = "memory";
            item.chartActive = Qt.binding(() => root.active);
            item.usage = Qt.binding(() => (typeof Sys !== "undefined") ? Sys.cpu : -1);
            item.valueText = Qt.binding(() => (typeof Sys !== "undefined") ? (Math.round(Sys.cpu * 100) + "%") : "—");
            item.trendValues = Qt.binding(() => (typeof Sys !== "undefined" && Array.isArray(Sys.cpuHistory)) ? Sys.cpuHistory : []);
            item.temperatureText = Qt.binding(() => (typeof Sys !== "undefined" && Sys.temp > 0) ? (Math.round(Sys.temp) + "°") : "");
            item.detailText = Qt.binding(() => root.cpuDetailText());
            item.supportingText = Qt.binding(() => root.cpuSupportingText());
            item.containerColor = Qt.binding(() => Theme.m3.primary_container ?? Theme.colors.card_bg);
            item.foregroundColor = Qt.binding(() => Theme.m3.on_primary_container ?? Theme.colors.text_primary);
            item.accentColor = Qt.binding(() => Theme.m3.primary ?? Theme.accent);
            item.accentForegroundColor = Qt.binding(() => Theme.m3.on_primary ?? "#101014");
            return;
        }
        if (id === "gpu") {
            item.label = "GPU";
            item.iconName = "developer_board";
            item.shapeOverride = "gem";
            item.chartActive = Qt.binding(() => root.active);
            item.usage = Qt.binding(() => (WidgetTelemetry.hasGpu && WidgetTelemetry.gpuPercent >= 0) ? (WidgetTelemetry.gpuPercent / 100.0) : -1);
            item.valueText = Qt.binding(() => (WidgetTelemetry.hasGpu && WidgetTelemetry.gpuPercent >= 0) ? (Math.round(WidgetTelemetry.gpuPercent) + "%") : "Idle");
            item.trendValues = Qt.binding(() => WidgetTelemetry.gpuHistory || []);
            item.temperatureText = Qt.binding(() => (WidgetTelemetry.hasGpu && WidgetTelemetry.gpuTemp > 0) ? (Math.round(WidgetTelemetry.gpuTemp) + "°") : "");
            item.detailText = Qt.binding(() => WidgetTelemetry.hasGpu ? (WidgetTelemetry.gpuName || "Graphics") : "Integrated");
            item.supportingText = Qt.binding(() => root.gpuSupportingText());
            item.containerColor = Qt.binding(() => Theme.m3.secondary_container ?? Theme.colors.card_bg);
            item.foregroundColor = Qt.binding(() => Theme.m3.on_secondary_container ?? Theme.colors.text_primary);
            item.accentColor = Qt.binding(() => Theme.m3.secondary ?? Theme.colors.text_secondary);
            item.accentForegroundColor = Qt.binding(() => Theme.m3.on_secondary ?? "#030a16");
            return;
        }
        if (id === "memoryUsed") {
            item.active = Qt.binding(() => root.active);
            item.iconName = "memory_alt";
            item.valueAvailable = Qt.binding(() => (typeof Sys !== "undefined") && Sys.ramTotalGb > 0);
            item.level = Qt.binding(() => item.valueAvailable ? Sys.ram : 0);
            item.valueText = Qt.binding(() => item.valueAvailable ? (Math.round(Sys.ram * 100) + "%") : "—");
            item.supportingText = Qt.binding(() => item.valueAvailable ? (Sys.ramUsedGb.toFixed(1) + " / " + Sys.ramTotalGb.toFixed(0) + " GB") : "Memory");
            item.shapeColor = Qt.binding(() => Theme.m3.primary_container ?? Theme.colors.card_bg);
            item.liquidColor = Qt.binding(() => Theme.alpha(Theme.m3.primary ?? Theme.accent, 0.50));
            item.contentColor = Qt.binding(() => Theme.m3.on_primary_container ?? Theme.colors.text_primary);
            return;
        }
        if (id === "wifi") {
            item.active = Qt.binding(() => root.active);
            item.iconName = Qt.binding(() => WidgetTelemetry.wifiConnected ? "wifi" : (WidgetTelemetry.wifiEnabled ? "wifi_find" : "wifi_off"));
            item.valueAvailable = Qt.binding(() => WidgetTelemetry.wifiEnabled && WidgetTelemetry.wifiConnected && WidgetTelemetry.wifiSignal >= 0);
            item.level = Qt.binding(() => item.valueAvailable ? (WidgetTelemetry.wifiSignal / 100.0) : 0);
            item.valueText = Qt.binding(() => item.valueAvailable ? (Math.round(WidgetTelemetry.wifiSignal) + "%") : (WidgetTelemetry.wifiEnabled ? "No link" : "Off"));
            item.supportingText = Qt.binding(() => (WidgetTelemetry.wifiConnected && WidgetTelemetry.wifiSsid) ? WidgetTelemetry.wifiSsid : (WidgetTelemetry.wifiEnabled ? "Wi-Fi ready" : "Disabled"));
            item.shapeColor = Qt.binding(() => Theme.m3.tertiary_container ?? Theme.colors.hover_bg);
            item.liquidColor = Qt.binding(() => Theme.alpha(Theme.m3.tertiary ?? Theme.accent, 0.48));
            item.contentColor = Qt.binding(() => Theme.m3.on_tertiary_container ?? Theme.colors.text_primary);
            return;
        }
        if (id === "network") {
            item.active = Qt.binding(() => root.active);
            item.title = "Network";
            item.selectorIcon = Qt.binding(() => {
                const n = root.selectedNetItem.name || "";
                if (n === "__all__") return "swap_vert";
                return n.indexOf("wl") === 0 ? "wifi" : "lan";
            });
            item.selectorLabel = Qt.binding(() => root.selectedNetItem.name === "__all__" ? "All" : (root.selectedNetItem.name || "No link"));
            item.metric1Icon = "download";
            item.metric1Value = Qt.binding(() => WidgetTelemetry.formatRate(root.selectedNetItem.downloadBps));
            item.metric2Icon = "upload";
            item.metric2Value = Qt.binding(() => WidgetTelemetry.formatRate(root.selectedNetItem.uploadBps));
            item.primaryValues = Qt.binding(() => root.netDownloadHistory);
            item.secondaryValues = Qt.binding(() => root.netUploadHistory);
            item.leftColor = Qt.binding(() => Theme.m3.primary ?? Theme.accent);
            item.leftForeground = Qt.binding(() => Theme.m3.on_primary ?? "#101014");
            item.rightColor = Qt.binding(() => Theme.m3.primary_container ?? Theme.colors.card_bg);
            item.rightForeground = Qt.binding(() => Theme.m3.on_primary_container ?? Theme.colors.text_primary);
            item.metric1Color = Qt.binding(() => Theme.m3.primary ?? Theme.accent);
            item.metric2Color = Qt.binding(() => Theme.m3.secondary ?? Theme.colors.text_secondary);
            item.selectorClicked.connect(() => root.cycleNetInterface());
            return;
        }
        if (id === "storage") {
            item.active = Qt.binding(() => root.active);
            item.title = "Disk I/O";
            item.selectorIcon = "hard_drive";
            item.selectorLabel = Qt.binding(() => root.selectedDiskItem.device || "No disk");
            item.metric1Icon = "south_west";
            item.metric1Value = Qt.binding(() => WidgetTelemetry.formatRate(root.selectedDiskItem.readBps));
            item.metric2Icon = "north_east";
            item.metric2Value = Qt.binding(() => WidgetTelemetry.formatRate(root.selectedDiskItem.writeBps));
            item.primaryValues = Qt.binding(() => root.diskReadHistory);
            item.secondaryValues = Qt.binding(() => root.diskWriteHistory);
            item.leftColor = Qt.binding(() => Theme.m3.tertiary ?? Theme.accent);
            item.leftForeground = Qt.binding(() => Theme.m3.on_tertiary ?? "#101014");
            item.rightColor = Qt.binding(() => Theme.m3.tertiary_container ?? Theme.colors.hover_bg);
            item.rightForeground = Qt.binding(() => Theme.m3.on_tertiary_container ?? Theme.colors.text_primary);
            item.metric1Color = Qt.binding(() => Theme.m3.tertiary ?? Theme.accent);
            item.metric2Color = Qt.binding(() => Theme.m3.secondary ?? Theme.colors.text_secondary);
            item.selectorClicked.connect(() => root.cycleDiskDevice());
            return;
        }
        if (id === "storageCapacity") {
            item.active = Qt.binding(() => root.active);
            item.iconName = "data_usage";
            item.valueAvailable = Qt.binding(() => (typeof Sys !== "undefined") && Sys.diskTotalGb > 0);
            item.level = Qt.binding(() => item.valueAvailable ? Sys.disk : 0);
            item.valueText = Qt.binding(() => item.valueAvailable ? (Math.round(Sys.disk * 100) + "%") : "—");
            item.supportingText = Qt.binding(() => item.valueAvailable ? (Sys.diskUsedGb.toFixed(0) + " / " + Sys.diskTotalGb.toFixed(0) + " GB") : "Root /");
            item.shapeColor = Qt.binding(() => Theme.m3.secondary_container ?? Theme.colors.card_bg);
            item.liquidColor = Qt.binding(() => Theme.alpha(Theme.m3.secondary ?? Theme.accent, 0.50));
            item.contentColor = Qt.binding(() => Theme.m3.on_secondary_container ?? Theme.colors.text_primary);
            return;
        }
        assignBinding("active", () => root.active);
        assignBinding("interactive", () => root.interactive);
        assignBinding("onDesktop", () => root.onDesktop);
        assignBinding("notchRoot", () => root.notchRoot);
    }

    onTileIdChanged: _loadCurrentCard()

    Loader {
        anchors.fill: parent
        active: root.material !== "original" && root.material !== "clear"
        sourceComponent: ClippingRectangle {
            radius: root.corner
            color: "transparent"
            MatusBackdrop {
                anchors.fill: parent
                cornerRadius: root.corner
                style: ["solid", "tinted"].includes(root.material) ? "material" : root.material
                materialColor: root.plateTint
                glassTintColor: Qt.alpha(root.plateTint,0.72)
                visible: !root.prism && !root.nihilGlass
                blurStrength: Number(root.options.blurStrength ?? 80) / 100
                opacity: Number(root.options.backgroundOpacity ?? 100) / 100
            }
        }
    }
    Loader {
        anchors.fill: parent
        active: ((root.prism && !root.prismOwnPlate) || root.nihilGlass) && root.material !== "clear"
        opacity: Number(root.options.backgroundOpacity ?? 100) / 100
        sourceComponent: root.prism ? prismPlate : nihilPlate
        Component {
            id: prismPlate
            PrismSurface {
                options: root.options
                radius: root.corner
                tint: Qt.alpha(root.plateTint, root.material === "glass" ? 0.74 : 1)
                frost: wallpaper.status === Image.Ready && wallpaper.visibleForSampling ? wallpaper : null
                Image {
                    id: wallpaper
                    readonly property bool visibleForSampling: ["blur","glass"].includes(root.material) && Number(root.options.blurStrength ?? 80) > 0
                    visible: false
                    source: visibleForSampling && WidgetTelemetry.wallpaperPath ? "file://" + encodeURI(WidgetTelemetry.wallpaperPath) : ""
                    sourceSize: Qt.size(Math.max(8,Math.round(parent.width / (1 + Number(root.options.blurStrength ?? 80)/6))),Math.max(8,Math.round(parent.height / (1 + Number(root.options.blurStrength ?? 80)/6))))
                    asynchronous: true
                }
            }
        }
        Component {
            id: nihilPlate
            Item {
                ClippingRectangle {
                    anchors.fill: parent
                    radius: root.corner
                    color: "transparent"
                    MatusBackdrop { anchors.fill: parent; style: "glass"; cornerRadius: root.corner; blurStrength: Number(root.options.blurStrength ?? 80)/100; opacity: 0.6 }
                }
                NihilSurface {
                    anchors.fill: parent
                    effectiveRadius: root.corner
                    options: root.options
                    shownTint: Qt.alpha(root.plateTint, 0.7)
                }
            }
        }
    }
    Rectangle {
        anchors.fill: parent
        visible: root.material !== "original" && (root.material !== "clear" || Number(root.options.borderWidth ?? 0) > 0)
        radius: root.corner
        color: Qt.rgba(0, 0, 0, Number(root.options.dim ?? 0) / 100)
        border.width: root.options.showBorder === false ? 0 : Number(root.options.borderWidth ?? (root.prism ? 0 : 1))
        border.color: Qt.alpha(Theme.text, Number(root.options.borderOpacity ?? 14) / 100)
    }
    Loader {
        id: cardLoader
        anchors.centerIn: parent
        width: parent.width / root.widgetScale
        height: parent.height / root.widgetScale
        scale: root.widgetScale
        Component.onCompleted: root._loadCurrentCard()
        onLoaded: root._bindLoadedCard(item, root.tileId)
    }

    TapHandler {
        enabled: root.interactive && (root.tileId === "wifi" || root.tileId === "calendar" || root.tileId === "weather" || root.tileId === "end4Weather")
        acceptedButtons: Qt.LeftButton
        onTapped: {
            if (!root.notchRoot) return;
            if (root.tileId === "wifi" && typeof root.notchRoot.openUtility === "function") {
                WidgetStore.closeSidebar();
                root.notchRoot.openUtility("wifi", false);
            } else if (root.tileId === "calendar" && typeof root.notchRoot.openClockTab === "function") {
                WidgetStore.closeSidebar();
                root.notchRoot.openClockTab("calendar");
            } else if ((root.tileId === "weather" || root.tileId === "end4Weather") && typeof root.notchRoot.openClockTab === "function") {
                WidgetStore.closeSidebar();
                root.notchRoot.openClockTab("today");
            }
        }
    }
}
