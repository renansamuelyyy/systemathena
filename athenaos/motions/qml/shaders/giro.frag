#version 440
// peça girando com borrão de movimento: média de 24 amostras espalhadas no ângulo (gb, em graus)
// em volta do centro (ox, oy em 0..1). O giro em si também é feito aqui.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; float rot; float gb; vec2 centro; };
layout(binding = 1) uniform sampler2D source;
void main()
{
    vec4 acc = vec4(0.0);
    for (int j = 0; j < 24; ++j) {
        float a = -radians(rot + gb * (float(j) / 23.0 - 0.5));   // gira a amostra no sentido oposto
        vec2 d = qt_TexCoord0 - centro;
        vec2 u = centro + vec2(cos(a) * d.x - sin(a) * d.y, sin(a) * d.x + cos(a) * d.y);
        if (u.x >= 0.0 && u.x <= 1.0 && u.y >= 0.0 && u.y <= 1.0)
            acc += texture(source, u);
    }
    fragColor = acc / 24.0 * qt_Opacity;
}
