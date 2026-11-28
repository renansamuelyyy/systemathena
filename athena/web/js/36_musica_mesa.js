// Athena System 2.0 · a música da Athena na área de trabalho nova.
// Com o athena-shell rodando, o player desta página não desenha mais o pop-up (nem o painel/barra antigos):
// ele toca escondido e conta ao servidor o que está tocando (/api/os/shell/musica). O widget de vidro da mesa
// (shell/mesa.html) mostra e manda os botões de volta (SSE "musica_cmd" → comando()).
// "Ver o vídeo" (anúncio do YouTube, clipe) mostra o player no palco do painel da Athena até o Senhor fechar.
window.MusicaMesa = (() => {
  const nada = { marcar() {}, montar() {}, revelar() {}, esconderVideo() {}, comando() {}, ativo: false };
  if (document.body.dataset.sistema !== '1') return nada;

  // ---------------------------------------------------------------- o retrato do player (só o que o widget precisa)
  const ytCapa = (url, id) => {
    const m = /i\.ytimg\.com\/vi\/([\w-]{6,20})\//.exec(url || '');
    const vid = (m && m[1]) || id;
    return vid ? `https://i.ytimg.com/vi/${vid}/mqdefault.jpg` : '';   // 16:9 sem as faixas pretas do hqdefault
  };
  const capaDe = (e, it) => {
    const x = it || e || {};
    if ((e && e.source || M.source) === 'youtube') {
      if (x.thumb && !/ytimg/.test(x.thumb)) return x.thumb;
      return e && e.embed && !(it && it.id && it.id !== e.id) ? ytCapa(e.thumb) : ytCapa(x.thumb, x.id);
    }
    return x.thumb || (e && e.thumb) || '';
  };
  function retrato() {
    if (!M.source) return { ativo: false };
    const e = M.queue[M.qi] || {}, it = M.items[M.idx] || e;
    const temProx = M.embedMode ? !!M.yt : (M.qi + 1 < M.queue.length || M.radio || M.repeat === 'all');
    const nx = M.queue[M.qi + 1];
    return {
      ativo: true, fonte: M.source, titulo: it.title || e.title || '—', artista: it.artist || e.artist || '',
      capa: capaDe(e, it), tocando: !!M.playing, pos: +(M.pos || 0).toFixed(2), dur: +(M.dur || 0).toFixed(2), t: Date.now(),
      volume: M.volume, mudo: !!M.muted, tem_volume: M.source === 'youtube', tem_video: M.source === 'youtube',
      video: musicFrame.classList.contains('reveal'), aleatorio: !!M.shuffle, repetir: M.repeat, radio: !!M.radio,
      tem_proxima: temProx, tem_anterior: !(M.embedMode && !M.yt), embed: !!M.embedMode, lista: M.listName || '',
      posicao: typeof queuePos === 'function' ? queuePos() : '', qi: M.qi, total: M.queue.length,
      seguinte: M.embedMode ? '' : nx ? nx.title + (nx.artist ? ' — ' + nx.artist : '') : M.radio ? 'modo rádio: músicas parecidas' : '',
      fila: M.embedMode ? [] : M.queue.slice(M.qi + 1, M.qi + 8).map((x, k) => ({ i: M.qi + 1 + k, titulo: x.title || '—', artista: x.artist || '',
        capa: capaDe(x), duracao: x.duration || '', radio: !!x.radio })),
    };
  }

  // ---------------------------------------------------------------- envio (só quando muda; a posição o widget calcula sozinho)
  let ultimaChave = '', ultimo = null, agendado = 0, ultimoEnvio = 0;
  const postar = (d, keep) => fetch('/api/os/shell/musica', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(d), keepalive: !!keep }).catch(() => {});
  function enviar(forcar) {
    agendado = 0;
    const d = retrato();
    const { pos, t, ...resto } = d;
    const chave = JSON.stringify({ ...resto, dur: Math.round(d.dur || 0) });
    const agora = Date.now();
    let pulou = false;
    if (ultimo && ultimo.ativo && d.ativo) {
      // onde o widget acha que a música está (ele anda sozinho enquanto toca): longe disso = pulou/atrasou
      const previsto = ultimo.pos + (ultimo.tocando ? (agora - ultimo.t) / 1000 : 0);
      pulou = Math.abs(previsto - d.pos) > 1.2;
    }
    const velho = d.ativo && d.tocando && agora - ultimoEnvio > 15000;   // de vez em quando, para não acumular desvio
    if (!forcar && chave === ultimaChave && !pulou && !velho) return;
    ultimaChave = chave; ultimo = d; ultimoEnvio = agora;
    postar(d);
  }
  function marcar() { if (!agendado) agendado = setTimeout(enviar, 90); }
  // a página fechou/recarregou: o widget some (senão ficaria mostrando uma música que parou)
  addEventListener('pagehide', () => { if (M.source) postar({ ativo: false }, true); });
  setTimeout(() => enviar(true), 1500);   // começo: limpa o que tenha ficado de antes
  // Com o painel escondido (janela fora da tela) o navegador pode segurar os quadros (requestAnimationFrame) desta
  // página: o tempo da música é lido aqui também, por relógio, para o widget nunca ficar com a posição parada.
  setInterval(() => {
    if (!M.source) return;
    if (M.yt && typeof M.yt.getCurrentTime === 'function' && !M.seeking) {
      try { M.pos = M.yt.getCurrentTime() || 0; M.dur = M.yt.getDuration() || 0; } catch (_) {}
    }
    enviar();
  }, 1000);

  // ---------------------------------------------------------------- modo mesa: nada de pop-up; só o vídeo, quando pedido
  let palcoVideo = null;
  function montar() {
    M.el = null;
    M.slot = palcoVideo && palcoVideo.isConnected ? palcoVideo.querySelector('.mpp-video') : null;
    M.syncChave = '';
    marcar();
  }
  function revelar() {
    if (!naMesa()) return;
    try { Mesa.mostrar({ foco: false }); } catch (_) {}
    if (!palcoVideo) {
      palcoVideo = document.createElement('div');
      palcoVideo.id = 'mp-palco';
      palcoVideo.innerHTML = `<div class="mpp-cab"><span class="mpp-tit"><i></i>Vídeo · YouTube</span>
        <button type="button" class="mpp-fechar" title="Fechar o vídeo (a música continua)" aria-label="Fechar o vídeo"><svg viewBox="0 0 24 24" width="12" height="12" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round"><path d="M6 6l12 12M18 6 6 18"/></svg></button></div>
        <div class="mpp-video"></div>`;
      palcoVideo.querySelector('.mpp-fechar').addEventListener('click', (e) => { e.stopPropagation(); endReveal(); });
    }
    const palco = document.getElementById('center');
    if (palco && !palcoVideo.isConnected) palco.appendChild(palcoVideo);
    M.slot = palcoVideo.querySelector('.mpp-video'); M.syncChave = '';
    if (window.Movimento) {
      Movimento.animar(palcoVideo, [{ transform: 'scale(.92)', opacity: 0 }, { transform: 'none', opacity: 1 }], { mola: 'viva' });
      Movimento.animar(musicFrame, [{ opacity: 0 }, { opacity: 1 }], { ms: 260, curva: 'ease-out', atraso: 60, preencher: 'backwards' });
    }
    enviar(true);
  }
  function esconderVideo() {
    if (palcoVideo) palcoVideo.remove();
    if (naMesa()) M.slot = null;
    M.syncChave = '';
    setTimeout(() => enviar(true), 0);
  }
  // o painel fechou (Esc, clique fora): o vídeo volta a tocar escondido
  new MutationObserver(() => {
    if (musicFrame.classList.contains('reveal') && naMesa() && !document.body.classList.contains('painel-visivel')) endReveal();
  }).observe(document.body, { attributes: true, attributeFilter: ['class'] });

  // ---------------------------------------------------------------- os botões do widget (e da central)
  function comando(d) {
    if (!d || !M.source) return;
    const v = d.valor;
    switch (d.acao) {
      case 'alternar': musicToggle(); break;
      case 'tocar': musicResume(); break;
      case 'pausar': musicPause(); break;
      case 'anterior': musicSkip(-1); break;
      case 'proxima': musicSkip(1); break;
      case 'buscar': if (M.dur > 0 && isFinite(v)) { musicSeek(Math.max(0, Math.min(+v, M.dur - 0.5))); musicResume(); } break;
      case 'volume': if (isFinite(v)) musicVolume(Math.max(0, Math.min(100, Math.round(+v)))); break;
      case 'mudo': musicMute(typeof v === 'boolean' ? v : !M.muted); break;
      case 'aleatorio': musicShuffle(); break;
      case 'repetir': musicRepeat(); break;
      case 'radio': musicRadio(); break;
      case 'fila_tocar': if (Number.isInteger(v) && v > M.qi && v < M.queue.length && !M.embedMode) playEntry(v); break;
      case 'fechar': musicStop(); break;
      case 'video': if (M.source === 'youtube') musicReveal(); break;
    }
    setTimeout(() => enviar(true), 60);
  }

  return { ativo: true, marcar, montar, revelar, esconderVideo, comando, retrato };
})();
