// Maré: a luz do sol (claro) ou da lua (escuro) atravessando a água rasa e desenhando uma rede no fundo (cáusticas).
vec2 vor(vec2 x){
  vec2 n = floor(x), f = fract(x);
  float f1 = 8., f2 = 8.;
  for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++){
    vec2 g = vec2(float(i), float(j));
    vec2 o = .5 + .42 * sin(6.2831 * h22(n + g) + 1.3);
    vec2 r = g + o - f;
    float d = dot(r, r);
    if (d < f1){ f2 = f1; f1 = d; } else if (d < f2) f2 = d;
  }
  return vec2(sqrt(f1), sqrt(f2));
}
float rede(vec2 p, float largura){
  vec2 w = p + .55 * vec2(fbm(p * .55 + 1.7), fbm(p * .55 + 9.2)) + .18 * vec2(sin(p.y * 1.7), cos(p.x * 1.5));
  vec2 v = vor(w);
  float e = v.y - v.x;
  return exp(-e / largura) + .35 * exp(-e / (largura * 4.));
}
vec3 pinta(vec2 fc){
  vec2 p = fc / R.y;
  float esc = T;
  float fundo = clamp(.6 * (p.x / 1.78) + .5 * (1. - p.y) + .3 * (fbm(p * 1.4 + 3.) - .5), 0., 1.);
  vec3 raso  = mix(hex(222, 247, 242), hex(10, 62, 78), esc);
  vec3 medio = mix(hex(120, 220, 226), hex(5, 36, 58), esc);
  vec3 fundoC = mix(hex(30, 146, 200), hex(2, 12, 30), esc);
  vec3 c = mix(raso, medio, smoothstep(0., .55, fundo));
  c = mix(c, fundoC, smoothstep(.45, 1., fundo));
  float rip = fbm(vec2(p.x * 7. + fbm(p * 2.5) * 3., p.y * 18.));
  c *= 1. + (rip - .5) * mix(.08, .12, esc) * (1. - fundo);
  // duas redes (uma grande e uma menor por cima), com as cores levemente separadas
  float s1 = 5.6, s2 = 10.5;
  vec3 k;
  float dd = .012;
  k.r = rede(p * s1 + dd, .045) * .85 + rede(p * s2 + 30. + dd, .04) * .2;
  k.g = rede(p * s1, .045) * .85 + rede(p * s2 + 30., .04) * .2;
  k.b = rede(p * s1 - dd, .045) * .85 + rede(p * s2 + 30. - dd, .04) * .2;
  k *= .3 + 1.05 * smoothstep(.28, .72, fbm(p * 1.1 + 5.));                  // a luz vem em manchas (umas partes mais fortes)
  float forca = mix(1., .3, smoothstep(.25, 1., fundo));
  vec3 luz = mix(hex(255, 255, 255), hex(80, 226, 255), esc);
  c *= 1. - mix(.12, .3, esc) * forca * (1. - clamp(k.g, 0., 1.));            // o resto da areia um pouco na sombra
  c += luz * k * forca * mix(.42, .55, esc);
  vec2 q = fc / R;
  c += mix(hex(255, 255, 255), hex(40, 170, 210), esc) * exp(-length((q - vec2(.02, -.12)) * vec2(1.5, 1.)) / .38) * mix(.22, .16, esc);
  vec2 v = q - .5;
  c *= mix(1. - dot(v, v) * .15, 1. - dot(v, v) * .75, esc);
  return c;
}
