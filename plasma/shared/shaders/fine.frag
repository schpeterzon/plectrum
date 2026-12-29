#version 440
// A large picture drawn smaller, edges kept: four samples inside every pixel, each from the next larger mip level.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 px;
};
layout(binding = 1) uniform sampler2D source;
void main()
{
    vec2 a = vec2(0.125, 0.375) / px, b = vec2(0.375, -0.125) / px;
    vec4 c = texture(source, qt_TexCoord0 + a, -1.0) + texture(source, qt_TexCoord0 - a, -1.0)
           + texture(source, qt_TexCoord0 + b, -1.0) + texture(source, qt_TexCoord0 - b, -1.0);
    fragColor = c * 0.25 * qt_Opacity;
}
