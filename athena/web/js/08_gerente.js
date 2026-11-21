// Athena · Gerente, perguntas, sites, tarefas e briefing de notícias

/* ---------- Gerente ---------- */
const G_ICON = { voos: '✈️', clima: '⛈️', musica: '🎵', musica_ctl: '🎛️', iss: '🛰️', terremotos: '🌋', satelites: '📡', corpo: '🫀', gps: '🗺️', holograma: '🧊' };
function addGerenteTag(bubble, g) {
  const t = document.createElement('div'); t.className = 'g-tag';
  t.title = 'Pedido entendido pelo Gerente → "' + g.canonical + '"';
  t.innerHTML = '<span class="g-ico">🧭</span><b>GERENTE</b><i></i>';
  t.querySelector('i').textContent = (G_ICON[g.tool] || '') + ' ' + g.via;
  bubble.appendChild(t);
}
/* ---------- cartão de pergunta (o mesmo desenho para tudo que a Athena pergunta) ----------
   askCard({ ico, tag, sub, icon, title, note, color, options: [{ t, cls: 'g-yes'|'g-no'|'', dot, fn }], remember: { label, checked }, hint })
   Clicou numa opção: as outras apagam, o cartão fica "respondido" e fn(lembrar) roda. */
function askCard(o) {
  const box = document.createElement('div'); box.className = 'g-confirm' + (o.cls ? ' ' + o.cls : '');
  if (o.color) box.style.setProperty('--gc', o.color);
  box.innerHTML = '<div class="g-head"><span class="g-ico"></span><span class="g-tagt"></span> <em></em></div><div class="g-what"><span class="g-tool"></span><b></b></div><div class="choice-row"></div>';
  box.querySelector('.g-ico').textContent = o.ico || '🧭';
  box.querySelector('.g-tagt').textContent = o.tag || 'ATHENA';
  box.querySelector('em').textContent = o.sub ? '· ' + o.sub : '';
  box.querySelector('.g-tool').textContent = o.icon || '❔';
  const b = box.querySelector('b'); b.textContent = o.title || '';
  if (o.note) { const sm = document.createElement('small'); sm.textContent = o.note; b.appendChild(sm); }
  const row = box.querySelector('.choice-row');
  let rem = null;
  if (o.remember) {
    const l = document.createElement('label'); l.className = 'g-remember';
    l.innerHTML = '<input type="checkbox"><span></span>'; l.querySelector('span').textContent = o.remember.label;
    rem = l.querySelector('input'); rem.checked = !!o.remember.checked; box.appendChild(l);
  }
  if (o.hint) { const h = document.createElement('div'); h.className = 'g-hint'; h.textContent = o.hint; box.appendChild(h); }
  box.answer = (btn) => { row.querySelectorAll('button').forEach(x => x.disabled = true); if (btn) btn.classList.add('picked'); box.classList.add('done'); if (rem) rem.disabled = true; };
  (o.options || []).forEach(op => {
    const btn = document.createElement('button'); btn.className = 'choice-btn ' + (op.cls || '');
    if (op.dot) { const d = document.createElement('span'); d.className = 'dotc'; d.style.background = op.dot; d.style.color = op.dot; btn.appendChild(d); }
    btn.appendChild(document.createTextNode(op.t));
    if (op.title) btn.title = op.title;
    btn.onclick = (e) => { e.stopPropagation(); if (op.keep) { op.fn && op.fn(rem && rem.checked, btn); return; } box.answer(btn); op.fn && op.fn(rem && rem.checked, btn); };
    row.appendChild(btn);
  });
  return box;
}
function addGerenteConfirm(bubble, c) {
  bubble.appendChild(askCard({
    ico: '🧭', tag: 'GERENTE', sub: c.offline ? 'IA off · palavras-chave' : 'não tenho certeza', icon: G_ICON[c.tool] || '❔',
    title: c.label.charAt(0).toUpperCase() + c.label.slice(1) + '?',
    options: [
      { t: '✓ Sim, pode abrir', cls: 'g-yes', fn: () => { logLine('ok', 'Gerente: confirmado → ' + c.canonical); sendQuick(c.canonical, { no_router: true }); } },
      { t: '✕ Não, só estou conversando', cls: 'g-no', fn: () => { logLine('info', 'Gerente: era conversa, respondendo normalmente'); sendQuick(c.original, { no_router: true }); } },
    ] }));
}
/* sintomas: "onde dói?" com os lugares mais comuns a um clique */
const SX_PICKS = [['🧠', 'Cabeça', 'dor de cabeça'], ['🗣️', 'Garganta', 'dor de garganta'], ['🫀', 'Peito', 'dor no peito'], ['🤢', 'Barriga', 'dor na barriga'],
  ['🔙', 'Costas', 'dor nas costas'], ['💪', 'Ombro', 'dor no ombro'], ['🦵', 'Joelho', 'dor no joelho']];
