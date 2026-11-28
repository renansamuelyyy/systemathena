// Athena · música: YouTube, Spotify, fila, rádio, player

/* ---------- carregamento das APIs dos players ---------- */
let ytReady = null, spReady = null;
function loadYT() {
  if (ytReady) return ytReady;
  ytReady = new Promise((res, rej) => {
    window.onYouTubeIframeAPIReady = () => res(window.YT);
    const s = document.createElement('script'); s.src = 'https://www.youtube.com/iframe_api';
    s.onerror = () => { ytReady = null; rej(new Error('não consegui carregar o player do YouTube')); };
    document.head.appendChild(s);
  });
  return ytReady;
}
function loadSpotify() {
  if (spReady) return spReady;
  spReady = new Promise((res, rej) => {
    window.onSpotifyIframeApiReady = (api) => res(api);
    const s = document.createElement('script'); s.src = 'https://open.spotify.com/embed/iframe-api/v1';
    s.onerror = () => { spReady = null; rej(new Error('não consegui carregar o player do Spotify')); };
    document.head.appendChild(s);
  });
  return spReady;
}

/* ---------- tocar ---------- */
const srcName = (s) => s === 'spotify' ? 'Spotify' : 'YouTube';
function qEntry(source, it, extra) {
  return Object.assign({ source, id: it.id, title: it.title || '', artist: it.artist || '', duration: it.duration || '',
                         thumb: it.thumb || '', _o: ++M.seq }, extra || {});
}
async function musicSearch(source, query) {
  const d = await (await fetch(`/api/music/search?source=${source}&q=${encodeURIComponent(query)}`)).json();
  if (d.error || !d.items || !d.items.length) throw new Error(d.error || 'nada encontrado');
  return d.items;
}
// "toca X": se já tem fila, a música entra logo depois da atual e começa (a anterior continua no ⏮)
async function musicPlay(source, query) {
  logLine('warn', `buscando "${shorten(query, 40)}" no ${srcName(source)}...`);
  try {
    const items = await musicSearch(source, query);
    const e = qEntry(source, items[0], { items, query });
    M.query = query;
    if (M.source && M.queue.length && !M.embedMode) { M.queue.splice(M.qi + 1, 0, e); await playEntry(M.qi + 1); }
    else { M.queue = [e]; M.listName = ''; await playEntry(0); }
  } catch (e) {
    logLine('err', 'música: ' + e.message);
  }
}
// "toca a playlist X" ou um link de playlist/álbum
async function musicPlaylist(source, o) {
  const label = o.query || 'link da playlist';
  logLine('warn', `abrindo a playlist "${shorten(label, 40)}" no ${srcName(source)}...`);
  try {
    const p = new URLSearchParams({ source, q: o.query || '', id: o.id || '', kind: o.kind || 'playlist' });
    const d = await (await fetch('/api/music/playlist?' + p)).json();
    if (d.error) throw new Error(d.error);
    let q;
    if (d.embed_only) {
      // a lista não veio (playlists oficiais do Spotify / página do YouTube): o próprio player toca a playlist inteira
      q = [qEntry(source, { id: d.id, title: d.name || 'Playlist do ' + srcName(source), artist: d.owner || (o.kind === 'album' ? 'Álbum' : 'Playlist'), thumb: d.image },
                  { embed: true, uri: d.uri, list: d.list })];
    } else q = (d.items || []).map(x => qEntry(source, x));
    if (!q.length) throw new Error('a playlist está vazia');
    M.queue = q; M.listName = d.name || o.query || 'Playlist';
    if (M.shuffle && q.length > 1) { shuffleArr(M.queue); }
    logLine('ok', `playlist "${M.listName}": ${d.embed_only ? 'tocando no player do ' + srcName(source) : q.length + ' músicas na fila'}`);
    await playEntry(0);
  } catch (e) {
    logLine('err', 'playlist: ' + e.message);
  }
}
// "adiciona X na fila"
async function musicQueueAdd(source, query) {
  if (!source || source === 'same') source = M.source || (musicSource !== 'ask' ? musicSource : 'youtube');
  if (source === 'spotify' && !SPOTIFY_ON) source = 'youtube';
  if (!M.source) return musicPlay(source, query);
  if (M.embedMode) { logLine('warn', 'essa playlist toca direto no player; para usar a fila, peça músicas uma a uma'); return; }
  try {
    const items = await musicSearch(source, query);
    M.queue.push(qEntry(source, items[0], { items, query }));
    paintQueue();
    logLine('ok', `na fila (${M.queue.length - M.qi - 1}ª a seguir): ${items[0].title}`);
    pulseQueueBtn();
  } catch (e) { logLine('err', 'fila: ' + e.message); }
}
async function playEntry(i) {
  const e = M.queue[i]; if (!e) return;
  const prevSource = M.source, prevEmbed = M.embedMode;
  M.qi = i; M.items = e.items && e.items.length ? e.items : [e]; M.idx = e.vi || 0;
  const rebuild = !M.el || prevSource !== e.source || prevEmbed || !!e.embed;
  if (prevSource && (prevSource !== e.source || prevEmbed || e.embed)) destroyEngine();
  M.source = e.source; M.embedMode = !!e.embed; M.startedAt = Date.now(); M.ending = false;
  if (rebuild) renderMusicUI(); else { updateMusicInfo(); flashTitle(); }
  paintQueue();
  await startItem();
}
function shuffleArr(a) { for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; }

