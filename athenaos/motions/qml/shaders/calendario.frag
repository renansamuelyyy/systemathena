#version 440
// Calendário: o quadro com as páginas em branco + o texto de ontem e o de hoje, cada um só onde a página dele está à vista.
// Mostra um quadro da folha do flipbook. "pos" é animado na linha de desenho (UniformAnimator): o motion
// continua fluido mesmo quando a linha principal do Plasma está ocupada abrindo o app.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float pos;      // quadro atual (0 .. n)
    float n;        // quantos quadros
    float cols;     // colunas da folha
    float passoX;   // distância entre quadros, em fração da largura da folha
    float passoY;
    float ladoX;    // tamanho de um quadro, em fração da folha
    float ladoY;
    float rampa;    // quadros de entrada/saída suave sobre o ícone parado
    float corpo;    // lado do ícone dentro do quadrado
};
layout(binding = 1) uniform sampler2D folha;
layout(binding = 2) uniform sampler2D mascara;
layout(binding = 3) uniform sampler2D hoje;
layout(binding = 4) uniform sampler2D ontem;
void main() {
    float i = min(floor(pos), n - 1.0);
    float cx = mod(i, cols);
    float cy = floor(i / cols);
    vec2 uv = vec2(cx * passoX + qt_TexCoord0.x * ladoX, cy * passoY + qt_TexCoord0.y * ladoY);
    float a = rampa > 0.0 ? clamp(min(pos, n - pos) / rampa, 0.0, 1.0) : 1.0;
    vec4 c = texture(folha, uv);
    vec2 m = texture(mascara, uv).rg;                       // r = página de ontem à vista, g = página de hoje
    vec2 t = (qt_TexCoord0 - 0.5) / corpo + 0.5;
    vec4 o = texture(ontem, t) * m.r, h = texture(hoje, t) * m.g;
    c = vec4(o.rgb + c.rgb * (1.0 - o.a), c.a);
    c = vec4(h.rgb + c.rgb * (1.0 - h.a), c.a);
    fragColor = c * (a * qt_Opacity);
}
