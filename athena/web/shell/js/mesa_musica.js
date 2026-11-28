// Athena System 2.0 · widget "Tocando agora" da área de trabalho (o pop-up de música de vidro).
// Quem toca é a página da Athena (YouTube/Spotify); ela conta o estado em /api/os/shell/musica e o SSE "musica"
// traz as mudanças (mesa.js repassa como o evento "athena-musica"). Os botões daqui vão em /api/os/shell/musica/comando.
// Tudo que se mexe é transform/opacity (compositor): a barra de progresso anda sozinha a cada quadro enquanto toca,
// a partir da última posição contada (pos + tempo desde então), sem perguntar nada à Athena.
(() => {
  'use strict';
  const $ = (s, r = document) => r.querySelector(s);
  const MV = window.Movimento;
  const w = $('.wg-mus'), fila = $('.wg-fila'), raiz = $('#widgets');
  if (!w || !raiz) return;
  const cmd = (acao, valor) => fetch('/api/os/shell/musica/comando', { method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(valor === undefined ? { acao } : { acao, valor }) }).catch(() => {});
  const esc = (t) => String(t == null ? '' : t).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const cssUrl = (u) => (u && /^https:\/\//.test(u) ? `url("${u.replace(/["\\\n]/g, '')}")` : 'none');
  const hms = (s) => { s = Math.max(0, Math.floor(s || 0)); const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, x = String(s % 60).padStart(2, '0'); return h ? `${h}:${String(m).padStart(2, '0')}:${x}` : `${m}:${x}`; };

  // ---------------------------------------------------------------- ícones
  const S = (d, f) => `<svg viewBox="0 0 24 24" ${f ? 'fill="currentColor"' : 'fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"'} aria-hidden="true">${d}</svg>`;
  const IC = {
    tocar: S('<path d="M7.5 5.2v13.6a1 1 0 0 0 1.52.85l10.6-6.8a1 1 0 0 0 0-1.7L9.02 4.35A1 1 0 0 0 7.5 5.2z"/>', 1),
    pausar: S('<rect x="6" y="4.5" width="4.4" height="15" rx="1.3"/><rect x="13.6" y="4.5" width="4.4" height="15" rx="1.3"/>', 1),
    anterior: S('<rect x="3.5" y="5.5" width="2.4" height="13" rx="1"/><path d="M12.2 6.9v10.2a.9.9 0 0 1-1.42.73L4.7 13.6"/><path d="M11.6 12.73 18.1 17.3a.9.9 0 0 0 1.4-.74V7.44a.9.9 0 0 0-1.4-.74L11.6 11.27a.9.9 0 0 0 0 1.46z"/><path d="M5.2 12.73l6.6 4.57V6.7l-6.6 4.57a.9.9 0 0 0 0 1.46z"/>', 1),
    proxima: S('<rect x="18.1" y="5.5" width="2.4" height="13" rx="1"/><path d="M12.4 11.27 5.9 6.7a.9.9 0 0 0-1.4.74v9.12a.9.9 0 0 0 1.4.74l6.5-4.57a.9.9 0 0 0 0-1.46z"/><path d="M18.8 11.27 12.2 6.7v10.6l6.6-4.57a.9.9 0 0 0 0-1.46z"/>', 1),
    aleatorio: S('<path d="M16 4h4v4"/><path d="M4 18.5h2.6a4 4 0 0 0 3.3-1.7l4.2-6.1A4 4 0 0 1 17.4 9H20"/><path d="M16 20h4v-4"/><path d="M4 5.5h2.6a4 4 0 0 1 3.3 1.7l.8 1.2"/><path d="M13.3 15.6l.8 1.2a4 4 0 0 0 3.3 1.7H20"/>'),
    repetir: S('<path d="M17 3.5 20 6.5l-3 3"/><path d="M4 11.5v-1a4 4 0 0 1 4-4h12"/><path d="M7 20.5l-3-3 3-3"/><path d="M20 12.5v1a4 4 0 0 1-4 4H4"/>'),
    repetir1: S('<path d="M17 3.5 20 6.5l-3 3"/><path d="M4 11.5v-1a4 4 0 0 1 4-4h12"/><path d="M7 20.5l-3-3 3-3"/><path d="M20 12.5v1a4 4 0 0 1-4 4H4"/><path d="M11 10.6l1.4-.9v4.6" stroke-width="1.7"/>'),
    vol0: S('<path d="M11 5 6.5 8.6H4a1 1 0 0 0-1 1v4.8a1 1 0 0 0 1 1h2.5L11 19z" fill="currentColor" stroke="none"/><path d="m16 9.5 5 5M21 9.5l-5 5"/>'),
    vol1: S('<path d="M11 5 6.5 8.6H4a1 1 0 0 0-1 1v4.8a1 1 0 0 0 1 1h2.5L11 19z" fill="currentColor" stroke="none"/><path d="M15 9.5a3.6 3.6 0 0 1 0 5"/>'),
    vol2: S('<path d="M11 5 6.5 8.6H4a1 1 0 0 0-1 1v4.8a1 1 0 0 0 1 1h2.5L11 19z" fill="currentColor" stroke="none"/><path d="M15 9.5a3.6 3.6 0 0 1 0 5"/><path d="M17.8 6.8a7.4 7.4 0 0 1 0 10.4"/>'),
    video: S('<rect x="2.8" y="5" width="18.4" height="13" rx="3"/><path d="M10.2 9.3v4.4l3.8-2.2z" fill="currentColor"/><path d="M8 21h8"/>'),
    fila: S('<path d="M3.5 6h12M3.5 11h12M3.5 16h7"/><path d="M17.5 20.2v-8.6l3.5-1.2"/><circle cx="15.6" cy="20" r="1.9"/>'),
    radio: S('<circle cx="12" cy="12" r="2"/><path d="M16.2 7.8a6 6 0 0 1 0 8.4M7.8 16.2a6 6 0 0 1 0-8.4M19.1 4.9a10 10 0 0 1 0 14.2M4.9 19.1a10 10 0 0 1 0-14.2"/>'),
    x: S('<path d="M6 6l12 12M18 6 6 18" stroke-width="2.6"/>'),
    nota: S('<path d="M9 18.5V6.2l10-2v12" stroke-width="2"/><circle cx="6.6" cy="18.5" r="2.4" fill="currentColor"/><circle cx="16.6" cy="16.3" r="2.4" fill="currentColor"/>'),
  };
  // os ícones da barra de controle: anterior/próxima mais simples (dois triângulos), como no macOS
  IC.anterior = S('<path d="M11.4 12.8 19 17.6a.9.9 0 0 0 1.4-.76V7.16a.9.9 0 0 0-1.4-.76l-7.6 4.8a.95.95 0 0 0 0 1.6z"/><path d="M2.6 12.8l7.6 4.8a.9.9 0 0 0 1.4-.76V7.16a.9.9 0 0 0-1.4-.76L2.6 11.2a.95.95 0 0 0 0 1.6z"/>', 1);
  IC.proxima = S('<path d="M12.6 11.2 5 6.4a.9.9 0 0 0-1.4.76v9.68a.9.9 0 0 0 1.4.76l7.6-4.8a.95.95 0 0 0 0-1.6z"/><path d="M21.4 11.2 13.8 6.4a.9.9 0 0 0-1.4.76v9.68a.9.9 0 0 0 1.4.76l7.6-4.8a.95.95 0 0 0 0-1.6z"/>', 1);
  $('.wm-pi-tocar', w).innerHTML = IC.tocar;
  $('.wm-pi-pausar', w).innerHTML = IC.pausar;
  $('[data-c="anterior"]', w).innerHTML = IC.anterior;
  $('[data-c="proxima"]', w).innerHTML = IC.proxima;
  $('[data-c="aleatorio"]', w).innerHTML = IC.aleatorio;
  $('[data-c="video"]', w).innerHTML = IC.video;
  $('[data-c="fila"]', w).insertAdjacentHTML('afterbegin', IC.fila);
  $('.wm-x', w).innerHTML = IC.x;
  $('.wf-radio-ic', fila).innerHTML = IC.radio;

  // ---------------------------------------------------------------- estado
  let m = { ativo: false };
  let base = { pos: 0, t: 0, dur: 0, tocando: false };   // de onde a barra calcula a posição
  let filaSaindo = null;
  let chaveFaixa = '', filaAberta = false, arrastando = null, volLocal = null, volAte = 0;
  const posAgora = () => {
    if (!base.dur) return base.pos;
    const p = base.pos + (base.tocando ? (Date.now() - base.t) / 1000 : 0);
    return Math.max(0, Math.min(base.dur, p));
  };

  // ---------------------------------------------------------------- reorganizar a coluna com FLIP (os outros widgets deslizam)
  function reorganizar(mudar) {
    const els = [...raiz.children].filter((e) => !e.hidden);
    const antes = new Map(els.map((e) => [e, e.getBoundingClientRect()]));
    mudar();
    posicionarFila();
    if (!MV) return;
    for (const [e, r] of antes) if (!e.hidden && e.isConnected) { e.getAnimations().forEach((a) => a.id === 'flip' && a.cancel()); const a = MV.flip(e, r, { escala: false, mola: 'viva' }); if (a) a.id = 'flip'; }
  }

  // ---------------------------------------------------------------- aparecer / sumir (o "pop-up")
  let saindo = null;
  function aparecer() {
    if (saindo) { saindo.cancel(); saindo = null; }
    if (!w.hidden) return;
    reorganizar(() => { w.hidden = false; });
    if (!MV) return;
    MV.animar(w, [{ transform: 'translateY(-14px) scale(.84)', opacity: 0 }, { transform: 'none', opacity: 1 }], { mola: 'quica' });
    MV.animar($('.wm-capa', w), [{ transform: 'scale(.55) rotate(-8deg)', opacity: 0 }, { transform: 'scale(1)', opacity: 1 }], { mola: 'quica', atraso: 90, preencher: 'backwards', composite: 'add' });
    MV.escalonar([$('.wm-txt', w), $('.wm-prog', w), ...w.querySelectorAll('.wm-ctl > *'), $('.wm-pe', w)],
      [{ transform: 'translateY(8px)', opacity: 0 }, { transform: 'none', opacity: 1 }], { mola: 'viva', passo: 32, max: 260, atraso: 120 });
  }
  function sumir() {
    if (w.hidden || saindo) return;
    if (filaAberta) abrirFila(false, true);
    if (!MV) { reorganizar(() => { w.hidden = true; }); return; }
    saindo = MV.animar(w, [{ transform: 'none', opacity: 1 }, { transform: 'scale(.88)', opacity: 0 }], { ms: 220, curva: 'cubic-bezier(.3, .3, .6, 1)', preencher: 'forwards' });
    saindo.onfinish = () => { saindo.cancel(); saindo = null; reorganizar(() => { w.hidden = true; }); };
  }

  // ---------------------------------------------------------------- fila (A seguir)
  const corGota = () => (document.documentElement.dataset.tema === 'escuro' || document.documentElement.classList.contains('escuro')) ? { cor: 'rgba(150, 178, 205, .9)', opacidade: 0.42 } : { cor: 'rgba(255, 255, 255, .95)', opacidade: 0.62 };
  // fica ao lado do cartão de música, com a "setinha" apontando para a capa; nunca passa do fim da coluna
  function posicionarFila() {
    if (fila.hidden) return;
    const x = w.offsetLeft + w.offsetWidth + 16;
    const alto = fila.offsetHeight, limite = raiz.clientHeight;
    const y = Math.max(0, Math.min(w.offsetTop, limite - alto));
    fila.style.left = x + 'px'; fila.style.top = y + 'px';
    fila.style.setProperty('--seta', (w.offsetTop - y + 30) + 'px');
  }
  function abrirFila(on, semAnim) {
    if (on === filaAberta) return;
    filaAberta = on;
    $('[data-c="fila"]', w).setAttribute('aria-expanded', String(on));
    if (filaSaindo) { filaSaindo.cancel(); filaSaindo = null; }
    if (on) {
      pintarFila();
      fila.hidden = false;
      posicionarFila();
      if (MV && MV.gota) {
        // a fila sai do cartão como uma gota de vidro que se estica para o lado e se solta
        MV.gota(w, [fila], { ...corGota(), passo: 0 });
        MV.escalonar(fila.querySelectorAll('.wf-rows li'), [{ transform: 'translateX(-10px)', opacity: 0 }, { transform: 'none', opacity: 1 }], { mola: 'viva', passo: 28, atraso: 260 });
      } else if (MV) {
        MV.animar(fila, [{ transform: 'translateX(-22px) scale(.9)', opacity: 0 }, { transform: 'none', opacity: 1 }], { mola: 'quica' });
      }
    } else if (semAnim || !MV) {
      fila.hidden = true;
    } else if (MV.gota) {
      const p = MV.gota(w, [fila], { ...corGota(), passo: 0, juntar: true });
      filaSaindo = { cancel() {} };
      p.then(() => { filaSaindo = null; if (!filaAberta) { fila.hidden = true; fila.style.opacity = ''; } });
    } else {
      filaSaindo = MV.animar(fila, [{ transform: 'none', opacity: 1 }, { transform: 'translateX(-14px) scale(.94)', opacity: 0 }], { ms: 180, curva: 'cubic-bezier(.3, .3, .6, 1)', preencher: 'forwards' });
      filaSaindo.onfinish = () => { filaSaindo.cancel(); filaSaindo = null; if (!filaAberta) fila.hidden = true; };
    }
  }
  // clicar fora fecha
  document.addEventListener('pointerdown', (e) => { if (filaAberta && !e.target.closest('.wg-fila, [data-c="fila"]')) abrirFila(false); }, true);
  function pintarFila() {
    const rows = $('.wf-rows', fila);
    $('.wf-lista', fila).textContent = [m.lista, m.posicao].filter(Boolean).join(' · ');
    const itens = (m.fila || []).slice(0, 6);
    const chave = JSON.stringify(itens);
    if (rows.dataset.chave !== chave) {
      rows.dataset.chave = chave;
      rows.innerHTML = itens.length ? itens.map((x) => `<li><button type="button" data-i="${x.i}" title="Tocar agora">
          <span class="wf-th" style="background-image:${esc(cssUrl(x.capa))}"></span>
          <span class="wf-tx"><b>${esc(x.titulo)}</b><i>${x.radio ? 'rádio · ' : ''}${esc(x.artista)}</i></span><span class="wf-d">${esc(x.duracao)}</span></button></li>`).join('')
        : `<li class="wf-vazio">${m.embed ? 'Playlist tocando direto no player.' : m.radio ? 'Quando esta acabar, o modo rádio continua com músicas parecidas.' : 'Fim da fila. O modo rádio continua com músicas parecidas.'}</li>`;
    }
    const r = $('.wf-radio', fila);
    r.setAttribute('aria-pressed', String(!!m.radio));
    r.hidden = !!m.embed;
    const resto = Math.max(0, (m.total || 0) - (m.qi || 0) - 1 - itens.length);
    $('.wf-dica', fila).textContent = resto > 0 ? `+${resto} na fila` : '';
    posicionarFila();
  }

  // ---------------------------------------------------------------- pintar
  function trocarCapa(capa, anim) {
    const imgs = w.querySelectorAll('.wm-img'), tintas = w.querySelectorAll('.wm-tinta i');
    const atual = w.querySelector('.wm-img.on'), nova = atual === imgs[0] ? imgs[1] : imgs[0];
    const tAtual = w.querySelector('.wm-tinta i.on'), tNova = tAtual === tintas[0] ? tintas[1] : tintas[0];
    nova.style.setProperty('--img', cssUrl(capa)); nova.classList.toggle('vazia', !capa);
    tNova.style.setProperty('--img', cssUrl(capa));
    $('.wm-capa', w).classList.toggle('sem-img', !capa);
    nova.classList.add('on'); tNova.classList.add('on');
    if (atual) atual.classList.remove('on');
    if (tAtual) tAtual.classList.remove('on');
    if (anim && MV && atual) {
      MV.animar(nova, [{ transform: 'translateX(60%) scale(.9)', opacity: 0 }, { transform: 'none', opacity: 1 }], { mola: 'viva' });
      MV.animar(atual, [{ transform: 'none', opacity: 1 }, { transform: 'translateX(-55%) scale(.9)', opacity: 0 }], { ms: 260, curva: 'ease-in' });
      MV.animar(tNova, [{ opacity: 0 }, { opacity: getComputedStyle(tNova).opacity }], { ms: 600, curva: 'ease-out' });
      MV.animar(tAtual, [{ opacity: getComputedStyle(tNova).opacity }, { opacity: 0 }], { ms: 600, curva: 'ease-out' });
    }
  }
  function medirTitulo() {
    const t = $('.wm-tit', w), sp = $('span', t);
    t.classList.remove('rola');
    const dx = sp.scrollWidth - t.clientWidth;
    if (dx > 4) {
      t.classList.add('rola');
      t.style.setProperty('--rola-dx', -(dx + 26) + 'px');
      t.style.setProperty('--rola-t', Math.max(7, (dx + 26) / 28 / 0.64).toFixed(1) + 's');
    }
  }
  function pintar(novo) {
    const antes = m;
    m = novo || { ativo: false };
    if (!m.ativo) { sumir(); laco.parar(); return; }
    // a posição: a mais nova que chegou (a não ser que o Senhor esteja arrastando)
    if (!arrastando || arrastando.el !== trilho) base = { pos: m.pos || 0, t: m.t || Date.now(), dur: m.dur || 0, tocando: !!m.tocando };
    w.dataset.fonte = m.fonte;
    w.classList.toggle('tocando', !!m.tocando);
    w.classList.toggle('sem-tempo', !(m.dur > 0));
    w.classList.toggle('sem-vol', !m.tem_volume);
    const play = $('.wm-play', w);
    play.setAttribute('aria-label', m.tocando ? 'Pausar' : 'Tocar');
    $('.wm-capa-ic', w).innerHTML = m.tocando ? IC.pausar : IC.tocar;
    // faixa nova: capa desliza, textos trocam
    const chave = [m.titulo, m.artista, m.capa].join('|');
    const visivel = !w.hidden && !saindo;
    if (chave !== chaveFaixa) {
      const primeira = !chaveFaixa || !visivel;
      chaveFaixa = chave;
      trocarCapa(m.capa, !primeira);
      $('.wm-tit span', w).textContent = m.titulo;
      $('.wm-art', w).textContent = m.artista || (m.fonte === 'spotify' ? 'Spotify' : 'YouTube');
      w.setAttribute('aria-label', `Tocando agora: ${m.titulo}${m.artista ? ', ' + m.artista : ''}`);
      requestAnimationFrame(medirTitulo);
      if (!primeira && MV) MV.animar($('.wm-txt', w), [{ transform: 'translateY(6px)', opacity: 0 }, { transform: 'none', opacity: 1 }], { mola: 'viva', atraso: 60, preencher: 'backwards' });
    }
    $('.wm-fonte-n', w).textContent = m.fonte === 'spotify' ? 'Spotify' : 'YouTube';
    $('.wm-pos', w).textContent = m.posicao ? '· ' + m.posicao : (m.lista ? '· ' + m.lista : '');
    // botões
    const al = $('[data-c="aleatorio"]', w), rp = $('[data-c="repetir"]', w);
    al.setAttribute('aria-pressed', String(!!m.aleatorio)); al.classList.toggle('apagado', !!m.embed);
    const icr = m.repetir === 'one' ? 'repetir1' : 'repetir';
    if (rp.dataset.ic !== icr) { rp.dataset.ic = icr; rp.innerHTML = IC[icr]; }
    rp.setAttribute('aria-pressed', String(m.repetir !== 'off')); rp.classList.toggle('apagado', !!m.embed);
    rp.title = { off: 'Repetir: desligado', all: 'Repetir: a fila inteira', one: 'Repetir: só esta música' }[m.repetir] || 'Repetir';
    $('[data-c="anterior"]', w).classList.toggle('apagado', !m.tem_anterior);
    $('[data-c="proxima"]', w).classList.toggle('apagado', !m.tem_proxima);
    const vb = $('[data-c="video"]', w);
    vb.hidden = !m.tem_video; vb.setAttribute('aria-pressed', String(!!m.video));
    vb.title = m.video ? 'Esconder o vídeo (a música continua)' : 'Ver o vídeo no painel da Athena';
    const fb = $('[data-c="fila"]', w), n = Math.max(0, (m.total || 0) - (m.qi || 0) - 1);
    fb.classList.toggle('apagado', !!m.embed);
    $('.wm-n', fb).textContent = m.embed || !n ? '' : n > 99 ? '99+' : String(n);
    if (n > ((antes.total || 0) - (antes.qi || 0) - 1) && antes.ativo && MV && !m.embed) MV.animar(fb, [{ transform: 'scale(1)' }, { transform: 'scale(1.25)' }, { transform: 'scale(1)' }], { mola: 'quica', composite: 'add' });
    // volume (o Spotify não deixa controlar por aqui)
    if (volLocal == null || Date.now() > volAte) { volLocal = null; pintarVol(m.mudo ? 0 : m.volume); }
    if (filaAberta) pintarFila();
    if (m.embed && filaAberta) abrirFila(false);
    aparecer();
    quadro(); laco.acordar();
  }
  function pintarVol(v) {
    const vt = $('.wm-vtrilho', w), f = Math.max(0, Math.min(100, v)) / 100;
    $('.wm-cheio', vt).style.transform = `scaleX(${f})`;
    $('.wm-bola-w', vt).style.transform = `translateX(${(f * 100).toFixed(2)}%)`;
    vt.setAttribute('aria-valuenow', String(Math.round(v)));
    const ic = v <= 0 ? 'vol0' : v < 40 ? 'vol1' : 'vol2', b = $('[data-c="mudo"]', w);
    if (b.dataset.ic !== ic) { b.dataset.ic = ic; b.innerHTML = IC[ic]; }
    b.setAttribute('aria-label', m.mudo ? 'Tirar do mudo' : 'Mudo');
  }

  // ---------------------------------------------------------------- a barra de progresso (a cada quadro, só transform)
  const trilho = $('.wm-trilho', w), cheio = $('.wm-cheio', trilho), bolaW = $('.wm-bola-w', trilho), dica = $('.wm-dica', trilho);
  let ultimoTexto = '';
  function quadro() {
    const p = arrastando && arrastando.el === trilho ? arrastando.pos : posAgora();
    const f = base.dur > 0 ? p / base.dur : 0;
    cheio.style.transform = `scaleX(${f.toFixed(5)})`;
    bolaW.style.transform = `translateX(${(f * 100).toFixed(3)}%)`;
    const txt = hms(p) + '|' + hms(base.dur - p);
    if (txt !== ultimoTexto) {
      ultimoTexto = txt;
      $('.wm-cur', w).textContent = hms(p);
      $('.wm-rest', w).textContent = base.dur > 0 ? '-' + hms(base.dur - p) : '--:--';
      trilho.setAttribute('aria-valuemax', String(Math.round(base.dur)));
      trilho.setAttribute('aria-valuenow', String(Math.round(p)));
      trilho.setAttribute('aria-valuetext', `${hms(p)} de ${hms(base.dur)}`);
    }
  }
  const laco = MV ? MV.laco(() => { quadro(); return !w.hidden && base.tocando && document.visibilityState === 'visible'; })
    : { acordar() { quadro(); }, parar() {} };
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') laco.acordar(); });

  // arrastar (progresso e volume)
  function arrastavel(el, aoMover, aoSoltar) {
    const frac = (ev) => { const r = el.getBoundingClientRect(); return Math.max(0, Math.min(1, (ev.clientX - r.left) / r.width)); };
    el.addEventListener('pointermove', (ev) => { if (el === trilho && base.dur > 0 && !arrastando) { dica.textContent = hms(frac(ev) * base.dur); dica.style.left = `clamp(0px, calc(${(frac(ev) * 100).toFixed(2)}% - 22px), calc(100% - 44px))`; } });
    el.addEventListener('pointerdown', (ev) => {
      if (ev.button !== 0) return;
      ev.preventDefault();
      el.setPointerCapture(ev.pointerId);
      el.classList.add('ativo');
      arrastando = { el, pos: 0 };
      aoMover(frac(ev), ev);
      const mover = (e2) => aoMover(frac(e2), e2);
      const soltar = (e2) => {
        el.removeEventListener('pointermove', mover); el.removeEventListener('pointerup', soltar); el.removeEventListener('pointercancel', soltar);
        el.classList.remove('ativo');
        aoSoltar(frac(e2));
        arrastando = null;
      };
      el.addEventListener('pointermove', mover); el.addEventListener('pointerup', soltar); el.addEventListener('pointercancel', soltar);
    });
  }
  arrastavel(trilho, (f) => {
    if (!(base.dur > 0)) return;
    arrastando.pos = f * base.dur;
    dica.textContent = hms(arrastando.pos);
    dica.style.left = `clamp(0px, calc(${(f * 100).toFixed(2)}% - 22px), calc(100% - 44px))`;
    quadro();
  }, (f) => {
    if (!(base.dur > 0)) return;
    const alvo = f * base.dur;
    base = { ...base, pos: alvo, t: Date.now(), tocando: true };
    w.classList.add('tocando');
    cmd('buscar', +alvo.toFixed(2));
    quadro(); laco.acordar();
  });
  let volEnvio = 0;
  arrastavel($('.wm-vtrilho', w), (f) => {
    volLocal = Math.round(f * 100); volAte = Date.now() + 1500;
    pintarVol(volLocal);
    const agora = Date.now();
    if (agora - volEnvio > 90) { volEnvio = agora; cmd('volume', volLocal); }
  }, () => { volAte = Date.now() + 1200; cmd('volume', volLocal); });
  // teclado nos controles deslizantes
  trilho.addEventListener('keydown', (e) => {
    if (!(base.dur > 0)) return;
    const d = e.key === 'ArrowRight' ? 5 : e.key === 'ArrowLeft' ? -5 : 0;
    if (!d) return;
    e.preventDefault();
    const alvo = Math.max(0, Math.min(base.dur - 0.5, posAgora() + d));
    base = { ...base, pos: alvo, t: Date.now() }; quadro(); cmd('buscar', +alvo.toFixed(2));
  });
  $('.wm-vtrilho', w).addEventListener('keydown', (e) => {
    const d = e.key === 'ArrowRight' || e.key === 'ArrowUp' ? 5 : e.key === 'ArrowLeft' || e.key === 'ArrowDown' ? -5 : 0;
    if (!d) return;
    e.preventDefault();
    volLocal = Math.max(0, Math.min(100, (volLocal != null ? volLocal : (m.volume || 0)) + d)); volAte = Date.now() + 1500;
    pintarVol(volLocal); cmd('volume', volLocal);
  });

  // ---------------------------------------------------------------- botões
  document.addEventListener('click', (e) => {
    const b = e.target.closest('.wg-mus [data-c], .wg-fila [data-c], .wm-capa, .wf-rows button[data-i]');
    if (!b) return;
    e.stopPropagation();
    if (b.matches('.wf-rows button')) {
      cmd('fila_tocar', +b.dataset.i);
      if (MV) MV.animar(b, [{ opacity: 1 }, { opacity: .35 }, { opacity: 1 }], { ms: 420 });
      return;
    }
    const c = b.classList.contains('wm-capa') ? 'alternar' : b.dataset.c;
    if (c === 'fila') { abrirFila(!filaAberta); return; }
    if (c === 'alternar') {   // resposta na hora (a Athena confirma logo depois)
      const agora = posAgora();
      base = { ...base, pos: agora, t: Date.now(), tocando: !base.tocando };
      w.classList.toggle('tocando', base.tocando);
      $('.wm-capa-ic', w).innerHTML = base.tocando ? IC.pausar : IC.tocar;
      laco.acordar();
    }
    if (c === 'mudo') { cmd('mudo', !m.mudo); return; }
    cmd(c);
  });
  if (MV) {
    MV.apertavel(w, '.wm-b, .wm-x', { fator: 0.86 });
    MV.apertavel(w, '.wm-play', { fator: 0.88 });
    MV.apertavel(w, '.wm-capa', { fator: 0.93 });
    MV.apertavel(fila, '.wf-radio, .wf-rows button', { fator: 0.96 });
  }
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && filaAberta) abrirFila(false);
  });

  // ---------------------------------------------------------------- de onde vem o estado
  addEventListener('athena-musica', (e) => pintar(e.detail));
  fetch('/api/os/shell/musica', { cache: 'no-store' }).then((r) => r.json()).then((d) => { if (d && d.ativo) pintar(d); }).catch(() => {});
  addEventListener('resize', () => { if (!w.hidden) { medirTitulo(); posicionarFila(); } });
  window.MesaMusica = { pintar, get estado() { return m; } };
})();
