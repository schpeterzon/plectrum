#version 440
// The light on a row of the list under the pointer: it brightens, and a band of light sweeps across once.
// Drawn on top of the row's picture (src); only its opaque parts light up. shinebox.frag is the same for a plain row.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float glow;         // 0..1, how lit the row is
    float sweep;        // 0..1, where the band is on its way across
    float w;            // size in pixels, for the rounded corners and the band's lean
    float h;
};
layout(binding = 1) uniform sampler2D src;
void main()
{
    vec2 uv = qt_TexCoord0;
    float a = texture(src, uv).a;
    float x = uv.x * w + (0.5 - uv.y) * h * 0.45;                 // leans like the rows
    float c = mix(-0.25 * h, w * 0.95 + 0.6 * h, sweep);
    float band = exp(-pow((x - c) / (0.42 * h), 2.0)) * sin(3.14159 * clamp(sweep, 0.0, 1.0));
    float edge = exp(-uv.x * w / (0.5 * h));                    // the left edge glows a little brighter
    float light = glow * (0.10 + 0.16 * edge) + band * 0.48;
    fragColor = vec4(vec3(light), 0.0) * a * qt_Opacity;        // added to what is under it
}