function addAsk(bubble, a) {
  if (!a) return;
  if (a.kind === 'sintoma') {
    bubble.appendChild(askCard({
      ico: '🩺', tag: 'SINTOMAS', sub: 'onde dói?', icon: '🩺', color: '#ff6b8a',
      title: 'Toque no lugar da dor', note: 'ou escreva do seu jeito (ex.: "dor do lado direito da barriga")',
      options: SX_PICKS.map(([e, t, q]) => ({ t: e + ' ' + t, fn: () => { logLine('info', 'sintomas: escolheu ' + t.toLowerCase()); sendQuick(q); } })),
    }));
  }
}

/* ---------- abrir sites ---------- */
function handleOpen(bubble, o) {
  const w = window.open(o.url, '_blank');
  if (w) { try { w.opener = null; } catch (_) {} logLine('ok', 'aberto: ' + o.url); }
  else logLine('warn', 'o navegador bloqueou a nova aba; clique no botão da resposta (ou permita pop-ups para este endereço)');
  // botão de reserva (e atalho para abrir de novo)
  const a = document.createElement('a'); a.className = 'open-chip'; a.href = o.url; a.target = '_blank'; a.rel = 'noopener noreferrer';
  a.textContent = '↗ ABRIR ' + String(o.name || o.url).toUpperCase();
  bubble.appendChild(a);
}

/* ---------- lista de tarefas ---------- */
let taskIds = new Set();
async function loadTasks() {
  try { renderTasks(await (await fetch('/api/tasks')).json(), false); }
  catch (e) { document.getElementById('task-list').innerHTML = '<div class="task-empty">não consegui carregar as tarefas</div>'; }
}
function renderTasks(list, animate) {
  const box = document.getElementById('task-list');
  const pending = list.filter(t => !t.done), done = list.filter(t => t.done);
  box.innerHTML = '';
  if (!list.length) box.innerHTML = '<div class="task-empty">Nada por aqui. Diga "anota: ..." ou digite acima.</div>';
  [...pending, ...done].forEach(t => {
    const row = document.createElement('div');
    row.className = 'task' + (t.done ? ' done' : '') + (animate && !taskIds.has(t.id) ? ' new' : '');
    const box2 = document.createElement('span'); box2.className = 'tk-box'; box2.title = t.done ? 'Desmarcar' : 'Concluir';
    box2.onclick = () => taskApi('/api/tasks/' + t.id, 'PATCH', { done: !t.done }, t.done ? null : 'concluída: ' + t.text);
    const txt = document.createElement('span'); txt.className = 'tk-text'; txt.textContent = t.text;
    txt.ondblclick = () => editTask(t, txt);
    const del = document.createElement('button'); del.className = 'tk-del'; del.textContent = '✕'; del.title = 'Remover';
    del.onclick = () => taskApi('/api/tasks/' + t.id, 'DELETE', null, 'removida: ' + t.text);
    row.append(box2, txt, del);
    box.appendChild(row);
  });
  taskIds = new Set(list.map(t => t.id));
  const cnt = document.getElementById('task-count');
  cnt.hidden = !pending.length; cnt.textContent = pending.length + (pending.length === 1 ? ' PENDENTE' : ' PENDENTES');
  document.getElementById('task-foot').hidden = !done.length;
  document.getElementById('task-summary').textContent = done.length + ' concluída' + (done.length === 1 ? '' : 's');
}
async function taskApi(url, method, body, logMsg) {
  try {
    const r = await fetch(url, { method, headers: { 'Content-Type': 'application/json' }, body: body ? JSON.stringify(body) : undefined });
    renderTasks(await r.json(), true);
    if (logMsg) logLine('ok', 'tarefa ' + logMsg);
  } catch (e) { logLine('err', 'tarefas: ' + e.message); }
}
function addTaskFromInput() {
  const inp = document.getElementById('task-input'); const text = inp.value.trim();
  if (!text) return;
  inp.value = '';
  taskApi('/api/tasks', 'POST', { text }, 'adicionada: ' + text);
}
function clearDoneTasks() { taskApi('/api/tasks/clear-done', 'POST', null, 'concluídas removidas'); }
function editTask(t, el) {
  const inp = document.createElement('input'); inp.value = t.text; inp.maxLength = 200;
  inp.style.cssText = 'flex:1;min-width:0;background:rgba(0,0,0,.3);border:1px solid var(--accent);border-radius:6px;color:var(--text);font:500 13px Rajdhani,sans-serif;padding:3px 6px;outline:none';
  el.replaceWith(inp); inp.focus(); inp.select();
  let done = false;
  const save = () => { if (done) return; done = true; const v = inp.value.trim(); if (v && v !== t.text) taskApi('/api/tasks/' + t.id, 'PATCH', { text: v }, 'editada: ' + v); else loadTasks(); };
  inp.onkeydown = (e) => { if (e.key === 'Enter') save(); if (e.key === 'Escape') { done = true; loadTasks(); } };
  inp.onblur = save;
}

