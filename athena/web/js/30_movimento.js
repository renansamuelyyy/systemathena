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

  window.Movimento = { mola, animar, escalonar, flip, Mola, laco, transicao, apertavel, reduzido, FISICA };
})();
