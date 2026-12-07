#version 440
// "plus-lighter": soma a luz do texto ao que está atrás (alfa de saída 0 = mistura aditiva com alfa pré-multiplicado)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 cor;        // rgb e intensidade
};
layout(binding = 1) uniform sampler2D fonte;
void main() {
    float a = texture(fonte, qt_TexCoord0).a * cor.a * qt_Opacity;
    fragColor = vec4(cor.rgb * a, 0.0);
}
