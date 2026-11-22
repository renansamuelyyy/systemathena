// Athena · modos da Athena e a esfera animada

/* ---------- modos (só estética) ---------- */
const MODES = {
  bom:   { color: '#4fd8ff', label: 'Bom',   speed: 0.0028 },
  medio: { color: '#ffb347', label: 'Médio', speed: 0.004 },
  evil:  { color: '#ff0000', label: 'Evil',  speed: 0.0065 },
};
// no Athena System o modo Médio é verde (#00FF41), como no desenho: lá não tem amarelo
if (document.body && document.body.dataset.sistema === '1') MODES.medio.color = '#00ff41';
let sphereSpeed = MODES.bom.speed;
let currentMode = 'bom';
function setMode(key) {
  const m = MODES[key];
  if (!m) return;
  setAccent(m.color);
  sphereSpeed = m.speed;
  currentMode = key;
  localStorage.setItem('athena_mode', key);
  document.querySelectorAll('.mode-btn').forEach(b => b.classList.toggle('selected', b.dataset.mode === key));
  document.getElementById('mode-badge-t').textContent = 'Modo: ' + m.label;
  if (typeof logLine === 'function' && window.__athenaBooted) logLine('info', 'modo alterado para ' + m.label.toUpperCase());
  if (window.__athenaBooted) { try { Modelo.modo(key); } catch (_) {} }   // a lista do seletor muda com o modo
  try { Estudio.modo(key); } catch (_) {}                                  // os estilos de edição também
}

buildSwatches();
const savedAccent = localStorage.getItem('athena_accent');
const savedMode = localStorage.getItem('athena_mode');
if (savedMode && MODES[savedMode]) { setMode(savedMode); }
else { setAccent(savedAccent || '#4fd8ff'); document.querySelector('.mode-btn[data-mode="bom"]').classList.add('selected'); }

/* ---------- esfera de partículas (canvas) ----------
   Cada ponto tem uma posição "base" na esfera e uma posição atual. Cada forma
   (anéis, cubo, ondas...) diz para onde cada ponto deve ir; a posição atual
   vai deslizando até lá. Por isso a troca entre formas é sempre suave.
   Alcance máximo calculado: anéis ≈ 2,03 raios (195 px); a área de desenho
   tem 240 px de raio. Ver comentário de cada forma. */
