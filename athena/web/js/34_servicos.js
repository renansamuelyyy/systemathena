// Athena System (fase 6): gerenciador de tarefas (Ctrl+Shift+Esc) e desinstalar programas.
// Só no Athena System. Nada daqui vai para a conversa ou para a IA: são números do PC e nomes de programas.
const Tarefas = (() => {
  if (document.body.dataset.sistema !== '1') return { ativo: false, abrir() {} };
  const $ = (s, r = document) => r.querySelector(s);
  const h = (s) => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const sv = (d, w = 20) => `<svg width="${w}" height="${w}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${d}"/></svg>`;
  const I = {
    tela: 'M3 4h18v14H3zM7 14l3-4 3 2 4-5M8 21h8', x: 'M6 6l12 12M18 6 6 18', cpu: 'M7 7h10v10H7zM9 3v4M15 3v4M9 17v4M15 17v4M3 9h4M3 15h4M17 9h4M17 15h4',
    ram: 'M3 8h18v8H3zM7 8v8M11 8v8M15 8v8M19 8v8M5 16v3M19 16v3', relogio: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 7v5l3 2',
    cadeado: 'M5 11h14v10H5zM8 11V7a4 4 0 0 1 8 0v4', janela: 'M3 5h18v14H3zM3 9h18', engr: 'M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM12 2.5v3M12 18.5v3M2.5 12h3M18.5 12h3'
  };
  const api = async (url, corpo) => {
    try { const r = await fetch(url, corpo === undefined ? { cache: 'no-store' } : { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(corpo) }); return await r.json(); }
    catch (_) { return { ok: false, erro: 'sem resposta' }; }
  };
  const raiz = document.createElement('div'); raiz.id = 'os-tarefas'; raiz.setAttribute('role', 'dialog'); raiz.setAttribute('aria-modal', 'true'); raiz.setAttribute('aria-label', 'Gerenciador de tarefas');
  raiz.innerHTML = `<div class="ost-fundo"></div><section class="ost-win">
    <header class="ost-cab"><span class="ost-ic">${sv(I.tela, 22)}</span><div><span class="ost-crumb">SISTEMA // TAREFAS</span><h1>Gerenciador de tarefas</h1></div>
      <span class="ost-dica">Ctrl+Shift+Esc</span><button type="button" class="ost-fecha" aria-label="Fechar">${sv(I.x, 16)}</button></header>
    <div class="ost-medidores">
      <div class="ost-m" data-m="cpu"><span class="ost-m-ic">${sv(I.cpu, 18)}</span><div><small>PROCESSADOR</small><b>—</b><span class="ost-barra"><i></i></span><em></em></div></div>
      <div class="ost-m" data-m="ram"><span class="ost-m-ic">${sv(I.ram, 18)}</span><div><small>MEMÓRIA</small><b>—</b><span class="ost-barra"><i></i></span><em></em></div></div>
      <div class="ost-m" data-m="lig"><span class="ost-m-ic">${sv(I.relogio, 18)}</span><div><small>LIGADO HÁ</small><b>—</b><em>desde que o PC ligou</em></div></div>
    </div>
    <div class="ost-tab-cab"><span>APP</span><span>PROCESSADOR</span><span>MEMÓRIA</span><span></span></div>
    <div class="ost-lista" role="list"></div>
    <footer class="ost-pe"><span class="ost-msg"></span><span class="ost-leg">Forçar fechar: o app fecha na hora e o que não estava salvo nele se perde.</span></footer>
  </section>`;
  document.body.appendChild(raiz);
  const lista = $('.ost-lista', raiz), msgEl = $('.ost-msg', raiz);
  let aberta = false, timer = 0, armado = '', ultimo = null, msgT = 0;
  const diz = (t, tipo) => { msgEl.textContent = t || ''; msgEl.dataset.tipo = tipo || ''; clearTimeout(msgT); if (t) msgT = setTimeout(() => { msgEl.textContent = ''; }, 5000); };
  const mem = (mb) => mb >= 1024 ? (mb / 1024).toFixed(1).replace('.', ',') + ' GB' : Math.round(mb) + ' MB';
  const inicial = (n) => (String(n).match(/[A-Za-zÀ-ú0-9]/) || ['?'])[0].toUpperCase();
  function linha(g, ram) {
    const cpuCls = g.cpu >= 60 ? ' quente' : g.cpu >= 25 ? ' morno' : '';
    const memPct = Math.min(100, ram ? g.mb / (ram * 1024) * 100 : 0);
    const bt = g.sistema
      ? `<span class="ost-prot" title="Do sistema: a Athena não deixa fechar por aqui">${sv(I.cadeado, 15)}</span>`
      : `<button type="button" class="ost-mata${armado === g.id ? ' arm' : ''}" data-id="${h(g.id)}">${armado === g.id ? 'Fechar mesmo?' : 'Forçar fechar'}</button>`;
    return `<div class="ost-l${g.sistema ? ' sis' : ''}" role="listitem" data-id="${h(g.id)}">
      <span class="ost-nome"><span class="ost-av${g.sistema ? ' sis' : ''}">${g.sistema ? sv(I.engr, 16) : inicial(g.nome)}</span><span><b>${h(g.nome)}</b><small>${g.processos} processo${g.processos === 1 ? '' : 's'}${g.janela ? ' · com janela' : ''}</small></span></span>
      <span class="ost-num${cpuCls}"><span class="ost-mini"><i style="transform:scaleX(${Math.min(100, g.cpu) / 100})"></i></span><b>${String(g.cpu).replace('.', ',')}%</b></span>
      <span class="ost-num"><span class="ost-mini m"><i style="transform:scaleX(${memPct / 100})"></i></span><b>${mem(g.mb)}</b></span>
      ${bt}</div>`;
  }
  function pinta(d) {
    ultimo = d;
    const set = (m, txt, pct, sub) => {
      const el = $(`[data-m="${m}"]`, raiz); $('b', el).textContent = txt;
      const i = $('.ost-barra i', el); if (i) { i.style.transform = `scaleX(${Math.max(0, Math.min(100, pct)) / 100})`; i.classList.toggle('quente', pct >= 85); }
      if (sub != null) $('em', el).textContent = sub;
    };
    set('cpu', String(d.cpu).replace('.', ',') + '%', d.cpu, `${d.nucleos} núcleo${d.nucleos === 1 ? '' : 's'}`);
    const rp = d.ram_total ? d.ram_usada / d.ram_total * 100 : 0;
    set('ram', `${String(d.ram_usada).replace('.', ',')} de ${String(d.ram_total).replace('.', ',')} GB`, rp, Math.round(rp) + '% em uso');
    const hh = Math.floor(d.ligado_h), mm = Math.round((d.ligado_h - hh) * 60);
    set('lig', hh ? `${hh} h ${mm} min` : `${mm} min`, 0, null);
    const apps = d.grupos.filter(g => !g.sistema), sis = d.grupos.filter(g => g.sistema);
    lista.innerHTML = (apps.length ? apps.map(g => linha(g, d.ram_total)).join('') : '<div class="ost-vazio">Nenhum app aberto agora.</div>')
      + `<div class="ost-sec">SISTEMA E ATHENA</div>` + sis.map(g => linha(g, d.ram_total)).join('');
    lista.querySelectorAll('.ost-mata').forEach(b => b.onclick = () => mata(b.dataset.id));
  }
  async function carrega() {
    clearTimeout(timer);
    if (!aberta) return;
    const d = await api('/api/os/tarefas');
    if (!aberta) return;
    if (d && d.ok) pinta(d); else diz((d && d.erro) || 'não consegui ler os processos', 'erro');
    timer = setTimeout(carrega, 1600);
  }
  async function mata(id) {
    if (armado !== id) { armado = id; ultimo && pinta(ultimo); setTimeout(() => { if (armado === id) { armado = ''; ultimo && pinta(ultimo); } }, 3500); return; }
    armado = '';
    const g = ultimo && ultimo.grupos.find(x => x.id === id);
    const r = await api('/api/os/tarefas', { acao: 'fechar', id });
    if (r.ok) diz(`${g ? g.nome : 'O app'} foi fechado.`, 'ok'); else diz(r.erro || 'não consegui fechar', 'erro');
    setTimeout(carrega, 400);
  }
  function abrir() {
    if (aberta) return;
    aberta = true; raiz.classList.add('on'); armado = '';
    window.dispatchEvent(new CustomEvent('athena:os-overlay', { detail: true }));
    if (typeof Shell !== 'undefined' && Shell.paraAthena) Shell.paraAthena();
    lista.innerHTML = '<div class="ost-vazio">Medindo…</div>';
    carrega();
    setTimeout(() => $('.ost-fecha', raiz).focus(), 60);
  }
  function fechar() {
    if (!aberta) return;
    aberta = false; raiz.classList.remove('on'); clearTimeout(timer);
    window.dispatchEvent(new CustomEvent('athena:os-overlay', { detail: false }));
  }
  $('.ost-fecha', raiz).onclick = fechar;
  $('.ost-fundo', raiz).onclick = fechar;
  document.addEventListener('keydown', (e) => {
    if (aberta && e.key === 'Escape') { e.stopPropagation(); e.preventDefault(); fechar(); return; }
    // dentro da tela da Athena (o Openbox pega a mesma tecla quando um app está na frente)
    if (e.ctrlKey && e.shiftKey && e.key === 'Escape') { e.preventDefault(); aberta ? fechar() : abrir(); }
  }, true);
  return { ativo: true, abrir, fechar, get aberta() { return aberta; } };
})();

