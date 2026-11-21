/* =====================================================================
   ATHENA · MAPA NOVO DO GPS (vetorial, offline, 3D)
   Motor: MapLibre GL JS (baixado uma vez para mapas/vendor) + quadradinhos
   vetoriais servidos pela própria Athena (/mapas/t/z/x/y.mvt), que vêm do
   arquivo de Pernambuco no PC, do cache ou da internet, nessa ordem.

   Este arquivo NÃO substitui o mapa clássico: ele cria um segundo motor
   (GpsMapGL) que herda do GpsMap e troca só "de onde vem o desenho". A rota,
   a câmera, o percurso, os faróis de partida/chegada e o cartão são os mesmos.
   Se qualquer coisa falhar, o GPS volta sozinho para o mapa clássico.
   ===================================================================== */
(function () {
'use strict';
const ORIGEM = location.origin;
const lsGet = (k, d) => { try { return localStorage.getItem(k) || d; } catch (_) { return d; } };
const lsSet = (k, v) => { try { localStorage.setItem(k, v); } catch (_) {} };
const log = (t, m) => { try { logLine(t, m); } catch (_) { console.log('[mapa]', m); } };
const VAZIO = { type: 'FeatureCollection', features: [] };

/* ---------------------------------------------------------------- cores */
const hex2 = (h) => { h = String(h || '').trim().replace('#', ''); if (h.length === 3) h = h.replace(/./g, '$&$&'); const n = parseInt(h.slice(0, 6), 16); return isNaN(n) ? [79, 216, 255] : [n >> 16, (n >> 8) & 255, n & 255]; };
const mix = (a, b, k) => { const A = hex2(a), B = hex2(b); return '#' + A.map((v, i) => Math.round(v + (B[i] - v) * k).toString(16).padStart(2, '0')).join(''); };
function paleta(look, acc) {
  if (look !== 'holo') return {                       // escuro sóbrio, na linha do Google Maps à noite (igual ao mapa clássico calibrado)
    fundo: '#0f1012', terra: '#161719', urbano: '#191a1d', mata: '#141a16', campo: '#161917', parque: '#15211a', inst: '#1a1a1f', ind: '#18181b', aero: '#1d1e23',
    praia: '#23221c', calc: '#1f2024', agua: '#0a1019', limite: '#4b5058', ruaC: '#0f1012', rua: '#3c3f45', av: '#646970', rod: '#8a9099', trilha: '#3a3d42', trem: '#2e3137',
    predio: '#232528', predioB: '#2f3237', p3a: '#2f343b', p3b: '#48505b', p3c: '#66727f', nome: '#d5dbe3', halo: '#0f1012', nomeRua: '#8f98a3', nomeBairro: '#8a93a0',
    nomeEstado: '#646c77', sombra: '#000000', luz: '#3a3f47',
  };
  const b = '#04080c', m = (k) => mix(b, acc, k);   // holograma: tudo na cor do tema
  return { fundo: b, terra: m(0.055), urbano: m(0.075), mata: m(0.065), campo: m(0.06), parque: m(0.11), inst: m(0.075), ind: m(0.065), aero: m(0.085), praia: m(0.085),
    calc: m(0.085), agua: mix('#02050a', acc, 0.02), limite: m(0.45), ruaC: '#02060a', rua: m(0.3), av: m(0.55), rod: m(0.88), trilha: m(0.26), trem: m(0.22),
    predio: m(0.11), predioB: m(0.24), p3a: m(0.17), p3b: m(0.34), p3c: m(0.58), nome: mix(acc, '#ffffff', 0.72), halo: b, nomeRua: m(0.8), nomeBairro: m(0.68),
    nomeEstado: m(0.48), sombra: '#000000', luz: m(0.4) };
}

/* ---------------------------------------------------------------- estilo (esquema do Protomaps, dados do OpenStreetMap) */
const K = ['coalesce', ['get', 'kind'], ['get', 'pmap:kind'], ''];
const zi = (base, ...st) => ['interpolate', base === 1 ? ['linear'] : ['exponential', base], ['zoom'], ...st];
const NOME = ['coalesce', ['get', 'name:pt'], ['get', 'name'], ''];
const LETRA = ['Noto Sans Regular'];
const GRANDES = ['highway', 'major_road', 'medium_road', 'rail', 'path', 'ferry', 'aerialway', 'piste', 'aeroway', 'racetrack', 'portage_way', 'runway', 'taxiway'];
const F = {
  rod: ['==', K, 'highway'], av: ['match', K, ['major_road', 'medium_road'], true, false], trem: ['==', K, 'rail'], trilha: ['==', K, 'path'],
  rua: ['match', K, GRANDES, false, true],
  linha: ['match', ['geometry-type'], ['LineString', 'MultiLineString'], true, false],
  area: ['match', ['geometry-type'], ['Polygon', 'MultiPolygon'], true, false],
};
// {p:'chave'} = cor que vem da paleta (troca sozinha entre escuro e holograma)
const p = (k) => ({ p: k });
const porTipo = (pares, resto) => ({ tipo: pares, resto });
function camadas(modo) {
  const full = modo === 'completo', z3 = full ? 14 : 15;
  const redondo = { 'line-cap': 'round', 'line-join': 'round' };
  const texto = (size, extra) => Object.assign({ 'text-field': NOME, 'text-font': LETRA, 'text-size': size, 'text-padding': 3 }, extra || {});
  const tinta = (cor, halo = 1.4) => ({ 'text-color': p(cor), 'text-halo-color': p('halo'), 'text-halo-width': halo });
  // altura dos prédios: a cadastrada no OpenStreetMap; sem ela, uma estimativa (casas e sobrados), para o bairro não ficar todo igual
  const ALT = ['max', 3, ['case', ['has', 'height'], ['to-number', ['get', 'height']], ['+', 5, ['*', 2.2, ['%', ['to-number', ['id']], 4]]]]];
  const BASE = ['case', ['has', 'min_height'], ['to-number', ['get', 'min_height']], 0];
  const L = [
    { id: 'm-terra', type: 'fill', 'source-layer': 'earth', filter: F.area, paint: { 'fill-color': p('terra') } },
    { id: 'm-cobertura', type: 'fill', 'source-layer': 'landcover', maxzoom: 10, paint: { 'fill-opacity': zi(1, 6, 0.9, 10, 0),
      'fill-color': porTipo([[['urban_area'], 'urbano'], [['forest', 'wood'], 'mata'], [['grassland', 'farmland', 'scrub'], 'campo']], 'terra') } },
    { id: 'm-uso', type: 'fill', 'source-layer': 'landuse', paint: { 'fill-color': porTipo([
      [['park', 'forest', 'wood', 'national_park', 'protected_area', 'nature_reserve', 'grassland', 'recreation_ground', 'golf_course', 'pitch', 'playground', 'cemetery', 'zoo', 'garden', 'allotments', 'scrub', 'meadow', 'village_green'], 'parque'],
      [['hospital', 'school', 'university', 'college', 'kindergarten'], 'inst'], [['industrial', 'railway', 'military'], 'ind'], [['aerodrome', 'runway', 'taxiway'], 'aero'],
      [['beach', 'sand'], 'praia'], [['pedestrian', 'pier', 'footway'], 'calc']], null) } },
    full && { id: 'm-relevo', type: 'hillshade', source: 'relevo-sombra', maxzoom: 15, paint: { 'hillshade-exaggeration': 0.32, 'hillshade-shadow-color': p('sombra'), 'hillshade-highlight-color': p('luz'), 'hillshade-accent-color': p('sombra') } },
    { id: 'm-agua', type: 'fill', 'source-layer': 'water', filter: F.area, paint: { 'fill-color': p('agua') } },
    { id: 'm-rios', type: 'line', 'source-layer': 'water', filter: F.linha, minzoom: 9, layout: redondo, paint: { 'line-color': p('agua'), 'line-width': zi(1.5, 9, 0.6, 14, 2.2, 18, 9) } },
    { id: 'm-limites', type: 'line', 'source-layer': 'boundaries', paint: { 'line-color': p('limite'), 'line-dasharray': [3, 2], 'line-opacity': 0.75,
      'line-width': ['match', K, ['country'], 1.3, 0.75] } },
    // contornos primeiro, depois o miolo: assim os cruzamentos ficam limpos
    { id: 'm-rua-c', type: 'line', 'source-layer': 'roads', filter: F.rua, minzoom: 14, layout: redondo, paint: { 'line-color': p('ruaC'), 'line-width': zi(1.6, 14, 3.6, 16, 10, 18, 25, 20, 66) } },
    { id: 'm-av-c', type: 'line', 'source-layer': 'roads', filter: F.av, minzoom: 12, layout: redondo, paint: { 'line-color': p('ruaC'), 'line-width': zi(1.6, 12, 3.2, 14, 6, 16, 13.2, 18, 31, 20, 78) } },
    { id: 'm-rod-c', type: 'line', 'source-layer': 'roads', filter: F.rod, minzoom: 10, layout: redondo, paint: { 'line-color': p('ruaC'), 'line-width': zi(1.6, 10, 3.2, 14, 7.4, 16, 15.4, 18, 35, 20, 86) } },
    { id: 'm-trilha', type: 'line', 'source-layer': 'roads', filter: F.trilha, minzoom: 15, paint: { 'line-color': p('trilha'), 'line-dasharray': [2, 1.5], 'line-width': zi(1.5, 15, 0.7, 18, 2.4) } },
    { id: 'm-rua', type: 'line', 'source-layer': 'roads', filter: F.rua, minzoom: 12, layout: redondo, paint: { 'line-color': p('rua'), 'line-opacity': zi(1, 12, 0.45, 14, 1),
      'line-width': zi(1.6, 12, 0.5, 14, 2.2, 16, 8, 18, 22, 20, 60) } },
    { id: 'm-trem', type: 'line', 'source-layer': 'roads', filter: F.trem, minzoom: 11, paint: { 'line-color': p('trem'), 'line-dasharray': [4, 2], 'line-width': zi(1.5, 11, 0.6, 16, 2, 18, 4) } },
    { id: 'm-av', type: 'line', 'source-layer': 'roads', filter: F.av, minzoom: 7, layout: redondo, paint: { 'line-color': p('av'), 'line-width': zi(1.6, 7, 0.4, 12, 1.9, 14, 4.2, 16, 11, 18, 28, 20, 72) } },
    { id: 'm-rod', type: 'line', 'source-layer': 'roads', filter: F.rod, minzoom: 4, layout: redondo, paint: { 'line-color': p('rod'), 'line-width': zi(1.6, 4, 0.5, 10, 1.8, 14, 5.4, 16, 13, 18, 32, 20, 80) } },
    { id: 'm-predio', type: 'fill', 'source-layer': 'buildings', filter: F.area, minzoom: 13, maxzoom: z3 + 0.4, paint: { 'fill-color': p('predio'), 'fill-outline-color': p('predioB'), 'fill-opacity': zi(1, 13, 0, 13.8, 1) } },
    // prédios 3D: sobem do chão quando a câmera chega perto
    { id: 'm-predio3d', type: 'fill-extrusion', 'source-layer': 'buildings', filter: F.area, minzoom: z3, paint: {
      'fill-extrusion-color': { h: ALT }, 'fill-extrusion-height': zi(1, z3, 0, z3 + 0.7, ALT), 'fill-extrusion-base': zi(1, z3, 0, z3 + 0.7, BASE), 'fill-extrusion-opacity': 0.9 } },
    // ---- a rota (fica acima das ruas e dos prédios, abaixo dos nomes)
    { id: 'r-alt-c', type: 'line', source: 'rota-alt', layout: redondo, paint: { 'line-color': '#16191d', 'line-width': 9, 'line-opacity': 0.95 } },
    { id: 'r-alt', type: 'line', source: 'rota-alt', layout: redondo, paint: { 'line-color': ['coalesce', ['get', 'cor'], '#9aa3ad'], 'line-width': 5, 'line-opacity': 0.78 } },
    { id: 'r-alt-t', type: 'line', source: 'rota-alt', layout: { visibility: 'none' }, paint: { 'line-color': ['coalesce', ['get', 'cor'], '#9aa3ad'], 'line-width': 3.2, 'line-opacity': 0.8, 'line-dasharray': [2, 2] } },
    { id: 'r-brilho', type: 'line', source: 'rota', layout: redondo, paint: { 'line-color': '#4fd8ff', 'line-width': 20, 'line-opacity': 0.13, 'line-blur': 5 } },
    { id: 'r-contorno', type: 'line', source: 'rota', layout: redondo, paint: { 'line-color': '#0d2a36', 'line-width': 11.5 } },
    { id: 'r-linha', type: 'line', source: 'rota', layout: redondo, paint: { 'line-color': '#4fd8ff', 'line-width': 7.5 } },
    { id: 'r-miolo', type: 'line', source: 'rota', layout: redondo, paint: { 'line-color': '#ffffff', 'line-width': 1.6, 'line-opacity': 0 } },
    { id: 'r-feita', type: 'line', source: 'rota-feita', layout: redondo, paint: { 'line-color': '#78808a', 'line-width': 7.6, 'line-opacity': 0.9 } },
    // ---- nomes
    { id: 'm-n-rua', type: 'symbol', 'source-layer': 'roads', minzoom: 14, filter: ['all', ['has', 'name'], ['match', K, ['rail', 'ferry', 'aerialway', 'path'], false, true]],
      layout: texto(zi(1, 14, 10, 18, 13.5), { 'symbol-placement': 'line', 'symbol-spacing': 320, 'text-max-angle': 32, 'text-letter-spacing': 0.03 }), paint: tinta('nomeRua', 1.6) },
    full && { id: 'm-n-poi', type: 'symbol', 'source-layer': 'pois', minzoom: 16, filter: ['has', 'name'], layout: texto(10.5, { 'text-max-width': 7, 'text-optional': true }), paint: tinta('nomeBairro') },
    { id: 'm-n-bairro', type: 'symbol', 'source-layer': 'places', minzoom: 11.5, filter: ['match', K, ['neighbourhood', 'macrohood'], true, false],
      layout: texto(zi(1, 12, 10, 16, 13), { 'text-transform': 'uppercase', 'text-letter-spacing': 0.12, 'text-max-width': 7 }), paint: tinta('nomeBairro') },
    { id: 'm-n-estado', type: 'symbol', 'source-layer': 'places', minzoom: 4, maxzoom: 9, filter: ['==', K, 'region'],
      layout: texto(zi(1, 4, 10, 8, 14), { 'text-transform': 'uppercase', 'text-letter-spacing': 0.2, 'text-max-width': 8 }), paint: tinta('nomeEstado') },
    { id: 'm-n-cidade', type: 'symbol', 'source-layer': 'places', minzoom: 4, filter: ['==', K, 'locality'],
      layout: texto(zi(1, 5, ['-', 13, ['*', 0.35, ['min', 8, ['to-number', ['get', 'min_zoom']]]]], 12, ['-', 19, ['*', 0.5, ['min', 12, ['to-number', ['get', 'min_zoom']]]]], 16, 19),
        { 'text-max-width': 8, 'symbol-sort-key': ['to-number', ['get', 'min_zoom']] }), paint: tinta('nome', 1.7) },
    { id: 'm-n-pais', type: 'symbol', 'source-layer': 'places', maxzoom: 7, filter: ['==', K, 'country'],
      layout: texto(zi(1, 1, 10, 6, 16), { 'text-transform': 'uppercase', 'text-letter-spacing': 0.15, 'text-max-width': 7 }), paint: tinta('nome', 1.7) },
  ].filter(Boolean);
  L.forEach(l => { if (!l.source) l.source = 'mapa'; });
  return L;
}
// troca os {p:'chave'} pelas cores de verdade
function resolve(v, P) {
  if (v && v.p) return P[v.p];
  if (v && v.tipo) { const e = ['match', K]; v.tipo.forEach(([ks, cor]) => e.push(ks, P[cor])); e.push(v.resto ? P[v.resto] : 'rgba(0,0,0,0)'); return e; }
  if (v && v.h) return ['interpolate', ['linear'], v.h, 0, P.p3a, 40, P.p3b, 120, P.p3c];
  return v;
}
const temCor = (v) => !!(v && (v.p || v.tipo || v.h));

/* ---------------------------------------------------------------- módulo */
const A = window.AthenaMapa = {
  estado: null, lib: 'nao', erro: '', pre: null, stats: { tiles: 0, erros: 0, ruins: [] },
  get motor() { return lsGet('athena_mapa_motor', 'novo') === 'classico' ? 'classico' : 'novo'; },
  set motor(v) { lsSet('athena_mapa_motor', v === 'classico' ? 'classico' : 'novo'); },
  get modo() { return lsGet('athena_mapa_modo', 'leve') === 'completo' ? 'completo' : 'leve'; },
  set modo(v) { lsSet('athena_mapa_modo', v === 'completo' ? 'completo' : 'leve'); },
  paleta, camadas, resolve,
  async atualiza() {
    try { const r = await fetch('/api/mapa/estado'); A.estado = await r.json(); } catch (_) { A.estado = A.estado || null; }
    return A.estado;
  },
  webgl() {
    if (A._gl !== undefined) return A._gl;
    try { const c = document.createElement('canvas'); A._gl = !!(c.getContext('webgl2') || c.getContext('webgl')); } catch (_) { A._gl = false; }
    return A._gl;
  },
  // carrega o motor do mapa (só quando o GPS é usado: nada pesa na abertura da Athena)
  carrega() {
    if (A._car) return A._car;
    A._car = new Promise((ok) => {
      if (window.maplibregl && window.maplibregl.Map) { A.lib = 'ok'; return ok(true); }
      const css = document.createElement('link'); css.rel = 'stylesheet'; css.href = '/mapas/vendor/maplibre-gl.css'; document.head.appendChild(css);
      const s = document.createElement('script'); s.src = '/mapas/vendor/maplibre-gl.js'; s.async = true;
      s.onload = () => { A.lib = window.maplibregl && window.maplibregl.Map ? 'ok' : 'ruim'; if (A.lib !== 'ok') A.erro = 'o arquivo do motor do mapa veio estranho'; ok(A.lib === 'ok'); };
      s.onerror = () => { A.lib = 'ruim'; A.erro = 'não achei o motor do mapa em mapas/vendor'; A._car = null; ok(false); };
      document.head.appendChild(s);
    });
    return A._car;
  },
  async aquece() {
    if (A.motor !== 'novo') return false;
    const e = A.estado || await A.atualiza();
    if (!e || !e.lib || !e.lib.ok) { A.dica(); return false; }
    if (!A.webgl()) { A.erro = 'este navegador está sem WebGL'; return false; }
    return A.carrega();
  },
  dica() {
    if (A._dica) return; A._dica = true;
    log('info', 'GPS: o mapa novo (offline, 3D) ainda não foi baixado. Abra as Configurações → "Mapa do GPS" para baixar.');
  },
  get pronto() { return A.motor === 'novo' && A.lib === 'ok' && A.webgl() && typeof GpsMap === 'function'; },
  cria(opts) { return new (classe())(opts); },

  // pré-carrega o caminho (o que não estiver no PC) antes de a câmera sair
  async precarga(rota, modo) {
    if (!A.pronto || !rota || !rota.pts || rota.pts.length < 2) return;
    const pts = rota.pts, n = pts.length, passo = Math.max(1, Math.ceil(n / 1500)), env = [];
    let a = 90, b = 180, c = -90, d = -180;
    for (let i = 0; i < n; i += passo) { const q = pts[i]; env.push([+q[0].toFixed(5), +q[1].toFixed(5)]); a = Math.min(a, q[0]); b = Math.min(b, q[1]); c = Math.max(c, q[0]); d = Math.max(d, q[1]); }
    env.push([pts[n - 1][0], pts[n - 1][1]]);
    const km = rota.km || 1, dur = Math.max(16, Math.min(46, 12 + km * 1.6)), v = km / dur;
    const zz = Math.max(12.4, (modo === 'car' || modo === 'moto' ? 16.4 : 17.2) - Math.max(0, Math.log2(v / 0.45)));
    const zooms = { percurso: Math.min(15, Math.floor(zz - 1)), geral: Math.max(3, Math.min(13, Math.floor(Math.log2(360 / Math.max(0.01, c - a, d - b))) + 1)) };
    const eu = A.pre = { pct: 0, pronto: false, fase: '', t0: performance.now() };
    try {
      const r = await fetch('/api/mapa/precarga', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ pts: env, zooms }) });
      const j = await r.json(); if (!j.job) throw new Error(j.erro || 'sem tarefa');
      for (;;) {
        await new Promise(k => setTimeout(k, 350));
        if (A.pre !== eu) { fetch('/api/mapa/cancelar/' + j.job, { method: 'POST' }).catch(() => {}); return; }
        const s = await (await fetch('/api/mapa/job/' + j.job)).json();
        eu.pct = s.pct || 0; eu.fase = s.fase || '';
        if (s.pronto) {
          eu.pronto = true; const R = s.resultado;
          if (s.erro && s.erro !== 'cancelado') log('warn', 'GPS: não deu para preparar o caminho (' + s.erro + '). O mapa carrega durante o percurso.');
          else if (R && R.baixados) log('ok', `GPS: caminho preparado · ${R.baixados} pedaços do mapa baixados antes de sair`);
          else if (R && R.local === R.total) log('ok', 'GPS: o caminho inteiro já está no PC (mapa offline)');
          return;
        }
      }
    } catch (e) { eu.pronto = true; }
  },
};

