// Athena · relógio, uso do PC, clima, cotações, registro e esfera do topo

const chatEl = document.getElementById('chat');
// allowShell: vem do servidor (.env), no bloco de configuração do index.html
// agentName: vem do servidor (.env), no bloco de configuração do index.html
// weatherCity: vem do servidor (.env), no bloco de configuração do index.html
let conversationLog = [];

document.getElementById('brand-title').textContent = agentName.toUpperCase();
document.getElementById('orb-name').textContent = agentName.toUpperCase();
document.getElementById('settings-agent-name').textContent = agentName;

/* ---------- relógio ---------- */
function tickClock() {
  const now = new Date();
  document.getElementById('clock').textContent = now.toLocaleTimeString('pt-BR');
  document.getElementById('dateline').textContent = now.toLocaleDateString('pt-BR', {day:'2-digit', month:'long', year:'numeric'});
}
setInterval(tickClock, 1000); tickClock();

/* ---------- stats ---------- */
async function loadStats() {
  try {
    const res = await fetch('/api/stats');
    const d = await res.json();
    document.getElementById('cpu-val').textContent = d.cpu_percent + '%';
    setBar(document.getElementById('cpu-bar'), d.cpu_percent / 100, true);
    document.getElementById('cpu-mini').textContent = d.cpu_percent + '%';
    document.getElementById('ram-val').textContent = d.ram_percent + '%';
    setBar(document.getElementById('ram-bar'), d.ram_percent / 100, true);
    document.getElementById('ram-mini').textContent = d.ram_used_gb + 'G';
    document.getElementById('disk-mini').textContent = d.disk_used_gb + '/' + d.disk_total_gb + 'G';
    document.getElementById('cmd-val').textContent = d.commands;
    const h = Math.floor(d.uptime_seconds/3600).toString().padStart(2,'0');
    const m = Math.floor((d.uptime_seconds%3600)/60).toString().padStart(2,'0');
    const s = Math.floor(d.uptime_seconds%60).toString().padStart(2,'0');
    document.getElementById('uptime-val').textContent = `${h}:${m}:${s}`;
  } catch(e) {}
}
/* atualizações mais espaçadas quando você está parado */
let lastActivity = Date.now();
const IDLE_MS = 60 * 1000;
const isIdle = () => Date.now() - lastActivity > IDLE_MS;
const smartTimers = [];
function every(fn, activeMs, idleMs) {
  const t = { fn, activeMs, idleMs, last: Date.now() };
  smartTimers.push(t);
}
setInterval(() => {
  const idle = isIdle(), now = Date.now();
  smartTimers.forEach(t => { if (now - t.last >= (idle ? t.idleMs : t.activeMs)) { t.last = now; t.fn(); } });
}, 1000);
['mousemove', 'keydown', 'pointerdown', 'wheel', 'touchstart'].forEach(ev =>
  window.addEventListener(ev, () => {
    const wasIdle = isIdle();
    lastActivity = Date.now();
    if (wasIdle) loadStats();             // voltou: atualiza na hora
  }, { passive: true }));

loadStats(); every(loadStats, 4000, 20000);

/* ---------- clima ---------- */
async function loadWeather() {
  if (!weatherCity) {
    document.getElementById('w-desc').textContent = 'defina WEATHER_CITY no .env';
    document.getElementById('weather-pill').textContent = '—';
    return;
  }
  try {
    const res = await fetch('/api/weather');
    const d = await res.json();
    if (d.error) { document.getElementById('w-desc').textContent = d.error; return; }
    document.getElementById('w-temp').textContent = d.temp + '°C';
    document.getElementById('w-loc').textContent = d.city + (d.country ? ', ' + d.country : '');
    document.getElementById('w-icon').textContent = d.icon;
    document.getElementById('w-desc').textContent = d.description;
    document.getElementById('w-hum').textContent = d.humidity + '%';
    document.getElementById('w-wind').textContent = d.wind + ' km/h';
    document.getElementById('w-feels').textContent = d.feels_like + '°C';
    document.getElementById('weather-pill').textContent = `${d.icon} ${d.temp}°C ${d.city}`;
    window.__forecast = d.daily || [];
    renderForecast(d.daily || []);
  } catch(e) {
    document.getElementById('w-desc').textContent = 'falha ao buscar clima';
  }
}
function renderForecast(days) {
  const box = document.getElementById('w-forecast');
  box.innerHTML = '';
  box.style.display = days.length ? '' : 'none';
  const names = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'];
  days.slice(0, 7).forEach((d, i) => {
    const dt = new Date(d.date + 'T12:00:00');
    const el = document.createElement('div');
    el.className = 'fc-day' + (i === 0 ? ' today' : '');
    el.title = `${dt.toLocaleDateString('pt-BR', {weekday: 'long', day: '2-digit', month: '2-digit'})}: ${d.description}, ${d.min}° a ${d.max}°` +
               (d.rain != null ? `, ${d.rain}% de chance de chuva` : '');
    const parts = [
      ['fc-name', i === 0 ? 'Hoje' : names[dt.getDay()]],
      ['fc-icon', d.icon],
      ['fc-max', d.max + '°'],
      ['fc-min', d.min + '°'],
      ['fc-rain', d.rain ? d.rain + '%' : ''],
    ];
    parts.forEach(([cls, txt]) => { const s = document.createElement('div'); s.className = cls; s.textContent = txt; el.appendChild(s); });
    box.appendChild(el);
  });
}
loadWeather(); setInterval(loadWeather, 10*60*1000);

