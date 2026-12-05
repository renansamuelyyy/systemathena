#version 440
// Página virando (cilindro), a mesma conta do compositor de referência (compor.py: folha).
// Unidades do desenho (0..1024). ang: direção em que a página levanta; d0: posição da dobra a partir do centro;
// raio: raio da dobra; bw: verso esbranquiçado; sv: sombra no verso; so: sombra na página de baixo.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix; float qt_Opacity;
    float op; float ang; float d0; float raio; float bw; float sv; float so; float k;
};
layout(binding = 1) uniform sampler2D abaixo;
layout(binding = 2) uniform sampler2D pagina;

vec4 amostra(vec2 x, vec2 n, float d, float s)
{
    vec2 u = (x + (s - d) * n) / 1024.0;
    if (u.x < 0.0 || u.x > 1.0 || u.y < 0.0 || u.y > 1.0) return vec4(0.0);
    return texture(pagina, u);
}
vec4 sobre(vec4 baixo, vec4 cima) { return cima + baixo * (1.0 - cima.a); }

void main()
{
    vec2 x = qt_TexCoord0 * 1024.0;
    vec4 baixo = texture(abaixo, qt_TexCoord0);
    if (op <= 0.0) { fragColor = baixo * qt_Opacity; return; }
    float a = radians(ang);
    vec2 n = vec2(cos(a), sin(a));
    float r = max(raio, 0.5);
    float d = dot(x - vec2(512.0), n) - d0;
    float sh = (d >= 0.0) ? so * exp(-max(d - r, 0.0) / 40.0) : 0.0;
    vec4 out_ = vec4(baixo.rgb * (1.0 - sh), baixo.a);
    vec4 frente = vec4(0.0);
    float asn = asin(clamp(d / r, -1.0, 1.0));
    if (d < 0.0) frente = texture(pagina, qt_TexCoord0);
    else if (d < r) {
        frente = amostra(x, n, d, r * asn);
        frente.rgb *= 1.0 - 0.35 * pow(clamp(d / r, 0.0, 1.0), 2.0);
    }
    out_ = sobre(out_, frente * op);
    if (d < r) {
        float s2 = (d >= 0.0) ? r * (3.14159265 - asn) : r * 3.14159265 - d;
        vec4 v = amostra(x, n, d, s2);
        vec3 rgb = v.a > 0.0 ? v.rgb / v.a : vec3(0.0);
        rgb = rgb * (1.0 - bw) + bw;
        rgb *= 1.0 - sv * clamp(1.0 - abs(d) / (r * 2.0), 0.0, 1.0);
        out_ = sobre(out_, vec4(rgb * v.a, v.a) * op);
    }
    fragColor = out_ * qt_Opacity;
}