async function startItem() {
  const it = M.items[M.idx];
  if (!it) {
    logLine('warn', 'nenhuma versão tocável dessa música; pulando');
    if (M.qi + 1 < M.queue.length) return playEntry(M.qi + 1);
    logLine('err', 'nenhuma versão tocável encontrada'); return;
  }
  M.startedAt = Date.now();
  updateMusicInfo();
  M.pos = 0; M.dur = 0; paintProgress();
  logLine('ok', `tocando: ${it.title}${it.artist ? ' — ' + it.artist : ''}`);
  // o Senhor disse que odeia esta: pula sozinha (no máximo 3 seguidas, para nunca travar)
  if (Hab.bloqueada(it) && Hab.seguidos < 3 && !M.embedMode) {
    Hab.seguidos++; logLine('warn', '🧠 pulei "' + it.title + '": o Senhor não gosta dessa');
    setTimeout(() => musicSkip(1, true), 300); return;
  }
  Hab.seguidos = 0;
  Hab.ev('musica', { acao: 'tocou', titulo: it.title, artista: it.artist, fonte: M.source });
  if (M.source === 'youtube') {
    const YT = await loadYT();
    if (M.yt) { M.yt.loadVideoById(it.id); paintCover(it); return; }
    const ytList = M.embedMode && it.list;
    musicFrame.innerHTML = '<div id="yt-holder"></div>';
    musicFrame.classList.add('yt-crop');
    const cover = document.createElement('div'); cover.className = 'mp-cover';
    cover.innerHTML = '<div class="cv-bg"></div><div class="cv-img"></div><div class="cv-scan"></div><div class="cv-eq">' +
      Array.from({ length: 24 }, (_, i) => `<i style="--s:${((30 + Math.round(Math.abs(Math.sin(i * 1.7)) * 60)) / 100).toFixed(2)};animation-delay:${-(i * 0.13).toFixed(2)}s"></i>`).join('') +
      '</div><span class="cv-tag">▶ MODO CAPA</span>';
    musicFrame.appendChild(cover);
    musicFrame.classList.toggle('cover', musicCover());
    paintCover(it);
    const catcher = document.createElement('div'); catcher.className = 'mp-clickcatch'; catcher.title = 'Tocar/pausar';
    catcher.onclick = musicToggle;
    musicFrame.appendChild(catcher);
    M.yt = new YT.Player('yt-holder', {
      ...(ytList ? {} : { videoId: it.id }), width: '100%', height: '100%',
      // controls: 0 → esconde os controles do YouTube; a Athena desenha os dela
      // controls: 1 → no player novo do YouTube (2026), controls: 0 deixa o botão de pausa fixo no meio;
      // com 1, a barra dele fica na faixa preta cortada e some sozinha
      playerVars: { autoplay: 1, playsinline: 1, rel: 0, modestbranding: 1, controls: 1, disablekb: 1, ...(document.body.dataset.sistema === '1' ? { fs: 0 } : {}),
                    fs: 0, iv_load_policy: 3, cc_load_policy: 0, ...(ytList ? { listType: 'playlist', list: it.list } : {}) },
      events: {
        onReady: (e) => { e.target.setVolume(M.volume); if (M.muted) e.target.mute(); e.target.playVideo(); },
        onStateChange: (e) => {
          setPlaying(e.data === 1 || e.data === 3);
          if (e.data === 1 && M.embedMode) ytListInfo();   // playlist do YouTube: mostra a música da vez
          if (e.data === 0) musicEnded();   // 0 = o vídeo terminou
        },
        onError: (e) => {
          // 100: removido · 101/150: o dono bloqueou tocar fora do YouTube
          if (M.embedMode) { logLine('warn', `vídeo bloqueado fora do YouTube (erro ${e.data}); pulando`); try { M.yt.nextVideo(); } catch (_) {} return; }
          logLine('warn', `versão ${M.idx + 1} não pode tocar aqui (erro ${e.data}); tentando outra`);
          M.idx++; startItem();
        },
      },
    });
  } else {
    const api = await loadSpotify();
    const uri = it.uri || 'spotify:track:' + it.id;
    if (M.sp) { M.sp.loadUri(uri); M.sp.play(); return; }
    musicFrame.innerHTML = '<div id="sp-holder"></div>';
    musicFrame.classList.remove('yt-crop', 'cover');
    api.createController(document.getElementById('sp-holder'), { uri, width: '100%', height: M.embedMode ? 352 : 152 }, (ctrl) => {
      M.sp = ctrl;
      ctrl.addListener('ready', () => ctrl.play());
      ctrl.addListener('playback_update', (e) => {
        setPlaying(!e.data.isPaused);
        M.pos = (e.data.position || 0) / 1000; M.dur = (e.data.duration || 0) / 1000;
        // o Spotify não avisa "terminou": parou no último segundo = acabou
        if (e.data.isPaused && M.dur > 0 && M.pos >= M.dur - 1) musicEnded();
        else if (!e.data.isPaused) M.ending = false;
      });
    });
  }
}

