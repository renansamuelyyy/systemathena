// Órbita: o horizonte de um planeta visto de uma nave (câmera em perspectiva), atmosfera em ciano e o sol na borda.
// Escuro: o sol nascendo atrás do planeta (só a borda acesa). Claro: lado do dia, oceano, terra e nuvens.
float h31(vec3 p){ p = fract(p * .1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float vn3(vec3 p){
  vec3 i = floor(p), f = fract(p); vec3 u = f * f * (3. - 2. * f);
  return mix(mix(mix(h31(i), h31(i + vec3(1, 0, 0)), u.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), u.x), u.y),
             mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), u.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), u.x), u.y), u.z);
}
float fbm3(vec3 p){ float a = .5, s = 0.; for (int i = 0; i < 6; i++){ s += a * vn3(p); p = p * 2.03 + vec3(1.7, 9.2, 3.4); a *= .5; } return s; }
vec3 pinta(vec2 fc){
  float esc = T;
  vec2 uv = (vec2(fc.x, R.y - fc.y) - .5 * R) / R.y;          // centro da tela, y para cima
  vec3 ro = vec3(0., 1.16, 0.);
  vec3 f = normalize(vec3(0., -.5, 1.)), r = normalize(cross(vec3(0., 1., 0.), f)), u = cross(f, r);
  vec3 rd = normalize(f * 1.05 + r * uv.x + u * uv.y);
  vec3 L = normalize(esc > .5 ? vec3(.42, -.535, 1.) : vec3(.3, .9, .05));
  // espaço
  vec3 c = mix(mix(hex(26, 80, 146), hex(6, 22, 60), smoothstep(-.1, .5, uv.y)), mix(hex(2, 6, 16), hex(0, 2, 8), smoothstep(-.1, .5, uv.y)), esc);
  float neb = fbm(vec2(uv.x * 1.8 - uv.y * .9, uv.y * 2.4) + 4.);
  c += mix(hex(40, 120, 190), hex(12, 70, 110), esc) * smoothstep(.5, .9, neb) * mix(.18, .3, esc) * smoothstep(-.1, .45, uv.y);
  c += estrelas(fc, 58. * R.y / 2160., .5, R.y / 2160.) * mix(.25, 1., esc) * smoothstep(-.15, .2, uv.y);
  // atmosfera e planeta
  float b = dot(ro, rd), cc = dot(ro, ro) - 1.;
  float disc = b * b - cc;
  float tmin = -b - sqrt(max(disc, 0.));
  // menor distância do raio ao centro (para o brilho da atmosfera por fora)
  float tc = max(-b, 0.);
  float dmin = length(ro + rd * tc);
  vec3 atmC = mix(hex(130, 214, 255), hex(79, 216, 255), esc);
  float sunAng = dot(rd, L);
  if (disc > 0. && tmin > 0.){
    vec3 P = ro + rd * tmin, n = normalize(P);
    vec3 q = n * 7.;
    float tn = fbm3(q * 1.1 + 2.);
    float terra = smoothstep(.505, .525, tn);
    float raso = smoothstep(.47, .505, tn) * (1. - terra);                      // água rasa perto da costa
    vec3 w = q * 2.4 + vec3(fbm3(q * 1.3) * 2.2, fbm3(q * 1.3 + 4.) * 1.2, 0.);
    float nuv = smoothstep(.46, .76, fbm3(w + 7.));
    float fio = smoothstep(.55, .8, fbm3(vec3(w.x * 2.5, w.y * 7., w.z * 2.5) + 5.)) * .55;   // nuvens finas em faixas
    nuv = clamp(nuv * .95 + fio * (1. - nuv), 0., 1.);
    vec3 oceano = mix(hex(6, 38, 92), hex(12, 64, 124), fbm3(q * 4.));
    oceano = mix(oceano, hex(40, 150, 170), raso * .7);
    float tv = fbm3(q * 6. + 3.);
    vec3 terraC = mix(mix(hex(30, 84, 74), hex(64, 118, 98), tv), hex(150, 170, 160), smoothstep(.62, .75, tv) * .5);
    vec3 sup = mix(oceano, terraC, terra);
    sup = mix(sup, hex(246, 250, 255), nuv);
    float dif = dot(n, L);
    float luz = smoothstep(-.08, .3, dif);
    vec3 cor = sup * (luz * 1.1 + .015);
    vec3 H = normalize(L - rd);
    cor += hex(220, 245, 255) * pow(max(dot(n, H), 0.), 120.) * (1. - terra) * (1. - nuv) * 1.2 * luz;
    float fres = pow(1. - max(dot(n, -rd), 0.), 4.);
    cor = mix(cor, atmC * (luz * .95 + .06), clamp(fres * 1.1, 0., .9));
    cor += hex(70, 210, 235) * exp(-abs(dif) / .05) * .35 * esc;               // a linha do amanhecer
    cor += hex(8, 30, 56) * (1. - luz) * .4 * esc * fres;
    c = cor;
  }
  // brilho da atmosfera fora do planeta (camada fina + halo), mais forte do lado do sol
  float alt = dmin - 1.;
  float fora = (disc > 0. && tmin > 0.) ? 0. : 1.;
  vec3 pto = normalize(ro + rd * tc);
  float ladoSol = clamp(dot(pto, L) * .5 + .5, 0., 1.);
  float acesa = mix(.6 + .4 * ladoSol, pow(ladoSol, 3.) * 1.6 + .04, esc);
  c += atmC * (exp(-max(alt, 0.) / .0045) * 1.1 + exp(-max(alt, 0.) / .02) * .35) * acesa * fora;
  // sol
  float sol = pow(max(sunAng, 0.), 9000.) * 4. + pow(max(sunAng, 0.), 600.) * .8 + pow(max(sunAng, 0.), 60.) * .16;
  vec3 sd = rd - L * sunAng;
  sol += exp(-abs(dot(sd, u)) / .0018) * pow(max(sunAng, 0.), 70.) * .9;      // risco da lente
  c += hex(225, 248, 255) * sol * fora * esc;
  c += hex(60, 180, 220) * pow(max(sunAng, 0.), 8.) * .06 * esc;
  vec2 v = fc / R - .5;
  c *= mix(1. - dot(v, v) * .1, 1. - dot(v, v) * .5, esc);
  return c;
}
