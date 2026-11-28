// Dunas: um campo de dunas em 3D (raymarching), luz rasante: a face do vento iluminada, a outra na sombra, crista nítida.
// Claro: areia branca, céu azul-gelo. Escuro: dunas prateadas sob a lua e as estrelas.
float duna(vec2 p){
  vec2 q = p + vec2(fbm(p * .045) * 9., fbm(p * .05 + 7.) * 4.);
  float t = -q.x * .075 + sin(q.y * .05 + q.x * .01) * 1.3;
  float f = fract(t), id = floor(t);
  float pico = .72 + .1 * (vnoise(vec2(id * 3.1, q.y * .05)) - .5);
  float s = f < pico ? smoothstep(0., 1., f / pico) : 1. - smoothstep(0., 1., (f - pico) / (1. - pico));
  s = f < pico ? pow(f / pico, 1.3) * (1. - .25 * (1. - f / pico)) : s;
  float alt = 2.4 + 1.4 * vnoise(vec2(id * 1.7, q.y * .03));
  return s * alt + vnoise(p * .08) * 1.2 - .3 * vnoise(p * .3);
}
float marcha(vec3 ro, vec3 rd){
  float t = 1.;
  for (int i = 0; i < 220; i++){
    vec3 p = ro + rd * t;
    float d = p.y - duna(p.xz);
    if (d < .002 * t) break;
    t += max(d * .4, .02 * t * .05 + .01);
    if (t > 900.) return -1.;
  }
  // refino (bissecção) para a borda ficar lisa
  float a = t - .5, b = t;
  for (int k = 0; k < 6; k++){ float m = (a + b) * .5; vec3 p = ro + rd * m; if (p.y - duna(p.xz) > 0.) a = m; else b = m; }
  return b;
}
vec3 pinta(vec2 fc){
  float esc = T;
  vec2 uv = (vec2(fc.x, R.y - fc.y) - .5 * R) / R.y;
  vec3 ro = vec3(3., 9.5, 0.);
  vec3 f = normalize(vec3(-.25, -.16, 1.)), r = normalize(cross(vec3(0., 1., 0.), f)), u = cross(f, r);
  vec3 rd = normalize(f * 1.25 + r * uv.x + u * uv.y);
  vec3 L = normalize(esc > .5 ? vec3(.8, .3, .6) : vec3(.85, .42, .45));
  // céu
  float hz = clamp(rd.y * 2.2 + .15, 0., 1.);
  vec3 ceu = mix(mix(hex(246, 251, 253), hex(118, 184, 232), pow(hz, .75)), mix(hex(20, 46, 72), hex(2, 7, 18), pow(hz, .6)), esc);
  ceu += estrelas(fc, 60. * R.y / 2160., .5, R.y / 2160.) * esc * smoothstep(.05, .3, rd.y);
  // lua (escuro) / sol (claro, fora da tela, só o brilho)
  // a lua (desenhada na tela: um disco redondo de verdade, com manchas)
  vec3 md = normalize(vec3(.34, .155, 1.));
  vec2 uvM = vec2(dot(md, r), dot(md, u)) * 1.25 / dot(md, f);
  float dl = length(uv - uvM);
  float rl = .03;
  vec3 luaC = hex(234, 244, 255) * (1. - .12 * smoothstep(.35, .7, fbm((uv - uvM) * 60. + 3.)));
  ceu = mix(ceu, luaC, esc * smoothstep(rl + 1.2 / R.y, rl - 1.2 / R.y, dl));
  ceu += hex(140, 200, 255) * esc * (exp(-(dl - rl) / .03) * .35 + exp(-dl / .22) * .12) * step(rl, dl);
  ceu += hex(255, 255, 255) * (1. - esc) * pow(max(dot(rd, normalize(vec3(.7, .55, .5))), 0.), 6.) * .45;
  vec3 c = ceu;
  float t = rd.y < .02 ? marcha(ro, rd) : -1.;
  if (t > 0.){
    vec3 p = ro + rd * t;
    float e = .02 + t * .0006;
    float h0 = duna(p.xz);
    vec3 n = normalize(vec3(h0 - duna(p.xz + vec2(e, 0.)), e, h0 - duna(p.xz + vec2(0., e))));
    float dif = dot(n, L);
    float luz = smoothstep(-.02, .1, dif) * (.58 + .42 * clamp(dif * 1.4, 0., 1.));
    vec3 lado = mix(hex(252, 252, 252), hex(112, 150, 186), esc);
    vec3 sombra = mix(hex(170, 194, 218), hex(10, 24, 44), esc);
    vec3 dc = mix(sombra, lado, luz);
    dc += mix(hex(120, 170, 220), hex(30, 60, 100), esc) * clamp(n.y * .2, 0., .2) * (1. - luz);   // luz do céu na sombra
    // marquinhas do vento (perto)
    float rip = sin(p.x * 9. + p.z * 3. + fbm(p.xz * .8) * 9.);
    dc *= 1. + rip * .035 * exp(-t / 25.) * luz;
    // névoa da distância (o horizonte se perde no céu)
    float nev = 1. - exp(-t / mix(260., 210., esc));
    dc = mix(dc, mix(hex(238, 246, 251), hex(22, 46, 70), esc), clamp(nev * 1.05, 0., 1.));
    c = dc;
  }
  vec2 v = fc / R - .5;
  c *= mix(1. - dot(v, v) * .1, 1. - dot(v, v) * .6, esc);
  return c;
}
