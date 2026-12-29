#version 440
// Smoke, first step: how the air moves. The pointer leaves whirls behind it (up to 32: place, strength, 1 / size²),
// the sum of which is the wake of a real moving thing; on top of that a slow draught that turns by itself.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float rise;
    float draught;
    float unit;
    vec2 size;
    mat4 w0; mat4 w1; mat4 w2; mat4 w3; mat4 w4; mat4 w5; mat4 w6; mat4 w7;
};

vec2 whirl(mat4 w, vec2 p)
{
    vec2 v = vec2(0.0);
    for (int i = 0; i < 4; ++i) {
        vec2 r = p - w[i].xy;
        float q = dot(r, r);
        v += vec2(-r.y, r.x) * w[i].z * (1.0 - exp(-q * w[i].w)) / max(q, 0.01);
    }
    return v;
}

float hash(vec3 p)
{
    p = fract(p * vec3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yxz + 33.33);
    return fract((p.x + p.y) * p.z) * 2.0 - 1.0;
}

// the slope of a smooth noise across x and y, turned a quarter: air that goes round without piling up
vec2 curl(vec3 x)
{
    vec3 p = floor(x), f = x - p;
    vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    vec2 d = 30.0 * f.xy * f.xy * (f.xy * (f.xy - 2.0) + 1.0);
    vec4 a = vec4(hash(p), hash(p + vec3(1, 0, 0)), hash(p + vec3(0, 1, 0)), hash(p + vec3(1, 1, 0)));
    vec4 b = vec4(hash(p + vec3(0, 0, 1)), hash(p + vec3(1, 0, 1)), hash(p + vec3(0, 1, 1)), hash(p + vec3(1, 1, 1)));
    a = mix(a, b, u.z);
    float k = a.x - a.y - a.z + a.w;
    vec2 g = d * vec2(a.y - a.x + k * u.y, a.z - a.x + k * u.x);
    return vec2(g.y, -g.x);
}

void main()
{
    vec2 p = qt_TexCoord0 * size;
    vec2 v = whirl(w0, p) + whirl(w1, p) + whirl(w2, p) + whirl(w3, p) + whirl(w4, p) + whirl(w5, p) + whirl(w6, p) + whirl(w7, p);
    vec2 q = p / unit;
    v += (curl(vec3(q / 130.0, time * 0.3)) + 0.7 * curl(vec3(q / 57.0 + 17.0, time * 0.5)) + 0.6 * curl(vec3(q / 24.0 + 41.0, time * 0.9))) * draught;
    fragColor = vec4(v + vec2(0.0, -rise), 0.0, 1.0);
}
