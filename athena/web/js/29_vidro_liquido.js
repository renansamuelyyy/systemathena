/* Athena System · Vidro líquido ("Liquid Glass").
 *
 * O vidro de verdade não só desfoca: ele é uma lente. Perto da borda a superfície curva e o que está atrás entorta,
 * se estica e se separa um pouco nas cores (aberração cromática); no meio fica limpo. Aqui isso é feito com um filtro
 * SVG aplicado ao que está atrás do elemento (backdrop-filter: url(#…)), com um "mapa de deslocamento" desenhado
 * por nós para o tamanho e o raio exatos de cada superfície:
 *
 *   distância até a borda (SDF do retângulo arredondado)  →  direção (normal da borda) × força (perfil da lente)
 *   → canal R = deslocamento em x, canal G = deslocamento em y  →  feDisplacementMap (3×, um por cor)
 *
 * O brilho das bordas (a luz batendo no vidro) é CSS puro (sombras internas), então aparece em qualquer navegador.
 * A refração só aparece onde o navegador aceita filtro SVG no backdrop-filter (Chrome/Chromium). Onde não aceita
 * (WebKitGTK, Firefox), o vidro fica desfocado + brilho, sem quebrar nada. Mapas e filtros ficam em cache por tamanho.
 *
 * Também serve como "espelho" (para as barras do sistema instalado, que são janelas separadas e não enxergam o que
 * está atrás): a própria página desenha o papel de parede alinhado com a tela e passa a lente nele (filter normal,
 * que o WebKitGTK aceita). Como as janelas não entram embaixo das barras (struts), atrás delas sempre está o fundo.
 */
