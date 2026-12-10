#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float unit;
    float pulse;
    vec4 deep;
    vec4 mid;
    vec4 warm;
    vec2 size;
    vec2 origin;
};
// One layer of drifting triangles: one per grid cell, pointing up. Returns how much it lightens (+) or darkens (-).
float hash(vec2 p, float k)
{
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973) + k * 0.137);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float triangles(vec2 p, float cell, float seed, float full)
{
    float row = floor(p.y / cell);
    p.x += hash(vec2(row, 7.0), seed) * cell * 3.0;
    vec2 id = vec2(floor(p.x / cell), row), f = p - id * cell;
    float a = hash(id, seed), b = hash(id, seed + 1.7), c = hash(id, seed + 3.1);
    if (a > full)
        return 0.0;
    float w = cell * (0.42 + 0.54 * b), dx = abs(f.x - mix(w * 0.5, cell - w * 0.5, c));
    float y = f.y - (cell - w * 0.866) * hash(id, seed + 5.3);
    float inside = min((y * 0.57735 - dx) * 0.866, w * 0.866 - y);
    return clamp(inside + 0.5, 0.0, 1.0) * (c > 0.45 ? 0.35 + a : -0.5 - b * 0.7);
}
void main()
{
    vec2 p = qt_TexCoord0 * size + origin, q = p / unit;      // origin: where this screen sits on the whole desktop
    float y = qt_TexCoord0.y;
    vec3 c = y < 0.55 ? mix(deep.rgb, mid.rgb, y / 0.55) : mix(mid.rgb, warm.rgb, (y - 0.55) / 0.45);
    float t = 0.0, s = 1.0;
    for (int i = 0; i < 5; ++i) {
        float k = 620.0 * pow(0.65, float(i)) * unit;
        t += triangles(vec2(p.x, p.y + time * k * 0.055 + k * float(i) * 0.37), k, float(i) * 11.0, 0.66 - 0.06 * float(i));
    }
    c = t > 0.0 ? c + (c * 0.5 + 0.06) * min(t, 1.6) * (0.42 + 0.22 * pulse) : c * (1.0 + max(t, -1.4) * 0.3);
    c += (hash(floor(p), 2.0) - 0.5) / 160.0;       // dither
    fragColor = vec4(c, 1.0) * qt_Opacity;
}
