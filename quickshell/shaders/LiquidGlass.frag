#version 440
// LiquidGlass: what is behind a surface seen through a lens (LiquidGlass.qml), in one pass and with no offscreen texture.
// The picture (`behind`, small and mipmapped, so a blur of any size is a dozen taps) bends at the rim the way Rin's liquid
// does: the same snell-like profile, dispersion and dome. It never draws past the surface's own rounded box.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // xy: the surface's size; z: one device pixel, in item units; w: the bevel, how far in from the rim the lens reaches.
    vec4 box;
    // Corner radii: upper left, upper right, lower right, lower left.
    vec4 radii;
    // x: depth, how far the rim can throw its picture; y: 1 - 1 / refractive index; z: dispersion; w: the dome.
    vec4 lens;
    // The glass's own colour, not premultiplied; a: how much of it covers what is behind.
    vec4 tone;
    // The hairline on the rim, not premultiplied.
    vec4 rim;
    // The surface on the screen: xy its place, zw the screen's size.
    vec4 place;
    // x: 1 once `behind` is there; y: the blur's sigma in item units; zw: the picture's size in pixels.
    vec4 back;
    // x: how much the tint thickens where it and what is behind clash; y: 1 when the glass carries text; z: 1 on a light
    // scheme; w: saturation adjustment.
    vec4 read;
    // x: edge treatment; y: stationary texture. Zero preserves the stock finish.
    vec4 finish;
} u;
layout(binding = 1) uniform sampler2D behind;

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

float plate(vec2 d, vec2 half_, vec4 r) {
    float k = d.x < 0.0 ? (d.y < 0.0 ? r.x : r.w) : (d.y < 0.0 ? r.y : r.z);
    k = min(k, min(half_.x, half_.y));
    vec2 q = abs(d) - half_ + k;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - k;
}

// The picture as the screen shows it, cropped to fill; past its edge it mirrors, so a rim on the screen's edge still bends.
vec2 sceneUv(vec2 p) {
    vec2 screen = max(u.place.zw, vec2(1.0));
    vec2 fit = max(u.back.zw, vec2(1.0));
    vec2 cover = fit * max(screen.x / fit.x, screen.y / fit.y);
    vec2 at = (u.place.xy + p - 0.5 * screen) / cover + 0.5;
    return 1.0 - abs(1.0 - mod(at, 2.0));
}

