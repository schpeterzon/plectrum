#version 440
layout(location = 0) in vec2 at;
layout(location = 1) in vec3 info;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float reach;
    float strength;
    float spin;
    float cap;
    float line;
    float count;
    float mirror;
    vec2 centre;
    vec4 c0; vec4 c1; vec4 c2; vec4 c3;
    mat4 a0; mat4 a1; mat4 a2; mat4 a3; mat4 a4; mat4 a5; mat4 a6; mat4 a7; mat4 a8; mat4 a9; mat4 a10; mat4 a11; mat4 a12;
    mat4 k0; mat4 k1; mat4 k2; mat4 k3; mat4 k4; mat4 k5; mat4 k6; mat4 k7; mat4 k8; mat4 k9; mat4 k10; mat4 k11; mat4 k12;
};

vec3 palette(float h)
{
    float t = fract(h) * 4.0, f = smoothstep(0.0, 1.0, fract(t));
    int k = int(floor(t));
    vec3 a = k == 0 ? c0.rgb : k == 1 ? c1.rgb : k == 2 ? c2.rgb : c3.rgb;
    vec3 b = k == 0 ? c1.rgb : k == 1 ? c2.rgb : k == 2 ? c3.rgb : c0.rgb;
    return mix(a, b, f);
}

void main()
{
    float x = fract(at.x) * 2.0;            // 0..1 across a bar, 1..2 in the gap after it
    if (x > 1.0)
        discard;
    float soft = clamp(min(x, 1.0 - x) * radius * 0.0311 + 0.35, 0.0, 1.0);
    float d = at.y, len = info.x, top = info.y;
    bool body = d <= len, lid = d >= top && d <= top + cap;
    if (!body && !lid)
        discard;
    vec3 tone = palette(info.z);
    float loud = clamp(len / max(reach, 1.0), 0.0, 1.0);
    // white at the root, the skin's colour towards the tip; louder bars are brighter
    vec3 c = body ? mix(vec3(1.0), tone, 0.35 + 0.55 * clamp(d / max(len, 1.0), 0.0, 1.0)) : mix(tone, vec3(1.0), 0.55);
    float a = body ? strength * (0.75 + 1.1 * loud) : strength * 1.1;
    fragColor = vec4(c, 1.0) * min(a, 1.0) * soft * qt_Opacity;
}
