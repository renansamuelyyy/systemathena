// Athena System 2.0 · a área de trabalho nova.
// Com o athena-shell rodando (barras de verdade, transparentes, por cima de tudo), a tela da Athena deixa de ser o
// painel e vira a área de trabalho: papel de parede líquido (claro/escuro, como o tema), sem a barra antiga. O painel
// de sempre vira o "modo JARVIS": a esfera da barra (ou Super+J, ou a voz) traz a Athena para a frente dos apps e o
// papel de parede se desfaz revelando o painel; Esc, a esfera de novo ou clicar num app devolve a área de trabalho.
// Sem o athena-shell (pacotes faltando, falhou), nada disto liga: fica a área de trabalho clássica de sempre.
const Mesa = (() => {
  if (document.body.dataset.sistema !== '1') return { ativo: false };
  const MV = window.Movimento;
  const api = async (url, corpo) => {
    const op = corpo === undefined ? { cache: 'no-store' } : { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(corpo) };
    try { const r = await fetch(url, op); return await r.json(); } catch (_) { return { ok: false }; }
  };
  const P = { nova: false, jarvis: false, tema: 'claro', prefs: {}, inicio: 'mesa' };
  const mesa = document.createElement('div');
  mesa.id = 'mesa'; mesa.setAttribute('aria-hidden', 'true');
  mesa.innerHTML = '<div class="mesa-fundo"></div>';
  document.body.appendChild(mesa);

  const temaDe = (p) => {
    if (p.tema === 'escuro') return 'escuro';
    if (p.tema === 'auto') { const h = new Date().getHours(); return h < 6 || h >= 18 ? 'escuro' : 'claro'; }
    return 'claro';
  };
  // espaço das barras novas (por cima da página): o painel do JARVIS não fica embaixo delas
  function espacos() {
    const p = P.prefs, t = ['p', 'm', 'g'].includes(p.tamanho) ? p.tamanho : 'm';
    const mac = p.estilo === 'mac';
    const baixo = mac ? ({ p: 44, m: 52, g: 60 }[t] + 28) : ({ p: 42, m: 50, g: 58 }[t] + 14);
    document.body.style.setProperty('--mesa-cima', (mac ? 30 : 0) + 'px');
    document.body.style.setProperty('--mesa-baixo', (mac && p.doca_ocultar ? 6 : baixo) + 'px');
  }
  function pintarFundo() {
    espacos();
    P.tema = temaDe(P.prefs);
    mesa.dataset.tema = P.tema;
    mesa.querySelector('.mesa-fundo').style.backgroundImage = `url("/static/shell/fundo-liquido-${P.tema}.svg")`;
  }
  const esfera = (acorda) => { try { if (typeof athenaSphere !== 'undefined') athenaSphere.sleep(!acorda); } catch (_) {} };
  const frente = (on) => api('/api/os/camada', { frente: on });

  // ---------------------------------------------------------------- liga/desliga a área de trabalho nova
  function ligar(on) {
    if (P.nova === on) return;
    P.nova = on;
    document.body.classList.toggle('mesa-nova', on);
    if (on) {
      pintarFundo();
      if (P.inicio === 'jarvis' && !P.jaComecou) { P.jaComecou = true; jarvis(true, true); }
      else { P.jaComecou = true; if (!P.jarvis) { mesa.classList.add('on'); esfera(false); } }
    } else {
      mesa.classList.remove('on'); P.jarvis = false; document.body.classList.remove('jarvis'); esfera(true);
    }
  }

  // ---------------------------------------------------------------- modo JARVIS (o painel por cima dos apps)
  let anim = [];
  function jarvis(on, semAnim) {
    if (!P.nova || P.jarvis === on) return;
    P.jarvis = on;
    document.body.classList.toggle('jarvis', on);
    anim.forEach(a => a && a.cancel()); anim = [];
    if (on) {
      frente(true);
      esfera(true);
      // o papel de parede cresce um pouco e se desfaz: o painel aparece por trás (como o Launchpad, ao contrário)
      if (MV && !semAnim) {
        anim.push(MV.animar(mesa, [{ opacity: 1, transform: 'scale(1)' }, { opacity: 0, transform: 'scale(1.06)' }], { mola: 'suave', preencher: 'forwards' }));
        const palco = document.getElementById('app') || document.querySelector('main') || document.body.firstElementChild;
        if (palco && palco !== mesa) anim.push(MV.animar(palco, [{ transform: 'scale(.965)', opacity: 0.4 }, { transform: 'none', opacity: 1 }], { mola: 'viva' }));
        anim[0] && anim[0].finished.then(() => { if (P.jarvis) mesa.classList.remove('on'); }, () => {});
      } else mesa.classList.remove('on');
    } else {
      mesa.classList.add('on');
      if (MV && !semAnim) anim.push(MV.animar(mesa, [{ opacity: 0, transform: 'scale(1.05)' }, { opacity: 1, transform: 'scale(1)' }], { mola: 'viva' }));
      setTimeout(() => { if (!P.jarvis) { esfera(false); frente(false); } }, 260);
    }
  }
  // clicar num app (a janela da Athena perde o foco) volta para a área de trabalho
  let relogioFoco = 0;
  window.addEventListener('blur', () => {
    if (!P.jarvis) return;
    clearTimeout(relogioFoco);
    relogioFoco = setTimeout(() => { if (P.jarvis && !document.hasFocus()) jarvis(false, true); }, 250);
  });
  window.addEventListener('focus', () => clearTimeout(relogioFoco));
  document.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape' || !P.jarvis || e.defaultPrevented) return;
    if (typeof Cfg !== 'undefined' && Cfg.aberta) return;
    if (typeof Tarefas !== 'undefined' && Tarefas.aberta) return;
    // algum painel aberto por cima (memória, galeria, voz…): o Esc é dele
    if ([...document.querySelectorAll('[aria-modal="true"], #memoria, #gallery, #voz')].some(el => { const c = getComputedStyle(el); return c.display !== 'none' && c.visibility !== 'hidden' && +c.opacity > 0.05; })) return;
    jarvis(false);
  });
  // fechar um painel (Configurações, tarefas…) com o JARVIS aberto não pode mandar a Athena para trás dos apps
  window.addEventListener('athena:os-overlay', (e) => { if (!e.detail && P.jarvis) setTimeout(() => P.jarvis && frente(true), 60); });

  // ---------------------------------------------------------------- pedidos da barra (esfera, central, busca…)
  function pedido(d) {
    const a = d && d.acao;
    if (a === 'jarvis') jarvis(true);
    else if (a === 'jarvis_alternar') jarvis(!P.jarvis);
    else if (a === 'mesa') jarvis(false);
    else if (a === 'config') {
      frente(true);
      if (typeof Cfg !== 'undefined' && Cfg.ativo) Cfg.abrir(d.pagina || undefined);
    } else if (a === 'perguntar') {
      jarvis(true);
      const i = document.getElementById('input');
      if (i && d.texto) { i.value = d.texto; try { send(new Event('submit')); } catch (_) {} }
    } else if (a === 'ouvir') {
      jarvis(true);
      try { toggleMic(); } catch (_) {}
    } else if (a === 'tarefas') {
      frente(true);
      if (typeof Tarefas !== 'undefined' && Tarefas.ativo) Tarefas.abrir();
    } else if (a === 'notificacoes') jarvis(true);
  }

  // ---------------------------------------------------------------- a esfera da barra acompanha a Athena
  let ultimoEstado = '';
  function contar() {
    const cs = getComputedStyle(document.documentElement);
    const acento = (cs.getPropertyValue('--accent') || '').trim();
    const d = {
      modo: typeof currentMode !== 'undefined' ? currentMode : 'bom',
      acento: /^#[0-9a-f]{6}$/i.test(acento) ? acento : undefined,
      falando: !!(typeof Voz !== 'undefined' && Voz.falando),
      ouvindo: !!(typeof V !== 'undefined' && V.state === 'listening'),
    };
    const k = JSON.stringify(d);
    if (k !== ultimoEstado) { ultimoEstado = k; api('/api/os/shell/athena', d); }
  }
  setInterval(contar, 700);

  // ---------------------------------------------------------------- eventos
  async function iniciar() {
    const pr = await api('/api/os/shell/prefs');
    if (pr && pr.ok !== false) P.prefs = pr;
    try { P.inicio = JSON.parse(localStorage.getItem('athena-inicio') || '"mesa"'); } catch (_) { P.inicio = 'mesa'; }
    const h = await api('/api/os/shell/host');
    ligar(!!(h && h.ativo));
    let es = null;
    const conectar = () => {
      try { es = new EventSource('/api/os/shell/eventos'); } catch (_) { return; }
      es.addEventListener('prefs', (e) => { try { P.prefs = JSON.parse(e.data); if (P.nova) pintarFundo(); } catch (_) {} });
      es.addEventListener('host', (e) => { try { ligar(!!JSON.parse(e.data).ativo); } catch (_) {} });
      es.addEventListener('athena', (e) => { try { pedido(JSON.parse(e.data)); } catch (_) {} });
      es.onerror = () => { es.close(); setTimeout(conectar, 3000); };
    };
    conectar();
    // o athena-shell pode cair (ou ser instalado depois): confere de vez em quando
    setInterval(async () => { const r = await api('/api/os/shell/host'); if (r && r.ok !== false) ligar(!!r.ativo); }, 15000);
  }
  setTimeout(iniciar, 400);

  return {
    ativo: true, jarvis, ligar,
    get nova() { return P.nova; }, get emJarvis() { return P.jarvis; },
    /** "mesa" (área de trabalho) ou "jarvis" (a Athena em tela cheia) ao ligar o PC */
    inicio(v) { if (v === 'mesa' || v === 'jarvis') { P.inicio = v; try { localStorage.setItem('athena-inicio', JSON.stringify(v)); } catch (_) {} } return P.inicio; },
  };
})();
