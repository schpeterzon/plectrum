#version 440
// The record: cover art in the middle, grooves around it, a ring of inlays that light up with the beat.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float angle;
    float px;           // radius in px, for anti-aliasing
    float hasArt;
    float beat;         // position in the beat, 0..1, or < 0 when unknown
    float pulse;
    float hover;
    float aspect;       // of the cover, so a wide thumbnail is cropped square
    vec4 vinyl;
    vec4 cream;
    vec4 accent;
    vec4 label;
};
layout(binding = 1) uniform sampler2D art;

float disc(float r, float edge) { return smoothstep(edge + 0.8 / px, edge - 0.8 / px, r); }

void main()
{
    vec2 p = qt_TexCoord0 * 2.0 - 1.0;
    float r = length(p), th = atan(p.y, p.x);
    float c = cos(angle), s = sin(angle);
    vec2 q = mat2(c, -s, s, c) * p;                     // turns with the record

    // grooves, and the light that slides over them
    float groove = 0.5 + 0.5 * sin(r * px * 1.9);
    float sheen = pow(abs(cos(th * 1.0 - 0.6)), 14.0) + 0.6 * pow(abs(cos(th - 2.3)), 20.0);
    vec3 col = vinyl.rgb * (0.82 + 0.25 * groove) + cream.rgb * sheen * (0.05 + 0.06 * groove);
    col = mix(col, vinyl.rgb * 0.55, disc(abs(r - 0.865), 0.006));

    // twelve inlays around the rim; the one under the beat glows
    float seg = (th / 6.2831853 + 0.5) * 12.0;
    float idx = floor(seg), along = (fract(seg) - 0.5) * 6.2831853 / 12.0 * 0.935;
    float dot_ = smoothstep(0.022 + 0.8 / px, 0.022 - 0.8 / px, length(vec2(along, r - 0.935)));
    float lit = beat < 0.0 ? 0.25 : mix(0.22, 1.0, pow(1.0 - fract(beat * 3.0 - idx / 4.0), 2.0));
    col = mix(col, mix(cream.rgb, accent.rgb, 0.35) * lit, dot_);

    // label: cover art, or a plain sunburst label with a pick-shaped mark
    float labelR = 0.80 + 0.012 * pulse;
    vec3 plain = mix(label.rgb * 1.25, label.rgb * 0.6, smoothstep(0.1, 0.8, r));
    plain = mix(plain, cream.rgb, disc(abs(r - 0.70), 0.008) * 0.8);
    vec2 k = vec2(abs(q.x), q.y + 0.04);
    float pick = length(vec2(k.x, k.y + 0.10)) - 0.24;
    pick = mix(pick, k.x * 0.80 + k.y * 0.62 - 0.175, smoothstep(-0.02, 0.10, k.y));
    plain = mix(plain, cream.rgb, smoothstep(0.8 / px, -0.8 / px, pick));
    vec3 cover = texture(art, q / labelR * 0.5 * vec2(min(1.0, 1.0 / aspect), min(1.0, aspect)) + 0.5).rgb;
    col = mix(col, mix(plain, cover, hasArt), disc(r, labelR));
    col = mix(col, cream.rgb, disc(abs(r - labelR), 0.007));
    col = mix(col, vinyl.rgb * 0.4, disc(r, 0.030));
    col += accent.rgb * hover * 0.10 * disc(r, labelR);

    fragColor = vec4(col, 1.0) * disc(r, 0.995) * qt_Opacity;
}
