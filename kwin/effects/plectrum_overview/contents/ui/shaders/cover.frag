#version 440
// A beatmap card: the window's picture cut to the cover, the line in the combo colour, the footer under it, and the
// shadow, the light and the white ring around it. One draw for all of it.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 crop;          // which part of the picture: x, y, width, height. Beyond 0..1 there is no window, only the ground
    vec4 tint;
    vec4 base;          // the footer
    vec4 ground;        // behind a window smaller than the cover
    vec2 size;          // of this item in pixels, with the room around the card
    float pad;          // that room
    float radius;
    float foot;
    float line;
    float t;            // 0 a window, 1 a card
    float lit;
};
layout(binding = 1) uniform sampler2D source;
void main()
{
    vec2 p = qt_TexCoord0 * size - pad, c = size - 2.0 * pad;
    vec2 q = abs(p - c * 0.5) - (c * 0.5 - radius);
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;

    float cover = c.y - foot;
    vec2 per = crop.zw / vec2(c.x, cover), uv = crop.xy + p * per;
    vec2 in2 = clamp((0.5 - abs(uv - 0.5)) / per + 1.0, 0.0, 1.0);
    vec4 pic = texture(source, clamp(uv, 0.0, 1.0)) * in2.x * in2.y;
    float side = 1.0 - clamp(p.x / (c.x * 0.6), 0.0, 1.0);
    pic.rgb = mix(pic.rgb, tint.rgb * pic.a, 0.34 * side * t);
    vec3 face = pic.rgb + mix(ground.rgb, tint.rgb, 0.22 * side) * (1.0 - pic.a);

    float low = clamp(p.y - cover + 0.5, 0.0, 1.0);
    face = mix(face, mix(base.rgb, tint.rgb, 0.14 * lit * side), low);
    face = mix(face, tint.rgb, low * clamp(cover + line - p.y + 0.5, 0.0, 1.0));

    float inside = clamp(0.5 - d, 0.0, 1.0), wide = max(line * 0.72, 1.0);
    float ring = clamp(0.5 + wide * 0.5 - abs(d - wide * 0.5), 0.0, 1.0) * lit;
    float room = clamp(1.0 - d / pad, 0.0, 1.0);
    float dark = 0.5 * room * room * room * (1.0 - lit), glow = 0.8 * room * room * room * lit;
    vec4 around = vec4(tint.rgb * glow, glow + dark * (1.0 - glow));
    vec4 colour = vec4(face, 1.0) * inside + around * (1.0 - inside);
    fragColor = mix(colour, vec4(1.0), ring) * qt_Opacity;
}
