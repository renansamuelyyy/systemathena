#version 300 es
precision highp float;
uniform vec2 R;       // resolução em px
uniform float T;      // 0 = claro, 1 = escuro
out vec4 o;
#define PI 3.14159265
float h11(float p){ p = fract(p * .1031); p *= p + 33.33; p *= p + p; return fract(p); }
float h21(vec2 p){ vec3 p3 = fract(vec3(p.xyx) * .1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
vec2 h22(vec2 p){ vec3 p3 = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973)); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.xx + p3.yz) * p3.zy); }
float vnoise(vec2 p){ vec2 i = floor(p), f = fract(p); vec2 u = f*f*f*(f*(f*6.-15.)+10.);
  return mix(mix(h21(i), h21(i+vec2(1,0)), u.x), mix(h21(i+vec2(0,1)), h21(i+vec2(1,1)), u.x), u.y); }
float n1(float x){ float i = floor(x), f = fract(x); float u = f*f*(3.-2.*f); return mix(h11(i), h11(i+1.), u); }
float fbm(vec2 p){ float a = .5, s = 0.; mat2 m = mat2(1.6, 1.2, -1.2, 1.6); for (int i = 0; i < 6; i++){ s += a * vnoise(p); p = m * p; a *= .5; } return s; }
float fbm1(float x){ float a = .5, s = 0.; for (int i = 0; i < 6; i++){ s += a * n1(x); x = x * 2.03 + 1.7; a *= .5; } return s; }
vec3 lin(vec3 c){ return pow(c, vec3(2.2)); }
vec3 srgb(vec3 c){ return pow(max(c, 0.), vec3(1./2.2)); }
vec3 hex(float r, float g, float b){ return lin(vec3(r, g, b) / 255.); }
vec3 hex(int r, int g, int b){ return hex(float(r), float(g), float(b)); }
// estrelas: grade com uma estrela por célula, brilho variado, ponto suave (sem serrilhado)
vec3 estrelas(vec2 fc, float escala, float dens, float px){
  vec3 c = vec3(0.);
  for (int k = 0; k < 2; k++){
    vec2 g = fc / escala + float(k) * 17.3;
    vec2 id = floor(g), f = fract(g);
    float r = h21(id + 3.1);
    if (r < dens){
      vec2 pos = .15 + .7 * h22(id);
      float d = length((f - pos) * escala) / px;
      float b = pow(h21(id + 9.7), 6.) * 1.6 + .12;
      float tam = .55 + 1.1 * pow(h21(id + 1.3), 4.);
      float s = exp(-d * d / (tam * tam)) * b;
      s += exp(-d / (tam * 6.)) * b * .05;
      vec3 tinta = mix(vec3(.72, .88, 1.), vec3(.95, .98, 1.), h21(id + 4.4));
      c += tinta * s;
    }
    escala *= 1.9; dens *= .9;
  }
  return c;
}
