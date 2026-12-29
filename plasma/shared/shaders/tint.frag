#version 440
// A white picture in any colour, the way osu! gives hit circles their combo colour.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 tint;
    float flash;
};
layout(binding = 1) uniform sampler2D source;
void main()
{
    vec4 t = texture(source, qt_TexCoord0);
    fragColor = vec4(mix(t.rgb * tint.rgb, vec3(t.a), flash), t.a) * qt_Opacity;
}
