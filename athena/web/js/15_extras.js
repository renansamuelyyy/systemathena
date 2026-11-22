// Athena · festa, descanso de tela, modo leve, fluidez e estilo dos cartões

/* ---------- protocolo festa ---------- */
let partyOn = false, partyTimer = 0, partyMusic = false, partyQuery = 'mix festa eletrônica';
try { partyQuery = localStorage.getItem('athena_party_query') || partyQuery; } catch (_) {}
function setPartyQuery(v) {
  partyQuery = (v || '').trim() || 'mix festa eletrônica';
  try { localStorage.setItem('athena_party_query', partyQuery); } catch (_) {}
}
function hslHex(h, s2, l) {
  s2 /= 100; l /= 100;
  const f = (n) => { const k = (n + h / 30) % 12, a = s2 * Math.min(l, 1 - l); return Math.round(255 * (l - a * Math.max(-1, Math.min(k - 3, 9 - k, 1)))).toString(16).padStart(2, '0'); };
  return '#' + f(0) + f(8) + f(4);
}
function paintAccent(hex) {   // muda a cor do HUD sem salvar como tema
  const st = document.documentElement.style;
  if (typeof trocaCorSemTransicao === 'function') trocaCorSemTransicao();
  st.setProperty('--accent', hex); st.setProperty('--accent-glow', hexToRgba(hex, 0.25)); st.setProperty('--accent-dim', hexToRgba(hex, 0.35));
}
function setParty(on) {
  if (on === partyOn) return;
  partyOn = on;
  document.body.classList.toggle('party', on);
  athenaSphere.party(on);
  clearInterval(partyTimer);
  if (on) {
    let hue = 0;
    // o HUD inteiro vai trocando de cor (menos vezes por segundo no modo leve)
    partyTimer = setInterval(() => {
      hue = (hue + (liteOn ? 24 : 8)) % 360;
      // no Athena System a festa pula o amarelo e o roxo (roxo lá é só do Tor)
      if (document.body.dataset.sistema === '1') { if (hue >= 32 && hue < 78) hue = 78; else if (hue >= 262 && hue < 312) hue = 312; }
      paintAccent(hslHex(hue, 100, 58));
    }, liteOn ? 300 : 110);
    if (!musicActive()) { partyMusic = true; musicPlay('youtube', partyQuery); }
    logLine('ok', 'PROTOCOLO FESTA ativado' + (partyMusic ? ' · tocando "' + partyQuery + '"' : ''));
  } else {
    setAccent(MODES[currentMode] ? MODES[currentMode].color : (localStorage.getItem('athena_accent') || '#4fd8ff'));
    if (partyMusic && musicActive()) musicStop(true);
    partyMusic = false;
    logLine('info', 'protocolo festa encerrado');
  }
}

