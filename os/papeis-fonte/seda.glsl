// Seda: um tecido fluindo em dobras largas, com brilho de cetim. Claro: seda branca e gelo. Escuro: seda azul-noite com brilho ciano.
float altura(vec2 p){
  float a = -.48;
  vec2 q = mat2(cos(a), -sin(a), sin(a), cos(a)) * p;
  float w = (vnoise(q * .45 + 3.) - .5) * 2.4 + (vnoise(q * 1.05 + 9.) - .5) * .7;   // deformação lisa (só baixa frequência)
  float x = q.x + w * .55 + .35 * sin(q.y * 1.15 + .4);
  float h = sin(x * 2.4) * .6;                                               // as dobras principais
  h += sin(x * 1.1 + q.y * .55 + 1.3) * .5;                                  // ondulação larga
  h += sin(x * 4.6 + q.y * .9 + w * 1.6 + 2.) * .12;                         // dobrinhas
  return h;
}
vec3 pinta(vec2 fc){
  vec2 p = vec2(fc.x / R.y, 1. - fc.y / R.y) * 2.6;
  float esc = T, e = 1.5 / R.y;
  float h = altura(p);
  float hx = (altura(p + vec2(e, 0.)) - altura(p - vec2(e, 0.))) / (2. * e);
  float hy = (altura(p + vec2(0., e)) - altura(p - vec2(0., e))) / (2. * e);
  vec3 n = normalize(vec3(-hx * .42, -hy * .42, 1.));
  vec3 L = normalize(vec3(-.55, .62, .55));
  vec3 V = vec3(0., 0., 1.);
  float dif = max((dot(n, L) + .35) / 1.35, 0.);
  vec3 H = normalize(L + V);
  float esp = pow(max(dot(n, H), 0.), 60.) * .7 + pow(max(dot(n, H), 0.), 260.) * .6;
  float brilho = pow(max(dot(n, H), 0.), 8.);
  float fres = pow(1. - max(dot(n, V), 0.), 2.);
  float vale = smoothstep(-1.2, .9, h);                                       // as dobras de baixo ficam na sombra
  vec3 fundoC = mix(hex(94, 150, 194), hex(1, 6, 16), esc);
  vec3 meio = mix(hex(196, 222, 242), hex(10, 40, 72), esc);
  vec3 alto = mix(hex(250, 252, 255), hex(30, 110, 160), esc);
  vec3 c = mix(fundoC, meio, smoothstep(.05, .6, dif * (.55 + .45 * vale)));
  c = mix(c, alto, smoothstep(.55, 1., dif) * .8);
  c += mix(hex(255, 255, 255), hex(79, 216, 255), esc) * (esp * mix(.55, .9, esc) + brilho * mix(.12, .22, esc));
  c += mix(hex(120, 200, 240), hex(20, 120, 170), esc) * fres * .25;
  // um véu de cor ao longo da diagonal (ciano / verde-água) para dar profundidade
  vec2 q = fc / R;
  float diag = q.x * .7 + (1. - q.y) * .5;
  c *= mix(vec3(1.), mix(hex(200, 240, 248), hex(70, 255, 200), esc) / mix(hex(230, 240, 248), hex(110, 255, 200), esc), .0);
  c = mix(c, c * mix(hex(232, 250, 252), hex(40, 160, 170), esc) * mix(1.06, 2.2, esc), smoothstep(.5, 1.1, diag) * .5);
  vec2 v = q - .5;
  c *= mix(1. - dot(v, v) * .18, 1. - dot(v, v) * .7, esc);
  return c;
}
