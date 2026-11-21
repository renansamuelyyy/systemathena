// Athena · mapa de voos, clima, chuva, satélites e terremotos

function showFlightsMap(payload) {   // versão "mapa + globo", no estilo da ISS
  const snap = payload.snap; if (!snap) return;
  try { Holo.stop(true); } catch (_) {}
  clearPopups();
  const fmode = !!snap.flight, F = fmode ? snap.flight : null;
  const st = { planes: new Map(), sel: null, routes: {}, center: snap.center, radius: snap.radius_km || 300, alive: true, upd: Date.now(),
               source: snap.source || 'adsb.lol', tab: fmode ? 'sel' : 'list', hover: null };
  // ---------------------------------------------------------------- posições
  function ingest(list) {
    const now = performance.now(), seen = new Set();
    (list || []).forEach(p => {
      seen.add(p.id);
      const old = st.planes.get(p.id);
      const trail = old ? [...old.trail, ftPos(old, now)].slice(-14) : [];
      if (p.km == null && st.center) p.km = Math.round(ftKm(st.center.lat, st.center.lon, p.lat, p.lon));
      st.planes.set(p.id, { ...p, t0: now, trail });
    });
    for (const [id, p] of st.planes) if (!seen.has(id) && now - p.t0 > 40000) st.planes.delete(id);
  }
  function ftPos(p, now) {   // o avião continua andando entre as atualizações
    if (p.ground || !p.gs) return [p.lat, p.lon];
    const sec = Math.min(60, ((now || performance.now()) - p.t0) / 1000 + (p.seen || 0));
    return ftMove(p.lat, p.lon, p.trk, p.gs * sec / 3600);
  }
  if (fmode) { if (F.plane) ingest([F.plane]); st.sel = F.plane ? F.plane.id : null; if (F.route) st.routes[(F.plane || {}).cs || F.cs] = F.route; }
  else ingest(snap.planes);
  const nameOf = (p) => p.cs || p.reg || (p.id || '').toUpperCase();
  const selRoute = () => { const p = st.planes.get(st.sel); return p ? st.routes[p.cs] : (fmode && F && F.route) || null; };

  // ---------------------------------------------------------------- globo (visão geral, como a ISS)
  const lay = popupLayer.getBoundingClientRect(), orb = document.getElementById('orb-wrap').getBoundingClientRect();
  const PW = popupLayer.clientWidth, shift = -Math.min(160, PW * 0.2);
  const cw = Math.round(Math.max(380, Math.min(470, PW - (orb.left - lay.left + orb.width / 2 + shift + 120) - 20)));
  athenaSphere.earth(true);
  const c0 = fmode && F.plane ? F.plane : st.center;
  athenaSphere.locate([{ lat: c0.lat, lon: c0.lon }], shift);
  const globe = (ctx, P, info) => {
    if (!st.alive) return;
    const t = performance.now() / 1000, acc = cssAccent(), G = (la, lo) => athenaSphere.geo(la, lo);
    // a região vigiada: farol pulsando
    if (st.center && !fmode) {
      const q = P(G(st.center.lat, st.center.lon), 1.002);
      if (q[2] > 0) {
        for (let i = 0; i < 3; i++) { const ph = (t * 0.6 + i / 3) % 1; ctx.globalAlpha = (1 - ph) * 0.8; ctx.strokeStyle = acc; ctx.lineWidth = 1.4;
          ctx.beginPath(); ctx.arc(q[0], q[1], 3 + ph * 22, 0, Math.PI * 2); ctx.stroke(); }
        const top = P(G(st.center.lat, st.center.lon), 1.12);
        const g = ctx.createLinearGradient(q[0], q[1], top[0], top[1]); g.addColorStop(0, hexA(hx2(acc), 0.9)); g.addColorStop(1, hexA(hx2(acc), 0));
        ctx.globalAlpha = 1; ctx.strokeStyle = g; ctx.lineWidth = 2.5; ctx.beginPath(); ctx.moveTo(q[0], q[1]); ctx.lineTo(top[0], top[1]); ctx.stroke();
      }
    }
    // aviões: pontinhos coloridos
    for (const p of st.planes.values()) {
      const [la, lo] = ftPos(p), q = P(G(la, lo), 1 + 0.004 + (p.alt || 0) / 6371000 * 6);
      if (q[2] < 0.05) continue;
      ctx.globalAlpha = 0.95; ctx.fillStyle = p.ground ? '#7d8a93' : ftAltCol(p.alt || 0); ctx.beginPath(); ctx.arc(q[0], q[1], p.id === st.sel ? 2.8 : 1.6, 0, Math.PI * 2); ctx.fill();
    }
    // rota do selecionado: arco no céu de origem a destino, com o avião em cima
    const rt = selRoute();
    if (rt) {
      const A = G(rt.origin.lat, rt.origin.lon), B = G(rt.dest.lat, rt.dest.lon);
      const om = Math.acos(Math.max(-1, Math.min(1, A[0] * B[0] + A[1] * B[1] + A[2] * B[2]))), h = 0.02 + Math.min(0.12, om * 0.1);
      const at = (u) => { const k1 = om < 1e-5 ? 1 - u : Math.sin((1 - u) * om) / Math.sin(om), k2 = om < 1e-5 ? u : Math.sin(u * om) / Math.sin(om);
        return P([A[0] * k1 + B[0] * k2, A[1] * k1 + B[1] * k2, A[2] * k1 + B[2] * k2], 1 + h * Math.sin(Math.PI * u)); };
      const p = st.planes.get(st.sel); let prog = 1;
      if (p) { const [la, lo] = ftPos(p), a = ftKm(rt.origin.lat, rt.origin.lon, la, lo), b = ftKm(la, lo, rt.dest.lat, rt.dest.lon); prog = a / Math.max(1, a + b); }
      ctx.lineCap = 'round';
      for (const [u0, u1, dash, w, al] of [[0, prog, [], 2, 0.95], [prog, 1, [3, 5], 1.3, 0.6]]) {
        ctx.setLineDash(dash); ctx.strokeStyle = '#4fe6ff'; ctx.lineWidth = w; ctx.globalAlpha = al; ctx.beginPath(); let on = false;
        for (let i = 0; i <= 50; i++) { const q = at(u0 + (u1 - u0) * i / 50); if (q[3] || q[2] < -0.05) { on = false; continue; } on ? ctx.lineTo(q[0], q[1]) : (ctx.moveTo(q[0], q[1]), on = true); }
        ctx.stroke();
      }
      ctx.setLineDash([]); ctx.lineCap = 'butt';
      [0, 1].forEach(u => { const q = at(u); if (q[2] > 0) { ctx.globalAlpha = 1; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(q[0], q[1], 2.4, 0, Math.PI * 2); ctx.fill(); } });
      if (p) { const q = at(prog); if (!q[3]) { const g = ctx.createRadialGradient(q[0], q[1], 0, q[0], q[1], 10); g.addColorStop(0, 'rgba(255,255,255,.95)'); g.addColorStop(1, 'rgba(79,230,255,0)');
        ctx.globalAlpha = 1; ctx.fillStyle = g; ctx.beginPath(); ctx.arc(q[0], q[1], 10, 0, Math.PI * 2); ctx.fill(); } }
    }
    ctx.globalAlpha = 1;
  };
  const hx2 = (c) => /^#[0-9a-f]{6}$/i.test(c) ? c : '#4fd8ff';
  athenaSphere.overlay(globe);

  // ---------------------------------------------------------------- cartão
  const card = document.createElement('div'); card.className = 'img-pop flights'; card.style.width = cw + 'px';
  card._label = 'VOOS'; card._followShift = true; card._onClick = () => {};
  flightsCard = card;
  card.innerHTML = `
    <div class="pop-head"><span class="pop-id"></span>
      <span style="display:flex;gap:8px;align-items:center"><span class="pop-lock">● AO VIVO</span><button class="pop-close" title="Fechar (Esc)">×</button></span></div>
    <div class="iss-top"><div class="iss-kicker"></div><div class="st-big"><span data-k="n"></span><small data-k="city"></small></div></div>
    <div class="map-view ft-map"><canvas class="ft-cv"></canvas><div class="iss-map-tag ft-tag"></div>
      <div class="ft-zoom"><button data-z="1" title="Aproximar">+</button><button data-z="-1" title="Afastar">−</button><button data-z="0" title="Centralizar">◎</button></div>
      <div class="ft-credit"></div></div>
    <div class="iss-grid ft-grid">
      <div><b>MAIS PERTO</b><span data-k="near">—</span></div><div><b>MAIS ALTO</b><span data-k="high">—</span></div><div><b>MAIS RÁPIDO</b><span data-k="fast">—</span></div>
      <div><b>NO AR</b><span data-k="air">—</span></div><div><b>SUBINDO / DESCENDO</b><span data-k="vs">—</span></div><div><b>EM SOLO</b><span data-k="gnd">—</span></div>
    </div>
    <div class="ft-legend"><span><i style="background:#ffd84a"></i>ATÉ 1,5 KM</span><span><i style="background:#ff9a3c"></i>ATÉ 6 KM</span><span><i style="background:#4fe6ff"></i>ATÉ 10 KM</span><span><i style="background:#c49bff"></i>CRUZEIRO</span><span><i style="background:#7d8a93"></i>SOLO</span></div>
    <div class="iss-tabs ft-tabs"><button data-t="list"></button><button data-t="sel"></button></div>
    <div class="ft-panel"></div>
    <div class="iss-actions"><button class="ft-follow">◎ SEGUIR</button><a class="ft-ext" target="_blank" rel="noopener noreferrer">↗ ADSB.LOL</a></div>
    <div class="pop-foot"><span class="pop-src"></span><span class="iss-upd"></span></div>`;
  const $ = (q) => card.querySelector(q);
  $('.pop-close').onclick = (e) => { e.stopPropagation(); removePopup(card); };
  card.style.visibility = 'hidden'; popupLayer.appendChild(card);
  const ox = orb.left - lay.left + orb.width / 2 + shift;
  card.style.left = Math.max(8, Math.min(Math.max(ox + 130, PW - cw - 16), PW - cw - 8)) + 'px'; card.style.top = '14px';   // nunca passa da coluna (telas estreitas)
  card.style.maxHeight = (popupLayer.clientHeight - 28) + 'px';
  card.style.visibility = ''; requestAnimationFrame(() => card.classList.add('show'));
  makeDraggable(card); saveFrac(card); card._dragged = true;

  // ---------------------------------------------------------------- mapa de perto (quadradinhos reais + aviões)
  const view = $('.ft-map'), map = new HoloMap(view), cv = $('.ft-cv'), cx = cv.getContext('2d');
  let follow = fmode, dirty = true;
  map.onChange = () => { dirty = true; };
  map.onStyle = () => { $('.ft-credit').textContent = MAP_STYLES[map.style].credit; };
  $('.ft-credit').textContent = MAP_STYLES[map.style].credit;
  function fit(animate = true) {
    let lat = st.center.lat, lon = st.center.lon, z;
    const rt = fmode && F && F.route, p = st.planes.get(st.sel);
    if (rt) {
      const pts = [rt.origin, rt.dest].concat(p ? [{ lat: ftPos(p)[0], lon: ftPos(p)[1] }] : []);
      const s = Math.min(...pts.map(q => q.lat)), n = Math.max(...pts.map(q => q.lat)), w = Math.min(...pts.map(q => q.lon)), e = Math.max(...pts.map(q => q.lon));
      lat = (s + n) / 2; lon = (w + e) / 2; z = map.fitZoom(s, n, w, e, 34);
    } else if (fmode && p) { [lat, lon] = ftPos(p); z = 8; }
    else { const d = st.radius / 111, dl = d / Math.max(0.2, Math.cos(lat * Math.PI / 180)); z = map.fitZoom(lat - d, lat + d, lon - dl, lon + dl, 10); }
    animate ? map.flyTo(lat, lon, z, 2400) : (map.lat = lat, map.lon = lon, map.z = z, map.render());
  }
  map.lat = c0.lat; map.lon = c0.lon; map.z = 3; map.render();
  setTimeout(() => fit(true), 150);
  view.querySelectorAll('.ft-zoom button').forEach(b => b.onclick = (e) => { e.stopPropagation(); const z = +b.dataset.z; if (z) map.zoomBy(z); else { follow = false; paintFollow(); fit(true); } });
  // clique no mapa: escolhe o avião mais perto do clique
  let down = null;
  view.addEventListener('pointerdown', (e) => { down = [e.clientX, e.clientY]; });
  view.addEventListener('pointerup', (e) => {
    if (!down || Math.hypot(e.clientX - down[0], e.clientY - down[1]) > 5 || e.target.closest('.ft-zoom')) return;
    const r = view.getBoundingClientRect(), x = e.clientX - r.left, y = e.clientY - r.top;
    let best = null, bd = 18;
    for (const p of st.planes.values()) { const [px, py] = mapXY(...ftPos(p)); const d = Math.hypot(px - x, py - y); if (d < bd) { bd = d; best = p; } }
    if (best) selectPlane(best.id, true);
  });
  view.addEventListener('pointermove', (e) => {
    const r = view.getBoundingClientRect(), x = e.clientX - r.left, y = e.clientY - r.top; let best = null, bd = 14;
    for (const p of st.planes.values()) { const [px, py] = mapXY(...ftPos(p)); const d = Math.hypot(px - x, py - y); if (d < bd) { bd = d; best = p; } }
    const h = best ? best.id : null; if (h !== st.hover) { st.hover = h; view.style.cursor = h ? 'pointer' : ''; }
  });
  function mapXY(lat, lon) {
    const W = view.clientWidth, H = view.clientHeight, [fx, fy] = HoloMap.px(map.lat, map.lon, map.z), [x, y] = HoloMap.px(lat, lon, map.z);
    let dx = x - fx; const ww = 256 * Math.pow(2, map.z); if (dx > ww / 2) dx -= ww; if (dx < -ww / 2) dx += ww;
    return [dx + W / 2, y - fy + H / 2];
  }
  function drawMap(now) {
    const W = view.clientWidth, H = view.clientHeight, dpr = Math.min(2, devicePixelRatio || 1);
    if (cv.width !== Math.round(W * dpr) || cv.height !== Math.round(H * dpr)) { cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr); }
    cx.setTransform(dpr, 0, 0, dpr, 0, 0); cx.clearRect(0, 0, W, H);
    const t = now / 1000, acc = cssAccent(), kmPx = 256 * Math.pow(2, map.z) / 40075 / Math.max(0.2, Math.cos(map.lat * Math.PI / 180));
    // anel do raio + a cidade
    if (!fmode && st.center) {
      const [x, y] = mapXY(st.center.lat, st.center.lon), rr = st.radius * kmPx;
      cx.setLineDash([6, 6]); cx.lineDashOffset = -t * 10; cx.strokeStyle = acc; cx.globalAlpha = 0.4; cx.lineWidth = 1;
      cx.beginPath(); cx.arc(x, y, rr, 0, Math.PI * 2); cx.stroke(); cx.setLineDash([]);
      for (const f of [1 / 3, 2 / 3]) { cx.globalAlpha = 0.12; cx.beginPath(); cx.arc(x, y, rr * f, 0, Math.PI * 2); cx.stroke(); }
      // varredura de radar
      if (!liteOn) {
        const a0 = (t * 0.9) % (Math.PI * 2), g = cx.createConicGradient ? cx.createConicGradient(a0 - 0.9, x, y) : null;
        if (g) { g.addColorStop(0, hexA(hx2(acc), 0)); g.addColorStop(0.14, hexA(hx2(acc), 0.16)); g.addColorStop(0.145, hexA(hx2(acc), 0)); g.addColorStop(1, hexA(hx2(acc), 0));
          cx.globalAlpha = 1; cx.fillStyle = g; cx.beginPath(); cx.arc(x, y, rr, 0, Math.PI * 2); cx.fill(); }
      }
      cx.globalAlpha = 1; cx.fillStyle = acc; cx.beginPath(); cx.arc(x, y, 3.5, 0, Math.PI * 2); cx.fill();
      cx.strokeStyle = acc; cx.lineWidth = 1.2; cx.globalAlpha = 0.9; cx.beginPath(); cx.arc(x, y, 7 + ((t * 0.7) % 1) * 10, 0, Math.PI * 2); cx.globalAlpha = 1 - ((t * 0.7) % 1); cx.stroke();
    }
    // rota do selecionado
    const rt = selRoute(), sp = st.planes.get(st.sel);
    if (rt) {
      const R = Math.PI / 180, v = (q) => [Math.cos(q.lat * R) * Math.cos(q.lon * R), Math.cos(q.lat * R) * Math.sin(q.lon * R), Math.sin(q.lat * R)];
      const gc = (a, b, n) => { const A = v(a), B = v(b), om = Math.acos(Math.max(-1, Math.min(1, A[0] * B[0] + A[1] * B[1] + A[2] * B[2]))), out = [];
        for (let i = 0; i <= n; i++) { const u = i / n, k1 = om ? Math.sin((1 - u) * om) / Math.sin(om) : 1 - u, k2 = om ? Math.sin(u * om) / Math.sin(om) : u;
          const q = [A[0] * k1 + B[0] * k2, A[1] * k1 + B[1] * k2, A[2] * k1 + B[2] * k2]; out.push(mapXY(Math.atan2(q[2], Math.hypot(q[0], q[1])) / R, Math.atan2(q[1], q[0]) / R)); } return out; };
      const line = (pts, dash, w, al) => { cx.setLineDash(dash); cx.lineDashOffset = -t * 12; cx.strokeStyle = '#4fe6ff'; cx.lineWidth = w; cx.globalAlpha = al;
        cx.beginPath(); pts.forEach(([x, y], i) => i ? cx.lineTo(x, y) : cx.moveTo(x, y)); cx.stroke(); cx.setLineDash([]); };
      if (sp) { const [la, lo] = ftPos(sp); const cur = { lat: la, lon: lo };
        cx.shadowColor = '#4fe6ff'; cx.shadowBlur = liteOn ? 0 : 8; line(gc(rt.origin, cur, 40), [], 2.2, 0.95); cx.shadowBlur = 0; line(gc(cur, rt.dest, 40), [4, 6], 1.4, 0.7); }
      else line(gc(rt.origin, rt.dest, 60), [4, 6], 1.6, 0.85);
      [rt.origin, rt.dest].forEach(ap => { const [x, y] = mapXY(ap.lat, ap.lon); cx.globalAlpha = 1; cx.strokeStyle = '#4fe6ff'; cx.lineWidth = 1.5;
        cx.beginPath(); cx.arc(x, y, 6, 0, Math.PI * 2); cx.stroke(); cx.fillStyle = '#fff'; cx.beginPath(); cx.arc(x, y, 2.2, 0, Math.PI * 2); cx.fill();
        mapTag(x, y, ap.iata || ap.icao, '#4fe6ff', (ap.city || ap.name || '').toUpperCase().slice(0, 16)); });
    }
    // aviões
    const list = [...st.planes.values()], near = new Set(list.filter(p => !p.ground).sort((a, b) => (a.km || 0) - (b.km || 0)).slice(0, map.z > 9 ? 14 : 6).map(p => p.id));
    for (const p of list) {
      const [la, lo] = ftPos(p, now), [x, y] = mapXY(la, lo);
      if (x < -20 || y < -20 || x > W + 20 || y > H + 20) continue;
      const col = p.ground ? '#7d8a93' : ftAltCol(p.alt || 0), sel = p.id === st.sel, hov = p.id === st.hover;
      if (p.trail.length && !liteOn) {
        const pts = [...p.trail, [la, lo]].map(([a, b]) => mapXY(a, b));
        for (let i = 1; i < pts.length; i++) { cx.globalAlpha = 0.6 * i / pts.length; cx.strokeStyle = col; cx.lineWidth = sel ? 2 : 1.3;
          cx.beginPath(); cx.moveTo(pts[i - 1][0], pts[i - 1][1]); cx.lineTo(pts[i][0], pts[i][1]); cx.stroke(); }
      }
      if (sel) { const ph = (t % 1.6) / 1.6; cx.globalAlpha = 1 - ph; cx.strokeStyle = col; cx.lineWidth = 1.5; cx.beginPath(); cx.arc(x, y, 9 + ph * 16, 0, Math.PI * 2); cx.stroke();
        const g = cx.createRadialGradient(x, y, 0, x, y, 16); g.addColorStop(0, hexA(col, 0.55)); g.addColorStop(1, hexA(col, 0)); cx.globalAlpha = 1; cx.fillStyle = g; cx.beginPath(); cx.arc(x, y, 16, 0, Math.PI * 2); cx.fill(); }
      cx.save(); cx.translate(x, y); cx.rotate((p.trk || 0) * Math.PI / 180 - Math.PI / 2); const sc = sel ? 1.45 : hov ? 1.25 : 1.05;
      cx.beginPath(); FT_SHAPE.forEach(([px, py], i) => i ? cx.lineTo(px * sc, py * sc) : cx.moveTo(px * sc, py * sc)); cx.closePath();
      cx.globalAlpha = 1; cx.fillStyle = col; cx.shadowColor = col; cx.shadowBlur = liteOn ? 0 : 6; cx.fill(); cx.shadowBlur = 0;
      cx.strokeStyle = sel ? '#fff' : 'rgba(0,0,0,.65)'; cx.lineWidth = sel ? 1.2 : 0.8; cx.stroke(); cx.restore();
      if (sel || hov || near.has(p.id)) mapTag(x, y, nameOf(p), col, p.ground ? 'EM SOLO' : (Math.round((p.alt || 0) / 100) / 10).toLocaleString('pt-BR') + ' KM · ' + (p.gs || 0) + ' KM/H', sel || hov);
    }
    cx.globalAlpha = 1;
  }
  const tagBoxes = [];
  function mapTag(x, y, a, col, b, strong) {
    cx.font = "600 10.5px 'Share Tech Mono', monospace"; const w1 = cx.measureText(a).width; cx.font = "9.5px 'Share Tech Mono', monospace"; const w2 = b ? cx.measureText(b).width : 0;
    const w = Math.max(w1, w2) + 10, h = b ? 26 : 15, bx = x + 12, by = y - h - 4;
    if (!strong && tagBoxes.some(r => bx < r[0] + r[2] && bx + w > r[0] && by < r[1] + r[3] && by + h > r[1])) return;
    tagBoxes.push([bx, by, w, h]);
    cx.globalAlpha = 0.85; cx.strokeStyle = col; cx.lineWidth = 1; cx.beginPath(); cx.moveTo(x + 4, y - 4); cx.lineTo(bx, by + h); cx.stroke();
    cx.globalAlpha = 1; cx.fillStyle = 'rgba(2,8,14,.86)'; cx.fillRect(bx, by, w, h); cx.strokeRect(bx + .5, by + .5, w - 1, h - 1); cx.fillStyle = col; cx.fillRect(bx, by, 2, h);
    cx.fillStyle = '#fff'; cx.font = "600 10.5px 'Share Tech Mono', monospace"; cx.fillText(a, bx + 6, by + 11);
    if (b) { cx.fillStyle = col; cx.font = "9.5px 'Share Tech Mono', monospace"; cx.fillText(b, bx + 6, by + 22); }
  }
  let raf = 0, last = 0;
  const loop = (now) => { if (!st.alive) return; raf = requestAnimationFrame(loop);
    if (now - last < (liteOn ? 120 : 33)) return; last = now; tagBoxes.length = 0;
    if (follow) { const p = st.planes.get(st.sel); if (p && !map._dragging) { const [la, lo] = ftPos(p, now); if (Math.abs(la - map.lat) + Math.abs(lo - map.lon) > 1e-4 && !map._raf) { map.lat = la; map.lon = lo; map.render(); } } }
    drawMap(now); };
  raf = requestAnimationFrame(loop);

  // ---------------------------------------------------------------- abas e painel
  function selectPlane(id, fromMap) {
    st.sel = id; st.tab = 'sel';
    const p = st.planes.get(id);
    if (p && p.cs && st.routes[p.cs] === undefined) {
      st.routes[p.cs] = null;
      fetch('/api/flights/route?cs=' + encodeURIComponent(p.cs)).then(r => r.json()).then(d => { st.routes[p.cs] = d.route || null; renderPanel(); }).catch(() => {});
    }
    if (p && !fromMap) { const [la, lo] = ftPos(p); map.flyTo(la, lo, Math.max(map.z, 8.5), 1400); }
    if (p) { const [la, lo] = ftPos(p); athenaSphere.locate([{ lat: la, lon: lo }], shift); }
    renderAll();
  }
  function paintFollow() { const b = $('.ft-follow'); b.classList.toggle('on', follow); b.textContent = follow ? '◎ SEGUINDO O AVIÃO' : '◌ SEGUIR O SELECIONADO'; b.disabled = !st.sel; }
  $('.ft-follow').onclick = (e) => { e.stopPropagation(); if (!st.sel) return; follow = !follow; paintFollow(); if (follow) { const p = st.planes.get(st.sel); if (p) map.flyTo(...ftPos(p), Math.max(map.z, 9), 900); } };
  card.querySelectorAll('.ft-tabs button').forEach(b => b.onclick = (e) => { e.stopPropagation(); st.tab = b.dataset.t; renderAll(); });
  function renderPanel() {
    const box = $('.ft-panel');
    card.querySelectorAll('.ft-tabs button').forEach(b => b.classList.toggle('on', b.dataset.t === st.tab));
    const air = [...st.planes.values()].filter(p => !p.ground).sort((a, b) => (a.km || 0) - (b.km || 0));
    $('.ft-tabs [data-t=list]').textContent = 'AVIÕES (' + air.length + ')';
    const sp = st.planes.get(st.sel); $('.ft-tabs [data-t=sel]').textContent = sp ? '✈ ' + nameOf(sp) : (fmode ? '✈ ' + F.code : '✈ SELECIONADO');
    if (st.tab === 'list') {
      box.innerHTML = '<div class="ft-head"><span></span><span>VOO</span><span>ALT</span><span>VELOC.</span><span>DIST.</span></div><div class="ft-list"></div>';
      const L = box.querySelector('.ft-list');
      if (!air.length) L.innerHTML = '<div class="fs-noroute" style="padding:14px 8px">NENHUM AVIÃO NO AR AGORA</div>';
      air.slice(0, 80).forEach(p => {
        const r = document.createElement('div'); r.className = 'ft-row' + (p.id === st.sel ? ' on' : '');
        r.innerHTML = `<i></i><span><span class="c"></span> <span class="t"></span></span><span class="n"></span><span class="n"></span><span class="n"></span>`;
        r.querySelector('i').style.background = r.querySelector('i').style.color = ftAltCol(p.alt);
        r.querySelector('.c').textContent = nameOf(p); r.querySelector('.t').textContent = p.type || '';
        const ns = r.querySelectorAll('.n'); ns[0].textContent = (Math.round(p.alt / 100) / 10).toLocaleString('pt-BR') + ' km'; ns[1].textContent = p.gs + ' km/h'; ns[2].textContent = (p.km ?? '—') + ' km';
        r.onmouseenter = () => { st.hover = p.id; }; r.onmouseleave = () => { if (st.hover === p.id) st.hover = null; };
        r.onclick = (e) => { e.stopPropagation(); selectPlane(p.id); };
        L.appendChild(r);
      });
      L.addEventListener('wheel', (e) => e.stopPropagation(), { passive: true });
      return;
    }
    const p = sp, rt = selRoute();
    if (!p && !rt) { box.innerHTML = '<div class="fs-noroute" style="padding:16px 8px">CLIQUE NUM AVIÃO NO MAPA OU NA LISTA</div>'; return; }
    const fmtA = (m) => (Math.round((m || 0) / 100) / 10).toLocaleString('pt-BR') + ' km';
    let prog = 0, left = '';
    if (p && rt) { const [la, lo] = ftPos(p); const a = ftKm(rt.origin.lat, rt.origin.lon, la, lo), b = ftKm(la, lo, rt.dest.lat, rt.dest.lon); prog = Math.max(0, Math.min(1, a / Math.max(1, a + b)));
      if (p.gs > 50) { const mins = Math.round(b / p.gs * 60); left = 'faltam ' + Math.round(b).toLocaleString('pt-BR') + ' km · chega em ~' + (mins >= 60 ? Math.floor(mins / 60) + 'h' + String(mins % 60).padStart(2, '0') : mins + ' min'); } }
    box.innerHTML = `<div class="ft-sel on"><div class="fs-cs"><b></b><span></span></div><div class="fs-al"></div>` +
      (rt ? `<div class="fs-route"><div class="ap"><b></b><small></small></div><div class="fs-bar"><i style="width:${(prog * 100).toFixed(0)}%"></i><em style="left:${(prog * 100).toFixed(0)}%">✈</em></div><div class="ap r"><b></b><small></small></div></div><div class="fs-left"></div>`
          : '<div class="fs-noroute">ROTA NÃO DIVULGADA PARA ESTE VOO</div>') +
      (p ? `<div class="fs-grid"><div><b>ALTITUDE</b><span>${p.ground ? 'em solo' : fmtA(p.alt)}</span></div><div><b>VELOC.</b><span>${p.gs || 0} km/h</span></div>
            <div><b>VERTICAL</b><span>${p.vs > 1 ? '↗ ' + Math.round(p.vs) + ' m/s' : p.vs < -1 ? '↘ ' + Math.round(-p.vs) + ' m/s' : '→ nivelado'}</span></div><div><b>AVIÃO</b><span>${p.type || '—'}</span></div>
            <div><b>RUMO</b><span>${Math.round(p.trk || 0)}° ${['N', 'NE', 'L', 'SE', 'S', 'SO', 'O', 'NO'][Math.round((p.trk || 0) / 45) % 8]}</span></div><div><b>MATRÍCULA</b><span>${p.reg || '—'}</span></div>
            <div><b>DISTÂNCIA</b><span>${p.km != null ? p.km + ' km' : '—'}</span></div><div><b>TRANSPONDER</b><span>${(p.id || '').toUpperCase()}</span></div></div>`
         : '<div class="fs-noroute">FORA DO AR AGORA (EM SOLO OU SEM SINAL)</div>') + '</div>';
    box.querySelector('.fs-cs b').textContent = p ? nameOf(p) : (F ? F.code : '');
    box.querySelector('.fs-cs span').textContent = p && p.type ? p.type : '';
    box.querySelector('.fs-al').textContent = rt ? (rt.airline || '') : '';
    if (rt) {
      const aps = box.querySelectorAll('.ap');
      aps[0].querySelector('b').textContent = rt.origin.iata || rt.origin.icao; aps[0].querySelector('small').textContent = rt.origin.city || rt.origin.name;
      aps[1].querySelector('b').textContent = rt.dest.iata || rt.dest.icao; aps[1].querySelector('small').textContent = rt.dest.city || rt.dest.name;
      box.querySelector('.fs-left').textContent = left;
    }
  }
  function renderAll() {
    const air = [...st.planes.values()].filter(p => !p.ground).sort((a, b) => (a.km || 0) - (b.km || 0)), gnd = st.planes.size - air.length;
    $('.pop-id').textContent = '▸ ESPAÇO AÉREO // ' + (fmode ? 'VOO ' + F.code : (st.center.name || '').toUpperCase());
    $('.iss-kicker').textContent = fmode ? 'RASTREANDO O VOO ' + F.code + (F.plane ? ' · NO AR' : ' · FORA DO AR') : 'AVIÕES NO AR · RAIO DE ' + st.radius + ' KM';
    const sp = fmode ? st.planes.get(st.sel) : null;
    $('[data-k="n"]').textContent = fmode ? (sp ? nameOf(sp) : F.code) : air.length;
    $('[data-k="city"]').textContent = fmode ? (selRoute() ? (selRoute().origin.iata + ' → ' + selRoute().dest.iata) : '') : 'sobre ' + (st.center.name || 'você');
    const near = air[0], high = air.slice().sort((a, b) => b.alt - a.alt)[0], fast = air.slice().sort((a, b) => b.gs - a.gs)[0];
    $('[data-k="near"]').textContent = near ? nameOf(near) + ' · ' + near.km + ' km' : '—';
    $('[data-k="high"]').textContent = high ? (Math.round(high.alt / 100) / 10).toLocaleString('pt-BR') + ' km' : '—';
    $('[data-k="fast"]').textContent = fast ? fast.gs + ' km/h' : '—';
    $('[data-k="air"]').textContent = air.length;
    $('[data-k="vs"]').textContent = air.filter(p => p.vs > 1).length + ' ↗ · ' + air.filter(p => p.vs < -1).length + ' ↘';
    $('[data-k="gnd"]').textContent = gnd;
    $('.ft-grid').style.display = $('.ft-legend').style.display = fmode ? 'none' : '';
    $('.ft-tabs').style.display = fmode ? 'none' : '';
    $('.ft-tag').textContent = fmode ? 'ROTA · AO VIVO' : 'ESPAÇO AÉREO · AO VIVO · ADS-B';
    $('.pop-src').textContent = 'ADS-B · ' + (st.source || '').toUpperCase() + ' · ROTAS: ADSBDB';
    $('.iss-upd').textContent = 'atualizado ' + new Date(st.upd).toLocaleTimeString('pt-BR');
    const c = sp || st.center;
    $('.ft-ext').href = `https://adsb.lol/?lat=${c.lat.toFixed(3)}&lon=${c.lon.toFixed(3)}&zoom=8` + (sp ? '&icao=' + sp.id : '');
    paintFollow(); renderPanel();
  }
  async function refresh() {
    try {
      const url = fmode ? '/api/flights/find?code=' + encodeURIComponent(F.code) : `/api/flights?lat=${st.center.lat}&lon=${st.center.lon}&name=${encodeURIComponent(st.center.name || '')}`;
      const d = await (await fetch(url)).json();
      if (!st.alive || d.error) return;
      if (fmode) { if (d.plane) { ingest([d.plane]); st.sel = d.plane.id; F.plane = d.plane; } if (d.route) F.route = d.route; }
      else { ingest(d.planes); st.source = d.source; }
      st.upd = Date.now();
      const keepScroll = (($('.ft-list') || {}).scrollTop) || 0; renderAll(); const l = $('.ft-list'); if (l) l.scrollTop = keepScroll;
    } catch (_) {}
  }
  const poll = setInterval(refresh, 15000), tick = setInterval(() => { if (st.tab === 'sel' && st.sel) renderPanel(); }, 2000);
  card._onRemove = () => {
    st.alive = false; clearInterval(poll); clearInterval(tick); cancelAnimationFrame(raf); cancelAnimationFrame(map._raf);
    if (flightsCard === card) flightsCard = null;
    athenaSphere.overlay(null);
    if (athenaSphere.state === 'earth') athenaSphere.earth(false);
  };
  renderAll();
  logLine('ok', fmode ? 'voos: rastreando ' + F.code + (F.plane ? ' (no ar)' : ' (fora do ar)') : `voos: ${snap.count} aviões no ar perto de ${st.center.name} · ${snap.source}`);
}
document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && flightsCard && flightsCard.isConnected && !document.getElementById('lightbox').classList.contains('open') && !e.target.closest('input, textarea')) removePopup(flightsCard); });

