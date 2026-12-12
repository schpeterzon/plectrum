#version 440
// osu!'s visualiser: 200 bars, five times around the circle (or once along a line). Two grid columns per bar, the second is the gap.
// Each bar reaches past its level to where its cap hangs: the loudest it has been lately, falling slowly.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 at;       // x: bar number (fraction: across it), y: pixels out from the circle
layout(location = 1) out vec3 info;     // bar length, where the cap is, colour position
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

float level(int i)
{
    int m = i / 16, k = i - m * 16, row = k / 4, col = k - row * 4;
    mat4 a = m < 6 ? (m < 3 ? (m == 0 ? a0 : m == 1 ? a1 : a2) : (m == 3 ? a3 : m == 4 ? a4 : a5))
                   : (m < 9 ? (m == 6 ? a6 : m == 7 ? a7 : a8) : (m == 9 ? a9 : m == 10 ? a10 : m == 11 ? a11 : a12));
    return a[col][row];
}

float peak(int i)
{
    int m = i / 16, k = i - m * 16, row = k / 4, col = k - row * 4;
    mat4 a = m < 6 ? (m < 3 ? (m == 0 ? k0 : m == 1 ? k1 : k2) : (m == 3 ? k3 : m == 4 ? k4 : k5))
                   : (m < 9 ? (m == 6 ? k6 : m == 7 ? k7 : k8) : (m == 9 ? k9 : m == 10 ? k10 : m == 11 ? k11 : k12));
    return a[col][row];
}

void main()
{
    int ix = int(qt_MultiTexCoord0.x * 2000.0 + 0.5), bar = min(ix / 2, 999);
    float edge = ix >= 2000 ? 1.0 : float(ix - bar * 2) * 2.0 - 1.0;
    int turn = bar / 200, i = bar - turn * 200;
    float turns = float(i) / 200.0 + float(turn) / 5.0;
    float angle = turns * 6.2831853;
    vec2 d = vec2(cos(angle), sin(angle)), n = vec2(-d.y, d.x);
    float many = clamp(count, 8.0, 200.0);
    int src = line > 0.5 ? min(199, int(float(i) * 200.0 / many)) : i;     // fewer bars along a line: each takes its share
    float far = qt_MultiTexCoord0.y, lv = level(src), pk = peak(src);
    float len = lv < 0.004 ? 0.0 : lv * reach;
    float top = pk < 0.01 ? 0.0 : max(len, pk * reach);
    float whole = top > 0.0 ? top + cap : len;
    vec2 p = centre + d * (radius + far * whole) + n * edge * radius * 0.01555;
    if (line > 0.5) {       // a row of bars standing on a line (the visualiser screen): radius is half its length
        float pitch = 2.0 * radius / many;     // with mirror, the second round hangs down from the same line
        bool used = float(i) < many && (turn == 0 || (turn == 1 && mirror > 0.5));
        p = !used ? centre : vec2(centre.x - radius + (float(i) + 0.5) * pitch + edge * pitch * 0.36, centre.y - (turn == 1 ? -1.0 : 1.0) * far * whole);
        turns = float(i) / many;
    }
    at = vec2(float(ix) * 0.5, far * whole);
    info = vec3(len, top > 0.0 ? top : -1000.0, fract(turns + spin));
    gl_Position = qt_Matrix * vec4(p, 0.0, 1.0);
}
