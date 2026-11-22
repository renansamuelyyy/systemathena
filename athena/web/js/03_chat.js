// Athena · conversa: anexos, busca na web, markdown, comandos, respostas ao vivo

/* ---------- anexos ---------- */
let pending = [];  // {key, name, id?, kind?, chars?, loading, error}
const attachBar = document.getElementById('attach-bar');

function renderChips() {
  attachBar.innerHTML = '';
  attachBar.classList.toggle('has', pending.length > 0);
  pending.forEach(p => {
    const chip = document.createElement('div');
    chip.className = 'chip' + (p.loading ? ' loading' : '') + (p.error ? ' error' : '');
    if (p.url && !p.error) { const th = document.createElement('img'); th.className = 'chip-th'; th.alt = ''; th.src = p.url; chip.appendChild(th); }
    const name = document.createElement('span'); name.className = 'chip-name'; name.textContent = p.name;
    const info = document.createElement('span'); info.className = 'chip-info';
    info.textContent = p.loading ? 'lendo...' : p.error ? p.error : p.kind === 'image' ? 'imagem' : (p.chars.toLocaleString('pt-BR') + ' car.' + (p.truncated ? ' (cortado)' : ''));
    const x = document.createElement('button'); x.textContent = '✕'; x.title = 'Remover';
    x.onclick = () => { pending = pending.filter(q => q !== p); renderChips(); try { Estudio.removido(p); } catch (_) {} };
    chip.append(name, info);
    if (p.kind === 'image' && p.id && !p.loading && !p.error) {   // reabre o editor de fotos
      const ed = document.createElement('button'); ed.className = 'chip-ed'; ed.title = 'Editar esta foto';
      ed.innerHTML = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13.5 6.5l4 4"/></svg>';
      ed.onclick = () => { try { Estudio.anexou(p); } catch (_) {} };
      chip.appendChild(ed);
    }
    chip.appendChild(x);
    attachBar.appendChild(chip);
  });
}

