// Athena · mapa holográfico, ISS, satélites, voos no globo

class HoloMap {
  constructor(view) {
    this.view = view; this.lat = 0; this.lon = 0; this.z = 1.6; this.marks = []; this.route = null; this.tiles = new Map(); this.style = mapStyle;
    this.layer = document.createElement('div'); this.layer.className = 'map-tiles';
    this.svg = document.createElementNS(SVGNS, 'svg'); this.svg.setAttribute('class', 'map-svg');
    view.prepend(this.layer); view.append(this.svg);
    this.onChange = null; this._bind();
  }
  static px(lat, lon, z) {
    const n = 256 * Math.pow(2, z), s = Math.sin(Math.max(-85.05, Math.min(85.05, lat)) * Math.PI / 180);
    return [(lon + 180) / 360 * n, (0.5 - Math.log((1 + s) / (1 - s)) / (4 * Math.PI)) * n];
  }
  static ll(x, y, z) {
    const n = 256 * Math.pow(2, z), m = Math.PI - 2 * Math.PI * y / n;
    return [180 / Math.PI * Math.atan(Math.sinh(m)), x / n * 360 - 180];
  }
  get W() { return this.view.clientWidth; } get H() { return this.view.clientHeight; }
  render() {
    const W = this.W, H = this.H, zi = Math.max(1, Math.min(18, Math.round(this.z))), n = Math.pow(2, zi);
    const scale = Math.pow(2, this.z - zi), [cx, cy] = HoloMap.px(this.lat, this.lon, zi);
    const x0 = Math.floor((cx - W / 2 / scale) / 256), x1 = Math.floor((cx + W / 2 / scale) / 256);
    const y0 = Math.max(0, Math.floor((cy - H / 2 / scale) / 256)), y1 = Math.min(n - 1, Math.floor((cy + H / 2 / scale) / 256));
    const want = new Set();
    for (let x = x0; x <= x1; x++) for (let y = y0; y <= y1; y++) {
      const key = zi + '/' + x + '/' + y; want.add(key);
      if (!this.tiles.has(key)) {
        const st = MAP_STYLES[this.style], xx = ((x % n) + n) % n;
        const mk = (url, cls) => { const img = new Image(); img.alt = ''; img.draggable = false; img.style.opacity = 0; img.className = cls + (st.invert ? ' inv' : '');
          img.onerror = () => { if (cls === 'base') this.tileFailed(); };
          img.onload = () => { if (cls === 'base') { this._fails = 0; img.style.transition = 'opacity .35s'; img.style.opacity = 1; } else img.style.opacity = ''; };
          img.src = url; this.layer.appendChild(img); return img; };
        const img = mk(st.base(zi, xx, y), 'base'), lbl = st.labels ? mk(st.labels(zi, xx, y), 'lbl') : null;
        this.tiles.set(key, { img, lbl, zi, x, y });
      }
    }
    // posiciona todos (os de outro zoom ficam por baixo até os novos carregarem)
    for (const [key, t] of this.tiles) {
      if (Math.abs(t.zi - zi) > 1 || (t.zi !== zi && this.tiles.size > 160)) { t.img.remove(); t.lbl && t.lbl.remove(); this.tiles.delete(key); continue; }
      const sc = Math.pow(2, this.z - t.zi), [tx, ty] = HoloMap.px(this.lat, this.lon, t.zi);
      const left = (t.x * 256 - tx) * sc + W / 2, top = (t.y * 256 - ty) * sc + H / 2, size = 256 * sc;
      if (t.zi === zi && !want.has(key) && (left > W + 300 || top > H + 300 || left + size < -300 || top + size < -300)) { t.img.remove(); t.lbl && t.lbl.remove(); this.tiles.delete(key); continue; }
      const css = `;left:${left.toFixed(1)}px;top:${top.toFixed(1)}px;width:${(size + 0.6).toFixed(1)}px;height:${(size + 0.6).toFixed(1)}px;z-index:`;
      t.img.style.cssText += css + (t.zi === zi ? 2 : 1);
      if (t.lbl) t.lbl.style.cssText += css + '4;visibility:' + (t.zi === zi ? 'visible' : 'hidden');   // nomes só do zoom atual (sem sobrepor)
    }
    // marcadores e rota
    const [fx, fy] = HoloMap.px(this.lat, this.lon, this.z);
    const at = (lat, lon) => { const [x, y] = HoloMap.px(lat, lon, this.z); let dx = x - fx; const wrapW = 256 * Math.pow(2, this.z);
      if (dx > wrapW / 2) dx -= wrapW; if (dx < -wrapW / 2) dx += wrapW; return [dx + W / 2, y - fy + H / 2]; };
    this.marks.forEach(m => { const [x, y] = at(m.lat, m.lon); m.el.style.left = x + 'px'; m.el.style.top = y + 'px';
      // etiqueta: à direita; se não couber, à esquerda; se não couber de nenhum lado, embaixo
      const lw = m.lw || (m.lw = m.el.querySelector('span').offsetWidth || 120);
      const fitsR = x + 22 + lw < W - 44, fitsL = x - 22 - lw > 6;
      m.el.classList.toggle('flip', !fitsR && fitsL); m.el.classList.toggle('below', !fitsR && !fitsL); });
    if (this.route) this.route.setAttribute('points', this.routePts.map(([la, lo]) => at(la, lo).map(v => v.toFixed(1)).join(',')).join(' '));
    const op = labelOpacity(this.z);
    this.view.style.setProperty('--lbl-op', op.toFixed(2));
    this.view.classList.toggle('labels-off', op < 0.01);
    this.onChange && this.onChange();
  }
  setMarks(places) {
    this.marks.forEach(m => m.el.remove());
    this.marks = places.map(p => {
      const el = document.createElement('div'); el.className = 'map-pin'; el.innerHTML = '<b></b><s></s><i></i><span></span>';
      el.querySelector('span').textContent = String(p.name).toUpperCase(); this.view.insertBefore(el, this.svg.nextSibling);
      return { lat: p.lat, lon: p.lon, el };
    });
    if (places.length === 2) {   // rota pelo grande círculo
      const [a, b] = places, R = Math.PI / 180, pts = [];
      const v = (p) => [Math.cos(p.lat * R) * Math.cos(p.lon * R), Math.cos(p.lat * R) * Math.sin(p.lon * R), Math.sin(p.lat * R)];
      const A = v(a), B = v(b), om = Math.acos(Math.max(-1, Math.min(1, A[0] * B[0] + A[1] * B[1] + A[2] * B[2])));
      for (let i = 0; i <= 64; i++) {
        const t = i / 64, k1 = om ? Math.sin((1 - t) * om) / Math.sin(om) : 1 - t, k2 = om ? Math.sin(t * om) / Math.sin(om) : t;
        const q = [A[0] * k1 + B[0] * k2, A[1] * k1 + B[1] * k2, A[2] * k1 + B[2] * k2];
        pts.push([Math.atan2(q[2], Math.hypot(q[0], q[1])) / R, Math.atan2(q[1], q[0]) / R]);
      }
      this.routePts = pts;
      this.route = document.createElementNS(SVGNS, 'polyline'); this.route.setAttribute('class', 'route'); this.svg.appendChild(this.route);
    }
  }
  // zoom que enquadra uma área [sul, norte, oeste, leste]
  fitZoom(s, n, w, e, pad = 40) {
    const [x1, y1] = HoloMap.px(n, w, 0), [x2, y2] = HoloMap.px(s, e, 0);
    const dx = Math.max(1e-9, Math.abs(x2 - x1)), dy = Math.max(1e-9, Math.abs(y2 - y1));
    return Math.max(1.5, Math.min(17, Math.log2(Math.min((this.W - pad * 2) / dx, (this.H - pad * 2) / dy))));
  }
  // voo cinematográfico: primeiro vira para o lugar, depois mergulha no zoom
  flyTo(lat, lon, z, ms = 2600) {
    cancelAnimationFrame(this._raf);
    const z0 = this.z, [ax, ay] = HoloMap.px(this.lat, this.lon, 0), [bx, by] = HoloMap.px(lat, lon, 0), t0 = performance.now();
    const ease = (t) => t < .5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
    const step = (now) => {
      const t = Math.min(1, (now - t0) / ms), tc = ease(Math.min(1, t / 0.4)), tz = ease(Math.max(0, (t - 0.25) / 0.75));
      [this.lat, this.lon] = HoloMap.ll(ax + (bx - ax) * tc, ay + (by - ay) * tc, 0);
      this.z = z0 + (z - z0) * tz; this.render();
      if (t < 1) this._raf = requestAnimationFrame(step);
    };
    this._raf = requestAnimationFrame(step);
  }
  // vários quadradinhos seguidos falharam: troca para o próximo provedor de mapa
  tileFailed() {
    this._fails = (this._fails || 0) + 1;
    if (this._fails < 4) return;
    const i = MAP_CHAIN.indexOf(this.style);
    if (i < 0 || i >= MAP_CHAIN.length - 1) return;
    const next = MAP_CHAIN[i + 1]; this._fails = 0;
    logLine('warn', 'mapa: ' + this.style.toUpperCase() + ' indisponível, usando ' + next.toUpperCase());
    mapStyle = next;
    this.setStyle(next); this.onStyle && this.onStyle(next);
  }
  setStyle(st) { if (st === this.style) return; this.style = st; for (const t of this.tiles.values()) { t.img.remove(); t.lbl && t.lbl.remove(); } this.tiles.clear(); this.render(); }
  zoomBy(d) { cancelAnimationFrame(this._raf); const z0 = this.z, z1 = Math.max(1.5, Math.min(MAP_STYLES[this.style].max, z0 + d)), t0 = performance.now();
    const step = (now) => { const t = Math.min(1, (now - t0) / 250); this.z = z0 + (z1 - z0) * t; this.render(); if (t < 1) this._raf = requestAnimationFrame(step); };
    this._raf = requestAnimationFrame(step); }
  _bind() {
    let drag = null;
    this.view.addEventListener('pointerdown', (e) => {
      if (e.target.closest('.map-btn')) return;
      cancelAnimationFrame(this._raf); this.view.setPointerCapture(e.pointerId); this.view.classList.add('dragging');
      drag = { x: e.clientX, y: e.clientY, c: HoloMap.px(this.lat, this.lon, this.z) };
    });
    this.view.addEventListener('pointermove', (e) => {
      if (!drag) return;
      [this.lat, this.lon] = HoloMap.ll(drag.c[0] - (e.clientX - drag.x), drag.c[1] - (e.clientY - drag.y), this.z);
      this.lat = Math.max(-84, Math.min(84, this.lat)); this.render();
    });
    const end = () => { drag = null; this.view.classList.remove('dragging'); };
    this.view.addEventListener('pointerup', end); this.view.addEventListener('pointercancel', end);
    this.view.addEventListener('wheel', (e) => { e.preventDefault(); this.zoomBy(e.deltaY < 0 ? 1 : -1); }, { passive: false });
  }
}

