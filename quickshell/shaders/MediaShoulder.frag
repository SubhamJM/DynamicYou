#version 440
layout(location=0) in vec2 qt_TexCoord0;
layout(location=0) out vec4 fragColor;
layout(std140,binding=0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float rightSide;
} u;
layout(binding=1) uniform sampler2D strip;
void main() {
    vec2 uv = qt_TexCoord0;
    float outwards = mix(1.0-uv.x, uv.x, u.rightSide);
    float d = length(vec2(1.0-outwards, 1.0-uv.y))-1.0;
    float mask = clamp(0.5 + d/max(fwidth(d),0.001),0.0,1.0);
    fragColor = texture(strip, vec2(0.5,uv.y)) * mask * u.qt_Opacity;
}
