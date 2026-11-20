// Athena · Estúdio de fotos
// - o painel de edição (em cima da caixa de mensagem): a foto, os estilos, um detalhe opcional e EDITAR;
// - o cartão "antes e depois" ao lado da esfera: fila, passos, a revelação e a barra para comparar;
// - a tela cheia do comparador.
// A foto chega pelo clipe, arrastando, colando (Ctrl+V), pela Galeria ou de outra edição ("editar de novo").
// Tudo que se mexe usa só transform/opacity (compositor: acompanha o monitor até 144 Hz).
const Estudio = (() => {
  const $ = (id) => document.getElementById(id);
  const EASE = 'cubic-bezier(.16,1,.3,1)';
  const lite = () => document.body.classList.contains('lite');
  const S = (d, extra) => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"${extra || ''}>${d}</svg>`;
  const IC = {
    'Photo-to-Anime': S('<path d="M11 3.5l1.9 5.1 5.1 1.9-5.1 1.9L11 17.5l-1.9-5.1L4 10.5l5.1-1.9z"/><path d="M18.5 15l.7 1.8 1.8.7-1.8.7-.7 1.8-.7-1.8-1.8-.7 1.8-.7z"/>'),
    'Multiple-Angles': S('<path d="M12 3.5l7.5 4.2v8.6L12 20.5l-7.5-4.2V7.7z"/><path d="M12 12l7.5-4.3M12 12v8.5M12 12L4.5 7.7"/>'),
    'Light-Restoration': S('<circle cx="12" cy="12" r="3.8"/><path d="M12 2.5v2.2M12 19.3v2.2M4.6 4.6l1.6 1.6M17.8 17.8l1.6 1.6M2.5 12h2.2M19.3 12h2.2M4.6 19.4l1.6-1.6M17.8 6.2l1.6-1.6"/>'),
    'Relight': S('<path d="M9.2 18h5.6M10.2 21h3.6"/><path d="M12 3a6 6 0 0 0-3.7 10.7c.7.6 1 1.4 1 2.3h5.4c0-.9.3-1.7 1-2.3A6 6 0 0 0 12 3z"/>'),
    'Multi-Angle-Lighting': S('<circle cx="14.5" cy="12" r="5"/><path d="M2.8 7.2l3.6 1.9M2.5 12h4M2.8 16.8l3.6-1.9"/>'),
    'Edit-Skin': S('<circle cx="12" cy="12" r="8.6"/><path d="M8.6 14.4c1.9 1.8 4.9 1.8 6.8 0"/><path d="M9 9.6h.01M15 9.6h.01"/>'),
    'Next-Scene': S('<rect x="3" y="6" width="18" height="13.5" rx="2.2"/><path d="M3 10.3h18M7.2 6l2.1 4.3M12.2 6l2.1 4.3M17.2 6l2.1 4.3"/>'),
    'Flat-Log': S('<circle cx="12" cy="12" r="8.6"/><path d="M12 3.4a8.6 8.6 0 0 1 0 17.2z" fill="currentColor" fill-opacity=".35"/>'),
    'Upscale-Image': S('<circle cx="10.8" cy="10.8" r="6.8"/><path d="M20 20l-4.2-4.2M10.8 7.9v5.8M7.9 10.8h5.8"/>'),
    'Upscale2K': S('<path d="M3.5 8.5v-5h5M20.5 8.5v-5h-5M3.5 15.5v5h5M20.5 15.5v5h-5"/><text x="12" y="15.2" text-anchor="middle" font-size="8.4" font-weight="700" fill="currentColor" stroke="none" font-family="Rajdhani, sans-serif">2K</text>'),
    'Dotted-Illustration': S('<g fill="currentColor" stroke="none"><circle cx="6" cy="6" r="1.9"/><circle cx="12" cy="6" r="1.3"/><circle cx="18" cy="6" r=".8"/><circle cx="6" cy="12" r="1.3"/><circle cx="12" cy="12" r="1.9"/><circle cx="18" cy="12" r="1.3"/><circle cx="6" cy="18" r=".8"/><circle cx="12" cy="18" r="1.3"/><circle cx="18" cy="18" r="1.9"/></g>'),
    foto: S('<rect x="3" y="4.5" width="18" height="15" rx="2.5"/><circle cx="9" cy="10" r="1.8"/><path d="M21 16l-5.2-5.2L6 20"/>'),
    baixar: S('<path d="M12 4v11"/><path d="M7 10.5l5 5 5-5"/><path d="M5 20h14"/>'),
    refazer: S('<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13.5 6.5l4 4"/>'),
    estilos: S('<circle cx="12" cy="12" r="8.6"/><circle cx="8.6" cy="9.4" r="1.2" fill="currentColor"/><circle cx="12.6" cy="7.6" r="1.2" fill="currentColor"/><circle cx="15.8" cy="10.8" r="1.2" fill="currentColor"/><path d="M12 20.6c-1.5 0-2-1.4-1.2-2.4.9-1.1.2-2.6-1.3-2.6H8"/>'),
    cheia: S('<path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/>'),
    parar: S('<rect x="6.5" y="6.5" width="11" height="11" rx="2"/>'),
    tentar: S('<path d="M4.5 12a7.5 7.5 0 1 0 2.2-5.3"/><path d="M4.5 4.5v4h4"/>'),
    setas: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M9 7l-5 5 5 5M15 7l5 5-5 5"/></svg>',
    lapis: S('<path d="M4 20h4L19 9l-4-4L4 16z"/>'),
  };
  const icone = (id) => IC[id] || IC.foto;

  /* ================================================================ catálogo de estilos (por modo) */
  const cat = {};
  async function estilos(modo) {
    if (cat[modo]) return cat[modo];
    try { cat[modo] = (await (await fetch('/api/edicao/estilos?modo=' + encodeURIComponent(modo))).json()).estilos || []; }
    catch (_) { cat[modo] = []; }
    return cat[modo];
  }

  /* ================================================================ o painel */
  let painel = null, fonte = null, escolhido = null, aberto = false, ocupado = false, vez = 0;
  function montaPainel() {
    if (painel) return painel;
    painel = document.createElement('div'); painel.id = 'estudio';
    painel.innerHTML = `<div class="es-card">
      <div class="es-top">
        <div class="es-thumb"><img alt="" draggable="false"><i></i></div>
        <div class="es-tt"><b>EDITAR FOTO</b><span class="es-nome"></span></div>
        <button class="es-x" type="button" title="Fechar o editor (a foto continua anexada)">×</button>
      </div>
      <div class="es-chips" role="listbox" aria-label="Estilo da edição"></div>
      <div class="es-desc"><span></span></div>
      <div class="es-nota"></div>
      <div class="es-go">
        <input class="es-ped" maxlength="300" autocomplete="off" placeholder="Detalhe (opcional): luz de pôr do sol, olhar para a câmera…">
        <button class="es-btn" type="button" disabled><span class="es-btn-t">EDITAR</span><span class="es-spin"></span></button>
      </div>
      <div class="es-dica">Ou escreva o pedido na mensagem e envie: a IA escolhe o estilo.</div>
    </div>`;
    const comp = $('composer'); comp.insertBefore(painel, comp.firstChild);
    painel.querySelector('.es-x').onclick = () => fechar();
    painel.querySelector('.es-btn').onclick = () => editar();
    const ped = painel.querySelector('.es-ped');
    ped.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); e.stopPropagation(); editar(); } if (e.key === 'Escape') { e.preventDefault(); fechar(); } });
    return painel;
  }
  function descreve(e) {
    const d = painel.querySelector('.es-desc span');
    d.textContent = e ? e.desc : 'Escolha um estilo.';
    if (!lite()) d.animate([{ opacity: 0, transform: 'translate3d(0,4px,0)' }, { opacity: 1, transform: 'none' }], { duration: 260, easing: EASE });
  }
  async function chips(animar) {
    const minha = ++vez, lista = await estilos(currentMode);
    if (minha !== vez || !painel) return;
    const box = painel.querySelector('.es-chips'), livres = lista.filter(e => !e.bloqueado), presos = lista.length - livres.length;
    if (escolhido && !livres.some(e => e.id === escolhido)) escolhido = null;
    box.innerHTML = '';
    livres.forEach((e, i) => {
      const b = document.createElement('button'); b.type = 'button'; b.className = 'es-chip' + (e.id === escolhido ? ' sel' : '');
      b.dataset.id = e.id; b.setAttribute('role', 'option'); b.setAttribute('aria-selected', e.id === escolhido ? 'true' : 'false'); b.title = e.desc;
      b.innerHTML = icone(e.id) + '<span class="n"></span>'; b.querySelector('.n').textContent = e.nome;
      b.onclick = () => escolhe(e.id);
      box.appendChild(b);
      if (animar && !lite()) b.animate([{ opacity: 0, transform: 'translate3d(0,8px,0) scale(.94)' }, { opacity: 1, transform: 'none' }],
        { duration: 420, delay: 40 + i * 26, easing: EASE, fill: 'backwards' });
    });
    const nota = painel.querySelector('.es-nota');
    if (presos) {
      nota.innerHTML = '<span></span><button type="button">Ativar o Evil</button>';
      nota.querySelector('span').textContent = `No modo ${currentMode === 'medio' ? 'Médio' : 'Bom'}: nitidez e 2K. Os outros ${presos} estilos são do modo Evil.`;
      nota.querySelector('button').onclick = () => setMode('evil');
      nota.style.display = '';
    } else nota.style.display = 'none';
    descreve(lista.find(e => e.id === escolhido));
    pronto();
  }
  function escolhe(id) {
    escolhido = id;
    painel.querySelectorAll('.es-chip').forEach(b => { const s = b.dataset.id === id; b.classList.toggle('sel', s); b.setAttribute('aria-selected', s ? 'true' : 'false'); });
    const b = painel.querySelector(`.es-chip[data-id="${CSS.escape(id)}"]`);
    if (b && !lite()) b.querySelector('svg').animate([{ transform: 'scale(1)' }, { transform: 'scale(1.32) rotate(-10deg)', offset: .4 }, { transform: 'scale(1)' }], { duration: 460, easing: 'cubic-bezier(.3,1.5,.5,1)' });
    descreve((cat[currentMode] || []).find(e => e.id === id));
    pronto();
    painel.querySelector('.es-ped').focus({ preventScroll: true });
  }
  function pronto() { if (painel) painel.querySelector('.es-btn').disabled = !(fonte && escolhido) || ocupado; }

  // fonte = { tipo: 'anexo' | 'edicao' | 'galeria', id, url, nome, original? }
  function abrir(f, opcoes) {
    opcoes = opcoes || {};
    montaPainel();
    const novo = !aberto;
    fonte = f; if (opcoes.estilo) escolhido = opcoes.estilo;
    const th = painel.querySelector('.es-thumb img'); th.src = f.url || '';
    painel.querySelector('.es-nome').textContent = f.nome || 'foto';
    painel.querySelector('.es-ped').value = opcoes.pedido || '';
    painel.classList.add('open'); aberto = true;
    chips(novo);
    if (novo && !lite()) {
      const c = painel.querySelector('.es-card');
      c.animate([{ opacity: 0, transform: 'translate3d(0,14px,0) scale(.97)' }, { opacity: 1, transform: 'none' }], { duration: 480, easing: (typeof SPRING_IN !== 'undefined' && SPRING_IN) ? SPRING_IN.css : EASE });
      painel.querySelector('.es-thumb').animate([{ opacity: 0, transform: 'scale(.6) rotate(-6deg)' }, { opacity: 1, transform: 'none' }], { duration: 520, delay: 60, easing: 'cubic-bezier(.3,1.4,.5,1)', fill: 'backwards' });
    } else if (!lite()) {
      painel.querySelector('.es-thumb img').animate([{ opacity: 0, transform: 'scale(1.15)' }, { opacity: 1, transform: 'none' }], { duration: 380, easing: EASE });
    }
    const chat = $('chat'); chat.scrollTop = chat.scrollHeight;
    try { Hab.ev('recurso', { nome: 'editar foto' }); } catch (_) {}
  }
  function fechar(quieto) {
    if (!painel || !aberto) return;
    aberto = false; fonte = null;
    if (quieto || lite()) { painel.classList.remove('open'); return; }
    const c = painel.querySelector('.es-card');
    const a = c.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'translate3d(0,10px,0) scale(.98)' }], { duration: 200, easing: 'cubic-bezier(.4,0,1,1)' });
    const fim = () => { if (!aberto) painel.classList.remove('open'); };
    a.finished.then(fim, fim);
  }

  /* anexos: foto pronta abre o painel; foto removida fecha */
  function anexou(p) {
    if (!p || p.kind !== 'image') return;
    abrir({ tipo: 'anexo', id: p.id, url: p.url, nome: p.name });
  }
  function removido(p) {
    if (!fonte || fonte.tipo !== 'anexo' || fonte.id !== p.id) return;
    const outra = pending.find(q => q.kind === 'image' && q.id && q !== p);
    if (outra) anexou(outra); else fechar();
  }

  async function editar() {
    if (!fonte || !escolhido || ocupado) return;
    const est = (cat[currentMode] || []).find(e => e.id === escolhido) || { nome: escolhido };
    const pedido = painel.querySelector('.es-ped').value.trim();
    const corpo = { estilo: escolhido, pedido, modo: currentMode, anonimo: document.body.classList.contains('anon') };
    corpo[fonte.tipo] = fonte.id; if (fonte.original) corpo.original = true;
    ocupado = true; const btn = painel.querySelector('.es-btn'); btn.classList.add('busy'); pronto();
    try {
      const r = await fetch('/api/edicao', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(corpo) });
      const d = await r.json();
      if (!r.ok) throw Object.assign(new Error(d.error || ('erro ' + r.status)), { bloqueado: d.bloqueado });
      const f = fonte, item = d.generated[0];
      if (f.tipo === 'anexo') { pending = pending.filter(q => q.id !== f.id); renderChips(); }
      // a conversa registra o pedido (com a miniatura) e a resposta dela
      const ub = addBubble('user', 'Editar foto · ' + est.nome + (pedido ? ' — ' + pedido : ''));
      if (f.url) { const im = document.createElement('img'); im.className = 'es-bub-foto'; im.alt = ''; im.src = f.url; ub.appendChild(im); }
      const bb = addBubble('bot', d.reply);
      (d.events || []).forEach(ev => logLine(ev.type, ev.msg));
      fechar(true);
      try { Voz.resposta(d.reply, {}); } catch (_) {}
      cartao(item, { bubble: bb, antes: f.url });
    } catch (e) {
      const ds = painel && painel.querySelector('.es-desc span');
      if (ds) { ds.textContent = e.message; ds.classList.add('erro'); setTimeout(() => ds.classList.remove('erro'), 3500);
        if (!lite()) ds.animate([{ transform: 'translateX(0)' }, { transform: 'translateX(-5px)' }, { transform: 'translateX(5px)' }, { transform: 'translateX(-2px)' }, { transform: 'none' }], { duration: 320 }); }
      logLine('err', 'edição de foto: ' + e.message);
    } finally { ocupado = false; if (btn) btn.classList.remove('busy'); pronto(); }
  }

  /* ================================================================ o comparador (cartão e tela cheia) */
  // view: elemento já com o tamanho certo. Devolve o controle { pos(f), revela(), pronto, destroi() }
  function comparador(view, antes, depois) {
    view.classList.add('ed-view');
    view.innerHTML = `<img class="ed-a" alt="" draggable="false"><div class="ed-clip"><img class="ed-b" alt="" draggable="false"></div>
      <div class="ed-dim"></div><div class="ed-grid"></div><div class="ed-scan"></div>
      <div class="ed-handle"><i class="ed-knob">${IC.setas}</i></div><span class="ed-lab a">ANTES</span><span class="ed-lab b">DEPOIS</span>
      <div class="ed-msg"><span class="gen-spin"></span><b></b><small></small></div>`;
    const A = view.querySelector('.ed-a'), clip = view.querySelector('.ed-clip'), B = view.querySelector('.ed-b'), H = view.querySelector('.ed-handle');
    if (antes) A.src = antes;
    let W = 0, f = 1, ok = false, raf = 0, alvo = null, scanA = null, gridA = null;
    const medir = () => { W = view.clientWidth; B.style.width = W + 'px'; };
    const aplica = () => {
      raf = 0; if (alvo != null) { f = alvo; alvo = null; }
      const x = Math.round(f * W * 100) / 100;
      clip.style.transform = `translate3d(${x}px,0,0)`; B.style.transform = `translate3d(${-x}px,0,0)`; H.style.transform = `translate3d(${x}px,0,0)`;
    };
    const pos = (v) => { alvo = Math.max(0, Math.min(1, v)); if (!raf) raf = requestAnimationFrame(aplica); };
    medir(); f = 1; aplica();
    // varredura enquanto edita (só transform)
    function varre(on) {
      if (scanA) { scanA.cancel(); scanA = null; } if (gridA) { gridA.cancel(); gridA = null; }
      view.classList.toggle('rodando', on);
      if (!on || lite()) return;
      const h = view.clientHeight;
      scanA = view.querySelector('.ed-scan').animate([{ transform: `translate3d(0,${-h * 0.45}px,0)` }, { transform: `translate3d(0,${h * 1.05}px,0)` }],
        { duration: 2100, iterations: Infinity, easing: 'cubic-bezier(.45,0,.55,1)' });
      gridA = view.querySelector('.ed-grid').animate([{ opacity: .18 }, { opacity: .5 }, { opacity: .18 }], { duration: 2400, iterations: Infinity, easing: 'ease-in-out' });
    }
    // arrastar para comparar
    let arr = false;
    const deX = (e) => { const r = view.getBoundingClientRect(); return (e.clientX - r.left) / r.width; };
    view.addEventListener('pointerdown', (e) => { if (!ok || e.button !== 0) return; arr = true; view.setPointerCapture(e.pointerId); view.classList.add('arrastando'); medir(); pos(deX(e)); e.preventDefault(); });
    view.addEventListener('pointermove', (e) => { if (arr) pos(deX(e)); });
    const solta = () => { arr = false; view.classList.remove('arrastando'); };
    view.addEventListener('pointerup', solta); view.addEventListener('pointercancel', solta);
    view.addEventListener('keydown', (e) => {
      if (!ok) return;
      if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') { e.preventDefault(); e.stopPropagation(); pos((alvo ?? f) + (e.key === 'ArrowLeft' ? -0.05 : 0.05)); }
      else if (e.key === 'Home') { e.preventDefault(); pos(0); } else if (e.key === 'End') { e.preventDefault(); pos(1); }
    });
    const ro = new ResizeObserver(() => { medir(); aplica(); });
    ro.observe(view);
    // a revelação: o "depois" passa por cima da foto inteira e volta até o meio
    async function revela(url, f0) {
      B.src = url;
      try { await B.decode(); } catch (_) {}
      medir(); varre(false); ok = true; view.classList.add('pronto'); view.tabIndex = 0;
      if (f0 != null) { f = f0; aplica(); return; }     // sem revelação (tela cheia abre onde o cartão estava)
      if (lite()) { f = 0.5; aplica(); return; }
      const keys = (fn) => [{ transform: fn(W), offset: 0, easing: 'cubic-bezier(.65,0,.35,1)' }, { transform: fn(0), offset: .52, easing: 'cubic-bezier(.16,1,.3,1)' }, { transform: fn(W * 0.5), offset: 1 }];
      const o = { duration: 1650, fill: 'forwards' };
      const as = [clip.animate(keys(x => `translate3d(${x}px,0,0)`), o), B.animate(keys(x => `translate3d(${-x}px,0,0)`), o), H.animate(keys(x => `translate3d(${x}px,0,0)`), o)];
      view.querySelectorAll('.ed-lab').forEach((l, i) => l.animate([{ opacity: 0, transform: 'translate3d(0,-4px,0)' }, { opacity: 1, transform: 'none' }], { duration: 400, delay: 1300 + i * 80, easing: EASE, fill: 'backwards' }));
      const fim = () => { f = 0.5; aplica(); as.forEach(a => { try { a.cancel(); } catch (_) {} }); };
      Promise.all(as.map(a => a.finished)).then(fim, fim);
    }
    function msg(titulo, sub) { view.querySelector('.ed-msg b').textContent = titulo || ''; view.querySelector('.ed-msg small').textContent = sub || ''; }
    return { pos, revela, varre, msg, get pronto() { return ok; }, get f() { return f; }, destroi: () => { ro.disconnect(); varre(false); } };
  }

  /* ================================================================ o cartão ao lado da esfera */
  let num = 0;
  const VIEW_W = 300, VIEW_HMAX = 360;
  const FINAIS = ['pronta', 'falhou', 'cancelada'];
  function medidas(w, h) {
    let vw = VIEW_W, vh = Math.round(VIEW_W * (h || 1) / (w || 1));
    if (vh > VIEW_HMAX) { vh = VIEW_HMAX; vw = Math.max(200, Math.round(VIEW_HMAX * (w || 1) / (h || 1))); }
    if (vh < 170) vh = 170;
    return { vw, vh };
  }
  function progresso(e) {
    if (e.fase === 'preparando') return 0.06;
    if (e.fase === 'fila') return 0.1 + (e.tamanho && e.pos ? 0.22 * (1 - (e.pos - 1) / Math.max(1, e.tamanho)) : 0.06);
    if (e.fase === 'editando') return 0.36 + (e.total ? 0.56 * (e.passo || 0) / e.total : 0.12);
    return 1;
  }
  function texto(e) {
    if (e.fase === 'preparando') return ['PREPARANDO', 'escrevendo a instrução'];
    if (e.fase === 'fila') return ['NA FILA', (e.pos ? e.pos + 'º' + (e.tamanho ? ' de ' + e.tamanho : '') : 'entrando') + (e.eta ? ' · ~' + Math.max(1, Math.round(e.eta)) + ' s' : '')];
    if (e.fase === 'editando') return ['EDITANDO', e.total ? 'passo ' + (e.passo || 0) + ' de ' + e.total : 'a GPU está trabalhando'];
    return ['', ''];
  }
  const cartoes = new Map();   // job → cartão aberto

  function cartao(item, o) {
    o = o || {};
    if (cartoes.has(item.job) && cartoes.get(item.job).isConnected) { const c = cartoes.get(item.job); c.animate && c.animate([{ transform: 'scale(1)' }, { transform: 'scale(1.03)' }, { transform: 'scale(1)' }], { duration: 360, easing: EASE }); return c; }
    const { vw, vh } = medidas(item.width, item.height);
    const label = o.label || 'EDIT_' + String(++num).padStart(2, '0');
    const card = document.createElement('div');
    card.className = 'img-pop gen ed-pop'; card.style.width = (vw + 14) + 'px';
    card.innerHTML = `<div class="pop-head"><span class="pop-id"></span><span class="ed-hd"><span class="pop-lock ed-st">● PREPARANDO</span><button class="pop-close" title="Fechar">×</button></span></div>
      <div class="pop-view"></div><div class="ed-bar"><i></i></div><div class="ed-acts"></div>
      <div class="pop-foot"><span class="pop-src">HUGGING FACE // QWEN EDIT</span><span class="ed-t">0 s</span></div>`;
    card.querySelector('.pop-id').textContent = '▸ ' + label + ' · ' + String(item.estilo_nome || item.style || '').toUpperCase();
    const view = card.querySelector('.pop-view'); view.style.cssText = `width:${vw}px;height:${vh}px`;
    const cmp = comparador(view, o.antes || item.original, null);
    card._img = item; card._label = label; card._job = item.job; card._cmp = cmp;
    card._onClick = () => { if (cmp.pronto) cheia(card); };
    card.querySelector('.pop-close').onclick = (e) => { e.stopPropagation(); removePopup(card); };
    // posição: ao lado da esfera (ou no lugar do cartão que ele substitui)
    const ch = vh + 120, cw = vw + 14;
    let spot;
    if (o.lugar) spot = o.lugar;
    else {
      // ao lado da esfera (esquerda; a segunda vai para a direita), sem cobrir a esfera
      const lado = [...cartoes.values()].filter(c => c.isConnected).length % 2;
      const slot = { angle: lado ? 0.12 : Math.PI - 0.12, rf: 0.5 };
      card._slot = slot; spot = slotRect(slot, cw, ch);
    }
    card.style.left = spot.x + 'px'; card.style.top = spot.y + 'px';
    popupLayer.appendChild(card);
    makeDraggable(card);
    const line = document.createElementNS(SVGNS, 'line'), dot = document.createElementNS(SVGNS, 'circle'); dot.setAttribute('r', 2.5);
    linkSvg.append(line, dot); card._line = line; card._dot = dot;
    saveFrac(card); updateLink(card);
    requestAnimationFrame(() => card.classList.add('show'));
    cartoes.set(item.job, card);
    // botão na resposta do chat para voltar a ver
    if (o.bubble) {
      const b = document.createElement('button'); b.className = 'open-chip ed-ver'; b.type = 'button';
      b.innerHTML = icone(item.style) + '<span></span>'; b.querySelector('span').textContent = 'VER EDIÇÃO · ' + String(item.estilo_nome || item.style).toUpperCase();
      b.onclick = () => cartao(item, { antes: o.antes, label });
      o.bubble.appendChild(b); card._chip = b;
    }
    acompanha(card, item, o);
    return card;
  }

  function acoes(card, lista) {
    const box = card.querySelector('.ed-acts'); box.innerHTML = '';
    lista.forEach(([ic, txt, fn, cls], i) => {
      const b = document.createElement('button'); b.type = 'button'; b.className = 'ed-act' + (cls ? ' ' + cls : '');
      b.innerHTML = IC[ic] + '<span></span>'; b.querySelector('span').textContent = txt;
      b.onclick = (e) => { e.stopPropagation(); fn(b); };
      box.appendChild(b);
      if (!lite()) b.animate([{ opacity: 0, transform: 'translate3d(0,6px,0)' }, { opacity: 1, transform: 'none' }], { duration: 380, delay: i * 45, easing: EASE, fill: 'backwards' });
    });
  }

  async function acompanha(card, item, o) {
    const cmp = card._cmp, st = card.querySelector('.ed-st'), bar = card.querySelector('.ed-bar i'), tt = card.querySelector('.ed-t');
    const t0 = performance.now();
    let e = { fase: 'preparando' }, desde = 0;
    cmp.varre(true);
    const relogio = setInterval(() => { if (!card.isConnected) return clearInterval(relogio); tt.textContent = Math.round(((e.decorrido != null && FINAIS.includes(e.fase)) ? e.decorrido * 1000 : performance.now() - t0) / 1000) + ' s'; }, 250);
    acoes(card, [['parar', 'Cancelar', async (b) => { b.disabled = true; try { await fetch(`/api/edicao/${item.job}/cancelar`, { method: 'POST' }); } catch (_) {} }, 'sec']]);
    while (card.isConnected) {
      try {
        const r = await fetch('/api/edicao/' + item.job);
        e = await r.json();
      } catch (_) { e = { ...e }; }
      if (FINAIS.includes(e.fase)) break;
      const [a, b] = texto(e);
      cmp.msg(a, b);
      st.textContent = '● ' + a + (e.fase === 'fila' && e.pos ? ' ' + e.pos + 'º' : e.fase === 'editando' && e.total ? ' ' + (e.passo || 0) + '/' + e.total : '');
      bar.style.transform = `scaleX(${progresso(e).toFixed(3)})`;
      if (e.fase !== desde) { desde = e.fase; if (e.fase === 'editando') logLine('info', card._label + ': a GPU começou a editar'); }
      await new Promise(r => setTimeout(r, 550));
    }
    clearInterval(relogio);
    if (!card.isConnected) return;
    tt.textContent = (e.decorrido != null ? String(Math.round(e.decorrido)) : Math.round((performance.now() - t0) / 1000)) + ' s';
    if (e.fase === 'pronta') {
      bar.style.transform = 'scaleX(1)';
      st.textContent = '● PRONTA'; card.classList.remove('loading'); card.classList.add('feita');
      let url = null;
      try { const r = await fetch(item.src); if (!r.ok) throw new Error('HTTP ' + r.status); url = URL.createObjectURL(await r.blob()); }
      catch (err) { return falhou(card, item, o, { erro: 'não consegui baixar o resultado (' + err.message + ')' }); }
      card._url = url; item.blob = url; item.width = e.rw || item.width; item.height = e.rh || item.height;
      cmp.msg('', ''); await cmp.revela(url);
      card.querySelector('.pop-src').textContent = 'QWEN EDIT';
      card.querySelector('.ed-t').textContent = `${e.w}×${e.h} → ${e.rw}×${e.rh} · ${Math.round(e.decorrido)} s`;
      acoes(card, [
        ['baixar', 'Baixar', () => baixar(item.job)],
        ['refazer', 'Editar de novo', () => abrir({ tipo: 'edicao', id: item.job, url, nome: 'resultado de ' + (item.estilo_nome || item.style) })],
        ['estilos', 'Outro estilo', () => abrir({ tipo: 'edicao', id: item.job, original: true, url: o.antes || item.original, nome: 'foto original' })],
        ['cheia', 'Tela cheia', () => cheia(card)],
      ]);
      if (card._chip) { card._chip.classList.add('ok'); card._chip.querySelector('span').textContent = 'PRONTA · ' + String(item.estilo_nome || item.style).toUpperCase(); }
      logLine('ok', `${card._label} editada em ${Math.round(e.decorrido)} s (${e.estilo_nome}) · ${e.w}×${e.h} → ${e.rw}×${e.rh}` + (e.galeria ? ' · salva na galeria' : ''));
      try { if (typeof Galeria !== 'undefined' && e.galeria) Galeria.carregar && Galeria.carregar(); } catch (_) {}
    } else falhou(card, item, o, e);
  }

  function falhou(card, item, o, e) {
    const cmp = card._cmp, cancel = e.fase === 'cancelada';
    cmp.varre(false); card.classList.add('failed');
    card.querySelector('.ed-st').textContent = cancel ? '● CANCELADA' : '● FALHA';
    card.querySelector('.ed-bar i').style.transform = 'scaleX(0)';
    card.querySelector('.pop-view').classList.add('erro');
    const cota = /cota/i.test(e.erro || '');
    cmp.msg(cancel ? 'CANCELADA' : cota ? 'COTA DE GPU ESGOTADA' : 'NÃO DEU CERTO', cancel ? 'a edição foi interrompida' : (e.erro || 'sem detalhes'));
    if (!cancel) logLine('err', card._label + ': ' + (e.erro || 'falhou'));
    if (/dormindo|sem conex|fora do ar/i.test(e.erro || '')) logLine('info', 'o editor pode estar acordando: tente de novo em 1 minuto');
    acoes(card, [
      ['tentar', 'Tentar de novo', (b) => refaz(card, item, o, b)],
      ['estilos', 'Outro estilo', () => abrir({ tipo: 'edicao', id: item.job, original: true, url: o.antes || item.original, nome: 'foto original' })],
    ]);
    if (card._chip) { card._chip.classList.add('falhou'); card._chip.querySelector('span').textContent = (cancel ? 'CANCELADA · ' : 'NÃO DEU · ') + String(item.estilo_nome || item.style).toUpperCase(); }
  }

  async function refaz(card, item, o, btn) {
    btn.disabled = true;
    try {
      const r = await fetch('/api/edicao', { method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ edicao: item.job, original: true, estilo: item.style, pedido: item.pedido || '', modo: currentMode, anonimo: document.body.classList.contains('anon') }) });
      const d = await r.json();
      if (!r.ok) throw new Error(d.error || ('erro ' + r.status));
      const lugar = { x: card.offsetLeft, y: card.offsetTop };
      card.remove(); if (card._line) { card._line.remove(); card._dot.remove(); }
      if (card._chip) card._chip.remove();
      cartao(d.generated[0], { lugar, antes: o.antes, bubble: o.bubble });
      logLine('info', 'edição: tentando de novo (' + d.generated[0].estilo_nome + ')');
    } catch (e) { btn.disabled = false; logLine('err', 'edição: ' + e.message); }
  }

  function baixar(job) {
    const a = document.createElement('a'); a.href = `/api/edicao/${job}/imagem?dl=1`; a.download = ''; document.body.appendChild(a); a.click(); a.remove();
  }

  /* ================================================================ tela cheia */
  let full = null, fullCmp = null;
  function cheia(card) {
    if (!card._url) return;
    const it = card._img;
    if (!full) {
      full = document.createElement('div'); full.id = 'ed-full';
      full.innerHTML = `<div class="ef-bg"></div><div class="ef-box"><div class="ef-top"><span class="ef-ic"></span><b class="ef-nome"></b><span class="ef-tam"></span><span class="ef-sp"></span>
        <button class="ef-b" data-a="baixar">${IC.baixar}<span>Baixar</span></button><button class="ef-b" data-a="refazer">${IC.refazer}<span>Editar de novo</span></button>
        <button class="ef-x" data-a="fechar" title="Fechar (Esc)">×</button></div><div class="ef-stage"><div class="ef-view"></div></div>
        <div class="ef-dica">Arraste para comparar · ← → · Esc fecha</div></div>`;
      document.body.appendChild(full);
      full.querySelector('.ef-bg').onclick = () => fechaCheia();
      document.addEventListener('keydown', (e) => { if (full.classList.contains('open') && e.key === 'Escape') { e.preventDefault(); e.stopImmediatePropagation(); fechaCheia(); } }, true);
    }
    full._card = card;
    full.querySelector('.ef-ic').innerHTML = icone(it.style);
    full.querySelector('.ef-nome').textContent = it.estilo_nome || it.style;
    full.querySelector('.ef-tam').textContent = card.querySelector('.ed-t').textContent;
    full.querySelectorAll('.ef-top button').forEach(b => b.onclick = () => {
      const a = b.dataset.a;
      if (a === 'fechar') return fechaCheia();
      if (a === 'baixar') return baixar(it.job);
      if (a === 'refazer') { fechaCheia(); abrir({ tipo: 'edicao', id: it.job, url: card._url, nome: 'resultado de ' + (it.estilo_nome || it.style) }); }
    });
    // o maior tamanho que cabe na tela sem cortar
    const W0 = innerWidth - 80, H0 = innerHeight - 170, w = it.width || 1024, h = it.height || 1024, s = Math.min(W0 / w, H0 / h, 2);
    const v = full.querySelector('.ef-view'); v.style.cssText = `width:${Math.round(w * s)}px;height:${Math.round(h * s)}px`;
    full.classList.add('open');
    if (fullCmp) fullCmp.destroi();
    fullCmp = comparador(v, card.querySelector('.ed-a').src, null);
    fullCmp.msg('', '');
    const f0 = card._cmp.f;
    fullCmp.revela(card._url, f0).then(() => v.focus({ preventScroll: true }));
    if (!lite()) {
      full.querySelector('.ef-bg').animate([{ opacity: 0 }, { opacity: 1 }], { duration: 260, easing: 'ease-out' });
      full.querySelector('.ef-box').animate([{ opacity: 0, transform: 'translate3d(0,18px,0) scale(.95)' }, { opacity: 1, transform: 'none' }], { duration: 520, easing: (typeof SPRING_IN !== 'undefined' && SPRING_IN) ? SPRING_IN.css : EASE });
    }
  }
  function fechaCheia() {
    if (!full || !full.classList.contains('open')) return;
    const card = full._card; if (card && card._cmp && fullCmp) card._cmp.pos(fullCmp.f);
    if (lite()) { full.classList.remove('open'); return; }
    const a = full.querySelector('.ef-box').animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'translate3d(0,10px,0) scale(.97)' }], { duration: 200, easing: 'cubic-bezier(.4,0,1,1)', fill: 'forwards' });
    full.querySelector('.ef-bg').animate([{ opacity: 1 }, { opacity: 0 }], { duration: 220, fill: 'forwards' });
    const fim = () => { full.classList.remove('open'); full.getAnimations({ subtree: true }).forEach(x => x.cancel()); };
    a.finished.then(fim, fim);
  }

  /* ================================================================ colar (Ctrl+V) uma imagem */
  document.addEventListener('paste', (e) => {
    const alvo = e.target;
    if (alvo && alvo.closest && alvo.closest('#settings, .voz-modal, textarea') ) return;
    const fs = [...(e.clipboardData && e.clipboardData.files || [])].filter(f => /^image\//.test(f.type));
    if (!fs.length) return;
    e.preventDefault();
    const h = new Date(), n = String(h.getHours()).padStart(2, '0') + String(h.getMinutes()).padStart(2, '0') + String(h.getSeconds()).padStart(2, '0');
    handleFiles(fs.map((f, i) => new File([f], `colada-${n}${fs.length > 1 ? '-' + (i + 1) : ''}.${(f.type.split('/')[1] || 'png').replace('jpeg', 'jpg')}`, { type: f.type })));
    logLine('info', 'imagem colada da área de transferência');
  });

  function modo() { if (aberto) chips(true); }
  return { abrir, fechar, anexou, removido, cartao, modo, cheia, get aberto() { return aberto; }, _fonte: () => fonte };
})();

// Configurações → Imagens: qual gerador vai primeiro (os outros ficam de reserva)
const Imagens = (() => {
  let ops = [];
  function pinta(d) {
    ops = d.opcoes || [];
    const sel = document.getElementById('img-gerador'); if (!sel) return;
    sel.innerHTML = ''; ops.forEach(o => { const op = document.createElement('option'); op.value = o.id; op.textContent = o.nome; sel.appendChild(op); });
    sel.value = d.gerador;
    const o = ops.find(x => x.id === d.gerador); document.getElementById('img-gerador-sub').textContent = o ? o.desc : '';
  }
  async function carregar() { try { pinta(await (await fetch('/api/imagens/config')).json()); } catch (_) {} }
  async function ajustar(g) {
    try {
      const d = await (await fetch('/api/imagens/config', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ gerador: g }) })).json();
      pinta(d); logLine('info', 'imagens: gerador preferido → ' + ((ops.find(x => x.id === d.gerador) || {}).nome || d.gerador));
    } catch (e) { logLine('err', 'imagens: ' + e.message); }
  }
  carregar();
  return { carregar, ajustar };
})();