/* =====================================================================
   ESTAÇÃO ESPACIAL AO VIVO (ISS)
   O servidor manda a órbita (um ponto por minuto, de 50 min atrás até
   100 min à frente); aqui a posição é interpolada a cada quadro, então a
   estação anda suave no globo e no mapa, sem pedir nada a todo instante.
   ===================================================================== */
let issClockOffset = 0, issCard = null;
const issNow = () => Date.now() + issClockOffset;
const llVec = (lat, lon) => { const a = lat * Math.PI / 180, b = lon * Math.PI / 180; return [Math.cos(a) * Math.cos(b), Math.cos(a) * Math.sin(b), Math.sin(a)]; };
const vecLL = (v) => ({ lat: Math.asin(Math.max(-1, Math.min(1, v[2]))) * 180 / Math.PI, lon: Math.atan2(v[1], v[0]) * 180 / Math.PI });
// posição na órbita no instante t (segundos), interpolando pelo grande círculo entre dois pontos
function trackAt(track, t) {
  if (!track || track.length < 2) return null;
  let lo = 0, hi = track.length - 1;
  if (t <= track[0][0]) hi = 1; else if (t >= track[hi][0]) lo = hi - 1;
  else while (hi - lo > 1) { const m = (lo + hi) >> 1; if (track[m][0] <= t) lo = m; else hi = m; }
  const A = track[lo], B = track[hi], f = (t - A[0]) / ((B[0] - A[0]) || 1);
  const a = llVec(A[1], A[2]), b = llVec(B[1], B[2]);
  const om = Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])));
  if (om < 1e-6) return { lat: A[1], lon: A[2] };
  const k1 = Math.sin((1 - f) * om) / Math.sin(om), k2 = Math.sin(f * om) / Math.sin(om);
  return vecLL([a[0] * k1 + b[0] * k2, a[1] * k1 + b[1] * k2, a[2] * k1 + b[2] * k2]);
}
function kmBetween(a, b) {
  const p1 = a.lat * Math.PI / 180, p2 = b.lat * Math.PI / 180, dp = p2 - p1, dl = (b.lon - a.lon) * Math.PI / 180;
  const h = Math.sin(dp / 2) ** 2 + Math.cos(p1) * Math.cos(p2) * Math.sin(dl / 2) ** 2;
  return 6371 * 2 * Math.asin(Math.sqrt(h));
}
const flagOf = (cc) => /^[a-z]{2}$/i.test(cc || '') ? String.fromCodePoint(...cc.toUpperCase().split('').map(c => 0x1F1E6 + c.charCodeAt(0) - 65)) : '🧑‍🚀';
const fmtNum = (n, d = 0) => Number(n).toLocaleString('pt-BR', { minimumFractionDigits: d, maximumFractionDigits: d });
const fmtLat = (v) => Math.abs(v).toFixed(4) + '°' + (v >= 0 ? 'N' : 'S');
const fmtLon = (v) => Math.abs(v).toFixed(4) + '°' + (v >= 0 ? 'L' : 'O');
function fmtWhen(ts) {
  const d = new Date(ts * 1000), now = new Date();
  const day = new Date(d.getFullYear(), d.getMonth(), d.getDate()), today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const diff = Math.round((day - today) / 86400000), hm = d.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
  if (diff === 0) return 'HOJE ' + hm;
  if (diff === 1) return 'AMANHÃ ' + hm;
  return d.toLocaleDateString('pt-BR', { weekday: 'short', day: '2-digit', month: '2-digit' }).replace('.', '').toUpperCase() + ' ' + hm;
}
function fmtIn(ts) {
  let m = Math.max(0, Math.round((ts * 1000 - issNow()) / 60000));
  if (m < 1) return 'AGORA';
  const d = Math.floor(m / 1440); m -= d * 1440; const h = Math.floor(m / 60); m -= h * 60;
  return 'EM ' + (d ? d + 'D ' : '') + (h ? h + 'H ' : '') + (d ? '' : m + 'MIN');
}

function issGlobe(o, follow) {
  return { track: o.track, sun: o.sun, sunT: o.now, alt: o.pos.alt, sunlit: o.pos.sunlit, home: o.home || null, follow };
}

