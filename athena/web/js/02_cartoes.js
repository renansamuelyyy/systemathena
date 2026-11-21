// Athena · cartões flutuantes: entrada/saída, linhas até o globo, arrastar, imagens

/* ---------- imagens de pesquisa web (reservado p/ futuro) ---------- */
/* ---------- pop-ups de imagem ao redor da esfera (estilo HUD) ---------- */
const popupLayer = document.getElementById('popup-layer');
const SVGNS = 'http://www.w3.org/2000/svg';
const linkSvg = document.createElementNS(SVGNS, 'svg');
linkSvg.id = 'popup-links';
popupLayer.appendChild(linkSvg);
let popupTimers = [];

function cards() { return [...popupLayer.querySelectorAll('.img-pop')]; }
function clearPopups(keepLive) {
  popupTimers.forEach(clearTimeout); popupTimers = [];
  // keepLive: o rastreamento da ISS continua aberto enquanto o Senhor conversa
  cards().filter(c => !c.classList.contains('corpo-card') && !(keepLive && (c.classList.contains('iss') || c.classList.contains('sats') || c.classList.contains('quakes') || c.classList.contains('ed-pop') || c.classList.contains('tor-pop') || c.classList.contains('tor-leitor')))).forEach((c, i) => removePopup(c, i * 45));
}
// Saída do visual novo: o cartão é "recolhido" pela esfera, como uma janela minimizando no Mac.
// Só mexe em transform e opacity pela Web Animations API, então quem desenha é a placa de vídeo
// (compositor), sem depender do JavaScript: acompanha a taxa do monitor (144 Hz, 165 Hz, 240 Hz…)
// mesmo se a página estiver ocupada. Vários cartões fechando juntos saem em cascata.
function exitNovo(card, delay) {
  const lay = popupLayer.getBoundingClientRect(), orb = document.getElementById('orb-wrap').getBoundingClientRect();
  const ox = orb.left - lay.left + orb.width / 2 + (card._followShift ? athenaSphere.offsetX : 0), oy = orb.top - lay.top + orb.height / 2;
  const cx = card.offsetLeft + card.offsetWidth / 2, cy = card.offsetTop + card.offsetHeight / 2;
  const dx = (ox - cx) * 0.78, dy = (oy - cy) * 0.78;
  const lite = document.body.classList.contains('lite'), dur = lite ? 360 : 560;
  // começa a recolher já inclinando na direção da esfera (dá a sensação de ser "puxado")
  const tilt = Math.max(-5, Math.min(5, dx * 0.012));
  const move = card.animate([
    { transform: 'translate3d(0,0,0) scale(1) rotate(0deg)', offset: 0, easing: 'cubic-bezier(.33,0,.4,1)' },
    { transform: 'translate3d(0,0,0) scale(1.022) rotate(0deg)', offset: 0.13, easing: 'cubic-bezier(.62,0,.18,1)' },
    { transform: `translate3d(${dx}px,${dy}px,0) scale(.06) rotate(${tilt}deg)`, offset: 1 }
  ], { duration: dur, delay, fill: 'forwards' });
  card.animate([
    { opacity: 1, offset: 0 }, { opacity: 1, offset: 0.4, easing: 'cubic-bezier(.45,0,.9,.6)' }, { opacity: 0, offset: 1 }
  ], { duration: dur, delay, fill: 'forwards' });
  // a linha até a esfera e o pontinho apagam suavemente, antes do cartão chegar
  for (const el of [card._line, card._dot]) {
    if (!el) continue;
    const o0 = +getComputedStyle(el).opacity || 1;
    el.animate([{ opacity: o0 }, { opacity: 0 }], { duration: dur * 0.42, delay, easing: 'cubic-bezier(.4,0,.2,1)', fill: 'forwards' })
      .finished.then(() => el.remove(), () => el.remove());
  }
  return { done: move.finished, max: delay + dur * 4 + 800 };   // limite de segurança, caso a animação não rode
}
// Entrada do visual novo: o cartão nasce da esfera e assenta no lugar com uma mola de verdade
// (física de mola amortecida transformada numa curva linear(), que o navegador roda na placa de vídeo).
// Só transform e opacity: acompanha a taxa do monitor (144 Hz ou mais) mesmo com a página ocupada.
// Depois o conteúdo de dentro entra em cascata, uma faixa de cada vez.
const SPRING_IN = (() => {
  const T = 0.72, zeta = 0.74, w = 2 * Math.PI / 0.43, wd = w * Math.sqrt(1 - zeta * zeta), n = 48, pts = [];
  for (let i = 0; i <= n; i++) {
    const t = i / n * T, x = 1 - Math.exp(-zeta * w * t) * (Math.cos(wd * t) + zeta * w / wd * Math.sin(wd * t));
    pts.push(i === n ? 1 : +x.toFixed(4));
  }
  const css = 'linear(' + pts.join(', ') + ')';
  try { return CSS.supports('animation-timing-function', css) ? { css, ms: T * 1000 } : null; } catch (_) { return null; }
})();
function enterNovo(card) {
  if (card._entered || card.dataset.removing || !card.animate) return;
  card._entered = true;
  const lite = document.body.classList.contains('lite');
  let dx = 0, dy = 18;
  try {
    const lay = popupLayer.getBoundingClientRect(), orb = document.getElementById('orb-wrap').getBoundingClientRect();
    const ox = orb.left - lay.left + orb.width / 2, oy = orb.top - lay.top + orb.height / 2;
    const cx = card.offsetLeft + card.offsetWidth / 2, cy = card.offsetTop + card.offsetHeight / 2;
    dx = (ox - cx) * 0.2; dy = (oy - cy) * 0.2;   // sai um pouco de dentro da esfera
  } catch (_) {}
  const sp = !lite && SPRING_IN, dur = sp ? sp.ms : 380, ease = sp ? sp.css : 'cubic-bezier(.2,.9,.25,1.08)';
  card.classList.add('entering');
  const mv = card.animate([
    { transform: `translate3d(${dx}px,${dy}px,0) scale(.84)` },
    { transform: 'translate3d(0,0,0) scale(1)' }
  ], { duration: dur, easing: ease, fill: 'backwards' });
  card.animate([{ opacity: 0 }, { opacity: 1 }], { duration: lite ? 180 : 230, easing: 'cubic-bezier(.2,.6,.3,1)', fill: 'backwards' });
  const done = () => card.classList.remove('entering');
  mv.finished.then(done, done);
  if (!lite) {
    const kids = [...card.children].filter(el => el.animate && el.offsetHeight > 0), step = Math.min(40, 300 / Math.max(1, kids.length));
    kids.forEach((el, i) => {
      el.animate([{ opacity: 0, transform: 'translate3d(0,9px,0)' }, { opacity: 1, transform: 'translate3d(0,0,0)' }],
        { duration: 440, delay: 80 + i * step, easing: 'cubic-bezier(.16,1,.3,1)', fill: 'backwards' });
    });
  }
  // a linha até a esfera aparece logo depois do cartão
  for (const el of [card._line, card._dot]) {
    if (!el || !el.animate) continue;
    const o1 = +getComputedStyle(el).opacity || 1;
    el.animate([{ opacity: 0 }, { opacity: o1 }], { duration: 320, delay: lite ? 60 : 160, easing: 'cubic-bezier(.3,0,.2,1)', fill: 'backwards' });
  }
}
// percebe quando qualquer cartão recebe a classe "show" (todos os tipos passam por aqui)
new MutationObserver((ms) => {
  if (!document.body.classList.contains('pop-novo')) return;
  for (const m of ms) {
    const list = m.type === 'attributes' ? [m.target] : [...m.addedNodes];
    for (const el of list) if (el.nodeType === 1 && el.classList.contains('img-pop') && el.classList.contains('show')) enterNovo(el);
  }
}).observe(popupLayer, { attributes: true, attributeFilter: ['class'], subtree: true, childList: true });
function removePopup(card, delay) {
  if (!card || card.dataset.removing) return;
  card.dataset.removing = '1';
  if (card._onRemove) card._onRemove();
  delay = typeof delay === 'number' ? Math.max(0, delay) : 0;
  let gone = false; const bye = () => { if (!gone) { gone = true; card.remove(); if (card._line) { card._line.remove(); card._dot.remove(); } } };
  if (document.body.classList.contains('pop-novo') && card.animate) {
    card.classList.add('leaving');
    // um quadro para a placa de vídeo preparar a camada; depois a animação inteira roda nela
    requestAnimationFrame(() => {
      card.classList.remove('show'); card.classList.add('hide');
      const r = exitNovo(card, delay);
      r.done.then(bye, bye); setTimeout(bye, r.max);
    });
    return;
  }
  if (card._line) { card._line.remove(); card._dot.remove(); }
  card.classList.remove('show'); card.classList.add('hide');
  // visual clássico: some quando a animação de CSS termina (com um limite de segurança)
  card.addEventListener('animationend', (e) => { if (e.target === card) bye(); });
  setTimeout(bye, 560);
}

