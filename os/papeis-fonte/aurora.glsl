// Aurora: uma fita de aurora (verde → ciano → azul) sobre uma cordilheira, refletida num lago calmo.
// Escuro: noite estrelada. Claro: amanhecer gelado, a aurora em tons pastel.
const float MARGEM = .30;
float ridged(float x){
  float s = 0., a = .5, f = 1.;
  for (int i = 0; i < 6; i++){ float n = 1. - abs(2. * n1(x * f + float(i) * 1.7) - 1.); s += a * n * n; f *= 2.13; a *= .47; }
  return s;
}
float ridgedSuave(float x){
  float s = 0., a = .5, f = 1.;
  for (int i = 0; i < 3; i++){ float n = 1. - abs(2. * n1(x * f + float(i) * 1.7) - 1.); s += a * n * n; f *= 2.13; a *= .47; }
  return s;
}
float cumeSuave(float x, float j){
  float amp = j == 0. ? .44 : j == 1. ? .25 : .1;
  float fr = j == 0. ? .85 : j == 1. ? 1.5 : 2.6;
  float env = .55 + .45 * smoothstep(.2, .8, fbm1(x * .35 + j * 2.1));
  return MARGEM + amp * env * ridgedSuave(x * fr + j * 7.31) - .012 * j;
}
float cume(float x, float j){
  float amp = j == 0. ? .44 : j == 1. ? .25 : .1;
  float fr = j == 0. ? .85 : j == 1. ? 1.5 : 2.6;
  float env = .55 + .45 * smoothstep(.2, .8, fbm1(x * .35 + j * 2.1));
  return MARGEM + amp * env * ridged(x * fr + j * 7.31) - .012 * j;
}
vec3 ceu(vec2 p, float esc){
  vec3 topo = mix(hex(138, 190, 232), hex(1, 5, 14), esc);
  vec3 meio = mix(hex(200, 228, 247), hex(4, 14, 28), esc);
  vec3 hor  = mix(hex(246, 250, 252), hex(6, 25, 40), esc);
  float t = clamp((p.y - MARGEM) / (1. - MARGEM), 0., 1.);
  vec3 c = mix(hor, meio, smoothstep(0., .3, t));
  return mix(c, topo, smoothstep(.25, 1., t));
}
vec3 aurora(vec2 p, float esc){
  vec3 aur = vec3(0.);
  for (int i = 0; i < 2; i++){
    float fi = float(i);
    float x = p.x;
    // a fita sobe da esquerda para a direita, com uma dobra larga
    float base = .43 + .2 * smoothstep(.0, 1.78, x) + .06 * sin(x * 2.3 + 1.2 + fi * 2.4) + .05 * (fbm1(x * 1.6 + fi * 9.) - .5) + fi * .1;
    float dy = p.y - base;
    float alt = .05 + .1 * pow(fbm1(x * 2.6 + fi * 7.1), 1.5);
    float corpo = exp(-max(dy, 0.) / alt) * smoothstep(-.007, .002, dy);
    float pe = exp(-abs(dy - .003) / .007) * .42;
    float halo = exp(-abs(dy) / .045) * .1;
    float raio = fbm(vec2(x * 26. + fi * 13., p.y * 1.2 + x * 2.));
    raio = mix(.5, 1.25, smoothstep(.3, .72, raio));
    raio = mix(raio, 1., (1. - esc) * .5);
    float env = smoothstep(.22, .62, fbm1(x * 1.3 + fi * 3.7 + 1.)) * (i == 0 ? 1. : .5);
    env *= smoothstep(-.1, .25, x) * smoothstep(1.95, 1.5, x);
    float I = ((corpo + pe) * raio + halo) * env;
    vec3 cor = mix(hex(130, 255, 200), hex(79, 255, 176), smoothstep(0., .008, dy));
    cor = mix(cor, hex(79, 216, 255), smoothstep(.015, .08, dy));
    cor = mix(cor, hex(22, 70, 170), smoothstep(.05, .15, dy));
    aur += cor * I;
  }
  return aur;
}
vec3 cena(vec2 p, vec2 fc, float esc, bool reflexo){
  float px = 1. / R.y;
  vec3 c = ceu(p, esc);
  float ruido = reflexo ? 0. : 1.;
  c += estrelas(fc, 62. * R.y / 2160., .5, R.y / 2160.) * esc * smoothstep(MARGEM + .05, .75, p.y) * .95 * ruido;
  vec3 a = aurora(p, esc);
  float al = clamp(dot(a, vec3(.4)), 0., 1.);
  vec3 pastel = mix(hex(160, 240, 214), hex(160, 220, 248), smoothstep(.55, .8, p.y));
  c = esc > .5 ? c + a * 1.25 : mix(c, pastel, clamp(al * 1.1, 0., .85));
  c += hex(30, 140, 120) * exp(-max(p.y - MARGEM, 0.) / .06) * .06 * esc;     // o horizonte clareado pela aurora
  vec3 hor = mix(hex(240, 247, 252), hex(10, 36, 52), esc);
  for (int j = 0; j < 3; j++){
    float fj = float(j), prof = fj / 2.;
    float h = cume(p.x, fj);
    float cob = 1. - smoothstep(h - px * 1.1, h + px * 1.1, p.y);
    if (cob <= 0. || p.y < MARGEM - .02) continue;
    float d = h - p.y;
    vec3 mc = mix(mix(hex(170, 196, 218), hex(84, 114, 142), prof), mix(hex(12, 32, 48), hex(4, 12, 20), prof), esc);
    float incl = (cumeSuave(p.x + .004, fj) - cumeSuave(p.x - .004, fj)) / .008;
    mc *= 1. + clamp(-incl, -1.5, 1.5) * mix(.16, .22, esc) * exp(-d / .06);    // uma face iluminada, a outra na sombra
    // neve nos picos (claro) / brilho fraco da aurora (escuro)
    float neve = smoothstep(.02, .0, d) * smoothstep(MARGEM + .08, MARGEM + .16, p.y) * (1. - prof);
    mc = mix(mc, mix(hex(250, 252, 255), hex(70, 140, 150), esc), neve * mix(.75, .25, esc) * clamp(.5 - incl * .6, 0., 1.));
    float nev = smoothstep(.0, .07, d) * (.55 - prof * .35);
    mc = mix(mc, mix(hex(234, 244, 251), hex(10, 34, 48), esc), nev);
    mc = mix(mc, hor, (1. - prof) * .3);
    c = mix(c, mc, cob);
  }
  return c;
}
vec3 pinta(vec2 fc){
  vec2 p = vec2(fc.x / R.y, 1. - fc.y / R.y);
  float esc = T;
  vec3 c;
  if (p.y > MARGEM) c = cena(p, fc, esc, false);
  else {
    float prof = (MARGEM - p.y) / MARGEM;
    float onda = fbm(vec2(p.x * 3., p.y * 140. / (1. + prof * 2.)));
    vec2 q = vec2(p.x + (onda - .5) * .012 * prof, 2. * MARGEM - p.y + (onda - .5) * .004 * prof);
    c = cena(q, vec2(q.x * R.y, (1. - q.y) * R.y), esc, true);
    c = mix(c, mix(hex(120, 170, 205), hex(2, 8, 16), esc), .1 + prof * mix(.3, .4, esc));
    c *= .92 + .16 * smoothstep(.45, .75, onda) * (1. - prof * .5);           // brilho das ondinhas
    c = mix(c, mix(vec3(1.), hex(60, 160, 150), esc), exp(-(MARGEM - p.y) / .0012) * .25);
  }
  vec2 q = fc / R - .5;
  c *= mix(1. - dot(q, q) * .1, 1. - dot(q, q) * .55, esc);
  return c;
}
