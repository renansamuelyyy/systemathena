#version 440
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
};
layout(binding = 1) uniform sampler2D folha;
void main() {
    float i = min(floor(pos), n - 1.0);
    float cx = mod(i, cols);
    float cy = floor(i / cols);
    vec2 uv = vec2(cx * passoX + qt_TexCoord0.x * ladoX, cy * passoY + qt_TexCoord0.y * ladoY);
    float a = rampa > 0.0 ? clamp(min(pos, n - pos) / rampa, 0.0, 1.0) : 1.0;
    fragColor = texture(folha, uv) * (a * qt_Opacity);
}
