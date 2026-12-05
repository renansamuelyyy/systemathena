#version 440
// peça que se apaga aos poucos de baixo para cima (rastro de movimento): alfa = 1 - gv * (yb - y) / (yb - ya)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; float gv; float ya; float yb; };
layout(binding = 1) uniform sampler2D source;
void main()
{
    float y = qt_TexCoord0.y * 1024.0;
    float g = 1.0 - gv * clamp((yb - y) / (yb - ya), 0.0, 1.0);
    fragColor = texture(source, qt_TexCoord0) * g * qt_Opacity;
}
