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
