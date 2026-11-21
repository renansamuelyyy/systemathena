// Athena · teste de fluidez
// Mede, na máquina do Senhor, quantos quadros por segundo cada animação entrega de verdade: esfera, cartões,
// configurações, rolagem da conversa, holograma… Não usa a internet, não fala, não toca música e não muda
// nada salvo. No fim mostra um relatório (e guarda uma cópia para comparar depois de cada ajuste).
const Fluidez = (() => {
  let rodando = false, cancelado = false, aviso = null;
  const espera = (ms) => new Promise((r) => setTimeout(r, ms));
  const quadro = () => new Promise((r) => requestAnimationFrame(r));

  // ---------------------------------------------------------------- medição de uma cena
  // Conta os quadros pelo requestAnimationFrame (é o mesmo relógio da tela) e junta os "quadros longos"
  // do navegador (long-animation-frame): quanto tempo o JavaScript, o estilo e o layout seguraram cada um.
  async function mede(ms) {
    const ts = [], longos = [];
    let po = null;
    try {
      po = new PerformanceObserver((l) => { for (const e of l.getEntries()) longos.push(e); });
      po.observe({ type: 'long-animation-frame', buffered: false });
    } catch (_) { po = null; }
    const fim = performance.now() + ms;
    await new Promise((ok) => { const f = (t) => { ts.push(t); if (t < fim && !cancelado) requestAnimationFrame(f); else ok(); }; requestAnimationFrame(f); });
    try { po && po.disconnect(); } catch (_) {}
    const d = []; for (let i = 1; i < ts.length; i++) d.push(ts[i] - ts[i - 1]);
    const dur = ts.length > 1 ? ts[ts.length - 1] - ts[0] : ms;
    const hz = (typeof Fluid !== 'undefined' && Fluid.hz) || 60, vs = 1000 / hz;
    const atrasados = d.filter((x) => x > vs * 1.5).length;
    const ord = [...d].sort((a, b) => a - b);
    // quem mais segurou os quadros longos (função e arquivo)
    const culpa = {};
    let estilo = 0, script = 0;
    for (const e of longos) {
      if (e.styleAndLayoutStart) estilo += Math.max(0, e.startTime + e.duration - e.styleAndLayoutStart);
      for (const s of e.scripts || []) {
        script += s.duration;
        const k = (s.sourceFunctionName || s.invoker || '?').slice(0, 60);
        culpa[k] = (culpa[k] || 0) + s.duration;
      }
    }
    return {
      fps: Math.round((d.length / dur) * 1000 * 10) / 10,
      monitor: hz,
      athena_fps: (typeof Fluid !== 'undefined' && Math.round(Fluid.fps)) || hz,
      reduzido: (typeof Fluid !== 'undefined' && Fluid.reduzido) || 0,
      atrasados_pct: d.length ? Math.round((atrasados / d.length) * 1000) / 10 : 0,
      pior_ms: Math.round((ord[ord.length - 1] || 0) * 10) / 10,
      p95_ms: Math.round((ord[Math.floor(ord.length * 0.95)] || 0) * 10) / 10,
      longos: longos.length,
      script_ms: Math.round(script),
      estilo_layout_ms: Math.round(estilo),
      culpados: Object.entries(culpa).sort((a, b) => b[1] - a[1]).slice(0, 3).map(([f, t]) => `${f} (${Math.round(t)} ms)`),
    };
  }

  // ---------------------------------------------------------------- cenas (nada de rede, nada salvo)
  const NOTICIAS = Array.from({ length: 6 }, (_, i) => ({
    title: 'Teste de fluidez: cartão ' + (i + 1), link: 'about:blank', source: 'Athena', cat_name: ['Brasil', 'Mundo', 'Tecnologia', 'Economia', 'Ciência', 'Esportes'][i], image: '', thumb: '',
  }));
  const acc0 = () => getComputedStyle(document.documentElement).getPropertyValue('--accent').trim() || '#4fd8ff';
  let falaT = 0;
  const falaFake = () => { falaT += 0.06; const v = 0.55 + 0.45 * Math.sin(falaT * 3.1) * Math.sin(falaT * 1.3); return { v, lo: v, mi: v * 0.9, hi: v * 0.7, nr: 1, r: [v, v * 0.8, v * 0.9, v * 0.7, v * 0.6, v * 0.5] }; };
  const chatRolavel = () => { const c = document.getElementById('chat'); return c && c.scrollHeight > c.clientHeight + 120 ? c : null; };

  const CENAS = [
    { id: 'esfera', nome: 'Esfera parada', ms: 2500, prep: () => { try { athenaSphere.idle(); } catch (_) {} } },
    { id: 'pensando', nome: 'Esfera pensando (formas)', ms: 3600, prep: () => { try { athenaSphere.force('rings', 30, 'thinking'); } catch (_) {} },
      meio: [[1200, () => { try { athenaSphere.force('vortex', 30, 'thinking'); } catch (_) {} }], [2400, () => { try { athenaSphere.force('cube', 30, 'thinking'); } catch (_) {} }]],
      fim: () => { try { athenaSphere.force('sphere', 4, 'settle'); athenaSphere.idle(); } catch (_) {} } },
    { id: 'falando', nome: 'Esfera falando', ms: 2500, prep: () => { try { athenaSphere.fala(falaFake); } catch (_) {} }, fim: () => { try { athenaSphere.fala(null); } catch (_) {} } },
    { id: 'cartoes', nome: 'Cartões entrando', ms: 2200, acao: () => { try { showNewsPopups(NOTICIAS); } catch (_) {} } },
    { id: 'cartoes-fecha', nome: 'Cartões fechando', ms: 1400, acao: () => { try { clearPopups(); } catch (_) {} } },
    { id: 'cor', nome: 'Troca de cor do HUD', ms: 1400, acao: () => { try { paintAccent('#4fffb0'); } catch (_) {} },
      meio: [[700, () => { try { paintAccent(Fluidez._acc); } catch (_) {} }]] },
    { id: 'config', nome: 'Configurações abrindo e fechando', ms: 1800, acao: () => { try { toggleSettings(); } catch (_) {} },
      meio: [[900, () => { try { toggleSettings(); } catch (_) {} }]] },
    { id: 'rolagem', nome: 'Rolagem da conversa', ms: 2200, pula: () => !chatRolavel(),
      acao: () => { const c = chatRolavel(); if (!c) return; const y0 = c.scrollTop, alt = Math.min(1600, c.scrollHeight - c.clientHeight), t0 = performance.now();
        Fluidez._rolY = y0;
        const f = (t) => { const u = (t - t0) / 2000; if (u >= 1 || cancelado) { c.scrollTop = y0; return; } c.scrollTop = Math.max(0, (c.scrollHeight - c.clientHeight) - alt * Math.sin(u * Math.PI)); requestAnimationFrame(f); };
        requestAnimationFrame(f); } },
    { id: 'corpo-abre', nome: 'Holograma do corpo montando', ms: 3200, acao: () => { try { Corpo.handle({ action: 'open' }); } catch (_) {} } },
    { id: 'corpo', nome: 'Holograma do corpo girando', ms: 2500, fim: () => { try { Corpo.handle({ action: 'close' }); } catch (_) {} }, depois: 2400 },
    { id: 'globo', nome: 'Globo (Terra)', ms: 2600, prep: () => { try { athenaSphere.earth(true); } catch (_) {} }, prepMs: 1400, fim: () => { try { athenaSphere.earth(false); } catch (_) {} }, depois: 1200 },
  ];

  // ---------------------------------------------------------------- aviso na tela durante o teste
  function mostraAviso(t, i, n) {
    if (!aviso) {
      aviso = document.createElement('div'); aviso.id = 'flu-aviso'; aviso.setAttribute('role', 'status');
      aviso.innerHTML = '<i></i><span></span><small>Esc cancela</small>';
      document.body.appendChild(aviso);
      requestAnimationFrame(() => aviso && aviso.classList.add('on'));
    }
    aviso.querySelector('span').textContent = `Testando a fluidez · ${i}/${n} · ${t}`;
  }
  function tiraAviso() { const a = aviso; aviso = null; if (!a) return; a.classList.remove('on'); setTimeout(() => a.remove(), 400); }
  const esc = (e) => { if (e.key === 'Escape' && rodando) { cancelado = true; e.stopPropagation(); } };

  // ---------------------------------------------------------------- roda tudo
  async function rodar(aoTerminar) {
    if (rodando) return null;
    rodando = true; cancelado = false;
    Fluidez._acc = acc0();
    document.addEventListener('keydown', esc, true);
    const novoCfg = typeof Cfg !== 'undefined' && Cfg.ativo;
    const cfgAberta = novoCfg ? Cfg.aberta : !!(document.getElementById('settings') && document.getElementById('settings').classList.contains('open'));
    try { if (cfgAberta) toggleSettings(); } catch (_) {}
    window.__fluidezTeste = true;
    try { closeStrip(true); } catch (_) {}
    try { closeBriefing(); } catch (_) {}
    try { clearPopups(); } catch (_) {}
    await espera(700);
    const lista = CENAS.filter((c) => !(c.pula && c.pula()));
    const res = [];
    for (let i = 0; i < lista.length && !cancelado; i++) {
      const c = lista[i];
      mostraAviso(c.nome, i + 1, lista.length);
      if (c.prep) { c.prep(); await espera(c.prepMs || 500); }
      await quadro();
      const timers = (c.meio || []).map(([ms, fn]) => setTimeout(fn, ms));
      if (c.acao) c.acao();
      const r = await mede(c.ms);
      timers.forEach(clearTimeout);
      if (c.fim) c.fim();
      res.push({ id: c.id, cena: c.nome, ...r });
      await espera(c.depois || 600);
    }
    // arruma a casa
    try { athenaSphere.fala(null); athenaSphere.idle(); } catch (_) {}
    try { paintAccent(Fluidez._acc); } catch (_) {}
    try { clearPopups(); } catch (_) {}
    tiraAviso();
    document.removeEventListener('keydown', esc, true);
    const rel = {
      quando: new Date().toISOString(), cancelado, monitor_hz: (typeof Fluid !== 'undefined' && Fluid.hz) || 60,
      tela: `${screen.width}×${screen.height} @${(devicePixelRatio || 1).toFixed(2)}x`, janela: `${innerWidth}×${innerHeight}`,
      modo_leve: typeof liteOn !== 'undefined' && liteOn, preferencia: (typeof Fluid !== 'undefined' && Fluid.pref) || 'auto',
      navegador: (navigator.userAgent.match(/Chrom(e|ium)\/[\d.]+/) || [''])[0],
      placa: placaDeVideo(), nucleos: navigator.hardwareConcurrency || 0, memoria_gb: navigator.deviceMemory || 0,
      sistema: document.body.dataset.sistema === '1', cenas: res,
    };
    try { localStorage.setItem('athena_fluidez_ultimo', JSON.stringify(rel)); } catch (_) {}
    try { fetch('/api/fluidez', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(rel) }); } catch (_) {}
    try { logLine(cancelado ? 'warn' : 'ok', 'teste de fluidez ' + (cancelado ? 'cancelado' : 'pronto: ' + resumo(rel))); } catch (_) {}
    rodando = false; window.__fluidezTeste = false;
    try { if (cfgAberta) { if (novoCfg) Cfg.abrir('aparencia'); else toggleSettings(); } } catch (_) {}
    if (aoTerminar) try { aoTerminar(rel); } catch (_) {}
    return rel;
  }

  // nota de cada cena: Liso (acompanha o monitor), Quase, Travando
  function nota(c) {
    const alvo = Math.min(c.monitor, 144) || 60, q = c.fps / alvo;
    if (q >= 0.93 && c.atrasados_pct <= 3) return 'liso';
    if (q >= 0.75 && c.atrasados_pct <= 15) return 'quase';
    return 'trava';
  }
  function resumo(rel) {
    const n = { liso: 0, quase: 0, trava: 0 }; (rel.cenas || []).forEach((c) => n[nota(c)]++);
    return `${n.liso} lisas, ${n.quase} quase, ${n.trava} travando (monitor de ${rel.monitor_hz} Hz)`;
  }
  // texto para copiar e mandar
  // qual placa de vídeo o Chrome está usando: "SwiftShader"/"llvmpipe" quer dizer sem aceleração (tudo no processador)
  function placaDeVideo() {
    try {
      const g = document.createElement('canvas').getContext('webgl'); if (!g) return 'sem WebGL';
      const d = g.getExtension('WEBGL_debug_renderer_info');
      const nome = String(d ? g.getParameter(d.UNMASKED_RENDERER_WEBGL) : g.getParameter(g.RENDERER)).replace(/^ANGLE \((.*)\)$/, '$1');
      g.getExtension('WEBGL_lose_context')?.loseContext();
      return /swiftshader|llvmpipe|softpipe|software/i.test(nome) ? nome + ' (SEM ACELERAÇÃO: tudo no processador)' : nome;
    } catch (_) { return 'desconhecida'; }
  }
  function texto(rel) {
    const L = [`Teste de fluidez da Athena · ${new Date(rel.quando).toLocaleString('pt-BR')}`,
      `Monitor ${rel.monitor_hz} Hz · tela ${rel.tela} · janela ${rel.janela} · ${rel.navegador}${rel.modo_leve ? ' · MODO LEVE' : ''}${rel.preferencia === '60' ? ' · limite 60' : ''}`,
      ...(rel.placa ? [`Placa de vídeo: ${rel.placa} · ${rel.nucleos || '?'} núcleos · ${rel.memoria_gb ? rel.memoria_gb + ' GB' : '? GB'} de memória`] : []), ''];
    for (const c of rel.cenas || []) {
      L.push(`${c.cena}: ${c.fps} qps (${nota(c)}) · atrasados ${c.atrasados_pct}% · pior ${c.pior_ms} ms · Athena a ${c.athena_fps}${c.reduzido ? ' (reduziu)' : ''}` +
        (c.longos ? ` · ${c.longos} quadros longos (script ${c.script_ms} ms, estilo/layout ${c.estilo_layout_ms} ms)` : '') + (c.culpados.length ? ' · ' + c.culpados.join(', ') : ''));
    }
    return L.join('\n');
  }
  function ultimo() { try { return JSON.parse(localStorage.getItem('athena_fluidez_ultimo') || 'null'); } catch (_) { return null; } }
  return { rodar, nota, resumo, texto, ultimo, get rodando() { return rodando; }, _acc: '#4fd8ff', _rolY: 0 };
})();