/* ---------------------------------------------------------------- o motor (herda do mapa clássico) */
let Classe = null;
function classe() {
  if (Classe) return Classe;
  if (!MAP_STYLES.gl) MAP_STYLES.gl = { max: 18, credit: '© OPENSTREETMAP · PROTOMAPS', gl: true };

  Classe = class GpsMapGL extends GpsMap {
    constructor(opts) {
      super(opts);
      this.gl = true; this.style = 'gl'; this.modo = A.modo; this.ok = false; this.map = null;
      this.gen = 0; this._k0 = this._k1 = ''; this._dk = -2; this.camKey = ''; this.ruins = []; this.nTiles = 0; this.nErr = 0; this._vis = null; this._visT = -9;
      this.cv.style.display = 'none';                                 // o desenho agora é do MapLibre; a rota vai dentro dele
      this.box = document.createElement('div'); this.box.className = 'gps-gl';
      this.box.style.cssText = 'position:absolute;inset:0;';
      this.el.insertBefore(this.box, this.cv);
      this.modoBtn = document.createElement('button'); this.modoBtn.className = 'gps-look gps-modo'; this.modoBtn.style.bottom = '122px';
      this.modoBtn.addEventListener('pointerdown', (e) => e.stopPropagation());
      this.modoBtn.onclick = (e) => { e.stopPropagation(); this.setModo(this.modo === 'completo' ? 'leve' : 'completo'); };
      this.el.append(this.modoBtn); this.paintModoBtn();
      this.P = this.H * 1.5;
      this.inicia();
    }
    paintModoBtn() {
      const c = this.modo === 'completo';
      this.modoBtn.innerHTML = `<i>${c ? '◆' : '◇'}</i><span>${c ? 'COMPLETO' : 'LEVE'}</span>`;
      this.modoBtn.title = c ? 'Modo completo: relevo e prédios 3D desde mais longe. Clique para o modo leve' : 'Modo leve (para este PC). Clique para o modo completo: relevo e mais prédios 3D';
      this.modoBtn.classList.toggle('holo', c);
    }
    setModo(v) {
      if (v === this.modo) return;
      this.modo = A.modo = v; this.paintModoBtn(); this.flash = this.T;
      log('info', 'GPS: mapa no modo ' + (v === 'completo' ? 'COMPLETO (relevo e prédios 3D desde mais longe)' : 'LEVE'));
      try { this.map && this.map.remove(); } catch (_) {}
      this.map = null; this.ok = false; this.inicia();
      if (A.painelRefaz) A.painelRefaz();
    }
    get pal() { return paleta(this.look, this.acc || cssAccent()); }
    inicia() {
      const ml = window.maplibregl, P = this.pal, c = this.cam, ll = gpsLL(c.x, c.y), full = this.modo === 'completo';
      this.box.style.background = P.fundo;
      this._t0 = performance.now(); this.camKey = ''; this._k0 = this._k1 = ''; this._dk = -2; this.ruins = []; this.nTiles = 0; this.nErr = 0;
      let map;
      try {
        map = this.map = new ml.Map({
          container: this.box, interactive: false, attributionControl: false, trackResize: false, fadeDuration: 120, maxPitch: 60, renderWorldCopies: true,
          pixelRatio: Math.min(window.devicePixelRatio || 1, full ? 2 : 1.25), maxTileCacheSize: full ? 140 : 70, refreshExpiredTiles: false,
          center: [ll[1], ll[0]], zoom: Math.max(0, c.z - 1), bearing: c.b * 180 / Math.PI, pitch: Math.min(60, c.t),
          style: { version: 8, glyphs: ORIGEM + '/mapas/fonts/{fontstack}/{range}.pbf', sources: {}, layers: [{ id: 'fundo', type: 'background', paint: { 'background-color': P.fundo } }] },
        });
      } catch (e) { this.falha('o mapa novo não iniciou (' + (e && e.message || e) + ')'); return; }
      const meu = map;
      map.on('error', (e) => {
        if (this.map !== meu) return;
        const er = e && e.error, msg = String(er && er.message || er || '');
        if (this._add) { this.ruins.push(this._add + ': ' + msg.slice(0, 120)); return; }
        this.nErr++; A.stats.erros++;
        if (!(er && er.status) && this.nErr <= 3) console.warn('[mapa]', msg);
      });
      map.on('data', (e) => { if (e.dataType === 'source' && e.sourceId === 'mapa' && e.tile) { this.nTiles++; A.stats.tiles++; } });
      map.on('webglcontextlost', () => { if (this.map === meu) this.falha('a placa de vídeo soltou o mapa novo'); });
      map.on('load', () => { if (this.map === meu && !this.dead) this.monta(); });
      // se o mapa novo não der sinal de vida, o GPS volta para o clássico sozinho
      setTimeout(() => { if (this.map === meu && !this.ok) this.falha('o mapa novo demorou para iniciar'); }, 6000);
      setTimeout(() => {                                              // só desiste se houve erro E nada chegou (sem internet e sem mapa no PC)
        if (this.map !== meu || !this.ok || this.nTiles > 0 || this.nErr === 0) return;
        let n = 0; try { n = meu.querySourceFeatures('mapa', { sourceLayer: 'earth' }).length + meu.querySourceFeatures('mapa', { sourceLayer: 'roads' }).length; } catch (_) {}
        if (!n) this.falha('o mapa novo não recebeu nenhum pedaço do mapa');
      }, 14000);
    }
    add(fn, id) {                                                    // cada peça entra sozinha: uma que falhe não derruba o mapa
      this._add = id;
      try { fn(); } catch (e) { this.ruins.push(id + ': ' + String(e && e.message || e).slice(0, 120)); }
      this._add = null;
    }
    monta() {
      const map = this.map, P = this.pal, full = this.modo === 'completo';
      this.add(() => map.addSource('mapa', { type: 'vector', tiles: [ORIGEM + '/mapas/t/{z}/{x}/{y}.mvt'], minzoom: 0, maxzoom: (A.estado && A.estado.maxz) || 15 }), 'fonte do mapa');
      ['rota', 'rota-alt', 'rota-feita'].forEach(id => this.add(() => map.addSource(id, { type: 'geojson', data: VAZIO }), id));
      if (full) {
        const dem = { type: 'raster-dem', tiles: [ORIGEM + '/mapas/dem/{z}/{x}/{y}.png'], encoding: 'terrarium', tileSize: 256, maxzoom: 13 };
        this.add(() => map.addSource('relevo', dem), 'relevo'); this.add(() => map.addSource('relevo-sombra', dem), 'relevo-sombra');
      }
      this.L = camadas(this.modo);
      let base = 0, baseRuim = 0;
      for (const l of this.L) {
        const spec = Object.assign({}, l, { paint: {} });
        for (const k in l.paint) spec.paint[k] = resolve(l.paint[k], P);
        const antes = this.ruins.length;
        this.add(() => map.addLayer(spec), l.id);
        const ok = this.ruins.length === antes && !!map.getLayer(l.id);
        if (!ok && this.ruins.length === antes) this.ruins.push(l.id + ': não entrou');
        if (l.id.startsWith('m-') && !l.id.startsWith('m-n-') && l.id !== 'm-relevo') { base++; if (!ok) baseRuim++; }
      }
      if (full) this.add(() => { if (map.getSource('relevo')) map.setTerrain({ source: 'relevo', exaggeration: 1.25 }); }, 'terreno 3D');
      this.add(() => { if (map.setSky) map.setSky({ 'sky-color': P.fundo, 'horizon-color': P.fundo, 'fog-color': P.fundo, 'sky-horizon-blend': 0.6, 'horizon-fog-blend': 0.7, 'fog-ground-blend': 0.55 }); }, 'céu');
      A.stats.ruins = this.ruins.slice();
      if (!map.getSource('mapa') || baseRuim > base * 0.5) { this.falha('o mapa novo não aceitou o estilo (' + (this.ruins[0] || '?') + ')'); return; }
      if (this.ruins.length) log('warn', 'GPS: o mapa novo abriu sem ' + this.ruins.length + ' detalhe(s): ' + this.ruins.slice(0, 3).join(' · '));
      this.ok = true; this.camKey = '';
      this.pintaRota();
      if (!A._avisou) { A._avisou = true; log('ok', 'GPS: mapa novo (vetorial 3D) · modo ' + this.modo.toUpperCase() + ' · pronto em ' + ((performance.now() - this._t0) / 1000).toFixed(1).replace('.', ',') + ' s'); }
    }
    falha(motivo) {
      if (this.dead || this._caiu) return; this._caiu = true; A.erro = motivo;
      log('warn', 'GPS: ' + motivo + '. Voltando para o mapa clássico.');
      if (this.o.onFallback) this.o.onFallback(this, motivo);
    }
    // ---- cores (escuro ↔ holograma, e a cor do tema)
    repinta() {
      const map = this.map; if (!map || !this.ok) return; const P = this.pal;
      this.box.style.background = P.fundo;
      try { map.setPaintProperty('fundo', 'background-color', P.fundo); } catch (_) {}
      for (const l of this.L) for (const k in l.paint) if (temCor(l.paint[k]) && map.getLayer(l.id)) { try { map.setPaintProperty(l.id, k, resolve(l.paint[k], P)); } catch (_) {} }
      try { if (map.setSky) map.setSky({ 'sky-color': P.fundo, 'horizon-color': P.fundo, 'fog-color': P.fundo }); } catch (_) {}
      this.pintaRota();
    }
    pintaRota() {
      const map = this.map; if (!map || !this.ok) return;
      const acc = this.acc || cssAccent(), holo = this.look === 'holo';
      const set = (id, k, v) => { try { if (map.getLayer(id)) map.setPaintProperty(id, k, v); } catch (_) {} };
      const vis = (id, on) => { try { if (map.getLayer(id)) map.setLayoutProperty(id, 'visibility', on ? 'visible' : 'none'); } catch (_) {} };
      set('r-brilho', 'line-color', acc); set('r-brilho', 'line-width', holo ? 22 : 20); set('r-brilho', 'line-opacity', holo ? 0.2 : 0.13);
      set('r-contorno', 'line-color', holo ? 'rgba(0,0,0,0.6)' : gpsShade(acc, 0.42)); set('r-contorno', 'line-width', holo ? 13 : 11.5);
      set('r-linha', 'line-color', acc); set('r-linha', 'line-width', holo ? 5.5 : 7.5);
      set('r-miolo', 'line-opacity', holo ? 0.85 : 0);
      set('r-feita', 'line-color', holo ? 'rgba(4,10,14,0.62)' : 'rgba(120,128,138,0.9)'); set('r-feita', 'line-width', holo ? 7 : 7.6);
      set('r-alt-c', 'line-color', holo ? 'rgba(0,0,0,0.55)' : '#16191d'); set('r-alt-c', 'line-width', holo ? 7 : 9);
      vis('r-alt', !holo); vis('r-alt-t', holo);
      this._k0 = '';                                                  // as cores das alternativas vão junto com os dados
    }
    accChanged() { this.repinta(); }
    setLook(v) {
      if (v === this.look) return;
      this.look = gpsLook = v; lsSet('athena_gps_look', v);
      this.flash = this.T; this.paintLookBtn(); this.repinta();
      this.o.onStyle && this.o.onStyle(this.style);
    }
    // ---- câmera: a mesma do mapa clássico, entregue ao MapLibre
    resize() {
      super.resize();
      this.P = this.H * 1.5;
      if (this.map) { try { this.map.resize(); } catch (_) {} this.camKey = ''; }
    }
    applyCam(forca) {
      const map = this.map; if (!map) return;
      const c = this.cam, H = this.H, top = Math.max(0, (2 * this.fy - 1) * H), bottom = Math.max(0, (1 - 2 * this.fy) * H), right = Math.max(0, Math.min(this.W * 0.6, this.side - 12));
      const key = c.x.toFixed(7) + ',' + c.y.toFixed(7) + ',' + c.z.toFixed(4) + ',' + c.b.toFixed(5) + ',' + c.t.toFixed(3) + ',' + top.toFixed(1) + ',' + right.toFixed(0);
      if (!forca && key === this.camKey) return;
      this.camKey = key;
      const ll = gpsLL(c.x, c.y);
      try { map.jumpTo({ center: [ll[1], ll[0]], zoom: Math.max(0, c.z - 1), bearing: c.b * 180 / Math.PI, pitch: Math.max(0, Math.min(60, c.t)), padding: { top, bottom, left: 0, right } }); } catch (_) {}
    }
    worldToScreen(wx, wy) {
      if (!this.map) return super.worldToScreen(wx, wy);
      const ll = gpsLL(wx, wy), q = this.map.project([ll[1], ll[0]]);
      return [q.x, q.y, 1];
    }
    toMap(wx, wy) { if (!this.map) return super.toMap(wx, wy); const s = this.worldToScreen(wx, wy); return [s[0], s[1]]; }
    fromScreen(sx, sy) { return this.map ? [sx, sy] : super.fromScreen(sx, sy); }
    fromMap(mx, my) { if (!this.map) return super.fromMap(mx, my); const q = this.map.unproject([mx, my]); return gpsW(q.lat, q.lng); }
    toScreen(mx, my) { return this.map ? [mx, my, 1] : super.toScreen(mx, my); }
    // ---- rota: linhas do próprio MapLibre (sempre coladas nas ruas)
    setRoutes(routes, sel = 0) {
      this.routes = routes.map(r => ({ ...r, w: r.pts.map(([la, lo]) => gpsW(la, lo)) }));
      this.sel = sel; this.reveal = 0; this.revealT0 = this.T; this.gen = (this.gen || 0) + 1; this._vis = null; this._visT = -9;
    }
    linha(r, upto) {
      const P = r.pts, cum = r.cum, out = [];
      if (upto !== undefined && upto <= 0) return VAZIO;
      for (let i = 0; i < P.length; i++) {
        if (upto !== undefined && i > 0 && cum[i] > upto) {
          const a = cum[i - 1] || 0, f = (upto - a) / Math.max(1e-9, cum[i] - a);
          out.push([P[i - 1][1] + (P[i][1] - P[i - 1][1]) * f, P[i - 1][0] + (P[i][0] - P[i - 1][0]) * f]); break;
        }
        out.push([P[i][1], P[i][0]]);
      }
      return out.length < 2 ? VAZIO : { type: 'Feature', properties: {}, geometry: { type: 'LineString', coordinates: out } };
    }
    syncRotas() {
      const map = this.map, r = this.routes[this.sel];
      const put = (id, d) => { try { const s = map.getSource(id); if (s) s.setData(d); } catch (_) {} };
      const k0 = this.gen + '|' + this.sel + '|' + this.look;
      if (k0 !== this._k0) {
        this._k0 = k0; this._k1 = '';
        put('rota-alt', { type: 'FeatureCollection', features: this.routes.map((q, i) => {
          if (i === this.sel) return null; const f = this.linha(q);
          return f.geometry ? { type: 'Feature', geometry: f.geometry, properties: { cor: gpsAltCol(i - (i > this.sel ? 1 : 0), this.look) } } : null; }).filter(Boolean) });
      }
      const k1 = this.reveal >= 1 ? 'tudo' : this.reveal.toFixed(3);
      if (k1 !== this._k1) { this._k1 = k1; put('rota', r ? this.linha(r, this.reveal < 1 ? r.cum[r.cum.length - 1] * this.reveal : undefined) : VAZIO); }
      const dk = this.drive && r ? Math.round(this.drive.km * 60) : -1;
      if (dk !== this._dk) { this._dk = dk; put('rota-feita', dk >= 0 ? this.linha(r, this.drive.km) : VAZIO); }
    }
    // ---- por cima do mapa (tela 2D, leve): pulsos da rota, manobras, o carro
    hudUnder(h) {
      const map = this.map, r = this.routes[this.sel]; if (!map || !r) return;
      const acc = this.acc, T = this.T, sq = Math.max(0.42, Math.cos(this.cam.t * Math.PI / 180)), W = this.W, H = this.H;
      const fora = (s) => s[0] < -30 || s[0] > W + 30 || s[1] < -30 || s[1] > H + 30;
      if (this.reveal < 1) {                                          // a ponta da linha se desenhando
        const e = this.posAt(r, r.cum[r.cum.length - 1] * this.reveal).w, s = this.worldToScreen(e[0], e[1]);
        if (!fora(s)) { const gr = h.createRadialGradient(s[0], s[1], 0, s[0], s[1], 26); gr.addColorStop(0, '#fff'); gr.addColorStop(0.25, hexA(acc, 0.8)); gr.addColorStop(1, hexA(acc, 0));
          h.fillStyle = gr; h.beginPath(); h.arc(s[0], s[1], 26, 0, 6.2832); h.fill(); }
        return;
      }
      // pulsos andando no sentido da viagem (só no trecho que aparece na tela)
      const lat = gpsLL(this.cam.x, this.cam.y)[0], pxKm = Math.pow(2, this.cam.z) * 256 / (40075.017 * Math.max(0.2, Math.cos(lat * Math.PI / 180)));
      if (T - this._visT > 0.25) {
        this._visT = T; let a = 1e9, b = -1; const N = 160, tot = r.km;
        for (let i = 0; i <= N; i++) { const km = tot * i / N, q = this.posAt(r, km).w, s = this.worldToScreen(q[0], q[1]); if (!fora(s)) { a = Math.min(a, km); b = Math.max(b, km); } }
        this._vis = b < 0 ? null : [Math.max(0, a - tot / N), Math.min(tot, b + tot / N)];
      }
      if (this._vis) {
        let passo = 102 / pxKm; const [a, b] = this._vis; while ((b - a) / passo > 150) passo *= 2;
        const desl = (T * 40 / pxKm) % passo, de = this.drive ? this.drive.km : -1;
        h.fillStyle = this.look === 'holo' ? 'rgba(255,255,255,.92)' : 'rgba(255,255,255,.78)';
        for (let km = Math.floor(a / passo) * passo + desl; km < b; km += passo) {
          if (km < de || km < 0) continue;
          const q = this.posAt(r, km).w, s = this.worldToScreen(q[0], q[1]); if (fora(s)) continue;
          h.beginPath(); h.ellipse(s[0], s[1], 2.1, 2.1 * sq, 0, 0, 6.2832); h.fill();
        }
      }
      // manobras: losangos no chão com o número
      if (this.cam.z > 12.2) r.steps.forEach((st, i) => {
        if (i === 0 || i === r.steps.length - 1) return;
        const w = gpsW(st.at[0], st.at[1]), s = this.worldToScreen(w[0], w[1]); if (fora(s)) return;
        const on = i === this.hl, R = on ? 11 : 8;
        h.save(); h.translate(s[0], s[1]); h.scale(1, sq); h.rotate(Math.PI / 4);
        h.fillStyle = on ? '#fff' : 'rgba(4,14,20,.9)'; h.strokeStyle = acc; h.lineWidth = 2; h.fillRect(-R, -R, R * 2, R * 2); h.strokeRect(-R, -R, R * 2, R * 2); h.restore();
        h.fillStyle = on ? '#04121a' : '#fff'; h.font = `700 ${on ? 11 : 9}px 'Share Tech Mono', monospace`; h.textAlign = 'center'; h.textBaseline = 'middle';
        h.fillText(String(i), s[0], s[1] + 0.5);
      });
      // o "carro" do percurso
      if (this.drive) {
        const q = this.posAt(r, this.drive.km).w, s = this.worldToScreen(q[0], q[1]);
        h.save(); h.translate(s[0], s[1]); h.scale(1, sq); h.rotate(this.drive.h - this.cam.b);
        const gr = h.createRadialGradient(0, 0, 0, 0, 0, 34); gr.addColorStop(0, hexA(acc, 0.55)); gr.addColorStop(1, hexA(acc, 0)); h.fillStyle = gr; h.beginPath(); h.arc(0, 0, 34, 0, 6.2832); h.fill();
        h.beginPath(); h.moveTo(0, -17); h.lineTo(12, 13); h.lineTo(0, 6); h.lineTo(-12, 13); h.closePath();
        h.fillStyle = '#fff'; h.shadowColor = acc; h.shadowBlur = 14; h.fill(); h.shadowBlur = 0; h.strokeStyle = acc; h.lineWidth = 2; h.stroke(); h.restore();
      }
    }
    drawHud(h) {
      super.drawHud(h);
      // avisos discretos embaixo, no centro da área livre
      let txt = '';
      if (!this.ok) txt = 'ABRINDO O MAPA…';
      else if (this._espera && A.pre && !A.pre.pronto) txt = 'PREPARANDO O CAMINHO · ' + Math.round((A.pre.pct || 0) * 100) + '%';
      if (txt) {
        h.font = "700 10.5px 'Share Tech Mono', monospace"; const w = h.measureText(txt).width + 26, x = this.ox - w / 2, y = this.H - 58;
        h.fillStyle = 'rgba(3,10,15,.86)'; h.fillRect(x, y, w, 24); h.strokeStyle = hexA(this.acc, 0.7); h.lineWidth = 1; h.strokeRect(x + 0.5, y + 0.5, w - 1, 23);
        h.fillStyle = '#eaf6ff'; h.textAlign = 'center'; h.textBaseline = 'middle'; h.fillText(txt, this.ox, y + 12.5);
      }
    }
    // ---- quadro: só a câmera e a tela 2D; o MapLibre redesenha sozinho, e só quando algo muda
    frame(ts) {
      if (this.dead) return;
      this.raf = requestAnimationFrame(this._frame);
      const dt = Math.min(0.1, (ts - (this.last || ts)) / 1000); this.last = ts; this.T += dt;
      if (!this.tick(dt)) return;
      if (this.map) { this.applyCam(); if (this.ok) this.syncRotas(); }
      const h = this.hx; h.setTransform(this.hdpr, 0, 0, this.hdpr, 0, 0); this.drawHud(h);
      this.o.onFrame && this.o.onFrame(this);
    }
    // ---- percurso: se o caminho ainda está sendo preparado, a câmera já vai para a largada e o carro espera um instante
    startDrive(k = 1) {
      this._espera = A.pre && !A.pre.pronto ? this.T : 0;
      super.startDrive(k);
    }
    stepDrive(dt) {
      if (this._espera) {
        if (A.pre && !A.pre.pronto && this.T - this._espera < 7) { this.o.onDrive && this.o.onDrive(this.drive, this.routes[this.sel]); return; }
        this._espera = 0;
      }
      super.stepDrive(dt);
    }
    stopDrive(fit = true) { this._espera = 0; super.stopDrive(fit); }
    // ---- mouse: arrastar segura o ponto do mapa sob o cursor (mesmo inclinado), roda dá zoom no cursor
    bindInput() {
      let drag = null;
      const pos = (e) => { const r = this.hud.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top]; };
      this.hud.addEventListener('pointerdown', (e) => {
        if (this.drive || !this.map) return;
        const m = pos(e); this.applyCam(true);
        drag = { x: e.clientX, y: e.clientY, w: this.fromMap(m[0], m[1]), moved: false, b: this.cam.b, t: this.cam.t, rot: e.button === 2 || e.shiftKey };
        this.hud.setPointerCapture(e.pointerId); this.anim = null;
      });
      this.hud.addEventListener('pointermove', (e) => {
        if (!drag) { this.hover(e); return; }
        const dx = e.clientX - drag.x, dy = e.clientY - drag.y; if (Math.abs(dx) + Math.abs(dy) > 3) drag.moved = true;
        if (drag.rot) { this.cam.b = drag.b + dx * 0.006; this.cam.t = Math.max(0, Math.min(58, drag.t - dy * 0.25)); return; }
        if (!drag.moved || !this.map) return;
        const m = pos(e); this.applyCam(true);
        const q = this.fromMap(m[0], m[1]); if (!isFinite(q[0]) || !isFinite(q[1])) return;
        this.cam.x += drag.w[0] - q[0]; this.cam.y = Math.max(0, Math.min(256, this.cam.y + drag.w[1] - q[1]));
      });
      const up = (e) => { if (!drag) return; const d = drag; drag = null; if (!d.moved) this.click(e); };
      this.hud.addEventListener('pointerup', up); this.hud.addEventListener('pointercancel', () => { drag = null; });
      this.hud.addEventListener('contextmenu', (e) => e.preventDefault());
      this.hud.addEventListener('wheel', (e) => {
        e.preventDefault(); if (this.drive || !this.map) return;
        const m = pos(e); this.anim = null; this.applyCam(true);
        const antes = this.fromMap(m[0], m[1]);
        this.cam.z = Math.max(2, Math.min(MAP_STYLES.gl.max + 1.5, this.cam.z - e.deltaY * 0.0022));
        this.applyCam(true);
        const depois = this.fromMap(m[0], m[1]);
        if (isFinite(antes[0]) && isFinite(depois[0])) { this.cam.x += antes[0] - depois[0]; this.cam.y += antes[1] - depois[1]; }
      }, { passive: false });
      this.hud.addEventListener('dblclick', () => this.o.onFit && this.o.onFit());
    }
    destroy() {
      if (this.dead) return;
      const map = this.map; this.map = null;
      super.destroy();
      try { map && map.remove(); } catch (_) {}                     // solta a memória de vídeo: com o GPS fechado o mapa não pesa nada
    }
  };
  return Classe;
}

