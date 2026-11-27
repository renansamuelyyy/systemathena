// Athena · Athena OS (fase 3): barra nova, dock, grade ("Tudo"), coluna enxuta e apps abertos.
// Só no Athena OS. A Athena é a área de trabalho: os apps abrem por cima dela, entre a barra e o dock.
// Hologramas, globo, cartões, esfera, animações e o pop-up de música não mudam.
const Shell = (() => {
  if (document.body.dataset.sistema !== '1') return { ativo: false };
  document.body.classList.add('os-shell');
  const $ = (s, r = document) => r.querySelector(s);
  const h = (s) => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  async function api(url, corpo) {
    const op = corpo === undefined ? { cache: 'no-store' } : { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(corpo) };
    try { const r = await fetch(url, op); return await r.json(); } catch (_) { return { ok: false }; }
  }
  const svg = (d, extra = '') => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" ${extra}><path d="${d}"/></svg>`;
  const IC = {
    navegador: svg('M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18'),
    arquivos: svg('M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z'),
    terminal: svg('M4 5h16v14H4zM8 10l3 2-3 2M13 15h3'),
    notas: svg('M6 3h9l4 4v14H6zM14 3v5h5M9 13h7M9 17h5'),
    som: svg('M4 9h4l5-4v14l-5-4H4zM16.5 8.5a5 5 0 0 1 0 7M19 6a8.5 8.5 0 0 1 0 12'),
    tor: svg('M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 7a5 5 0 1 0 0 10 5 5 0 0 0 0-10z'),
    wifi: svg('M2 9a16 16 0 0 1 20 0M5 12.5a11 11 0 0 1 14 0M8.5 16a6 6 0 0 1 7 0M12 19.5h.01'),
    instalar: svg('M3 4h18v12H3zM8 20h8M12 16v4M12 7v6M9.5 10.5 12 13l2.5-2.5'),
    app: svg('M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z'),
    grade: '<svg viewBox="0 0 24 24" fill="currentColor"><circle cx="6" cy="6" r="1.7"/><circle cx="12" cy="6" r="1.7"/><circle cx="18" cy="6" r="1.7"/><circle cx="6" cy="12" r="1.7"/><circle cx="12" cy="12" r="1.7"/><circle cx="18" cy="12" r="1.7"/><circle cx="6" cy="18" r="1.7"/><circle cx="12" cy="18" r="1.7"/><circle cx="18" cy="18" r="1.7"/></svg>',
    energia: svg('M12 3v8M6.4 6.4a8 8 0 1 0 11.2 0'),
    reiniciar: svg('M20 11a8 8 0 1 0-2.3 5.7M20 4v7h-7'),
    cadeado: svg('M5 11h14v10H5zM8 11V7a4 4 0 0 1 8 0v4'),
    busca: svg('M11 4a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM20 20l-3.5-3.5'),
    x: svg('M6 6l12 12M18 6 6 18'),
    atividade: svg('M3 12h4l3-8 4 16 3-8h4'),
    cotacoes: svg('M3 17l5-5 4 4 9-9M15 7h6v6'),
    tarefas: svg('M9 6h11M9 12h11M9 18h11M4 6l1 1 2-2M4 12l1 1 2-2M4 18l1 1 2-2'),
    gerenciador: svg('M3 4h18v14H3zM7 14l3-4 3 2 4-5M8 21h8'),
    lua: svg('M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z'),
    lixo: svg('M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3'),
    abrir: svg('M14 4h6v6M20 4l-9 9M18 14v6H4V6h6'),
    sessao: svg('M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 7v5l3 2'),
    conversa: svg('M4 5h16v11H9l-5 4z'),
    voz: svg('M12 3a3 3 0 0 0-3 3v6a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3zM5 11a7 7 0 0 0 14 0M12 18v3'),
    codigo: svg('M9 7 4 12l5 5M15 7l5 5-5 5M13 5l-2 14'),
    musica: svg('M9 18V5l11-2v13M9 18a3 3 0 1 1-6 0 3 3 0 0 1 6 0zM20 16a3 3 0 1 1-6 0 3 3 0 0 1 6 0z'),
    config: svg('M12 15.2a3.2 3.2 0 1 0 0-6.4 3.2 3.2 0 0 0 0 6.4zM19.4 13.5a7.7 7.7 0 0 0 0-3l2-1.6-2-3.4-2.4 1a7.6 7.6 0 0 0-2.6-1.5L14 2.5h-4l-.4 2.5A7.6 7.6 0 0 0 7 6.5l-2.4-1-2 3.4 2 1.6a7.7 7.7 0 0 0 0 3l-2 1.6 2 3.4 2.4-1a7.6 7.6 0 0 0 2.6 1.5l.4 2.5h4l.4-2.5a7.6 7.6 0 0 0 2.6-1.5l2.4 1 2-3.4z'),
    fotos: svg('M3 5h18v14H3zM3 16l5-5 4 4 3-3 6 6M15.5 9h.01'),
    globo: svg('M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM5 8c3 1 4 4 2 7M14 4c-1 3 2 4 5 4M10 21c0-3 2-4 4-5'),
    noticias: svg('M5 4h12v16H5zM17 8h2v10a2 2 0 0 1-2 2M8 8h6M8 12h6M8 16h4'),
    galeria: svg('M4 4h4v4H4zM10 4h4v4h-4zM16 4h4v4h-4zM4 10h4v4H4zM10 10h4v4h-4zM16 10h4v4h-4z'),
    documentos: svg('M6 3h9l4 4v14H6zM14 3v5h5M9 13h7M9 17h5'),
    torD: svg('M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 7a5 5 0 1 0 0 10 5 5 0 0 0 0-10zM12 11a1 1 0 1 0 0 2 1 1 0 0 0 0-2z'),
    anon: svg('M3 11h18M6 11l2-6h8l2 6M7 15a2.5 2.5 0 1 0 0 .01M17 15a2.5 2.5 0 1 0 0 .01M9.5 15h5'),
    ajustes: svg('M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM12 2.5v3M12 18.5v3M2.5 12h3M18.5 12h3M5.3 5.3l2.1 2.1M16.6 16.6l2.1 2.1M5.3 18.7l2.1-2.1M16.6 7.4l2.1-2.1'),
    memoria: svg('M9 4a3 3 0 0 0-3 3 3 3 0 0 0-2 5 3 3 0 0 0 2 5 3 3 0 0 0 6 1V5a3 3 0 0 0-3-1zM15 4a3 3 0 0 1 3 3 3 3 0 0 1 2 5 3 3 0 0 1-2 5 3 3 0 0 1-6 1')
  };
  const deBotao = (id) => { const b = document.getElementById(id); const s = b && b.querySelector('svg'); return s ? s.outerHTML : IC.app; };
  const toggleSet = () => { const b = document.querySelector('#topbar .right .icon-btn[onclick="toggleSettings()"]'); return b ? b.querySelector('svg').outerHTML : IC.app; };

  // ================================================================ Athena na frente / atrás dos apps
  let janelasAbertas = [], frente = false, overlays = 0;
  const temApps = () => janelasAbertas.some(j => j.visivel);
  function poeNaFrente(on) {
    if (frente === on) return Promise.resolve();
    frente = on; document.body.classList.toggle('os-frente', on);
    return api('/api/os/camada', { frente: on });
  }
  function overlay(on) {   // grade, painel, menus: a Athena vem para a frente e volta quando fecham
    overlays = Math.max(0, overlays + (on ? 1 : -1));
    if (on && temApps()) poeNaFrente(true);
    if (!on && overlays === 0 && frente && temApps() && !atlasFrente) poeNaFrente(false);
  }
  let atlasFrente = false;   // o Senhor clicou na Athena do dock: ela fica na frente até ele voltar a um app
  window.addEventListener('athena:os-overlay', (e) => overlay(!!e.detail));

  // ================================================================ barra de cima
  const tb = $('#topbar'), brand = $('#topbar .brand'), dir = $('#topbar .right');
  const abas = document.createElement('div'); abas.id = 'os-abas'; brand.after(abas);
  const rel = document.createElement('div'); rel.id = 'os-relogio'; $('#topbar .center').appendChild(rel);
  const pintaRel = () => {
    const d = new Date();
    rel.innerHTML = '<b>' + d.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' }) + '</b><span> · ' + d.toLocaleDateString('pt-BR', { weekday: 'long', day: 'numeric', month: 'long' }) + '</span>';
  };
  pintaRel(); setInterval(pintaRel, 5000);
  const mini = document.createElement('div'); mini.id = 'os-mini';
  mini.innerHTML = '<button type="button" class="osm-esfera" title="Athena: trazer para a frente"><canvas width="140" height="140"></canvas></button><div class="osm-bolha"><small>ATHENA</small><span></span></div>';
  dir.prepend(mini);
  const hora = document.createElement('span'); hora.id = 'os-hora'; mini.before(hora);
  const pintaHora = () => { hora.textContent = new Date().toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' }); };
  pintaHora(); setInterval(pintaHora, 10000);
  const desl = document.createElement('button'); desl.type = 'button'; desl.id = 'os-desl'; desl.title = 'Bloquear, suspender, reiniciar ou desligar'; desl.innerHTML = IC.energia;
  dir.appendChild(desl);
  const menuDesl = document.createElement('div'); menuDesl.id = 'os-menu-desl';
  menuDesl.innerHTML = `<button type="button" data-k="bloquear">${IC.cadeado}<span>Bloquear</span></button><button type="button" data-k="suspender">${IC.lua}<span>Suspender</span></button><button type="button" data-k="reiniciar">${IC.reiniciar}<span>Reiniciar</span></button><button type="button" data-k="desligar" class="perigo">${IC.energia}<span>Desligar</span></button>`;
  document.body.appendChild(menuDesl);
  function fechaMenuDesl() { if (menuDesl.classList.contains('on')) { menuDesl.classList.remove('on'); overlay(false); } }
  desl.onclick = (e) => { e.stopPropagation(); if (menuDesl.classList.contains('on')) fechaMenuDesl(); else { menuDesl.classList.add('on'); overlay(true); } };
  menuDesl.querySelectorAll('button').forEach(b => b.onclick = () => {
    fechaMenuDesl();
    const k = b.dataset.k;
    if (k === 'bloquear') { const e = AthenaOS.estado || {}; return e.senha ? AthenaOS.travar() : AthenaOS.senhaJanela(); }
    if (k === 'suspender') return AthenaOS.suspender();
    Sistema.energia({ acao: k });
  });
  // mini esfera: só quando há apps abertos (a esfera grande vai para o canto)
  (function desenhaMini() {
    const cv = $('canvas', mini), c = cv.getContext('2d'), N = 160, g = Math.PI * (3 - Math.sqrt(5));
    let corV = '#4fd8ff', corT = 0, antes = 0;
    const cor = (ts) => { if (ts - corT > 500) { corT = ts; corV = getComputedStyle(document.body).getPropertyValue('--accent').trim() || '#4fd8ff'; } return corV; };
    let a = 0;
    function quadro(ts = 0) {
      // 30 quadros bastam para a bolinha de 50 px da barra: o resto do processador fica para o app que o Senhor está usando
      if (ts - antes >= 32 && document.body.classList.contains('os-apps') && !document.hidden) {
        const passo = Math.min(4, (ts - (antes || ts)) / (1000 / 60)) || 1; antes = ts;   // gira na mesma velocidade de antes
        c.clearRect(0, 0, 140, 140);
        const fala = typeof Voz !== 'undefined' && Voz.falando, pensa = typeof athenaSphere !== 'undefined' && athenaSphere.state === 'thinking';
        a += (fala ? 0.03 : pensa ? 0.02 : 0.006) * passo;
        const R = 50 * (fala ? 1 + Math.sin(performance.now() / 120) * 0.04 : 1);
        c.fillStyle = cor(ts);
        for (let i = 0; i < N; i++) {
          const y = 1 - (i / (N - 1)) * 2, r = Math.sqrt(1 - y * y), th = g * i + a;
          const x = Math.cos(th) * r, z = Math.sin(th) * r, k = (z + 1) / 2;
          c.globalAlpha = 0.2 + k * 0.8; c.beginPath(); c.arc(70 + x * R, 70 + y * R, 0.9 + k * 1.7, 0, 7); c.fill();
        }
      }
      requestAnimationFrame(quadro);
    }
    requestAnimationFrame(quadro);
  })();
  $('.osm-esfera', mini).onclick = () => { atlasFrente = true; poeNaFrente(true); atualizaJanelas(); };
  // o que ela está falando aparece ao lado da mini esfera (quando os apps estão por cima)
  let bolhaAte = 0, ultimaBolha = '';
  function mostraBolha(t, erro) {
    if (!t) return; ultimaBolha = t;
    const b = $('.osm-bolha', mini); b.classList.toggle('erro', !!erro); b.title = t;
    $('small', b).textContent = erro ? 'AVISO' : 'ATHENA'; $('span', b).textContent = t;
    bolhaAte = Date.now() + Math.min(16000, 5000 + t.length * 60);
  }
  window.addEventListener('athena:resposta', (e) => mostraBolha(String(e.detail || '')));
  setInterval(() => {
    const t = (typeof Voz !== 'undefined' && Voz.falando && Voz.falandoTexto) || '';
    if (t && t !== ultimaBolha) mostraBolha(t);
    mini.classList.toggle('fala', Date.now() < bolhaAte);
  }, 400);

  function iconeJanela(j) { return IC[j.icone] || IC.app; }
  function pintaAbas() {
    abas.innerHTML = janelasAbertas.map(j => `<div class="osa-aba${j.ativa && j.visivel && !frente ? ' on' : ''}${j.visivel ? '' : ' min'}" data-id="${h(j.id)}" title="${h(j.titulo)}">
      <button type="button" class="osa-b"><span>${h(j.nome === 'Firefox' ? 'Navegador' : j.nome)}</span></button>
      <button type="button" class="osa-x" aria-label="Fechar ${h(j.nome)}">${IC.x}</button></div>`).join('');
    abas.querySelectorAll('.osa-aba').forEach(el => {
      const j = janelasAbertas.find(x => x.id === el.dataset.id);
      $('.osa-b', el).onclick = async () => {
        if (j.ativa && j.visivel && !frente) { await api('/api/os/janelas', { acao: 'minimizar', id: j.id }); }
        else { atlasFrente = false; frente = false; document.body.classList.remove('os-frente'); await api('/api/os/janelas', { acao: 'ativar', id: j.id }); }
        atualizaJanelas();
      };
      $('.osa-x', el).onclick = async (e) => { e.stopPropagation(); await api('/api/os/janelas', { acao: 'fechar', id: j.id }); setTimeout(atualizaJanelas, 300); };
      el.addEventListener('auxclick', async (e) => { if (e.button === 1) { await api('/api/os/janelas', { acao: 'fechar', id: j.id }); setTimeout(atualizaJanelas, 300); } });
    });
  }
  let posSalva = null, cimaTemp = false;   // posição escolhida nas Configurações / dock subiu só por causa da tela cheia
  async function atualizaJanelas() {
    if (AthenaOS.estado && AthenaOS.estado.bloqueado) return;
    const r = await api('/api/os/janelas');
    if (!r || !r.ok) return;
    janelasAbertas = r.janelas || [];
    if (typeof r.frente === 'boolean' && r.frente !== frente && overlays === 0) { frente = r.frente; document.body.classList.toggle('os-frente', frente); }
    // janelas soltas: a Athena continua viva atrás delas (esfera, conversa, cartões); só quando um app cobre a tela
    // ela "descansa" atrás (os-apps: esconde e para de desenhar). As abas dos apps aparecem na barra nos dois casos.
    const cobre = janelasAbertas.some(j => j.visivel && j.cobre);
    document.body.classList.toggle('os-apps', temApps() && !frente && cobre);
    document.body.classList.toggle('os-janelas', temApps() && !frente && !cobre);
    // dock embaixo + app em tela cheia: o dock sobe para a barra de cima enquanto o app cobre a tela (o app ganha o espaço de baixo)
    const querCima = posSalva === 'embaixo' && temApps() && !frente && cobre;
    if (posSalva && querCima !== cimaTemp) {
      cimaTemp = querCima;
      aplicaPosicao(querCima ? 'em-cima' : posSalva);
      api('/api/os/barra', { temporaria: querCima ? 'em-cima' : posSalva });
    }
    if (!temApps()) atlasFrente = false;
    pintaAbas(); pintaDock();
  }
  setInterval(atualizaJanelas, 1500);

  // ================================================================ dock
  const dock = document.createElement('div'); dock.id = 'os-dock';
  const FIXOS = [
    { k: 'navegador', nome: 'Navegador', app: 'navegador' }, { k: 'arquivos', nome: 'Arquivos', app: 'arquivos' },
    { k: 'codigo', nome: 'Código', app: 'codigo' }, { k: 'musica', nome: 'Música', f: () => musicaDock() },
    { k: 'globo', nome: 'Globo', f: () => globoDock() }
  ];
  dock.innerHTML = FIXOS.map(x => `<button type="button" class="osd-app" data-k="${x.k}" title="${x.nome}">${IC[x.k]}<i></i></button>`).join('') +
    `<span class="osd-sep"></span><button type="button" class="osd-grade" title="Tudo: apps e coisas da Athena">${IC.grade}</button>`;
  document.body.appendChild(dock);
  function janelaDo(k) { return janelasAbertas.filter(j => j.icone === k); }
  function pintaDock() {
    dock.querySelectorAll('.osd-app').forEach(b => {
      const k = b.dataset.k, js = janelaDo(k);
      const rodando = js.length > 0 || (k === 'musica' && typeof musicActive === 'function' && musicActive()) || (k === 'globo' && typeof athenaSphere !== 'undefined' && athenaSphere.state === 'earth');
      b.classList.toggle('roda', rodando);
      b.classList.toggle('on', js.some(j => j.ativa && j.visivel) && !frente);
    });
  }
  async function abreApp(app) {
    const r = await api('/api/os/app', { app });
    if (!r.ok) logLine('err', 'não consegui abrir: ' + (r.erro || '?')); else { atlasFrente = false; frente = false; document.body.classList.remove('os-frente'); }
    if (r.instalando) logLine('info', r.nome + ': instalando na primeira vez (1 a 3 minutos com internet); ele abre sozinho');
    setTimeout(atualizaJanelas, 1200);
  }
  dock.querySelectorAll('.osd-app').forEach(b => b.onclick = async () => {
    const x = FIXOS.find(f => f.k === b.dataset.k);
    if (x.f) return x.f();
    const js = janelaDo(x.k);
    if (!js.length) return abreApp(x.app);
    const vis = js.find(j => j.ativa && j.visivel);
    if (vis && !frente) await api('/api/os/janelas', { acao: 'minimizar', id: vis.id });
    else { atlasFrente = false; frente = false; await api('/api/os/janelas', { acao: 'ativar', id: (js.find(j => !j.ativa) || js[0]).id }); }
    atualizaJanelas();
  });
  function athenaFrente() { if (temApps()) { atlasFrente = true; poeNaFrente(true); atualizaJanelas(); } }
  function musicaDock() {   // Música: com algo tocando, mostra o player; sem nada, ela pergunta o que tocar
    athenaFrente();
    if (typeof musicActive === 'function' && musicActive()) { const f = document.getElementById('music-frame'); f && f.scrollIntoView && f.classList.add('os-pisca'); setTimeout(() => f && f.classList.remove('os-pisca'), 900); return; }
    const i = document.getElementById('input'); i.value = 'toca '; i.focus();
  }
  function globoDock() {
    athenaFrente();
    if (typeof athenaSphere === 'undefined') return;
    athenaSphere.earth(athenaSphere.state !== 'earth'); setTimeout(pintaDock, 300);
  }

  // ================================================================ grade ("Tudo")
  const grade = document.createElement('div'); grade.id = 'os-grade';
  grade.innerHTML = `<div class="osg-caixa">
      <label class="osg-busca">${IC.busca}<input type="text" placeholder="Buscar app" aria-label="Buscar um app (Enter pede para a Athena)" autocomplete="off" spellcheck="false"></label>
      <div class="osg-itens osg-apps"></div>
      <div class="osg-nada">Nenhum app com esse nome. <b>Enter</b> pede para a Athena.</div>
    </div>`;
  document.body.appendChild(grade);
  // Só os apps, simples e direto. As funções da Athena (memória, voz, notícias, Tor, anônimo…) continuam
  // por voz/conversa e no painel rápido; não entram aqui.
  const GRADE = [
    { id: 'config', nome: 'Configurações', f: () => { if (frente) atlasFrente = true; toggleSettings(); } },
    { id: 'navegador' }, { id: 'arquivos' }, { id: 'fotos' },
    { id: 'musica', nome: 'Música', f: musicaDock },
    { id: 'codigo' }, { id: 'terminal' }, { id: 'notas', nome: 'Notas' }, { id: 'tor' },
    { id: 'gerenciador', nome: 'Tarefas', f: () => { athenaFrente(); typeof Tarefas !== 'undefined' && Tarefas.abrir(); } }
  ];
  let apps = [], extras = [];   // extras: programas que o Senhor instalou (Opera, Discord, Steam…), com o ícone de cada um
  const leApps = (novo) => api('/api/os/app' + (novo ? '?novo=1' : '')).then(r => { apps = (r && r.apps) || apps; extras = (r && r.extras) || extras; });
  leApps();
  // arquivos baixados que viram app (Tor .tar.xz, .deb, AppImage, flatpakref): aparecem na grade com "Instalar"
  let baixados = [];
  const instalando = {};      // caminho → { estado, progresso, texto }
  const leBaixados = () => api('/api/os/apps/instalaveis').then(r => { baixados = (r && r.ok && r.apps) || []; });
  const nomeBonito = (n) => /tor-?browser/i.test(n) ? 'Tor Browser'
    : (n.replace(/[-_.](linux|x86[-_]?64|amd64|x64|i[36]86|arm64|aarch64|setup|installer|portable|stable)\b/gi, '')
        .replace(/[-_.]v?\d+(\.\d+)*.*$/, '').replace(/[-_]+/g, ' ').trim() || n).replace(/^./, c => c.toUpperCase());
  const TIPO_TXT = { deb: 'pacote .deb', appimage: 'AppImage', flatpakref: 'Flathub', zip: '.zip' };
  function instalaBaixado(caminho) {
    if (instalando[caminho] && instalando[caminho].estado === 'rodando') return;
    instalando[caminho] = { estado: 'rodando', progresso: 2, texto: 'Começando…' };
    repinta();
    api('/api/os/apps/instalar', { caminho }).then(r => {
      if (!r || !r.ok) { instalando[caminho] = { estado: 'erro', texto: (r && r.erro) || 'Não consegui começar' }; return repinta(); }
      const vigia = setInterval(async () => {
        const j = await api('/api/os/apps/instalacao/' + encodeURIComponent(r.job));
        if (!j || j.ok === false) return;
        instalando[caminho] = { estado: j.estado, progresso: j.progresso || 0, texto: j.texto || '' };
        if (j.estado !== 'rodando') {
          clearInterval(vigia);
          if (j.estado === 'ok') { await leApps(true); await leBaixados(); setTimeout(() => { delete instalando[caminho]; repinta(); }, 2500); }
        }
        repinta();
      }, 600);
    });
  }
  const repinta = () => { if (grade.classList.contains('on')) pintaGrade($('input', grade).value); };
  function pintaGrade(filtro) {
    const sem = (t) => t.toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '');
    const f = sem(filtro || '');
    const lista = GRADE.map(g => g.f ? g : (() => { const a = apps.find(x => x.id === g.id); return a && { id: a.id, nome: g.nome || a.nome }; })())
      .filter(a => a && (!f || sem(a.nome).includes(f)));
    const meus = extras.filter(a => !f || sem(a.nome).includes(f));
    $('.osg-apps', grade).innerHTML = lista.map(a => `<button type="button" class="osg-i" data-id="${h(a.id)}"><span class="osg-ic">${IC[a.id] || IC.app}</span><b>${h(a.nome)}</b></button>`).join('')
      + (meus.length ? `<div class="osg-sep">Seus programas</div>` + meus.map(a => `<button type="button" class="osg-i osg-x" data-id="${h(a.id)}"><span class="osg-ic osg-img">`
        + (a.icone ? `<img src="/api/os/icone?id=${encodeURIComponent(a.id)}" alt="" draggable="false" loading="lazy">` : IC.app)
        + `</span><b>${h(a.nome)}</b>${a.novo ? '<em class="osg-novo">novo</em>' : ''}</button>`).join('') : '')
      + (() => {
        const bx = baixados.filter(a => !f || sem(nomeBonito(a.nome_sugerido || '')).includes(f) || sem(a.nome_sugerido || '').includes(f));
        // os que terminaram de instalar continuam um instante (com "Instalado") mesmo já fora da lista
        Object.keys(instalando).forEach(c => { if (!bx.some(a => a.caminho === c)) bx.push({ caminho: c, nome_sugerido: c.split('/').pop(), tipo: '' }); });
        if (!bx.length) return '';
        return `<div class="osg-sep">Baixados · prontos para instalar</div>` + bx.map(a => {
          const st = instalando[a.caminho], nome = nomeBonito(a.nome_sugerido || '');
          const ic = /tor/i.test(nome) ? IC.tor : IC.app;
          const rodape = !st ? `<span class="osg-bx-b">Instalar</span>`
            : st.estado === 'rodando' ? `<span class="osg-bx-barra"><i style="transform:scaleX(${Math.max(.04, Math.min(1, (st.progresso || 0) / 100))})"></i></span>`
            : st.estado === 'ok' ? `<span class="osg-bx-ok">Instalado</span>` : `<span class="osg-bx-erro" title="${h(st.texto)}">Não deu · tentar</span>`;
          return `<button type="button" class="osg-i osg-bx${st ? ' ' + st.estado : ''}" data-caminho="${h(a.caminho)}" title="${h(st ? st.texto : a.caminho)}">`
            + `<span class="osg-ic osg-img${/tor/i.test(nome) ? ' tor' : ''}">${ic}</span><b>${h(nome)}</b>`
            + `<small>${h(TIPO_TXT[a.tipo] || (a.tipo ? '.' + a.tipo : ''))}</small>${rodape}</button>`;
        }).join('');
      })();
    // sem ícone próprio (ou ícone quebrado): o Tor baixado ganha o ícone do Tor da Athena, os outros o genérico
    const icReserva = (id) => /tor-?browser/i.test(id) ? IC.tor : IC.app;
    $('.osg-apps', grade).querySelectorAll('.osg-img img').forEach(im => im.onerror = () => { const b = im.closest('.osg-i'); im.parentElement.innerHTML = icReserva(b ? b.dataset.id : ''); });
    $('.osg-apps', grade).querySelectorAll('.osg-x .osg-img').forEach(sp => { if (!sp.querySelector('img') && /tor-?browser/i.test(sp.closest('.osg-i').dataset.id)) sp.innerHTML = IC.tor; });
    $('.osg-nada', grade).hidden = !!(lista.length + meus.length + grade.querySelectorAll('.osg-bx').length);
    grade.querySelectorAll('.osg-bx').forEach(b => b.onclick = (e) => {
      e.stopPropagation();
      const st = instalando[b.dataset.caminho];
      if (!st || st.estado === 'erro') instalaBaixado(b.dataset.caminho);
    });
    grade.querySelectorAll('.osg-x').forEach(b => b.oncontextmenu = (e) => { e.preventDefault(); e.stopPropagation(); menuPrograma(b, e.clientX, e.clientY); });
    grade.querySelectorAll('.osg-i:not(.osg-bx)').forEach(b => b.onclick = () => {
      const g = GRADE.find(x => x.id === b.dataset.id);
      if (g && g.f) { fechaGrade(false); try { g.f(); } catch (e) { logLine('err', b.textContent + ': ' + e.message); } return; }
      fechaGrade(true); abreApp(b.dataset.id);
    });
  }
  // botão direito num programa do Senhor (Opera, Discord…): Abrir ou Desinstalar
  const menuP = document.createElement('div'); menuP.id = 'osg-menu'; menuP.setAttribute('role', 'menu');
  document.body.appendChild(menuP);
  function fechaMenuP() { menuP.classList.remove('on'); }
  function menuPrograma(b, x, y) {
    const id = b.dataset.id, nome = b.querySelector('b').textContent;
    menuP.innerHTML = `<div class="osgm-t">${h(nome)}</div><button type="button" data-a="abrir">${IC.abrir}<span>Abrir</span></button><button type="button" data-a="tirar" class="perigo">${IC.lixo}<span>Desinstalar…</span></button>`;
    menuP.classList.add('on');
    const r = menuP.getBoundingClientRect();
    menuP.style.left = Math.min(x, innerWidth - r.width - 8) + 'px'; menuP.style.top = Math.min(y, innerHeight - r.height - 8) + 'px';
    menuP.querySelector('[data-a="abrir"]').onclick = () => { fechaMenuP(); b.click(); };
    menuP.querySelector('[data-a="tirar"]').onclick = () => { fechaMenuP(); typeof Programas !== 'undefined' && Programas.desinstalar({ app: id, nome }, () => leApps(true).then(() => { if (grade.classList.contains('on')) pintaGrade($('input', grade).value); })); };
    setTimeout(() => menuP.querySelector('button').focus(), 30);
  }
  document.addEventListener('pointerdown', (e) => { if (menuP.classList.contains('on') && !menuP.contains(e.target)) fechaMenuP(); }, true);
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && menuP.classList.contains('on')) { e.stopPropagation(); fechaMenuP(); } }, true);
  function abreGrade() {
    if (grade.classList.contains('on')) return fechaGrade(false);
    pintaGrade(''); Promise.all([leApps(true), leBaixados()]).then(() => { if (grade.classList.contains('on') && !$('input', grade).value) pintaGrade(''); });
    grade.classList.add('on'); $('.osd-grade', dock).classList.add('on'); overlay(true);
    const i = $('input', grade); i.value = ''; setTimeout(() => i.focus(), 60);
  }
  function fechaGrade(paraApp) {
    if (!grade.classList.contains('on')) return;
    grade.classList.remove('on'); $('.osd-grade', dock).classList.remove('on');
    if (paraApp) { overlays = Math.max(0, overlays - 1); } else overlay(false);
  }
  $('.osd-grade', dock).onclick = (e) => { e.stopPropagation(); abreGrade(); };
  const busca = $('input', grade);
  busca.addEventListener('input', () => pintaGrade(busca.value));
  busca.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') { e.stopPropagation(); fechaGrade(false); return; }
    if (e.key !== 'Enter') return;
    e.preventDefault();
    const itens = [...grade.querySelectorAll('.osg-i')], t = busca.value.trim();
    if (!t) return;
    const comeca = itens.find(i => i.querySelector('b').textContent.toLowerCase().startsWith(t.toLowerCase()));
    if (itens.length === 1 || comeca) { (comeca || itens[0]).click(); return; }
    fechaGrade(false); sendQuick(t);
  });
  grade.addEventListener('pointerdown', (e) => { if (e.target === grade) fechaGrade(false); });
  document.addEventListener('keydown', (e) => {
    if (AthenaOS.estado && (AthenaOS.estado.bloqueado || AthenaOS.estado.primeira_vez)) return;
    if (e.key === 'Escape') { if (grade.classList.contains('on')) { fechaGrade(false); e.stopPropagation(); } fechaMenuDesl(); }
  }, true);

  // ================================================================ coluna enxuta + "folha" para o resto
  (function enxuta() {   // Sistema: barras de CPU, RAM e disco (como no desenho)
    const corpo = document.querySelector('[data-panel-id="sistema"] .panel-body');
    if (!corpo || document.getElementById('os-disco-bar')) return;
    corpo.insertAdjacentHTML('beforeend', '<div class="bar-row os-disco"><span>Disco</span><span class="val" id="os-disco-val">—</span></div><div class="bar-track os-disco"><div class="bar-fill os-disco-fill" id="os-disco-bar"></div></div>');
    const mini = document.getElementById('disk-mini');
    const pinta = () => {
      const m = /([\d.,]+)\s*\/\s*([\d.,]+)/.exec((mini && mini.textContent) || '');
      if (!m) return;
      const p = Math.round(parseFloat(m[1].replace(',', '.')) / parseFloat(m[2].replace(',', '.')) * 100);
      document.getElementById('os-disco-val').textContent = p + '%';
      document.getElementById('os-disco-bar').style.width = p + '%';
    };
    if (mini) new MutationObserver(pinta).observe(mini, { childList: true, characterData: true, subtree: true });
    pinta();
  })();
  const folhaEl = document.createElement('div'); folhaEl.id = 'os-folha';
  folhaEl.innerHTML = '<div class="osf-caixa"><div class="osf-topo"><b></b><button type="button" class="osf-x" aria-label="Fechar">' + IC.x + '</button></div><div class="osf-corpo"></div></div>';
  document.body.appendChild(folhaEl);
  let emprestado = null;   // o painel original (Atividade, Cotações…) vem para a folha e volta para o lugar ao fechar
  function folha(id, titulo) {
    devolve();
    const p = document.querySelector(`[data-panel-id="${id}"]`);
    if (!p) return;
    emprestado = { p, pai: p.parentNode, prox: p.nextSibling };
    $('.osf-topo b', folhaEl).textContent = titulo;
    $('.osf-corpo', folhaEl).appendChild(p);
    p.classList.remove('collapsed');
    folhaEl.classList.add('on'); overlay(true);
  }
  function devolve() {
    if (!emprestado) return;
    emprestado.pai.insertBefore(emprestado.p, emprestado.prox);
    emprestado = null;
  }
  function fechaFolha() { if (!folhaEl.classList.contains('on')) return; folhaEl.classList.remove('on'); setTimeout(devolve, 260); overlay(false); }
  $('.osf-x', folhaEl).onclick = fechaFolha;
  folhaEl.addEventListener('pointerdown', (e) => { if (e.target === folhaEl) fechaFolha(); });
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && folhaEl.classList.contains('on')) { e.stopPropagation(); fechaFolha(); } }, true);
  document.addEventListener('pointerdown', (e) => { if (menuDesl.classList.contains('on') && !menuDesl.contains(e.target) && e.target !== desl && !desl.contains(e.target)) fechaMenuDesl(); }, true);

  // ================================================================ posição da barra (embaixo / em cima)
  function aplicaPosicao(p) {   // em cima: o dock entra na barra, logo depois de "ATHENA"
    document.body.classList.toggle('os-barra-cima', p === 'em-cima');
    if (p === 'em-cima') { brand.after(dock); dock.after(abas); } else document.body.appendChild(dock);
  }
  api('/api/os/barra').then(r => { if (r && r.posicao) { posSalva = r.posicao; aplicaPosicao(r.posicao); } });
  async function mudaPosicao(p) { const r = await api('/api/os/barra', { posicao: p }); if (r && r.ok) { posSalva = r.posicao; cimaTemp = false; aplicaPosicao(r.posicao); } return r; }

  // ================================================================ descanso de tela: usa o "ocioso" do sistema todo
  // (o Senhor pode estar mexendo no Firefox: para a Athena isso também conta como "tem gente aqui")
  setInterval(async () => {
    const r = await api('/api/os/ocioso');
    if (r && typeof r.seg === 'number' && r.seg < 20 && typeof lastActive !== 'undefined') lastActive = Date.now();
  }, 15000);
  if (typeof enterSaver === 'function' && typeof exitSaver === 'function') {
    const entra = enterSaver, sai = exitSaver;
    enterSaver = function () { entra.apply(this, arguments); if (temApps()) api('/api/os/camada', { frente: true }); };   // eslint-disable-line no-global-assign
    exitSaver = function () {   // eslint-disable-line no-global-assign
      const antes = typeof saverOn !== 'undefined' && saverOn;
      sai.apply(this, arguments);
      if (antes && !saverOn && temApps() && !frente && !(AthenaOS.estado && AthenaOS.estado.bloqueado)) setTimeout(() => api('/api/os/camada', { frente: false }), 900);
    };
  }

  // ================================================================ algo para ver (GPS, holograma, galeria…) com apps por cima
  // A Athena fica atrás dos apps; se ela abre algo para o Senhor ver, vem para a frente sozinha,
  // e quando aquilo fecha os apps voltam (se foi ela que veio sozinha).
  let veioSozinha = false;
  const algoParaVer = () => {
    const b = document.body.classList;
    if (b.contains('gps-on') || b.contains('gal-aberta') || b.contains('mem-aberta') || b.contains('voz-aberta') || b.contains('doc-aberto') || b.contains('presenting')) return true;
    const s = document.getElementById('settings'); if (s && s.classList.contains('open')) return true;
    const br = document.getElementById('briefing'); if (br && br.classList.contains('show')) return true;
    const q = document.getElementById('qchart'); if (q && getComputedStyle(q).display !== 'none') return true;
    return !!document.querySelector('#center .img-pop');
  };
  let viaAntes = false;
  setInterval(() => {
    if (AthenaOS.estado && (AthenaOS.estado.bloqueado || AthenaOS.estado.primeira_vez)) return;
    const ve = algoParaVer();
    if (ve && !viaAntes && temApps() && !frente) { veioSozinha = true; atlasFrente = true; poeNaFrente(true); atualizaJanelas(); }
    if (!ve && viaAntes && veioSozinha) {
      veioSozinha = false;
      if (frente && temApps() && overlays === 0) { atlasFrente = false; poeNaFrente(false); atualizaJanelas(); }
    }
    viaAntes = ve;
  }, 400);

  atualizaJanelas();
  function paraApps() { atlasFrente = false; veioSozinha = false; frente = false; document.body.classList.remove('os-frente'); setTimeout(atualizaJanelas, 1200); }
  const paraAthena = async () => { atlasFrente = true; veioSozinha = false; await poeNaFrente(true); atualizaJanelas(); };   // fica na frente até o Senhor voltar a um app   // traz a Athena para a frente dos apps
  return { ativo: true, mostraBolha, paraApps, paraAthena, temApps: () => temApps() && !frente, abreGrade, fechaGrade, folha, mudaPosicao, atualizaJanelas, get janelas() { return janelasAbertas; } };
})();