function showIssPopup(payload) {
  clearPopups();
  let snap = payload.snap, follow = true, tab = payload.focus === 'crew' ? 'crew' : 'pass', passData = payload.snap.passes || null;
  issClockOffset = snap.now * 1000 - Date.now();
  const lay = popupLayer.getBoundingClientRect(), orb = document.getElementById('orb-wrap').getBoundingClientRect();
  const W = popupLayer.clientWidth, H = popupLayer.clientHeight;
  const ox = orb.left - lay.left + orb.width / 2, shift = -Math.min(150, W * 0.17);
  const globeRight = ox + shift + 130;
  const cw = Math.round(Math.max(340, Math.min(400, W - globeRight - 24)));
  athenaSphere.earth(true);
  athenaSphere.iss(issGlobe(snap, follow), shift);

  const card = document.createElement('div'); card.className = 'img-pop iss'; card.style.width = cw + 'px';
  card._label = 'ISS'; card._followShift = true; card._onClick = () => {};
  issCard = card; card._snap = snap;
  card.innerHTML = `
    <div class="pop-head"><span class="pop-id">▸ ISS // NORAD 25544</span>
      <span style="display:flex;gap:8px;align-items:center"><span class="pop-lock">● AO VIVO</span><button class="pop-close" title="Fechar">×</button></span></div>
    <div class="iss-top">
      <div class="iss-kicker">ESTAÇÃO ESPACIAL INTERNACIONAL · SOBREVOANDO</div>
      <div class="iss-over"></div>
      <div class="iss-sub"></div>
    </div>
    <div class="iss-map"><canvas></canvas><div class="iss-map-tag">GROUND TRACK · ÓRBITA ATUAL</div></div>
    <div class="iss-grid">
      <div><b>LATITUDE</b><span data-k="lat">—</span></div>
      <div><b>LONGITUDE</b><span data-k="lon">—</span></div>
      <div><b>ALTITUDE</b><span data-k="alt">—</span></div>
      <div><b>VELOCIDADE</b><span data-k="vel">—</span></div>
      <div><b>VOLTA Nº</b><span data-k="orb">—</span></div>
      <div><b>1 VOLTA EM</b><span data-k="per">—</span></div>
    </div>
    <div class="map-chips iss-chips"></div>
    <div class="iss-tabs"><button data-t="pass"></button><button data-t="crew"></button></div>
    <div class="iss-panel"></div>
    <div class="iss-actions"><button class="iss-follow on">◎ SEGUINDO A ISS</button>
      <a href="https://spotthestation.nasa.gov/" target="_blank" rel="noopener noreferrer">↗ SPOT THE STATION</a></div>
    <div class="pop-foot"><span class="pop-src"></span><span class="iss-upd"></span></div>`;
  const $ = (q) => card.querySelector(q);
  $('.pop-close').onclick = (e) => { e.stopPropagation(); removePopup(card); };
  const cv = $('.iss-map canvas'), cx = cv.getContext('2d');
  let landLayer = null, lastFetch = Date.now(), alive = true, overKey = '';

  const tick = setInterval(() => paint(), 250);
  const mapTick = setInterval(() => drawTrack(), 1000);
  const poll = setInterval(refresh, 15000);
  card._onRemove = () => {
    alive = false; clearInterval(tick); clearInterval(mapTick); clearInterval(poll);
    if (issCard === card) issCard = null;
    athenaSphere.iss(null);
    if (athenaSphere.state === 'earth') athenaSphere.earth(false);
  };
  $('.iss-follow').onclick = (e) => {
    e.stopPropagation(); follow = !follow;
    athenaSphere.issFollow(follow);
    e.currentTarget.classList.toggle('on', follow);
    e.currentTarget.textContent = follow ? '◎ SEGUINDO A ISS' : '◌ GLOBO LIVRE';
  };
  card.querySelectorAll('.iss-tabs button').forEach(b => b.onclick = (e) => { e.stopPropagation(); tab = b.dataset.t; renderPanel(); });

  async function refresh() {
    try {
      const r = await fetch('/api/iss'); const d = await r.json();
      if (!alive || d.error) return;
      snap = d; card._snap = d; issClockOffset = d.now * 1000 - Date.now(); lastFetch = Date.now();
      if (athenaSphere.issOn) athenaSphere.iss(issGlobe(d, follow));
      renderStatic();
    } catch (_) {}
  }
  async function loadPasses() {
    try { const r = await fetch('/api/iss/passes'); passData = await r.json(); } catch (e) { passData = { error: 'Não consegui calcular as passagens agora.' }; }
    if (alive) renderPanel();
  }

  function renderStatic() {
    const o = snap.over || {};
    if (overKey !== o.name + o.sub) {
      overKey = o.name + o.sub;
      const el = $('.iss-over'); el.textContent = o.name || '—';
      el.classList.remove('glitch'); void el.offsetWidth; el.classList.add('glitch');
    }
    $('.iss-sub').textContent = [o.land ? (o.sub || 'TERRA FIRME') : 'EM ALTO-MAR', snap.pos.sunlit ? '☀ ESTAÇÃO AO SOL' : '☾ NA SOMBRA DA TERRA'].filter(Boolean).join(' · ').toUpperCase();
    $('[data-k="alt"]').textContent = fmtNum(snap.pos.alt, 1) + ' KM';
    $('[data-k="vel"]').textContent = fmtNum(snap.pos.speed) + ' KM/H';
    $('[data-k="orb"]').textContent = snap.orbit ? fmtNum(snap.orbit) : '—';
    $('[data-k="per"]').textContent = fmtNum(snap.period_min, 1).replace(',0', '') + ' MIN';
    $('.pop-src').textContent = (snap.source || '').toUpperCase();
    $('.pop-src').title = snap.tle_age_h != null ? 'Elementos orbitais de ' + fmtNum(snap.tle_age_h, 1) + ' h atrás' : '';
    const c = snap.crew || {};
    $('[data-t="crew"]').textContent = 'TRIPULAÇÃO' + (c.n ? ' (' + c.n + ')' : '');
    $('[data-t="pass"]').textContent = 'PASSAGENS' + (snap.home ? ' EM ' + snap.home.name.toUpperCase() : '');
    renderPanel(true);
  }
  function renderPanel(soft) {
    card.querySelectorAll('.iss-tabs button').forEach(b => b.classList.toggle('on', b.dataset.t === tab));
    const p = $('.iss-panel');
    if (tab === 'crew') {
      if (soft && p.dataset.t === 'crew') return;
      const c = snap.crew || {};
      p.innerHTML = c.people && c.people.length
        ? (c.expedition ? '<div class="iss-ph">EXPEDIÇÃO ' + c.expedition + ' · ' + c.n + ' A BORDO</div>' : '<div class="iss-ph">' + c.n + ' A BORDO</div>') + '<div class="iss-crew"></div>'
        : '<div class="iss-empty">Lista da tripulação indisponível agora.</div>';
      const box = p.querySelector('.iss-crew');
      (c.people || []).forEach(m => {
        const row = document.createElement('div');
        row.innerHTML = '<i></i><span></span><em></em>';
        row.querySelector('i').textContent = flagOf(m.flag);
        row.querySelector('span').textContent = m.name;
        row.querySelector('em').textContent = [m.agency, m.position === 'Commander' ? 'COMANDANTE' : ''].filter(Boolean).join(' · ').toUpperCase();
        box.appendChild(row);
      });
    } else {
      if (!passData) { p.innerHTML = '<div class="iss-empty">Calculando as passagens sobre a sua cidade...</div>'; p.dataset.t = 'pass'; return; }
      if (passData.error) { p.innerHTML = '<div class="iss-empty"></div>'; p.querySelector('.iss-empty').textContent = passData.error; p.dataset.t = 'pass'; return; }
      const nv = passData.next_visible, list = (passData.passes || []).filter(x => x.end * 1000 > issNow()).slice(0, 4);
      p.innerHTML = '<div class="iss-next"></div><div class="iss-plist"></div>';
      const nx = p.querySelector('.iss-next');
      if (nv) {
        nx.innerHTML = '<b>👁 PRÓXIMA PASSAGEM VISÍVEL</b><strong></strong><span></span><em></em>';
        nx.querySelector('strong').textContent = fmtWhen(nv.vis_start);
        nx.querySelector('span').textContent = Math.max(1, nv.visible_min) + ' MIN NO CÉU · ATÉ ' + nv.max_el + '° · ' + nv.from + ' → ' + nv.to;
        nx.querySelector('em').textContent = fmtIn(nv.vis_start);
      } else {
        nx.innerHTML = '<b>👁 SEM PASSAGEM VISÍVEL EM ' + passData.days + ' DIAS</b><span>A estação passa, mas de dia ou na sombra da Terra.</span>';
      }
      const pl = p.querySelector('.iss-plist');
      list.forEach(x => {
        const row = document.createElement('div'); row.className = x.visible ? 'vis' : '';
        row.innerHTML = '<span></span><span></span><span></span>';
        const sp = row.querySelectorAll('span');
        const live = x.start * 1000 <= issNow();
        if (live) row.classList.add('live');
        sp[0].textContent = live ? '● AGORA NO CÉU' : fmtWhen(x.start); sp[1].textContent = x.max_el + '° · ' + x.from + '→' + x.to;
        sp[2].textContent = x.visible ? '★ VISÍVEL' : live ? 'DE DIA' : (x.duration_min + ' MIN');
        pl.appendChild(row);
      });
    }
    p.dataset.t = tab;
  }

  // telemetria: anda a cada 250 ms
  function paint() {
    const cur = trackAt(snap.track, issNow() / 1000); if (!cur) return;
    $('[data-k="lat"]').textContent = fmtLat(cur.lat);
    $('[data-k="lon"]').textContent = fmtLon(cur.lon);
    const s = Math.round((Date.now() - lastFetch) / 1000);
    $('.iss-upd').textContent = s < 3 ? 'ATUALIZADO AGORA' : 'ATUALIZADO HÁ ' + s + 'S';
    const ch = $('.iss-chips');
    if (snap.home) {
      const km = kmBetween(cur, snap.home);
      const t = '📍 ' + fmtNum(km) + ' KM DE ' + snap.home.name.toUpperCase();
      if (!ch.firstChild) { const sp = document.createElement('span'); ch.appendChild(sp); }
      ch.firstChild.textContent = t;
      ch.firstChild.classList.toggle('near', km < 2200);
      if (km < 2200) ch.firstChild.textContent += ' · AO ALCANCE ✦';
    }
  }

  // mapa plano: continentes, noite, rastro da órbita, a estação e a sua cidade
  function drawTrack() {
    const box = $('.iss-map'), w = box.clientWidth, h = box.clientHeight, dpr = Math.min(2, devicePixelRatio || 1);
    if (!w) return;
    if (cv.width !== w * dpr) { cv.width = w * dpr; cv.height = h * dpr; landLayer = null; }
    cx.setTransform(dpr, 0, 0, dpr, 0, 0);
    const X = (lon) => (lon + 180) / 360 * w, Y = (lat) => (90 - lat) / 180 * h;
    const accent = getComputedStyle(document.documentElement).getPropertyValue('--accent').trim() || '#4fd8ff';
    cx.fillStyle = '#02070b'; cx.fillRect(0, 0, w, h);
    const mask = athenaSphere.landMask;
    if (mask && !landLayer) {
      landLayer = document.createElement('canvas'); landLayer.width = w * dpr; landLayer.height = h * dpr;
      const lc = landLayer.getContext('2d'); lc.setTransform(dpr, 0, 0, dpr, 0, 0); lc.fillStyle = accent;
      const step = w > 300 ? 1.6 : 2.2;
      for (let y = step / 2; y < h; y += step) for (let x = step / 2; x < w; x += step) {
        const lon = x / w * 360 - 180, lat = 90 - y / h * 180;
        const ix = Math.min(359, Math.floor(lon + 180)), iy = Math.min(179, Math.floor(90 - lat));
        if (mask[iy * 360 + ix]) { lc.globalAlpha = 0.55; lc.fillRect(x - .5, y - .5, 1, 1); }
      }
    }
    // grade
    cx.strokeStyle = accent; cx.lineWidth = 1;
    for (let lon = -150; lon <= 150; lon += 30) { cx.globalAlpha = lon === 0 ? .18 : .07; cx.beginPath(); cx.moveTo(X(lon), 0); cx.lineTo(X(lon), h); cx.stroke(); }
    for (let lat = -60; lat <= 60; lat += 30) { cx.globalAlpha = lat === 0 ? .18 : .07; cx.beginPath(); cx.moveTo(0, Y(lat)); cx.lineTo(w, Y(lat)); cx.stroke(); }
    cx.globalAlpha = 1;
    if (landLayer) cx.drawImage(landLayer, 0, 0, w, h);
    // noite
    const nowS = issNow() / 1000;
    const sunLon = ((snap.sun.lon - (nowS - snap.now) / 240) % 360 + 540) % 360 - 180, sv = llVec(snap.sun.lat, sunLon);
    cx.fillStyle = '#000';
    const cs = 4;
    for (let y = 0; y < h; y += cs) for (let x = 0; x < w; x += cs) {
      const v = llVec(90 - (y + cs / 2) / h * 180, (x + cs / 2) / w * 360 - 180);
      const d = v[0] * sv[0] + v[1] * sv[1] + v[2] * sv[2];
      if (d < 0.06) { cx.globalAlpha = 0.55 * Math.min(1, (0.06 - d) / 0.12); cx.fillRect(x, y, cs, cs); }
    }
    cx.globalAlpha = 1;
    // Sol
    { const sol = document.body.dataset.sistema === '1' ? '#ffffff' : '#ffcf6b'; cx.fillStyle = sol; cx.shadowColor = sol; } cx.shadowBlur = 10;
    cx.beginPath(); cx.arc(X(sunLon), Y(snap.sun.lat), 3.5, 0, Math.PI * 2); cx.fill(); cx.shadowBlur = 0;
    // rastro (quebra quando cruza a linha de data)
    const path = (t0, t1, dash, color, alpha) => {
      cx.setLineDash(dash); cx.strokeStyle = color; cx.globalAlpha = alpha; cx.lineWidth = 1.4; cx.beginPath();
      let prev = null;
      for (let t = t0; t <= t1; t += 30) {
        const g = trackAt(snap.track, t); if (!g) continue;
        if (prev && Math.abs(g.lon - prev.lon) > 180) { cx.stroke(); cx.beginPath(); prev = null; }
        prev ? cx.lineTo(X(g.lon), Y(g.lat)) : cx.moveTo(X(g.lon), Y(g.lat)); prev = g;
      }
      cx.stroke(); cx.setLineDash([]); cx.globalAlpha = 1;
    };
    path(nowS - 45 * 60, nowS, [], accent, .7);
    path(nowS, nowS + 95 * 60, [4, 4], '#fff', .75);
    // sua cidade
    if (snap.home) {
      const hx = X(snap.home.lon), hy = Y(snap.home.lat);
      cx.strokeStyle = accent; cx.lineWidth = 1.2; cx.beginPath(); cx.moveTo(hx, hy - 4); cx.lineTo(hx + 4, hy); cx.lineTo(hx, hy + 4); cx.lineTo(hx - 4, hy); cx.closePath(); cx.stroke();
      const ic = trackAt(snap.track, nowS), close = ic && Math.hypot(X(ic.lon) - hx, Y(ic.lat) - hy) < 46;
      cx.font = "9px 'Share Tech Mono', monospace"; cx.fillStyle = accent; cx.fillText(snap.home.name.toUpperCase(), hx + 7, hy + (close ? 13 : 3));
    }
    // estação + pegada
    const cur = trackAt(snap.track, nowS);
    if (cur) {
      const beta = Math.acos(6371 / (6371 + snap.pos.alt)) * 180 / Math.PI;
      cx.strokeStyle = '#fff'; cx.globalAlpha = .45; cx.setLineDash([2, 2]); cx.beginPath();
      let prev = null;
      for (let i = 0; i <= 48; i++) {   // círculo na esfera → contorno no mapa plano
        const a = i / 48 * Math.PI * 2, d = beta * Math.PI / 180, la1 = cur.lat * Math.PI / 180;
        const la2 = Math.asin(Math.sin(la1) * Math.cos(d) + Math.cos(la1) * Math.sin(d) * Math.cos(a));
        const lo2 = cur.lon + Math.atan2(Math.sin(a) * Math.sin(d) * Math.cos(la1), Math.cos(d) - Math.sin(la1) * Math.sin(la2)) * 180 / Math.PI;
        const g = { lat: la2 * 180 / Math.PI, lon: ((lo2 + 540) % 360) - 180 };
        if (prev && Math.abs(g.lon - prev.lon) > 180) { cx.stroke(); cx.beginPath(); prev = null; }
        prev ? cx.lineTo(X(g.lon), Y(g.lat)) : cx.moveTo(X(g.lon), Y(g.lat)); prev = g;
      }
      cx.stroke(); cx.setLineDash([]); cx.globalAlpha = 1;
      const px = X(cur.lon), py = Y(cur.lat), ph = (Date.now() / 1000) % 1;
      cx.strokeStyle = '#fff'; cx.globalAlpha = 1 - ph; cx.beginPath(); cx.arc(px, py, 3 + ph * 10, 0, Math.PI * 2); cx.stroke(); cx.globalAlpha = 1;
      cx.fillStyle = '#fff'; cx.shadowColor = accent; cx.shadowBlur = 12; cx.beginPath(); cx.arc(px, py, 3.2, 0, Math.PI * 2); cx.fill(); cx.shadowBlur = 0;
      cx.font = "10px 'Share Tech Mono', monospace";
      const lbl = 'ISS', lx = px + (px > w - 40 ? -26 : 8), ly = py + (py < 14 ? 14 : -8);
      cx.fillStyle = '#fff'; cx.fillText(lbl, lx, ly);
    }
  }

  // posição: à direita do globo, centralizado na altura da esfera
  card.style.visibility = 'hidden'; popupLayer.appendChild(card);
  renderStatic(); renderPanel(); paint();
  const cx0 = Math.max(12, Math.min(W - cw - 12, globeRight + 18)), Hb = fundoLivre(cx0, cw, H);   // não cobre o microfone
  card.style.maxHeight = (Hb - 24) + 'px'; card.style.overflowY = 'auto';   // tela baixa: rola por dentro em vez de passar da coluna
  const ch2 = card.offsetHeight, oy = orb.top - lay.top + orb.height / 2;
  card.style.left = cx0 + 'px';
  card.style.top = Math.max(12, Math.min(Hb - ch2 - 12, oy - ch2 / 2)) + 'px';
  card.style.visibility = '';
  drawTrack();
  makeDraggable(card);
  const line = document.createElementNS(SVGNS, 'line');
  const dot = document.createElementNS(SVGNS, 'circle'); dot.setAttribute('r', 2.5);
  linkSvg.append(line, dot); card._line = line; card._dot = dot;
  saveFrac(card);
  const followLink = () => { if (card.isConnected) { updateLink(card); requestAnimationFrame(followLink); } };
  requestAnimationFrame(followLink);
  requestAnimationFrame(() => card.classList.add('show'));
  if (!passData) loadPasses(); else renderPanel();
  if (!athenaSphere.landMask) { const wait = setInterval(() => { if (!alive) return clearInterval(wait); if (athenaSphere.landMask) { landLayer = null; drawTrack(); clearInterval(wait); } }, 500); }
  logLine('ok', 'ISS: ' + (snap.over && snap.over.name) + ' · ' + fmtNum(snap.pos.alt) + ' km · ' + snap.source);
}
// depois de outra conversa, a ISS volta para o globo se o cartão ainda estiver aberto
function issResume() {
  if (!issCard || !issCard.isConnected) return;
  athenaSphere.earth(true);
  athenaSphere.iss(issGlobe(issCard._snap, issCard.querySelector('.iss-follow').classList.contains('on')), -Math.min(150, popupLayer.clientWidth * 0.17));
}

