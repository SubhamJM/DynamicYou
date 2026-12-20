.pragma library

// Canonical 7-family, 45-shader Skwd transition catalog (mirrors matushell / wall-proto).
var families = [
    {
        key: "random",
        label: "Random",
        icon: "shuffle",
        description: "A different transition every time.",
        shaders: [
            { id: "random", label: "Random" }
        ]
    },
    {
        key: "fade",
        label: "Fade",
        icon: "opacity",
        description: "Dissolves and blends, no geometry.",
        shaders: [
            { id: "fade", label: "Fade" },
            { id: "crossfade", label: "Crossfade" },
            { id: "colour-distance", label: "Colour Distance" },
            { id: "fadecolor", label: "Fadecolor" },
            { id: "perlin", label: "Perlin" },
            { id: "pixelfade-wave", label: "Pixelfade Wave" },
            { id: "soft-warp-fade", label: "Soft Warp Fade" }
        ]
    },
    {
        key: "wipe",
        label: "Wipe",
        icon: "swipe",
        description: "A shape or edge sweeps across the screen.",
        shaders: [
            { id: "circle-crop", label: "Circle Crop" },
            { id: "crosshatch", label: "Crosshatch" },
            { id: "directional", label: "Directional" },
            { id: "directional-scaled", label: "Directional Scaled" },
            { id: "directional-wipe", label: "Directional Wipe" },
            { id: "iris", label: "Iris" },
            { id: "polka-dots-curtain", label: "Polka Dots Curtain" },
            { id: "puzzle-right", label: "Puzzle Right" },
            { id: "randomsquares", label: "Randomsquares" }
        ]
    },
    {
        key: "warp",
        label: "Warp",
        icon: "all_inclusive",
        description: "The image bends, stretches or ripples.",
        shaders: [
            { id: "crosswarp", label: "Crosswarp" },
            { id: "heat-melt", label: "Heat Melt" },
            { id: "morph", label: "Morph" },
            { id: "zoom-blur-pull", label: "Zoom Blur Pull" }
        ]
    },
    {
        key: "break",
        label: "Break up",
        icon: "grid_view",
        description: "The image shatters, pixelates or smears.",
        shaders: [
            { id: "chromatic-bloom", label: "Chromatic Bloom" },
            { id: "glitch", label: "Glitch" },
            { id: "glitch-displace", label: "Glitch Displace" },
            { id: "ink-splash", label: "Ink Splash" },
            { id: "inkwell-drop", label: "Inkwell Drop" },
            { id: "mosaic-tumble", label: "Mosaic Tumble" },
            { id: "parametric-glitch", label: "Parametric Glitch" },
            { id: "pixelate", label: "Pixelate" },
            { id: "plasma-flow", label: "Plasma Flow" },
            { id: "smoke", label: "Smoke" },
            { id: "voronoi-shatter", label: "Voronoi Shatter" }
        ]
    },
    {
        key: "sand",
        label: "Sand",
        icon: "grain",
        description: "Every pixel becomes a grain and flies into a shape.",
        shaders: [
            { id: "sand-bloom", label: "Sand Bloom" },
            { id: "sand-donut", label: "Sand Donut" },
            { id: "sand-galaxy", label: "Sand Galaxy" },
            { id: "sand-globe", label: "Sand Globe" },
            { id: "sand-helix", label: "Sand Helix" },
            { id: "sand-maelstrom", label: "Sand Maelstrom" },
            { id: "sand-mobius", label: "Sand Mobius" },
            { id: "sand-murmuration", label: "Sand Murmuration" },
            { id: "sand-tornado", label: "Sand Tornado" }
        ]
    },
    {
        key: "studio",
        label: "Studio",
        icon: "movie",
        description: "Cut, folded and staged transitions.",
        shaders: [
            { id: "crop-relay", label: "Crop Relay", duration_ms: 3000 },
            { id: "paper-heart", label: "Paper Heart", duration_ms: 3900 },
            { id: "photo-cutout", label: "Photo Cutout", duration_ms: 3400 },
            { id: "slat-turn", label: "Slat Turn", duration_ms: 3400 },
            { id: "sunlit-arcade", label: "Sunlit Arcade", duration_ms: 3100 }
        ]
    }
];

var legacyAliases = {
    simple: "crossfade",
    left: "directional",
    right: "slat-turn",
    top: "crop-relay",
    bottom: "inkwell-drop",
    wipe: "directional-wipe",
    wave: "pixelfade-wave",
    outer: "circle-crop"
};

function resolveShader(name) {
    var raw = String(name || "").trim().toLowerCase();
    if (!raw) return "crossfade";
    if (legacyAliases[raw]) return legacyAliases[raw];
    return raw;
}

function familyIcon(key) {
    switch (key) {
    case "random": return "shuffle";
    case "fade":   return "opacity";
    case "wipe":   return "swipe";
    case "warp":   return "all_inclusive";
    case "break":  return "grid_view";
    case "sand":   return "grain";
    case "studio": return "movie";
    default:       return "animation";
    }
}

function familyFor(shaderId, catalog) {
    var list = (catalog && catalog.length > 0) ? catalog : families;
    var s = resolveShader(shaderId);
    for (var i = 0; i < list.length; i++) {
        var fam = list[i];
        if (!fam) continue;
        if (fam.key === s) return fam.key;
        var shaders = fam.shaders || [];
        for (var j = 0; j < shaders.length; j++) {
            if (shaders[j].id === s) return fam.key;
        }
    }
    if (s.indexOf("sand-") === 0) return "sand";
    return list.length > 0 ? list[0].key : "random";
}

function familyItem(familyKey, catalog) {
    var list = (catalog && catalog.length > 0) ? catalog : families;
    for (var i = 0; i < list.length; i++) {
        if (list[i] && list[i].key === familyKey) return list[i];
    }
    return null;
}

function shaderLabel(shaderId, catalog) {
    var list = (catalog && catalog.length > 0) ? catalog : families;
    var s = resolveShader(shaderId);
    for (var i = 0; i < list.length; i++) {
        var shaders = (list[i] && list[i].shaders) ? list[i].shaders : [];
        for (var j = 0; j < shaders.length; j++) {
            if (shaders[j].id === s) return shaders[j].label || s;
        }
    }
    return s.split("-").map(function (p) { return p ? p.charAt(0).toUpperCase() + p.slice(1) : ""; }).join(" ");
}

function shaderDurationMs(shaderId, catalog) {
    var list = (catalog && catalog.length > 0) ? catalog : families;
    var s = resolveShader(shaderId);
    for (var i = 0; i < list.length; i++) {
        var shaders = (list[i] && list[i].shaders) ? list[i].shaders : [];
        for (var j = 0; j < shaders.length; j++) {
            if (shaders[j].id === s && shaders[j].duration_ms > 0) return shaders[j].duration_ms;
        }
    }
    return 0;
}