/* ---------- cotações ---------- */
function fmtBRL(v) {
  return 'R$ ' + v.toLocaleString('pt-BR', v >= 1000 ? {maximumFractionDigits: 0} : {minimumFractionDigits: 2, maximumFractionDigits: v < 1 ? 4 : 2});
}
function sparkline(values, up) {
  const NS = 'http://www.w3.org/2000/svg', w = 64, h = 26;
  const svg = document.createElementNS(NS, 'svg');
  svg.setAttribute('viewBox', `0 0 ${w} ${h}`); svg.classList.add('q-spark');
  if (!values || values.length < 2) return svg;
  const min = Math.min(...values), max = Math.max(...values), span = (max - min) || 1;
  const pts = values.map((v, i) => [i / (values.length - 1) * w, h - 2 - (v - min) / span * (h - 4)]);
  const d = pts.map((p, i) => (i ? 'L' : 'M') + p[0].toFixed(1) + ' ' + p[1].toFixed(1)).join(' ');
  const color = up ? 'var(--ok)' : 'var(--danger)';
  const area = document.createElementNS(NS, 'path');
  area.setAttribute('d', d + ` L${w} ${h} L0 ${h} Z`); area.classList.add('area'); area.style.fill = color;
  const line = document.createElementNS(NS, 'path');
  line.setAttribute('d', d); line.classList.add('line'); line.style.stroke = color;
  svg.append(area, line);
  return svg;
}
async function loadQuotes(force) {
  const list = document.getElementById('quotes-list');
  const foot = document.getElementById('quotes-foot');
  try {
    const res = await fetch('/api/quotes' + (force ? '?force=1' : ''));
    const d = await res.json();
    if (!d.items || !d.items.length) { foot.textContent = 'cotações indisponíveis no momento'; if (force) logLine('err', 'cotações indisponíveis'); return; }
    list.innerHTML = '';
    d.items.forEach(q => {
      const up = q.pct >= 0;
      const row = document.createElement('div'); row.className = 'quote-row';
      row.title = q.name + ' — fonte: ' + q.source;
      const left = document.createElement('div');
      const top = document.createElement('div'); top.className = 'q-top';
      const code = document.createElement('span'); code.className = 'q-code';
      const b = document.createElement('b'); b.textContent = q.code;
      code.append(b, document.createTextNode(q.name));
      const pct = document.createElement('span'); pct.className = 'q-pct ' + (up ? 'up' : 'down');
      pct.textContent = (up ? '▲ ' : '▼ ') + Math.abs(q.pct).toFixed(2).replace('.', ',') + '%';
      top.append(code, pct);
      const val = document.createElement('div'); val.className = 'q-val'; val.textContent = fmtBRL(q.value);
      left.append(top, val);
      row.append(left, sparkline(q.history, up));
      row.classList.add('clickable'); row.title = q.name + ' — toque para ver o gráfico detalhado';
      q.kind = q.kind || 'fx'; row.onclick = () => openQuoteChart(q);
      list.appendChild(row);
    });
    foot.textContent = 'atualizado às ' + new Date(d.updated * 1000).toLocaleTimeString('pt-BR', {hour: '2-digit', minute: '2-digit'});
    if (force) logLine('ok', 'cotações atualizadas');
  } catch (e) {
    foot.textContent = 'falha ao buscar cotações';
  }
}
/* ---------- gráfico grande das cotações (toque no mini gráfico) ---------- */
let qcState = null;
// formato conforme o tipo: reais (moedas e ações), pontos (Ibovespa) ou % (Selic, CDI, IPCA)
function qcFmt(v) {
  const k = qcState && qcState.q && qcState.q.kind;
  if (k === 'econ') return v.toFixed(2).replace('.', ',') + '%';
  if (k === 'index') return Math.round(v).toLocaleString('pt-BR') + ' pts';
  return fmtBRL(v);
}
function openQuoteChart(q) {
  let el = document.getElementById('qchart');
  if (!el) {
    el = document.createElement('div'); el.id = 'qchart';
    el.innerHTML = `<div class="qc-box">
      <div class="qc-head"><div class="qc-id"><b></b><span></span></div><div class="qc-now"><b></b><span></span></div>
        <div class="qc-tabs">${['1D', '7D', '30D', '90D', '1A'].map(p => `<button data-p="${p}">${p === '1D' ? '24H' : p}</button>`).join('')}</div>
        <button class="qc-x" title="Fechar (Esc)">✕</button></div>
      <div class="qc-chart"><canvas></canvas><div class="qc-tip"></div><div class="qc-load">CARREGANDO...</div></div>
      <div class="qc-stats"></div>
      <div class="qc-foot"><span class="qc-src"></span><span>passe o mouse (ou o dedo) no gráfico para ver cada ponto</span></div></div>`;
    document.body.appendChild(el);
    el.addEventListener('click', (e) => { if (e.target === el) closeQuoteChart(); });
    el.querySelector('.qc-x').onclick = closeQuoteChart;
    el.querySelectorAll('.qc-tabs button').forEach(b => b.onclick = () => loadQuoteChart(qcState.q, b.dataset.p));
    const cv = el.querySelector('canvas');
    const move = (e) => { if (!qcState || !qcState.d) return; const r = cv.getBoundingClientRect(); qcState.hx = e.clientX - r.left; qcState.hy = e.clientY - r.top; drawQuoteChart(); };
    cv.addEventListener('pointermove', move); cv.addEventListener('pointerdown', move);
    cv.addEventListener('pointerleave', () => { if (qcState) { qcState.hx = null; drawQuoteChart(); } });
    window.addEventListener('resize', () => { if (qcState && el.classList.contains('open')) drawQuoteChart(); });
  }
  qcState = { q, d: null, hx: null, anim: 0 };
  const up = (q.kind === 'econ' ? q.delta : q.pct) >= 0;
  el.querySelector('.qc-id b').textContent = q.code; el.querySelector('.qc-id span').textContent = q.name;
  el.querySelector('.qc-now b').textContent = qcFmt(q.value);
  el.querySelector('.qc-now span').textContent = q.kind === 'econ' ? (q.about || '').toUpperCase() + ' · ' + (q.date || '')
    : (up ? '▲ ' : '▼ ') + Math.abs(q.pct).toFixed(2).replace('.', ',') + '% HOJE' + (q.kind === 'stock' || q.kind === 'index' ? ' · B3, ~15 MIN DE ATRASO' : '');
  el.querySelector('.qc-now span').className = up ? 'up' : 'down';
  el.classList.add('open');
  loadQuoteChart(q, (() => { try { return localStorage.getItem('athena_qc_period') || '30D'; } catch (_) { return '30D'; } })());
}
function closeQuoteChart() { const el = document.getElementById('qchart'); if (el) el.classList.remove('open'); qcState = null; }
document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && qcState) closeQuoteChart(); });
async function loadQuoteChart(q, period) {
  const el = document.getElementById('qchart'); if (!el || !qcState) return;
  try { localStorage.setItem('athena_qc_period', period); } catch (_) {}
  el.querySelectorAll('.qc-tabs button').forEach(b => b.classList.toggle('on', b.dataset.p === period));
  el.querySelector('.qc-load').style.display = ''; el.querySelector('.qc-load').textContent = 'CARREGANDO...';
  const my = (qcState.req = (qcState.req || 0) + 1);
  try {
    const d = await (await fetch(`/api/quotes/history?code=${q.code}&kind=${q.kind || 'fx'}&period=${period}`)).json();
    if (!qcState || qcState.req !== my) return;
    if (d.error) { el.querySelector('.qc-load').textContent = 'SEM DADOS: ' + d.error.slice(0, 90); qcState.d = null; drawQuoteChart(); return; }
    qcState.d = d; qcState.anim = performance.now();
    el.querySelector('.qc-load').style.display = 'none';
    const crypto = q.code === 'BTC' || q.code === 'ETH', unit = (v) => qcFmt(v);
    const ch = d.change, cls = ch >= 0 ? 'up' : 'down';
    const label = { '1D': 'EM 24 H', '7D': 'EM 7 DIAS', '30D': 'EM 30 DIAS', '90D': 'EM 90 DIAS', '1A': 'EM 1 ANO' }[d.period];
    const when = (t) => new Date(t).toLocaleDateString('pt-BR', d.period === '1D' ? { hour: '2-digit', minute: '2-digit' } : { day: '2-digit', month: 'short' });
    const econ = q.kind === 'econ', pp = d.close - d.open;
    el.querySelector('.qc-stats').innerHTML = [
      econ ? ['VARIAÇÃO ' + label, `<b class="${pp >= 0 ? 'up' : 'down'}">${Math.abs(pp) < 1e-9 ? '=' : pp >= 0 ? '▲' : '▼'} ${Math.abs(pp).toFixed(2).replace('.', ',')} p.p.</b>`]
           : ['VARIAÇÃO ' + label, `<b class="${cls}">${ch >= 0 ? '▲' : '▼'} ${Math.abs(ch).toFixed(2).replace('.', ',')}%</b>`],
      ['ABERTURA', unit(d.open)], ['MÁXIMA', unit(d.high) + `<small>${when(d.high_t)}</small>`], ['MÍNIMA', unit(d.low) + `<small>${when(d.low_t)}</small>`],
      ['MÉDIA', unit(d.avg)], econ ? ['ÚLTIMO DADO', (q.date || '—')] : ['VOLATILIDADE', d.volatility.toFixed(2).replace('.', ',') + '%<small>por ' + (d.period === '1D' ? 'ponto' : (crypto || q.kind === 'stock' || q.kind === 'index') && ['7D', '30D'].includes(d.period) ? 'hora' : 'dia') + '</small>']
    ].map(([k, v]) => `<div><span>${k}</span><b>${v}</b></div>`).join('');
    el.querySelector('.qc-src').textContent = 'FONTE: ' + d.source.toUpperCase() + ' · ' + d.points.length + ' PONTOS';
    animQuoteChart();
  } catch (e) { if (qcState && qcState.req === my) el.querySelector('.qc-load').textContent = 'FALHA AO BUSCAR O HISTÓRICO'; }
}
function animQuoteChart() { if (!qcState) return; drawQuoteChart(); if (performance.now() - qcState.anim < 1100) requestAnimationFrame(animQuoteChart); }
function drawQuoteChart() {
  const el = document.getElementById('qchart'); if (!el || !qcState) return;
  const cv = el.querySelector('canvas'), box = cv.parentElement, W = box.clientWidth, H = box.clientHeight, dpr = Math.min(2, devicePixelRatio || 1);
  if (cv.width !== Math.round(W * dpr) || cv.height !== Math.round(H * dpr)) { cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr); }
  const x = cv.getContext('2d'); x.setTransform(dpr, 0, 0, dpr, 0, 0); x.clearRect(0, 0, W, H);
  const d = qcState.d, tip = el.querySelector('.qc-tip');
  if (!d) { tip.style.display = 'none'; return; }
  const pts = d.points, vols = d.volumes || [], hasVol = vols.length > 2, hasRange = pts[0].length > 3;
  const L = 76, R = 18, T = 18, B = hasVol ? 74 : 34, ph = H - T - B, pw = W - L - R;
  let lo = Math.min(...pts.map(p => hasRange ? p[3] : p[1])), hi = Math.max(...pts.map(p => hasRange ? p[2] : p[1]));
  const pad = (hi - lo) * 0.08 || hi * 0.01; lo -= pad; hi += pad;
  const t0 = pts[0][0], t1 = pts[pts.length - 1][0];
  const X = (t) => L + (t - t0) / Math.max(1, t1 - t0) * pw, Y = (v) => T + (1 - (v - lo) / (hi - lo)) * ph;
  const up = d.change >= 0, col = up ? '#3ddc84' : '#ff5c6c', acc = cssAccent();
  // grade e eixo dos valores
  x.font = "10px 'Share Tech Mono', monospace"; x.textBaseline = 'middle';
  for (let i = 0; i <= 5; i++) {
    const v = lo + (hi - lo) * i / 5, y = Y(v);
    x.strokeStyle = 'rgba(255,255,255,.06)'; x.lineWidth = 1; x.beginPath(); x.moveTo(L, y); x.lineTo(W - R, y); x.stroke();
    x.fillStyle = 'rgba(207,227,236,.6)'; x.textAlign = 'right'; x.fillText(qcFmt(v).replace('R$', '').trim(), L - 8, y);
  }
  // eixo do tempo: ~6 marcas com data/hora
  const span = t1 - t0, fmtT = (t) => { const dt = new Date(t);
    return d.period === '1D' ? dt.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' }) : d.period === '1A' ? dt.toLocaleDateString('pt-BR', { month: 'short', year: '2-digit' }) : dt.toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' }); };
  x.textAlign = 'center';
  for (let i = 0; i <= 6; i++) { const t = t0 + span * i / 6, xx = X(t);
    x.strokeStyle = 'rgba(255,255,255,.04)'; x.beginPath(); x.moveTo(xx, T); x.lineTo(xx, T + ph); x.stroke();
    x.fillStyle = 'rgba(207,227,236,.55)'; x.fillText(fmtT(t), xx, H - (hasVol ? 10 : 14)); }
  // volume (cripto): barrinhas embaixo
  if (hasVol) {
    const vmax = Math.max(...vols.map(v => v[1])), vh = 34, vy = H - 26, bw = Math.max(1, pw / vols.length * 0.7);
    vols.forEach(([t, v]) => { const xx = X(t); if (xx < L || xx > W - R) return; const h = v / vmax * vh;
      x.fillStyle = hexA(/^#[0-9a-f]{6}$/i.test(acc) ? acc : '#4fd8ff', 0.28); x.fillRect(xx - bw / 2, vy - h, bw, h); });
    x.fillStyle = 'rgba(207,227,236,.45)'; x.textAlign = 'left'; x.fillText('VOLUME', L + 4, H - 26 - vh + 6);
  }
  // animação de entrada: a linha "se desenha" da esquerda para a direita
  const prog = Math.min(1, (performance.now() - qcState.anim) / 1000), ease = 1 - Math.pow(1 - prog, 3), nShow = Math.max(2, Math.ceil(pts.length * ease));
  const sh = pts.slice(0, nShow);
  // faixa máxima–mínima do dia (quando a fonte tem)
  if (hasRange) {
    x.beginPath(); sh.forEach((p, i) => i ? x.lineTo(X(p[0]), Y(p[2])) : x.moveTo(X(p[0]), Y(p[2])));
    for (let i = sh.length - 1; i >= 0; i--) x.lineTo(X(sh[i][0]), Y(sh[i][3]));
    x.closePath(); x.fillStyle = hexA(col, 0.12); x.fill();
  }
  // linha de abertura (tracejada) e área: verde acima, vermelha abaixo
  const yo = Y(d.open);
  x.setLineDash([4, 4]); x.strokeStyle = 'rgba(255,255,255,.25)'; x.beginPath(); x.moveTo(L, yo); x.lineTo(W - R, yo); x.stroke(); x.setLineDash([]);
  x.fillStyle = 'rgba(207,227,236,.5)'; x.textAlign = 'left'; x.fillText('ABERTURA', L + 4, yo - 8);
  const area = (clipTop) => { x.save(); x.beginPath(); clipTop ? x.rect(L, T, pw, yo - T) : x.rect(L, yo, pw, T + ph - yo); x.clip();
    const g = x.createLinearGradient(0, clipTop ? T : T + ph, 0, yo); const c = clipTop ? '#3ddc84' : '#ff5c6c';
    g.addColorStop(0, hexA(c, 0.32)); g.addColorStop(1, hexA(c, 0.02));
    x.beginPath(); sh.forEach((p, i) => i ? x.lineTo(X(p[0]), Y(p[1])) : x.moveTo(X(p[0]), Y(p[1]))); x.lineTo(X(sh[sh.length - 1][0]), yo); x.lineTo(X(sh[0][0]), yo); x.closePath();
    x.fillStyle = g; x.fill(); x.restore(); };
  area(true); area(false);
  // a linha, com brilho, colorida por trecho (subindo/descendo em relação à abertura)
  x.lineJoin = 'round'; x.lineCap = 'round';
  for (const [w, a] of [[6, 0.15], [2.2, 1]]) {
    for (let i = 1; i < sh.length; i++) { const a0 = sh[i - 1], a1 = sh[i];
      x.strokeStyle = hexA(a1[1] >= d.open ? '#3ddc84' : '#ff5c6c', a); x.lineWidth = w;
      x.beginPath(); x.moveTo(X(a0[0]), Y(a0[1])); x.lineTo(X(a1[0]), Y(a1[1])); x.stroke(); }
  }
  // máxima e mínima marcadas
  if (prog >= 1) {
    for (const [v, t, lab, c] of [[d.high, d.high_t, 'MÁX', '#3ddc84'], [d.low, d.low_t, 'MÍN', '#ff5c6c']]) {
      const xx = X(t), yy = Y(v); x.fillStyle = c; x.beginPath(); x.arc(xx, yy, 4, 0, Math.PI * 2); x.fill();
      x.strokeStyle = '#fff'; x.lineWidth = 1.2; x.stroke();
      const txt = lab + ' ' + qcFmt(v); x.font = "600 10.5px 'Share Tech Mono', monospace"; const tw = x.measureText(txt).width;
      let bx = Math.min(W - R - tw - 10, Math.max(L + 2, xx - tw / 2 - 5)), by = lab === 'MÁX' ? yy - 24 : yy + 10; if (by < 2) by = yy + 10; if (by > H - B - 14) by = yy - 24;
      x.fillStyle = 'rgba(2,8,14,.85)'; x.fillRect(bx, by, tw + 10, 16); x.strokeStyle = c; x.lineWidth = 1; x.strokeRect(bx + .5, by + .5, tw + 9, 15);
      x.fillStyle = c; x.textAlign = 'left'; x.fillText(txt, bx + 5, by + 8.5);
    }
    // ponto atual pulsando
    const last = pts[pts.length - 1], lx = X(last[0]), ly = Y(last[1]), ph2 = (performance.now() / 1000) % 1.4 / 1.4;
    x.fillStyle = col; x.beginPath(); x.arc(lx, ly, 4.5, 0, Math.PI * 2); x.fill();
    x.strokeStyle = col; x.globalAlpha = 1 - ph2; x.beginPath(); x.arc(lx, ly, 4.5 + ph2 * 12, 0, Math.PI * 2); x.stroke(); x.globalAlpha = 1;
  }
  // mira do mouse: linha vertical + horizontal + caixinha com data, valor e variação
  if (qcState.hx != null && qcState.hx >= L && qcState.hx <= W - R && prog >= 1) {
    const tq = t0 + (qcState.hx - L) / pw * span; let best = 0;
    for (let i = 1; i < pts.length; i++) if (Math.abs(pts[i][0] - tq) < Math.abs(pts[best][0] - tq)) best = i;
    const p = pts[best], xx = X(p[0]), yy = Y(p[1]);
    x.strokeStyle = 'rgba(255,255,255,.35)'; x.setLineDash([3, 3]); x.beginPath(); x.moveTo(xx, T); x.lineTo(xx, T + ph); x.moveTo(L, yy); x.lineTo(W - R, yy); x.stroke(); x.setLineDash([]);
    x.fillStyle = '#fff'; x.beginPath(); x.arc(xx, yy, 4.5, 0, Math.PI * 2); x.fill(); x.strokeStyle = p[1] >= d.open ? '#3ddc84' : '#ff5c6c'; x.lineWidth = 2; x.stroke();
    x.fillStyle = 'rgba(2,8,14,.9)'; x.fillRect(0, yy - 9, L - 4, 18); x.fillStyle = '#fff'; x.textAlign = 'right'; x.font = "600 10px 'Share Tech Mono', monospace"; x.fillText(qcFmt(p[1]).replace('R$', '').trim(), L - 8, yy);
    const chg = (p[1] / d.open - 1) * 100, dt = new Date(p[0]);
    tip.style.display = 'block';
    const chgTxt = qcState.q.kind === 'econ' ? `${p[1] - d.open >= 0 ? '▲' : '▼'} ${Math.abs(p[1] - d.open).toFixed(2).replace('.', ',')} p.p. desde o início` : null;
    tip.innerHTML = `<small>${dt.toLocaleDateString('pt-BR', { weekday: 'short', day: '2-digit', month: 'short', year: d.period === '1A' ? 'numeric' : undefined })}${d.period === '1D' || (d.period === '7D' && pts.length > 30) ? ' · ' + dt.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' }) : ''}</small>
      <b>${qcFmt(p[1])}</b><span class="${chg >= 0 ? 'up' : 'down'}">${chgTxt || ((chg >= 0 ? '▲' : '▼') + ' ' + Math.abs(chg).toFixed(2).replace('.', ',') + '% desde a abertura')}</span>` + (p.length > 3 ? `<em>máx ${qcFmt(p[2])} · mín ${qcFmt(p[3])}</em>` : '');
    const tw = tip.offsetWidth; tip.style.left = (xx + 14 + tw > W ? xx - tw - 14 : xx + 14) + 'px'; tip.style.top = Math.max(4, Math.min(H - tip.offsetHeight - 4, yy - tip.offsetHeight / 2)) + 'px';
  } else tip.style.display = 'none';
  if (prog >= 1 && qcState && !qcState.pulse) { qcState.pulse = true; const loop = () => { if (!qcState || !qcState.d) return; if (qcState.hx == null) drawQuoteChart(); setTimeout(() => requestAnimationFrame(loop), 50); }; loop(); }
}

// ---------- abas das cotações: moedas · bolsa · economia
const DEF_STOCKS = ['PETR4', 'VALE3', 'ITUB4', 'BBAS3', 'CXSE3'];
const STOCK_HINTS = ['PETR4', 'PETR3', 'VALE3', 'ITUB4', 'BBAS3', 'BBDC4', 'CXSE3', 'ABEV3', 'WEGE3', 'MGLU3', 'B3SA3', 'ELET3', 'SUZB3', 'RENT3', 'BPAC11', 'EMBR3', 'JBSS3', 'RADL3', 'LREN3', 'SANB11', 'NTCO3', 'AZUL4', 'GOLL4', 'PRIO3'];
const myStocks = () => { try { const v = JSON.parse(localStorage.getItem('athena_stocks') || 'null'); return Array.isArray(v) ? v : DEF_STOCKS.slice(); } catch (_) { return DEF_STOCKS.slice(); } };
const saveStocks = (l) => { try { localStorage.setItem('athena_stocks', JSON.stringify(l)); } catch (_) {} };
let qTab = (() => { try { return localStorage.getItem('athena_qtab') || 'fx'; } catch (_) { return 'fx'; } })();
function setQTab(t) {
  qTab = t; try { localStorage.setItem('athena_qtab', t); } catch (_) {}
  document.querySelectorAll('.q-tabs button').forEach(b => b.classList.toggle('on', b.dataset.t === t));
  document.getElementById('quotes-list').style.display = t === 'fx' ? '' : 'none';
  document.getElementById('stocks-list').style.display = t === 'b3' ? '' : 'none';
  document.getElementById('econ-list').style.display = t === 'econ' ? '' : 'none';
  if (t === 'b3') loadStocks(); else if (t === 'econ') loadEconomy(); else loadQuotes();
}
document.querySelectorAll('.q-tabs button').forEach(b => b.onclick = () => setQTab(b.dataset.t));
function quoteRow(q, opts = {}) {
  const up = (q.kind === 'econ' ? q.delta : q.pct) >= 0;
  const row = document.createElement('div'); row.className = 'quote-row clickable' + (q.kind === 'index' ? ' ibov' : '');
  const left = document.createElement('div'), top = document.createElement('div'); top.className = 'q-top';
  const code = document.createElement('span'); code.className = 'q-code';
  const b = document.createElement('b'); b.textContent = q.kind === 'index' ? '🇧🇷 IBOV' : q.code; code.append(b, document.createTextNode(q.name));
  const pct = document.createElement('span'); pct.className = 'q-pct ' + (up ? 'up' : 'down');
  if (q.kind === 'econ') { pct.className = 'q-pct ' + (Math.abs(q.delta) < 1e-9 ? '' : up ? 'up' : 'down'); pct.textContent = Math.abs(q.delta) < 1e-9 ? '= ' + q.date : (up ? '▲ ' : '▼ ') + Math.abs(q.delta).toFixed(2).replace('.', ',') + ' p.p.'; }
  else pct.textContent = (up ? '▲ ' : '▼ ') + Math.abs(q.pct).toFixed(2).replace('.', ',') + '%';
  top.append(code, pct);
  const val = document.createElement('div'); val.className = 'q-val';
  if (q.kind === 'econ') { val.textContent = q.value.toFixed(2).replace('.', ','); const u = document.createElement('span'); u.className = 'q-unit'; u.textContent = q.unit; val.appendChild(u); }
  else val.textContent = q.kind === 'index' ? Math.round(q.value).toLocaleString('pt-BR') + ' pts' : fmtBRL(q.value);
  left.append(top, val);
  if (q.about) { const ab = document.createElement('div'); ab.className = 'q-about'; ab.textContent = q.about; left.appendChild(ab); }
  const sp = sparkline(q.history, q.kind === 'econ' ? true : up); if (q.kind === 'econ') sp.style.color = 'var(--accent)';
  row.append(left, sp);
  row.title = q.name + ' — toque para ver o gráfico detalhado · fonte: ' + q.source;
  row.onclick = () => openQuoteChart(q);
  if (opts.del) { const x = document.createElement('button'); x.className = 'q-del'; x.textContent = '×'; x.title = 'Tirar do painel';
    x.onclick = (e) => { e.stopPropagation(); saveStocks(myStocks().filter(c => c !== q.code)); loadStocks(); }; row.appendChild(x); }
  return row;
}
async function loadStocks(force) {
  const box = document.getElementById('stocks-list'), foot = document.getElementById('quotes-foot');
  if (!box.children.length) box.innerHTML = '<div class="q-foot" style="text-align:left">carregando a Bolsa...</div>';
  try {
    const d = await (await fetch('/api/stocks?symbols=' + ['IBOV', ...myStocks()].join(','))).json();
    if (qTab !== 'b3') return;
    box.innerHTML = '';
    (d.items || []).forEach(q => box.appendChild(quoteRow(q, { del: q.kind !== 'index' })));
    if (!(d.items || []).length) box.innerHTML = '<div class="q-foot" style="text-align:left">Bolsa indisponível agora</div>';
    const add = document.createElement('div'); add.className = 'q-add';
    add.innerHTML = '<input list="stock-hints" maxlength="8" placeholder="+ ação (ex.: WEGE3)"><button title="Adicionar">+</button><datalist id="stock-hints">' + STOCK_HINTS.map(c => `<option value="${c}">`).join('') + '</datalist>';
    const go = () => { const v = add.querySelector('input').value.trim().toUpperCase().replace(/\.SA$/, ''); if (!/^[A-Z]{4}\d{1,2}$/.test(v)) { add.querySelector('input').style.borderColor = 'var(--danger)'; return; }
      const l = myStocks(); if (!l.includes(v)) { l.push(v); saveStocks(l); logLine('ok', 'bolsa: ' + v + ' adicionada ao painel'); } loadStocks(); };
    add.querySelector('button').onclick = go; add.querySelector('input').onkeydown = (e) => { if (e.key === 'Enter') go(); };
    box.appendChild(add);
    (d.errors || []).forEach(er => logLine('warn', 'bolsa: ' + er));
    foot.textContent = 'B3 · ~15 min de atraso · ' + new Date(d.updated * 1000).toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
  } catch (_) { box.innerHTML = '<div class="q-foot" style="text-align:left">falha ao buscar a Bolsa</div>'; }
}
async function loadEconomy(force) {
  const box = document.getElementById('econ-list'), foot = document.getElementById('quotes-foot');
  if (!box.children.length) box.innerHTML = '<div class="q-foot" style="text-align:left">carregando...</div>';
  try {
    const d = await (await fetch('/api/economy' + (force ? '?force=1' : ''))).json();
    if (qTab !== 'econ') return;
    box.innerHTML = ''; (d.items || []).forEach(q => box.appendChild(quoteRow(q)));
    if (!(d.items || []).length) box.innerHTML = '<div class="q-foot" style="text-align:left">Banco Central indisponível agora</div>';
    foot.textContent = 'Banco Central · ' + new Date(d.updated * 1000).toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
  } catch (_) { box.innerHTML = '<div class="q-foot" style="text-align:left">falha ao buscar os indicadores</div>'; }
}
setTimeout(() => setQTab(qTab), 0);
every(() => { if (qTab === 'b3') loadStocks(); }, 2 * 60 * 1000, 6 * 60 * 1000);
loadQuotes(); every(loadQuotes, 2*60*1000, 6*60*1000);

/* ---------- log de atividade (estilo terminal) ---------- */
const logEl = document.getElementById('activity-log');
const TAGS = { info: '[INFO]', ok: '[ OK ]', warn: '[WAIT]', err: '[ERRO]' };
function logLine(type, msg) {
  const cursor = document.getElementById('log-cursor-line');
  const line = document.createElement('div');
  line.className = 'log-line ' + type;
  const t = new Date().toLocaleTimeString('pt-BR');
  line.innerHTML = '<span class="log-time"></span><span class="log-tag"></span><span class="log-msg"></span>';
  line.children[0].textContent = t;
  line.children[1].textContent = TAGS[type] || '[ -- ]';
  line.children[2].textContent = msg;
  logEl.insertBefore(line, cursor);
  while (logEl.children.length > 201) logEl.removeChild(logEl.firstChild);
  logEl.scrollTop = logEl.scrollHeight;
}
function clearLog() {
  [...logEl.querySelectorAll('.log-line:not(#log-cursor-line)')].forEach(n => n.remove());
  logLine('info', 'log limpo');
}
function shorten(t, n = 48) { t = t.replace(/\s+/g, ' ').trim(); return t.length > n ? t.slice(0, n) + '…' : t; }

/* ---------- microfone ----------
   Grava a sua voz, percebe sozinho quando você parou de falar, manda o áudio
   para o servidor (Whisper do Groq) e envia o texto como mensagem.
   Sem chave do Groq, usa o reconhecimento do próprio navegador (Chrome/Edge). */
const V = { state: 'off', stream: null, rec: null, chunks: [], ctx: null, raf: 0, ducked: null, groq: null, cancel: false };
let voiceAuto = true;
try { voiceAuto = localStorage.getItem('athena_voice_auto') !== '0'; } catch (_) {}
function setVoiceAuto(on) {
  voiceAuto = on;
  try { localStorage.setItem('athena_voice_auto', on ? '1' : '0'); } catch (_) {}
  document.getElementById('sw-voice-auto').classList.toggle('on', on);
}
async function voiceEngine() {
  if (V.groq === null) {
    try { V.groq = (await (await fetch('/api/transcribe')).json()).enabled; } catch (_) { V.groq = false; }
    const el = document.getElementById('voice-engine');
    if (el) el.textContent = V.groq ? 'Transcrição: Whisper (Groq) — funciona em qualquer navegador.'
                                    : 'Transcrição: navegador (só Chrome/Edge). Coloque GROQ_API_KEY no .env para usar o Whisper.';
  }
  return V.groq;
}
function micUI(state, hint) {
  V.state = state;
  const btn = document.getElementById('mic-btn');
  btn.classList.toggle('active', state === 'listening');
  btn.classList.toggle('busy', state === 'working');
  document.getElementById('mic-hint').textContent = hint || '';
  if (state === 'listening') setOrbStatus('Ouvindo...', true);
  else if (state === 'working') setOrbStatus('Transcrevendo...', true);
  else setOrbStatus('Pronta');
}
// abaixa a música enquanto você fala (para o microfone não ouvir a música)
function duckMusic(on) {
  if (typeof M === 'undefined' || !M.yt) return;
  try {
    if (on && V.ducked === null) { V.ducked = M.volume; M.yt.setVolume(Math.round(M.volume * 0.15)); }
    else if (!on && V.ducked !== null) { M.yt.setVolume(V.ducked); V.ducked = null; }
  } catch (_) {}
}
function finishVoice(text) {
  text = (text || '').trim();
  if (!text) { micUI('off', 'NÃO ENTENDI, TENTE DE NOVO'); setTimeout(() => { if (V.state === 'off') micUI('off'); }, 2500); return; }
  logLine('ok', 'voz: "' + shorten(text, 70) + '"');
  micUI('off');
  const input = document.getElementById('input');
  if (voiceAuto) { input.value = text; send(new Event('submit')); }
  else { input.value = (input.value ? input.value + ' ' : '') + text; input.focus(); }
}

async function toggleMic() {
  if (typeof Conversa !== 'undefined' && Conversa.ligado) { Conversa.desligar(); return; }   // o microfone já está aberto no Modo conversa
  if (V.state === 'listening') { stopListening(false); return; }   // clicou de novo: envia o que já ouviu
  try { Voz.parar(); } catch (_) {}                                  // o Senhor vai falar: ela se cala
  if (V.state === 'working') return;
  if (await voiceEngine()) startRecording(); else startBrowserSpeech();
}
function stopListening(cancel) {
  V.cancel = cancel;
  if (V.rec && V.rec.state !== 'inactive') V.rec.stop();
  if (V.web) { cancel ? V.web.abort() : V.web.stop(); }
}

async function startRecording() {
  if (!navigator.mediaDevices || !window.MediaRecorder) { startBrowserSpeech(); return; }
  try {
    V.stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true } });
  } catch (e) {
    const why = e.name === 'NotAllowedError' ? 'permissão negada (clique no cadeado da barra de endereço e libere o microfone)'
              : e.name === 'NotFoundError' ? 'nenhum microfone encontrado' : e.message;
    logLine('err', 'microfone: ' + why); micUI('off', 'SEM ACESSO AO MICROFONE'); return;
  }
  const mime = ['audio/webm;codecs=opus', 'audio/webm', 'audio/ogg;codecs=opus', 'audio/mp4'].find(t => MediaRecorder.isTypeSupported(t)) || '';
  V.rec = new MediaRecorder(V.stream, mime ? { mimeType: mime } : undefined);
  V.chunks = []; V.cancel = false;
  V.rec.ondataavailable = (e) => { if (e.data.size) V.chunks.push(e.data); };
  V.rec.onstop = onRecordingStop;

  // medidor de volume: detecta fala e silêncio
  V.ctx = new (window.AudioContext || window.webkitAudioContext)();
  const src = V.ctx.createMediaStreamSource(V.stream);
  const an = V.ctx.createAnalyser(); an.fftSize = 1024; src.connect(an);
  const buf = new Float32Array(an.fftSize);
  const t0 = performance.now();
  let floor = 0.01, spoke = false, lastVoice = t0, level = 0;
  const btn = document.getElementById('mic-btn');
  const tick = () => {
    if (V.state !== 'listening') return;
    an.getFloatTimeDomainData(buf);
    let sum = 0; for (let i = 0; i < buf.length; i++) sum += buf[i] * buf[i];
    const rms = Math.sqrt(sum / buf.length), now = performance.now();
    if (now - t0 < 350) floor = Math.max(floor, rms);              // mede o ruído do ambiente
    const loud = rms > Math.max(0.018, floor * 2.6);
    if (loud) { lastVoice = now; if (!spoke && now - t0 > 350) { spoke = true; micUI('listening', 'OUVINDO · CLIQUE PARA ENVIAR'); } }
    level += ((loud ? Math.min(1, rms * 9) : 0) - level) * 0.35;
    btn.style.setProperty('--lvl', level.toFixed(3));
    athenaSphere.listen(level);
    if (spoke && now - lastVoice > 1300) { stopListening(false); return; }          // parou de falar
    if (!spoke && now - t0 > 7000) { stopListening(true); logLine('warn', 'microfone: não ouvi nada'); return; }
    if (now - t0 > 30000) { stopListening(false); return; }                         // no máximo 30 s
    V.raf = requestAnimationFrame(tick);
  };
  V.rec.start(250);
  duckMusic(true);
  micUI('listening', 'PODE FALAR...');
  logLine('info', 'microfone ativado, ouvindo...');
  V.raf = requestAnimationFrame(tick);
}