// Athena System, coluna do meio estreita: até onde um cartão pode descer sem cobrir os botões do
// microfone (#dock). Se o cartão não fica em cima deles, pode usar a altura toda (H).
function fundoLivre(left, width, H) {
  if (!document.body.classList.contains('os-shell')) return H;
  const d = document.getElementById('dock'); if (!d || !d.offsetWidth) return H;
  const lay = popupLayer.getBoundingClientRect(), r = d.getBoundingClientRect();
  const x0 = lay.left + left, x1 = x0 + width;
  if (x1 <= r.left - 8 || x0 >= r.right + 8) return H;
  return Math.max(260, Math.min(H, r.top - lay.top - 10));
}
// Linha tracejada da esfera até a borda mais próxima do cartão.
function updateLink(card) {
  if (!card._line) return;
  const lay = popupLayer.getBoundingClientRect();
  const orb = document.getElementById('orb-wrap').getBoundingClientRect();
  const ox = orb.left - lay.left + orb.width / 2 + (card._followShift ? athenaSphere.offsetX : 0), oy = orb.top - lay.top + orb.height / 2;
  const cx = card.offsetLeft + card.offsetWidth / 2, cy = card.offsetTop + card.offsetHeight / 2;
  // ponto na borda do cartão em direção à esfera
  const dx = ox - cx, dy = oy - cy;
  const sx = (card.offsetWidth / 2) / Math.abs(dx || 1e-6), sy = (card.offsetHeight / 2) / Math.abs(dy || 1e-6);
  const k = Math.min(sx, sy, 1);
  const ex = cx + dx * k, ey = cy + dy * k;
  // começa na borda da esfera, não no centro
  const len = Math.hypot(ex - ox, ey - oy) || 1, r = orb.width * 0.4;
  const x1 = (ox + (ex - ox) / len * r).toFixed(1), y1 = (oy + (ey - oy) / len * r).toFixed(1), x2 = ex.toFixed(1), y2 = ey.toFixed(1);
  const chave = x1 + ',' + y1 + ',' + x2 + ',' + y2;
  if (card._lkChave === chave) return;   // nada mudou: não mexe no SVG (os cartões ao vivo chamam isto a cada quadro)
  card._lkChave = chave;
  card._line.setAttribute('x1', x1); card._line.setAttribute('y1', y1);
  card._line.setAttribute('x2', x2); card._line.setAttribute('y2', y2);
  card._dot.setAttribute('cx', x2); card._dot.setAttribute('cy', y2);
}
// Quando a área central muda de tamanho (janela, colunas escondidas ou
// redimensionadas), reposiciona os painéis proporcionalmente e tira de cima
// da esfera os que acabarem sobrepondo ela.
// Reposiciona os painéis quando a área central muda de tamanho.
// Painéis que você arrastou mantêm a posição proporcional; os outros
// voltam para a "órbita" ao redor da esfera.
function relayoutPopups() {
  // apresentação do Cérebro Athena: o globo, o cartão e as legendas se reorganizam juntos
  try { if (Holo.active) Holo.layout(); } catch (_) {}
  const list = cards().filter(c => !c.dataset.removing && !c.classList.contains('holo'));
  if (!list.length) return;
  const W = popupLayer.clientWidth, H = popupLayer.clientHeight;
  list.forEach(card => {
    const cw = card.offsetWidth, ch = card.offsetHeight;
    let r;
    if (card._dragged || !card._slot) {
      r = { x: (card._fx ?? 0) * Math.max(0, W - cw), y: (card._fy ?? 0) * Math.max(0, H - ch) };
    } else {
      r = slotRect(card._slot, cw, ch);
    }
    card.style.left = r.x + 'px'; card.style.top = r.y + 'px';
    saveFrac(card);
  });
  list.forEach(updateLink);
}
function saveFrac(card) {
  const W = popupLayer.clientWidth, H = popupLayer.clientHeight;
  card._fx = card.offsetLeft / Math.max(1, W - card.offsetWidth);
  card._fy = card.offsetTop / Math.max(1, H - card.offsetHeight);
}
let relayoutRaf = 0;
new ResizeObserver(() => { cancelAnimationFrame(relayoutRaf); relayoutRaf = requestAnimationFrame(relayoutPopups); }).observe(popupLayer);