function destroyEngine() {
  endReveal();
  try { M.yt && M.yt.destroy(); } catch (_) {}
  try { M.sp && M.sp.destroy(); } catch (_) {}
  M.yt = null; M.sp = null; musicFrame.innerHTML = '';
}
function musicToggle() {
  if (M.yt) { M.playing ? M.yt.pauseVideo() : M.yt.playVideo(); }
  else if (M.sp) { M.sp.togglePlay(); }
}
function musicPause() { if (M.yt) M.yt.pauseVideo(); else if (M.sp) M.sp.pause(); }
function musicResume() { if (M.yt) M.yt.playVideo(); else if (M.sp) M.sp.resume(); }
// Trocar de versão (mesma música, outro vídeo/gravação). Músicas de playlist ainda não têm versões: busca na hora.
let swapBusy = false;
async function musicSwap() {
  if (M.embedMode) { logLine('info', 'na playlist tocando direto no player não há versões para trocar'); return; }
  if (M.idx + 1 < M.items.length) { M.idx++; (M.queue[M.qi] || {}).vi = M.idx; return startItem(); }
  const e = M.queue[M.qi], cur = M.items[M.idx] || {};
  if (!e || swapBusy || e.searched) { logLine('info', 'não há outras versões dessa música'); return; }
  swapBusy = true;
  try {
    const found = (await musicSearch(e.source, `${cur.title} ${(cur.artist || '').split(',')[0]}`)).filter(x => x.id !== cur.id);
    e.searched = true;
    if (!found.length) { logLine('info', 'não há outras versões dessa música'); return; }
    e.items = [...M.items, ...found]; M.items = e.items; M.idx++; e.vi = M.idx;
    await startItem();
  } catch (err) { logLine('err', 'versões: ' + err.message); }
  finally { swapBusy = false; }
}
const musicNext = musicSwap;   // nome antigo
// ⏭ / ⏮ (auto = a música acabou sozinha)
let skipBusy = false;
async function musicSkip(dir, auto) {
  if (!M.source) { logLine('info', 'nenhuma música tocando'); return; }
  if (M.embedMode) {
    if (M.yt) { try { dir > 0 ? M.yt.nextVideo() : M.yt.previousVideo(); } catch (_) {} }
    else if (!auto) logLine('info', 'nessa playlist, troque de música pela lista dentro do player do Spotify');
    return;
  }
  if (skipBusy) return;
  if (dir > 0 && !auto) {   // pulou antes de chegar perto do fim: conta como "não estava a fim"
    const it = M.items[M.idx] || {};
    if (it.title && M.dur > 20 && M.pos < M.dur * 0.6) Hab.ev('musica', { acao: 'pulou', titulo: it.title, artista: it.artist, fonte: M.source, pos: Math.round(M.pos) });
  }
  if (dir < 0) {
    // como em todo player: depois de 3 s, ⏮ volta para o começo da música
    if (M.pos > 3 || M.qi === 0) { musicSeek(0); musicResume(); return; }
    return playEntry(M.qi - 1);
  }
  if (M.qi + 1 < M.queue.length) return playEntry(M.qi + 1);
  if (M.repeat === 'all') { logLine('info', 'fila no fim: recomeçando (repetir tudo)'); return playEntry(0); }
  if (M.radio) {
    skipBusy = true;
    const ok = await radioFill().finally(() => { skipBusy = false; });
    if (ok && M.source) return playEntry(M.qi + 1);
  }
  if (auto) closePlayer();
  else logLine('info', 'fim da fila' + (M.radio ? '' : ' (ligue o modo rádio para continuar com músicas parecidas)'));
}
// modo rádio: a fila acabou → busca músicas parecidas (mesmo artista/estilo)
async function radioFill() {
  const e = M.queue[M.qi] || {}, it = M.items[M.idx] || e;
  logLine('warn', 'fila acabou — modo rádio: buscando músicas parecidas...');
  try {
    const ex = M.queue.map(x => x.id).filter(Boolean).slice(-80).join(',');
    const p = new URLSearchParams({ source: e.source || M.source, artist: it.artist || '', title: it.title || '', exclude: ex });
    const d = await (await fetch('/api/music/radio?' + p)).json();
    if (d.error || !d.items || !d.items.length) throw new Error(d.error || 'nada parecido encontrado');
    d.items.forEach(x => M.queue.push(qEntry(x.source || e.source, x, { radio: true })));
    paintQueue();
    logLine('ok', `modo rádio: +${d.items.length} músicas na fila`);
    return true;
  } catch (err) { logLine('err', 'modo rádio: ' + err.message); return false; }
}
function musicShuffle(on) {
  M.shuffle = on === undefined ? !M.shuffle : !!on; musicSave('shuffle', M.shuffle ? '1' : '0');
  if (!M.embedMode && M.queue.length > M.qi + 2) {
    const tail = M.queue.slice(M.qi + 1);
    if (M.shuffle) shuffleArr(tail); else tail.sort((a, b) => a._o - b._o);
    M.queue.splice(M.qi + 1, tail.length, ...tail);
  }
  paintModes(); paintQueue();
  logLine('info', 'aleatório ' + (M.shuffle ? 'LIGADO 🔀' : 'desligado (fila na ordem original)'));
}
function musicRepeat() {
  M.repeat = { off: 'all', all: 'one', one: 'off' }[M.repeat] || 'off'; musicSave('repeat', M.repeat);
  paintModes(); paintQueue();
  logLine('info', 'repetir: ' + { off: 'desligado', all: 'a fila inteira 🔁', one: 'só esta música 🔂' }[M.repeat]);
}
function musicRadio(on) {
  M.radio = on === undefined ? !M.radio : !!on; musicSave('radio', M.radio ? '1' : '0');
  paintModes(); paintQueue();
  logLine('info', 'modo rádio ' + (M.radio ? 'LIGADO: quando a fila acabar, a Athena continua com músicas parecidas' : 'desligado'));
}
function ytListInfo() {
  try {
    const d = M.yt.getVideoData() || {};
    if (!d.video_id) return;
    const cur = M.items[0] || {};
    if (cur.id === d.video_id) return;
    M.items = [{ id: d.video_id, title: d.title || '', artist: d.author || '', list: (M.queue[0] || {}).list }];
    const n = M.yt.getPlaylist ? (M.yt.getPlaylist() || []).length : 0, k = M.yt.getPlaylistIndex ? M.yt.getPlaylistIndex() : -1;
    M.ytPos = n ? `${k + 1}/${n}` : '';
    updateMusicInfo(); paintCover(M.items[0]); flashTitle(); paintQueue();
  } catch (_) {}
}
// Música acabou: próxima da fila (ou repete / modo rádio). Só fecha se não houver mais nada.
function musicEnded() {
  if (!M.source || M.ending) return;
  if (Date.now() - M.startedAt < 2500) return;        // evento atrasado da música anterior
  if (M.embedMode) { setPlaying(false); return; }     // a playlist do próprio player terminou
  M.ending = true;
  { const it0 = M.items[M.idx] || {}; if (it0.title) Hab.ev('musica', { acao: M.repeat === 'one' ? 'repetiu' : 'terminou', titulo: it0.title, artista: it0.artist, fonte: M.source }); }
  if (M.repeat === 'one') { logLine('info', 'repetindo a música 🔂'); M.startedAt = Date.now(); musicSeek(0); musicResume(); M.ending = false; return; }
  const it = M.items[M.idx] || {};
  logLine('ok', 'música terminou: ' + (it.title || ''));
  musicSkip(1, true).finally(() => { M.ending = false; });
}
// fecha com a animação de saída
function closePlayer() {
  logLine('ok', 'fila terminou — fechando o player');
  try { const it = M.items && M.items[M.idx]; Tagarela.musicaTerminou(it && it.title ? it.title + (it.artist ? ' — ' + it.artist : '') : ''); } catch (_) {}
  const el = M.el;
  if (el) el.classList.add('closing');
  musicFrame.classList.add('closing');
  setTimeout(() => { M.ending = false; musicFrame.classList.remove('closing'); musicStop(true); }, 450);
}
function musicStop(silent) {
  destroyEngine();
  M.source = null; M.items = []; M.playing = false; M.queue = []; M.qi = 0; M.embedMode = false; M.listName = '';
  removeMusicUI();
  cancelAnimationFrame(M.raf); M.raf = 0;
  musicFrame.style.left = '-10000px'; M.syncChave = 'fora';
  if (silent !== true) logLine('info', 'player de música fechado');
  musicaMesa('marcar');
}
function setPlaying(on) {
  M.playing = !!on;
  musicFrame.classList.toggle('playing', M.playing);
  document.querySelectorAll('.mp-toggle').forEach(b => b.innerHTML = M.playing ? IC.pause : IC.play);
  document.querySelectorAll('.mp-state').forEach(e => e.textContent = M.playing ? 'TOCANDO' : 'PAUSADO');
  if (M.el) M.el.classList.toggle('playing', M.playing);
  document.querySelectorAll('.eq').forEach(e => e.classList.toggle('on', M.playing));
  musicaMesa('marcar');
}
function musicActive() { return !!M.source; }
function musicNow() { const it = M.source && M.items ? M.items[M.idx] : null; return it ? { titulo: it.title || '', artista: it.artist || '', fonte: M.source } : null; }
// Fase 2 da memória: a Athena observa o que o Senhor faz (música, GPS, notícias, recursos)
const Hab = {
  ev(tipo, dados) { try { fetch('/api/habitos/evento', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ tipo, dados }) }); } catch (_) {} },
  bloq: { faixas: [], artistas: [] }, seguidos: 0,
  async loadBloq() { try { this.bloq = await (await fetch('/api/habitos/bloqueadas')).json(); } catch (_) {} },
  bloqueada(it) {
    const n = (x) => (x || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
    const t = n(it.title), a = n(it.artist);
    return this.bloq.faixas.some(f => { const [ar, mu] = f.split(' — ').map(n); return mu && t.includes(mu) && (t.includes(ar) || a.includes(ar)); });
  },
};
Hab.loadBloq();

/* ---------- interface: pop-up, painel e barra ---------- */
function removeMusicUI() {
  if (M.el) { M.el.remove(); M.el = null; }
  M.slot = null;
}
// Área de trabalho nova (athena-shell): o player vira o widget de vidro da mesa (36_musica_mesa.js) e o pop-up daqui some.
// O vídeo continua tocando escondido nesta página; só aparece no painel quando o Senhor pede para vê-lo.
function naMesa() { try { return !!(typeof Mesa !== 'undefined' && Mesa.nova); } catch (_) { return false; } }
const musicaMesa = (f) => { try { if (window.MusicaMesa) window.MusicaMesa[f](); } catch (_) {} };
function renderMusicUI() {
  removeMusicUI();
  if (!M.source) { musicaMesa('marcar'); return; }
  if (naMesa()) musicaMesa('montar');
  else if (M.mode === 'dock' && document.getElementById('left').style.display !== 'none') buildDock();
  else if (M.mode === 'bar') buildBar();
  else { M.mode = 'popup'; buildPopup(); }
  updateMusicInfo();
  setPlaying(M.playing);
  paintProgress();
  if (!M.raf) syncLoop();
}
function setMusicMode(mode, at) {
  if (naMesa()) return;
  M.mode = mode;
  if (mode === 'popup' && at) M.popPos = at;
  try { localStorage.setItem('athena_music_mode', mode); if (M.popPos) localStorage.setItem('athena_music_pos', JSON.stringify(M.popPos)); } catch (_) {}
  renderMusicUI();
}

