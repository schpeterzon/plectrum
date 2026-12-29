#version 440
// Smoke, last step: what it looks like. Lit from the upper left, in the skin's colour where it is fresh, pale where it is old.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float dense;
    vec2 grid;
    vec4 tint;
    vec4 pale;
};
layout(binding = 1) uniform sampler2D source;

vec2 smooth4(vec2 uv)       // cubic B-spline: no trace of the grid, however large it is shown
{
    vec2 p = uv * grid, c = floor(p - 0.5) + 0.5, f = p - c, i = 1.0 - f;
    vec2 a = i * i * i / 6.0, d = f * f * f / 6.0, b = 2.0 / 3.0 - 0.5 * f * f * (2.0 - f);
    vec2 l = a + b, h = 1.0 - l, x0 = (c - 1.0 + b / l) / grid, x1 = (c + 1.0 + d / h) / grid;
    return (texture(source, x0).rg * l.x + texture(source, vec2(x1.x, x0.y)).rg * h.x) * l.y
         + (texture(source, vec2(x0.x, x1.y)).rg * l.x + texture(source, x1).rg * h.x) * h.y;
}

void main()
{
    fragColor = vec4(0.0);
    if (texture(source, qt_TexCoord0).r > 0.002) {
        vec2 s = smooth4(qt_TexCoord0), e = 1.5 / grid;
        vec2 slope = vec2(texture(source, qt_TexCoord0 + vec2(e.x, 0.0)).r - texture(source, qt_TexCoord0 - vec2(e.x, 0.0)).r,
                          texture(source, qt_TexCoord0 + vec2(0.0, e.y)).r - texture(source, qt_TexCoord0 - vec2(0.0, e.y)).r);
        float fresh = smoothstep(0.05, 0.95, s.g / max(s.r, 1e-4));
        float light = 0.80 + 0.45 * dot(normalize(vec3(-slope * mix(3.5, 1.2, fresh), 1.0)), vec3(-0.5, -0.7, 0.5));
        float a = 1.0 - exp(-max(s.r - 0.002, 0.0) * dense);
        vec3 c = mix(pale.rgb, tint.rgb, 0.8 * fresh) * light;
        a *= qt_Opacity;
        float grain = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
        fragColor = vec4(min(c, 1.0) * a + grain / 255.0 * min(1.0, a * 40.0), a);
    }
}
