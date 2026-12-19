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

    // Floating bar guard: prevent any drop or smoothMin fillet from EVER bulging above
    // the horizontal midline / top edge of the floating bar pill.
    float barAttached = uSeedBlends.z;
    float meltMask = (barAttached > 0.5) ? 1.0 : smoothstep(uAnchor.y + 1.0, uAnchor.y + 10.0, p.y);
    float dField = mix(dAnchor, dRaw, meltMask);

    // Strictly hide any raw drop pixels above the floating bar's midline as well
    float belowBar = smoothstep(uAnchorBottom - 1.5, uAnchorBottom + 3.5, p.y);
    float outsideAnchor = smoothstep(-0.5, 1.5, dAnchor);
    float aa = max(fwidth(dField), 0.65);
    float fillMask = smoothstep(aa, -aa, dField);

    // In floating mode, do not redraw the anchor pill above its midline (let the bar own it cleanly)
    float activeArea = (barAttached > 0.5) ? 1.0 : smoothstep(uAnchor.y - 1.0, uAnchor.y + 3.0, p.y);
    fillMask *= activeArea;

    // Whisper-soft 1px cool-white contrast rim strictly on dripping cards/necks below the bar
    float innerEdge = smoothstep(-1.4, -0.15, dField) * fillMask;
    float rimMask = innerEdge * outsideAnchor * belowBar * uBorderColor.a;

    vec3 straightRgb = mix(uFillColor.rgb, uBorderColor.rgb, rimMask);
    float srcA = fillMask * uFillColor.a;
    vec3 srcRgb = straightRgb * srcA;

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
