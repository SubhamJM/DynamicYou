pragma ComponentBehavior: Bound

import "ButtonShape.js" as ButtonShape
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Widgets
import "../"
import "matusnip" as Matus

// Liquid drip notification stack inspired by jrnxf/drip:
// - Real cubic smooth-minimum SDF metaball rendering via drip_field.frag.qsb
// - Exact damped-spring entrance (feed -> fall -> pinch off -> grow -> content cue)
//   and exit (fade -> gather into drop -> rise & merge back into bar/card above)
// - Up to 3 stacked cards chained below the bar, each dripping from the one above
// - Overflow drop pill under card #3 counting queued notifications (hover peeks titles)
// - Subtle seed droplet drips into the overflow drop as new cards queue up
// - Semantic icon discs, live GPU countdown ring, inline D-Bus action pills, hover X dismiss
Item {
    id: dripRoot

    // --- Anchor (live bar pill / notch in parent coordinates) ---
    property real anchorX: 0          // center X in parent
    property real anchorY: 0          // top Y in parent
    property real anchorWidth: 180
    property real anchorHeight: 40
    property real anchorRadius: 20
    property bool barAttached: false
    property bool sideMode: false
    property real sideTopY: 16
    property real moduleWidth: 0
    property real moduleHeight: 0
    readonly property real sideSpace: Math.floor(anchorX - moduleWidth / 2) - 28
    readonly property bool beside: sideMode && sideSpace >= cMinCardWidth
    readonly property real sideMaxWidth: beside ? Math.min(cMaxCardWidth, sideSpace) : cMaxCardWidth
    property real stackWidth: 0
    readonly property bool travelling: slide.running
    property bool anchorHidden: false
    readonly property bool liquid: Prefs.bannerLook === "liquid"
    readonly property bool compact: Prefs.bannerLook === "compact"
    readonly property bool minimal: Prefs.bannerLook === "minimal"
    readonly property bool detached: !liquid || sideMode || travelling || anchorHidden
    property bool suppressed: false
    property bool glass: false
    property color fillColor: Theme.m3.surface ?? Theme.bg
    property int maxVisible: 3

    // Exposed bounding items for Wayland input Region masking
    readonly property Item hit0: cardSlot0
    readonly property Item hit1: cardSlot1
    readonly property Item hit2: cardSlot2
    readonly property Item hitOverflow: overflowSlot
    readonly property bool hasActive: _hasActive
    readonly property int liveCardCount: _liveCount

    signal openRequested(var record)
    signal historyRequested()
    signal dripEnterPulse()
    signal dripExitPulse()

    // Move one canvas. Drops, hit regions, overflow and text share its centerline.
    width: 560
    height: 520
    readonly property real dockOffset: beside
        ? moduleWidth / 2 + 14 + Math.min(stackWidth, sideMaxWidth) / 2 : 0
    x: Math.round(anchorX - width / 2 - dockOffset)
    y: sideMode && !beside ? Math.max(0, Math.min(moduleHeight + 12, parent.height - height)) : 0
    visible: (_hasActive || _overflowVisible) && !suppressed

    Behavior on x {
        enabled: dripRoot.hasActive && !dripRoot.suppressed
        NumberAnimation { id: slide; duration: 265; easing.type: Easing.InOutCubic }
    }
    Behavior on y {
        enabled: dripRoot.hasActive
        NumberAnimation { duration: 265; easing.type: Easing.InOutCubic }
    }

    // --- Drip Geometry & Spring Constants (ported from jrnxf/drip Island.swift) ---
    readonly property real cSeedSize: 12
    readonly property real cDropSize: 26
    readonly property real cBlend: 24
    readonly property real cGap: 10
    readonly property real cFirstGap: 9
    readonly property real cMaxCardWidth: Prefs.bannerWidth
    readonly property real cMinCardWidth: 254
    readonly property real cEntranceSpacing: 0.35
    readonly property real cHoldLimit: 5.0
    readonly property real cTextOpen: 0.80

    readonly property real anchorLocalCX: width / 2
    readonly property real anchorLocalBottom: anchorY + anchorHeight
    readonly property real anchorLocalCY: barAttached ? 0 : (anchorY + anchorHeight / 2)
    readonly property real anchorLocalHalfH: barAttached ? anchorHeight : (anchorHeight / 2)

    // --- Internal State (plain JS arrays/objects mutated by tick) ---
    property real _clock: 0
    property int _nextId: 1
    property int _liveCount: 0
    property bool _hasActive: false
    property bool _overflowVisible: false
    property bool _animating: false
    property bool _hovering: false
    property real _lastHoverMove: -100
    property real _lastEntrance: -100
    property real _lastSeedTime: -100
    property bool _needsPlace: false

    // Active cards (top-to-bottom, max 3 live + leaving) and queued cards
    property var _entries: []
    property var _queue: []
    property var _overflow: null
    property var _seed: null

    // Per-slot reactive snapshots (avoid ListModel churn at 60fps!)
    property var _slotData: [null, null, null]
    property var _slotGeom: [
        { active: false, x: 0, y: 0, w: 0, h: 0, r: 0, blend: 0, opacity: 0, textOpacity: 0, ringRatio: 1, showOpenHint: false, isHovered: false },
        { active: false, x: 0, y: 0, w: 0, h: 0, r: 0, blend: 0, opacity: 0, textOpacity: 0, ringRatio: 1, showOpenHint: false, isHovered: false },
        { active: false, x: 0, y: 0, w: 0, h: 0, r: 0, blend: 0, opacity: 0, textOpacity: 0, ringRatio: 1, showOpenHint: false, isHovered: false }
    ]
    property var _ovGeom: ({
        active: false, x: 0, y: 0, w: 0, h: 0, r: 0, blend: 0, count: 0, textOpacity: 0, peekText: "", peeking: false, isHovered: false
    })
    property var _seedGeom: ({ active: false, cx: 0, cy: 0, r: 0, leaveBlend: 0, joinBlend: 0 })

    // Shader uniforms
    property vector4d uCard0: Qt.vector4d(0, 0, 0, 0)
    property vector4d uCard1: Qt.vector4d(0, 0, 0, 0)
    property vector4d uCard2: Qt.vector4d(0, 0, 0, 0)
    property vector4d uOverflow: Qt.vector4d(0, 0, 0, 0)
    property vector4d uSeed: Qt.vector4d(0, 0, 0, 0)
    property vector4d uRadii: Qt.vector4d(0, 0, 0, 0)
    property vector4d uBlends: Qt.vector4d(0, 0, 0, 0)
    property vector4d uNeck: Qt.vector4d(0, 0, 0, 0)
    property vector4d uSeedBlends: Qt.vector4d(0, 0, 0, 0)

    // Track hover per slot
    property var _slotHovered: [false, false, false]
    property bool _ovHovered: false

    // ========================================================
    // DAMPED SPRING MATH (exact port of DripCore/Spring.swift)
    // ========================================================
    function springProgress(dur, bounce, t) {
        if (t <= 0) return 0;
        const w = (2 * Math.PI) / dur;
        const zeta = 1 - bounce;
        if (zeta < 1) {
            const wd = w * Math.sqrt(1 - zeta * zeta);
            const env = Math.exp(-zeta * w * t);
            return 1 - env * (Math.cos(wd * t) + ((zeta * w) / wd) * Math.sin(wd * t));
        }
        return 1 - Math.exp(-w * t) * (1 + w * t);
    }

    function springSettling(dur, bounce) {
        const zeta = Math.max(0.2, 1 - bounce);
        return dur * (1.2 + 0.9 / zeta);
    }

    function makeSpring(val) {
        return { base: val, parts: [] };
    }

    function springTarget(sv) {
        let sum = sv.base;
        for (let i = 0; i < sv.parts.length; ++i) sum += sv.parts[i].change;
        return sum;
    }

    function springShift(sv, delta, dur, bounce, start) {
        if (Math.abs(delta) < 1e-4) return;
        sv.parts.push({
            change: delta,
            dur: dur,
            bounce: bounce,
            start: start,
            settled: springSettling(dur, bounce)
        });
    }

    function springAnimate(sv, target, dur, bounce, start) {
        springShift(sv, target - springTarget(sv), dur, bounce, start);
    }

    function springVal(sv, now) {
        if (!sv.parts.length) return sv.base;
        let v = sv.base;
        const keep = [];
        for (let i = 0; i < sv.parts.length; ++i) {
            const p = sv.parts[i];
            const elapsed = now - p.start;
            if (elapsed >= p.settled) {
                if (now === dripRoot._clock) {
                    sv.base += p.change;
                    v += p.change;
                } else {
                    v += p.change;
                    keep.push(p);
                }
            } else {
                v += p.change * springProgress(p.dur, p.bounce, elapsed);
                keep.push(p);
            }
        }
        if (now === dripRoot._clock) sv.parts = keep;
        return v;
    }

    function springEnd(sv) {
        let m = -1e9;
        for (let i = 0; i < sv.parts.length; ++i) {
            const e = sv.parts[i].start + sv.parts[i].settled;
            if (e > m) m = e;
        }
        return m;
    }

    function springSpeed(sv, now) {
        const dt = 1 / 240;
        const a = springVal(sv, now - dt);
        const b = springVal(sv, now + dt);
        return Math.abs(b - a) / (2 * dt);
    }

    function firstTime(start, pred, maxSec) {
        const limit = start + (maxSec || 1.8);
        for (let t = start; t < limit; t += 0.002) {
            if (pred(t)) return t;
        }
        return start + 0.25;
    }

    // ========================================================
    // SEMANTICS, ICONS & MEASUREMENT
    // ========================================================
    function classifyKind(record) {
        if (!record) return "info";
        if (record.critical) return "critical";
        const s = ((record.summary || "") + " " + (record.appName || "")).toLowerCase();
        if (/\b(warn|warning|alert|caution|low battery|almost full|failed|error|crash|conflict|timeout|unable|denied)\b/.test(s))
            return "warn";
        if (/\b(done|finished|passed|success|succeeded|deployed|saved|copied|connected|complete|completed|ready|synced|updated)\b/.test(s))
            return "ok";
        return "info";
    }

    function accentForKind(kind) {
        if (kind === "critical") return Theme.error ?? "#ef4444";
        if (kind === "warn") return "#f59e0b";
        return Theme.accent ?? "#8ab4f8";
    }

    function semanticVisual(record) {
        const kind = classifyKind(record);
        const app = String(record?.appName || record?.app || "").trim().toLowerCase();
        const title = String(record?.summary || "").toLowerCase();
        const body = String(record?.body || "").toLowerCase();
        if (app === "caffeine") {
            const disabled = /\b(disabled|off)\b/.test(title) || /\bback on\b/.test(body);
            const activeColor = Theme.accent ?? "#8ab4f8";
            const mutedBg = Matus.Theming.surfaceContainerHighest ?? "#2c3038";
            const mutedFg = Matus.Theming.surfaceOn ?? "#e6e8ee";
            return {
                kind,
                glyph: disabled ? "bedtime" : "coffee",
                glyphFill: 1,
                discColor: disabled ? mutedBg : activeColor,
                glyphColor: disabled ? mutedFg : "",
                ringColor: disabled ? Qt.alpha(mutedFg, 0.55) : activeColor
            };
        }
        if (app === "do not disturb") {
            const off = /\b(off|disabled)\b/.test(title) || /\bresumed\b/.test(body);
            const toneAccent = Theme.toneFor("notifications")?.accent ?? (Theme.accent ?? "#8ab4f8");
            const mutedBg = Matus.Theming.surfaceContainerHighest ?? "#2c3038";
            const mutedFg = Matus.Theming.surfaceOn ?? "#e6e8ee";
            return {
                kind,
                glyph: off ? "notifications_active" : "notifications_off",
                glyphFill: 1,
                discColor: off ? mutedBg : toneAccent,
                glyphColor: off ? mutedFg : "",
                ringColor: off ? Qt.alpha(mutedFg, 0.55) : toneAccent
            };
        }
        const c = accentForKind(kind);
        return {
            kind,
            glyph: glyphForKind(kind, app),
            glyphFill: 1,
            discColor: c,
            glyphColor: "",
            ringColor: c
        };
    }

    function glyphForKind(kind, app) {
        const a = (app || "").toLowerCase();
        if (a === "caffeine") return "coffee";
        if (a === "do not disturb") return "notifications_off";
        if (kind === "critical") return "priority_high";
        if (kind === "warn") return "warning";
        if (kind === "ok") return "check";
        return "notifications";
    }

    function isValidIconUrl(url) {
        if (!url) return false;
        if (url.startsWith("image://icon/")) {
            let name = "";
            try { name = decodeURIComponent(url.slice("image://icon/".length)).split("?")[0]; }
            catch (err) { name = url.slice("image://icon/".length).split("?")[0]; }
            if (!name || name === "system") return false;
            const clean = name.toLowerCase().replace(/\s+/g, "-").replace(/\.desktop$/, "");
            return Quickshell.hasThemeIcon(name) || (clean !== "" && Quickshell.hasThemeIcon(clean));
        }
        return true;
    }

    function resolveIcon(record) {
        if (!record) return "";
        const appRaw = String(record.appName || "").trim().toLowerCase();
        if (appRaw === "caffeine" || appRaw === "do not disturb")
            return "";
        const explicitIcon = String(record.icon || "").trim();
        const img = String(record.notifObj?.image || "").trim();
        if (img && isValidIconUrl(img)) return img;
        // For generic system/CLI notifications without an explicit icon, prefer drip's crisp semantic disc
        if (!explicitIcon && (appRaw === "" || appRaw === "system" || appRaw === "notify-send"))
            return "";
        let hint = explicitIcon || String(record.desktopId || "");
        if (!hint) return "";
        if (hint.startsWith("image://icon/")) {
            try { hint = decodeURIComponent(hint.slice("image://icon/".length)).split("?")[0]; }
            catch (err) { hint = hint.slice("image://icon/".length).split("?")[0]; }
        }
        if (hint.startsWith("/") || hint.startsWith("file://") || hint.startsWith("data:"))
            return hint.startsWith("/") ? "file://" + hint : hint;
        const name = hint.toLowerCase().replace(/\s+/g, "-").replace(/\.desktop$/, "");
        if (name && name !== "system" && Quickshell.hasThemeIcon(name))
            return Quickshell.iconPath(name);
        return "";
    }

    function extractActions(record) {
        const raw = Array.from(record?.actions || []);
        return raw.filter(a => a && a.identifier !== "default" && a.text).slice(0, 2);
    }

    function measureCard(record, grouped = false) {
        const app = record.app || record.appName || "System";
        const title = record.summary || app;
        const body = record.body || "";
        const titleLow = title.toLowerCase();
        const appLow = app.toLowerCase();
        const redundantApp = ["notify-send", "system"].includes(appLow) || titleLow === appLow || titleLow.startsWith(appLow + " ");
        const detail = dripRoot.minimal && !record.critical ? "" : redundantApp ? body : (body ? (app + " · " + body) : app);
        const visual = semanticVisual(record);
        const actions = extractActions(record);
        const hasActions = actions.length > 0;

        // Calculate action buttons width
        let actW = 0;
        for (let i = 0; i < actions.length; ++i) {
            btnProbe.text = String(actions[i].text);
            actW += Math.min(112, Math.max(52, Math.ceil(btnProbe.advanceWidth) + 22));
        }
        if (actions.length > 1) actW += 6;
        const rightW = hasActions ? actW : grouped ? 52 : 22;
        const padX = 14;
        const iconW = 28;
        const gapX = 10;
        const maxTextW = cMaxCardWidth - padX * 2 - iconW - gapX * 2 - rightW;

        titleProbe.text = title;
        detailProbe.text = detail;
        const rawTitleW = Math.ceil(Math.max(titleProbe.width, titleProbe.advanceWidth)) + 8;
        const rawDetailW = detail ? (Math.ceil(Math.max(detailProbe.width, detailProbe.advanceWidth)) + 8) : 0;
        const textW = Math.min(maxTextW, Math.max(rawTitleW, rawDetailW));

        const cap = !hasActions && (dripRoot.compact || dripRoot.minimal) ? Math.min(340,cMaxCardWidth) : cMaxCardWidth;
        const cardW = Math.min(cap, Math.max(cMinCardWidth, padX * 2 + iconW + gapX * 2 + textW + rightW));
        const actualTextW = Math.max(80, cardW - padX * 2 - iconW - gapX * 2 - rightW - 2);

        // Estimate wrapped lines cleanly
        const titleLines = Math.min(dripRoot.compact || dripRoot.minimal ? 1 : 2, Math.max(1, Math.ceil(rawTitleW / Math.max(1, actualTextW))));
        const detailLines = detail ? Math.min(dripRoot.compact ? 1 : 2, Math.max(1, Math.ceil(rawDetailW / Math.max(1, actualTextW)))) : 0;
        const textH = titleLines * 17 + (detailLines > 0 ? (2 + detailLines * 15) : 0);
        const padding = dripRoot.compact || dripRoot.minimal ? 16 : Prefs.bannerLook === "expressive" ? 32 : 22;
        const cardH = Math.max(dripRoot.minimal ? 46 : 52, padding + Math.max(iconW, textH));
        const cornerR = Math.min(cardH / 2, dripRoot.compact ? 32 : dripRoot.minimal ? 14 : 24);

        return {
            title, detail, app, actions,
            kind: visual.kind,
            glyph: visual.glyph,
            glyphFill: visual.glyphFill,
            discColor: visual.discColor,
            glyphColor: visual.glyphColor,
            ringColor: visual.ringColor,
            iconSource: resolveIcon(record),
            w: Math.round(cardW),
            h: Math.round(cardH),
            r: cornerR,
            duration: (record.critical || hasActions) ? Math.max(8, Prefs.bannerSeconds) : Prefs.bannerSeconds
        };
    }

    // ========================================================
    // PUBLIC API
    // ========================================================
    // Keep separate records for opening, replacement and notification history.
    function groupKey(record) {
        if (record.critical || extractActions(record).length) return "";
        const name = String(record.desktopId || record.appName || record.app || "").trim().toLowerCase();
        return ["system", "notify-send", "org.gnome.libnotify"].includes(name) ? "" : name;
    }

    function makeCard(messages, expanded = false) {
        const record = messages[0];
        const meta = measureCard(record, messages.length > 1);
        meta.messages = messages;
        meta.expanded = expanded && messages.length > 1;
        meta.headerHeight = meta.h;
        if (messages.length > 1) {
            meta.w = Math.max(332, meta.w);
            meta.duration = meta.expanded ? 12 : 7;
            if (meta.expanded) {
                meta.h += Math.min(2, messages.length - 1) * 44 + 8;
                meta.r = 20;
            }
        }
        return { id: record.notificationId, record, meta, key: groupKey(record) };
    }

    function updateEntry(e, card) {
        const now = _clock;
        const m = card.meta;
        e.card = card;
        e.remaining = e.duration = m.duration;
        e.countdownFrom = Math.max(now, e.contentCue + 0.25);
        // A burst may arrive before the drop has separated from its anchor.
        const start = Math.max(now, e.detachedAt ?? now);
        if (e.w !== m.w) springAnimate(e.pw, m.w, 0.34, 0.05, start);
        if (e.h !== m.h) {
            springAnimate(e.ph, m.h, 0.34, 0.05, start);
            springShift(e.cy, (m.h - e.h) / 2, 0.34, 0.05, start);
        }
        e.w = m.w;
        e.h = m.h;
        e.r = m.r;
        placeEntries(now, true);
        syncFrame();
    }

    function toggleGroup(slot) {
        const selected = _entries.find(e => e.slot === slot && !e.leaving);
        if (!selected) return;
        for (const e of _entries) {
            if (e.leaving || (e !== selected && !e.card.meta.expanded)) continue;
            updateEntry(e, makeCard(e.card.meta.messages, e === selected && !e.card.meta.expanded));
        }
    }

    function push(record) {
        if (!record) return;
        const now = _clock;
        const card = makeCard([record]);
        const live = _entries.filter(e => !e.leaving);
        const slots = live.map(e => e.card).concat(_queue);
        const previous = slots.find(c => c.meta.messages.some(m => m.notificationId === card.id));
        const target = previous || (card.key && slots.find(c => c.key === card.key));
        if (target) {
            const old = target.meta.messages;
            const rest = old.filter(m => m.notificationId !== card.id);
            // A replacement that becomes urgent needs its own controls.
            const split = rest.length && (!card.key || card.key !== target.key);
            const messages = split ? rest : [record, ...rest];
            const next = makeCard(messages, target.meta.expanded);
            const entry = live.find(e => e.card === target);
            if (entry) updateEntry(entry, next);
            else _queue[_queue.indexOf(target)] = next;
            if (!split) return;
        }

        const liveCount = countLive();
        if (liveCount >= maxVisible || allocSlot() < 0 || _hovering || (now - _lastEntrance) < cEntranceSpacing) {
            _queue.push(card);
            // If stack is full and overflow drop already exists, spawn a falling seed droplet!
            if (liveCount >= maxVisible && _overflow && !_overflow.leaving && (now - _lastSeedTime) >= 0.14) {
                spawnSeed(now);
            }
            ensureOverflow(now);
        } else {
            spawnEntry(card, now);
        }
        _animating = true;
        syncFrame();
    }

    function dismissById(notifId) {
        for (const e of _entries) {
            if (e.leaving) continue;
            const messages = e.card.meta.messages.filter(m => m.notificationId !== notifId);
            if (messages.length === e.card.meta.messages.length) continue;
            if (messages.length) updateEntry(e, makeCard(messages, e.card.meta.expanded));
            else { startLeave(e, _clock); syncFrame(); }
            return;
        }
        for (let i = 0; i < _queue.length; ++i) {
            const messages = _queue[i].meta.messages.filter(m => m.notificationId !== notifId);
            if (messages.length === _queue[i].meta.messages.length) continue;
            if (messages.length) _queue[i] = makeCard(messages);
            else _queue.splice(i, 1);
            break;
        }
        if (_overflow) {
            _overflow.count = _queue.length;
            if (!_queue.length) absorbOverflow(_clock);
        }
    }

    function dismissSlot(slotIdx) {
        const now = dripRoot._clock;
        for (let i = 0; i < _entries.length; ++i) {
            if (_entries[i].slot === slotIdx && !_entries[i].leaving) {
                startLeave(_entries[i], now);
                syncFrame();
                return;
            }
        }
    }

    function openSlot(slotIdx) {
        for (let i = 0; i < _entries.length; ++i) {
            const e = _entries[i];
            if (e.slot === slotIdx && !e.leaving) {
                const rec = e.card.record;
                dripRoot.openRequested(rec);
                return;
            }
        }
    }

    function invokeAction(slotIdx, actionObj) {
        for (let i = 0; i < _entries.length; ++i) {
            const e = _entries[i];
            if (e.slot === slotIdx && !e.leaving) {
                try { if (actionObj) actionObj.invoke(); } catch (err) {}
                startLeave(e, dripRoot._clock);
                return;
            }
        }
    }

    function dismissAll() {
        const now = dripRoot._clock;
        _queue = [];
        for (let i = 0; i < _entries.length; ++i) {
            if (!_entries[i].leaving) startLeave(_entries[i], now);
        }
        if (_overflow && !_overflow.leaving) absorbOverflow(now);
        syncFrame();
    }

    function setSlotHovered(idx, h) {
        if (_slotHovered[idx] === h) return;
        const arr = _slotHovered.slice();
        arr[idx] = h;
        _slotHovered = arr;
        updateHoverState();
    }

    function setOverflowHovered(h) {
        if (_ovHovered === h) return;
        _ovHovered = h;
        if (_overflow && !_overflow.leaving) {
            const now = dripRoot._clock;
            if (h && _queue.length > 0) {
                _overflow.peeking = true;
                const txt = _queue.slice().reverse().map(c => c.meta.title).join(" · ");
                ovProbe.text = txt;
                const pw = Math.min(340, Math.max(cDropSize, Math.ceil(ovProbe.width) + 26));
                springAnimate(_overflow.pw, pw, 0.40, 0.10, now);
            } else {
                _overflow.peeking = false;
                const cw = overflowPillWidth(_overflow.count);
                springAnimate(_overflow.pw, cw, 0.36, 0.08, now);
            }
        }
        updateHoverState();
    }

    function updateHoverState() {
        const now = dripRoot._clock;
        const any = _slotHovered[0] || _slotHovered[1] || _slotHovered[2] || _ovHovered;
        if (any) _lastHoverMove = now;
        const holds = any && (now - _lastHoverMove) < cHoldLimit;
        if (holds !== _hovering) {
            _hovering = holds;
            if (!holds) {
                // Give user time to finish reading after pointer exits (exact drip behavior)
                for (let i = 0; i < _entries.length; ++i) {
                    const e = _entries[i];
                    if (!e.leaving) e.remaining = Math.max(e.remaining, 1.5);
                }
            }
        }
    }

    // ========================================================
    // STACK LIFECYCLE (enter / place / leave / overflow / seed)
    // ========================================================
    function countLive() {
        let n = 0;
        for (let i = 0; i < _entries.length; ++i) if (!_entries[i].leaving) n++;
        return n;
    }

    function allocSlot() {
        const used = [false, false, false];
        for (let i = 0; i < _entries.length; ++i) used[_entries[i].slot] = true;
        for (let s = 0; s < 3; ++s) if (!used[s]) return s;
        return -1;
    }

    function overflowPillWidth(count) {
        const txt = "+" + String(Math.max(count, 1));
        return Math.max(cDropSize, txt.length * 8 + 14);
    }

    function spawnEntry(card, now, fromOverflow) {
        const slot = allocSlot();
        if (slot < 0) return;
        const liveAbove = _entries.filter(e => !e.leaving);
        const lastAbove = liveAbove.length > 0 ? liveAbove[liveAbove.length - 1] : null;
        const m = card.meta;

        // Calculate target top position (beside an open module, or right below resting bar)
        let targetTop = dripRoot.sideMode ? dripRoot.sideTopY : (anchorLocalBottom + cFirstGap);
        for (let i = 0; i < liveAbove.length; ++i) {
            targetTop = liveAbove[i].top + liveAbove[i].h + cGap;
        }
        const targetCY = targetTop + m.h / 2;

        if (fromOverflow && _overflow) {
            // Grow directly out of the overflow drop (exact drip handOver motion!)
            const startCY = springVal(_overflow.cy, now);
            const startW = springVal(_overflow.pw, now);
            const startH = springVal(_overflow.ph, now);
            const entry = {
                uid: _nextId++,
                slot: slot,
                card: card,
                w: m.w, h: m.h, r: m.r,
                top: targetTop,
                cy: makeSpring(startCY),
                pw: makeSpring(startW),
                ph: makeSpring(startH),
                progress: makeSpring(0),
                blend: makeSpring(cBlend),
                leaving: false,
                phase: "entering",
                enterStart: now,
                detachedAt: now,
                contentCue: now + 0.14,
                countdownFrom: now + 0.32,
                remaining: m.duration,
                duration: m.duration,
                riseAt: 1e9,
                removeAt: 1e9,
                exitStart: 0
            };
            springAnimate(entry.cy, targetCY, 0.50, 0.12, now);
            springAnimate(entry.pw, m.w, 0.50, 0.12, now);
            springAnimate(entry.ph, m.h, 0.50, 0.12, now);
            springAnimate(entry.progress, 1, 0.50, 0.12, now);
            springAnimate(entry.blend, 0, 0.35, 0, now + 0.12);
            _entries.push(entry);
            _lastEntrance = now;
            return;
        }

        // Standard drop: starts hidden inside the lower half of the bar (never above its top edge!),
        // or just above top edge in sideMode when a module is open.
        const hiddenBarCY = dripRoot.sideMode
            ? (dripRoot.sideTopY - cDropSize - 6)
            : (barAttached
                ? (anchorLocalBottom - cBlend - cDropSize / 2)
                : (anchorY + anchorHeight * 0.62));
        const startCY = lastAbove ? springTarget(lastAbove.cy) : hiddenBarCY;
        const anchorBottom = lastAbove
            ? (lastAbove.top + lastAbove.h)
            : (dripRoot.sideMode ? dripRoot.sideTopY : anchorLocalBottom);
        // Give an auto-hidden island time to slide into view first.
        const feedAt = now + (!lastAbove && !sideMode && anchorHidden ? 0.16 : 0);

        const cyS = makeSpring(liquid ? startCY : targetCY - 9);
        const pwS = makeSpring(liquid ? cSeedSize : m.w * 0.94);
        const phS = makeSpring(liquid ? cSeedSize : 1);
        const prS = makeSpring(0);
        const blS = makeSpring(liquid ? cBlend : 0);
        const connected = !!lastAbove || !sideMode;
        const detachAt = feedAt + (liquid ? (connected ? 0.27 : 0.11) : 0);
        if (liquid) {
            springAnimate(pwS, cDropSize, 0.29, 0, feedAt);
            springAnimate(phS, cDropSize, 0.29, 0, feedAt);
            if (connected) {
                springAnimate(cyS, anchorBottom + 12, 0.45, 0, feedAt);
                springAnimate(cyS, targetCY, 0.46, 0.24, feedAt + 0.105);
                springAnimate(blS, 0, 0.24, 0, feedAt + 0.105);
            } else {
                blS.base = 0;
                springAnimate(cyS, targetCY, 0.53, 0.18, feedAt);
            }
            springAnimate(pwS, m.w, 0.46, 0.22, detachAt);
            springAnimate(phS, m.h, 0.39, 0.16, detachAt);
            springAnimate(prS, 1, 0.42, 0.18, detachAt);
        } else {
            const duration = Theme.ms(285) / 1000;
            springAnimate(cyS, targetCY, duration, 0, feedAt);
            springAnimate(pwS, m.w, duration, 0, feedAt);
            springAnimate(phS, m.h, duration, 0, feedAt);
            springAnimate(prS, 1, duration, 0, feedAt);
        }
        const cueAt = detachAt + (liquid ? 0.16 : 0.04);

        const entry = {
            uid: _nextId++,
            slot: slot,
            card: card,
            w: m.w, h: m.h, r: m.r,
            top: targetTop,
            cy: cyS, pw: pwS, ph: phS, progress: prS, blend: blS,
            leaving: false,
            phase: "entering",
            enterStart: feedAt,
            parentSlot: lastAbove ? lastAbove.slot : -1,
            detachedAt: detachAt,
            contentCue: cueAt,
            countdownFrom: cueAt + 0.25,
            remaining: m.duration,
            duration: m.duration,
            riseAt: 1e9,
            removeAt: 1e9,
            exitStart: 0
        };
        _entries.push(entry);
        _lastEntrance = now;
    }

    function startLeave(entry, now) {
        if (entry.leaving) return;
        entry.leaving = true;
        const opening = entry.phase === "entering";
        entry.phase = "leaving";
        entry.exitStart = now;
        entry.exitOpacity = _slotGeom[entry.slot].textOpacity;

        // Find live anchor above this entry (or bar pill)
        let above = null;
        for (let i = 0; i < _entries.length; ++i) {
            const e = _entries[i];
            if (e === entry) break;
            if (!e.leaving) above = e;
        }

        // Cancel any scheduled spread if the sender withdraws a notification
        // mid-flight. Reversing a future spring otherwise makes it expand again.
        if (opening) {
            for (const key of ["pw", "ph", "cy", "progress", "blend"])
                entry[key] = makeSpring(springVal(entry[key], now));
        }
        if (!liquid) {
            entry.riseAt = now + 0.08;
            entry.removeAt = now + 0.24;
            springAnimate(entry.ph, 0, 0.18, 0, entry.riseAt);
            springAnimate(entry.cy, entry.top, 0.18, 0, entry.riseAt);
            return;
        }
        const gatherStart = now + 0.03;
        springAnimate(entry.pw, cDropSize, 0.22, 0, gatherStart);
        springAnimate(entry.ph, cDropSize, 0.22, 0, gatherStart);
        springAnimate(entry.progress, 0, 0.22, 0, gatherStart);

        const riseAt = firstTime(gatherStart, t => {
            const w = springVal(entry.pw, t);
            const h = springVal(entry.ph, t);
            return Math.max(Math.abs(w - cDropSize), Math.abs(h - cDropSize)) <= 2.0;
        }, 0.6);

        const swallowedCY = above
            ? (above.top + cDropSize / 2 + 2)
            : (dripRoot.sideMode
                ? (dripRoot.sideTopY - cDropSize - 6)
                : (barAttached
                    ? (anchorLocalBottom - cBlend - cDropSize / 2)
                    : (anchorY + anchorHeight * 0.62)));

        entry.riseAt = riseAt;
        entry.parentSlot = above ? above.slot : -1;
        entry.mergeIntoBar = !above && !dripRoot.sideMode;
        entry.exitPulseFired = false;
        springAnimate(entry.blend, (dripRoot.sideMode && !above) ? 0 : (above ? cBlend : 20), 0.28, 0, riseAt);
        springAnimate(entry.cy, swallowedCY, 0.40, 0, riseAt);
        // Tuck the drop cleanly down inside the bottom edge so it vanishes without bulging the bar
        if (!above && !barAttached && !dripRoot.sideMode) {
            springAnimate(entry.pw, 12, 0.24, 0, riseAt + 0.14);
            springAnimate(entry.ph, 12, 0.24, 0, riseAt + 0.14);
        }
        entry.removeAt = riseAt + springSettling(0.40, 0) * 0.72;
    }

    function placeEntries(now, force = false) {
        if (_hovering && !force) {
            _needsPlace = true;
            return;
        }
        _needsPlace = false;
        let top = dripRoot.sideMode ? dripRoot.sideTopY : (anchorLocalBottom + cFirstGap);
        for (let i = 0; i < _entries.length; ++i) {
            const e = _entries[i];
            if (e.leaving && now >= e.riseAt) continue;
            if (!e.leaving) {
                const delta = top - e.top;
                if (Math.abs(delta) > 0.25) {
                    e.top = top;
                    springShift(e.cy, delta, 0.45, 0.12, now);
                }
            }
            top += e.h + cGap;
        }
        if (_overflow && !_overflow.leaving) {
            const ovDelta = top - _overflow.top;
            if (Math.abs(ovDelta) > 0.25) {
                _overflow.top = top;
                springShift(_overflow.cy, ovDelta, 0.45, 0.12, now);
            }
        }
    }

    function ensureOverflow(now) {
        const liveCards = _entries.filter(e => !e.leaving);
        if (_queue.length === 0 || liveCards.length < maxVisible) return;
        const last = liveCards[liveCards.length - 1];
        const ovTop = last.top + last.h + cGap;
        if (_overflow && !_overflow.leaving) {
            _overflow.count = _queue.length;
            if (!_overflow.peeking) {
                const nw = overflowPillWidth(_overflow.count);
                springAnimate(_overflow.pw, nw, 0.36, 0.12, now);
                // Elastic swell pulse!
                springAnimate(_overflow.pw, nw + 3, 0.20, 0.35, now);
                springAnimate(_overflow.ph, cDropSize + 3, 0.20, 0.35, now);
                springAnimate(_overflow.pw, nw, 0.28, 0.22, now + 0.06);
                springAnimate(_overflow.ph, cDropSize, 0.28, 0.22, now + 0.06);
            }
            return;
        }
        const cw = overflowPillWidth(_queue.length);
        const startCY = springTarget(last.cy);
        const targetCY = ovTop + cDropSize / 2;
        const cyS = makeSpring(startCY);
        const pwS = makeSpring(cSeedSize);
        const phS = makeSpring(cSeedSize);
        const blS = makeSpring(cBlend);
        springAnimate(pwS, cw, 0.35, 0.15, now);
        springAnimate(phS, cDropSize, 0.35, 0.15, now);
        springAnimate(cyS, targetCY, 0.56, 0.18, now);
        const detachAt = firstTime(now, t => {
            const c = startCY + (targetCY - startCY) * springProgress(0.56, 0.18, t - now);
            return (c - cDropSize / 2) >= (last.top + last.h + cBlend / 3);
        }, 1.0);
        springAnimate(blS, 0, 0.32, 0, detachAt);

        _overflow = {
            top: ovTop,
            cy: cyS, pw: pwS, ph: phS, blend: blS,
            count: _queue.length,
            peeking: false,
            leaving: false,
            removeAt: 1e9
        };
        _overflowVisible = true;
    }

    function absorbOverflow(now) {
        if (!_overflow || _overflow.leaving) return;
        _overflow.leaving = true;
        _overflow.peeking = false;
        const liveCards = _entries.filter(e => !e.leaving);
        const targetCY = liveCards.length > 0
            ? (liveCards[liveCards.length - 1].top + liveCards[liveCards.length - 1].h - cDropSize / 2)
            : (dripRoot.sideMode
                ? (dripRoot.sideTopY - cDropSize)
                : (barAttached
                    ? (anchorLocalBottom - cBlend - cDropSize / 2)
                    : (anchorY + anchorHeight * 0.62)));
        springAnimate(_overflow.pw, cSeedSize, 0.24, 0, now);
        springAnimate(_overflow.ph, cSeedSize, 0.24, 0, now);
        springAnimate(_overflow.blend, cBlend, 0.26, 0, now);
        springAnimate(_overflow.cy, targetCY, 0.38, 0, now);
        _overflow.removeAt = now + 0.36;
    }

    function spawnSeed(now) {
        const liveCards = _entries.filter(e => !e.leaving);
        if (liveCards.length === 0 || !_overflow) return;
        const last = liveCards[liveCards.length - 1];
        const fromY = last.top + last.h - 8;
        const toY = _overflow.top + cDropSize / 2;
        _lastSeedTime = now;
        _seed = {
            start: now,
            fromY: fromY,
            toY: toY,
            cy: makeSpring(fromY),
            r: makeSpring(3),
            end: now + 0.50
        };
        springAnimate(_seed.r, 7, 0.22, 0, now);
        springAnimate(_seed.cy, toY, 0.45, 0, now);
    }

    // ========================================================
    // MAIN 60FPS SIMULATION & SHADER SYNC
    // ========================================================
    function tick(dt) {
        const clampedDt = Math.min(0.05, Math.max(0.001, dt));
        _clock += clampedDt;
        const now = _clock;

        if (_hovering && (now - _lastHoverMove) >= cHoldLimit
                && !_entries.some(e => !e.leaving && e.card.meta.expanded && _slotHovered[e.slot])) {
            _hovering = false;
        }

        // 1. Update entries countdowns & leaving removal
        let changedOrder = false;
        const kept = [];
        for (let i = 0; i < _entries.length; ++i) {
            const e = _entries[i];
            if (!e.leaving) {
                if (e.phase === "entering" && now >= e.contentCue + 0.22) {
                    e.phase = "shown";
                }
                if (!_hovering && e.phase === "shown" && now > e.countdownFrom) {
                    e.remaining -= clampedDt;
                    if (e.remaining <= 0) {
                        startLeave(e, now);
                        changedOrder = true;
                    }
                }
                kept.push(e);
            } else {
                if (now >= e.riseAt && !e._placedForRise) {
                    e._placedForRise = true;
                    changedOrder = true;
                }
                if (e.mergeIntoBar && !e.exitPulseFired && now >= (e.riseAt + 0.14)) {
                    e.exitPulseFired = true;
                    dripRoot.dripExitPulse();
                }
                if (now < e.removeAt) kept.push(e);
                else changedOrder = true;
            }
        }
        _entries = kept;

        // 2. Release queued cards when room opens
        if (!_hovering && _queue.length > 0 && countLive() < maxVisible && allocSlot() >= 0 && (now - _lastEntrance) >= cEntranceSpacing) {
            const nextCard = _queue.shift();
            const fromOv = Boolean(_overflow && !_overflow.leaving);
            spawnEntry(nextCard, now, fromOv);
            changedOrder = true;
            if (_overflow) {
                if (_queue.length === 0) absorbOverflow(now);
                else {
                    _overflow.count = _queue.length;
                    if (!_overflow.peeking) {
                        springAnimate(_overflow.pw, overflowPillWidth(_overflow.count), 0.40, 0.12, now);
                    }
                }
            }
        }

        // 2b. Form overflow drop as soon as stack hits maxVisible and more cards wait in queue
        if (!_hovering && _queue.length > 0 && countLive() >= maxVisible && (!_overflow || _overflow.leaving)) {
            ensureOverflow(now);
            changedOrder = true;
        }

        if (changedOrder || _needsPlace) {
            placeEntries(now);
        }

        // 3. Overflow drop cleanup
        if (_overflow && _overflow.leaving && now >= _overflow.removeAt) {
            _overflow = null;
            _overflowVisible = false;
        }
        if (_seed && now >= _seed.end) _seed = null;

        // 4. Sync visual slots & shader uniforms
        syncFrame();
    }

    function syncFrame() {
        const now = dripRoot._clock;
        const nextSlotData = [null, null, null];
        const nextSlotGeom = [
            { active: false, x: 0, y: 0, w: 0, h: 0, r: 0, blend: 0, opacity: 0, textOpacity: 0, ringRatio: 1, showOpenHint: false, isHovered: false },
            { active: false, x: 0, y: 0, w: 0, h: 0, r: 0, blend: 0, opacity: 0, textOpacity: 0, ringRatio: 1, showOpenHint: false, isHovered: false },
            { active: false, x: 0, y: 0, w: 0, h: 0, r: 0, blend: 0, opacity: 0, textOpacity: 0, ringRatio: 1, showOpenHint: false, isHovered: false }
        ];
        const cardVecs = [Qt.vector4d(0, 0, 0, 0), Qt.vector4d(0, 0, 0, 0), Qt.vector4d(0, 0, 0, 0)];
        const rArr = [0, 0, 0, 0];
        const bArr = [0, 0, 0, 0];

        // Reserve the final footprint before the first seed appears. Keep it
        // through dismissal so a shrinking card never drags its siblings.
        let span = 0;
        for (const entry of _entries) span = Math.max(span, entry.w);
        if (_overflow) span = Math.max(span, springTarget(_overflow.pw));
        if (span > 0) stackWidth = Math.max(stackWidth, span);
        const baseCX = dripRoot.anchorLocalCX;
        let stillMoving = false;
        let liveCnt = 0;
        let neck = Qt.vector4d(0, 0, 0, 0);

        for (let i = 0; i < _entries.length; ++i) {
            const e = _entries[i];
            const s = e.slot;
            if (s < 0 || s > 2) continue;
            if (!e.leaving) liveCnt++;
            if (now < e.enterStart) {
                stillMoving = true;
                continue;
            }

            const cyVal = springVal(e.cy, now);
            let pwVal = Math.max(0, springVal(e.pw, now));
            let phVal = Math.max(0, springVal(e.ph, now));
            const prog = Math.max(0, Math.min(1, springVal(e.progress, now)));
            const blendVal = !liquid || dripRoot.sideMode && s === 0 && i === 0 ? 0 : Math.max(0, springVal(e.blend, now));

            // Pull the droplet from the actual moving edge of the card
            // above it. Never draw a bridge across a panel in transit.
            const parentSlot = e.parentSlot ?? -1;
            const parentBox = parentSlot >= 0 ? cardVecs[parentSlot] : null;
            const sourceY = parentBox ? parentBox.y + parentBox.w : anchorLocalBottom;
            if (!e.leaving && e.parentSlot === -1 && !e.pulsed && now >= e.enterStart) {
                e.pulsed = true;
                if (!dripRoot.detached) dripRoot.dripEnterPulse();
            }
            const pulling = !e.leaving && e.phase === "entering" && now < e.detachedAt;
            const rising = e.leaving && now >= e.riseAt && now < e.riseAt + 0.20;
            if (liquid && (pulling || rising) && !travelling && (parentBox ? parentBox.w > 1 : !detached)) {
                const t = pulling ? (now - e.enterStart) / (e.detachedAt - e.enterStart)
                                  : 1 - (now - e.riseAt) / 0.20;
                const tension = Math.max(0, Math.min(1, (1 - t) * 2.4));
                if (t > 0 && cyVal > sourceY) {
                    neck = Qt.vector4d(sourceY, cyVal, tension, Math.sin(Math.PI * t));
                }
            }
            if (prog < 1 && e.cy.parts.length) {
                const stretch = 1 + Math.min(springSpeed(e.cy, now) / 1100, 0.22) * (1 - prog);
                phVal *= stretch;
                pwVal /= stretch;
            }

            const effW = dripRoot.sideMode ? Math.min(pwVal, dripRoot.sideMaxWidth) : pwVal;
            const cx = baseCX;
            const rad = Math.min(effW / 2, phVal / 2, e.r);
            cardVecs[s] = Qt.vector4d(cx, cyVal, effW / 2, phVal / 2);
            rArr[s] = rad;
            bArr[s] = blendVal;

            // Content opacity cue
            let tOp = 0;
            if (e.leaving) {
                tOp = e.exitOpacity * Math.max(0, 1 - (now - e.exitStart) / 0.11);
            } else if (now >= e.contentCue) {
                tOp = Math.min(1, (now - e.contentCue) / 0.18);
            }

            const ratio = Math.max(0, Math.min(1, e.remaining / Math.max(0.01, e.duration)));
            const hov = _slotHovered[s];

            nextSlotData[s] = e.card.meta;
            nextSlotGeom[s] = {
                active: !e.leaving,
                x: cx - effW / 2,
                y: cyVal - phVal / 2,
                w: effW,
                h: phVal,
                r: rad,
                blend: blendVal,
                opacity: prog > 0.01 ? 1 : 0,
                textOpacity: tOp * Math.max(0, Math.min(1, (prog - 0.86) / 0.12)),
                ringRatio: ratio,
                showOpenHint: hov && e.card.meta.actions.length === 0,
                isHovered: hov
            };
            stillMoving = true;
        }

        // Overflow drop
        let ovVec = Qt.vector4d(0, 0, 0, 0);
        let nextOv = { active: false, x: 0, y: 0, w: 0, h: 0, r: 0, blend: 0, count: 0, textOpacity: 0, peekText: "", peeking: false, isHovered: false };
        if (_overflow) {
            const ocy = springVal(_overflow.cy, now);
            const opw = Math.min(dripRoot.sideMaxWidth, Math.max(0, springVal(_overflow.pw, now)));
            const oph = Math.max(0, springVal(_overflow.ph, now));
            const obl = Math.max(0, springVal(_overflow.blend, now));
            const orad = Math.min(opw / 2, oph / 2);
            const ovCX = baseCX;
            ovVec = Qt.vector4d(ovCX, ocy, opw / 2, oph / 2);
            rArr[3] = orad;
            bArr[3] = obl;
            const peekTxt = _queue.slice().reverse().map(c => c.meta.title).join(" · ");
            nextOv = {
                active: !_overflow.leaving,
                x: ovCX - opw / 2,
                y: ocy - oph / 2,
                w: opw,
                h: oph,
                r: orad,
                blend: obl,
                count: _overflow.count,
                textOpacity: _overflow.leaving ? 0 : 1,
                peekText: peekTxt,
                peeking: _overflow.peeking,
                isHovered: _ovHovered
            };
            _overflowVisible = true;
            stillMoving = true;
        } else {
            _overflowVisible = false;
        }

        // Falling seed drop + always pack barAttached flag into uSeedBlends.z
        const attachFlag = dripRoot.barAttached || dripRoot.detached ? 1.0 : 0.0;
        let sVec = Qt.vector4d(0, 0, 0, 0);
        let sbVec = Qt.vector4d(0, 0, attachFlag, 0);
        if (_seed) {
            const sy = springVal(_seed.cy, now);
            const sr = Math.max(0, springVal(_seed.r, now));
            const sCX = baseCX;
            sVec = Qt.vector4d(sCX, sy, sr, 1);
            sbVec = Qt.vector4d(14, 14, attachFlag, 0);
            stillMoving = true;
        }

        // Countdown and spring frames change geometry, rarely the card content.
        if (nextSlotData[0] !== _slotData[0] || nextSlotData[1] !== _slotData[1] || nextSlotData[2] !== _slotData[2])
            dripRoot._slotData = nextSlotData;
        dripRoot._slotGeom = nextSlotGeom;
        dripRoot._ovGeom = nextOv;
        dripRoot.uCard0 = cardVecs[0];
        dripRoot.uCard1 = cardVecs[1];
        dripRoot.uCard2 = cardVecs[2];
        dripRoot.uOverflow = ovVec;
        dripRoot.uSeed = sVec;
        dripRoot.uNeck = neck;
        dripRoot.uRadii = Qt.vector4d(rArr[0], rArr[1], rArr[2], rArr[3]);
        dripRoot.uBlends = Qt.vector4d(bArr[0], bArr[1], bArr[2], bArr[3]);
        dripRoot.uSeedBlends = sbVec;

        _liveCount = liveCnt;
        _hasActive = _entries.length > 0 || _overflow !== null || _queue.length > 0;
        if (!_hasActive) stackWidth = 0;
        _animating = stillMoving || _queue.length > 0;
    }

    onAnchorHeightChanged: if (_entries?.length) placeEntries(_clock, true)
    onAnchorYChanged: if (_entries?.length) placeEntries(_clock, true)
    onSideModeChanged: {
        placeEntries(dripRoot._clock, true);
        syncFrame();
    }

    onSuppressedChanged: {
        if (suppressed) {
            // Cleanly hide & pause when fullscreen or notifications panel opens
            _hovering = false;
            _slotHovered = [false, false, false];
            _ovHovered = false;
        }
    }

    FrameAnimation {
        running: (dripRoot._animating || dripRoot._hasActive) && !dripRoot.suppressed
        onTriggered: dripRoot.tick(frameTime)
    }

    // Hidden measurement probes (match exact rendered typography)
    TextMetrics {
        id: titleProbe
        font.family: Theme.fontFamilyBody
        font.pixelSize: 13
        font.weight: Font.DemiBold
    }
    TextMetrics {
        id: detailProbe
        font.family: Theme.fontFamilyBody
        font.pixelSize: 12
        font.weight: Font.Normal
    }
    TextMetrics {
        id: btnProbe
        font.family: Theme.fontFamilyBody
        font.pixelSize: 12
        font.weight: Font.DemiBold
    }
    TextMetrics {
        id: ovProbe
        font.family: Theme.fontFamilyBody
        font.pixelSize: 11
        font.weight: Font.Medium
    }

    // ========================================================
    // GPU LIQUID METABALL SDF LAYER (cubic smooth union)
    // ========================================================
    ShaderEffect {
        id: metaballShader
        anchors.fill: parent
        fragmentShader: Qt.resolvedUrl("../shaders/drip_field.frag.qsb")

        property real uAnchorRadius: dripRoot.anchorRadius
        property real uAnchorBottom: dripRoot.detached ? -100.0 : dripRoot.anchorLocalBottom
        property real uHasShadow: dripRoot.glass ? 0.0 : 1.0
        property vector2d uSize: Qt.vector2d(width, height)
        property vector2d _pad0: Qt.vector2d(0, 0)
        property color uFillColor: dripRoot.liquid ? dripRoot.fillColor : Theme.bannerColor
        property color uBorderColor: Qt.rgba(1, 1, 1, Prefs.bannerLook === "glass" ? 0.22 : dripRoot.glass ? 0.055 : 0.035)
        property color uShadowColor: Qt.rgba(0, 0, 0, 0.46)
        property vector4d uAnchor: dripRoot.detached
            ? Qt.vector4d(0, 0, 0, 0)
            : Qt.vector4d(
                dripRoot.anchorLocalCX,
                dripRoot.anchorLocalCY,
                dripRoot.anchorWidth / 2,
                dripRoot.anchorLocalHalfH
            )
        property vector4d uCard0: dripRoot.uCard0
        property vector4d uCard1: dripRoot.uCard1
        property vector4d uCard2: dripRoot.uCard2
        property vector4d uOverflow: dripRoot.uOverflow
        property vector4d uSeed: dripRoot.uSeed
        property vector4d uRadii: dripRoot.uRadii
        property vector4d uBlends: dripRoot.uBlends
        property vector4d uNeck: dripRoot.uNeck
        property color uAccent: Theme.accent
        property vector4d uSeedBlends: dripRoot.uSeedBlends
    }

    // ========================================================
    // POOLED CARD CONTENT SLOTS (0, 1, 2)
    // ========================================================
    component DripCardSlot: Item {
        id: slotItem
        required property int slotIndex
        readonly property var meta: dripRoot._slotData[slotIndex]
        readonly property var geom: dripRoot._slotGeom[slotIndex]
        readonly property color kindAccent: dripRoot.accentForKind(meta?.kind || "info")
        readonly property color discColor: meta?.discColor ?? kindAccent
        readonly property color ringColor: meta?.ringColor ?? kindAccent
        readonly property int count: meta?.messages?.length ?? 0
        readonly property bool grouped: count > 1
        readonly property bool expanded: meta?.expanded ?? false
        readonly property bool hasActions: (meta?.actions?.length || 0) > 0

        x: geom.x
        y: geom.y
        width: Math.max(0, geom.w)
        height: Math.max(0, geom.h)
        visible: meta !== null && geom.textOpacity > 0.005 && geom.w > 24 && geom.h > 24
        opacity: geom.textOpacity
        clip: true
        enabled: geom.active

        Rectangle {
            visible: dripRoot.minimal
            x: 18; y: parent.height - 5
            width: Math.max(0,parent.width - 36) * slotItem.geom.ringRatio
            height: 2; radius: 1
            color: slotItem.ringColor
        }

        HoverHandler {
            id: cardHover
            blocking: false
            onHoveredChanged: dripRoot.setSlotHovered(slotItem.slotIndex, hovered)
        }

        // Body click opens notification, right-click opens history
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: (mouse) => {
                if (mouse.button === Qt.RightButton) dripRoot.historyRequested();
                else dripRoot.openSlot(slotItem.slotIndex);
            }
        }

        ListView {
            id: older
            x: 14
            y: slotItem.meta?.headerHeight ?? 0
            width: Math.max(0, parent.width - 28)
            height: Math.max(0, parent.height - y - 8)
            visible: slotItem.expanded
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: slotItem.expanded ? slotItem.meta.messages.slice(1) : null
            onModelChanged: positionViewAtBeginning()
            Rectangle {
                visible: older.contentHeight > older.height
                anchors.right: parent.right
                width: 2
                radius: 1
                height: older.height * older.visibleArea.heightRatio
                y: older.height * older.visibleArea.yPosition
                color: Qt.alpha(Theme.accent, 0.65)
                z: 2
            }
            delegate: Rectangle {
                required property var modelData
                width: older.width
                height: 44
                radius: 10
                color: olderMouse.containsMouse ? Qt.alpha(Theme.accent, 0.12) : "transparent"
                Rectangle { width: parent.width - 12; anchors.horizontalCenter: parent.horizontalCenter; height: 1; color: Qt.alpha(Theme.text, 0.11) }
                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 54
                    spacing: 2
                    Text {
                        width: parent.width
                        text: modelData.summary || modelData.app
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.family: Theme.fontFamilyBody
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.text
                    }
                    Text {
                        width: parent.width
                        visible: !!text
                        text: modelData.body || ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.family: Theme.fontFamilyBody
                        font.pixelSize: 12
                        color: Theme.subtext
                    }
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 7
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: Theme.fontFamilyBody
                    font.pixelSize: 11
                    color: Theme.subtext
                    text: Qt.formatTime(new Date(modelData.timestamp), "HH:mm")
                }
                MouseArea {
                    id: olderMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: dripRoot.openRequested(modelData)
                }
            }
        }

        // Lay out once at the settled width so words never jump as the drop grows.
        RowLayout {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.max(0, Math.min(slotItem.meta?.w ?? 0, dripRoot.sideMaxWidth) - 28)
            height: Math.min(parent.height, slotItem.meta?.headerHeight ?? 0)
            spacing: 10

            // Left: App icon / semantic disc -> morphs into circular X dismiss on hover
            Item {
                id: iconSlot
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                Layout.alignment: Qt.AlignVCenter

                // Semantic disc (drip signature circle)
                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    opacity: cardHover.hovered ? 0 : 1
                    color: appIconImg.status === Image.Ready ? "transparent" : slotItem.discColor
                    Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                    IconImage {
                        id: appIconImg
                        anchors.fill: parent
                        source: slotItem.meta?.iconSource || ""
                        visible: status === Image.Ready
                        smooth: true
                    }

                    Matus.MatusIcon {
                        readonly property real discLum: 0.299 * slotItem.discColor.r + 0.587 * slotItem.discColor.g + 0.114 * slotItem.discColor.b
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: slotItem.meta?.kind === "warn" ? -1 : 0
                        visible: appIconImg.status !== Image.Ready
                        text: slotItem.meta?.glyph || dripRoot.glyphForKind(slotItem.meta?.kind || "info", slotItem.meta?.app || "")
                        fill: slotItem.meta?.glyphFill ?? 1
                        font.pixelSize: 16
                        color: slotItem.meta?.glyphColor ? slotItem.meta.glyphColor : (discLum > 0.58 ? "#0b0c0e" : "#ffffff")
                    }
                }

                // Hover X dismiss disc (exact drip interaction)
                Rectangle {
                    anchors.fill: parent
                    radius: ButtonShape.radius(height, closeMouse.containsPress, false)
                    Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    opacity: cardHover.hovered ? 1 : 0
                    color: closeMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.30) : Qt.rgba(1, 1, 1, 0.16)
                    Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 100 } }

                    Matus.MatusIcon {
                        anchors.centerIn: parent
                        text: "close"
                        font.pixelSize: 15
                        color: "#ffffff"
                    }

                    MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        preventStealing: true
                        onClicked: (mouse) => {
                            mouse.accepted = true;
                            dripRoot.dismissSlot(slotItem.slotIndex);
                        }
                    }
                }
            }

            // Middle: Crisp title + muted secondary line
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: slotItem.meta?.title || ""
                    color: Theme.text
                    font.family: Theme.fontFamilyBody
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    wrapMode: Text.Wrap
                    maximumLineCount: dripRoot.compact || dripRoot.minimal ? 1 : 2
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: slotItem.meta?.detail || ""
                    color: Qt.tint(Theme.subtext, "#40ffffff")
                    font.family: Theme.fontFamilyBody
                    font.pixelSize: 12
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    wrapMode: Text.Wrap
                    maximumLineCount: dripRoot.compact ? 1 : 2
                    elide: Text.ElideRight
                }
            }

            // Right: Action buttons (if D-Bus actions exist) OR GPU countdown ring
            RowLayout {
                visible: slotItem.hasActions
                Layout.alignment: Qt.AlignVCenter
                spacing: 6

                Repeater {
                    model: slotItem.meta?.actions || []
                    Rectangle {
                        id: actBtn
                        required property var modelData
                        required property int index
                        readonly property bool isPrimary: index === (slotItem.meta.actions.length - 1)
                        readonly property real accentLum: 0.299 * slotItem.kindAccent.r + 0.587 * slotItem.kindAccent.g + 0.114 * slotItem.kindAccent.b
                        implicitWidth: Math.min(112, Math.max(52, actLabel.implicitWidth + 22))
                        implicitHeight: 32
                        radius: ButtonShape.radius(height, actMouse.containsPress, false)
                        Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        color: {
                            if (isPrimary) {
                                return actMouse.containsMouse
                                    ? Qt.lighter(slotItem.kindAccent, 1.08)
                                    : Matus.Theming.mix(slotItem.kindAccent, "#000000", accentLum > 0.62 ? 0.88 : 0.78);
                            }
                            return actMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.14);
                        }
                        Behavior on color { ColorAnimation { duration: 110 } }

                        Text {
                            id: actLabel
                            anchors.centerIn: parent
                            width: Math.min(92, implicitWidth)
                            horizontalAlignment: Text.AlignHCenter
                            text: String(actBtn.modelData?.text || "")
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: Theme.fontFamilyBody
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: (actBtn.isPrimary && actBtn.accentLum > 0.62) ? "#0b0c0e" : "#ffffff"
                        }

                        MouseArea {
                            id: actMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            preventStealing: true
                            onClicked: (mouse) => {
                                mouse.accepted = true;
                                dripRoot.invokeAction(slotItem.slotIndex, actBtn.modelData);
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: slotItem.grouped
                Layout.preferredWidth: 52
                Layout.preferredHeight: 32
                Layout.alignment: Qt.AlignVCenter
                radius: 16
                color: Qt.alpha(Theme.accent, groupMouse.containsMouse ? 0.29 : 0.16)
                Behavior on color { ColorAnimation { duration: 110 } }
                Row {
                    anchors.centerIn: parent
                    spacing: 2
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: slotItem.count > 99 ? "99+" : slotItem.count
                        color: Theme.accent
                        font.family: Theme.fontFamilyBody
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                    Matus.MatusIcon {
                        text: "expand_more"
                        color: Theme.accent
                        font.pixelSize: 16
                        rotation: slotItem.expanded ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    }
                }
                MouseArea {
                    id: groupMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: dripRoot.toggleGroup(slotItem.slotIndex)
                }
            }

            // Right: Countdown Ring -> subtle open arrow on hover
            Item {
                visible: !slotItem.hasActions && !slotItem.grouped
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                Layout.alignment: Qt.AlignVCenter

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    opacity: dripRoot.minimal || slotItem.geom.showOpenHint ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                    // Subtle track ring
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: Qt.rgba(1, 1, 1, 0.14)
                        strokeWidth: 2
                        PathAngleArc {
                            centerX: 11; centerY: 11
                            radiusX: 7; radiusY: 7
                            startAngle: -90
                            sweepAngle: 360
                        }
                    }

                    // Active draining countdown arc
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: slotItem.ringColor
                        strokeWidth: 2
                        capStyle: ShapePath.RoundCap
                        PathAngleArc {
                            centerX: 11; centerY: 11
                            radiusX: 7; radiusY: 7
                            startAngle: -90
                            sweepAngle: Math.max(0.01, 360 * slotItem.geom.ringRatio)
                        }
                    }
                }

                Matus.MatusIcon {
                    anchors.centerIn: parent
                    opacity: slotItem.geom.showOpenHint ? 0.92 : 0
                    text: "arrow_outward"
                    font.pixelSize: 16
                    color: slotItem.ringColor
                    Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }
            }
        }
    }

    DripCardSlot { id: cardSlot0; slotIndex: 0 }
    DripCardSlot { id: cardSlot1; slotIndex: 1 }
    DripCardSlot { id: cardSlot2; slotIndex: 2 }

    // ========================================================
    // OVERFLOW DROP PILL (counts queued cards; hover peeks titles)
    // ========================================================
    Item {
        id: overflowSlot
        readonly property var og: dripRoot._ovGeom
        x: og.x
        y: og.y
        width: Math.max(0, og.w)
        height: Math.max(0, og.h)
        visible: og.active && og.w > 10 && og.h > 10
        opacity: og.textOpacity
        clip: true

        HoverHandler {
            blocking: false
            onHoveredChanged: dripRoot.setOverflowHovered(hovered)
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: dripRoot.historyRequested()
        }

        Text {
            anchors.centerIn: parent
            visible: !overflowSlot.og.peeking
            text: "+" + overflowSlot.og.count
            color: Theme.text
            font.family: Theme.fontFamilyBody
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            textFormat: Text.PlainText
            renderType: Text.NativeRendering
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            visible: overflowSlot.og.peeking
            horizontalAlignment: Text.AlignHCenter
            text: overflowSlot.og.peekText
            color: Theme.subtext
            font.family: Theme.fontFamilyBody
            font.pixelSize: 11
            font.weight: Font.Medium
            textFormat: Text.PlainText
            renderType: Text.NativeRendering
            elide: Text.ElideRight
        }
    }
}