let sphereBusy = false;
const athenaSphere = (function initSphere() {
  const canvas = document.getElementById('orb-canvas');
  document.body.appendChild(canvas);            // sai da coluna: nada pode cortar
  const ctx = canvas.getContext('2d');
  let BASE = 480;                                // área de desenho normal (raio útil 240 px); maior quando a esfera é maior
  let size = BASE;                               // (cresce no modo apresentação)
  const SPHERE = 260;
  let R = SPHERE * 0.37;                         // raio visual da esfera (~96 px)
  // Athena System: a esfera é maior, como no desenho (~280 px de diâmetro numa tela de 900 px de altura).
  // Em telas mais baixas ela cresce menos, para o nome, o status e o microfone caberem acima do dock.
  function escalaSistema() {
    if (document.body.dataset.sistema !== '1') return;
    const hh = window.innerHeight, esc = hh >= 1000 ? 1.62 : hh >= 860 ? 1.45 : hh >= 740 ? 1.3 : hh >= 660 ? 1.15 : 1;
    // A esfera ocupa mais do quadro dela (10% maior que antes) sem mexer no espaço da tela: nome, status, microfone e
    // cartões ficam onde estavam (os cartões se posicionam pelo quadro #orb-wrap, não pela esfera).
    const MAIOR = window.__orbMaior || 1.1;
    R = SPHERE * 0.37 * esc * MAIOR;
    BASE = Math.ceil(480 * (window.__orbBase || esc * MAIOR) / 8) * 8;   // as formas (anéis, pulso, vórtice) não podem bater na borda
    document.documentElement.style.setProperty('--orb-s', Math.round(SPHERE * esc) + 'px');
  }
  escalaSistema(); window.addEventListener('resize', escalaSistema);
  const FALA_R = 0.14;                           // quanto a esfera cresce no pico da voz (14% do raio, mais as ondas)
  const dpr = window.devicePixelRatio || 1;
  canvas.width = size * dpr; canvas.height = size * dpr;
  canvas.style.width = size + 'px'; canvas.style.height = size + 'px';
  ctx.scale(dpr, dpr);
  // sprite das estrelinhas: miolo branco, halo na cor da esfera, borda transparente (refeito só quando a cor muda)
  const SPR = document.createElement('canvas'); SPR.width = SPR.height = 64; let sprCor = '';
  function brilhoSprite(c) {
    const k = c.r + ',' + c.g + ',' + c.b; if (k === sprCor) return SPR;
    sprCor = k; const g = SPR.getContext('2d'), gr = g.createRadialGradient(32, 32, 0, 32, 32, 32);
    gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(0.12, 'rgba(255,255,255,.9)');
    gr.addColorStop(0.28, `rgba(${k},.55)`); gr.addColorStop(0.6, `rgba(${k},.14)`); gr.addColorStop(1, `rgba(${k},0)`);
    g.clearRect(0, 0, 64, 64); g.fillStyle = gr; g.fillRect(0, 0, 64, 64);
    return SPR;
  }
  const wrap = document.getElementById('orb-wrap');

  // Athena System · brilho em volta da esfera. Antes era um filtro drop-shadow(26px) na camada inteira, recalculado
  // a cada quadro pela placa de vídeo (a 144 Hz, numa placa fraca, isso deixava até a rolagem das listas travando).
  // Agora o brilho é a própria esfera reduzida a 1/4, borrada e pintada na cor do tema, numa camada logo atrás,
  // refeita a cada 2 quadros: mesma aparência, uma fração do custo.
  const brilho = (() => {
    if (document.body.dataset.sistema !== '1') return null;
    const g = document.createElement('canvas'); g.id = 'orb-glow'; g.setAttribute('aria-hidden', 'true');
    document.body.insertBefore(g, canvas);
    const gx = g.getContext('2d');
    let n = 0, lado = 0, cor = '', corT = 0, tr = '', clip = '', vis = '';
    return {
      el: g,
      desenha(ts) {
        const b = document.body.classList;
        const fora = b.contains('lite') || b.contains('presenting') || canvas.style.visibility === 'hidden' || window.__semBrilho;
        const v = fora ? 'hidden' : 'visible';
        if (v !== vis) { vis = v; g.style.visibility = v; }
        if (fora || ts - n < (Fluid.qualidade >= 2 ? 100 : 50)) return;   // um borrão: refazer 20x por segundo não se nota (PC ocupado: 10x)
        n = ts;
        const q = Math.max(132, Math.ceil(size / 4));   // 132+: o Chrome mantém a camada na placa de vídeo (menor que isso iria para o processador)
        if (q !== lado) { lado = q; g.width = q; g.height = q; g.style.width = size + 'px'; g.style.height = size + 'px'; }
        if (ts - corT > 250) { corT = ts; cor = getComputedStyle(document.documentElement).getPropertyValue('--accent-glow').trim() || 'rgba(79,216,255,.25)'; }
        gx.globalCompositeOperation = 'copy';
        gx.filter = `blur(${((b.contains('party') ? 15 : 13) * q / size).toFixed(2)}px)`;   // drop-shadow de 26 px (30 na festa) = desvio de 13 px, na escala reduzida
        gx.drawImage(canvas, 0, 0, q, q);
        gx.filter = 'none'; gx.globalCompositeOperation = 'source-in';
        gx.fillStyle = cor; gx.fillRect(0, 0, q, q);
        if (canvas.style.transform !== tr) { tr = canvas.style.transform; g.style.transform = tr; }
        if ((canvas.style.clipPath || '') !== clip) { clip = canvas.style.clipPath || ''; g.style.clipPath = clip; }
      },
      some() { vis = 'hidden'; g.style.visibility = 'hidden'; },
    };
  })();

  const NB = 14, CNT = new Uint16Array(NB);                   // "baldes" de brilho do desenho
  let SX = new Float32Array(0), SY = SX, HY = SX, RD = SX, EN = SX, PX = SX, PY = SX, FK = SX, BK = new Uint8Array(0), HC = BK, TR = SX, blurSkip = 3;
  const HUES = [];
  let pts = [];
  function build(N) {
    const old = pts;
    pts = [];
    const golden = Math.PI * (3 - Math.sqrt(5));
    for (let i = 0; i < N; i++) {
      const y = 1 - (i / (N - 1)) * 2;
      const r = Math.sqrt(Math.max(0, 1 - y * y));
      const th = golden * i;
      const x = Math.cos(th) * r, z = Math.sin(th) * r;
      pts.push({ i, ox: x, oy: y, oz: z, lat: Math.asin(Math.max(-1, Math.min(1, y))), lon: Math.atan2(z, x),
                 rnd: Math.random(), cx: x, cy: y, cz: z, vx: 0, vy: 0, vz: 0, k: 0, e: 0 });
    }
    pts.forEach(p => { p.k = Math.min(7, Math.floor(p.rnd * 8)); });
    // mudou a quantidade de pontos (ex.: a esfera vira o globo): os novos nascem de onde os antigos estavam,
    // então a nuvem "se desdobra" em vez de piscar
    if (old.length > 1 && old.length !== N) pts.forEach((p, i) => {
      const q = old[Math.min(old.length - 1, Math.floor(i * old.length / N))], j = (p.rnd - 0.5) * 0.04;
      p.cx = q.cx + j; p.cy = q.cy - j; p.cz = q.cz + j * 0.5; p.vx = q.vx || 0; p.vy = q.vy || 0; p.vz = q.vz || 0;
    });
    if (SX.length !== N) { SX = new Float32Array(N); SY = new Float32Array(N); HY = new Float32Array(N); RD = new Float32Array(N); EN = new Float32Array(N); PX = new Float32Array(N); PY = new Float32Array(N); FK = new Float32Array(N).fill(1);
      BK = new Uint8Array(N); HC = new Uint8Array(N); TR = new Float32Array(N * 4); }
    blurSkip = 3;
    // ângulo de cada ponto nos anéis: espalhados por igual ao longo da volta
    const ringA = pts.filter(p => p.i % 6 === 0), ringB = pts.filter(p => p.i % 6 === 3);
    ringA.forEach((p, k) => { p.ring = (k / ringA.length) * Math.PI * 2; });
    ringB.forEach((p, k) => { p.ring = (k / ringB.length) * Math.PI * 2 + 0.3; });
    buildEarth();
  }

  /* ---- globo terrestre: cada ponto vira terra (continentes) ou oceano ---- */
  let landMask = null;                         // 360×180, 1 = terra (carregado do mapa-múndi)
  const LW = 360, LH = 180;
  const geoXYZ = (lat, lon) => { const a = lat * Math.PI / 180, b = lon * Math.PI / 180;
    return [Math.cos(a) * Math.sin(b), -Math.sin(a), Math.cos(a) * Math.cos(b)]; };
  const isLand = (lat, lon) => {
    const x = Math.min(LW - 1, Math.max(0, Math.floor((lon + 180) / 360 * LW)));
    const y = Math.min(LH - 1, Math.max(0, Math.floor((90 - lat) / 180 * LH)));
    return landMask[y * LW + x] === 1;
  };
  function buildEarth() {
    if (!pts.length) return;
    const toLatLon = (p) => [Math.asin(Math.max(-1, Math.min(1, -p.oy))) * 180 / Math.PI, Math.atan2(p.ox, p.oz) * 180 / Math.PI];
    if (!landMask) {
      // sem mapa-múndi: globo de "arame" (paralelos e meridianos)
      pts.forEach((p, k) => {
        let [lat, lon] = toLatLon(p);
        if (k % 2) lat = Math.round(lat / 20) * 20; else lon = Math.round(lon / 30) * 30;
        p.earth = geoXYZ(lat, lon); p.eOcean = false;
      });
      return;
    }
    // células de terra, sorteadas para os pontos que caíram no mar
    const land = [];
    for (let y = 0; y < LH; y++) for (let x = 0; x < LW; x++)
      if (landMask[y * LW + x]) land.push([90 - (y + 0.5) * 180 / LH, (x + 0.5) * 360 / LW - 180]);
    // mais peso perto do equador (as células perto dos polos são menores na esfera)
    const weighted = land.filter(([lat]) => Math.random() < Math.cos(lat * Math.PI / 180) + 0.05);
    pts.forEach((p, k) => {
      const [lat, lon] = toLatLon(p);
      if (isLand(lat, lon)) { p.earth = [p.ox, p.oy, p.oz]; p.eOcean = false; return; }
      if (k % 10 < 7 && weighted.length) {
        const c = weighted[Math.floor(Math.random() * weighted.length)];
        p.earth = geoXYZ(c[0] + (Math.random() - .5) * 0.9, c[1] + (Math.random() - .5) * 0.9); p.eOcean = false;
      } else { p.earth = [p.ox * .985, p.oy * .985, p.oz * .985]; p.eOcean = true; }
    });
  }
  // carrega o contorno dos continentes (Natural Earth, via world-atlas) uma vez e guarda no navegador
  async function loadLand() {
    try {
      const saved = localStorage.getItem('athena_land_v1');
      if (saved) { const bin = atob(saved); landMask = new Uint8Array(LW * LH); for (let i = 0; i < LW * LH; i++) landMask[i] = (bin.charCodeAt(i >> 3) >> (i & 7)) & 1; buildEarth(); return; }
    } catch (_) {}
    try {
      const topo = await (await fetch('https://cdn.jsdelivr.net/npm/world-atlas@2/land-110m.json')).json();
      const tr = topo.transform;
      const arcs = topo.arcs.map(a => { let x = 0, y = 0; return a.map(([dx, dy]) => tr ? (x += dx, y += dy, [x * tr.scale[0] + tr.translate[0], y * tr.scale[1] + tr.translate[1]]) : [dx, dy]); });
      const ring = (ids) => { const out = []; ids.forEach((id, k) => { const a = id >= 0 ? arcs[id] : arcs[~id].slice().reverse(); out.push(...(k ? a.slice(1) : a)); }); return out; };
      const polys = [];
      const walk = (g) => {
        if (g.type === 'GeometryCollection') g.geometries.forEach(walk);
        else if (g.type === 'Polygon') polys.push(g.arcs.map(ring));
        else if (g.type === 'MultiPolygon') g.arcs.forEach(pg => polys.push(pg.map(ring)));
      };
      Object.values(topo.objects).forEach(walk);
      const cv = document.createElement('canvas'); cv.width = LW; cv.height = LH;
      const c2 = cv.getContext('2d'); c2.fillStyle = '#fff';
      polys.forEach(rings => {
        c2.beginPath();
        rings.forEach(r => r.forEach(([lon, lat], k) => { const X = (lon + 180) / 360 * LW, Y = (90 - lat) / 180 * LH; k ? c2.lineTo(X, Y) : c2.moveTo(X, Y); }));
        c2.fill('evenodd');
      });
      const px = c2.getImageData(0, 0, LW, LH).data;
      landMask = new Uint8Array(LW * LH);
      for (let i = 0; i < LW * LH; i++) landMask[i] = px[i * 4 + 3] > 100 ? 1 : 0;
      let bin = ''; for (let i = 0; i < LW * LH; i += 8) { let b = 0; for (let j = 0; j < 8; j++) b |= landMask[i + j] << j; bin += String.fromCharCode(b); }
      try { localStorage.setItem('athena_land_v1', btoa(bin)); } catch (_) {}
      buildEarth();
    } catch (e) { console.log('[Athena] mapa-múndi indisponível; globo de arame', e); }
  }

  /* ---- formas: recebem o ponto e o tempo, devolvem [x, y, z] (raio da esfera = 1) ---- */
  //      escrevem em "o" (o mesmo vetor para todos): nenhum objeto novo a cada quadro
  const set3 = (o, x, y, z) => { o[0] = x; o[1] = y; o[2] = z; return o; };
  const SH = {
    sphere: (p, t, o) => set3(o, p.ox, p.oy, p.oz),
    earth: (p, t, o) => { const e = p.earth; return e ? set3(o, e[0], e[1], e[2]) : set3(o, p.ox, p.oy, p.oz); },
    // anéis de Saturno: núcleo achatado que respira + dois anéis inclinados, cada um com três faixas e uma falha
    // entre elas; quem orbita mais perto gira mais rápido (como num planeta de verdade) e os anéis balançam de leve
    rings: (p, t, o) => {
      if (p.i % 3) { const b = 0.74 * (1 + 0.022 * Math.sin(t * 1.7 + p.oy * 5)); return set3(o, p.ox * b, p.oy * 0.68, p.oz * b); }
      const A = p.i % 6 === 0, lane = p.rnd < 0.45 ? 0 : p.rnd < 0.8 ? 1 : 2;
      const rad = (A ? 1.3 : 1.54) + lane * 0.082 + (lane === 2 ? 0.035 : 0) + ((p.rnd * 7.3) % 1) * 0.04;
      const a = p.ring + t * (A ? 0.95 : -0.72) * Math.pow(1.42 / rad, 1.5), tilt = (A ? 0.42 : -0.32) + 0.05 * Math.sin(t * 0.6 + (A ? 0 : 2));
      const x = Math.cos(a) * rad, zz = Math.sin(a) * rad;
      const bead = Math.sin(a * 2 - t * (A ? 2.6 : -2.1) + (A ? 0 : 1.3)); o[3] = (lane === 1 ? 0.22 : 0) + (bead > 0.9 ? (bead - 0.9) * 8 : 0);   // contas de luz correndo
      return set3(o, x, -zz * Math.sin(tilt) + (p.rnd - 0.5) * 0.035, zz * Math.cos(tilt));
    },
    // implosão/explosão: encolhe devagar, estoura de uma vez e assenta; a onda vai de um polo ao outro
    pulse: (p, t, o) => {
      const ph = (((t * 0.62 + p.oy * 0.11 + p.rnd * 0.03) % 1) + 1) % 1; let k;
      if (ph < 0.55) { const u = ph / 0.55; k = 1.12 - 0.62 * u * u * (3 - 2 * u); }
      else if (ph < 0.68) { const u = (ph - 0.55) / 0.13; k = 0.5 + 0.86 * (1 - (1 - u) * (1 - u)); o[3] = 1; }                // o estouro acende
      else { const u = (ph - 0.68) / 0.32; k = 1.36 - 0.24 * u * u * (3 - 2 * u); o[3] = Math.max(0, 1 - u * 2.2); }
      return set3(o, p.ox * k, p.oy * k, p.oz * k);
    },
    // ondas: duas ondulações que se cruzam e uma crista maior dando a volta na esfera
    waves: (p, t, o) => {
      const w1 = Math.sin(p.lat * 6 + t * 3.6) * Math.cos(p.lon * 3 - t * 1.4), w2 = Math.sin(p.lon * 2 + p.lat * 3 - t * 2.3);
      const d = ((((p.lon - t * 0.9) % 6.2832) + 9.4248) % 6.2832) - 3.1416, crest = Math.exp(-d * d * 1.6) * Math.cos(p.lat);
      const k = 1 + 0.15 * w1 + 0.06 * w2 + 0.17 * crest;
      o[3] = Math.min(1, crest * 1.15 + (w1 > 0.55 ? (w1 - 0.55) * 1.1 : 0));                      // as cristas brilham
      return set3(o, p.ox * k, p.oy * k, p.oz * k);
    },
    // cubo: respira entre arredondado e de quinas vivas
    cube: (p, t, o) => {
      const n = 8 + 5.5 * Math.sin(t * 1.15 - 0.6), ax = Math.abs(p.ox), ay = Math.abs(p.oy), az = Math.abs(p.oz);
      const k = 0.8 / Math.pow(Math.pow(ax, n) + Math.pow(ay, n) + Math.pow(az, n), 1 / n);
      // quinas e arestas acesas: onde duas das três coordenadas estão quase empatadas no máximo
      const mx = Math.max(ax, ay, az), md = ax + ay + az - mx - Math.min(ax, ay, az), q = md / mx;
      o[3] = q > 0.8 ? Math.min(1, (q - 0.8) * 6.5) * (0.45 + 0.55 * (n - 2.5) / 11) : 0;
      // o cubo também tomba devagar, para as faces e quinas aparecerem
      const x = p.ox * k, y = p.oy * k, z = p.oz * k, a1 = 0.42 * Math.sin(t * 0.7), a2 = 0.3 * Math.cos(t * 0.53);
      const c1 = Math.cos(a1), s1 = Math.sin(a1), y1 = y * c1 - z * s1, z1 = y * s1 + z * c1, c2 = Math.cos(a2), s3 = Math.sin(a2);
      return set3(o, x * c2 - y1 * s3, x * s3 + y1 * c2, z1);
    },
    // vórtice: um redemoinho em forma de ampulheta; cada altura gira numa velocidade e o funil ondula
    vortex: (p, t, o) => {
      const h = p.oy, a = t * (1.5 + 1.5 * (1 - Math.abs(h))) + h * 2.2 * Math.sin(t * 0.9), c = Math.cos(a), s2 = Math.sin(a);
      const r0 = Math.hypot(p.ox, p.oz) || 1e-6, ux = p.ox / r0, uz = p.oz / r0;
      const rr = (0.5 + 0.62 * h * h) * (1 + 0.07 * Math.sin(t * 2.4 + h * 5)) * (0.6 + 0.4 * p.rnd) * 1.15;   // preenche o funil, não só a casca
      const band = Math.sin(h * 7 - t * 3.2 + Math.atan2(uz, ux)); o[3] = Math.max(0, 0.85 - Math.abs(h) * 1.5) + (band > 0.86 ? (band - 0.86) * 5 : 0);   // a cintura brilha e um fio de luz sobe em espiral
      return set3(o, (ux * c - uz * s2) * rr, h * 1.05, (ux * s2 + uz * c) * rr);
    },
    // toro (rosquinha): os pontos correm em volta do tubo e ao longo do anel; o tubo respira e o anel balança
    torus: (p, t, o) => {
      const u = p.lon + t * 0.35, v = p.lat * 2 + t * 0.9 + Math.sin(u * 2 + t) * 0.25;
      const Rt = 0.94, rt = 0.34 + 0.05 * Math.sin(t * 1.5 + u * 3), q = Rt + rt * Math.cos(v);
      const y = rt * Math.sin(v), z = q * Math.sin(u), w = 0.28 * Math.sin(t * 0.7), cw = Math.cos(w), sw = Math.sin(w);
      const lap = Math.cos(u - t * 1.5); o[3] = lap > 0.8 ? (lap - 0.8) * 5 : 0;                   // um clarão dá a volta no anel
      return set3(o, q * Math.cos(u), y * cw - z * sw, y * sw + z * cw);
    },
    // explosão quando a resposta começa: uma casca de choque e faíscas que vão mais longe
    burst: (p, t, o) => { const sp = p.rnd > 0.86, k = sp ? 1.6 + (p.rnd - 0.86) * 1.2 : 1.36 + p.rnd * 0.2; o[3] = sp ? 1 : 0.35; return set3(o, p.ox * k, p.oy * k, p.oz * k); },
  };
  const THINK = ['rings', 'pulse', 'waves', 'cube', 'vortex', 'torus'];
  // estilo de cada modo: tempo em cada forma (s) e velocidade da transformação
  const STYLE = { bom: { hold: 2.8, rate: 3.2 }, medio: { hold: 2.2, rate: 4.2 }, evil: { hold: 1.5, rate: 6.5 } };

  let state = 'idle', shape = 'sphere', shapeT = 0, stateT = 0, rate = 4, lastShape = '';
  // molas (velocidade de cada ponto), onda da troca de forma, inércia da rotação e os vetores de desenho (reaproveitados a cada quadro)
  let shapeNow = 'sphere', prevShape = 'sphere', prevT = 0, lastT = 0, swT = 9, swSpan = 0, zeta = 1, rotVY = 0, rotVX = 0, presentS = 0;
  const C11 = new Float32Array(8), C12 = new Float32Array(8), C21 = new Float32Array(8), C22 = new Float32Array(8), OUT = [0, 0, 0, 0], swD = [0, 1, 0];
  let rotY = 0, rotX = 0.15, spin = 0, hoverW = 1, voiceIn = 0, voiceS = 0, clock = 0;
  // voz da Athena: a esfera expande no ritmo exato do som (falaFn devolve o nível do que está saindo no alto-falante agora)
  let falaFn = null, falaK = 0, falaW = 0, falaPh = 0, falaG = 1, falaGprev = 1;
  const FS = { v: 0, lo: 0, mi: 0, hi: 0, r: new Float32Array(6), nr: 0 };   // fala neste quadro: volume, graves, médios, agudos, sílabas
  // protocolo festa (dança no ritmo e muda de cor) e descanso de tela (esfera grande no centro)
  let party = false, partyW = 0, partyHue = 0, saver = false, zoom = 1;
  // Athena System: a festa usa o arco-íris sem o amarelo e sem o roxo (roxo lá é só do Tor). Espreme o círculo de cores
  // nas faixas permitidas, então a passagem continua contínua.
  const SEM_AMARELO = document.body && document.body.dataset.sistema === '1';
  const matiz = (h) => { if (!SEM_AMARELO) return h; const t = ((h % 360) + 360) % 360 * (264 / 360); return t < 32 ? t : t < 216 ? t + 46 : t + 96; };
  const BPM = 124, PARTY_SHAPES = ['rings', 'waves', 'torus', 'pulse', 'vortex', 'sphere', 'cube'];
  // globo: alvo da rotação, marcadores e deslocamento para o lado (abre espaço para o mapa)
  let earthW = 0, earthAim = null, earthMarks = [], shiftX = 0, shiftTarget = 0, landLoading = false;
  let normalN = 760;                         // pontos da esfera normal (o globo usa bem mais)
  // ISS ao vivo: órbita, a estação, dia e noite no globo
  let issO = null, issW = 0, sunV = null;
  // constelação: posições agora (A) e daqui a dt segundos (B), em vetores do globo
  let satsO = null, satsW = 0, nightW = 0;
  // terremotos: lista com vetor no globo, magnitude, profundidade e idade; bordas das placas
  let quakesO = null, quakesW = 0;
  // modo apresentação (Cérebro Athena): o globo cresce e vai para o centro; a camada holográfica desenha por cima
  let asleep = false;
  let presentO = null, presentW = 0, camZoom = 1, camZoomT = 1, overlayFn = null, dotK = 1;
  const viewO = { cx: 0, cy: 0, RR: R, rotY: 0, rotX: 0 };   // onde a esfera está desenhada (o holograma 3D nasce dela)
  function setCanvasSize(n) {
    if (n === size) return;
    size = n; canvas.width = size * dpr; canvas.height = size * dpr;
    canvas.style.width = size + 'px'; canvas.style.height = size + 'px';
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0); blurSkip = 3;
  }
  const earthN = () => (normalN < 500 ? 1100 : 2200);
  let mouseX = null, mouseY = null, hovering = false;
  wrap.addEventListener('mousemove', (e) => {
    const r = wrap.getBoundingClientRect();
    mouseX = e.clientX - r.left - r.width / 2; mouseY = e.clientY - r.top - r.height / 2; hovering = true;
  });
  wrap.addEventListener('mouseleave', () => { hovering = false; mouseX = null; mouseY = null; });

  function nextShape() {
    const pool = THINK.filter(s2 => s2 !== lastShape);
    lastShape = shape = pool[Math.floor(Math.random() * pool.length)];
    shapeT = 0;
  }
  const style = () => STYLE[typeof currentMode !== 'undefined' ? currentMode : 'bom'] || STYLE.bom;

  const OS_APPS = () => document.body.classList.contains('os-apps') && !saver;
  let last = 0;
  function frame(ts) {
    requestAnimationFrame(frame);
    if (asleep) { last = ts; return; }                       // escondida atrás de outra tela (ex.: o mapa do GPS): não gasta nada
    if (OS_APPS()) { last = ts; if (brilho) brilho.some(); return; }   // Athena System com apps na frente: a esfera grande está escondida, não desenha (o processador fica para o app)
    if (ts - last < (window.__athenaRolando ? Math.max(33, targetFrameMs()) : targetFrameMs()) - 2) return;   // rolando a conversa: a esfera cede a vez
    const t0f = performance.now();
    const dtMs = Math.min(100, ts - (last || ts)); last = ts;
    const dt = dtMs / 1000, k60 = dtMs / (1000 / 60);

    // ---- máquina de estados ----
    stateT += dt; shapeT += dt;
    if (state === 'thinking' && shapeT > style().hold) nextShape();
    if (state === 'burst' && stateT > 0.38) { state = 'settle'; shape = 'sphere'; rate = 5; stateT = 0; }
    if (state === 'settle' && stateT > 1.4) { state = party ? 'party' : 'idle'; if (pts.length !== normalN) build(normalN); }
    if (state === 'party' && shapeT > 8 * 60 / BPM) {          // troca de forma a cada 8 batidas
      const pool = PARTY_SHAPES.filter(x => x !== shape); shape = pool[Math.floor(Math.random() * pool.length)]; shapeT = 0; rate = 6;
    }
    const busy = state === 'thinking';
    spin *= Math.pow(0.94, k60);
    partyW += ((party ? 1 : 0) - partyW) * Math.min(1, dt * 3);
    presentW += ((presentO ? 1 : 0) - presentW) * Math.min(1, dt * 2.6);
    presentS += (presentW - presentS) * Math.min(1, dt * 7);   // a ida para o centro (e a volta) começa suave
    camZoom += (camZoomT - camZoom) * Math.min(1, dt * 1.8);
    const zt = saver ? (innerHeight < 820 ? 1.24 : 1.5) * (SPHERE * 0.37) / R : presentO ? presentO.zoom * camZoom : 1;   // descanso: mesmo tamanho de sempre
    zoom += (zt - zoom) * Math.min(1, dt * (presentO ? 2.2 : 3));
    dotK = 1 + Math.max(0, Math.min(1.6, zoom - 1)) * 0.32;
    if (!presentO && presentW < 0.01 && size !== BASE && Math.abs(zoom - 1) < 0.02) setCanvasSize(BASE);
    const beatPh = (clock * BPM / 60) % 1, kick = Math.pow(1 - beatPh, 5) * partyW;   // batida "bate" e some
    partyHue = (partyHue + dt * 70) % 360;
    const earthOn = state === 'earth';
    earthW += ((earthOn ? 1 : 0) - earthW) * Math.min(1, dt * 3);
    const sx0 = shiftX; shiftX += (shiftTarget - shiftX) * Math.min(1, dt * 3.5);
    if (Math.abs(shiftX - sx0) > 0.05 || (Math.abs(shiftX) < 0.5 && sx0 !== 0)) { if (Math.abs(shiftX) < 0.5) shiftX = 0; document.documentElement.style.setProperty('--orb-shift', shiftX.toFixed(1) + 'px'); }
    issW += ((issO && earthOn ? 1 : 0) - issW) * Math.min(1, dt * 2.5);
    satsW += ((satsO && earthOn ? 1 : 0) - satsW) * Math.min(1, dt * 2.5);
    nightW = Math.max(issW, satsW * 0.6);
    const live = issO || satsO;
    if (live) {   // o Sol anda 0,25° por minuto para oeste
      const nowS = issNow() / 1000;
      sunV = geoXYZ(live.sun.lat, ((live.sun.lon - (nowS - live.sunT) / 240) % 360 + 540) % 360 - 180);
    }
    quakesW += ((quakesO && earthOn ? 1 : 0) - quakesW) * Math.min(1, dt * 2.5);
    if (quakesO && quakesO.sel && earthOn)
      earthAim = { lat: -quakesO.sel.lat * 0.6 * Math.PI / 180, lon: quakesO.sel.lon * Math.PI / 180 };
    if (satsO && satsO.focus && satsO.home && earthOn)
      earthAim = { lat: -Math.min(60, satsO.home.lat + 38) * Math.PI / 180, lon: satsO.home.lon * Math.PI / 180 };   // a cidade fica embaixo, e o "cone" de satélites em cima dela aparece de lado
    if (issO) {
      const nowS = issNow() / 1000;
      issO.cur = trackAt(issO.track, nowS);
      if (issO.follow && issO.cur && earthOn) earthAim = { lat: -issO.cur.lat * 0.5 * Math.PI / 180, lon: issO.cur.lon * Math.PI / 180 };   // inclina só um pouco: o planeta continua reconhecível
    }
    // rotação com inércia: acelera e freia suave (sem tranco ao mirar um lugar nem ao soltar o globo)
    if (earthOn && earthAim) {             // gira até o lugar ficar de frente
      let d = (earthAim.lon - rotY) % (Math.PI * 2); if (d > Math.PI) d -= Math.PI * 2; if (d < -Math.PI) d += Math.PI * 2;
      const w = 4.2, e = Math.exp(-w * dt);            // mola crítica em forma fechada: estável com qualquer dt
      const B = rotVY - w * d; rotY += d + (-d + B * dt) * e; rotVY = (rotVY - w * B * dt) * e;
      const A2 = rotX - earthAim.lat, B2 = rotVX + w * A2; rotX = earthAim.lat + (A2 + B2 * dt) * e; rotVX = (rotVX - w * B2 * dt) * e;
    } else {
      const vT = sphereSpeed * (busy ? 2.2 : 1) * (1 + partyW * 1.5) * (earthOn ? 2.5 : 1) * (1 + 0.8 * falaW * (1 - earthW)) * 60;   // rad/s
      rotVY += (vT - rotVY) * Math.min(1, dt * 3.2);
      rotY += rotVY * dt + (spin + kick * 0.01) * k60;
      const tx = earthOn ? 0.35 : 0.15, w = 2.6, e = Math.exp(-w * dt), A2 = rotX - tx, B2 = rotVX + w * A2;
      rotX = tx + (A2 + B2 * dt) * e; rotVX = (rotVX - w * B2 * dt) * e;
    }
    hoverW += ((state === 'idle' ? 1 : 0) - hoverW) * Math.min(1, dt * 4);
    voiceS += (voiceIn - voiceS) * Math.min(1, dt * 14); clock += dt;
    // fala: enquanto ela fala, os valores são os do som que sai no alto-falante neste instante (já suaves, sem atraso);
    // ao calar, tudo assenta em ~0,1 s e as últimas ondas terminam de correr
    if (falaFn) {
      let f = null; try { f = falaFn(); } catch (_) {}
      if (f) { FS.v = f.v; FS.lo = f.lo; FS.mi = f.mi; FS.hi = f.hi; FS.nr = f.nr; for (let k = 0; k < 6; k++) FS.r[k] = f.r[k]; }
    } else {
      const dk = Math.exp(-dt / 0.09); FS.v *= dk; FS.lo *= dk; FS.mi *= dk; FS.hi *= dk;
      let m = 0; for (let k = 0; k < FS.nr; k++) { const age = FS.r[k * 2] + dt; if (age < 0.75) { FS.r[m * 2] = age; FS.r[m * 2 + 1] = FS.r[k * 2 + 1]; m++; } } FS.nr = m;
    }
    falaW += ((falaFn ? 1 : 0) - falaW) * Math.min(1, dt * 2.2);                 // "está falando" (suave): gira mais rápido
    const falaGate = (1 - earthW) * (1 - presentW);                                // no globo e nas apresentações, nada disso
    falaK = FS.v * falaGate;
    falaPh += dt * (1.6 + 7 * FS.mi * falaGate);                                   // as ondas correm mais rápido nas vogais

    // ---- cada ponto vai para a forma atual preso a uma mola: sai devagar, ganha velocidade e freia ao chegar.
    //      A troca de forma passa pela esfera como uma onda (vinda de um lado sorteado), não todos de uma vez.
    if (shape !== shapeNow) {
      prevShape = SH[shapeNow] ? shapeNow : 'sphere'; prevT = lastT; shapeNow = shape; swT = 0;
      const a = Math.random() * 6.2832, b = Math.acos(2 * Math.random() - 1);
      swD[0] = Math.sin(b) * Math.cos(a); swD[1] = Math.cos(b); swD[2] = Math.sin(b) * Math.sin(a);
      swSpan = shape === 'burst' ? 0 : shape === 'earth' ? 0.45 : Math.min(0.5, 1.5 / rate);
      zeta = shape === 'burst' || shape === 'earth' ? 1 : state === 'settle' ? 0.6 : 0.8;   // voltar à esfera tem um leve "elástico"
    }
    swT += dt; prevT += dt;
    {
      // depois que a transformação assenta, a mola aperta: as formas que se mexem (anéis, ondas) ficam nítidas
      const u = Math.max(0, Math.min(1, (swT - swSpan - 0.7) / 1.2)), tight = 1 + 2 * u * u * (3 - 2 * u);
      for (let k = 0; k < 8; k++) {                            // 8 "temperamentos" de ponto (uns mais rápidos, outros mais lentos)
        const w = rate * 1.9 * (0.72 + 0.56 * k / 7) * tight;
        if (zeta >= 0.999) { const e = Math.exp(-w * dt); C11[k] = e * (1 + w * dt); C12[k] = e * dt; C21[k] = -e * w * w * dt; C22[k] = e * (1 - w * dt); }
        else { const wd = w * Math.sqrt(1 - zeta * zeta), e = Math.exp(-zeta * w * dt), c = Math.cos(wd * dt), s = Math.sin(wd * dt) / wd;
          C11[k] = e * (c + zeta * w * s); C12[k] = e * s; C21[k] = -e * w * w * s; C22[k] = e * (c - zeta * w * s); }
      }
      const f = SH[shape], fp = SH[prevShape] || f, o = OUT, wave = swT < swSpan, dx = swD[0], dy = swD[1], dz = swD[2], eK = Math.min(1, dt * 9);
      for (let i = 0; i < pts.length; i++) {
        const p = pts[i]; o[3] = 0;
        if (wave && swT < swSpan * (p.ox * dx + p.oy * dy + p.oz * dz + 1) * 0.5) fp(p, prevT, o); else f(p, shapeT, o);
        p.e += (o[3] - p.e) * eK;                                  // "energia": onde a forma acende (cristas, quinas, faíscas)
        const k = p.k, a11 = C11[k], a12 = C12[k], a21 = C21[k], a22 = C22[k];
        let A = p.cx - o[0], v = p.vx; p.cx = o[0] + a11 * A + a12 * v; p.vx = a21 * A + a22 * v;
        A = p.cy - o[1]; v = p.vy; p.cy = o[1] + a11 * A + a12 * v; p.vy = a21 * A + a22 * v;
        A = p.cz - o[2]; v = p.vz; p.cz = o[2] + a11 * A + a12 * v; p.vz = a21 * A + a22 * v;
      }
    }
    lastT = shapeT;

    // ---- posiciona a camada em cima do espaço da esfera ----
    const wr = wrap.getBoundingClientRect();
    let cx = saver ? innerWidth / 2 : wr.left + wr.width / 2 + shiftX, cy = saver ? innerHeight * 0.36 : wr.top + wr.height / 2;
    if (presentW > 0.001 && presentO) { cx += (presentO.x - cx) * presentS; cy += (presentO.y - cy) * presentS; }
    else if (presentW > 0.001 && presentO === null && lastPresent) { cx += (lastPresent.x - cx) * presentS; cy += (lastPresent.y - cy) * presentS; }
    // no modo apresentação o desenho fica preso à coluna do meio (não invade o painel nem o chat)
    const pc = presentW > 0.001 && lastPresent && lastPresent.clip;
    const clipCss = pc ? `inset(${Math.max(0, pc.t - (cy - size / 2)).toFixed(0)}px ${Math.max(0, (cx + size / 2) - pc.r).toFixed(0)}px ${Math.max(0, (cy + size / 2) - pc.b).toFixed(0)}px ${Math.max(0, pc.l - (cx - size / 2)).toFixed(0)}px)` : '';
    if (canvas._clip !== clipCss) { canvas.style.clipPath = clipCss; canvas._clip = clipCss; }
    // o #orb-wrap encolhido (ex.: visualizador de arquivos aberto, a esfera no canto): o desenho encolhe junto
    const enc = saver || presentW > 0.001 ? 1 : Math.max(0.12, Math.min(1, wr.width / SPHERE || 1));
    canvas.style.transform = `translate3d(${(cx - size / 2).toFixed(1)}px, ${(cy - size / 2).toFixed(1)}px, 0)` + (enc < 0.995 ? ` scale(${enc.toFixed(3)})` : '');
    canvas.style.visibility = wr.width || saver ? 'visible' : 'hidden';
    falaGprev = falaG; falaG = 1 + FALA_R * (0.6 * falaK + 0.4 * FS.lo * falaGate);   // o corpo da voz (volume + graves) expande a esfera inteira
    const RR = R * zoom * (1 + kick * 0.13) * falaG;
    viewO.cx = cx; viewO.cy = cy; viewO.RR = RR; viewO.rotY = rotY; viewO.rotX = rotX;

    // ---- desenha: nada de criar objetos a cada quadro. Os pontos caem em "baldes" de brilho e cada balde é pintado
    //      de uma vez só, do mais apagado (fundo) para o mais forte (frente): mesma imagem, muito menos trabalho.
    ctx.clearRect(0, 0, size, size);
    const cosY = Math.cos(rotY), sinY = Math.sin(rotY), cosX = Math.cos(rotX), sinX = Math.sin(rotX);
    const n = pts.length, half = size / 2, colorful = partyW > 0.03;
    const life = 1 - earthW;                                   // respiração, cintilar e brilho: só fora do globo (o mapa fica limpo)
    const RRb = RR * (1 + 0.011 * Math.sin(clock * 0.85) * life);
    // fala: ondas na superfície (médios), anéis que saem da frente a cada sílaba e faíscas nos agudos
    const fOn = falaGate > 0.01 && (FS.v + FS.mi + FS.hi > 0.003 || FS.nr > 0), fMi = FS.mi * falaGate, fHi = FS.hi * falaGate, fNr = FS.nr;
    const fCa = Math.cos(clock * 0.37), fSa = Math.sin(clock * 0.37), falaRt = falaG / falaGprev;
    const QL = Fluid.qualidade;                               // PC ocupado: 1 = sem rastro de movimento; 2 = sem halo também
    const blurOk = blurSkip <= 0 && QL < 1, bk = Math.min(3.4, 0.022 / Math.max(0.004, dt)); if (blurSkip > 0) blurSkip--;
    let nTr = 0, front = 0, nHot = 0;
    for (let b = 0; b < NB; b++) CNT[b] = 0;
    for (let i = 0; i < n; i++) {
      const p = pts[i];
      let x = p.cx * cosY - p.cz * sinY, z = p.cx * sinY + p.cz * cosY;
      let y = p.cy * cosX - z * sinX; z = p.cy * sinX + z * cosX;
      let scale = 1;
      if (hovering && hoverW > 0.01) {
        const dx = x * RR - mouseX, dy = y * RR - mouseY;
        scale = 1 + Math.max(0, 1 - Math.sqrt(dx * dx + dy * dy) / 85) * 0.4 * hoverW;
      }
      if (voiceS > 0.005) scale *= 1 + voiceS * (0.1 + 0.14 * Math.sin(p.rnd * 40 + clock * 9));   // pulsa com a sua voz
      let fsc = 1, fe = 0, rip = 0;
      if (fOn) {
        const rr = Math.sqrt(x * x + y * y + z * z) || 1, zx = z / rr;
        // membrana: duas ondas cruzadas que correm pela superfície e giram devagar
        const w1 = Math.sin(5.2 * (x * fCa + y * fSa) + falaPh) * Math.sin(4.3 * (y * fCa - x * fSa) - falaPh * 0.73 + zx * 2.2);
        // sílabas: cada uma solta um anel de luz que nasce no centro (de frente para o Senhor) e corre até a borda,
        // empurrando os pontos para fora como uma onda de som
        if (fNr && zx > -0.15) {
          const rs = Math.sqrt(x * x + y * y) / rr;                   // 0 no centro do disco, 1 na borda
          for (let q = 0; q < fNr; q++) { const age = FS.r[q * 2], d = rs - age * 2.1, fade = 1 - age / 0.75; rip += FS.r[q * 2 + 1] * Math.exp(-d * d * 110) * fade * fade; }
          rip *= falaGate * Math.min(1, (zx + 0.15) * 3);
        }
        // agudos (s, x, ch): alguns pontos saltam e cintilam
        const sp = p.rnd > 0.86 ? fHi * (0.5 + 0.5 * Math.sin(clock * 29 + p.rnd * 977)) * (p.rnd - 0.86) * 7.1 : 0;
        fsc = 1 + fMi * 0.06 * w1 + sp * 0.3;
        fe = Math.min(1, Math.max(0, w1) * fMi * 0.45 + rip * 1.6 + sp * 1.3);
        scale *= fsc;
      }
      const sz = z * scale;
      // perspectiva suavizada fora da esfera, para formas grandes não "estourarem" a tela
      const zp = Math.abs(sz) <= 1 ? sz : Math.sign(sz) * (1 + (Math.abs(sz) - 1) * 0.35);
      const persp = 1.7 / (1.7 - zp * 0.55), k = scale * RRb * persp;
      const kp = rip > 0.001 ? k * (1 + rip * 0.1) : k;              // o anel da sílaba empurra os pontos para fora, no plano da tela
      const X = x * kp + half, Y = y * kp + half;
      if (X < -4 || Y < -4 || X > size + 4 || Y > size + 4) { BK[i] = 255; PX[i] = NaN; continue; }   // fora da área de desenho
      const depth = Math.max(0, Math.min(1, (zp + 1) / 2)), oc = p.eOcean && earthW > 0.02;
      let a = 0.12 + depth * 0.8;
      if (falaK > 0.002) a += (1 - a) * 0.18 * falaK;           // acende junto com a voz
      if (nightW > 0.01 && sunV) {           // lado da noite mais apagado
        const d = p.cx * sunV[0] + p.cy * sunV[1] + p.cz * sunV[2];
        a *= 1 - nightW * 0.6 * (1 - Math.max(0, Math.min(1, (d + 0.08) / 0.16)));
      }
      if (oc) a *= 1 - 0.72 * earthW;
      else if (life > 0.02) a *= 1 - 0.17 * life * (0.5 + 0.5 * Math.sin(clock * (1.1 + p.rnd * 1.7) + p.rnd * 50));   // cintilar discreto
      const en = fe > p.e ? fe : p.e; EN[i] = en;              // brilho: o da forma ou o da fala (o maior)
      if (en > 0.02) { a += (1 - a) * 0.36 * en; if (en > 0.4) nHot++; }
      SX[i] = X; SY[i] = Y; HY[i] = y; RD[i] = (oc ? 0.5 + depth * 0.6 : (0.55 + depth * 1.15) * dotK) * (1 + 0.5 * en) * (1 + 0.2 * falaK);
      const b = a <= 0 ? 0 : Math.min(NB - 1, (a * NB) | 0); BK[i] = b; CNT[b]++;
      if (b >= NB - 3) front++;
      // borrão de movimento: quem andou mais de ~1,5 px desde o último quadro deixa um risco do tamanho do caminho
      // que faria em 1/45 s. É o que dá a sensação de taxa alta mesmo num monitor de 60 Hz.
      if (blurOk) {
        const fr = falaRt * fsc * (1 + rip * 0.1) / FK[i];                    // o que a voz moveu não deixa risco (só o movimento da forma)
        const dxp = (PX[i] - half) * fr + half - X, dyp = (PY[i] - half) * fr + half - Y, d2 = dxp * dxp + dyp * dyp;
        if (d2 > 2 && d2 < 8100) { const d = Math.sqrt(d2), q = Math.min(26, d * bk) / d; TR[nTr++] = X; TR[nTr++] = Y; TR[nTr++] = X + dxp * q; TR[nTr++] = Y + dyp * q; }
      }
      PX[i] = X; PY[i] = Y; FK[i] = fsc * (1 + rip * 0.1);
    }
    const rgb = `rgb(${sphereRGB.r},${sphereRGB.g},${sphereRGB.b})`;
    ctx.fillStyle = rgb;
    if (nTr) {                                                 // os rastros vão por baixo dos pontos
      ctx.strokeStyle = colorful ? `hsl(${matiz(partyHue).toFixed(0)},100%,70%)` : rgb; ctx.lineCap = 'round'; ctx.lineWidth = 1.2 * dotK; ctx.globalAlpha = 0.24;
      ctx.beginPath(); for (let j = 0; j < nTr; j += 4) { ctx.moveTo(TR[j], TR[j + 1]); ctx.lineTo(TR[j + 2], TR[j + 3]); } ctx.stroke();
    }
    if (life > 0.25 && !presentO && !colorful && (front || nHot) && QL < 2) {   // halo suave nos pontos da frente e nos "acesos": dá volume e brilho
      ctx.globalCompositeOperation = 'lighter'; ctx.globalAlpha = 0.055 * life; ctx.beginPath();
      for (let i = 0; i < n; i++) { if (BK[i] !== 255 && (BK[i] >= NB - 3 || EN[i] > 0.4)) { const r = RD[i] * (3.1 + 1.6 * EN[i]); ctx.moveTo(SX[i] + r, SY[i]); ctx.arc(SX[i], SY[i], r, 0, 6.2832); } }
      ctx.fill(); ctx.globalCompositeOperation = 'source-over';
    }
    for (let b = 0; b < NB; b++) {
      if (!CNT[b]) continue;
      ctx.globalAlpha = Math.max(0.04, (b + 0.5) / NB);
      if (colorful) {                                          // festa: cada ponto com a sua cor (48 tons prontos, pintados em grupos)
        const lum = Math.round(70 - 12 * partyW);
        if (HUES.lum !== lum) { HUES.lum = lum; for (let h = 0; h < 48; h++) HUES[h] = `hsl(${matiz(h * 7.5).toFixed(1)},100%,${lum}%)`; }
        for (let i = 0; i < n; i++) if (BK[i] === b) HC[i] = (((partyHue + pts[i].rnd * 150 + HY[i] * 70 + 720) % 360) / 7.5) | 0;
        for (let h = 0; h < 48; h++) {
          let any = false;
          for (let i = 0; i < n; i++) { if (BK[i] !== b || HC[i] !== h) continue; if (!any) { any = true; ctx.fillStyle = HUES[h]; ctx.beginPath(); } const r = RD[i]; ctx.moveTo(SX[i] + r, SY[i]); ctx.arc(SX[i], SY[i], r, 0, 6.2832); }
          if (any) ctx.fill();
        }
        continue;
      }
      ctx.beginPath();
      for (let i = 0; i < n; i++) { if (BK[i] !== b) continue; const r = RD[i]; ctx.moveTo(SX[i] + r, SY[i]); ctx.arc(SX[i], SY[i], r, 0, 6.2832); }
      ctx.fill();
    }
    if (nHot && !colorful) {                                   // miolo branco nos pontos mais "acesos" (quinas do cubo, cristas, faíscas)
      ctx.fillStyle = '#ffffff'; ctx.globalAlpha = 0.62; ctx.beginPath();
      for (let i = 0; i < n; i++) { if (BK[i] === 255 || EN[i] <= 0.4) continue; const r = RD[i] * (0.3 + 0.32 * EN[i]); ctx.moveTo(SX[i] + r, SY[i]); ctx.arc(SX[i], SY[i], r, 0, 6.2832); }
      ctx.fill();
    }
    // estrelinhas: de vez em quando um pontinho da frente acende e brilha (com halo), e apaga devagar. Era o efeito que o
    // filtro de brilho antigo dava "de graça"; aqui é um sprite pronto por ponto aceso (poucos por quadro), quase sem custo.
    if (life > 0.3 && !colorful && !presentO) {
      const spr = brilhoSprite(sphereRGB), cs = spr.width, lf = life * (1 - 0.35 * falaK);
      let nS = 0;
      ctx.globalCompositeOperation = 'lighter';
      for (let i = 0; i < n && nS < 28; i++) {
        if (BK[i] === 255 || BK[i] < NB - 6) continue;                   // só os da frente
        const p = pts[i], sn = Math.sin(clock * (0.35 + p.rnd * 0.55) + p.rnd * 97.3);
        if (sn < 0.945) continue;                                         // cada ponto acende raramente, em momentos diferentes
        const k = (sn - 0.945) / 0.055, tw = k * k * (3 - 2 * k) * lf;    // sobe e desce suave
        const r = RD[i] * (5 + 4 * tw);
        ctx.globalAlpha = 0.85 * tw; ctx.drawImage(spr, SX[i] - r, SY[i] - r, r * 2, r * 2);
        nS++;
      }
      ctx.globalCompositeOperation = 'source-over';
    }
    ctx.globalAlpha = 1;
    if (earthW > 0.02) drawEarthOverlay(cosY, sinY, cosX, sinX, RR);
    if (issW > 0.02 && issO && issO.cur) drawIss(cosY, sinY, cosX, sinX, RR);
    if (satsW > 0.02 && satsO) drawSats(cosY, sinY, cosX, sinX, RR);
    if (quakesW > 0.02 && quakesO) drawQuakes(cosY, sinY, cosX, sinX, RR);
    if (overlayFn && earthW > 0.02) {
      const half = size / 2;
      // projeção para a camada holográfica: v = vetor do globo (raio 1), lift = altura (1 = chão)
      const P = (v, lift = 1) => {
        const x0 = v[0] * lift, y0 = v[1] * lift, z0 = v[2] * lift;
        const x = x0 * cosY - z0 * sinY; let z = x0 * sinY + z0 * cosY;
        const y = y0 * cosX - z * sinX; z = y0 * sinX + z * cosX;
        const zp = Math.abs(z) <= 1 ? z : Math.sign(z) * (1 + (Math.abs(z) - 1) * 0.35);
        const persp = 1.7 / (1.7 - zp * 0.55);
        return [x * RR * persp + half, y * RR * persp + half, z, z < 0 && x * x + y * y < 1];
      };
      try { overlayFn(ctx, P, { RR, size, clock, W: earthW * presentW, dt, rotY, rotX }); } catch (e) { console.error('[holo]', e); }
      ctx.globalAlpha = 1; ctx.setLineDash([]); ctx.shadowBlur = 0; ctx.globalCompositeOperation = 'source-over';
    }
    if (brilho) brilho.desenha(ts);
    Fluid.note(performance.now() - t0f, ts);
  }
  let lastPresent = null;
  // projeta um ponto (lat, lon) do globo na tela, com a mesma rotação dos pontos
  function projGeo(lat, lon, cosY, sinY, cosX, sinX, RR, lift = 1) {
    const [gx, gy, gz] = geoXYZ(lat, lon).map(v => v * lift);
    const x = gx * cosY - gz * sinY; let z = gx * sinY + gz * cosY;
    const y = gy * cosX - z * sinX; z = gy * sinX + z * cosX;
    const zp = Math.abs(z) <= 1 ? z : Math.sign(z) * (1 + (Math.abs(z) - 1) * 0.35);
    const persp = 1.7 / (1.7 - zp * 0.55);
    return { x: x * RR * persp + size / 2, y: y * RR * persp + size / 2, z };
  }
  function drawEarthOverlay(cosY, sinY, cosX, sinX, RR) {
    const col = `rgb(${sphereRGB.r},${sphereRGB.g},${sphereRGB.b})`;
    // atmosfera
    ctx.globalAlpha = 0.35 * earthW; ctx.strokeStyle = col; ctx.lineWidth = 1;
    ctx.beginPath(); ctx.arc(size / 2, size / 2, RR * 1.05, 0, Math.PI * 2); ctx.stroke();
    ctx.globalAlpha = 0.12 * earthW; ctx.lineWidth = 6;
    ctx.beginPath(); ctx.arc(size / 2, size / 2, RR * 1.1, 0, Math.PI * 2); ctx.stroke();
    // arco entre dois lugares (grande círculo, levantado do chão)
    if (earthMarks.length === 2) {
      const [a, b] = earthMarks.map(m => geoXYZ(m.lat, m.lon));
      const dot = Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])), om = Math.acos(dot);
      ctx.strokeStyle = '#fff'; ctx.lineWidth = 1.6; ctx.setLineDash([4, 4]); ctx.lineDashOffset = -clock * 30;
      ctx.beginPath(); let started = false;
      for (let i = 0; i <= 48; i++) {
        const t = i / 48, k1 = om ? Math.sin((1 - t) * om) / Math.sin(om) : 1 - t, k2 = om ? Math.sin(t * om) / Math.sin(om) : t;
        const v = [a[0] * k1 + b[0] * k2, a[1] * k1 + b[1] * k2, a[2] * k1 + b[2] * k2];
        const lat = Math.asin(Math.max(-1, Math.min(1, -v[1]))) * 180 / Math.PI, lon = Math.atan2(v[0], v[2]) * 180 / Math.PI;
        const q = projGeo(lat, lon, cosY, sinY, cosX, sinX, RR, 1 + 0.22 * Math.sin(Math.PI * t) * Math.min(1, om));
        if (q.z < -0.15) { started = false; continue; }
        ctx.globalAlpha = earthW * 0.9;
        started ? ctx.lineTo(q.x, q.y) : (ctx.moveTo(q.x, q.y), started = true);
      }
      ctx.stroke(); ctx.setLineDash([]);
    }
    // marcadores pulsando
    earthMarks.forEach((m, i) => {
      const q = projGeo(m.lat, m.lon, cosY, sinY, cosX, sinX, RR, 1.01);
      if (q.z < -0.05) return;
      const vis = Math.min(1, (q.z + 0.05) * 3) * earthW, ph = (clock * 1.1 + i * 0.5) % 1;
      ctx.globalAlpha = vis * (1 - ph); ctx.strokeStyle = '#fff'; ctx.lineWidth = 1.5;
      ctx.beginPath(); ctx.arc(q.x, q.y, 3 + ph * 16, 0, Math.PI * 2); ctx.stroke();
      ctx.globalAlpha = vis; ctx.fillStyle = '#fff';
      ctx.beginPath(); ctx.arc(q.x, q.y, 3, 0, Math.PI * 2); ctx.fill();
      ctx.strokeStyle = col; ctx.lineWidth = 1;
      ctx.beginPath(); ctx.moveTo(q.x - 11, q.y); ctx.lineTo(q.x - 5, q.y); ctx.moveTo(q.x + 5, q.y); ctx.lineTo(q.x + 11, q.y);
      ctx.moveTo(q.x, q.y - 11); ctx.lineTo(q.x, q.y - 5); ctx.moveTo(q.x, q.y + 5); ctx.lineTo(q.x, q.y + 11); ctx.stroke();
    });
    ctx.globalAlpha = 1;
  }
  // projeção com oclusão: some quando passa atrás do planeta
  function projV(v, cosY, sinY, cosX, sinX, RR) {
    const x = v[0] * cosY - v[2] * sinY; let z = v[0] * sinY + v[2] * cosY;
    const y = v[1] * cosX - z * sinX; z = v[1] * sinX + z * cosX;
    const zp = Math.abs(z) <= 1 ? z : Math.sign(z) * (1 + (Math.abs(z) - 1) * 0.35);
    const persp = 1.7 / (1.7 - zp * 0.55);
    return { x: x * RR * persp + size / 2, y: y * RR * persp + size / 2, z, hid: z < 0 && x * x + y * y < 1 };
  }
  const scaleV = (v, k) => [v[0] * k, v[1] * k, v[2] * k];
  function drawIss(cosY, sinY, cosX, sinX, RR) {
    const col = `rgb(${sphereRGB.r},${sphereRGB.g},${sphereRGB.b})`, W = issW * earthW;
    const LIFT = 1.085;                     // altitude exagerada para dar para ver a órbita
    const nowS = issNow() / 1000, cur = issO.cur;
    // linha dia/noite (terminador)
    if (sunV) {
      const a = Math.abs(sunV[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
      let e1 = [sunV[1] * a[2] - sunV[2] * a[1], sunV[2] * a[0] - sunV[0] * a[2], sunV[0] * a[1] - sunV[1] * a[0]];
      const n1 = Math.hypot(...e1); e1 = e1.map(v => v / n1);
      const e2 = [sunV[1] * e1[2] - sunV[2] * e1[1], sunV[2] * e1[0] - sunV[0] * e1[2], sunV[0] * e1[1] - sunV[1] * e1[0]];
      ctx.strokeStyle = '#ffcf6b'; ctx.lineWidth = 1; ctx.setLineDash([2, 5]); ctx.globalAlpha = 0.45 * W;
      ctx.beginPath(); let on = false;
      for (let i = 0; i <= 96; i++) {
        const t = i / 96 * Math.PI * 2, v = [0, 1, 2].map(k => e1[k] * Math.cos(t) + e2[k] * Math.sin(t));
        const q = projV(v, cosY, sinY, cosX, sinX, RR);
        if (q.z < 0) { on = false; continue; }
        on ? ctx.lineTo(q.x, q.y) : (ctx.moveTo(q.x, q.y), on = true);
      }
      ctx.stroke(); ctx.setLineDash([]);
    }
    // órbita: passado (linha cheia, fraca) e futuro (tracejado, some aos poucos)
    const seg = (t0, t1, dash, alpha) => {
      ctx.setLineDash(dash); ctx.beginPath(); let on = false;
      for (let t = t0; t <= t1; t += 30) {
        const g = trackAt(issO.track, t); if (!g) continue;
        const q = projV(scaleV(geoXYZ(g.lat, g.lon), LIFT), cosY, sinY, cosX, sinX, RR);
        if (q.hid) { if (on) ctx.stroke(); ctx.beginPath(); on = false; continue; }
        ctx.globalAlpha = alpha(t) * W;
        on ? ctx.lineTo(q.x, q.y) : (ctx.moveTo(q.x, q.y), on = true);
      }
      if (on) ctx.stroke(); ctx.setLineDash([]);
    };
    ctx.lineWidth = 1.4; ctx.strokeStyle = col;
    seg(nowS - 45 * 60, nowS, [], (t) => 0.55);
    ctx.strokeStyle = '#fff'; ctx.lineDashOffset = -clock * 18;
    seg(nowS, nowS + 92 * 60, [5, 5], (t) => 0.85);
    ctx.lineDashOffset = 0;
    // pegada: área da Terra que enxerga a estação (~2.200 km de raio)
    const nV = geoXYZ(cur.lat, cur.lon), beta = Math.acos(6371 / (6371 + (issO.alt || 420)));
    const ax = Math.abs(nV[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    let f1 = [nV[1] * ax[2] - nV[2] * ax[1], nV[2] * ax[0] - nV[0] * ax[2], nV[0] * ax[1] - nV[1] * ax[0]];
    const fn = Math.hypot(...f1); f1 = f1.map(v => v / fn);
    const f2 = [nV[1] * f1[2] - nV[2] * f1[1], nV[2] * f1[0] - nV[0] * f1[2], nV[0] * f1[1] - nV[1] * f1[0]];
    ctx.beginPath(); let on = false;
    for (let i = 0; i <= 64; i++) {
      const t = i / 64 * Math.PI * 2;
      const v = [0, 1, 2].map(k => nV[k] * Math.cos(beta) + Math.sin(beta) * (f1[k] * Math.cos(t) + f2[k] * Math.sin(t)));
      const q = projV(v, cosY, sinY, cosX, sinX, RR);
      if (q.z < 0) { on = false; continue; }
      on ? ctx.lineTo(q.x, q.y) : (ctx.moveTo(q.x, q.y), on = true);
    }
    ctx.globalAlpha = 0.5 * W; ctx.strokeStyle = col; ctx.lineWidth = 1; ctx.setLineDash([3, 3]); ctx.stroke(); ctx.setLineDash([]);
    // estação + linha até o chão
    const qs = projV(scaleV(nV, LIFT), cosY, sinY, cosX, sinX, RR), qg = projV(nV, cosY, sinY, cosX, sinX, RR);
    if (qs.hid) { ctx.globalAlpha = 1; return; }
    if (qg.z > 0) {
      ctx.globalAlpha = 0.7 * W; ctx.strokeStyle = col; ctx.setLineDash([2, 3]);
      ctx.beginPath(); ctx.moveTo(qg.x, qg.y); ctx.lineTo(qs.x, qs.y); ctx.stroke(); ctx.setLineDash([]);
      ctx.fillStyle = col; ctx.beginPath(); ctx.arc(qg.x, qg.y, 2, 0, Math.PI * 2); ctx.fill();
    }
    const ahead = trackAt(issO.track, nowS + 60);
    const qa = ahead ? projV(scaleV(geoXYZ(ahead.lat, ahead.lon), LIFT), cosY, sinY, cosX, sinX, RR) : qs;
    const ang = Math.atan2(qa.y - qs.y, qa.x - qs.x);
    const lit = issO.sunlit !== false, ph = (clock * 0.9) % 1;
    ctx.globalAlpha = W * (1 - ph); ctx.strokeStyle = '#fff'; ctx.lineWidth = 1.2;
    ctx.beginPath(); ctx.arc(qs.x, qs.y, 6 + ph * 22, 0, Math.PI * 2); ctx.stroke();
    ctx.save(); ctx.translate(qs.x, qs.y); ctx.rotate(ang); ctx.scale(1.35, 1.35);
    ctx.globalAlpha = W; ctx.shadowColor = col; ctx.shadowBlur = 14;
    // treliça atravessada, 4 painéis solares e os módulos no sentido do voo
    ctx.fillStyle = lit ? '#fff' : '#9fb6c4'; ctx.strokeStyle = ctx.fillStyle; ctx.lineWidth = 1.4;
    ctx.beginPath(); ctx.moveTo(0, -11); ctx.lineTo(0, 11); ctx.stroke();
    ctx.fillRect(-5, -1.6, 10, 3.2);
    ctx.fillStyle = lit ? col : '#456';
    [[-11, -1], [5, -1]].forEach(([y0]) => { ctx.fillRect(-6, y0, 4.5, 6); ctx.fillRect(1.5, y0, 4.5, 6); });
    ctx.restore();
    // etiqueta
    ctx.globalAlpha = W; ctx.font = "10px 'Share Tech Mono', monospace";
    const lbl = 'ISS · ' + Math.round(issO.alt || 420) + ' KM', tw = ctx.measureText(lbl).width;
    const lx = qs.x + 16, ly = qs.y - 22;
    ctx.fillStyle = 'rgba(0,0,0,.65)'; ctx.fillRect(lx - 4, ly - 10, tw + 8, 15);
    ctx.strokeStyle = col; ctx.lineWidth = 1; ctx.strokeRect(lx - 4, ly - 10, tw + 8, 15);
    ctx.fillStyle = '#fff'; ctx.fillText(lbl, lx, ly + 1);
    ctx.globalAlpha = 1;
  }
  // círculo no chão em volta de um ponto (raio em graus)
  function groundRing(lat, lon, deg, cosY, sinY, cosX, sinX, RR) {
    const nV = geoXYZ(lat, lon), beta = deg * Math.PI / 180;
    const ax = Math.abs(nV[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    let f1 = [nV[1] * ax[2] - nV[2] * ax[1], nV[2] * ax[0] - nV[0] * ax[2], nV[0] * ax[1] - nV[1] * ax[0]];
    const fn = Math.hypot(...f1); f1 = f1.map(v => v / fn);
    const f2 = [nV[1] * f1[2] - nV[2] * f1[1], nV[2] * f1[0] - nV[0] * f1[2], nV[0] * f1[1] - nV[1] * f1[0]];
    ctx.beginPath(); let on = false;
    for (let i = 0; i <= 64; i++) {
      const t = i / 64 * Math.PI * 2;
      const v = [0, 1, 2].map(k => nV[k] * Math.cos(beta) + Math.sin(beta) * (f1[k] * Math.cos(t) + f2[k] * Math.sin(t)));
      const q = projV(v, cosY, sinY, cosX, sinX, RR);
      if (q.z < 0) { on = false; continue; }
      on ? ctx.lineTo(q.x, q.y) : (ctx.moveTo(q.x, q.y), on = true);
    }
    ctx.stroke();
  }
  function drawSats(cosY, sinY, cosX, sinX, RR) {
    const o = satsO, W = satsW * earthW, col = `rgb(${sphereRGB.r},${sphereRGB.g},${sphereRGB.b})`;
    const f = Math.max(-0.5, Math.min(3, (issNow() / 1000 - o.t0) / o.dt));
    const LIFT = 1.13, A = o.A, B = o.B, n = o.n, half = size / 2;   // altitude exagerada: a "casca" de satélites aparece em volta do planeta
    // posição de cada satélite agora (interpola entre as duas amostras) e projeção na tela
    const lit = new Path2D(), litBack = new Path2D(), dark = new Path2D();
    for (let i = 0; i < n; i++) {
      const k = i * 3;
      let x = A[k] + (B[k] - A[k]) * f, y = A[k + 1] + (B[k + 1] - A[k + 1]) * f, z = A[k + 2] + (B[k + 2] - A[k + 2]) * f;
      const m = LIFT / Math.hypot(x, y, z); x *= m; y *= m; z *= m;
      let sl = o.lit[i];
      if (sunV) {   // sombra da Terra: cilindro atrás do planeta
        const pr = x * sunV[0] + y * sunV[1] + z * sunV[2];
        sl = pr > 0 || (x * x + y * y + z * z - pr * pr) > 1 ? 1 : 0;
      }
      const rx = x * cosY - z * sinY; let rz = x * sinY + z * cosY;
      const ry = y * cosX - rz * sinX; rz = y * sinX + rz * cosX;
      if (rz < 0 && rx * rx + ry * ry < 1) continue;            // atrás do planeta
      const zp = Math.abs(rz) <= 1 ? rz : Math.sign(rz) * (1 + (Math.abs(rz) - 1) * 0.35), persp = 1.7 / (1.7 - zp * 0.55);
      const px = rx * RR * persp + half, py = ry * RR * persp + half, sz = rz > 0 ? 1.6 : 1.1;
      (sl ? (rz > 0 ? lit : litBack) : dark).rect(px - sz / 2, py - sz / 2, sz, sz);
    }
    // na sombra da Terra ficam apagados; os de trás, mais fracos
    ctx.globalAlpha = 0.16 * W; ctx.fillStyle = col; ctx.fill(dark);
    ctx.globalAlpha = 0.45 * W; ctx.fillStyle = '#cfefff'; ctx.fill(litBack);
    ctx.globalAlpha = 0.95 * W; ctx.fillStyle = '#f2fdff'; ctx.shadowColor = col; ctx.shadowBlur = liteOn ? 0 : 4; ctx.fill(lit); ctx.shadowBlur = 0;
    // céu da sua cidade: horizonte e a região "bem no alto" (acima de 25°)
    if (o.home) {
      const hq = projV(geoXYZ(o.home.lat, o.home.lon), cosY, sinY, cosX, sinX, RR);
      ctx.strokeStyle = col; ctx.lineWidth = 1;
      ctx.globalAlpha = 0.35 * W; ctx.setLineDash([2, 4]); groundRing(o.home.lat, o.home.lon, 22.6, cosY, sinY, cosX, sinX, RR);
      ctx.globalAlpha = 0.7 * W; ctx.setLineDash([4, 3]); ctx.lineDashOffset = -clock * 10; groundRing(o.home.lat, o.home.lon, 8.4, cosY, sinY, cosX, sinX, RR);
      ctx.setLineDash([]); ctx.lineDashOffset = 0;
      // linhas de visada até os satélites bem no alto
      if (hq.z > 0) {
        ctx.lineWidth = 0.8;
        o.hi.forEach((h, j) => {
          const v = [0, 1, 2].map(k => h.a[k] + (h.b[k] - h.a[k]) * f), m = LIFT / Math.hypot(...v);
          const q = projV(v.map(c => c * m), cosY, sinY, cosX, sinX, RR);
          if (q.hid) return;
          ctx.globalAlpha = (h.notable ? 0.8 : 0.32) * W; ctx.strokeStyle = h.notable ? '#ffcf6b' : col;
          if (!liteOn || h.notable) { ctx.beginPath(); ctx.moveTo(hq.x, hq.y); ctx.lineTo(q.x, q.y); ctx.stroke(); }
          ctx.globalAlpha = W; ctx.fillStyle = h.notable ? '#ffcf6b' : '#fff';
          ctx.beginPath(); ctx.arc(q.x, q.y, h.notable ? 3 : 2.2, 0, Math.PI * 2); ctx.fill();
          if (h.notable) { ctx.font = "10px 'Share Tech Mono', monospace"; ctx.fillText(shortSat(h.name), q.x + 6, q.y - 5); }
        });
        const ph = (clock * 0.7) % 1;
        ctx.globalAlpha = W * (1 - ph); ctx.strokeStyle = '#fff'; ctx.lineWidth = 1.2;
        ctx.beginPath(); ctx.arc(hq.x, hq.y, 3 + ph * 14, 0, Math.PI * 2); ctx.stroke();
        ctx.globalAlpha = W; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(hq.x, hq.y, 2.6, 0, Math.PI * 2); ctx.fill();
      }
    }
    ctx.globalAlpha = 1;
  }
  const QCOL = (d) => d < 70 ? '#ff4d3d' : d < 300 ? '#ffae42' : '#c38bff';   // raso, intermediário, profundo
  function drawQuakes(cosY, sinY, cosX, sinX, RR) {
    const o = quakesO, W = quakesW * earthW, half = size / 2;
    const P = (v, lift) => {   // projeção rápida, sem alocar
      const x0 = v[0] * lift, y0 = v[1] * lift, z0 = v[2] * lift;
      const x = x0 * cosY - z0 * sinY; let z = x0 * sinY + z0 * cosY;
      const y = y0 * cosX - z * sinX; z = y0 * sinX + z * cosX;
      const persp = 1.7 / (1.7 - z * 0.55);
      return [x * RR * persp + half, y * RR * persp + half, z];
    };
    // bordas das placas tectônicas
    if (o.plates) {
      ctx.strokeStyle = '#ff8a3d'; ctx.lineWidth = 1; ctx.globalAlpha = 0.38 * W; ctx.setLineDash([]);
      ctx.beginPath();
      for (const line of o.plates) {
        let on = false;
        for (let i = 0; i < line.length; i++) {
          const q = P(line[i], 1.002);
          if (q[2] < 0.02) { on = false; continue; }
          on ? ctx.lineTo(q[0], q[1]) : (ctx.moveTo(q[0], q[1]), on = true);
        }
      }
      ctx.stroke();
    }
    // terremotos: ponto + ondas (os maiores e os recentes pulsam)
    const t = clock;
    for (let i = 0; i < o.list.length; i++) {
      const e = o.list[i], q = P(e.v, 1.006);
      if (q[2] < 0.03) continue;
      const edge = Math.min(1, q[2] * 4), fresh = e.age < 6 ? 1 : e.age < 24 ? 0.8 : e.age < 72 ? 0.6 : 0.45;
      const col = QCOL(e.depth), r0 = 0.9 + Math.max(0, e.mag - 2.5) * 0.85;
      ctx.fillStyle = col; ctx.globalAlpha = W * edge * Math.min(1, fresh + 0.2);
      ctx.beginPath(); ctx.arc(q[0], q[1], r0, 0, Math.PI * 2); ctx.fill();
      if (e.mag >= (liteOn ? 5.5 : 4.5) || e.age < 3) {
        const waves = e.mag >= 6 ? 3 : e.mag >= 5 ? 2 : 1, spd = 0.45 + (e.age < 6 ? 0.25 : 0);
        ctx.strokeStyle = col; ctx.lineWidth = e.mag >= 6 ? 1.4 : 1;
        for (let k = 0; k < waves; k++) {
          const ph = (t * spd + e.seed + k / waves) % 1;
          ctx.globalAlpha = W * edge * fresh * (1 - ph) * 0.9;
          ctx.beginPath(); ctx.arc(q[0], q[1], r0 + ph * Math.max(4, 5 + (e.mag - 4) * 5), 0, Math.PI * 2); ctx.stroke();
        }
      }
    }
    // selecionado: mira e etiqueta
    if (o.sel) {
      const q = P(o.sel.v, 1.006);
      if (q[2] > 0) {
        const col = QCOL(o.sel.depth), rr = 9 + Math.sin(t * 4) * 1.5;
        ctx.globalAlpha = W; ctx.strokeStyle = '#fff'; ctx.lineWidth = 1.2;
        ctx.beginPath(); ctx.arc(q[0], q[1], rr, 0, Math.PI * 2); ctx.stroke();
        ctx.beginPath();
        [[1, 0], [-1, 0], [0, 1], [0, -1]].forEach(([a, b]) => { ctx.moveTo(q[0] + a * (rr + 3), q[1] + b * (rr + 3)); ctx.lineTo(q[0] + a * (rr + 9), q[1] + b * (rr + 9)); });
        ctx.stroke();
        ctx.font = "11px 'Share Tech Mono', monospace";
        const lbl = 'M' + o.sel.mag.toFixed(1).replace('.', ',') + (o.sel.tsunami ? ' · TSUNAMI' : ''), tw = ctx.measureText(lbl).width;
        const lx = q[0] + 16, ly = q[1] - 20;
        ctx.fillStyle = 'rgba(0,0,0,.7)'; ctx.fillRect(lx - 4, ly - 11, tw + 8, 16);
        ctx.strokeStyle = col; ctx.strokeRect(lx - 4, ly - 11, tw + 8, 16);
        ctx.fillStyle = '#fff'; ctx.fillText(lbl, lx, ly + 1);
      }
    }
    ctx.globalAlpha = 1;
  }
  build(760);
  requestAnimationFrame(frame);

  return {
    setDensity(n) { normalN = n; if (n !== pts.length && state !== 'earth') build(n); },
    // começa a pensar: alterna entre as formas até a resposta chegar
    think() { if (presentO) return; earthAim = null; earthMarks = []; shiftTarget = 0; state = 'thinking'; stateT = 0; rate = style().rate; nextShape(); },
    // a resposta começou: explode e volta a ser esfera
    burst() { if (state === 'earth') return; state = 'burst'; shape = 'burst'; rate = 9; stateT = 0; spin = 0.05; },
    idle() { if (state === 'earth') return; if (state === 'thinking') { state = 'settle'; shape = 'sphere'; rate = 4; stateT = 0; } },
    listen(level) { voiceIn = Math.max(0, Math.min(1, level)); },
    // a Athena fala: fala(fn) liga (fn() = nível 0..1 do som que sai agora); fala(null) desliga suave
    fala(fn) { falaFn = typeof fn === 'function' ? fn : null; },
    party(on) { party = !!on; if (on) { state = 'party'; shape = 'rings'; shapeT = 0; rate = 6; spin = 0.06; } else if (state === 'party') { state = 'settle'; shape = 'sphere'; rate = 4; stateT = 0; } },
    saver(on) { saver = !!on; },
    // globo: earth(true) começa a girar como planeta; locate([...]) mira os lugares; earth(false) volta à esfera
    earth(on) {
      if (on) {
        if (!landMask && !landLoading) { landLoading = true; loadLand(); }
        state = 'earth'; shape = 'earth'; rate = 3.5; shapeT = 0; earthAim = null; earthMarks = [];
      } else if (state === 'earth') {
        state = 'settle'; shape = 'sphere'; rate = 4; stateT = 0; earthAim = null; earthMarks = []; shiftTarget = 0; issO = null; satsO = null; quakesO = null;
      }
    },
    locate(places, shift) {
      earthMarks = places.map(p => ({ lat: p.lat, lon: p.lon }));
      // centro: o lugar (ou o meio do caminho entre os dois)
      const v = earthMarks.map(m => geoXYZ(m.lat, m.lon)).reduce((a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]], [0, 0, 0]);
      const n = Math.hypot(...v) || 1;
      const lat = Math.asin(Math.max(-1, Math.min(1, -v[1] / n))), lon = Math.atan2(v[0], v[2]);
      earthAim = { lat: -lat, lon };
      shiftTarget = shift || 0;
    },
    // ISS ao vivo: iss({ track, sun, sunT, alt, sunlit, home, follow }) liga; iss(null) desliga
    iss(o, shift) {
      issO = o;
      if (o) { earthMarks = o.home ? [{ lat: o.home.lat, lon: o.home.lon }] : []; if (shift !== undefined) shiftTarget = shift; }
    },
    // constelação: sats({ t0, dt, A, B, lit, n, hi, home, sun, sunT, focus }) liga; sats(null) desliga
    sats(o, shift) {
      satsO = o;
      if (o) { earthMarks = []; if (shift !== undefined) shiftTarget = shift; if (!o.focus) earthAim = null; }
    },
    // terremotos: quakes({ list, plates, sel }) liga; quakes(null) desliga
    quakes(o, shift) {
      quakesO = o;
      if (o) { earthMarks = o.home ? [{ lat: o.home.lat, lon: o.home.lon }] : []; if (shift !== undefined) shiftTarget = shift; if (!o.sel) earthAim = null; }
    },
    quakeSelect(sel) { if (quakesO) { quakesO.sel = sel; if (!sel) earthAim = null; } },
    get quakesOn() { return !!quakesO; },
    satsFocus(on) { if (satsO) { satsO.focus = !!on; if (!on) earthAim = null; } },
    get satsOn() { return !!satsO; },
    issFollow(on) { if (issO) { issO.follow = !!on; if (!on) earthAim = null; } },
    get issOn() { return !!issO; },
    // modo apresentação: present({x, y, zoom}) leva o globo para (x, y) da tela com o tamanho pedido; present(null) volta
    present(o) {
      if (o) {
        lastPresent = { x: o.x, y: o.y, clip: o.clip };
        // a área de desenho cobre a coluna do meio inteira (o globo pode ficar maior que ela quando a câmera aproxima)
        const c = o.clip, half = c ? Math.max(o.x - c.l, c.r - o.x, o.y - c.t, c.b - o.y) : o.zoom * R * 2.2;
        setCanvasSize(Math.min(2400, Math.max(BASE, Math.ceil(half) * 2 + 8)));   // 2400: cobre a coluna inteira mesmo em tela cheia 1920 sem as abas
      }
      // quem chama calcula o zoom para a esfera de sempre (raio 96); com a esfera maior do Athena System, compensa
      if (o && R !== SPHERE * 0.37) o = { ...o, zoom: o.zoom * (SPHERE * 0.37) / R };
      presentO = o;
      if (o && pts.length !== o.points) build(o.points);
      if (!o) { camZoomT = 1; if (pts.length !== normalN) setTimeout(() => { if (!presentO) build(normalN); }, 900); }
    },
    camera(zoomK) { camZoomT = Math.max(0.6, Math.min(64, zoomK)); },
    sleep(on) { asleep = !!on; canvas.style.visibility = asleep ? 'hidden' : ''; if (asleep && brilho) brilho.some(); },
    aim(lat, lon, tilt = 0.75) { earthAim = { lat: -lat * tilt * Math.PI / 180, lon: lon * Math.PI / 180 }; },
    free() { earthAim = null; },
    overlay(fn) { overlayFn = fn; },
    get geo() { return geoXYZ; },
    get presenting() { return !!presentO; },
    get view() { return viewO; },
    get camNow() { return presentO ? zoom / (presentO.zoom || 1) : 1; },   // aproximação da câmera neste quadro (já suavizada)
    get landMask() { return landMask; },
    get offsetX() { return shiftX; },
    get state() { return state; },
    get shape() { return shape; },
    get points() { return pts.length; },
    force(name, r = 30, st = 'thinking') { state = st; shape = name; shapeT = 0; rate = r; },   // usado só em testes
  };
})();

/* =====================================================================
   PLAYER DE MÚSICA
   O player (iframe do YouTube/Spotify) fica sempre no mesmo elemento,
   #music-frame. Os três formatos — pop-up, painel e barra — só têm um
   "espaço reservado"; a cada quadro o #music-frame é posicionado em cima
   desse espaço. Assim dá para arrastar e trocar de formato sem a música
   recarregar ou voltar do começo.
   ===================================================================== */
const musicFrame = document.getElementById('music-frame');
const M = {
  source: null, items: [], idx: 0, query: '', playing: false,
  mode: (() => { try { return localStorage.getItem('athena_music_mode') || 'popup'; } catch (_) { return 'popup'; } })(),
  popPos: (() => { try { return JSON.parse(localStorage.getItem('athena_music_pos') || 'null'); } catch (_) { return null; } })(),
  yt: null, sp: null, spApi: null, el: null, slot: null, raf: 0,
  pos: 0, dur: 0, lastPoll: 0,
  volume: (() => { try { return +(localStorage.getItem('athena_music_vol') || 70); } catch (_) { return 70; } })(),
  muted: false,
  // fila: cada item é uma música ({source, id, title, artist, duration, thumb, items?: versões}).
  // M.items/M.idx continuam sendo as VERSÕES da música atual (botão "trocar versão").
  queue: [], qi: 0, seq: 0, listName: '', embedMode: false, startedAt: 0, qOpen: false,
  shuffle: (() => { try { return localStorage.getItem('athena_music_shuffle') === '1'; } catch (_) { return false; } })(),
  repeat: (() => { try { return localStorage.getItem('athena_music_repeat') || 'off'; } catch (_) { return 'off'; } })(),
  radio: (() => { try { return localStorage.getItem('athena_music_radio') !== '0'; } catch (_) { return true; } })(),
};
function musicSave(k, v) { try { localStorage.setItem('athena_music_' + k, v); } catch (_) {} }
