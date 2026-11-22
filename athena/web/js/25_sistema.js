// Athena · Athena System: quando a Athena É o sistema do PC (Linux no pendrive, tela cheia).
// - links e "nova aba" vão para o Firefox (uma janela de verdade ao lado), não para uma janela solta da tela da Athena;
// - desligar/reiniciar: cartão com contagem de 10 s e Cancelar; agendado ("daqui a 30 min") vira um aviso fixo com Cancelar.
// Fora do Athena System (body sem data-sistema="1") nada daqui muda o comportamento.
const Sistema = (() => {
  const ativo = document.body.dataset.sistema === '1';
  const NOMES = { desligar: 'Desligando o PC', reiniciar: 'Reiniciando o PC' };
  const SEG = 10;
  let cartao = null, tic = 0, aviso = null, avisoTic = 0;

  // ------------------------------------------------------------ sites → Firefox
  function externo(u) {
    try {
      const x = new URL(u, location.href);
      if (!/^https?:$/.test(x.protocol) || x.origin === location.origin || /\.onion$/i.test(x.hostname)) return null;
      return x.href;
    } catch (_) { return null; }
  }
  async function abrir(url) {
    try {
      const r = await (await fetch('/api/sistema/abrir', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ url }) })).json();
      if (r.ok) { logLine('info', 'abrindo no ' + (r.navegador || 'Firefox') + ': ' + url); if (typeof Shell !== 'undefined' && Shell.paraApps) setTimeout(Shell.paraApps, 50); }
      else logLine('err', 'não consegui abrir no Firefox: ' + (r.erro || '?'));
      return !!r.ok;
    } catch (e) { logLine('err', 'não consegui abrir no Firefox: ' + e.message); return false; }
  }
  if (ativo) {
    const pega = (e) => {
      if (e.defaultPrevented || (e.type === 'auxclick' && e.button !== 1)) return;
      const a = e.target && e.target.closest ? e.target.closest('a[href]') : null;
      if (!a || a.hasAttribute('download')) return;
      const u = externo(a.getAttribute('href'));
      if (!u) return;
      e.preventDefault(); e.stopPropagation();
      abrir(u);
    };
    document.addEventListener('click', pega, true);
    document.addEventListener('auxclick', pega, true);
    const abreOriginal = window.open.bind(window);
    window.open = function (url, alvo, recursos) {
      const u = externo(url || '');
      if (!u) return abreOriginal(url, alvo, recursos);
      abrir(u);
      return { closed: false, opener: null, close() {}, focus() {}, blur() {}, location: {}, document: null };
    };
  }

  // ------------------------------------------------------------ desligar / reiniciar agora (com contagem)
  function fechaCartao() {
    clearInterval(tic); tic = 0;
    if (!cartao) return;
    const c = cartao; cartao = null;
    c.classList.remove('on');
    setTimeout(() => c.remove(), 320);
    document.removeEventListener('keydown', teclaCartao, true);
  }
  function teclaCartao(e) {
    if (!cartao) return;
    if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); cancelar(); }
  }
  function cancelar() {
    if (!cartao) return;
    const acao = cartao.dataset.acao;
    fechaCartao();
    logLine('info', (acao === 'desligar' ? 'desligamento' : 'reinício') + ' cancelado');
  }
  async function executa(acao, minutos) {
    try {
      const r = await (await fetch('/api/sistema/energia', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ acao, minutos: minutos || 0 }) })).json();
      if (!r.ok) throw new Error(r.erro || 'o sistema não deixou');
      return r;
    } catch (e) { logLine('err', 'sistema: ' + e.message); return null; }
  }
  function contagem(acao) {
    if (!ativo) { logLine('warn', 'desligar/reiniciar só no Athena System'); return; }
    fechaCartao();
    const c = document.createElement('div');
    c.className = 'sis-cartao'; c.dataset.acao = acao;
    c.setAttribute('role', 'alertdialog'); c.setAttribute('aria-label', NOMES[acao]);
    c.innerHTML = `
      <div class="sis-c-topo"><span class="sis-c-ic">${acao === 'desligar'
        ? '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M12 3v8"/><path d="M6.4 6.4a8 8 0 1 0 11.2 0"/></svg>'
        : '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 11a8 8 0 1 0-2.3 5.7"/><path d="M20 4v7h-7"/></svg>'}</span>
        <div><b>${NOMES[acao]}</b><small>em <i class="sis-c-n">${SEG}</i> segundos</small></div></div>
      <div class="sis-c-barra"><i style="animation-duration:${SEG}s"></i></div>
      <div class="sis-c-bts"><button type="button" class="sis-c-cancel">Cancelar <kbd>Esc</kbd></button><button type="button" class="sis-c-ja">${acao === 'desligar' ? 'Desligar agora' : 'Reiniciar agora'}</button></div>`;
    document.body.appendChild(c); cartao = c;
    requestAnimationFrame(() => requestAnimationFrame(() => c.classList.add('on')));
    c.querySelector('.sis-c-cancel').onclick = cancelar;
    c.querySelector('.sis-c-ja').onclick = () => vai(acao);
    document.addEventListener('keydown', teclaCartao, true);
    const fim = Date.now() + SEG * 1000;
    tic = setInterval(() => {
      const n = Math.max(0, Math.ceil((fim - Date.now()) / 1000));
      const el = c.querySelector('.sis-c-n'); if (el) el.textContent = n;
      if (n <= 0) vai(acao);
    }, 200);
  }
  async function vai(acao) {
    if (!cartao) return;
    clearInterval(tic); tic = 0;
    cartao.classList.add('indo');
    cartao.querySelector('.sis-c-topo small').textContent = acao === 'desligar' ? 'Até logo, Senhor.' : 'Já volto, Senhor.';
    cartao.querySelectorAll('button').forEach(b => { b.disabled = true; });
    const r = await executa(acao, 0);
    if (!r) { fechaCartao(); return; }
    logLine('info', acao === 'desligar' ? 'desligando o PC' : 'reiniciando o PC');
  }

  // ------------------------------------------------------------ agendado: aviso fixo no topo
  function mostraAgendado(a) {
    tiraAviso();
    if (!a || !a.quando) return;
    const hora = new Date(a.quando * 1000).toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
    const d = document.createElement('div');
    d.className = 'sis-aviso';
    d.innerHTML = `<span class="sis-a-ponto"></span><span>${a.acao === 'reiniciar' ? 'Reinicia' : 'Desliga'} às <b>${hora}</b> <i class="sis-a-falta"></i></span><button type="button">Cancelar</button>`;
    d.querySelector('button').onclick = async () => {
      const r = await executa('cancelar');
      if (r) { tiraAviso(); logLine('info', 'desligamento agendado cancelado'); }
    };
    document.body.appendChild(d); aviso = d;
    requestAnimationFrame(() => requestAnimationFrame(() => d.classList.add('on')));
    const falta = () => {
      const s = Math.max(0, Math.round(a.quando - Date.now() / 1000));
      const el = d.querySelector('.sis-a-falta');
      if (el) el.textContent = s >= 3600 ? `· faltam ${Math.floor(s / 3600)} h ${Math.round((s % 3600) / 60)} min` : s >= 60 ? `· faltam ${Math.round(s / 60)} min` : `· faltam ${s} s`;
    };
    falta(); avisoTic = setInterval(falta, 15000);
  }
  function tiraAviso() {
    clearInterval(avisoTic); avisoTic = 0;
    if (!aviso) return;
    const d = aviso; aviso = null;
    d.classList.remove('on'); setTimeout(() => d.remove(), 320);
  }

  // ------------------------------------------------------------ o que vem do chat (@@sistema) ou dos botões
  function energia(d) {
    if (!d) return;
    if (d.acao === 'cancelar') { fechaCartao(); tiraAviso(); return; }
    if (d.acao === 'tarefas') { if (typeof Tarefas !== 'undefined') Tarefas.abrir(); return; }
    if (d.acao === 'suspender') {   // espera a Athena terminar de falar (até 8 s) e o PC dorme
      const fim = Date.now() + 8000;
      const vai = () => { if (typeof Voz !== 'undefined' && Voz.falando && Date.now() < fim) return setTimeout(vai, 300); if (typeof AthenaOS !== 'undefined' && AthenaOS.suspender) AthenaOS.suspender(); };
      setTimeout(vai, 900); return;
    }
    if (d.agendado) { mostraAgendado(d); return; }
    if (d.acao === 'desligar' || d.acao === 'reiniciar') contagem(d.acao);
  }
  // ------------------------------------------------------------ descanso de tela: pendrive, bateria e Wi-Fi no canto
  let painel = {};
  function atualizaPainel() {
    return fetch('/api/sistema').then(r => r.json()).then(e => { painel = (e && e.painel) || {}; return e; }).catch(() => null);
  }
  function resumoSaver() {
    if (!ativo) return '';
    const p = painel, partes = [];
    if (p.disco != null) partes.push('PENDRIVE ' + p.disco + '%');
    if (p.bateria != null) partes.push((p.tomada ? 'BATERIA ⚡' : 'BATERIA ') + p.bateria + '%');
    partes.push(p.wifi ? 'WI-FI ' + String(p.wifi).toUpperCase() : 'SEM WI-FI');
    return ' · ' + partes.join(' · ');
  }
  if (ativo) {
    document.body.classList.add('athena-sistema');
    const tl = document.querySelector('#saver .sv-corner.tl');
    if (tl) tl.textContent = 'ATHENA SYSTEM // STANDBY';
    atualizaPainel().then(e => { if (e && e.agendado) mostraAgendado(e.agendado); });
    setInterval(() => { if (document.body.classList.contains('saver')) atualizaPainel(); }, 30000);
  }
  return { ativo, abrir, energia, cancelar, resumoSaver, atualizaPainel, _externo: externo };
})();