/* ---------- briefing de notícias ---------- */
let briefingAuto = true, newsData = null, newsTab = 'brasil';
try { briefingAuto = localStorage.getItem('athena_briefing') !== '0'; } catch (_) {}
function setBriefingAuto(on) {
  briefingAuto = on;
  try { localStorage.setItem('athena_briefing', on ? '1' : '0'); } catch (_) {}
  document.getElementById('sw-briefing').classList.toggle('on', on);
}
const BF_HELLO = {
  bom: ['Olha as novidades de hoje, Senhor.', 'Bem-vindo de volta, Senhor. Separei as notícias do dia.'],
  medio: ['Olha o que rolou hoje, Senhor.', 'Bora ver as novidades, Senhor?'],
  evil: ['Acordou, Senhor? Toma as merdas que aconteceram hoje.', 'Olha só quem apareceu. O mundo continua uma bagunça, Senhor:'],
};
function greetingPrefix() { const h = new Date().getHours(); return h < 5 ? 'Boa madrugada' : h < 12 ? 'Bom dia' : h < 18 ? 'Boa tarde' : 'Boa noite'; }
function placeBriefing() {
  const el = document.getElementById('briefing'); const c = document.getElementById('center');
  const r = c && c.offsetParent !== null ? c.getBoundingClientRect() : { left: 0, width: innerWidth, top: 70 };
  const w = el.offsetWidth || 560;
  el.style.left = Math.max(16, Math.min(innerWidth - w - 16, r.left + (r.width - w) / 2)) + 'px';
  el.style.top = Math.max(76, r.top + 18) + 'px';
}
async function loadNews(force) {
  const list = document.getElementById('bf-list');
  if (force || !newsData) list.innerHTML = '<div class="bf-msg">CARREGANDO MANCHETES...</div>';
  try {
    const r = await fetch('/api/news' + (force ? '?force=1' : ''));
    newsData = await r.json();
    const ok = newsData.categories.filter(c => c.items.length);
    logLine(ok.length ? 'ok' : 'err', ok.length ? 'notícias: ' + ok.reduce((n, c) => n + c.items.length, 0) + ' manchetes em ' + ok.length + ' categorias'
                                             : 'notícias indisponíveis agora');
    if (!newsData.categories.find(c => c.id === newsTab && c.items.length) && ok[0]) newsTab = ok[0].id;
    renderNews();
  } catch (e) {
    list.innerHTML = '<div class="bf-msg">NÃO CONSEGUI CARREGAR AS NOTÍCIAS</div>';
    logLine('err', 'notícias: ' + e.message);
  }
}
function timeAgo(ts) {
  if (!ts) return '';
  const m = Math.max(1, Math.round((Date.now() / 1000 - ts) / 60));
  return m < 60 ? 'há ' + m + ' min' : m < 1440 ? 'há ' + Math.round(m / 60) + ' h' : 'há ' + Math.round(m / 1440) + ' d';
}
function renderNews() {
  if (!newsData) return;
  const tabs = document.getElementById('bf-tabs'); tabs.innerHTML = '';
  newsData.categories.forEach(c => {
    const b = document.createElement('button'); b.textContent = c.name; b.className = c.id === newsTab ? 'on' : '';
    b.disabled = !c.items.length; if (!c.items.length) b.style.opacity = .35;
    b.onclick = () => { newsTab = c.id; renderNews(); };
    tabs.appendChild(b);
  });
  const cat = newsData.categories.find(c => c.id === newsTab) || newsData.categories[0];
  const list = document.getElementById('bf-list'); list.innerHTML = ''; list.scrollTop = 0;
  if (!cat || !cat.items.length) { list.innerHTML = '<div class="bf-msg">SEM MANCHETES NESTA CATEGORIA AGORA</div>'; return; }
  cat.items.forEach((it, i) => {
    const a = document.createElement('a'); a.className = 'bf-item'; a.href = it.link; a.target = '_blank'; a.rel = 'noopener noreferrer';
    a.style.animationDelay = (i * 45) + 'ms';
    a.innerHTML = '<span class="bf-n"></span><span><div class="bf-t"></div><div class="bf-m"></div></span>';
    a.querySelector('.bf-n').textContent = String(i + 1).padStart(2, '0');
    a.querySelector('.bf-t').textContent = it.title;
    a.querySelector('.bf-m').textContent = [it.source, timeAgo(it.ts)].filter(Boolean).join(' · ').toUpperCase();
    list.appendChild(a);
  });
  document.getElementById('bf-via').textContent = 'VIA ' + (cat.via || '').toUpperCase() + ' · ' + new Date(newsData.updated * 1000).toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
}
let bfTyping = 0;
function openBriefing(manual) {
  const el = document.getElementById('briefing');
  if (el.classList.contains('show')) { if (manual) closeBriefing(); return; }
  closeStrip(false);
  const d = new Date();
  document.getElementById('bf-date').textContent = 'BRIEFING // ' + d.toLocaleDateString('pt-BR', { weekday: 'short', day: '2-digit', month: 'short' }).toUpperCase().replace(/\./g, '');
  const lines = BF_HELLO[currentMode] || BF_HELLO.bom;
  const hello = (currentMode === 'evil' ? '' : greetingPrefix() + '! ') + lines[Math.floor(Math.random() * lines.length)];
  const w = document.getElementById('w-temp').textContent, desc = document.getElementById('w-desc').textContent;
  document.getElementById('bf-sub').textContent = w && w !== '—' ? (document.getElementById('w-loc').textContent.split(',')[0] + ' · ' + w + ' · ' + desc).toUpperCase() : '';
  placeBriefing();
  el.classList.add('show');
  athenaSphere.burst();
  // a saudação aparece digitando
  const h2 = document.getElementById('bf-hello'); clearInterval(bfTyping); let i = 0;
  h2.innerHTML = '<span></span><i class="caret"></i>';
  const span = h2.firstChild;
  bfTyping = setInterval(() => { span.textContent = hello.slice(0, ++i); if (i >= hello.length) { clearInterval(bfTyping); setTimeout(() => h2.querySelector('.caret') && h2.querySelector('.caret').remove(), 1500); } }, liteOn ? 12 : 24);
  logLine('info', 'briefing de notícias aberto');
  loadNews(false);
}
/* ---------- boas-vindas: faixa de saudação + cartões de notícia saindo da esfera ---------- */
let stripTimer = 0, newsTimers = [], stripDismissed = false;
function placeStrip() {
  const el = document.getElementById('bf-strip'), lay = popupLayer.getBoundingClientRect();
  const w = Math.min(640, Math.max(300, lay.width - 32));
  el.style.width = w + 'px';
  el.style.left = (lay.left + (lay.width - w) / 2) + 'px';
  el.style.top = (lay.top + 12) + 'px';
  popupTopReserve = el.offsetHeight + 10;
}
function closeStrip(manual) {
  clearTimeout(stripTimer);
  document.getElementById('bf-strip').classList.remove('show');
  popupTopReserve = 0;
  // fechou no ✕: as notícias saem junto
  if (manual) {
    stripDismissed = true;
    newsTimers.forEach(clearTimeout); newsTimers = [];   // cartões que ainda iam aparecer
    document.querySelectorAll('.img-pop.news').forEach(c => removePopup(c));
  }
}
function typeInto(h2, text) {
  clearInterval(h2._typing); let i = 0;
  h2.innerHTML = '<span></span><i class="caret"></i>';
  const span = h2.firstChild;
  h2._typing = setInterval(() => {
    span.textContent = text.slice(0, ++i);
    if (i >= text.length) { clearInterval(h2._typing); setTimeout(() => { const c = h2.querySelector('.caret'); if (c) c.remove(); }, 1500); }
  }, liteOn ? 12 : 24);
}
function helloText() {
  const lines = BF_HELLO[currentMode] || BF_HELLO.bom;
  return (currentMode === 'evil' ? '' : greetingPrefix() + '! ') + lines[Math.floor(Math.random() * lines.length)];
}
function weatherLine() {
  const w = document.getElementById('w-temp').textContent, desc = document.getElementById('w-desc').textContent;
  return w && w !== '—' ? (document.getElementById('w-loc').textContent.split(',')[0] + ' · ' + w + ' · ' + desc).toUpperCase() : '';
}
// O Senhor já está usando a Athena (pediu algo há pouco, ou tem holograma/apresentação/cartão na tela):
// as notícias de boas-vindas não entram por cima. Elas continuam no botão do briefing.
function palcoOcupado(desde) {
  if (window.__fluidezTeste) return false;   // o teste de fluidez abre cartões de mentira de propósito
  const pedido = window.__ultimoPedido || 0;
  return pedido > desde || Date.now() - pedido < 30000 || Holo.active || (typeof Holo3D !== 'undefined' && Holo3D.active)
    || cards().some(c => !c.classList.contains('news'));
}
async function welcome() {
  const d = new Date();
  document.getElementById('st-date').textContent = 'BRIEFING // ' + d.toLocaleDateString('pt-BR', { weekday: 'short', day: '2-digit', month: 'short' }).toUpperCase().replace(/\./g, '');
  document.getElementById('st-sub').textContent = weatherLine() || 'CARREGANDO AS NOTÍCIAS...';
  placeStrip();
  stripDismissed = false;
  document.getElementById('bf-strip').classList.add('show');
  typeInto(document.getElementById('st-hello'), helloText());
  logLine('info', 'briefing: buscando os destaques do dia');
  athenaSphere.think();
  const tPedido = Date.now();
  try {
    const r = await fetch('/api/news/highlights');
    const data = await r.json();
    athenaSphere.burst();
    if (!data.items || !data.items.length) { logLine('err', 'briefing: notícias indisponíveis agora'); document.getElementById('st-sub').textContent = 'NOTÍCIAS INDISPONÍVEIS AGORA'; return; }
    logLine('ok', 'briefing: ' + data.items.length + ' destaques (' + data.items.filter(i => i.image).length + ' com foto)');
    if (stripDismissed) return;   // o Senhor já fechou as boas-vindas
    if (Holo.active || (typeof Holo3D !== 'undefined' && Holo3D.active)) { closeStrip(false); return; }
    if (palcoOcupado(tPedido)) { closeStrip(false); return; }   // o Senhor já pediu/abriu outra coisa (ISS, holograma…) enquanto as notícias carregavam: não cobre nem apaga   // uma apresentação (ou um holograma) já está na tela: as notícias ficam para depois
    placeStrip();
    showNewsPopups(data.items);
  } catch (e) {
    athenaSphere.idle();
    logLine('err', 'briefing: ' + e.message);
  }
  stripTimer = setTimeout(() => closeStrip(false), 45000);   // a faixa sai sozinha; os cartões ficam
}
// Formação das notícias: metade à esquerda e metade à direita da esfera, em arco.
// O tamanho dos cartões se ajusta ao espaço livre da tela.
function newsLayout(n) {
  const W = popupLayer.clientWidth, H = popupLayer.clientHeight, pad = 12, gap = 10;
  const lay = popupLayer.getBoundingClientRect();
  const orb = document.getElementById('orb-wrap').getBoundingClientRect();
  const ox = orb.left - lay.left + orb.width / 2;
  const orbR = orb.width * 0.46;
  const rows = Math.ceil(n / 2);
  const side = Math.min(ox - orbR - pad, W - ox - orbR - pad);       // espaço livre de cada lado
  const cw = Math.round(Math.max(170, Math.min(236, side - 16)));
  const top = pad + popupTopReserve, avail = H - top - pad;
  const ch = Math.floor((avail - gap * (rows - 1)) / rows);
  const imgH = Math.max(0, Math.min(124, ch - 130));                  // cabeçalho + título + rodapé ≈ 130 px
  const y0 = top + Math.max(0, (avail - rows * ch - gap * (rows - 1)) / 2);
  const spots = [];
  for (let i = 0; i < n; i++) {
    const right = i % 2 === 1, row = Math.floor(i / 2);
    const bow = rows > 2 && row === Math.floor(rows / 2) ? 22 : 0;     // a fileira do meio chega mais perto: arco
    const x = right ? Math.min(W - cw - pad, ox + orbR + 16 - bow) : Math.max(pad, ox - orbR - 16 - cw + bow);
    spots.push({ x, y: y0 + row * (ch + gap), cw, ch, imgH });
  }
  return spots;
}
function showNewsPopups(items) {
  clearPopups();
  const spots = newsLayout(items.length);
  newsTimers = [];
  const tNews = Date.now();
  items.forEach((it, i) => {
    const t = setTimeout(() => {
      if (palcoOcupado(tNews)) return;   // o Senhor pediu outra coisa no meio: os cartões que faltavam não aparecem
      const sp = spots[i], cw = sp.cw;
      const spot = { x: sp.x, y: sp.y };
      const label = 'NEWS_' + String(i + 1).padStart(2, '0');
      const card = document.createElement('div');
      card.className = 'img-pop news' + (it.image && sp.imgH >= 48 ? '' : ' noimg');
      card.style.left = spot.x + 'px'; card.style.top = spot.y + 'px'; card.style.width = cw + 'px';
      const img = { src: it.image || '', thumb: it.thumb || '', title: it.title, page: it.link, source: it.source };
      card._img = img; card._label = label;
      const openArticle = () => { const w = window.open(it.link, '_blank'); if (w) try { w.opener = null; } catch (_) {} };
      card._onClick = () => { Hab.ev('noticia', { categoria: it.cat_name, titulo: it.title }); return card.classList.contains('noimg') ? openArticle() : openLightbox(img, label + ' // ' + it.cat_name.toUpperCase()); };

      const head = document.createElement('div'); head.className = 'pop-head';
      const id = document.createElement('span'); id.className = 'pop-id'; id.textContent = '▸ ' + label;
      const cat = document.createElement('span'); cat.className = 'pop-cat'; cat.textContent = it.cat_name.toUpperCase();
      const close = document.createElement('button'); close.className = 'pop-close'; close.textContent = '×'; close.title = 'Fechar';
      close.onclick = (e) => { e.stopPropagation(); removePopup(card); };
      const right = document.createElement('span'); right.style.cssText = 'display:flex;gap:8px;align-items:center';
      right.append(cat, close);
      head.append(id, right);

      const view = document.createElement('div'); view.className = 'pop-view'; view.style.height = sp.imgH + 'px';
      const el = document.createElement('img'); el.alt = it.title; el.referrerPolicy = 'no-referrer';
      const scan = document.createElement('div'); scan.className = 'pop-scan';
      view.append(el, scan);
      const title = document.createElement('div'); title.className = 'pop-title'; title.textContent = it.title;
      const foot = document.createElement('div'); foot.className = 'pop-foot';
      const src = document.createElement('span'); src.className = 'pop-src'; src.textContent = (it.source || 'NOTÍCIA').toUpperCase();
      const when = document.createElement('span'); when.textContent = timeAgo(it.ts).toUpperCase();
      foot.append(src, when);

      if (it.image && sp.imgH >= 48) {
        let triedThumb = false;
        el.onload = () => card.classList.add('loaded');
        el.onerror = () => {
          if (!triedThumb && it.thumb && el.src !== it.thumb) { triedThumb = true; el.src = it.thumb; return; }
          card.classList.add('noimg'); updateLink(card);   // o site bloqueou a foto: fica só o texto
        };
        el.src = it.image;
      }
      card.append(head, view, title, foot);
      makeDraggable(card);
      popupLayer.appendChild(card);
      const line = document.createElementNS(SVGNS, 'line');
      const dot = document.createElementNS(SVGNS, 'circle'); dot.setAttribute('r', 2.5);
      linkSvg.append(line, dot);
      card._line = line; card._dot = dot;
      saveFrac(card); updateLink(card);
      requestAnimationFrame(() => card.classList.add('show'));
    }, 260 * i + 200);
    popupTimers.push(t); newsTimers.push(t);
  });
}