/* ícones (SVG) do player */
const IC = {
  play: '<svg viewBox="0 0 24 24"><path fill="currentColor" d="M8 5.5v13a1 1 0 0 0 1.5.86l10.4-6.5a1 1 0 0 0 0-1.72L9.5 4.64A1 1 0 0 0 8 5.5z"/></svg>',
  pause: '<svg viewBox="0 0 24 24"><rect fill="currentColor" x="6.5" y="5" width="4" height="14" rx="1"/><rect fill="currentColor" x="13.5" y="5" width="4" height="14" rx="1"/></svg>',
  volHi: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M11 5 6 9H3v6h3l5 4z" fill="currentColor"/><path d="M15.5 8.5a5 5 0 0 1 0 7"/><path d="M18.5 5.5a9 9 0 0 1 0 13"/></svg>',
  volLo: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M11 5 6 9H3v6h3l5 4z" fill="currentColor"/><path d="M15.5 8.5a5 5 0 0 1 0 7"/></svg>',
  mute: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M11 5 6 9H3v6h3l5 4z" fill="currentColor"/><path d="m16 9 5 6M21 9l-5 6"/></svg>',
  swap: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M16 3h5v5"/><path d="M4 20 21 3"/><path d="M21 16v5h-5"/><path d="m15 15 6 6"/><path d="M4 4l5 5"/></svg>',
  eye: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/></svg>',
  dock: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="16" rx="2"/><path d="M9 4v16"/></svg>',
  pop: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="7" width="14" height="13" rx="2"/><path d="M8 3h11a2 2 0 0 1 2 2v11"/></svg>',
  bar: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><rect x="3" y="3" width="18" height="6" rx="2"/></svg>',
  cover: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="2"/><path d="m21 16-5-5-9 9"/></svg>',
  x: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M6 6l12 12M18 6 6 18"/></svg>',
  prev: '<svg viewBox="0 0 24 24"><rect fill="currentColor" x="4.5" y="5" width="2.6" height="14" rx="1"/><path fill="currentColor" d="M19.5 6.1v11.8a1 1 0 0 1-1.55.83l-8.9-5.9a1 1 0 0 1 0-1.66l8.9-5.9a1 1 0 0 1 1.55.83z"/></svg>',
  next: '<svg viewBox="0 0 24 24"><rect fill="currentColor" x="16.9" y="5" width="2.6" height="14" rx="1"/><path fill="currentColor" d="M4.5 6.1v11.8a1 1 0 0 0 1.55.83l8.9-5.9a1 1 0 0 0 0-1.66l-8.9-5.9A1 1 0 0 0 4.5 6.1z"/></svg>',
  shuffle: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M16 3h5v5"/><path d="M4 20 21 3"/><path d="M21 16v5h-5"/><path d="m15 15 6 6"/><path d="M4 4l5 5"/></svg>',
  repeat: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="m17 2 4 4-4 4"/><path d="M3 11v-1a4 4 0 0 1 4-4h14"/><path d="m7 22-4-4 4-4"/><path d="M21 13v1a4 4 0 0 1-4 4H3"/></svg>',
  repeat1: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="m17 2 4 4-4 4"/><path d="M3 11v-1a4 4 0 0 1 4-4h14"/><path d="m7 22-4-4 4-4"/><path d="M21 13v1a4 4 0 0 1-4 4H3"/><path d="M11 10.5 12.5 9.5V14.5" stroke-width="1.6"/></svg>',
  versions: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M3 12a9 9 0 0 1 15.4-6.4L21 8"/><path d="M21 3v5h-5"/><path d="M21 12a9 9 0 0 1-15.4 6.4L3 16"/><path d="M3 21v-5h5"/></svg>',
  queue: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M3 6h13M3 11h13M3 16h7"/><path d="M17 20.5V12l4-1.5"/><circle cx="15" cy="20" r="2"/></svg>',
  radio: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="2"/><path d="M16.2 7.8a6 6 0 0 1 0 8.4M7.8 16.2a6 6 0 0 1 0-8.4M19.1 4.9a10 10 0 0 1 0 14.2M4.9 19.1a10 10 0 0 1 0-14.2"/></svg>',
  trash: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"/></svg>',
};

