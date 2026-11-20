// Athena · mapa em cartão e decisões (dado, moeda, roleta)

const fmtKm = (n) => Math.round(n).toLocaleString('pt-BR') + ' KM';
let mapCount = 0;
function showMapPopup(data) {
  clearPopups();
  const places = data.places || [];
  if (!places.length) { athenaSphere.earth(false); return; }
  const lay = popupLayer.getBoundingClientRect(), orb = document.getElementById('orb-wrap').getBoundingClientRect();
  const W = popupLayer.clientWidth, H = popupLayer.clientHeight;
  // o globo vai um pouco para a esquerda e o mapa ocupa a direita
  const ox = orb.left - lay.left + orb.width / 2, shift = -Math.min(150, W * 0.17);
  const globeRight = ox + shift + 130;
  const cw = Math.round(Math.max(320, Math.min(440, W - globeRight - 24)));
  if (athenaSphere.state !== 'earth') athenaSphere.earth(true);
  athenaSphere.locate(places, shift);

  const label = (places[0].cep ? 'CEP_' : 'MAP_') + String(++mapCount).padStart(2, '0');
  const card = document.createElement('div'); card.className = 'img-pop map'; card.style.width = cw + 'px';
  card._label = label; card._followShift = true; card._onClick = () => {};
  card._onRemove = () => { cancelAnimationFrame(hm._raf); if (athenaSphere.state === 'earth') athenaSphere.earth(false); };
  const head = document.createElement('div'); head.className = 'pop-head';
  const id = document.createElement('span'); id.className = 'pop-id'; id.textContent = '▸ ' + label + ' // GEO';
  const lock = document.createElement('span'); lock.className = 'pop-lock'; lock.textContent = '● LOCALIZANDO';
  const close = document.createElement('button'); close.className = 'pop-close'; close.textContent = '×'; close.title = 'Fechar';
  close.onclick = (e) => { e.stopPropagation(); removePopup(card); };
  const right = document.createElement('span'); right.style.cssText = 'display:flex;gap:8px;align-items:center'; right.append(lock, close);
  head.append(id, right);

  const view = document.createElement('div'); view.className = 'map-view';
  view.innerHTML = '<div class="map-tint"></div><div class="map-glow"></div><div class="map-sweep"></div>' +
    '<div class="map-zoom"></div><div class="map-coords"></div><div class="map-btns"><button class="map-btn" data-z="1" title="Aproximar">+</button>' +
    '<button class="map-btn" data-z="-1" title="Afastar">−</button><button class="map-btn" data-c="1" title="Centralizar">◎</button>' +
    '<button class="map-btn map-lbl" data-l="1" title="Nomes no mapa">Aa</button></div>';
  view.classList.add('style-' + mapStyle);
  const info = document.createElement('div'); info.className = 'map-info';
  const foot = document.createElement('div'); foot.className = 'pop-foot';
  foot.innerHTML = '<span class="pop-src"></span><span>' + (places.length === 2 ? 'ROTA' : 'ALVO') + '</span>';
  foot.querySelector('.pop-src').textContent = MAP_STYLES[mapStyle].credit;
  card.append(head, view, info, foot);

  // informações
  const gmaps = (p) => 'https://www.google.com/maps/search/?api=1&query=' + p.lat + ',' + p.lon;
  const chip = (box, text) => { const s2 = document.createElement('span'); s2.textContent = text; box.appendChild(s2); };
  const link = (box, text, href) => { const a = document.createElement('a'); a.textContent = text; a.href = href; a.target = '_blank'; a.rel = 'noopener noreferrer'; box.appendChild(a); };
  const sub = (p) => [p.city, p.country].filter(Boolean).join(', ').toUpperCase() || (p.full || '').toUpperCase();
  const where = (p) => [p.local_time ? '🕑 ' + p.local_time + (p.utc_offset_h !== undefined ? ' (UTC' + (p.utc_offset_h >= 0 ? '+' : '') + p.utc_offset_h + ')' : '') : '',
                        p.weather ? p.weather.icon + ' ' + p.weather.temp + '°C ' + p.weather.desc.toUpperCase() : ''].filter(Boolean);
  if (places.length === 2) {
    info.innerHTML = '<div class="map-title"></div><div class="map-big"></div><div class="map-sub"></div><div class="map-chips"></div>';
    info.querySelector('.map-title').textContent = places[0].name + ' ↔ ' + places[1].name;
    info.querySelector('.map-big').textContent = fmtKm(data.distance_km);
    info.querySelector('.map-sub').textContent = 'EM LINHA RETA · ' + sub(places[0]) + ' → ' + sub(places[1]);
    const ch = info.querySelector('.map-chips');
    places.forEach(p => where(p).length && chip(ch, p.name.toUpperCase() + ' · ' + where(p).join(' · ')));
    link(ch, '↗ ROTA NO GOOGLE MAPS', 'https://www.google.com/maps/dir/?api=1&origin=' + places[0].lat + ',' + places[0].lon + '&destination=' + places[1].lat + ',' + places[1].lon);
  } else {
    const p = places[0];
    info.innerHTML = '<div class="map-title"></div><div class="map-sub"></div><div class="map-chips"></div>';
    info.querySelector('.map-title').textContent = p.name;
    info.querySelector('.map-sub').textContent = p.cep ? [p.district, [p.city, p.state].filter(Boolean).join(' - ')].filter(Boolean).join(' · ').toUpperCase() : sub(p);
    const ch = info.querySelector('.map-chips');
    if (p.cep) chip(ch, '✉ CEP ' + p.cep);
    const sameCity = data.home && p.city && p.city.toLowerCase() === data.home.name.toLowerCase();
    if (sameCity) chip(ch, '📍 NA SUA CIDADE');
    else if (p.distance_home_km != null && data.home) chip(ch, '📍 ' + fmtKm(p.distance_home_km) + ' DE ' + data.home.name.toUpperCase());
    where(p).forEach(t => chip(ch, t));
    link(ch, '↗ GOOGLE MAPS', gmaps(p));
  }

  // posição: à direita do globo, centralizado na altura da esfera
  card.style.visibility = 'hidden'; popupLayer.appendChild(card);
  const ch2 = card.offsetHeight;
  const oy = orb.top - lay.top + orb.height / 2;
  card.style.left = Math.max(12, Math.min(W - cw - 12, globeRight + 18)) + 'px';
  card.style.top = Math.max(12, Math.min(H - ch2 - 12, oy - ch2 / 2)) + 'px';
  card.style.visibility = '';
  makeDraggable(card);
  const line = document.createElementNS(SVGNS, 'line');
  const dot = document.createElementNS(SVGNS, 'circle'); dot.setAttribute('r', 2.5);
  linkSvg.append(line, dot); card._line = line; card._dot = dot;
  saveFrac(card);
  const follow = () => { if (card.isConnected) { updateLink(card); requestAnimationFrame(follow); } };   // acompanha o globo indo para o lado
  requestAnimationFrame(follow);
  requestAnimationFrame(() => card.classList.add('show'));

  // mapa
  const hm = new HoloMap(view);
  const coords = view.querySelector('.map-coords'), zl = view.querySelector('.map-zoom');
  hm.onChange = () => { coords.textContent = 'LAT ' + hm.lat.toFixed(4) + ' · LON ' + hm.lon.toFixed(4); zl.textContent = 'ZOOM ' + hm.z.toFixed(1); };
  hm.setMarks(places);
  // começa vendo o planeta e mergulha até o alvo
  const mid = places.length === 2 ? places : [places[0]];
  hm.lat = mid.reduce((a, p) => a + p.lat, 0) / mid.length * 0.3; hm.lon = mid[0].lon; hm.z = 1.6; hm.render();
  let target;
  if (places.length === 2) {
    const s2 = Math.min(places[0].lat, places[1].lat), n2 = Math.max(places[0].lat, places[1].lat);
    let w = Math.min(places[0].lon, places[1].lon), e = Math.max(places[0].lon, places[1].lon);
    target = { lat: (s2 + n2) / 2, lon: (w + e) / 2, z: hm.fitZoom(s2, n2, w, e, 50) };
  } else {
    const p = places[0], bb = p.bbox;
    const z = bb ? hm.fitZoom(bb[0], bb[1], bb[2], bb[3], 30) : 12;
    target = { lat: p.lat, lon: p.lon, z: Math.min(16, Math.max(3, z)) };
  }
  setTimeout(() => {
    hm.flyTo(target.lat, target.lon, target.z, liteOn ? 1400 : 2800);
    setTimeout(() => { lock.textContent = '● ALVO TRAVADO'; logLine('ok', 'mapa: ' + places.map(p => p.name).join(' ↔ ') + ' na tela'); }, liteOn ? 1400 : 2800);
  }, 900);
  const paintStyle = () => {
    view.classList.toggle('style-sat', hm.style === 'sat'); view.classList.toggle('style-dark', hm.style === 'dark');
    view.querySelectorAll('.map-style button').forEach(b => b.classList.toggle('on', b.dataset.s === hm.style));
    foot.querySelector('.pop-src').textContent = MAP_STYLES[hm.style].credit;
  };
  view.querySelectorAll('.map-style button').forEach(b => {
    b.addEventListener('pointerdown', (e) => e.stopPropagation());
    b.onclick = (e) => { e.stopPropagation(); mapStyle = b.dataset.s; try { localStorage.setItem('athena_map_style', mapStyle); } catch (_) {} hm.setStyle(mapStyle); paintStyle(); };
  });
  paintStyle();
  hm.onStyle = () => paintStyle();
  const lblBtn = view.querySelector('.map-lbl');
  const paintLbl = () => { lblBtn.dataset.mode = mapLabels; lblBtn.title = { auto: 'Nomes: automático (surgem ao aproximar)', all: 'Nomes: sempre visíveis', off: 'Nomes: desligados' }[mapLabels]; };
  paintLbl();
  view.querySelectorAll('.map-btn').forEach(b => b.onclick = (e) => {
    e.stopPropagation();
    if (b.dataset.l) {   // automático → sempre → desligado
      mapLabels = { auto: 'all', all: 'off', off: 'auto' }[mapLabels];
      try { localStorage.setItem('athena_map_labels', mapLabels); } catch (_) {}
      paintLbl(); hm.render();
      logLine('info', 'nomes no mapa: ' + { auto: 'automático', all: 'sempre', off: 'desligados' }[mapLabels]);
    } else if (b.dataset.z) hm.zoomBy(+b.dataset.z); else hm.flyTo(target.lat, target.lon, target.z, 900);
  });
}

