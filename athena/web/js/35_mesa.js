// Athena System 2.0 · o painel da Athena (área de trabalho nova).
// Com o athena-shell rodando, a área de trabalho é dele (papel de parede + widgets, em shell/mesa.html) e esta página
// deixa de ser a tela inteira: vira o "painel" — uma janela compacta, clara ou escura como o tema, perto da esfera da
// barra, com a esfera num palco escuro, a conversa e o microfone. Ela flutua por cima dos apps sem escondê-los.
// Quando uma ferramenta abre (GPS, Corpo, Globo, galeria…) ou um painel (Configurações, Tarefas, Memória), a janela
// cresce para o tamanho "grande", no visual de sempre; quando fecha, volta a ser compacta.
// Abre pela esfera da barra, Super+J ou "Athena" (voz); some com Esc, a esfera de novo ou clicando fora.
// Sem o athena-shell nada disto liga: fica a tela clássica de sempre.
const Mesa = (() => {
  if (document.body.dataset.sistema !== '1') return { ativo: false };
  const MV = window.Movimento;
  const api = async (url, corpo) => {
    const op = corpo === undefined ? { cache: 'no-store' } : { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(corpo) };
    try { const r = await fetch(url, op); return await r.json(); } catch (_) { return { ok: false }; }
  };
  const P = { nova: false, visivel: false, grande: false, modo: 'compacto', forcarGrande: false, prefs: {}, inicio: 'mesa', jaComecou: false, configSozinha: false };

  // ---------------------------------------------------------------- cabeçalho do painel (só aparece no modo painel)
  const cab = document.createElement('div');
  cab.id = 'pn-cab';
  cab.innerHTML = `<span class="pn-marca"><i></i>Athena</span><span class="pn-sub" aria-live="polite"></span>
    <span class="pn-bts">
      <button type="button" class="pn-bt pn-cresce" data-pn="grande" title="Tela completa da Athena" aria-label="Tela completa da Athena"><svg viewBox="0 0 24 24" width="15" height="15" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M14 4h6v6M10 20H4v-6M20 4l-7 7M4 20l7-7"/></svg></button>
      <button type="button" class="pn-bt pn-encolhe" data-pn="compacto" title="Voltar ao painel pequeno" aria-label="Voltar ao painel pequeno"><svg viewBox="0 0 24 24" width="15" height="15" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M4 14h6v6M20 10h-6V4M14 10l7-7M10 14l-7 7"/></svg></button>
      <button type="button" class="pn-bt fechar" data-pn="fechar" title="Fechar (Esc)" aria-label="Fechar o painel"><svg viewBox="0 0 24 24" width="14" height="14" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M6 6l12 12M18 6 6 18"/></svg></button>
    </span>`;
  document.body.prepend(cab);
  cab.addEventListener('click', (e) => {
    const b = e.target.closest('[data-pn]'); if (!b) return;
    if (b.dataset.pn === 'fechar') esconder();
    else if (b.dataset.pn === 'grande') { P.forcarGrande = true; ajustar(); }
    else { P.forcarGrande = false; ajustar(); }
  });

  const temaDe = (p) => {
    if (p.tema === 'escuro') return 'escuro';
    if (p.tema === 'auto') { const h = new Date().getHours(); return h < 6 || h >= 18 ? 'escuro' : 'claro'; }
    return 'claro';
  };
  function pintarTema() {
    const t = temaDe(P.prefs);
    document.body.classList.toggle('painel-claro', t === 'claro');
    document.body.classList.toggle('painel-escuro', t === 'escuro');
  }
  const esfera = (acorda) => { try { if (typeof athenaSphere !== 'undefined') athenaSphere.sleep(!acorda); } catch (_) {} };

  // ---------------------------------------------------------------- geometria da janela (px da tela)
  const cfgAberta = () => typeof Cfg !== 'undefined' && Cfg.aberta;
  const cfgCheia = () => { const c = document.getElementById('os-cfg'); return !!(c && c.classList.contains('cheia')); };
  function geometria(grande) {
    const dpr = window.devicePixelRatio || 1;
    const W = screen.width, H = screen.height;     // px CSS (a janela tem o zoom da Athena)
    const p = P.prefs, t = ['p', 'm', 'g'].includes(p.tamanho) ? p.tamanho : 'm';
    const mac = p.estilo === 'mac';
    const baixo = mac ? ({ p: 44, m: 52, g: 60 }[t] + 28) : ({ p: 42, m: 50, g: 58 }[t] + 14);
    const cima = mac ? 30 : 0;
    let w, h, x, y;
    if (grande === 'config') {
      // as Configurações sozinhas: a janela fica do tamanho da janela de ajustes, no meio da área livre
      const livre = H - cima - baixo;
      if (cfgCheia()) { w = W - 32; h = livre - 24; }
      else { w = Math.min(1080, W - 48); h = Math.min(720, livre - 40); }
      x = (W - w) / 2; y = cima + Math.max(12, (livre - h) / 2);
    } else if (grande) {
      w = Math.min(1240, W - 64); h = Math.min(800, H - cima - baixo - 40);
      x = (W - w) / 2; y = cima + Math.max(16, (H - cima - baixo - h) / 2);
    } else {
      w = Math.min(440, W - 32); h = Math.min(640, H - cima - baixo - 28);
      x = (W - w) / 2; y = H - baixo - 14 - h;      // logo acima da esfera da barra
    }
    const px = (v) => Math.round(v * dpr);
    if (grande === 'config') {
      // onde a janela de ajustes fica na tela (px CSS): o papel de parede atrás dela é alinhado com isso
      const st = document.documentElement.style;
      st.setProperty('--pj-x', x + 'px'); st.setProperty('--pj-y', y + 'px');
      st.setProperty('--pj-tw', W + 'px'); st.setProperty('--pj-th', H + 'px');
    }
    return { x: px(x), y: px(y), largura: px(w), altura: px(h) };
  }
  const telaInteira = () => { const dpr = window.devicePixelRatio || 1; return { largura: Math.round(screen.width * dpr), altura: Math.round(screen.height * dpr) }; };

  // ---------------------------------------------------------------- ferramentas e painéis abertos = janela grande
  function ferramentaAberta() {
    if (P.forcarGrande) return true;
    const b = document.body.classList;
    if (b.contains('presenting') || b.contains('gps-on') || b.contains('h3d-on') || b.contains('gal-aberta') || b.contains('saver') || b.contains('os-bv-on')) return true;
    if (typeof Tarefas !== 'undefined' && Tarefas.aberta) return true;
    for (const id of ['memoria', 'gallery', 'lightbox', 'os-grade']) {
      const el = document.getElementById(id);
      if (el && (el.classList.contains('open') || el.classList.contains('on') || el.classList.contains('show'))) return true;
    }
    return false;
  }
  // compacto (só a Athena), grande (ferramenta aberta) ou config (só as Configurações, como um app: a Athena não aparece)
  // primeira vez (boas-vindas): a tela inteira por cima de tudo, sem a barra e a área de trabalho misturadas
  const boasVindas = () => document.body.classList.contains('os-bv-on');
  const modoAgora = () => boasVindas() ? 'cheia' : ferramentaAberta() ? 'grande' : cfgAberta() ? 'config' : 'compacto';
  const precisaGrande = () => modoAgora() !== 'compacto';
  const chaveModo = () => { const m = modoAgora(); return m === 'config' && cfgCheia() ? 'config-cheia' : m; };
  let pedido = 0;
  async function ajustar(semAnim) {
    if (!P.nova || !P.visivel) return;
    const modo = modoAgora(), chave = chaveModo();
    const g = modo !== 'compacto';
    const mudou = chave !== P.modo;
    P.grande = g; P.modo = chave;
    document.body.classList.toggle('painel-grande', g);
    document.body.classList.toggle('painel-config', modo === 'config');
    const meu = ++pedido;
    const corpo = modo === 'cheia' ? { estado: 'cheia', x: 0, y: 0, ...telaInteira() }
      : { estado: g ? 'grande' : 'compacto', ...geometria(modo === 'config' ? 'config' : g) };
    await api('/api/os/shell/painel', corpo);
    if (meu !== pedido) return;
    if (mudou && !semAnim && MV && modo !== 'config' && modo !== 'cheia') {
      // a janela já mudou de tamanho; o conteúdo assenta com mola (sem pulo)
      MV.animar(document.getElementById('layout'), [{ transform: `scale(${g ? 0.97 : 1.03})`, opacity: 0.55 }, { transform: 'none', opacity: 1 }], { mola: 'viva' });
    }
    try { window.dispatchEvent(new Event('resize')); } catch (_) {}
  }
  const obs = new MutationObserver(() => {
    if (!P.visivel && document.body.classList.contains('os-bv-on')) { mostrar({ foco: false }); return; }
    // as Configurações abertas pela área de trabalho/barra fecharam: a Athena não estava aberta, então some de novo
    if (P.visivel && P.configSozinha && !cfgAberta()) { P.configSozinha = false; esconder(); return; }
    if (P.visivel && chaveModo() !== P.modo) ajustar();
  });

  // ---------------------------------------------------------------- mostrar / esconder
  async function mostrar(opcoes = {}) {
    if (!P.nova) return;
    const jaVisivel = P.visivel;
    P.visivel = true;
    document.body.classList.add('painel-visivel');
    esfera(true);
    await ajustar(true);
    if (!jaVisivel && MV && modoAgora() !== 'config') {
      // entra como um pop-up da esfera: cresce de baixo, com mola, e a conversa chega logo depois
      MV.animar(document.getElementById('center'), [{ transform: 'translateY(18px) scale(.9)', opacity: 0 }, { transform: 'none', opacity: 1 }], { mola: 'viva' });
      MV.animar(document.getElementById('convo'), [{ transform: 'translateY(26px)', opacity: 0 }, { transform: 'none', opacity: 1 }], { mola: 'viva', atraso: 50, preencher: 'backwards' });
      MV.animar(cab, [{ opacity: 0 }, { opacity: 1 }], { ms: 220, curva: 'ease-out' });
    }
    if (opcoes.foco !== false) setTimeout(() => { const i = document.getElementById('input'); if (i && !precisaGrande()) i.focus({ preventScroll: true }); }, 60);
  }
  function esconder() {
    if (!P.nova || !P.visivel) return;
    P.visivel = false; P.forcarGrande = false; P.grande = false; P.modo = 'compacto'; P.configSozinha = false;
    if (cfgAberta()) { try { Cfg.fechar(); } catch (_) {} }
    // primeiro a janela sai da tela, depois a página volta ao modo normal (senão a Athena aparece por um instante
    // no lugar das Configurações antes de a janela sumir)
    const limpa = () => { if (!P.visivel) document.body.classList.remove('painel-visivel', 'painel-grande', 'painel-config'); };
    Promise.resolve(api('/api/os/shell/painel', { estado: 'escondido', ...geometria(false) })).then(limpa, limpa);
    setTimeout(() => { if (!P.visivel) esfera(false); }, 400);
  }
  const alternar = () => (P.visivel ? esconder() : mostrar());
  const falandoOuOuvindo = () => !!((typeof Voz !== 'undefined' && Voz.falando) || (typeof V !== 'undefined' && V.state === 'listening'));

  // clicar num app (o painel perde o foco) esconde o painel pequeno; o grande fica (é uma janela de trabalho)
  let relogioFoco = 0;
  window.addEventListener('blur', () => {
    if (!P.visivel || P.grande) return;
    clearTimeout(relogioFoco);
    relogioFoco = setTimeout(() => { if (P.visivel && !P.grande && !document.hasFocus() && !falandoOuOuvindo()) esconder(); }, 300);
  });
  window.addEventListener('focus', () => clearTimeout(relogioFoco));
  document.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape' || !P.visivel || e.defaultPrevented) return;
    if (P.forcarGrande) { P.forcarGrande = false; ajustar(); return; }
    if (precisaGrande()) return;                   // o Esc é da ferramenta/painel aberto
    esconder();
  });

  // ---------------------------------------------------------------- liga/desliga o modo painel
  function ligar(on) {
    if (P.nova === on) return;
    P.nova = on;
    document.body.classList.toggle('painel', on);
    document.body.classList.toggle('mesa-nova', on);
    if (on) {
      pintarTema();
      obs.observe(document.body, { attributes: true, attributeFilter: ['class'] });
      for (const id of ['memoria', 'gallery', 'lightbox', 'os-cfg', 'os-tarefas', 'os-grade']) { const el = document.getElementById(id); if (el) obs.observe(el, { attributes: true, attributeFilter: ['class'] }); }
      // primeira vez (boas-vindas) ou "ao ligar, abrir a Athena": já começa aberto
      if (!P.jaComecou && (P.inicio === 'jarvis' || document.body.classList.contains('os-bv-on'))) { P.jaComecou = true; mostrar({ foco: false }); }
      else { P.jaComecou = true; P.visivel = true; esconder(); }
    } else {
      obs.disconnect();
      P.visivel = false; P.grande = false; P.forcarGrande = false;
      document.body.classList.remove('painel-visivel', 'painel-grande', 'painel-config', 'painel-claro', 'painel-escuro');
      api('/api/os/shell/painel', { estado: 'tela', ...telaInteira() });
      esfera(true);
    }
    // o player de música troca de forma junto: widget da mesa (sem pop-up aqui) ↔ pop-up/painel/barra de sempre
    try { if (typeof M !== 'undefined' && M.source) { if (!on && musicFrame.classList.contains('reveal')) endReveal(); renderMusicUI(); } } catch (_) {}
  }

  // ---------------------------------------------------------------- pedidos da barra (esfera, central, busca…)
  function pedidoBarra(d) {
    const a = d && d.acao;
    if (!P.nova) return;
    if (a === 'jarvis') mostrar();
    else if (a === 'jarvis_alternar') alternar();
    else if (a === 'mesa') esconder();
    else if (a === 'config') {
      // as Configurações abrem sozinhas (a Athena só aparece se já estava aberta)
      if (!P.visivel) P.configSozinha = true;
      if (typeof Cfg !== 'undefined' && Cfg.ativo) Cfg.abrir(d.pagina || undefined);
      mostrar({ foco: false });
    }
    else if (a === 'perguntar') {
      mostrar({ foco: false });
      const i = document.getElementById('input');
      if (i && d.texto) { i.value = d.texto; try { send(new Event('submit')); } catch (_) {} }
    } else if (a === 'ouvir') { mostrar({ foco: false }); try { toggleMic(); } catch (_) {} }
    else if (a === 'tarefas') { mostrar({ foco: false }); if (typeof Tarefas !== 'undefined' && Tarefas.ativo) Tarefas.abrir(); }
    else if (a === 'notificacoes') mostrar();
  }

  // ---------------------------------------------------------------- a esfera da barra acompanha a Athena
  let ultimoEstado = '';
  // ---------------------------------------------------------------- a voz para a esfera da barra
  // O que a esfera precisa saber: se ela está pensando e o volume (do microfone ao ouvir, da voz dela ao falar).
  // O volume vai ~10 vezes por segundo, só enquanto ouve ou fala; a barra suaviza com molas.
  let pensando = false, nivelOuvir = 0;
  try {
    const S = athenaSphere;
    const embrulha = (nome, fn) => { const o = S[nome]; if (typeof o === 'function') S[nome] = function (...a) { try { fn(...a); } catch (_) {} return o.apply(this, a); }; };
    embrulha('think', () => { pensando = true; contar(); });
    embrulha('burst', () => { pensando = false; contar(); });
    embrulha('idle', () => { pensando = false; contar(); });
    embrulha('listen', (v) => { nivelOuvir = Math.max(0, Math.min(1, +v || 0)); });
  } catch (_) {}
  let ultNivel = -1, ultEnvioNivel = 0, nivelTimer = 0;
  function mandarNivel() {
    nivelTimer = 0;
    if (!P.nova) return;
    const falando = !!(typeof Voz !== 'undefined' && Voz.falando);
    const ouvindo = !!(typeof V !== 'undefined' && V.state === 'listening');
    if (!falando && !ouvindo) { if (ultNivel > 0) { ultNivel = 0; api('/api/os/shell/athena/nivel', { v: 0, tipo: '' }); } return; }
    let v = 0;
    try { v = falando ? (typeof Voz.nivel === 'function' ? Voz.nivel() : 0) : nivelOuvir; } catch (_) {}
    v = Math.max(0, Math.min(1, +v || 0));
    const agora = performance.now();
    if (Math.abs(v - ultNivel) > 0.03 || agora - ultEnvioNivel > 400) {
      ultNivel = v; ultEnvioNivel = agora;
      fetch('/api/os/shell/athena/nivel', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ v, tipo: falando ? 'falando' : 'ouvindo' }) }).catch(() => {});
    }
    nivelTimer = setTimeout(mandarNivel, 100);
  }
  function contar() {
    const cs = getComputedStyle(document.documentElement);
    const acento = (cs.getPropertyValue('--accent') || '').trim();
    const ouvindo = !!(typeof V !== 'undefined' && V.state === 'listening');
    const d = {
      modo: typeof currentMode !== 'undefined' ? currentMode : 'bom',
      acento: /^#[0-9a-f]{6}$/i.test(acento) ? acento : undefined,
      falando: !!(typeof Voz !== 'undefined' && Voz.falando),
      ouvindo,
      pensando,
    };
    if ((d.falando || d.ouvindo) && !nivelTimer) mandarNivel();
    // disse "Athena" com o painel escondido: ele aparece para ouvir
    if (P.nova && ouvindo && !P.visivel) mostrar({ foco: false });
    const sub = cab.querySelector('.pn-sub');
    const st = ((document.getElementById('orb-status') || {}).textContent || '').trim();
    if (sub && sub.textContent !== st) sub.textContent = st;
    const k = JSON.stringify(d);
    if (k !== ultimoEstado) { ultimoEstado = k; api('/api/os/shell/athena', d); }
  }
  setInterval(contar, 300);

  // ---------------------------------------------------------------- eventos
  // o papel de parede escolhido também vale aqui (a tela de bloqueio mostra ele, e o relógio dela é de vidro)
  function papelNaPagina() {
    const u = P.prefs && P.prefs.papel_urls;
    const h = new Date().getHours();
    const t = P.prefs.tema === 'escuro' || (P.prefs.tema === 'auto' && (h < 6 || h >= 18)) ? 'escuro' : 'claro';
    const url = u && u[t] && (Math.max(screen.width, screen.height) * (devicePixelRatio || 1) > 2100 ? u[t].g : u[t].m);
    if (url && /^\/[\w./?=-]+$/.test(url)) document.documentElement.style.setProperty('--papel-fundo', `url("${url}")`);
  }
  async function iniciar() {
    const pr = await api('/api/os/shell/prefs');
    if (pr && pr.ok !== false) { P.prefs = pr; papelNaPagina(); }
    try { P.inicio = JSON.parse(localStorage.getItem('athena-inicio') || '"mesa"'); } catch (_) { P.inicio = 'mesa'; }
    const h = await api('/api/os/shell/host');
    ligar(!!(h && h.ativo));
    let es = null;
    const conectar = () => {
      try { es = new EventSource('/api/os/shell/eventos'); } catch (_) { return; }
      es.addEventListener('prefs', (e) => {
        try { P.prefs = JSON.parse(e.data); papelNaPagina(); if (P.nova) { pintarTema(); if (P.visivel) ajustar(true); } } catch (_) {}
        try { if (cfgAberta() && Cfg.tema) Cfg.tema(); } catch (_) {}
      });
      es.addEventListener('host', (e) => { try { ligar(!!JSON.parse(e.data).ativo); } catch (_) {} });
      es.addEventListener('athena', (e) => { try { pedidoBarra(JSON.parse(e.data)); } catch (_) {} });
      es.addEventListener('musica_cmd', (e) => { try { if (window.MusicaMesa) window.MusicaMesa.comando(JSON.parse(e.data)); } catch (_) {} });
      es.onerror = () => { es.close(); setTimeout(conectar, 3000); };
    };
    conectar();
    setInterval(async () => {
      const r = await api('/api/os/shell/host');
      if (r && r.ok !== false) ligar(!!r.ativo);
      // reafirma o lugar da janela: se algo de fora (o Openbox, um script) mexeu nela, ela volta para onde deve estar
      if (P.nova && !P.visivel) api('/api/os/shell/painel', { estado: 'escondido', ...geometria(false) });
    }, 15000);
  }
  setTimeout(iniciar, 400);

  return {
    ativo: true, mostrar, esconder, alternar, ligar,
    jarvis: (on) => (on ? mostrar() : esconder()),
    get nova() { return P.nova; }, get emJarvis() { return P.visivel; }, get visivel() { return P.visivel; }, get grande() { return P.grande; },
    /** "mesa" (só a área de trabalho) ou "jarvis" (o painel da Athena aberto) ao ligar o PC */
    inicio(v) { if (v === 'mesa' || v === 'jarvis') { P.inicio = v; try { localStorage.setItem('athena-inicio', JSON.stringify(v)); } catch (_) {} } return P.inicio; },
  };
})();
