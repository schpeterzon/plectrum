#version 440
// Sunburst finish with a halftone screen that swells on the beat, like a gig poster that breathes.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float unit;         // px per design unit
    float pulse;        // 0..1, decays after each hit
    float energy;       // 0..1, how busy the music is
    vec4 core;
    vec4 mid;
    vec4 edge;
    vec4 ink;           // halftone colour
    vec2 size;
    vec2 centre;
};

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void main()
{
    vec2 p = qt_TexCoord0 * size;
    float r = length(p - centre) / size.y;
    vec3 c = mix(core.rgb, mid.rgb, smoothstep(0.05, 0.62 + 0.05 * pulse, r));
    c = mix(c, edge.rgb, smoothstep(0.38, 1.15, r));

    float a = 0.42, cell = 15.0 * unit;
    vec2 g = mat2(cos(a), -sin(a), sin(a), cos(a)) * (p - centre) / cell;
    vec2 id = floor(g);
    vec2 at = (id + 0.5) * cell;
    float ring = length(at) / size.y;       // tone is sampled per dot so every dot stays round
    float tone = exp(-ring * 3.1) * (0.13 + 0.30 * energy + 0.42 * pulse) - 0.018;
    float rad = sqrt(max(tone, 0.0)) * 0.62;
    float dist = length(g - id - 0.5), aa = 0.9 / cell;
    c = mix(c, ink.rgb, smoothstep(rad + aa, rad - aa, dist) * step(0.0, tone) * 0.62);

    c += (hash(p) - 0.5) / 160.0;           // no banding in the dark parts
    fragColor = vec4(c, 1.0) * qt_Opacity;
}
