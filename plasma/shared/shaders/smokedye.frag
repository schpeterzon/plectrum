#version 440
// Smoke, second step: the smoke of the last frame, carried along by the air, thinned out, and what the pointer adds.
// Red is how dense it is, green how much of that is fresh.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float dt;
    float wide;
    float amount;
    float keep;
    float thin;
    float cool;
    float old;
    float soft;
    float swell;
    float gone;     // how far the pointer had come by then
    vec2 size;
    vec2 grid;
    mat4 path;      // where the pointer went since the last frame: eight points
};
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D flow;

// Catmull-Rom from nine smooth samples: plain sampling would blur the smoke a little in every frame. How much it
// does blur is set by `soft`.
vec2 smokeAt(vec2 uv)
{
    vec2 p = uv * grid, c = floor(p - 0.5) + 0.5, f = p - c;
    vec2 a = f * (-0.5 + f * (1.0 - 0.5 * f)), b = 1.0 + f * f * (-2.5 + 1.5 * f);
    vec2 g = f * (0.5 + f * (2.0 - 1.5 * f)), d = f * f * (-0.5 + 0.5 * f);
    vec2 m = b + g, x0 = (c - 1.0) / grid, x1 = (c + g / m) / grid, x2 = (c + 2.0) / grid;
    vec2 n = texture(source, vec2(x1.x, x0.y)).rg, w = texture(source, vec2(x0.x, x1.y)).rg, o = texture(source, x1).rg;
    vec2 e = texture(source, vec2(x2.x, x1.y)).rg, z = texture(source, vec2(x1.x, x2.y)).rg;
    vec2 s = n * m.x * a.y + w * a.x * m.y + o * m.x * m.y + e * d.x * m.y + z * m.x * d.y
           + texture(source, x0).rg * a.x * a.y + texture(source, vec2(x2.x, x0.y)).rg * d.x * a.y
           + texture(source, vec2(x0.x, x2.y)).rg * a.x * d.y + texture(source, x2).rg * d.x * d.y;
    return max(mix(s, (n + w + e + z) * 0.25, soft), 0.0);
}

float hash(vec3 p)
{
    p = fract(p * vec3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yxz + 33.33);
    return fract((p.x + p.y) * p.z);
}
float grain(vec3 x)
{
    vec3 p = floor(x), f = x - p;
    f = f * f * (3.0 - 2.0 * f);
    vec4 a = mix(vec4(hash(p), hash(p + vec3(1, 0, 0)), hash(p + vec3(0, 1, 0)), hash(p + vec3(1, 1, 0))),
                 vec4(hash(p + vec3(0, 0, 1)), hash(p + vec3(1, 0, 1)), hash(p + vec3(0, 1, 1)), hash(p + vec3(1, 1, 1))), f.z);
    return mix(mix(a.x, a.y, f.x), mix(a.z, a.w, f.x), f.y);
}

float rise(float x)     // erf
{
    float a = abs(x), t = 1.0 + a * (0.278393 + a * (0.230389 + a * (0.000972 + a * 0.078108)));
    t *= t; t *= t;
    return sign(x) * (1.0 - 1.0 / t);
}

// What a soft round brush leaves that goes evenly from a to b, so that strokes join without beads. In strands that run
// along the way: the air pulls them out into threads. `far` is the way up to a.
float stroke(vec2 p, vec2 a, vec2 b, inout float far)
{
    vec2 d = b - a, r = p - a;
    float l = length(d);
    if (l < 0.01) return 0.0;
    d /= l; far += l;
    float s = dot(r, d), n = dot(r, vec2(-d.y, d.x)), k = 0.7071 / wide;
    float much = exp(-n * n * k * k) * 0.5 * (rise((l - s) * k) + rise(s * k));
    if (much < 0.002) return 0.0;
    vec2 q = vec2(n, far - l + clamp(s, 0.0, l)) / wide;
    return much * (0.25 + 1.0 * grain(vec3(q.x * 1.3, q.y * 0.16, 3.0)) + 0.6 * grain(vec3(q.x * 3.2 + 31.0, q.y * 0.30, 9.0)));
}

void main()
{
    vec2 p = qt_TexCoord0 * size;
    vec2 v = texture(flow, qt_TexCoord0).xy;
    v = texture(flow, qt_TexCoord0 - v * 0.5 * dt / size).xy;
    vec2 e = 3.0 / grid;    // dense smoke pushes itself apart: it billows instead of only getting thinner
    v -= swell * vec2(texture(source, qt_TexCoord0 + vec2(e.x, 0.0)).r - texture(source, qt_TexCoord0 - vec2(e.x, 0.0)).r,
                      texture(source, qt_TexCoord0 + vec2(0.0, e.y)).r - texture(source, qt_TexCoord0 - vec2(0.0, e.y)).r) * old;
    vec2 uv = qt_TexCoord0 - v * dt / size;
    vec2 s = vec2(0.0);
    if (old > 0.5 && uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) {
        s = smokeAt(uv);
        float left = 0.0;       // unevenly, so that old smoke comes apart in wisps
        if (s.r > 0.001) left = max(0.0, s.r * keep - thin * 2.4 * grain(vec3(p / wide * 0.45, time * 0.8)));
        s = vec2(left, min(left, s.g * cool * left / max(s.r, 1e-4)));
    }
    if (amount > 0.0) {
        float a = 0.0, far = gone;
        for (int i = 0; i < 3; ++i) { a += stroke(p, path[i].xy, path[i].zw, far); a += stroke(p, path[i].zw, path[i + 1].xy, far); }
        a += stroke(p, path[3].xy, path[3].zw, far);
        s += a * amount;
    }
    fragColor = vec4(s, 0.0, 1.0);
}
