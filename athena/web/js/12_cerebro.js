// Athena · Cérebro Athena: narração e apresentações holográficas

const Narr = (() => {
  const cache = new Map();       // texto → Promise<url do áudio | null>
  const arquivos = new Map();    // url (na memória) → arquivo no servidor: apagado 2 s depois de a frase tocar
  let srv = null, gen = 0, audio = null, actx = null, an = null, buf = null, speaking = false, lvl = 0, synthT0 = 0, paused = false;
  const status = fetch('/api/tts/status').then(r => r.json()).then(d => { srv = d.enabled ? true : false; return d; }).catch(() => { srv = false; return {}; });
  setTimeout(async () => {
    const d = await status, el = document.getElementById('narr-engine');
    try { document.getElementById('sw-narrate').classList.toggle('on', narrOn()); } catch (_) {}
    if (el && !el.textContent) el.textContent = d.enabled ? 'Voz: neural ' + (d.voice || '') + ' (gratuita, sem chave)' : 'Voz: a do Windows/navegador (instale edge-tts para a voz neural)';
  }, 0);
  // a voz escolhida no Provador (Configurações → Voz da Athena) entra na chave: trocou a voz, baixa de novo
  const chave = (text) => { try { const c = Voz.cfg; return c.voz + '|' + c.tom + '|' + c.velocidade + '|' + text; } catch (_) { return text; } };
  function fetchVoice(text) {
    const key = chave(text);
    if (!cache.has(key)) {
      cache.set(key, (async () => {
        await status;
        if (!srv) return null;
        try {
          const r = await fetch('/api/tts?text=' + encodeURIComponent(text), { cache: 'no-store' });
          if (!r.ok) { if (r.status === 503) srv = false; return null; }
          const u = URL.createObjectURL(await r.blob());
          const nome = r.headers.get('X-Voz-Arquivo'); if (nome) arquivos.set(u, nome);
          return u;
        } catch (_) { return null; }
      })());
      if (cache.size > 80) { const k = cache.keys().next().value; cache.delete(k); }
    }
    return cache.get(key);
  }
  // baixa as próximas frases em sequência, para não haver espera entre as cenas
  async function prefetch(texts) {
    for (const t of texts) { if (!t) continue; await fetchVoice(t); if (srv === false) break; }
  }
  function ptVoice() {
    try { if (Voz.cfg.voz.startsWith('nav:')) { const v = Voz.vozNav(Voz.cfg.voz.slice(4)); if (v) return v; } } catch (_) {}
    const vs = (window.speechSynthesis && speechSynthesis.getVoices()) || [];
    const pt = vs.filter(v => /^pt[-_]BR/i.test(v.lang)), any = pt.length ? pt : vs.filter(v => /^pt/i.test(v.lang));
    return any.find(v => /Francisca|Thalita|Natural|Online/i.test(v.name)) || any.find(v => /Google/i.test(v.name)) || any.find(v => /Maria/i.test(v.name)) || any[0] || null;
  }
  function meter(el) {
    // passa pelo filtro "IA" da Voz (o mesmo da conversa) e usa o medidor dela
    try { const m = Voz.ligar(el); if (m) { an = m; buf = new Uint8Array(an.fftSize); return; } } catch (_) {}
    try {
      actx = actx || new (window.AudioContext || window.webkitAudioContext)();
      if (actx.state === 'suspended') actx.resume();
      const src = actx.createMediaElementSource(el);
      an = actx.createAnalyser(); an.fftSize = 512; buf = new Uint8Array(an.fftSize);
      src.connect(an); an.connect(actx.destination);
    } catch (_) { an = null; }
  }
  function stop() {
    gen++; speaking = false; paused = false;
    if (audio) { try { audio.pause(); } catch (_) {} audio = null; }
    try { window.speechSynthesis && speechSynthesis.cancel(); } catch (_) {}
  }
  // fala uma frase; onDur(segundos) avisa quanto tempo ela vai durar
  async function say(text, onDur, delay = 0.35) {
    stop();
    try { Voz.parar(); } catch (_) {}      // a apresentação fala: a resposta falada do chat dá a vez
    const my = gen;
    if (!text) return;
    speaking = true;   // já conta como falando enquanto o áudio chega (a cena espera)
    const url = await fetchVoice(text);
    if (my !== gen) return;
    if (delay) { await new Promise(r => setTimeout(r, delay * 1000)); if (my !== gen) return; }
    while (paused && my === gen) await new Promise(r => setTimeout(r, 150));
    if (my !== gen) return;
    if (url) {
      const el = new Audio(url); audio = el;
      el.onloadedmetadata = () => { if (my === gen && isFinite(el.duration)) onDur && onDur(el.duration); };
      const solta = () => { const n = arquivos.get(url); if (n) { arquivos.delete(url); try { Voz.arquivoTocou(n); } catch (_) {} } };
      el.onended = () => { solta(); if (my === gen) { speaking = false; audio = null; } };
      el.onpause = () => { if (my !== gen) solta(); };
      el.onerror = () => { if (my === gen) { audio = null; synth(text, onDur, my); } };
      meter(el);
      try { await el.play(); return; } catch (_) { if (my !== gen) return; audio = null; }
    }
    synth(text, onDur, my);
  }
  function synth(text, onDur, my) {
    if (!window.speechSynthesis) { speaking = false; return; }
    const u = new SpeechSynthesisUtterance(text);
    u.lang = 'pt-BR'; u.rate = 1.04; u.pitch = 1.02; const v = ptVoice(); if (v) try { u.voice = v; } catch (_) {}
    try { const c = Voz.cfg; if (c.voz.startsWith('nav:')) { u.rate = c.velocidade / 100; u.pitch = Math.max(0.1, Math.min(2, 1 + c.tom * 0.08)); } } catch (_) {}
    u.onstart = () => { synthT0 = performance.now(); onDur && onDur(text.length * 0.068); };
    u.onend = u.onerror = () => { if (my === gen) speaking = false; };
    speaking = true; speechSynthesis.speak(u);
    // segurança: alguns navegadores não avisam o fim
    setTimeout(() => { if (my === gen && speaking && !speechSynthesis.speaking) speaking = false; }, 1500 + text.length * 120);
  }
  function pause(p) {
    paused = p;
    if (audio) { try { p ? audio.pause() : audio.play(); } catch (_) {} }
    try { if (window.speechSynthesis) p ? speechSynthesis.pause() : speechSynthesis.resume(); } catch (_) {}
  }
  // nível da voz (0..1) para animar o halo do globo e as barrinhas
  function level() {
    let v = 0;
    if (an && audio && !audio.paused) {
      an.getByteTimeDomainData(buf); let sum = 0;
      for (let i = 0; i < buf.length; i += 2) { const x = (buf[i] - 128) / 128; sum += x * x; }
      v = Math.min(1, Math.sqrt(sum / (buf.length / 2)) * 3.2);
    } else if (speaking && !paused && window.speechSynthesis && speechSynthesis.speaking) {
      const t = (performance.now() - synthT0) / 1000; v = 0.35 + 0.3 * Math.abs(Math.sin(t * 7.3)) * Math.abs(Math.sin(t * 2.1 + 1));
    }
    lvl += (v - lvl) * (v > lvl ? 0.5 : 0.15);
    return lvl;
  }
  function reset() { stop(); cache.clear(); status.then(() => fetch('/api/tts/status').then(r => r.json()).then(d => { srv = !!d.enabled; }).catch(() => {})); }
  return { say, stop, pause, prefetch, level, reset, get speaking() { return speaking; } };
})();

