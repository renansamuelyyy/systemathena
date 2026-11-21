// Athena · Athena OS (fase 3): "coloca X" → vídeo ou só a música? + o pop-up de vídeo.
// O pop-up de música de hoje continua igual: "Só a música" usa ele. Só no Athena OS.
const Video = (() => {
  if (document.body.dataset.sistema !== '1') return { ativo: false };
  const $ = (s, r = document) => r.querySelector(s);
  const h = (s) => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const sem = (t) => String(t || '').toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '');
  const INFANTIL = /galinha pintadinha|patati|patata|peppa|bob esponja|mundo bita|turma da monica|palavra cantada|desenho|infantil|crianc|cocomelon|baby shark|luccas neto|patrulha canina|frozen|pocoyo|masha/;
  const QUER_VIDEO = /\b(clipe|video|videos|trailer|episodio|ep\.?|filme|desenho|live|ao vivo)\b/;
  let regras = {};
  try { regras = JSON.parse(localStorage.getItem('athena-os-video') || '{}'); } catch (_) {}
  const salvaRegras = () => { try { localStorage.setItem('athena-os-video', JSON.stringify(regras)); } catch (_) {} };
  const ICV = {
    play: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M7 4l13 8-13 8z"/></svg>',
    pause: '<svg viewBox="0 0 24 24" fill="currentColor"><rect x="6" y="4" width="4.2" height="16" rx="1"/><rect x="13.8" y="4" width="4.2" height="16" rx="1"/></svg>',
    x: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M6 6l12 12M18 6 6 18"/></svg>',
    cima: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="15" rx="2"/><rect x="11" y="11" width="8" height="6" rx="1" fill="currentColor" stroke="none"/></svg>',
    comp: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M14 10l6-6M14 10V5M14 10h5M10 14l-6 6M10 14v5M10 14H5"/></svg>',
    cheia: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/></svg>',
    pin: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 4h6l-1 6 3 3H7l3-3zM12 13v7"/></svg>',
    ant: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M6 5h2v14H6zM20 5v14L9 12z"/></svg>',
    prox: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M16 5h2v14h-2zM4 5v14l11-7z"/></svg>',
    vol: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 9h4l5-4v14l-5-4H4zM16.5 8.5a5 5 0 0 1 0 7"/></svg>',
    mudo: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 9h4l5-4v14l-5-4H4zM17 9l5 6M22 9l-5 6"/></svg>',
    nota: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 18V5l11-2v13M9 18a3 3 0 1 1-6 0 3 3 0 0 1 6 0zM20 16a3 3 0 1 1-6 0 3 3 0 0 1 6 0z"/></svg>'
  };
  const overlay = (on) => window.dispatchEvent(new CustomEvent('athena:os-overlay', { detail: on }));
  const fmt = (s) => { s = Math.max(0, Math.floor(s || 0)); const m = Math.floor(s / 60); return m + ':' + String(s % 60).padStart(2, '0'); };

  // ================================================================ vídeo ou só a música?
  let escolhaEl = null, tic = 0;
  function escolha(query, m, soMusica) {
    fechaEscolha();
    const infantil = INFANTIL.test(sem(query));
    const sugestao = infantil ? 'video' : 'musica';
    escolhaEl = document.createElement('div');
    escolhaEl.id = 'os-escolha';
    escolhaEl.innerHTML = `<div class="ose-caixa" role="dialog" aria-label="Vídeo ou só a música">
      <div class="ose-topo"><span class="ose-orbe"><canvas width="88" height="88"></canvas></span><span><small>ATHENA · O SENHOR PEDIU</small><b>${h(query)}</b></span><button type="button" class="ose-x" aria-label="Fechar">${ICV.x}</button></div>
      <div class="ose-ops">
        <button type="button" class="ose-op${sugestao === 'video' ? ' sug' : ''}" data-k="video">
          <span class="ose-th ose-th-v">${sugestao === 'video' ? '<em>SUGESTÃO</em>' : ''}<i>${ICV.play}</i></span>
          <b>Vídeo</b><small>abre a janela de vídeo por cima de tudo</small><span class="ose-chips"><span>YouTube</span></span></button>
        <button type="button" class="ose-op${sugestao === 'musica' ? ' sug' : ''}" data-k="musica">
          <span class="ose-th ose-th-m">${sugestao === 'musica' ? '<em>SUGESTÃO</em>' : ''}<span class="ose-onda">${[8,14,10,22,18,30,20,34,22,40,26,34,18,26,14,20,10,12].map(v => `<i style="height:${v}px"></i>`).join('')}</span></span>
          <b>Só a música</b><small>toca no player, sem atrapalhar a tela</small>
          <span class="ose-chips">${typeof SPOTIFY_ON !== 'undefined' && SPOTIFY_ON ? '<span data-src="spotify">Spotify</span>' : ''}<span data-src="youtube">YouTube</span></span></button>
      </div>
      <div class="ose-pe"><label><input type="checkbox"> ${infantil ? 'Lembrar: desenho e infantil sempre em vídeo' : 'Lembrar: música sempre só o áudio'}</label>
        <span class="ose-conta"></span><button type="button" class="ose-vai">${sugestao === 'video' ? 'Abrir vídeo' : 'Tocar a música'}</button></div>
      <div class="ose-barra"><i></i></div>
    </div>`;
    setTimeout(() => {   // a esferinha de pontos do topo
      const cv = escolhaEl && escolhaEl.querySelector('.ose-orbe canvas'); if (!cv) return;
      const c = cv.getContext('2d'), N = 70, g = Math.PI * (3 - Math.sqrt(5));
      c.fillStyle = getComputedStyle(document.body).getPropertyValue('--accent').trim() || '#4fd8ff';
      for (let i = 0; i < N; i++) { const y = 1 - (i / (N - 1)) * 2, r = Math.sqrt(1 - y * y), th = g * i, x = Math.cos(th) * r, z = Math.sin(th) * r, k = (z + 1) / 2;
        c.globalAlpha = 0.25 + k * 0.75; c.beginPath(); c.arc(44 + x * 28, 44 + y * 28, 0.9 + k * 1.5, 0, 7); c.fill(); }
    }, 0);
    document.body.appendChild(escolhaEl);
    overlay(true);
    requestAnimationFrame(() => escolhaEl.classList.add('on'));
    const lembra = $('input', escolhaEl);
    const decide = (k, fonte) => {
      if (lembra.checked) { if (infantil) regras.infantil = k; else regras.musica = k; salvaRegras(); }
      fechaEscolha();
      if (k === 'video') abrir(query); else soMusica(fonte);
    };
    escolhaEl.querySelectorAll('.ose-op').forEach(b => b.onclick = (e) => {
      const chip = e.target.closest('[data-src]');
      decide(b.dataset.k, chip ? chip.dataset.src : null);
    });
    $('.ose-vai', escolhaEl).onclick = () => decide(sugestao, null);
    $('.ose-x', escolhaEl).onclick = () => { fechaEscolha(); logLine('info', 'música: cancelado'); };
    escolhaEl.addEventListener('pointerdown', () => { clearInterval(tic); const c = $('.ose-conta', escolhaEl); if (c) c.textContent = ''; escolhaEl.classList.add('parou'); }, { once: true });
    let n = 6;
    const conta = $('.ose-conta', escolhaEl);
    conta.textContent = (sugestao === 'video' ? 'vídeo' : 'música') + ' em ' + n + ' s';
    clearInterval(tic);
    tic = setInterval(() => {
      n--; if (!escolhaEl) return clearInterval(tic);
      conta.textContent = (sugestao === 'video' ? 'vídeo' : 'música') + ' em ' + n + ' s';
      if (n <= 0) { clearInterval(tic); decide(sugestao, null); }
    }, 1000);
  }
  function fechaEscolha() {
    clearInterval(tic);
    if (!escolhaEl) return;
    const e = escolhaEl; escolhaEl = null;
    e.classList.remove('on'); setTimeout(() => e.remove(), 260);
    overlay(false);
  }
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && escolhaEl) { e.stopPropagation(); fechaEscolha(); } }, true);

  // "toca X" vindo da conversa: decide antes de tocar
  if (typeof handleMusic === 'function') {
    const orig = handleMusic;
    handleMusic = function (bubble, m) {   // eslint-disable-line no-global-assign
      const tocar = m && m.query && (m.action === 'play' || (m.action === 'ask' && (!m.then || m.then === 'play')));
      if (!tocar || m.source === 'spotify') return orig(bubble, m);
      const q = sem(m.query), infantil = INFANTIL.test(q);
      if (QUER_VIDEO.test(q) || (infantil && regras.infantil === 'video')) return abrir(m.query);
      if ((infantil && regras.infantil === 'musica') || (!infantil && regras.musica === 'musica')) return orig(bubble, m);
      escolha(m.query, m, (fonte) => {
        if (m.action === 'play' && !fonte) return orig(bubble, m);
        const src = fonte || (typeof musicSource !== 'undefined' && musicSource !== 'ask' ? musicSource : 'youtube');
        musicDo({ action: 'play', query: m.query }, src);
      });
    };
  }

  // ================================================================ pop-up de vídeo
  let win = null, yt = null, itens = [], idx = 0, prog = 0, arrasta = null;
  function monta() {
    win = document.createElement('div');
    win.id = 'os-video';
    win.innerHTML = `
      <div class="osv2-topo"><span class="osv2-fonte">YOUTUBE</span><b class="osv2-tit">—</b>
        <button type="button" class="osv2-b osv2-comp" title="Compacto">${ICV.comp}</button>
        <button type="button" class="osv2-b osv2-tela-c" title="Tela cheia">${ICV.cheia}</button>
        <button type="button" class="osv2-b osv2-cima" title="Por cima de tudo (na frente dos outros apps)">${ICV.pin}</button>
        <button type="button" class="osv2-b osv2-x" aria-label="Fechar o vídeo">${ICV.x}</button></div>
      <div class="osv2-meio">
        <div class="osv2-tela"><div id="osv2-player"></div><div class="osv2-fala"></div></div>
        <div class="osv2-lado"><span class="osv2-rot">A SEGUIR</span><div class="osv2-lista"></div></div>
      </div>
      <div class="osv2-pe">
        <div class="osv2-prog"><i></i><b></b></div>
        <div class="osv2-ctl"><button type="button" class="osv2-ant" aria-label="Anterior">${ICV.ant}</button><button type="button" class="osv2-pp" aria-label="Tocar ou pausar">${ICV.pause}</button><button type="button" class="osv2-prox" aria-label="Próximo">${ICV.prox}</button>
          <button type="button" class="osv2-vol" aria-label="Som">${ICV.vol}</button><span class="osv2-tempo">0:00 / 0:00</span>
          <span class="osv2-esp"></span><button type="button" class="osv2-audio">${ICV.nota}<span>Só áudio</span></button></div>
      </div>
      <span class="osv2-canto" aria-hidden="true"></span>`;
    document.body.appendChild(win);
    $('.osv2-x', win).onclick = fechar;
    $('.osv2-pp', win).onclick = () => { if (!yt) return; const st = yt.getPlayerState ? yt.getPlayerState() : -1; st === 1 ? yt.pauseVideo() : yt.playVideo(); };
    $('.osv2-audio', win).onclick = soAudio;
    $('.osv2-cima', win).onclick = porCima;
    $('.osv2-comp', win).onclick = () => win.classList.toggle('compacto');
    $('.osv2-tela-c', win).onclick = () => { if (document.fullscreenElement) document.exitFullscreen(); else win.requestFullscreen && win.requestFullscreen().catch(() => {}); };
    $('.osv2-ant', win).onclick = () => { if (idx > 0) toca(idx - 1); else if (yt && yt.seekTo) yt.seekTo(0, true); };
    $('.osv2-prox', win).onclick = () => { if (idx + 1 < itens.length) toca(idx + 1); };
    $('.osv2-vol', win).onclick = () => { if (!yt || !yt.isMuted) return; const m = yt.isMuted(); m ? yt.unMute() : yt.mute(); $('.osv2-vol', win).innerHTML = m ? ICV.vol : ICV.mudo; };
    const pr = $('.osv2-prog', win);
    pr.onclick = (e) => { if (!yt || !yt.getDuration) return; const r = pr.getBoundingClientRect(); yt.seekTo(yt.getDuration() * Math.min(1, Math.max(0, (e.clientX - r.left) / r.width)), true); };
    // arrastar pelo topo e redimensionar pelo canto
    $('.osv2-topo', win).addEventListener('pointerdown', (e) => {
      if (e.target.closest('button')) return;
      const r = win.getBoundingClientRect(); arrasta = { t: 'm', x: e.clientX - r.left, y: e.clientY - r.top };
      win.setPointerCapture(e.pointerId); win.classList.add('mexe');
    });
    $('.osv2-canto', win).addEventListener('pointerdown', (e) => {
      const r = win.getBoundingClientRect(); arrasta = { t: 'r', x: e.clientX, y: e.clientY, w: r.width, h: r.height };
      win.setPointerCapture(e.pointerId); win.classList.add('mexe'); e.stopPropagation();
    });
    win.addEventListener('pointermove', (e) => {
      if (!arrasta) return;
      if (arrasta.t === 'm') {
        const x = Math.min(innerWidth - 120, Math.max(-win.offsetWidth + 160, e.clientX - arrasta.x)), y = Math.min(innerHeight - 60, Math.max(0, e.clientY - arrasta.y));
        win.style.left = x + 'px'; win.style.top = y + 'px'; win.style.right = 'auto';
      } else {
        win.style.width = Math.max(520, arrasta.w + e.clientX - arrasta.x) + 'px';
        win.style.height = Math.max(320, arrasta.h + e.clientY - arrasta.y) + 'px';
      }
    });
    const solta = () => { arrasta = null; win.classList.remove('mexe'); };
    win.addEventListener('pointerup', solta); win.addEventListener('pointercancel', solta);
  }
  function pintaLista() {
    $('.osv2-lista', win).innerHTML = itens.map((v, i) => i === idx ? '' : `<button type="button" class="osv2-item" data-i="${i}">
      <span class="osv2-thumb" style="background-image:url('${h(v.thumb || '')}')"><em>${h(v.duration || '')}</em></span><b>${h(v.title)}</b><small>${h(v.artist || '')}</small></button>`).join('');
    win.querySelectorAll('.osv2-item').forEach(b => b.onclick = () => toca(+b.dataset.i));
  }
  async function toca(i) {
    idx = i; const v = itens[i]; if (!v) return;
    $('.osv2-tit', win).textContent = v.title; pintaLista();
    try {
      await loadYT();
      if (yt && yt.loadVideoById) { yt.loadVideoById(v.id); return; }
      yt = new YT.Player('osv2-player', { videoId: v.id, width: '100%', height: '100%',
        playerVars: { autoplay: 1, rel: 0, modestbranding: 1, playsinline: 1, iv_load_policy: 3, ...(document.body.dataset.sistema === '1' ? { fs: 0 } : {}) },   // no sistema: tela cheia é a da Athena (botão ⛶), não a do YouTube/Chrome
        events: {
          onStateChange: (e) => { $('.osv2-pp', win).innerHTML = e.data === 1 ? ICV.pause : ICV.play; if (e.data === 0 && idx + 1 < itens.length) toca(idx + 1); },
          onError: () => { logLine('warn', 'vídeo bloqueado fora do YouTube; indo para o próximo'); if (idx + 1 < itens.length) toca(idx + 1); }
        } });
    } catch (e) { logLine('err', 'vídeo: ' + e.message); }
  }
  async function abrir(query) {
    if (typeof musicActive === 'function' && musicActive()) { try { musicPause(); } catch (_) {} }
    if (!win) monta();
    win.classList.add('on'); overlay(true);
    $('.osv2-tit', win).textContent = 'Procurando "' + query + '"…';
    fala('Achei, Senhor.');
    try { itens = (await musicSearch('youtube', query)).slice(0, 8); }
    catch (e) { $('.osv2-tit', win).textContent = 'Não achei "' + query + '"'; logLine('err', 'vídeo: ' + e.message); return; }
    logLine('ok', 'vídeo: ' + itens[0].title);
    toca(0);
    clearInterval(prog);
    prog = setInterval(() => {
      if (!yt || !yt.getCurrentTime || !win.classList.contains('on')) return;
      const t = yt.getCurrentTime(), d = yt.getDuration() || 0;
      $('.osv2-tempo', win).textContent = fmt(t) + ' / ' + fmt(d);
      const p = d ? t / d * 100 : 0;
      $('.osv2-prog i', win).style.transform = `scaleX(${p / 100})`; $('.osv2-prog b', win).style.left = p + '%';
    }, 500);
  }
  function fala(t) {
    const f = $('.osv2-fala', win); f.textContent = 'Athena: "' + t + '"'; f.classList.add('on');
    clearTimeout(f._t); f._t = setTimeout(() => f.classList.remove('on'), 4500);
  }
  function fechar() {
    if (!win || !win.classList.contains('on')) return;
    clearInterval(prog);
    try { yt && yt.destroy(); } catch (_) {}
    yt = null; $('.osv2-tela', win).innerHTML = '<div id="osv2-player"></div><div class="osv2-fala"></div>';
    win.classList.remove('on'); overlay(false);
  }
  function soAudio() {   // continua no pop-up de música de hoje
    const v = itens[idx]; if (!v) return;
    const t = yt && yt.getCurrentTime ? yt.getCurrentTime() : 0;
    fechar();
    try {
      M.queue = [qEntry('youtube', v, { items: [v], query: v.title })]; M.listName = '';
      playEntry(0).then(() => setTimeout(() => { try { M.yt && t > 3 && M.yt.seekTo(t, true); } catch (_) {} }, 1500));
    } catch (e) { musicDo({ action: 'play', query: v.title }, 'youtube'); }
  }
  // "Por cima de tudo": janela do Chrome que fica na frente dos outros apps (Picture-in-Picture de documento)
  async function porCima() {
    const v = itens[idx]; if (!v) return;
    if (!('documentPictureInPicture' in window)) { logLine('warn', 'este navegador não deixa o vídeo ficar por cima'); return; }
    const t = Math.floor(yt && yt.getCurrentTime ? yt.getCurrentTime() : 0);
    const r = win.getBoundingClientRect();
    try {
      const pip = await documentPictureInPicture.requestWindow({ width: Math.round(Math.min(r.width, 720)), height: Math.round(Math.min(r.width, 720) * 9 / 16) });
      pip.document.title = v.title;
      pip.document.body.style.cssText = 'margin:0;background:#000;overflow:hidden';
      const f = pip.document.createElement('iframe');
      f.src = `https://www.youtube.com/embed/${encodeURIComponent(v.id)}?autoplay=1&start=${t}&rel=0&modestbranding=1`;
      f.allow = 'autoplay; encrypted-media; picture-in-picture'; f.style.cssText = 'border:0;width:100vw;height:100vh';
      pip.document.body.appendChild(f);
      fechar();
      logLine('ok', 'vídeo por cima de tudo (feche a janelinha para parar)');
    } catch (e) { logLine('err', 'não consegui pôr o vídeo por cima: ' + e.message); }
  }

  return { ativo: true, abrir, escolha, fechar };
})();