async function handleFiles(files) {
  for (const file of files) {
    const p = { key: Math.random(), name: file.name, loading: true, url: /^image\//.test(file.type) ? URL.createObjectURL(file) : '' };
    pending.push(p); renderChips();
    logLine('warn', 'lendo anexo: ' + file.name);
    try {
      const fd = new FormData(); fd.append('file', file);
      const res = await fetch('/api/upload', { method: 'POST', body: fd });
      const data = await res.json();
      if (data.error) throw new Error(data.error);
      Object.assign(p, data, { loading: false });
      logLine('ok', 'anexo pronto: ' + file.name + (data.kind === 'image' ? ' (imagem)' : ' (' + data.chars + ' caracteres)'));
      if (data.kind === 'image') { renderChips(); try { Estudio.anexou(p); } catch (_) {} }   // foto: abre o editor
    } catch (err) {
      p.loading = false; p.error = err.message || 'falha';
      logLine('err', 'anexo ' + file.name + ': ' + p.error);
    }
    renderChips();
  }
}

// arrastar arquivos para o painel da conversa
(function initDrop() {
  const convo = document.getElementById('convo');
  let depth = 0;
  convo.addEventListener('dragenter', (e) => { if (e.dataTransfer.types.includes('Files')) { depth++; convo.classList.add('drop-hover'); } });
  convo.addEventListener('dragleave', () => { depth = Math.max(0, depth - 1); if (!depth) convo.classList.remove('drop-hover'); });
  convo.addEventListener('dragover', (e) => e.preventDefault());
  convo.addEventListener('drop', (e) => {
    e.preventDefault(); depth = 0; convo.classList.remove('drop-hover');
    if (e.dataTransfer.files.length) handleFiles(e.dataTransfer.files);
  });
})();

/* ---------- busca na web (liga/desliga) ---------- */
let webOn = false;
function toggleWeb(force) {
  webOn = typeof force === 'boolean' ? force : !webOn;
  document.getElementById('web-btn').classList.toggle('on', webOn);
  document.getElementById('input').placeholder = webOn ? 'Pesquisar na web...' : 'Digite uma mensagem...';
  try { localStorage.setItem('athena_web', webOn ? '1' : '0'); } catch (_) {}
  if (window.__athenaBooted) logLine('info', 'busca na web ' + (webOn ? 'ATIVADA' : 'desativada'));
}
try { if (localStorage.getItem('athena_web') === '1') toggleWeb(true); } catch (_) {}

function addSources(bubble, sources) {
  if (!sources || !sources.length) return;
  const box = document.createElement('div'); box.className = 'sources';
  const t = document.createElement('div'); t.className = 'sources-title'; t.textContent = 'Fontes';
  box.appendChild(t);
  sources.forEach((s, i) => {
    if (!s.url) return;
    const a = document.createElement('a');
    a.href = s.url; a.target = '_blank'; a.rel = 'noopener noreferrer'; a.title = s.url;
    const n = document.createElement('b'); n.textContent = '[' + (i + 1) + ']';
    a.append(n, document.createTextNode(s.title || s.url));
    box.appendChild(a);
  });
  bubble.appendChild(box);
}

/* ---------- chat ---------- */
function nowTime() { return new Date().toLocaleTimeString('pt-BR', {hour:'2-digit', minute:'2-digit'}); }

/* ---------- markdown seguro (sem HTML vindo do modelo) ---------- */
function escHtml(t) {
  return t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;');
}
function mdInline(t, sources) {
  const keep = [];
  const stash = (html) => '\u0000' + (keep.push(html) - 1) + '\u0000';
  // código inline primeiro, para nada dentro dele virar formatação
  t = t.replace(/`([^`\n]+)`/g, (_, c) => stash('<code>' + c + '</code>'));
  // links [texto](https://...)
  t = t.replace(/\[([^\]\n]+)\]\((https?:\/\/[^\s)]+)\)/g, (_, txt, url) =>
    stash('<a href="' + url + '" target="_blank" rel="noopener noreferrer">' + txt + '</a>'));
  // citações [1] ou [1][3] -> link para a fonte
  if (sources && sources.length) {
    t = t.replace(/\[(\d{1,2})\]/g, (m, n) => {
      const src = sources[+n - 1];
      if (!src || !src.url) return m;
      return stash('<a class="cite" href="' + escHtml(src.url) + '" target="_blank" rel="noopener noreferrer" title="' + escHtml(src.title || src.url) + '">' + n + '</a>');
    });
  }
  // links soltos
  t = t.replace(/(^|[\s(])(https?:\/\/[^\s<)]+[^\s<).,;:!?])/g, (_, pre, url) =>
    pre + stash('<a href="' + url + '" target="_blank" rel="noopener noreferrer">' + url + '</a>'));
  t = t.replace(/\*\*\*([^*\n]+?)\*\*\*/g, '<strong><em>$1</em></strong>');
  t = t.replace(/\*\*([^*\n]+?)\*\*/g, '<strong>$1</strong>');
  t = t.replace(/__([^_\n]+?)__/g, '<strong>$1</strong>');
  t = t.replace(/(^|[^*\w])\*(?!\s)([^*\n]+?)(?<!\s)\*(?!\*)/g, '$1<em>$2</em>');
  t = t.replace(/(^|[^_\w])_(?!\s)([^_\n]+?)(?<!\s)_(?![_\w])/g, '$1<em>$2</em>');
  t = t.replace(/~~([^~\n]+?)~~/g, '<del>$1</del>');
  return t.replace(/\u0000(\d+)\u0000/g, (_, i) => keep[+i]);
}
function renderMarkdown(src, sources) {
  const blocks = [];
  // blocos de código ``` primeiro
  src = escHtml(src.replace(/\r\n/g, '\n')).replace(/```[^\n]*\n([\s\S]*?)```/g, (_, code) =>
    '\u0001' + (blocks.push('<pre><code>' + code.replace(/\n$/, '') + '</code></pre>') - 1) + '\u0001');
  const lines = src.split('\n');
  const out = [];
  let para = [], list = null;
  const flushPara = () => { if (para.length) { out.push('<p>' + para.map(l => mdInline(l, sources)).join('<br>') + '</p>'); para = []; } };
  const flushList = () => { if (list) { out.push('<' + list.tag + '>' + list.items.map(i => '<li>' + mdInline(i, sources) + '</li>').join('') + '</' + list.tag + '>'); list = null; } };
  const flush = () => { flushPara(); flushList(); };

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i], trimmed = line.trim();
    let m;
    if (/^\u0001\d+\u0001$/.test(trimmed)) { flush(); out.push(trimmed); continue; }
    if (!trimmed) { flush(); continue; }
    if ((m = trimmed.match(/^(#{1,4})\s+(.*)$/))) { flush(); out.push('<h' + m[1].length + '>' + mdInline(m[2], sources) + '</h' + m[1].length + '>'); continue; }
    if (/^(-{3,}|\*{3,}|_{3,})$/.test(trimmed)) { flush(); out.push('<hr>'); continue; }
    if (trimmed.startsWith('&gt;')) { flush(); out.push('<blockquote>' + mdInline(trimmed.replace(/^&gt;\s?/, ''), sources) + '</blockquote>'); continue; }
    // tabela: | a | b | seguida de |---|---|
    if (trimmed.startsWith('|') && i + 1 < lines.length && /^\|?\s*:?-{2,}/.test(lines[i + 1].trim())) {
      flush();
      const cells = (l) => l.trim().replace(/^\||\|$/g, '').split('|').map(c => mdInline(c.trim(), sources));
      let html = '<table><thead><tr>' + cells(line).map(c => '<th>' + c + '</th>').join('') + '</tr></thead><tbody>';
      i += 2;
      while (i < lines.length && lines[i].trim().startsWith('|')) { html += '<tr>' + cells(lines[i]).map(c => '<td>' + c + '</td>').join('') + '</tr>'; i++; }
      i--; out.push(html + '</tbody></table>'); continue;
    }
    if ((m = line.match(/^\s*[-*•+]\s+(.*)$/))) { flushPara(); if (!list || list.tag !== 'ul') { flushList(); list = { tag: 'ul', items: [] }; } list.items.push(m[1]); continue; }
    if ((m = line.match(/^\s*\d+[.)]\s+(.*)$/))) { flushPara(); if (!list || list.tag !== 'ol') { flushList(); list = { tag: 'ol', items: [] }; } list.items.push(m[1]); continue; }
    flushList(); para.push(trimmed);
  }
  flush();
  return out.join('').replace(/\u0001(\d+)\u0001/g, (_, i) => blocks[+i]);
}

function addBubble(role, text) {
  const wrap = document.createElement('div');
  wrap.className = 'msg ' + role + ' in' + (document.body.classList.contains('anon') ? ' anon' : '');
  const label = document.createElement('div');
  label.className = 'label';
  label.textContent = role === 'user' ? 'operador' : agentName;
  const b = document.createElement('div');
  b.className = 'bubble';
  b.textContent = text;
  const time = document.createElement('div');
  time.className = 'msg-time';
  time.textContent = nowTime();
  wrap.appendChild(label); wrap.appendChild(b); wrap.appendChild(time);
  chatEl.appendChild(wrap);
  chatEl.scrollTop = chatEl.scrollHeight;
  conversationLog.push(`[${time.textContent}] ${role === 'user' ? 'Operador' : agentName}: ${text}`);
  return b;
}

function addCommandBlocks(bubble, commands) {
  commands.forEach(cmd => {
    const block = document.createElement('div');
    block.className = 'cmd-block';
    const code = document.createElement('div');
    code.className = 'cmd-code';
    code.textContent = cmd;
    block.appendChild(code);
    const actions = document.createElement('div');
    actions.className = 'cmd-actions';
    const runBtn = document.createElement('button');
    runBtn.textContent = 'Executar';
    runBtn.onclick = () => runCommand(cmd, out);
    actions.appendChild(runBtn);
    const out = document.createElement('div');
    out.className = 'cmd-out';
    block.appendChild(actions); block.appendChild(out);
    bubble.appendChild(block);
  });
}

async function runCommand(cmd, outEl) {
  outEl.textContent = 'executando...';
  logLine('warn', '$ ' + shorten(cmd, 60));
  const res = await fetch('/execute', {
    method: 'POST', headers: {'Content-Type':'application/json'},
    body: JSON.stringify({command: cmd})
  });
  const data = await res.json();
  if (data.error) { outEl.textContent = 'erro: ' + data.error; logLine('err', 'comando falhou: ' + data.error); return; }
  logLine(data.returncode === 0 ? 'ok' : 'err', 'comando terminou (exit ' + data.returncode + ')');
  outEl.textContent = (data.stdout || '') + (data.stderr ? '\n' + data.stderr : '') + '\n(exit code ' + data.returncode + ')';
}

/* lê o fluxo "data: {...}" enviado por /chat/stream */
async function* readSSE(res) {
  const reader = res.body.getReader(), dec = new TextDecoder();
  let buf = '';
  for (;;) {
    const { value, done } = await reader.read();
    if (done) break;
    buf += dec.decode(value, { stream: true });
    let i;
    while ((i = buf.indexOf('\n\n')) >= 0) {
      const chunk = buf.slice(0, i); buf = buf.slice(i + 2);
      for (const line of chunk.split('\n')) {
        if (line.startsWith('data:')) { try { yield JSON.parse(line.slice(5).trim()); } catch (_) {} }
      }
    }
  }
}

/* Caixa de etapas + texto aparecendo aos poucos dentro de uma bolha */
function makeStreamView(bubble) {
  bubble.classList.add('md');
  bubble.innerHTML = '';
  const think = document.createElement('div'); think.className = 'think';
  think.innerHTML = '<div class="think-head"><span class="spin"></span><span class="think-title">Pensando</span><span class="think-time">0.0s</span></div><div class="think-lines"></div>';
  const answer = document.createElement('div'); answer.className = 'answer';
  // o texto que já tem bloco fechado (parágrafo, lista, código) vai para "firme" uma vez só; a cada quadro só o
  // pedaço que ainda está sendo escrito ("ponta") é refeito. Antes a resposta inteira era refeita 30x por segundo,
  // e numa pesquisa longa isso roubava o tempo da esfera (ela caía de quadros).
  const firme = document.createElement('div'), ponta = document.createElement('div');
  firme.className = 'answer-firme'; ponta.className = 'answer-ponta';
  answer.append(firme, ponta);
  bubble.append(think, answer);
  const lines = think.querySelector('.think-lines'), timeEl = think.querySelector('.think-time');
  const t0 = performance.now();
  const timer = setInterval(() => { timeEl.textContent = ((performance.now() - t0) / 1000).toFixed(1) + 's'; }, 100);

  const v = { text: '', shown: 0, finished: false, steps: 0, sources: null, raf: 0, last: 0, onDone: null, corte: 0 };
  v.step = (level, msg) => {
    lines.querySelectorAll('.now').forEach(e => e.classList.remove('now'));
    const d = document.createElement('div'); d.className = 'think-line now ' + level;
    const tag = document.createElement('b'); tag.textContent = level === 'warn' ? '! ' : level === 'err' ? '× ' : '▸ ';
    d.append(tag, document.createTextNode(msg));
    lines.appendChild(d); v.steps++;
    chatEl.scrollTop = chatEl.scrollHeight;
  };
  v.closeThink = (title) => {
    if (think.classList.contains('done')) return;
    clearInterval(timer);
    lines.querySelectorAll('.now').forEach(e => e.classList.remove('now'));
    think.classList.add('done', 'collapsed');
    think.querySelector('.think-title').textContent = title || ('✓ ' + v.steps + ' etapa' + (v.steps === 1 ? '' : 's'));
    think.querySelector('.think-head').onclick = () => think.classList.toggle('collapsed');
  };
  v.fail = (msg) => {
    clearInterval(timer); cancelAnimationFrame(v.raf);
    think.classList.add('done', 'error');
    think.querySelector('.think-title').textContent = '× erro';
    answer.textContent = 'Erro: ' + msg;
  };
  // revela o texto num ritmo suave, mesmo que ele chegue todo de uma vez
  const visible = (t) => { const k = t.indexOf('[['); return k >= 0 ? t.slice(0, k) : t; };  // esconde a linha [[IMAGEM: ...]]
  const tick = (now) => {
    v.raf = requestAnimationFrame(tick);
    if (now - v.last < 33) return;              // ~30 atualizações por segundo bastam para texto
    v.last = now;
    const target = visible(v.text);
    if (v.shown > target.length) v.shown = target.length;
    const remaining = target.length - v.shown;
    if (remaining > 0) v.shown += Math.max(3, Math.ceil(remaining * 0.12));
    v.shown = Math.min(v.shown, target.length);
    const typing = v.shown < target.length || !v.finished;
    const MARK = '\u2063';               // marcador invisível: vira o cursor no fim do texto
    const visto = target.slice(0, v.shown);
    if (!typing) {                        // pronto: uma passada inteira (com as fontes [1] já conhecidas)
      answer.innerHTML = renderMarkdown(visto.replace(/\s+$/, ''), v.sources);
      chatEl.scrollTop = chatEl.scrollHeight;
      cancelAnimationFrame(v.raf); v.onDone && v.onDone();
      return;
    }
    if (v.corte > visto.length || !answer.contains(firme)) {   // o texto voltou do zero (ela resolveu agir) ou foi trocado
      v.corte = 0; firme.innerHTML = ''; if (!answer.contains(firme)) { answer.innerHTML = ''; answer.append(firme, ponta); }
    }
    // último fim de bloco (linha em branco) fora de bloco de código: o que vem antes já não muda mais
    let corte = v.corte;
    for (let k = visto.indexOf('\n\n', v.corte); k >= 0; k = visto.indexOf('\n\n', k + 2)) {
      if (((visto.slice(v.corte, k).match(/```/g) || []).length & 1) === 0) corte = k + 2;   // no corte anterior não há código aberto
    }
    if (corte > v.corte) { firme.insertAdjacentHTML('beforeend', renderMarkdown(visto.slice(v.corte, corte), v.sources)); v.corte = corte; }
    ponta.innerHTML = renderMarkdown(visto.slice(v.corte).replace(/\s+$/, '') + MARK, v.sources).replace(MARK, '<span class="type-cursor"></span>');
    chatEl.scrollTop = chatEl.scrollHeight;
  };
  v.start = () => { if (!v.raf) v.raf = requestAnimationFrame(tick); };
  v.answer = answer;
  return v;
}

/* O que uma resposta (ou uma ação da IA) coloca na tela: player, abas, cartões, hologramas, tarefas.
   As ações da IA chegam ANTES do texto ficar pronto (evento "acao"): a música começa enquanto ela ainda responde. */
function aplicaVisual(bubble, data) {
  if (data.tagarela) { try { Tagarela.aplicar(data.tagarela); } catch (_) {} }
  if (data.sistema_energia) { try { Sistema.energia(data.sistema_energia); } catch (e) { logLine('err', 'sistema: ' + e.message); } }
  if (data.arquivo || data.arquivo_instalar) { try { Arquivos.resultado(bubble, data); } catch (e) { logLine('err', 'arquivo: ' + e.message); } }
  if (data.tor || data.tor_imgs || data.tor_ctl || data.tor_oferta || data.tor_fav || data.tor_dl) { try { Tor.resultado(bubble, data); } catch (e) { logLine('err', 'Tor: ' + e.message); } }
  handleMusic(bubble, data.music);
  if (data.gerente) addGerenteTag(bubble, data.gerente);
  if (data.confirm) addGerenteConfirm(bubble, data.confirm);
  if (data.ask) addAsk(bubble, data.ask);
  if (data.open) handleOpen(bubble, data.open);
  if (data.decide) setTimeout(() => runDecision(bubble, data.decide), 0);
  const otherVisual = data.map || data.iss || data.sats || data.quakes || data.flights || data.clima || data.decide || data.gps;
  if (data.body) Corpo.handle(data.body);
  else if (data.holo) HoloThing.handle(data.holo);
  else if (data.holo_layer) HoloThing.layer(data.holo_layer);
  else if (otherVisual && Holo3D.active) Holo3D.close(true);
  if (data.map) showMapPopup(data.map);
  else if (data.iss) showIssPopup(data.iss);
  else if (data.sats) showSatsPopup(data.sats);
  else if (data.quakes) showQuakesPopup(data.quakes);
  else if (data.flights) showFlights(data.flights, bubble);
  else if (data.gps) showGPS(data.gps);
  else if (data.clima) showClima(data.clima);
  else if (quakesCard && quakesCard.isConnected) quakesCard._resume();
  else if (issCard && issCard.isConnected) issResume();
  else if (satsCard && satsCard.isConnected) satsResume();
  else if (athenaSphere.state === 'earth') athenaSphere.earth(false);
  if (data.protocol === 'party_on') setParty(true);
  else if (data.protocol === 'party_off') setParty(false);
  else if (data.protocol === 'saver') setTimeout(() => enterSaver(), 1800);
  if (data.edit_locked) {
    const b = document.createElement('button'); b.className = 'open-chip evil-chip'; b.textContent = '⚠ ATIVAR MODO EVIL';
    b.onclick = () => { setMode('evil'); b.remove(); logLine('warn', 'modo Evil ativado: edição de fotos liberada; anexe a foto e peça de novo'); };
    bubble.appendChild(b);
  }
  if (data.tasks) renderTasks(data.tasks, true);
}
/* etiqueta discreta na resposta: o que a Athena fez de verdade (ou tentou e não conseguiu) */
function acoesTag(bubble, acoes) {
  (acoes || []).forEach(a => {
    const t = document.createElement('div'); t.className = 'a-tag' + (a.ok ? '' : ' falhou');
    t.innerHTML = (a.ok ? '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'
                        : '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round"><path d="M7 7l10 10M17 7L7 17"/></svg>')
      + '<b></b><i></i>';
    t.querySelector('b').textContent = a.ok ? 'FEITO' : 'NÃO DEU';
    t.querySelector('i').textContent = a.label || a.tool;
    t.title = a.ok ? 'Ação executada de verdade pela Athena' : 'A Athena tentou e não conseguiu';
    bubble.appendChild(t);
    t.animate([{ opacity: 0, transform: 'translate3d(0,6px,0) scale(.96)' }, { opacity: 1, transform: 'none' }], { duration: 380, easing: 'cubic-bezier(.16,1,.3,1)' });
  });
}

let nextExtra = null;   // campos extras para a próxima mensagem (botões do Gerente)
function sendQuick(text, extra) {
  const input = document.getElementById('input');
  input.value = text; nextExtra = extra || null;
  send({ preventDefault() {} });
}
async function send(e) {
  e.preventDefault();
  const extra = nextExtra || {}; nextExtra = null;
  const input = document.getElementById('input');
  const text = input.value.trim();
  if (pending.some(p => p.loading)) { setOrbStatus('Aguarde os anexos...', true); setTimeout(() => setOrbStatus('Pronta'), 1500); return; }
  const ready = pending.filter(p => p.id && !p.error);
  if (!text && !ready.length) return;
  input.value = '';
  pending = []; renderChips();
  try { Estudio.fechar(true); } catch (_) {}     // a mensagem leva a foto: o editor fecha

  const userBubble = addBubble('user', text || '(arquivos anexados)');
  if (ready.length) {
    const files = document.createElement('div'); files.className = 'bubble-files';
    ready.forEach(p => { const s = document.createElement('span'); s.textContent = '📎 ' + p.name; files.appendChild(s); });
    userBubble.parentElement.insertBefore(files, userBubble.nextSibling);
  }
  Holo.cancel(); Holo.stop(true);
  try { Voz.parar(); } catch (_) {}      // mensagem nova: a resposta anterior para de ser falada
  clearPopups(true);
  setOrbStatus('Pensando...', true);
  athenaSphere.think();
  logLine('info', 'mensagem recebida: "' + shorten(text || '(só anexos)') + '"' + (ready.length ? ' + ' + ready.length + ' anexo(s)' : ''));

  const bubble = addBubble('bot', '');
  const logIndex = conversationLog.length - 1;
  const view = makeStreamView(bubble);
  let started = false, finalData = null, acaoFeita = false;
  // a voz começa enquanto a resposta ainda chega (Configurações → Voz da Athena, ou o Modo conversa ligado)
  const emConversa = typeof Conversa !== 'undefined' && Conversa.ligado;
  const falarAgora = (() => { try { return !!Voz.cfg.falar_respostas || emConversa; } catch (_) { return false; } })();
  const tEnvio = performance.now();
  const fl = falarAgora ? Voz.fluxo({ t0: tEnvio, onPrimeira: (ms) => logLine('info', 'voz: começou a falar ' + (ms / 1000).toFixed(2) + ' s depois do envio') }) : null;

  const firstText = () => {
    if (started) return;
    started = true;
    view.closeThink();
    athenaSphere.burst();
    setOrbStatus('Respondendo...', true);
    view.start();
  };

  window.__ultimoPedido = Date.now();   // as notícias de boas-vindas não aparecem por cima do que o Senhor acabou de pedir
  try {
    const res = await fetch('/chat/stream', {
      method: 'POST', headers: {'Content-Type':'application/json'},
      body: JSON.stringify({ message: text, attachments: ready.map(p => p.id), web: webOn, mode: currentMode, player_active: musicActive(), music_source: musicSource, music_now: musicNow(), lite: liteOn, gerente: gerenteOn(), gps_here: gpsLoc(), gps_home: gpsLoc(), holo_on: HoloThing.kind, falar: falarAgora, anonimo: document.body.classList.contains('anon'), arquivo_atual: (() => { try { return Arquivos.atualId; } catch (_) { return ''; } })(), ...Modelo.corpo(), ...extra })
    });
    if (!res.ok || !res.body) {
      const d = await res.json().catch(() => ({}));
      const e = new Error(d.error || ('erro ' + res.status)); e.modelo = d.modelo; throw e;
    }
    for await (const ev of readSSE(res)) {
      if (ev.type === 'fala') {                  // a linha falada chega antes do texto: a voz já começa
        if (fl) fl.fala(ev.text, ev.novo, ev.fim);
      } else if (ev.type === 'step') {
        if (fl) fl.etapa(ev.label, ev.msg);
        if (ev.label === 'Escrevendo o arquivo') { try { Arquivos.etapa(ev); } catch (_) {} }
        view.step(ev.level, ev.msg);
        logLine(ev.level, ev.msg);
        if (ev.label && !started) setOrbStatus(ev.label + '...', true);
        if (ev.label === 'Localizando') athenaSphere.earth(true);
      } else if (ev.type === 'start') {
        view.step('ok', 'gerando resposta · ' + ev.provider + ' · ' + ev.model);
        logLine('ok', 'respondendo com ' + ev.provider + ' · ' + ev.model);
      } else if (ev.type === 'token') {
        firstText();
        view.text += ev.text;
        if (fl) fl.texto(ev.text);
      } else if (ev.type === 'reset') {          // ela ia falar e resolveu agir: o começo do texto sai da tela
        view.text = ''; view.shown = 0;
        if (fl) fl.reset();
      } else if (ev.type === 'acao') {           // a IA usou uma ferramenta: aplica já, sem esperar o texto
        acaoFeita = true;
        try { aplicaVisual(bubble, ev.result); } catch (e) { logLine('err', 'ação: ' + e.message); }
      } else if (ev.type === 'done') {
        finalData = ev.result;
        try { window.dispatchEvent(new CustomEvent('athena:resposta', { detail: String((ev.result && ev.result.reply) || '').slice(0, 400) })); } catch (_) {}
      } else if (ev.type === 'error') {
        const e = new Error(ev.msg); e.modelo = ev.modelo; throw e;
      }
    }
    if (!finalData) throw new Error('a conexão terminou sem resposta');
  } catch (err) {
    view.fail(err.message || 'sem conexão com o servidor local');
    if (err.modelo && err.modelo !== 'auto') Modelo.falhou(bubble, err.modelo, text);   // oferece voltar para o Automático
    athenaSphere.idle();
    setOrbStatus('Erro', true);
    logLine('err', err.message || 'sem conexão com o servidor local');
    conversationLog[logIndex] = conversationLog[logIndex].replace(/: $/, ': [erro] ' + (err.message || ''));
    return;
  }

  // resposta completa: o texto final (já sem a linha da imagem) é o que vale
  const data = finalData;
  view.sources = data.sources;
  view.text = data.reply || '';
  view.finished = true;
  firstText();            // respostas sem pedaços (ex: música) também aparecem digitando
  // Configurações → Voz da Athena → Falar as respostas: o que já veio falando termina; resposta pronta (comando local) fala inteira
  try { if (fl && fl.usado) fl.fim(); else Voz.resposta(data.fala || view.text, { ...data, forcarVoz: emConversa }); } catch (_) {}
  if (conversationLog[logIndex]) conversationLog[logIndex] = conversationLog[logIndex].replace(/: $/, ': ' + view.text);

  view.onDone = () => {
    const m = data.meta || {};
    logLine('ok', 'resposta de ' + (m.model || 'modelo') + ' em ' + (m.elapsed ?? '?') + 's');
    if (m.total_tokens != null) logLine('info', 'tokens: ' + m.prompt_tokens + ' entrada + ' + m.completion_tokens + ' saída = ' + m.total_tokens +
      (m.cached_tokens ? ' · ' + m.cached_tokens + ' do cache (não contam no limite)' : '') + (m.chamadas > 1 ? ' · ' + m.chamadas + ' chamadas' : ''));
    if (data.shell_commands && data.shell_commands.length) logLine('info', data.shell_commands.length + ' comando(s) de shell sugerido(s)' + (allowShell ? '' : ' (shell desabilitado)'));
    if (allowShell && data.shell_commands && data.shell_commands.length) addCommandBlocks(bubble, data.shell_commands);
    addSources(bubble, data.sources);
    if (!acaoFeita) aplicaVisual(bubble, data);
    else if (data.map) showMapPopup(data.map);
    acoesTag(bubble, data.acoes);
    if (data.memoria) Memoria.handle(bubble, data.memoria);
    { const R = { map: 'mapa', iss: 'ISS', sats: 'satélites', quakes: 'terremotos', flights: 'voos', gps: 'GPS', clima: 'clima', holo: 'holograma',
                  body: 'holograma do corpo', decide: 'decisões', music: 'música', tasks: 'tarefas', generated: 'gerar imagem', images: 'fotos' };
      Object.keys(R).forEach(k => { const v = data[k]; if (v && (!Array.isArray(v) || v.length)) Hab.ev('recurso', { nome: R[k] }); }); }
    if (data.music && data.music.action === 'next') setTimeout(() => Hab.loadBloq(), 400);
    if (data.music && data.music.gosto) logLine('ok', '🧠 escolhi do gosto do Senhor: ' + data.music.gosto.query);
    Memoria.afterChat(bubble, data);
    const gen = data.generated || [];
    if ((data.images && data.images.length) || gen.length) {
      if (data.images && data.images.length) logLine('info', 'exibindo ' + Math.min(6, data.images.length) + ' imagem(ns) ao redor da esfera');
      showImagePopups._bubble = bubble; showImagePopups(data.images, gen); showImagePopups._bubble = null;
    }
    chatEl.scrollTop = chatEl.scrollHeight;
    athenaSphere.idle();
    setOrbStatus('Pronta');
    loadStats();
    // Cérebro Athena: se a pergunta fica melhor no globo, o Diretor monta a cena
    const isLocal = /sem IA/.test((data.meta || {}).model || '');
    const busyVisual = data.body || data.holo || Holo3D.active || data.confirm || data.map || data.iss || data.sats || data.quakes || data.flights || data.clima || data.decide || data.gps || data.music || data.open || data.protocol ||
                       (data.generated && data.generated.length) || data.edit_locked;
    // "mostra isso no globo": usa a pergunta e a resposta anteriores como assunto
    let hq = text, ha = view.text || data.reply || '';
    if (/\b(?:mostra|mostrar|anima|visualiza|desenha)\b.{0,25}\b(?:isso|essa|esse|no globo|no mapa)\b/i.test(text) && text.split(/\s+/).length <= 8 && lastQA) {
      hq = lastQA.q + ' — o usuário pediu agora: "' + text + '"'; ha = lastQA.a;
    }
    if (!isLocal && !busyVisual && text) Holo.ask(hq, ha, data.sources || [], data.images || [], bubble);
    if (!isLocal && text) lastQA = { q: text, a: view.text || data.reply || '' };
  };
}

async function resetChat() {
  await fetch('/reset', {method: 'POST'});
  chatEl.innerHTML = '';
  conversationLog = [];
  logLine('info', 'nova sessão iniciada, histórico apagado');
  clearPopups();
  pending = []; renderChips();
  loadStats();
}

function extractConversation() {
  if (!conversationLog.length) return;
  const blob = new Blob([conversationLog.join('\n\n')], {type: 'text/plain'});
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url; a.download = 'conversa_' + agentName.toLowerCase() + '.txt';
  a.click();
  URL.revokeObjectURL(url);
  logLine('ok', 'conversa exportada (' + conversationLog.length + ' mensagens)');
}