const Holo = (() => {
  let S = null, coast = null, ui = null, card = null, token = 0;
  const Holo_card = () => card;
  let typeStep = 2, hd = null, hd10 = null, grat = null, lastAim = null, swoopT = 0, bootT = 0;
  let idx = 0, sceneT0 = 0, paused = false, pauseAt = 0, layers = [], durs = [], follow = null, ended = false, endTimer = 0;
  let dying = [];                                  // camadas que saíram de cena: apagam aos poucos em vez de sumir de uma vez
  let lastChapter = '', counterAnim = null, geomCache = null;
  const labelSeen = new Map();   // etiqueta → quando apareceu (para a animação de digitação)
  const geo = (lat, lon) => athenaSphere.geo(lat, lon);
  const now = () => performance.now() / 1000;
  const sceneTime = () => (paused ? pauseAt : now()) - sceneT0;

  // ---------------------------------------------------------------- preparo do roteiro
  function slerp(a, b, t) {
    const d = Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])), om = Math.acos(d);
    if (om < 1e-5) return a.slice();
    const k1 = Math.sin((1 - t) * om) / Math.sin(om), k2 = Math.sin(t * om) / Math.sin(om);
    return [a[0] * k1 + b[0] * k2, a[1] * k1 + b[1] * k2, a[2] * k1 + b[2] * k2];
  }
  const angle = (a, b) => Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])));
  const ringVecs = (ring) => ring.map(([lon, lat]) => geo(lat, lon));
  // anel pronto para desenhar: vetores + centro + raio angular (para descartar o que está atrás ou fora da tela)
  function prepRings(list) {
    return list.map(r => {
      const vs = ringVecs(r); let c = [0, 0, 0];
      vs.forEach(v => { c[0] += v[0]; c[1] += v[1]; c[2] += v[2]; });
      const n = Math.hypot(c[0], c[1], c[2]);
      if (n < 1e-6) return { vs, c: vs[0], rho: Math.PI, s: 1 };
      c = c.map(x => x / n); let rho = 0; vs.forEach(v => { rho = Math.max(rho, angle(c, v)); });
      return { vs, c, rho, s: Math.sin(Math.min(Math.PI / 2, rho)) };
    });
  }
  // grade de latitude/longitude (a "rede" holográfica)
  function makeGrat() {
    const L = [];
    for (let la = -75; la <= 75; la += 15) { const r = []; for (let lo = -180; lo <= 180; lo += 4) r.push([lo, la]); L.push({ r, eq: la === 0 }); }
    for (let lo = -180; lo < 180; lo += 15) { const r = []; for (let la = -86; la <= 86; la += 4) r.push([lo, la]); L.push({ r, eq: lo === 0 }); }
    return L.map(x => ({ ...prepRings([x.r])[0], eq: x.eq }));
  }
  // monta os caminhos de um conjunto de anéis no quadro atual
  function geoPaths(P, rings, half, RR, view, fill, lift = 1.001) {
    const stroke = new Path2D(), area = fill ? new Path2D() : null;
    for (const r of rings) {
      const qc = P(r.c, lift);
      if (qc[2] < -r.s - 0.03) continue;                       // inteiro atrás do planeta
      const rad = RR * 1.55 * Math.min(1.2, r.rho) + 6;
      if (view && (qc[0] + rad < view[0] || qc[0] - rad > view[2] || qc[1] + rad < view[1] || qc[1] - rad > view[3])) continue;   // fora da tela
      let on = false, first = true, front = 0;
      const pts = area ? [] : null;
      for (const v of r.vs) {
        const q = P(v, lift);
        if (area) pts.push(q);
        if (q[2] < 0.005) { on = false; continue; }
        front++;
        on ? stroke.lineTo(q[0], q[1]) : (stroke.moveTo(q[0], q[1]), on = true);
      }
      if (area && front > 2) {
        for (const q of pts) {
          let x = q[0], y = q[1];
          if (q[2] < 0) { const dx = x - half, dy = y - half, d = Math.hypot(dx, dy) || 1; x = half + dx / d * RR; y = half + dy / d * RR; }
          first ? (area.moveTo(x, y), first = false) : area.lineTo(x, y);
        }
        area.closePath();
      }
    }
    return { stroke, area };
  }
  function prep(scene) {
    const P = {};
    Object.entries(scene.places || {}).forEach(([id, p]) => { P[id] = { ...p, v: geo(p.lat, p.lon) }; });
    Object.entries(scene.countries || {}).forEach(([a3, c]) => {
      c.v = geo(c.lat, c.lon); c.rv = (c.rings || []).map(ringVecs);
      P[a3] = P[a3] || { name: c.name, lat: c.lat, lon: c.lon, v: c.v, kind: 'country', bb: c.bb };
    });
    Object.entries(scene.regions || {}).forEach(([rid, r]) => {
      r.v = geo(r.lat, r.lon);
      r.rv = (r.rings || []).map(ringVecs);
      r.lv = (r.lines || []).map(ringVecs);
      P[rid] = P[rid] || { name: r.name, lat: r.lat, lon: r.lon, v: r.v, kind: r.kind, bb: r.bb };
    });
    scene.P = P;
    // duração de cada cena: tempo de leitura da legenda + o que tem para animar
    durs = scene.scenes.map(sc => {
      let d = 3.2 + (sc.caption || '').length * 0.05;
      sc.actions.forEach(a => {
        if (a.t === 'route') d = Math.max(d, 1.2 + routeDur(a, P) + 1.6);
        if (a.t === 'counter') d = Math.max(d, 5.5);
        if (a.t === 'tool') d = Math.max(d, 7);
        if (a.t === 'countries' && a.items.length > 6) d = Math.max(d, 5 + a.items.length * 0.12);
        if (a.t === 'compare') d = Math.max(d, 7 + (a.items.length - 2) * 0.8);
        if (a.t === 'count' || a.t === 'shock' || a.t === 'spotlight') d = Math.max(d, 5.6);
        if (a.t === 'spread' || a.t === 'scan') d = Math.max(d, 6.2);
        if (a.t === 'links') d = Math.max(d, 4.6 + a.path.length * 0.3);
        if (a.t === 'flow') d = Math.max(d, 5 + a.items.length * 0.4);
      });
      d = Math.max(scene.story ? 4.2 : 4.6, Math.min(scene.story ? 11 : 12, d));
      return liteOn ? d * 0.92 : d;
    });
  }
  function routeDur(a, P) {
    let ang = 0;
    for (let i = 1; i < a.path.length; i++) { const p = P[a.path[i - 1]], q = P[a.path[i]]; if (p && q) ang += angle(p.v, q.v); }
    return Math.max(2.4, Math.min(6.5, 1.6 + ang * 2.2 + a.path.length * 0.35));
  }

  // ---------------------------------------------------------------- linha do tempo
  function enterScene(k, fromUser) {
    if (!S) return;
    idx = Math.max(0, Math.min(S.scenes.length - 1, k));
    sceneT0 = now(); if (paused) pauseAt = sceneT0;
    ended = false; clearTimeout(endTimer);
    follow = null; counterAnim = null;
    // monta as camadas: tudo das cenas anteriores já pronto; as desta cena nascem agora
    const antes = layers;
    layers = [];
    let tools = new Set();
    for (let i = 0; i <= idx; i++) {
      const sc = S.scenes[i];
      if (sc.clear) { layers = []; tools = new Set(); }
      sc.actions.forEach(a => {
        if (a.t === 'fly' || a.t === 'counter') return;
        if (a.t === 'tool') { tools.add(a.tool + (a.period ? '_' + a.period : '')); return; }
        layers.push({ a, born: i < idx ? -999 : 0, scene: i, dur: a.t === 'route' ? routeDur(a, S.P) : 0 });
      });
    }
    // o que estava no globo e saiu (a cena limpou, ou você voltou uma cena) apaga suave
    const tN = now();
    antes.forEach(o => { if (!layers.some(l => l.a === o.a)) dying.push({ a: o.a, born: -999, scene: o.scene, dur: o.dur, landed: -99, died: tN }); });
    if (dying.length > 40) dying = dying.slice(-40);
    applyTools(tools);
    const sc = S.scenes[idx];
    // câmera: o último "voar" desta cena (ou o mais recente antes dela)
    let fly = null;
    for (let i = idx; i >= 0 && !fly; i--) {
      const f = S.scenes[i].actions.filter(a => a.t === 'fly');
      if (f.length) fly = f[f.length - 1];
      if (S.scenes[i].clear && i < idx) break;
    }
    if (fly) {
      const p = S.P[fly.at];
      if (p) {
        const z = fly.zoom || 1.6, target = camFor(z), far = lastAim ? angle(lastAim, p.v) : 0;
        lastAim = p.v; clearTimeout(swoopT);
        athenaSphere.aim(p.lat, p.lon, z >= 1.5 ? 1 : 0.8);
        // viagem longa: afasta a câmera, cruza o planeta e mergulha no destino (estilo Google Earth)
        if (far > 0.7 && target > 1.05) {
          athenaSphere.camera(Math.min(0.92, target)); const my = S;
          swoopT = setTimeout(() => { if (S === my) athenaSphere.camera(target); }, 600 + far * 260);
        } else athenaSphere.camera(target);
      }
    }
    const route = sc.actions.find(a => a.t === 'route');
    if (route && !sc.actions.some(a => a.t === 'fly')) follow = layers.find(l => l.a === route);
    // comparação: a câmera enquadra os dois países; quando a cópia pousa, aproxima no maior
    const cmp = sc.actions.find(a => a.t === 'compare');
    if (cmp) {
      const A = S.countries[cmp.items[0]], B = S.countries[cmp.items[1]];
      if (A && B) {
        const rho = (c) => Math.max(0.02, ...c.rv.flat().map(v => angle(c.v, v)));
        const ang = angle(A.v, B.v), mid = vecLLg(norm3([A.v[0] + B.v[0], A.v[1] + B.v[1], A.v[2] + B.v[2]])), rA = rho(A);
        clearTimeout(swoopT); lastAim = A.v;
        athenaSphere.aim(mid.lat, mid.lon, 0.8); athenaSphere.camera(camFor(Math.max(1, Math.min(2.1, 2.3 - ang * 1.5 - rA))));
        const my = S, at = idx, land = 1000 * (0.9 + 2.6 + (cmp.items.length - 2) * 0.5);
        swoopT = setTimeout(() => {
          if (S !== my || idx !== at) return;
          const c = vecLLg(A.v); athenaSphere.aim(c.lat, c.lon, 0.85); athenaSphere.camera(camFor(Math.max(1, Math.min(2.4, 2.7 - rA * 3))));
        }, land);
      }
    }
    // holofote: a câmera enquadra o país sozinha (se o roteiro não mandou voar para outro lugar)
    const spot = sc.actions.find(a => a.t === 'spotlight'), sfly = sc.actions.find(a => a.t === 'fly');
    if (spot && (!sfly || sfly.zoom == null || sfly.at === spot.at)) {
      const c = S.countries[spot.at] || S.regions[spot.at];
      if (c && c.rv && c.rv.length) {
        const rho = Math.max(0.02, ...c.rv.flat().map(v => angle(c.v, v))), ll = vecLLg(c.v);
        clearTimeout(swoopT); lastAim = c.v;
        athenaSphere.aim(ll.lat, ll.lon, 0.9); athenaSphere.camera(camFor(Math.max(1, Math.min(2.6, 2.75 - rho * 3.2))));
      }
    }
    const ctr = sc.actions.find(a => a.t === 'counter');
    if (ctr) counterAnim = { from: ctr.from, to: ctr.to };
    paintUI(fromUser);
    sayScene();
  }
  // narração: a cena só termina depois que a Athena acaba de falar
  function sayScene() {
    if (!S) return;
    const sc = S.scenes[idx], my = idx, txt = sc.caption || '';
    if (!narrOn() || !txt) { Narr.stop(); return; }
    Narr.say(txt, (dur) => {
      if (!S || idx !== my) return;
      durs[idx] = Math.max(durs[idx], 0.35 + dur + 1.0);
      // a legenda digita no ritmo da fala
      typeStep = Math.max(0.5, txt.length / Math.max(1, dur * 0.9 * 1000 / 22));
    });
  }
  // zoom do roteiro (1 = planeta, 3 = bem perto) → aproximação da câmera
  const camFor = (z) => 0.9 * Math.pow(2, Math.max(0, z - 1) * 1.05);
  function applyTools(tools) {
    const T = S.tools || {};
    const q = [...tools].find(t => t.startsWith('quakes'));
    if (q && T[q]) {
      const d = T[q];
      athenaSphere.quakes(quakesGlobe({ items: d.items, home: null }, platesCache, d.biggest || null));
      if (!platesCache) loadPlates().then(pl => { if (S && athenaSphere.quakesOn) athenaSphere.quakes(quakesGlobe({ items: d.items, home: null }, pl, d.biggest || null)); });
    } else athenaSphere.quakes(null);
    if (tools.has('iss') && T.iss) {
      issClockOffset = T.iss.now * 1000 - Date.now();
      athenaSphere.iss({ track: T.iss.track, sun: T.iss.sun, sunT: T.iss.now, alt: T.iss.pos.alt, sunlit: T.iss.pos.sunlit, home: null, follow: false });
    } else athenaSphere.iss(null);
    if (tools.has('sats') && T.sats) {
      issClockOffset = T.sats.t0 * 1000 - Date.now();
      athenaSphere.sats(satsGlobe({ ...T.sats, over: [], home: null }, false));
    } else athenaSphere.sats(null);
  }
  function next(fromUser) {
    if (!S) return;
    if (idx < S.scenes.length - 1) enterScene(idx + 1, fromUser);
    else finish();
  }
  function prev() { if (S) enterScene(idx - 1, true); }
  function finish() {
    ended = true; lastAim = null;
    if (ui) { ui.classList.add('ended'); ui.querySelector('.hu-play').innerHTML = '🔁'; ui.querySelector('.hu-play').title = 'Assistir de novo'; }
    // mostra o conjunto inteiro no final
    const all = layers.flatMap(l => refsOf(l.a)).map(id => S.P[id]).filter(Boolean);
    if (all.length > 1) {
      let v = [0, 0, 0]; all.forEach(p => { const g = llVec(p.lat, p.lon); v = v.map((x, i) => x + g[i]); });
      const c = vecLL(v.map(x => x / all.length));
      athenaSphere.aim(c.lat, c.lon, 0.8); athenaSphere.camera(0.9);
    }
    endTimer = setTimeout(() => { if (S && ended) stop(); }, 45000);
  }
  function togglePause() {
    if (!S) return;
    if (ended) { enterScene(0, true); return; }
    if (paused) { sceneT0 += now() - pauseAt; paused = false; } else { pauseAt = now(); paused = true; }
    Narr.pause(paused);
    paintUI();
  }
  const refsOf = (a) => a.t === 'mark' || a.t === 'beacon' ? a.at : a.t === 'arc' || a.t === 'route' || a.t === 'links' ? a.path :
    a.t === 'flow' ? a.items.flatMap(i => [i[0], i[1]]) : a.t === 'bars' || a.t === 'heat' ? a.items.map(i => i[0]) : a.t === 'countries' ? a.items.map(i => i[0]) : a.at ? [a.at] : [];

  // ---------------------------------------------------------------- desenho (chamado pelo globo a cada quadro)
  function draw(ctx, P, info) {
    if (!S) return;
    const W = info.W; if (W < 0.02) return;
    const t = sceneTime(), RR = info.RR, half = info.size / 2, k = Math.min(1.45, RR / 100);
    // áreas da tela que as etiquetas devem evitar (cartão, legenda, título), em coordenadas do desenho
    const nowMs = performance.now();
    if (!geomCache || nowMs - geomCache.t > 400 || geomCache.size !== info.size) {
      const cvr = document.getElementById('orb-canvas').getBoundingClientRect(), sc = cvr.width / info.size;
      const colR = document.getElementById('center').getBoundingClientRect();
      geomCache = { t: nowMs, size: info.size,
        view: [(colR.left - cvr.left) / sc + 4, (colR.top - cvr.top) / sc + 4, (colR.right - cvr.left) / sc - 4, (colR.bottom - cvr.top) / sc - 4],
        blocks: [card, ui && ui.querySelector('.hu-bottom'), ui && ui.querySelector('.hu-top')].filter(Boolean).map(el => {
          const r = el.getBoundingClientRect(); return [(r.left - cvr.left) / sc - 6, (r.top - cvr.top) / sc - 6, r.width / sc + 12, r.height / sc + 12]; }) };
    }
    const { view, blocks } = geomCache;
    const talking = narrOn() && Narr.speaking;
    if (!paused && !ended && t > durs[idx] && (!talking || t > durs[idx] + 30)) next();
    const labels = [], texts = new Set();   // caixas de texto já desenhadas (evita sobrepor e repetir)
    // países que já têm coluna 3D: a etiqueta fica só na coluna
    const barA3 = new Set();
    layers.forEach(l => { if (l.a.t === 'bars') l.a.items.forEach(([id]) => { const p = S.P[id]; if (p && p.a3) barA3.add(p.a3); }); });
    const { accent, ac, vl } = globeBase(ctx, P, info, W, view);
    if (ui) {
      const vb = ui.querySelector('.hu-voice'); vb.classList.toggle('on', vl > 0.03);
      vb.querySelectorAll('i').forEach((b, j) => { b.style.transform = 'scaleY(' + ((2 + vl * 9 * (0.45 + 0.55 * Math.abs(Math.sin(t * 9 + j * 1.7)))) / 11).toFixed(3) + ')'; });
    }
    // ordem: áreas → linhas → colunas → pontos (os pontos ficam por cima)
    const order = { spotlight: -1, countries: 0, compare: 0, shape: 1, heat: 1, spread: 1, radius: 2, scan: 2, shock: 2, river: 2, arc: 3, route: 3, links: 3, flow: 3, bars: 4, beacon: 4, pulse: 5, count: 5, mark: 6 };
    const ls = layers.slice().sort((a, b) => (order[a.a.t] ?? 3) - (order[b.a.t] ?? 3));
    const later = [], O = { RR, half, k, labels, texts, info, t, blocks, barA3, view, later };
    for (const L of ls) {
      const age = L.born === -999 ? 99 : t - L.born;
      const fade = smooth01(clamp01(age / 0.6));
      try { DRAW[L.a.t] && DRAW[L.a.t](ctx, P, L, age, fade * W, O); } catch (e) { console.error('[holo]', L.a.t, e); }
    }
    if (dying.length) {                                        // saindo de cena: meio segundo apagando
      const tn = now(); dying = dying.filter(D => tn - D.died < 0.55);
      for (const D of dying) {
        const u = 1 - (tn - D.died) / 0.55;
        try { DRAW[D.a.t] && DRAW[D.a.t](ctx, P, D, 99, smooth01(u) * W, O); } catch (e) { console.error('[holo]', D.a.t, e); }
      }
    }
    later.forEach(f => { try { f(); } catch (e) { console.error('[holo] etiqueta', e); } });
    // câmera seguindo o veículo da rota
    if (follow && follow.head) athenaSphere.aim(follow.head.lat, follow.head.lon, 1);
    // contador de anos
    if (ui) {
      const sc = S.scenes[idx];
      // o ano vale até uma cena trazer outro (ou limpar o globo)
      let yr = '';
      for (let i = idx; i >= 0; i--) { if (S.scenes[i].year) { yr = S.scenes[i].year; break; } if (S.scenes[i].clear && i < idx) break; }
      if (counterAnim) yr = String(Math.round(counterAnim.from + (counterAnim.to - counterAnim.from) * easeIO(clamp01((t - 0.4) / Math.max(1, durs[idx] - 1.4)))));
      const ye = ui.querySelector('.hu-year');
      if (ye.textContent !== yr) ye.textContent = yr;
      setBar(ui.querySelector('.hu-prog i'), ended ? 1 : clamp01(t / durs[idx]));
    }
  }
  let planetC = null, planetKey = '', planetPrev = '', planetLo = null, loTick = 0, atlasX = null, statesL = null, statesRetry = 0;
  // siglas dos estados do Brasil (posição do meio de cada um)
  const UF = [['AC', -9.0, -70.5], ['AL', -9.6, -36.6], ['AP', 1.4, -51.8], ['AM', -4.2, -64.6], ['BA', -12.5, -41.7], ['CE', -5.2, -39.5], ['DF', -15.8, -47.85],
    ['ES', -19.6, -40.6], ['GO', -15.9, -49.6], ['MA', -5.0, -45.3], ['MT', -12.9, -55.9], ['MS', -20.5, -54.8], ['MG', -18.5, -44.5], ['PA', -4.0, -52.5],
    ['PB', -7.1, -36.7], ['PR', -24.6, -51.6], ['PE', -8.4, -37.9], ['PI', -7.6, -42.7], ['RJ', -22.3, -42.6], ['RN', -5.8, -36.6], ['RS', -29.7, -53.3],
    ['RO', -10.9, -62.8], ['RR', 2.0, -61.4], ['SC', -27.2, -50.4], ['SP', -22.3, -48.6], ['SE', -10.6, -37.4], ['TO', -10.2, -48.3]];
  let ufV = null;
  function loadStates() {
    if (statesL || Date.now() < statesRetry) return;
    statesL = 'loading';
    fetch('/api/atlas/states').then(r => r.status === 202 ? r.json().then(d => { statesL = null; statesRetry = Date.now() + (d.loading ? 8000 : 60000);
      if (d.error) logLine('warn', 'divisas dos estados: não deu para baixar (' + d.error + ')'); })
      : r.json().then(d => { statesL = prepRings(d.lines || []); planetKey = ''; logLine('ok', 'divisas dos estados prontas (' + statesL.length + ' trechos)'); }))
      .catch(() => { statesL = null; statesRetry = Date.now() + 60000; });
  }
  function cityLights(ctx, P, W, RR, view, accent) {
    const boxes = [], minPop = RR > 6000 ? 30000 : RR > 3000 ? 80000 : RR > 1800 ? 200000 : RR > 1100 ? 500000 : 1500000;
    let named = 0;
    ctx.textBaseline = 'middle';
    for (const c of atlasX.cities) {
      if (c.pop < minPop) break;   // a lista vem ordenada da maior para a menor
      const q = P(c.v, 1.0015);
      if (q[2] < 0.05 || q[0] < view[0] || q[0] > view[2] || q[1] < view[1] || q[1] > view[3]) continue;
      const r = Math.max(1.2, Math.min(4.2, Math.log10(c.pop) - 3.6)) * (RR > 3000 ? 1.15 : 1);
      const g = ctx.createRadialGradient(q[0], q[1], 0, q[0], q[1], r * 4);
      g.addColorStop(0, 'rgba(255,214,140,.55)'); g.addColorStop(1, 'rgba(255,190,90,0)');
      ctx.globalAlpha = W; ctx.fillStyle = g; ctx.beginPath(); ctx.arc(q[0], q[1], r * 4, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = c.cap ? '#fff3c4' : '#ffd890'; ctx.beginPath(); ctx.arc(q[0], q[1], r * 0.55, 0, Math.PI * 2); ctx.fill();
      if (named >= 28) continue;
      const big = c.pop >= 1e6 || c.cap === 1;
      ctx.font = (big ? "600 11px" : "10px") + " 'Share Tech Mono', monospace";
      const txt = (c.cap === 1 ? '★ ' : '') + c.n.toUpperCase(), w = ctx.measureText(txt).width, bx = q[0] + r + 4, by = q[1] - 6;
      if (boxes.some(b => bx < b[0] + b[2] && bx + w > b[0] && by < b[1] + b[3] && by + 12 > b[1])) continue;
      boxes.push([bx - 2, by - 1, w + 6, 14]); named++;
      ctx.globalAlpha = W * 0.85; ctx.fillStyle = 'rgba(2,8,14,.55)'; ctx.fillRect(bx - 2, by - 1, w + 4, 13);
      ctx.globalAlpha = W * (big ? 0.95 : 0.75); ctx.fillStyle = big ? '#ffe7b0' : '#cfe3ec'; ctx.fillText(txt, bx, q[1]);
    }
    ctx.textBaseline = 'alphabetic';
  }
  // part: 'soft' = preenchimento + brilho (pode ser em meia resolução) · 'crisp' = linhas finas · 'all' = tudo
  function drawPlanet(ctx, P, W, RR, half, view, accent, part, extras) {
      const lite = liteOn, det = !liteOn && hd, soft = part !== 'crisp', crisp = part !== 'soft';
      // bem de perto: contorno 1:10m (cada enseada e ilhota); carrega sozinho na primeira vez que a câmera chega perto
      // 1:10m: sempre que a câmera para (a imagem fica guardada) a partir de um zoom médio; em movimento, só bem de perto
      const near = det && (part === 'all' ? RR > 650 : RR > 1600);
      if (near && !hd10) { hd10 = 'loading'; fetch('/api/atlas/coast?hd=10').then(r => r.json()).then(d => { hd10 = { coast: prepRings(d.coast || []), borders: prepRings(d.borders || []) }; planetKey = ''; }).catch(() => { hd10 = null; }); }
      const ultra = near && hd10 && hd10 !== 'loading';
      if (!grat) grat = makeGrat();
      if (crisp) { const gp = geoPaths(P, grat.filter(g => !g.eq), half, RR, view, false, 1);
      ctx.strokeStyle = accent; ctx.lineWidth = 0.6; ctx.globalAlpha = 0.07 * W; ctx.stroke(gp.stroke);
      const ge = geoPaths(P, grat.filter(g => g.eq), half, RR, view, false, 1);
      ctx.lineWidth = 0.9; ctx.globalAlpha = 0.16 * W; ctx.setLineDash([2, 4]); ctx.stroke(ge.stroke); ctx.setLineDash([]); }
      // preenchimento e brilho saem do contorno leve (1:110m); o traço fino, do detalhado (1:50m)
      // perto, o preenchimento usa o contorno 1:50m (o 1:110m fica deslocado do litoral)
      const cl = (soft || !det) ? geoPaths(P, near && hd.coast.length ? hd.coast : coast, half, RR, view, soft && !lite) : null;
      if (soft && !lite && cl.area) {
        const g = ctx.createRadialGradient(half - RR * 0.3, half - RR * 0.35, RR * 0.1, half, half, RR);
        g.addColorStop(0, hexA(hx(accent), 0.13)); g.addColorStop(1, hexA(hx(accent), 0.04));
        ctx.globalAlpha = W; ctx.fillStyle = g; ctx.fill(cl.area);
      }
      ctx.lineJoin = 'round'; ctx.strokeStyle = accent;
      if (soft && !lite) { ctx.globalAlpha = 0.14 * W; ctx.lineWidth = 3.4; ctx.stroke(cl.stroke); }
      if (!crisp) { ctx.lineJoin = 'miter'; return; }
      const cp = det ? geoPaths(P, ultra ? hd10.coast : hd.coast, half, RR, view, false) : cl;
      ctx.globalAlpha = (det ? 0.85 : 0.55) * W; ctx.lineWidth = det ? 0.95 : 1; ctx.stroke(cp.stroke);
      if (det) {
        const bp = geoPaths(P, ultra ? hd10.borders : hd.borders, half, RR, view, false);
        ctx.globalAlpha = 0.3 * W; ctx.lineWidth = 0.7; ctx.setLineDash([3, 2]); ctx.stroke(bp.stroke); ctx.setLineDash([]);
        const lp = geoPaths(P, hd.lakes, half, RR, view, false);
        ctx.globalAlpha = 0.55 * W; ctx.lineWidth = 0.8; ctx.stroke(lp.stroke);
      }
      // divisas de estados/províncias: tracejado fino, só de perto
      if (det && RR > 650) {
        loadStates();
        if (Array.isArray(statesL)) {
          const sp = geoPaths(P, statesL, half, RR, view, false);
          ctx.strokeStyle = accent; ctx.lineJoin = 'round'; ctx.setLineDash([3, 3]);
          ctx.globalAlpha = (RR > 2500 ? 0.42 : 0.3) * W; ctx.lineWidth = RR > 2500 ? 0.9 : 0.7; ctx.stroke(sp.stroke); ctx.setLineDash([]);
          // siglas dos estados brasileiros
          if (part === 'all' && RR > 900) {
            if (!ufV) ufV = UF.map(([n, la, lo]) => [n, geo(la, lo)]);
            ctx.font = `600 ${RR > 3000 ? 15 : 12}px 'Orbitron', sans-serif`; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
            for (const [n, v] of ufV) { const q = P(v, 1.001); if (q[2] < 0.1 || q[0] < view[0] || q[0] > view[2] || q[1] < view[1] || q[1] > view[3]) continue;
              ctx.globalAlpha = W * 0.28; ctx.fillStyle = accent; ctx.fillText(n, q[0], q[1]); }
            ctx.textAlign = 'start'; ctx.textBaseline = 'alphabetic';
          }
        }
      }
      if (extras && det && RR > 700) {
        if (!atlasX) { atlasX = 'loading'; fetch('/api/atlas/extra').then(r => r.json()).then(d => {
          atlasX = { rivers: prepRings(d.rivers || []), cities: (d.cities || []).map(c => ({ n: c[0], v: geo(c[1], c[2]), pop: c[3], cap: c[4] })) }; planetKey = ''; }).catch(() => { atlasX = null; }); }
        if (atlasX && atlasX !== 'loading') {
          // rios: fios azuis finos
          const rp = geoPaths(P, atlasX.rivers, half, RR, view, false);
          ctx.strokeStyle = '#3aa8ff'; ctx.globalAlpha = 0.5 * W; ctx.lineWidth = RR > 2500 ? 1.1 : 0.8; ctx.lineJoin = 'round'; ctx.stroke(rp.stroke);
          // cidades: luzes pelo tamanho da população + nomes (as maiores primeiro, sem sobrepor)
          if (part === 'all') cityLights(ctx, P, W, RR, view, accent);
        }
      }
      ctx.lineJoin = 'miter';
  }
  // o planeta (grade, continentes, costa, fronteiras, halo): usado pelas apresentações e pelo modo ao vivo
  function globeBase(ctx, P, info, W, view, extras) {
    const RR = info.RR, half = info.size / 2;
    const accent = cssAccent();
    // o planeta em holograma: grade, continentes preenchidos, costa detalhada com brilho, fronteiras e lagos.
    // Só depende da câmera: fica guardado numa imagem e só é redesenhado quando a câmera mexe.
    if (coast) {
      const key = [info.rotY.toFixed(4), info.rotX.toFixed(4), RR.toFixed(1), info.size, W.toFixed(2), accent, liteOn, hd && hd.coast.length, view.join(), !!extras].join('|');
      const cv = ctx.canvas;
      if (!planetC || planetC.width !== cv.width || planetC.height !== cv.height) { planetC = document.createElement('canvas'); planetC.width = cv.width; planetC.height = cv.height; planetKey = ''; }
      // abertura: o planeta "liga" do centro para fora, com um anel de luz na frente
      const bt = now() - bootT, boot = bt < 1.7 ? easeIO(bt / 1.7) : 1;
      if (boot < 1) { ctx.save(); ctx.beginPath(); ctx.arc(half, half, RR * 1.15 * boot + 1, 0, Math.PI * 2); ctx.clip(); }
      if (key !== planetPrev) {
        // câmera em movimento: preenchimento e brilho em meia resolução (leve) + linhas finas direto na tela.
        // O resultado é igual ao parado, então não há "piscada" quando a câmera para.
        planetPrev = key;
        const lw = Math.ceil(cv.width / 3), lh = Math.ceil(cv.height / 3);
        if (!planetLo || planetLo.width !== lw || planetLo.height !== lh) { planetLo = document.createElement('canvas'); planetLo.width = lw; planetLo.height = lh; loTick = 0; }
        if (loTick++ % 2 === 0) {   // a camada suave é atualizada a cada 2 quadros (não dá para perceber e alivia o PC)
          const c3 = planetLo.getContext('2d'); c3.setTransform(1, 0, 0, 1, 0, 0); c3.clearRect(0, 0, lw, lh);
          const tf = ctx.getTransform(); c3.setTransform(tf.a / 3, tf.b / 3, tf.c / 3, tf.d / 3, tf.e / 3, tf.f / 3);
          drawPlanet(c3, P, W, RR, half, view, accent, 'soft', extras);
        }
        ctx.save(); ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.globalAlpha = 1; ctx.drawImage(planetLo, 0, 0, cv.width, cv.height); ctx.restore();
        drawPlanet(ctx, P, W, RR, half, view, accent, 'crisp', extras);
      } else {
        if (planetKey !== key) {   // câmera parou: desenha a versão completa uma vez e guarda
          planetKey = key;
          const c2 = planetC.getContext('2d'); c2.setTransform(1, 0, 0, 1, 0, 0); c2.clearRect(0, 0, planetC.width, planetC.height); c2.setTransform(ctx.getTransform());
          drawPlanet(c2, P, W, RR, half, view, accent, 'all', extras);
        }
        ctx.save(); ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.globalAlpha = 1; ctx.drawImage(planetC, 0, 0); ctx.restore();
      }
      if (boot < 1) {
        ctx.restore();
        const r = RR * 1.15 * boot;
        ctx.strokeStyle = accent; ctx.lineWidth = 6; ctx.globalAlpha = 0.18 * W * (1 - boot); ctx.beginPath(); ctx.arc(half, half, r, 0, Math.PI * 2); ctx.stroke();
        ctx.strokeStyle = '#fff'; ctx.lineWidth = 1.5; ctx.globalAlpha = 0.7 * W * (1 - boot); ctx.stroke();
      }
    }
    const ac = hx(accent);
    // atmosfera: um halo fino em volta do planeta
    const vl = Narr.level();
    if (!liteOn) {   // (pulsa com a voz da Athena)
      const R2 = RR * (1.1 + vl * 0.05);
      const g = ctx.createRadialGradient(half, half, RR * 0.97, half, half, R2);
      g.addColorStop(0, hexA(ac, 0)); g.addColorStop(0.3, hexA(ac, Math.min(0.6, (0.2 + vl * 0.38) * W))); g.addColorStop(1, hexA(ac, 0));
      ctx.globalAlpha = 1; ctx.fillStyle = g; ctx.beginPath(); ctx.arc(half, half, R2, 0, Math.PI * 2); ctx.fill();
    }
    return { accent, ac, vl };
  }
  // projeta um polígono com os pontos de trás "grudados" na borda do planeta
  function polyPath(ctx, P, rv, half, RR, lift = 1.002) {
    let any = false;
    for (const ring of rv) {
      let front = 0;
      const pts = ring.map(v => { const q = P(v, lift); if (q[2] > -0.02) front++; return q; });
      if (!front) continue;
      any = true;
      pts.forEach((q, i) => {
        let x = q[0], y = q[1];
        if (q[2] < -0.02) { const dx = x - half, dy = y - half, d = Math.hypot(dx, dy) || 1; x = half + dx / d * RR; y = half + dy / d * RR; }
        i ? ctx.lineTo(x, y) : ctx.moveTo(x, y);
      });
      ctx.closePath();
    }
    return any;
  }
  function label(ctx, x, y, text, color, o, sub) {
    if (o.texts) { if (o.texts.has(text)) return; o.texts.add(text); }
    ctx.font = "600 11px 'Share Tech Mono', monospace";
    const tw = ctx.measureText(text).width, sw = sub ? (ctx.font = "10px 'Share Tech Mono', monospace", ctx.measureText(sub).width) : 0;
    const w = Math.max(tw, sw) + 12, h = sub ? 30 : 17;
    const out = (bx, by) => o.view && (bx < o.view[0] || by < o.view[1] || bx + w > o.view[2] || by + h > o.view[3]);
    const hit = (bx, by) => out(bx, by) || o.labels.concat(o.blocks || []).some(r => bx < r[0] + r[2] && bx + w > r[0] && by < r[1] + r[3] && by + h > r[1]);
    // tenta: direita-acima, esquerda-acima, direita-abaixo, esquerda-abaixo, e empilhado embaixo das outras
    const tries = [[x + 12, y - h - 6], [x - 12 - w, y - h - 6], [x + 12, y + 8], [x - 12 - w, y + 8]];
    let pos = tries.find(([bx, by]) => !hit(bx, by));
    if (!pos) { for (const r of o.labels) { const c2 = [x + 12, r[1] + r[3] + 3]; if (Math.abs(c2[1] - y) < 70 && !hit(c2[0], c2[1])) { pos = c2; break; } } }
    if (!pos) return;   // sem lugar livre: fica só o ponto
    let [bx, by] = pos;
    o.labels.push([bx, by, w, h]);
    // aparece em etapas: a linha guia sai do ponto, a caixa abre e o texto se digita
    const tn = performance.now() / 1000;
    let b0 = labelSeen.get(text); if (b0 == null) { b0 = tn; labelSeen.set(text, b0); }
    const la = tn - b0, open = easeIO(clamp01((la - 0.12) / 0.28)), ga = ctx.globalAlpha;
    const paint = () => {
    ctx.globalAlpha = ga;
    const ex = bx < x ? bx + w : bx, ey = by + h / 2, lg = clamp01(la / 0.15);
    ctx.globalAlpha = ga * 0.7; ctx.strokeStyle = color; ctx.lineWidth = 1;
    ctx.beginPath(); ctx.moveTo(x, y); ctx.lineTo(x + (ex - x) * lg, y + (ey - y) * lg); ctx.stroke();
    if (open <= 0) return;
    ctx.globalAlpha = ga;
    const ww = Math.max(3, w * open), x0 = bx < x ? bx + w - ww : bx;
    ctx.fillStyle = 'rgba(2,8,14,.8)'; ctx.fillRect(x0, by, ww, h);
    ctx.strokeStyle = color; ctx.strokeRect(x0 + .5, by + .5, ww - 1, h - 1);
    ctx.fillStyle = color; ctx.fillRect(bx < x ? bx + w - 2 : bx, by, 2, h);
    const typ = clamp01((la - 0.3) / Math.max(0.25, text.length * 0.028));
    if (typ > 0) {
      const n = Math.ceil(text.length * typ);
      ctx.fillStyle = '#fff'; ctx.font = "600 11px 'Share Tech Mono', monospace"; ctx.fillText(text.slice(0, n) + (typ < 1 ? '▌' : ''), bx + 7, by + 12);
      if (sub && typ >= 1) { ctx.globalAlpha = ga * clamp01((la - 0.3 - text.length * 0.028) / 0.3); ctx.fillStyle = color; ctx.font = "10px 'Share Tech Mono', monospace"; ctx.fillText(sub, bx + 7, by + 25); ctx.globalAlpha = ga; }
    }
    };
    // as etiquetas são desenhadas por último, por cima de tudo
    o.later ? o.later.push(paint) : paint();
  }
  const hx = (c) => (typeof c === 'string' && /^#[0-9a-f]{6}$/i.test(c)) ? c : '#4fd8ff';
  // traço "neon": halo largo e fraco + núcleo colorido + fio branco por dentro
  function neonPath(ctx, segs) {
    ctx.beginPath();
    for (const sg of segs) { if (sg.length < 2) continue; ctx.moveTo(sg[0][0], sg[0][1]); for (let i = 1; i < sg.length; i++) ctx.lineTo(sg[i][0], sg[i][1]); }
  }
  function neon(ctx, segs, col, w, a) {
    if (!segs.length || a <= 0) return;
    neonPath(ctx, segs); ctx.lineCap = 'round'; ctx.lineJoin = 'round'; ctx.strokeStyle = col;
    if (!liteOn) { ctx.globalAlpha = a * 0.13; ctx.lineWidth = w * 4.5; ctx.stroke(); ctx.globalAlpha = a * 0.28; ctx.lineWidth = w * 2.2; ctx.stroke(); }
    ctx.globalAlpha = a * 0.95; ctx.lineWidth = w; ctx.stroke();
    ctx.strokeStyle = '#ffffff'; ctx.globalAlpha = a * 0.55; ctx.lineWidth = Math.max(0.7, w * 0.33); ctx.stroke();
    ctx.lineCap = 'butt'; ctx.lineJoin = 'miter';
  }
  // ponto de luz (cabeça de cometa, pulso correndo pela linha)
  function glowDot(ctx, x, y, col, r, a) {
    const g = ctx.createRadialGradient(x, y, 0, x, y, r * 4);
    g.addColorStop(0, hexA('#ffffff', a)); g.addColorStop(0.22, hexA(col, a * 0.85)); g.addColorStop(1, hexA(col, 0));
    ctx.globalAlpha = 1; ctx.fillStyle = g; ctx.beginPath(); ctx.arc(x, y, r * 4, 0, Math.PI * 2); ctx.fill();
  }
  // anel que se abre quando algo chega a um lugar
  function ping(ctx, x, y, col, age, k, W) {
    if (age < 0 || age > 1.5) return;
    const e = age / 1.5, kk = Math.max(0.8, k);
    ctx.strokeStyle = col;
    ctx.lineWidth = 2.4 * (1 - e) + 0.6; ctx.globalAlpha = W * (1 - e) * 0.95; ctx.beginPath(); ctx.arc(x, y, 4 + easeIO(e) * 34 * kk, 0, Math.PI * 2); ctx.stroke();
    ctx.lineWidth = 1; ctx.globalAlpha = W * (1 - e) * 0.6; ctx.beginPath(); ctx.arc(x, y, 3 + e * 17 * kk, 0, Math.PI * 2); ctx.stroke();
    if (age < 0.35) glowDot(ctx, x, y, col, 4 * kk, W * (1 - age / 0.35));
  }
  // separa uma lista de pontos (null = escondido atrás do planeta) em trechos visíveis
  const splitSegs = (pts) => { const out = []; let cur = null; for (const q of pts) { if (!q) { cur = null; continue; } if (!cur) out.push(cur = []); cur.push(q); } return out; };
  // ---- ferramentas das animações do globo ----
  const eOut = (t) => 1 - Math.pow(1 - clamp01(t), 3);          // chega desacelerando
  const kOf = (o) => Math.max(0.8, o.k);
  const pronto = (L) => L.born === -999;
  // dois vetores "deitados" no chão em volta de n: com eles se desenha qualquer círculo sobre o planeta
  function frameOf(n) {
    const ax = Math.abs(n[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    let f1 = [n[1] * ax[2] - n[2] * ax[1], n[2] * ax[0] - n[0] * ax[2], n[0] * ax[1] - n[1] * ax[0]];
    const m = Math.hypot(f1[0], f1[1], f1[2]) || 1; f1 = [f1[0] / m, f1[1] / m, f1[2] / m];
    return [f1, [n[1] * f1[2] - n[2] * f1[1], n[2] * f1[0] - n[0] * f1[2], n[0] * f1[1] - n[1] * f1[0]]];
  }
  const frOf = (L, id, n) => { const m = L._fr || (L._fr = {}); return m[id] || (m[id] = frameOf(n)); };
  // ponto no chão a "ang" radianos de n, na direção th
  const around = (n, F, ang, th) => {
    const c = Math.cos(ang), s = Math.sin(ang), ct = Math.cos(th), st = Math.sin(th);
    return [n[0] * c + s * (F[0][0] * ct + F[1][0] * st), n[1] * c + s * (F[0][1] * ct + F[1][1] * st), n[2] * c + s * (F[0][2] * ct + F[1][2] * st)];
  };
  // círculo (ou pedaço dele) deitado sobre o planeta: acompanha a curvatura e some atrás do horizonte
  function gRing(P, n, F, ang, lift, N, a0, a1) {
    a0 = a0 || 0; if (a1 == null) a1 = a0 + Math.PI * 2;
    const pts = [];
    for (let i = 0; i <= N; i++) { const q = P(around(n, F, ang, a0 + (a1 - a0) * i / N), lift || 1.003); pts.push(q[2] < 0.01 ? null : q); }
    return splitSegs(pts);
  }
  function ringStroke(ctx, P, n, F, ang, col, w, a, lift) {
    if (a <= 0.004 || ang <= 0) return;
    neonPath(ctx, gRing(P, n, F, ang, lift, liteOn ? 28 : 48)); ctx.strokeStyle = col; ctx.lineWidth = w; ctx.globalAlpha = a; ctx.stroke();
  }
  function flash(ctx, x, y, col, r, a) {
    if (a <= 0.004 || r <= 0.5) return;
    const g = ctx.createRadialGradient(x, y, 0, x, y, r);
    g.addColorStop(0, hexA('#ffffff', Math.min(1, a))); g.addColorStop(0.28, hexA(col, Math.min(1, a) * 0.7)); g.addColorStop(1, hexA(col, 0));
    ctx.globalAlpha = 1; ctx.fillStyle = g; ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill();
  }
  // feixe de luz do chão para o céu
  function beam(ctx, q, tp, col, w, a) {
    if (a <= 0.004) return;
    const g = ctx.createLinearGradient(q[0], q[1], tp[0], tp[1]);
    g.addColorStop(0, hexA(col, 0.95)); g.addColorStop(1, hexA(col, 0));
    ctx.strokeStyle = g; ctx.lineCap = 'round';
    if (!liteOn) { ctx.lineWidth = w * 3.4; ctx.globalAlpha = a * 0.3; ctx.beginPath(); ctx.moveTo(q[0], q[1]); ctx.lineTo(tp[0], tp[1]); ctx.stroke(); }
    ctx.lineWidth = w; ctx.globalAlpha = a; ctx.beginPath(); ctx.moveTo(q[0], q[1]); ctx.lineTo(tp[0], tp[1]); ctx.stroke(); ctx.lineCap = 'butt';
  }
  // raio angular de um país/região (para saber o tamanho dele na tela)
  const rhoOf = (c) => { if (c._rho == null) { let m = 0.02; for (const r of c.rv) for (let i = 0; i < r.length; i += 3) m = Math.max(m, angle(c.v, r[i])); c._rho = m; } return c._rho; };
  // faixa de luz que varre uma área de ponta a ponta, recortada no contorno dela ("escaneando")
  function sweep(ctx, P, rv, o, q, rho, u, col, a, lift) {
    if (liteOn || u <= 0 || u >= 1 || a <= 0.01) return;
    const rad = Math.min(o.RR * 1.05, Math.sin(Math.min(1.5, rho)) * o.RR * 1.3) + 12;
    ctx.save(); ctx.beginPath();
    if (polyPath(ctx, P, rv, o.half, o.RR, lift || 1.002)) {
      ctx.clip('evenodd');
      const x = q[0] - rad + 2 * rad * u, bw = Math.max(16, rad * 0.4);
      const g = ctx.createLinearGradient(x - bw, 0, x + 3, 0);
      g.addColorStop(0, hexA(col, 0)); g.addColorStop(0.82, hexA(col, 0.5)); g.addColorStop(0.97, hexA('#ffffff', 0.9)); g.addColorStop(1, hexA(col, 0));
      ctx.globalAlpha = a; ctx.fillStyle = g; ctx.fillRect(x - bw, q[1] - rad, bw + 3, rad * 2);
    }
    ctx.restore();
  }
  // um arco no céu entre dois lugares: devolve a função posição(t) e a altura
  function arcOf(P, a, b, h) { return (tt) => P(slerp(a, b, tt), 1 + h * Math.sin(Math.PI * tt)); }
  // cometa: ponto de luz com uma cauda curta, correndo por uma curva at(t)
  function comet(ctx, at, u, len, col, r, a) {
    if (a <= 0.01) return;
    const n = liteOn ? 3 : 6, pts = [];
    for (let i = 0; i <= n; i++) { const q = at(Math.max(0, u - len * (1 - i / n))); pts.push(q[3] ? null : q); }
    const segs = splitSegs(pts);
    if (segs.length) { neonPath(ctx, segs); ctx.lineCap = 'round'; ctx.strokeStyle = col; ctx.lineWidth = r * 1.5; ctx.globalAlpha = a * 0.55; ctx.stroke(); ctx.lineCap = 'butt'; }
    const hd = pts[n]; if (hd) glowDot(ctx, hd[0], hd[1], col, r, a);
  }
  const fmtV = (v) => Number(v).toLocaleString('pt-BR', { maximumFractionDigits: v < 10 ? 1 : 0 });
  const fmtKm = (km) => Math.round(km).toLocaleString('pt-BR') + ' KM';
  // número grande de contador: inteiro com pontos; acima de 10 bilhões, abreviado
  const fmtCount = (v, alvo) => alvo >= 1e12 ? (v / 1e12).toLocaleString('pt-BR', { minimumFractionDigits: 2, maximumFractionDigits: 2 }) + ' TRI'
    : alvo >= 1e10 ? (v / 1e9).toLocaleString('pt-BR', { minimumFractionDigits: 1, maximumFractionDigits: 1 }) + ' BI'
    : alvo < 100 && alvo % 1 ? v.toLocaleString('pt-BR', { minimumFractionDigits: 1, maximumFractionDigits: 1 }) : Math.round(v).toLocaleString('pt-BR');
  // sorteio que se repete (cada camada tem o seu, a animação não "pisca" entre quadros)
  const seedOf = (s) => { let h = 2166136261; for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619); let x = (h >>> 0) || 1; return () => (x = (x * 16807) % 2147483647) / 2147483647; };

  const DRAW = {
    // MARCADOR: alfinete de luz (base no chão + haste + ponto flutuando), mira travando e ondas no chão
    mark(ctx, P, L, age, W, o) {
      const col = hx(hcol(L.a.color)), kk = kOf(o);
      L.a.at.forEach((id, j) => {
        const p = S.P[id]; if (!p) return;
        const q = P(p.v, 1.004); if (q[2] < 0) return;
        const la = age - j * 0.18, a = W * smooth01(clamp01(la / 0.4)) * Math.min(1, q[2] * 4 + 0.2);
        if (a <= 0) return;
        const pop = Math.max(0.05, easeBackOut(clamp01(la / 0.6), 2.6)), r = 3.2 * kk * pop, F = frOf(L, id, p.v);   // nasce pequeno, passa do tamanho e assenta
        // ondas se abrindo pelo chão (deitadas no planeta: na borda do globo elas viram elipses)
        for (let i = 0, n = liteOn ? 1 : 2; i < n; i++) {
          const ph = (o.t * 0.5 + j * 0.3 + i / n) % 1;
          ringStroke(ctx, P, p.v, F, (r + 4 + eOut(ph) * 15 * kk) / o.RR, col, 1.5 * (1 - ph) + 0.4, a * (1 - ph) * 0.85);
        }
        // base no chão
        neonPath(ctx, gRing(P, p.v, F, 5.5 * kk * pop / o.RR, 1.003, 18));
        ctx.fillStyle = col; ctx.globalAlpha = a * 0.3; ctx.fill(); ctx.strokeStyle = col; ctx.lineWidth = 1.2; ctx.globalAlpha = a * 0.9; ctx.stroke();
        // haste e ponto flutuando (dá volume quando o globo gira)
        const tp = P(p.v, 1.004 + 15 * kk * pop / o.RR * (1 + 0.07 * Math.sin(o.t * 2.2 + j * 1.7)));
        ctx.strokeStyle = col; ctx.lineWidth = 1.4; ctx.globalAlpha = a * 0.85; ctx.beginPath(); ctx.moveTo(q[0], q[1]); ctx.lineTo(tp[0], tp[1]); ctx.stroke();
        ctx.globalAlpha = a * 0.35; ctx.fillStyle = col; ctx.beginPath(); ctx.arc(tp[0], tp[1], r * 2.3, 0, Math.PI * 2); ctx.fill();
        ctx.globalAlpha = a; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(tp[0], tp[1], r, 0, Math.PI * 2); ctx.fill();
        if (la < 0.9 && !pronto(L)) flash(ctx, tp[0], tp[1], col, 26 * kk, a * (1 - la / 0.9) * 0.8);
        // mira de travamento: quatro cantos que fecham sobre o ponto, piscam e somem
        if (la < 1.4) {
          const e = easeIO(clamp01(la / 0.75)), R = (34 - 21 * e) * kk, ln = 7 * kk;
          ctx.save(); ctx.translate(tp[0], tp[1]); ctx.rotate((1 - e) * 0.9);
          ctx.globalAlpha = a * (1 - clamp01((la - 1) / 0.4)) * (la > 0.75 && la < 1 ? 0.55 + 0.45 * Math.sin(la * 50) : 1); ctx.strokeStyle = col; ctx.lineWidth = 1.8;
          ctx.beginPath();
          for (const [sx, sy] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) { ctx.moveTo(sx * R, sy * (R - ln)); ctx.lineTo(sx * R, sy * R); ctx.lineTo(sx * (R - ln), sy * R); }
          ctx.stroke(); ctx.restore();
          if (la > 0.75) ping(ctx, tp[0], tp[1], col, (la - 0.75) * 1.6, o.k * 0.7, a);
        }
        ctx.globalAlpha = a;
        label(ctx, tp[0], tp[1], (p.name || '').toUpperCase().slice(0, 28), col, o, p.approx ? '≈ POSIÇÃO APROXIMADA' : null);
      });
    },
    // EVENTO: impacto com clarão, ondas correndo pelo chão, feixe de luz e faíscas subindo
    pulse(ctx, P, L, age, W, o) {
      const p = S.P[L.a.at]; if (!p) return;
      const q = P(p.v, 1.004); if (q[2] < 0) return;
      const col = hx(hcol(L.a.color || 'red')), sz = L.a.size || 2, kk = kOf(o), F = frOf(L, 'c', p.v), n = liteOn ? 2 : 3;
      const vis = W * Math.min(1, q[2] * 4 + 0.15), reach = (12 + 20 * sz) * kk / o.RR;
      for (let i = 0; i < n; i++) {
        const ph = (o.t * 0.6 + i / n) % 1;
        ringStroke(ctx, P, p.v, F, 4 * kk / o.RR + reach * eOut(ph), col, 2.8 * (1 - ph) + 0.5, vis * (1 - ph) * (1 - ph * 0.4));
      }
      // o impacto: clarão e uma onda branca rápida
      if (age < 1.2) {
        flash(ctx, q[0], q[1], col, 44 * sz * kk * (0.6 + 0.4 * eOut(age / 0.3)), vis * (1 - age / 1.2));
        ringStroke(ctx, P, p.v, F, reach * 1.7 * eOut(age / 0.9), '#ffffff', 2.2 * (1 - age / 1.2) + 0.3, vis * (1 - age / 1.2));
      }
      // brasa no centro, batendo como um coração
      const beat = Math.pow(Math.max(0, Math.sin(o.t * 4.2)), 6);
      if (!liteOn) flash(ctx, q[0], q[1], col, (11 + 5 * beat) * kk, vis * (0.45 + 0.3 * beat));
      ctx.globalAlpha = vis; ctx.fillStyle = col; ctx.beginPath(); ctx.arc(q[0], q[1], (3 + beat) * kk, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(q[0], q[1], 1.4 * kk, 0, Math.PI * 2); ctx.fill();
      // feixe de luz saindo do chão (o evento "acende" no planeta), com faíscas subindo
      if (!liteOn) {
        const grow = easeIO(clamp01(age / 0.8)), hgt = (0.07 + 0.03 * Math.min(3, sz)) * grow * Math.min(1, 300 / o.RR);
        const tp = P(p.v, 1 + hgt);
        if (!tp[3]) {
          beam(ctx, q, tp, col, 2, vis * (0.8 + 0.2 * Math.sin(o.t * 4)));
          for (let i = 0; i < 3; i++) {
            const ph = (o.t * 0.55 + i / 3) % 1, s = P(p.v, 1 + hgt * ph);
            ctx.globalAlpha = vis * (1 - ph) * 0.9; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(s[0], s[1], 1.5 * kk * (1 - ph * 0.5), 0, Math.PI * 2); ctx.fill();
          }
        }
      }
    },
    // ARCO: sobe da origem com cauda de cometa, deixa sombra no chão e, ao chegar, fica com luzes viajando
    arc(ctx, P, L, age, W, o) {
      const a = S.P[L.a.path[0]], b = S.P[L.a.path[1]]; if (!a || !b) return;
      const om = angle(a.v, b.v), st = L.a.style, kk = kOf(o);
      const h = st === 'sea' ? 0.004 : st === 'missile' ? Math.min(0.24, 0.08 + om * 0.16) : 0.03 + Math.min(0.2, om * 0.12);
      const grow = pronto(L) ? 1 : easeIO(clamp01(age / (1.1 + om * 0.6))), N = liteOn ? 40 : 64, col = st === 'missile' ? '#ff5252' : hx(hcol(L.a.color));
      const at = arcOf(P, a.v, b.v, h);
      const pts = []; let head = null;
      for (let i = 0; i <= N * grow; i++) { const q = at(i / N); head = q; pts.push(q[3] ? null : q); }
      if (grow < 1) { const q = at(grow); head = q; pts.push(q[3] ? null : q); }
      // sombra do arco no chão (mostra por onde ele passa)
      if (st !== 'sea' && !liteOn) {
        const sh = []; for (let i = 0; i <= 28 * grow; i++) { const q = P(slerp(a.v, b.v, i / 28), 1.002); sh.push(q[2] < 0.01 ? null : q); }
        neonPath(ctx, splitSegs(sh)); ctx.strokeStyle = col; ctx.lineWidth = 1; ctx.globalAlpha = W * 0.2; ctx.setLineDash([2, 5]); ctx.stroke(); ctx.setLineDash([]);
      }
      const dashed = st === 'dashed' || st === 'sea';
      if (dashed) { ctx.setLineDash([6, 6]); ctx.lineDashOffset = -o.t * 22; }
      neon(ctx, splitSegs(pts), col, st === 'missile' ? 2.2 : 1.7, W * (grow < 1 ? 0.75 : 0.95));
      ctx.setLineDash([]);
      // a saída: anel na origem
      const qa = P(a.v, 1.004); if (!pronto(L) && qa[2] > 0) ping(ctx, qa[0], qa[1], col, age, o.k * 0.8, W);
      if (grow < 1) {
        // o trecho mais novo brilha mais (cauda de cometa)
        if (pts.length > 3 && !dashed) neon(ctx, splitSegs(pts.slice(-Math.max(4, Math.round(pts.length * 0.2)))), col, st === 'missile' ? 3.6 : 2.8, W);
        if (head && !head[3]) glowDot(ctx, head[0], head[1], col, st === 'missile' ? 4 : 3, W);
      } else {
        // chegou: anel no destino (o míssil explode); depois luzes ficam correndo pelo arco
        if (L.landed == null) L.landed = pronto(L) ? -99 : o.t;
        const qb = P(b.v, 1.004), dt = o.t - L.landed;
        if (!qb[3] && qb[2] > 0) {
          ping(ctx, qb[0], qb[1], col, dt, o.k * (st === 'missile' ? 1.6 : 1), W);
          if (st === 'missile' && dt >= 0 && dt < 1.4) {
            flash(ctx, qb[0], qb[1], col, 60 * kk * (0.5 + 0.5 * eOut(dt / 0.25)), W * (1 - dt / 1.4));
            ringStroke(ctx, P, b.v, frOf(L, 'b', b.v), 70 * kk / o.RR * eOut(dt / 1.2), '#ffffff', 2.4 * (1 - dt / 1.4) + 0.4, W * (1 - dt / 1.4));
          }
        }
        const sp = (st === 'missile' ? 0.5 : 0.3) / (0.7 + om * 0.5), nP = liteOn || om < 0.25 ? 1 : 2;
        for (let i = 0; i < nP; i++) {
          const u = (o.t * sp + L.scene * 0.37 + (L.a.path[1] || '').length * 0.13 + i / nP) % 1;
          comet(ctx, at, u, 0.09, col, 2.1 * kk, W * 0.9 * Math.sin(Math.PI * u));
        }
      }
    },
    // VIAGEM: o veículo percorre o caminho com cauda de cometa, marolas no chão, paradas e hodômetro
    route(ctx, P, L, age, W, o) {
      const pts = L.a.path.map(id => S.P[id]).filter(Boolean); if (pts.length < 2) return;
      // trechos em grande círculo, com o comprimento de cada um
      if (!L.legs) {
        L.legs = []; L.cum = [0]; let tot = 0;
        for (let i = 1; i < pts.length; i++) { const d = Math.max(1e-4, angle(pts[i - 1].v, pts[i].v)); L.legs.push(d); tot += d; L.cum.push(tot); }
        L.tot = tot; L.passed = {};
      }
      const prog = pronto(L) ? 1 : easeIO(clamp01((age - 0.4) / (L.dur || 3)));
      const col = hx(hcol(L.a.color)), air = L.a.vehicle === 'plane' || L.a.vehicle === 'rocket', kk = kOf(o);
      const lift = (tt) => air ? 1 + 0.05 * Math.sin(Math.PI * tt) : 1.004;
      let left = prog * L.tot, head = null;
      const trail = [];
      for (let i = 0; i < L.legs.length && left > 0; i++) {
        const frac = Math.min(1, left / L.legs[i]), steps = Math.max(4, Math.ceil(L.legs[i] * 60));
        const nS = steps * frac;
        for (let s2 = 0; s2 <= nS + 1e-9; s2++) {
          const tt = Math.min(frac, s2 / steps), v = slerp(pts[i].v, pts[i + 1].v, tt), q = P(v, lift(tt));
          head = { q, v }; trail.push(q[3] ? null : q);
        }
        if (frac < 1) { const v = slerp(pts[i].v, pts[i + 1].v, frac), q = P(v, lift(frac)); head = { q, v }; trail.push(q[3] ? null : q); }
        left -= L.legs[i];
      }
      // o que falta da viagem: tracejado fraco andando para a frente
      if (prog < 1) {
        ctx.setLineDash([2, 6]); ctx.lineDashOffset = -o.t * 10; ctx.strokeStyle = col; ctx.lineWidth = 1.2; ctx.globalAlpha = W * 0.35; ctx.beginPath(); let on = false;
        for (let i = 0; i < pts.length - 1; i++) for (let s2 = 0; s2 <= 24; s2++) {
          const q = P(slerp(pts[i].v, pts[i + 1].v, s2 / 24), lift(s2 / 24)); if (q[3]) { on = false; continue; }
          on ? ctx.lineTo(q[0], q[1]) : (ctx.moveTo(q[0], q[1]), on = true);
        }
        ctx.stroke(); ctx.setLineDash([]);
      }
      // marolas no chão por onde o veículo acabou de passar
      if (!liteOn && !pronto(L)) {
        L.wk = L.wk || [];
        if (prog > 0 && prog < 1 && head && (L.wkT == null || o.t - L.wkT > 0.34)) { L.wkT = o.t; L.wk.push({ v: head.v, t: o.t, F: frameOf(head.v) }); if (L.wk.length > 6) L.wk.shift(); }
        for (const w of L.wk) {
          const e = (o.t - w.t) / 1.8; if (e < 0 || e >= 1) continue;
          ringStroke(ctx, P, w.v, w.F, (3 + 15 * eOut(e)) * kk / o.RR, col, 1.3 * (1 - e) + 0.3, W * (1 - e) * (air ? 0.3 : 0.6));
        }
      }
      // o caminho feito, em neon; o trecho mais recente brilha mais (rastro de cometa)
      neon(ctx, splitSegs(trail), col, 2.1, W * (prog < 1 ? 0.75 : 0.85));
      if (prog < 1 && trail.length > 2) {
        const tail = trail.slice(-Math.max(6, Math.round(trail.length * 0.18)));
        neon(ctx, splitSegs(tail.slice(0, Math.ceil(tail.length / 2) + 1)), col, 2.8, W * 0.6);
        neon(ctx, splitSegs(tail.slice(Math.floor(tail.length / 2))), col, 3.4, W);
      }
      // paradas no caminho: losango fixo + um anel quando o veículo passa por cada uma
      for (let i = 0; i < pts.length; i++) {
        if (i && L.passed[i] == null && prog >= L.cum[i] / L.tot - 1e-6) L.passed[i] = pronto(L) ? -99 : o.t;
        const q = P(pts[i].v, 1.004); if (q[3] || q[2] <= 0) continue;
        if (!i || L.passed[i] != null) {
          const s = 3.2 * kk; ctx.globalAlpha = W * 0.95; ctx.fillStyle = '#020a10'; ctx.strokeStyle = col; ctx.lineWidth = 1.4;
          ctx.beginPath(); ctx.moveTo(q[0], q[1] - s); ctx.lineTo(q[0] + s, q[1]); ctx.lineTo(q[0], q[1] + s); ctx.lineTo(q[0] - s, q[1]); ctx.closePath(); ctx.fill(); ctx.stroke();
        }
        if (i && L.passed[i] != null && L.passed[i] > -99) ping(ctx, q[0], q[1], col, o.t - L.passed[i], o.k * (i === pts.length - 1 ? 1.5 : 1), W);
      }
      // rota pronta: luzes percorrem o caminho de tempos em tempos
      if (prog >= 1) {
        const u = ((o.t * 0.16 + L.scene * 0.37) % 1.25) * L.tot;
        if (u < L.tot) {
          const pos = (uu) => { uu = Math.max(0, uu); let i = 0; while (i < L.legs.length - 1 && L.cum[i + 1] < uu) i++; const tt = (uu - L.cum[i]) / L.legs[i]; return P(slerp(pts[i].v, pts[i + 1].v, tt), lift(tt)); };
          comet(ctx, (x) => pos(x * L.tot), u / L.tot, 0.06, col, 2.3 * kk, W * 0.85 * Math.sin(Math.PI * u / L.tot));
        }
      }
      if (head) {
        const ll = vecLLg(head.v); L.head = ll;
        if (!head.q[3] && (prog < 1 || !pronto(L))) {
          const emoji = VEHICLE[L.a.vehicle];
          glowDot(ctx, head.q[0], head.q[1], col, emoji ? 5 : 3.2, W * (emoji ? 0.55 : 1));
          ctx.globalAlpha = W;
          if (emoji) {
            const bob = air ? 0 : Math.sin(o.t * 3.1) * 1.2 * kk;   // balança de leve (barco no mar, carro na estrada)
            ctx.font = `${Math.round(Math.min(24, 17 * Math.max(0.9, o.k)))}px "Segoe UI Emoji","Apple Color Emoji","Noto Color Emoji",sans-serif`;
            ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
            ctx.fillText(emoji, head.q[0], head.q[1] + bob); ctx.textAlign = 'start'; ctx.textBaseline = 'alphabetic';
          }
          // hodômetro: os quilômetros percorridos, embaixo do veículo
          if (!pronto(L) && prog > 0.02) {
            if (prog >= 1 && L.endT == null) L.endT = o.t;
            const oa = prog < 1 ? 1 : 1 - clamp01((o.t - L.endT - 2.2) / 0.8);
            if (oa > 0) {
              const txt = fmtKm(prog * L.tot * 6371), hx0 = head.q[0], hy0 = head.q[1] + 16 * kk, wa = W * oa;
              o.later.push(() => {
                ctx.font = "600 10px 'Share Tech Mono', monospace"; const tw = ctx.measureText(txt).width + 10;
                ctx.globalAlpha = wa * 0.8; ctx.fillStyle = 'rgba(2,8,14,.85)'; ctx.fillRect(hx0 - tw / 2, hy0, tw, 14);
                ctx.globalAlpha = wa; ctx.fillStyle = col; ctx.fillRect(hx0 - tw / 2, hy0 + 13, tw * prog, 1.5);
                ctx.fillStyle = '#fff'; ctx.textAlign = 'center'; ctx.fillText(txt, hx0, hy0 + 10.5); ctx.textAlign = 'start';
              });
            }
          }
        }
      }
    },
    // PAÍSES: cada um entra "escaneado" por uma faixa de luz, a divisa acende e o valor sobe contando
    countries(ctx, P, L, age, W, o) {
      const col = hx(hcol(L.a.color)), vals = L.a.items.map(i => i[1]).filter(v => v != null), mx = Math.max(1, ...vals), few = L.a.items.length <= 6;
      L.a.items.forEach(([a3, val], j) => {
        const c = S.countries[a3]; if (!c) return;
        const fa = age - j * 0.09, a = W * clamp01(fa / 0.7);
        if (a <= 0) return;
        const strength = (val != null ? 0.18 + 0.42 * (val / mx) : 0.32) * (1 + 0.12 * Math.sin(o.t * 1.5 + j * 1.3));   // respira de leve
        const q = P(c.v, 1.004);
        if (c.rv.length) {
          ctx.beginPath();
          if (polyPath(ctx, P, c.rv, o.half, o.RR)) {
            ctx.globalAlpha = a * strength; ctx.fillStyle = col; ctx.fill('evenodd');
            ctx.globalAlpha = a * 0.95; ctx.strokeStyle = col; ctx.lineWidth = 1.4; ctx.lineJoin = 'round'; ctx.stroke();
            if (fa < 1.3) {   // a borda acende quando o país entra
              ctx.globalAlpha = W * (1 - fa / 1.3) * 0.5; ctx.lineWidth = 6; ctx.stroke();
              ctx.strokeStyle = '#fff'; ctx.globalAlpha = W * (1 - fa / 1.3) * 0.8; ctx.lineWidth = 1.2; ctx.stroke();
            } else if (few && !liteOn) {   // depois, uma luz fica correndo pela divisa
              ctx.setLineDash([24, 560]); ctx.lineDashOffset = -o.t * 85 - j * 150; ctx.lineCap = 'round';
              ctx.strokeStyle = '#fff'; ctx.globalAlpha = a * 0.75; ctx.lineWidth = 1.7; ctx.stroke(); ctx.setLineDash([]); ctx.lineCap = 'butt';
            }
            ctx.lineJoin = 'miter';
          }
          if (fa < 1.3 && q[2] > -0.3) sweep(ctx, P, c.rv, o, q, rhoOf(c), clamp01((fa - 0.05) / 1.15), col, W);
        }
        if (q[2] > 0.15) {
          ctx.globalAlpha = a;
          if (!c.rv.length) { ctx.fillStyle = col; ctx.beginPath(); ctx.arc(q[0], q[1], 4, 0, Math.PI * 2); ctx.fill(); }
          if ((L.a.items.length <= 12 || val != null) && !o.barA3.has(a3)) label(ctx, q[0], q[1], c.name.toUpperCase().slice(0, 22), col, o, val != null ? fmtV(val * eOut((fa - 0.3) / 1.3)) : null);
        }
      });
    },
    // REGIÃO / RIO: a área é escaneada e fica com o contorno tracejado andando; o rio corre da nascente à foz
    shape(ctx, P, L, age, W, o) {
      const r = S.regions[L.a.at]; if (!r) return;
      const col = hx(hcol(L.a.color)), q = P(r.v, 1.004);
      if (r.rv && r.rv.length) {
        const a = W * clamp01(age / 0.9);
        ctx.beginPath();
        if (polyPath(ctx, P, r.rv, o.half, o.RR)) {
          ctx.globalAlpha = a * 0.3 * (1 + 0.12 * Math.sin(o.t * 1.4)); ctx.fillStyle = col; ctx.fill('evenodd');
          if (age < 1.4) { ctx.strokeStyle = '#fff'; ctx.lineJoin = 'round'; ctx.globalAlpha = W * (1 - age / 1.4) * 0.7; ctx.lineWidth = 2.4; ctx.stroke(); ctx.lineJoin = 'miter'; }
          ctx.globalAlpha = a; ctx.strokeStyle = col; ctx.lineWidth = 1.4; ctx.setLineDash([5, 3]); ctx.lineDashOffset = -o.t * 9; ctx.stroke(); ctx.setLineDash([]);
        }
        if (age < 1.5 && q[2] > -0.3) sweep(ctx, P, r.rv, o, q, rhoOf(r), clamp01((age - 0.05) / 1.3), col, W);
      }
      if (r.lv && r.lv.length) {   // rio: desenha do começo ao fim; depois a água fica correndo
        const grow = pronto(L) ? 1 : easeIO(clamp01(age / 2.4)), kk = kOf(o);
        r.lv.forEach((line, li) => {
          const n = Math.ceil(line.length * grow), pp = [];
          for (let i = 0; i < n; i++) { const qq = P(line[i], 1.003); pp.push(qq[2] < 0.01 ? null : qq); }
          neon(ctx, splitSegs(pp), col, 2.4, W);
          const hd = pp[pp.length - 1]; if (grow < 1 && hd) glowDot(ctx, hd[0], hd[1], col, 3, W);
          if (grow >= 1 && li < 3 && line.length > 4 && !liteOn) {
            const at = (u) => { const f = clamp01(u) * (line.length - 1), i = Math.min(line.length - 2, Math.floor(f)), k2 = f - i, A = line[i], B = line[i + 1];
              const qq = P([A[0] + (B[0] - A[0]) * k2, A[1] + (B[1] - A[1]) * k2, A[2] + (B[2] - A[2]) * k2], 1.003); if (qq[2] < 0.01) qq[3] = true; return qq; };
            for (let i = 0; i < 2; i++) { const u = (o.t * 0.11 + i / 2 + li * 0.23) % 1; comet(ctx, at, u, 0.07, '#ffffff', 1.5 * kk, W * 0.8 * Math.sin(Math.PI * u)); }
          }
        });
      }
      if (q[2] > 0.15) { ctx.globalAlpha = W * clamp01(age / 1.2); label(ctx, q[0], q[1], r.name.toUpperCase().slice(0, 26), col, o); }
    },
    // COMPARAÇÃO: o país se solta, cruza o globo e pousa sobre o outro em tamanho real
    compare(ctx, P, L, age, W, o) {
      const A = S.countries[L.a.items[0]]; if (!A || !A.rv.length) return;
      const colA = hx(hcol(L.a.color)), cols = ['#ff9a3c', '#b98bff'];
      const st = (k) => (S.compare || []).find(c => c.a3 === k) || {};
      const sA = st(L.a.items[0]), fa = clamp01(age / 0.7);
      ctx.beginPath();
      if (polyPath(ctx, P, A.rv, o.half, o.RR)) {
        ctx.globalAlpha = W * fa * 0.2; ctx.fillStyle = colA; ctx.fill('evenodd');
        ctx.globalAlpha = W * fa; ctx.strokeStyle = colA; ctx.lineWidth = 1.6; ctx.lineJoin = 'round'; ctx.stroke(); ctx.lineJoin = 'miter';
      }
      L.mv = L.mv || {};
      L.a.items.slice(1).forEach((b3, j) => {
        const B = S.countries[b3]; if (!B || !B.rv.length) return;
        const col = cols[j % 2], sB = st(b3);
        if (!L.mv[b3]) { const ax = [B.v[1] * A.v[2] - B.v[2] * A.v[1], B.v[2] * A.v[0] - B.v[0] * A.v[2], B.v[0] * A.v[1] - B.v[1] * A.v[0]];
          L.mv[b3] = { k: Math.hypot(...ax) > 1e-6 ? norm3(ax) : [0, 1, 0], ang: angle(B.v, A.v) }; }
        const mv = L.mv[b3], start = 0.9 + j * 0.5, dur = 2.6;
        const t = L.born === -999 ? 1 : easeIO(clamp01((age - start) / dur)), fb = clamp01((age - j * 0.3) / 0.7);
        // o país no lugar original fica como "sombra" tracejada
        ctx.beginPath();
        if (polyPath(ctx, P, B.rv, o.half, o.RR)) {
          ctx.globalAlpha = W * fb * (t > 0 ? 0.08 : 0.22); ctx.fillStyle = col; ctx.fill('evenodd');
          ctx.globalAlpha = W * fb * 0.6; ctx.strokeStyle = col; ctx.lineWidth = 1.1; ctx.setLineDash([4, 3]); ctx.stroke(); ctx.setLineDash([]);
        }
        if (t <= 0) { const q = P(B.v, 1.004); if (q[2] > 0.1) { ctx.globalAlpha = W * fb; label(ctx, q[0], q[1], B.name.toUpperCase().slice(0, 22), col, o, sB.area ? fmtArea(sB.area) : null); } return; }
        // rastro: contornos mais fracos alguns passos atrás
        // gira pelo globo e corrige o giro para o norte continuar para cima (como num mapa)
        const ghost = (tt) => {
          const c = rot3(B.v, mv.k, mv.ang * tt), NP = geo(90, 0);
          const tn = (v, x) => { const d = NP[0] * v[0] + NP[1] * v[1] + NP[2] * v[2]; return norm3([NP[0] - d * v[0], NP[1] - d * v[1], NP[2] - d * v[2]]); };
          const n0 = rot3(tn(B.v), mv.k, mv.ang * tt), n1 = tn(c);
          const cr = [n0[1] * n1[2] - n0[2] * n1[1], n0[2] * n1[0] - n0[0] * n1[2], n0[0] * n1[1] - n0[1] * n1[0]];
          const phi = Math.atan2(cr[0] * c[0] + cr[1] * c[1] + cr[2] * c[2], n0[0] * n1[0] + n0[1] * n1[1] + n0[2] * n1[2]);
          return B.rv.map(r => r.map(v => rot3(rot3(v, mv.k, mv.ang * tt), c, phi)));
        };
        if (t < 1 && !liteOn) for (const back of [0.12, 0.06]) {
          const tb = Math.max(0, t - back); ctx.beginPath();
          if (polyPath(ctx, P, ghost(tb), o.half, o.RR, 1.01)) { ctx.globalAlpha = W * 0.18 * (1 - back * 5); ctx.strokeStyle = col; ctx.lineWidth = 1; ctx.stroke(); }
        }
        // a cópia em tamanho real, levantada do chão enquanto viaja
        const lift = 1.004 + 0.035 * Math.sin(Math.PI * t), rings = ghost(t);
        ctx.beginPath();
        if (polyPath(ctx, P, rings, o.half, o.RR, lift)) {
          ctx.globalAlpha = W * (0.3 + 0.1 * Math.sin(o.t * 3)); ctx.fillStyle = col; ctx.fill('evenodd');
          ctx.lineJoin = 'round'; ctx.strokeStyle = col;
          if (!liteOn) { ctx.globalAlpha = W * 0.25; ctx.lineWidth = 5; ctx.stroke(); }
          ctx.globalAlpha = W; ctx.lineWidth = 1.8; ctx.stroke();
          ctx.strokeStyle = '#fff'; ctx.globalAlpha = W * 0.6; ctx.lineWidth = 0.7; ctx.stroke(); ctx.lineJoin = 'miter';
        }
        if (t >= 1) {
          if (L.landed == null) L.landed = L.born === -999 ? -99 : o.t;
          const qa = P(A.v, 1.004); if (!qa[3] && qa[2] > 0) ping(ctx, qa[0], qa[1], col, o.t - L.landed, o.k * 2, W);
          const gc = rot3(B.v, mv.k, mv.ang), q = P(gc, lift);   // (o centro não muda com a correção do norte)
          if (q[2] > 0.1 && sA.area && sB.area) {
            const r = sA.area / sB.area;
            ctx.globalAlpha = W; label(ctx, q[0], q[1], B.name.toUpperCase().slice(0, 18) + ' · TAMANHO REAL', col, o,
              r >= 1 ? fmtX(r) + ' MENOR QUE ' + (A.name || '').toUpperCase().slice(0, 16) : fmtX(1 / r) + ' MAIOR QUE ' + (A.name || '').toUpperCase().slice(0, 16));
          }
        }
      });
      const qa = P(A.v, 1.004);
      if (qa[2] > 0.15) { ctx.globalAlpha = W * fa; label(ctx, qa[0], qa[1] - 4, (A.name || '').toUpperCase().slice(0, 22), colA, o, sA.area ? fmtArea(sA.area) : null); }
    },
    // COLUNAS: torres de luz que sobem com impulso, com o valor contando, anel na base e faísca subindo
    bars(ctx, P, L, age, W, o) {
      const col = hx(hcol(L.a.color || 'cyan')), mx = Math.max(...L.a.items.map(i => i[1]), 1e-9), kk = kOf(o);
      const items = L.a.items.map((it, j) => ({ it, j, p: S.P[it[0]] })).filter(x => x.p);
      items.sort((a, b) => P(a.p.v)[2] - P(b.p.v)[2]);   // de trás para frente
      L.top = L.top || {};
      items.forEach(({ it, j, p }) => {
        const la = age - j * 0.12, g0 = clamp01(la / 1.15), grow = pronto(L) ? 1 : easeBackOut(g0, 1.15);
        if (g0 <= 0) return;
        const hgt = (0.06 + 0.4 * (it[1] / mx)) * Math.min(1, 300 / Math.max(1, o.RR));   // de perto, colunas mais baixas (não saem da tela)
        const b = P(p.v, 1.002), tp = P(p.v, 1.002 + hgt * grow);
        if (b[2] < -0.05 || tp[3]) return;
        const vis = W * Math.min(1, b[2] * 3 + 0.4), F = frOf(L, it[0], p.v), w = Math.max(3, 6 * o.k);
        // base: anel no chão + onda quando a coluna nasce
        ringStroke(ctx, P, p.v, F, 6.5 * kk / o.RR, col, 1.1, vis * 0.7);
        if (la < 1.3 && !pronto(L)) ringStroke(ctx, P, p.v, F, (6 + 24 * eOut(la / 1.3)) * kk / o.RR, col, 1.6 * (1 - la / 1.3) + 0.3, vis * (1 - la / 1.3));
        // corpo: halo largo + núcleo com degradê + fio branco
        const g = ctx.createLinearGradient(b[0], b[1], tp[0], tp[1]);
        g.addColorStop(0, hexA(col, 0.22)); g.addColorStop(1, hexA(col, 1));
        ctx.strokeStyle = g; ctx.lineCap = 'round';
        if (!liteOn) { ctx.globalAlpha = vis * 0.22; ctx.lineWidth = w * 2.6; ctx.beginPath(); ctx.moveTo(b[0], b[1]); ctx.lineTo(tp[0], tp[1]); ctx.stroke(); }
        ctx.globalAlpha = vis; ctx.lineWidth = w; ctx.beginPath(); ctx.moveTo(b[0], b[1]); ctx.lineTo(tp[0], tp[1]); ctx.stroke();
        ctx.strokeStyle = '#fff'; ctx.globalAlpha = vis * 0.45; ctx.lineWidth = Math.max(0.8, w * 0.2); ctx.stroke(); ctx.lineCap = 'butt';
        // faísca subindo pela coluna
        if (grow >= 0.99 && !liteOn) {
          const ph = (o.t * 0.45 + j * 0.31) % 1.6;
          if (ph < 1) { const s = P(p.v, 1.002 + hgt * ph); ctx.globalAlpha = vis * Math.sin(Math.PI * ph); ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(s[0], s[1], w * 0.42, 0, Math.PI * 2); ctx.fill(); }
        }
        // topo: brilho + clarão quando termina de subir
        if (g0 >= 1 && L.top[j] == null) L.top[j] = pronto(L) ? -99 : o.t;
        ctx.fillStyle = col; ctx.globalAlpha = vis * 0.35; ctx.beginPath(); ctx.arc(tp[0], tp[1], 6.5 * kk, 0, Math.PI * 2); ctx.fill();
        ctx.fillStyle = '#fff'; ctx.globalAlpha = vis; ctx.beginPath(); ctx.arc(tp[0], tp[1], 2.6 * kk, 0, Math.PI * 2); ctx.fill();
        if (L.top[j] != null && L.top[j] > -99) ping(ctx, tp[0], tp[1], col, o.t - L.top[j], o.k * 0.7, vis);
        if (grow > 0.5) { ctx.globalAlpha = vis; label(ctx, tp[0], tp[1], (p.name || '').toUpperCase().slice(0, 18), col, o, fmtV(it[1] * (pronto(L) ? 1 : eOut(la / 1.5))) + (L.a.unit ? ' ' + L.a.unit.toUpperCase() : '')); }
      });
    },
    // CALOR: manchas deitadas no chão (achatam perto da borda do globo), respirando, com curvas de nível
    heat(ctx, P, L, age, W, o) {
      const col = hx(hcol(L.a.color || 'red')), mx = Math.max(...L.a.items.map(i => i[1]), 1e-9);
      ctx.globalCompositeOperation = 'lighter';
      L.a.items.forEach(([id, v], j) => {
        const p = S.P[id]; if (!p) return;
        const q = P(p.v, 1.003); if (q[2] < 0.02) return;
        const la = age - j * 0.08, a = W * clamp01(la / 0.9) * Math.min(1, q[2] * 3);
        if (a <= 0) return;
        const g0 = pronto(L) ? 1 : easeBackOut(clamp01(la / 1.1), 1.4);
        const r = Math.min(160, o.RR * (0.1 + 0.26 * (v / mx))) * (1 + 0.07 * Math.sin(o.t * 2 + j)) * Math.max(0.05, g0);
        const g = ctx.createRadialGradient(0, 0, 0, 0, 0, r);
        g.addColorStop(0, hexA(col, 0.95 * a)); g.addColorStop(0.12, hexA('#ffffff', 0.35 * a)); g.addColorStop(0.35, hexA(col, 0.55 * a)); g.addColorStop(0.7, hexA(col, 0.16 * a)); g.addColorStop(1, 'rgba(0,0,0,0)');
        // deita a mancha no chão: achata na direção do centro do globo conforme ela vai para a borda
        ctx.save(); ctx.translate(q[0], q[1]); ctx.rotate(Math.atan2(q[1] - o.half, q[0] - o.half)); ctx.scale(Math.max(0.3, q[2]), 1);
        ctx.globalAlpha = 1; ctx.fillStyle = g; ctx.beginPath(); ctx.arc(0, 0, r, 0, Math.PI * 2); ctx.fill();
        if (!liteOn) for (let i = 0; i < 2; i++) {   // curvas de nível se abrindo devagar
          const ph = (o.t * 0.22 + i / 2 + j * 0.17) % 1;
          ctx.strokeStyle = col; ctx.lineWidth = 1; ctx.globalAlpha = a * 0.5 * Math.sin(Math.PI * ph); ctx.beginPath(); ctx.arc(0, 0, r * (0.25 + 0.6 * ph), 0, Math.PI * 2); ctx.stroke();
        }
        ctx.restore();
      });
      ctx.globalCompositeOperation = 'source-over';
    },
    // RAIO: o círculo abre com impulso, com ondas saindo do centro, marcas de régua e os km contando
    radius(ctx, P, L, age, W, o) {
      const p = S.P[L.a.at]; if (!p) return;
      const col = hx(hcol(L.a.color || 'orange')), ang = L.a.km / 6371, grow = pronto(L) ? 1 : easeBackOut(clamp01(age / 1.1), 1.2), F = frOf(L, 'c', p.v), kk = kOf(o);
      const ring = Array.from({ length: 73 }, (_, i) => around(p.v, F, ang * grow, i / 72 * Math.PI * 2));
      ctx.beginPath();
      if (polyPath(ctx, P, [ring], o.half, o.RR, 1.003)) {
        ctx.globalAlpha = W * 0.16; ctx.fillStyle = col; ctx.fill();
        if (!liteOn) { ctx.globalAlpha = W * 0.22; ctx.strokeStyle = col; ctx.lineWidth = 5; ctx.stroke(); }
        ctx.globalAlpha = W; ctx.strokeStyle = col; ctx.lineWidth = 1.5; ctx.setLineDash([6, 4]); ctx.lineDashOffset = -o.t * 12; ctx.stroke(); ctx.setLineDash([]);
      }
      // ondas saindo do centro até a borda
      for (let i = 0, n = liteOn ? 1 : 2; i < n; i++) { const ph = (o.t * 0.3 + i / n) % 1; ringStroke(ctx, P, p.v, F, ang * grow * ph, col, 1, W * 0.5 * Math.sin(Math.PI * ph)); }
      // marcas de régua a cada 30° na borda
      if (!liteOn) {
        ctx.strokeStyle = col; ctx.lineWidth = 1.2; ctx.globalAlpha = W * 0.9; ctx.beginPath();
        for (let i = 0; i < 12; i++) {
          const th = i / 12 * Math.PI * 2, a0 = P(around(p.v, F, ang * grow * (i % 3 ? 0.95 : 0.9), th), 1.003), a1 = P(around(p.v, F, ang * grow, th), 1.003);
          if (a0[2] > 0.01 && a1[2] > 0.01) { ctx.moveTo(a0[0], a0[1]); ctx.lineTo(a1[0], a1[1]); }
        }
        ctx.stroke();
      }
      const q = P(p.v, 1.004);
      if (q[2] > 0) {
        ctx.globalAlpha = W; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(q[0], q[1], 2.4 * kk, 0, Math.PI * 2); ctx.fill();
        if (grow > 0.5) label(ctx, q[0], q[1], (L.a.label || p.name || '').toUpperCase().slice(0, 26), col, o, fmtKm(L.a.km * (pronto(L) ? 1 : eOut(age / 1.4))));
      }
    },

    // ===================== ANIMAÇÕES NOVAS =====================
    // ONDA DE CHOQUE: frentes de onda de verdade (em km) varrendo o chão, tremendo, com a marca do alcance
    shock(ctx, P, L, age, W, o) {
      const p = S.P[L.a.at]; if (!p) return;
      const q = P(p.v, 1.004), col = hx(hcol(L.a.color || 'red')), ang = L.a.km / 6371, F = frOf(L, 'c', p.v), kk = kOf(o), N = liteOn ? 36 : 72;
      const front = (rad, wob, ph0) => { const pts = []; for (let i = 0; i <= N; i++) { const th = i / N * Math.PI * 2, qq = P(around(p.v, F, rad * (1 + wob * Math.sin(th * 9 + ph0) + wob * 0.6 * Math.sin(th * 4 - ph0 * 0.7)), th), 1.003); pts.push(qq[2] < 0.01 ? null : qq); } return splitSegs(pts); };
      // chão "queimado": o alcance máximo fica marcado
      const reach = pronto(L) ? 1 : eOut(age / 1.6);
      const ring = Array.from({ length: 61 }, (_, i) => around(p.v, F, ang * reach, i / 60 * Math.PI * 2));
      ctx.beginPath();
      if (polyPath(ctx, P, [ring], o.half, o.RR, 1.003)) {
        ctx.globalAlpha = W * 0.1; ctx.fillStyle = col; ctx.fill();
        ctx.globalAlpha = W * 0.55; ctx.strokeStyle = col; ctx.lineWidth = 1; ctx.setLineDash([3, 5]); ctx.stroke(); ctx.setLineDash([]);
      }
      // frentes de onda: nascem no centro uma atrás da outra e perdem força até a borda
      const n = liteOn ? 2 : 3, T = 2.4;
      for (let i = 0; i < n; i++) {
        const ph = ((pronto(L) ? o.t : age) / T + i / n) % 1; if (!pronto(L) && age < ph * T - 0.01) continue;
        const e = eOut(ph), a = W * Math.pow(1 - ph, 1.4), segs = front(ang * e, 0.018 * (1 - ph), o.t * 6 + i * 2);
        neon(ctx, segs, col, 3.2 * (1 - ph) + 0.8, a);
        if (!liteOn) { neonPath(ctx, front(ang * e * 0.9, 0.012, o.t * 5 + i)); ctx.strokeStyle = col; ctx.lineWidth = 5; ctx.globalAlpha = a * 0.16; ctx.stroke(); }
      }
      if (q[2] > 0) {
        if (age < 1.3) flash(ctx, q[0], q[1], col, Math.min(140, 30 * kk + ang * o.RR * 0.5) * (0.5 + 0.5 * eOut(age / 0.25)), W * (1 - age / 1.3));
        const beat = Math.pow(Math.max(0, Math.sin(o.t * 5)), 4);
        ctx.globalAlpha = W; ctx.fillStyle = col; ctx.beginPath(); ctx.arc(q[0], q[1], (3.2 + 1.5 * beat) * kk, 0, Math.PI * 2); ctx.fill();
        ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(q[0], q[1], 1.5 * kk, 0, Math.PI * 2); ctx.fill();
        if (age > 0.5) label(ctx, q[0], q[1], (L.a.label || p.name || 'ONDA DE CHOQUE').toUpperCase().slice(0, 26), col, o, 'ALCANCE ' + fmtKm(L.a.km * reach));
      }
    },
    // CONEXÕES: uma rede saindo de um centro; os fios se esticam um a um e ficam com dados trafegando
    links(ctx, P, L, age, W, o) {
      const ps = L.a.path.map(id => S.P[id]); if (!ps[0]) return;
      const col = hx(hcol(L.a.color || 'cyan')), kk = kOf(o), N = liteOn ? 20 : 34, hub = ps[0];
      const pairs = [];
      if (L.a.mesh) { for (let i = 0; i < ps.length; i++) { const A = ps[i], B = ps[(i + 1) % ps.length]; if (A && B && A !== B && (ps.length > 2 || !i)) pairs.push([A, B, L.a.path[(i + 1) % ps.length]]); } }
      else for (let i = 1; i < ps.length; i++) if (ps[i]) pairs.push([hub, ps[i], L.a.path[i]]);
      L.ld = L.ld || {};
      pairs.forEach(([A, B, id], j) => {
        const om = angle(A.v, B.v); if (om < 1e-4) return;
        const h = 0.02 + Math.min(0.15, om * 0.1), la = age - 0.3 - j * 0.2, grow = pronto(L) ? 1 : easeIO(clamp01(la / (0.8 + om * 0.4)));
        if (grow <= 0) return;
        const at = arcOf(P, A.v, B.v, h), pts = [];
        let head = null;
        for (let i = 0; i <= N * grow; i++) { head = at(i / N); pts.push(head[3] ? null : head); }
        if (grow < 1) { head = at(grow); pts.push(head[3] ? null : head); }
        neon(ctx, splitSegs(pts), col, 1.3, W * 0.72);
        const qb = P(B.v, 1.004), okB = !qb[3] && qb[2] > 0;
        if (grow < 1) { if (head && !head[3]) glowDot(ctx, head[0], head[1], col, 2.6, W); return; }
        if (L.ld[j] == null) L.ld[j] = pronto(L) ? -99 : o.t;
        // pacotes de dados indo (e alguns voltando)
        const sp = 0.34 / (0.55 + om * 0.6), nP = liteOn ? 1 : 2;
        for (let i = 0; i < nP; i++) {
          const u0 = (o.t * sp + j * 0.29 + i / nP) % 1, back = (j + i) % 3 === 2, u = back ? 1 - u0 : u0;
          comet(ctx, back ? (x) => at(1 - x) : at, u0, 0.1, back ? '#ffffff' : col, 1.8 * kk, W * 0.9 * Math.sin(Math.PI * u0));
          if (okB && !back && u > 0.88) ringStroke(ctx, P, B.v, frOf(L, id, B.v), (5 + (u - 0.88) / 0.12 * 14) * kk / o.RR, col, 1.2, W * (1 - (u - 0.88) / 0.12));
        }
        if (okB) {
          ping(ctx, qb[0], qb[1], col, o.t - L.ld[j], o.k * 0.8, W);
          ctx.globalAlpha = W * 0.35; ctx.fillStyle = col; ctx.beginPath(); ctx.arc(qb[0], qb[1], 5 * kk, 0, Math.PI * 2); ctx.fill();
          ctx.globalAlpha = W; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(qb[0], qb[1], 2.2 * kk, 0, Math.PI * 2); ctx.fill();
          if (pairs.length <= 9) label(ctx, qb[0], qb[1], (B.name || '').toUpperCase().slice(0, 22), col, o);
        }
      });
      // o centro da rede: dois anéis tracejados girando ao contrário
      const qh = P(hub.v, 1.004);
      if (qh[2] > 0 && !L.a.mesh) {
        const F = frOf(L, 'hub', hub.v), g = pronto(L) ? 1 : easeBackOut(clamp01(age / 0.7), 1.6);
        ctx.strokeStyle = col; ctx.lineWidth = 1.5;
        neonPath(ctx, gRing(P, hub.v, F, 11 * kk * g / o.RR, 1.003, 36, o.t * 0.9)); ctx.setLineDash([7, 5]); ctx.globalAlpha = W * 0.95; ctx.stroke();
        neonPath(ctx, gRing(P, hub.v, F, 17 * kk * g / o.RR, 1.003, 36, -o.t * 0.6)); ctx.setLineDash([2, 6]); ctx.globalAlpha = W * 0.7; ctx.stroke(); ctx.setLineDash([]);
        if (!liteOn) flash(ctx, qh[0], qh[1], col, 14 * kk, W * (0.45 + 0.2 * Math.sin(o.t * 3)));
        ctx.globalAlpha = W; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(qh[0], qh[1], 3 * kk * g, 0, Math.PI * 2); ctx.fill();
        label(ctx, qh[0], qh[1], (hub.name || '').toUpperCase().slice(0, 22), col, o, pairs.length + (pairs.length === 1 ? ' CONEXÃO' : ' CONEXÕES'));
      } else if (qh[2] > 0 && L.a.mesh) {
        ctx.globalAlpha = W; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(qh[0], qh[1], 2.2 * kk, 0, Math.PI * 2); ctx.fill();
      }
    },
    // CONTADOR: um número grande subindo em cima do lugar, com um medidor no chão que se completa junto
    count(ctx, P, L, age, W, o) {
      const p = S.P[L.a.at]; if (!p) return;
      const q = P(p.v, 1.004); if (q[2] < 0.02) return;
      const col = hx(hcol(L.a.color)), kk = kOf(o), F = frOf(L, 'c', p.v), vis = W * Math.min(1, q[2] * 4);
      const u = pronto(L) ? 1 : eOut((age - 0.45) / 2.6), R = 20 * kk / o.RR, g = pronto(L) ? 1 : easeBackOut(clamp01(age / 0.6), 1.5);
      // medidor no chão
      ringStroke(ctx, P, p.v, F, R * g, col, 1, vis * 0.3);
      ringStroke(ctx, P, p.v, F, R * g * 0.62, col, 1, vis * 0.2);
      if (u > 0) { neonPath(ctx, gRing(P, p.v, F, R * g, 1.003, 44, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * u)); ctx.lineCap = 'round'; ctx.strokeStyle = col; ctx.lineWidth = 3; ctx.globalAlpha = vis; ctx.stroke(); ctx.strokeStyle = '#fff'; ctx.lineWidth = 1; ctx.globalAlpha = vis * 0.7; ctx.stroke(); ctx.lineCap = 'butt'; }
      if (u >= 1 && L.done == null) L.done = pronto(L) ? -99 : o.t;
      if (L.done != null && L.done > -99) { const d = o.t - L.done; if (d < 1.2) ringStroke(ctx, P, p.v, F, R * (1 + 1.6 * eOut(d / 1.2)), '#ffffff', 2 * (1 - d / 1.2) + 0.3, vis * (1 - d / 1.2)); }
      ctx.globalAlpha = vis; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(q[0], q[1], 2.4 * kk, 0, Math.PI * 2); ctx.fill();
      // haste até o painel
      const tp = P(p.v, 1.004 + 44 * kk * g / o.RR);
      beam(ctx, q, [tp[0], tp[1] - 6], col, 1.4, vis * 0.9);
      const txt = fmtCount(L.a.value * u, L.a.value), unit = (L.a.unit || '').toUpperCase(), top = (L.a.label || p.name || '').toUpperCase().slice(0, 30);
      const fs = Math.round(Math.min(26, 19 * kk)), open = pronto(L) ? 1 : easeIO(clamp01((age - 0.15) / 0.4)), fin = L.done != null && L.done > -99 ? clamp01(1 - (o.t - L.done) / 0.7) : 0;
      ctx.font = `700 ${fs}px 'Share Tech Mono', monospace`; const wN = ctx.measureText(fmtCount(L.a.value, L.a.value)).width;
      ctx.font = "10px 'Share Tech Mono', monospace"; const w = Math.max(wN, ctx.measureText(top).width, ctx.measureText(unit).width) + 22, h = fs + (unit ? 34 : 22);
      let bx = tp[0] - w / 2, by = tp[1] - h - 6;
      if (o.view) { bx = Math.max(o.view[0], Math.min(o.view[2] - w, bx)); by = Math.max(o.view[1], Math.min(o.view[3] - h, by)); }
      o.labels.push([bx, by, w, h]);
      if (open > 0) o.later.push(() => {
        const ww = w * open, x0 = bx + (w - ww) / 2;
        ctx.globalAlpha = vis * 0.88; ctx.fillStyle = 'rgba(2,8,14,.86)'; ctx.fillRect(x0, by, ww, h);
        ctx.globalAlpha = vis; ctx.strokeStyle = col; ctx.lineWidth = 1; ctx.strokeRect(x0 + .5, by + .5, ww - 1, h - 1);
        ctx.fillStyle = col; ctx.fillRect(x0, by, ww, 2);
        const c = 7; ctx.lineWidth = 2; ctx.beginPath();   // cantos reforçados
        ctx.moveTo(x0, by + h - c); ctx.lineTo(x0, by + h); ctx.lineTo(x0 + c, by + h); ctx.moveTo(x0 + ww - c, by + h); ctx.lineTo(x0 + ww, by + h); ctx.lineTo(x0 + ww, by + h - c); ctx.stroke();
        if (open < 1) return;
        ctx.textAlign = 'center';
        ctx.font = "10px 'Share Tech Mono', monospace"; ctx.fillStyle = col; ctx.globalAlpha = vis * 0.95; ctx.fillText(top, bx + w / 2, by + 14);
        ctx.font = `700 ${fs}px 'Share Tech Mono', monospace`;
        if (!liteOn) { ctx.fillStyle = col; ctx.globalAlpha = vis * (0.35 + 0.5 * fin); ctx.fillText(txt, bx + w / 2 + 0.8, by + 18 + fs * 0.86 + 0.8); }
        ctx.fillStyle = '#fff'; ctx.globalAlpha = vis; ctx.fillText(txt, bx + w / 2, by + 18 + fs * 0.86);
        if (unit) { ctx.font = "10px 'Share Tech Mono', monospace"; ctx.fillStyle = col; ctx.globalAlpha = vis * 0.9; ctx.fillText(unit, bx + w / 2, by + h - 7); }
        // barrinha de progresso embaixo do número
        ctx.globalAlpha = vis * 0.9; ctx.fillStyle = col; ctx.fillRect(bx + 8, by + h - 3, (w - 16) * u, 1.5);
        ctx.textAlign = 'start';
      });
    },
    // HOLOFOTE: o resto do planeta escurece, o país acende, é escaneado e ganha uma moldura de mira
    spotlight(ctx, P, L, age, W, o) {
      const c = S.countries[L.a.at] || S.regions[L.a.at]; if (!c || !c.rv || !c.rv.length) return;
      const col = hx(hcol(L.a.color)), a = W * smooth01(clamp01(age / 0.9)), q = P(c.v, 1.004);
      // véu escuro em tudo, menos no país
      ctx.beginPath(); ctx.arc(o.half, o.half, o.RR * 1.012, 0, Math.PI * 2);
      polyPath(ctx, P, c.rv, o.half, o.RR);
      ctx.globalAlpha = a * 0.62; ctx.fillStyle = '#01050a'; ctx.fill('evenodd');
      ctx.beginPath();
      if (polyPath(ctx, P, c.rv, o.half, o.RR)) {
        ctx.globalAlpha = a * (0.2 + 0.05 * Math.sin(o.t * 1.6)); ctx.fillStyle = col; ctx.fill('evenodd');
        ctx.lineJoin = 'round'; ctx.strokeStyle = col;
        if (!liteOn) { ctx.globalAlpha = a * 0.16; ctx.lineWidth = 9; ctx.stroke(); ctx.globalAlpha = a * 0.3; ctx.lineWidth = 4.5; ctx.stroke(); }
        ctx.globalAlpha = a; ctx.lineWidth = 1.8; ctx.stroke();
        ctx.strokeStyle = '#fff'; ctx.globalAlpha = a * 0.55; ctx.lineWidth = 0.7; ctx.stroke();
        if (!liteOn) { ctx.setLineDash([30, 430]); ctx.lineDashOffset = -o.t * 110; ctx.lineCap = 'round'; ctx.globalAlpha = a * 0.95; ctx.lineWidth = 2.2; ctx.stroke(); ctx.setLineDash([]); ctx.lineCap = 'butt'; }
        ctx.lineJoin = 'miter';
      }
      // varredura: uma vez quando entra e de novo a cada tantos segundos
      const cyc = pronto(L) ? (o.t % 6) : age < 1.6 ? age : ((age - 1.6) % 6) - 1;
      if (q[2] > -0.3) sweep(ctx, P, c.rv, o, q, rhoOf(c), clamp01((cyc - 0.1) / 1.4), col, a);
      // moldura de mira em volta do país (os quatro cantos fecham sobre ele)
      let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9, nV = 0;
      for (const r of c.rv) for (let i = 0; i < r.length; i += 2) { const s = P(r[i], 1.002); if (s[2] < 0.02) continue; nV++; if (s[0] < x0) x0 = s[0]; if (s[0] > x1) x1 = s[0]; if (s[1] < y0) y0 = s[1]; if (s[1] > y1) y1 = s[1]; }
      if (nV > 2) {
        const e = pronto(L) ? 1 : easeIO(clamp01((age - 0.2) / 0.9)), pad = 10 + 60 * (1 - e), ln = Math.max(10, Math.min(26, (x1 - x0) * 0.12));
        x0 -= pad; y0 -= pad; x1 += pad; y1 += pad;
        ctx.strokeStyle = col; ctx.lineWidth = 2; ctx.globalAlpha = a * e * (0.75 + 0.25 * Math.sin(o.t * 3)); ctx.beginPath();
        for (const [cx, cy, sx, sy] of [[x0, y0, 1, 1], [x1, y0, -1, 1], [x1, y1, -1, -1], [x0, y1, 1, -1]]) { ctx.moveTo(cx, cy + sy * ln); ctx.lineTo(cx, cy); ctx.lineTo(cx + sx * ln, cy); }
        ctx.stroke();
        ctx.lineWidth = 1; ctx.globalAlpha = a * e * 0.5; ctx.beginPath();   // risquinhos no meio de cada lado
        ctx.moveTo((x0 + x1) / 2, y0 - 4); ctx.lineTo((x0 + x1) / 2, y0 + 5); ctx.moveTo((x0 + x1) / 2, y1 - 5); ctx.lineTo((x0 + x1) / 2, y1 + 4);
        ctx.moveTo(x0 - 4, (y0 + y1) / 2); ctx.lineTo(x0 + 5, (y0 + y1) / 2); ctx.moveTo(x1 - 5, (y0 + y1) / 2); ctx.lineTo(x1 + 4, (y0 + y1) / 2); ctx.stroke();
      }
      if (q[2] > 0.1 && age > 0.6) { ctx.globalAlpha = a; label(ctx, q[0], q[1], (c.name || '').toUpperCase().slice(0, 24), col, o, L.a.label ? L.a.label.toUpperCase().slice(0, 34) : 'EM DESTAQUE'); }
    },
    // FLUXOS: correntes de partículas entre lugares; quanto maior o valor, mais grossa e mais cheia a corrente
    flow(ctx, P, L, age, W, o) {
      const col = hx(hcol(L.a.color || 'gold')), mx = Math.max(...L.a.items.map(i => i[2] || 1), 1e-9), kk = kOf(o), N = liteOn ? 20 : 34, org = new Set();
      L.ld = L.ld || {};
      L.a.items.forEach(([ia, ib, v], j) => {
        const A = S.P[ia], B = S.P[ib]; if (!A || !B) return;
        const om = angle(A.v, B.v); if (om < 1e-4) return;
        const f = (v || 1) / mx, h = 0.025 + Math.min(0.17, om * 0.11), la = age - 0.2 - j * 0.3, grow = pronto(L) ? 1 : easeIO(clamp01(la / (1 + om * 0.5)));
        const qa = P(A.v, 1.004);
        if (!org.has(ia) && qa[2] > 0) { org.add(ia); ctx.globalAlpha = W; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(qa[0], qa[1], 2.6 * kk, 0, Math.PI * 2); ctx.fill(); ringStroke(ctx, P, A.v, frOf(L, ia, A.v), (8 + 3 * Math.sin(o.t * 2.4)) * kk / o.RR, col, 1.3, W * 0.8); label(ctx, qa[0], qa[1], (A.name || '').toUpperCase().slice(0, 22), col, o); }
        if (grow <= 0) return;
        const at = arcOf(P, A.v, B.v, h), pts = [], w = 1 + 3.4 * f;
        for (let i = 0; i <= N * grow; i++) { const qq = at(i / N); pts.push(qq[3] ? null : qq); }
        if (grow < 1) { const qq = at(grow); pts.push(qq[3] ? null : qq); }
        const segs = splitSegs(pts);
        // o leito da corrente
        neonPath(ctx, segs); ctx.lineCap = 'round'; ctx.strokeStyle = col; ctx.lineWidth = w * 2.4; ctx.globalAlpha = W * 0.16; ctx.stroke();
        ctx.lineWidth = Math.max(1, w * 0.55); ctx.globalAlpha = W * 0.5; ctx.stroke(); ctx.lineCap = 'butt';
        // as partículas
        const nP = Math.max(2, Math.round((liteOn ? 2 : 3) + (liteOn ? 3 : 7) * f)), sp = 0.3 / (0.55 + om * 0.6);
        ctx.globalCompositeOperation = 'lighter';
        for (let i = 0; i < nP; i++) {
          const u = (o.t * sp * (0.9 + 0.2 * ((i * 7) % 5) / 5) + i / nP + j * 0.17) % 1; if (u > grow) continue;
          const qq = at(u); if (qq[3]) continue;
          const pa = W * Math.pow(Math.sin(Math.PI * u), 0.6), r = (1.1 + w * 0.42) * kk;
          ctx.globalAlpha = pa * 0.45; ctx.fillStyle = col; ctx.beginPath(); ctx.arc(qq[0], qq[1], r * 2.2, 0, Math.PI * 2); ctx.fill();
          ctx.globalAlpha = pa; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(qq[0], qq[1], r * 0.8, 0, Math.PI * 2); ctx.fill();
        }
        ctx.globalCompositeOperation = 'source-over';
        if (grow >= 1) {
          if (L.ld[j] == null) L.ld[j] = pronto(L) ? -99 : o.t;
          const qb = P(B.v, 1.004);
          if (!qb[3] && qb[2] > 0) {
            ping(ctx, qb[0], qb[1], col, o.t - L.ld[j], o.k, W);
            const FB = frOf(L, ib + j, B.v), ph = (o.t * 0.7 + j * 0.3) % 1;
            ringStroke(ctx, P, B.v, FB, (4 + 12 * f + 8 * ph) * kk / o.RR, col, 1.2, W * (1 - ph) * 0.8);   // o destino "recebe"
            ctx.globalAlpha = W * 0.4; ctx.fillStyle = col; ctx.beginPath(); ctx.arc(qb[0], qb[1], (3 + 3.5 * f) * kk, 0, Math.PI * 2); ctx.fill();
            ctx.globalAlpha = W; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(qb[0], qb[1], 2 * kk, 0, Math.PI * 2); ctx.fill();
            const cu = L.ld[j] === -99 ? 1 : eOut((o.t - L.ld[j]) / 1.4);
            label(ctx, qb[0], qb[1], (B.name || '').toUpperCase().slice(0, 22), col, o, v != null ? fmtV(v * cu) + (L.a.unit ? ' ' + L.a.unit.toUpperCase() : '') : null);
          }
        }
      });
    },
    // ESPALHAMENTO: algo se alastra a partir de um ponto: focos vão acendendo de dentro para fora, ligados em rede
    spread(ctx, P, L, age, W, o) {
      const p = S.P[L.a.at]; if (!p) return;
      const col = hx(hcol(L.a.color || 'green')), ang = L.a.km / 6371, F = frOf(L, 'c', p.v), kk = kOf(o);
      if (!L.sd) {
        const rnd = seedOf(String(L.a.at) + L.a.km), n = liteOn ? 34 : 76, sd = [];
        for (let i = 0; i < n; i++) sd.push({ r: 0.06 + 0.94 * Math.sqrt(rnd()), th: rnd() * Math.PI * 2, w: rnd(), ph: rnd() * 6.28 });
        sd.sort((a, b) => a.r - b.r);
        sd.forEach((s, i) => {
          s.v = around(p.v, F, s.r * ang, s.th); s.par = -1; let best = 9;
          for (let k2 = 0; k2 < i; k2++) { const d = angle(s.v, sd[k2].v); if (d < best) { best = d; s.par = k2; } }   // liga no foco mais perto que veio antes
        });
        L.sd = sd;
      }
      const fr = pronto(L) ? 1 : eOut((age - 0.2) / 3.6), front = ang * fr;
      // a mancha por baixo e a frente do avanço
      const ring = Array.from({ length: 49 }, (_, i) => around(p.v, F, Math.max(1e-4, front), i / 48 * Math.PI * 2));
      ctx.beginPath(); if (polyPath(ctx, P, [ring], o.half, o.RR, 1.003)) { ctx.globalAlpha = W * 0.1; ctx.fillStyle = col; ctx.fill(); }
      ringStroke(ctx, P, p.v, F, front, col, fr < 1 ? 1.8 : 1, W * (fr < 1 ? 0.8 : 0.35));
      if (fr >= 1) { const ph = (o.t * 0.25) % 1; ringStroke(ctx, P, p.v, F, ang * ph, col, 1, W * 0.35 * Math.sin(Math.PI * ph)); }
      const scr = L.sd.map(s => (s.r > fr ? null : P(s.v, 1.003)));
      // os fios da rede
      ctx.strokeStyle = col; ctx.lineWidth = 0.9; ctx.beginPath();
      L.sd.forEach((s, i) => { const a2 = scr[i], b2 = s.par >= 0 ? scr[s.par] : P(p.v, 1.003); if (a2 && b2 && a2[2] > 0.01 && b2[2] > 0.01) { ctx.moveTo(b2[0], b2[1]); ctx.lineTo(a2[0], a2[1]); } });
      ctx.globalAlpha = W * 0.32; ctx.stroke();
      // os focos
      L.sd.forEach((s, i) => {
        const qq = scr[i]; if (!qq || qq[2] < 0.01) return;
        const pr = clamp01((fr - s.r) / 0.07), pop = easeBackOut(pr, 2.2), tw = 0.7 + 0.3 * Math.sin(o.t * 2.6 + s.ph), r = (1.3 + s.w * 1.7) * kk * Math.max(0.1, pop);
        ctx.globalAlpha = W * 0.3 * tw; ctx.fillStyle = col; ctx.beginPath(); ctx.arc(qq[0], qq[1], r * 2.4, 0, Math.PI * 2); ctx.fill();
        ctx.globalAlpha = W * tw; ctx.fillStyle = pr < 1 ? '#fff' : col; ctx.beginPath(); ctx.arc(qq[0], qq[1], r, 0, Math.PI * 2); ctx.fill();
        if (pr < 1 && !liteOn) { ctx.strokeStyle = '#fff'; ctx.lineWidth = 1; ctx.globalAlpha = W * (1 - pr); ctx.beginPath(); ctx.arc(qq[0], qq[1], r + 7 * pr * kk, 0, Math.PI * 2); ctx.stroke(); }
      });
      const q = P(p.v, 1.004);
      if (q[2] > 0) {
        if (age < 1) flash(ctx, q[0], q[1], col, 30 * kk, W * (1 - age));
        ctx.globalAlpha = W; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(q[0], q[1], 3 * kk, 0, Math.PI * 2); ctx.fill();
        ctx.strokeStyle = col; ctx.lineWidth = 1.5; ctx.beginPath(); ctx.arc(q[0], q[1], 6 * kk, 0, Math.PI * 2); ctx.stroke();
        label(ctx, q[0], q[1], (L.a.label || p.name || '').toUpperCase().slice(0, 26), col, o, 'ALCANCE ' + fmtKm(L.a.km * fr));
      }
    },
    // FAROL: uma coluna de luz subindo ao céu, com anéis girando na base e pulsos escalando o feixe
    beacon(ctx, P, L, age, W, o) {
      const col = hx(hcol(L.a.color)), kk = kOf(o);
      L.a.at.forEach((id, j) => {
        const p = S.P[id]; if (!p) return;
        const q = P(p.v, 1.004); if (q[2] < 0) return;
        const la = age - j * 0.25; if (la <= 0) return;
        const vis = W * smooth01(clamp01(la / 0.4)) * Math.min(1, q[2] * 4 + 0.2), F = frOf(L, id, p.v);
        const g = pronto(L) ? 1 : easeBackOut(clamp01(la / 0.9), 1.3), hgt = 0.26 * g * Math.min(1, 320 / o.RR), tp = P(p.v, 1 + hgt);
        // base
        ctx.strokeStyle = col; ctx.lineWidth = 1.4;
        neonPath(ctx, gRing(P, p.v, F, 9 * kk / o.RR, 1.003, 30, o.t * 1.1)); ctx.setLineDash([6, 4]); ctx.globalAlpha = vis; ctx.stroke();
        neonPath(ctx, gRing(P, p.v, F, 15 * kk / o.RR, 1.003, 30, -o.t * 0.7)); ctx.setLineDash([2, 5]); ctx.globalAlpha = vis * 0.7; ctx.stroke(); ctx.setLineDash([]);
        const ph0 = (o.t * 0.45 + j * 0.3) % 1; ringStroke(ctx, P, p.v, F, (15 + 20 * eOut(ph0)) * kk / o.RR, col, 1.1, vis * (1 - ph0) * 0.7);
        if (!tp[3]) {
          beam(ctx, q, tp, col, 2.6 * kk, vis * (0.85 + 0.15 * Math.sin(o.t * 5 + j)));
          ctx.strokeStyle = '#fff'; ctx.lineWidth = 1; ctx.globalAlpha = vis * 0.6; ctx.beginPath(); ctx.moveTo(q[0], q[1]); const md = P(p.v, 1 + hgt * 0.45); ctx.lineTo(md[0], md[1]); ctx.stroke();
          for (let i = 0, n = liteOn ? 1 : 3; i < n; i++) {   // pulsos escalando
            const ph = (o.t * 0.6 + i / n + j * 0.2) % 1, s = P(p.v, 1 + hgt * ph);
            ctx.globalAlpha = vis * (1 - ph); ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(s[0], s[1], 2 * kk * (1 - ph * 0.5), 0, Math.PI * 2); ctx.fill();
          }
        }
        if (la < 1 && !pronto(L)) flash(ctx, q[0], q[1], col, 34 * kk, vis * (1 - la));
        if (!liteOn) flash(ctx, q[0], q[1], col, 12 * kk, vis * 0.55);
        ctx.globalAlpha = vis; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(q[0], q[1], 2.8 * kk, 0, Math.PI * 2); ctx.fill();
        label(ctx, q[0], q[1], (p.name || '').toUpperCase().slice(0, 28), col, o);
      });
    },
    // RADAR: anéis de alcance, um leque de luz girando e ecos que acendem quando a varredura passa
    scan(ctx, P, L, age, W, o) {
      const p = S.P[L.a.at]; if (!p) return;
      const col = hx(hcol(L.a.color || 'cyan')), ang = L.a.km / 6371, F = frOf(L, 'c', p.v), kk = kOf(o);
      const g = pronto(L) ? 1 : easeBackOut(clamp01(age / 0.9), 1.1), R = ang * g, q = P(p.v, 1.004);
      const ring = Array.from({ length: 61 }, (_, i) => around(p.v, F, R, i / 60 * Math.PI * 2));
      ctx.beginPath(); if (polyPath(ctx, P, [ring], o.half, o.RR, 1.003)) { ctx.globalAlpha = W * 0.1; ctx.fillStyle = col; ctx.fill(); }
      for (let i = 1; i <= 3; i++) ringStroke(ctx, P, p.v, F, R * i / 3, col, i === 3 ? 1.6 : 0.8, W * (i === 3 ? 0.95 : 0.38));
      // cruz de mira
      ctx.strokeStyle = col; ctx.lineWidth = 0.8; ctx.globalAlpha = W * 0.3; ctx.beginPath();
      for (let d = 0; d < 4; d++) { let on = false; for (let i = 0; i <= 8; i++) { const s = P(around(p.v, F, R * i / 8, d * Math.PI / 2), 1.003); if (s[2] < 0.01) { on = false; continue; } on ? ctx.lineTo(s[0], s[1]) : (ctx.moveTo(s[0], s[1]), on = true); } }
      ctx.stroke();
      // o leque girando (cada fatia mais apagada que a anterior)
      const th = o.t * 1.5, K = liteOn ? 7 : 14, dth = 0.075;
      const pt = (rr, a2) => P(around(p.v, F, R * rr, a2), 1.003);
      for (let i = 0; i < K; i++) {
        const a0 = th - i * dth, a1 = a0 - dth, poly = [pt(0, 0), pt(0.5, a0), pt(1, a0), pt(1, a1), pt(0.5, a1)];
        if (poly.some(s => s[2] < 0.01)) continue;
        ctx.globalAlpha = W * 0.42 * Math.pow(1 - i / K, 1.8); ctx.fillStyle = col; ctx.beginPath(); poly.forEach((s, k2) => k2 ? ctx.lineTo(s[0], s[1]) : ctx.moveTo(s[0], s[1])); ctx.closePath(); ctx.fill();
      }
      const lead = [pt(0, 0), pt(0.33, th), pt(0.66, th), pt(1, th)].map(s => s[2] < 0.01 ? null : s);
      neon(ctx, splitSegs(lead), col, 1.6, W);
      // ecos
      if (!L.bl) { const rnd = seedOf('r' + L.a.at + L.a.km); L.bl = Array.from({ length: liteOn ? 4 : 8 }, () => ({ r: 0.2 + 0.75 * rnd(), th: rnd() * Math.PI * 2 })); L.bl.forEach(b => { b.v = around(p.v, F, ang * b.r, b.th); }); }
      for (const b of L.bl) {
        let d = (th - b.th) % (Math.PI * 2); if (d < 0) d += Math.PI * 2; const e = d / (Math.PI * 2), s = P(b.v, 1.003);
        if (s[2] < 0.01 || g < 1 && b.r > g) continue;
        const ba = W * Math.pow(1 - e, 3);
        if (ba > 0.02) { ctx.globalAlpha = ba * 0.4; ctx.fillStyle = col; ctx.beginPath(); ctx.arc(s[0], s[1], 5 * kk, 0, Math.PI * 2); ctx.fill(); ctx.globalAlpha = ba; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(s[0], s[1], 1.9 * kk, 0, Math.PI * 2); ctx.fill();
          if (e < 0.25) { ctx.strokeStyle = col; ctx.lineWidth = 1; ctx.globalAlpha = W * (1 - e / 0.25) * 0.8; ctx.beginPath(); ctx.arc(s[0], s[1], (3 + 28 * e) * kk, 0, Math.PI * 2); ctx.stroke(); } }
      }
      if (q[2] > 0) {
        ctx.globalAlpha = W; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(q[0], q[1], 2.6 * kk, 0, Math.PI * 2); ctx.fill();
        if (g > 0.5) label(ctx, q[0], q[1], (L.a.label || p.name || 'RADAR').toUpperCase().slice(0, 26), col, o, 'VARREDURA ' + fmtKm(L.a.km));
      }
    },
  };
  const norm3 = (v) => { const n = Math.hypot(v[0], v[1], v[2]) || 1; return [v[0] / n, v[1] / n, v[2] / n]; };
  // gira o vetor v em volta do eixo k (unitário) pelo ângulo th (Rodrigues): mover um país pelo globo sem deformar
  const rot3 = (v, k, th) => { const c = Math.cos(th), s = Math.sin(th), d = k[0] * v[0] + k[1] * v[1] + k[2] * v[2];
    return [v[0] * c + (k[1] * v[2] - k[2] * v[1]) * s + k[0] * d * (1 - c), v[1] * c + (k[2] * v[0] - k[0] * v[2]) * s + k[1] * d * (1 - c),
            v[2] * c + (k[0] * v[1] - k[1] * v[0]) * s + k[2] * d * (1 - c)]; };
  const fmtArea = (a) => a >= 1e6 ? (a / 1e6).toLocaleString('pt-BR', { maximumFractionDigits: 1 }) + ' MI KM²' : a >= 1e3 ? Math.round(a / 1e3).toLocaleString('pt-BR') + ' MIL KM²' : Math.round(a) + ' KM²';
  const fmtX = (r) => r.toLocaleString('pt-BR', { maximumFractionDigits: r < 10 ? 1 : 0 }) + '×';
  const vecLLg = (v) => ({ lat: Math.asin(Math.max(-1, Math.min(1, -v[1]))) * 180 / Math.PI, lon: Math.atan2(v[0], v[2]) * 180 / Math.PI });

  // ---------------------------------------------------------------- interface (legendas, controles, cartão)
  function layout() {
    if (!S && !live) return;
    const card = live ? live.card : Holo_card();
    const col = document.getElementById('center').getBoundingClientRect();
    const cardW = Math.round(Math.max(live && live.cardW ? Math.min(live.cardW, col.width * 0.42) : 270, Math.min(live && live.cardW || 340, col.width * 0.32)));
    const freeW = col.width - cardW - 40;
    const r = Math.max(110, Math.min(col.height * 0.285, freeW * 0.36));
    const x = col.left + 20 + freeW / 2, y = col.top + Math.max(r + 92, col.height * 0.42);
    athenaSphere.present({ x, y, zoom: r / (260 * 0.37), points: liteOn ? 900 : 1500, clip: { l: col.left, t: col.top, r: col.right, b: col.bottom } });
    if (ui) { ui.style.setProperty('--hx', (x - col.left) + 'px'); ui.style.setProperty('--hw', Math.min(freeW, r * 2.9) + 'px'); ui.style.setProperty('--hy', (y - col.top + r * 1.12) + 'px'); }
    const altura = (typeof popupLayer !== 'undefined' && popupLayer.clientHeight) || col.height;   // no Athena System o dock ocupa o pé da coluna
    if (card) { card.style.width = cardW + 'px'; card.style.left = (col.width - cardW - 14) + 'px'; card.style.top = '14px'; card.style.maxHeight = (altura - 28) + 'px'; }
  }
  function buildUI() {
    const center = document.getElementById('center');
    ui = document.createElement('div'); ui.id = 'holo-ui';
    ui.innerHTML = `
      <div class="hu-top"><span class="hu-k">🧠 CÉREBRO ATHENA<span class="hu-voice"><i></i><i></i><i></i><i></i><i></i><i></i><i></i></span></span><b class="hu-title"></b><span class="hu-chapter"></span></div>
      <div class="hu-year"></div>
      <div class="hu-chapcard"></div>
      <div class="hu-bottom">
        <div class="hu-cap"><span class="hu-cap-t"></span><i class="hu-caret"></i></div>
        <div class="hu-bar">
          <button class="hu-b hu-prev" title="Cena anterior (←)">⏮</button>
          <button class="hu-b hu-play" title="Pausar (espaço)">⏸</button>
          <button class="hu-b hu-next" title="Próxima cena (→)">⏭</button>
          <button class="hu-b hu-mute" title="Narração por voz (V)">🔊</button>
          <div class="hu-dots"></div>
          <span class="hu-count"></span>
          <button class="hu-b hu-x" title="Fechar (Esc)">✕</button>
        </div>
        <div class="hu-prog"><i></i></div>
      </div>`;
    center.appendChild(ui);
    ui.querySelector('.hu-title').textContent = S.title;
    ui.querySelector('.hu-prev').onclick = () => prev();
    ui.querySelector('.hu-next').onclick = () => next(true);
    ui.querySelector('.hu-play').onclick = () => togglePause();
    ui.querySelector('.hu-x').onclick = () => stop();
    const mu = ui.querySelector('.hu-mute'); mu.classList.toggle('off', !narrOn()); mu.innerHTML = narrOn() ? '🔊' : '🔇';
    mu.onclick = () => setNarrate(!narrOn());
    const dots = ui.querySelector('.hu-dots');
    S.scenes.forEach((sc, i) => {
      const d = document.createElement('button'); d.className = 'hu-dot'; d.title = (i + 1) + '. ' + (sc.chapter ? sc.chapter + ' · ' : '') + (sc.caption || '').slice(0, 80);
      if (i && sc.chapter && sc.chapter !== S.scenes[i - 1].chapter) d.classList.add('chap');
      d.onclick = () => enterScene(i, true); dots.appendChild(d);
    });
    requestAnimationFrame(() => ui.classList.add('show'));
    buildCard();
  }
  let typing = 0;
  function paintUI() {
    if (!ui) return;
    const sc = S.scenes[idx];
    ui.classList.toggle('ended', ended);
    ui.classList.toggle('paused', paused);
    ui.querySelector('.hu-play').innerHTML = ended ? '🔁' : paused ? '▶' : '⏸';
    ui.querySelector('.hu-count').textContent = (idx + 1) + ' / ' + S.scenes.length;
    ui.querySelectorAll('.hu-dot').forEach((d, i) => { d.classList.toggle('on', i === idx); d.classList.toggle('done', i < idx); });
    const ch = sc.chapter || '';
    ui.querySelector('.hu-chapter').textContent = ch ? '· ' + ch.toUpperCase() : '';
    if (ch && ch !== lastChapter) {   // troca de capítulo: título grande no meio por um instante
      const cc = ui.querySelector('.hu-chapcard');
      const n = S.scenes.slice(0, idx + 1).filter((s, i, arr) => s.chapter && (i === 0 || s.chapter !== arr[i - 1].chapter)).length;
      cc.innerHTML = '<small></small><b></b>'; cc.querySelector('small').textContent = 'CAPÍTULO ' + n; cc.querySelector('b').textContent = ch;
      cc.classList.remove('show'); void cc.offsetWidth; cc.classList.add('show');
    }
    lastChapter = ch;
    if (card) card.querySelectorAll('.hc-chap').forEach(b => b.classList.toggle('on', b.dataset.ch === ch));
    // legenda digitando
    const el = ui.querySelector('.hu-cap-t'), txt = sc.caption || '';
    if (el.dataset.full === txt + idx) return;   // mesma cena: não reinicia a digitação
    clearInterval(typing);
    el.dataset.full = txt + idx; el.textContent = '';
    let i = 0; typeStep = liteOn ? 4 : 2;
    typing = setInterval(() => { i = Math.min(txt.length, i + typeStep); el.textContent = txt.slice(0, Math.floor(i)); if (i >= txt.length) clearInterval(typing); }, 22);
  }
  function buildCard() {
    card = document.createElement('div'); card.className = 'img-pop holo';
    card._label = 'HOLO'; card._onClick = () => {};
    const imgs = (S.images || []).slice(0, 3);
    card.innerHTML = `
      <div class="pop-head"><span class="pop-id">▸ HOLO // ${S.story ? 'HISTÓRIA' : 'CENA'}</span>
        <span style="display:flex;gap:8px;align-items:center"><span class="pop-lock">● AO VIVO</span></span></div>
      <div class="hc-body">
        <div class="hc-title"></div>
        ${imgs.length ? '<div class="hc-imgs"></div>' : ''}
        <div class="hc-sum"></div>
        <div class="hc-facts"></div>
        <div class="hc-chart"></div>
        <div class="hc-cmp"></div>
        <div class="hc-chaps"></div>
        <div class="hc-places"></div>
        <div class="hc-src"></div>
      </div>
      <div class="pop-foot"><span class="pop-src hc-model"></span><span class="hc-meta"></span></div>`;
    const $ = (q) => card.querySelector(q);
    $('.hc-title').textContent = S.title;
    $('.hc-sum').textContent = S.summary || '';
    if (imgs.length) {
      const box = $('.hc-imgs');
      imgs.forEach((im, i) => {
        const fig = document.createElement('div'); fig.className = 'hc-img';
        const img = document.createElement('img'); img.referrerPolicy = 'no-referrer'; img.alt = im.title || '';
        img.onerror = () => { if (im.thumb && img.src !== im.thumb) img.src = im.thumb; else fig.remove(); };
        img.src = im.src; fig.appendChild(img);
        fig.onclick = (e) => { e.stopPropagation(); openLightbox(im, 'HOLO_' + String(i + 1).padStart(2, '0')); };
        box.appendChild(fig);
      });
    }
    const facts = $('.hc-facts');
    (S.facts || []).forEach(([k, v]) => { const d = document.createElement('div'); d.innerHTML = '<b></b><span></span>'; d.querySelector('b').textContent = k.toUpperCase(); d.querySelector('span').textContent = v;
      if (v.length > 15 || k.length > 18) d.className = 'wide'; facts.appendChild(d); });
    // completa a grade: o último fato sozinho na linha ocupa a linha inteira
    const fl = [...facts.children]; let col2 = 0; fl.forEach((d, i) => { if (d.classList.contains('wide')) { col2 = 0; return; } col2 = (col2 + 1) % 2; if (col2 === 1 && (i === fl.length - 1 || fl[i + 1].classList.contains('wide'))) d.classList.add('wide'); });
    if (S.compare && S.compare.length >= 2) {
      const box = $('.hc-cmp'), C = S.compare, colors = [cssAccent(), '#ff9a3c', '#b98bff'];
      const fPop = (n) => n >= 1e9 ? (n / 1e9).toLocaleString('pt-BR', { maximumFractionDigits: 2 }) + ' bi' : n >= 1e6 ? (n / 1e6).toLocaleString('pt-BR', { maximumFractionDigits: n < 1e7 ? 1 : 0 }) + ' mi' : Math.round(n / 1e3).toLocaleString('pt-BR') + ' mil';
      const fGdp = (m) => m >= 1e6 ? 'US$ ' + (m / 1e6).toLocaleString('pt-BR', { maximumFractionDigits: 2 }) + ' tri' : m >= 1e3 ? 'US$ ' + (m / 1e3).toLocaleString('pt-BR', { maximumFractionDigits: 0 }) + ' bi' : 'US$ ' + m + ' mi';
      const metrics = [['ÁREA', 'area', (v) => fmtArea(v).toLowerCase().replace(' km²', ' km²')], ['POPULAÇÃO', 'pop', fPop], ['PIB', 'gdp', fGdp], ['HAB. POR KM²', 'dens', (v) => Math.round(v).toLocaleString('pt-BR')]];
      C.forEach(c => { c.dens = c.area ? c.pop / c.area : 0; });
      let h = '<div class="hc-ch-t">COMPARAÇÃO</div><div class="hc-cmp-leg">' + C.map((c, i) => `<span style="--c:${colors[i]}"><i></i></span>`).join('') + '</div>';
      metrics.forEach(([lab, key, f]) => {
        const vals = C.map(c => c[key] || 0), mx = Math.max(...vals, 1e-9);
        if (!vals.some(v => v > 0)) return;
        h += `<div class="hc-cmp-m"><b>${lab}</b>` + C.map((c, i) => `<div class="hc-cmp-r" style="--c:${colors[i]}"><span class="n"></span><span class="bar"><i style="width:${(vals[i] / mx * 100).toFixed(1)}%"></i></span><span class="v">${vals[i] ? f(vals[i]) : '—'}</span></div>`).join('') + '</div>';
      });
      const yr = C[0].pop_year ? ' (' + C[0].pop_year + ')' : '';
      h += `<div class="hc-cmp-note">Área calculada do contorno; população e PIB${yr}: Natural Earth.</div>`;
      box.innerHTML = h;
      box.querySelectorAll('.hc-cmp-leg span').forEach((sp, i) => sp.append(C[i].name));
      box.querySelectorAll('.hc-cmp-m').forEach(m => m.querySelectorAll('.n').forEach((n, i) => { n.textContent = C[i].name; }));
    }
    if (S.chart) {
      const c = $('.hc-chart'), mx = Math.max(...S.chart.items.map(i => i[1]), 1e-9);
      c.innerHTML = '<div class="hc-ch-t"></div>';
      c.querySelector('.hc-ch-t').textContent = (S.chart.title || 'DADOS').toUpperCase() + (S.chart.unit ? ' · ' + S.chart.unit.toUpperCase() : '');
      S.chart.items.forEach(([lab, v], i) => {
        const r = document.createElement('div'); r.className = 'hc-bar';
        r.innerHTML = '<span></span><i><em></em></i><b></b>';
        r.querySelector('span').textContent = lab; r.querySelector('b').textContent = fmtV(v);
        r.querySelector('em').style.width = (v / mx * 100) + '%'; r.querySelector('em').style.animationDelay = (0.15 + i * 0.08) + 's';
        c.appendChild(r);
      });
    }
    const chaps = [...new Set(S.scenes.map(s => s.chapter).filter(Boolean))];
    if (chaps.length > 1) {
      const box = $('.hc-chaps'); box.innerHTML = '<div class="hc-ch-t">CAPÍTULOS</div>';
      chaps.forEach((ch, i) => {
        const b = document.createElement('button'); b.className = 'hc-chap'; b.dataset.ch = ch;
        b.textContent = (i + 1) + '. ' + ch;
        b.onclick = (e) => { e.stopPropagation(); enterScene(S.scenes.findIndex(s => s.chapter === ch), true); };
        box.appendChild(b);
      });
    }
    const places = Object.values(S.places || {}).filter(p => p.kind !== 'country' || !S.countries[p.a3]).slice(0, 10);
    if (places.length) {
      const box = $('.hc-places'); box.innerHTML = '<div class="hc-ch-t">LUGARES</div>';
      places.forEach(p => {
        const s = document.createElement('span'); s.textContent = '📍 ' + p.name + (p.approx ? ' ≈' : '');
        s.title = p.approx ? 'Posição aproximada (informada pela IA)' : (p.country ? p.country + ' · ' : '') + p.lat.toFixed(2) + ', ' + p.lon.toFixed(2);
        box.appendChild(s);
      });
    }
    const src = $('.hc-src');
    (S.sources || []).slice(0, 4).forEach((s, i) => {
      const a = document.createElement('a'); a.href = s.url; a.target = '_blank'; a.rel = 'noopener noreferrer';
      let host = ''; try { host = new URL(s.url).hostname.replace(/^www\./, ''); } catch (_) {}
      a.textContent = '[' + (i + 1) + '] ' + (host || s.title); a.title = s.title; src.appendChild(a);
    });
    $('.hc-model').textContent = 'DIRETOR: ' + (S.model || '').split('/').pop().toUpperCase();
    $('.hc-meta').textContent = S.scenes.length + ' CENAS · ' + (S.elapsed != null ? String(S.elapsed).replace('.', ',') + ' S' : '');
    popupLayer.appendChild(card);
    makeDraggable(card);
    requestAnimationFrame(() => card.classList.add('show'));
  }

  // ---------------------------------------------------------------- ciclo de vida
  async function start(scene) {
    Hab.ev('recurso', { nome: 'Cérebro Athena' });
    stop(true);
    clearPopups();
    S = scene; paused = false; ended = false; lastChapter = ''; lastAim = null; bootT = now();
    prep(S);
    if (!coast) { try { coast = prepRings(await (await fetch('/api/atlas/coast')).json()); } catch (_) { coast = []; } }
    if (!hd) {   // contorno detalhado (1:50m): chega em segundo plano e entra no próximo quadro
      hd = { coast: [], borders: [], lakes: [] };
      fetch('/api/atlas/coast?hd=1').then(r => r.json()).then(d => { hd = { coast: prepRings(d.coast || []), borders: prepRings(d.borders || []), lakes: prepRings(d.lakes || []) }; })
        .catch(() => { hd = null; });
    }
    if (S !== scene) return;
    document.body.classList.add('presenting');
    if (document.getElementById('bf-strip').classList.contains('show')) closeStrip(true);   // boas-vindas saem de cena
    athenaSphere.earth(true);
    athenaSphere.overlay(draw);
    buildUI(); layout();
    if (narrOn()) Narr.prefetch(S.scenes.map(sc => sc.caption));
    enterScene(0);
    if (!S.scenes[0].chapter) {   // abertura: o título aparece grande por um instante
      const cc = ui.querySelector('.hu-chapcard');
      cc.innerHTML = '<small>🧠 CÉREBRO ATHENA</small><b></b>'; cc.querySelector('b').textContent = S.title;
      cc.classList.remove('show'); void cc.offsetWidth; cc.classList.add('show');
    }
    logLine('ok', `Cérebro Athena: "${S.title}" · ${S.scenes.length} cenas · ${Object.keys(S.places || {}).length + Object.keys(S.countries || {}).length} lugares`
      + (S.searched ? ' · com busca na web' : '') + (S.missing && S.missing.length ? ' · sem posição: ' + S.missing.join(', ') : ''));
  }
  // ---------------------------------------------------------------- modo ao vivo (voos e afins)
  // globo grande na coluna do meio + uma camada de desenho própria + um cartão; sem roteiro nem legendas
  let live = null;
  function liveDraw(ctx, P, info) {
    if (!live) return;
    const W = info.W; if (W < 0.02) return;
    const nowMs = performance.now();
    if (!geomCache || nowMs - geomCache.t > 400 || geomCache.size !== info.size) {
      const cvr = document.getElementById('orb-canvas').getBoundingClientRect(), sc = cvr.width / info.size;
      const colR = document.getElementById('center').getBoundingClientRect();
      geomCache = { t: nowMs, size: info.size,
        view: [(colR.left - cvr.left) / sc + 4, (colR.top - cvr.top) / sc + 4, (colR.right - cvr.left) / sc - 4, (colR.bottom - cvr.top) / sc - 4],
        blocks: [live.card].filter(Boolean).map(el => { const r = el.getBoundingClientRect(); return [(r.left - cvr.left) / sc - 6, (r.top - cvr.top) / sc - 6, r.width / sc + 12, r.height / sc + 12]; }) };
    }
    const { view, blocks } = geomCache;
    globeBase(ctx, P, info, W, view, true);
    const o = { RR: info.RR, half: info.size / 2, k: Math.min(1.45, info.RR / 100), labels: [], texts: new Set(), later: [], view, blocks, t: now(), W };
    try { live.draw(ctx, P, info, o, { label, glowDot, ping, neon, splitSegs, geo, hexA }); } catch (e) { console.error('[ao vivo]', e); }
    o.later.forEach(f => { try { f(); } catch (_) {} });
  }
  async function liveStart(opts) {
    stop(true); clearPopups();
    live = opts; bootT = now(); labelSeen.clear();
    if (!coast) { try { coast = prepRings(await (await fetch('/api/atlas/coast')).json()); } catch (_) { coast = []; } }
    if (!hd) { hd = { coast: [], borders: [], lakes: [] };
      fetch('/api/atlas/coast?hd=1').then(r => r.json()).then(d => { hd = { coast: prepRings(d.coast || []), borders: prepRings(d.borders || []), lakes: prepRings(d.lakes || []) }; }).catch(() => { hd = null; }); }
    if (live !== opts) return;
    document.body.classList.add('presenting');
    if (document.getElementById('bf-strip').classList.contains('show')) closeStrip(true);
    athenaSphere.earth(true); athenaSphere.overlay(liveDraw);
    opts.card._onRemove = () => { if (live === opts) liveStop(); };
    popupLayer.appendChild(opts.card);
    layout();
    requestAnimationFrame(() => opts.card.classList.add('show'));
  }
  function liveStop(silent) {
    if (!live) return;
    const L = live; live = null;
    try { L.onClose && L.onClose(); } catch (_) {}
    athenaSphere.overlay(null); athenaSphere.present(null); athenaSphere.camera(1);
    document.body.classList.remove('presenting');
    if (L.card && L.card.isConnected && !L.card.dataset.removing) { L.card._onRemove = null; removePopup(L.card); }
    if (!silent && athenaSphere.state === 'earth') athenaSphere.earth(false);
  }
  function stop(silent) {
    if (live) liveStop(silent);
    if (!S) return;
    clearTimeout(endTimer); clearInterval(typing); clearTimeout(swoopT);
    S = null; layers = []; dying = []; follow = null; labelSeen.clear();
    Narr.stop();
    athenaSphere.overlay(null);
    athenaSphere.quakes(null); athenaSphere.iss(null); athenaSphere.sats(null);
    athenaSphere.present(null);
    document.body.classList.remove('presenting');
    if (ui) { const u = ui; u.classList.remove('show'); setTimeout(() => u.remove(), 400); ui = null; }
    if (card) { removePopup(card); card = null; }
    if (!silent && athenaSphere.state === 'earth') athenaSphere.earth(false);
  }
  // pede a cena ao Diretor depois da resposta
  async function ask(question, answer, sources, webImages, bubble) {
    const mode = brainMode();
    if (mode === 'off') return;
    const my = ++token;
    setOrbStatus('Montando a cena...', true);
    let chip = null;
    if (bubble && mode !== 'off') {
      chip = document.createElement('button'); chip.className = 'open-chip holo-chip pending'; chip.textContent = '🧠 pensando em imagens...';
      chip.disabled = true; bubble.appendChild(chip);
    }
    const t0 = performance.now();
    try {
      const r = await fetch('/api/director', { method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ question, answer, sources: (sources || []).map(s => ({ title: s.title, url: s.url, snippet: s.snippet })), mode: currentMode, brain: mode }) });
      const d = await r.json();
      if (my !== token) return;
      (d.steps || []).forEach(m => logLine('info', 'Cérebro Athena: ' + m));
      if (!d.show) {
        if (chip) chip.remove();
        setOrbStatus('Pronta', false);
        if (d.why && !/conversa|curta|assunto sem mapa|vazio|desligado|só quando/.test(d.why)) logLine('info', 'Cérebro Athena: sem cena (' + d.why + ')');
        return;
      }
      setOrbStatus('Pronta', false);
      if ((!d.images || !d.images.length) && webImages && webImages.length) d.images = webImages.slice(0, 3);
      if (chip) {
        chip.classList.remove('pending'); chip.disabled = false;
        chip.textContent = '▶ ' + (d.story ? 'HISTÓRIA' : 'CENA') + ' NO GLOBO · ' + d.title.toUpperCase();
        chip.title = 'Assistir de novo (' + d.scenes.length + ' cenas)';
        const saved = JSON.stringify(d);
        chip.onclick = () => start(JSON.parse(saved));
      }
      // a Athena ainda está falando a resposta? A cena espera ela terminar (antes, a narração cortava a fala na 1ª frase)
      try { if (Voz.falando) { setOrbStatus('Respondendo...', true); await Voz.terminou(); } } catch (_) {}
      if (my !== token) return;
      start(d);
    } catch (e) {
      if (chip) chip.remove();
      if (my === token) { setOrbStatus('Pronta', false); logLine('err', 'Cérebro Athena: ' + e.message); }
    }
  }
  window.addEventListener('resize', () => layout());
  document.addEventListener('keydown', (e) => {
    if (live && e.key === 'Escape' && !document.getElementById('lightbox').classList.contains('open')) { liveStop(); e.preventDefault(); return; }
    if (!S || e.target.closest('input, textarea, select, [contenteditable]')) return;
    if (e.key === 'Escape') { stop(); e.preventDefault(); }
    else if (e.key === ' ') { togglePause(); e.preventDefault(); }
    else if (e.key === 'ArrowRight') { next(true); e.preventDefault(); }
    else if (e.key === 'ArrowLeft') { prev(); e.preventDefault(); }
    else if (e.key === 'v' || e.key === 'V') { setNarrate(!narrOn()); e.preventDefault(); }
  });
  return { live: liveStart, liveStop, get liveOn() { return !!live; }, ask, start, stop, resay: () => sayScene(), cancel: () => { token++; }, get active() { return !!S || !!live; }, get scene() { return S; }, get index() { return idx; },
           go: (i) => enterScene(i, true), pause: togglePause, layout };
})();

