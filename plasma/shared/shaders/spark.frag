#version 440
// One of osu!'s triangles: an outline, a little filled in.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float px;
    float fill;
    vec4 tint;
};
float triangle(vec2 p, float r)
{
    const float k = 1.7320508;
    p.x = abs(p.x) - r;
    p.y = p.y + r / k;
    if (p.x + k * p.y > 0.0)
        p = vec2(p.x - k * p.y, -k * p.x - p.y) / 2.0;
    p.x -= clamp(p.x, -2.0 * r, 0.0);
    return -length(p) * sign(p.y);
}
void main()
{
    vec2 p = (qt_TexCoord0 - 0.5) * 2.0;
    p.y = -p.y + 0.18;
    float d = triangle(p, 0.86) * px * 0.5;     // in pixels
    float w = max(1.2, px * 0.07);
    float line = 1.0 - smoothstep(w * 0.5 - 0.7, w * 0.5 + 0.7, abs(d + w * 0.5));
    float a = max(line, d < 0.0 ? fill : 0.0);
    fragColor = vec4(tint.rgb, 1.0) * a * qt_Opacity;
}