/* ---------- descanso de tela ---------- */
let saverMin = 5, saverOn = false, lastActive = Date.now(), saverEnteredAt = 0, saverClock = 0;
try { const v = localStorage.getItem('athena_saver_min'); if (v !== null) saverMin = +v; } catch (_) {}
function setSaverMin(v) {
  saverMin = v;
  try { localStorage.setItem('athena_saver_min', String(v)); } catch (_) {}
  logLine('info', v ? 'descanso de tela depois de ' + v + ' min parado' : 'descanso de tela desligado');
}
// marcações de graus do anel externo (feitas uma vez)
(function buildTicks() {
  const svg = document.getElementById('sv-ticks'); let h = '';
  for (let a = 0; a < 360; a += 5) {
    const r1 = 222, r2 = a % 30 === 0 ? 234 : 227, rad = (a - 90) * Math.PI / 180;
    h += `<line x1="${(Math.cos(rad) * r1).toFixed(1)}" y1="${(Math.sin(rad) * r1).toFixed(1)}" x2="${(Math.cos(rad) * r2).toFixed(1)}" y2="${(Math.sin(rad) * r2).toFixed(1)}" stroke-width="${a % 30 === 0 ? 1.4 : .7}" opacity="${a % 30 === 0 ? .8 : .35}"/>`;
    if (a % 90 === 0 && a !== 180) h += `<text x="${(Math.cos(rad) * 247).toFixed(1)}" y="${(Math.sin(rad) * 247 + 3).toFixed(1)}" text-anchor="middle">${String(a).padStart(3, '0')}°</text>`;
  }
  svg.innerHTML = h;
})();
let svLastMin = '';
function paintSaver() {
  const d = new Date();
  const hm = d.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
  const clock = document.getElementById('sv-clock');
  clock.innerHTML = hm + '<small>' + String(d.getSeconds()).padStart(2, '0') + '</small>';
  if (svLastMin && svLastMin !== hm && !liteOn) { clock.classList.remove('glitch'); void clock.offsetWidth; clock.classList.add('glitch'); }
  svLastMin = hm;
  document.getElementById('sv-greet').textContent = (greetingPrefix() + ', Senhor').toUpperCase();
  document.getElementById('sv-date').textContent = d.toLocaleDateString('pt-BR', { weekday: 'long', day: 'numeric', month: 'long' });
  const w = document.getElementById('w-temp').textContent;
  document.getElementById('sv-info').textContent = w && w !== '—' ? (w + ' · ' + document.getElementById('w-desc').textContent).toUpperCase() : '';
  document.getElementById('sv-sys').textContent = 'CPU ' + (document.getElementById('cpu-val').textContent || '—') + ' · RAM ' + (document.getElementById('ram-val').textContent || '—') + (typeof Sistema !== 'undefined' ? Sistema.resumoSaver() : '');

  // música: equalizador + progresso
  const mus = document.getElementById('sv-music');
  const title = typeof M !== 'undefined' && musicActive() ? (M.items[M.idx] || {}).title || '' : '';
  if (title) {
    if (!mus.querySelector('.eqb')) mus.innerHTML = '<span class="eqb"><i></i><i></i><i></i><i></i></span><span class="mt"></span><span class="mbar"><i></i></span>';
    mus.classList.toggle('paused', !M.playing);
    mus.querySelector('.mt').textContent = (M.playing ? '' : 'PAUSADO · ') + shorten(title, 42).toUpperCase();
    mus.querySelector('.mbar i').style.width = (M.dur > 0 ? Math.min(100, M.pos / M.dur * 100) : 0) + '%';
  } else mus.innerHTML = '';

  // tarefas pendentes (do painel)
  const pend = [...document.querySelectorAll('#task-list .task:not(.done) .tk-text')].map(e => e.textContent);
  document.getElementById('sv-tcount').textContent = pend.length ? String(pend.length).padStart(2, '0') : '';
  const tl = document.getElementById('sv-tasks'); tl.innerHTML = '';
  if (!pend.length) tl.innerHTML = '<div class="sv-empty">Nada pendente. Aproveite, Senhor.</div>';
  pend.slice(0, 6).forEach(t => { const e = document.createElement('div'); e.className = 'sv-task'; e.textContent = shorten(t, 30); tl.appendChild(e); });
  if (pend.length > 6) { const e = document.createElement('div'); e.className = 'sv-empty'; e.textContent = '+ ' + (pend.length - 6) + ' mais'; tl.appendChild(e); }
}
function paintSaverOnce() {
  // previsão da semana
  const fc = window.__forecast || [], box = document.getElementById('sv-fc'); box.innerHTML = '';
  document.getElementById('sv-city').textContent = (document.getElementById('w-loc').textContent.split(',')[0] || '').toUpperCase();
  if (!fc.length) box.innerHTML = '<div class="sv-empty">sem previsão</div>';
  const lo = Math.min(...fc.map(x => x.min)), hi = Math.max(...fc.map(x => x.max)), span = Math.max(1, hi - lo);
  fc.slice(0, 7).forEach((x, i) => {
    const day = i === 0 ? 'HOJE' : new Date(x.date + 'T12:00').toLocaleDateString('pt-BR', { weekday: 'short' }).replace('.', '').toUpperCase();
    const row = document.createElement('div'); row.className = 'sv-fc';
    row.innerHTML = '<span class="d"></span><span></span><span class="bar"><i></i></span><span class="t"><b></b> <span></span></span>';
    row.children[0].textContent = day; row.children[1].textContent = x.icon;
    const bar = row.querySelector('.bar i'); bar.style.left = ((x.min - lo) / span * 100) + '%'; bar.style.right = ((hi - x.max) / span * 100) + '%';
    row.querySelector('.t b').textContent = x.max + '°'; row.querySelector('.t span').textContent = x.min + '°';
    box.appendChild(row);
  });
  // faixa de notícias (usa as que já foram carregadas; senão busca)
  const fill = () => {
    const tk = document.getElementById('sv-ticker');
    if (!newsData) { tk.innerHTML = ''; return; }
    const items = [];
    newsData.categories.forEach(c => c.items.slice(0, 2).forEach(it => items.push([c.name.toUpperCase(), it.title])));
    if (!items.length) { tk.innerHTML = ''; return; }
    const html = items.map(([c, t]) => '<span class="tk-item"><b>● ' + c + '</b></span>').join('');
    tk.innerHTML = '<div class="tk-track">' + html + html + '</div>';
    const spans = tk.querySelectorAll('.tk-item');
    spans.forEach((el, i) => el.append(document.createTextNode(items[i % items.length][1])));
    tk.style.setProperty('--tk-dur', Math.max(40, items.length * 9) + 's');
  };
  if (newsData) fill(); else fetch('/api/news').then(r => r.json()).then(d => { newsData = d; fill(); }).catch(() => {});
}
// desloca tudo alguns pixels de vez em quando, para não marcar a tela
let svDrift = 0;
function driftSaver() {
  const x = Math.round((Math.random() - .5) * 16), y = Math.round((Math.random() - .5) * 12);
  document.getElementById('sv-drift').style.transform = `translate(${x}px, ${y}px)`;
}
function enterSaver() {
  if (saverOn) return;
  // painéis grandes abertos fecham antes (eles fazem a esfera "dormir" e pausam as animações por trás)
  if (document.getElementById('gallery').classList.contains('open')) closeGallery();
  if (document.getElementById('memoria').classList.contains('open') && typeof Memoria !== 'undefined') Memoria.close();
  saverOn = true; saverEnteredAt = Date.now();
  closeBriefing(); closeStrip(false);
  document.body.classList.add('saver');
  athenaSphere.saver(true);
  paintSaverOnce(); paintSaver(); saverClock = setInterval(paintSaver, 1000);
  clearInterval(svDrift); svDrift = setInterval(driftSaver, 30000);
  requestAnimationFrame(() => document.getElementById('saver').classList.add('on'));
  logLine('info', 'descanso de tela');
}
function exitSaver() {
  if (!saverOn || Date.now() - saverEnteredAt < 900) return;   // ignora o tremidinho do mouse logo ao entrar
  saverOn = false; clearInterval(saverClock); clearInterval(svDrift);
  athenaSphere.saver(false);
  const el = document.getElementById('saver'); el.classList.remove('on');
  setTimeout(() => { if (!saverOn) document.body.classList.remove('saver'); }, 800);
  lastActive = Date.now();
}
['mousemove', 'pointerdown', 'keydown', 'wheel', 'touchstart'].forEach(ev =>
  window.addEventListener(ev, () => { lastActive = Date.now(); if (saverOn) exitSaver(); }, { passive: true, capture: true }));
