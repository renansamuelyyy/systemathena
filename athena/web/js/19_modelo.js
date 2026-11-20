// Athena · Seletor de modelo (estilo Claude): o chip embaixo da mensagem abre um menu com o modelo atual,
// "Esforço ›" e "Mais modelos ›". Sempre começa no Automático. DeepSeek e MeroMero só aparecem no modo Evil
// e ligam o modo anônimo sozinhos. Quem decide de verdade o que vale é o servidor (nucleo/modelos.py).
const Modelo = (() => {
  const $ = (id) => document.getElementById(id);
  const esc = (s) => String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);
  const IC = {
    ck: '<svg class="ck" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>',
    sx: '<svg class="sx" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 6l6 6-6 6"/></svg>',
    info: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 7.6v.4"/></svg>',
  };
  const EASE = 'cubic-bezier(.16,1,.3,1)';
  const ESF = { '': 'Padrão', baixo: 'Baixo', medio: 'Médio', alto: 'Alto' };
  const lite = () => document.body.classList.contains('lite');
  const mola = () => (!lite() && typeof SPRING_IN !== 'undefined' && SPRING_IN) ? SPRING_IN : { ms: 360, css: EASE };

  let lista = [], esforcos = [], escolha = 'auto', esforco = '', modoAtual = 'bom';
  let anonAuto = false, aberto = false, sub = null, subBtn = null, tSub = 0;
  try { modoAtual = localStorage.getItem('athena_mode') || 'bom'; esforco = localStorage.getItem('athena_esforco') || ''; } catch (_) {}
  if (!(esforco in ESF)) esforco = '';
  const curto = (m) => String((m && m.nome) || '').split(' ')[0];
  const atual = () => lista.find(m => m.id === escolha) || lista[0] || { id: 'auto', nome: 'Automático', desc: '', esforco: true, tags: [] };

  /* ---------- dados ---------- */
  async function carregar() {
    try {
      const d = await (await fetch('/api/modelos?modo=' + encodeURIComponent(modoAtual))).json();
      lista = d.modelos || []; esforcos = d.esforcos || [];
    } catch (_) {}
    chip(false);
  }
  function chip(animar) {
    const m = atual(), n = $('mc-nome');
    n.textContent = m.nome;
    $('mc-esf').textContent = (m.esforco && esforco) ? ESF[esforco] : '';
    const c = $('model-chip');
    c.classList.toggle('anon-forcado', !!m.anon);
    c.title = 'Modelo: ' + m.nome + (m.desc ? ' · ' + m.desc : '');
    if (animar) { n.classList.remove('troca'); void n.offsetWidth; n.classList.add('troca'); }
  }

  /* ---------- montagem dos menus ---------- */
  function tags(m) {
    let h = (m.tags || []).map(t => `<span class="mm-tag${/só no Evil|sem censura/.test(t) ? ' evil' : ''}">${IC.info}${esc(t)}</span>`).join('');
    if (m.ok === false) h += `<span class="mm-tag falta">${IC.info}${esc(m.nota || 'não configurado')}</span>`;
    return h;
  }
  function htmlPrincipal() {
    const m = atual();
    let h = `<button class="mm-it sel" data-id="${esc(m.id)}" role="menuitemradio" aria-checked="true"><span class="tx"><span class="nm">${esc(m.nome)}</span>` +
            `<span class="ds">${esc(m.desc || '')}</span></span>${IC.ck}</button>`;
    if (m.id !== 'auto') h += `<button class="mm-it" data-id="auto" role="menuitemradio" aria-checked="false"><span class="tx"><span class="nm">Automático</span>` +
                              `<span class="ds">Voltar para a corrente de sempre</span></span>${IC.ck}</button>`;
    h += '<div class="mm-sep"></div>';
    h += `<button class="mm-it" data-sub="esforco" aria-haspopup="menu"${m.esforco ? '' : ' aria-disabled="true" title="Este modelo não tem ajuste de esforço"'}>` +
         `<span class="tx"><span class="nm">Esforço</span></span><span class="vl">${m.esforco ? ESF[esforco] : 'não ajustável'}</span>${IC.sx}</button>`;
    h += '<div class="mm-sep"></div>';
    h += `<button class="mm-it" data-sub="modelos" aria-haspopup="menu"><span class="tx"><span class="nm">Mais modelos</span></span>` +
         `<span class="vl">${lista.length}</span>${IC.sx}</button>`;
    h += '<div class="mm-sep"></div>';
    h += `<div class="mm-rodape">${IC.info}<span>${modoAtual === 'evil'
      ? 'DeepSeek e MeroMero são exclusivos do Evil e ligam o modo anônimo sozinhos.'
      : 'Os modelos do BeaverAI só entram quando o Senhor escolhe.'} Ao abrir a Athena, volta sempre para o Automático.</span></div>`;
    return h;
  }
  function htmlModelos() {
    let h = '', grupo = null;
    const nomes = { auto: '', corrente: 'Corrente', beaver: 'BeaverAI' };
    lista.forEach(m => {
      if (m.grupo !== grupo) { grupo = m.grupo; if (nomes[grupo]) h += `<div class="mm-grupo">${nomes[grupo]}</div>`; }
      const sel = m.id === escolha;
      h += `<button class="mm-it${sel ? ' sel' : ''}" data-id="${esc(m.id)}" role="menuitemradio" aria-checked="${sel}"${m.ok === false ? ' aria-disabled="true"' : ''} title="${esc(m.desc || '')}">` +
           `<span class="tx"><span class="nm"><span class="n">${esc(m.nome)}</span>${tags(m)}</span></span>${IC.ck}</button>`;
    });
    return h;
  }
  function htmlEsforco() {
    return esforcos.map(e => `<button class="mm-it${e.id === esforco ? ' sel' : ''}" data-esf="${esc(e.id)}" role="menuitemradio" aria-checked="${e.id === esforco}">` +
      `<span class="tx"><span class="nm">${esc(e.nome)}</span><span class="ds">${esc(e.desc)}</span></span>${IC.ck}</button>`).join('');
  }

  /* ---------- posição (só ao abrir: nada de layout durante as animações) ---------- */
  function posMenu() {
    const r = $('model-chip').getBoundingClientRect(), m = $('model-menu');
    const w = m.offsetWidth, h = m.offsetHeight;
    const x = Math.max(12, Math.min(r.right - w, innerWidth - w - 12));
    let y = r.top - h - 8, cima = true;
    if (y < 12) { y = Math.min(r.bottom + 8, innerHeight - h - 12); cima = false; }
    m.style.left = x + 'px'; m.style.top = y + 'px';
    m.style.transformOrigin = `${Math.round(r.right - x - 20)}px ${cima ? h : 0}px`;
  }
  function posSub(btn) {
    const s = $('model-sub'), mr = $('model-menu').getBoundingClientRect(), br = btn.getBoundingClientRect();
    const w = s.offsetWidth, h = s.offsetHeight;
    let x = mr.left - w - 8, esq = true;
    if (x < 12) { x = mr.right + 8; esq = false; }
    if (x + w > innerWidth - 12) x = Math.max(12, innerWidth - w - 12);
    const y = Math.max(12, Math.min(br.bottom - h + 6, innerHeight - h - 12));
    s.style.left = x + 'px'; s.style.top = y + 'px';
    s.style.transformOrigin = `${esq ? '100%' : '0%'} ${Math.round(br.top + br.height / 2 - y)}px`;
    s.dataset.lado = esq ? 'esq' : 'dir';
  }

  /* ---------- abrir / fechar ---------- */
  function cascata(box) {
    if (lite()) return;
    box.querySelectorAll('.mm-it, .mm-sep, .mm-rodape, .mm-grupo').forEach((e, i) => e.animate(
      [{ opacity: 0, transform: 'translate3d(0,4px,0)' }, { opacity: 1, transform: 'none' }],
      { duration: 280, delay: 25 + Math.min(i, 12) * 16, easing: EASE, fill: 'backwards' }));
  }
  function abrir(focarPrimeiro) {
    if (aberto) return;
    aberto = true;
    const m = $('model-menu');
    m.getAnimations().forEach(a => a.cancel());
    m.innerHTML = htmlPrincipal();
    m.classList.add('open'); posMenu();
    $('model-chip').setAttribute('aria-expanded', 'true');
    const k = mola();
    m.animate([{ opacity: 0, transform: 'translate3d(0,10px,0) scale(.95)' }, { opacity: 1, transform: 'none' }], { duration: k.ms, easing: k.css });
    cascata(m);
    if (focarPrimeiro) foca(m, 0);
    document.addEventListener('pointerdown', fora, true);
    window.addEventListener('resize', fecharJa);
  }
  function fechar(devolverFoco) {
    if (!aberto) return;
    aberto = false;
    fecharSub(true);
    const m = $('model-menu');
    $('model-chip').setAttribute('aria-expanded', 'false');
    m.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'translate3d(0,6px,0) scale(.97)' }],
      { duration: 150, easing: 'cubic-bezier(.4,0,1,1)', fill: 'forwards' }).finished
      .then(() => { if (!aberto) { m.classList.remove('open'); m.getAnimations().forEach(a => a.cancel()); } }, () => {});
    document.removeEventListener('pointerdown', fora, true);
    window.removeEventListener('resize', fecharJa);
    if (devolverFoco) $('model-chip').focus({ preventScroll: true });
  }
  const fecharJa = () => fechar(false);
  function fora(e) { if (!e.target.closest('#model-menu, #model-sub, #model-chip')) fechar(false); }

  function abrirSub(tipo, btn, focarPrimeiro) {
    clearTimeout(tSub);
    if (!btn || btn.getAttribute('aria-disabled') === 'true') return;
    const s = $('model-sub');
    if (sub === tipo) { if (focarPrimeiro) foca(s, Math.max(0, itens(s).findIndex(x => x.classList.contains('sel')))); return; }
    sub = tipo; subBtn = btn;
    $('model-menu').querySelectorAll('[data-sub]').forEach(b => { b.classList.toggle('aberto', b === btn); b.setAttribute('aria-expanded', b === btn); });
    s.getAnimations().forEach(a => a.cancel());
    s.innerHTML = tipo === 'esforco' ? htmlEsforco() : htmlModelos();
    s.setAttribute('aria-label', tipo === 'esforco' ? 'Esforço' : 'Mais modelos');
    s.scrollTop = 0;
    s.classList.add('open'); posSub(btn);
    const dx = s.dataset.lado === 'esq' ? 10 : -10, k = mola();
    s.animate([{ opacity: 0, transform: `translate3d(${dx}px,0,0) scale(.97)` }, { opacity: 1, transform: 'none' }], { duration: k.ms, easing: k.css });
    cascata(s);
    const sel = s.querySelector('.mm-it.sel');
    if (sel && tipo === 'modelos' && sel.offsetTop + sel.offsetHeight > s.clientHeight) s.scrollTop = sel.offsetTop - s.clientHeight / 2;
    if (focarPrimeiro) foca(s, Math.max(0, itens(s).findIndex(x => x.classList.contains('sel'))));
  }
  function fecharSub(ja) {
    clearTimeout(tSub);
    if (!sub) return;
    sub = null;
    $('model-menu').querySelectorAll('[data-sub]').forEach(b => { b.classList.remove('aberto'); b.setAttribute('aria-expanded', 'false'); });
    const s = $('model-sub');
    if (ja) { s.classList.remove('open'); s.getAnimations().forEach(a => a.cancel()); return; }
    const dx = s.dataset.lado === 'esq' ? 6 : -6;
    s.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: `translate3d(${dx}px,0,0) scale(.98)` }],
      { duration: 130, easing: 'cubic-bezier(.4,0,1,1)', fill: 'forwards' }).finished
      .then(() => { if (!sub) { s.classList.remove('open'); s.getAnimations().forEach(a => a.cancel()); } }, () => {});
  }

  /* ---------- teclado ---------- */
  const itens = (box) => [...box.querySelectorAll('.mm-it')].filter(b => b.getAttribute('aria-disabled') !== 'true' || b.dataset.sub);
  function foca(box, i) { const l = itens(box); if (l.length) l[(i + l.length) % l.length].focus({ preventScroll: false }); }
  document.addEventListener('keydown', (e) => {
    if (!aberto) return;
    const s = $('model-sub'), m = $('model-menu');
    const noSub = sub && s.contains(document.activeElement);
    const box = noSub ? s : m, l = itens(box), i = l.indexOf(document.activeElement);
    if (e.key === 'Escape') { if (noSub) { fecharSub(); subBtn && subBtn.focus(); } else fechar(true); }
    else if (e.key === 'ArrowDown') foca(box, i + 1);
    else if (e.key === 'ArrowUp') foca(box, i < 0 ? -1 : i - 1);
    else if (e.key === 'Home') foca(box, 0);
    else if (e.key === 'End') foca(box, -1);
    else if ((e.key === 'ArrowLeft' && noSub && s.dataset.lado === 'dir') || (e.key === 'ArrowRight' && noSub && s.dataset.lado === 'esq')) { fecharSub(); subBtn && subBtn.focus(); }
    else if ((e.key === 'ArrowLeft' || e.key === 'ArrowRight') && !noSub && document.activeElement && document.activeElement.dataset.sub) abrirSub(document.activeElement.dataset.sub, document.activeElement, true);
    else if (e.key === 'Tab') { fechar(false); return; }
    else return;
    e.preventDefault(); e.stopImmediatePropagation();
  }, true);

  /* ---------- ações ---------- */
  function clique(e) {
    const b = e.target.closest('.mm-it'); if (!b) return;
    if (b.dataset.sub) { if (sub === b.dataset.sub) fecharSub(); else abrirSub(b.dataset.sub, b, e.detail === 0); return; }
    if (b.getAttribute('aria-disabled') === 'true') return;
    if (b.dataset.esf !== undefined) return setEsforco(b.dataset.esf);
    if (b.dataset.id) escolher(b.dataset.id);
  }
  $('model-menu').addEventListener('click', clique);
  $('model-sub').addEventListener('click', clique);
  // como no Claude: passar o mouse em "Esforço" ou "Mais modelos" já abre o menu do lado
  $('model-menu').addEventListener('pointerover', (e) => {
    if (e.pointerType !== 'mouse') return;
    const b = e.target.closest('.mm-it'); if (!b) return;
    clearTimeout(tSub);
    if (b.dataset.sub) tSub = setTimeout(() => abrirSub(b.dataset.sub, b), sub ? 60 : 110);
    else if (sub) tSub = setTimeout(() => fecharSub(), 280);
  });
  $('model-sub').addEventListener('pointerenter', () => clearTimeout(tSub));
  $('model-chip').addEventListener('click', (e) => { if (aberto) fechar(false); else abrir(e.detail === 0); });
  $('model-chip').addEventListener('keydown', (e) => { if (e.key === 'ArrowUp' || e.key === 'ArrowDown') { e.preventDefault(); abrir(true); } });

  function divisoria(html) {
    const chat = $('chat'), d = document.createElement('div');
    d.className = 'modelo-div'; d.innerHTML = '<span>' + html + '</span>';
    chat.appendChild(d); chat.scrollTop = chat.scrollHeight;
    d.animate([{ opacity: 0, transform: 'translate3d(0,6px,0)' }, { opacity: 1, transform: 'none' }], { duration: 380, easing: EASE });
  }
  async function escolher(id, quieto) {
    const m = lista.find(x => x.id === id);
    if (!m || m.ok === false) return;
    fechar(!quieto);
    if (id === escolha) return;
    escolha = id; chip(true);
    if (m.anon && !Anon.on) {
      anonAuto = true;
      await Anon.alternar(true, curto(m));
    } else if (!m.anon && anonAuto) {
      anonAuto = false;
      if (Anon.on) await Anon.alternar(false);
      // espera a conversa anônima sumir (e o aviso do anônimo aparecer) antes de mostrar o modelo novo
      if (!quieto) setTimeout(() => divisoria('modelo <b>' + esc(m.nome) + '</b>'), lite() ? 0 : 520);
    } else if (!quieto && !m.anon) {
      divisoria('modelo <b>' + esc(m.nome) + '</b>');
    }
    logLine('ok', 'modelo: ' + m.nome + (m.anon ? ' (modo anônimo ligado junto)' : '') + (m.id === 'auto' ? ' · a corrente de sempre' : ''));
  }
  function setEsforco(v) {
    esforco = v in ESF ? v : '';
    try { localStorage.setItem('athena_esforco', esforco); } catch (_) {}
    chip(true);
    const s = $('model-sub');
    s.querySelectorAll('[data-esf]').forEach(b => { const on = b.dataset.esf === esforco; b.classList.toggle('sel', on); b.setAttribute('aria-checked', on); });
    const vl = $('model-menu').querySelector('[data-sub="esforco"] .vl'); if (vl) vl.textContent = ESF[esforco];
    logLine('info', 'esforço do modelo: ' + ESF[esforco].toLowerCase());
    setTimeout(() => fechar(true), 140);
  }

  // o Senhor desligou o anônimo na mão com o DeepSeek/MeroMero escolhido → volta para o Automático
  window.addEventListener('athena:anon', (e) => {
    if (e.detail) return;
    if (atual().anon) {
      const nome = curto(atual());
      anonAuto = false; escolha = 'auto'; chip(true);
      divisoria(esc(nome) + ' precisa do anônimo · <b>Automático</b>');
    } else anonAuto = false;
  });

  // modo novo: a lista muda (DeepSeek e MeroMero só no Evil)
  async function modo(k) {
    if (k === modoAtual) return;
    modoAtual = k;
    const antes = atual();
    await carregar();
    if (!lista.find(m => m.id === escolha)) {
      escolha = 'auto'; chip(true);
      if (anonAuto) { anonAuto = false; if (Anon.on) await Anon.alternar(false); }
      divisoria(esc(curto(antes)) + ' é só do Evil · <b>Automático</b>');
      logLine('info', 'modelo: ' + antes.nome + ' é exclusivo do Evil, voltei para o Automático');
    }
    if (aberto) { fecharSub(true); $('model-menu').innerHTML = htmlPrincipal(); posMenu(); }
  }

  // o modelo escolhido falhou: a Athena não troca escondido, oferece voltar
  function falhou(bubble, id, texto) {
    const wrap = bubble && bubble.parentElement; if (!wrap || wrap.querySelector('.modelo-falha')) return;
    const box = document.createElement('div'); box.className = 'modelo-falha';
    box.innerHTML = '<button data-a="auto">Voltar para o Automático</button>' + (texto ? '<button class="sec" data-a="repetir">Repetir no Automático</button>' : '');
    box.addEventListener('click', (e) => {
      const b = e.target.closest('button'); if (!b) return;
      escolher('auto', true).then(() => { box.remove(); if (b.dataset.a === 'repetir') sendQuick(texto); });
    });
    wrap.appendChild(box);
    box.animate([{ opacity: 0, transform: 'translate3d(0,4px,0)' }, { opacity: 1, transform: 'none' }], { duration: 320, easing: EASE });
  }

  carregar();
  return {
    corpo: () => ({ modelo: escolha, esforco: atual().esforco ? esforco : '' }),
    id: () => escolha, modo, falhou, escolher, recarregar: carregar,
    _estado: () => ({ escolha, esforco, modo: modoAtual, anonAuto, aberto, sub, n: lista.length }),
  };
})();
