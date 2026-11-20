// Athena · GPS e voos

/* ---------------------------------------------------------------- o mapa 3D (motor próprio, em canvas) */
class GpsMap {
  constructor(opts) {
    this.o = opts;
    const center = document.getElementById('center');
    this.el = document.createElement('div'); this.el.className = 'gps-stage';
    this.cv = document.createElement('canvas'); this.cv.className = 'gps-map';
    this.hud = document.createElement('canvas'); this.hud.className = 'gps-hud';
    this.el.append(this.cv, this.hud);
    center.insertBefore(this.el, popupLayer);
    this.ctx = this.cv.getContext('2d'); this.hx = this.hud.getContext('2d');
    this.cam = { x: 128, y: 128, z: 3, b: 0, t: 0 };            // centro (mundo 0..256), zoom, rumo (rad), inclinação (graus)
    this.anim = null; this.alpha = 0; this.alphaT = 1; this.style = mapStyle; this.fails = 0;
    this.tiles = new Map(); this.acc = null; this.tintLeft = 6; this.tintBoost = 0; this.look = gpsLook; this.gen = -1;
    this.lookBtn = document.createElement('button'); this.lookBtn.className = 'gps-look'; this.el.append(this.lookBtn);
    this.lookBtn.addEventListener('pointerdown', (e) => e.stopPropagation());
    this.lookBtn.onclick = (e) => { e.stopPropagation(); this.setLook(this.look === 'holo' ? 'escuro' : 'holo'); };
    this.paintLookBtn();
    this.routes = []; this.sel = 0; this.reveal = 0; this.revealT0 = 0; this.drive = null; this.hl = -1; this.flash = null;
    this.P = 1400; this.fy = 0.5; this.fyT = 0.5;
    this.T = 0; this.last = 0; this.dead = false;
    this.resize();
    this._onResize = () => this.resize(); window.addEventListener('resize', this._onResize);
    this.bindInput();
    this._frame = (ts) => this.frame(ts);
    this.raf = requestAnimationFrame(this._frame);
  }
  resize() {
    const r = this.el.getBoundingClientRect();
    this.W = Math.max(1, Math.round(r.width)); this.H = Math.max(1, Math.round(r.height));
    this.EX = Math.round(this.H * 1.6);                          // parte de cima (aparece quando o mapa inclina)
    this.EXW = Math.round(this.W * 0.55);                        // e dos lados (o fundo encolhe com a perspectiva)
    this.CW = this.W + this.EXW * 2;
    // teto de pixels do mapa inclinado (~7 Mpx): leve até em PC de 4 GB; a parte de longe fica achatada, ninguém nota
    const dpr = this.dpr = Math.max(0.6, Math.min(1.5, window.devicePixelRatio || 1, Math.sqrt(7e6 / (this.CW * (this.H + this.EX)))));
    this.cv.width = this.CW * dpr; this.cv.height = (this.H + this.EX) * dpr;
    this.cv.style.width = this.CW + 'px'; this.cv.style.height = (this.H + this.EX) + 'px'; this.cv.style.top = -this.EX + 'px'; this.cv.style.left = -this.EXW + 'px';
    const hd = Math.min(2, window.devicePixelRatio || 1); this.hdpr = hd;
    this.hud.width = this.W * hd; this.hud.height = this.H * hd; this.hud.style.width = this.W + 'px'; this.hud.style.height = this.H + 'px';
  }
  // ---- câmera
  get side() { return this.o.cardW ? this.o.cardW() : 0; }
  get ox() { return (this.W - this.side) / 2 + 6; }               // o centro da área livre (à esquerda do cartão)
  get oy() { return this.H * this.fy; }
  toMap(wx, wy) {                                                  // mundo → plano do mapa (px do canvas, antes de inclinar)
    const s = Math.pow(2, this.cam.z), dx = (wx - this.cam.x) * s, dy = (wy - this.cam.y) * s, cb = Math.cos(this.cam.b), sb = Math.sin(this.cam.b);
    return [this.EXW + this.ox + dx * cb + dy * sb, this.EX + this.oy - dx * sb + dy * cb];
  }
  fromMap(mx, my) {
    const s = Math.pow(2, this.cam.z), x = mx - this.EXW - this.ox, y = my - this.EX - this.oy, cb = Math.cos(this.cam.b), sb = Math.sin(this.cam.b);
    return [this.cam.x + (x * cb - y * sb) / s, this.cam.y + (x * sb + y * cb) / s];
  }
  toScreen(mx, my) {                                               // plano do mapa → tela (a mesma conta do CSS: perspective + rotateX)
    const t = this.cam.t * Math.PI / 180, x = mx - this.EXW - this.ox, y = my - this.EX - this.oy;
    const z = y * Math.sin(t), k = this.P / (this.P - z);
    return [this.ox + x * k, this.oy + y * Math.cos(t) * k, k];
  }
  fromScreen(sx, sy) {
    const t = this.cam.t * Math.PI / 180, X = sx - this.ox, Y = sy - this.oy;
    const den = this.P * Math.cos(t) + Y * Math.sin(t); if (den <= 1) return null;
    const y = Y * this.P / den, k = this.P / (this.P - y * Math.sin(t));
    return [this.EXW + this.ox + X / k, this.EX + this.oy + y];
  }
  worldToScreen(wx, wy) { const m = this.toMap(wx, wy); return this.toScreen(m[0], m[1]); }
  // ---- animação da câmera
  fly(to, dur = 1.6, ease) {
    const c = this.cam, from = { x: c.x, y: c.y, z: c.z, b: c.b, t: c.t };
    let db = ((to.b ?? c.b) - c.b) % (Math.PI * 2); if (db > Math.PI) db -= Math.PI * 2; if (db < -Math.PI) db += Math.PI * 2;
    this.anim = { from, to: { x: to.x ?? c.x, y: to.y ?? c.y, z: to.z ?? c.z, b: c.b + db, t: to.t ?? c.t }, t0: this.T, dur, ease: ease || 'io', arc: to.arc };
  }
  fitBox(pts, pad = 0.12) {
    let a = 1e9, b = 1e9, c = -1e9, d = -1e9;
    pts.forEach(([la, lo]) => { const w = gpsW(la, lo); a = Math.min(a, w[0]); b = Math.min(b, w[1]); c = Math.max(c, w[0]); d = Math.max(d, w[1]); });
    const fw = (this.W - this.side) * (1 - pad * 2) - 30, fh = this.H * (1 - pad * 2) - 40;
    const z = Math.log2(Math.min(fw / Math.max(1e-9, c - a), fh / Math.max(1e-9, d - b)));
    return { x: (a + c) / 2, y: (b + d) / 2, z: Math.max(2, Math.min(17.2, z)) };
  }
  // ---- quadradinhos do mapa (pintados uma vez na cor do tema)
  tile(kind, z, x, y) {
    const st = MAP_STYLES[this.style]; if (kind === 'lbl' && !st.labels) return null;
    const key = this.style + kind + z + '/' + x + '/' + y;
    let t = this.tiles.get(key);
    if (!t) {
      if (this.tiles.size > 300) {                                 // memória curta: some primeiro o que saiu da tela há mais tempo
        const old = [...this.tiles].filter(([, v]) => this.T - v.used > 1.2).sort((a, b) => a[1].used - b[1].used);
        for (const [k] of old) { this.tiles.delete(k); if (this.tiles.size < 220) break; }
      }
      t = { img: new Image(), c: null, used: this.T, ok: false };
      t.img.decoding = 'async';
      t.img.onload = () => { t.ok = true; t.c = null; };
      t.img.onerror = () => { t.bad = true; if (kind === 'base') this.tileFailed(); };
      t.img.src = (kind === 'lbl' ? st.labels : st.base)(z, x, y);
      this.tiles.set(key, t);
    }
    t.used = this.T;
    if (!t.ok) return null;
    const gen = this.dark ? gpsLevels.gen : 0;
    if (!t.c || (t.gen !== gen && t.img)) {                      // pinta o quadradinho (escuro sóbrio ou holograma na cor do tema)
      if (this.tintLeft <= 0) return t.c;                          // poucos por quadro: nada de engasgo quando chegam muitos de uma vez
      this.tintLeft--;
      const c = t.c || document.createElement('canvas'); c.width = c.height = 256;
      const g = c.getContext('2d'); g.clearRect(0, 0, 256, 256);
      if (this.dark) {
        if (kind === 'lbl') { g.filter = 'grayscale(1) brightness(1.18)'; g.drawImage(t.img, 0, 0); }
        else if (this.style === 'sat') { g.filter = 'brightness(.78) saturate(.75) contrast(1.08)'; g.drawImage(t.img, 0, 0); }
        else if (st.invert) { g.filter = 'invert(1) grayscale(1) brightness(.92) contrast(1.28)'; g.drawImage(t.img, 0, 0); }
        else { g.filter = `grayscale(1) brightness(${gpsLevels.k.toFixed(3)}) contrast(${gpsLevels.c.toFixed(3)})`; g.drawImage(t.img, 0, 0); }
        g.filter = 'none';
        if (kind !== 'lbl' && this.style !== 'sat') { g.globalCompositeOperation = 'multiply'; g.fillStyle = 'rgb(226,232,240)'; g.fillRect(0, 0, 256, 256); }   // um frio leve, como o Maps à noite
      } else if (kind === 'lbl') { g.filter = 'brightness(1.35)'; g.drawImage(t.img, 0, 0); g.filter = 'none'; g.globalCompositeOperation = 'source-atop'; g.fillStyle = hexA(this.acc, 0.22); g.fillRect(0, 0, 256, 256); }
      else {
        g.filter = st.invert ? 'invert(1) grayscale(1) brightness(.95) contrast(1.35)' : this.style === 'sat' ? 'grayscale(1) brightness(.9) contrast(1.2)' : 'grayscale(1) brightness(1.55) contrast(1.45)';
        g.drawImage(t.img, 0, 0); g.filter = 'none';
        g.globalCompositeOperation = 'color'; g.fillStyle = this.acc; g.fillRect(0, 0, 256, 256);
        g.globalCompositeOperation = 'multiply'; g.fillStyle = 'rgb(150,175,190)'; g.fillRect(0, 0, 256, 256);
      }
      g.globalCompositeOperation = 'source-over'; t.c = c; t.gen = gen;
      if (!this.dark || gpsLevels.done) t.img = null;                // fica só a versão pintada (metade da memória)
    }
    return t.c;
  }
  setLook(v) {
    if (v === this.look) return;
    this.look = gpsLook = v; try { localStorage.setItem('athena_gps_look', v); } catch (_) {}
    this.tiles.clear(); this.tintBoost = this.T + 0.8; this.flash = this.T;   // um clarão curto esconde a troca
    this.paintLookBtn(); this.o.onStyle && this.o.onStyle(this.style);
  }
  paintLookBtn() {
    const holo = this.look === 'holo';
    this.lookBtn.innerHTML = `<i>${holo ? '◈' : '◐'}</i><span>${holo ? 'HOLOGRAMA' : 'ESCURO'}</span>`;
    this.lookBtn.title = holo ? 'Mapa holográfico (cor do tema). Clique para o mapa escuro' : 'Mapa escuro (estilo Google Maps à noite). Clique para o holograma';
    this.lookBtn.classList.toggle('holo', holo);
  }
  get dark() { return this.look !== 'holo'; }
  tileFailed() {
    if (++this.fails < 5) return;
    const i = MAP_CHAIN.indexOf(this.style); if (i < 0 || i >= MAP_CHAIN.length - 1) return;
    this.fails = 0; this.style = MAP_CHAIN[i + 1]; this.tiles.clear();
    logLine('warn', 'GPS: mapa ' + MAP_CHAIN[i].toUpperCase() + ' indisponível, usando ' + this.style.toUpperCase());
    this.o.onStyle && this.o.onStyle(this.style);
  }
  drawTiles(g) {
    const st = MAP_STYLES[this.style], zi = Math.max(1, Math.min(st.max, Math.round(this.cam.z + 0.15)));
    // a parte do mundo que aparece (até o horizonte)
    const t = this.cam.t * Math.PI / 180, hz = t > 0.01 ? Math.max(0, this.oy - this.P * Math.cos(t) / Math.sin(t) + 40) : 0;
    // inclinado, o fundo fica longe e pequeno: lá vai um zoom a menos (4x menos quadradinhos, mesma cara)
    const mid = this.cam.t > 18 ? hz + (this.H - hz) * 0.42 : hz;
    const bands = mid > hz + 4 ? [[hz, mid + 30, zi - 1, false], [mid, this.H, zi, true]] : [[hz, this.H, zi, true]];
    for (const [ya, yb, z0, lbl] of bands) {
      let z = Math.max(1, z0);
      const pts = [[0, ya], [this.W, ya], [0, yb], [this.W, yb], [this.W / 2, ya]].map(([x, y]) => this.fromScreen(x, y)).filter(Boolean)
        .map(([mx, my]) => this.fromMap(mx, Math.max(0, my)));
      if (!pts.length) continue;
      for (;;) {
        const n = Math.pow(2, z), k = n / 256, xs = pts.map(p => p[0] * k), ys = pts.map(p => p[1] * k);
        const x0 = Math.floor(Math.min(...xs)) - 1, x1 = Math.floor(Math.max(...xs)) + 1, y0 = Math.max(0, Math.floor(Math.min(...ys)) - 1), y1 = Math.min(n - 1, Math.floor(Math.max(...ys)) + 1);
        if ((x1 - x0 + 1) * (y1 - y0 + 1) > 220 && z > 1) { z--; continue; }
        this.drawRange(g, z, x0, x1, y0, y1, ya, lbl);
        break;
      }
    }
  }
  drawRange(g, zi, x0, x1, y0, y1, ya = 0, labels = true) {
    const n = Math.pow(2, zi), cb = Math.cos(this.cam.b), sb = Math.sin(this.cam.b);
    const sc = Math.pow(2, this.cam.z - zi);                       // px do canvas por px do quadradinho
    for (const kind of ['base', 'lbl']) {
      if (kind === 'lbl' && (this.cam.z < 11 || !labels)) continue;
      g.globalAlpha = kind === 'lbl' ? Math.min(1, (this.cam.z - 11) / 1.5) * 0.9 : 1;
      for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) {
        // só os quadradinhos que caem na tela (a caixa do mundo girado sobra muito nas pontas)
        const c0 = this.worldToScreen((x + 0.5) * 256 / n, (y + 0.5) * 256 / n);
        if (!c0 || c0[2] <= 0) continue;
        const m = 256 * sc * Math.max(0.3, c0[2]) * 0.75 + 8;
        if (c0[0] < -m || c0[0] > this.W + m || c0[1] < ya - m || c0[1] > this.H + m) continue;
        const xx = ((x % n) + n) % n;
        let img = this.tile(kind, zi, xx, y), sx = 0, sy = 0, sw = 256;
        if (!img && kind === 'base') {                           // ainda carregando: usa um pedaço do quadradinho de baixo zoom
          for (let up = 1; up <= 3 && !img; up++) {
            const z2 = zi - up; if (z2 < 0) break;
            const f = 1 << up, px = Math.floor(xx / f), py = Math.floor(y / f), key = this.style + 'base' + z2 + '/' + px + '/' + py, t2 = this.tiles.get(key);
            if (t2 && t2.ok) { img = this.tile('base', z2, px, py); sw = 256 / f; sx = (xx % f) * sw; sy = (y % f) * sw; }
          }
        }
        if (!img) continue;
        const [mx, my] = this.toMap(x * 256 / n, y * 256 / n), sz = 256 * sc;
        g.setTransform(this.dpr * cb, -this.dpr * sb, this.dpr * sb, this.dpr * cb, mx * this.dpr, my * this.dpr);
        g.drawImage(img, sx, sy, sw, sw, -0.5, -0.5, sz + 1, sz + 1);
      }
    }
    g.setTransform(this.dpr, 0, 0, this.dpr, 0, 0); g.globalAlpha = 1;
  }
  // ---- rota
  setRoutes(routes, sel = 0) {
    this.routes = routes.map(r => ({ ...r, w: r.pts.map(([la, lo]) => gpsW(la, lo)) }));
    this.sel = sel; this.reveal = 0; this.revealT0 = this.T;
    const st = MAP_STYLES[this.style], w = this.routes[0] && this.routes[0].w;
    if (w && !gpsLevels.done && this.style !== 'sat' && !st.invert) {   // mede o cinza deste servidor de mapas perto da rota
      const c = w[Math.floor(w.length / 2)], n = 1 << 14, tx = Math.floor(c[0] / 256 * n), ty = Math.floor(c[1] / 256 * n);
      gpsProbeLevels([[tx, ty], [tx + 1, ty], [tx, ty + 1], [tx - 1, ty - 1]].map(([x, y]) => st.base(14, x, y)), () => { this.tintBoost = this.T + 0.8; });
    }
  }
  pathOf(r, upto) {                                                // a linha no plano do mapa (até "upto" km)
    const p = new Path2D(), W = r.w, cum = r.cum;
    let first = true, lastX = -1e9, lastY = -1e9;
    if (upto !== undefined && upto <= 0) return p;
    for (let i = 0; i < W.length; i++) {
      if (upto !== undefined && i > 0 && cum[i] > upto) {
        const a = cum[i - 1] ?? 0, f = (upto - a) / Math.max(1e-9, cum[i] - a), m = this.toMap(W[i - 1][0] + (W[i][0] - W[i - 1][0]) * f, W[i - 1][1] + (W[i][1] - W[i - 1][1]) * f);
        p.lineTo(m[0], m[1]); break;
      }
      const m = this.toMap(W[i][0], W[i][1]);
      if (Math.abs(m[0] - lastX) + Math.abs(m[1] - lastY) < 0.8 && i < W.length - 1) continue;
      first ? p.moveTo(m[0], m[1]) : p.lineTo(m[0], m[1]); first = false; lastX = m[0]; lastY = m[1];
    }
    return p;
  }
  posAt(r, km) {                                                   // ponto e direção a "km" do começo
    const cum = r.cum, W = r.w; let lo = 0, hi = cum.length - 1;
    if (km <= 0) return { w: W[0], i: 0 }; if (km >= cum[hi]) return { w: W[hi], i: hi };
    while (hi - lo > 1) { const m = (lo + hi) >> 1; cum[m] <= km ? lo = m : hi = m; }
    const f = (km - cum[lo]) / Math.max(1e-9, cum[hi] - cum[lo]);
    return { w: [W[lo][0] + (W[hi][0] - W[lo][0]) * f, W[lo][1] + (W[hi][1] - W[lo][1]) * f], i: lo };
  }
  headingAt(r, km) {                                               // rumo (rad, a partir do norte) olhando um pouco à frente
    const a = this.posAt(r, Math.max(0, km - 0.01)).w, b = this.posAt(r, km + 0.045).w;
    return Math.atan2(b[0] - a[0], -(b[1] - a[1]));
  }
  drawRoutes(g) {
    const acc = this.acc, T = this.T;
    // alternativas: tracejadas e apagadas
    const dark = this.dark;
    this.routes.forEach((r, i) => {
      if (i === this.sel) return;
      const p = this.pathOf(r), col = gpsAltCol(i - (i > this.sel ? 1 : 0), this.look);
      g.lineCap = g.lineJoin = 'round';
      if (dark) {                                                  // como no Maps: alternativas cinza, contínuas, com contorno
        g.strokeStyle = hexA('#16191d', 0.95 * this.reveal); g.lineWidth = 9; g.stroke(p);
        g.strokeStyle = hexA(col, 0.78 * this.reveal); g.lineWidth = 5; g.stroke(p);
        return;
      }
      g.strokeStyle = 'rgba(0,0,0,.55)'; g.lineWidth = 7; g.stroke(p);
      g.setLineDash([7, 7]); g.lineDashOffset = -T * 6; g.strokeStyle = hexA(col, 0.75 * this.reveal); g.lineWidth = 3.2; g.stroke(p); g.setLineDash([]);
    });
    const r = this.routes[this.sel]; if (!r) return;
    const total = r.cum[r.cum.length - 1], upto = total * this.reveal;
    const p = this.pathOf(r, this.reveal < 1 ? upto : undefined);
    g.lineCap = g.lineJoin = 'round';
    if (dark) {                                                    // linha cheia com contorno escuro (estilo Maps) e um brilho discreto da Athena
      g.strokeStyle = hexA(acc, 0.13); g.lineWidth = 20; g.stroke(p);
      g.strokeStyle = gpsShade(acc, 0.42); g.lineWidth = 11.5; g.stroke(p);
      g.strokeStyle = acc; g.lineWidth = 7.5; g.stroke(p);
      g.setLineDash([2, 30]); g.lineDashOffset = -T * 40; g.strokeStyle = 'rgba(255,255,255,.75)'; g.lineWidth = 3.2; g.stroke(p); g.setLineDash([]);
    } else {
      g.strokeStyle = 'rgba(0,0,0,.6)'; g.lineWidth = 13; g.stroke(p);                      // sombra (separa do mapa)
      g.strokeStyle = hexA(acc, 0.16); g.lineWidth = 22; g.stroke(p);                       // brilho
      g.strokeStyle = hexA(acc, 0.35); g.lineWidth = 11; g.stroke(p);
      g.strokeStyle = acc; g.lineWidth = 5.5; g.stroke(p);
      g.strokeStyle = 'rgba(255,255,255,.85)'; g.lineWidth = 1.6; g.stroke(p);
      // pulsos andando no sentido da viagem
      g.setLineDash([3, 26]); g.lineDashOffset = -T * 46; g.strokeStyle = '#fff'; g.lineWidth = 4.5; g.globalAlpha = 0.9; g.stroke(p); g.setLineDash([]); g.globalAlpha = 1;
    }
    // já percorrido (no modo percurso)
    if (this.drive) { const pd = this.pathOf(r, this.drive.km); g.strokeStyle = dark ? 'rgba(120,128,138,.9)' : 'rgba(4,10,14,.62)'; g.lineWidth = dark ? 7.6 : 7; g.stroke(pd); }
    // a ponta da linha desenhando
    if (this.reveal < 1) {
      const e = this.posAt(r, upto).w, m = this.toMap(e[0], e[1]);
      const gr = g.createRadialGradient(m[0], m[1], 0, m[0], m[1], 26); gr.addColorStop(0, '#fff'); gr.addColorStop(0.25, hexA(acc, 0.8)); gr.addColorStop(1, hexA(acc, 0));
      g.fillStyle = gr; g.beginPath(); g.arc(m[0], m[1], 26, 0, 6.2832); g.fill();
    }
    // manobras: losangos no chão com o número
    if (this.reveal >= 1 && this.cam.z > 12.2) {
      r.steps.forEach((st, i) => {
        if (i === 0 || i === r.steps.length - 1) return;
        const w = gpsW(st.at[0], st.at[1]), m = this.toMap(w[0], w[1]);
        if (m[0] < -40 || m[0] > this.CW + 40 || m[1] < 0 || m[1] > this.EX + this.H + 40) return;
        const on = i === this.hl, R = on ? 11 : 8;
        g.save(); g.translate(m[0], m[1]); g.rotate(Math.PI / 4 - this.cam.b);
        g.fillStyle = on ? '#fff' : 'rgba(4,14,20,.9)'; g.strokeStyle = acc; g.lineWidth = 2; g.fillRect(-R, -R, R * 2, R * 2); g.strokeRect(-R, -R, R * 2, R * 2); g.restore();
        g.fillStyle = on ? '#04121a' : '#fff'; g.font = `700 ${on ? 11 : 9}px 'Share Tech Mono', monospace`; g.textAlign = 'center'; g.textBaseline = 'middle';
        g.fillText(String(i), m[0], m[1] + 0.5);
      });
    }
    // o "carro" do percurso
    if (this.drive) {
      const q = this.posAt(r, this.drive.km).w, m = this.toMap(q[0], q[1]), h = this.drive.h - this.cam.b;
      g.save(); g.translate(m[0], m[1]); g.rotate(h);
      const gr = g.createRadialGradient(0, 0, 0, 0, 0, 34); gr.addColorStop(0, hexA(acc, 0.55)); gr.addColorStop(1, hexA(acc, 0)); g.fillStyle = gr; g.beginPath(); g.arc(0, 0, 34, 0, 6.2832); g.fill();
      g.beginPath(); g.moveTo(0, -17); g.lineTo(12, 13); g.lineTo(0, 6); g.lineTo(-12, 13); g.closePath();
      g.fillStyle = '#fff'; g.shadowColor = acc; g.shadowBlur = 14; g.fill(); g.shadowBlur = 0; g.strokeStyle = acc; g.lineWidth = 2; g.stroke(); g.restore();
    }
  }
  // ---- por cima (sem inclinação): faróis de saída e chegada, névoa, bússola
  drawHud(h) {
    const acc = this.acc, T = this.T, r = this.routes[this.sel];
    h.clearRect(0, 0, this.W, this.H);
    const t = this.cam.t;
    if (t > 1) {                                                   // névoa no horizonte
      const hzY = this.oy - this.P * Math.cos(t * Math.PI / 180) / Math.sin(t * Math.PI / 180);
      const top = Math.max(0, hzY), fg = h.createLinearGradient(0, top, 0, top + this.H * 0.42);
      const fc = this.dark ? '12,13,15' : '4,7,11';
      fg.addColorStop(0, `rgba(${fc},1)`); fg.addColorStop(1, `rgba(${fc},0)`);
      h.fillStyle = fg; h.fillRect(0, 0, this.W, top + this.H * 0.42);
      if (hzY > 0) { h.fillStyle = `rgba(${fc},1)`; h.fillRect(0, 0, this.W, hzY); }
      if (!this.dark) { h.strokeStyle = hexA(acc, 0.35 * Math.min(1, t / 20)); h.lineWidth = 1; h.beginPath(); h.moveTo(0, top + 0.5); h.lineTo(this.W, top + 0.5); h.stroke(); }
    }
    // bordas apagando no fundo
    const ec = this.dark ? '12,13,15' : '4,7,11';
    const ed = h.createLinearGradient(0, 0, 0, this.H); ed.addColorStop(0.8, `rgba(${ec},0)`); ed.addColorStop(1, `rgba(${ec},.9)`); h.fillStyle = ed; h.fillRect(0, 0, this.W, this.H);
    if (this.hudUnder) this.hudUnder(h);                           // (mapa novo: pulsos, manobras e o carro vão aqui, por baixo dos faróis)
    if (!r || this.reveal <= 0.02) return;
    const pin = (ll, kind, name, sub, avoid) => {
      const w = gpsW(ll.lat, ll.lon), s = this.worldToScreen(w[0], w[1]); if (!s || s[2] <= 0) return null;
      const [X, Y, k] = s; if (X < -60 || X > this.W + 60 || Y < -60 || Y > this.H + 60) return null;
      const col = kind === 'a' ? '#4fffb0' : '#ff5b7a', bh = Math.min(140, 46 + 60 * k * (t / 45 + 0.4));
      // farol de luz subindo do chão
      const g = h.createLinearGradient(X, Y, X, Y - bh); g.addColorStop(0, hexA(col, 0.95)); g.addColorStop(1, hexA(col, 0));
      h.fillStyle = g; h.fillRect(X - 2, Y - bh, 4, bh);
      h.globalAlpha = 0.35; h.fillRect(X - 7, Y - bh * 0.7, 14, bh * 0.7); h.globalAlpha = 1;
      for (let i = 0; i < 2; i++) { const ph = (T * 0.7 + i / 2) % 1; h.strokeStyle = hexA(col, (1 - ph) * 0.9); h.lineWidth = 1.6;
        h.beginPath(); h.ellipse(X, Y, 6 + ph * 26, (6 + ph * 26) * Math.max(0.35, Math.cos(t * Math.PI / 180)), 0, 0, 6.2832); h.stroke(); }
      h.fillStyle = col; h.beginPath(); h.arc(X, Y, 6, 0, 6.2832); h.fill(); h.fillStyle = '#04121a'; h.beginPath(); h.arc(X, Y, 2.6, 0, 6.2832); h.fill();
      // etiqueta
      h.font = "700 11px 'Share Tech Mono', monospace"; const l1 = (kind === 'a' ? 'PARTIDA · ' : 'CHEGADA · ') + name.toUpperCase().slice(0, 30);
      h.font = "600 12px 'Rajdhani', sans-serif"; const w1 = Math.max(h.measureText(sub).width, (h.font = "700 11px 'Share Tech Mono', monospace", h.measureText(l1).width)) + 16;
      const lh = sub ? 34 : 20; let lx = Math.min(this.W - this.side - w1 - 8, Math.max(8, X - w1 / 2)), ly = Y - bh - 34;
      if (avoid && lx < avoid[0] + avoid[2] + 6 && avoid[0] < lx + w1 + 6 && ly < avoid[1] + avoid[3] + 6 && avoid[1] < ly + lh + 6) {
        // as duas etiquetas se encostariam (partida e chegada perto na tela): esta desce para baixo do ponto
        ly = Math.max(ly, Y + 22); h.strokeStyle = hexA(col, 0.6); h.lineWidth = 1; h.beginPath(); h.moveTo(X, Y + 7); h.lineTo(X, ly); h.stroke();
      }
      h.fillStyle = 'rgba(3,10,15,.86)'; h.fillRect(lx, ly, w1, sub ? 34 : 20); h.strokeStyle = hexA(col, 0.8); h.strokeRect(lx + 0.5, ly + 0.5, w1 - 1, (sub ? 34 : 20) - 1);
      h.fillStyle = col; h.fillRect(lx, ly, 3, sub ? 34 : 20);
      h.fillStyle = '#eaf6ff'; h.textBaseline = 'top'; h.textAlign = 'left'; h.fillText(l1, lx + 9, ly + 4);
      if (sub) { h.font = "600 12px 'Rajdhani', sans-serif"; h.fillStyle = '#9fb7c2'; h.fillText(sub, lx + 9, ly + 18); }
      return [lx, ly, w1, lh];
    };
    const rb = this.reveal > 0.97 ? pin(this.o.dest, 'b', this.o.dest.name || 'Destino', 'chegada ' + gpsEta(r.s * (1 - (this.drive ? this.drive.km / r.km : 0)))) : null;
    if (this.reveal > 0.05) pin(this.o.orig, 'a', this.o.orig.name || 'Partida', '', rb);
    // bússola
    const cx = 34, cy = this.H - 40;
    h.save(); h.translate(cx, cy); h.strokeStyle = hexA(acc, 0.5); h.lineWidth = 1; h.beginPath(); h.arc(0, 0, 18, 0, 6.2832); h.stroke();
    h.rotate(-this.cam.b); h.fillStyle = '#ff5b7a'; h.beginPath(); h.moveTo(0, -15); h.lineTo(5, 0); h.lineTo(-5, 0); h.fill(); h.fillStyle = hexA(acc, 0.8); h.beginPath(); h.moveTo(0, 15); h.lineTo(5, 0); h.lineTo(-5, 0); h.fill();
    h.restore(); h.fillStyle = '#eaf6ff'; h.font = "700 9px 'Share Tech Mono', monospace"; h.textAlign = 'center'; h.fillText('N', cx - 22 * Math.sin(this.cam.b), cy - 22 * Math.cos(this.cam.b) - 4);
    // flash do mergulho
    if (this.flash) {
      const u = (T - this.flash) / 1.1; if (u > 1) this.flash = null;
      else { h.globalCompositeOperation = 'lighter';
        for (let i = 0; i < 3; i++) { const v = Math.min(1, u * 1.4 - i * 0.14); if (v <= 0) continue; h.strokeStyle = hexA(acc, (1 - v) * 0.7); h.lineWidth = 2; h.beginPath(); h.arc(this.ox, this.oy, 30 + v * Math.max(this.W, this.H) * 0.7, 0, 6.2832); h.stroke(); }
        h.fillStyle = hexA(acc, Math.max(0, 0.22 * (1 - u * 2))); h.fillRect(0, 0, this.W, this.H); h.globalCompositeOperation = 'source-over'; }
    }
  }
  // ---- quadro
  frame(ts) {
    if (this.dead) return;
    this.raf = requestAnimationFrame(this._frame);
    const dt = Math.min(0.1, (ts - (this.last || ts)) / 1000); this.last = ts; this.T += dt;
    this.tintLeft = this.T < this.tintBoost ? 28 : 6;
    if (!this.tick(dt)) return;
    // desenha
    const g = this.ctx; g.setTransform(this.dpr, 0, 0, this.dpr, 0, 0);
    g.fillStyle = this.dark ? '#0f1012' : '#04080c'; g.fillRect(0, 0, this.CW, this.H + this.EX);
    this.drawTiles(g);
    if (!this.dark) {                                             // holograma: linha de varredura bem leve
      g.globalCompositeOperation = 'lighter';
      const sw = ((this.T * 0.12) % 1) * (this.H + this.EX), grd = g.createLinearGradient(0, sw - 60, 0, sw);
      grd.addColorStop(0, hexA(this.acc, 0)); grd.addColorStop(1, hexA(this.acc, 0.07)); g.fillStyle = grd; g.fillRect(0, sw - 60, this.CW, 60);
      g.globalCompositeOperation = 'source-over';
    }
    this.drawRoutes(g);
    this.cv.style.transformOrigin = `${this.EXW + this.ox}px ${this.EX + this.oy}px`;
    this.cv.style.transform = this.cam.t > 0.05 ? `perspective(${this.P}px) rotateX(${this.cam.t.toFixed(2)}deg)` : 'none';
    const h = this.hx; h.setTransform(this.hdpr, 0, 0, this.hdpr, 0, 0); this.drawHud(h);
    this.o.onFrame && this.o.onFrame(this);
  }
  accChanged(old) { if (old && !this.dark) this.tiles.clear(); }   // mudou a cor do tema: o holograma pinta tudo de novo
  // câmera, percurso e transparência: igual nos dois motores de mapa (o clássico e o novo, do athena_mapa.js)
  tick(dt) {
    const acc = cssAccent(); if (acc !== this.acc) { const old = this.acc; this.acc = acc; this.accChanged(old); }
    this.fy += (this.fyT - this.fy) * Math.min(1, dt * 3);
    // câmera
    if (this.anim) {
      const a = this.anim, u = Math.min(1, (this.T - a.t0) / a.dur), e = a.ease === 'out' ? 1 - Math.pow(1 - u, 3) : u < 0.5 ? 4 * u * u * u : 1 - Math.pow(-2 * u + 2, 3) / 2;
      const c = this.cam, F = a.from, G = a.to;
      c.z = F.z + (G.z - F.z) * e + (a.arc ? -a.arc * Math.sin(Math.PI * e) : 0);
      // anda em "coordenadas de zoom" para o centro não escorregar quando o zoom muda muito
      const s0 = Math.pow(2, F.z), s1 = Math.pow(2, G.z), sc = Math.pow(2, c.z), k = Math.abs(s1 - s0) > 1e-9 ? (1 / s0 - 1 / sc) / (1 / s0 - 1 / s1) : e;
      const kk = isFinite(k) ? Math.max(0, Math.min(1, k)) : e;
      c.x = F.x + (G.x - F.x) * kk; c.y = F.y + (G.y - F.y) * kk; c.b = F.b + (G.b - F.b) * e; c.t = F.t + (G.t - F.t) * e;
      if (u >= 1) { this.anim = null; a.done && a.done(); }
    }
    if (this.drive) this.stepDrive(dt);
    this.alpha += (this.alphaT - this.alpha) * Math.min(1, dt * 2.6);
    this.el.style.opacity = this.alpha.toFixed(3);
    if (this.alphaT === 0 && this.alpha < 0.01) { this.destroy(); return false; }
    this.reveal = Math.max(0, Math.min(1, (this.T - this.revealT0) / 1.7));
    return true;
  }
  // ---- percurso (prévia estilo Waze)
  startDrive(speedK = 1) {
    const r = this.routes[this.sel]; if (!r) return;
    const dur = Math.max(16, Math.min(46, 12 + r.km * 1.6));
    this.drive = { km: 0, v: r.km / dur * speedK, h: this.headingAt(r, 0), next: 0, paused: false, end: 0 };
    this.fyT = 0.7;
    // rota longa = prévia mais rápida: a câmera sobe junto (as ruas não passam borradas e os mapas dão tempo de chegar)
    const p = this.posAt(r, 0).w, zz = Math.max(12.4, (this.o.mode === 'car' || this.o.mode === 'moto' ? 16.4 : 17.2) - Math.max(0, Math.log2(this.drive.v / 0.45)));
    this.fly({ x: p[0], y: p[1], z: Math.min(MAP_STYLES[this.style].max + 1, zz), b: this.drive.h, t: 52 }, 1.8);
  }
  stopDrive(fit = true) { if (!this.drive) return; this.drive = null; this.fyT = 0.5; if (fit) this.o.onFit && this.o.onFit(); this.o.onDrive && this.o.onDrive(null); }
  stepDrive(dt) {
    const d = this.drive, r = this.routes[this.sel];
    if (this.anim) { this.o.onDrive && this.o.onDrive(d, r); return; }   // espera a câmera chegar (o banner já mostra a 1ª manobra)
    if (!d.paused && !d.end) d.km = Math.min(r.km, d.km + d.v * dt);
    const hT = this.headingAt(r, d.km); let dh = hT - d.h; dh = Math.atan2(Math.sin(dh), Math.cos(dh));
    d.h += dh * Math.min(1, dt * 3.2);
    const p = this.posAt(r, d.km).w;
    this.cam.x += (p[0] - this.cam.x) * Math.min(1, dt * 6); this.cam.y += (p[1] - this.cam.y) * Math.min(1, dt * 6);
    let db = d.h - this.cam.b; db = Math.atan2(Math.sin(db), Math.cos(db)); this.cam.b += db * Math.min(1, dt * 2.2);
    this.o.onDrive && this.o.onDrive(d, r);
    if (d.km >= r.km - 1e-6 && !d.end) d.end = this.T;
    if (d.end && this.T - d.end > 3) this.stopDrive(true);
  }
  // ---- mouse: arrastar, roda, clicar numa rota alternativa
  bindInput() {
    let drag = null;
    this.hud.addEventListener('pointerdown', (e) => {
      if (this.drive) return;
      drag = { x: e.clientX, y: e.clientY, cx: this.cam.x, cy: this.cam.y, moved: false, b: this.cam.b, t: this.cam.t, rot: e.button === 2 || e.shiftKey };
      this.hud.setPointerCapture(e.pointerId); this.anim = null;
    });
    this.hud.addEventListener('pointermove', (e) => {
      if (!drag) { this.hover(e); return; }
      const dx = e.clientX - drag.x, dy = e.clientY - drag.y; if (Math.abs(dx) + Math.abs(dy) > 3) drag.moved = true;
      if (drag.rot) { this.cam.b = drag.b + dx * 0.006; this.cam.t = Math.max(0, Math.min(55, drag.t - dy * 0.25)); return; }
      const s = Math.pow(2, this.cam.z), cb = Math.cos(this.cam.b), sb = Math.sin(this.cam.b), k = 1 / Math.max(0.45, Math.cos(this.cam.t * Math.PI / 180));
      this.cam.x = drag.cx - (dx * cb - dy * k * sb) / s; this.cam.y = drag.cy - (dx * sb + dy * k * cb) / s;
    });
    const up = (e) => {
      if (!drag) return; const d = drag; drag = null;
      if (!d.moved) this.click(e);
    };
    this.hud.addEventListener('pointerup', up); this.hud.addEventListener('pointercancel', () => { drag = null; });
    this.hud.addEventListener('contextmenu', (e) => e.preventDefault());
    this.hud.addEventListener('wheel', (e) => {
      e.preventDefault(); if (this.drive) return;
      const r = this.hud.getBoundingClientRect(), m = this.fromScreen(e.clientX - r.left, e.clientY - r.top); if (!m) return;
      const before = this.fromMap(m[0], m[1]); this.anim = null;
      this.cam.z = Math.max(2, Math.min(MAP_STYLES[this.style].max + 1.5, this.cam.z - e.deltaY * 0.0022));
      const m2 = this.fromScreen(e.clientX - r.left, e.clientY - r.top), after = this.fromMap(m2[0], m2[1]);
      this.cam.x += before[0] - after[0]; this.cam.y += before[1] - after[1];
    }, { passive: false });
    this.hud.addEventListener('dblclick', () => this.o.onFit && this.o.onFit());
  }
  hover(e) {
    const r = this.hud.getBoundingClientRect(), pick = this.pick(e.clientX - r.left, e.clientY - r.top);
    this.hud.style.cursor = pick >= 0 && pick !== this.sel ? 'pointer' : 'grab';
  }
  pick(sx, sy) {                                                   // qual rota está sob o mouse
    const m = this.fromScreen(sx, sy); if (!m) return -1;
    let best = -1, bd = 14 * 14;
    this.routes.forEach((r, i) => {
      for (let k = 0; k < r.w.length - 1; k += Math.max(1, Math.floor(r.w.length / 900))) {
        const a = this.toMap(r.w[k][0], r.w[k][1]), d2 = (a[0] - m[0]) ** 2 + (a[1] - m[1]) ** 2;
        if (d2 < bd) { bd = d2; best = i; }
      }
    });
    return best;
  }
  click(e) {
    const r = this.hud.getBoundingClientRect(), i = this.pick(e.clientX - r.left, e.clientY - r.top);
    if (i >= 0 && i !== this.sel) this.o.onPick && this.o.onPick(i);
  }
  fade(v) { this.alphaT = v; }
  destroy() {
    if (this.dead) return; this.dead = true; cancelAnimationFrame(this.raf);
    window.removeEventListener('resize', this._onResize); this.el.remove(); this.tiles.clear();
  }
}

