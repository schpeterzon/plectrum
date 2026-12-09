#version 440
// A soft light around the circle that swells with the bass.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float edge;         // the circle's radius, as a part of this item's half width
    float power;
    vec4 tint;
};
void main()
{
    float r = length(qt_TexCoord0 - 0.5) * 2.0;
    float ring = exp(-pow((r - edge) / (0.07 + 0.05 * power), 2.0));
    float halo = pow(clamp((1.0 - r) / max(1.0 - edge, 0.01), 0.0, 1.0), 2.2);
    float a = clamp((ring * 0.55 + halo * 0.45) * power, 0.0, 1.0);
    fragColor = vec4(mix(tint.rgb, vec3(1.0), ring * 0.25), 1.0) * a * qt_Opacity;
}