function slotEl() {
  const screen = document.createElement('div'); screen.className = 'mp-screen';
  const slot = document.createElement('div');
  slot.className = 'music-slot' + (M.source === 'spotify' ? ' spotify' + (M.embedMode ? ' tall' : M.mode === 'dock' ? ' compact' : '') : '');
  const msg = document.createElement('div'); msg.className = 'slot-msg'; msg.textContent = 'CARREGANDO...';
  slot.appendChild(msg);
  screen.appendChild(slot);
  M.slot = slot;
  return screen;
}
function fmtTime(sec) {
  if (!isFinite(sec) || sec < 0) sec = 0;
  const m = Math.floor(sec / 60), s2 = Math.floor(sec % 60);
  return m + ':' + String(s2).padStart(2, '0');
}
function ibtn(icon, title, fn, cls) {
  const b = document.createElement('button'); b.className = 'mp-ibtn' + (cls ? ' ' + cls : ''); b.innerHTML = IC[icon]; b.title = title;
  b.addEventListener('pointerdown', (e) => e.stopPropagation());
  b.onclick = (e) => { e.stopPropagation(); fn(); };
  return b;
}
function infoEls() {
  // título, artista e a fonte
  const info = document.createElement('div'); info.className = 'mp-info';
  const txt = document.createElement('div'); txt.className = 'mp-text';
  txt.innerHTML = '<div class="mp-title"></div><div class="mp-artist"></div>';
  const badge = document.createElement('span'); badge.className = 'mp-badge'; badge.textContent = M.source === 'spotify' ? 'SPOTIFY' : 'YOUTUBE';
  info.append(txt, badge);

  // barra de progresso
  const prog = document.createElement('div'); prog.className = 'mp-progress';
  const cur = document.createElement('span'); cur.className = 'mp-time mp-cur'; cur.textContent = '0:00';
  const track = document.createElement('div'); track.className = 'mp-track';
  track.innerHTML = '<div class="mp-fill"></div><div class="mp-kw"><div class="mp-knob"></div></div><div class="mp-hover-time"></div>';
  const end = document.createElement('span'); end.className = 'mp-time end mp-dur'; end.textContent = '0:00';
  prog.append(cur, track, end);
  const frac = (ev) => { const r = track.getBoundingClientRect(); return Math.min(1, Math.max(0, (ev.clientX - r.left) / r.width)); };
  track.addEventListener('pointermove', (ev) => {
    const ht = track.querySelector('.mp-hover-time');
    ht.style.left = frac(ev) * 100 + '%'; ht.textContent = fmtTime(frac(ev) * M.dur);
  });
  track.addEventListener('pointerdown', (ev) => {
    ev.stopPropagation(); ev.preventDefault();
    track.setPointerCapture(ev.pointerId); track.classList.add('seeking'); M.seeking = true;
    const show = (e2) => { M.pos = frac(e2) * M.dur; paintProgress(); };
    const done = (e2) => {
      track.removeEventListener('pointermove', show); track.removeEventListener('pointerup', done);
      track.classList.remove('seeking'); M.seeking = false; musicSeek(frac(e2) * M.dur);
    };
    show(ev); track.addEventListener('pointermove', show); track.addEventListener('pointerup', done);
  });

  // controles: aleatório | ⏮ | play | ⏭ | repetir
  const ctrls = document.createElement('div'); ctrls.className = 'mp-ctrls';
  const play = document.createElement('button'); play.className = 'mp-play mp-toggle'; play.title = 'Tocar/pausar';
  play.innerHTML = M.playing ? IC.pause : IC.play;
  play.addEventListener('pointerdown', (e) => e.stopPropagation());
  play.onclick = musicToggle;
  ctrls.append(ibtn('shuffle', 'Aleatório', () => musicShuffle(), 'mp-shuffle mp-mode'),
               ibtn('prev', 'Voltar (no começo da música: a anterior)', () => musicSkip(-1), 'mp-skip mp-prev'),
               play,
               ibtn('next', 'Próxima música', () => musicSkip(1), 'mp-skip mp-next'),
               ibtn('repeat', 'Repetir', musicRepeat, 'mp-repeat mp-mode'));
  // linha de baixo: volume | fila · versão · capa · ver YouTube
  const sub = document.createElement('div'); sub.className = 'mp-sub';
  const left = document.createElement('div'); left.className = 'mp-left';
  if (M.source === 'youtube') {   // o player do Spotify não permite controlar o volume
    const vol = document.createElement('span'); vol.className = 'mp-vol';
    const mute = ibtn('volHi', 'Mudo', () => musicMute(!M.muted), 'mp-mute');
    const range = document.createElement('input'); range.type = 'range'; range.min = 0; range.max = 100; range.value = M.volume;
    range.className = 'mp-volrange'; range.title = 'Volume';
    range.addEventListener('pointerdown', (e) => e.stopPropagation());
    range.oninput = () => musicVolume(+range.value);
    vol.append(mute, range); left.append(vol);
  }
  const right = document.createElement('div'); right.className = 'mp-right';
  const qb = ibtn('queue', 'Fila de músicas', toggleQueue, 'mp-qbtn' + (M.qOpen ? ' on' : ''));
  const qn = document.createElement('b'); qn.className = 'mp-qcount'; qb.appendChild(qn);
  right.append(qb, ibtn('versions', 'Trocar de versão (outro vídeo/gravação desta música)', musicSwap));
  if (M.source === 'youtube') {
    const cv = ibtn('cover', 'Modo capa: mostra a foto do vídeo em vez do vídeo (esconde os botões do YouTube)', () => setMusicCover(!musicCover()), 'mp-cover-btn' + (musicCover() ? ' on' : ''));
    right.append(cv);
    const rv = ibtn('eye', 'Mostrar o player do YouTube por 10 s (para pular anúncio)', () => musicReveal(), 'mp-reveal');
    const t = document.createElement('span'); t.className = 'mp-reveal-t';
    right.append(rv, t);
  }
  sub.append(left, right);
  // "a seguir" + a fila
  const up = document.createElement('div'); up.className = 'mp-upnext'; up.title = 'Abrir a fila';
  up.addEventListener('pointerdown', (e) => e.stopPropagation()); up.onclick = toggleQueue;
  const qp = document.createElement('div'); qp.className = 'mp-queue' + (M.qOpen ? ' open' : '');
  qp.innerHTML = '<div class="mq-head"><span class="mq-name"></span><span class="mq-tools"></span></div><div class="mq-list"></div>';
  qp.addEventListener('pointerdown', (e) => e.stopPropagation());
  const tools = qp.querySelector('.mq-tools');
  tools.append(ibtn('radio', 'Modo rádio: quando a fila acabar, continua com músicas parecidas', () => musicRadio(), 'mq-radio mp-mode'),
               ibtn('trash', 'Limpar as próximas da fila', clearUpcoming, 'mq-clear'));
  setTimeout(() => { paintVolume(); paintModes(); paintQueue(); }, 0);
  return [info, prog, ctrls, sub, up, qp];
}

/* Modo capa: a foto do vídeo (com equalizador) por cima do player do YouTube */
const musicCover = () => { try { return localStorage.getItem('athena_music_cover') === '1'; } catch (_) { return false; } };
function setMusicCover(on) {
  try { localStorage.setItem('athena_music_cover', on ? '1' : '0'); } catch (_) {}
  musicFrame.classList.toggle('cover', on && M.source === 'youtube');
  document.querySelectorAll('.mp-cover-btn').forEach(b => b.classList.toggle('on', on));
  logLine('info', 'player: ' + (on ? 'modo capa (foto do vídeo)' : 'mostrando o vídeo'));
}
function paintCover(it) {
  const c = musicFrame.querySelector('.mp-cover'); if (!c || !it) return;
  const url = `https://i.ytimg.com/vi/${it.id}/hqdefault.jpg`;
  c.querySelector('.cv-bg').style.backgroundImage = `url("${url}")`;
  c.querySelector('.cv-img').style.backgroundImage = `url("${url}")`;
}

/* Mostra o player original do YouTube por alguns segundos (para pular anúncio) */
let revealTimer = 0;
function musicReveal() {
  clearInterval(revealTimer);
  if (musicFrame.classList.contains('reveal')) { endReveal(); return; }
  musicFrame.classList.add('reveal');
  if (naMesa()) {   // área de trabalho nova: o vídeo fica no palco do painel até o Senhor fechar (sem contagem)
    document.querySelectorAll('.mp-reveal').forEach(b => b.classList.add('on'));
    musicaMesa('revelar'); logLine('info', 'mostrando o vídeo no painel da Athena'); return;
  }
  let left = 10;
  const paint = () => {
    document.querySelectorAll('.mp-reveal').forEach(b => b.classList.add('on'));
    document.querySelectorAll('.mp-reveal-t').forEach(t => t.textContent = left + 's');
  };
  paint();
  logLine('info', 'mostrando o player do YouTube por 10 s');
  revealTimer = setInterval(() => { left--; if (left <= 0) endReveal(); else paint(); }, 1000);
}
function endReveal() {
  clearInterval(revealTimer);
  if (musicFrame.classList.contains('reveal')) musicaMesa('esconderVideo');
  musicFrame.classList.remove('reveal');
  document.querySelectorAll('.mp-reveal').forEach(b => b.classList.remove('on'));
  document.querySelectorAll('.mp-reveal-t').forEach(t => t.textContent = '');
}