// Distribui N painéis em "órbita" ao redor da esfera: cada um num ângulo
// diferente (pulando a faixa de baixo, onde ficam o nome e os botões), a uma
// distância aleatória entre a borda da esfera e a borda da área livre.
// Com espaço sobrando eles se espalham; com pouco espaço encostam um pouco.
function orbitSlots(n) {
  const gap = 1.05;                       // faixa vazia embaixo da esfera (radianos)
  const arc = Math.PI * 2 - gap;
  const step = arc / n;
  const start = Math.PI / 2 + gap / 2 + (Math.random() - 0.5) * step * 0.5;
  const slots = [];
  for (let i = 0; i < n; i++) {
    slots.push({
      angle: start + step * (i + 0.5) + (Math.random() - 0.5) * step * 0.35,
      rf: 0.5 + Math.random() * 0.45,     // 0 = colado na esfera, 1 = na borda
    });
  }
  return slots.sort(() => Math.random() - 0.5);  // ordem de aparição aleatória
}
let popupTopReserve = 0;   // espaço no topo ocupado pela faixa de saudação
function slotRect(slot, cw, ch) {
  const W = popupLayer.clientWidth, H = popupLayer.clientHeight, pad = 12, top = pad + popupTopReserve;
  const lay = popupLayer.getBoundingClientRect();
  const orb = document.getElementById('orb-wrap').getBoundingClientRect();
  const ox = orb.left - lay.left + orb.width / 2, oy = orb.top - lay.top + orb.height / 2;
  const c = Math.cos(slot.angle), s = Math.sin(slot.angle);
  // distância máxima antes do painel sair da área
  const lim = (pos, dir, size, total) =>
    dir > 1e-6 ? (total - pad - size / 2 - pos) / dir : dir < -1e-6 ? (pos - pad - size / 2) / -dir : Infinity;
  const limY = s < -1e-6 ? (oy - top - ch / 2) / -s : lim(oy, s, ch, H);
  const tmax = Math.max(0, Math.min(lim(ox, c, cw, W), limY));
  // distância mínima para não cobrir a esfera
  const tmin = orb.width * 0.42 + Math.abs(c) * cw / 2 + Math.abs(s) * ch / 2;
  const t = tmax > tmin ? tmin + (tmax - tmin) * slot.rf : tmax;
  const x = Math.min(Math.max(pad, ox + c * t - cw / 2), Math.max(pad, W - cw - pad));
  const y = Math.min(Math.max(top, oy + s * t - ch / 2), Math.max(pad, H - ch - pad));
  return { x, y };
}

