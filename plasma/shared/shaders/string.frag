#version 440
layout(location = 0) in vec3 across;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float offset;
    float fillet;
    vec4 q0; vec4 q1;
    vec4 a0; vec4 a1;
    vec4 tint;
    vec2 centre;
    vec2 span;
    vec2 bend;
    float drop;
    float thick;
    float glow;
};

void main()
{
    float d = abs(across.x - across.y), h = thick * 0.5;
    float core = smoothstep(h + 0.8, h - 0.8, d);
    // a moving string smears into a lens shape
    float lens = h + across.z;
    float smear = smoothstep(lens + 1.0, lens * 0.35, abs(across.x)) * 0.30 * clamp(across.z / 9.0, 0.0, 1.0);
    float halo = exp(-max(d - h, 0.0) / 9.0) * glow * 0.5;
    float a = core + (1.0 - core) * min(smear + halo, 0.9);
    fragColor = vec4(tint.rgb, 1.0) * a * tint.a * qt_Opacity;
}