function musicSeek(sec) {
  M.pos = sec;
  if (M.yt) M.yt.seekTo(sec, true);
  else if (M.sp) M.sp.seek(sec);
  paintProgress();
}
function musicVolume(v) {
  M.volume = v; if (M.muted && v > 0) M.muted = false;
  if (M.yt) { M.yt.setVolume(v); M.muted ? M.yt.mute() : M.yt.unMute(); }
  try { localStorage.setItem('athena_music_vol', v); } catch (_) {}
  paintVolume();
}
function musicMute(on) {
  M.muted = on;
  if (M.yt) on ? M.yt.mute() : M.yt.unMute();
  paintVolume();
}
function paintVolume() {
  const icon = M.muted || M.volume === 0 ? IC.mute : M.volume < 45 ? IC.volLo : IC.volHi;
  document.querySelectorAll('.mp-mute').forEach(b => b.innerHTML = icon);
  document.querySelectorAll('.mp-volrange').forEach(r => {
    if (+r.value !== M.volume) r.value = M.volume;
    r.style.setProperty('--v', (M.muted ? 0 : M.volume) + '%');
  });
  musicaMesa('marcar');
}
function paintProgress() {
  const f = M.dur > 0 ? Math.min(1, M.pos / M.dur) : 0;
  // entre uma leitura e outra (4 por segundo) a barra desliza sozinha, sem degraus; saltos (arrastar, trocar de música) são na hora
  const jump = M.seeking || Math.abs(f - (M._lastF ?? f)) * (M.dur || 1) > 1.5 || !(M.dur > 0);
  M._lastF = f;
  const tr = jump ? 'none' : 'transform .3s linear';
  document.querySelectorAll('.mp-fill, .mb-prog').forEach(e => { e.style.transition = tr; e.style.transform = 'scaleX(' + f.toFixed(5) + ')'; });
  document.querySelectorAll('.mp-kw').forEach(e => { e.style.transition = tr; e.style.transform = 'translateX(' + (f * 100).toFixed(3) + '%)'; });
  const c = fmtTime(M.pos), d = fmtTime(M.dur);
  document.querySelectorAll('.mp-cur').forEach(e => { if (e.textContent !== c) e.textContent = c; });
  document.querySelectorAll('.mp-dur').forEach(e => { if (e.textContent !== d) e.textContent = d; });
  musicaMesa('marcar');
}
function pollProgress(now) {
  if (now - M.lastPoll < 250 || M.seeking) return;   // 4 vezes por segundo é suficiente
  M.lastPoll = now;
  if (M.yt && typeof M.yt.getCurrentTime === 'function') {
    try { M.pos = M.yt.getCurrentTime() || 0; M.dur = M.yt.getDuration() || 0; } catch (_) {}
  }
  paintProgress();
}
function headIcons() {
  const w = document.createElement('span'); w.className = 'mp-icons';
  if (M.mode !== 'dock') w.appendChild(ibtn('dock', document.body.dataset.sistema === '1' ? 'Encaixar embaixo do clima e do CPU' : 'Encaixar na coluna da esquerda', () => setMusicMode('dock')));
  if (M.mode !== 'popup') w.appendChild(ibtn('pop', 'Abrir como pop-up', () => setMusicMode('popup')));
  if (M.mode !== 'bar') w.appendChild(ibtn('bar', 'Minimizar na barra do topo', () => setMusicMode('bar')));
  w.appendChild(ibtn('x', 'Fechar player', musicStop, 'close'));
  return w;
}
function headLabel(text) {
  const label = document.createElement('span'); label.className = 'mp-label';
  const eq = document.createElement('span'); eq.className = 'eq'; eq.innerHTML = '<i></i><i></i><i></i>';
  const t = document.createElement('span'); t.innerHTML = text;
  const dot = document.createElement('span'); dot.className = 'mp-state-dot';
  label.append(eq, t, dot);
  return label;
}

function buildPopup() {
  const card = document.createElement('div'); card.className = 'music-pop';
  const head = document.createElement('div'); head.className = 'mp-head';
  head.append(headLabel('AUDIO_01 · <span class="mp-state">TOCANDO</span><span class="mp-qpos"></span>'), headIcons());
  const body = document.createElement('div'); body.className = 'mp-body';
  body.append(slotEl(), ...infoEls());
  card.append(head, body);
  document.body.appendChild(card);
  // posição: a última em que você soltou, ou o canto superior direito da área central
  let x, y;
  const w = card.offsetWidth || 320;
  const saved = M.popPos && zoneAt(M.popPos.x + w / 2, M.popPos.y + 14) === 'popup' ? M.popPos : null;
  if (saved) { x = saved.x; y = saved.y; }
  else {
    const c = document.getElementById('center').getBoundingClientRect();
    x = c.right - w - 16; y = c.top + 16;
  }
  placeCard(card, x, y);
  M.el = card;
  dragFrom(head, () => card);
}
function placeCard(card, x, y) {
  const w = card.offsetWidth || 320, h = card.offsetHeight || 320;
  x = Math.min(Math.max(8, x), window.innerWidth - w - 8);
  y = Math.min(Math.max(8, y), window.innerHeight - h - 8);
  card.style.left = x + 'px'; card.style.top = y + 'px';
}

function buildDock() {
  const panel = document.createElement('div'); panel.className = 'panel music-dock';
  const head = document.createElement('div'); head.className = 'panel-head';
  head.append(headLabel('Música<span class="mp-qpos"></span>'), headIcons());
  const body = document.createElement('div'); body.className = 'panel-body';
  body.append(slotEl(), ...infoEls());
  panel.append(head, body);
  const left = document.getElementById('left');
  left.insertBefore(panel, left.firstChild);
  M.el = panel;
  // arrastar o painel para fora o transforma em pop-up
  dragFrom(head, () => null);
}

function buildBar() {
  const bar = document.createElement('div'); bar.className = 'music-bar'; bar.title = 'Arraste para o centro ou para a coluna da esquerda';
  const eq = document.createElement('span'); eq.className = 'eq'; eq.innerHTML = '<i></i><i></i><i></i>';
  const txt = document.createElement('span'); txt.className = 'mb-text';
  const mk = (icon, title, fn, cls) => {
    const b = document.createElement('button'); b.className = 'mb-btn' + (cls ? ' ' + cls : ''); b.innerHTML = IC[icon]; b.title = title;
    b.addEventListener('pointerdown', (e) => e.stopPropagation()); b.onclick = (e) => { e.stopPropagation(); fn(); };
    return b;
  };
  const tog = mk(M.playing ? 'pause' : 'play', 'Tocar/pausar', musicToggle, 'mp-toggle');
  const pv = mk('prev', 'Anterior', () => musicSkip(-1), 'mp-skip mp-prev'), nx = mk('next', 'Próxima', () => musicSkip(1), 'mp-skip mp-next');
  const open = mk('pop', 'Abrir player', () => setMusicMode('popup'));
  const cls = mk('x', 'Fechar', musicStop, 'close');
  const bp = document.createElement('span'); bp.className = 'mb-prog';
  bar.append(eq, txt, pv, tog, nx, open, cls, bp);
  document.getElementById('music-bar-slot').appendChild(bar);
  M.el = bar; M.slot = null;   // na barra o vídeo fica escondido, mas continua tocando
  dragFrom(bar, () => null);
}

