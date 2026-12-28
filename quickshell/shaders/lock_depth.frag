#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 clockRect;
    vec4 scene;
    vec2 pixels;
} u;
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D photo;
void main() {
    vec2 v = qt_TexCoord0;
    vec2 size = u.scene.xy;
    vec2 fit = size / max(u.pixels, vec2(1.0));
    vec2 uv = (u.clockRect.xy + v * u.clockRect.zw - 0.5 * size)
        / max(u.pixels * max(fit.x, fit.y) * u.scene.z, vec2(1.0)) + 0.5;
    // A shallow luminance mask keeps the numerals readable even on dark scenes.
    vec3 sampleColor = texture(photo, uv).rgb;
    float luma = dot(sampleColor, vec3(0.2126, 0.7152, 0.0722));
    float edge = 0.64 + smoothstep(0.05, 0.85, luma) * 0.18;
    float mask = smoothstep(edge, edge + 0.10, v.y);
    fragColor = texture(source, v) * u.qt_Opacity * (1.0 - 0.76 * u.scene.w * mask);
}
