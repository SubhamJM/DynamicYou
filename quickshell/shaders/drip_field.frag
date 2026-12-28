#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float uAnchorRadius;
    float uAnchorBottom;
    float uHasShadow;
    vec2 uSize;
    vec2 _pad0;
    vec4 uFillColor;
    vec4 uBorderColor;
    vec4 uShadowColor;
    vec4 uAnchor;     // cx, cy, halfW, halfH
    vec4 uCard0;      // cx, cy, halfW, halfH
    vec4 uCard1;
    vec4 uCard2;
    vec4 uOverflow;   // cx, cy, halfW, halfH
    vec4 uSeed;       // cx, cy, radius, enabled(0/1)
    vec4 uRadii;      // r0, r1, r2, rOverflow
    vec4 uBlends;     // b0, b1, b2, bOverflow
    vec4 uNeck;       // source edge, drop center, thickness, arrival light
    vec4 uAccent;
    vec4 uSeedBlends; // leaveBlend, joinBlend, uBarAttached, _
};

float sdRoundedBox(vec2 p, vec2 b, float r) {
    float cr = min(r, min(b.x, b.y));
    vec2 q = abs(p) - b + cr;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - cr;
}

// Cubic polynomial smooth minimum (ported from jrnxf/drip Droplet.swift)
float smoothMin(float a, float b, float k) {
    if (k <= 0.001) return min(a, b);
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * h * k / 6.0;
}

float evalShape(vec2 p, vec4 box, float r) {
    if (box.z <= 0.5 || box.w <= 0.5) return 1e5;
    return sdRoundedBox(p - box.xy, box.zw, r);
}

void main() {
    vec2 p = qt_TexCoord0 * uSize;

    float dAnchor = evalShape(p, uAnchor, uAnchorRadius);
    float d0 = evalShape(p, uCard0, uRadii.x);
    float d1 = evalShape(p, uCard1, uRadii.y);
    float d2 = evalShape(p, uCard2, uRadii.z);
    float dOv = evalShape(p, uOverflow, uRadii.w);
    float dSeed = (uSeed.w > 0.5 && uSeed.z > 0.5) ? (length(p - uSeed.xy) - uSeed.z) : 1e5;

    // Smooth-union field: anchor + cards + overflow drop + falling seed drop
    float dRaw = dAnchor;
    if (uCard0.z > 0.5) dRaw = smoothMin(dRaw, d0, uBlends.x);
    if (uCard1.z > 0.5) dRaw = smoothMin(dRaw, d1, uBlends.y);
    if (uCard2.z > 0.5) dRaw = smoothMin(dRaw, d2, uBlends.z);
    if (uOverflow.z > 0.5) dRaw = smoothMin(dRaw, dOv, uBlends.w);
    if (uSeed.w > 0.5 && uSeed.z > 0.5) {
        float sb = max(uSeedBlends.x, uSeedBlends.y);
        dRaw = smoothMin(dRaw, dSeed, sb);
    }

    // A tapered liquid bridge extends past the point at which the two
    // distance fields separate. Narrow the waist before the tips release.
    if (uNeck.z > 0.001 && uNeck.y > uNeck.x) {
        float dy = uNeck.y - uNeck.x;
        float t = clamp((p.y - uNeck.x) / dy, 0.0, 1.0);
        float waist = 2.0 * t - 1.0;
        float radius = (6.0 + 6.0 * waist * waist) * uNeck.z;
        vec2 delta = vec2(p.x - uSize.x * 0.5, p.y - uNeck.x - t * dy);
        dRaw = smoothMin(dRaw, length(delta) - radius, 9.0 * uNeck.z);
    }

    // Floating bar guard: prevent any drop or smoothMin fillet from EVER bulging above
    // the horizontal midline / top edge of the floating bar pill.
    float barAttached = uSeedBlends.z;
    float meltMask = (barAttached > 0.5) ? 1.0 : smoothstep(uAnchor.y + 1.0, uAnchor.y + 10.0, p.y);
    float dField = mix(dAnchor, dRaw, meltMask);

    // Strictly hide any raw drop pixels above the floating bar's midline as well
    float belowBar = smoothstep(uAnchorBottom - 1.5, uAnchorBottom + 3.5, p.y);
    float outsideAnchor = smoothstep(-0.5, 1.5, dAnchor);
    float aa = max(fwidth(dField), 0.65);
    // The live island already paints its glass. Only draw the extra
    // area the drop adds to the silhouette, including the liquid neck.
    float fieldCoverage = 1.0 - smoothstep(-aa, aa, dField);
    float anchorCoverage = 1.0 - smoothstep(-aa, aa, dAnchor);
    float fillMask = max(0.0, fieldCoverage - anchorCoverage);
    float rim = smoothstep(-1.3, -0.2, dField) * outsideAnchor * belowBar;

    // Qt supplies premultiplied shader colors. Composite the rim once.
    vec4 surface = uFillColor * (1.0 - uBorderColor.a * rim) + uBorderColor * rim;
    // Catch a little of the theme tint along the meniscus only while
    // stretching. Keep the glass premultiplied and the settled card neutral.
    float shine = uNeck.w * (1.0 - smoothstep(0.0, 2.6, abs(dField + 1.0)));
    shine *= 1.0 - smoothstep(0.0, 50.0, abs(p.x - uSize.x * 0.5));
    shine *= 1.0 - smoothstep(0.0, 42.0, abs(p.y - uNeck.y));
    surface.rgb = mix(surface.rgb, uAccent.rgb * surface.a, 0.54 * shine);
    float srcA = fillMask * surface.a;
    vec3 srcRgb = fillMask * surface.rgb;

    if (uHasShadow > 0.5 && srcA < 0.999) {
        vec2 sp = p - vec2(0.0, 3.0);
        float sdMin = min(
            min(evalShape(sp, uCard0, uRadii.x), evalShape(sp, uCard1, uRadii.y)),
            min(evalShape(sp, uCard2, uRadii.z), evalShape(sp, uOverflow, uRadii.w))
        );
        if (uSeed.w > 0.5 && uSeed.z > 0.5) {
            sdMin = min(sdMin, length(sp - uSeed.xy) - uSeed.z);
        }
        float shA = (1.0 - smoothstep(-2.0, 14.0, sdMin)) * uShadowColor.a * belowBar;
        vec3 shRgb = uShadowColor.rgb * shA;
        vec3 outRgb = srcRgb + shRgb * (1.0 - srcA);
        float outA = srcA + shA * (1.0 - srcA);
        fragColor = vec4(outRgb, outA) * qt_Opacity;
        return;
    }

    fragColor = vec4(srcRgb, srcA) * qt_Opacity;
}
