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
    const b = { el, anel, halo: halo.firstChild, luz: anel.firstChild, x: new Mola(0, 'viva'), y: new Mola(0, 'viva'), a: new Mola(0, 'suave'), aperto: new Mola(0, [0.32, 0.5]), alcance: o.alcance || 140, forca: o.forca || 1, iniciado: false };
    // apertar: a luz "acende" no ponto e se espalha (como um dedo no vidro), soltando ela volta com uma molinha
    el.addEventListener('pointerdown', (e) => { if (!e.isPrimary) return; b.aperto.alvo = 1; b.aperto.v += 6; laçoBrilho && laçoBrilho.acordar(); }, { passive: true });
    const soltar = () => { b.aperto.alvo = 0; laçoBrilho && laçoBrilho.acordar(); };
    el.addEventListener('pointerup', soltar, { passive: true }); el.addEventListener('pointerleave', soltar, { passive: true }); el.addEventListener('pointercancel', soltar, { passive: true });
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
      const m1 = b.x.passo(dt), m2 = b.y.passo(dt), m3 = b.a.passo(dt), m4 = b.aperto.passo(dt);
      // a luz é líquida: com o ponteiro andando ela se alonga na direção do movimento (e afina na outra)
      const vel = Math.hypot(b.x.v, b.y.v), est = 1 + Math.min(0.9, vel / 1300), ang = Math.atan2(b.y.v, b.x.v);
      const ap = Math.max(-0.2, b.aperto.x);
      const esc = 1 + ap * 0.45;
      const tr = `translate(${b.x.x.toFixed(1)}px, ${b.y.x.toFixed(1)}px) rotate(${ang.toFixed(3)}rad) scale(${(est * esc).toFixed(3)}, ${(esc / Math.sqrt(est)).toFixed(3)})`;
      const op = Math.min(1, Math.max(0, b.a.x) * (1 + ap * 0.6) + Math.max(0, ap) * 0.25).toFixed(3);
      b.luz.style.transform = tr; b.luz.style.opacity = op;
      b.halo.style.transform = tr; b.halo.style.opacity = Math.min(1, +op * (1 + Math.max(0, ap) * 1.2)).toFixed(3);
      mexendo = mexendo || m1 || m2 || m3 || m4;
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

  // ===================================================================== gota 2.0: vidro líquido que estica, se divide e se junta
  // Cada gota é simulada quadro a quadro com molas: ela sai da borda da origem presa por um "pescoço" que vai afinando
  // enquanto ela se afasta, até arrebentar (a origem dá um recuo, como um "ploc"); no caminho ela estica na direção do
  // movimento; ao chegar ela treme como gelatina e assenta. Para juntar, o caminho volta: o pescoço se refaz quando ela
  // chega perto e a origem "engole" cada gota com uma ondinha.
  // O desenho é uma camada com o filtro de líquido (borrão + limiar de alfa) e luz de vidro (relevo com luz especular e
  // um aro claro). A camada só existe durante a animação (~0,6 s) e numa área pequena; depois ficam os elementos de verdade.
  let filtroPronto = false;
  function prepararFiltro() {
    if (filtroPronto) return;
    filtroPronto = true;
    const ns = 'http://www.w3.org/2000/svg';
    const s = document.createElementNS(ns, 'svg');
    s.setAttribute('aria-hidden', 'true');
    s.setAttribute('width', '0'); s.setAttribute('height', '0');
    s.style.cssText = 'position:absolute;width:0;height:0;overflow:hidden';
    s.innerHTML = [4, 6, 9, 13].map(d => `<filter id="mv-goo-${d}" x="-30%" y="-30%" width="160%" height="160%" color-interpolation-filters="sRGB">
      <feGaussianBlur in="SourceGraphic" stdDeviation="${d}" result="b"/>
      <feColorMatrix in="b" type="matrix" values="1 0 0 0 0  0 1 0 0 0  0 0 1 0 0  0 0 0 ${d >= 13 ? 26 : 22} -${d >= 13 ? 11 : 9}" result="goo"/>
      <feGaussianBlur in="goo" stdDeviation="${(d * 0.38).toFixed(1)}" result="relevo"/>
      <feSpecularLighting in="relevo" surfaceScale="${(d * 0.55).toFixed(1)}" specularConstant="1.05" specularExponent="26" lighting-color="#ffffff" result="luz">
        <feDistantLight azimuth="235" elevation="52"/></feSpecularLighting>
      <feComposite in="luz" in2="goo" operator="in" result="luzDentro"/>
      <feMorphology in="goo" operator="erode" radius="1.1" result="miolo"/>
      <feComposite in="goo" in2="miolo" operator="out" result="aro"/>
      <feColorMatrix in="aro" type="matrix" values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  0 0 0 .85 0" result="aroClaro"/>
      <feMerge><feMergeNode in="goo"/><feMergeNode in="luzDentro"/><feMergeNode in="aroClaro"/></feMerge></filter>`).join('');
    document.body.appendChild(s);
  }
  const rect = (x) => (x && x.getBoundingClientRect ? x.getBoundingClientRect() : x);
  const raioDe = (x, padrao) => (x && x.nodeType === 1 ? parseFloat(getComputedStyle(x).borderTopLeftRadius) || 0 : padrao != null ? padrao : 999);
  const caixa = (l, t, r, b) => ({ left: l, top: t, right: r, bottom: b, width: r - l, height: b - t });
  /**
   * gota(origem, alvos, o): as gotas saem da origem e vão até o lugar de cada alvo (ou voltam, com o.juntar).
   * Os alvos de verdade ficam escondidos e aparecem quando as gotas assentam. Devolve uma promessa.
   * o: { cor, opacidade, borrao: 6|9|13, passo (ms entre gotas), juntar, s0 (tamanho inicial), dentro }
   */
  function gota(origem, alvos, o = {}) {
    alvos = [...alvos].filter(Boolean);
    const reais = alvos.filter(a => a.nodeType === 1);
    if (reduzido() || !alvos.length) { reais.forEach(a => { a.style.opacity = ''; }); return Promise.resolve(); }
    prepararFiltro();
    const juntar = !!o.juntar;
    const ro = rect(origem), rs = alvos.map(rect);
    const menor = Math.min(ro.height, ...rs.map(r => r.height));
    // o borrão do líquido não pode ser maior que o vão entre os alvos (senão eles viram uma lâmina só)
    let vao = Infinity;
    for (let i = 0; i < rs.length; i++) for (let j = i + 1; j < rs.length; j++) {
      const a = rs[i], c = rs[j];
      vao = Math.min(vao, Math.max(0, c.left - a.right, a.left - c.right, c.top - a.bottom, a.top - c.bottom));
    }
    let borrao = o.borrao || (menor > 60 ? 13 : menor > 30 ? 9 : 6);
    if (!o.borrao) borrao = [4, 6, 9, 13].filter(d => d <= Math.max(4, vao * 0.6)).pop() > borrao ? borrao : [4, 6, 9, 13].filter(d => d <= Math.max(4, vao * 0.6)).pop();
    const folga = borrao * 3 + 40;
    const x0 = Math.min(ro.left, ...rs.map(r => r.left)) - folga, y0 = Math.min(ro.top, ...rs.map(r => r.top)) - folga;
    const x1 = Math.max(ro.right, ...rs.map(r => r.right)) + folga, y1 = Math.max(ro.bottom, ...rs.map(r => r.bottom)) + folga;
    const cam = document.createElement('div');
    cam.className = 'mv-gota';
    cam.setAttribute('aria-hidden', 'true');
    cam.style.cssText = `left:${x0}px;top:${y0}px;width:${x1 - x0}px;height:${y1 - y0}px;filter:url(#mv-goo-${borrao});opacity:${o.opacidade != null ? o.opacidade : 0.72};--mv-cor:${o.cor || 'rgba(240,248,255,.92)'}`;
    // direção: de que lado da origem estão as gotas
    const ccx = ro.left + ro.width / 2, ccy = ro.top + ro.height / 2;
    const mx = rs.reduce((s, r) => s + r.left + r.width / 2, 0) / rs.length, my = rs.reduce((s, r) => s + r.top + r.height / 2, 0) / rs.length;
    // horizontal ou vertical: pelo vão entre a origem e o conjunto de alvos (não pelos centros: chips embaixo e à esquerda
    // da busca ainda saem por baixo)
    const tl = Math.min(...rs.map(r => r.left)), tr = Math.max(...rs.map(r => r.right)), tt = Math.min(...rs.map(r => r.top)), tb = Math.max(...rs.map(r => r.bottom));
    const vaoX = Math.max(0, tl - ro.right, ro.left - tr), vaoY = Math.max(0, tt - ro.bottom, ro.top - tb);
    const hz = vaoX !== vaoY ? vaoX > vaoY : Math.abs(mx - ccx) >= Math.abs(my - ccy);
    const lado = hz ? Math.sign(mx - ccx) || 1 : Math.sign(my - ccy) || 1;
    const dirX = hz ? lado : 0, dirY = hz ? 0 : lado;
    // a camada não desenha por cima da origem: ela continua sendo o vidro de verdade
    if (origem && origem.nodeType === 1) {
      const W = x1 - x0, H = y1 - y0, l = ro.left - x0, t = ro.top - y0, w = ro.width, h = ro.height;
      const k = Math.max(0.5, Math.min(raioDe(origem, h / 2), w / 2, h / 2) - 0.5);
      const furo = `M${l + k} ${t} H${l + w - k} A${k} ${k} 0 0 1 ${l + w} ${t + k} V${t + h - k} A${k} ${k} 0 0 1 ${l + w - k} ${t + h} H${l + k} A${k} ${k} 0 0 1 ${l} ${t + h - k} V${t + k} A${k} ${k} 0 0 1 ${l + k} ${t} Z`;
      cam.style.clipPath = `path(evenodd, "M0 0 H${W} V${H} H0 Z ${furo}")`;
    }
    const peca = (r, raio, cls) => {
      const d = document.createElement('i');
      if (cls) d.className = cls;
      d.style.cssText = `left:${r.left - x0}px;top:${r.top - y0}px;width:${r.width}px;height:${r.height}px;border-radius:${Math.min(raio, r.height / 2, r.width / 2)}px`;
      cam.appendChild(d);
      return d;
    };
    // a "raiz" na borda da origem (só a parte de frente para as gotas): ela incha quando as gotas saem
    const espessura = Math.min(hz ? ro.width : ro.height, (hz ? ro.height : ro.width) * 0.6, 26);
    let rp;
    if (hz) {
      const a = Math.max(ro.top, Math.min(...rs.map(r => r.top))), z = Math.min(ro.bottom, Math.max(...rs.map(r => r.bottom)));
      rp = lado > 0 ? caixa(ro.right - espessura, a, ro.right, Math.max(a + 4, z)) : caixa(ro.left, a, ro.left + espessura, Math.max(a + 4, z));
    } else {
      const a = Math.max(ro.left, Math.min(...rs.map(r => r.left)) + 6), z = Math.min(ro.right, Math.max(...rs.map(r => r.right)) - 6);
      rp = lado > 0 ? caixa(a, ro.bottom - espessura, Math.max(a + 4, z), ro.bottom) : caixa(a, ro.top, Math.max(a + 4, z), ro.top + espessura);
    }
    const raiz = peca(rp, raioDe(origem, ro.height / 2));
    raiz.style.transformOrigin = hz ? (lado > 0 ? '0 50%' : '100% 50%') : (lado > 0 ? '50% 0' : '50% 100%');
    const inchaco = new Mola(0, [0.32, 0.5]);
    // as gotas e os pescoços
    const G = rs.map((r, i) => {
      const fx = r.left + r.width / 2, fy = r.top + r.height / 2;
      const m = Math.min(r.height, r.width) * 0.3;
      // ponto de saída na borda da origem, alinhado com o destino
      const ax = hz ? (lado > 0 ? ro.right : ro.left) : Math.max(ro.left + m, Math.min(ro.right - m, fx));
      const ay = hz ? Math.max(ro.top + m, Math.min(ro.bottom - m, fy)) : (lado > 0 ? ro.bottom : ro.top);
      const s0 = o.s0 || Math.min(0.55, Math.max(0.1, Math.min(Math.min(ro.height, ro.width) * 0.7, 44) / Math.max(r.width, r.height)));
      const el = peca(r, raioDe(alvos[i], r.height / 2));
      const pesc = document.createElement('i');
      pesc.className = 'mv-pescoco';
      cam.appendChild(pesc);
      // a distância (do centro do destino até a saída), menos o meio tamanho da gota já pequena
      const dx0 = ax - fx + dirX * r.width * s0 * 0.5, dy0 = ay - fy + dirY * r.height * s0 * 0.5;
      const dist = Math.hypot(dx0, dy0);
      // alvos grandes (um painel) esticam e tremem menos e andam com mais calma que um chip
      const k = Math.max(0.22, Math.min(1, 90 / Math.max(r.width, r.height)));
      const resp = 0.3 + 0.16 * (1 - k);
      return {
        k,
        r, el, pesc, ax, ay, fx, fy, s0, dist, ox: dx0, oy: dy0,
        larg: Math.min(r.height, r.width, hz ? ro.height : ro.width) * 0.5,
        arrebenta: Math.max(16, dist * 0.62),
        px: new Mola(juntar ? 0 : dx0, juntar ? [resp, 0.9] : [resp, 0.6]), py: new Mola(juntar ? 0 : dy0, juntar ? [resp, 0.9] : [resp, 0.6]),
        esc: new Mola(juntar ? 1 : s0, [resp, 0.42 + 0.2 * (1 - k)]), gel: new Mola(0, [0.2 + 0.1 * (1 - k), 0.26]),
        alvoX: juntar ? dx0 : 0, alvoY: juntar ? dy0 : 0, alvoEsc: juntar ? s0 * 0.7 : 1,
        atraso: (o.passo != null ? o.passo : 45) * i, solta: juntar, chegou: false, engolida: false, comecou: false,
      };
    });
    (o.dentro || document.body).appendChild(cam);
    reais.forEach(a => { a.style.opacity = '0'; });
    // a origem de verdade sente: dá um leve recuo quando as gotas saem (ou quando são engolidas)
    const tremerOrigem = (forca) => {
      if (!origem || origem.nodeType !== 1) return;
      const sx = hz ? 1 + 0.03 * forca : 1 - 0.012 * forca, sy = hz ? 1 - 0.012 * forca : 1 + 0.03 * forca;
      origem.style.transformOrigin = hz ? (lado > 0 ? '0 50%' : '100% 50%') : (lado > 0 ? '50% 0' : '50% 100%');
      animar(origem, [{ transform: 'scale(1)' }, { transform: `scale(${sx}, ${sy})` }, { transform: 'scale(1)' }], { mola: 'quica', composite: 'add' });
    };
    let t = 0, fimTimer = 0;
    return new Promise((ok) => {
      const terminar = () => {
        if (fimTimer) return;
        fimTimer = 1;
        if (!juntar) reais.forEach(a => { a.style.opacity = ''; animar(a, [{ opacity: 0 }, { opacity: 1 }], { ms: 150, curva: 'linear' }); });
        const f = cam.animate([{ opacity: getComputedStyle(cam).opacity }, { opacity: 0 }], { duration: juntar ? 110 : 170, easing: 'linear', fill: 'forwards' });
        f.onfinish = () => { cam.remove(); ok(); };
      };
      if (!juntar) { inchaco.alvo = 1; tremerOrigem(0.6); }
      const l = laco((dt) => {
        t += dt * 1000;
        let ativos = 0, assentadas = 0;
        for (const g of G) {
          if (g.engolida) { assentadas++; continue; }
          if (!g.comecou && t >= g.atraso) {
            g.comecou = true;
            g.px.alvo = g.alvoX; g.py.alvo = g.alvoY; g.esc.alvo = g.alvoEsc;
          }
          if (g.comecou) {
            g.px.passo(dt); g.py.passo(dt); g.esc.passo(dt); g.gel.passo(dt);
          }
          const vx = g.px.v, vy = g.py.v, d = Math.hypot(g.px.x, g.py.x);
          const dOrig = Math.hypot(g.px.x - g.ox, g.py.x - g.oy);   // distância da gota até o ponto de saída
          // chegou: treme como gelatina (uma vez)
          if (!juntar && !g.chegou && g.comecou && d < 6) { g.chegou = true; g.gel.v += hz ? -5 : 5; }
          // pescoço: afina conforme a gota se afasta; arrebenta (com recuo da origem) ou se refaz ao voltar
          const fio = Math.max(0, 1 - dOrig / g.arrebenta);
          if (!juntar && !g.solta && g.comecou && fio < 0.1) { g.solta = true; inchaco.v -= 6; g.gel.v += hz ? 3 : -3; }
          if (juntar && g.solta && g.comecou && fio > 0.18) { g.solta = false; inchaco.alvo = 0.7; }
          if (juntar && g.comecou && dOrig < g.dist * 0.1 + 3 && !g.engolida) {
            g.engolida = true; g.el.style.opacity = '0'; g.pesc.style.opacity = '0';
            inchaco.v += 4; tremerOrigem(0.5);
            assentadas++; continue;
          }
          // estica na direção do movimento (e afina na outra), mais o tremido de gelatina
          const esticaX = 1 + g.k * (Math.min(0.5, Math.abs(vx) / 1500) - Math.min(0.3, Math.abs(vy) / 1800));
          const esticaY = 1 + g.k * (Math.min(0.5, Math.abs(vy) / 1500) - Math.min(0.3, Math.abs(vx) / 1800));
          const s = Math.max(0.02, g.esc.x);
          const sx = s * esticaX * (1 + g.gel.x * 0.11 * g.k), sy = s * esticaY * (1 - g.gel.x * 0.11 * g.k);
          g.el.style.transform = `translate(${g.px.x.toFixed(2)}px, ${g.py.x.toFixed(2)}px) scale(${sx.toFixed(4)}, ${sy.toFixed(4)})`;
          if (!g.solta) {
            // o pescoço vai da saída até o centro da gota
            const cx = g.fx + g.px.x, cy = g.fy + g.py.x;
            const ex = g.ax - dirX * 4, ey = g.ay - dirY * 4;
            const comp = Math.hypot(cx - ex, cy - ey), ang = Math.atan2(cy - ey, cx - ex);
            const w = Math.max(0.5, g.larg * Math.pow(fio, 0.7) * Math.min(1, s * 1.6));
            g.pesc.style.transform = `translate(${(ex - x0).toFixed(1)}px, ${(ey - y0 - 5).toFixed(1)}px) rotate(${ang.toFixed(4)}rad) scale(${(comp / 100).toFixed(4)}, ${(w / 10).toFixed(4)})`;
            g.pesc.style.opacity = '1';
          } else g.pesc.style.opacity = '0';
          const parada = Math.abs(g.px.x - g.px.alvo) < 0.4 && Math.abs(g.py.x - g.py.alvo) < 0.4 && Math.abs(g.px.v) + Math.abs(g.py.v) < 8 && Math.abs(g.esc.x - g.esc.alvo) < 0.01 && Math.abs(g.gel.x) < 0.02;
          if (g.comecou && parada) assentadas++; else ativos++;
        }
        // a raiz incha enquanto as gotas saem e volta quando a última se solta
        if (!juntar && G.every(g => g.solta)) inchaco.alvo = 0;
        if (juntar && t > (G.length - 1) * (o.passo || 45) + 60) inchaco.alvo = 0;
        inchaco.passo(dt);
        const inch = inchaco.x;
        raiz.style.transform = hz ? `translateX(${(lado * inch * espessura * 0.45).toFixed(2)}px) scale(${(1 + inch * 0.3).toFixed(3)}, ${(1 + inch * 0.12).toFixed(3)})`
                                  : `translateY(${(lado * inch * espessura * 0.45).toFixed(2)}px) scale(${(1 + inch * 0.12).toFixed(3)}, ${(1 + inch * 0.3).toFixed(3)})`;
        const tudo = assentadas === G.length;
        if (tudo || t > 1600) { terminar(); return false; }
        // ao sair, a troca para os de verdade começa quando quase tudo assentou (sem esperar o último tremidinho)
        if (!juntar && G.every(g => g.chegou && g.solta && Math.abs(g.gel.x) < 0.12) && t > 200) { terminar(); return false; }
        return true;
      });
      l.acordar();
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
