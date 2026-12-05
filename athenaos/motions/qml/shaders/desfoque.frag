#version 440
// desfoque gaussiano em uma direção (duas passadas = desfoque completo). Bordas repetem o último pixel,
// como o feGaussianBlur edgeMode="duplicate" do desenho. Raio = 4σ (o mesmo do compositor de referência).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 passo;     // 1 texel na direção do desfoque
    float sigma;    // em texels
};
layout(binding = 1) uniform sampler2D source;
void main()
{
    float s = max(sigma, 0.0001);
    int R = int(floor(4.0 * s + 0.5));
    vec4 acc = vec4(0.0);
    float w = 0.0;
    for (int i = -96; i <= 96; ++i) {
        if (i < -R || i > R) continue;
        float g = exp(-float(i * i) / (2.0 * s * s));
        acc += texture(source, clamp(qt_TexCoord0 + passo * float(i), vec2(0.0), vec2(1.0))) * g;
        w += g;
    }
    fragColor = acc / w * qt_Opacity;
}
