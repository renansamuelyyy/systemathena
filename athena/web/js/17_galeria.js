// Athena · Galeria de imagens: grade por dia, filtros, busca, visualizador com zoom, setas e detalhes.
// Tudo que se mexe usa só transform/opacity (WAAPI): roda no compositor, a 144 Hz, sem redesenhar a página.
const Galeria = (() => {
  const $ = (id) => document.getElementById(id);
  const IC = {
    gerada: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 2.5l1.9 5.6 5.6 1.9-5.6 1.9L12 17.5l-1.9-5.6L4.5 10l5.6-1.9zM19 15l.9 2.6 2.6.9-2.6.9L19 22l-.9-2.6-2.6-.9 2.6-.9z"/></svg>',
    editada: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M14.5 4.5l5 5L9 20H4v-5z"/><path d="M12.5 6.5l5 5"/></svg>',
    star: '<svg viewBox="0 0 24 24"><path d="M12 3.3l2.55 5.35 5.85.75-4.3 4.05 1.08 5.8L12 16.4l-5.18 2.85 1.08-5.8L3.6 9.4l5.85-.75z"/></svg>',
    usar: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13.5 6.5l4 4"/></svg>',
    baixar: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 4v11"/><path d="M7 10.5l5 5 5-5"/><path d="M5 20h14"/></svg>',
    apagar: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4.5 7h15"/><path d="M9.5 7V5a1.5 1.5 0 0 1 1.5-1.5h2A1.5 1.5 0 0 1 14.5 5v2"/><path d="M6.5 7l.9 12a2 2 0 0 0 2 1.9h5.2a2 2 0 0 0 2-1.9l.9-12"/></svg>',
    check: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>',
    lupa: '<svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"><circle cx="14.5" cy="14.5" r="8"/><path d="M20.5 20.5l6 6"/><path d="M11.5 14.5h6"/></svg>',
    quadro: '<svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><rect x="4.5" y="6.5" width="23" height="19" rx="3.5"/><path d="M4.8 21.5l6.4-6.2a2 2 0 0 1 2.8 0l5.6 5.5"/><path d="M17.5 19l2.6-2.5a2 2 0 0 1 2.8 0l4.4 4.2"/><circle class="nd" cx="21.5" cy="11.8" r="1.9" fill="currentColor" stroke="none"/></svg>',
  };
  const EASE = 'cubic-bezier(.16,1,.3,1)';
  const lite = () => document.body.classList.contains('lite');
  const mola = () => (!lite() && typeof SPRING_IN !== 'undefined' && SPRING_IN) ? SPRING_IN : { ms: 520, css: EASE };
  const mini = (id) => '/api/gallery/' + id + '?m=480';
  const full = (id) => '/api/gallery/' + id;
  const norm = (s) => (s || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();

  let items = [], filtro = 'all', lista = [], visto = 0, grande = false, aberta = false;
  const tiles = new Map(), secoes = new Map();
  try { visto = +localStorage.getItem('athena_gal_seen') || 0; grande = localStorage.getItem('athena_gal_grande') === '1'; } catch (_) {}

  /* ---------- datas ---------- */
  const MESES = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
  const SEMANA = ['domingo', 'segunda-feira', 'terça-feira', 'quarta-feira', 'quinta-feira', 'sexta-feira', 'sábado'];
  const meiaNoite = (d) => new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
  function dia(t) {   // chave e nome do dia (para agrupar)
    const d = new Date(t * 1000), hoje = meiaNoite(new Date()), m = meiaNoite(d), dias = Math.round((hoje - m) / 864e5);
    let nome;
    if (dias <= 0) nome = 'Hoje';
    else if (dias === 1) nome = 'Ontem';
    else if (dias < 7) nome = SEMANA[d.getDay()];
    else nome = d.getDate() + ' de ' + MESES[d.getMonth()] + (d.getFullYear() !== new Date().getFullYear() ? ' de ' + d.getFullYear() : '');
    return { k: String(m), nome };
  }
  const hora = (t) => new Date(t * 1000).toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
  function quando(t) {
    const n = dia(t).nome;
    return (/^\d/.test(n) ? n : n.toLowerCase()) + ' às ' + hora(t);
  }
  const peso = (b) => !b ? '—' : b < 1048576 ? Math.round(b / 1024) + ' KB' : (b / 1048576).toFixed(1).replace('.', ',') + ' MB';
  const MODELOS = { flux: 'FLUX', qwen: 'Qwen', pollinations: 'Pollinations', hf: 'Hugging Face', sdxl: 'SDXL', gemini: 'Gemini' };
  const modelo = (s) => !s ? '—' : (MODELOS[s.toLowerCase()] || s.charAt(0).toUpperCase() + s.slice(1));

  /* ---------- dados ---------- */
  async function carregar() {
    try { items = (await (await fetch('/api/gallery')).json()).items || []; } catch (_) { items = items || []; }
    const novo = items.length ? items[0].t : 0;
    $('gallery-btn').classList.toggle('new', novo > visto && !aberta);
    return items;
  }

  /* ---------- miniaturas da grade ---------- */
  function tile(it) {
    let el = tiles.get(it.id);
    if (!el) {
      el = document.createElement('div'); el.className = 'gal-item'; el.tabIndex = 0; el.dataset.id = it.id;
      el.innerHTML = `<div class="gi-img"><img loading="lazy" decoding="async" alt="" draggable="false"></div><span class="gal-tag"></span>
        <button class="gi-star" data-a="fav">${IC.star}</button>
        <div class="gal-info"><p></p><div class="gi-row"><time></time>
          <button class="gi-btn" data-a="usar" title="Gerar outra com esta descrição">${IC.usar}</button>
          <button class="gi-btn" data-a="baixar" title="Baixar">${IC.baixar}</button>
          <button class="gi-btn del" data-a="apagar" title="Apagar">${IC.apagar}</button></div></div>
        <div class="gi-ring"></div>
        <div class="gi-conf"><span class="ic">${IC.apagar}</span><p>Apagar esta imagem?</p><div><button data-a="nao">Cancelar</button><button class="sim" data-a="sim">Apagar</button></div></div>`;
      const img = el.querySelector('img'), box = el.querySelector('.gi-img');
      img.onload = () => box.classList.add('ok');
      img.onerror = () => { if (!img.dataset.tentou) { img.dataset.tentou = '1'; img.src = full(it.id); } else box.classList.add('ok'); };
      img.src = mini(it.id);
      tiles.set(it.id, el);
    }
    const ed = it.kind === 'editada', tag = el.querySelector('.gal-tag');
    tag.className = 'gal-tag' + (ed ? ' ed' : ''); tag.innerHTML = (ed ? IC.editada : IC.gerada) + (ed ? 'Editada' : 'Gerada');
    const st = el.querySelector('.gi-star'); st.classList.toggle('on', !!it.fav); st.title = it.fav ? 'Tirar das favoritas' : 'Favoritar';
    el.querySelector('.gal-info p').textContent = it.prompt || 'Sem descrição';
    el.querySelector('time').textContent = quando(it.t);
    el.setAttribute('aria-label', (ed ? 'Imagem editada' : 'Imagem gerada') + ': ' + (it.prompt || 'sem descrição'));
    return el;
  }
  function secao(d, n) {
    let s = secoes.get(d.k);
    if (!s) { s = document.createElement('div'); s.className = 'gal-sec'; secoes.set(d.k, s); }
    s.innerHTML = `${d.nome}<em>${n} ${n === 1 ? 'imagem' : 'imagens'}</em>`;
    return s;
  }

  function contagens() {
    const n = { all: items.length, gerada: 0, editada: 0, fav: 0 };
    items.forEach(it => { if (it.kind === 'editada') n.editada++; else n.gerada++; if (it.fav) n.fav++; });
    document.querySelectorAll('#gal-tabs em[data-n]').forEach(e => { e.textContent = n[e.dataset.n]; });
    $('gal-sub').textContent = items.length ? `${items.length} ${items.length === 1 ? 'IMAGEM' : 'IMAGENS'} · ${n.fav} ${n.fav === 1 ? 'FAVORITA' : 'FAVORITAS'}` : 'IMAGENS CRIADAS PELA ATHENA';
    const filtrando = lista.length !== items.length;
    $('gal-count').innerHTML = items.length && filtrando ? `MOSTRANDO <b>${lista.length}</b> DE ${items.length}` : '';
  }
  function filtrar() {
    const q = norm($('gal-search').value.trim());
    lista = items.filter(it => (filtro === 'all' || (filtro === 'fav' ? it.fav : (filtro === 'editada' ? it.kind === 'editada' : it.kind !== 'editada')))
      && (!q || norm(it.prompt).includes(q)));
  }
  function vazio() {
    const d = document.createElement('div'); d.className = 'gal-empty';
    const q = $('gal-search').value.trim();
    if (!items.length) d.innerHTML = `<div class="gal-orb">${IC.quadro}</div><b>A galeria ainda está vazia</b>Peça para a Athena gerar ou editar uma imagem, e ela aparece aqui sozinha.`;
    else if (q) d.innerHTML = `<div class="gal-orb">${IC.lupa}</div><b>Nada com “${q.replace(/[<>&]/g, '')}”</b>Tente outra palavra da descrição.<button data-a="limpar">Limpar a busca</button>`;
    else if (filtro === 'fav') d.innerHTML = `<div class="gal-orb"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linejoin="round" style="width:34px;height:34px"><path d="M12 3.3l2.55 5.35 5.85.75-4.3 4.05 1.08 5.8L12 16.4l-5.18 2.85 1.08-5.8L3.6 9.4l5.85-.75z"/></svg></div><b>Nenhuma favorita ainda</b>Passe o mouse numa imagem e toque na estrela para guardar aqui.`;
    else d.innerHTML = `<div class="gal-orb">${IC.quadro}</div><b>Nenhuma imagem ${filtro === 'editada' ? 'editada' : 'gerada'} ainda</b><button data-a="todas">Ver todas</button>`;
    return d;
  }

  // monta a grade (os quadradinhos são reaproveitados: a imagem não carrega de novo)
  function render(animar) {
    filtrar(); contagens();
    const grid = $('gal-grid');
    if (!lista.length) { grid.replaceChildren(vazio()); if (animar) entrada(grid.children); return; }
    const porDia = new Map();
    lista.forEach(it => { const d = dia(it.t); porDia.set(d.k, (porDia.get(d.k) || 0) + 1); });
    const frag = document.createDocumentFragment(); let k0 = null;
    lista.forEach(it => {
      const d = dia(it.t);
      if (d.k !== k0) { k0 = d.k; frag.appendChild(secao(d, porDia.get(d.k))); }
      const el = tile(it); el.classList.remove('conf'); frag.appendChild(el);
    });
    grid.replaceChildren(frag);
    if (animar) entrada(grid.children);
  }
  // entrada em cascata (só o que está na tela anima; o resto já aparece pronto)
  function entrada(els) {
    const grid = $('gal-grid'), lim = grid.clientHeight + 40; let i = 0;
    for (const el of els) {
      if (el.offsetTop - grid.scrollTop > lim) break;
      el.animate([{ opacity: 0, transform: 'translate3d(0,16px,0) scale(.96)' }, { opacity: 1, transform: 'none' }],
        { duration: lite() ? 260 : 560, delay: Math.min(i++, 28) * (lite() ? 10 : 26), easing: EASE, fill: 'backwards' });
    }
  }
  // depois de tirar/acrescentar algo, os outros deslizam para o lugar novo (FLIP)
  function reacomoda(mudar) {
    const grid = $('gal-grid'), top = grid.scrollTop, alt = grid.clientHeight;
    const antes = new Map();
    for (const k of grid.children) { const y = k.offsetTop - top; if (y > -300 && y < alt + 300) antes.set(k, k.getBoundingClientRect()); }
    mudar();
    const m = mola();
    for (const k of grid.children) {
      const r0 = antes.get(k);
      if (!r0) { const y = k.offsetTop - grid.scrollTop; if (y < alt && y > -k.offsetHeight) k.animate([{ opacity: 0, transform: 'scale(.9)' }, { opacity: 1, transform: 'none' }], { duration: 420, easing: EASE }); continue; }
      // pelo centro (a origem padrão do transform): assim também serve quando o tamanho muda
      const r1 = k.getBoundingClientRect(), item = k.classList.contains('gal-item');
      const s = item ? r0.width / (r1.width || 1) : 1;
      const dx = item ? (r0.left + r0.width / 2) - (r1.left + r1.width / 2) : r0.left - r1.left;
      const dy = item ? (r0.top + r0.height / 2) - (r1.top + r1.height / 2) : r0.top - r1.top;
      if (Math.abs(dx) < .5 && Math.abs(dy) < .5 && Math.abs(s - 1) < .002) continue;
      if (!item) k.style.transformOrigin = '0 0';
      k.animate([{ transform: `translate3d(${dx.toFixed(1)}px,${dy.toFixed(1)}px,0)` + (Math.abs(s - 1) > .002 ? ` scale(${s.toFixed(4)})` : '') },
        { transform: 'none' }], { duration: m.ms, easing: m.css });
    }
  }

  function moverPill() {
    const box = $('gal-tabs'), b = box.querySelector('.gal-tab.on'), pill = box.querySelector('.gal-pill');
    if (b) pill.style.transform = `translateX(${b.offsetLeft - 3}px) scaleX(${(b.offsetWidth / 100).toFixed(4)})`;
  }
  function setFiltro(f) {
    if (f === filtro) return;
    filtro = f;
    document.querySelectorAll('#gal-tabs .gal-tab').forEach(x => x.classList.toggle('on', x.dataset.f === f));
    moverPill(); $('gal-grid').scrollTop = 0; render(true);
  }
  function setGrande(g, animar) {
    grande = !!g; try { localStorage.setItem('athena_gal_grande', grande ? '1' : '0'); } catch (_) {}
    document.querySelectorAll('#gal-dens button').forEach(b => b.classList.toggle('on', (b.dataset.d === '1') === grande));
    const box = $('gal-box');
    if (animar) reacomoda(() => box.classList.toggle('grande', grande)); else box.classList.toggle('grande', grande);
  }

  /* ---------- ações ---------- */
  async function favoritar(it) {
    let r; try { r = await (await fetch(full(it.id), { method: 'POST' })).json(); } catch (_) { return; }
    if (!r || !r.ok) return;
    it.fav = !!r.fav;
    const el = tiles.get(it.id);
    if (el) {
      tile(it); const st = el.querySelector('.gi-star');
      st.classList.remove('pop'); void st.offsetWidth; if (it.fav) st.classList.add('pop');
      st.animate([{ transform: 'scale(1)' }, { transform: 'scale(1.32)', offset: .35 }, { transform: 'scale(1)' }], { duration: 480, easing: 'cubic-bezier(.3,1.4,.5,1)' });
    }
    if (filtro === 'fav' && !it.fav && !vistaAberta()) reacomoda(() => render(false)); else contagens();
    if (vistaAberta() && atual() && atual().id === it.id) lado(false);
    logLine('info', it.fav ? 'galeria: imagem nas favoritas' : 'galeria: imagem saiu das favoritas');
  }
  function usar(it) {
    closeGallery();
    const inp = $('input'); inp.value = 'Gere uma imagem: ' + (it.prompt || ''); inp.focus();
    inp.setSelectionRange(inp.value.length, inp.value.length);
  }
  function baixar(it) { const a = document.createElement('a'); a.href = full(it.id) + '?dl=1'; a.download = ''; document.body.appendChild(a); a.click(); a.remove(); }
  async function apagar(it) {
    try { await fetch(full(it.id), { method: 'DELETE' }); } catch (_) { return false; }
    items = items.filter(x => x.id !== it.id);
    const el = tiles.get(it.id); tiles.delete(it.id);
    logLine('info', 'galeria: imagem apagada');
    return el;
  }
  async function apagarDaGrade(it) {
    const el = tiles.get(it.id); if (!el) return;
    el.style.pointerEvents = 'none';
    const out = el.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'scale(.82)' }], { duration: 260, easing: 'cubic-bezier(.4,0,1,1)', fill: 'forwards' });
    const [ok] = await Promise.all([apagar(it), out.finished.catch(() => {})]);
    el.style.pointerEvents = '';
    if (ok === false) { out.cancel(); return; }
    reacomoda(() => { el.remove(); render(false); });
    out.cancel();
  }
  function confirmar(el, on) {
    el.classList.toggle('conf', on);
    clearTimeout(el._conf);
    if (on) { el._conf = setTimeout(() => el.classList.remove('conf'), 5000); el.querySelector('.gi-conf .sim').focus({ preventScroll: true }); }
  }

  /* ---------- visualizador ---------- */
  let idx = -1, zoom = false, armado = 0, bgVez = 0, navAnim = null, vistaVez = 0;
  const gv = () => $('gv');
  const vistaAberta = () => idx >= 0 && gv().classList.contains('open');   // (fechando = já não conta)
  const atual = () => lista[idx];

  function tamanhoNatural(it) {
    if (it.w && it.h) return [it.w, it.h];
    const t = tiles.get(it.id), im = t && t.querySelector('img');
    if (im && im.naturalWidth) return [im.naturalWidth, im.naturalHeight];
    const hi = $('gv-hi'); if (hi.dataset.id === it.id && hi.naturalWidth) return [hi.naturalWidth, hi.naturalHeight];
    return [1024, 1024];
  }
  function encaixe(it) {   // onde a imagem fica no palco (sem cortar, centralizada)
    const st = $('gv-stage'), W0 = st.clientWidth, H0 = st.clientHeight, estreito = W0 < 560;
    const px = estreito ? 14 : 84, pt = estreito ? 48 : 58, pb = estreito ? 92 : 100;
    const [w, h] = tamanhoNatural(it), aw = Math.max(80, W0 - 2 * px), ah = Math.max(80, H0 - pt - pb);
    const s = Math.min(aw / w, ah / h, 2.4), W = Math.round(w * s), H = Math.round(h * s);
    return { x: Math.round((W0 - W) / 2), y: Math.round(pt + (ah - H) / 2), w: W, h: H };
  }
  function posiciona(r) { const f = $('gv-frame'); Object.assign(f.style, { left: r.x + 'px', top: r.y + 'px', width: r.w + 'px', height: r.h + 'px' }); }
  function fundo(img) {   // pinta as cores da imagem bem pequenas: esticadas, viram um fundo suave
    if (lite()) return;
    const c1 = $('gv-bg1'), c2 = $('gv-bg2'), novo = bgVez ? c1 : c2, velho = bgVez ? c2 : c1; bgVez ^= 1;
    try { const ctx = novo.getContext('2d'); ctx.clearRect(0, 0, novo.width, novo.height); ctx.drawImage(img, 0, 0, novo.width, novo.height); } catch (_) { return; }
    novo.classList.add('on'); velho.classList.remove('on');
  }
  function carregaImagem(it) {
    const lo = $('gv-lo'), hi = $('gv-hi'), t = tiles.get(it.id), ti = t && t.querySelector('img');
    lo.src = (ti && ti.complete && ti.naturalWidth) ? ti.currentSrc || ti.src : mini(it.id);
    hi.classList.remove('ok'); hi.dataset.id = it.id;
    hi.onload = () => {
      if (hi.dataset.id !== it.id) return;
      hi.classList.add('ok');
      if (!it.w && vistaAberta() && atual() === it) { if (!zoom) posiciona(encaixe(it)); lado(false); }
    };
    hi.removeAttribute('src'); hi.src = full(it.id);
    const pinta = () => fundo(lo);
    if (lo.complete && lo.naturalWidth) pinta(); else lo.onload = () => { lo.onload = null; pinta(); };
  }
  function lado(trocou) {
    const it = atual(); if (!it) return;
    const ed = it.kind === 'editada', tag = $('gv-tag');
    tag.className = 'gal-tag' + (ed ? ' ed' : ''); tag.innerHTML = (ed ? IC.editada : IC.gerada) + (ed ? 'Editada' : 'Gerada');
    $('gv-when').textContent = quando(it.t);
    const p = $('gv-prompt'); p.textContent = it.prompt || 'Esta imagem não tem descrição.'; p.classList.toggle('vazio', !it.prompt);
    // tamanho de verdade: o registrado ou o da imagem grande já carregada (a miniatura é menor)
    const hi = $('gv-hi'), real = (it.w && it.h) ? [it.w, it.h] : (hi.dataset.id === it.id && hi.classList.contains('ok') && hi.naturalWidth) ? [hi.naturalWidth, hi.naturalHeight] : null;
    const meta = [['Tamanho', real ? `${real[0]} × ${real[1]}` : '…'], ['Modelo', modelo(it.source)], ['Semente', it.seed != null && it.seed !== '' ? it.seed : '—'], ['Arquivo', peso(it.bytes)]];
    if (it.style) meta.push(['Estilo', it.style]);
    $('gv-meta').innerHTML = meta.map(([k, v]) => `<div><dt>${k}</dt><dd title="${String(v).replace(/"/g, '&quot;')}"></dd></div>`).join('');
    $('gv-meta').querySelectorAll('dd').forEach((dd, i) => { dd.textContent = meta[i][1]; });
    const fav = gv().querySelector('[data-a=fav]');
    fav.classList.toggle('on', !!it.fav); fav.querySelector('span').textContent = it.fav ? 'Nas favoritas' : 'Favoritar';
    gv().querySelectorAll('[data-a=usar],[data-a=copiar]').forEach(b => { b.disabled = !it.prompt; b.style.opacity = it.prompt ? '' : '.4'; });
    desarma();
    $('gv-num').textContent = String(idx + 1).padStart(2, '0') + ' / ' + String(lista.length).padStart(2, '0');
    $('gv-prev').disabled = idx <= 0; $('gv-next').disabled = idx >= lista.length - 1;
    gv().querySelectorAll('.gv-th').forEach((b, i) => b.classList.toggle('on', i === idx));
    const th = gv().querySelectorAll('.gv-th')[idx];
    if (th) { const s = $('gv-strip'), alvo = th.offsetLeft - (s.clientWidth - th.offsetWidth) / 2; s.scrollTo({ left: alvo, behavior: trocou ? 'smooth' : 'auto' }); }
    if (trocou) { const b = $('gv-body'); b.classList.remove('troca'); void b.offsetWidth; b.classList.add('troca'); }
  }
  function tira() {
    const s = $('gv-strip'); s.innerHTML = '';
    if (lista.length < 2) { s.style.display = 'none'; return; }
    s.style.display = '';
    const frag = document.createDocumentFragment();
    lista.forEach((it, i) => {
      const b = document.createElement('button'); b.className = 'gv-th'; b.title = it.prompt || ''; b.dataset.i = i;
      b.innerHTML = '<img loading="lazy" decoding="async" alt="" draggable="false">'; b.firstChild.src = mini(it.id);
      frag.appendChild(b);
    });
    s.appendChild(frag);
  }
  function abrirVista(id) {
    const i = lista.findIndex(x => x.id === id); if (i < 0) return;
    idx = i; setZoom(false); vistaVez++;
    const el = tiles.get(id), v = gv(), m = mola();
    v.getAnimations({ subtree: true }).forEach(a => a.cancel());   // se ainda estava fechando
    v.style.pointerEvents = '';
    v.classList.add('open'); tira();
    const it = atual(), r = encaixe(it); posiciona(r); carregaImagem(it); lado(false);
    $('gv-hint').style.opacity = '';
    // a miniatura "cresce" até virar a imagem grande
    const f = $('gv-frame'), st = $('gv-stage').getBoundingClientRect();
    v.querySelector('.gv-shade').animate([{ opacity: 0 }, { opacity: 1 }], { duration: 320, easing: 'ease-out' });
    $('gv-side').animate([{ opacity: 0, transform: 'translate3d(36px,0,0)' }, { opacity: 1, transform: 'none' }], { duration: m.ms, delay: 60, easing: m.css, fill: 'backwards' });
    [$('gv-strip'), v.querySelector('.gv-top'), $('gv-prev'), $('gv-next')].forEach(e => e.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 380, delay: 140, easing: 'ease-out', fill: 'backwards' }));
    if (el) {
      const t = el.getBoundingClientRect(), s = Math.max(t.width / r.w, t.height / r.h);
      const tx = t.left + t.width / 2 - r.w * s / 2 - (st.left + r.x), ty = t.top + t.height / 2 - r.h * s / 2 - (st.top + r.y);
      el.style.opacity = '0';
      const a = f.animate([{ transform: `translate3d(${tx}px,${ty}px,0) scale(${s})`, opacity: .6 }, { transform: 'none', opacity: 1 }], { duration: m.ms, easing: m.css });
      a.finished.then(() => { el.style.opacity = ''; }, () => { el.style.opacity = ''; });
    } else f.animate([{ opacity: 0, transform: 'scale(.94)' }, { opacity: 1, transform: 'none' }], { duration: m.ms, easing: m.css });
  }
  function fecharVista() {
    if (!vistaAberta()) return;
    setZoom(false);
    const v = gv(), it = atual(), el = it && tiles.get(it.id), f = $('gv-frame'), grid = $('gal-grid'), vez = ++vistaVez;
    v.style.pointerEvents = 'none';   // enquanto some, os cliques já vão para a grade
    const fim = () => { if (vez !== vistaVez) return; v.style.pointerEvents = ''; v.classList.remove('open'); v.getAnimations({ subtree: true }).forEach(a => a.cancel()); if (el) el.style.opacity = ''; };
    // a imagem volta para o quadradinho dela na grade (se ele estiver visível)
    let alvo = null;
    if (el && el.isConnected) {
      const t = el.getBoundingClientRect(), g = grid.getBoundingClientRect();
      if (t.bottom < g.top + 20 || t.top > g.bottom - 20) { el.scrollIntoView({ block: 'center' }); }
      alvo = el.getBoundingClientRect();
    }
    v.querySelector('.gv-shade').animate([{ opacity: 1 }, { opacity: 0 }], { duration: 300, easing: 'ease-in', fill: 'forwards' });
    $('gv-side').animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'translate3d(36px,0,0)' }], { duration: 240, easing: 'cubic-bezier(.4,0,1,1)', fill: 'forwards' });
    [$('gv-strip'), v.querySelector('.gv-top'), $('gv-prev'), $('gv-next'), $('gv-bg1'), $('gv-bg2')].forEach(e => e.animate([{ opacity: getComputedStyle(e).opacity }, { opacity: 0 }], { duration: 200, fill: 'forwards' }));
    let a;
    if (alvo) {
      const fr = f.getBoundingClientRect(), s = Math.max(alvo.width / fr.width, alvo.height / fr.height);
      const tx = alvo.left + alvo.width / 2 - fr.width * s / 2 - fr.left, ty = alvo.top + alvo.height / 2 - fr.height * s / 2 - fr.top;
      el.style.opacity = '0';
      a = f.animate([{ transform: 'none', opacity: 1 }, { transform: `translate3d(${tx}px,${ty}px,0) scale(${s})`, opacity: 1, offset: .85 }, { transform: `translate3d(${tx}px,${ty}px,0) scale(${s})`, opacity: 0 }],
        { duration: lite() ? 280 : 420, easing: 'cubic-bezier(.5,0,.15,1)', fill: 'forwards' });
      a.finished.then(() => { if (el) el.style.opacity = ''; }, () => {});
    } else a = f.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'scale(.94)' }], { duration: 240, easing: 'cubic-bezier(.4,0,1,1)', fill: 'forwards' });
    a.finished.then(fim, fim);
    idx = -1;
  }
  function ir(dir, destino) {
    const novo = destino != null ? destino : idx + dir;
    if (novo < 0 || novo >= lista.length || novo === idx) return;
    dir = Math.sign(novo - idx);
    setZoom(false);
    const f = $('gv-frame'), stage = $('gv-stage');
    // o quadro atual vira um "fantasma" que sai, e a imagem nova entra pelo outro lado
    if (navAnim) navAnim.forEach(a => a.finish());
    stage.querySelectorAll('.gv-ghost').forEach(g => g.remove());
    const g = document.createElement('div'); g.className = 'gv-ghost';
    Object.assign(g.style, { left: f.style.left, top: f.style.top, width: f.style.width, height: f.style.height });
    const src = $('gv-hi').classList.contains('ok') ? $('gv-hi').src : $('gv-lo').src;
    g.innerHTML = '<img alt="">'; g.firstChild.src = src; stage.appendChild(g);
    idx = novo;
    const it = atual(); posiciona(encaixe(it)); carregaImagem(it); lado(true);
    const d = lite() ? 40 : 70, m = mola();
    const out = g.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: `translate3d(${-dir * d}px,0,0) scale(.96)` }], { duration: 260, easing: 'cubic-bezier(.4,0,.8,.4)', fill: 'forwards' });
    const inn = f.animate([{ opacity: 0, transform: `translate3d(${dir * d}px,0,0) scale(.97)` }, { opacity: 1, transform: 'none' }], { duration: m.ms, easing: m.css });
    navAnim = [out, inn];
    out.finished.then(() => g.remove(), () => g.remove());
  }

  // zoom: clique amplia onde o mouse está; mexer o mouse passeia pela imagem
  let zx = .5, zy = .5, zRaf = 0;
  const Z = 2.4;
  function zTransform() { const f = $('gv-frame'); return `translate3d(${(-(Z - 1) * f.clientWidth * zx).toFixed(1)}px,${(-(Z - 1) * f.clientHeight * zy).toFixed(1)}px,0) scale(${Z})`; }
  function setZoom(on, e) {
    const f = $('gv-frame'), zl = $('gv-zoom');
    if (on && e) { const r = f.getBoundingClientRect(); zx = Math.min(1, Math.max(0, (e.clientX - r.left) / r.width)); zy = Math.min(1, Math.max(0, (e.clientY - r.top) / r.height)); }
    if (on === zoom) return;
    zoom = on; f.classList.toggle('zoom', on);
    const de = getComputedStyle(zl).transform, para = on ? zTransform() : 'none';
    zl.style.transform = on ? para : '';
    zl.animate([{ transform: de === 'none' ? 'none' : de }, { transform: para }], { duration: 420, easing: EASE });
    if (on) $('gv-hint').style.opacity = '0';
  }
  function zMove(e) {
    if (!zoom) return;
    const f = $('gv-frame'), r = f.getBoundingClientRect();
    zx = Math.min(1, Math.max(0, (e.clientX - r.left) / r.width)); zy = Math.min(1, Math.max(0, (e.clientY - r.top) / r.height));
    if (zRaf) return;
    zRaf = requestAnimationFrame(() => {
      zRaf = 0; if (!zoom) return;
      const zl = $('gv-zoom'), de = getComputedStyle(zl).transform, para = zTransform();
      zl.getAnimations().forEach(a => a.cancel());
      zl.style.transform = para;
      zl.animate([{ transform: de }, { transform: para }], { duration: 180, easing: 'cubic-bezier(.2,.8,.3,1)' });
    });
  }

  function desarma() { const b = gv().querySelector('[data-a=apagar]'); clearTimeout(armado); b.classList.remove('armado'); b.querySelector('span').textContent = 'Apagar'; }
  async function acaoVista(a, btn) {
    const it = atual(); if (!it) return;
    if (a === 'fav') return favoritar(it);
    if (a === 'usar') { fecharVista(); return usar(it); }
    if (a === 'editar') { const u = full(it.id); fechar(); try { Estudio.abrir({ tipo: 'galeria', id: it.id, url: u, nome: (it.kind === 'editada' ? 'editada · ' : 'gerada · ') + (it.prompt || 'imagem da galeria').slice(0, 60) }); } catch (_) {} return; }
    if (a === 'baixar') return baixar(it);
    if (a === 'copiar') {
      try { await navigator.clipboard.writeText(it.prompt || ''); } catch (_) {
        const t = document.createElement('textarea'); t.value = it.prompt || ''; document.body.appendChild(t); t.select(); try { document.execCommand('copy'); } catch (__) {} t.remove();
      }
      const sp = btn.querySelector('span'), sv = btn.querySelector('svg').outerHTML;
      btn.classList.add('feito'); sp.textContent = 'Copiada!'; btn.querySelector('svg').outerHTML = IC.check;
      btn.querySelector('svg').animate([{ transform: 'scale(.4)', opacity: 0 }, { transform: 'scale(1.2)', offset: .6 }, { transform: 'scale(1)', opacity: 1 }], { duration: 420, easing: 'ease-out' });
      clearTimeout(btn._t); btn._t = setTimeout(() => { btn.classList.remove('feito'); sp.textContent = 'Copiar descrição'; btn.querySelector('svg').outerHTML = sv; }, 1600);
      return;
    }
    if (a === 'apagar') {
      if (!btn.classList.contains('armado')) {
        btn.classList.add('armado'); btn.querySelector('span').textContent = 'Clique de novo para apagar';
        btn.animate([{ transform: 'translateX(0)' }, { transform: 'translateX(-4px)' }, { transform: 'translateX(4px)' }, { transform: 'translateX(-2px)' }, { transform: 'translateX(0)' }], { duration: 320, easing: 'ease-out' });
        armado = setTimeout(desarma, 3500); return;
      }
      desarma();
      const el = await apagar(it); if (el === false) return;
      if (el) el.remove();
      const pos = idx; filtrar(); contagens(); render(false);
      if (!lista.length) { idx = -1; gv().classList.remove('open'); return; }
      tira();
      // a próxima imagem entra no lugar da apagada
      idx = Math.min(pos, lista.length - 1);
      const f = $('gv-frame'), it2 = atual(); posiciona(encaixe(it2)); carregaImagem(it2); lado(true);
      f.animate([{ opacity: 0, transform: 'scale(.92)' }, { opacity: 1, transform: 'none' }], { duration: mola().ms, easing: mola().css });
    }
  }

  /* ---------- abrir / fechar ---------- */
  async function abrir() {
    const g = $('gallery');
    if (aberta) return;
    aberta = true;
    g.classList.add('open'); document.body.classList.add('gal-aberta');
    const box = $('gal-box'), m = mola();
    g.getAnimations().forEach(x => x.cancel()); box.getAnimations().forEach(x => x.cancel());   // se ainda estava fechando
    clearTimeout(g._zz); g._zz = setTimeout(() => { if (aberta && typeof athenaSphere !== 'undefined') athenaSphere.sleep(true); }, 700);
    g.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 260, easing: 'ease-out' });
    box.animate([{ opacity: 0, transform: 'translate3d(0,24px,0) scale(.95)' }, { opacity: 1, transform: 'none' }], { duration: lite() ? 280 : m.ms, easing: lite() ? EASE : m.css });
    $('gallery-btn').classList.remove('new');
    render(true); requestAnimationFrame(moverPill);   // mostra já o que tinha, e atualiza logo em seguida
    const antes = items.map(x => x.id + x.fav).join();
    await carregar();
    if (!aberta) return;
    if (items.length) { visto = items[0].t; try { localStorage.setItem('athena_gal_seen', visto); } catch (_) {} }
    if (items.map(x => x.id + x.fav).join() !== antes) reacomoda(() => render(false)); else contagens();
    requestAnimationFrame(moverPill);
  }
  function fechar() {
    const g = $('gallery'); if (!aberta) return;
    aberta = false;
    if (gv().classList.contains('open')) { vistaVez++; gv().classList.remove('open'); gv().style.pointerEvents = ''; gv().getAnimations({ subtree: true }).forEach(a => a.cancel()); idx = -1; setZoom(false);
      document.querySelectorAll('#gal-grid .gal-item').forEach(t => { t.style.opacity = ''; }); }
    clearTimeout(g._zz); if (typeof athenaSphere !== 'undefined') athenaSphere.sleep(false); document.body.classList.remove('gal-aberta');
    const box = $('gal-box');
    const a = box.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'translate3d(0,16px,0) scale(.96)' }], { duration: 240, easing: 'cubic-bezier(.4,0,1,1)', fill: 'forwards' });
    g.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 260, easing: 'ease-in', fill: 'forwards' });
    a.finished.then(() => { if (aberta) return; g.classList.remove('open'); g.getAnimations().forEach(x => x.cancel()); box.getAnimations().forEach(x => x.cancel()); }, () => {});
  }

  /* ---------- eventos ---------- */
  const grid = $('gal-grid');
  grid.addEventListener('click', (e) => {
    const b = e.target.closest('[data-a]'), el = e.target.closest('.gal-item');
    if (b) {
      e.stopPropagation(); const a = b.dataset.a;
      if (a === 'limpar') { $('gal-search').value = ''; render(true); $('gal-search').focus(); return; }
      if (a === 'todas') { setFiltro('all'); return; }
      const it = el && items.find(x => x.id === el.dataset.id); if (!it) return;
      if (a === 'fav') favoritar(it);
      else if (a === 'usar') usar(it);
      else if (a === 'baixar') baixar(it);
      else if (a === 'apagar') confirmar(el, true);
      else if (a === 'nao') confirmar(el, false);
      else if (a === 'sim') { clearTimeout(el._conf); apagarDaGrade(it); }
      return;
    }
    if (el && !el.classList.contains('conf')) abrirVista(el.dataset.id);
  });
  grid.addEventListener('keydown', (e) => {
    const el = e.target.closest && e.target.closest('.gal-item');
    if (el && e.target === el && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); abrirVista(el.dataset.id); }
  });
  document.querySelectorAll('#gal-tabs .gal-tab').forEach(b => b.addEventListener('click', () => setFiltro(b.dataset.f)));
  document.querySelectorAll('#gal-dens button').forEach(b => b.addEventListener('click', () => setGrande(b.dataset.d === '1', true)));
  let buscaT = 0;
  $('gal-search').addEventListener('input', () => { clearTimeout(buscaT); buscaT = setTimeout(() => { $('gal-grid').scrollTop = 0; render(false); }, 90); });
  window.addEventListener('resize', () => { if (aberta) moverPill(); if (vistaAberta() && atual()) { setZoom(false); posiciona(encaixe(atual())); } });

  const v = gv();
  $('gv-prev').addEventListener('click', () => ir(-1));
  $('gv-next').addEventListener('click', () => ir(1));
  $('gv-x').addEventListener('click', fecharVista);
  v.querySelector('.gv-shade').addEventListener('click', fecharVista);
  $('gv-stage').addEventListener('click', (e) => { if (e.target === $('gv-stage') || e.target.classList.contains('gv-bg') || e.target.classList.contains('gv-top')) fecharVista(); });
  $('gv-frame').addEventListener('click', (e) => setZoom(!zoom, e));
  $('gv-frame').addEventListener('pointermove', zMove);
  $('gv-frame').addEventListener('pointerleave', () => { if (zoom) setZoom(false); });
  $('gv-strip').addEventListener('click', (e) => { const b = e.target.closest('.gv-th'); if (b) ir(0, +b.dataset.i); });
  v.querySelectorAll('.gv-act').forEach(b => b.addEventListener('click', () => acaoVista(b.dataset.a, b)));
  // arrastar para o lado (tela de toque) troca de imagem
  let tx0 = null;
  $('gv-stage').addEventListener('pointerdown', (e) => { if (e.pointerType !== 'mouse') tx0 = e.clientX; });
  $('gv-stage').addEventListener('pointerup', (e) => { if (tx0 == null) return; const dx = e.clientX - tx0; tx0 = null; if (Math.abs(dx) > 50 && !zoom) ir(dx < 0 ? 1 : -1); });

  // teclado (na captura: com a galeria aberta, as teclas são dela)
  document.addEventListener('keydown', (e) => {
    if (e.ctrlKey || e.metaKey || e.altKey) return;
    const emCampo = e.target.closest && e.target.closest('input, textarea, select, [contenteditable]');
    if (!aberta) {
      if ((e.key === 'g' || e.key === 'G') && !emCampo && !(typeof Holo !== 'undefined' && Holo.active) && !(typeof Holo3D !== 'undefined' && Holo3D.active) && !$('memoria').classList.contains('open') && !$('lightbox').classList.contains('open')) { e.preventDefault(); abrir(); }
      return;
    }
    if ($('lightbox').classList.contains('open')) return;
    if (vistaAberta()) {
      if (e.key === 'Escape') { if (zoom) setZoom(false); else fecharVista(); }
      else if (e.key === 'ArrowLeft') ir(-1);
      else if (e.key === 'ArrowRight') ir(1);
      else if ((e.key === 'f' || e.key === 'F') && atual()) favoritar(atual());
      else if ((e.key === 'e' || e.key === 'E') && atual()) acaoVista('editar');
      else return;
      e.preventDefault(); e.stopImmediatePropagation(); return;
    }
    if (e.key === 'Escape') {
      const conf = grid.querySelector('.gal-item.conf');
      if (conf) confirmar(conf, false);
      else if (emCampo && e.target.value) { e.target.value = ''; render(false); }
      else fechar();
      e.preventDefault(); e.stopImmediatePropagation(); return;
    }
    if (emCampo) return;
    if (e.key === '/') { e.preventDefault(); $('gal-search').focus(); }
    else if (e.key === 'g' || e.key === 'G') { e.preventDefault(); fechar(); }
    else return;
    e.stopImmediatePropagation();
  }, true);

  setGrande(grande, false);
  setTimeout(carregar, 1500);
  // acende o pontinho do botão quando chega imagem nova (e, com a galeria aberta, ela aparece na hora)
  setInterval(async () => {
    if (document.hidden) return;
    const antes = items.map(x => x.id).join();
    await carregar();
    if (aberta && !vistaAberta() && items.map(x => x.id).join() !== antes) {
      if (items.length) { visto = items[0].t; try { localStorage.setItem('athena_gal_seen', visto); } catch (_) {} }
      reacomoda(() => render(false));
    }
  }, 30000);

  return { abrir, fechar, carregar, render, abrirVista, fecharVista, _estado: () => ({ items: items.length, lista: lista.length, filtro, grande, idx, zoom }) };
})();
// nomes antigos (o botão do topo e outras partes da Athena chamam assim)
function openGallery() { return Galeria.abrir(); }
function closeGallery() { return Galeria.fechar(); }
function loadGallery() { return Galeria.carregar(); }
function renderGallery() { return Galeria.render(false); }
