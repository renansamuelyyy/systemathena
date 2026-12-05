#version 440
// Vidro da Athena (o mesmo do desenho): dentro da forma, o que está atrás aparece desfocado, mais saturado
// e clareado, misturado com a cor do vidro e um brilho no topo; fora da forma, a sombra do vidro por cima.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 tom;
    float corpo;
    float clarear;
    float satur;
};
layout(binding = 1) uniform sampler2D abaixo;
layout(binding = 2) uniform sampler2D desfocado;
layout(binding = 3) uniform sampler2D mascara;
layout(binding = 4) uniform sampler2D sombra;

vec3 saturar(vec3 c, float s)
{
    mat3 m = mat3(0.213 + 0.787 * s, 0.213 - 0.213 * s, 0.213 - 0.213 * s,
                  0.715 - 0.715 * s, 0.715 + 0.285 * s, 0.715 - 0.715 * s,
                  0.072 - 0.072 * s, 0.072 - 0.072 * s, 0.072 + 0.928 * s);
    return clamp(m * c, 0.0, 1.0);
}

void main()
{
    vec2 uv = qt_TexCoord0;
    vec3 atras = texture(abaixo, uv).rgb;
    vec4 sb = texture(sombra, uv);
    vec3 fora = sb.rgb + atras * (1.0 - sb.a);
    vec3 ref = saturar(texture(desfocado, uv).rgb, satur);
    ref = ref * (1.0 - clarear) + clarear;
    vec3 dentro = ref * (1.0 - corpo) + tom.rgb * corpo;
    float topo = clamp(0.2 * (1.0 - uv.y / 0.45), 0.0, 1.0);
    dentro = dentro * (1.0 - topo) + topo;
    float m = texture(mascara, uv).a;
    fragColor = vec4(fora * (1.0 - m) + dentro * m, 1.0) * qt_Opacity;
}
