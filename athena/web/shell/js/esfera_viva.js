// Athena System 2.0 · a esfera viva: quando a Athena ouve, pensa ou fala, a esfera da barra vira uma lente de vidro
// escuro com uma onda de luz por dentro. Inspirada no "vidro com luz" das apresentações da Apple, mas com a cara da
// Athena: as cores vêm do modo (Bom: ciano, azul, verde e branco; Médio: verdes; Evil: vermelhos), a onda é feita de
// fitas de luz que se cruzam e trocam de lugar, e ela respira com o volume de verdade (o microfone ao ouvir, a voz dela
// ao falar), que chega ~10 vezes por segundo e é suavizado por molas.
// Tudo que se mexe a cada quadro é transform/opacity (compositor); os degradês e o borrão são desenhados uma vez só.
const MV = () => window.Movimento;

export function esferaViva(btn) {
  if (!btn || btn._viva) return btn && btn._viva;
  const ev = document.createElement('span');
  ev.className = 'ev';
  ev.setAttribute('aria-hidden', 'true');
  ev.innerHTML = `<span class="ev-fundo"></span>
    <span class="ev-baixo"></span>
    <span class="ev-onda"><i class="f f1"></i><i class="f f2"></i><i class="f f3"></i><i class="f f4"></i><i class="ev-linha"></i></span>
    <span class="ev-aro"><i></i></span><span class="ev-reflexo"></span>`;
  btn.appendChild(ev);
  const onda = ev.querySelector('.ev-onda'), fitas = [...ev.querySelectorAll('.f')], linha = ev.querySelector('.ev-linha');
  const aroEl = ev.querySelector('.ev-aro'), aro = aroEl.firstChild, baixo = ev.querySelector('.ev-baixo');
  const pontos = btn.querySelector('.ic.esfera');

  const M = MV();
  const parada = () => ({ x: 0, v: 0, alvo: 0, passo() { this.x = this.alvo; return false; } });
  const energia = M ? new M.Mola(0, [0.2, 0.55]) : parada();
  // pulso: cada pico da voz dá um "soco" de mola (a esfera incha e o aro acende); giro: o redemoinho de quem está pensando
  const pulso = M ? new M.Mola(0, [0.26, 0.32]) : parada();
  const giro = M ? new M.Mola(0, [0.6, 0.9]) : parada();
  // cada fita tem velocidade e fase próprias (elas nunca ficam em sincronia: parece líquido, não um gráfico)
  const F = [
    { v: 0.83, f: 0.0, amp: 1.0, alt: 1.0 },
    { v: 1.17, f: 2.1, amp: 0.85, alt: 0.82 },
    { v: 0.61, f: 4.0, amp: 1.15, alt: 0.7 },
    { v: 1.43, f: 5.3, amp: 0.6, alt: 0.55 },
  ];
  let ligada = false, tipo = '', nivel = 0, ultimoNivel = 0, t = 0, saindo = null, base = 0, ultimoPico = 0;

  function alvoEnergia() {
    const fresco = performance.now() - ultimoNivel < 700 ? nivel : 0;
    if (tipo === 'pensando') return 0.32;
    if (tipo === 'falando') return 0.3 + fresco * 0.85;
    if (tipo === 'ouvindo') return 0.24 + fresco * 0.9;
    return 0;
  }
  const S = () => btn.offsetWidth || 60;

  const laco = M ? M.laco((dt) => {
    t += dt * (tipo === 'pensando' ? 1.6 : 1);
    energia.alvo = alvoEnergia();
    energia.passo(dt); pulso.passo(dt);
    giro.alvo = tipo === 'pensando' ? 1 : 0; giro.passo(dt);
    const e = Math.max(0, energia.x), s = S(), pu = pulso.x, gi = giro.x;
    for (let k = 0; k < 4; k++) {
      const p = F[k], fi = t * p.v * 2.2 + p.f;
      const dx = Math.sin(fi) * s * 0.11 * p.amp * (0.45 + e * 0.8);
      // a fita sobe e desce um pouco (as cores trocam de lugar: a de cima passa para baixo)
      const dy = Math.sin(fi * 0.53 + k * 1.6) * s * 0.085 * (0.25 + e);
      const h = Math.max(0.03, (0.1 + e * 1.3 + Math.max(0, pu) * 0.5 * p.alt) * p.alt * (0.62 + 0.38 * Math.sin(fi * 1.31 + k * 1.9)));
      const w = 0.78 + 0.22 * Math.sin(fi * 0.71 + k) + e * 0.12;
      const r = Math.sin(fi * 0.37 + k * 2.3) * 5 * (0.3 + e);
      // pensando: as fitas viram gotas de luz girando em volta do centro (como lava numa lâmpada), cada uma no seu ritmo
      const og = t * (1.9 + k * 0.23) + k * Math.PI / 2, raio = s * (0.2 + 0.04 * Math.sin(t * 1.3 + k * 2));
      const ox = Math.cos(og) * raio, oy = Math.sin(og) * raio * 0.8;
      const L = (a, z) => a + (z - a) * gi;
      const X = L(dx, ox), Y = L(dy, oy), R = L(r, (((og * 180 / Math.PI + 90) % 180) + 180) % 180 - 90);   // a fita é simétrica: o ângulo mais curto (sem "estrela" na volta)
      const W = L(w, 0.3 + 0.05 * Math.sin(t * 2.1 + k)), Hh = L(h, 0.4 + 0.07 * Math.sin(t * 1.7 + k * 1.3));
      fitas[k].style.transform = `translate(${X.toFixed(2)}px, ${Y.toFixed(2)}px) rotate(${(gi > 0.01 ? R : r).toFixed(2)}deg) scale(${W.toFixed(3)}, ${Hh.toFixed(3)})`;
      fitas[k].style.opacity = (0.55 + e * 0.45).toFixed(3);
    }
    onda.style.transform = Math.abs(pu) > 0.002 ? `scale(${(1 + pu * 0.07).toFixed(4)})` : '';
    aroEl.style.transform = gi > 0.01 ? `rotate(${(-t * 70 * gi) % 360}deg)` : '';
    linha.style.transform = `scaleX(${(0.62 + e * 0.38).toFixed(3)})`;
    linha.style.opacity = ((0.45 + e * 0.55) * (1 - gi * 0.85)).toFixed(3);
    aro.style.transform = `rotate(${(t * 40) % 360}deg)`;
    aroEl.style.opacity = Math.min(1, 0.45 + e * 0.5 + Math.max(0, pu) * 0.6).toFixed(3);
    return ligada || energia.x > 0.002 || Math.abs(pulso.x) > 0.002;
  }) : { acordar() {}, parar() {} };

  function ligar() {
    if (ligada) return;
    ligada = true;
    if (saindo) { saindo.forEach(a => a && a.cancel()); saindo = null; }
    btn.classList.add('viva');
    const m = MV();
    if (!m || m.reduzido()) { ev.style.opacity = '1'; laco.acordar(); return; }
    // 1) a gota "salta" da barra: achata, estica para cima e assenta (mola)
    m.animar(btn, [
      { transform: 'none' },
      { transform: 'translateY(2px) scale(1.12, .84)', offset: 0.22 },
      { transform: 'translateY(-5px) scale(.93, 1.1)', offset: 0.5 },
      { transform: 'none' },
    ], { ms: 620, curva: 'cubic-bezier(.3, .7, .3, 1)', composite: 'add' });
    // 2) os pontos da Athena se recolhem e a lente escurece
    if (pontos) m.animar(pontos, [{ opacity: 1, transform: 'scale(1)' }, { opacity: 0, transform: 'scale(.5)' }], { ms: 220, curva: 'ease-in', preencher: 'forwards', composite: 'add' });
    m.animar(ev, [{ opacity: 0 }, { opacity: 1 }], { ms: 240, curva: 'ease-out', preencher: 'forwards' });
    // 3) a luz acende pela borda de baixo e sobe virando a onda
    m.animar(baixo, [{ opacity: 0, transform: 'scaleX(.2)' }, { opacity: 1, transform: 'scaleX(1)', offset: 0.45 }, { opacity: 0, transform: 'translateY(-30%) scaleX(.8)' }], { ms: 760, curva: 'cubic-bezier(.3, .6, .3, 1)', atraso: 120, preencher: 'backwards' });
    m.animar(onda, [{ opacity: 0, transform: 'translateY(34%) scaleY(.05)' }, { opacity: 1, transform: 'none' }], { mola: 'viva', atraso: 330, preencher: 'backwards' });
    laco.acordar();
  }
  function desligar() {
    if (!ligada) return;
    ligada = false;
    const m = MV();
    if (!m || m.reduzido()) { btn.classList.remove('viva'); ev.style.opacity = ''; return; }
    // a onda se fecha numa linha, a linha some, os pontos voltam
    const a1 = m.animar(onda, [{ transform: 'none', opacity: 1 }, { transform: 'scaleY(.04)', opacity: 1, offset: 0.6 }, { transform: 'scale(.3, .02)', opacity: 0 }], { ms: 420, curva: 'cubic-bezier(.5, 0, .3, 1)', preencher: 'forwards' });
    const a2 = m.animar(ev, [{ opacity: 1 }, { opacity: 0 }], { ms: 260, atraso: 260, curva: 'ease-in', preencher: 'forwards' });
    const a3 = pontos ? m.animar(pontos, [{ opacity: 0, transform: 'scale(.5)' }, { opacity: 1, transform: 'scale(1)' }], { mola: 'quica', atraso: 330, preencher: 'backwards', composite: 'add' }) : null;
    saindo = [a1, a2];
    Promise.all([a1, a2].map(x => x && x.finished.catch(() => {}))).then(() => {
      if (ligada) return;
      btn.classList.remove('viva');
      [a1, a2].forEach(x => x && x.cancel());
      saindo = null;
      if (pontos) pontos.getAnimations().forEach(x => { if (x !== a3) x.cancel(); });
    });
  }

  const aoNivel = (e) => {
    if (!btn.isConnected) { removeEventListener('athena-nivel', aoNivel); laco.parar(); return; }
    const d = e.detail || {};
    const v = Math.max(0, Math.min(1, +d.v || 0)), agora = performance.now();
    // pico: a voz subiu bem acima da média recente (e não logo depois de outro pico)
    if (ligada && v - base > 0.22 && v > 0.3 && agora - ultimoPico > 160) { pulso.v += 4 + v * 5; ultimoPico = agora; }
    base += (v - base) * 0.25;
    nivel = v;
    ultimoNivel = agora;
    if (ligada) laco.acordar();
  };
  addEventListener('athena-nivel', aoNivel);

  const api = {
    /** estado vindo do status: {modo, ouvindo, falando, pensando} */
    estado(st) {
      if (!st) return;
      ev.dataset.modo = btn.dataset.evModo = ['bom', 'medio', 'evil'].includes(st.modo) ? st.modo : 'bom';
      const novo = st.falando ? 'falando' : st.ouvindo ? 'ouvindo' : st.pensando ? 'pensando' : '';
      if (novo === tipo) return;
      const trocou = !!tipo && !!novo;
      tipo = novo;
      ev.dataset.tipo = tipo;
      if (tipo) ligar(); else desligar();
      // de um estado vivo para outro (ouvindo → pensando → falando): uma gotinha de energia "pinga" na esfera
      if (trocou) {
        pulso.v += 7;
        const m = MV();
        if (m && !m.reduzido()) m.animar(btn, [{ transform: 'none' }, { transform: 'scale(1.07, .93)', offset: 0.3 }, { transform: 'scale(.97, 1.03)', offset: 0.65 }, { transform: 'none' }], { ms: 460, curva: 'ease-out', composite: 'add' });
      }
      laco.acordar();
    },
    get ligada() { return ligada; },
  };
  btn._viva = api;
  return api;
}
