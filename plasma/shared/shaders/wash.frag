#version 440
// The old picture with a round hole that grows: what is under it, the new look, shows inside. A bright line runs along the edge.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    vec2 size;          // of the item, in pixels
    vec2 at;            // the middle of the hole
    vec4 tint;
    float shine;        // how bright the edge is
    float line;         // how thick
};
layout(binding = 1) uniform sampler2D old;
void main()
{
    float d = length(qt_TexCoord0 * size - at) - radius;
    vec4 c = texture(old, qt_TexCoord0) * clamp(d + 0.5, 0.0, 1.0);
    float ring = clamp(line * 0.5 - abs(d) + 0.5, 0.0, 1.0) * shine;
    float glow = (d < 0.0 ? exp(d / (line * 9.0)) * 0.45 : exp(-d / (line * 2.0)) * 0.3) * shine;
    c = c * (1.0 - glow) + vec4(tint.rgb, 1.0) * glow;
    fragColor = (c * (1.0 - ring) + vec4(ring)) * qt_Opacity;
}
