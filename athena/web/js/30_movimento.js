// Athena · movimento: molas no estilo macOS para tudo que se mexe (Configurações e shell).
// As curvas vêm do 30_movimento.css (--m-suave, --m-viva, --m-quica, --m-rapida, --m-lenta: linear() gerado de um
// oscilador amortecido). Aqui: animar com a Web Animations API (roda no compositor: só transform e opacity),
// molas numéricas para o que segue o mouse (a doca) e FLIP para mudar de lugar sem layout por quadro.
(function () {
  'use strict';
  const RESERVA = {
    suave: ['cubic-bezier(.2, .9, .25, 1)', 0.616], viva: ['cubic-bezier(.25, 1.1, .4, 1)', 0.52], quica: ['cubic-bezier(.3, 1.45, .45, 1)', 0.669],
    rapida: ['cubic-bezier(.25, .95, .3, 1)', 0.268], lenta: ['cubic-bezier(.2, .9, .2, 1)', 0.612], sai: ['cubic-bezier(.3, .3, .6, 1)', 0.2],
  };
  // parâmetros físicos (resposta em s, amortecimento) — os mesmos do gerador das curvas
  const FISICA = { suave: [0.45, 1], viva: [0.4, 0.8], quica: [0.42, 0.62], rapida: [0.28, 0.9], lenta: [0.6, 0.92] };
  const cache = {};
  const reduzido = () => !!(window.matchMedia && matchMedia('(prefers-reduced-motion: reduce)').matches);

  /** curva e duração (ms) de uma mola, lidas do CSS (fonte única) */
  function mola(nome) {
    if (cache[nome]) return cache[nome];
    const cs = getComputedStyle(document.documentElement);
    const curva = cs.getPropertyValue('--m-' + nome).trim() || (RESERVA[nome] || RESERVA.viva)[0];
    const d = parseFloat(cs.getPropertyValue('--m-' + nome + '-d')) || (RESERVA[nome] || RESERVA.viva)[1];
    const r = { curva, ms: Math.round(d * 1000) };
    if (cs.getPropertyValue('--m-' + nome)) cache[nome] = r;
    return r;
  }

  /** anima com a curva de uma mola. quadros: keyframes da WAAPI (só transform/opacity). */
  function animar(el, quadros, o = {}) {
    if (!el || !el.animate) return null;
    const m = mola(o.mola || 'viva');
    const ms = reduzido() ? 1 : (o.ms != null ? o.ms : m.ms);
    try {
      return el.animate(quadros, { duration: ms, easing: o.curva || m.curva, delay: reduzido() ? 0 : (o.atraso || 0), fill: o.preencher || 'none', composite: o.composite || 'replace', ...(o.pseudo ? { pseudoElement: o.pseudo } : {}) });
    } catch (_) {
      return el.animate(quadros, { duration: ms, easing: RESERVA.viva[0], delay: o.atraso || 0, fill: o.preencher || 'none' });
    }
  }

  /** a mesma coisa em vários elementos, um pouco depois do outro (cascata) */
  function escalonar(els, quadros, o = {}) {
    const passo = o.passo != null ? o.passo : 14, max = o.max != null ? o.max : 220;
    return [...els].map((el, i) => animar(el, quadros, { ...o, atraso: (o.atraso || 0) + Math.min(max, i * passo), preencher: 'backwards' }));
  }

  /** FLIP: o elemento já está no lugar novo; "antes" é o retângulo de antes. Anima a diferença até zero. */
  function flip(el, antes, o = {}) {
    if (!el || !antes) return null;
    const r = el.getBoundingClientRect();
    if (!r.width || !r.height) return null;
    const dx = antes.left - r.left, dy = antes.top - r.top;
    const sx = o.escala === false ? 1 : antes.width / r.width, sy = o.escala === false ? 1 : antes.height / r.height;
    if (Math.abs(dx) < 0.5 && Math.abs(dy) < 0.5 && Math.abs(sx - 1) < 0.005 && Math.abs(sy - 1) < 0.005) return null;
    el.style.transformOrigin = '0 0';
    return animar(el, [{ transform: `translate(${dx}px, ${dy}px) scale(${sx}, ${sy})` }, { transform: 'none' }], { mola: o.mola || 'viva' });
  }

  /** mola numérica (para o que segue o ponteiro): x'' = -k(x - alvo) - c·x', passos fixos de 1/240 s */
  class Mola {
    constructor(valor = 0, nome = 'viva') {
      const [resp, z] = Array.isArray(nome) ? nome : (FISICA[nome] || FISICA.viva);
      const w = 2 * Math.PI / resp;
      this.k = w * w; this.c = 2 * z * w;
      this.x = valor; this.v = 0; this.alvo = valor;
    }
    /** troca a "dureza" da mola sem perder posição e velocidade */
    ajustar(nome) { const [resp, z] = Array.isArray(nome) ? nome : (FISICA[nome] || FISICA.viva); const w = 2 * Math.PI / resp; this.k = w * w; this.c = 2 * z * w; return this; }
    passo(dt) {
      if (reduzido()) { this.x = this.alvo; this.v = 0; return false; }
      let t = Math.min(dt, 0.064);
      const h = 1 / 240;
      while (t > 1e-6) {
        const s = Math.min(h, t);
        const a = -this.k * (this.x - this.alvo) - this.c * this.v;
        this.v += a * s; this.x += this.v * s;
        t -= s;
      }
      const parado = Math.abs(this.x - this.alvo) < 1e-3 && Math.abs(this.v) < 1e-2;
      if (parado) { this.x = this.alvo; this.v = 0; }
      return !parado;
    }
  }

  /** um laço rAF que roda enquanto a função pedir (devolve true = ainda mexendo) */
  function laco(fn) {
    let raf = 0, ultimo = 0;
    const quadro = (t) => {
      const dt = ultimo ? (t - ultimo) / 1000 : 1 / 120;
      ultimo = t;
      if (fn(dt)) raf = requestAnimationFrame(quadro); else { raf = 0; ultimo = 0; }
    };
    return { acordar() { if (!raf) raf = requestAnimationFrame(quadro); }, parar() { cancelAnimationFrame(raf); raf = 0; ultimo = 0; }, get rodando() { return !!raf; } };
  }

  /** troca de tema/estado com fade cruzado do compositor (View Transitions), quando o navegador tem */
  function transicao(fn) {
    if (reduzido() || !document.startViewTransition || document.visibilityState !== 'visible') { fn(); return null; }
    try {
      const t = document.startViewTransition(fn);
      // uma transição nova "pula" a anterior: isso não é erro (as promessas rejeitam, então engolimos)
      for (const k of ['ready', 'finished', 'updateCallbackDone']) if (t[k] && t[k].catch) t[k].catch(() => {});
      return t;
    } catch (_) { fn(); return null; }
  }

  /** "aperto" macOS: encolhe ao apertar, volta com mola ao soltar (só transform) */
  function apertavel(raiz, seletor, o = {}) {
    const fator = o.fator || 0.94;
    raiz.addEventListener('pointerdown', (e) => {
      if (e.button !== 0) return;
      const el = e.target.closest(seletor); if (!el || el.disabled) return;
      const alvo = o.alvo ? (el.querySelector(o.alvo) || el) : el;
      if (alvo._aperto) alvo._aperto.cancel();
      // "add": soma a escala ao transform que o elemento já tem (giro da esfera, ampliação da doca)
      alvo._aperto = animar(alvo, [{ transform: 'scale(1)' }, { transform: `scale(${fator})` }], { mola: 'rapida', preencher: 'forwards', composite: 'add' });
      const soltar = () => {
        removeEventListener('pointerup', soltar, true); removeEventListener('pointercancel', soltar, true);
        const a = animar(alvo, [{ transform: `scale(${fator})` }, { transform: 'scale(1)' }], { mola: 'quica', composite: 'add' });
        if (alvo._aperto) alvo._aperto.cancel();
        alvo._aperto = a;
      };
      addEventListener('pointerup', soltar, true); addEventListener('pointercancel', soltar, true);
    });
  }

  // ===================================================================== onde foi o último clique
  // Tudo que abre por causa de um clique (menu, alerta, pop-over) nasce desse ponto e volta para ele ao fechar.
  const ponto = { x: innerWidth / 2, y: innerHeight / 2, t: 0 };
  addEventListener('pointerdown', (e) => { ponto.x = e.clientX; ponto.y = e.clientY; ponto.t = performance.now(); }, true);
  addEventListener('contextmenu', (e) => { ponto.x = e.clientX; ponto.y = e.clientY; ponto.t = performance.now(); }, true);
  const pontoRecente = (ms = 1500) => performance.now() - ponto.t < ms ? { x: ponto.x, y: ponto.y } : null;
  function origemEm(el, de) {
    const r = el.getBoundingClientRect();
    const p = de || pontoRecente() || { x: r.left + r.width / 2, y: r.top + r.height / 2 };
    // o ponto fica dentro do elemento (ou na borda mais perto): a escala sai "de lá"
    const ox = Math.max(0, Math.min(r.width, p.x - r.left)), oy = Math.max(0, Math.min(r.height, p.y - r.top));
    return `${ox.toFixed(1)}px ${oy.toFixed(1)}px`;
  }
  /** aparece crescendo a partir do ponto do clique (ou de `o.de` = {x, y} na tela da página) */
  function surgir(el, o = {}) {
    if (!el) return null;
    el.style.transformOrigin = origemEm(el, o.de);
    el._mvOrigem = el.style.transformOrigin;
    return animar(el, [{ transform: `scale(${o.de0 || 0.2})`, opacity: 0 }, { transform: 'none', opacity: 1 }], { mola: o.mola || 'viva', atraso: o.atraso });
  }
  /** volta para o ponto de onde nasceu e some; devolve uma promessa que termina quando sumiu */
  function recolher(el, o = {}) {
    if (!el) return Promise.resolve();
    if (o.para) el.style.transformOrigin = origemEm(el, o.para);
    else if (el._mvOrigem) el.style.transformOrigin = el._mvOrigem;
    const a = animar(el, [{ transform: 'none', opacity: 1 }, { transform: 'scale(.3)', opacity: 0 }], { ms: o.ms || 190, curva: 'cubic-bezier(.4, 0, .7, .2)', preencher: 'forwards' });
    return a ? a.finished.catch(() => {}) : Promise.resolve();
  }

  // ===================================================================== brilho: a luz que corre pela borda do vidro
  // Um ponto de luz preso à borda (máscara em anel) que segue o ponteiro com mola. Só o transform/opacity do ponto
  // muda a cada quadro; a máscara e o degradê são desenhados uma vez (compositor).
  const brilhos = new Set();
  let mouse = null, laçoBrilho = null;
  function brilho(el, o = {}) {
    if (!el || el._mvBrilho || reduzido()) return el && el._mvBrilho;
    if (getComputedStyle(el).position === 'static') el.style.position = 'relative';
    const anel = document.createElement('span');
    anel.className = 'mv-brilho' + (o.classe ? ' ' + o.classe : '');
    anel.setAttribute('aria-hidden', 'true');
    anel.innerHTML = '<i></i>';
    if (o.borda) anel.style.setProperty('--mv-borda', o.borda + 'px');
    if (o.tam) anel.style.setProperty('--mv-tam', o.tam + 'px');
    el.appendChild(anel);
    // e um reflexo bem fraco por dentro do vidro (o "volume" da luz), que anda junto
    const halo = document.createElement('span');
    halo.className = 'mv-halo'; halo.setAttribute('aria-hidden', 'true'); halo.innerHTML = '<i></i>';
    if (o.halo === false) halo.hidden = true;
    el.appendChild(halo);
    if (getComputedStyle(el).isolation !== 'isolate') el.style.isolation = 'isolate';   // o halo fica atrás do conteúdo
    const b = { el, anel, halo: halo.firstChild, luz: anel.firstChild, x: new Mola(0, 'viva'), y: new Mola(0, 'viva'), a: new Mola(0, 'suave'), alcance: o.alcance || 140, forca: o.forca || 1, iniciado: false };
    el._mvBrilho = b;
    brilhos.add(b);
    if (!laçoBrilho) laçoBrilho = laco(quadroBrilho);
    return b;
  }
  function quadroBrilho(dt) {
    let mexendo = false;
    for (const b of brilhos) {
      if (!b.el.isConnected) { brilhos.delete(b); continue; }
      const r = b.el.getBoundingClientRect();
      if (!r.width) continue;
      if (mouse) {
        // o ponto mais perto do ponteiro na borda: a luz encosta no lado de onde ela vem
        const cx = Math.max(r.left, Math.min(r.right, mouse.x)), cy = Math.max(r.top, Math.min(r.bottom, mouse.y));
        const fora = Math.hypot(mouse.x - cx, mouse.y - cy);
        const dentro = mouse.x >= r.left && mouse.x <= r.right && mouse.y >= r.top && mouse.y <= r.bottom;
        b.x.alvo = (dentro ? mouse.x : cx) - r.left; b.y.alvo = (dentro ? mouse.y : cy) - r.top;
        b.a.alvo = b.forca * (dentro ? 1 : Math.max(0, 1 - fora / b.alcance) * 0.75);
        if (!b.iniciado) { b.x.x = b.x.alvo; b.y.x = b.y.alvo; b.iniciado = true; }
      } else b.a.alvo = 0;
      const m1 = b.x.passo(dt), m2 = b.y.passo(dt), m3 = b.a.passo(dt);
      const tr = `translate(${b.x.x.toFixed(1)}px, ${b.y.x.toFixed(1)}px)`, op = Math.max(0, b.a.x).toFixed(3);
      b.luz.style.transform = tr; b.luz.style.opacity = op;
      b.halo.style.transform = tr; b.halo.style.opacity = op;
      mexendo = mexendo || m1 || m2 || m3;
    }
    return mexendo;
  }
  addEventListener('pointermove', (e) => { mouse = { x: e.clientX, y: e.clientY }; laçoBrilho && laçoBrilho.acordar(); }, { passive: true });
  document.addEventListener('pointerleave', () => { mouse = null; laçoBrilho && laçoBrilho.acordar(); });
  addEventListener('blur', () => { mouse = null; laçoBrilho && laçoBrilho.acordar(); });
  /** uma passada de luz pela borda (quando algo de vidro acaba de aparecer) */
  brilho.varrer = (el, o = {}) => {
    const b = el && (el._mvBrilho || brilho(el));
    if (!b || reduzido()) return;
    const r = el.getBoundingClientRect();
    const ls = b.anel.cloneNode(true);
    ls.classList.add('mv-varre');
    el.appendChild(ls);
    const i = ls.firstChild;
    const a = i.animate([
      { transform: `translate(${-r.width * 0.1}px, ${-r.height * 0.15}px)`, opacity: 0 },
      { opacity: o.forca || 0.9, offset: 0.25 },
      { transform: `translate(${r.width * 1.1}px, ${r.height * 1.15}px)`, opacity: 0 },
    ], { duration: o.ms || Math.min(1100, 420 + (r.width + r.height) * 0.6), easing: 'cubic-bezier(.3, .1, .3, 1)', delay: o.atraso || 0, fill: 'both' });
    a.onfinish = a.oncancel = () => ls.remove();
  };

  // ===================================================================== gota: vidro que estica, se divide e se junta
  // As formas desenhadas numa camada com o filtro "derretido" (borrão + limiar de alfa): quando estão perto, viram uma
  // só gota com pescoço; ao se afastar, o pescoço afina e arrebenta. O filtro só existe durante a animação (~0,5 s),
  // numa área pequena; depois a camada some e ficam os elementos de verdade (com o vidro de verdade).
  let filtroPronto = false;
  function prepararFiltro() {
    if (filtroPronto) return;
    filtroPronto = true;
    const ns = 'http://www.w3.org/2000/svg';
    const s = document.createElementNS(ns, 'svg');
    s.setAttribute('aria-hidden', 'true');
    s.setAttribute('width', '0'); s.setAttribute('height', '0');
    s.style.cssText = 'position:absolute;width:0;height:0;overflow:hidden';
    s.innerHTML = [6, 9, 13].map(d => `<filter id="mv-goo-${d}" x="-30%" y="-30%" width="160%" height="160%" color-interpolation-filters="sRGB">
      <feGaussianBlur in="SourceGraphic" stdDeviation="${d}" result="b"/>
      <feColorMatrix in="b" mode="matrix" values="1 0 0 0 0  0 1 0 0 0  0 0 1 0 0  0 0 0 ${d >= 13 ? 26 : 22} -${d >= 13 ? 11 : 9}"/></filter>`).join('');
    document.body.appendChild(s);
  }
  const rect = (x) => (x && x.getBoundingClientRect ? x.getBoundingClientRect() : x);
  const raioDe = (x, padrao) => (x && x.nodeType === 1 ? parseFloat(getComputedStyle(x).borderTopLeftRadius) || 0 : padrao != null ? padrao : 999);
  /**
   * brota(origem, alvos, o): as gotas saem da origem (o ponto da borda da origem mais perto de cada alvo) e vão
   * até o lugar de cada alvo; a origem estica um pouco na direção delas e volta. Os alvos de verdade ficam
   * escondidos (opacity 0) e aparecem quando as gotas chegam. Devolve uma promessa (termina quando acabou tudo).
   * o: { cor, opacidade, borrao: 6|9|13, mola, passo (ms entre uma gota e outra), esticar (0..1), juntar (o contrário) }
   */
  function gota(origem, alvos, o = {}) {
    alvos = [...alvos].filter(Boolean);
    const reais = alvos.filter(a => a.nodeType === 1);
    if (reduzido() || !alvos.length) { reais.forEach(a => { a.style.opacity = ''; }); return Promise.resolve(); }
    prepararFiltro();
    const ro = rect(origem), rs = alvos.map(rect);
    const borrao = o.borrao || (Math.min(ro.height, ...rs.map(r => r.height)) > 60 ? 13 : Math.min(ro.height, ...rs.map(r => r.height)) > 30 ? 9 : 6);
    const folga = borrao * 3 + 24;
    const x0 = Math.min(ro.left, ...rs.map(r => r.left)) - folga, y0 = Math.min(ro.top, ...rs.map(r => r.top)) - folga;
    const x1 = Math.max(ro.right, ...rs.map(r => r.right)) + folga, y1 = Math.max(ro.bottom, ...rs.map(r => r.bottom)) + folga;
    const cam = document.createElement('div');
    cam.className = 'mv-gota';
    cam.setAttribute('aria-hidden', 'true');
    cam.style.cssText = `left:${x0}px;top:${y0}px;width:${x1 - x0}px;height:${y1 - y0}px;filter:url(#mv-goo-${borrao});opacity:${o.opacidade != null ? o.opacidade : 0.72};--mv-cor:${o.cor || 'rgba(240,248,255,.92)'}`;
    const forma = (r, raio) => {
      const d = document.createElement('i');
      d.style.cssText = `left:${r.left - x0}px;top:${r.top - y0}px;width:${r.width}px;height:${r.height}px;border-radius:${Math.min(raio, r.height / 2, r.width / 2)}px`;
      cam.appendChild(d);
      return d;
    };
    const juntar = !!o.juntar;
    // da origem só entra a ponta virada para as gotas (o resto dela continua sendo o vidro de verdade, com o texto)
    const mxx = rs.reduce((s, r) => s + r.left + r.width / 2, 0) / rs.length, myy = rs.reduce((s, r) => s + r.top + r.height / 2, 0) / rs.length;
    const hz = Math.abs(mxx - (ro.left + ro.width / 2)) >= Math.abs(myy - (ro.top + ro.height / 2));
    let rp = ro;
    if (o.ponta !== false) {
      // a "raiz" das gotas: a parte da borda da origem que fica de frente para elas (só ali o vidro "derrete")
      const caixa = (l, t, r, b) => ({ left: l, top: t, right: r, bottom: b, width: r - l, height: b - t });
      if (hz) {
        const t = Math.min(ro.width, ro.height * 1.6);
        const a = Math.max(ro.top, Math.min(...rs.map(r => r.top))), z = Math.min(ro.bottom, Math.max(...rs.map(r => r.bottom)));
        rp = mxx > ro.left + ro.width / 2 ? caixa(ro.right - t, a, ro.right, Math.max(a + 4, z)) : caixa(ro.left, a, ro.left + t, Math.max(a + 4, z));
      } else {
        const t = Math.min(ro.height * 0.6, ro.width);
        const a = Math.max(ro.left, Math.min(...rs.map(r => r.left)) + 6), z = Math.min(ro.right, Math.max(...rs.map(r => r.right)) - 6);
        rp = myy > ro.top + ro.height / 2 ? caixa(a, ro.bottom - t, Math.max(a + 4, z), ro.bottom) : caixa(a, ro.top, Math.max(a + 4, z), ro.top + t);
      }
    }
    const mae = forma(rp, raioDe(origem, ro.height / 2));
    const filhas = rs.map((r, i) => forma(r, raioDe(alvos[i], r.height / 2)));
    // a camada não desenha por cima da origem (ela continua sendo o vidro de verdade): só o que sai dela aparece
    if (o.ponta !== false && origem && origem.nodeType === 1) {
      const W = x1 - x0, H = y1 - y0, l = ro.left - x0, t = ro.top - y0, w = ro.width, h = ro.height;
      const k = Math.min(raioDe(origem, h / 2), w / 2, h / 2) - 0.5;
      const furo = `M${l + k} ${t} H${l + w - k} A${k} ${k} 0 0 1 ${l + w} ${t + k} V${t + h - k} A${k} ${k} 0 0 1 ${l + w - k} ${t + h} H${l + k} A${k} ${k} 0 0 1 ${l} ${t + h - k} V${t + k} A${k} ${k} 0 0 1 ${l + k} ${t} Z`;
      cam.style.clipPath = `path(evenodd, "M0 0 H${W} V${H} H0 Z ${furo}")`;
    }
    (o.dentro || document.body).appendChild(cam);
    reais.forEach(a => { a.style.opacity = '0'; });
    const cx = ro.left + ro.width / 2, cy = ro.top + ro.height / 2;
    const anims = [];
    const ms = o.ms || mola(o.mola || 'quica').ms;
    const passo = o.passo != null ? o.passo : 45;
    // a origem estica na direção das gotas (o centro de massa delas) e volta, como mel puxado
    const mx = rs.reduce((s, r) => s + r.left + r.width / 2, 0) / rs.length, my = rs.reduce((s, r) => s + r.top + r.height / 2, 0) / rs.length;
    const horiz = Math.abs(mx - cx) >= Math.abs(my - cy);
    const lado = horiz ? Math.sign(mx - cx) : Math.sign(my - cy);
    const est = o.esticar != null ? o.esticar : 0.12;
    mae.style.transformOrigin = horiz ? (lado > 0 ? '0 50%' : '100% 50%') : (lado > 0 ? '50% 0' : '50% 100%');
    const puxa = horiz ? `scaleX(${1 + est})` : `scaleY(${1 + est})`;
    const qm = [{ transform: 'none' }, { transform: puxa, offset: 0.32 }, { transform: 'none' }];
    anims.push(mae.animate(juntar ? qm.slice().reverse() : qm, { duration: ms + passo * rs.length, easing: 'cubic-bezier(.3, .7, .3, 1)', fill: 'both' }));
    rs.forEach((r, i) => {
      // nasce no ponto da borda da origem mais perto do destino, pequena
      const tx = Math.max(ro.left + ro.height * 0.3, Math.min(ro.right - ro.height * 0.3, r.left + r.width / 2));
      const ty = Math.max(ro.top + ro.height * 0.3, Math.min(ro.bottom - ro.height * 0.3, r.top + r.height / 2));
      const px = horiz ? (lado > 0 ? ro.right - r.width * 0.35 : ro.left + r.width * 0.35) : tx;
      const py = horiz ? ty : (lado > 0 ? ro.bottom - r.height * 0.35 : ro.top + r.height * 0.35);
      const dx = px - (r.left + r.width / 2), dy = py - (r.top + r.height / 2);
      // gota pequena (~40 px) que cresce até o tamanho do alvo; alvos pequenos (botões) nascem do tamanho da borda
      const s0 = o.s0 || Math.min(0.55, Math.max(0.1, Math.min(Math.min(ro.height, ro.width) * 0.7, 44) / Math.max(r.width, r.height)));
      const de = { transform: `translate(${dx.toFixed(1)}px, ${dy.toFixed(1)}px) scale(${s0.toFixed(3)})` }, ate = { transform: 'none' };
      anims.push(filhas[i].animate(juntar ? [ate, de] : [de, ate], {
        duration: ms, delay: i * passo, fill: 'both',
        easing: juntar ? 'cubic-bezier(.5, 0, .75, .4)' : mola(o.mola || 'quica').curva,
      }));
    });
    const total = ms + passo * (rs.length - 1);
    return new Promise((ok) => {
      const fim = () => {
        // troca: os de verdade aparecem enquanto a camada derretida some (sem "estalo")
        if (!juntar) reais.forEach(a => { a.style.opacity = ''; animar(a, [{ opacity: 0 }, { opacity: 1 }], { ms: 140, curva: 'linear' }); });
        const f = cam.animate([{ opacity: getComputedStyle(cam).opacity }, { opacity: 0 }], { duration: juntar ? 90 : 160, easing: 'linear', fill: 'forwards' });
        f.onfinish = () => { cam.remove(); anims.forEach(a => a.cancel()); ok(); };
      };
      setTimeout(fim, juntar ? total * 0.92 : total * 0.78);
    });
  }

  // ===================================================================== a cor do papel de parede no vidro
  // O vidro puxa um pouco da cor do que está atrás dele (a mesma ideia da capa no widget de música): lê a prévia
  // pequena do papel (512×288), tira a média da região que fica atrás do elemento e mistura no tom do vidro.
  const cores = new Map();
  function corMedia(url, r = { x: 0, y: 0, w: 1, h: 1 }) {
    const chave = url + '|' + [r.x, r.y, r.w, r.h].join(',');
    if (cores.has(chave)) return cores.get(chave);
    const p = new Promise((ok) => {
      const img = new Image();
      img.decoding = 'async';
      img.onload = () => {
        try {
          const W = 64, H = 36, c = document.createElement('canvas');
          c.width = W; c.height = H;
          const g = c.getContext('2d', { willReadFrequently: true });
          g.drawImage(img, 0, 0, W, H);
          const x0 = Math.floor(r.x * W), y0 = Math.floor(r.y * H), w = Math.max(1, Math.round(r.w * W)), h = Math.max(1, Math.round(r.h * H));
          const d = g.getImageData(x0, y0, Math.min(w, W - x0), Math.min(h, H - y0)).data;
          let R = 0, G = 0, B = 0, n = 0;
          for (let i = 0; i < d.length; i += 4) { R += d[i]; G += d[i + 1]; B += d[i + 2]; n++; }
          ok(n ? [R / n, G / n, B / n] : null);
        } catch (_) { ok(null); }
      };
      img.onerror = () => ok(null);
      img.src = url;
    });
    cores.set(chave, p);
    return p;
  }
  // deixa a cor mais "viva" (o vidro tinge com a matiz, não com o cinza da média)
  function avivar([r, g, b], k = 1.5) {
    const m = (r + g + b) / 3;
    return [r, g, b].map(v => Math.max(0, Math.min(255, m + (v - m) * k)));
  }
  const rgba = (s) => { const m = /rgba?\(([^)]+)\)/.exec(s || ''); if (!m) return null; const p = m[1].split(',').map(x => parseFloat(x)); return p.length >= 3 ? [p[0], p[1], p[2], p.length > 3 ? p[3] : 1] : null; };
  /** tinge variáveis de cor do vidro com a cor do papel. vars: [{nome: '--lg-tom', k: 0.2}] (k = quanto da cor entra) */
  async function tintaDoPapel(url, regiao, vars, alvo = document.documentElement) {
    for (const v of vars) alvo.style.removeProperty(v.nome);
    if (!url) return;
    const c = await corMedia(url, regiao);
    if (!c) return;
    const viva = avivar(c, 1.6);
    const cs = getComputedStyle(alvo);
    for (const v of vars) {
      const base = rgba(cs.getPropertyValue(v.nome).trim());
      if (!base) continue;
      const k = v.k != null ? v.k : 0.2;
      const mix = base.slice(0, 3).map((b, i) => Math.round(b * (1 - k) + viva[i] * k));
      alvo.style.setProperty(v.nome, `rgba(${mix.join(', ')}, ${base[3]})`);
    }
  }

  window.Movimento = { corMedia, tintaDoPapel, mola, animar, escalonar, flip, Mola, laco, transicao, apertavel, reduzido, FISICA, ponto, pontoRecente, surgir, recolher, brilho, gota };
})();