/* =====================================================================
   RASTREIO DE SATÉLITES (constelação Starlink + céu da sua cidade)
   O servidor manda cada satélite agora e daqui a 60 s; o globo anda entre
   as duas posições a cada quadro e pede dados novos a cada 30 s.
   ===================================================================== */
let satsCard = null;
const shortSat = (n) => n.replace(/^Telescópio\s+/i, '').split(' (')[0].toUpperCase();
const globeVec = (lat, lon) => { const a = lat * Math.PI / 180, b = lon * Math.PI / 180; return [Math.cos(a) * Math.sin(b), -Math.sin(a), Math.cos(a) * Math.cos(b)]; };
function satsGlobe(d, focus) {
  const n = d.pts.length, A = new Float32Array(n * 3), B = new Float32Array(n * 3), lit = new Uint8Array(n);
  d.pts.forEach((p, i) => { A.set(globeVec(p[0], p[1]), i * 3); B.set(globeVec(p[2], p[3]), i * 3); lit[i] = p[5]; });
  const hi = (d.over || []).filter(o => o.el >= 25 || o.notable).map(o => ({ a: globeVec(o.p[0], o.p[1]), b: globeVec(o.p[2], o.p[3]), notable: o.notable, name: o.name }));
  return { t0: d.t0, dt: d.dt, A, B, lit, n, hi, home: d.home, sun: d.sun, sunT: d.t0, focus };
}
// altura no céu (el) e direção (az) de um satélite vista da sua cidade, no instante atual
function skyPos(o, home, t0, dt) {
  const f = Math.max(-0.5, Math.min(3, (issNow() / 1000 - t0) / dt));
  const a = llVec(o.p[0], o.p[1]), b = llVec(o.p[2], o.p[3]);
  let u = [0, 1, 2].map(k => a[k] + (b[k] - a[k]) * f); const m = Math.hypot(...u); u = u.map(v => v / m);
  const R = 6371, r = u.map(v => v * (R + o.alt)), uo = llVec(home.lat, home.lon), d = r.map((v, k) => v - uo[k] * R);
  const dl = Math.hypot(...d), la = home.lat * Math.PI / 180, lo = home.lon * Math.PI / 180;
  const east = [-Math.sin(lo), Math.cos(lo), 0], north = [-Math.sin(la) * Math.cos(lo), -Math.sin(la) * Math.sin(lo), Math.cos(la)];
  const dot = (p, q) => p[0] * q[0] + p[1] * q[1] + p[2] * q[2];
  return { el: Math.asin(dot(d, uo) / dl) * 180 / Math.PI, az: (Math.atan2(dot(d, east), dot(d, north)) * 180 / Math.PI + 360) % 360 };
}
const DIRS = ['N', 'NE', 'L', 'SE', 'S', 'SO', 'O', 'NO'];
const dirOf = (az) => DIRS[Math.floor(((az + 22.5) % 360) / 45)];

