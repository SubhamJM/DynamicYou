.pragma library

Qt.include("WidgetCatalog.js");
Qt.include("WidgetGrid.js");

var desktopCardGap = cellGap;
var desktopCardEdgeInset = 24;

function clamp(v, mn, mx) { return Math.max(mn, Math.min(mx, v)); }

function snapPoint(x, y, cardW, cardH, canvasW, canvasH, topInset, step) {
    var minY = topInset || 0;
    var gridStep = step || cardGridStep;
    var snappedX = gridSnap(x, Math.max(0, canvasW - cardW), gridStep);
    var snappedY = Math.max(minY, gridSnap(y, Math.max(minY, canvasH - cardH), gridStep));
    return { x: snappedX, y: snappedY };
}

function clampRect(id, x, y, w, h, canvasW, canvasH, topInset) {
    var minY = topInset || 0;
    return {
        id: String(id),
        x: clamp(Number(x) || 0, 0, Math.max(0, canvasW - w)),
        y: clamp(Number(y) || 0, minY, Math.max(minY, canvasH - h)),
        width: w,
        height: h
    };
}

function overlapsAny(rect, occupied, gap) {
    for (var i = 0; i < occupied.length; i += 1) {
        if (gridOverlaps(rect, occupied[i], gap)) return true;
    }
    return false;
}

// A single magnetic line per axis. The existing grid is the fallback between matches.
function alignmentFor(rect, neighbors, canvasW, canvasH, topInset, gap, reach) {
    function axis(vertical) {
        var key = vertical ? "x" : "y";
        var cross = vertical ? "y" : "x";
        var size = vertical ? "width" : "height";
        var crossSize = vertical ? "height" : "width";
        var min = vertical ? 0 : topInset;
        var max = (vertical ? canvasW : canvasH) - rect[size];
        var crossMin = vertical ? topInset : 0;
        var crossMax = vertical ? canvasH : canvasW;
        var best = null;

        function consider(at, offset, other, kind, edge) {
            var value = at - offset;
            var distance = Math.abs(rect[key] - value);
            if (value < min || value > max || distance > reach || (best && distance >= best.distance))
                return;
            best = { value: value, at: at, distance: distance, other: other, kind: kind, edge: edge };
        }

        neighbors.forEach(function(other) {
            var end = other[key] + other[size];
            consider(other[key], 0, other, "edge", "start");
            consider(end, rect[size], other, "edge", "end");
            consider(other[key] + other[size] / 2, rect[size] / 2, other, "center", "center");
            consider(other[key], rect[size], other, "edge", "before");
            consider(end, 0, other, "edge", "after");
            if (rect[cross] < other[cross] + other[crossSize] + reach
                    && rect[cross] + rect[crossSize] > other[cross] - reach) {
                consider(end + gap, 0, other, "gap", "after");
                consider(other[key] - gap, rect[size], other, "gap", "before");
            }
        });

        consider(min, 0, null, "screen", "start");
        consider(max + rect[size], rect[size], null, "screen", "end");
        consider((vertical ? canvasW : canvasH) / 2, rect[size] / 2, null, "screen", "center");

        return best;
    }

    return { x: axis(true), y: axis(false) };
}

function guideFor(match, target, placed, vertical, canvasW, canvasH, topInset, overhang) {
    if (!match)
        return null;
    var cross = vertical ? "y" : "x";
    var size = vertical ? "height" : "width";
    var min = vertical ? topInset : 0;
    var max = vertical ? canvasH : canvasW;
    var other = match.other && placed.find(function(rect) { return rect.id === match.other.id; });
    var axis = vertical ? "x" : "y";
    if (match.other && (!other || Math.abs(other[axis] - match.other[axis]) > 0.01))
        return null;
    return {
        key: [other ? other.id : "screen", match.kind, match.edge].join(":"),
        at: match.at,
        from: other ? Math.max(min, Math.min(target[cross], other[cross]) - overhang) : min,
        to: other ? Math.min(max, Math.max(target[cross] + target[size], other[cross] + other[size]) + overhang) : max
    };
}

function planDesktopDrop(cards, draggedId, draggedRect, canvasW, canvasH, snapEnabled, topInset, gap, step) {
    var minY = topInset || 0;
    var availH = Math.max(1, canvasH - minY);
    var cardGap = gap !== undefined ? gap : desktopCardGap;
    var gridStep = step || cardGridStep;
    var others = (Array.isArray(cards) ? cards : []).filter(function(c) { return c.id !== String(draggedId); });
    var placedDragged = clampRect(draggedId, draggedRect.x, draggedRect.y, draggedRect.width, draggedRect.height, canvasW, canvasH, minY);
    var matches = { x: null, y: null };
    if (snapEnabled) {
        matches = alignmentFor(placedDragged, others, canvasW, canvasH, minY, cardGap, gridStep * 1.25);
        var grid = snapPoint(placedDragged.x, placedDragged.y, placedDragged.width, placedDragged.height, canvasW, canvasH, minY, gridStep);
        placedDragged.x = matches.x ? matches.x.value : grid.x;
        placedDragged.y = matches.y ? matches.y.value : grid.y;
    }
    var occupied = [placedDragged];
    var displaced = [];
    others.forEach(function(c) {
        var r = clampRect(c.id, c.x, c.y, c.width, c.height, canvasW, canvasH, minY);
        if (gridOverlaps(r, placedDragged, cardGap)) {
            displaced.push(r);
        } else {
            occupied.push(r);
        }
    });
    displaced.forEach(function(c) {
        var shifted = { id: c.id, x: c.x, y: c.y - minY, width: c.width, height: c.height };
        var occRelative = occupied.map(function(o) {
            return { id: o.id, x: o.x, y: o.y - minY, width: o.width, height: o.height };
        });
        var found = gridNearestFree(shifted, occRelative, canvasW, availH, cardGap, gridStep);
        if (found) {
            found.y += minY;
            occupied.push(found);
        } else {
            occupied.push(c);
        }
    });
    return {
        rects: occupied,
        guides: [
            guideFor(matches.x, placedDragged, occupied, true, canvasW, canvasH, minY, gridStep * 2),
            guideFor(matches.y, placedDragged, occupied, false, canvasW, canvasH, minY, gridStep * 2)
        ]
    };
}
