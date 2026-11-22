// Athena · Athena System: os avisos da Athena (erros, "instalando…", "não ouvi nada"…) aparecem na tela.
// Na Athena do Windows eles vão para o painel Atividade, na coluna da esquerda; no Athena System esse painel
// não fica na tela, então eles flutuam acima do dock (ou, com apps abertos, aparecem na barra de cima).
(() => {
  if (document.body.dataset.sistema !== '1' || typeof logLine !== 'function') return;
  const caixa = document.createElement('div'); caixa.id = 'os-toasts'; caixa.setAttribute('aria-live', 'polite');
  document.body.appendChild(caixa);
  const X = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"><path d="M6 6l12 12M18 6 6 18"/></svg>';
  // o que é só "andamento" (o Senhor já vê acontecer) não vira aviso
  const RUIDO = /^alerta:|^provedor pulado|^\$ |^buscando |^abrindo a playlist|^lendo anexo|^GPS: calculando|^fila acabou|^🧠|^mapa: |^fluidez|^vídeo bloqueado|^versão \d+ não pode/i;
  const IMPORTA = /instalando na primeira vez|não consegui|sem internet|desligamento|reinício|reiniciando|desligando/i;
  // erros que a própria conversa já mostra no balão da resposta (não precisam de um aviso a mais)
  const DA_CONVERSA = /provedor(es)? de llm|provedores falharam|provedor pulado|todos os provedores/i;
  const chave = (m) => m.replace(/\s*\(.*$/, '').toLowerCase().slice(0, 60);   // "…falharam (último erro: x)" = "…falharam"
  let ultimo = '', ultimoEm = 0;
  function mostra(msg, erro) {
    const agora = Date.now(), k = chave(msg);
    if (k === ultimo && agora - ultimoEm < 6000) return;
    ultimo = k; ultimoEm = agora;
    // com apps abertos, só a barra de cima aparece: o aviso vai para lá
    if (typeof Shell !== 'undefined' && Shell.ativo && Shell.temApps && Shell.temApps()) { Shell.mostraBolha(msg, erro); return; }
    if (DA_CONVERSA.test(msg)) { const cv = document.getElementById('convo'); if (cv && cv.offsetWidth > 0 && !document.body.classList.contains('os-apps')) return; }
    // o mesmo aviso ainda na tela: só renova (não empilha dois iguais)
    const igual = [...caixa.children].find((c) => c._k === k);
    if (igual) { igual.querySelector('span').textContent = msg; clearTimeout(igual._t); igual._t = setTimeout(igual._tira, erro ? 8000 : 5500); return; }
    const el = document.createElement('div'); el.className = 'ost' + (erro ? ' erro' : ''); el._k = k;
    el.innerHTML = '<i></i><span></span><button type="button" aria-label="Fechar aviso">' + X + '</button>';
    el.querySelector('span').textContent = msg; el.title = msg;
    const tira = () => { el.classList.remove('on'); setTimeout(() => el.remove(), 320); };
    el._tira = tira;
    el.querySelector('button').onclick = tira;
    caixa.appendChild(el);
    while (caixa.children.length > 3) caixa.firstChild.remove();
    requestAnimationFrame(() => el.classList.add('on'));
    el._t = setTimeout(tira, erro ? 8000 : 5500);
  }
  const orig = logLine;
  logLine = function (tipo, msg) {   // eslint-disable-line no-global-assign
    orig.apply(this, arguments);
    try {
      if (!document.body.classList.contains('os-shell') || !window.__athenaBooted) return;
      const m = String(msg || '').trim(); if (!m) return;
      const erro = tipo === 'err';
      if (!(erro || (tipo === 'warn' && !RUIDO.test(m)) || IMPORTA.test(m))) return;
      const txt = m.charAt(0).toUpperCase() + m.slice(1);
      mostra(txt, erro);
      if (erro && typeof AthenaOS !== 'undefined' && AthenaOS.aviso) AthenaOS.aviso('Erro', txt, 'erro');
    } catch (_) {}
  };
})();

// Athena System · fluidez: rolar a conversa sempre liso.
// Enquanto o Senhor rola uma lista (conversa, notícias…), a esfera desenha a 30 quadros e deixa o processador para a rolagem.
// Com a bateria fraca (20% ou menos, fora da tomada), ela entra sozinha no modo leve e sai quando volta para a tomada.
// (rolagem: igual no Athena System e na Athena web do Windows)
(() => {
  let t = 0;
  // o brilho da esfera troca o filtro (caro a cada quadro) pela camada pronta enquanto rola; para a rolagem, o filtro volta
  const esf = () => [document.getElementById('orb-canvas'), document.getElementById('orb-glow')];
  const rolou = () => {
    if (!window.__athenaRolando) esf().forEach(e => e && e.classList.add('rolando'));
    window.__athenaRolando = true; clearTimeout(t);
    t = setTimeout(() => { window.__athenaRolando = false; esf().forEach(e => e && e.classList.remove('rolando')); }, 350);
  };
  document.addEventListener('scroll', rolou, { passive: true, capture: true });
  document.addEventListener('wheel', rolou, { passive: true, capture: true });
})();
(() => {
  if (document.body.dataset.sistema !== '1') return;
  let autoLeve = false; try { autoLeve = localStorage.getItem('athena_lite_auto') === '1'; } catch (_) {}
  const marca = (v) => { autoLeve = v; try { localStorage.setItem('athena_lite_auto', v ? '1' : '0'); } catch (_) {} };
  async function bateria() {
    try {
      const r = await (await fetch('/api/os/painel')).json();
      const b = r && r.bateria; if (!b || typeof setLite !== 'function') return;
      if (!b.tomada && b.pct <= 20 && !liteOn) {
        marca(true); setLite(true);
        if (typeof AthenaOS !== 'undefined' && AthenaOS.aviso) AthenaOS.aviso('Bateria fraca', 'Modo leve ligado para economizar. Volta ao normal na tomada.', 'info');
      } else if (autoLeve && (b.tomada || b.pct > 25)) { marca(false); if (liteOn) setLite(false); }
    } catch (_) {}
  }
  setTimeout(bateria, 8000); setInterval(bateria, 60000);
})();

// Athena System · fontes. As fontes da Athena vêm do Google (internet). O sistema traz uma cópia da Rajdhani e da
// Share Tech Mono (baixadas na montagem da ISO): sem internet a tela continua com as letras certas. O nome ATHENA usa a
// Orbitron (igual à Athena Web); se ela não carregar, entra a reserva no estilo dos desenhos (classe sem-orbitron).
(() => {
  if (document.body.dataset.sistema !== '1') return;
  const l = document.createElement('link'); l.rel = 'stylesheet'; l.href = '/static/fontes/fontes.css'; document.head.appendChild(l);
  const temOrbitron = () => [...document.fonts].some(f => f.family.replace(/["']/g, '') === 'Orbitron' && f.status === 'loaded');
  const confere = () => document.body.classList.toggle('sem-orbitron', !temOrbitron());
  document.fonts.ready.then(() => setTimeout(confere, 300));
  setTimeout(confere, 6000);
  window.addEventListener('online', () => {   // a internet voltou: tenta a Orbitron de novo
    if (!document.body.classList.contains('sem-orbitron')) return;
    const g = document.querySelector('link[href*="fonts.googleapis"]'); if (!g) return;
    const n = g.cloneNode(); n.href = g.href.replace(/&_=\d+$/, '') + '&_=' + Date.now(); g.after(n);
    n.onload = () => document.fonts.load('500 31px Orbitron').then(() => setTimeout(confere, 200)).catch(() => {});
  });
})();

// Athena System · "Perguntar à Athena sobre este arquivo" (botão direito no gerenciador de arquivos do Linux):
// o arquivo chega como anexo no chat, a Athena vem para a frente e o cursor já fica na caixa de mensagem.
(() => {
  if (document.body.dataset.sistema !== '1') return;
  let original = null;
  async function confere() {
    const inp0 = document.getElementById('input');
    if (original !== null && inp0 && !pending.length) { inp0.placeholder = original; original = null; }   // pergunta enviada: volta o texto de sempre
    try {
      const r = await (await fetch('/api/os/anexar')).json();
      // bloqueada por fora (tecla Win+L / Fn+F9): mostra a tela de bloqueio
      if (r && r.bloqueado && typeof AthenaOS !== 'undefined' && AthenaOS.travar && !(AthenaOS.estado && AthenaOS.estado.bloqueado)) AthenaOS.travar();
      // teclas do sistema que pedem algo à tela (Ctrl+Shift+Esc → gerenciador de tarefas)
      for (const k of (r && r.pedidos) || []) {
        if (k === 'tarefas' && typeof Tarefas !== 'undefined') Tarefas.aberta ? Tarefas.fechar() : Tarefas.abrir();
        else if (k === 'bluetooth' && typeof AthenaOS !== 'undefined' && AthenaOS.abre) { if (typeof Shell !== 'undefined' && Shell.paraAthena) Shell.paraAthena(); AthenaOS.abre('bluetooth'); }
        else if (k === 'notificacoes' && typeof AthenaOS !== 'undefined' && AthenaOS.abre) { if (typeof Shell !== 'undefined' && Shell.paraAthena) Shell.paraAthena(); AthenaOS.abre(); }
      }
      const novos = (r && r.anexos) || [];
      if (!novos.length) return;
      for (const a of novos) { pending.push({ key: Math.random(), ...a, loading: false }); logLine('ok', 'anexo pronto: ' + a.name); }
      renderChips();
      if (typeof Shell !== 'undefined' && Shell.paraAthena) Shell.paraAthena();
      const inp = document.getElementById('input');
      if (inp) { if (original === null) original = inp.placeholder; inp.placeholder = novos.length > 1 ? 'Pergunte sobre os arquivos…' : 'Pergunte sobre o arquivo…'; setTimeout(() => inp.focus(), 150); }
    } catch (_) {}
  }
  setInterval(confere, 1500);
})();