/* =====================================================================
   VOOS AO VIVO (ADS-B): aviões de verdade no globo, atualizados a cada 15 s
   ===================================================================== */
// no Athena System: sem amarelo e sem roxo (roxo lá é só do Tor)
const FT_COR = document.body.dataset.sistema === '1' ? ['#ffffff', '#ff8f8f', '#4fe6ff', '#4fffb0'] : ['#ffd84a', '#ff9a3c', '#4fe6ff', '#c49bff'];
const ftAltCol = (m) => m < 1500 ? FT_COR[0] : m < 6000 ? FT_COR[1] : m < 10000 ? FT_COR[2] : FT_COR[3];
function ftMove(lat, lon, trk, km) {   // anda "km" na direção "trk" sobre a esfera
  const d = km / 6371, b = trk * Math.PI / 180, la = lat * Math.PI / 180, lo = lon * Math.PI / 180;
  const la2 = Math.asin(Math.sin(la) * Math.cos(d) + Math.cos(la) * Math.sin(d) * Math.cos(b));
  const lo2 = lo + Math.atan2(Math.sin(b) * Math.sin(d) * Math.cos(la), Math.cos(d) - Math.sin(la) * Math.sin(la2));
  return [la2 * 180 / Math.PI, ((lo2 * 180 / Math.PI + 540) % 360) - 180];
}
const ftKm = (a, b, c, d) => { const r = Math.PI / 180, x = Math.sin((c - a) * r / 2) ** 2 + Math.cos(a * r) * Math.cos(c * r) * Math.sin((d - b) * r / 2) ** 2; return 12742 * Math.asin(Math.sqrt(x)); };
// avião visto de cima, apontando para a direita (+x)
const FT_SHAPE = [[9, 0], [3, 1.1], [-1, 7], [-3.2, 7], [-1.5, 1.2], [-5.5, 1.2], [-7.5, 3.6], [-8.8, 3.6], [-7.6, 0], [-8.8, -3.6], [-7.5, -3.6], [-5.5, -1.2], [-1.5, -1.2], [-3.2, -7], [-1, -7], [3, -1.1]];
function showFlightsGlobe(payload) {   // versão "globo gigante": o próprio globo mergulha até a região
  const snap = payload.snap; if (!snap) return;
  const fmode = !!snap.flight, F = fmode ? snap.flight : null;
  const st = { planes: new Map(), sel: null, routes: {}, center: snap.center, radius: snap.radius_km || 300, alive: true, upd: Date.now(), source: snap.source || 'adsb.lol' };
  const card = document.createElement('div'); card.className = 'img-pop holo flights'; card._label = 'VOOS';
  card.innerHTML = `
    <div class="pop-head"><span class="pop-id">▸ ESPAÇO AÉREO // ${fmode ? 'VOO' : 'AO VIVO'}</span>
      <span style="display:flex;gap:8px;align-items:center"><span class="pop-lock">● AO VIVO</span><button class="pop-close" title="Fechar (Esc)">×</button></span></div>
    <div class="iss-top"><div class="iss-kicker"></div><div class="st-big"><span data-k="n"></span><small data-k="city"></small></div></div>
    <div class="iss-grid"><div><b>MAIS PERTO</b><span data-k="near"></span></div><div><b>MAIS ALTO</b><span data-k="high"></span></div><div><b>MAIS RÁPIDO</b><span data-k="fast"></span></div></div>
    <div class="ft-legend"><span><i style="background:${FT_COR[0]}"></i>&lt;1,5 KM</span><span><i style="background:${FT_COR[1]}"></i>&lt;6 KM</span><span><i style="background:${FT_COR[2]}"></i>&lt;10 KM</span><span><i style="background:${FT_COR[3]}"></i>CRUZEIRO</span></div>
    <div class="ft-sel"></div>
    <div class="ft-head"><span></span><span>VOO</span><span>ALT</span><span>VELOC.</span><span>DIST.</span></div>
    <div class="ft-list"></div>
    <div class="iss-actions"><button class="ft-center">◎ CENTRALIZAR</button><a class="ft-ext" target="_blank" rel="noopener noreferrer">↗ ADSB.LOL</a></div>
    <div class="pop-foot"><span class="pop-src"></span><span class="iss-upd"></span></div>`;
  const $ = (q) => card.querySelector(q);
  $('.pop-close').onclick = (e) => { e.stopPropagation(); Holo.liveStop(); };
  card.querySelector('.ft-list').addEventListener('wheel', (e) => e.stopPropagation(), { passive: true });

  function ingest(list) {
    const now = performance.now(), seen = new Set();
    (list || []).forEach(p => {
      seen.add(p.id);
      const old = st.planes.get(p.id);
      const trail = old ? [...old.trail, ftPos(old, now)].slice(-10) : [];
      st.planes.set(p.id, { ...p, t0: now, trail });
    });
    for (const [id, p] of st.planes) if (!seen.has(id) && now - p.t0 > 40000) st.planes.delete(id);
  }
  function ftPos(p, now) {   // posição estimada agora (o avião continua andando entre as atualizações)
    if (p.ground || !p.gs) return [p.lat, p.lon];
    const s = Math.min(60, ((now || performance.now()) - p.t0) / 1000 + (p.seen || 0));
    return ftMove(p.lat, p.lon, p.trk, p.gs * s / 3600);
  }
  if (fmode) { if (F.plane) ingest([F.plane]); st.sel = F.plane ? F.plane.id : null; if (F.route) st.routes[(F.plane || {}).cs || F.cs] = F.route; }
  else ingest(snap.planes);

  // câmera: área inteira (300 km) ou a rota do voo
  function frame() {
    const col = document.getElementById('center').getBoundingClientRect();
    const cardW = Math.round(Math.max(270, Math.min(340, col.width * 0.32))), freeW = col.width - cardW - 40;
    const r0 = Math.max(110, Math.min(col.height * 0.285, freeW * 0.36)), fit = Math.min(freeW, col.height) * 0.4;
    let c = st.center, ang = st.radius / 6371;
    const rt = fmode && F && F.route;
    if (rt) {
      const o = rt.origin, d = rt.dest, km = ftKm(o.lat, o.lon, d.lat, d.lon);
      const v1 = geoVec(o.lat, o.lon), v2 = geoVec(d.lat, d.lon), m = [v1[0] + v2[0], v1[1] + v2[1], v1[2] + v2[2]], n = Math.hypot(...m) || 1;
      c = { lat: Math.asin(-m[1] / n) * 180 / Math.PI, lon: Math.atan2(m[0], m[2]) * 180 / Math.PI }; ang = Math.max(0.03, km / 6371 / 2 * 1.15);
    } else if (fmode && F && F.plane) { const p = st.planes.get(F.plane.id); if (p) { const q = ftPos(p); c = { lat: q[0], lon: q[1] }; } ang = 0.05; }
    athenaSphere.aim(c.lat, c.lon, 1);
    athenaSphere.camera(Math.max(0.9, Math.min(60, fit / (Math.sin(Math.min(1.4, ang)) * r0))));
  }
  const geoVec = (lat, lon) => athenaSphere.geo(lat, lon);

  function nameOf(p) { return p.cs || p.reg || (p.id || '').toUpperCase(); }
  function draw(ctx, P, info, o, H) {
    const now = performance.now(), W = o.W, k = Math.max(0.9, Math.min(1.5, o.k * 0.8));
    const inView = (q, m = 30) => q[0] > o.view[0] - m && q[0] < o.view[2] + m && q[1] > o.view[1] - m && q[1] < o.view[3] + m;
    // o centro (cidade) e o raio coberto
    if (!fmode && st.center) {
      const cv = H.geo(st.center.lat, st.center.lon), q = P(cv, 1.0005);
      if (q[2] > 0) {
        H.ping(ctx, q[0], q[1], cssAccent(), ((o.t % 3.2) / 3.2) * 1.5, o.k, W * 0.8);
        ctx.globalAlpha = W; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(q[0], q[1], 3.2, 0, Math.PI * 2); ctx.fill();
        const ring = []; for (let i = 0; i <= 72; i++) { const pp = ftMove(st.center.lat, st.center.lon, i * 5, st.radius); const qq = P(H.geo(pp[0], pp[1]), 1.0005); ring.push(qq[2] > 0 ? qq : null); }
        ctx.setLineDash([6, 6]); ctx.lineDashOffset = -o.t * 8; ctx.strokeStyle = cssAccent(); ctx.lineWidth = 1; ctx.globalAlpha = W * 0.35;
        ctx.beginPath(); H.splitSegs(ring).forEach(sg => { ctx.moveTo(sg[0][0], sg[0][1]); sg.slice(1).forEach(p => ctx.lineTo(p[0], p[1])); }); ctx.stroke(); ctx.setLineDash([]);
        ctx.globalAlpha = W; H.label(ctx, q[0], q[1], (st.center.name || 'VOCÊ').toUpperCase().slice(0, 22), cssAccent(), o, 'RAIO DE ' + st.radius + ' KM');
      }
    }
    // rota do selecionado: origem → avião (feito) e avião → destino (falta)
    const sp = st.sel && st.planes.get(st.sel), rt = sp ? st.routes[sp.cs] : (fmode && F && F.route);
    if (rt) {
      const o1 = H.geo(rt.origin.lat, rt.origin.lon), d1 = H.geo(rt.dest.lat, rt.dest.lon);
      const pv = sp ? (() => { const q = ftPos(sp, now); return H.geo(q[0], q[1]); })() : null;
      const arc = (a, b, n) => { const out = []; const om = Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])));
        for (let i = 0; i <= n; i++) { const t = i / n, k1 = om < 1e-5 ? 1 - t : Math.sin((1 - t) * om) / Math.sin(om), k2 = om < 1e-5 ? t : Math.sin(t * om) / Math.sin(om);
          const v = [a[0] * k1 + b[0] * k2, a[1] * k1 + b[1] * k2, a[2] * k1 + b[2] * k2]; const q = P(v, 1.002); out.push(q[2] > 0 ? q : null); } return out; };
      if (pv) {
        H.neon(ctx, H.splitSegs(arc(o1, pv, 60)), '#4fe6ff', 1.8, W * 0.9);
        ctx.setLineDash([3, 6]); ctx.lineDashOffset = -o.t * 10; H.neon(ctx, H.splitSegs(arc(pv, d1, 60)), '#4fe6ff', 1.1, W * 0.55); ctx.setLineDash([]);
      } else { ctx.setLineDash([4, 6]); H.neon(ctx, H.splitSegs(arc(o1, d1, 90)), '#4fe6ff', 1.3, W * 0.7); ctx.setLineDash([]); }
      [[rt.origin, o1], [rt.dest, d1]].forEach(([ap, v]) => { const q = P(v, 1.001); if (q[2] <= 0 || !inView(q)) return;
        ctx.globalAlpha = W; ctx.strokeStyle = '#4fe6ff'; ctx.lineWidth = 1.5; ctx.beginPath(); ctx.arc(q[0], q[1], 5, 0, Math.PI * 2); ctx.stroke();
        ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(q[0], q[1], 2, 0, Math.PI * 2); ctx.fill();
        H.label(ctx, q[0], q[1], (ap.iata || ap.icao) + ' · ' + (ap.city || ap.name).toUpperCase().slice(0, 18), '#4fe6ff', o); });
    }
    // aviões: os mais perto do centro ganham etiqueta
    const list = [...st.planes.values()];
    const labeled = new Set(list.filter(p => !p.ground).sort((a, b) => (a.km || 0) - (b.km || 0)).slice(0, fmode ? 1 : 8).map(p => p.id));
    if (st.sel) labeled.add(st.sel);
    for (const p of list) {
      const [la, lo] = ftPos(p, now), v = H.geo(la, lo), lift = 1 + Math.min(13000, p.alt || 0) / 6371000 * 7;
      const q = P(v, lift); if (q[2] < 0.02 || !inView(q)) continue;
      const col = p.ground ? '#7d8a93' : ftAltCol(p.alt || 0), selp = p.id === st.sel;
      // altura de verdade: sombra no chão e uma haste até o avião (dá para ver quem está mais alto)
      if (!p.ground && o.RR > 1500) {
        const gq = P(v, 1.0005);
        ctx.globalAlpha = W * 0.35; ctx.fillStyle = '#000'; ctx.beginPath(); ctx.ellipse(gq[0], gq[1], 4, 2, 0, 0, Math.PI * 2); ctx.fill();
        ctx.setLineDash([2, 3]); ctx.strokeStyle = col; ctx.lineWidth = 0.8; ctx.globalAlpha = W * (selp ? 0.7 : 0.35);
        ctx.beginPath(); ctx.moveTo(gq[0], gq[1]); ctx.lineTo(q[0], q[1]); ctx.stroke(); ctx.setLineDash([]);
      }
      // rastro
      if (p.trail.length && !liteOn) {
        const pts = [...p.trail, [la, lo]].map(([a, b]) => { const qq = P(H.geo(a, b), lift); return qq[2] > 0 ? qq : null; });
        ctx.globalAlpha = W * 0.45; ctx.strokeStyle = col; ctx.lineWidth = 1.2; ctx.beginPath();
        H.splitSegs(pts).forEach(sg => { ctx.moveTo(sg[0][0], sg[0][1]); sg.slice(1).forEach(pp => ctx.lineTo(pp[0], pp[1])); }); ctx.stroke();
      }
      // direção na tela
      const ah = ftMove(la, lo, p.trk || 0, 3), qa = P(H.geo(ah[0], ah[1]), lift), ang = Math.atan2(qa[1] - q[1], qa[0] - q[0]);
      if (selp) { H.glowDot(ctx, q[0], q[1], col, 6, W); H.ping(ctx, q[0], q[1], col, (o.t % 2) / 2 * 1.5, o.k, W); }
      ctx.save(); ctx.translate(q[0], q[1]); ctx.rotate(ang); const sc = (selp ? 1.35 : 1) * k;
      ctx.beginPath(); FT_SHAPE.forEach(([x, y], i) => i ? ctx.lineTo(x * sc, y * sc) : ctx.moveTo(x * sc, y * sc)); ctx.closePath();
      ctx.globalAlpha = W; ctx.fillStyle = col; ctx.fill(); ctx.strokeStyle = selp ? '#fff' : 'rgba(0,0,0,.6)'; ctx.lineWidth = selp ? 1.2 : 0.8; ctx.stroke(); ctx.restore();
      if (labeled.has(p.id)) { ctx.globalAlpha = W; H.label(ctx, q[0], q[1], nameOf(p).slice(0, 10), col, o, p.ground ? 'EM SOLO' : (Math.round((p.alt || 0) / 100) / 10).toLocaleString('pt-BR') + ' KM · ' + (p.gs || 0) + ' KM/H'); }
    }
  }

  // ---------------------------------------------------------------- cartão
  function selectPlane(id, fly) {
    st.sel = st.sel === id && !fly ? null : id;
    const p = st.planes.get(st.sel);
    if (p && p.cs && st.routes[p.cs] === undefined) {
      st.routes[p.cs] = null;
      fetch('/api/flights/route?cs=' + encodeURIComponent(p.cs)).then(r => r.json()).then(d => { st.routes[p.cs] = d.route || null; renderSel(); }).catch(() => {});
    }
    renderSel(); renderList();
  }
  function renderSel() {
    const box = $('.ft-sel'), p = st.planes.get(st.sel), rt = p ? st.routes[p.cs] : (fmode && F && F.route);
    if (!p && !rt) { box.classList.remove('on'); return; }
    box.classList.add('on');
    const fmtA = (m) => (Math.round((m || 0) / 100) / 10).toLocaleString('pt-BR') + ' km';
    let prog = 0;
    if (p && rt) { const [la, lo] = ftPos(p); const a = ftKm(rt.origin.lat, rt.origin.lon, la, lo), b = ftKm(la, lo, rt.dest.lat, rt.dest.lon); prog = Math.max(0, Math.min(1, a / Math.max(1, a + b))); }
    box.innerHTML = `<div class="fs-cs"><b></b><span></span></div><div class="fs-al"></div>` +
      (rt ? `<div class="fs-route"><div class="ap"><b></b><small></small></div><div class="fs-bar"><i style="width:${(prog * 100).toFixed(0)}%"></i><em style="left:${(prog * 100).toFixed(0)}%">✈</em></div><div class="ap r"><b></b><small></small></div></div>`
          : '<div class="fs-noroute">ROTA NÃO DIVULGADA PARA ESTE VOO</div>') +
      (p ? `<div class="fs-grid"><div><b>ALTITUDE</b><span>${p.ground ? 'em solo' : fmtA(p.alt)}</span></div><div><b>VELOC.</b><span>${p.gs || 0} km/h</span></div>
            <div><b>SUBINDO</b><span>${p.vs > 2 ? '↗ ' + Math.round(p.vs) + ' m/s' : p.vs < -2 ? '↘ ' + Math.round(-p.vs) + ' m/s' : '→ nivelado'}</span></div><div><b>AVIÃO</b><span>${(p.type || '—')}</span></div></div>`
         : '<div class="fs-noroute">FORA DO AR AGORA (EM SOLO OU SEM SINAL)</div>');
    box.querySelector('.fs-cs b').textContent = p ? nameOf(p) : (F ? F.code : '');
    box.querySelector('.fs-cs span').textContent = p ? [p.reg, p.country].filter(Boolean).join(' · ') : '';
    box.querySelector('.fs-al').textContent = rt ? (rt.airline || '') : '';
    if (rt) {
      const aps = box.querySelectorAll('.ap');
      aps[0].querySelector('b').textContent = rt.origin.iata || rt.origin.icao; aps[0].querySelector('small').textContent = rt.origin.city || rt.origin.name;
      aps[1].querySelector('b').textContent = rt.dest.iata || rt.dest.icao; aps[1].querySelector('small').textContent = rt.dest.city || rt.dest.name;
    }
  }
  function renderList() {
    const list = [...st.planes.values()].filter(p => !p.ground).sort((a, b) => (a.km || 0) - (b.km || 0));
    const air = list.length;
    $('.iss-kicker').textContent = fmode ? 'RASTREANDO O VOO ' + (F.code || '') : 'AVIÕES NO AR · RAIO DE ' + st.radius + ' KM';
    $('[data-k="n"]').textContent = fmode ? (F.plane ? nameOf(F.plane) : F.code) : air;
    $('[data-k="city"]').textContent = fmode ? '' : 'sobre ' + (st.center.name || 'você');
    const near = list[0], high = list.slice().sort((a, b) => b.alt - a.alt)[0], fast = list.slice().sort((a, b) => b.gs - a.gs)[0];
    $('[data-k="near"]').textContent = near ? nameOf(near) + ' · ' + near.km + ' km' : '—';
    $('[data-k="high"]').textContent = high ? (Math.round(high.alt / 100) / 10).toLocaleString('pt-BR') + ' km' : '—';
    $('[data-k="fast"]').textContent = fast ? fast.gs + ' km/h' : '—';
    const box = $('.ft-list'); box.innerHTML = '';
    list.slice(0, 80).forEach(p => {
      const r = document.createElement('div'); r.className = 'ft-row' + (p.id === st.sel ? ' on' : '');
      r.innerHTML = `<i></i><span><span class="c"></span> <span class="t"></span></span><span class="n"></span><span class="n"></span><span class="n"></span>`;
      r.querySelector('i').style.background = r.querySelector('i').style.color = ftAltCol(p.alt);
      r.querySelector('.c').textContent = nameOf(p); r.querySelector('.t').textContent = p.type || '';
      const ns = r.querySelectorAll('.n'); ns[0].textContent = (Math.round(p.alt / 100) / 10).toLocaleString('pt-BR') + ' km'; ns[1].textContent = p.gs + ' km/h'; ns[2].textContent = (p.km ?? '—') + ' km';
      r.onclick = (e) => { e.stopPropagation(); selectPlane(p.id); if (st.sel) { const q = ftPos(p); athenaSphere.aim(q[0], q[1], 1); } };
      box.appendChild(r);
    });
    $('.pop-src').textContent = 'ADS-B · ' + (st.source || '').toUpperCase();
    $('.iss-upd').textContent = 'atualizado ' + new Date(st.upd).toLocaleTimeString('pt-BR');
    const c = fmode && F.plane ? F.plane : st.center;
    $('.ft-ext').href = `https://adsb.lol/?lat=${c.lat.toFixed(3)}&lon=${c.lon.toFixed(3)}&zoom=8` + (fmode && F.plane ? '&icao=' + F.plane.id : '');
    $('.ft-head').style.display = $('.ft-list').style.display = fmode ? 'none' : '';
    $('.iss-grid').style.display = $('.ft-legend').style.display = fmode ? 'none' : '';
  }
  $('.ft-center').onclick = (e) => { e.stopPropagation(); frame(); };
  async function refresh() {
    try {
      const url = fmode ? '/api/flights/find?code=' + encodeURIComponent(F.code) : `/api/flights?lat=${st.center.lat}&lon=${st.center.lon}&name=${encodeURIComponent(st.center.name || '')}`;
      const d = await (await fetch(url)).json();
      if (!st.alive || d.error) return;
      if (fmode) { if (d.plane) { ingest([d.plane]); st.sel = d.plane.id; F.plane = d.plane; } if (d.route) F.route = d.route; }
      else { ingest(d.planes); st.source = d.source; }
      st.upd = Date.now(); renderList(); renderSel();
    } catch (_) {}
  }
  const poll = setInterval(refresh, 15000), tick = setInterval(() => { if (st.sel) renderSel(); }, 2000);
  Holo.live({ card, draw, cardW: 340, onClose: () => { st.alive = false; clearInterval(poll); clearInterval(tick); } });
  renderList(); renderSel();
  setTimeout(frame, 50);
  logLine('ok', fmode ? 'voos: rastreando ' + F.code + (F.plane ? ' (no ar)' : ' (fora do ar)') : `voos: ${snap.count} aviões no ar perto de ${st.center.name} · ${snap.source}`);
}


