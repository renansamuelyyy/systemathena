#version 440
// Vidro fosco (campo de senha e aviso da tela de bloqueio): o papel de parede desfocado, mais saturado, com uma
// camada de branco por cima, recortado num retângulo de cantos redondos com borda suave (1 px).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float saturacao;
    float raio;
    vec2 tamanho;
    vec4 tinta;      // cor por cima (rgb, a), sem pré-multiplicar
    vec4 recorte;
};
layout(binding = 1) uniform sampler2D fundo;
float caixa(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + vec2(r);
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}
void main() {
    vec3 c = texture(fundo, recorte.xy + qt_TexCoord0 * recorte.zw).rgb;
    float g = dot(c, vec3(0.2126, 0.7152, 0.0722));
    c = clamp(vec3(g) + saturacao * (c - vec3(g)), 0.0, 1.0);
    c = mix(c, tinta.rgb, tinta.a);
    vec2 p = (qt_TexCoord0 - 0.5) * tamanho;
    float a = clamp(0.5 - caixa(p, tamanho * 0.5, raio), 0.0, 1.0);
    fragColor = vec4(c * a, a) * qt_Opacity;
}