/* ---------------------------------------------------------------- a experiência inteira */
let gpsNow = null;
function showGPS(plan) {
  try { if (plan && plan.dest) Hab.ev('gps', { destino: plan.dest.name, modo: plan.mode }); } catch (_) {}
  if (gpsNow) gpsNow.close(true);
  const st = { plan, sel: 0, mode: plan.mode, map: null, phase: 'globe', alive: true, t0: performance.now(), lastStep: -1, busy: false };
  // mapa novo: enquanto o globo gira até a cidade, o motor do mapa carrega e o caminho da rota é preparado
  const preparaCaminho = () => { if (window.AthenaMapa && st.alive) AthenaMapa.precarga(st.plan.routes[st.sel], st.mode); };
  if (window.AthenaMapa) AthenaMapa.aquece().then((ok) => { if (ok) preparaCaminho(); });
  const card = document.createElement('div'); card.className = 'img-pop holo gps-card'; card._label = 'GPS';
  card.innerHTML = `
    <div class="pop-head"><span class="pop-id">▸ GPS // ROTA</span>
      <span style="display:flex;gap:8px;align-items:center"><span class="pop-lock">● OSM</span><button class="pop-close" title="Fechar (Esc)">×</button></span></div>
    <div class="gp-od">
      <div class="gp-pt a"><i></i><div><small>PARTIDA</small><b></b><span></span></div></div>
      <button class="gp-swap" title="Inverter partida e chegada">⇅</button>
      <div class="gp-pt b"><i></i><div><small>CHEGADA</small><b></b><span></span></div></div>
    </div>
    <div class="gp-modes">${Object.entries(GPS_MODES).map(([k, [ic, n]]) => `<button data-m="${k}"><span>${ic}</span><small>${n}</small></button>`).join('')}</div>
    <div class="gp-sum"><div class="gp-time"><b></b><small>MIN</small></div><div class="gp-meta"><span class="gp-km"></span><span class="gp-eta"></span><span class="gp-via"></span></div></div>
    <div class="gp-alts"></div>
    <div class="gp-acts"><button class="gp-go">▶ PERCORRER</button><button class="gp-fit">◎ VISÃO GERAL</button><button class="gp-3d" title="Mapa inclinado (3D) ou plano">3D</button></div>
    <div class="gp-steps-h"><span>PASSO A PASSO</span><span class="gp-nst"></span></div>
    <div class="gp-steps"></div>
    <div class="gp-qr"><img alt="QR code da rota"><div><b>📱 NO CELULAR</b><span>Aponte a câmera para abrir a rota no Google Maps</span>
      <div class="gp-links"><a class="gp-gm" target="_blank" rel="noopener noreferrer">↗ GOOGLE MAPS</a><a class="gp-wz" target="_blank" rel="noopener noreferrer">↗ WAZE</a></div></div></div>
    <div class="pop-foot"><span class="pop-src"></span><span>sem trânsito ao vivo</span></div>`;
  const $ = (q) => card.querySelector(q);
  card.querySelector('.gp-steps').addEventListener('wheel', (e) => e.stopPropagation(), { passive: true });
  // banner do percurso (estilo Waze) por cima do mapa
  const banner = document.createElement('div'); banner.className = 'gps-banner';
  banner.innerHTML = `<div class="gb-ic"></div><div class="gb-tx"><b></b><span></span></div><div class="gb-ctl"><button class="gb-pause" title="Pausar">⏸</button><button class="gb-speed" title="Velocidade">1×</button><button class="gb-stop" title="Parar">■</button></div>
    <div class="gb-bar"><i></i></div><div class="gb-foot"><span class="gb-left"></span><span class="gb-eta"></span></div>`;

  const R = () => st.plan.routes[st.sel];
  function paintCard() {
    const p = st.plan, r = R();
    $('.gp-pt.a b').textContent = p.orig.name || 'Partida'; $('.gp-pt.a span').textContent = p.orig.label || '';
    $('.gp-pt.b b').textContent = p.dest.name || 'Destino'; $('.gp-pt.b span').textContent = p.dest.label || '';
    card.querySelectorAll('.gp-modes button').forEach(b => b.classList.toggle('on', b.dataset.m === st.mode));
    const mm = Math.max(1, Math.round(r.s / 60));
    $('.gp-time b').textContent = mm < 60 ? mm : gpsMin(mm).replace(' min', ''); $('.gp-time small').textContent = mm < 60 ? 'MIN' : 'HORAS';
    $('.gp-km').textContent = gpsKm(r.km) + ' ' + ({ car: 'de carro', moto: 'de moto', foot: 'a pé', bike: 'de bike' }[st.mode]);
    $('.gp-eta').innerHTML = 'chegada <b>' + gpsEta(r.s) + '</b>';
    $('.gp-via').textContent = r.via ? 'pela ' + r.via : '';
    const alts = $('.gp-alts'); alts.innerHTML = '';
    if (p.routes.length > 1) p.routes.forEach((rt, i) => {
      const b = document.createElement('button'); b.className = 'gp-alt' + (i === st.sel ? ' on' : '');
      const col = i === st.sel ? cssAccent() : gpsAltCol(i - (i > st.sel ? 1 : 0));
      b.innerHTML = `<i style="background:${col}"></i><b>${gpsMin(rt.s / 60)}</b><small>${gpsKm(rt.km)}${i === 0 ? ' · mais rápida' : ''}</small>`;
      b.onclick = (e) => { e.stopPropagation(); selectRoute(i); };
      alts.appendChild(b);
    });
    $('.gp-nst').textContent = r.steps.length + ' manobras';
    const box = $('.gp-steps'); box.innerHTML = '';
    r.steps.forEach((s, i) => {
      const row = document.createElement('div'); row.className = 'gp-step'; row.dataset.i = i;
      row.innerHTML = `<span class="gs-n">${i}</span><span class="gs-ic">${gpsIcon(s.k)}</span><span class="gs-t"></span><span class="gs-d">${i < r.steps.length - 1 ? gpsKm(s.km) : ''}</span>`;
      row.querySelector('.gs-t').textContent = s.t.replace(/\.$/, '');
      row.onclick = (e) => { e.stopPropagation(); flyStep(i); };
      row.onmouseenter = () => { if (st.map) st.map.hl = i; }; row.onmouseleave = () => { if (st.map) st.map.hl = -1; };
      box.appendChild(row);
    });
    const ln = p.links || {};
    $('.gp-gm').href = ln.google || '#'; $('.gp-wz').href = ln.waze || '#'; $('.gp-wz').style.display = st.mode === 'car' || st.mode === 'moto' ? '' : 'none';
    $('.gp-qr img').src = '/api/gps/qr?u=' + encodeURIComponent(ln.google || '');
    $('.pop-src').textContent = 'ROTAS: OSM · ' + String(p.source || '').toUpperCase() + ' · ' + MAP_STYLES[st.map ? st.map.style : mapStyle].credit;
    $('.gp-3d').classList.toggle('on', !st.map || st.map.cam.t > 5 || st.flat === false);
  }
  function selectRoute(i) {
    if (i === st.sel) return; st.sel = i; preparaCaminho();
    if (st.map) { st.map.sel = i; st.map.reveal = 0; st.map.revealT0 = st.map.T; if (st.map.drive) st.map.stopDrive(false); }
    paintCard(); logLine('info', 'GPS: rota ' + (i + 1) + ' de ' + st.plan.routes.length + ' (' + gpsMin(R().s / 60) + ')');
  }
  function fit(dur = 1.6) {
    const m = st.map; if (!m) return;
    const f = m.fitBox(R().pts.concat(st.plan.routes.flatMap(r => [r.pts[0], r.pts[r.pts.length - 1]])), 0.1);
    m.fly({ x: f.x, y: f.y, z: f.z - (st.flat ? 0 : 0.35), b: st.flat ? 0 : -0.18, t: st.flat ? 0 : 42 }, dur);
  }
  function flyStep(i) {
    const m = st.map, r = R(), s = r.steps[i]; if (!m || !s) return;
    if (m.drive) m.stopDrive(false);
    const w = gpsW(s.at[0], s.at[1]), h = m.headingAt(m.routes[st.sel], (s.d || 0) + 0.02);
    m.hl = i; m.fly({ x: w[0], y: w[1], z: Math.min(MAP_STYLES[m.style].max + 0.3, 16.4), b: h, t: 48 }, 1.5);
    card.querySelectorAll('.gp-step').forEach(x => x.classList.toggle('on', +x.dataset.i === i));
  }
  async function reroute(mode, swap) {
    if (st.busy) return; st.busy = true;
    const p = st.plan, o = swap ? p.dest : p.orig, d = swap ? p.orig : p.dest;
    card.classList.add('gp-busy'); logLine('warn', 'GPS: calculando ' + (swap ? 'a volta' : 'a rota ' + GPS_MODES[mode][1].toLowerCase()) + '...');
    try {
      const q = new URLSearchParams({ olat: o.lat, olon: o.lon, oname: o.name || '', olabel: o.label || '', dlat: d.lat, dlon: d.lon, dname: d.name || '', dlabel: d.label || '', mode });
      const res = await (await fetch('/api/gps/route?' + q)).json();
      if (res.error) throw new Error(res.error);
      st.plan = { ...p, ...res }; st.mode = mode; st.sel = 0; preparaCaminho();
      if (st.map) { st.map.o.orig = st.plan.orig; st.map.o.dest = st.plan.dest; st.map.o.mode = mode; st.map.stopDrive(false); st.map.setRoutes(st.plan.routes, 0); }
      paintCard(); fit(1.4);
      const r = R(); logLine('ok', `GPS: ${gpsKm(r.km)} ${GPS_MODES[mode][1].toLowerCase()} · ${gpsMin(r.s / 60)}`);
    } catch (e) { logLine('err', 'GPS: não consegui recalcular (' + e.message + ')'); }
    card.classList.remove('gp-busy'); st.busy = false;
  }
  card.querySelectorAll('.gp-modes button').forEach(b => b.onclick = (e) => { e.stopPropagation(); if (b.dataset.m !== st.mode) reroute(b.dataset.m); });
  $('.gp-swap').onclick = (e) => { e.stopPropagation(); reroute(st.mode, true); };
  $('.gp-fit').onclick = (e) => { e.stopPropagation(); if (st.map) { st.map.stopDrive(false); st.map.hl = -1; } fit(); };
  $('.gp-3d').onclick = (e) => { e.stopPropagation(); st.flat = !st.flat; if (st.map && !st.map.drive) st.map.fly({ t: st.flat ? 0 : 42, b: st.flat ? 0 : st.map.cam.b }, 0.9); paintCard(); };
  $('.gp-go').onclick = (e) => { e.stopPropagation(); if (!st.map) return; if (st.map.drive) { st.map.stopDrive(true); return; } startDrive(); };
  const say = (t) => { try { if (narrOn()) Narr.say(t, null, 0); } catch (_) {} };
  function startDrive() {
    const m = st.map; if (!m) return;
    st.lastStep = -1; m.hl = -1; m.startDrive(1);
    card.querySelector('.gp-go').textContent = '■ PARAR';
    if (!banner.isConnected) m.el.appendChild(banner);
    requestAnimationFrame(() => banner.classList.add('show'));
    logLine('info', 'GPS: percorrendo a rota (prévia, sem navegação ao vivo)');
  }
  banner.querySelector('.gb-stop').onclick = (e) => { e.stopPropagation(); st.map && st.map.stopDrive(true); };
  banner.querySelector('.gb-pause').onclick = (e) => { e.stopPropagation(); const d = st.map && st.map.drive; if (!d) return; d.paused = !d.paused; e.currentTarget.textContent = d.paused ? '▶' : '⏸'; };
  banner.querySelector('.gb-speed').onclick = (e) => { e.stopPropagation(); const d = st.map && st.map.drive; if (!d) return;
    const r = R(), base = r.km / Math.max(16, Math.min(46, 12 + r.km * 1.6)); d.k = d.k === 4 ? 1 : (d.k || 1) * 2; d.v = base * d.k; e.currentTarget.textContent = d.k + '×'; };
  function onDrive(d, r) {
    if (!d) {                                                     // terminou ou parou
      banner.classList.remove('show'); card.querySelector('.gp-go').textContent = '▶ PERCORRER';
      card.querySelectorAll('.gp-step').forEach(x => x.classList.remove('on', 'done'));
      return;
    }
    // a próxima manobra
    let ni = r.steps.findIndex((s, i) => i > 0 && (s.d || 0) > d.km + 0.004); if (ni < 0) ni = r.steps.length - 1;
    const ns = r.steps[ni], dist = Math.max(0, (ns.d || 0) - d.km), left = Math.max(0, r.km - d.km);
    const cur = Math.max(0, ni - 1);
    if (cur !== st.lastStep) {
      st.lastStep = cur;
      card.querySelectorAll('.gp-step').forEach(x => { const k = +x.dataset.i; x.classList.toggle('on', k === ni); x.classList.toggle('done', k < ni); });
      const row = card.querySelector(`.gp-step[data-i="${ni}"]`); if (row) row.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
      if (d.km < r.km - 0.01) say(ns.t);
    }
    banner.querySelector('.gb-ic').innerHTML = gpsIcon(d.end ? 'dest' : ns.k);
    banner.querySelector('.gb-tx b').textContent = d.end ? 'Você chegou!' : (dist < 0.02 ? 'Agora' : 'Em ' + gpsKm(dist));
    banner.querySelector('.gb-tx span').textContent = d.end ? (st.plan.dest.name || 'Destino') : ns.t.replace(/\.$/, '');
    setBar(banner.querySelector('.gb-bar i'), d.km / r.km);
    banner.querySelector('.gb-left').textContent = 'faltam ' + gpsKm(left) + ' · ' + gpsMin(r.s / 60 * left / r.km);
    banner.querySelector('.gb-eta').textContent = 'chegada ' + gpsEta(r.s * left / r.km);
    if (d.end && !d.said) { d.said = true; say('Você chegou ao destino: ' + (st.plan.dest.name || '')); }
  }

  // ---------------------------------------------------------------- 1) o globo gigante: a rota aparece no planeta
  const G = (la, lo) => athenaSphere.geo(la, lo);
  const r0 = R(), center = (() => { const v = r0.pts.reduce((a, p) => { const g = G(p[0], p[1]); return [a[0] + g[0], a[1] + g[1], a[2] + g[2]]; }, [0, 0, 0]), n = Math.hypot(...v) || 1;
    return { lat: Math.asin(-v[1] / n) * 180 / Math.PI, lon: Math.atan2(v[0], v[2]) * 180 / Math.PI }; })();
  function globeDraw(ctx, P, info, o, H) {
    if (!st.alive) return;
    const W = o.W * (st.map ? Math.max(0, 1 - st.map.alpha * 1.6) : 1); if (W < 0.02) return;
    const u = Math.min(1, (performance.now() - st.t0) / 1800), r = R(), acc = cssAccent();
    const n = r.pts.length, step = Math.max(1, Math.floor(n / 420)), upto = Math.floor(n * u);
    const seg = []; for (let i = 0; i <= upto && i < n; i += step) { const q = P(G(r.pts[i][0], r.pts[i][1]), 1.002); seg.push(q[2] > 0 ? q : null); }
    H.neon(ctx, H.splitSegs(seg), acc, 3, W);
    const qa = P(G(r.pts[0][0], r.pts[0][1]), 1.002), qb = P(G(r.pts[n - 1][0], r.pts[n - 1][1]), 1.002);
    if (qa[2] > 0 && qb[2] > 0) {                                  // mira travando no lugar
      const cx = (qa[0] + qb[0]) / 2, cy = (qa[1] + qb[1]) / 2, rr = Math.max(22, Math.hypot(qa[0] - qb[0], qa[1] - qb[1]) * 0.75), sp = o.t * 1.2;
      ctx.save(); ctx.globalAlpha = W * 0.85; ctx.strokeStyle = acc; ctx.lineWidth = 1.4;
      for (let i = 0; i < 4; i++) { const a = sp + i * Math.PI / 2; ctx.beginPath(); ctx.arc(cx, cy, rr + 10, a, a + 0.9); ctx.stroke(); }
      ctx.globalAlpha = W * 0.35; ctx.setLineDash([2, 5]); ctx.beginPath(); ctx.arc(cx, cy, rr + 24 + 6 * Math.sin(o.t * 3), 0, 6.2832); ctx.stroke(); ctx.setLineDash([]);
      ctx.restore();
    }
    [[st.plan.orig, '#4fffb0'], [st.plan.dest, '#ff5b7a']].forEach(([pl, col], k) => {
      if (k === 1 && u < 1) return;
      const q = P(G(pl.lat, pl.lon), 1.002); if (q[2] <= 0) return;
      H.ping(ctx, q[0], q[1], col, ((o.t % 1.6) / 1.6) * 1.5, o.k, W); H.glowDot(ctx, q[0], q[1], col, 4, W);
      ctx.globalAlpha = W; H.label(ctx, q[0], q[1], (pl.name || '').toUpperCase().slice(0, 22), col, o, k ? gpsKm(r.km) + ' · ' + gpsMin(r.s / 60) : 'PARTIDA');
    });
  }
  // (o modo ao vivo liga o globo e zera a mira: só depois dele apontamos para a rota)
  document.body.classList.add('gps-on');
  Promise.resolve(Holo.live({ card, draw: globeDraw, cardW: 360, onClose: () => close(true, true) })).then(() => { if (st.alive) athenaSphere.aim(center.lat, center.lon, 1); });
  paintCard();
  const span = ftKm(r0.pts[0][0], r0.pts[0][1], r0.pts[r0.pts.length - 1][0], r0.pts[r0.pts.length - 1][1]);
  const camFit = () => {
    const col = document.getElementById('center').getBoundingClientRect(), R0 = (athenaSphere.view.RR || 200) / Math.max(0.5, athenaSphere.camNow || 1);
    const fitPx = Math.min(col.width - 400, col.height) * 0.42;
    return Math.max(1.2, Math.min(64, fitPx / (Math.sin(Math.min(1.4, Math.max(0.0004, span / 6371 / 2) * 1.3)) * R0)));
  };
  st.cam = 1;
  setTimeout(() => { if (st.alive) { st.cam = Math.min(camFit(), 7); athenaSphere.camera(st.cam); } }, 1250);       // aproxima do país
  setTimeout(() => { if (st.alive) { const k = camFit(); st.cam = k; athenaSphere.camera(k); } }, 2150);              // e da cidade
  logLine('ok', `GPS: ${st.plan.orig.name} → ${st.plan.dest.name} · ${gpsKm(r0.km)} · ${gpsMin(r0.s / 60)} · ${st.plan.routes.length} caminho(s)`);

  // ---------------------------------------------------------------- 2) o mergulho: o globo vira as ruas
  // mergulha quando a câmera chegou perto da cidade (a rota já está grande no globo), sem esperar demais
  const diveWhen = () => {
    if (!st.alive || st.map) return;
    const el = performance.now() - st.t0;
    if (el < 3100 || (el < 5200 && st.cam > 7.5 && (athenaSphere.camNow || 1) < st.cam * 0.6)) return requestAnimationFrame(diveWhen);
    dive();
  };
  setTimeout(() => requestAnimationFrame(diveWhen), 2200);
  // dois motores de mapa: o novo (vetorial 3D, athena_mapa.js) quando está baixado, senão o clássico (imagens)
  function novoMapa(classico) {
    const o = { orig: st.plan.orig, dest: st.plan.dest, mode: st.mode, cardW: () => { const c = card.getBoundingClientRect(); return c.width ? c.width + 28 : 0; },
      onPick: (i) => selectRoute(i), onFit: () => { if (st.map) st.map.hl = -1; fit(); }, onDrive, onStyle: () => paintCard(), onFallback: (velho) => trocaMotor(velho) };
    if (!classico && window.AthenaMapa && AthenaMapa.pronto) { try { return AthenaMapa.cria(o); } catch (e) { logLine('warn', 'GPS: o mapa novo não abriu (' + e.message + '), usando o clássico'); } }
    return new GpsMap(o);
  }
  function trocaMotor(velho) {                                     // o mapa novo falhou no meio: o clássico assume no mesmo lugar, com a mesma rota
    if (!st.alive || st.map !== velho) return;
    if (velho.drive) velho.stopDrive(false);
    const m = st.map = novoMapa(true), c = velho.cam;
    m.cam = { x: c.x, y: c.y, z: Math.min(c.z, MAP_STYLES[m.style].max + 1), b: c.b, t: Math.min(c.t, 55) };
    m.alpha = 0.6; m.alphaT = 1; m.setRoutes(st.plan.routes, st.sel); m.revealT0 = m.T - 1.7;
    velho.destroy(); paintCard();
  }
  function dive() {
    const v = athenaSphere.view, R0 = v.RR || 600;
    const lat = center.lat, z0 = Math.log2(Math.max(1, R0 * 156.543 * Math.cos(lat * Math.PI / 180) / 6371));
    const m = st.map = novoMapa(false);
    const w = gpsW(center.lat, center.lon);
    m.cam = { x: w[0], y: w[1], z: Math.min(z0, 13), b: 0, t: 0 };
    m.alpha = 0; m.alphaT = 1; m.flash = m.T;
    m.setRoutes(st.plan.routes, st.sel); m.revealT0 = m.T - 1.7;    // a rota já veio desenhada do globo: continua inteira no mapa
    const orb = document.getElementById('orb-canvas'); orb.style.transition = 'opacity 1s'; orb.style.opacity = '0.0';
    setTimeout(() => { if (st.alive && st.map) athenaSphere.sleep(true); }, 1150);   // o globo some de vez: o PC só desenha o mapa
    st.phase = 'dive';
    setTimeout(() => { if (!st.alive) return; fit(2.6); st.phase = 'map'; paintCard(); }, 380);
    logLine('info', 'GPS: mergulhando até as ruas');
  }

  function close(silent, fromHolo) {
    if (!st.alive) return; st.alive = false; document.body.classList.remove('gps-on'); athenaSphere.sleep(false);
    const orb = document.getElementById('orb-canvas'); orb.style.transition = 'opacity .8s'; orb.style.opacity = '1';
    setTimeout(() => { orb.style.transition = ''; }, 900);
    if (st.map) { const m = st.map; m.stopDrive(false); m.fade(0); }
    banner.remove(); window.removeEventListener('keydown', onKey, true);
    if (!fromHolo) Holo.liveStop(silent);
    if (gpsNow === api) gpsNow = null;
  }
  $('.pop-close').onclick = (e) => { e.stopPropagation(); close(); };
  const onKey = (e) => {
    if (e.key !== 'Escape' || !st.alive || !st.map || !st.map.drive || e.target.closest('input, textarea')) return;
    st.map.stopDrive(true); e.preventDefault(); e.stopImmediatePropagation();
  };
  window.addEventListener('keydown', onKey, true);
  const api = { close, get st() { return st; }, get map() { return st.map; }, drive: () => startDrive(), select: selectRoute, mode: (m) => reroute(m), swap: () => reroute(st.mode, true), step: flyStep, fit };
  gpsNow = api;
  return api;
}