function updateMusicInfo() {
  musicaMesa('marcar');
  const it = M.items[M.idx] || {};
  document.querySelectorAll('.music-pop .mp-title, .music-dock .mp-title').forEach(e => e.textContent = it.title || '—');
  document.querySelectorAll('.music-pop .mp-artist, .music-dock .mp-artist').forEach(e =>
    e.textContent = [it.artist, it.duration].filter(Boolean).join(' · '));
  const bt = document.querySelector('.music-bar .mb-text');
  if (bt) {
    bt.innerHTML = ''; bt.append(document.createTextNode(it.title || '—'));
    const pos = queuePos();
    if (pos) { const sm = document.createElement('small'); sm.textContent = '  ' + pos; bt.append(sm); }
  }
}
function queuePos() {
  if (M.embedMode) return M.ytPos || '';
  return M.queue.length > 1 ? `${M.qi + 1}/${M.queue.length}` : '';
}
function flashTitle() {
  document.querySelectorAll('.music-pop .mp-info, .music-dock .mp-info, .music-bar .mb-text').forEach(e => {
    e.classList.remove('swap-in'); void e.offsetWidth; e.classList.add('swap-in');
  });
}
function pulseQueueBtn() {
  document.querySelectorAll('.mp-qbtn').forEach(b => { b.classList.remove('bump'); void b.offsetWidth; b.classList.add('bump'); });
}
function paintModes() {
  document.querySelectorAll('.mp-shuffle').forEach(b => b.classList.toggle('active', M.shuffle));
  document.querySelectorAll('.mp-repeat').forEach(b => {
    b.classList.toggle('active', M.repeat !== 'off'); b.innerHTML = M.repeat === 'one' ? IC.repeat1 : IC.repeat;
    b.title = { off: 'Repetir: desligado', all: 'Repetir: a fila inteira', one: 'Repetir: só esta música' }[M.repeat];
  });
  document.querySelectorAll('.mq-radio').forEach(b => b.classList.toggle('active', M.radio));
  // ⏭ apagado quando não há próxima nem rádio/repetir
  const hasNext = M.embedMode ? !!M.yt : (M.qi + 1 < M.queue.length || M.radio || M.repeat === 'all');
  document.querySelectorAll('.mp-next').forEach(b => b.classList.toggle('dim', !hasNext));
  document.querySelectorAll('.mp-prev').forEach(b => b.classList.toggle('dim', M.embedMode && !M.yt));
  document.querySelectorAll('.mp-shuffle, .mp-repeat, .mp-qbtn').forEach(b => b.classList.toggle('dim', M.embedMode));
  musicaMesa('marcar');
}
function toggleQueue() {
  M.qOpen = !M.qOpen;
  document.querySelectorAll('.mp-queue').forEach(q => q.classList.toggle('open', M.qOpen));
  document.querySelectorAll('.mp-qbtn').forEach(b => b.classList.toggle('on', M.qOpen));
  if (M.qOpen) paintQueue(true);
  // o pop-up cresceu: mantém dentro da tela
  if (M.el && M.mode === 'popup') setTimeout(() => placeCard(M.el, M.el.offsetLeft, M.el.offsetTop), 280);
}
function clearUpcoming() {
  const n = M.queue.length - M.qi - 1;
  if (n <= 0) { logLine('info', 'não há próximas na fila'); return; }
  M.queue.splice(M.qi + 1); paintQueue(); paintModes();
  logLine('info', `fila limpa (${n} música${n > 1 ? 's' : ''} removida${n > 1 ? 's' : ''})`);
}
function thumbOf(e) {
  if (e.thumb) return e.thumb;
  return e.source === 'youtube' && e.id && !e.embed ? `https://i.ytimg.com/vi/${e.id}/mqdefault.jpg` : '';
}
function paintQueue(scroll) {
  const pos = queuePos();
  document.querySelectorAll('.mp-qpos').forEach(e => e.textContent = pos ? ' · ' + pos : '');
  document.querySelectorAll('.mp-qcount').forEach(e => { const n = M.embedMode ? 0 : M.queue.length - M.qi - 1; e.textContent = n > 0 ? (n > 99 ? '99+' : n) : ''; });
  // "a seguir"
  const nxt = M.queue[M.qi + 1];
  const upTxt = M.embedMode ? (M.source === 'spotify' ? '▸ playlist completa no player — escolha a música na lista' : '▸ playlist do YouTube') :
    nxt ? `<b>A SEGUIR</b> ${escHtml(nxt.title)}${nxt.artist ? ' <i>— ' + escHtml(nxt.artist) + '</i>' : ''}` :
    M.repeat === 'all' && M.queue.length ? '<b>A SEGUIR</b> recomeça a fila 🔁' :
    M.radio ? '<b>A SEGUIR</b> <i>modo rádio: músicas parecidas</i> 📻' : '<i>fim da fila — o player fecha quando a música acabar</i>';
  document.querySelectorAll('.mp-upnext').forEach(e => { if (e.innerHTML !== upTxt) e.innerHTML = upTxt; });
  updateMusicInfo(); paintModes();
  // lista
  document.querySelectorAll('.mp-queue').forEach(qp => {
    qp.classList.toggle('embed', M.embedMode);   // playlist tocando dentro do player: a lista já aparece nele
    const name = qp.querySelector('.mq-name');
    name.innerHTML = `FILA${M.listName ? ' · <span>' + escHtml(M.listName) + '</span>' : ''} <em>${M.queue.length} ${M.queue.length === 1 ? 'música' : 'músicas'}</em>`;
    if (!qp.classList.contains('open')) return;
    const list = qp.querySelector('.mq-list');
    list.innerHTML = '';
    M.queue.forEach((e, i) => {
      const row = document.createElement('div');
      row.className = 'mq-row' + (i === M.qi ? ' cur' : i < M.qi ? ' past' : '') + (e.radio ? ' radio' : '');
      row.draggable = i !== M.qi && !M.embedMode;
      const th = thumbOf(e);
      row.innerHTML = `<span class="mq-n">${i === M.qi ? '<span class="eq' + (M.playing ? ' on' : '') + '"><i></i><i></i><i></i></span>' : i + 1}</span>` +
        `<span class="mq-th"${th ? ` style="background-image:url('${th.replace(/'/g, '%27')}')"` : ''}></span>` +
        `<span class="mq-tx"><b></b><i></i></span><span class="mq-d"></span>`;
      row.querySelector('.mq-tx b').textContent = e.title || '—';
      row.querySelector('.mq-tx i').textContent = (e.radio ? '📻 ' : '') + (e.artist || '') + (e.source !== M.source ? ' · ' + srcName(e.source) : '');
      row.querySelector('.mq-d').textContent = e.duration || '';
      if (i !== M.qi) {
        const del = document.createElement('button'); del.className = 'mq-del'; del.innerHTML = IC.x; del.title = 'Tirar da fila';
        del.onclick = (ev) => { ev.stopPropagation(); M.queue.splice(i, 1); if (i < M.qi) M.qi--; paintQueue(); };
        row.appendChild(del);
        row.onclick = () => playEntry(i);
        row.title = 'Tocar agora · arraste para mudar a ordem';
      }
      // arrastar para reordenar
      row.addEventListener('dragstart', (ev) => { ev.dataTransfer.effectAllowed = 'move'; ev.dataTransfer.setData('text/plain', String(i)); row.classList.add('drag'); });
      row.addEventListener('dragend', () => row.classList.remove('drag'));
      row.addEventListener('dragover', (ev) => { ev.preventDefault(); row.classList.add('over'); });
      row.addEventListener('dragleave', () => row.classList.remove('over'));
      row.addEventListener('drop', (ev) => {
        ev.preventDefault(); row.classList.remove('over');
        const from = +ev.dataTransfer.getData('text/plain'); let to = i;
        if (isNaN(from) || from === to || from === M.qi) return;
        const cur = M.queue[M.qi], [mv] = M.queue.splice(from, 1);
        M.queue.splice(to, 0, mv); M.qi = M.queue.indexOf(cur); paintQueue();
      });
      list.appendChild(row);
    });
    if (scroll || list.dataset.qi !== String(M.qi)) {
      list.dataset.qi = M.qi;
      const cur = list.querySelector('.mq-row.cur');
      if (cur) list.scrollTop = Math.max(0, cur.offsetTop - list.offsetTop - 34);
    }
  });
}