float ign(vec2 p) {
    return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

void main() {
    vec2 size = max(u.box.xy, vec2(1.0));
    vec2 half_ = 0.5 * size;
    vec2 at = qt_TexCoord0 * size;
    vec2 p = at - half_;
    float px = max(u.box.z, 1e-3);
    // The attached island has no upper edge. Its concave shoulders
    // meet the screen horizontally and the body vertically.
    float shoulder = u.finish.z;
    float edge;
    if (shoulder > 0.0) {
        float body = max(half_.x - shoulder, 0.0);
        float r = min(u.radii.w, min(body, half_.y));
        float neck = min(shoulder, size.y - r);
        float x = abs(p.x) - body;
        if (at.y < neck) {
            edge = neck - length(vec2(min(x - neck, 0.0), at.y - neck));
        } else {
            vec2 q = vec2(x, at.y - size.y) + r;
            edge = min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
        }
    } else {
        edge = plate(p, half_, u.radii);
    }
    float cover = clamp(0.5 - edge / px, 0.0, 1.0);
    if (cover <= 0.0) {
        fragColor = vec4(0.0);
        return;
    }
    vec4 glass = vec4(u.tone.rgb, 1.0) * u.tone.a;
    if (u.back.x > 0.5) {
        float bevel = max(min(u.box.w, min(half_.x, half_.y)), 1e-3);
        float thick = u.lens.x * bevel / max(u.box.w, 1e-3);
        float t = max(-edge, 0.0) / bevel;
        float rise = 1.0 - clamp(t, 0.0, 1.0);
        float tangent = rise * inversesqrt(max(1.0 - rise * rise, 4e-6));
        float throw_ = min(tangent * u.lens.y, 1.0) * rise * rise * thick;
        vec2 inv = 1.0 / max(half_, vec2(1.0));
        vec2 q = p * inv;
        vec2 g = q * q * q * inv;
        vec2 bend = -p * u.lens.w + g / max(length(g), 1e-6) * throw_;

        float perTexel = max(u.back.z / max(u.place.z, 1.0), u.back.w / max(u.place.w, 1.0));
        float sigma = max(u.back.y, 0.0);
        float level = max(0.0, log2(max(1.2 * sigma * perTexel, 1.0)));
        // Where the rim packs many pixels of the picture into one it reads a smaller copy: else they break into streaks.
        float packed_ = (tangent * u.lens.y < 1.0 ? u.lens.y * (rise * rise * pow(max(1.0 - rise * rise, 4e-3), -1.5) + 2.0 * rise * tangent)
            : 2.0 * rise) * thick / bevel;
        level = max(level, clamp(log2(max(2.0 * packed_ * perTexel, 1.0)), 0.0, 5.0));
        float apart = u.lens.z / (1.0 + 0.5 * packed_);
        bool split = length(bend) * apart > 0.6 * px;
        vec3 sum = vec3(0.0);
        float weights = 0.0;
        const int TAPS = 13;
        int taps = sigma > 0.25 ? TAPS : 1;
        for (int i = 0; i < taps; ++i) {
            float f = float(i) / float(TAPS);
            float a = float(i) * 2.39996323;
            float w = exp(-2.2 * f);
            vec2 o = at + vec2(cos(a), sin(a)) * sqrt(f) * 2.1 * sigma;
            vec3 tap = textureLod(behind, sceneUv(o + bend), level).rgb;
            if (split) {
                tap.r = textureLod(behind, sceneUv(o + bend * (1.0 - apart)), level).r;
                tap.b = textureLod(behind, sceneUv(o + bend * (1.0 + apart)), level).b;
            }
            sum += tap * w;
            weights += w;
        }
        vec3 seen = sum / weights;
        seen = clamp(mix(vec3(dot(seen, LUMA)), seen, 1.0 + u.read.w), 0.0, 1.0);

        // Under text the picture keeps its hue and detail and gives up only the luminance its ink needs.
        if (u.read.y > 0.5) {
            float light = u.read.z;
            vec3 dark = mix(seen, 1.0 - seen, light);
            float luma = dot(dark, LUMA);
            float knee = mix(0.22, 0.16, light);
            float room = mix(0.24, 0.20, light);
            float held = luma <= knee ? luma : knee + room * (1.0 - exp((knee - luma) / room));
            // The rim carries no text: there the lens keeps its light.
            held = mix(held, luma, 0.45 * rise * rise);
            dark *= held / max(luma, 1e-4);
            seen = mix(dark, 1.0 - dark, light);
        }
        float clash = clamp(abs(dot(seen, LUMA) - dot(u.tone.rgb, LUMA)) * 2.0 - 0.35, 0.0, 1.0);
        float veil = min(u.tone.a * (1.0 + u.read.x * clash), max(u.tone.a, 0.76));
        glass = vec4(mix(seen, u.tone.rgb, veil) + (ign(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    // Static patterns are evaluated in surface space, without a noise texture or animation.
    if (u.finish.y > 0.5) {
        vec2 cell = floor(at / px);
        float fine = ign(cell) - 0.5;
        float grain = fine * 0.095;
        if (u.finish.y > 2.5) {
            grain = fine * 0.052 + 0.05 * ign(floor(cell / 3.0)) + 0.075 * smoothstep(0.42, 0.5, fine);
        } else if (u.finish.y > 1.5) {
            grain = fine * 0.038 + (ign(floor(cell / vec2(5.0, 1.0))) - 0.45) * 0.072;
        }
        glass = mix(glass, vec4(vec3(step(0.0, grain)), 1.0), abs(grain));
    }
    float hair = clamp(1.5 + edge / px, 0.0, 1.0);
    float line = hair * u.rim.a;
    vec3 ink = u.rim.rgb;
    if (u.finish.x > 3.5) {
        float high = smoothstep(0.12, 0.85, qt_TexCoord0.y);
        line = (0.28 * hair + 0.23 * exp(edge * 0.55)) * (1.0 - 0.52 * high);
        ink *= high;
    } else if (u.finish.x > 2.5) {
        line = 0.35 * hair + 0.23 * exp(edge * 0.3);
    } else if (u.finish.x > 1.5) {
        line = 0.38 * hair;
    } else if (u.finish.x > 0.5) {
        line = 0.0;
    }
    if (shoulder > 0.0)
        line *= smoothstep(0.0, 5.0, at.y);
    else if (u.radii.x == 0.0 && u.radii.y == 0.0 && at.y < -edge + px)
        line = 0.0;
    glass = mix(glass, vec4(ink, 1.0), line);
    fragColor = glass * cover * u.qt_Opacity;
}