function makeDraggable(card) {
  let sx, sy, ox, oy, moved = false;
  card.addEventListener('pointerdown', (e) => {
    card._down = false;
    if (e.target.closest('.pop-close, .ed-view, .ed-acts, .tl-corpo, .tl-barra, .tp-acts, .map-view, .map-btn, button, a, input, select, .iss-panel, .q-list, .q-near, .st-list, .ft-list, .ft-panel, .ft-tabs')) return;
    card._down = true;
    sx = e.clientX; sy = e.clientY; ox = card.offsetLeft; oy = card.offsetTop; moved = false;
    card.setPointerCapture(e.pointerId);
    card.classList.add('dragging');
  });
  card.addEventListener('pointermove', (e) => {
    if (!card.classList.contains('dragging')) return;
    const dx = e.clientX - sx, dy = e.clientY - sy;
    if (Math.abs(dx) + Math.abs(dy) > 4) moved = true;
    card.style.left = (ox + dx) + 'px'; card.style.top = (oy + dy) + 'px';
    updateLink(card);
  });
  card.addEventListener('pointerup', () => {
    // só conta como clique no cartão se o clique começou nele (não no ✕ ou nos botões)
    if (!card._down) return;
    card._down = false;
    card.classList.remove('dragging');
    saveFrac(card);
    if (moved) card._dragged = true;
    else if (card._onClick) card._onClick();
    else openLightbox(card._img, card._label);
  });
}

function hostOf(img) {
  let host = img.source || '';
  try { if (img.page) host = new URL(img.page).hostname.replace(/^www\./, ''); } catch (_) {}
  return host || 'web';
}