/* ---------- arrastar e soltar nas zonas ---------- */
const dzLeft = document.getElementById('dz-left'), dzTop = document.getElementById('dz-top');
function zoneRects() {
  const left = document.getElementById('left'), top = document.getElementById('topbar');
  const r = left.style.display !== 'none' ? left.getBoundingClientRect() : null;
  return { left: r && r.width > 0 ? r : null, top: top.getBoundingClientRect() };
}
function showZones(on) {
  const z = zoneRects();
  [[dzLeft, z.left], [dzTop, z.top]].forEach(([el, r]) => {
    el.classList.toggle('show', on && !!r);
    if (on && r) Object.assign(el.style, { left: r.left + 6 + 'px', top: r.top + 6 + 'px', width: r.width - 12 + 'px', height: r.height - 12 + 'px' });
  });
}
function zoneAt(x, y) {
  const z = zoneRects(), inR = (r) => r && x >= r.left && x <= r.right && y >= r.top && y <= r.bottom;
  return inR(z.top) ? 'bar' : inR(z.left) ? 'dock' : 'popup';
}
// getCard(): o cartão que já existe (pop-up), ou null para "puxar" de painel/barra
function dragFrom(handle, getCard) {
  handle.addEventListener('pointerdown', (e) => {
    if (e.button !== 0) return;
    const sx = e.clientX, sy = e.clientY;
    let card = getCard(), ox = 0, oy = 0, started = false;
    if (card) { const r = card.getBoundingClientRect(); ox = sx - r.left; oy = sy - r.top; }
    const move = (ev) => {
      if (!started) {
        if (Math.abs(ev.clientX - sx) + Math.abs(ev.clientY - sy) < 6) return;
        started = true;
        if (!card) {           // puxando do painel ou da barra: vira pop-up embaixo do mouse
          M.mode = 'popup'; M.popPos = { x: ev.clientX - 150, y: ev.clientY - 14 };
          renderMusicUI(); card = M.el; ox = 150; oy = 14;
          placeCard(card, ev.clientX - ox, ev.clientY - oy);
        }
        card.classList.add('dragging'); musicFrame.classList.add('dragging'); showZones(true);
      }
      placeCard(card, ev.clientX - ox, ev.clientY - oy);
      const z = zoneAt(ev.clientX, ev.clientY);
      dzLeft.classList.toggle('hot', z === 'dock'); dzTop.classList.toggle('hot', z === 'bar');
    };
    const up = (ev) => {
      window.removeEventListener('pointermove', move); window.removeEventListener('pointerup', up);
      if (!started) return;
      showZones(false); musicFrame.classList.remove('dragging');
      if (card) card.classList.remove('dragging');
      const z = zoneAt(ev.clientX, ev.clientY);
      const r = card.getBoundingClientRect();
      if (z === 'popup') { M.popPos = { x: r.left, y: r.top }; setMusicMode('popup', M.popPos); }
      else { setMusicMode(z); logLine('info', 'player movido para ' + (z === 'bar' ? 'a barra do topo' : 'a coluna da esquerda')); }
    };
    window.addEventListener('pointermove', move); window.addEventListener('pointerup', up);
  });
}

/* ---------- mantém o player em cima do espaço reservado ---------- */
function syncLoop(now) {
  M.raf = requestAnimationFrame(syncLoop);
  if (!M.source) return;
  pollProgress(now || performance.now());
  const slot = M.slot;
  let r = slot && slot.isConnected ? slot.getBoundingClientRect() : null;
  if (!r || r.width < 2 || r.height < 2) {      // barra, painel recolhido ou coluna escondida
    if (M.syncChave !== 'fora') { M.syncChave = 'fora'; musicFrame.style.left = '-10000px'; musicFrame.style.clipPath = ''; } return;
  }
  // recorta a parte que sair da coluna (quando o painel rola para fora da vista)
  let clip = '';
  if (M.mode === 'dock') {   // o vídeo não pode passar da área visível do painel (ele rola por dentro quando falta espaço)
    const corpo = M.el && M.el.querySelector('.panel-body');
    const c = (corpo || document.getElementById('left')).getBoundingClientRect();
    const t = Math.max(0, c.top - r.top), b = Math.max(0, r.bottom - c.bottom);
    if (t || b) clip = `inset(${t}px 0 ${b}px 0)`;
  }
  const chave = r.left + ',' + r.top + ',' + r.width + ',' + r.height + ',' + clip;
  if (chave === M.syncChave) return;   // parado no lugar: não mexe no estilo (isto roda a cada quadro enquanto toca)
  M.syncChave = chave;
  const st = musicFrame.style;
  st.left = r.left + 'px'; st.top = r.top + 'px'; st.width = r.width + 'px'; st.height = r.height + 'px';
  st.clipPath = clip;
}
window.addEventListener('resize', () => { if (M.el && M.mode === 'popup') placeCard(M.el, M.el.offsetLeft, M.el.offsetTop); });

/* ---------- fonte padrão da música ---------- */
// SPOTIFY_ON: vem do servidor (.env), no bloco de configuração do index.html
let musicSource = 'ask';
try { musicSource = localStorage.getItem('athena_music_source') || 'ask'; } catch (_) {}
if (musicSource === 'spotify' && !SPOTIFY_ON) musicSource = 'ask';
function setMusicSource(v) {
  musicSource = v;
  try { localStorage.setItem('athena_music_source', v); } catch (_) {}
  logLine('info', 'músicas: ' + { ask: 'perguntar sempre', youtube: 'sempre no YouTube', spotify: 'sempre no Spotify' }[v]);
}
setTimeout(() => {
  const sel = document.getElementById('music-src');
  sel.value = musicSource;
  if (!SPOTIFY_ON) {
    const o = sel.querySelector('option[value="spotify"]'); o.disabled = true; o.textContent = 'Spotify (configure no .env)';
    document.getElementById('music-src-sub').textContent = 'Para usar o Spotify, coloque SPOTIFY_CLIENT_ID e SPOTIFY_CLIENT_SECRET no .env';
  }
}, 0);

/* ---------- "YouTube ou Spotify?" na conversa (cartão de pergunta) ---------- */
function addMusicChoice(bubble, query, m) {
  const then = (m && m.then) || 'play';
  const what = then === 'playlist' ? 'a playlist' : then === 'radio' ? 'a rádio' : '';
  const title = query ? 'Tocar "' + query + '"' + (what ? ' (' + what + ')' : '') + '?' : 'Onde eu toco, Senhor?';
  const pick = (key) => (remember) => {
    if (remember) {
      setMusicSource(key);
      const sel = document.getElementById('music-src'); if (sel) sel.value = key;
      logLine('ok', 'música: daqui pra frente toco sempre no ' + (key === 'spotify' ? 'Spotify' : 'YouTube') + ' (muda em Configurações)');
    }
    musicDo(m && m.then ? Object.assign({}, m, { action: m.then }) : { action: 'play', query }, key);
  };
  const opts = [{ t: 'YouTube', dot: '#ff0033', fn: pick('youtube') }];
  opts.push(SPOTIFY_ON ? { t: 'Spotify', dot: '#1ed760', fn: pick('spotify') }
                       : { t: 'Spotify', dot: '#3a4a40', cls: 'g-no', title: 'Coloque SPOTIFY_CLIENT_ID e SPOTIFY_CLIENT_SECRET no .env', keep: true, fn: () => logLine('warn', 'Spotify não configurado: coloque SPOTIFY_CLIENT_ID e SPOTIFY_CLIENT_SECRET no .env') });
  bubble.appendChild(askCard({ ico: '🎵', tag: 'MÚSICA', sub: 'onde tocar?', icon: '🎧', title, options: opts,
    remember: { label: 'lembrar a escolha' } }));
}
