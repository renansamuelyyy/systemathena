#version 440
// Vidro "aceso" do relógio: o próprio papel de parede desfocado, clareado e mais saturado, visto só através do
// desenho das letras (mesma conta do desenho 09: mistura com branco, cor ×1,9, brilho ×1,04, opacidade 0,97).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float claro;
    float cor;
    float brilho;
    float forca;
    float topo;     // posição do item na tela (0..1) e sua altura (0..1): o véu escuro do alto da tela
    float alt;
    vec4 recorte;   // onde este item fica dentro da imagem desfocada (que tem margem em volta): x, y, largura, altura
};
layout(binding = 1) uniform sampler2D fundo;
layout(binding = 2) uniform sampler2D mascara;
void main() {
    vec3 c = texture(fundo, recorte.xy + qt_TexCoord0 * recorte.zw).rgb;
    // véu do desenho: preto 10% no topo da tela sumindo até 32% da altura
    float yy = topo + qt_TexCoord0.y * alt;
    c *= 1.0 - 0.10 * max(0.0, 1.0 - yy / 0.32);
    c = mix(c, vec3(1.0), claro);
    float g = dot(c, vec3(0.299, 0.587, 0.114));
    c = clamp(vec3(g) + cor * (c - vec3(g)), 0.0, 1.0);
    c = clamp(c * brilho, 0.0, 1.0);
    float a = texture(mascara, qt_TexCoord0).a * forca;
    fragColor = vec4(c * a, a) * qt_Opacity;
}