/* =====================================================================
   CLIMA AO VIVO: nuvens, chuva, raios e vento no globo (Open-Meteo)
   ===================================================================== */
const CL_KIND = (c) => c >= 95 ? 'storm' : (c >= 51 && c <= 67) || (c >= 80 && c <= 82) ? 'rain' : (c >= 71 && c <= 77) || c === 85 || c === 86 ? 'snow' : c === 45 || c === 48 ? 'fog' : c >= 2 ? 'cloud' : 'clear';
const CL_ICON = { clear: '☀️', cloud: '☁️', rain: '🌧️', storm: '⛈️', snow: '🌨️', fog: '🌫️', drizzle: '🌦️' };
const clRainCol = (p) => p >= 4 ? '#ff4d6a' : p >= 1.5 ? (document.body.dataset.sistema === '1' ? '#ff9aa8' : '#ffb020') : p >= 0.5 ? '#3fd47a' : p >= 0.1 ? '#4fb8ff' : 'rgba(255,255,255,.12)';
// "carimbos" de nuvem prontos (desenhar uma imagem é bem mais leve que um gradiente por quadro)
const CL_SPR = {};
function clSprite(kind) {
  if (CL_SPR[kind]) return CL_SPR[kind];
  const c = document.createElement('canvas'); c.width = c.height = 128; const x = c.getContext('2d');
  const col = { cloud: [226, 236, 244], rain: [150, 170, 196], storm: [92, 88, 128], snow: [240, 248, 255], fog: [200, 210, 220], flash: [235, 240, 255],
                r1: [79, 184, 255], r2: [63, 212, 122], r3: [255, 176, 32], r4: [255, 77, 106] }[kind];
  // 5 bolhas sobrepostas: borda irregular, miolo mais denso
  for (let i = 0; i < 6; i++) {
    const a = i / 6 * Math.PI * 2, rr = i === 0 ? 0 : 22, cx = 64 + Math.cos(a) * rr, cy = 64 + Math.sin(a) * rr * 0.8, R = i === 0 ? 44 : 30 + (i % 3) * 5;
    const g = x.createRadialGradient(cx, cy, 0, cx, cy, R);
    g.addColorStop(0, `rgba(${col},.55)`); g.addColorStop(0.55, `rgba(${col},.28)`); g.addColorStop(1, `rgba(${col},0)`);
    x.fillStyle = g; x.beginPath(); x.arc(cx, cy, R, 0, Math.PI * 2); x.fill();
  }
  return (CL_SPR[kind] = c);
}
let climaToken = 0;
function showClima(payload) {
  const snap = payload.snap; if (!snap || !snap.now) return;
  const my = ++climaToken;
  const st = { snap, alive: true, layers: { clouds: true, radar: false, wind: true }, flash: 0, bolts: [], drops: [], splash: [], wind: [], puffs: [], last: performance.now(), upd: Date.now() };
  const C = () => st.snap.center;
  // ---------------------------------------------------------------- campo (grade 7×7) → nuvens e vento
  function field(lat, lon) {   // interpolação bilinear na grade 7×7 (sem "bolhas" em volta de cada ponto)
    const g = st.snap.grid || [], n = 7;
    if (g.length !== n * n) return { p: st.snap.now.p, cc: st.snap.now.cc, code: st.snap.now.code, ws: st.snap.now.ws, dir: (st.snap.now.wd + 180) % 360 };
    const la0 = g[0].lat, la1 = g[n * n - 1].lat, lo0 = g[0].lon, lo1 = g[n - 1].lon;
    const fi = Math.max(0, Math.min(n - 1.0001, (lat - la0) / (la1 - la0) * (n - 1))), fj = Math.max(0, Math.min(n - 1.0001, (lon - lo0) / (lo1 - lo0) * (n - 1)));
    const i = Math.floor(fi), j = Math.floor(fj), u = fi - i, v = fj - j, su = u * u * (3 - 2 * u), sv = v * v * (3 - 2 * v);
    const q00 = g[i * n + j], q01 = g[i * n + j + 1], q10 = g[(i + 1) * n + j], q11 = g[(i + 1) * n + j + 1];
    const mix = (k) => (q00[k] * (1 - sv) + q01[k] * sv) * (1 - su) + (q10[k] * (1 - sv) + q11[k] * sv) * su;
    const vec = (q) => { const a = (q.wd + 180) * Math.PI / 180; return [Math.sin(a) * q.ws, Math.cos(a) * q.ws]; };
    const V = [q00, q01, q10, q11].map(vec), wx = (V[0][0] * (1 - sv) + V[1][0] * sv) * (1 - su) + (V[2][0] * (1 - sv) + V[3][0] * sv) * su,
          wy = (V[0][1] * (1 - sv) + V[1][1] * sv) * (1 - su) + (V[2][1] * (1 - sv) + V[3][1] * sv) * su;
    const near = [q00, q01, q10, q11][(u > 0.5 ? 2 : 0) + (v > 0.5 ? 1 : 0)];
    return { p: mix('p'), cc: mix('cc'), ws: Math.hypot(wx, wy), dir: Math.atan2(wx, wy) * 180 / Math.PI, code: near.code };
  }
  // ---------------------------------------------------------------- textura de nuvem (ruído fractal com "dobra", parece imagem de satélite)
  const NS = 512;
  function cloudNoise() {
    if (window.__clNoise) return window.__clNoise;
    const P = 128, rnd = new Float32Array(P * P); let sd = 1337; const rand = () => (sd = (sd * 16807) % 2147483647) / 2147483647;
    for (let i = 0; i < rnd.length; i++) rnd[i] = rand();
    const vn = (x, y, per) => {   // ruído de valor periódico (emenda sem costura)
      const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi, u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf);
      const a = rnd[((yi % per + per) % per) * P + ((xi % per + per) % per)], b = rnd[((yi % per + per) % per) * P + (((xi + 1) % per + per) % per)];
      const c = rnd[(((yi + 1) % per + per) % per) * P + ((xi % per + per) % per)], d = rnd[(((yi + 1) % per + per) % per) * P + (((xi + 1) % per + per) % per)];
      return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
    };
    const fbm = (x, y) => { let s = 0, amp = 0.5, f = 1; for (let o = 0; o < 5; o++) { s += amp * vn(x * f, y * f, 8 * f); f *= 2; amp *= 0.5; } return s / 0.97; };
    const out = new Float32Array(NS * NS);
    for (let j = 0; j < NS; j++) for (let i = 0; i < NS; i++) {
      const x = i / NS * 8, y = j / NS * 8;
      const wx = fbm(x + 1.7, y + 9.2) * 2.2, wy = fbm(x + 8.3, y + 2.8) * 2.2;   // dobra: dá os fiapos e redemoinhos
      out[j * NS + i] = fbm(x + wx, y + wy);
    }
    let mn = 1, mx = 0; for (const v of out) { if (v < mn) mn = v; if (v > mx) mx = v; }
    for (let i = 0; i < out.length; i++) out[i] = (out[i] - mn) / (mx - mn);
    return (window.__clNoise = out);
  }
  // máscaras da região (o que cada pedaço do céu tem): nuvens, chuva, tempestade
  const FN = liteOn ? 120 : 200;
  function buildFields() {
    const half = (st.snap.grid_km || 420) / 2, c = C(), dlat = half / 111, dlon = half / (111 * Math.max(0.2, Math.cos(c.lat * Math.PI / 180)));
    const cc = new Float32Array(FN * FN), pp = new Float32Array(FN * FN), ex = new Float32Array(FN * FN);
    for (let j = 0; j < FN; j++) for (let i = 0; i < FN; i++) {
      const lat = c.lat + dlat - 2 * dlat * j / (FN - 1), lon = c.lon - dlon + 2 * dlon * i / (FN - 1), f = field(lat, lon), k = j * FN + i;
      cc[k] = f.cc / 100; pp[k] = f.p;
      const rr = Math.hypot(i / (FN - 1) * 2 - 1, j / (FN - 1) * 2 - 1), e = Math.max(0, Math.min(1, (1.02 - rr) / 0.38)); ex[k] = e * e * (3 - 2 * e);   // borda redonda e suave
    }
    const cv1 = document.createElement('canvas'), cv2 = document.createElement('canvas'); cv1.width = cv1.height = cv2.width = cv2.height = FN;
    st.fields = { cc, pp, ex, clouds: cv1, radar: cv2, cimg: cv1.getContext('2d').createImageData(FN, FN), rimg: cv2.getContext('2d').createImageData(FN, FN),
                  corners: [[c.lat + dlat, c.lon - dlon], [c.lat + dlat, c.lon + dlon], [c.lat - dlat, c.lon - dlon]], N: FN, dlat, dlon };
    // células de tempestade (onde caem os raios) e de chuva (onde caem as gotas)
    st.cells = (st.snap.grid || []).filter(q => q.p >= 0.2).map(q => ({ ...q, storm: q.code >= 95 || q.p >= 4, bolt: 0.5 + Math.random() * 4, lit: 0 }));
  }
  // radar no estilo dos meteorologistas: faixas de cor com bordas irregulares
  const RADAR = [[0.12, [30, 70, 255]], [0.25, [0, 200, 80]], [0.7, [205, 165, 0]], [1.6, [255, 26, 26]], [3.4, [150, 0, 0]], [7, [255, 60, 220]]];
  let off = [0, 0], tex = 0;
  function paintFields(dt) {
    const F = st.fields, N = cloudNoise(), n = F.N, ci = F.cimg.data, ri = F.rimg.data;
    // a textura anda com o vento (direção e velocidade do centro da região)
    const w = field(C().lat, C().lon), a = (w.dir || 0) * Math.PI / 180, sp = (w.ws || 10) * 0.05;
    off[0] = (off[0] + Math.sin(a) * sp * dt * 6) % NS; off[1] = (off[1] - Math.cos(a) * sp * dt * 6) % NS;
    const ox = off[0] + NS * 4, oy = off[1] + NS * 4, sc = NS / n * 0.9, doRadar = st.layers.radar, t = performance.now() / 1000;
    for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) {
      const k = j * n + i, k4 = k * 4;
      const nx = ((i * sc - ox) | 0) & (NS - 1), ny = ((j * sc - oy) | 0) & (NS - 1), v = N[ny * NS + nx];
      const cov = F.cc[k], p = F.pp[k], e = F.ex[k];
      // nuvem: limiar baixa conforme a cobertura; chuva forte deixa o miolo denso e brilhante (topo das torres)
      const thr = 1.0 - cov * 0.78 - Math.min(0.22, p * 0.05), s1 = Math.max(0, Math.min(1, (v - thr + 0.12) / 0.34)), al = s1 * s1 * (3 - 2 * s1);
      const core = Math.min(1, p / 5);
      // textura sempre visível: o brilho segue o ruído (topos de nuvem mais altos = mais claros), o miolo da tempestade fica quase branco
      const tx = Math.pow(v, 1.15), lum = 95 + 160 * Math.min(1, tx * 0.85 + core * 0.35 * tx + 0.08);
      ci[k4] = lum - 8; ci[k4 + 1] = lum - 3; ci[k4 + 2] = Math.min(255, lum + 9); ci[k4 + 3] = 255 * e * Math.min(0.93, al * (0.42 + tx * 0.5 + core * 0.15));
      if (doRadar) {
        const q = p * (0.35 + 1.3 * N[((ny + 157) & (NS - 1)) * NS + ((nx + 311) & (NS - 1))]);
        let col = null; for (let z = RADAR.length - 1; z >= 0; z--) if (q >= RADAR[z][0]) { col = RADAR[z][1]; break; }
        if (col) { ri[k4] = col[0]; ri[k4 + 1] = col[1]; ri[k4 + 2] = col[2]; ri[k4 + 3] = 235 * e; } else ri[k4 + 3] = 0;
      }
    }
    F.clouds.getContext('2d').putImageData(F.cimg, 0, 0);
    if (doRadar) F.radar.getContext('2d').putImageData(F.rimg, 0, 0);
  }
  function drawField(ctx, P, G, img, alpha, smooth = true) {
    const [A, B, Cc] = st.fields.corners.map(([la, lo]) => P(G(la, lo), 1.004)), N = st.fields.N;
    if (A[2] < 0 && B[2] < 0 && Cc[2] < 0) return;
    ctx.save(); ctx.transform((B[0] - A[0]) / N, (B[1] - A[1]) / N, (Cc[0] - A[0]) / N, (Cc[1] - A[1]) / N, A[0], A[1]);
    ctx.imageSmoothingEnabled = smooth; ctx.imageSmoothingQuality = 'high'; ctx.globalAlpha = alpha; ctx.drawImage(img, 0, 0); ctx.restore();
  }
  // tela (x,y) de um ponto da região
  function newWind() { const [la, lo] = ftMove(C().lat, C().lon, Math.random() * 360, Math.sqrt(Math.random()) * (st.half || 210) * 1.1); return { lat: la, lon: lo, life: Math.random() * 4, trail: [] }; }
  function seedPuffs() {
    st.half = (st.snap.grid_km || 420) / 2;
    st.wind = Array.from({ length: liteOn ? 60 : 160 }, () => newWind());
    try { buildFields(); } catch (e) { console.error('[clima]', e); st.fields = null; }
  }
  seedPuffs();

  // ---------------------------------------------------------------- desenho (camada do globo)
  let tick = 0;
  function draw(ctx, P, info, o, H) {
    const now = performance.now(), dt = Math.min(0.05, (now - st.last) / 1000); st.last = now;
    const t = now / 1000, W = o.W, G = H.geo, n = st.snap.now;
    const inView = (q, m = 60) => q[0] > o.view[0] - m && q[0] < o.view[2] + m && q[1] > o.view[1] - m && q[1] < o.view[3] + m;
    const kmPx = o.RR / 6371;
    // nuvens (imagem de satélite) e radar: recalculados a cada 2 quadros
    if (st.fields) {
      if ((tick++ & 1) === 0 || !st.painted) { paintFields(dt * 2); st.painted = true; }
      if (st.layers.clouds) drawField(ctx, P, G, st.fields.clouds, W);
      if (st.layers.radar) drawField(ctx, P, G, st.fields.radar, W * 0.82, true);
    }
    // vento: partículas que seguem o vento e deixam um rastro
    if (st.layers.wind) {
      ctx.lineWidth = 1.1; ctx.strokeStyle = '#dff6ff'; ctx.lineCap = 'round';
      for (const w of st.wind) {
        const f = field(w.lat, w.lon), sp = (f.ws || 10) / 3.2;
        [w.lat, w.lon] = ftMove(w.lat, w.lon, f.dir, sp * dt);
        w.trail.push([w.lat, w.lon]); if (w.trail.length > 12) w.trail.shift();
        w.life -= dt;
        if (w.life < 0 || ftKm(w.lat, w.lon, C().lat, C().lon) > st.half * 1.25) { Object.assign(w, newWind(), { life: 3 + Math.random() * 3 }); continue; }
        if (w.trail.length < 2) continue;
        const pts = w.trail.map(([a, b]) => P(G(a, b), 1.005));
        if (pts[0][2] < 0.05) continue;
        for (let i = 1; i < pts.length; i++) { ctx.globalAlpha = W * 0.4 * (i / pts.length) * Math.min(1, w.life); ctx.beginPath(); ctx.moveTo(pts[i - 1][0], pts[i - 1][1]); ctx.lineTo(pts[i][0], pts[i][1]); ctx.stroke(); }
      }
      ctx.lineCap = 'butt';
    }
    // células de chuva e tempestade: gotas, respingos e relâmpagos
    const cellPx = (st.snap.grid_km / 6) * kmPx;
    for (const c of st.cells || []) {
      const v = P(G(c.lat, c.lon), 1.006); if (v[2] < 0.05 || !inView(v, 150)) continue;
      if (!liteOn) {
        const k = Math.min(9, 1.5 + c.p * 1.6), dirA = Math.sin(((c.wd || 0) + 180) * Math.PI / 180);
        for (let i = 0; i < k; i++) if (Math.random() < 0.85 && st.drops.length < 520)
          st.drops.push({ x: v[0] + (Math.random() - 0.5) * cellPx * 1.3, y: v[1] + (Math.random() - 0.75) * cellPx * 1.1, v: 260 + Math.random() * 160, life: 0.22 + Math.random() * 0.3,
                          sx: dirA * 70, storm: c.storm });
        if (c.p >= 0.6 && Math.random() < 0.06 * k) st.splash.push({ x: v[0] + (Math.random() - 0.5) * cellPx * 1.3, y: v[1] + (Math.random() - 0.4) * cellPx, a: 0 });
      }
      if (c.storm && st.layers.clouds) {
        c.bolt -= dt;
        if (c.bolt < 0) { c.bolt = 1.2 + Math.random() * 4.5; c.lit = 0.4; const jx = (Math.random() - 0.5) * cellPx, jy = (Math.random() - 0.5) * cellPx;
          c.lx = v[0] + jx; c.ly = v[1] + jy; if (Math.random() < 0.6) st.bolts.push(makeBolt(c.lx, c.ly, cellPx * 0.8)); st.flash = Math.max(st.flash, 0.55); }
        if (c.lit > 0) { c.lit -= dt; const R = cellPx * 0.9; ctx.globalCompositeOperation = 'lighter';
          ctx.globalAlpha = W * Math.min(1, c.lit * 3) * (0.55 + 0.45 * Math.random()); ctx.drawImage(clSprite('flash'), c.lx - R, c.ly - R, R * 2, R * 2); ctx.globalCompositeOperation = 'source-over'; }
      }
    }
    ctx.lineWidth = 1; ctx.lineCap = 'round';
    st.drops = st.drops.filter(d => { d.life -= dt; d.x += d.sx * dt; d.y += d.v * dt; if (d.life <= 0) return false;
      ctx.globalAlpha = W * Math.min(1, d.life * 4) * 0.6; ctx.strokeStyle = d.storm ? '#c9d8ff' : '#a9d8ff';
      ctx.beginPath(); ctx.moveTo(d.x, d.y); ctx.lineTo(d.x - d.sx * 0.03, d.y - 9); ctx.stroke(); return true; });
    st.splash = st.splash.filter(s2 => { s2.a += dt * 2.2; if (s2.a >= 1) return false;
      ctx.globalAlpha = W * (1 - s2.a) * 0.3; ctx.strokeStyle = '#bfe6ff'; ctx.beginPath(); ctx.ellipse(s2.x, s2.y, 1.5 + s2.a * 5, 0.8 + s2.a * 2, 0, 0, Math.PI * 2); ctx.stroke(); return true; });
    ctx.lineCap = 'butt';
    // raios
    st.bolts = st.bolts.filter(b => { b.t -= dt; if (b.t <= 0) return false;
      const a = Math.min(1, b.t / 0.18) * (Math.random() < 0.15 ? 0.3 : 1);
      ctx.lineJoin = 'round'; ctx.globalCompositeOperation = 'lighter';
      for (const [w, al, col] of [[7, 0.25, '#7fb6ff'], [3, 0.6, '#cfe2ff'], [1.3, 1, '#ffffff']]) {
        ctx.strokeStyle = col; ctx.lineWidth = w; ctx.globalAlpha = W * a * al;
        ctx.beginPath(); b.pts.forEach(([x, y], i) => i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)); ctx.stroke();
        b.br.forEach(br => { ctx.beginPath(); br.forEach(([x, y], i) => i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)); ctx.stroke(); });
      }
      ctx.globalCompositeOperation = 'source-over'; ctx.lineJoin = 'miter'; return true; });
    // a cidade: marcador, temperatura e o sol (se o céu estiver limpo de dia)
    const cv = P(G(C().lat, C().lon), 1.002);
    if (cv[2] > 0) {
      if (CL_KIND(n.code) === 'clear' && n.day) {
        ctx.save(); ctx.translate(cv[0], cv[1]); ctx.rotate(t * 0.05); ctx.globalCompositeOperation = 'lighter';
        for (let i = 0; i < 12; i++) { ctx.rotate(Math.PI / 6); const g = ctx.createLinearGradient(0, 0, 0, -120); g.addColorStop(0, 'rgba(255,214,90,.35)'); g.addColorStop(1, 'rgba(255,214,90,0)');
          ctx.globalAlpha = W * (0.5 + 0.3 * Math.sin(t * 1.3 + i)); ctx.fillStyle = g; ctx.beginPath(); ctx.moveTo(-4, 0); ctx.lineTo(4, 0); ctx.lineTo(0, -120); ctx.fill(); }
        const g = ctx.createRadialGradient(0, 0, 0, 0, 0, 48); g.addColorStop(0, 'rgba(255,230,140,.9)'); g.addColorStop(1, 'rgba(255,200,60,0)');
        ctx.globalAlpha = W; ctx.fillStyle = g; ctx.beginPath(); ctx.arc(0, 0, 48, 0, Math.PI * 2); ctx.fill(); ctx.restore();
      }
      const ph = (t * 0.5) % 1; ctx.globalAlpha = W * (1 - ph); ctx.strokeStyle = cssAccent(); ctx.lineWidth = 1.5; ctx.beginPath(); ctx.arc(cv[0], cv[1], 5 + ph * 22, 0, Math.PI * 2); ctx.stroke();
      ctx.globalAlpha = W; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(cv[0], cv[1], 3.5, 0, Math.PI * 2); ctx.fill();
      H.label(ctx, cv[0], cv[1], (C().name || '').toUpperCase().slice(0, 20) + ' · ' + n.temp + '°C', cssAccent(), o, (n.desc || '').toUpperCase() + (st.snap.rain.starts_in != null ? ' · CHUVA EM ~' + Math.max(5, st.snap.rain.starts_in) + ' MIN' : ''));
    }
    // clarão do relâmpago na tela inteira
    if (st.flash > 0) { st.flash -= dt * 2.5; ctx.globalAlpha = Math.max(0, st.flash) * 0.18 * W; ctx.fillStyle = '#dfe9ff'; ctx.fillRect(o.view[0], o.view[1], o.view[2] - o.view[0], o.view[3] - o.view[1]); }
    ctx.globalAlpha = 1;
  }
  function makeBolt(x, y, R) {   // raio em zigue-zague com galhos
    const len = R * (1.1 + Math.random() * 0.9), ang = Math.PI / 2 + (Math.random() - 0.5) * 0.9, pts = [[x, y]], br = [];
    let cx = x, cy = y; const steps = 9;
    for (let i = 1; i <= steps; i++) {
      cx += Math.cos(ang) * len / steps + (Math.random() - 0.5) * len * 0.22; cy += Math.sin(ang) * len / steps + (Math.random() - 0.5) * len * 0.12; pts.push([cx, cy]);
      if (Math.random() < 0.28) { const b = [[cx, cy]]; let bx = cx, by = cy; const ba = ang + (Math.random() < 0.5 ? -1 : 1) * (0.5 + Math.random() * 0.6);
        for (let j = 0; j < 3; j++) { bx += Math.cos(ba) * len / 12 + (Math.random() - 0.5) * 6; by += Math.sin(ba) * len / 12; b.push([bx, by]); } br.push(b); }
    }
    return { pts, br, t: 0.32 };
  }

  // ---------------------------------------------------------------- cartão
  const card = document.createElement('div'); card.className = 'img-pop holo clima'; card._label = 'CLIMA';
  card.innerHTML = `
    <div class="pop-head"><span class="pop-id"></span>
      <span style="display:flex;gap:8px;align-items:center"><span class="pop-lock">● AO VIVO</span><button class="pop-close" title="Fechar (Esc)">×</button></span></div>
    <div class="cl-now"><div class="cl-ico"></div><div class="cl-temp"></div><div class="cl-desc"></div><div class="cl-feels"></div></div>
    <div class="cl-alert"></div>
    <div class="cl-h"><span>CHUVA · PRÓXIMAS 2 HORAS</span><span class="cl-mm">MM / 15 MIN</span></div>
    <div class="cl-mins"></div>
    <div class="iss-grid cl-grid">
      <div><b>UMIDADE</b><span data-k="hum"></span></div><div><b>VENTO</b><span data-k="wind"></span></div><div><b>RAJADAS</b><span data-k="gust"></span></div>
      <div><b>NUVENS</b><span data-k="cc"></span></div><div><b>PRESSÃO</b><span data-k="pres"></span></div><div><b>SOL</b><span data-k="sun"></span></div>
    </div>
    <div class="cl-h"><span>PRÓXIMAS 24 HORAS</span><span>°C · % CHUVA</span></div>
    <div class="cl-day"><canvas></canvas></div>
    <div class="cl-tm"></div>
    <div class="cl-layers"><button data-l="clouds">☁ NUVENS</button><button data-l="radar">◉ RADAR</button><button data-l="wind">≋ VENTO</button></div>
    <div class="pop-foot"><span class="pop-src">OPEN-METEO · GRADE 7×7 · 420 KM</span><span class="iss-upd"></span></div>`;
  const $ = (q) => card.querySelector(q);
  $('.pop-close').onclick = (e) => { e.stopPropagation(); Holo.liveStop(); };
  card.querySelectorAll('.cl-layers button').forEach(b => b.onclick = (e) => { e.stopPropagation(); st.layers[b.dataset.l] = !st.layers[b.dataset.l]; paintLayers(); });
  const paintLayers = () => card.querySelectorAll('.cl-layers button').forEach(b => b.classList.toggle('on', !!st.layers[b.dataset.l]));
  function render() {
    const s = st.snap, n = s.now, r = s.rain;
    $('.pop-id').textContent = '▸ CLIMA // ' + (s.center.name || '').toUpperCase() + (s.local_time ? ' · ' + s.local_time : '');
    $('.cl-ico').textContent = n.icon || CL_ICON[CL_KIND(n.code)];
    $('.cl-temp').innerHTML = n.temp + '<sup>°C</sup>';
    $('.cl-desc').textContent = n.desc;
    $('.cl-feels').textContent = 'SENSAÇÃO ' + n.feels + '°C · MÁX ' + Math.round(s.today.max ?? n.temp) + '° · MÍN ' + Math.round(s.today.min ?? n.temp) + '°';
    const al = $('.cl-alert'); al.className = 'cl-alert';
    if (r.raining) { al.classList.toggle('storm', r.storm); al.innerHTML = `<b>${r.storm ? '⛈️' : '🌧️'}</b><div>${r.storm ? 'Tempestade agora' : 'Chovendo agora'}<small></small></div>`;
      al.querySelector('small').textContent = r.stops_in != null ? 'DEVE PARAR EM ~' + Math.max(15, r.stops_in) + ' MIN' : 'SEM PREVISÃO DE PARAR NAS PRÓXIMAS 2 H'; }
    else if (r.starts_in != null) { al.classList.toggle('storm', r.storm); al.innerHTML = `<b>~${Math.max(5, r.starts_in)} MIN</b><div>Chuva ${r.level} chegando${r.storm ? ', com raios' : ''}<small></small></div>`;
      al.querySelector('small').textContent = 'PICO DE ' + r.peak.toLocaleString('pt-BR') + ' MM EM 15 MIN · LEVE O GUARDA-CHUVA ☂️'; }
    else { al.classList.add('ok'); al.innerHTML = `<b>☀</b><div>Sem chuva nas próximas 2 horas<small></small></div>`; al.querySelector('small').textContent = 'CHANCE DE CHUVA HOJE: ' + (s.today.pp ?? 0) + '%'; }
    const mx = Math.max(2, ...s.mins.map(m => m.p));
    $('.cl-mins').innerHTML = s.mins.map((m, i) => `<div title="${m.t}: ${m.p} mm"><em>${m.p >= 0.1 ? m.p.toLocaleString('pt-BR', { maximumFractionDigits: 1 }) : ''}</em><i style="height:${Math.max(3, m.p / mx * 46)}px;--bc:${clRainCol(m.p)};animation-delay:${i * 60}ms"></i><span>${m.in <= 0 ? 'AGORA' : m.t}</span></div>`).join('');
    const dirs = ['N', 'NE', 'L', 'SE', 'S', 'SO', 'O', 'NO'];
    $('[data-k=hum]').textContent = n.hum + '%';
    $('[data-k=wind]').innerHTML = `<i class="cl-arrow" style="transform:rotate(${n.wd + 180}deg)">↑</i> ${n.ws} km/h ${dirs[Math.round(n.wd / 45) % 8]}`;
    $('[data-k=gust]').textContent = n.wg + ' km/h';
    $('[data-k=cc]').textContent = n.cc + '%';
    $('[data-k=pres]').textContent = n.pres + ' hPa';
    $('[data-k=sun]').textContent = (s.today.sunrise || '—') + ' · ' + (s.today.sunset || '—');
    const tm = s.tomorrow; $('.cl-tm').innerHTML = tm && tm.max != null ? `Amanhã: <b>${Math.round(tm.min)}° a ${Math.round(tm.max)}°</b> · ${tm.pp ?? 0}% de chance de chuva${tm.rain >= 1 ? ' · ' + Math.round(tm.rain) + ' mm' : ''}` : '';
    $('.iss-upd').textContent = 'atualizado ' + new Date(st.upd).toLocaleTimeString('pt-BR');
    paintLayers(); drawDay();
  }
  function drawDay() {   // 24 h: barras de chance de chuva + linha da temperatura + ícones
    const cv = $('.cl-day canvas'), r = cv.getBoundingClientRect(), dpr = Math.min(2, devicePixelRatio || 1);
    if (!r.width) return;
    cv.width = r.width * dpr; cv.height = r.height * dpr; const x = cv.getContext('2d'); x.setTransform(dpr, 0, 0, dpr, 0, 0);
    const hs = st.snap.hours.slice(0, 24), W = r.width, Hh = r.height, top = 28, bot = Hh - 16, n = hs.length; if (!n) return;
    const tmin = Math.min(...hs.map(h => h.temp)) - 1, tmax = Math.max(...hs.map(h => h.temp)) + 1, X = (i) => 6 + (W - 12) * (i + 0.5) / n;
    const Y = (v) => bot - 6 - (v - tmin) / Math.max(1, tmax - tmin) * (bot - top - 16);
    hs.forEach((h, i) => { const bh = h.pp / 100 * (bot - top); x.fillStyle = hexA('#4fb8ff', 0.12 + h.pp / 300); x.fillRect(X(i) - (W / n) * 0.36, bot - bh, (W / n) * 0.72, bh); });
    const acc = cssAccent(), g = x.createLinearGradient(0, top, 0, bot); g.addColorStop(0, hexA(/^#[0-9a-f]{6}$/i.test(acc) ? acc : '#4fd8ff', 0.35)); g.addColorStop(1, 'rgba(0,0,0,0)');
    x.beginPath(); hs.forEach((h, i) => i ? x.lineTo(X(i), Y(h.temp)) : x.moveTo(X(i), Y(h.temp))); x.lineTo(X(n - 1), bot); x.lineTo(X(0), bot); x.closePath(); x.fillStyle = g; x.fill();
    x.beginPath(); hs.forEach((h, i) => i ? x.lineTo(X(i), Y(h.temp)) : x.moveTo(X(i), Y(h.temp))); x.strokeStyle = acc; x.lineWidth = 2; x.shadowColor = acc; x.shadowBlur = 6; x.stroke(); x.shadowBlur = 0;
    x.font = "9px 'Share Tech Mono', monospace"; x.textAlign = 'center';
    hs.forEach((h, i) => { if (i % 3) return; x.fillStyle = '#fff'; x.fillText(h.temp + '°', X(i), Y(h.temp) - 6);
      x.fillStyle = 'rgba(255,255,255,.5)'; x.fillText(h.t, X(i), Hh - 3); x.font = '12px sans-serif'; x.fillText(CL_ICON[CL_KIND(h.code)], X(i), 12); x.font = "9px 'Share Tech Mono', monospace"; });
    x.textAlign = 'start';
  }
  // ---------------------------------------------------------------- câmera e atualização
  function frame() {
    const col = document.getElementById('center').getBoundingClientRect();
    const cardW = Math.round(Math.max(Math.min(360, col.width * 0.42), Math.min(360, col.width * 0.32))), freeW = col.width - cardW - 40;
    const r0 = Math.max(110, Math.min(col.height * 0.285, freeW * 0.36)), fit = Math.min(freeW, col.height) * 0.62;
    athenaSphere.aim(C().lat, C().lon, 1);
    athenaSphere.camera(Math.max(0.9, Math.min(60, fit / (Math.sin(((st.snap.grid_km || 420) / 2) / 6371) * r0))));
  }
  async function refresh() {
    try { const d = await (await fetch(`/api/clima?lat=${C().lat}&lon=${C().lon}&name=${encodeURIComponent(C().name || '')}`)).json();
      if (!st.alive || d.error) return; st.snap = d; st.upd = Date.now(); seedPuffs(); render(); } catch (_) {}
  }
  const poll = setInterval(refresh, 5 * 60000);
  Holo.live({ card, draw, cardW: 360, onClose: () => { st.alive = false; clearInterval(poll); } });
  render(); setTimeout(() => { frame(); drawDay(); }, 60);
  // abertura: o globo começa longe e mergulha até a cidade
  athenaSphere.camera(1.2); setTimeout(() => { if (st.alive) frame(); }, 900);
  logLine('ok', `clima ao vivo: ${C().name} · ${snap.now.temp}°C ${snap.now.desc}` + (snap.rain.starts_in != null ? ` · chuva em ~${snap.rain.starts_in} min` : ''));
}

// ---------------------------------------------------------------- alerta de chuva (cidade do .env)
const rainAlertOn = () => { try { return localStorage.getItem('athena_rain_alert') !== '0'; } catch (_) { return true; } };
function gerenteOn() { try { return localStorage.getItem('athena_gerente') !== '0'; } catch (_) { return true; } }
function setGerente(on) { try { localStorage.setItem('athena_gerente', on ? '1' : '0'); } catch (_) {} const sw = document.getElementById('sw-gerente'); if (sw) sw.classList.toggle('on', on); logLine('info', 'Gerente: ' + (on ? 'ligado' : 'desligado')); }
setTimeout(() => { const sw = document.getElementById('sw-gerente'); if (sw) sw.classList.toggle('on', gerenteOn()); }, 0);
function setRainAlert(on) { try { localStorage.setItem('athena_rain_alert', on ? '1' : '0'); } catch (_) {} const sw = document.getElementById('sw-rain'); if (sw) sw.classList.toggle('on', on); logLine('info', 'alerta de chuva: ' + (on ? 'ligado' : 'desligado')); }
setTimeout(() => { const sw = document.getElementById('sw-rain'); if (sw) sw.classList.toggle('on', rainAlertOn()); }, 0);
async function checkRainAlert(force) {
  if (!rainAlertOn() && !force) return;
  try {
    const d = await (await fetch('/api/clima/alert')).json();
    if (d.error || d.starts_in == null || d.starts_in > 90) return;
    const key = new Date().toDateString() + '|' + d.at;
    let seen = ''; try { seen = localStorage.getItem('athena_rain_seen') || ''; } catch (_) {}
    if (seen === key && !force) return;
    try { localStorage.setItem('athena_rain_seen', key); } catch (_) {}
    showRainToast(d);
  } catch (_) {}
}
function showRainToast(d) {
  const strip = document.getElementById('bf-strip');
  if (strip && strip.classList.contains('show') && !d._waited) { d._waited = true; const w = setInterval(() => { if (!strip.classList.contains('show')) { clearInterval(w); showRainToast(d); } }, 1000); return; }
  let el = document.getElementById('rain-toast');
  const close = () => el.classList.remove('show');
  const card = qtCard(el, {
    cls: d.storm ? 'storm' : '', ico: d.storm ? '⛈️' : '🌧️', tag: d.storm ? 'ALERTA DE TEMPESTADE' : 'ALERTA DE CHUVA', sub: (d.center.name || '') + ' · ao vivo',
    icon: d.storm ? '⛈️' : '🌧️', big: '~' + Math.max(5, d.starts_in) + ' min', title: 'Chuva ' + (d.level || '') + ' chegando' + (d.storm ? ', com raios' : ''),
    note: 'Por volta das ' + (d.at || '—') + ' · pico de ' + (d.peak || 0).toLocaleString('pt-BR') + ' mm em 15 min · ☂️ leve o guarda-chuva',
    go: '🌐 Ver no globo', secs: 120,
    onGo: async () => { close(); try { const s = await (await fetch(`/api/clima?lat=${d.center.lat}&lon=${d.center.lon}&name=${encodeURIComponent(d.center.name || '')}`)).json(); if (!s.error) showClima({ snap: s }); } catch (_) {} } });
  el = card;
  clearTimeout(el._t); el._t = setTimeout(close, 120000);
  logLine('warn', 'ALERTA: chuva ' + (d.level || '') + ' em ~' + d.starts_in + ' min em ' + d.center.name + (d.storm ? ' · com raios' : ''));
}
setTimeout(checkRainAlert, 15000);
setInterval(checkRainAlert, 10 * 60000);

function showSatsPopup(payload) {
  clearPopups();
  let d = payload.snap, focus = payload.focus === 'over', lastFetch = Date.now(), alive = true;
  issClockOffset = d.t0 * 1000 - Date.now();
  const lay = popupLayer.getBoundingClientRect(), orb = document.getElementById('orb-wrap').getBoundingClientRect();
  const W = popupLayer.clientWidth, H = popupLayer.clientHeight;
  const ox = orb.left - lay.left + orb.width / 2, shift = -Math.min(150, W * 0.17);
  const globeRight = ox + shift + 130;
  const cw = Math.round(Math.max(340, Math.min(400, W - globeRight - 24)));
  athenaSphere.earth(true);
  athenaSphere.sats(satsGlobe(d, focus), shift);

  const card = document.createElement('div'); card.className = 'img-pop sats'; card.style.width = cw + 'px';
  card._label = 'SATS'; card._followShift = true; card._onClick = () => {}; card._snap = d;
  satsCard = card;
  card.innerHTML = `
    <div class="pop-head"><span class="pop-id">▸ ORBITAL // STARLINK</span>
      <span style="display:flex;gap:8px;align-items:center"><span class="pop-lock">● AO VIVO</span><button class="pop-close" title="Fechar">×</button></span></div>
    <div class="iss-top">
      <div class="iss-kicker">CONSTELAÇÃO STARLINK · SPACEX</div>
      <div class="st-big"><span data-k="shown"></span><small>/ <i data-k="total"></i></small></div>
      <div class="iss-sub">NA TELA · AMOSTRA DE TODAS AS ÓRBITAS</div>
    </div>
    <div class="iss-grid">
      <div><b>EM ÓRBITA</b><span data-k="orbit"></span></div>
      <div><b>ALTITUDE MÉDIA</b><span data-k="alt"></span></div>
      <div><b>AO SOL AGORA</b><span data-k="lit"></span></div>
      <div><b data-k="cityL">ACIMA DA CIDADE</b><span data-k="c0"></span></div>
      <div><b>BEM NO ALTO</b><span data-k="c25"></span></div>
      <div><b>INCLINAÇÕES</b><span data-k="shells"></span></div>
    </div>
    <div class="st-sky-h"><span data-k="skyT">CÉU DA SUA CIDADE AGORA</span><em>VISTO DE BAIXO · N EM CIMA</em></div>
    <div class="st-sky"><canvas></canvas><div class="st-list"></div></div>
    <div class="iss-actions"><button class="st-focus"></button>
      <a href="https://celestrak.org/" target="_blank" rel="noopener noreferrer">↗ CELESTRAK</a></div>
    <div class="pop-foot"><span class="pop-src"></span><span class="iss-upd"></span></div>`;
  const $ = (q) => card.querySelector(q);
  $('.pop-close').onclick = (e) => { e.stopPropagation(); removePopup(card); };
  const fb = $('.st-focus');
  const paintFocus = () => { fb.classList.toggle('on', focus); fb.textContent = focus ? '◎ FOCO NA SUA CIDADE' : '◌ GLOBO GIRANDO'; };
  fb.onclick = (e) => { e.stopPropagation(); focus = !focus; athenaSphere.satsFocus(focus); paintFocus(); };
  paintFocus();
  const cv = $('.st-sky canvas'), cx = cv.getContext('2d');
  const poll = setInterval(refresh, 30000);
  const listTick = setInterval(renderList, 1000);
  let raf = 0, lastSky = 0;
  const loop = (ts) => { if (!alive) return; raf = requestAnimationFrame(loop); if (ts - lastSky > (liteOn ? 250 : 33)) { lastSky = ts; drawSky(); } };
  card._onRemove = () => {
    alive = false; clearInterval(poll); clearInterval(listTick); cancelAnimationFrame(raf);
    if (satsCard === card) satsCard = null;
    athenaSphere.sats(null);
    if (athenaSphere.state === 'earth') athenaSphere.earth(false);
  };
  async function refresh() {
    try {
      const r = await fetch('/api/sats?n=' + (liteOn ? 400 : 1000)); const nd = await r.json();
      if (!alive || nd.error) return;
      d = nd; card._snap = nd; issClockOffset = nd.t0 * 1000 - Date.now(); lastFetch = Date.now();
      if (athenaSphere.satsOn) athenaSphere.sats(satsGlobe(nd, focus));
      renderStatic();
    } catch (_) {}
  }
  function renderStatic() {
    const city = d.home ? d.home.name.toUpperCase() : 'SUA CIDADE';
    $('[data-k="shown"]').textContent = fmtNum(d.shown);
    $('[data-k="total"]').textContent = fmtNum(d.total);
    $('[data-k="orbit"]').textContent = fmtNum(d.total);
    $('[data-k="alt"]').textContent = d.alt_avg ? fmtNum(d.alt_avg) + ' KM' : '—';
    $('[data-k="lit"]').textContent = d.lit_pct + '%';
    $('[data-k="cityL"]').textContent = 'SOBRE ' + city;
    $('[data-k="c0"]').textContent = fmtNum(d.over_count);
    $('[data-k="c25"]').textContent = fmtNum(d.over_count25);
    $('[data-k="shells"]').textContent = (d.shells || []).join(' ') + '°';
    $('[data-k="skyT"]').textContent = 'CÉU DE ' + city + ' AGORA';
    $('.pop-src').textContent = 'SGP4 · ' + (d.source || '').toUpperCase();
    $('.pop-src').title = d.age_h != null ? 'Dados orbitais baixados há ' + fmtNum(d.age_h, 1) + ' h' : '';
    renderList();
  }
  // lista: os conhecidos primeiro (★), depois os mais altos no céu
  function renderList() {
    if (!d.home) { $('.st-list').innerHTML = '<div class="iss-empty">Configure WEATHER_CITY no .env.</div>'; return; }
    const now = (d.over || []).map(o => ({ o, s: skyPos(o, d.home, d.t0, d.dt) })).filter(x => x.s.el >= 10);
    now.sort((a, b) => (b.o.notable - a.o.notable) || (b.s.el - a.s.el));
    const box = $('.st-list'); box.innerHTML = '';
    const head = document.createElement('div'); head.className = 'st-row st-hd'; head.innerHTML = '<span>SATÉLITE</span><span>ALTURA</span><span>DIR</span>';
    box.appendChild(head);
    now.slice(0, 7).forEach(({ o, s }) => {
      const row = document.createElement('div'); row.className = 'st-row' + (o.notable ? ' star' : '');
      row.innerHTML = '<span></span><span></span><span></span>';
      const sp = row.querySelectorAll('span');
      sp[0].textContent = (o.notable ? '★ ' : '') + (o.notable ? shortSat(o.name) : o.name.toUpperCase());
      sp[0].title = o.name + ' · ' + fmtNum(o.alt) + ' km de altitude' + (o.naked_eye ? ' · visível a olho nu agora' : '');
      sp[1].textContent = Math.round(s.el) + '°'; sp[2].textContent = dirOf(s.az);
      box.appendChild(row);
    });
    const more = now.length - 7;
    if (more > 0) { const m = document.createElement('div'); m.className = 'st-more'; m.textContent = '+ ' + fmtNum(more) + ' ACIMA DE 10°'; box.appendChild(m); }
    if (!now.length) box.insertAdjacentHTML('beforeend', '<div class="iss-empty">Nenhum satélite acima de 10° agora.</div>');
  }
  // radar do céu: centro = bem em cima da sua cabeça, borda = horizonte
  function drawSky() {
    const wbox = cv.parentElement, sz = Math.min(150, wbox.clientHeight), dpr = Math.min(2, devicePixelRatio || 1);
    if (cv.width !== sz * dpr) { cv.width = sz * dpr; cv.height = sz * dpr; cv.style.width = sz + 'px'; cv.style.height = sz + 'px'; }
    cx.setTransform(dpr, 0, 0, dpr, 0, 0);
    const c = sz / 2, R = c - 12, accent = getComputedStyle(document.documentElement).getPropertyValue('--accent').trim() || '#4fd8ff';
    cx.clearRect(0, 0, sz, sz);
    const g = cx.createRadialGradient(c, c, 0, c, c, R); g.addColorStop(0, 'rgba(10,40,60,.55)'); g.addColorStop(1, 'rgba(0,0,0,.6)');
    cx.fillStyle = g; cx.beginPath(); cx.arc(c, c, R, 0, Math.PI * 2); cx.fill();
    cx.strokeStyle = accent; cx.lineWidth = 1;
    [[R, .55], [R * 2 / 3, .22], [R / 3, .22]].forEach(([r, a]) => { cx.globalAlpha = a; cx.beginPath(); cx.arc(c, c, r, 0, Math.PI * 2); cx.stroke(); });
    cx.globalAlpha = .15; cx.beginPath(); cx.moveTo(c - R, c); cx.lineTo(c + R, c); cx.moveTo(c, c - R); cx.lineTo(c, c + R); cx.stroke();
    cx.globalAlpha = .8; cx.fillStyle = accent; cx.font = "9px 'Share Tech Mono', monospace"; cx.textAlign = 'center'; cx.textBaseline = 'middle';
    cx.fillText('N', c, 5); cx.fillText('S', c, sz - 5); cx.fillText('L', sz - 5, c); cx.fillText('O', 5, c);
    cx.globalAlpha = .45; cx.fillText('30°', c + 3, c - R * 2 / 3 + 7); cx.fillText('60°', c + 3, c - R / 3 + 7);
    // varredura
    if (!liteOn) {
      const ang = (performance.now() / 1000 * 1.4) % (Math.PI * 2);
      const sw = cx.createConicGradient ? cx.createConicGradient(ang - Math.PI / 2 - 0.9, c, c) : null;
      if (sw) { sw.addColorStop(0, 'rgba(0,0,0,0)'); sw.addColorStop(0.14, accent); sw.addColorStop(0.1401, 'rgba(0,0,0,0)');
        cx.globalAlpha = .18; cx.fillStyle = sw; cx.beginPath(); cx.arc(c, c, R, 0, Math.PI * 2); cx.fill(); }
    }
    if (d.home) {
      (d.over || []).forEach(o => {
        const s = skyPos(o, d.home, d.t0, d.dt); if (s.el < 0) return;
        const r = (90 - s.el) / 90 * R, a = s.az * Math.PI / 180, x = c + r * Math.sin(a), y = c - r * Math.cos(a);
        if (o.notable) {
          cx.globalAlpha = 1; cx.fillStyle = '#ffcf6b'; cx.shadowColor = '#ffcf6b'; cx.shadowBlur = 8;
          cx.beginPath(); cx.arc(x, y, 3, 0, Math.PI * 2); cx.fill(); cx.shadowBlur = 0;
          cx.textAlign = x > c ? 'right' : 'left'; cx.fillText(shortSat(o.name), x + (x > c ? -6 : 6), y - 6);
        } else {
          cx.globalAlpha = o.lit ? .95 : .4; cx.fillStyle = o.lit ? '#e9fbff' : accent;
          cx.fillRect(x - 1, y - 1, 2, 2);
        }
      });
    }
    cx.globalAlpha = 1; cx.fillStyle = '#fff'; cx.beginPath(); cx.arc(c, c, 1.6, 0, Math.PI * 2); cx.fill();
    const s = Math.round((Date.now() - lastFetch) / 1000);
    $('.iss-upd').textContent = s < 3 ? 'ATUALIZADO AGORA' : 'ATUALIZADO HÁ ' + s + 'S';
  }

  card.style.visibility = 'hidden'; popupLayer.appendChild(card);
  renderStatic();
  const cx0 = Math.max(12, Math.min(W - cw - 12, globeRight + 18)), Hb = fundoLivre(cx0, cw, H);   // não cobre o microfone
  card.style.maxHeight = (Hb - 24) + 'px'; card.style.overflowY = 'auto';   // tela baixa: rola por dentro em vez de passar da coluna
  const ch2 = card.offsetHeight, oy = orb.top - lay.top + orb.height / 2;
  card.style.left = cx0 + 'px';
  card.style.top = Math.max(12, Math.min(Hb - ch2 - 12, oy - ch2 / 2)) + 'px';
  card.style.visibility = '';
  makeDraggable(card);
  const line = document.createElementNS(SVGNS, 'line');
  const dot = document.createElementNS(SVGNS, 'circle'); dot.setAttribute('r', 2.5);
  linkSvg.append(line, dot); card._line = line; card._dot = dot;
  saveFrac(card);
  const followLink = () => { if (card.isConnected) { updateLink(card); requestAnimationFrame(followLink); } };
  requestAnimationFrame(followLink);
  requestAnimationFrame(() => card.classList.add('show'));
  raf = requestAnimationFrame(loop);
  logLine('ok', 'satélites: ' + d.shown + ' de ' + d.total + ' Starlink no globo · ' + d.over_count + ' acima de ' + (d.home ? d.home.name : 'você'));
}
function satsResume() {
  if (!satsCard || !satsCard.isConnected) return;
  athenaSphere.earth(true);
  athenaSphere.sats(satsGlobe(satsCard._snap, satsCard.querySelector('.st-focus').classList.contains('on')), -Math.min(150, popupLayer.clientWidth * 0.17));
}

/* =====================================================================
   TERREMOTOS NO GLOBO (USGS) + ALERTA AUTOMÁTICO M6+
   ===================================================================== */
let quakesCard = null, platesCache = null;
const QDEPTH = (d) => d < 70 ? 'RASO' : d < 300 ? 'INTERMEDIÁRIO' : 'PROFUNDO';
const QCOLOR = (d) => d < 70 ? '#ff4d3d' : d < 300 ? '#ffae42' : '#c38bff';
const magColor = (m) => m >= 7 ? '#ff2d55' : m >= 6 ? '#ff4d3d' : m >= 5 ? '#ff8a3d' : m >= 4 ? '#ffae42' : '#ffd36b';
const fmtMag = (m) => Number(m).toFixed(1).replace('.', ',');
function agoTxt(ts) {
  const m = Math.max(0, Math.floor((Date.now() / 1000 - ts) / 60));
  if (m < 2) return 'AGORA'; if (m < 60) return 'HÁ ' + m + ' MIN';
  const h = Math.floor(m / 60); if (h < 24) return 'HÁ ' + h + ' H';
  const d = Math.floor(h / 24); return 'HÁ ' + d + (d > 1 ? ' DIAS' : ' DIA');
}
async function loadPlates() {
  if (platesCache) return platesCache;
  try { const d = await (await fetch('/api/quakes/plates')).json(); platesCache = (d.lines || []).map(l => l.map(p => globeVec(p[0], p[1]))); }
  catch (_) { platesCache = []; }
  return platesCache;
}
function quakesGlobe(d, plates, sel) {
  const now = Date.now() / 1000;
  const list = (d.items || []).slice().sort((a, b) => a.mag - b.mag).map(q => ({ v: globeVec(q.lat, q.lon), mag: q.mag, depth: q.depth,
    age: (now - q.time) / 3600, seed: (q.lat * 7.13 + q.lon * 3.7) % 1 + 1, id: q.id }));
  return { list, plates, home: d.home, sel: sel ? { ...sel, v: globeVec(sel.lat, sel.lon) } : null };
}

async function showQuakesPopup(payload) {
  clearPopups();
  let d = payload.snap, period = d.period, region = d.region || null, minMag = d.min_mag || null, alive = true, lastFetch = Date.now();
  let sel = payload.sel ? (d.items || []).find(q => q.id === payload.sel) || d.biggest : d.biggest;
  const lay = popupLayer.getBoundingClientRect(), orb = document.getElementById('orb-wrap').getBoundingClientRect();
  const W = popupLayer.clientWidth, H = popupLayer.clientHeight;
  const ox = orb.left - lay.left + orb.width / 2, shift = -Math.min(150, W * 0.17);
  const globeRight = ox + shift + 130;
  const cw = Math.round(Math.max(340, Math.min(400, W - globeRight - 24)));
  athenaSphere.earth(true);
  athenaSphere.quakes(quakesGlobe(d, platesCache, sel), shift);
  loadPlates().then(pl => { if (alive && athenaSphere.quakesOn) athenaSphere.quakes(quakesGlobe(d, pl, sel)); });

  const card = document.createElement('div'); card.className = 'img-pop quakes'; card.style.width = cw + 'px';
  card._label = 'SISMO'; card._followShift = true; card._onClick = () => {};
  quakesCard = card;
  card.innerHTML = `
    <div class="pop-head"><span class="pop-id">▸ SISMO // USGS</span>
      <span style="display:flex;gap:8px;align-items:center"><span class="pop-lock">● AO VIVO</span><button class="pop-close" title="Fechar">×</button></span></div>
    <div class="iss-tabs q-tabs"><button data-p="day">HOJE</button><button data-p="week">SEMANA</button><button data-p="month">MÊS</button></div>
    <div class="q-filter"></div>
    <div class="q-hero">
      <div class="q-mag"><b></b><small>MAGNITUDE</small></div>
      <div class="q-info"><div class="iss-kicker q-kick"></div><div class="q-place"></div><div class="iss-sub q-sub"></div></div>
    </div>
    <div class="map-chips q-chips"></div>
    <div class="iss-grid q-grid">
      <div><b data-k="baseL">TOTAL</b><span data-k="n"></span></div>
      <div><b>M4+</b><span data-k="m4"></span></div>
      <div><b>M5+</b><span data-k="m5"></span></div>
      <div><b>M6+</b><span data-k="m6"></span></div>
    </div>
    <div class="qk-spark"><canvas></canvas><span class="qk-spark-l"></span></div>
    <div class="q-near"></div>
    <div class="q-list"></div>
    <div class="q-legend"><span><i style="background:#ff4d3d"></i>RASO &lt;70 KM</span><span><i style="background:#ffae42"></i>INTERMEDIÁRIO</span><span><i style="background:#c38bff"></i>PROFUNDO &gt;300 KM</span><span><i class="pl"></i>PLACAS</span></div>
    <div class="iss-actions"><button class="q-alert"></button><a class="q-usgs" target="_blank" rel="noopener noreferrer">↗ VER NO USGS</a></div>
    <div class="pop-foot"><span class="pop-src">USGS · PLACAS: BIRD (2003)</span><span class="iss-upd"></span></div>`;
  const $ = (q) => card.querySelector(q);
  $('.pop-close').onclick = (e) => { e.stopPropagation(); removePopup(card); };
  card.querySelectorAll('.q-tabs button').forEach(b => b.onclick = (e) => { e.stopPropagation(); period = b.dataset.p; refresh(true); });
  const ab = $('.q-alert');
  const paintAlert = () => { const on = quakeAlertOn(); ab.classList.toggle('on', on); ab.textContent = on ? '🔔 AVISO M6+ LIGADO' : '🔕 AVISO M6+ DESLIGADO'; ab.title = 'Avisar quando acontecer um terremoto de magnitude 6 ou mais no mundo (checa a cada 5 min)'; };
  ab.onclick = (e) => { e.stopPropagation(); setQuakeAlert(!quakeAlertOn()); paintAlert(); };
  paintAlert();
  const poll = setInterval(() => refresh(false), 60000), tick = setInterval(() => {
    const s = Math.round((Date.now() - lastFetch) / 1000); $('.iss-upd').textContent = s < 3 ? 'ATUALIZADO AGORA' : 'ATUALIZADO HÁ ' + s + 'S';
  }, 1000);
  card._onRemove = () => {
    alive = false; clearInterval(poll); clearInterval(tick);
    if (quakesCard === card) quakesCard = null;
    athenaSphere.quakes(null);
    if (athenaSphere.state === 'earth') athenaSphere.earth(false);
  };
  card._resume = () => { athenaSphere.earth(true); athenaSphere.quakes(quakesGlobe(d, platesCache, sel), -Math.min(150, popupLayer.clientWidth * 0.17)); };

  async function refresh(changed) {
    const q = new URLSearchParams({ period });
    if (region) { q.set('rn', region.name); q.set('rm', region.match.join('|')); }
    if (minMag) q.set('min', minMag);
    if (changed) { $('.q-list').classList.add('loading'); }
    try {
      const nd = await (await fetch('/api/quakes?' + q)).json();
      if (!alive || nd.error) return;
      d = nd; lastFetch = Date.now();
      if (changed || !sel || !(d.items || []).some(x => x.id === sel.id)) sel = d.biggest;
      athenaSphere.quakes(quakesGlobe(d, platesCache, sel));
      render();
    } catch (_) {} finally { $('.q-list').classList.remove('loading'); }
  }
  function select(q) {
    sel = q; athenaSphere.quakeSelect(q ? { ...q, v: globeVec(q.lat, q.lon) } : null); renderHero(); renderList();
  }
  function renderHero() {
    const q = sel;
    $('.q-hero').classList.toggle('empty', !q);
    if (!q) { $('.q-place').textContent = 'Nenhum terremoto neste filtro'; $('.q-mag b').textContent = '—'; $('.q-kick').textContent = ''; $('.q-sub').textContent = ''; $('.q-chips').innerHTML = ''; return; }
    const big = d.biggest && q.id === d.biggest.id;
    $('.q-mag b').textContent = fmtMag(q.mag); $('.q-mag b').style.color = magColor(q.mag); $('.q-mag b').style.textShadow = '0 0 18px ' + magColor(q.mag);
    $('.q-kick').textContent = (big ? 'MAIOR DO PERÍODO · ' : 'SELECIONADO · ') + agoTxt(q.time);
    $('.q-place').textContent = q.place;
    $('.q-sub').textContent = 'PROFUNDIDADE ' + fmtNum(q.depth) + ' KM · ' + QDEPTH(q.depth) + ' · ' + new Date(q.time * 1000).toLocaleString('pt-BR', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' });
    const ch = $('.q-chips'); ch.innerHTML = '';
    const chip = (t, cls) => { const s = document.createElement('span'); s.textContent = t; if (cls) s.className = cls; ch.appendChild(s); };
    if (q.tsunami) chip('🌊 ALERTA DE TSUNAMI', 'warn');
    if (q.felt) chip('👥 SENTIDO POR ' + fmtNum(q.felt) + ' PESSOA' + (q.felt > 1 ? 'S' : ''));
    if (q.alert) chip('PAGER: ' + ({ green: 'VERDE', yellow: 'AMARELO', orange: 'LARANJA', red: 'VERMELHO' }[q.alert] || q.alert.toUpperCase()), 'pager-' + q.alert);
    if (q.dist_home != null && d.home) chip('📍 ' + fmtNum(q.dist_home) + ' KM DE ' + d.home.name.toUpperCase());
    $('.q-usgs').href = q.url || 'https://earthquake.usgs.gov/earthquakes/map/';
  }
  function renderList() {
    const box = $('.q-list'); box.innerHTML = '';
    const items = (d.items || []).slice(0, 7);
    items.forEach(q => {
      const row = document.createElement('div'); row.className = 'q-row' + (sel && q.id === sel.id ? ' on' : '');
      row.innerHTML = '<b></b><span></span><em></em>';
      row.querySelector('b').textContent = fmtMag(q.mag); row.querySelector('b').style.color = magColor(q.mag);
      row.querySelector('b').style.borderColor = QCOLOR(q.depth);
      row.querySelector('span').textContent = q.place.toUpperCase(); row.querySelector('span').title = q.place + ' · ' + fmtNum(q.depth) + ' km de profundidade';
      row.querySelector('em').textContent = agoTxt(q.time) + (q.tsunami ? ' · 🌊' : '');
      row.onclick = (e) => { e.stopPropagation(); select(q); };
      box.appendChild(row);
    });
    if (!items.length) box.innerHTML = '<div class="iss-empty">Nenhum terremoto neste período com esse filtro.</div>';
  }
  function drawSpark() {
    const cv = $('.qk-spark canvas'), w = cv.parentElement.clientWidth, h = 34, dpr = Math.min(2, devicePixelRatio || 1);
    cv.width = w * dpr; cv.height = h * dpr; cv.style.width = w + 'px'; cv.style.height = h + 'px';
    const c = cv.getContext('2d'); c.setTransform(dpr, 0, 0, dpr, 0, 0); c.clearRect(0, 0, w, h);
    const bins = d.bins || [], mx = Math.max(1, ...bins), bw = w / Math.max(1, bins.length);
    const accent = getComputedStyle(document.documentElement).getPropertyValue('--accent').trim() || '#4fd8ff';
    bins.forEach((v, i) => {
      const bh = Math.max(v ? 2 : 1, (v / mx) * (h - 4));
      c.globalAlpha = v ? 0.35 + 0.65 * (i / bins.length) : 0.15; c.fillStyle = i === bins.length - 1 ? '#ff8a3d' : accent;
      c.fillRect(i * bw + 1, h - bh, Math.max(1, bw - 2), bh);
    });
    $('.qk-spark-l').textContent = period === 'day' ? 'POR HORA · 24 H' : period === 'week' ? 'POR DIA · 7 DIAS' : 'POR DIA · 30 DIAS';
  }
  function render() {
    card.querySelectorAll('.q-tabs button').forEach(b => b.classList.toggle('on', b.dataset.p === period));
    const f = $('.q-filter'); f.innerHTML = '';
    const tag = (t, clear) => { const b = document.createElement('button'); b.textContent = t + '  ✕'; b.onclick = (e) => { e.stopPropagation(); clear(); refresh(true); }; f.appendChild(b); };
    if (region) tag('FILTRO: ' + region.name.toUpperCase(), () => { region = null; });
    if (minMag) tag('SÓ FORTES: M' + fmtMag(minMag) + '+', () => { minMag = null; });
    if (d.empty_filter) { const s = document.createElement('span'); const ef = d.empty_filter;
      s.textContent = 'NADA ' + (ef.region ? 'NO FILTRO ' + ef.region.name.toUpperCase() : 'FORTE') + ' · MOSTRANDO O MUNDO'; f.appendChild(s); }
    f.style.display = f.childNodes.length ? '' : 'none';
    $('[data-k="baseL"]').textContent = 'M' + fmtMag(d.base_mag) + '+';
    $('[data-k="n"]').textContent = fmtNum(d.count); $('[data-k="m4"]').textContent = fmtNum(d.m4);
    $('[data-k="m5"]').textContent = fmtNum(d.m5); $('[data-k="m6"]').textContent = fmtNum(d.m6);
    const nr = d.nearest, ne = $('.q-near');
    if (nr && d.home) {
      ne.innerHTML = '<b>📍 MAIS PERTO DE ' + d.home.name.toUpperCase() + '</b><span></span>';
      ne.querySelector('span').textContent = 'M' + fmtMag(nr.mag) + ' · ' + nr.place.toUpperCase() + ' · ' + fmtNum(nr.dist_home) + ' KM';
      ne.onclick = (e) => { e.stopPropagation(); select(nr); };
      ne.style.display = '';
    } else ne.style.display = 'none';
    renderHero(); renderList(); drawSpark();
  }

  card.style.visibility = 'hidden'; popupLayer.appendChild(card);
  render();
  const cx0 = Math.max(12, Math.min(W - cw - 12, globeRight + 18)), Hb = fundoLivre(cx0, cw, H);   // não cobre o microfone
  card.style.maxHeight = (Hb - 24) + 'px'; card.style.overflowY = 'auto';   // tela baixa: rola por dentro em vez de passar da coluna
  const ch2 = card.offsetHeight, oy = orb.top - lay.top + orb.height / 2;
  card.style.left = cx0 + 'px';
  card.style.top = Math.max(12, Math.min(Hb - ch2 - 12, oy - ch2 / 2)) + 'px';
  card.style.visibility = '';
  makeDraggable(card);
  const line = document.createElementNS(SVGNS, 'line');
  const dot = document.createElementNS(SVGNS, 'circle'); dot.setAttribute('r', 2.5);
  linkSvg.append(line, dot); card._line = line; card._dot = dot;
  saveFrac(card);
  const followLink = () => { if (card.isConnected) { updateLink(card); requestAnimationFrame(followLink); } };
  requestAnimationFrame(followLink);
  requestAnimationFrame(() => card.classList.add('show'));
  logLine('ok', 'terremotos: ' + d.count + ' ' + d.label + (region ? ' · ' + region.name : '') + (d.biggest ? ' · maior M' + d.biggest.mag : ''));
}

// ---- alerta automático: a cada 5 min pergunta ao servidor se houve M6+ ----
const quakeAlertOn = () => { try { return localStorage.getItem('athena_quake_alert') !== '0'; } catch (_) { return true; } };
function setQuakeAlert(on) {
  try { localStorage.setItem('athena_quake_alert', on ? '1' : '0'); } catch (_) {}
  logLine('info', 'alerta de terremotos M6+ ' + (on ? 'ligado' : 'desligado'));
}
function quakeSeen() { try { return JSON.parse(localStorage.getItem('athena_quake_seen') || '[]'); } catch (_) { return []; } }
let quakeSince = Date.now() / 1000 - 3600;   // ao abrir: só avisa do que aconteceu na última hora
async function checkQuakeAlerts() {
  if (!quakeAlertOn()) return;
  try {
    const d = await (await fetch('/api/quakes/alerts?since=' + Math.floor(quakeSince))).json();
    const seen = quakeSeen(), fresh = (d.items || []).filter(q => !seen.includes(q.id));
    if (!fresh.length) return;
    try { localStorage.setItem('athena_quake_seen', JSON.stringify(seen.concat(fresh.map(q => q.id)).slice(-40))); } catch (_) {}
    showQuakeToast(fresh.sort((a, b) => b.mag - a.mag)[0], fresh.length);
  } catch (_) {}
}
/* alerta flutuante (chuva, terremoto) no desenho do cartão de pergunta: [✓ ver no globo] [✕ agora não] */
function qtCard(old, o) {
  const id = o.id || 'rain-toast';
  const card = askCard({ ico: o.ico, tag: o.tag, sub: o.sub, icon: o.icon, title: o.title, note: o.note, color: o.color, cls: o.cls,
    options: [{ t: '✓ ' + o.go.replace(/^\S+\s/, ''), cls: 'g-yes', fn: () => o.onGo && o.onGo() }, { t: '✕ Agora não', cls: 'g-no', fn: () => card.classList.remove('show') }] });
  card.id = id;
  const big = document.createElement('span'); big.className = 'qt-big'; big.textContent = o.big || '';
  const b = card.querySelector('.g-what b'); b.insertBefore(big, b.firstChild);
  const live = document.createElement('span'); live.className = 'qt-live'; card.querySelector('.g-head').classList.add('qt-head'); card.querySelector('.g-head').prepend(live);
  const x = document.createElement('button'); x.className = 'qt-x'; x.title = 'Fechar'; x.textContent = '✕'; x.onclick = () => card.classList.remove('show'); card.appendChild(x);
  const tm = document.createElement('i'); tm.className = 'qt-timer'; card.style.setProperty('--qt-t', (o.secs || 90) + 's'); card.appendChild(tm);
  if (old) { clearTimeout(old._t); old.remove(); }
  document.body.appendChild(card);
  void card.offsetWidth; card.classList.add('show');
  return card;
}
function showQuakeToast(q, n) {
  // durante as boas-vindas, espera a faixa sair (no máximo 45 s) para não cobrir as notícias
  const st = document.getElementById('bf-strip');
  if (st && st.classList.contains('show') && !q._waited) { q._waited = true; const w = setInterval(() => { if (!st.classList.contains('show')) { clearInterval(w); showQuakeToast(q, n); } }, 1000); return; }
  let el = document.getElementById('quake-toast');
  const close = () => el.classList.remove('show');
  el = qtCard(el, {
    id: 'quake-toast', ico: '⚠', tag: 'ALERTA SÍSMICO', sub: 'USGS · ao vivo', icon: q.tsunami ? '🌊' : '🌋', color: magColor(q.mag),
    big: 'M' + fmtMag(q.mag), title: q.place,
    note: (t => t.charAt(0).toUpperCase() + t.slice(1))(String(agoTxt(q.time)).toLowerCase()) + ' · ' + fmtNum(q.depth) + ' km de profundidade' + (q.tsunami ? ' · 🌊 alerta de tsunami' : '')
      + (n > 1 ? ' · +' + (n - 1) + (n - 1 === 1 ? ' outro terremoto M6+' : ' outros terremotos M6+') : ''),
    go: '🌐 Ver no globo', secs: 90,
    onGo: async () => { close(); try { const d = await (await fetch('/api/quakes?period=day')).json(); if (!d.error) showQuakesPopup({ snap: d, sel: q.id }); } catch (_) {} } });
  clearTimeout(el._t); el._t = setTimeout(close, 90000);
  logLine('warn', 'ALERTA: terremoto M' + q.mag + ' · ' + q.place + (q.tsunami ? ' · tsunami' : ''));
  if (athenaSphere.state !== 'earth') { athenaSphere.think(); setTimeout(() => athenaSphere.burst(), 700); }
}
setTimeout(checkQuakeAlerts, 8000);
setInterval(checkQuakeAlerts, 5 * 60000);

/* =====================================================================
   CÉREBRO ATHENA — o "projetor holográfico"
   Recebe o roteiro do Diretor (servidor) e apresenta como documentário:
   o globo cresce, a câmera voa, as camadas aparecem cena a cena e as
   legendas narram. Camadas: marcar, pulsar, arco, rota animada, países,
   colunas 3D, raio, calor, contornos (desertos, lagos...), rios,
   contador de anos e as ferramentas reais (terremotos, ISS, Starlink).
   ===================================================================== */
const HOLO_COL = { red: '#ff5252', orange: '#ff9a3c', yellow: '#ffd84a', green: '#4dff9a', blue: '#4da6ff', cyan: '#4fe6ff',
                   purple: '#b98bff', pink: '#ff6ec7', white: '#ffffff', gold: '#ffc83d' };
const cssAccent = () => getComputedStyle(document.documentElement).getPropertyValue('--accent').trim() || '#4fd8ff';
const hcol = (c) => (typeof c === 'string' && /^#[0-9a-f]{6}$/i.test(c)) ? c : HOLO_COL[c] || cssAccent();
const hexA = (hex, a) => {   // '#rrggbb' + alfa → rgba()
  const h = hex.replace('#', ''), n = h.length === 3 ? h.split('').map(x => x + x).join('') : h;
  return `rgba(${parseInt(n.slice(0, 2), 16)},${parseInt(n.slice(2, 4), 16)},${parseInt(n.slice(4, 6), 16)},${a})`;
};
const VEHICLE = { ship: '🚢', plane: '✈️', car: '🚗', train: '🚆', person: '🚶', rocket: '🚀', animal: '🐾', storm: '🌀' };
setTimeout(() => { try { document.getElementById('brain-mode').value = brainMode(); document.getElementById('flights-view').value = flightsView(); } catch (_) {} }, 0);
let lastQA = null;
const brainMode = () => { try { return localStorage.getItem('athena_brain') || 'auto'; } catch (_) { return 'auto'; } };
function setBrainMode(v) {
  try { localStorage.setItem('athena_brain', v); } catch (_) {}
  logLine('info', 'Cérebro Athena: ' + ({ auto: 'automático', ask: 'só quando você pedir', off: 'desligado' }[v] || v));
}
const easeIO = (t) => t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;   // sai devagar, chega devagar (cúbica)
const smooth01 = (t) => t * t * (3 - 2 * t);
const easeBackOut = (t, c = 1.70158) => { const u = t - 1; return 1 + (c + 1) * u * u * u + c * u * u; };   // passa um pouco do ponto e volta
const clamp01 = (t) => Math.max(0, Math.min(1, t));

/* ---------------------------------------------------------------- narração
   A Athena fala as legendas. Primeiro tenta a voz neural do servidor (/api/tts,
   edge-tts, com cache); se não der, usa a voz pt-BR do Windows/navegador. */
const narrOn = () => { try { return localStorage.getItem('athena_narrate') !== '0'; } catch (_) { return true; } };
function setNarrate(on) {
  try { localStorage.setItem('athena_narrate', on ? '1' : '0'); } catch (_) {}
  const sw = document.getElementById('sw-narrate'); if (sw) sw.classList.toggle('on', on);
  document.querySelectorAll('.hu-mute').forEach(b => { b.classList.toggle('off', !on); b.innerHTML = on ? '🔊' : '🔇'; });
  if (!on) Narr.stop();
  else if (Holo.active) Holo.resay();
  logLine('info', 'narração por voz: ' + (on ? 'ligada' : 'desligada'));
}