async function onRecordingStop() {
  cancelAnimationFrame(V.raf);
  athenaSphere.listen(0);
  document.getElementById('mic-btn').style.setProperty('--lvl', 0);
  if (V.stream) V.stream.getTracks().forEach(t => t.stop());
  if (V.ctx) V.ctx.close().catch(() => {});
  V.stream = null; V.ctx = null;
  duckMusic(false);
  if (V.cancel || !V.chunks.length) { micUI('off'); return; }
  micUI('working', 'TRANSCREVENDO...');
  const blob = new Blob(V.chunks, { type: V.rec.mimeType || 'audio/webm' });
  const fd = new FormData(); fd.append('audio', blob, 'voz');
  const t0 = performance.now();
  try {
    const r = await fetch('/api/transcribe', { method: 'POST', body: fd });
    const data = await r.json();
    if (!r.ok) {
      if (data.fallback) { V.groq = false; micUI('off'); startBrowserSpeech(); return; }
      throw new Error(data.error || ('HTTP ' + r.status));
    }
    logLine('info', 'transcrito em ' + ((performance.now() - t0) / 1000).toFixed(1) + 's (Whisper)');
    finishVoice(data.text);
  } catch (e) {
    logLine('err', 'transcrição: ' + e.message);
    micUI('off', 'ERRO NA TRANSCRIÇÃO');
  }
}