const GEN_W = 300;   // largura do painel de imagem gerada
function genViewHeight(img) { return Math.round(GEN_W * 0.94 * (img.height || 1) / (img.width || 1)); }

function showImagePopups(images, generated) {
  const bolha = showImagePopups._bubble;   // a resposta do chat (para o botão "ver edição")
  clearPopups();
  const list = [...(generated || []).map(g => ({ ...g, generated: true })), ...(images || []).slice(0, 6)];
  if (!list.length) return;
  const slots = orbitSlots(list.length);
  let gi = 0, ii = 0;
  list.forEach((img, i) => {
    // edição de foto: o cartão "antes e depois" do Estúdio (fila, passos, comparador)
    if (img.generated && img.kind === 'edit' && img.job && typeof Estudio !== 'undefined') {
      popupTimers.push(setTimeout(() => Estudio.cartao(img, { slot: slots[i], bubble: bolha }), 220 * i));
      return;
    }
    const label = img.generated ? (img.kind === 'edit' ? 'EDIT_' : 'GEN_') + String(++gi).padStart(2, '0') : 'IMG_' + String(++ii).padStart(2, '0');
    popupTimers.push(setTimeout(() => {
      const cw = img.generated ? GEN_W + 14 : 214;
      const ch = img.generated ? genViewHeight(img) + 66 : 196;
      const spot = slotRect(slots[i], cw, ch);
      const card = document.createElement('div');
      card.className = 'img-pop' + (img.generated ? ' gen loading' : '');
      if (img.generated) card.style.width = GEN_W + 'px';
      card.style.left = spot.x + 'px'; card.style.top = spot.y + 'px';
      card._img = img; card._label = label; card._slot = slots[i];

      const head = document.createElement('div'); head.className = 'pop-head';
      const id = document.createElement('span'); id.className = 'pop-id'; id.textContent = '▸ ' + label;
      const lock = document.createElement('span'); lock.className = 'pop-lock';
      lock.textContent = img.generated ? '● RENDER' : '● LOCK';
      const close = document.createElement('button'); close.className = 'pop-close'; close.textContent = '×'; close.title = 'Fechar';
      close.onclick = (e) => { e.stopPropagation(); removePopup(card); };
      const right = document.createElement('span'); right.style.cssText = 'display:flex;gap:8px;align-items:center';
      right.append(lock, close);
      head.append(id, right);

      const view = document.createElement('div'); view.className = 'pop-view';
      if (img.generated) view.style.height = genViewHeight(img) + 'px';
      const el = document.createElement('img');
      el.alt = img.title || img.prompt || '';
      el.referrerPolicy = 'no-referrer';
      const cross = document.createElement('div'); cross.className = 'pop-cross';
      view.append(el, cross);

      const foot = document.createElement('div'); foot.className = 'pop-foot';
      const src = document.createElement('span'); src.className = 'pop-src';
      const dim = document.createElement('span');
      dim.textContent = (img.width && img.height) ? img.width + '×' + img.height : 'N/D';
      foot.append(src, dim);

      if (img.generated) {
        // imagem gerada: fica na tela até você fechar, mostra o progresso
        const status = document.createElement('div'); status.className = 'gen-status';
        const busy = img.kind === 'edit' ? 'EDITANDO' : 'RENDERIZANDO';
        status.innerHTML = '<span class="gen-spin"></span><span class="gen-text">' + busy + '</span>';
        view.appendChild(status);
        src.textContent = img.kind === 'edit' ? 'HUGGING FACE // QWEN EDIT' : 'HUGGING FACE';
        const t0 = performance.now();
        const timer = setInterval(() => {
          const t = status.querySelector('.gen-text'); if (t) t.textContent = busy + ' ' + ((performance.now() - t0) / 1000).toFixed(0) + 's';
        }, 500);
        const fail = (why) => {
          clearInterval(timer);
          card.classList.remove('loading'); card.classList.add('failed');
          lock.textContent = '● FALHA';
          status.innerHTML = '';
          const t = document.createElement('span'); t.className = 'gen-text'; t.textContent = /cota/i.test(why) ? 'COTA DE GPU ESGOTADA' : img.kind === 'edit' ? 'FALHA AO EDITAR' : 'FALHA AO GERAR';
          const retry = document.createElement('button'); retry.className = 'gen-retry'; retry.textContent = '[ TENTAR DE NOVO ]';
          retry.onclick = (e) => {
            e.stopPropagation();
            const u = new URL(img.src, location.href); u.searchParams.set('seed', Math.floor(Math.random() * 2e9));
            img.src = u.pathname + u.search;
            status.innerHTML = '<span class="gen-spin"></span><span class="gen-text">' + busy + '</span>';
            card.classList.add('loading'); card.classList.remove('failed'); lock.textContent = '● RENDER';
            load();
          };
          status.append(t, retry);
          logLine('err', label + ': ' + why);
          if (/sem conex|fora do ar|dormindo/i.test(why) && img.kind === 'edit') logLine('info', 'o Space pode estar acordando; tente de novo em 1 minuto');
        };
        // o servidor tenta os Spaces da Hugging Face e, se precisar, o Pollinations
        const load = async () => {
          const started = performance.now();
          try {
            const r = await fetch(img.src);
            if (!r.ok) {
              let msg = 'HTTP ' + r.status;
              try { msg = (await r.json()).error || msg; } catch (_) {}
              throw new Error(msg);
            }
            const from = r.headers.get('X-Athena-Source') || '';
            const notes = decodeURIComponent(r.headers.get('X-Athena-Notes') || '');
            const blob = await r.blob();
            el.onload = () => {
              clearInterval(timer);
              card.classList.remove('loading', 'failed');
              lock.textContent = '● PRONTA';
              if (from) src.textContent = from;
              if (notes) notes.split(' | ').forEach(n => logLine('warn', 'imagem: ' + n));
              logLine('ok', label + (img.kind === 'edit' ? ' editada em ' : ' gerada em ') + ((performance.now() - started) / 1000).toFixed(1) + 's' + (from ? ' · ' + from.toLowerCase() : ''));
            };
            el.onerror = () => fail('a imagem veio corrompida');
            img.blob = URL.createObjectURL(blob); img.mime = blob.type;
            el.src = img.blob;
          } catch (e) {
            fail(String(e.message || e).slice(0, 300));
          }
        };
        load();
      } else {
        src.textContent = 'SRC: ' + hostOf(img);
        el.onerror = () => removePopup(card);  // alguns sites bloqueiam imagens externas
        el.src = img.thumb || img.src;
      }

      card.append(head, view, foot);
      makeDraggable(card);
      popupLayer.appendChild(card);

      const line = document.createElementNS(SVGNS, 'line');
      const dot = document.createElementNS(SVGNS, 'circle'); dot.setAttribute('r', 2.5);
      linkSvg.append(line, dot);
      card._line = line; card._dot = dot;
      saveFrac(card);
      updateLink(card);

      requestAnimationFrame(() => card.classList.add('show'));
      if (!img.generated) popupTimers.push(setTimeout(() => removePopup(card), 120000));
    }, 220 * i));
  });
}