;(function () {
  'use strict';
  if (window.VidroLiquido) return;

  const NS = 'http://www.w3.org/2000/svg';
  const ua = navigator.userAgent;
  // filtro SVG no backdrop-filter: só o Chromium desenha (o WebKit aceita a sintaxe e ignora)
  const SUPORTA = /Chrome\/\d+/.test(ua) && !/Edg\/1[0-6]\d\./.test(ua) && CSS.supports('backdrop-filter', 'url(#a)');
  const reduzir = () => document.documentElement.classList.contains('lg-sem-refracao') ||
    (window.matchMedia && matchMedia('(prefers-reduced-transparency: reduce)').matches);

  let defs = null;
  function caixaSvg() {
    if (defs && defs.isConnected) return defs;
    const svg = document.createElementNS(NS, 'svg');
    svg.setAttribute('aria-hidden', 'true');
    svg.setAttribute('width', '0'); svg.setAttribute('height', '0');
    svg.style.cssText = 'position:absolute;width:0;height:0;overflow:hidden;pointer-events:none';
    defs = document.createElementNS(NS, 'defs');
    svg.appendChild(defs);
    (document.body || document.documentElement).appendChild(svg);
    return defs;
  }

  // ------------------------------------------------------------------ mapa de deslocamento
  // perfil da lente: 1 na borda, 0 onde a curva termina. Bem forte rente à borda (como o vidro grosso da Apple)
  // e caindo suave até o meio — o "meio limpo" é o que faz parecer vidro e não água.
  const perfil = (t) => { const u = 1 - t; return u * u * (3 - 2 * u) * (0.55 + 0.45 * u); };
  const mapas = new Map();
  function mapa(w, h, raio, borda) {
    // resolução do mapa: a borda precisa de pelo menos ~7 px no mapa; o resto é esticado pelo feImage (suave)
    let k = Math.min(1, 300 / Math.max(w, h));
    k = Math.min(1, Math.max(k, 7 / borda));
    const mw = Math.max(2, Math.round(w * k)), mh = Math.max(2, Math.round(h * k));
    const chave = `${mw}x${mh}:${Math.round(raio * k)}:${Math.round(borda * k)}`;
    const pronto = mapas.get(chave);
    if (pronto) return pronto;
    const c = document.createElement('canvas');
    c.width = mw; c.height = mh;
    const g = c.getContext('2d');
    const img = g.createImageData(mw, mh), px = img.data;
    const r = Math.min(raio, w / 2, h / 2);
    const rn = Math.max(r, Math.min(borda, w / 2, h / 2));   // raio usado só para a direção (cantos retos viram curva suave)
    const hw = w / 2, hh = h / 2;
    for (let j = 0; j < mh; j++) {
      const py = (j + 0.5) / k - hh, ay = Math.abs(py), sy = py < 0 ? -1 : 1;
      for (let i = 0; i < mw; i++) {
        const pxx = (i + 0.5) / k - hw, ax = Math.abs(pxx), sx = pxx < 0 ? -1 : 1;
        // distância até a borda (por dentro), com o raio de verdade
        const qx = ax - (hw - r), qy = ay - (hh - r);
        let d;
        if (qx > 0 && qy > 0) d = r - Math.hypot(qx, qy);
        else d = Math.min(hw - ax, hh - ay);
        let nx = 0, ny = 0;
        // direção: normal da borda (para fora), com o raio suavizado
        const ux = ax - (hw - rn), uy = ay - (hh - rn);
        if (ux > 0 && uy > 0) { const l = Math.hypot(ux, uy) || 1; nx = sx * ux / l; ny = sy * uy / l; }
        else if (hw - ax < hh - ay) nx = sx; else ny = sy;
        let m = 0;
        if (d >= 0 && d < borda) m = perfil(d / borda);
        else if (d < 0) m = 1;   // fora (canto): o elemento corta, mas o valor fica contínuo
        const o = (j * mw + i) * 4;
        // amostra para DENTRO: a borda mostra o que está mais para o meio, esticado (efeito lente)
        px[o] = 128 - nx * m * 127;
        px[o + 1] = 128 - ny * m * 127;
        px[o + 2] = Math.round(m * 255);    // azul = quanto de curva (usado pelo brilho do espelho)
        px[o + 3] = 255;
      }
    }
    g.putImageData(img, 0, 0);
    const url = c.toDataURL('image/png');
    mapas.set(chave, url);
    if (mapas.size > 80) mapas.delete(mapas.keys().next().value);
    return url;
  }

  // ------------------------------------------------------------------ filtro SVG
  const filtros = new Map();
  let seq = 0;
  /**
   * filtro(w, h, raio, opcoes) → id do <filter> (criado uma vez por tamanho/opções)
   * opcoes: borda (largura da curva, px), forca (deslocamento máximo, px), cromatica (0..1: separação das cores)
   */
  function filtro(w, h, raio, o = {}) {
    w = Math.max(1, Math.round(w)); h = Math.max(1, Math.round(h)); raio = Math.round(raio);
    const borda = Math.max(6, Math.min(o.borda ?? Math.min(26, Math.max(10, Math.min(w, h) * 0.34)), Math.min(w, h) / 2));
    const forca = o.forca ?? Math.min(38, Math.max(14, Math.min(w, h) * 0.5));
    const crom = o.cromatica ?? 0.09;
    const chave = `${w}x${h}:${raio}:${borda.toFixed(1)}:${forca.toFixed(1)}:${crom}`;
    let id = filtros.get(chave);
    if (id && document.getElementById(id)) return id;
    id = 'lg-' + (++seq).toString(36);
    const f = document.createElementNS(NS, 'filter');
    f.setAttribute('id', id);
    for (const [a, v] of Object.entries({ x: 0, y: 0, width: w, height: h, filterUnits: 'userSpaceOnUse', primitiveUnits: 'userSpaceOnUse', 'color-interpolation-filters': 'sRGB' })) f.setAttribute(a, v);
    const href = mapa(w, h, raio, borda);
    const camadas = crom > 0
      ? [['R', forca, '1 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 1 0'], ['G', forca * (1 - crom), '0 0 0 0 0  0 1 0 0 0  0 0 0 0 0  0 0 0 1 0'], ['B', forca * (1 - 2 * crom), '0 0 0 0 0  0 0 0 0 0  0 0 1 0 0  0 0 0 1 0']]
      : [['T', forca, null]];
    let s = `<feImage href="${href}" x="0" y="0" width="${w}" height="${h}" preserveAspectRatio="none" result="mapa"/>`;
    for (const [n, esc, cm] of camadas) {
      s += `<feDisplacementMap in="SourceGraphic" in2="mapa" scale="${esc.toFixed(2)}" xChannelSelector="R" yChannelSelector="G" result="d${n}"/>`;
      if (cm) s += `<feColorMatrix in="d${n}" type="matrix" values="${cm}" result="c${n}"/>`;
    }
    if (crom > 0) s += `<feBlend in="cR" in2="cG" mode="screen" result="rg"/><feBlend in="rg" in2="cB" mode="screen"/>`;
    f.innerHTML = s;
    caixaSvg().appendChild(f);
    filtros.set(chave, id);
    // limpa filtros velhos (tamanhos que não existem mais), mantendo os recentes
    if (filtros.size > 90) { const [k0, id0] = filtros.entries().next().value; filtros.delete(k0); document.getElementById(id0)?.remove(); }
    return id;
  }

  // ------------------------------------------------------------------ aplicar num elemento
  const PADRAO = { desfoque: 2.2, saturacao: 1.7, brilho: 1.04 };
  function valorBackdrop(w, h, raio, o = {}) {
    const d = o.desfoque ?? PADRAO.desfoque, s = o.saturacao ?? PADRAO.saturacao, b = o.brilho ?? PADRAO.brilho;
    const base = `blur(${d}px) saturate(${s}) brightness(${b})`;
    if (!SUPORTA || reduzir() || w < 8 || h < 8) return `blur(${Math.max(d * 4, 14)}px) saturate(${s})`;
    return `url(#${filtro(w, h, raio, o)}) ${base}`;
  }

  const ligados = new Map();
  let obs = null;
  function observador() {
    if (obs) return obs;
    obs = new ResizeObserver((ents) => { for (const e of ents) { const l = ligados.get(e.target); if (l) l.agendar(); } });
    return obs;
  }
  /**
   * aplicar(el, opcoes) → { atualizar(), soltar() }
   * O raio vem do CSS do elemento (border-radius) se não for dado. Acompanha mudanças de tamanho.
   */
  function aplicar(el, o = {}) {
    if (ligados.has(el)) { const l = ligados.get(el); l.o = { ...l.o, ...o }; l.atualizar(); return l; }
    let quadro = 0, ultimo = '';
    const l = {
      o,
      atualizar() {
        quadro = 0;
        const w = el.offsetWidth, h = el.offsetHeight;
        if (!w || !h) return;
        const raio = l.o.raio ?? (parseFloat(getComputedStyle(el).borderTopLeftRadius) || 0);
        const v = valorBackdrop(w, h, raio, l.o);
        if (v !== ultimo) { ultimo = v; el.style.backdropFilter = v; el.style.webkitBackdropFilter = v; }
      },
      agendar() { if (!quadro) quadro = requestAnimationFrame(l.atualizar); },
      soltar() { cancelAnimationFrame(quadro); ligados.delete(el); obs && obs.unobserve(el); el.style.backdropFilter = ''; el.style.webkitBackdropFilter = ''; },
    };
    ligados.set(el, l);
    observador().observe(el);
    l.atualizar();
    return l;
  }

  // ------------------------------------------------------------------ modo espelho (sem acesso ao que está atrás)
  /**
   * espelho(el, { url, tela: {largura, altura}, pos: {x, y}, raio })
   * Cria dentro de el uma camada com o papel de parede na posição certa da tela e passa a lente nela (filter, não
   * backdrop). Chame de novo com outra pos/tamanho para atualizar.
   */
  function espelho(el, o) {
    // dois níveis: o de fora recorta (cantos arredondados), o de dentro tem o filtro (o filtro não respeita o próprio raio)
    let c = el.querySelector(':scope > .lg-espelho');
    if (!c) {
      c = document.createElement('i'); c.className = 'lg-espelho'; c.setAttribute('aria-hidden', 'true');
      c.appendChild(document.createElement('i'));
      el.prepend(c);
    }
    const w = el.offsetWidth, h = el.offsetHeight;
    const raio = o.raio ?? (parseFloat(getComputedStyle(el).borderTopLeftRadius) || 0);
    const blur = o.desfoque ?? PADRAO.desfoque;
    // com a lente, a imagem tem o tamanho exato da peça (o mapa da lente é desse tamanho); sem lente (vidro fosco ou
    // cristal, desfoque grande) ela sobra para fora, senão o desfoque puxa "nada" da borda e escurece a beirada
    const lente = o.lente !== false && !reduzir();
    const m = lente ? 0 : Math.ceil(blur * 2.5);
    Object.assign(c.style, { position: 'absolute', inset: '0', borderRadius: raio + 'px', zIndex: '-1', pointerEvents: 'none', overflow: 'hidden', display: 'block' });
    Object.assign(c.firstChild.style, {
      position: 'absolute', inset: -m + 'px', display: 'block',
      backgroundImage: `url("${o.url}")`, backgroundSize: `${o.tela.largura}px ${o.tela.altura}px`,
      backgroundPosition: `${-o.pos.x + m}px ${-o.pos.y + m}px`, backgroundRepeat: 'no-repeat',
      filter: (lente ? `url(#${filtro(w, h, raio, o)}) ` : '') + `blur(${blur}px) saturate(${o.saturacao ?? PADRAO.saturacao}) brightness(${o.brilho ?? PADRAO.brilho})`,
    });
    return c;
  }

  window.VidroLiquido = { suporta: SUPORTA, filtro, mapa, aplicar, espelho, valorBackdrop, _ligados: ligados };
})();