/* reserva: reconhecimento do próprio navegador */
function startBrowserSpeech() {
  const SpeechRec = window.SpeechRecognition || window.webkitSpeechRecognition;
  if (!SpeechRec) {
    logLine('err', 'microfone: este navegador não reconhece voz; use Chrome/Edge ou coloque GROQ_API_KEY no .env');
    micUI('off', 'VOZ NÃO SUPORTADA AQUI'); return;
  }
  const rec = new SpeechRec(); V.web = rec;
  rec.lang = 'pt-BR'; rec.continuous = false; rec.interimResults = true;
  let finalText = '';
  rec.onstart = () => { duckMusic(true); micUI('listening', 'PODE FALAR...'); logLine('info', 'microfone ativado (navegador), ouvindo...'); };
  rec.onresult = (e) => {
    let interim = '';
    for (let i = e.resultIndex; i < e.results.length; i++) {
      if (e.results[i].isFinal) finalText += e.results[i][0].transcript; else interim += e.results[i][0].transcript;
    }
    document.getElementById('mic-hint').textContent = shorten((finalText + interim).toUpperCase(), 46);
  };
  rec.onerror = (ev) => {
    const why = { 'not-allowed': 'permissão negada', 'no-speech': 'não ouvi nada', network: 'sem internet para o reconhecimento',
                  'audio-capture': 'nenhum microfone encontrado' }[ev.error] || ev.error;
    logLine('err', 'microfone: ' + why);
  };
  rec.onend = () => { V.web = null; duckMusic(false); if (V.state === 'listening') finishVoice(finalText); };
  rec.start();
}

// atalho: Ctrl+Espaço liga/desliga o microfone
document.addEventListener('keydown', (e) => {
  if (e.ctrlKey && !e.shiftKey && e.code === 'Space') { e.preventDefault(); toggleMic(); }
  if (e.key === 'Escape' && V.state === 'listening') stopListening(true);
});
setTimeout(() => { setVoiceAuto(voiceAuto); voiceEngine(); }, 0);
function focusInput() { document.getElementById('input').focus(); }

/* ---------- orb status ---------- */
function setOrbStatus(text, busy) {
  const el = document.getElementById('orb-status');
  el.textContent = text;
  el.classList.toggle('busy', !!busy);
  sphereBusy = !!busy;
}

// barras de progresso (usadas pelo uso do PC e pelos cartões)
// Barras de progresso movidas por transform (a placa de vídeo faz o trabalho, sem recalcular a página).
// pista=true: barra com cantos redondos que "sai" da esquerda (translateX); senão estica (scaleX).
function setBar(el, f, pista) {
  if (!el) return;
  f = Math.max(0, Math.min(1, +f || 0));
  el.style.transform = pista ? 'translateX(' + ((f - 1) * 100).toFixed(2) + '%)' : 'scaleX(' + f.toFixed(4) + ')';
}