/* =====================================================================
   🗺️ GPS NO GLOBO: a rota de verdade (OpenStreetMap) aparece no globo
   gigante, o globo mergulha até as ruas e vira um mapa holográfico 3D
   inclinado. Percurso animado (estilo Waze, sem trânsito ao vivo),
   passo a passo, rotas alternativas, carro/moto/a pé/bike e QR code
   para continuar no celular.
   ===================================================================== */
const GPS_MODES = { car: ['🚗', 'CARRO'], moto: ['🏍️', 'MOTO'], foot: ['🚶', 'A PÉ'], bike: ['🚲', 'BIKE'] };
const GPS_ALT_COL = document.body.dataset.sistema === '1' ? ['#ffffff', '#4fffb0'] : ['#ffd166', '#c49bff'];   // cores das rotas alternativas (visual holograma)
// visual do mapa: 'escuro' (cinza sóbrio, estilo Google Maps à noite) ou 'holo' (pintado na cor do tema)
let gpsLook = (() => { try { return localStorage.getItem('athena_gps_look') === 'holo' ? 'holo' : 'escuro'; } catch (_) { return 'escuro'; } })();
const gpsShade = (hex, f) => {                     // escurece uma cor (f = quanto sobra: 0..1)
  const m = String(hex).trim().match(/^#?([0-9a-f]{3}|[0-9a-f]{6})$/i); if (!m) return 'rgba(10,30,40,1)';
  let h = m[1]; if (h.length === 3) h = h.replace(/./g, ch => ch + ch);
  const v = parseInt(h, 16); return `rgb(${Math.round((v >> 16 & 255) * f)},${Math.round((v >> 8 & 255) * f)},${Math.round((v & 255) * f)})`;
};
const gpsAltCol = (k, look = gpsLook) => look === 'holo' ? GPS_ALT_COL[k % 2] : ['#9aa3ad', '#7f8892'][k % 2];
// níveis do mapa escuro: medidos nos primeiros quadradinhos de verdade (cada servidor tem um cinza diferente)
const gpsLevels = { k: 1.17, c: 1.23, gen: 0, done: false, busy: false };
function gpsProbeLevels(urls, onDone) {
  if (gpsLevels.done || gpsLevels.busy || !urls.length) return;
  gpsLevels.busy = true;
  const hist = new Uint32Array(256); let left = urls.length, got = 0;
  const fin = () => {
    if (--left > 0) return;
    gpsLevels.busy = false;
    if (got) {
      let n = 0, mode = 0, best = 0; for (let i = 0; i < 256; i++) { n += hist[i]; if (i >= 6 && hist[i] > best) { best = hist[i]; mode = i; } }
      let acc = 0, hi = 255; for (let i = 0; i < 256; i++) { acc += hist[i]; if (acc >= n * 0.985) { hi = i; break; } }
      // leva o chão para ~20 e as ruas mais claras para ~134: o cinza escuro das referências, com as ruas bem legíveis
      if (hi - mode >= 10) {
        const L = mode, Hh = hi, o1 = 20, o2 = 134;
        // resolve brilho k e contraste c de (x·k − 128)·c + 128 = saída, para (L → o1) e (Hh → o2)
        const k = (128 * (o2 - o1)) / (Hh * (128 - o1) - L * (128 - o2));
        const c = (o1 - 128) / (L * k - 128);
        if (isFinite(k) && isFinite(c)) { gpsLevels.k = Math.max(0.6, Math.min(2.6, k)); gpsLevels.c = Math.max(0.8, Math.min(2.6, c)); }
      }
      gpsLevels.done = true; gpsLevels.gen++;
      logLine('info', `GPS: mapa calibrado (chão ${mode} · ruas ${hi} → brilho ${gpsLevels.k.toFixed(2)}, contraste ${gpsLevels.c.toFixed(2)})`);
      onDone && onDone();
    }
  };
  const cv = document.createElement('canvas'); cv.width = cv.height = 128; const g = cv.getContext('2d', { willReadFrequently: true });
  urls.forEach(u => {
    const im = new Image(); im.crossOrigin = 'anonymous';
    im.onload = () => { try { g.clearRect(0, 0, 128, 128); g.drawImage(im, 0, 0, 128, 128); const d = g.getImageData(0, 0, 128, 128).data;
      for (let i = 0; i < d.length; i += 4) hist[Math.round(d[i] * 0.299 + d[i + 1] * 0.587 + d[i + 2] * 0.114)]++; got++; } catch (_) {} fin(); };
    im.onerror = fin; im.src = u;
  });
}
const gpsLoc = () => { try { return JSON.parse(localStorage.getItem('athena_gps_here') || 'null'); } catch (_) { return null; } };
function gpsSaveLoc(o) {
  try { o ? localStorage.setItem('athena_gps_here', JSON.stringify(o)) : localStorage.removeItem('athena_gps_here'); } catch (_) {}
  gpsPaintLoc();
}
function gpsPaintLoc() {
  const el = document.getElementById('gps-loc-now'), L = gpsLoc();
  if (!el) return;
  el.textContent = L ? '📍 ' + (L.label || (L.lat.toFixed(4) + ', ' + L.lon.toFixed(4))) + (L.src === 'browser' ? ' (navegador)' : '') : 'Ainda não definida: o GPS sai do centro da sua cidade.';
  el.classList.toggle('on', !!L);
}
async function gpsSetAddress() {
  const inp = document.getElementById('gps-loc-in'), q = (inp.value || '').trim(); if (!q) return;
  const el = document.getElementById('gps-loc-now'); el.textContent = 'Procurando...';
  try {
    const d = await (await fetch('/api/gps/search?q=' + encodeURIComponent(q))).json();
    if (!d.place) { el.textContent = 'Não encontrei esse endereço. Tente com o bairro e a cidade.'; return; }
    gpsSaveLoc({ lat: d.place.lat, lon: d.place.lon, label: [d.place.name, d.place.label].filter(Boolean).join(' · '), src: 'address' });
    inp.value = ''; logLine('ok', 'GPS: localização salva (' + d.place.name + ')');
  } catch (_) { el.textContent = 'Não consegui procurar agora.'; }
}
function gpsUseBrowser() {
  const el = document.getElementById('gps-loc-now');
  if (!navigator.geolocation) { el.textContent = 'Este navegador não dá a localização.'; return; }
  el.textContent = 'Pedindo a localização ao navegador...';
  navigator.geolocation.getCurrentPosition(async (pos) => {
    const lat = pos.coords.latitude, lon = pos.coords.longitude;
    let label = '';
    try { label = (await (await fetch(`/api/gps/reverse?lat=${lat}&lon=${lon}`)).json()).label || ''; } catch (_) {}
    gpsSaveLoc({ lat, lon, label: label || 'minha localização', src: 'browser', acc: Math.round(pos.coords.accuracy || 0) });
    logLine('ok', 'GPS: localização do navegador salva' + (pos.coords.accuracy ? ' (±' + Math.round(pos.coords.accuracy) + ' m)' : ''));
  }, (err) => { el.textContent = err.code === 1 ? 'O navegador não deu permissão. Digite o endereço acima.' : 'Não consegui a localização agora.'; },
  { enableHighAccuracy: true, timeout: 12000, maximumAge: 60000 });
}
setTimeout(gpsPaintLoc, 0);

// ícones das manobras (setas em SVG)
const GPS_PATH = {
  start: 'M12 21V6M7 11l5-5 5 5M12 3.5v.01', straight: 'M12 21V4M6.5 9.5 12 4l5.5 5.5',
  right: 'M7 21v-8a4 4 0 0 1 4-4h8M15 5l4 4-4 4', left: 'M17 21v-8a4 4 0 0 0-4-4H5M9 5 5 9l4 4',
  slight_r: 'M9 21v-7l8-8M11 6h6v6', slight_l: 'M15 21v-7L7 6M13 6H7v6',
  sharp_r: 'M8 3v10l9 7M11 20h6v-6', sharp_l: 'M16 3v10l-9 7M13 20H7v-6',
  uturn: 'M16 21V10a4.5 4.5 0 0 0-9 0v7M3.5 13.5 7 17l3.5-3.5',
  keep_r: 'M8 21v-6l8-8V3M8 15V3M13 6l3-3 3 3', keep_l: 'M16 21v-6L8 7V3M16 15V3M5 6l3-3 3 3',
  ramp_r: 'M9 21v-7l8-8M11 6h6v6', ramp_l: 'M15 21v-7L7 6M13 6H7v6', exit_r: 'M9 21v-7l8-8M11 6h6v6', exit_l: 'M15 21v-7L7 6M13 6H7v6',
  merge: 'M12 21v-8M12 13 6 5M12 13l6-8', round: 'M12 21v-4M12 17a4.5 4.5 0 1 0-4.5-4.5M4 9.5 7.5 13 11 9.5', round_out: 'M12 21v-4M12 17a4.5 4.5 0 1 1 4.5-4.5M20 9.5 16.5 13 13 9.5',
  dest: 'M6 21V4h11l-2.5 4L17 12H6', dest_r: 'M6 21V4h11l-2.5 4L17 12H6', dest_l: 'M6 21V4h11l-2.5 4L17 12H6', ferry: 'M3 17c2 1.5 4 1.5 6 0s4-1.5 6 0 4 1.5 6 0M6 14V9h12v5M9 9V5h6v4',
};
const gpsIcon = (k) => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="${GPS_PATH[k] || GPS_PATH.straight}"/></svg>`;
const gpsKm = (km) => km < 1 ? (Math.max(10, Math.round(km * 1000 / 10) * 10)) + ' m' : (km < 100 ? km.toFixed(1) : Math.round(km).toLocaleString('pt-BR')).replace('.', ',') + ' km';
const gpsMin = (m) => { m = Math.max(1, Math.round(m)); if (m < 60) return m + ' min'; const h = Math.floor(m / 60), r = m % 60; return h + ' h' + (r ? ' ' + String(r).padStart(2, '0') : ''); };
const gpsEta = (sec) => new Date(Date.now() + sec * 1000).toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
const gpsW = (lat, lon) => { const s = Math.sin(Math.max(-85, Math.min(85, lat)) * Math.PI / 180); return [(lon + 180) / 360 * 256, (0.5 - Math.log((1 + s) / (1 - s)) / (4 * Math.PI)) * 256]; };
const gpsLL = (wx, wy) => [Math.atan(Math.sinh(Math.PI * (1 - 2 * wy / 256))) * 180 / Math.PI, wx / 256 * 360 - 180];
