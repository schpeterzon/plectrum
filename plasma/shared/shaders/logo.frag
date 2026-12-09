#version 440
// The standard circle: white ring, coloured inside, triangles rising through it.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float px;
    float flash;
    vec4 tint;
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
    vec2 q = (qt_TexCoord0 - 0.5) * px;
    float r = length(q), R = px * 0.5 - 1.0, inner = R * 0.872;
    vec2 p = qt_TexCoord0 * px;
    vec3 c = mix(tint.rgb * 1.06 + 0.04, tint.rgb * vec3(0.90, 0.84, 0.90), qt_TexCoord0.y);
    float t = triangles(p + vec2(0.0, time * px * 0.034), px * 0.52, 3.0, 0.8) + triangles(p + vec2(0.0, time * px * 0.026), px * 0.33, 9.0, 0.6) + triangles(p + vec2(0.0, time * px * 0.02), px * 0.2, 21.0, 0.5);
    c += t > 0.0 ? (1.0 - c) * t * 0.24 : c * vec3(0.8, 1.2, 0.9) * t * 0.14;
    c = mix(c, vec3(1.0), flash);
    c = mix(c, vec3(1.0), clamp(r - inner + 0.5, 0.0, 1.0));
    fragColor = vec4(c, 1.0) * clamp(R - r + 0.5, 0.0, 1.0) * qt_Opacity;
}