// ------------------------------------------------------------ Athena OS ao vivo: trazer a memória do Windows e instalar
(() => {
  if (document.body.dataset.sistema !== '1') return;
  const IC_IMP = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3v12m0 0-4-4m4 4 4-4"/><path d="M4 17v2a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-2"/></svg>';
  const IC_WIFI = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M2 9a16 16 0 0 1 20 0M5 12.5a11 11 0 0 1 14 0M8.5 16a6 6 0 0 1 7 0M12 19.5h.01"/></svg>';
  const IC_INS = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4"/></svg>';
  async function post(url) {
    const r = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' });
    return r.json();
  }
  function monta() {
    const el = document.createElement('div');
    el.className = 'sis-vivo';
    el.innerHTML =
      '<div class="sis-v-tit"><span class="sis-v-pt"></span>MODO EXPERIMENTAR</div>' +
      '<p>Rodando do pendrive, nada no PC foi mudado. Comece pelo Wi‑Fi e depois traga a memória do Windows.</p>' +
      '<div class="sis-v-bts"><button class="sis-v-wifi">' + IC_WIFI + 'Wi‑Fi</button>' +
      '<button class="sis-v-imp">' + IC_IMP + 'Trazer memória</button>' +
      '<button class="sis-v-ins">' + IC_INS + 'Instalar</button></div>' +
      '<small class="sis-v-msg"></small><button class="sis-v-x" title="Esconder">×</button>';
    document.body.appendChild(el);
    requestAnimationFrame(() => el.classList.add('on'));
    const msg = el.querySelector('.sis-v-msg');
    const diz = (t, erro) => { msg.textContent = t; msg.classList.toggle('erro', !!erro); };
    el.querySelector('.sis-v-x').onclick = () => { el.classList.remove('on'); setTimeout(() => el.remove(), 320); };
    const bImp = el.querySelector('.sis-v-imp');
    bImp.onclick = async () => {
      bImp.disabled = true; diz('Procurando a Athena no Windows…');
      try {
        const r = await post('/api/sistema/importar');
        if (r.ok) { diz((r.mensagem || 'Memória trazida.') + ' Religando a Athena…'); setTimeout(() => location.reload(), 4500); }
        else { diz(r.erro || 'Não consegui.', true); bImp.disabled = false; }
      } catch (e) { diz('Não consegui: ' + e.message, true); bImp.disabled = false; }
    };
    el.querySelector('.sis-v-wifi').onclick = async () => {
      diz('Abrindo o Wi‑Fi… (setas para escolher, Enter para conectar, Esc para fechar)');
      try { const r = await post('/api/sistema/wifi'); if (!r.ok) diz(r.erro || 'Não consegui.', true); }
      catch (e) { diz('Não consegui: ' + e.message, true); }
    };
    const bIns = el.querySelector('.sis-v-ins');
    bIns.onclick = async () => {
      diz('Abrindo o instalador…');
      try { const r = await post('/api/sistema/instalar'); diz(r.ok ? 'Instalador aberto.' : (r.erro || 'Não consegui.'), !r.ok); }
      catch (e) { diz('Não consegui: ' + e.message, true); }
    };
  }
  Promise.all([fetch('/api/sistema').then(r => r.json()), fetch('/api/os/estado').then(r => r.json()).catch(() => ({}))])
    .then(([s, o]) => {
      if (!s.ao_vivo) return;
      if (o.primeira_vez) window.addEventListener('athena:os-pronto', monta, { once: true });   // depois das boas-vindas
      else monta();
    }).catch(() => {});
})();