/* ---------------------------------------------------------------- painel nas Configurações */
const CSS = `
#mapa-cfg .mp-st { font-size: 11.5px; color: var(--text); font-weight: 600; margin: 4px 0 8px; line-height: 1.35; }
#mapa-cfg .mp-regs { display: grid; gap: 4px; margin-bottom: 8px; }
#mapa-cfg .mp-reg { display: flex; align-items: center; gap: 8px; font: 11px 'Share Tech Mono', monospace; color: var(--muted); padding: 5px 8px; border: 1px solid var(--accent-dim); border-radius: 5px; background: rgba(2,10,16,.5); }
#mapa-cfg .mp-reg i { width: 7px; height: 7px; border-radius: 50%; background: #3a4248; flex: none; }
#mapa-cfg .mp-reg.ok i { background: #4fffb0; box-shadow: 0 0 7px #4fffb0; }
#mapa-cfg .mp-reg b { color: var(--text); font-weight: 600; flex: 1; }
#mapa-cfg .mp-bar { height: 5px; border-radius: 3px; background: rgba(255,255,255,.07); overflow: hidden; margin: 8px 0 4px; display: none; }
#mapa-cfg .mp-bar i { display: block; height: 100%; width: 100%; transform: scaleX(0); transform-origin: 0 50%; background: var(--accent); box-shadow: 0 0 10px var(--accent-glow); transition: transform .35s; }
#mapa-cfg .mp-fase { font: 10.5px 'Share Tech Mono', monospace; color: var(--accent); min-height: 14px; margin-bottom: 6px; display: none; }
#mapa-cfg.busy .mp-bar, #mapa-cfg.busy .mp-fase { display: block; }
#mapa-cfg .mp-conf { display: none; border: 1px solid var(--accent); border-radius: 6px; padding: 9px 10px; margin: 8px 0; background: rgba(79,216,255,.05); font-size: 12px; color: var(--text); line-height: 1.4; }
#mapa-cfg .mp-conf b { color: var(--accent); }
#mapa-cfg .mp-conf.show { display: block; }
#mapa-cfg .mp-row { display: flex; gap: 6px; margin-top: 7px; }
#mapa-cfg button { flex: 1; padding: 8px 6px; border: 1px solid var(--accent-dim); border-radius: 5px; background: rgba(2,10,16,.9); color: var(--text); font: 600 10.5px 'Share Tech Mono', monospace; letter-spacing: .6px; cursor: pointer; }
#mapa-cfg button:hover { border-color: var(--accent); }
#mapa-cfg button.go { border-color: var(--accent); color: var(--accent); box-shadow: 0 0 10px var(--accent-glow); }
#mapa-cfg button.min { flex: none; padding: 8px 10px; color: var(--muted); }
#mapa-cfg button:disabled { opacity: .4; cursor: default; }
#mapa-cfg .mp-sel { display: grid; gap: 8px; margin-top: 10px; }
#mapa-cfg .mp-sel label { font-size: 10.5px; color: var(--muted); margin-bottom: 3px; }
#mapa-cfg a { display: inline-block; margin-top: 9px; font: 10.5px 'Share Tech Mono', monospace; color: var(--accent); text-decoration: none; }
#mapa-cfg a:hover { text-decoration: underline; }
.gps-gl canvas, .gps-gl .maplibregl-canvas { position: absolute; left: 0; top: 0; outline: none; }
.gps-gl .maplibregl-control-container { display: none; }
`;
const mbTxt = (v) => v >= 1000 ? (v / 1024).toFixed(1).replace('.', ',') + ' GB' : v < 1 ? 'menos de 1 MB' : Math.round(v) + ' MB';
A.painel = function (el) {
  if (!el) return;
  if (!document.getElementById('mapa-css')) { const s = document.createElement('style'); s.id = 'mapa-css'; s.textContent = CSS; document.head.appendChild(s); }
  el.innerHTML = `
    <label>Mapa do GPS</label>
    <div class="sw-sub">Mapa novo: desenhado em vetores, com Pernambuco guardado no PC (abre na hora, até sem internet) e prédios em 3D</div>
    <div class="mp-st">Verificando…</div>
    <div class="mp-regs"></div>
    <div class="mp-bar"><i></i></div><div class="mp-fase"></div>
    <div class="mp-conf"><div class="mp-ct"></div><div class="mp-row"><button class="go mp-sim">BAIXAR</button><button class="mp-nao">CANCELAR</button></div></div>
    <div class="mp-row"><button class="go mp-baixar">📥 BAIXAR MAPA OFFLINE</button><button class="min mp-limpar" title="Apaga o que foi guardado de rotas fora de Pernambuco">🗑 CACHE</button></div>
    <div class="mp-sel">
      <div><label>Motor do mapa</label><select class="mp-motor"><option value="novo">Novo · vetorial, offline e 3D (recomendado)</option><option value="classico">Clássico · imagens pela internet</option></select></div>
      <div><label>Qualidade</label><select class="mp-modo"><option value="leve">Leve · feito para este PC</option><option value="completo">Completo · relevo e prédios 3D desde mais longe</option></select></div>
    </div>
    <a href="/mapa-teste" target="_blank" rel="noopener">Abrir o teste do mapa (lado a lado) ↗</a>`;
  const $ = (q) => el.querySelector(q);
  let job = null, timer = null;
  const pinta = () => {
    const e = A.estado; $('.mp-motor').value = A.motor; $('.mp-modo').value = A.modo;
    if (!e) { $('.mp-st').textContent = 'Não consegui ler o estado do mapa.'; return; }
    const regs = Object.entries(e.regioes || {}), tem = regs.filter(([, r]) => r.ok), tot = tem.reduce((s, [, r]) => s + r.mb, 0);
    $('.mp-regs').innerHTML = regs.map(([, r]) => `<div class="mp-reg${r.ok ? ' ok' : ''}"><i></i><b>${r.nome}</b><span>${r.ok ? mbTxt(r.mb) + (r.quando ? ' · ' + r.quando.slice(0, 10) : '') : 'não baixado'}</span></div>`).join('');
    $('.mp-st').textContent = !e.lib.ok && !tem.length ? 'Ainda não baixado. Por enquanto o GPS usa o mapa clássico (imagens pela internet).'
      : tem.length === regs.length ? `Pronto: ${mbTxt(tot)} no PC` + (e.cache_mb >= 1 ? ` + ${mbTxt(e.cache_mb)} de rotas fora de Pernambuco` : '') + (A.motor === 'classico' ? '. O motor escolhido é o clássico.' : '.')
      : 'Baixado em parte. Toque em baixar para completar.';
    $('.mp-baixar').textContent = tem.length === regs.length && e.lib.ok ? '🔄 ATUALIZAR MAPA' : '📥 BAIXAR MAPA OFFLINE';
    $('.mp-limpar').style.display = e.cache_mb >= 1 ? '' : 'none';
  };
  A.painelRefaz = pinta;
  const para = () => { clearInterval(timer); timer = null; job = null; el.classList.remove('busy'); $('.mp-conf').classList.remove('show'); $('.mp-baixar').disabled = false; };
  const segue = (id) => {
    job = id; el.classList.add('busy'); $('.mp-baixar').disabled = true; clearInterval(timer);
    timer = setInterval(async () => {
      let s; try { s = await (await fetch('/api/mapa/job/' + id)).json(); } catch (_) { return; }
      $('.mp-bar i').style.transform = 'scaleX(' + Math.max(0, Math.min(1, s.pct || 0)).toFixed(3) + ')'; $('.mp-fase').textContent = s.fase || '';
      const c = s.confirmar;
      if (c && !$('.mp-conf').classList.contains('show')) {
        $('.mp-ct').innerHTML = c.regioes.map(r => `${r.nome}: <b>${mbTxt(r.mb)}</b>`).join(' · ') + `<br>Total: <b>${mbTxt(c.total_mb)}</b> · espaço livre no disco: ${mbTxt(c.livre_mb)}` +
          (c.cabe ? '' : '<br><b style="color:#ff6b8a">Não cabe: libere espaço no disco antes de baixar.</b>');
        $('.mp-sim').textContent = 'BAIXAR ' + mbTxt(c.total_mb).toUpperCase(); $('.mp-sim').disabled = !c.cabe; $('.mp-conf').classList.add('show');
      }
      if (!c) $('.mp-conf').classList.remove('show');
      if (s.pronto) {
        para();
        if (s.erro && s.erro !== 'cancelado') { $('.mp-st').textContent = 'Não deu certo: ' + s.erro; log('warn', 'Mapa do GPS: ' + s.erro); await A.atualiza(); }
        else { await A.atualiza(); pinta(); if (!s.erro) { A._car = null; log('ok', 'Mapa do GPS: ' + mbTxt(s.resultado.total_mb) + ' guardados no PC. O GPS já usa o mapa novo.'); } }
      }
    }, 500);
  };
  $('.mp-baixar').onclick = async () => {
    $('.mp-st').textContent = 'Preparando o download…';
    try { const r = await (await fetch('/api/mapa/preparar', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' })).json(); if (r.job) segue(r.job); } catch (_) { $('.mp-st').textContent = 'Não consegui começar o download.'; }
  };
  $('.mp-sim').onclick = () => { if (job) fetch('/api/mapa/responder/' + job, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{"ok":true}' }); $('.mp-conf').classList.remove('show'); };
  $('.mp-nao').onclick = () => { if (job) fetch('/api/mapa/responder/' + job, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{"ok":false}' }); };
  $('.mp-limpar').onclick = async () => { await fetch('/api/mapa/apagar', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{"o":"cache"}' }); await A.atualiza(); pinta(); };
  $('.mp-motor').onchange = (e) => { A.motor = e.target.value; pinta(); log('info', 'GPS: motor do mapa → ' + (A.motor === 'novo' ? 'NOVO (vetorial 3D)' : 'CLÁSSICO (imagens)')); };
  $('.mp-modo').onchange = (e) => { A.modo = e.target.value; log('info', 'GPS: qualidade do mapa → ' + A.modo.toUpperCase() + ' (vale a partir da próxima rota)'); };
  A.atualiza().then((e) => { pinta(); if (e && e.ocupado) segue(e.ocupado); });
};
const liga = () => A.painel(document.getElementById('mapa-cfg'));
if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', liga); else liga();
})();