/* =====================================================================
   MAPA HOLOGRÁFICO: motor de mapa próprio (quadradinhos do mapa escuro da
   CARTO/OpenStreetMap), com zoom cinematográfico, arrastar e roda do mouse.
   ===================================================================== */
// Estilos do mapa: satélite real (Esri World Imagery + nomes e fronteiras) ou mapa escuro (CARTO)
const MAP_STYLES = {
  sat: { base: (z, x, y) => `https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/${z}/${y}/${x}`,
         labels: (z, x, y) => `https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/${z}/${y}/${x}`,
         max: 19, credit: '© ESRI · MAXAR' },
  // Mapa escuro (sem nomes + camada de nomes). Desde 2026 a CARTO exige chave gratuita (CARTO_KEY no .env).
  carto: { base: (z, x, y) => `https://basemaps.cartocdn.com/rastertiles/dark_nolabels/${z}/${x}/${y}.png?key=${CARTO_KEY}`,
           labels: (z, x, y) => `https://basemaps.cartocdn.com/rastertiles/dark_only_labels/${z}/${x}/${y}.png?key=${CARTO_KEY}`,
           max: 19, credit: '© OSM · © CARTO' },
  // Esri "Dark Gray Canvas": gratuito, sem chave
  esri: { base: (z, x, y) => `https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Base/MapServer/tile/${z}/${y}/${x}`,
          labels: (z, x, y) => `https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Reference/MapServer/tile/${z}/${y}/${x}`,
          max: 16, credit: '© ESRI · OSM' },
  // última reserva: OpenStreetMap padrão escurecido (os nomes já vêm no mapa)
  osm: { base: (z, x, y) => `https://tile.openstreetmap.org/${z}/${x}/${y}.png`, max: 19, credit: '© OPENSTREETMAP', invert: true },
};
// CARTO_KEY: vem do servidor (.env), no bloco de configuração do index.html
// ordem de preferência; se um provedor falhar, a Athena passa para o próximo sozinha
const MAP_CHAIN = (CARTO_KEY ? ['carto'] : []).concat(['esri', 'osm']);
let mapStyle = MAP_CHAIN[0];
// Nomes no mapa: auto = sem nomes de longe; ao aproximar eles surgem (brilho médio)
//                all  = sempre visíveis · off = nenhum
let mapLabels = 'auto';
try { mapLabels = localStorage.getItem('athena_map_labels') || 'auto'; if (mapLabels === 'on') mapLabels = 'all'; } catch (_) {}
const LABELS_START = 4.6;   // até este zoom: sem nomes (continentes e países inteiros)
const LABELS_FULL = 5.6;    // aqui os nomes já estão no brilho médio
const LABEL_OP_MID = 0.55;  // brilho médio
const LABEL_OP_NEAR = 0.7;  // brilho bem de perto (zoom 9+)
function labelOpacity(z) {
  if (mapLabels === 'off') return 0;
  if (mapLabels === 'all') return 0.85;
  if (z <= LABELS_START) return 0;
  if (z < LABELS_FULL) return LABEL_OP_MID * (z - LABELS_START) / (LABELS_FULL - LABELS_START);
  return Math.min(LABEL_OP_NEAR, LABEL_OP_MID + (z - LABELS_FULL) / (9 - LABELS_FULL) * (LABEL_OP_NEAR - LABEL_OP_MID));
}   // mapa escuro estilo HUD (para voltar o satélite: 'sat' e o botão .map-style)
