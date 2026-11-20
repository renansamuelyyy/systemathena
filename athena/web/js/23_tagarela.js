// Athena · "Athena tagarela": ela puxa assunto sozinha, POR VOZ (nada aparece no chat).
// A página conta ao servidor como as coisas estão (o Senhor digitando? falando? voltou agora? a música acabou?)
// e o servidor decide se é hora e o que dizer (ferramentas/../nucleo/iniciativa.py). Ela nunca fala por cima do Senhor.
// Configurações → Jeito da Athena: Quieta · Atenta · Companheira · Tagarela, horário de silêncio e assuntos.
const Tagarela = (() => {
  const $ = (id) => document.getElementById(id);
  const VOLTOU_MIN = 20 * 60 * 1000;
  let cfg = null, ultInput = Date.now(), ultTecla = 0, escondida = 0, voltou = 0, musicaAcabou = null, pedindo = false, falando = false, timer = 0, ultFala = 0;
  const NIVEIS = [
    { id: 'quieta', nome: 'Quieta', d: 'Só responde quando o Senhor fala com ela.' },
    { id: 'atenta', nome: 'Atenta', d: 'Só o que importa: chuva chegando, o PC sofrendo.' },
    { id: 'companheira', nome: 'Companheira', d: 'Também comenta, pergunta e continua assuntos, de vez em quando.' },
    { id: 'tagarela', nome: 'Tagarela', d: 'Conversa bastante: opina, brinca, pergunta do dia, comenta a música.' },
  ];

  // ------------------------------------------------------------ o que o Senhor está fazendo
  const mexeu = () => {
    const agora = Date.now();
    if (agora - ultInput >= VOLTOU_MIN) { voltou = agora - ultInput; setTimeout(vez, 2500); }
    ultInput = agora;
  };
  ['pointermove', 'pointerdown', 'keydown', 'wheel', 'touchstart'].forEach(ev => window.addEventListener(ev, mexeu, { passive: true, capture: true }));
  document.addEventListener('keydown', (e) => { if (e.target && e.target.id === 'input') ultTecla = Date.now(); }, true);
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) escondida = Date.now();
    else if (escondida && Date.now() - escondida >= VOLTOU_MIN) { voltou = Date.now() - escondida; escondida = 0; setTimeout(vez, 2500); }
  });
  function digitando() {
    const i = $('input'); if (!i) return false;
    return Date.now() - ultTecla < 7000 || (document.activeElement === i && i.value.trim().length > 0);
  }
  function hoje() { const d = new Date(); return d.getFullYear() + '-' + (d.getMonth() + 1) + '-' + d.getDate(); }
  function primeiraDoDia() { try { return localStorage.getItem('athena_dia_visto') !== hoje(); } catch (_) { return false; } }
  function marcaDia() { try { localStorage.setItem('athena_dia_visto', hoje()); } catch (_) {} }
  function estado() {
    let mt = '';
    try { const n = musicNow(); if (n && M.playing && Date.now() - M.startedAt > 40000) mt = n.titulo + (n.artista ? ' — ' + n.artista : ''); } catch (_) {}
    let ouvindo = false; try { ouvindo = V.state === 'listening' || (typeof Conversa !== 'undefined' && Conversa.ouvindo); } catch (_) {}
    let falandoAgora = false; try { falandoAgora = Voz.falando || Narr.speaking; } catch (_) {}
    let ocupada = false; try { ocupada = !!sphereBusy; } catch (_) {}
    return {
      mode: (typeof currentMode !== 'undefined' && currentMode) || 'bom', anonimo: document.body.classList.contains('anon'),
      ocioso_s: Math.round((Date.now() - ultInput) / 1000), voltou_s: Math.round(voltou / 1000), primeira_do_dia: primeiraDoDia() && new Date().getHours() < 12,
      musica_acabou: musicaAcabou, musica_tocando: mt, digitando: digitando(), ouvindo, falando: falandoAgora || falando, respondendo: ocupada,
    };
  }

  // ------------------------------------------------------------ perguntar ao servidor se é a vez dela
  async function vez(teste) {
    if (pedindo || falando || (!cfg && !teste)) return;
    if (!teste && (cfg.nivel === 'quieta' || cfg.pausada)) return;
    const st = estado();
    if (!teste && (st.digitando || st.ouvindo || st.falando || st.respondendo)) return;
    pedindo = true;
    let d = null;
    try {
      const r = await fetch('/api/tagarela/vez', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ ...st, teste: !!teste }) });
      d = await r.json();
    } catch (_) { d = null; } finally { pedindo = false; }
    if (st.voltou_s) voltou = 0;
    if (st.musica_acabou && d && d.motivo === 'musica_acabou') musicaAcabou = null;
    if (!d || !d.fala) { if (teste) logLine('info', 'Athena tagarela: ' + ((d && d.porque) || 'nada a dizer agora')); return d; }
    // entre a pergunta e a resposta o Senhor pode ter começado a digitar ou falar: aí ela guarda para depois
    const agora = estado();
    if (!teste && (agora.digitando || agora.ouvindo || agora.falando || agora.respondendo)) return d;
    falando = true;
    let tocou = false;
    try { tocou = await Voz.dizer(d.fala, { semParar: false }); } catch (_) { tocou = false; }
    finally { falando = false; }
    if (!tocou) return d;
    ultFala = Date.now();
    if (d.motivo === 'bom_dia') marcaDia();
    let falarRespostas = false; try { falarRespostas = !!Voz.cfg.falar_respostas; } catch (_) {}
    fetch('/api/tagarela/falou', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ id: d.id, falar: falarRespostas }) }).catch(() => {});
    logLine('info', '🗣 a Athena puxou assunto (' + (MOTIVOS[d.motivo] || d.motivo) + ')');
    return d;
  }
  const MOTIVOS = { chuva: 'chuva chegando', cpu: 'processador no talo', ram: 'memória cheia', disco: 'disco cheio', voltou: 'o Senhor voltou',
                    musica_acabou: 'a música acabou', bom_dia: 'bom dia', tarde_da_noite: 'já é tarde', tarefas: 'tarefas', continuar: 'continuar o assunto',
                    habitos: 'hábitos', musica_tocando: 'a música tocando', noticia: 'uma notícia', papo: 'papo' };
  function ciclo() {
    clearTimeout(timer);
    timer = setTimeout(async () => { try { await vez(); } finally { ciclo(); } }, 30000);
  }
  // a música acabou de vez (a fila terminou): o próximo ciclo sabe
  function musicaTerminou(titulo) { musicaAcabou = titulo || true; setTimeout(vez, 4000); }

  // ------------------------------------------------------------ Configurações → Jeito da Athena
  async function carregar() {
    try { cfg = await (await fetch('/api/tagarela')).json(); } catch (_) { cfg = null; }
    pintar();
  }
  async function salvar(novo) {
    try { cfg = await (await fetch('/api/tagarela', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(novo) })).json(); } catch (_) {}
    pintar();
  }
  function pintar() {
    const box = $('tg-niveis'); if (!box || !cfg) return;
    if (!box.children.length) {
      box.innerHTML = '<i class="tg-pilula"></i>' + NIVEIS.map((n, k) => `<button type="button" data-n="${n.id}" style="--k:${k}">${n.nome}</button>`).join('');
      box.querySelectorAll('button').forEach(b => b.onclick = () => {
        salvar({ nivel: b.dataset.n });
        logLine('info', 'Athena: jeito "' + b.textContent + '"');
      });
    }
    const k = Math.max(0, NIVEIS.findIndex(n => n.id === cfg.nivel));
    box.style.setProperty('--sx', k % 2); box.style.setProperty('--sy', Math.floor(k / 2));
    box.querySelectorAll('button').forEach(b => b.classList.toggle('on', b.dataset.n === cfg.nivel));
    $('tg-desc').textContent = NIVEIS[k].d + (cfg.pausada ? ' · Agora: em silêncio (diga "pode falar").' : '');
    $('sw-tg-sil').classList.toggle('on', !!cfg.silencio.ligado);
    const ajusta = (sel, v) => { if (![...sel.options].some(o => o.value === v)) sel.add(new Option(v, v)); sel.value = v; };
    ajusta($('tg-de'), cfg.silencio.de); ajusta($('tg-ate'), cfg.silencio.ate);
    $('tg-horas').classList.toggle('off', !cfg.silencio.ligado);
    const as = $('tg-assuntos');
    if (!as.children.length) {
      const dic = cfg.assuntos_dicas || {};
      as.innerHTML = Object.entries(cfg.assuntos_nomes || {}).map(([k, n]) => `<button type="button" data-a="${k}" title="${dic[k] || ''}"><i></i>${n}</button>`).join('');
      as.querySelectorAll('button').forEach(b => b.onclick = () => salvar({ assuntos: { [b.dataset.a]: !cfg.assuntos[b.dataset.a] } }));
    }
    as.querySelectorAll('button').forEach(b => b.classList.toggle('on', !!cfg.assuntos[b.dataset.a]));
    as.classList.toggle('off', cfg.nivel === 'quieta');
  }
  function ligaConfig() {
    const de = $('tg-de'), ate = $('tg-ate');
    if (!de) return;
    // horários de meia em meia hora, sempre em 24 h (não depende do idioma do navegador)
    const horas = []; for (let h = 0; h < 24; h++) for (const m of ['00', '30']) horas.push(String(h).padStart(2, '0') + ':' + m);
    [de, ate].forEach(s => { s.innerHTML = horas.map(x => `<option value="${x}">${x}</option>`).join(''); });
    de.onchange = () => salvar({ silencio: { de: de.value } });
    ate.onchange = () => salvar({ silencio: { ate: ate.value } });
    $('tg-sil-row').onclick = () => salvar({ silencio: { ligado: !cfg.silencio.ligado } });
    $('tg-teste').onclick = async (e) => {
      const b = e.currentTarget; b.disabled = true; b.classList.add('indo');
      try { await vez(true); } finally { b.disabled = false; b.classList.remove('indo'); }
    };
  }
  // "fica quieta" / "pode falar" no chat: a resposta traz a configuração nova
  function aplicar(c) { if (c) { cfg = { ...cfg, ...c }; pintar(); } }

  ligaConfig(); carregar();
  setTimeout(() => { vez(); ciclo(); }, 9000);
  return { vez, carregar, aplicar, musicaTerminou, get cfg() { return cfg; }, _estado: estado };
})();