function openLightbox(img, label) {
  if (!img) return;
  const lbImg = document.getElementById('lb-img');
  lbImg.onerror = () => { if (img.thumb && lbImg.src !== img.thumb) lbImg.src = img.thumb; };
  lbImg.referrerPolicy = 'no-referrer';
  lbImg.src = img.blob || img.src;
  document.getElementById('lb-id').textContent = (label || 'IMG') + ' // VISUALIZAÇÃO';
  document.getElementById('lb-dim').textContent = (img.width && img.height) ? img.width + '×' + img.height + ' PX' : '';
  document.getElementById('lb-title').textContent = img.generated ? img.prompt : (img.title || hostOf(img));
  const link = document.getElementById('lb-link');
  link.href = img.generated ? (img.blob || img.src) : (img.page || img.src);
  if (img.generated) link.download = 'athena-' + (img.seed || Date.now()) + '.' + ((img.mime || 'image/webp').split('/')[1] || 'png'); else link.removeAttribute('download');
  link.textContent = img.generated ? '[ ABRIR / SALVAR ]' : '[ ABRIR FONTE ]';
  const lb = document.getElementById('lightbox');
  const card = lb.querySelector('.lb-card');
  card.style.animation = 'none'; void card.offsetWidth; card.style.animation = '';
  lb.classList.add('open');
}
function closeLightbox() { document.getElementById('lightbox').classList.remove('open'); }
document.addEventListener('keydown', (e) => { if (e.key === 'Escape') closeLightbox(); });