/* ---- geometria dos hologramas (metros; y para cima, x = lado esquerdo do paciente → direita da tela, z = para a frente)
   Formas simples (elipsoides e cones arredondados) unidas com suavidade formam o corpo; a superfície vira
   pontos espalhados por igual, com a normal de cada ponto (para a borda brilhar). Roda num Worker (não trava a tela). ---- */
function holoGeoFactory() {
  const sq = (x) => x * x;
  // ---------- formas (SDF) ----------
  function ell(c, r, k, ry) { return { t: 'e', c, r, k: k ?? 0.02, ry: ry || 0, cr: Math.cos(ry || 0), sr: Math.sin(ry || 0) }; }   // ry: giro em volta do eixo vertical
  function cone(a, b, r1, r2, k) { return { t: 'c', a, b, r1, r2, k: k ?? 0.02 }; }
  function dEll(p, s) {
    let dx = p[0] - s.c[0], dz = p[2] - s.c[2];
    if (s.ry) { const a = dx * s.cr - dz * s.sr, b = dx * s.sr + dz * s.cr; dx = a; dz = b; }
    const x = dx / s.r[0], y = (p[1] - s.c[1]) / s.r[1], z = dz / s.r[2];
    const k0 = Math.sqrt(x * x + y * y + z * z);
    const k1 = Math.sqrt(sq(x / s.r[0]) + sq(y / s.r[1]) + sq(z / s.r[2]));
    return k1 > 1e-9 ? k0 * (k0 - 1) / k1 : -Math.min(s.r[0], s.r[1], s.r[2]);
  }
  function dCone(p, s) {   // cone arredondado entre dois pontos (Inigo Quilez)
    const ba = [s.b[0] - s.a[0], s.b[1] - s.a[1], s.b[2] - s.a[2]];
    const l2 = ba[0] * ba[0] + ba[1] * ba[1] + ba[2] * ba[2], rr = s.r1 - s.r2, a2 = l2 - rr * rr, il2 = 1 / l2;
    const pa = [p[0] - s.a[0], p[1] - s.a[1], p[2] - s.a[2]];
    const y = pa[0] * ba[0] + pa[1] * ba[1] + pa[2] * ba[2], z = y - l2;
    const q = [pa[0] * l2 - ba[0] * y, pa[1] * l2 - ba[1] * y, pa[2] * l2 - ba[2] * y];
    const x2 = q[0] * q[0] + q[1] * q[1] + q[2] * q[2], y2 = y * y * l2, z2 = z * z * l2;
    const k = Math.sign(rr) * rr * rr * x2;
    if (Math.sign(z) * a2 * z2 > k) return Math.sqrt(x2 + z2) * il2 - s.r2;
    if (Math.sign(y) * a2 * y2 < k) return Math.sqrt(x2 + y2) * il2 - s.r1;
    return (Math.sqrt(x2 * a2 * il2) + y * rr) * il2 - s.r1;
  }
  const dist = (p, s) => s.t === 'e' ? dEll(p, s) : dCone(p, s);
  function smin(a, b, k) { if (k <= 0) return Math.min(a, b); const h = Math.max(k - Math.abs(a - b), 0) / k; return Math.min(a, b) - h * h * k * 0.25; }

  // ---------- o corpo (1,75 m, posição anatômica: de frente, braços levemente abertos, palmas para a frente) ----------
  const M = (x) => [x, -x];   // os dois lados
  function bodyParts() {
    const P = [];
    // cabeça
    P.push(ell([0, 1.642, -0.006], [0.076, 0.094, 0.097], 0.03));
    P.push(ell([0, 1.578, 0.020], [0.060, 0.066, 0.072], 0.035));
    P.push(ell([0, 1.528, 0.044], [0.030, 0.022, 0.028], 0.025));
    P.push(cone([0, 1.622, 0.082], [0, 1.586, 0.099], 0.008, 0.012, 0.012));          // nariz
    M(0.077).forEach(x => P.push(ell([x, 1.604, -0.006], [0.011, 0.029, 0.019], 0.01)));   // orelhas
    M(0.030).forEach(x => P.push(ell([x, 1.650, 0.072], [0.024, 0.010, 0.018], 0.02)));    // sobrancelhas
    // pescoço e trapézio
    P.push(cone([0, 1.405, -0.016], [0, 1.548, -0.008], 0.056, 0.048, 0.018));         // pescoço (visível: do queixo até a clavícula)
    M(1).forEach(s => P.push(cone([0.040 * s, 1.478, -0.034], [0.158 * s, 1.420, -0.030], 0.028, 0.026, 0.035)));  // trapézio, descendo para o ombro
    M(0.022).forEach(x => P.push(cone([x, 1.43, 0.035], [x * 2.2, 1.515, 0.02], 0.011, 0.009, 0.012)));         // esternocleidomastoideo (o "V" do pescoço)
    // tronco
    P.push(ell([0, 1.372, -0.006], [0.160, 0.066, 0.086], 0.05));     // cintura escapular
    P.push(ell([0, 1.300, 0.000], [0.150, 0.172, 0.104], 0.06));      // tórax
    M(0.074).forEach(x => P.push(ell([x, 1.332, 0.052], [0.080, 0.058, 0.046], 0.035)));    // peitorais
    P.push(ell([0, 1.118, 0.008], [0.133, 0.150, 0.097], 0.07));      // abdome
    P.push(ell([0, 1.075, 0.036], [0.108, 0.105, 0.070], 0.05));
    P.push(ell([0, 0.957, -0.004], [0.150, 0.104, 0.100], 0.07));     // quadril
    M(0.070).forEach(x => P.push(ell([x, 0.912, -0.054], [0.084, 0.088, 0.068], 0.05)));    // glúteos
    // ombros e braços
    M(1).forEach(s => {
      P.push(ell([0.184 * s, 1.380, -0.008], [0.058, 0.068, 0.057], 0.06));                // deltoide
      P.push(cone([0.198 * s, 1.385, -0.012], [0.236 * s, 1.130, -0.022], 0.046, 0.035, 0.035));
      P.push(ell([0.214 * s, 1.268, 0.006], [0.037, 0.074, 0.036], 0.03));                 // bíceps
      P.push(cone([0.238 * s, 1.120, -0.020], [0.273 * s, 0.876, 0.004], 0.039, 0.025, 0.03));
      P.push(ell([0.246 * s, 1.058, -0.004], [0.041, 0.070, 0.035], 0.03));                // antebraço
      // mão (palma para a frente: plana em x-y)
      P.push(ell([0.283 * s, 0.817, 0.010], [0.039, 0.050, 0.016], 0.018));
      P.push(cone([0.304 * s, 0.842, 0.016], [0.334 * s, 0.791, 0.026], 0.0115, 0.009, 0.012));   // polegar (para fora)
      const fingers = [[0.024, 0.074], [0.008, 0.081], [-0.008, 0.077], [-0.024, 0.062]];      // indicador → mínimo
      fingers.forEach(([dx, len]) => {
        const x0 = (0.283 + dx) * s;
        P.push(cone([x0, 0.778, 0.010], [x0 + dx * 0.25 * s, 0.778 - len, 0.012], 0.0088, 0.0072, 0.008));
      });
    });
    // pernas
    M(1).forEach(s => {
      P.push(cone([0.086 * s, 0.900, 0.000], [0.097 * s, 0.512, 0.004], 0.080, 0.052, 0.05));
      P.push(ell([0.094 * s, 0.700, 0.028], [0.066, 0.150, 0.058], 0.04));                 // quadríceps
      P.push(ell([0.097 * s, 0.497, 0.012], [0.047, 0.050, 0.048], 0.03));                 // joelho
      P.push(cone([0.097 * s, 0.482, 0.000], [0.100 * s, 0.086, -0.012], 0.046, 0.029, 0.03));
      P.push(ell([0.100 * s, 0.360, -0.026], [0.049, 0.100, 0.047], 0.035));               // panturrilha
      P.push(ell([0.100 * s, 0.076, -0.012], [0.032, 0.030, 0.034], 0.02));                // tornozelo
      P.push(ell([0.104 * s, 0.034, 0.040], [0.040, 0.034, 0.108], 0.03));                // pé
      P.push(ell([0.100 * s, 0.040, -0.030], [0.030, 0.038, 0.038], 0.025));               // calcanhar
      P.push(ell([0.110 * s, 0.020, 0.128], [0.036, 0.020, 0.030], 0.02));                 // dedos
    });
    return P;
  }

  // ---------- campo de distância de um conjunto de formas ----------
  function field(parts, floor) {
    // caixas para pular formas longe do ponto (rápido)
    const bb = parts.map(s => {
      if (s.t === 'e') { const m = Math.max(...s.r) + s.k + 0.02; return [s.c[0] - m, s.c[1] - m, s.c[2] - m, s.c[0] + m, s.c[1] + m, s.c[2] + m]; }
      const m = Math.max(s.r1, s.r2) + s.k + 0.02;
      return [Math.min(s.a[0], s.b[0]) - m, Math.min(s.a[1], s.b[1]) - m, Math.min(s.a[2], s.b[2]) - m,
              Math.max(s.a[0], s.b[0]) + m, Math.max(s.a[1], s.b[1]) + m, Math.max(s.a[2], s.b[2]) + m];
    });
    const f = (p) => {
      let d = 1e9;
      for (let i = 0; i < parts.length; i++) {
        const b = bb[i];
        if (p[0] < b[0] || p[1] < b[1] || p[2] < b[2] || p[0] > b[3] || p[1] > b[4] || p[2] > b[5]) {
          // longe: limite inferior barato (distância até a caixa) só para não perder o mínimo
          const dx = Math.max(b[0] - p[0], 0, p[0] - b[3]), dy = Math.max(b[1] - p[1], 0, p[1] - b[4]), dz = Math.max(b[2] - p[2], 0, p[2] - b[5]);
          const lb = Math.sqrt(dx * dx + dy * dy + dz * dz);
          if (lb > d + 0.05) continue;
        }
        d = smin(d, dist(p, parts[i]), parts[i].k);
      }
      if (floor !== undefined) d = Math.max(d, floor - p[1]);   // sola do pé reta
      return d;
    };
    return f;
  }
  function grad(f, p) {
    const e = 0.0008;
    const d0 = f(p);
    const g = [f([p[0] + e, p[1], p[2]]) - d0, f([p[0], p[1] + e, p[2]]) - d0, f([p[0], p[1], p[2] + e]) - d0];
    const n = Math.hypot(g[0], g[1], g[2]) || 1;
    return [g[0] / n, g[1] / n, g[2] / n];
  }
  function rng(seed) { let s = seed >>> 0; return () => { s = (s + 0x6D2B79F5) >>> 0; let t = s; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
  function areaOf(s) {
    if (s.t === 'e') { const [a, b, c] = s.r, p = 1.6; return 4 * Math.PI * Math.pow((Math.pow(a * b, p) + Math.pow(a * c, p) + Math.pow(b * c, p)) / 3, 1 / p); }
    const L = Math.hypot(s.b[0] - s.a[0], s.b[1] - s.a[1], s.b[2] - s.a[2]);
    return Math.PI * (s.r1 + s.r2) * L + 2 * Math.PI * (s.r1 * s.r1 + s.r2 * s.r2);
  }
  function seedPoint(s, R) {
    const u = R() * 2 - 1, th = R() * Math.PI * 2, w = Math.sqrt(1 - u * u);
    const dir = [w * Math.cos(th), u, w * Math.sin(th)];
    if (s.t === 'e') {
      let x = dir[0] * s.r[0], z = dir[2] * s.r[2];
      if (s.ry) { const a = x * s.cr + z * s.sr, b = -x * s.sr + z * s.cr; x = a; z = b; }
      return [s.c[0] + x, s.c[1] + dir[1] * s.r[1], s.c[2] + z];
    }
    const t = R(), r = s.r1 + (s.r2 - s.r1) * t;
    return [s.a[0] + (s.b[0] - s.a[0]) * t + dir[0] * r, s.a[1] + (s.b[1] - s.a[1]) * t + dir[1] * r, s.a[2] + (s.b[2] - s.a[2]) * t + dir[2] * r];
  }
  /* Superfície → N pontos espalhados por igual (com normais), projetando sementes na superfície e afinando por distância mínima. */
  function surface(parts, N, seed, floor) {
    const f = field(parts, floor), R = rng(seed || 7);
    const areas = parts.map(areaOf), tot = areas.reduce((a, b) => a + b, 0);
    const cand = [];
    const M2 = Math.ceil(N * 3.2);
    for (let i = 0; i < parts.length; i++) {
      const n = Math.max(4, Math.round(M2 * areas[i] / tot));
      for (let j = 0; j < n; j++) {
        let p = seedPoint(parts[i], R), ok = false;
        for (let it = 0; it < 6; it++) {
          const d = f(p);
          if (Math.abs(d) < 0.0006) { ok = true; break; }
          const g = grad(f, p);
          p = [p[0] - g[0] * d, p[1] - g[1] * d, p[2] - g[2] * d];
        }
        if (ok) cand.push(p);
      }
    }
    // afina: distância mínima entre pontos (grade de hash)
    let area = 0;   // estimativa da área real pelo número de candidatos que sobraram
    area = tot * 0.62;
    let dmin = Math.sqrt(area / N) * 0.86;
    let out = [];
    for (let pass = 0; pass < 4; pass++) {
      out = []; const cell = dmin, grid = new Map();
      const key = (x, y, z) => x * 73856093 ^ y * 19349663 ^ z * 83492791;
      for (let i = cand.length - 1; i > 0; i--) { const j = Math.floor(R() * (i + 1)); [cand[i], cand[j]] = [cand[j], cand[i]]; }
      for (const p of cand) {
        const gx = Math.floor(p[0] / cell), gy = Math.floor(p[1] / cell), gz = Math.floor(p[2] / cell);
        let near = false;
        for (let a = -1; a <= 1 && !near; a++) for (let b = -1; b <= 1 && !near; b++) for (let c = -1; c <= 1 && !near; c++) {
          const L = grid.get(key(gx + a, gy + b, gz + c));
          if (L) for (const q of L) { if (sq(q[0] - p[0]) + sq(q[1] - p[1]) + sq(q[2] - p[2]) < dmin * dmin) { near = true; break; } }
        }
        if (near) continue;
        out.push(p);
        const k = key(gx, gy, gz); (grid.get(k) || grid.set(k, []).get(k)).push(p);
      }
      if (out.length >= N * 0.97 && out.length <= N * 1.15) break;
      dmin *= Math.sqrt(out.length / N);
    }
    // exatamente N
    while (out.length > N) out.splice(Math.floor(R() * out.length), 1);
    while (out.length < N) out.push(out[Math.floor(R() * out.length)]);
    const pos = new Float32Array(N * 3), nor = new Float32Array(N * 3);
    out.forEach((p, i) => { const g = grad(f, p); pos.set(p, i * 3); nor.set(g, i * 3); });
    return { pos, nor, f };
  }

  // ================================================================== ANATOMIA (camadas internas)
  // Cores (índice na paleta do holograma; 0 = a cor do tema, usada na pele)
  const C = { muscle: 1, tendon: 2, bone: 3, brain: 4, lung: 5, heart: 6, liver: 7, stomach: 8, intestine: 9, colon: 10, kidney: 11,
              spleen: 12, pancreas: 13, gall: 14, bladder: 15, artery: 16, vein: 17, airway: 18, eye: 19, thyroid: 20 };
  const PALETTE = [
    [255, 84, 104], [246, 226, 218], [232, 244, 255], [255, 150, 214], [122, 186, 255], [255, 56, 88], [236, 112, 82], [255, 172, 112],
    [255, 196, 210], [242, 162, 96], [255, 104, 140], [178, 108, 255], [255, 214, 100], [70, 222, 140], [255, 226, 96], [255, 70, 70],
    [92, 132, 255], [160, 232, 255], [236, 248, 255], [255, 178, 72]];
  // tubo por uma linha de pontos (raios por ponto ou um só)
  function tube(pts, r, k) {
    const out = [];
    for (let i = 0; i < pts.length - 1; i++) {
      const r1 = Array.isArray(r) ? r[i] : r, r2 = Array.isArray(r) ? r[i + 1] : r;
      out.push(cone(pts[i], pts[i + 1], r1, r2, k ?? 0.004));
    }
    return out;
  }
  const lerp3 = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
  // curva suave (Catmull-Rom) passando pelos pontos
  function spline(P, per) {
    const out = [];
    for (let i = 0; i < P.length - 1; i++) {
      const p0 = P[Math.max(0, i - 1)], p1 = P[i], p2 = P[i + 1], p3 = P[Math.min(P.length - 1, i + 2)];
      for (let k = 0; k < per; k++) {
        const t = k / per, t2 = t * t, t3 = t2 * t;
        out.push([0, 1, 2].map(j => 0.5 * ((2 * p1[j]) + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2 + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3)));
      }
    }
    out.push(P[P.length - 1]);
    return out;
  }
  const SIDES = [[-1, 'direito', 'direita'], [1, 'esquerdo', 'esquerda']];   // x < 0 = lado direito do paciente
  const mx = (p, s) => [p[0] * s, p[1], p[2]];

  // ---------------------------------------------------------------- músculos
  function muscleGroups() {
    // Cada músculo é um volume embaixo da pele. A camada usa a PRÓPRIA pele do corpo: cada ponto da pele
    // pertence ao músculo mais próximo (as divisões viram sulcos) e tem a direção das fibras desse músculo.
    // Os grupos "tendão" são as partes brancas: linha alba, joelhos, punhos, tornozelos, fáscia das costas...
    const G = [];
    const add = (name, fact, parts, o) => G.push(Object.assign({ name, fact, parts, col: C.muscle, fiber: true, w: 1 }, o || {}));
    const T = (name, fact, parts, o) => add(name, fact, parts, Object.assign({ col: C.tendon, fiber: !!(o && (o.axis || o.toward)) }, o || {}));
    // cabeça: músculos do rosto e da mastigação; o "couro cabeludo" é um tendão largo (gálea)
    T('Gálea aponeurótica', 'o "tendão" que cobre o alto da cabeça', [ell([0, 1.70, -0.02], [0.07, 0.042, 0.085], 0.02), ell([0, 1.64, -0.075], [0.055, 0.05, 0.03], 0.02)], { axis: [0, 0.2, 1] });
    add('Músculos da face', 'mais de 40 músculos fazem as expressões', [ell([0, 1.60, 0.07], [0.04, 0.05, 0.022], 0.02), ell([0, 1.545, 0.055], [0.03, 0.02, 0.02], 0.015)], { axis: [0, 1, 0] });
    SIDES.forEach(([s, m, f]) => {
      const S2 = (p) => mx(p, s);
      add('Temporal ' + m, 'fecha a boca (mastigação)', [ell(S2([0.07, 1.65, -0.005]), [0.012, 0.035, 0.045], 0.01)], { toward: S2([0.06, 1.58, 0.02]) });
      add('Masseter ' + m, 'o músculo mais forte pelo tamanho', [ell(S2([0.052, 1.56, 0.035]), [0.014, 0.03, 0.022], 0.01)], { axis: [0, 1, 0.3] });
      // pescoço, ombro e tronco
      add('Esternocleidomastoideo ' + m, 'vira e inclina a cabeça', [cone(S2([0.058, 1.585, -0.02]), S2([0.018, 1.44, 0.06]), 0.013, 0.011, 0.008)], { axis: [s * -0.3, 1, 0.5] });
      add('Trapézio ' + m, 'sobe os ombros · vai até o meio das costas', [cone(S2([0.035, 1.50, -0.045]), S2([0.16, 1.43, -0.035]), 0.026, 0.022, 0.015),
        ell(S2([0.07, 1.36, -0.092]), [0.06, 0.08, 0.02], 0.02), ell(S2([0.035, 1.24, -0.095]), [0.035, 0.08, 0.016], 0.02)], { toward: S2([0.03, 1.40, -0.09]) });
      add('Deltoide ' + m, 'levanta o braço', [ell(S2([0.188, 1.38, -0.008]), [0.054, 0.066, 0.056], 0.015)], { toward: S2([0.225, 1.25, -0.01]) });
      add('Peitoral maior ' + m, 'leva o braço para a frente', [ell(S2([0.078, 1.332, 0.068]), [0.074, 0.058, 0.044], 0.025), ell(S2([0.07, 1.388, 0.066]), [0.058, 0.03, 0.03], 0.02), ell(S2([0.13, 1.355, 0.03]), [0.04, 0.035, 0.032], 0.02)], { toward: S2([0.2, 1.36, 0.0]) });
      add('Serrátil anterior ' + m, 'segura a escápula nas costelas · os "dedos" do lado', [ell(S2([0.13, 1.25, 0.03]), [0.024, 0.06, 0.045], 0.015)], { axis: [s * 1, 0.7, 0] });
      add('Oblíquo externo ' + m, 'gira e dobra o tronco', [ell(S2([0.112, 1.085, 0.03]), [0.04, 0.095, 0.06], 0.02)], { axis: [s * -0.7, -1, 0.4] });
      add('Grande dorsal ' + m, 'puxa o braço para baixo e para trás', [ell(S2([0.105, 1.20, -0.07]), [0.06, 0.12, 0.035], 0.02)], { toward: S2([0.17, 1.33, -0.03]) });
      add('Infraespinal ' + m, 'gira o braço para fora (manguito rotador)', [ell(S2([0.115, 1.33, -0.1]), [0.04, 0.045, 0.012], 0.01)], { toward: S2([0.19, 1.37, -0.04]) });
      add('Eretor da espinha ' + m, 'mantém a coluna de pé', [ell(S2([0.032, 1.15, -0.085]), [0.022, 0.20, 0.022], 0.02)], { axis: [0, 1, 0] });
      add('Glúteo médio ' + m, 'equilibra a pelve ao andar', [ell(S2([0.12, 0.965, -0.035]), [0.04, 0.045, 0.05], 0.02)], { toward: S2([0.15, 0.885, 0.0]) });
      add('Glúteo máximo ' + m, 'o maior músculo do corpo', [ell(S2([0.072, 0.912, -0.052]), [0.078, 0.084, 0.064], 0.025)], { toward: S2([0.15, 0.84, -0.02]) });
      // braço
      add('Bíceps ' + m, 'dobra o cotovelo', [ell(S2([0.212, 1.262, 0.008]), [0.031, 0.075, 0.031], 0.015)], { axis: [0, 1, 0] });
      add('Tríceps ' + m, 'estica o cotovelo', [ell(S2([0.222, 1.255, -0.036]), [0.033, 0.095, 0.03], 0.015)], { axis: [0, 1, 0] });
      add('Braquial ' + m, 'o músculo que mais força faz ao dobrar o cotovelo', [ell(S2([0.236, 1.16, -0.01]), [0.028, 0.04, 0.028], 0.015)], { axis: [0, 1, 0] });
      add('Braquiorradial ' + m, 'dobra o cotovelo com a mão de lado', [cone(S2([0.252, 1.15, -0.005]), S2([0.284, 0.93, 0.012]), 0.02, 0.01, 0.01)], { axis: [0.15, -1, 0.05] });
      add('Flexores do antebraço ' + m, 'fecham a mão e dobram o punho', [cone(S2([0.226, 1.10, 0.0]), S2([0.268, 0.93, 0.015]), 0.024, 0.013, 0.012)], { axis: [0.15, -1, 0.05] });
      add('Extensores do antebraço ' + m, 'abrem a mão e esticam o punho', [cone(S2([0.24, 1.10, -0.035]), S2([0.272, 0.93, -0.012]), 0.022, 0.012, 0.012)], { axis: [0.15, -1, 0.05] });
      T('Tendões do punho ' + m, 'o retináculo: uma "pulseira" que segura os tendões', [ell(S2([0.273, 0.905, 0.003]), [0.03, 0.02, 0.026], 0.01), ell(S2([0.268, 0.95, 0.018]), [0.02, 0.03, 0.01], 0.01)], { axis: [1, 0, 0] });
      add('Músculos da mão ' + f, '34 músculos movem cada mão', [ell(S2([0.283, 0.822, 0.010]), [0.034, 0.04, 0.014], 0.018), cone(S2([0.304, 0.842, 0.016]), S2([0.334, 0.791, 0.026]), 0.010, 0.008, 0.01)],
        { axis: [0, 1, 0], region: 'Mão ' + f });
      T('Tendões da mão ' + f, 'os tendões que movem os dedos', [...[[0.024, 0.074], [0.008, 0.081], [-0.008, 0.077], [-0.024, 0.062]].map(([dx, len]) =>
        cone(S2([0.283 + dx * 0.8, 0.80, 0.012]), S2([0.283 + dx * 1.25, 0.778 - len, 0.012]), 0.0075, 0.006, 0.006))], { axis: [0, 1, 0], region: 'Mão ' + f });
      T('Cotovelo ' + m, 'ponta do cotovelo (olécrano)', [ell(S2([0.236, 1.125, -0.05]), [0.018, 0.02, 0.012], 0.008)], { axis: [0, 1, 0] });
      // quadril e perna
      add('Tensor da fáscia lata ' + m, 'estabiliza o quadril', [ell(S2([0.14, 0.875, 0.022]), [0.026, 0.06, 0.028], 0.015)], { axis: [0.15, 1, 0] });
      T('Trato iliotibial ' + m, 'faixa forte do lado de fora da coxa', [cone(S2([0.162, 0.83, -0.008]), S2([0.142, 0.53, -0.004]), 0.014, 0.012, 0.006)], { axis: [0, 1, 0] });
      add('Iliopsoas ' + m, 'levanta a coxa · liga a coluna à perna', [ell(S2([0.085, 0.905, 0.05]), [0.025, 0.045, 0.025], 0.015)], { axis: [0.3, 1, 0] });
      add('Sartório ' + m, 'o músculo mais longo do corpo', tube([S2([0.135, 0.95, 0.06]), S2([0.105, 0.78, 0.062]), S2([0.07, 0.62, 0.038]), S2([0.068, 0.50, -0.008])], 0.011), { axis: [s * 0.3, 1, 0] });
      add('Reto femoral ' + m, 'parte do quadríceps · estica o joelho', [ell(S2([0.097, 0.715, 0.046]), [0.032, 0.15, 0.03], 0.015)], { axis: [0, 1, 0] });
      add('Vasto lateral ' + m, 'parte do quadríceps · o maior dos quatro', [ell(S2([0.128, 0.69, 0.016]), [0.03, 0.16, 0.042], 0.015)], { axis: [0, 1, 0] });
      add('Vasto medial ' + m, 'parte do quadríceps · a "gota" acima do joelho', [ell(S2([0.068, 0.585, 0.03]), [0.033, 0.085, 0.034], 0.015)], { axis: [s * 0.4, 1, 0] });
      add('Adutores ' + m + 's', 'fecham as pernas', [ell(S2([0.05, 0.75, 0.0]), [0.034, 0.12, 0.046], 0.015)], { axis: [s * 0.3, 1, 0] });
      add('Bíceps femoral ' + m, 'posterior da coxa (lado de fora) · dobra o joelho', [ell(S2([0.115, 0.70, -0.05]), [0.03, 0.15, 0.03], 0.015)], { axis: [0, 1, 0] });
      add('Semitendinoso ' + m, 'posterior da coxa (lado de dentro) · dobra o joelho', [ell(S2([0.075, 0.70, -0.048]), [0.03, 0.15, 0.03], 0.015)], { axis: [0, 1, 0] });
      T('Joelho ' + m, 'patela, tendão patelar e ligamentos', [ell(S2([0.098, 0.502, 0.034]), [0.027, 0.034, 0.022], 0.012), cone(S2([0.098, 0.47, 0.044]), S2([0.098, 0.432, 0.034]), 0.011, 0.01, 0.006),
        ell(S2([0.098, 0.498, -0.032]), [0.024, 0.022, 0.014], 0.01)], { axis: [0, 1, 0] });
      add('Gastrocnêmio ' + m, 'a "batata da perna" · fica na ponta do pé', [ell(S2([0.085, 0.37, -0.032]), [0.03, 0.09, 0.034], 0.015), ell(S2([0.115, 0.365, -0.028]), [0.03, 0.085, 0.033], 0.015)], { axis: [0, 1, 0] });
      add('Sóleo ' + m, 'embaixo da panturrilha · ajuda a ficar de pé', [ell(S2([0.1, 0.235, -0.03]), [0.035, 0.07, 0.03], 0.015)], { axis: [0, 1, 0] });
      add('Tibial anterior ' + m, 'levanta a ponta do pé', [ell(S2([0.113, 0.30, 0.022]), [0.018, 0.14, 0.02], 0.012)], { axis: [0, 1, 0] });
      add('Fibulares ' + m, 'giram o pé para fora', [ell(S2([0.128, 0.30, -0.006]), [0.015, 0.12, 0.02], 0.012)], { axis: [0, 1, 0] });
      T('Canela ' + f, 'aqui a tíbia fica logo abaixo da pele', [cone(S2([0.086, 0.44, 0.03]), S2([0.088, 0.13, 0.02]), 0.01, 0.009, 0.006)], { axis: [0, 1, 0] });
      T('Tendão de Aquiles ' + m, 'o tendão mais forte do corpo', [cone(S2([0.1, 0.20, -0.042]), S2([0.1, 0.065, -0.047]), 0.012, 0.009, 0.01)], { axis: [0, 1, 0] });
      T('Tornozelo ' + m, 'retináculo: a "tornozeleira" dos tendões', [ell(S2([0.1, 0.10, -0.004]), [0.036, 0.02, 0.036], 0.01)], { axis: [1, 0, 0] });
      T('Tendões do pé ' + m, 'os tendões que levantam os dedos', [ell(S2([0.104, 0.04, 0.050]), [0.03, 0.03, 0.08], 0.03), ell(S2([0.110, 0.020, 0.124]), [0.033, 0.018, 0.028], 0.02)],
        { axis: [0, -0.35, 1], region: 'Pé ' + m });
      add('Músculos do pé ' + m, '20 músculos pequenos em cada pé', [ell(S2([0.100, 0.040, -0.030]), [0.027, 0.034, 0.034], 0.025), ell(S2([0.108, 0.014, 0.04]), [0.036, 0.012, 0.09], 0.02),
        ell(S2([0.13, 0.03, 0.04]), [0.012, 0.02, 0.06], 0.015)], { axis: [0, 0, 1], region: 'Pé ' + m });
      T('Ligamento inguinal ' + m, 'a "dobra" entre a barriga e a coxa', [cone(S2([0.125, 0.96, 0.055]), S2([0.02, 0.875, 0.075]), 0.006, 0.006, 0.004)], { axis: [s, 0.8, 0] });
    });
    // abdome: o "tanquinho" em 4 gomos de cada lado + a linha branca do meio
    [1.205, 1.14, 1.075, 0.995].forEach((y, k) => SIDES.forEach(([s]) => add('Reto abdominal', 'o "tanquinho" · flexiona o tronco',
      [ell(mx([0.032, y, 0.091 - k * 0.002], s), [0.028, k === 3 ? 0.048 : 0.031, 0.021], 0.01)], { axis: [0, 1, 0], region: 'Reto abdominal', seam: 0.0045 })));
    T('Linha alba', 'a linha branca no meio da barriga', [cone([0, 1.235, 0.098], [0, 0.93, 0.092], 0.0045, 0.0045, 0.003)], { axis: [0, 1, 0] });
    T('Centro do peito', 'os tendões dos peitorais se encontram sobre o esterno', [cone([0, 1.43, 0.084], [0, 1.24, 0.094], 0.0045, 0.0045, 0.003)], { axis: [0, 1, 0] });

    T('Fáscia toracolombar', 'o "losango" branco no fim das costas', [ell([0, 1.03, -0.09], [0.055, 0.075, 0.018], 0.02), cone([0, 1.46, -0.075], [0, 1.08, -0.093], 0.007, 0.007, 0.004)], { axis: [0, 1, 0] });
    T('Tendão do trapézio', 'o centro das costas, entre as escápulas', [ell([0, 1.43, -0.07], [0.022, 0.045, 0.02], 0.01)], { axis: [1, 0.15, 0] });
    return G;
  }

  /* Camada dos músculos em cima da PELE: cada ponto da pele fica com o músculo mais próximo.
     Na divisa entre dois músculos o ponto apaga (vira sulco); cada ponto ganha a direção das fibras. */
  const _gf = new Map();
  function gField(g) { if (!_gf.has(g)) _gf.set(g, field(g.parts)); return _gf.get(g); }
  function fiberDir(g, p, n) {
    let a = g.toward ? [g.toward[0] - p[0], g.toward[1] - p[1], g.toward[2] - p[2]] : (g.axis || [0, 1, 0]).slice();
    const d = a[0] * n[0] + a[1] * n[1] + a[2] * n[2];
    a = [a[0] - n[0] * d, a[1] - n[1] * d, a[2] - n[2] * d];
    let L = Math.hypot(a[0], a[1], a[2]);
    if (L < 1e-6) { a = [n[1], -n[0], 0]; L = Math.hypot(a[0], a[1], a[2]) || 1; }
    return [a[0] / L, a[1] / L, a[2] / L];
  }
  function muscleAt(groups, p) {
    let d1 = 1e9, d2 = 1e9, g1 = 0, g2 = 0;
    for (let k = 0; k < groups.length; k++) {
      const d = gField(groups[k])(p);
      if (d < d1) { d2 = d1; g2 = g1; d1 = d; g1 = k; } else if (d < d2) { d2 = d; g2 = k; }
    }
    return { g: g1, g2, d1, d2 };
  }
  function regionTable(groups) {
    const regions = [], idx = new Map(), of = [];
    groups.forEach(g => { const r = g.region || g.name; if (!idx.has(r)) { idx.set(r, regions.length); regions.push({ name: r, fact: g.fact }); } of.push(idx.get(r)); });
    return { regions, of };
  }
  // relevo: o meio do músculo fica na pele; perto da divisa o ponto afunda um pouco (o sulco aparece até no contorno)
  const shadeOf = (g) => { if (g.shade === undefined) { let h = 7; for (const ch of g.name) h = (h * 31 + ch.charCodeAt(0)) >>> 0; g.shade = 0.88 + 0.24 * ((h % 1000) / 1000); } return g.shade; };
  function fillMuscle(out, i, groups, of, m, p, nn) {
    const g = groups[m.g], t = Math.min(1, Math.max(0, (m.d2 - m.d1 - 0.0008) / 0.024)), gv = t * t * (3 - 2 * t);
    const inset = 0.0015 + 0.0045 * (1 - gv) * (1 - gv);
    out.pos[i * 3] = p[0] - nn[0] * inset; out.pos[i * 3 + 1] = p[1] - nn[1] * inset; out.pos[i * 3 + 2] = p[2] - nn[2] * inset;
    out.nor[i * 3] = nn[0]; out.nor[i * 3 + 1] = nn[1]; out.nor[i * 3 + 2] = nn[2];
    out.col[i] = g.col; out.reg[i] = of[m.g];
    // costura de tendão entre gomos do mesmo músculo (as faixas brancas que dividem o "tanquinho")
    if (g.seam && m.d2 - m.d1 < g.seam && (groups[m.g2].region || groups[m.g2].name) === (g.region || g.name)) {
      out.col[i] = C.tendon; out.tex[i] = 0.92; out.dir.set(fiberDir({ axis: [1, 0, 0] }, p, nn), i * 3); return;
    }
    // músculo: o "miolo" brilha e a divisa apaga (sulco); cada músculo com um tom levemente diferente. Tendão: fica claro.
    out.tex[i] = g.col === C.tendon ? 0.78 + 0.22 * gv : (0.03 + 0.97 * Math.pow(gv, 0.9)) * shadeOf(g);
    if (g.fiber) out.dir.set(fiberDir(g, p, nn), i * 3);
  }
  // a camada "fina": muito mais pontos na pele, só para desenhar (as fibras ficam contínuas, como num atlas)
  function muscleFine(groups, M) {
    const s = surface(bodyParts(), M, 13, 0), n = s.pos.length / 3, { regions, of } = regionTable(groups);
    const out = { pos: new Float32Array(n * 3), nor: new Float32Array(n * 3), col: new Uint8Array(n), reg: new Uint8Array(n), tex: new Float32Array(n),
                  dir: new Float32Array(n * 3), regions, hl: 0.0066 * Math.sqrt(6800 / n) };
    for (let i = 0; i < n; i++) {
      const p = [s.pos[i * 3], s.pos[i * 3 + 1], s.pos[i * 3 + 2]], nn = [s.nor[i * 3], s.nor[i * 3 + 1], s.nor[i * 3 + 2]];
      fillMuscle(out, i, groups, of, muscleAt(groups, p), p, nn);
    }
    return out;
  }
  function muscleSkinLayer(pele, groups) {
    const n = pele.pos.length / 3, { regions, of } = regionTable(groups);
    const out = { pos: new Float32Array(n * 3), nor: new Float32Array(n * 3), col: new Uint8Array(n), reg: new Uint8Array(n), tex: new Float32Array(n),
                  grp: new Uint8Array(n), dir: new Float32Array(n * 3), regions, hl: 0.0068 * Math.sqrt(6800 / n) };
    for (let i = 0; i < n; i++) {
      const p = [pele.pos[i * 3], pele.pos[i * 3 + 1], pele.pos[i * 3 + 2]], nn = [pele.nor[i * 3], pele.nor[i * 3 + 1], pele.nor[i * 3 + 2]];
      fillMuscle(out, i, groups, of, muscleAt(groups, p), p, nn);
    }
    return out;
  }
  // zoom num músculo: só a pele em cima dele, com muito mais pontos (sementes nos volumes, projetadas na pele)
  function muscleDetail(names, n) {
    const groups = muscleGroups(), skinF = field(bodyParts(), 0), R = rng(99);
    const sel = groups.map((g, k) => names.includes(g.region || g.name) ? k : -1).filter(k => k >= 0);
    if (!sel.length) return null;
    const areas = sel.map(k => groups[k].parts.reduce((a, s) => a + areaOf(s), 0)), tot = areas.reduce((a, b) => a + b, 0);
    const cand = [];
    sel.forEach((k, j) => {
      const m = Math.ceil(n * 3.2 * areas[j] / tot), parts = groups[k].parts;
      for (let c = 0; c < m; c++) {
        let p = seedPoint(parts[Math.floor(R() * parts.length)], R);
        p = [p[0] + (R() - 0.5) * 0.012, p[1] + (R() - 0.5) * 0.012, p[2] + (R() - 0.5) * 0.012];
        let ok = false;
        for (let it = 0; it < 7; it++) { const d = skinF(p); if (Math.abs(d) < 0.0005) { ok = true; break; } const g = grad(skinF, p); p = [p[0] - g[0] * d, p[1] - g[1] * d, p[2] - g[2] * d]; }
        if (!ok) continue;
        const ma = muscleAt(groups, p);
        if (sel.includes(ma.g)) cand.push({ p, ma });
      }
    });
    if (cand.length < 20) return null;
    // afina por distância mínima (pontos espalhados por igual), ajustando até dar ~n
    let dmin = Math.sqrt(tot * 0.5 / n) * 0.86, keep = [];
    const key = (x, y, z) => x * 73856093 ^ y * 19349663 ^ z * 83492791;
    for (let pass = 0; pass < 4; pass++) {
      keep = []; const grid = new Map(), cell = dmin;
      for (const c of cand) {
        const gx = Math.floor(c.p[0] / cell), gy = Math.floor(c.p[1] / cell), gz = Math.floor(c.p[2] / cell);
        let near = false;
        for (let a = -1; a <= 1 && !near; a++) for (let b = -1; b <= 1 && !near; b++) for (let e = -1; e <= 1 && !near; e++) {
          const L = grid.get(key(gx + a, gy + b, gz + e));
          if (L) for (const q of L) if (sq(q[0] - c.p[0]) + sq(q[1] - c.p[1]) + sq(q[2] - c.p[2]) < dmin * dmin) { near = true; break; }
        }
        if (near) continue;
        keep.push(c); const kk = key(gx, gy, gz); (grid.get(kk) || grid.set(kk, []).get(kk)).push(c.p);
      }
      if (keep.length >= n * 0.9 && keep.length <= n * 1.12) break;
      dmin *= Math.sqrt(keep.length / n);
    }
    if (keep.length > n) keep.length = n;
    const { regions, of } = regionTable(groups), m = keep.length;
    const out = { pos: new Float32Array(m * 3), nor: new Float32Array(m * 3), col: new Uint8Array(m), reg: new Uint8Array(m), tex: new Float32Array(m),
                  grp: new Uint8Array(m), dir: new Float32Array(m * 3), regions, hl: dmin * 0.85 };
    keep.forEach((c, i) => fillMuscle(out, i, groups, of, c.ma, c.p, grad(skinF, c.p)));
    return out;
  }

  // ---------------------------------------------------------------- esqueleto
  const spineZ = (y) => {   // curvas da coluna (vista de lado)
    const T = [[0.98, -0.055], [1.03, -0.045], [1.15, -0.07], [1.30, -0.075], [1.45, -0.045], [1.535, -0.025]];
    if (y <= T[0][0]) return T[0][1];
    for (let i = 1; i < T.length; i++) if (y <= T[i][0]) { const t = (y - T[i - 1][0]) / (T[i][0] - T[i - 1][0]); return T[i - 1][1] + (T[i][1] - T[i - 1][1]) * t; }
    return T[T.length - 1][1];
  };
  function boneGroups() {
    const G = [];
    const add = (name, fact, parts, o) => G.push(Object.assign({ name, fact, parts, col: C.bone, w: 1 }, o || {}));
    // crânio e mandíbula
    add('Crânio', '22 ossos · protege o cérebro', [ell([0, 1.648, -0.01], [0.069, 0.082, 0.088], 0.02), ell([0, 1.590, 0.045], [0.044, 0.032, 0.034], 0.02),
      ...SIDES.map(([s]) => cone(mx([0.045, 1.60, 0.045], s), mx([0.064, 1.597, -0.005], s), 0.008, 0.006, 0.01))], { w: 1.1 });
    add('Mandíbula', 'o único osso da cabeça que se move', tube(spline([[-0.052, 1.592, -0.004], [-0.047, 1.535, 0.03], [0, 1.513, 0.064], [0.047, 1.535, 0.03], [0.052, 1.592, -0.004]], 4), 0.0085));
    // coluna: 7 cervicais, 12 torácicas, 5 lombares
    const vert = [];
    for (let k = 0; k < 24; k++) {
      const y = k < 7 ? 1.528 - k * 0.0115 : k < 19 ? 1.445 - (k - 7) * 0.0225 : 1.168 - (k - 19) * 0.031;
      const r = k < 7 ? [0.012, 0.0055, 0.010] : k < 19 ? [0.015 + (k - 7) * 0.0004, 0.0085, 0.013] : [0.021, 0.011, 0.017];
      const z = spineZ(y);
      vert.push(ell([0, y, z + 0.012], r, 0.004), cone([0, y, z], [0, y - 0.01, z - (k < 7 ? 0.018 : 0.024)], 0.005, 0.0035, 0.004));
    }
    add('Coluna vertebral', '24 vértebras + sacro e cóccix · protege a medula', vert, { w: 1.2 });
    add('Sacro e cóccix', '5 vértebras fundidas + a "cauda"', [ell([0, 0.955, -0.068], [0.044, 0.055, 0.017], 0.01), cone([0, 0.905, -0.07], [0, 0.88, -0.06], 0.008, 0.004, 0.005)]);
    // costelas: 12 pares
    const ribs = [];
    const W = [0.062, 0.088, 0.108, 0.122, 0.13, 0.134, 0.135, 0.134, 0.13, 0.124, 0.112, 0.096];
    const sternY = (k) => 1.418 - k * 0.031;   // altura onde a costela k (0..6) chega no esterno
    for (let k = 0; k < 12; k++) {
      const yb = 1.445 - k * 0.0235, w = W[k], drop = k === 0 ? 0.03 : 0.055 + Math.min(k, 7) * 0.004;
      SIDES.forEach(([s]) => {
        const P = [[0.018, yb, spineZ(yb) + 0.01], [0.055, yb - 0.004, -0.086], [w * 0.92, yb - drop * 0.25, -0.055], [w, yb - drop * 0.5, 0.0]];
        if (k < 10) P.push([w * 0.82, yb - drop * 0.8, 0.058], [0.048 + (k > 6 ? (k - 6) * 0.012 : 0), yb - drop - 0.006, 0.086]);
        else P.push([w * 0.85, yb - drop * 0.62, 0.035]);
        ribs.push(...tube(spline(P.map(p => mx(p, s)), 3), 0.0055, 0.003));
        if (k < 7) ribs.push(...tube([mx(P[P.length - 1], s), mx([0.014, sternY(k), 0.094], s)], 0.005, 0.003));                 // cartilagem até o esterno
        else if (k < 10) ribs.push(...tube([mx(P[P.length - 1], s), mx([0.058 + (k - 7) * 0.006, sternY(6) - 0.035 - (k - 7) * 0.012, 0.088], s)], 0.004, 0.003));
      });
    }
    add('Costelas', '12 pares · as 2 últimas são "flutuantes"', ribs, { w: 1.4 });
    add('Esterno', 'o osso do meio do peito', [ell([0, 1.33, 0.097], [0.016, 0.085, 0.008], 0.01), cone([0, 1.25, 0.096], [0, 1.225, 0.09], 0.008, 0.004, 0.004)]);
    SIDES.forEach(([s, m, f]) => {
      add('Clavícula ' + f, 'liga o braço ao tronco', tube(spline([mx([0.016, 1.44, 0.075], s), mx([0.09, 1.448, 0.062], s), mx([0.165, 1.452, 0.002], s)], 3), 0.0068));
      add('Escápula ' + f, 'a "asa" das costas', [ell(mx([0.105, 1.335, -0.094], s), [0.052, 0.072, 0.010], 0.015, s * 0.45), cone(mx([0.07, 1.39, -0.1], s), mx([0.165, 1.42, -0.05], s), 0.006, 0.006, 0.006)]);
      add('Úmero ' + m, 'o osso do braço', [ell(mx([0.188, 1.392, -0.012], s), [0.024, 0.024, 0.024], 0.01), cone(mx([0.192, 1.375, -0.014], s), mx([0.232, 1.14, -0.02], s), 0.013, 0.011, 0.008), ell(mx([0.234, 1.125, -0.02], s), [0.03, 0.012, 0.016], 0.01)]);
      add('Ulna ' + f, 'osso do antebraço (lado do dedo mínimo)', [cone(mx([0.226, 1.118, -0.03], s), mx([0.262, 0.882, -0.006], s), 0.0085, 0.006, 0.005)]);
      add('Rádio ' + m, 'osso do antebraço (lado do polegar)', [cone(mx([0.249, 1.11, -0.01], s), mx([0.287, 0.885, 0.01], s), 0.007, 0.0095, 0.005)]);
      const hand = [ell(mx([0.279, 0.866, 0.006], s), [0.022, 0.011, 0.009], 0.006)];
      [[0.024, 0.074], [0.008, 0.081], [-0.008, 0.077], [-0.024, 0.062]].forEach(([dx, len]) => {
        const x0 = 0.279 + dx * 0.6, x1 = 0.283 + dx, x2 = 0.283 + dx * 1.25;
        hand.push(...tube([mx([x0, 0.856, 0.008], s), mx([x1, 0.785, 0.01], s)], 0.0042, 0.003), ...tube([mx([x1, 0.778, 0.01], s), mx([x2, 0.778 - len * 0.98, 0.012], s)], 0.0036, 0.003));
      });
      hand.push(...tube([mx([0.292, 0.853, 0.012], s), mx([0.312, 0.823, 0.02], s), mx([0.333, 0.792, 0.026], s)], 0.0045, 0.003));
      add('Ossos da mão ' + f, '27 ossos em cada mão', hand, { w: 0.9 });
      add('Pelve ' + f, 'ílio, ísquio e púbis', [ell(mx([0.098, 0.975, -0.018], s), [0.044, 0.04, 0.009], 0.014, s * 0.85), ell(mx([0.09, 0.905, 0.0], s), [0.026, 0.026, 0.024], 0.01),
        ...tube(spline([mx([0.045, 0.985, -0.066], s), mx([0.1, 1.022, -0.042], s), mx([0.135, 1.012, 0.0], s), mx([0.124, 0.958, 0.044], s), mx([0.108, 0.93, 0.03], s)], 3), [0.006, 0.007, 0.008, 0.009, 0.009, 0.009, 0.009, 0.009, 0.008, 0.008, 0.007, 0.007, 0.007], 0.006),
        cone(mx([0.085, 0.892, 0.018], s), mx([0.012, 0.872, 0.058], s), 0.011, 0.012, 0.008), cone(mx([0.075, 0.885, -0.01], s), mx([0.06, 0.845, -0.03], s), 0.013, 0.012, 0.008),
        cone(mx([0.06, 0.845, -0.03], s), mx([0.02, 0.856, 0.05], s), 0.007, 0.007, 0.006)], { w: 1.1 });
      add('Fêmur ' + m, 'o maior e mais forte osso do corpo', [ell(mx([0.086, 0.905, 0.004], s), [0.021, 0.021, 0.021], 0.008), cone(mx([0.09, 0.9, 0.004], s), mx([0.135, 0.882, 0.0], s), 0.014, 0.016, 0.008),
        cone(mx([0.132, 0.862, 0.0], s), mx([0.101, 0.52, 0.004], s), 0.014, 0.013, 0.008), ell(mx([0.098, 0.505, 0.0], s), [0.037, 0.021, 0.029], 0.01)]);
      add('Patela ' + f, 'a "rótula" do joelho', [ell(mx([0.098, 0.506, 0.046], s), [0.019, 0.023, 0.008], 0.005)]);
      add('Tíbia ' + f, 'a "canela"', [ell(mx([0.098, 0.48, 0.0], s), [0.035, 0.012, 0.029], 0.01), cone(mx([0.096, 0.47, 0.006], s), mx([0.094, 0.092, -0.004], s), 0.016, 0.012, 0.008), ell(mx([0.088, 0.08, -0.008], s), [0.014, 0.014, 0.016], 0.006)]);
      add('Fíbula ' + f, 'o osso fino ao lado da tíbia', [cone(mx([0.124, 0.47, -0.016], s), mx([0.122, 0.078, -0.016], s), 0.0062, 0.0072, 0.004)]);
      const foot = [ell(mx([0.1, 0.040, -0.034], s), [0.018, 0.024, 0.034], 0.008), ell(mx([0.1, 0.068, -0.012], s), [0.017, 0.014, 0.022], 0.008), ell(mx([0.103, 0.052, 0.024], s), [0.022, 0.015, 0.02], 0.008)];
      [-0.022, -0.011, 0, 0.011, 0.022].forEach((dx, k) => {
        const xa = 0.104 + dx * 0.7, xb = 0.106 + dx * 1.15;
        foot.push(...tube([mx([xa, 0.044, 0.04], s), mx([xb, 0.022, 0.112], s)], k === 0 ? 0.0058 : 0.0042, 0.003), ...tube([mx([xb, 0.021, 0.118], s), mx([xb + dx * 0.08, 0.016, 0.142 - k * 0.006], s)], 0.004, 0.003));
      });
      add('Ossos do pé ' + m, '26 ossos em cada pé', foot, { w: 0.9 });
    });
    return G;
  }

  // ---------------------------------------------------------------- órgãos (e os vasos principais)
  function organGroups() {
    const G = [];
    const add = (name, fact, parts, col, o) => G.push(Object.assign({ name, fact, parts, col, w: 1 }, o || {}));
    add('Cérebro', '~86 bilhões de neurônios · ~1,4 kg', [ell([-0.0325, 1.662, -0.008], [0.033, 0.056, 0.081], 0.003), ell([0.0325, 1.662, -0.008], [0.033, 0.056, 0.081], 0.003),
      ell([-0.019, 1.606, -0.058], [0.02, 0.024, 0.028], 0.006), ell([0.019, 1.606, -0.058], [0.02, 0.024, 0.028], 0.006),
      cone([0, 1.62, -0.03], [0, 1.53, -0.036], 0.012, 0.009, 0.01)], C.brain, { gyri: true, w: 1.3 });
    SIDES.forEach(([s, m]) => add('Olho ' + m, 'cerca de 2,4 cm de diâmetro', [ell(mx([0.031, 1.62, 0.066], s), [0.012, 0.012, 0.012], 0.004)], C.eye, { min: 18 }));
    add('Tireoide', 'controla o metabolismo', [ell([-0.016, 1.455, 0.038], [0.009, 0.019, 0.009], 0.006), ell([0.016, 1.455, 0.038], [0.009, 0.019, 0.009], 0.006), ell([0, 1.447, 0.044], [0.012, 0.006, 0.005], 0.006)], C.thyroid, { min: 22 });
    add('Traqueia e brônquios', 'leva o ar até os pulmões', [...tube([[0, 1.53, 0.022], [0, 1.40, 0.012]], 0.0092), ...tube([[0, 1.40, 0.012], [-0.042, 1.37, 0.004]], 0.0065), ...tube([[0, 1.40, 0.012], [0.042, 1.37, 0.004]], 0.0065)], C.airway, { min: 40, rings: true });
    add('Esôfago', 'leva a comida até o estômago · ~25 cm', tube(spline([[0, 1.51, -0.006], [0.0, 1.40, -0.026], [0.012, 1.27, -0.024], [0.026, 1.205, -0.002]], 4), 0.0068), C.stomach, { min: 30 });
    add('Pulmão direito', '3 lobos · ~3 litros de ar', [ell([-0.080, 1.322, 0.0], [0.066, 0.124, 0.084], 0.02)], C.lung, { grp: 2, w: 1 });
    add('Pulmão esquerdo', '2 lobos · tem o espaço do coração', [ell([0.084, 1.322, -0.008], [0.058, 0.118, 0.08], 0.02)], C.lung, { grp: 3, w: 1 });
    add('Coração', 'bate ~100 mil vezes por dia · ~300 g', [ell([0.026, 1.284, 0.036], [0.05, 0.054, 0.044], 0.02), cone([0.022, 1.286, 0.036], [0.07, 1.232, 0.058], 0.042, 0.011, 0.02),
      ell([-0.014, 1.315, 0.03], [0.026, 0.025, 0.025], 0.012), ell([0.036, 1.322, 0.002], [0.025, 0.02, 0.023], 0.012),
      ...tube([[0.012, 1.31, 0.03], [0.006, 1.352, 0.02], [0.004, 1.368, 0.004]], 0.011, 0.008), ...tube([[0.004, 1.30, 0.062], [-0.004, 1.345, 0.045], [-0.02, 1.355, 0.03]], 0.0095, 0.008)],
      C.heart, { grp: 1, w: 1.6, min: 260 });
    add('Fígado', 'o maior órgão interno · ~1,5 kg · mais de 500 funções', [ell([-0.06, 1.162, 0.022], [0.092, 0.052, 0.07], 0.025), ell([0.034, 1.18, 0.046], [0.054, 0.026, 0.04], 0.025),
      ell([-0.085, 1.128, 0.03], [0.055, 0.034, 0.058], 0.03), ell([-0.01, 1.14, 0.06], [0.03, 0.02, 0.02], 0.02)], C.liver, { w: 1.1 });
    add('Vesícula biliar', 'guarda a bile que o fígado produz', [ell([-0.042, 1.118, 0.074], [0.012, 0.024, 0.012], 0.006)], C.gall, { min: 30 });
    add('Estômago', 'cabe ~1,5 litro · o ácido digere a comida', tube(spline([[0.026, 1.205, 0.0], [0.062, 1.212, -0.004], [0.086, 1.16, 0.022], [0.07, 1.105, 0.046], [0.022, 1.088, 0.056], [-0.02, 1.1, 0.046]], 4),
      [0.028, 0.033, 0.038, 0.042, 0.043, 0.042, 0.04, 0.038, 0.035, 0.033, 0.03, 0.027, 0.024, 0.021, 0.019, 0.017, 0.015, 0.014, 0.013, 0.012, 0.012], 0.01), C.stomach, { w: 1.1 });
    add('Baço', 'filtra o sangue', [ell([0.116, 1.17, -0.046], [0.024, 0.05, 0.034], 0.01)], C.spleen, { min: 50 });
    add('Pâncreas', 'faz a insulina e sucos digestivos', tube(spline([[0.095, 1.135, -0.032], [0.04, 1.118, -0.018], [-0.02, 1.105, -0.004], [-0.035, 1.09, 0.008]], 3), [0.011, 0.012, 0.013, 0.014, 0.015, 0.016, 0.017, 0.018, 0.018, 0.018], 0.006), C.pancreas, { min: 60 });
    SIDES.forEach(([s, m]) => {
      const y = s < 0 ? 1.085 : 1.11;   // o direito fica mais baixo (por causa do fígado)
      add('Rim ' + m, 'filtra ~180 litros de sangue por dia', [ell(mx([0.068, y, -0.058], s), [0.022, 0.05, 0.021], 0.006), ell(mx([0.078, y, -0.058], s), [0.016, 0.042, 0.019], 0.01),
        ...tube(spline([mx([0.05, y - 0.012, -0.05], s), mx([0.045, 1.0, -0.035], s), mx([0.035, 0.93, 0.0], s), mx([0.016, 0.9, 0.03], s)], 3), 0.003, 0.002)], C.kidney, { min: 90 });
    });
    // intestino delgado: um tubo serpenteando dentro da barriga
    const sm = [];
    const rows = [1.045, 1.025, 1.005, 0.985, 0.965, 0.945];
    rows.forEach((y, k) => {
      const z = k % 2 ? 0.055 : 0.03, dir = k % 2 ? -1 : 1;
      for (let j = 0; j <= 4; j++) { const x = dir * (-0.06 + j * 0.03); sm.push([x, y + Math.sin(j * 1.7 + k) * 0.006, z + Math.cos(j * 2.1 + k) * 0.012]); }
    });
    add('Intestino delgado', '~6 metros · absorve os nutrientes', tube(spline(sm, 3), 0.0115, 0.006), C.intestine, { w: 1 });
    add('Intestino grosso', '~1,5 metro · absorve a água', [...tube(spline([[-0.10, 0.952, 0.03], [-0.106, 1.06, 0.03], [-0.088, 1.098, 0.042], [0, 1.062, 0.072], [0.098, 1.105, 0.034], [0.11, 0.97, 0.022],
      [0.07, 0.92, 0.042], [0.02, 0.93, 0.02], [0, 0.893, -0.035], [0, 0.862, -0.045]], 3), 0.02, 0.008)], C.colon, { w: 1 });
    add('Apêndice', 'um "dedinho" no começo do intestino grosso', [cone([-0.094, 0.944, 0.036], [-0.08, 0.905, 0.04], 0.0062, 0.0045, 0.004)], C.colon, { min: 50 });
    add('Bexiga', 'guarda até ~500 ml de urina', [ell([0, 0.886, 0.036], [0.034, 0.029, 0.029], 0.01)], C.bladder, { min: 60 });
    // vasos principais
    const aorta = spline([[0.02, 1.31, 0.03], [0.008, 1.365, 0.006], [0.018, 1.36, -0.036], [0.022, 1.25, -0.046], [0.016, 1.05, -0.04], [0.0, 0.985, -0.032]], 4);
    const art = [...tube(aorta, 0.0085, 0.004)];
    SIDES.forEach(([s]) => {
      art.push(...tube(spline([mx([0.0, 0.985, -0.032], s), mx([0.06, 0.92, 0.0], s), mx([0.09, 0.85, 0.022], s), mx([0.098, 0.52, -0.008], s), mx([0.1, 0.32, -0.012], s), mx([0.1, 0.1, -0.008], s)], 3), 0.0052, 0.003));
      art.push(...tube(spline([mx([0.012, 1.365, 0.004], s), mx([0.028, 1.45, 0.012], s), mx([0.034, 1.56, 0.004], s)], 3), 0.0042, 0.003));
      art.push(...tube(spline([mx([0.04, 1.37, 0.0], s), mx([0.17, 1.375, -0.01], s), mx([0.235, 1.12, 0.0], s), mx([0.27, 0.89, 0.01], s)], 3), 0.0038, 0.003));
    });
    add('Artérias', 'a aorta tem ~2,5 cm · o sangue sai do coração', art, C.artery, { w: 0.9, min: 200 });
    const vc = [...tube([[-0.022, 1.30, 0.03], [-0.022, 1.42, 0.002]], 0.0085), ...tube(spline([[-0.022, 1.26, 0.0], [-0.024, 1.12, -0.03], [-0.02, 0.99, -0.032]], 3), 0.0085)];
    SIDES.forEach(([s]) => vc.push(...tube(spline([mx([-0.02 * s, 0.99, -0.032], s), mx([0.07, 0.91, 0.004], s), mx([0.085, 0.84, 0.018], s), mx([0.092, 0.52, -0.016], s), mx([0.095, 0.1, -0.016], s)], 3), 0.0048, 0.003)));
    add('Veias', 'a veia cava traz o sangue de volta ao coração', vc, C.vein, { w: 0.8, min: 160 });
    return G;
  }

  /* Uma camada: N pontos divididos entre as partes (pela área, com um mínimo para as pequenas),
     com cor, região (nome), textura (fibras dos músculos, giros do cérebro) e grupo animado (coração, pulmões). */
  function buildLayer(groups, N, seed) {
    const areas = groups.map(g => g.parts.reduce((a, s) => a + areaOf(s), 0) * (g.w || 1));
    const mins = groups.map(g => g.min || 14);
    const tot = areas.reduce((a, b) => a + b, 0);
    const free = Math.max(0, N - mins.reduce((a, b) => a + b, 0));
    const want = areas.map((a, i) => mins[i] + Math.round(free * a / tot));
    let diff = N - want.reduce((a, b) => a + b, 0);
    for (let i = 0; diff !== 0; i = (i + 1) % want.length) { const d = diff > 0 ? 1 : -1; if (want[i] + d >= 4) { want[i] += d; diff -= d; } }
    const regions = [], regIdx = new Map();
    const P = [], NO = [], CO = [], RE = [], TX = [], GR = [];
    groups.forEach((g, gi) => {
      const rname = g.region || g.name;
      if (!regIdx.has(rname)) { regIdx.set(rname, regions.length); regions.push({ name: rname, fact: g.fact }); }
      const r = surface(g.parts, want[gi], (seed || 11) + gi * 7);
      // eixo das fibras (músculos): o eixo dado, ou o maior raio
      let ax = g.axis ? g.axis.slice() : [0, 1, 0]; { const n = Math.hypot(...ax) || 1; ax = ax.map(v => v / n); }
      for (let i = 0; i < want[gi]; i++) {
        const p = [r.pos[i * 3], r.pos[i * 3 + 1], r.pos[i * 3 + 2]], n = [r.nor[i * 3], r.nor[i * 3 + 1], r.nor[i * 3 + 2]];
        P.push(p); NO.push(n); CO.push(g.col); RE.push(regIdx.get(rname)); GR.push(g.grp || 0);
        let tx = 1;
        if (g.fiber) {   // listras ao longo do músculo: direção "atravessando" as fibras na superfície
          const ac = [ax[1] * n[2] - ax[2] * n[1], ax[2] * n[0] - ax[0] * n[2], ax[0] * n[1] - ax[1] * n[0]];
          const t = p[0] * ac[0] + p[1] * ac[1] + p[2] * ac[2];
          tx = 0.5 + 0.5 * Math.sin(t * 2 * Math.PI / 0.0075);
        } else if (g.gyri) {
          tx = 0.5 + 0.5 * Math.sin(p[0] * 210 + Math.sin(p[1] * 160) * 2.2) * Math.sin(p[2] * 190 + Math.sin(p[0] * 140) * 2);
        }
        TX.push(tx);
      }
    });
    // ordena por altura (faixas de 1,5 cm) e ângulo: a partícula i de cada camada fica perto da i das outras,
    // então a troca de camada é uma transformação no lugar, e não uma nuvem atravessando o corpo
    const ord = P.map((p, i) => i).sort((a, b) => {
      const ya = Math.floor(P[a][1] / 0.015), yb = Math.floor(P[b][1] / 0.015);
      if (ya !== yb) return ya - yb;
      return Math.atan2(P[a][2], P[a][0]) - Math.atan2(P[b][2], P[b][0]);
    });
    const out = { pos: new Float32Array(N * 3), nor: new Float32Array(N * 3), col: new Uint8Array(N), reg: new Uint8Array(N), tex: new Float32Array(N), grp: new Uint8Array(N), regions };
    ord.forEach((j, i) => {
      out.pos.set(P[j], i * 3); out.nor.set(NO[j], i * 3); out.col[i] = CO[j]; out.reg[i] = RE[j]; out.tex[i] = TX[j]; out.grp[i] = GR[j];
    });
    return out;
  }
  function sortLayer(L) {   // a pele também precisa da mesma ordem (altura + ângulo)
    const n = L.pos.length / 3, idx = Array.from({ length: n }, (_, i) => i);
    idx.sort((a, b) => {
      const ya = Math.floor(L.pos[a * 3 + 1] / 0.015), yb = Math.floor(L.pos[b * 3 + 1] / 0.015);
      if (ya !== yb) return ya - yb;
      return Math.atan2(L.pos[a * 3 + 2], L.pos[a * 3]) - Math.atan2(L.pos[b * 3 + 2], L.pos[b * 3]);
    });
    const pos = new Float32Array(n * 3), nor = new Float32Array(n * 3);
    idx.forEach((j, i) => { pos.set(L.pos.subarray(j * 3, j * 3 + 3), i * 3); nor.set(L.nor.subarray(j * 3, j * 3 + 3), i * 3); });
    return { pos, nor };
  }
  function anatomy(N, fineK) {
    const t0 = Date.now();
    const skin = surface(bodyParts(), N, 7, 0);
    const pele = sortLayer(skin);
    const mg = muscleGroups();
    const musculos = muscleSkinLayer(pele, mg);
    if (fineK > 0) musculos.fine = muscleFine(mg, Math.round(N * fineK));
    const esqueleto = buildLayer(boneGroups(), N, 31);
    const orgaos = buildLayer(organGroups(), N, 41);
    return { pele, musculos, esqueleto, orgaos, palette: PALETTE, ms: Date.now() - t0 };
  }

  // caminhos dos vasos (para o "fluxo de sangue" desenhado por cima, na camada dos órgãos)
  function vessels() {
    const A = [], V = [];
    A.push(spline([[0.02, 1.31, 0.03], [0.008, 1.365, 0.006], [0.018, 1.36, -0.036], [0.022, 1.25, -0.046], [0.016, 1.05, -0.04], [0.0, 0.985, -0.032]], 4));
    SIDES.forEach(([s]) => {
      A.push(spline([mx([0.0, 0.985, -0.032], s), mx([0.06, 0.92, 0.0], s), mx([0.09, 0.85, 0.022], s), mx([0.098, 0.52, -0.008], s), mx([0.1, 0.32, -0.012], s), mx([0.1, 0.1, -0.008], s)], 3));
      A.push(spline([mx([0.012, 1.365, 0.004], s), mx([0.028, 1.45, 0.012], s), mx([0.034, 1.56, 0.004], s)], 3));
      A.push(spline([mx([0.04, 1.37, 0.0], s), mx([0.17, 1.375, -0.01], s), mx([0.235, 1.12, 0.0], s), mx([0.27, 0.89, 0.01], s)], 3));
      V.push(spline([mx([0.095, 0.1, -0.016], s), mx([0.092, 0.52, -0.016], s), mx([0.085, 0.84, 0.018], s), mx([0.07, 0.91, 0.004], s), mx([-0.02 * s, 0.99, -0.032], s)], 3));
    });
    V.push(spline([[-0.02, 0.99, -0.032], [-0.024, 1.12, -0.03], [-0.022, 1.26, 0.0], [-0.012, 1.29, 0.03]], 3));
    V.push([[-0.022, 1.42, 0.002], [-0.022, 1.30, 0.03]]);
    return { arteries: A, veins: V };
  }
  // um pedaço só (para o zoom de perto): os grupos com esses nomes, com muito mais pontos
  function detail(layer, names, n) {
    if (layer === 'musculos') return muscleDetail(names, n);
    const src = { esqueleto: boneGroups, orgaos: organGroups }[layer];
    if (!src) return null;
    const gs = src().filter(g => names.includes(g.region || g.name));
    if (!gs.length) return null;
    return buildLayer(gs, n, 77);
  }
  return { bodyParts, surface, field, grad, rng, ell, cone, smin, anatomy, PALETTE, vessels, detail };
}
const HoloGeo = holoGeoFactory();