setInterval(() => {
  if (!saverMin || saverOn || document.hidden) return;
  if (typeof V !== 'undefined' && V.state !== 'off') return;          // ouvindo ou transcrevendo
  if (athenaSphere.state === 'thinking') return;                      // respondendo
  if (Date.now() - lastActive > saverMin * 60000) enterSaver();
}, 5000);
setTimeout(() => {
  document.getElementById('party-query').value = partyQuery;
  document.getElementById('saver-min').value = String(saverMin);
}, 0);

function handleMusic(bubble, m) {
  if (!m) return;
  if (m.action === 'ask') addMusicChoice(bubble, m.query, m);
  else musicDo(m, m.source);
}
function musicDo(m, source) {
  source = source || 'youtube';
  if (m.action === 'play') musicPlay(source, m.query);
  else if (m.action === 'playlist') musicPlaylist(source, { query: m.query, id: m.id, kind: m.kind });
  else if (m.action === 'queue') musicQueueAdd(m.source === 'same' ? 'same' : source, m.query);
  else if (m.action === 'pause') musicPause();
  else if (m.action === 'resume') musicResume();
  else if (m.action === 'stop') musicStop();
  else if (m.action === 'next') musicSkip(1);
  else if (m.action === 'prev') musicSkip(-1);
  else if (m.action === 'shuffle') { if (!musicActive()) logLine('info', 'nenhuma música tocando'); musicShuffle(); }
}

