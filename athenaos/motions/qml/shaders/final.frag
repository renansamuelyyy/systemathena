#version 440
// Acabamento: "viva" (saturação 1,08), recorte no squircle e o acabamento do ícone por cima.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float viva;
};
layout(binding = 1) uniform sampler2D cena;
layout(binding = 2) uniform sampler2D recorte;
layout(binding = 3) uniform sampler2D acabamento;
void main()
{
    float s = viva;
    mat3 m = mat3(0.213 + 0.787 * s, 0.213 - 0.213 * s, 0.213 - 0.213 * s,
                  0.715 - 0.715 * s, 0.715 + 0.285 * s, 0.715 - 0.715 * s,
                  0.072 - 0.072 * s, 0.072 - 0.072 * s, 0.072 + 0.928 * s);
    vec3 rgb = clamp(m * texture(cena, qt_TexCoord0).rgb, 0.0, 1.0);
    float r = texture(recorte, qt_TexCoord0).a;
    vec4 c = vec4(rgb * r, r);
    vec4 a = texture(acabamento, qt_TexCoord0);
    fragColor = (a + c * (1.0 - a.a)) * qt_Opacity;
}
