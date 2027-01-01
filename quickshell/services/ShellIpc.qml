import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import qs
import qs.services
import "../modules/widgets"

Scope {
    required property var host
    required property var ink
    required property var snip
    required property var sidebar

    IpcHandler {
        target: "workspaces"
        function overview(): void { host.showWorkspaceOverview() }

        function open(): void {
            if (host.activeMode !== "hover")
                host.switchMode("hover", true);
        }

        function close(): void {
            if (host.activeMode === "hover")
                host.collapseToIdle();
        }

        function toggle(): void {
            if (host.activeMode === "hover")
                close();
            else
                open();
        }
    }

    IpcHandler {
        target: "sidebar"

        function toggle(): string {
            return WidgetStore.toggleSidebar();
        }

        function open(): string {
            return WidgetStore.openSidebar();
        }

        function close(): string {
            return WidgetStore.closeSidebar();
        }
    }

    IpcHandler {
        target: "widgets"

        function toggle(): string {
            return WidgetStore.toggleSidebar();
        }

        function open(): string {
            return WidgetStore.openSidebar();
        }

        function close(): string {
            return WidgetStore.closeSidebar();
        }

        function pin(cardId: string): string {
            const screenName = sidebar.screen ? String(sidebar.screen.name || "") : "";
            return WidgetStore.pinToDesktop(cardId, screenName) ? "OK" : "ERROR";
        }

        function unpin(cardId: string): string {
            return WidgetStore.setContainer(cardId, "sidebar") ? "OK" : "ERROR";
        }

        function returnAll(): string {
            WidgetStore.returnAllToSidebar();
            return "OK";
        }

        function toggleClockStyle(): string {
            WidgetStore.toggleClockStyle();
            return WidgetStore.clockStyle;
        }

        function toggleMusicStyle(): string {
            WidgetStore.toggleMusicStyle();
            return WidgetStore.musicStyle;
        }

        function toggleSide(): string {
            WidgetStore.toggleSidebarSide();
            return WidgetStore.sidebarSide;
        }

        function scrollFraction(frac: real): string {
            return sidebar.scrollDrawer(frac);
        }

        function setOption(cardId: string, key: string, val: string): string {
            let parsed = val;
            if (val === "true") parsed = true;
            else if (val === "false") parsed = false;
            return WidgetStore.setCardOption(cardId, key, parsed) ? "OK" : "ERROR";
        }

        function openMenu(cardId: string): string {
            return WidgetStore.openMenu(cardId);
        }

        function openDesktopMenu(xPos: real, yPos: real): string {
            return WidgetStore.openDesktopMenu(xPos, yPos);
        }
    }

    IpcHandler {
        target: "notch"
        function toggleRuler(): string { return host.toggleScreenRuler(); }
        function toggleSettings(): string {
            host.collapseToIdle();
            host.settingsOpen = !host.settingsOpen;
            return "OK";
        }
        function openSettings(): string {
            host.openSettings("");
            return "OK";
        }
        function openSettingsPage(page: string): string {
            host.openSettings(page);
            return "OK";
        }
        function checkSettings(): string {
            return "settingsOpen: " + host.settingsOpen + " page: " + host.initialSettingsPage;
        }
        function getActiveMode(): string {
            return host.activeMode;
        }
        function setCalendarTab(tabName: string): string {
            if (host.calMod) {
                host.calMod.showTab(tabName);
                return "OK: " + host.calMod.tab;
            }
            return "calMod null";
        }
        function openClockTab(tabName: string): string {
            host.openClockTab(tabName);
            return "OK";
        }
        function isOverviewOpen(): string {
            return "" + (typeof GlobalStates !== "undefined" ? GlobalStates.overviewOpen : false);
        }
        function replayPower(): string {
            return host.mainDash.replayPower();
        }
        function replayBluetooth(): string {
            return host.mainDash.replayBluetooth();
        }
        function getLauncherDebug(): string {
            var sm = host.launcherMod;
            var si = sm ? sm.searchInput : null;
            var ar = sm && sm.searchWidget ? sm.searchWidget.appResults : null;
            return "activeMode=" + host.activeMode
                 + " targetW=" + host.targetWidth
                 + " targetH=" + host.targetHeight
                 + " notchW=" + host.notch.width
                 + " notchH=" + host.notch.height
                 + " launcherMod=" + (sm ? "exists" : "null")
                 + " siFocus=" + (si ? si.focus : "null")
                 + " siActiveFocus=" + (si ? si.activeFocus : "null")
                 + " overviewOpen=" + (typeof GlobalStates !== "undefined" ? GlobalStates.overviewOpen : "null")
                 + " realResults=" + (sm && sm.searchWidget ? sm.searchWidget.realResultCount : "null")
                 + " arCount=" + (ar ? ar.count : "null")
                 + " arIndex=" + (ar ? ar.currentIndex : "null")
                 + " isFs=" + host.isWindowFullscreen
                 + " nh=" + host.notchHidden
                 + " hw=" + HyprlandData.monitorHasWindow(Hyprland.focusedMonitor?.name ?? "");
        }
        function activate(): string {
            if (host.activeMode === "clipboard" && host.clipMod && typeof host.clipMod.activateSelected === "function") {
                return "res=" + host.clipMod.activateSelected();
            }
            if (host.activeMode === "launcher" && host.launcherMod && typeof host.launcherMod.activateSelected === "function") {
                return "res=" + host.launcherMod.activateSelected();
            }
            return "no target";
        }
        function navDown(): string {
            if (host.activeMode === "clipboard" && host.clipMod && typeof host.clipMod.navDown === "function") {
                return "res=" + host.clipMod.navDown();
            }
            if (host.activeMode === "launcher" && host.launcherMod && host.launcherMod.searchWidget && host.launcherMod.searchWidget.searchKeyRouter) {
                return "res=" + host.launcherMod.searchWidget.searchKeyRouter.dispatch("navigateDown");
            }
            return "no router";
        }
        function navUp(): string {
            if (host.activeMode === "clipboard" && host.clipMod && typeof host.clipMod.navUp === "function") {
                return "res=" + host.clipMod.navUp();
            }
            if (host.activeMode === "launcher" && host.launcherMod && host.launcherMod.searchWidget && host.launcherMod.searchWidget.searchKeyRouter) {
                return "res=" + host.launcherMod.searchWidget.searchKeyRouter.dispatch("navigateUp");
            }
            return "no router";
        }
        function switchMode(mode: string): string {
            const item = host.features.lookup(mode)
            if (item && !item.page && (item.keywords !== undefined || item.section))
                host.features.open(mode, true)
            else
                host.launchMode(mode)
            return "OK";
        }
        function navigateBack(): string {
            host.navigateBack();
            return "OK";
        }
        function collapse(): string {
            host.collapseToIdle();
            return "OK";
        }
        function collapseToIdle(): string {
            host.collapseToIdle();
            return "OK";
        }
        function triggerOsd(type: string, value: string): string {
            var v = parseInt(value);
            if (!isNaN(v)) {
                host.triggerOsd(type, v);
            }
            return "OK";
        }
        function openUtility(subpage: string): string {
            host.openUtility(subpage || "", true);
            return "OK";
        }
        function search(query: string): string {
            host.openedViaShortcut = true;
            var q = query || "";
            if (typeof GlobalStates !== "undefined") {
                GlobalStates.overviewOpen = true;
            }
            if (host.activeMode === "launcher" && host.launcherMod) {
                host.launcherMod.processSearch(q);
                host.launcherMod.searchInput.forceActiveFocus();
            } else {
                host.pendingSearchQuery = q;
                host.switchMode("launcher", true);
                if (host.pendingSearchQuery !== "" && host.launcherMod) {
                    host.launcherMod.processSearch(host.pendingSearchQuery);
                    host.pendingSearchQuery = "";
                }
            }
            return "OK";
        }
        function reloadShell(): string {
            // Reply before the current IPC handler is replaced.
            Qt.callLater(() => Quickshell.reload(false));
            return "OK";
        }
        function reloadTheme(): string {
            Theme.reload();
            return "OK";
        }
        function toggleMusic(): string {
            if (host.activeMode === "music") {
                host.collapseToIdle();
            } else {
                host.switchMode("music", true);
            }
            return "OK";
        }
        function toggleMiniPlayer(): bool {
            host.playerWindow.toggle(MprisController.activePlayer?.dbusName ?? "");
            return host.playerWindow.isOpen;
        }
        function openMiniPlayer(): string {
            host.playerWindow.detach(MprisController.activePlayer?.dbusName ?? "");
            if (host.activeMode === "music") host.collapseToIdle();
            return "OK";
        }
        function toggleMiniPlayerLyrics(): bool { return host.playerWindow.toggleLyrics(); }
        function toggleMiniPlayerDesktop(): bool { return host.playerWindow.toggleDesktop(); }
        function resizeMiniPlayer(width: int): int { return host.playerWindow.resizePlayer(width); }
        function closeMiniPlayer(): string {
            host.playerWindow.close();
            return "OK";
        }
        function resetMiniPlayer(): string {
            host.playerWindow.resetPosition();
            return "OK";
        }
        function toggleMiniPlayerCompact(): bool {
            host.playerWindow.toggleCompact();
            return host.playerWindow.isCompact;
        }
        function dockMiniPlayerBarLeft(): string {
            host.playerWindow.dockBarLeft();
            if (host.activeMode === "music") host.collapseToIdle();
            return "OK";
        }
        function backToMediaBubble(): string {
            host.playerWindow.backToBubble();
            return "OK";
        }
        function getMiniPlayerState(): string {
            return host.playerWindow.getState();
        }
        function toggleTaskExpand(pidStr: string): string {
            if (host.activeMode !== "taskmanager") host.switchMode("taskmanager", true);
            var pid = parseInt(pidStr);
            if (!isNaN(pid) && host.taskMgrMod) {
                host.taskMgrMod.toggleExpand(pid);
                return "OK";
            }
            return "ERROR";
        }
        function toggleTaskResource(idxStr: string): string {
            if (host.activeMode !== "taskmanager") host.switchMode("taskmanager", true);
            var idx = parseInt(idxStr);
            if (!isNaN(idx) && host.taskMgrMod) {
                host.taskMgrMod.toggleResourceDetail(idx);
                return "OK";
            }
            return "ERROR";
        }
        function toggleTaskDetail(pidStr: string): string {
            if (host.activeMode !== "taskmanager") host.switchMode("taskmanager", true);
            var pid = parseInt(pidStr);
            if (!isNaN(pid) && host.taskMgrMod) {
                host.taskMgrMod.toggleDetail(pid);
                return "OK";
            }
            return "ERROR";
        }
        function toggleBtExpand(address: string): string {
            if (host.activeMode !== "bluetooth") host.switchMode("bluetooth", true);
            if (host.btMod) {
                host.btMod.expandedKey = (host.btMod.expandedKey === address) ? "" : address;
                return "OK";
            }
            return "ERROR";
        }
        function searchTask(query: string): string {
            if (host.activeMode !== "taskmanager") host.switchMode("taskmanager", true);
            if (host.taskMgrMod && host.taskMgrMod.searchInput) {
                host.taskMgrMod.searchInput.text = query || "";
                return "OK";
            }
            return "ERROR";
        }
        function setTaskTab(tabStr: string): string {
            if (host.activeMode !== "taskmanager") host.switchMode("taskmanager", true);
            var t = parseInt(tabStr);
            if (!isNaN(t) && host.taskMgrMod) {
                host.taskMgrMod.activeTab = t;
                host.taskMgrMod.applyFilterAndSort(true);
                return "OK";
            }
            return "ERROR";
        }
        function setTaskSort(field: string): string {
            if (host.activeMode !== "taskmanager") host.switchMode("taskmanager", true);
            if (host.taskMgrMod) {
                if (host.taskMgrMod.sortField === field) {
                    host.taskMgrMod.sortAsc = !host.taskMgrMod.sortAsc;
                } else {
                    host.taskMgrMod.sortField = field;
                    host.taskMgrMod.sortAsc = (field === "name");
                }
                host.taskMgrMod.applyFilterAndSort(true);
                return "OK";
            }
            return "ERROR";
        }
        function getTargetHeight(): string {
            return "" + host.targetHeight + " mode: " + host.activeMode;
        }
        function toggleMusicPanel(panelName: string): string {
            if (host.activeMode !== "music") host.switchMode("music", true);
            if (host.musicMod) {
                host.musicMod.togglePanel(panelName);
            } else {
                host.requestedMusicPanel = panelName;
            }
            return "OK";
        }
        function toggleRecorder(): string {
            host.switchMode("recorder", true);
            return "OK";
        }
        function setScreenRecording(active: bool): string {
            if (active) {
                host.startRecording(false);
            } else {
                host.stopRecording();
            }
            return "OK";
        }
        function showScreenshot(filePath: string): string {
            host.triggerScreenshotHub(filePath);
            return "OK";
        }
        function arrangeIsland(): void { host.arrangeIsland(); }
        function annotate(): string { return host.toggleAnnotation(); }
        function showSnip(filePath: string, outputName: string): string {
            if (host.activeMode === "scrollShot") return "BUSY";
            host.dismissScreenshotIsland();
            if (ink.active) return "BUSY";
            return snip.open(filePath, outputName) ? "OK" : "BUSY";
        }
        function dismissScreenshotIsland(): string {
            host.dismissScreenshotIsland();
            return "OK";
        }
        function toggleDnd(): string {
            host.dndEnabled = !host.dndEnabled;
            return host.dndEnabled ? "DND Enabled" : "DND Disabled";
        }
        function startPomo(minutes: int, mode: string): string {
            const phase = mode === "short_break" ? "short" : mode === "long_break" ? "long" : "focus";
            if (phase === "focus") Chrono.pomoRound = 0;
            Chrono.pomoBegin(phase, minutes > 0 ? minutes : Chrono.phaseMinutes(phase));
            return "OK";
        }
        function stopPomo(): string {
            Chrono.pomoStop();
            return "OK";
        }
        function pausePomo(): string {
            if (Chrono.pomoRunning) Chrono.pomoToggle();
            return "OK";
        }
        function resumePomo(): string {
            if (Chrono.pomoActive && !Chrono.pomoRunning) Chrono.pomoToggle();
            return "OK";
        }
        function togglePomo(): string {
            Chrono.pomoToggle();
            return "OK";
        }
    }
}