// ---------------------------------------------------------------- desinstalar programas (grade e Configurações)
const Programas = (() => {
  if (document.body.dataset.sistema !== '1') return { ativo: false, desinstalar() {} };
  const h = (s) => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const api = async (url, corpo) => {
    try { const r = await fetch(url, corpo === undefined ? { cache: 'no-store' } : { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(corpo) }); return await r.json(); }
    catch (_) { return { ok: false, erro: 'sem resposta' }; }
  };
  const lixo = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"/></svg>';
  let caixa = null;
  function fecha() {
    if (!caixa) return;
    const c = caixa; caixa = null; c.classList.remove('on');
    window.dispatchEvent(new CustomEvent('athena:os-overlay', { detail: false }));
    setTimeout(() => c.remove(), 260);
  }
  // alvo: { id } (lista das Configurações) ou { app, nome } (grade: x:opera.desktop)
  async function desinstalar(alvo, depois) {
    if (caixa) return;
    const lst = await api('/api/os/programas');
    const p = lst.ok ? (lst.lista || []).find(x => (alvo.id && x.id === alvo.id) || (alvo.app && x.app === alvo.app)) : null;
    caixa = document.createElement('div'); caixa.className = 'osd-conf'; caixa.setAttribute('role', 'alertdialog'); caixa.setAttribute('aria-modal', 'true');
    window.dispatchEvent(new CustomEvent('athena:os-overlay', { detail: true }));
    const nome = p ? p.nome : (alvo.nome || 'este programa');
    if (!p) {
      caixa.innerHTML = `<div class="osdc-fundo"></div><div class="osdc-win"><span class="osdc-ic">${lixo}</span><h2>${h(nome)}</h2>
        <p>Esse veio com o sistema (ou é parte da Athena): não dá para desinstalar por aqui.</p><div class="osdc-bts"><button type="button" class="osdc-ok">Entendi</button></div></div>`;
    } else {
      caixa.innerHTML = `<div class="osdc-fundo"></div><div class="osdc-win"><span class="osdc-ic perigo">${lixo}</span><h2>Desinstalar ${h(p.nome)}?</h2>
        <p>${p.mb ? `Libera uns <b>${p.mb >= 1024 ? (p.mb / 1024).toFixed(1).replace('.', ',') + ' GB' : p.mb + ' MB'}</b>. ` : ''}Os arquivos que o Senhor fez com ele (Documentos, Downloads, Imagens…) <b>não</b> são apagados.${p.detalhe ? `<br><small>${h(p.detalhe)}</small>` : ''}</p>
        <div class="osdc-prog" hidden><span class="osdc-barra"><i></i></span><small class="osdc-tx">Começando…</small></div>
        <div class="osdc-bts"><button type="button" class="osdc-nao">Cancelar</button><button type="button" class="osdc-sim">Desinstalar</button></div></div>`;
    }
    document.body.appendChild(caixa);
    requestAnimationFrame(() => requestAnimationFrame(() => caixa && caixa.classList.add('on')));
    const c = caixa, q = (s) => c.querySelector(s);
    q('.osdc-fundo').onclick = () => { if (!c.classList.contains('rodando')) fecha(); };
    c.addEventListener('keydown', (e) => { if (e.key === 'Escape' && !c.classList.contains('rodando')) { e.stopPropagation(); fecha(); } });
    if (!p) { q('.osdc-ok').onclick = fecha; setTimeout(() => q('.osdc-ok').focus(), 60); return; }
    q('.osdc-nao').onclick = fecha;
    setTimeout(() => q('.osdc-nao').focus(), 60);
    q('.osdc-sim').onclick = async () => {
      const r = await api('/api/os/programas', { acao: 'desinstalar', id: p.id });
      if (!r.ok) { q('p').innerHTML = h(r.erro || 'não deu certo'); q('.osdc-sim').remove(); q('.osdc-nao').textContent = 'Fechar'; return; }
      c.classList.add('rodando'); q('.osdc-prog').hidden = false; q('.osdc-bts').hidden = true; q('h2').textContent = 'Desinstalando ' + p.nome + '…';
      const vigia = async () => {
        const e = await api('/api/os/programas');
        if (!caixa || caixa !== c) return;
        q('.osdc-barra i').style.transform = `scaleX(${(e.progresso || 0) / 100})`; q('.osdc-tx').textContent = e.texto || '';
        if (e.rodando) return setTimeout(vigia, 700);
        c.classList.remove('rodando');
        if (e.erro) { q('h2').textContent = 'Não deu para desinstalar'; q('.osdc-tx').textContent = e.erro; c.classList.add('erro'); q('.osdc-bts').hidden = false; q('.osdc-sim').remove(); q('.osdc-nao').textContent = 'Fechar'; return; }
        q('h2').textContent = p.nome + ' foi desinstalado'; q('.osdc-tx').textContent = 'Pronto, Senhor.'; c.classList.add('feito');
        try { AthenaOS.aviso('Programa desinstalado', p.nome + ' saiu do PC.', 'ok'); } catch (_) {}
        depois && depois();
        setTimeout(fecha, 1700);
      };
      vigia();
    };
  }
  return { ativo: true, desinstalar };
})();

// ---------------------------------------------------------------- avisos de segurança: "reinicie para terminar" (uma vez por ligada)
(() => {
  if (document.body.dataset.sistema !== '1') return;
  let avisou = false;
  async function olha() {
    try {
      const s = await (await fetch('/api/os/seguranca', { cache: 'no-store' })).json();
      if (s && s.ok && s.reiniciar && !avisou && typeof AthenaOS !== 'undefined' && AthenaOS.aviso) {
        avisou = true; AthenaOS.aviso('Correções de segurança instaladas', 'Reinicie quando puder para terminar.', 'info');
      }
    } catch (_) {}
  }
  setTimeout(olha, 90000); setInterval(olha, 3 * 3600 * 1000);
})();
