#version 440
// The light on a row of the list under the pointer: it brightens, and a band of light sweeps across once.
// Drawn on top of the row, as a rounded rectangle of this item's size. shine.frag does the same for a picture.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float glow;         // 0..1, how lit the row is
    float sweep;        // 0..1, where the band is on its way across
    float w;            // size in pixels, for the rounded corners and the band's lean
    float h;
    float radius;
};
void main()
{
    vec2 uv = qt_TexCoord0;
    vec2 p = (uv - 0.5) * vec2(w, h);
    vec2 q = abs(p) - (vec2(w, h) * 0.5 - radius);
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float a = clamp(0.5 - d, 0.0, 1.0);
    float x = uv.x * w + (0.5 - uv.y) * h * 0.45;                 // leans like the rows
    float c = mix(-0.25 * h, w * 0.95 + 0.6 * h, sweep);
    float band = exp(-pow((x - c) / (0.42 * h), 2.0)) * sin(3.14159 * clamp(sweep, 0.0, 1.0));
    float edge = exp(-uv.x * w / (0.5 * h));                    // the left edge glows a little brighter
    float light = glow * (0.10 + 0.16 * edge) + band * 0.48;
    fragColor = vec4(vec3(light), 0.0) * a * qt_Opacity;        // added to what is under it
}