/* ---------- modo leve ---------- */
let liteOn = false;
// Taxa de quadros das animações feitas em JavaScript (esfera e as que vierem):
// 60 fps normalmente, 30 fps no modo leve. Monitores de 120/144 Hz também ficam
// limitados a 60, para não gastar processamento à toa.
// Fluidez: a Athena mede o monitor e as animações acompanham a taxa dele (60, 75, 120, 144 Hz…), sempre num
// divisor exato dessa taxa (um quadro a cada 1, 2 ou 3 do monitor: ritmo igual, sem "soluço"). Se o PC não der
// conta, ela desce um degrau sozinha e volta quando folgar. No modo leve o teto é 30.
const Fluid = (() => {
  const TAXAS = [30, 48, 50, 60, 72, 75, 90, 100, 120, 144, 165, 180, 240];
  let hz = 60, over = 0, pref = 'auto', medido = false, curTs = -1, soma = 0, custo = 0, quente = 0, frio = 0, avisou = '', qual = 0;
  // PC ocupado: primeiro a esfera tira os enfeites (rastro de movimento, halo, brilho mais espaçado) e continua lisa;
  // a taxa só baixa até 60 quadros (num monitor de 144 Hz: 144 → 72 → 60). Abaixo de 60, nunca (só no Modo leve).
  const maxDiv = () => liteOn ? Math.floor(hz / 24) : Math.max(1, Math.floor(hz / 60));
  try { pref = localStorage.getItem('athena_fps') === '60' ? '60' : 'auto'; } catch (_) {}
  const teto = () => liteOn ? 30 : pref === '60' ? 60 : 144;
  const base = () => Math.max(1, Math.round(hz / Math.min(hz, teto())));
  const div = () => Math.max(1, Math.min(Math.max(base(), maxDiv()), base() + over));
  const fps = () => hz / div();
  function avisa() {
    const txt = `monitor de ${hz} Hz → animações a ${Math.round(fps())} quadros por segundo` + (over || qual ? ' (PC ocupado: menos enfeites, mesma fluidez)' : '');
    if (txt !== avisou && window.__athenaBooted) { avisou = txt; logLine('info', 'fluidez: ' + txt); pinta(); }
  }
  function mede() {                                          // 50 quadros seguidos: a mediana dá a taxa do monitor
    if (document.hidden) return;
    const ts = []; const f = (t) => {
      ts.push(t);
      if (ts.length < 50) return requestAnimationFrame(f);
      if (document.hidden) return;
      const d = []; for (let i = 1; i < ts.length; i++) d.push(ts[i] - ts[i - 1]); d.sort((a, b) => a - b);
      const raw = 1000 / d[d.length >> 2];                    // 1º quartil: ignora os quadros que atrasaram
      const novo = TAXAS.reduce((a, b) => Math.abs(b - raw) < Math.abs(a - raw) ? b : a);
      if (novo !== hz || !medido) { hz = novo; over = 0; qual = 0; }
      medido = true; avisa();
    };
    requestAnimationFrame(f);
  }
  function pinta() {
    const el = document.getElementById('anim-fps'); if (el) el.value = pref;
    const sub = document.getElementById('anim-fps-sub'); if (sub) sub.textContent = medido ? `Agora: ${Math.round(fps())} quadros por segundo (monitor de ${hz} Hz)` : 'Medindo o monitor…';
  }
  setTimeout(mede, 1200);
  document.addEventListener('visibilitychange', () => { if (!document.hidden) setTimeout(mede, 600); });
  let rz = 0; window.addEventListener('resize', () => { clearTimeout(rz); rz = setTimeout(mede, 1500); });   // mudou de monitor?
  return {
    get fps() { return fps(); }, get hz() { return hz; }, get pref() { return pref; }, get reduzido() { return over; }, get qualidade() { return qual; },
    set(v) { pref = v === '60' ? '60' : 'auto'; over = 0; qual = 0; try { localStorage.setItem('athena_fps', pref); } catch (_) {} avisa(); pinta(); },
    refresh() { avisa(); pinta(); },
    // cada animação informa quanto custou o seu quadro; a soma decide se dá para manter a taxa
    note(ms, ts) {
      if (ts !== curTs) {
        if (curTs >= 0) {
          custo = custo * 0.92 + soma * 0.08;
          const orc = 1000 / fps();
          if (custo > orc * 0.6) {
            frio = 0;
            if (++quente > fps() * 1.5) {
              quente = 0;
              if (qual < 2) { qual++; custo *= 0.7; avisa(); }                    // 1º: menos enfeites
              else if (base() + over < maxDiv()) { over++; custo *= 0.5; avisa(); }   // depois: taxa menor, nunca abaixo de 60
            }
          } else {
            quente = Math.max(0, quente - 1);
            if ((over || qual) && custo < orc * 0.3) {
              if (++frio > fps() * 6) { frio = 0; if (over) over--; else qual--; avisa(); }   // folga: volta a taxa, depois os enfeites
            } else frio = 0;
          }
        }
        curTs = ts; soma = 0;
      }
      soma += ms;
    },
  };
})();
function targetFps() { return Fluid.fps; }
function targetFrameMs() { return 1000 / targetFps(); }
function setLite(on) {
  liteOn = !!on;
  document.body.classList.toggle('lite', liteOn);
  document.getElementById('sw-lite').classList.toggle('on', liteOn);
  athenaSphere.setDensity(liteOn ? 380 : 760);
  try { localStorage.setItem('athena_lite', liteOn ? '1' : '0'); } catch (_) {}
  if (window.__athenaBooted) { logLine('info', 'modo leve ' + (liteOn ? 'ATIVADO (animações a 30 quadros por segundo)' : 'desativado')); Fluid.refresh(); }
}
try { setLite(localStorage.getItem('athena_lite') === '1'); } catch (_) { setLite(false); }
// estilo dos cartões que abrem sobre o globo: 'novo' (padrão) ou 'classico'
function setPopStyle(v) {
  v = v === 'classico' ? 'classico' : 'novo';
  document.body.classList.toggle('pop-novo', v === 'novo');
  try { localStorage.setItem('athena_pop', v); } catch (_) {}
  const sel = document.getElementById('pop-style'); if (sel) sel.value = v;
}
try { setPopStyle(localStorage.getItem('athena_pop') || 'novo'); } catch (_) { setPopStyle('novo'); }
// centro da tela: 'completo' (nome, status e botões) ou 'esfera' (só a esfera, no meio da coluna)
let orbMin = false;
function orbMinDy() {
  // quanto a esfera desce para ficar no meio da coluna (medido sem o deslocamento atual)
  const wrap = document.getElementById('orb-wrap'), col = document.getElementById('center');
  const cur = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--orb-min-dy')) || 0;
  const w = wrap.getBoundingClientRect(), c = col.getBoundingClientRect();
  const base = w.top + w.height / 2 - (orbMin ? cur : 0);
  return Math.round(c.top + c.height / 2 - base);
}
function setOrbVisual(v) {
  v = v === 'esfera' ? 'esfera' : 'completo';
  const on = v === 'esfera', wrap = document.getElementById('orb-wrap');
  // mola de verdade (a mesma da entrada dos cartões) quando o navegador entende linear(); senão, uma curva suave
  const ease = SPRING_IN ? SPRING_IN.css : 'cubic-bezier(.2,.9,.25,1)', ms = SPRING_IN ? Math.round(SPRING_IN.ms * 1.15) : 700;
  wrap.style.transition = window.__athenaBooted ? `transform ${ms}ms ${ease}` : 'none';
  if (on) document.documentElement.style.setProperty('--orb-min-dy', orbMinDy() + 'px');
  orbMin = on; document.body.classList.toggle('orb-min', on);
  wrap.title = on ? 'Clique para falar (Ctrl+Espaço) · clique enquanto ela fala para calar' : '';
  try { localStorage.setItem('athena_orb', v); } catch (_) {}
  const sel = document.getElementById('orb-visual'); if (sel) sel.value = v;
  if (window.__athenaBooted) logLine('info', 'centro da tela: ' + (on ? 'só a esfera' : 'completo'));
}
window.addEventListener('resize', () => { if (orbMin) document.documentElement.style.setProperty('--orb-min-dy', orbMinDy() + 'px'); });
window.addEventListener('load', () => { if (orbMin) document.documentElement.style.setProperty('--orb-min-dy', orbMinDy() + 'px'); });
// só a esfera: ela vira o botão (falar / calar)
document.getElementById('orb-wrap').addEventListener('click', () => {
  if (!orbMin) return;
  if (Voz.falando) { Voz.parar(); logLine('info', 'voz: parei de falar'); return; }
  toggleMic();
});
try { setOrbVisual(localStorage.getItem('athena_orb') || 'completo'); } catch (_) { setOrbVisual('completo'); }

window.__athenaBooted = true;
logLine('ok', agentName + ' online');
logLine('info', 'shell: ' + (allowShell ? 'habilitado (confirmação manual)' : 'desabilitado'));
fetch('/api/stats').then(r => r.json()).then(d => logLine('info', 'sistema: CPU ' + d.cpu_percent + '%, RAM ' + d.ram_percent + '%')).catch(() => logLine('err', 'servidor local não respondeu'));
fetch('/api/providers').then(r => r.json()).then(list => {
  logLine('ok', 'provedores: ' + list.map(p => p.name + (p.vision ? ' 👁' : '')).join(' → '));
}).catch(() => {});