/* =====================================================================
   DECISÕES HOLOGRÁFICAS: dado, moeda, sorteio e roleta (o resultado vem
   sorteado do servidor; aqui é só a animação antes de revelar)
   ===================================================================== */
let decideCount = 0;
const PIPS = { 1: [4], 2: [0, 8], 3: [0, 4, 8], 4: [0, 2, 6, 8], 5: [0, 2, 4, 6, 8], 6: [0, 2, 3, 5, 6, 8] };
function dieFace(el, v, sides) {
  if (sides === 6) { el.querySelectorAll('i').forEach((p, k) => p.classList.toggle('on', PIPS[v].includes(k))); }
  else el.textContent = v;
}
// chama tick() cada vez mais devagar durante "ms" milissegundos e depois end()
function slowRoll(ms, tick, end) {
  const t0 = performance.now();
  const step = () => {
    const t = (performance.now() - t0) / ms;
    if (t >= 1) { end(); return; }
    tick(t);
    setTimeout(step, 35 + 260 * t * t);
  };
  step();
}
function runDecision(bubble, d) {
  const ms = liteOn ? 1500 : 2600;
  const label = { dice: 'DADO', coin: 'MOEDA', number: 'SORTEIO', choice: 'ROLETA' }[d.type] + '_' + String(++decideCount).padStart(2, '0');
  const card = document.createElement('div'); card.className = 'img-pop decide';
  card._label = label; card._onClick = () => {};
  const head = document.createElement('div'); head.className = 'pop-head';
  const id = document.createElement('span'); id.className = 'pop-id';
  id.textContent = '▸ ' + label + (d.type === 'dice' ? ' // ' + d.values.length + 'D' + d.sides : '');
  const lock = document.createElement('span'); lock.className = 'pop-lock'; lock.textContent = '● SORTEANDO';
  const close = document.createElement('button'); close.className = 'pop-close'; close.textContent = '×';
  close.onclick = (e) => { e.stopPropagation(); removePopup(card); };
  const right = document.createElement('span'); right.style.cssText = 'display:flex;gap:8px;align-items:center'; right.append(lock, close);
  head.append(id, right);
  const stage = document.createElement('div'); stage.className = 'dc-stage';
  const foot = document.createElement('div'); foot.className = 'dc-foot';
  card.append(head, stage, foot);
  const rnd = (n) => Math.floor(Math.random() * n);
  let tick, finish, ended = false;

  if (d.type === 'dice' || d.type === 'coin') {
    stage.classList.add('arena');
    stage.innerHTML = '<div class="dc-floor"></div><div class="dc-objs"></div>';
  }
  const objs = stage.querySelector('.dc-objs');
  const ease = (t) => 1 - Math.pow(1 - t, 3);
  // pulos: altura diminuindo a cada quique, termina no chão
  const hop = (t, H, n) => -H * Math.abs(Math.sin(Math.PI * n * t)) * Math.pow(1 - t, 1.6);
  const shadowOf = (el, wrap) => { const sh = document.createElement('div'); sh.className = 'dc-shadow'; stage.appendChild(sh); return sh; };
  const placeShadow = (sh, objEl, y) => {
    const r = objEl.getBoundingClientRect(), sr = stage.getBoundingClientRect();
    sh.style.left = (r.left - sr.left + r.width / 2) + 'px';
    const k = Math.max(0.35, 1 + y / 90); sh.style.transform = `scale(${k})`; sh.style.opacity = (0.25 + 0.6 * k).toFixed(2);
  };
  const impact = (objEl) => {   // onda de impacto + faíscas quando para
    const r = objEl.getBoundingClientRect(), sr = stage.getBoundingClientRect(), x = r.left - sr.left + r.width / 2;
    const rp = document.createElement('div'); rp.className = 'dc-ripple'; rp.style.left = x + 'px'; stage.appendChild(rp);
    if (!liteOn) for (let i = 0; i < 9; i++) {
      const sp = document.createElement('div'); sp.className = 'dc-spark'; sp.style.left = x + 'px';
      const ang = Math.PI * (0.1 + 0.8 * Math.random()), dist = 30 + Math.random() * 40;
      sp.style.setProperty('--dx', (Math.cos(ang) * dist * (Math.random() < .5 ? -1 : 1)).toFixed(0) + 'px');
      sp.style.setProperty('--dy', (-Math.sin(ang) * dist).toFixed(0) + 'px');
      sp.style.animationDelay = (Math.random() * 0.12) + 's'; stage.appendChild(sp); setTimeout(() => sp.remove(), 1100);
    }
    setTimeout(() => rp.remove(), 1000);
  };

  if (d.type === 'dice') {
    const small = d.values.length > 3, d6 = d.sides === 6;
    // orientação final que deixa a face sorteada de frente (frente=1, trás=6, direita=3, esquerda=4, cima=2, baixo=5)
    const FACE = { 1: [0, 0], 6: [0, 180], 3: [0, -90], 4: [0, 90], 2: [-90, 0], 5: [90, 0] };
    const dice = d.values.map((v, i) => {
      const wrap = document.createElement('div'); wrap.className = 'd3-lift';
      let el;
      if (d6) {
        el = document.createElement('div'); el.className = 'd3' + (small ? ' small' : '');
        [1, 2, 3, 4, 5, 6].forEach(n => { const f = document.createElement('div'); f.className = 'f f' + n; f.innerHTML = '<i></i>'.repeat(9);
          f.querySelectorAll('i').forEach((p, k) => p.classList.toggle('on', PIPS[n].includes(k))); el.appendChild(f); });
        const tilt = document.createElement('div'); tilt.className = 'd3-tilt'; tilt.appendChild(el); wrap.appendChild(tilt);
      } else {
        el = document.createElement('div'); el.className = 'dpoly' + (small ? ' small' : '');
        el.innerHTML = '<svg viewBox="-50 -50 100 100"><polygon class="shell" points="0,-48 41.6,-24 41.6,24 0,48 -41.6,24 -41.6,-24"/>' +
          '<polygon class="top" points="0,-27 23.4,13.5 -23.4,13.5"/>' +
          '<path class="facet" d="M0,-48 L0,-27 M41.6,-24 L23.4,13.5 M41.6,24 L23.4,13.5 M0,48 L23.4,13.5 M0,48 L-23.4,13.5 M-41.6,24 L-23.4,13.5 M-41.6,-24 L-23.4,13.5 M0,-27 L41.6,-24 M0,-27 L-41.6,-24"/>' +
          '<text x="0" y="1">?</text></svg>';
        wrap.appendChild(el);
      }
      objs.appendChild(wrap);
      const end = d6 ? FACE[v] : [0, 0];
      return { v, el, wrap, sh: shadowOf(), delay: i * 90,
               a0: [rnd(360), rnd(360), rnd(360)],
               a1: [end[0] + 360 * (2 + rnd(2)) * (Math.random() < .5 ? -1 : 1), end[1] + 360 * (2 + rnd(2)), 360 * (1 + rnd(2)) * (Math.random() < .5 ? -1 : 1)] };
    });
    const t0 = performance.now(), dur = ms;
    let landed = 0;
    const anim = (now) => {
      let running = false;
      dice.forEach(o => {
        const t = Math.max(0, Math.min(1, (now - t0 - o.delay) / dur)), e = ease(t);
        if (t < 1) running = true;
        const [x0, y0, z0] = o.a0, [x1, y1, z1] = o.a1;
        const y = hop(t, small ? 46 : 64, 2.5);
        if (d6) o.el.style.transform = `rotateX(${(x0 + (x1 - x0) * e).toFixed(1)}deg) rotateY(${(y0 + (y1 - y0) * e).toFixed(1)}deg) rotateZ(${(z0 + (z1 - z0) * e).toFixed(1)}deg)`;
        else { o.el.style.transform = `rotateY(${((y1 - y0) * (1 - e) * 0.5).toFixed(1)}deg) rotateZ(${((z1 - z0) * (1 - e) * 0.4).toFixed(1)}deg)`;
               if (t < 0.92) o.el.querySelector('text').textContent = rnd(d.sides) + 1; else o.el.querySelector('text').textContent = o.v; }
        o.wrap.style.transform = `translateY(${y.toFixed(1)}px)`;
        placeShadow(o.sh, o.wrap, y);
        if (t >= 1 && !o.landed) { o.landed = true; landed++; impact(o.wrap); }
      });
      if (running) requestAnimationFrame(anim); else done();
    };
    requestAnimationFrame(anim);
    tick = null;
    finish = () => { foot.innerHTML = d.values.length > 1 ? 'TOTAL <b></b>' : 'RESULTADO <b></b>'; foot.querySelector('b').textContent = d.total; };
    foot.textContent = 'ROLANDO...';
  } else if (d.type === 'coin') {
    const ring = (txt, id) => `<defs><path id="${id}" d="M50,50 m-36,0 a36,36 0 1,1 72,0 a36,36 0 1,1 -72,0"/></defs>` +
      `<text textLength="222" lengthAdjust="spacingAndGlyphs"><textPath href="#${id}" startOffset="0" textLength="222" lengthAdjust="spacingAndGlyphs">${txt}</textPath></text>`;
    const uid = 'c' + decideCount;
    const cara = `<svg viewBox="0 0 100 100">${ring('ATHENA • CARA • ATHENA • CARA • ', uid + 'a')}
      <circle class="line" cx="50" cy="50" r="28" stroke-width="1" opacity=".6"/>
      <path class="ink" d="M50 30 L63 66 H57.5 L54.4 57 H45.6 L42.5 66 H37 Z M47.3 52 H52.7 L50 43.6 Z"/>
      <path class="line" stroke-width="1.4" d="M34 64 C27 56 27 44 33 36 M66 64 C73 56 73 44 67 36"/>
      <path class="ink" d="M31 58 l-4 -2 l4 -1z M30 50 l-4 -1 l4 -2z M31 42 l-3 -3 l4 0z M69 58 l4 -2 l-4 -1z M70 50 l4 -1 l-4 -2z M69 42 l3 -3 l-4 0z"/></svg>`;
    const coroa = `<svg viewBox="0 0 100 100">${ring('COROA • ATHENA • COROA • ATHENA • ', uid + 'b')}
      <circle class="line" cx="50" cy="50" r="28" stroke-width="1" opacity=".6"/>
      <path class="ink" d="M33 60 L30 40 L40.5 49 L50 34 L59.5 49 L70 40 L67 60 Z"/>
      <rect class="ink" x="33" y="62" width="34" height="5" rx="1.5"/>
      <circle class="ink" cx="30" cy="38.5" r="2.6"/><circle class="ink" cx="50" cy="32" r="2.8"/><circle class="ink" cx="70" cy="38.5" r="2.6"/>
      <circle cx="50" cy="52" r="3" fill="#04121a"/><circle cx="41" cy="55" r="2" fill="#04121a"/><circle cx="59" cy="55" r="2" fill="#04121a"/></svg>`;
    const lift = document.createElement('div'); lift.className = 'coin3d-lift';
    const coin = document.createElement('div'); coin.className = 'coin3d';
    let edges = ''; for (let z = -4; z <= 4; z += 1) edges += `<div class="edge" style="transform:translateZ(${z}px)"></div>`;
    coin.innerHTML = edges + `<div class="face front">${cara}</div><div class="face back">${coroa}</div>`;
    lift.appendChild(coin); objs.appendChild(lift);
    const sh = shadowOf();
    const flips = liteOn ? 5 : 9, endX = 360 * flips + (d.value === 'COROA' ? 180 : 0), t0 = performance.now();
    const anim = (now) => {
      const t = Math.min(1, (now - t0) / ms);
      // sobe girando, desce, quica e balança antes de parar
      const air = Math.min(1, t / 0.78), e = ease(air);
      const up = t < 0.78 ? -44 * Math.sin(Math.PI * air) : hop((t - 0.78) / 0.22, 14, 1);
      const settle = t < 0.78 ? 0 : 14 * Math.sin((t - 0.78) / 0.22 * Math.PI * 3) * (1 - (t - 0.78) / 0.22);
      coin.style.transform = `rotateX(${(endX * e + settle).toFixed(1)}deg) rotateY(${(12 * Math.sin(t * 9) * (1 - t)).toFixed(1)}deg)`;
      lift.style.transform = `translateY(${up.toFixed(1)}px)`;
      placeShadow(sh, lift, up);
      if (t >= 0.78 && !lift._hit) { lift._hit = true; impact(lift); }
      if (t < 1) requestAnimationFrame(anim); else done();
    };
    requestAnimationFrame(anim);
    tick = null; finish = () => { foot.innerHTML = 'DEU <b></b>'; foot.querySelector('b').textContent = d.value; };
    foot.textContent = 'NO AR...';
  } else if (d.type === 'number') {
    stage.innerHTML = '<span class="dc-range"></span><div class="dc-number">--</div>';
    stage.querySelector('.dc-range').textContent = d.min + ' — ' + d.max;
    const num = stage.querySelector('.dc-number');
    tick = () => { num.textContent = d.min + rnd(d.max - d.min + 1); };
    finish = () => { num.textContent = d.value; foot.innerHTML = 'NÚMERO <b></b>'; foot.querySelector('b').textContent = d.value; };
    foot.textContent = 'SORTEANDO...';
  } else {
    const list = document.createElement('div'); list.className = 'dc-list'; stage.appendChild(list);
    const cap = (o) => o.charAt(0).toUpperCase() + o.slice(1);
    const opts = d.options.map(o => { const el = document.createElement('div'); el.className = 'dc-opt'; el.textContent = cap(o); list.appendChild(el); return el; });
    const win = d.options.indexOf(d.value);
    // o destaque passa pelas opções, cada vez mais devagar, e para na escolhida
    const total = opts.length * (liteOn ? 2 : 4) + win; let k = 0;
    const hop = () => {
      opts.forEach(o => o.classList.remove('hot')); opts[k % opts.length].classList.add('hot');
      if (k >= total) { opts[win].classList.remove('hot'); opts[win].classList.add('win'); done(); return; }
      k++; const t = k / total; setTimeout(hop, 45 + 330 * t * t * t);
    };
    tick = null; finish = () => { foot.innerHTML = 'ESCOLHIDA <b></b>'; foot.querySelector('b').textContent = d.value.toUpperCase(); };
    foot.textContent = 'GIRANDO A ROLETA...';
    setTimeout(hop, 300);
  }

  // posição: acima e à direita da esfera
  card.style.visibility = 'hidden'; popupLayer.appendChild(card);
  const spot = slotRect({ angle: -0.55, rf: 0.2 }, card.offsetWidth, card.offsetHeight);
  card.style.left = spot.x + 'px'; card.style.top = spot.y + 'px'; card.style.visibility = '';
  makeDraggable(card);
  const line = document.createElementNS(SVGNS, 'line'), dot = document.createElementNS(SVGNS, 'circle'); dot.setAttribute('r', 2.5);
  linkSvg.append(line, dot); card._line = line; card._dot = dot; saveFrac(card); updateLink(card);
  requestAnimationFrame(() => card.classList.add('show'));
  setTimeout(() => athenaSphere.think(), 30);
  const what = d.type === 'dice' ? 'rolando ' + d.values.length + 'd' + d.sides : d.type === 'coin' ? 'cara ou coroa'
             : d.type === 'number' ? 'sorteio ' + d.min + '–' + d.max : 'roleta com ' + d.options.length + ' opções';
  logLine('info', 'decisão holográfica: ' + what);

  function done() {
    if (ended) return; ended = true;
    finish(); card.classList.add('done'); lock.textContent = '● RESULTADO';
    athenaSphere.burst();
    const res = document.createElement('div'); res.className = 'answer'; res.style.cssText = 'margin-top:8px;opacity:0;transition:opacity .4s';
    res.innerHTML = renderMarkdown(d.result_line || '', null);
    bubble.appendChild(res); requestAnimationFrame(() => res.style.opacity = 1);
    chatEl.scrollTop = chatEl.scrollHeight;
    logLine('ok', 'resultado: ' + (d.type === 'dice' ? d.values.join(' + ') + (d.values.length > 1 ? ' = ' + d.total : '') : d.value));
    popupTimers.push(setTimeout(() => removePopup(card), 90000));
  }
  if (tick) slowRoll(ms, tick, done);
}

function closeBriefing() { document.getElementById('briefing').classList.remove('show'); }
window.addEventListener('resize', () => {
  if (document.getElementById('briefing').classList.contains('show')) placeBriefing();
  if (document.getElementById('bf-strip').classList.contains('show')) placeStrip();
});
document.addEventListener('keydown', (e) => { if (e.key === 'Escape') closeBriefing(); });
setTimeout(() => {
  setBriefingAuto(briefingAuto); loadTasks();
  if (briefingAuto) setTimeout(welcome, 6000);
  else setTimeout(() => loadNews(false), 6000);   // já deixa as notícias prontas
}, 0);