// Voos: duas visões. A Athena pergunta qual o Senhor quer (ou usa a preferida, se escolheu "lembrar").
const flightsView = () => { try { return localStorage.getItem('athena_flights_view') || 'ask'; } catch (_) { return 'ask'; } };
function setFlightsView(v) { try { localStorage.setItem('athena_flights_view', v); } catch (_) {} const sel = document.getElementById('flights-view'); if (sel) sel.value = v; }
function showFlights(payload, bubble) {
  const open = (v) => v === 'globe' ? showFlightsGlobe(payload) : showFlightsMap(payload);
  const pref = flightsView();
  if (bubble) {   // cartão de pergunta no chat: escolher agora e trocar de visão depois
    const snap = payload.snap || {}, where = snap.flight ? (snap.flight.callsign || snap.flight.id || 'o voo') : ((snap.center && snap.center.name) || 'perto daqui');
    const mark = (v) => card.querySelectorAll('.choice-btn').forEach(x => x.classList.toggle('picked', x.dataset.v === v));
    const pick = (v) => (remember) => {
      if (remember) { setFlightsView(v); logLine('info', 'voos: visão preferida salva (' + (v === 'globe' ? 'globo gigante' : 'mapa + globo') + ')'); const r = card.querySelector('.g-remember'); if (r) r.style.display = 'none'; }
      mark(v); card.classList.add('done');
      card.querySelector('.g-what b').firstChild.textContent = 'Trocar a visão';
      open(v);
    };
    const card = askCard({ ico: '✈️', tag: 'VOOS', sub: 'ao vivo · ' + where, icon: '🛫',
      title: pref === 'ask' ? 'Como o Senhor quer ver?' : 'Trocar a visão', cls: 'ask-switch ft-choice',
      options: [{ t: '🌍 Globo gigante', keep: true, fn: pick('globe') }, { t: '🗺️ Mapa + globo', keep: true, fn: pick('map') }],
      remember: pref === 'ask' ? { label: 'lembrar a minha escolha' } : null });
    card.querySelectorAll('.choice-btn').forEach((x, i) => x.dataset.v = i ? 'map' : 'globe');
    if (pref !== 'ask') { mark(pref); card.classList.add('done'); }
    bubble.appendChild(card);
  }
  if (pref !== 'ask') open(pref);
}
let flightsCard = null;
