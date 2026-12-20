#version 440
// wedge_slice.frag — Analytic anti-aliased radial fan wedge shader for RadialFanWallpaperPicker.
// Renders one wallpaper slice radiating from a right-edge hub pivot with crisp 1px AA edges,
// hairline separators, subtle outer dimming, and aspect-preserving cover UV mapping.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // xy: overlay size in logical px; zw: hub pivot (x, y) in logical px
    vec4 geom;
    // x: centerAngle (rad, 0 = straight left); y: halfSpan (rad); z: innerRadius (px); w: spread (0..1 open anim)
    vec4 wedge;
    // x: image aspect (w/h); y: dimFactor (0..1 brightness); z: edgeAlpha (0..1); w: tiltFactor (0..1)
    vec4 style;
    // x: activeMix (0..1, 1 for hero wedge); y: hovered (0..1); z: emptySlot (1 if no image); w: hiResMix (0..1)
    vec4 state;
    // rgb: accent color for active wedge rim highlight
    vec4 accent;
} u;

layout(binding = 1) uniform sampler2D sourceTex;
layout(binding = 2) uniform sampler2D hiResTex;

void main() {
    vec2 res = max(u.geom.xy, vec2(1.0));
    vec2 p = qt_TexCoord0 * res;
    vec2 d = p - u.geom.zw;
    float r = length(d);

    // Angle measured from straight-left (-x axis) so left semicircle has no branch cut.
    float ang = atan(d.y, -d.x);
    float rel = ang - u.wedge.x;

    // Perpendicular pixel distance from nearest radial ray (uniform AA width along entire radius).
    float halfSpan = max(0.001, u.wedge.y * u.wedge.w);
    float radialDist = (abs(rel) - halfSpan) * max(r, 1.0);

    // Inner hub cutout distance (positive = outside hub).
    float innerDist = r - u.wedge.z;

    // Combined SDF mask (negative = inside wedge).
    float outerMask = 1.0 - smoothstep(-0.75, 0.75, radialDist);
    float innerMask = smoothstep(-0.75, 0.75, innerDist);
    float mask = outerMask * innerMask;

    if (mask <= 0.001) {
        fragColor = vec4(0.0);
        return;
    }

    // Aspect-preserving cover mapping centered smoothly on the visible wedge mid-ray for outer slices,
    // locking seamlessly to screen center for the upright hero wedge.
    float imgAspect = max(0.1, u.style.x);
    float scrAspect = res.x / res.y;

    vec2 heroCenter = vec2(res.x * 0.44, res.y * 0.5);
    vec2 rayDir = vec2(-cos(u.wedge.x), sin(u.wedge.x));
    float maxYDist = res.y * 0.36;
    float rayLen = min(res.x * 0.38, maxYDist / max(0.28, abs(rayDir.y)));
    vec2 midRay = u.geom.zw + rayDir * rayLen;
    midRay = clamp(midRay, vec2(res.x * 0.36, res.y * 0.16), vec2(res.x * 0.88, res.y * 0.84));
    vec2 center = mix(midRay, heroCenter, smoothstep(0.0, 1.0, u.state.x));
    vec2 q = p - center;

    // Subtle organic fan-blade tilt on outer wedges; center wedge stays completely upright.
    float tilt = u.wedge.x * u.style.w * (1.0 - u.state.x * 0.92);
    float ct = cos(-tilt);
    float st = sin(-tilt);
    float zoom = mix(1.12, 1.0, u.state.x) + abs(sin(tilt)) * 0.22;
    vec2 qr = vec2(q.x * ct - q.y * st, q.x * st + q.y * ct) / zoom;

    vec2 uv = qr / res + vec2(0.5);

    if (imgAspect > scrAspect) {
        float scaleX = scrAspect / imgAspect;
        uv.x = (uv.x - 0.5) * scaleX + 0.5;
    } else {
        float scaleY = imgAspect / scrAspect;
        uv.y = (uv.y - 0.5) * scaleY + 0.5;
    }

    vec2 clampedUv = clamp(uv, vec2(0.0), vec2(1.0));
    vec3 col;
    if (u.state.z > 0.5) {
        col = mix(vec3(0.07, 0.075, 0.095), vec3(0.11, 0.12, 0.15), clampedUv.y);
    } else {
        col = texture(sourceTex, clampedUv).rgb;
        if (u.state.w > 0.001) {
            vec3 hiCol = texture(hiResTex, clampedUv).rgb;
            col = mix(col, hiCol, clamp(u.state.w, 0.0, 1.0));
        }
    }

    // Soft dim & subtle vignette toward the hub for depth.
    float dim = clamp(u.style.y + u.state.y * 0.14, 0.0, 1.12);
    col *= dim;

    float hubShadow = mix(0.72, 1.0, smoothstep(u.wedge.z, u.wedge.z + 180.0, r));
    col *= mix(hubShadow, 1.0, u.state.x * 0.65);

    // Crisp hairline border along both radial rays for clean separation over bright or dark scenes.
    float edgeLine = 1.0 - smoothstep(0.0, mix(1.25, 2.0, u.state.x), abs(radialDist + 0.75));
    float innerRim = 1.0 - smoothstep(0.0, 1.8, abs(innerDist - 0.8));
    vec3 rimCol = mix(vec3(0.90, 0.93, 0.98), mix(vec3(1.0), u.accent.rgb, 0.22), u.state.x);
    float rimStr = max(edgeLine * u.style.z, innerRim * 0.42);
    col = mix(col, rimCol, clamp(rimStr + edgeLine * u.state.y * 0.35, 0.0, 0.88));

    float alpha = mask * u.qt_Opacity;
    fragColor = vec4(col * alpha, alpha);
}
