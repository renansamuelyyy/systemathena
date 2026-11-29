// Athena · Athena System (fase 4): as Configurações novas, iguais ao desenho (11 páginas).
// A engrenagem da grade (e qualquer "toggleSettings()") abre esta janela no lugar da gaveta antiga.
// Tudo o que já existia na Athena continua sendo feito pelo mesmo código de antes: esta tela só mostra e aciona
// (os controles antigos ficam escondidos e continuam sendo a "fonte da verdade"). O que é do sistema
// (Wi‑Fi, atualização, chaves, Guardiã…) fala com /api/os/*.
const Cfg = (() => {
  if (document.body.dataset.sistema !== '1') return { ativo: false };
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const h = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const api = async (url, corpo) => {
    const r = await fetch(url, corpo === undefined ? {} : { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(corpo) });
    try { return await r.json(); } catch (_) { return { ok: false, erro: 'sem resposta' }; }
  };
  const sv = (d, w = 20) => `<svg width="${w}" height="${w}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${d}"/></svg>`;
  const I = {
    eng: 'M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM12 2.5v3M12 18.5v3M2.5 12h3M18.5 12h3M5.3 5.3l2.1 2.1M16.6 16.6l2.1 2.1M5.3 18.7l2.1-2.1M16.6 7.4l2.1-2.1',
    busca: 'M11 4a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM20 20l-3.5-3.5',
    att: 'M20 12a8 8 0 1 1-2.3-5.7M20 4v4h-4', disco: 'M4 6a8 3 0 1 0 16 0a8 3 0 1 0-16 0M4 6v12c0 1.7 3.6 3 8 3s8-1.3 8-3V6M4 12c0 1.7 3.6 3 8 3s8-1.3 8-3',
    som: 'M4 9h4l5-4v14l-5-4H4zM16.5 8.5a5 5 0 0 1 0 7M19 6a8.5 8.5 0 0 1 0 12', relogio: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 7v5l3 2',
    cadeado: 'M5 11h14v10H5zM8 11V7a4 4 0 0 1 8 0v4', reini: 'M20 11a8 8 0 1 0-2.3 5.7M20 4v7h-7', janela: 'M6 3h12v18H6zM10 12h.01',
    desl: 'M12 3v8M6.4 6.4a8 8 0 1 0 11.2 0', wifi: 'M2 9a16 16 0 0 1 20 0M5 12.5a11 11 0 0 1 14 0M8.5 16a6 6 0 0 1 7 0M12 19.5h.01',
    wifi1: 'M8.5 16a6 6 0 0 1 7 0M12 19.5h.01', wifi2: 'M5 12.5a11 11 0 0 1 14 0M8.5 16a6 6 0 0 1 7 0M12 19.5h.01',
    cel: 'M8 3h8a1 1 0 0 1 1 1v16a1 1 0 0 1-1 1H8a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1zM12 17h.01', mic: 'M12 3a3 3 0 0 0-3 3v6a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3zM5 11a7 7 0 0 0 14 0M12 18v3',
    balao: 'M4 5h16v11H9l-5 4z', lua: 'M20 14.5A8 8 0 0 1 9.5 4 8 8 0 1 0 20 14.5z', mouse: 'M12 3a6 6 0 0 1 6 6v6a6 6 0 0 1-12 0V9a6 6 0 0 1 6-6zM12 7v4', tag: 'M3 12V4h8l10 10-8 8zM7.5 7.5h.01',
    escudo: 'M12 3l8 3v6c0 4.5-3.4 8.3-8 9-4.6-.7-8-4.5-8-9V6zM9 12l2 2 4-4', escudo0: 'M12 3l8 3v6c0 4.5-3.4 8.3-8 9-4.6-.7-8-4.5-8-9V6z',
    play: 'M8 5v14l11-7z', ajuste: 'M4 7h10M18 7h2M4 17h4M12 17h8M14 4v6M8 14v6', livro: 'M4 5a2 2 0 0 1 2-2h5v17H6a2 2 0 0 0-2 2zM20 5a2 2 0 0 0-2-2h-5v17h5a2 2 0 0 1 2 2z',
    orelha: 'M8 9a4 4 0 1 1 8 0c0 3-3 3.5-3 6.5a2.5 2.5 0 0 1-5 0M12 9.5a1 1 0 0 1 1 1', aviao: 'M22 3 2 11l8 3 3 8z', enviar: 'M22 2 11 13M22 2l-7 20-4-9-9-4z',
    chave: 'M15 7a3 3 0 1 1 0 6 3 3 0 0 1 0-6zM12.5 11.5 4 20M6 18l2 2M8 16l2 2', cartao: 'M3 5h18v14H3zM3 9h18', globo: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18',
    tela: 'M3 4h18v12H3zM8 20h8M12 16v4', paleta: 'M12 3a9 9 0 0 0 0 18c1 0 1.5-.8 1.5-1.5 0-.9-.8-1.2-.8-2.1 0-.9.7-1.4 1.6-1.4H17a4 4 0 0 0 4-4c0-5-4-9-9-9zM7.5 11h.01M10 7h.01M15 7h.01',
    raio: 'M13 2 4 14h7l-1 8 9-12h-7z', janelas: 'M3 8h13v12H3zM7 8V4h14v12h-5', brilho: 'M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8zM19 15.5l.8 2.2 2.2.8-2.2.8-.8 2.2-.8-2.2-2.2-.8 2.2-.8z', pena: 'M20 4C10 4 5 9 4 20M4 20c4-1 8-4 9-8', nuvem: 'M7 18a4 4 0 0 1-.5-8A6 6 0 0 1 18 9.5a4.3 4.3 0 0 1-.5 8.5z',
    jornal: 'M4 4h13v16H6a2 2 0 0 1-2-2zM17 8h3v10a2 2 0 0 1-2 2M8 8h5M8 12h5M8 16h3', mapa: 'M3 6l6-3 6 3 6-3v15l-6 3-6-3-6 3zM9 3v15M15 6v15',
    nota: 'M9 18V5l11-2v13M9 18a3 3 0 1 1-6 0 3 3 0 0 1 6 0zM20 16a3 3 0 1 1-6 0 3 3 0 0 1 6 0z', festa: 'M4 20l4-12 8 8zM14 4h.01M18 6h.01M20 10h.01M15 8c1-1 2-1 3-1',
    imagem: 'M3 5h18v14H3zM3 16l5-5 4 4 3-3 6 6M15.5 9h.01', lapis: 'M4 20l4-1 11-11-3-3L5 16zM14 6l3 3', cerebro: 'M12 4a3 3 0 0 0-3 3 3 3 0 0 0-3 3 3 3 0 0 0 1 5 3 3 0 0 0 5 2zM12 4a3 3 0 0 1 3 3 3 3 0 0 1 3 3 3 3 0 0 1-1 5 3 3 0 0 1-5 2zM12 4v16',
    tendencia: 'M3 17l6-6 4 4 8-8M15 7h6v6', diario: 'M5 3h12a2 2 0 0 1 2 2v16H7a2 2 0 0 1-2-2zM5 17h14', tor: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 7a5 5 0 1 0 0 10 5 5 0 0 0 0-10z',
    mascara: 'M3 10c3-2 15-2 18 0-1 5-4 6-6 4-1-1-2-1-3 0-2 2-5 1-6-4zM8 11h.01M16 11h.01', olho: 'M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12zM12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z',
    mao: 'M8 13V5a1.5 1.5 0 0 1 3 0v6M11 11V4a1.5 1.5 0 0 1 3 0v7M14 11V5.5a1.5 1.5 0 0 1 3 0V14a7 7 0 0 1-7 7c-3 0-4.5-1.5-6-4l-1.5-3a1.5 1.5 0 0 1 2.6-1.5L8 15',
    ok: 'M5 12l5 5L20 7', x: 'M6 6l12 12M18 6 6 18', mais: 'M12 5v14M5 12h14', arrasta: 'M9 6h.01M15 6h.01M9 12h.01M15 12h.01M9 18h.01M15 18h.01',
    pasta: 'M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z',
    sino: 'M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9M10.3 21a1.9 1.9 0 0 0 3.4 0', bt: 'm7 7 10 10-5 4V3l5 4L7 17',
    caixa: 'M3 7l9-4 9 4v10l-9 4-9-4zM3 7l9 4 9-4M12 11v10', lixo: 'M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3',
    tarefas: 'M3 4h18v14H3zM7 14l3-4 3 2 4-5M8 21h8', setaB: 'M12 4v12M6 10l6 6 6-6M5 20h14', voltar: 'M9 14 4 9l5-5M4 9h11a5 5 0 0 1 0 10h-3',
    doca: 'M3 5h18v10H3zM5 19h14M7 15v4M17 15v4', usuario: 'M12 4a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM4 21c1-4 4.5-6 8-6s7 2 8 6', setaE: 'M15 6l-6 6 6 6', setaD: 'M9 6l6 6-6 6',
  };
  const ic = (k, w) => sv(I[k] || I.eng, w);
  // cor do quadradinho de cada ícone (sem amarelo nem laranja; roxo só para o Tor)
  const COR_IC = {
    eng: '#7c8794', busca: '#7c8794', att: '#1f9d6b', disco: '#64748b', som: '#e0447c', relogio: '#2f7fe0', cadeado: '#475569', reini: '#1f9d6b',
    janela: '#2f7fe0', desl: '#e0434f', wifi: '#2f7fe0', wifi1: '#2f7fe0', wifi2: '#2f7fe0', cel: '#1f9d6b', mic: '#e0447c', balao: '#1f9d6b',
    lua: '#3b5bdb', mouse: '#64748b', tag: '#64748b', escudo: '#2f7fe0', escudo0: '#64748b', play: '#e0447c', ajuste: '#64748b', livro: '#0e9f8e',
    orelha: '#e0447c', aviao: '#0ea5e9', enviar: '#0ea5e9', chave: '#64748b', cartao: '#0ea5e9', globo: '#0ea5e9', tela: '#2f7fe0', paleta: 'multi',
    raio: '#0ea5e9', janelas: '#2f7fe0', brilho: '#0bb5d8', pena: '#1f9d6b', nuvem: '#38a8e8', jornal: '#e0434f', mapa: '#1f9d6b', nota: '#e0447c',
    festa: '#e0447c', imagem: '#0e9f8e', lapis: '#64748b', cerebro: '#e0447c', tendencia: '#1f9d6b', diario: '#0e9f8e', tor: '#7D4698', mascara: '#475569',
    olho: '#475569', mao: '#2f7fe0', ok: '#1f9d6b', x: '#e0434f', mais: '#2f7fe0', pasta: '#38a8e8', sino: '#e0434f', bt: '#2f7fe0', caixa: '#2f7fe0',
    lixo: '#e0434f', tarefas: '#1f9d6b', setaB: '#2f7fe0', voltar: '#64748b', doca: '#2f7fe0', usuario: '#64748b',
  };
  const corIc = (k, forcada) => forcada ? forcada : (COR_IC[k] || '#64748b');
  const estiloIc = (k, forcada) => { const c = corIc(k, forcada); return c === 'multi' ? 'background:conic-gradient(from 210deg,#4fd8ff,#2f7fe0,#e0447c,#e0434f,#1f9d6b,#4fd8ff)' : `--ic-cor:${c}`; };
  const CHEV = (cor = '#4b6470', rot = false) => `<svg class="cfg-chev" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="${cor}" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" style="${rot ? 'transform:rotate(90deg)' : ''}" aria-hidden="true"><path d="m9 6 6 6-6 6"/></svg>`;

  // ---------------------------------------------------------------- peças (iguais às do desenho)
  const tog = (id, on, rot, extra = '') => `<button type="button" class="cfg-tog${on ? ' on' : ''}" role="switch" aria-checked="${on ? 'true' : 'false'}" aria-label="${h(rot)}" data-tog="${id}" ${extra}><i></i></button>`;
  const seg = (id, ops, atual) => `<div class="cfg-seg" role="radiogroup" data-seg="${id}">${ops.map(([v, t]) => `<button type="button" role="radio" aria-checked="${v === atual}" class="${v === atual ? 'on' : ''}" data-v="${h(v)}">${h(t)}</button>`).join('')}</div>`;
  const breve = '<span class="cfg-breve">EM BREVE</span>';
  // linha: { id, ic, t, s, dir (html à direita), chev, exp (html de dentro: vira sanfona), cls, perigo, icCor }
  function linha(o) {
    const aberta = o.exp && P.abertas[o.id];
    const cab = `<div class="cfg-l-cab"${o.exp || o.clique ? ` role="button" tabindex="0" data-abre="${o.id}"` : ''}>
      <span class="cfg-ic${aberta ? ' viva' : ''}" style="${estiloIc(o.ic, o.icCor)}">${ic(o.ic)}</span>
      <span class="cfg-tx"><b>${o.t}</b>${o.s ? `<small>${o.s}</small>` : ''}</span>
      ${o.dir || ''}${o.exp ? CHEV(aberta ? 'var(--cfg-ac)' : '#4b6470', aberta) : o.chev ? CHEV() : ''}</div>`;
    if (!o.exp) return `<div class="cfg-l${o.cls ? ' ' + o.cls : ''}" data-l="${o.id}">${cab}</div>`;
    return `<div class="cfg-l cfg-sanf${aberta ? ' aberta' : ''}${o.cls ? ' ' + o.cls : ''}" data-l="${o.id}">${cab}<div class="cfg-dentro">${aberta ? o.exp : ''}</div></div>`;
  }
  const grupo = (linhas) => `<div class="cfg-grupo">${linhas.filter(Boolean).join('')}</div>`;
  function banner(o) {
    return `<div class="cfg-ban${o.cor ? ' ' + o.cor : ''}"${o.id ? ` data-ban="${o.id}"` : ''}>${o.esq || `<span class="cfg-ban-ic">${ic(o.ic, 26)}</span>`}
      <span class="cfg-tx"><b class="g">${o.t}</b>${o.s ? `<small>${o.s}</small>` : ''}</span>${o.meio || ''}${o.dir || ''}</div>`;
  }
  const bt = (t, a, cls = '') => `<button type="button" class="cfg-bt ${cls}" data-a="${a}">${t}</button>`;
  const nota = (icone, t) => `<div class="cfg-nota">${ic(icone, 14)}<span>${t}</span></div>`;
  const val = (t) => `<span class="cfg-val">${t}</span>`;
  const barra = (pct, w = 90) => `<span class="cfg-barra" style="width:${w}px"><i style="width:${Math.max(0, Math.min(100, pct))}%"></i></span>`;
  // rótulos nas pontas do deslizante (como no macOS: Lenta … Rápida)
  const PONTAS = { mouse: ['Lenta', 'Rápida'], vol: ['Mudo', 'Alto'], bri: ['Escuro', 'Claro'], tom: ['Grave', 'Agudo'], velocidade: ['Devagar', 'Rápido'], filtro: ['Humana', 'Robótica'] };
  function slider(id, rot, v, min, max, txt) {
    const p = ((v - min) / (max - min) * 100).toFixed(1), pt = PONTAS[id];
    return `<label class="cfg-sl"><span class="cfg-sl-t"><span>${rot}</span><span class="cfg-mono" data-slv="${id}">${txt}</span></span>
      <input type="range" min="${min}" max="${max}" value="${v}" data-sl="${id}" style="--p:${p}%">${pt ? `<span class="cfg-sl-pontas" aria-hidden="true"><span>${pt[0]}</span><span>${pt[1]}</span></span>` : ''}</label>`;
  }

  // ---------------------------------------------------------------- controles antigos (fonte da verdade)
  const velho = {
    sw: (id) => { const e = document.getElementById(id); return !!(e && e.classList.contains('on')); },
    toca: (id) => { const e = document.getElementById(id); const r = e && e.closest('.switch-row'); (r || e) && (r || e).click(); },
    v: (id) => { const e = document.getElementById(id); return e ? e.value : ''; },
    muda: (id, v) => { const e = document.getElementById(id); if (!e) return; e.value = v; e.dispatchEvent(new Event('change', { bubbles: true })); },
    ops: (id) => { const e = document.getElementById(id); return e ? [...e.options].map(o => [o.value, o.textContent.trim()]) : []; },
  };
  const try_ = (f, d) => { try { return f(); } catch (_) { return d; } };

  // ---------------------------------------------------------------- janela
  const P = { pag: 'geral', abertas: {}, dados: {}, montada: false, emprestados: [], hist: [], hi: -1 };
  const raiz = document.createElement('div'); raiz.id = 'os-cfg'; raiz.setAttribute('role', 'dialog'); raiz.setAttribute('aria-modal', 'true'); raiz.setAttribute('aria-label', 'Configurações');
  raiz.innerHTML = `<div class="cfg-fundo"></div><section class="cfg-win">
    <nav class="cfg-nav" aria-label="Seções dos ajustes">
      <div class="cfg-semaforo"><button type="button" data-sem="min" aria-label="Minimizar" title="Minimizar"><svg viewBox="0 0 10 10" aria-hidden="true"><path d="M2.4 5h5.2"/></svg></button><button type="button" data-sem="max" aria-label="Maximizar" title="Maximizar"><svg viewBox="0 0 10 10" aria-hidden="true"><path d="M3 3h4v4H3z"/></svg></button><button type="button" data-sem="fechar" class="fechar" aria-label="Fechar" title="Fechar"><svg viewBox="0 0 10 10" aria-hidden="true"><path d="M3 3l4 4M7 3L3 7"/></svg></button></div>
      <div class="cfg-marca">${sv(I.eng, 18)}<span>AJUSTES</span></div>
      <label class="cfg-busca">${sv(I.busca, 14)}<input type="text" placeholder="Buscar" aria-label="Buscar ajuste" autocomplete="off" spellcheck="false"></label>
      <button type="button" class="cfg-eu" data-p="seguranca"><span class="cfg-eu-av"></span><span class="cfg-eu-tx"><b>Você</b><small>Conta local · Athena System</small></span></button>
      <div class="cfg-nav-itens"></div>
    </nav>
    <div class="cfg-main"><button type="button" class="cfg-fecha" aria-label="Fechar as configurações">${sv(I.x, 16)}</button><div class="cfg-pagina"></div></div>
  </section>`;
  document.body.appendChild(raiz);
  const GRUPOS = [
    ['REDE', [['rede', 'Wi‑Fi e Bluetooth', 'wifi']]],
    ['SISTEMA', [['geral', 'Geral', 'eng'], ['aparencia', 'Aparência', 'paleta'], ['papel', 'Papel de parede', 'imagem'], ['barra', 'Barra e Doca', 'doca']]],
    ['ATHENA', [['personalidade', 'Personalidade', 'cerebro'], ['voz', 'Voz', 'mic'], ['ia', 'IA e chaves', 'brilho']]],
    ['MUNDO', [['mundo', 'Mundo e globo', 'globo'], ['midia', 'Música e imagens', 'nota']]],
    ['PRIVACIDADE', [['memoria', 'Memória', 'livro'], ['vpn', 'VPN', 'escudo'], ['privacidade', 'Tor e anônimo', 'tor'], ['seguranca', 'Segurança', 'cadeado']]],
  ];
  const NOME = Object.fromEntries(GRUPOS.flatMap(([g, its]) => its.map(([k, n]) => [k, { n, g }])));
  const PAGS_IC = Object.fromEntries(GRUPOS.flatMap(([, its]) => its.map(([k, , i]) => [k, i])));
  function pintaNav(filtro) {
    const box = $('.cfg-nav-itens', raiz);
    if (filtro) {
      const f = sem(filtro), achou = BUSCA.filter(b => sem(b.t + ' ' + (b.k || '')).includes(f)).slice(0, 14);
      box.innerHTML = `<span class="cfg-nav-g t">Resultados</span>` + (achou.length ? achou.map(b => `<button type="button" class="cfg-nav-i res" data-p="${b.p}" data-l="${b.l || ''}"><span class="cfg-nav-ic" style="${estiloIc(PAGS_IC[b.p])}">${ic(PAGS_IC[b.p], 14)}</span><span class="cfg-res"><b>${h(b.t)}</b><small>${h(NOME[b.p].n)}</small></span></button>`).join('') : '<span class="cfg-nada">Nada com esse nome.</span>');
    } else {
      const SO_OS = ['barra', 'papel'];   // só existem no Athena OS (a área de trabalho nova)
      const grupos = P.sistemaClassico ? GRUPOS.map(([g, its]) => [g, its.filter(([k]) => !SO_OS.includes(k))]) : GRUPOS;
      box.innerHTML = `<span class="cfg-nav-gota" aria-hidden="true"><i></i></span>` + grupos.map(([g, its]) => `<span class="cfg-nav-g" aria-hidden="true"></span>` + its.map(([k, n, i]) => `<button type="button" class="cfg-nav-i${k === P.pag ? ' on' : ''}" data-p="${k}" ${k === P.pag ? 'aria-current="page"' : ''}><span class="cfg-nav-ic" style="${estiloIc(i)}">${ic(i, 14)}</span>${n}</button>`).join('')).join('');
    }
    $$('.cfg-nav-i', box).forEach(b => b.onclick = () => { const l = b.dataset.l; if (l) P.abertas[l] = true; if (filtro) { $('.cfg-busca input', raiz).value = ''; } vai(b.dataset.p, l); });
    requestAnimationFrame(() => moveGota(true));
  }
  const sem = (t) => String(t).toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '');
  const BUSCA = [
    ['geral', 'Atualizar a Athena', 'atu', 'versão nova github chave'], ['geral', 'Armazenamento', 'arm', 'disco espaço gb'], ['geral', 'Volume', 'som', 'som'], ['geral', 'Brilho', 'som', 'tela'],
    ['geral', 'Backup da memória', 'atu', 'cópia'], ['geral', 'Cidade', 'data', 'clima onde moro'], ['geral', 'Teclado', 'data', 'abnt2 idioma'], ['geral', 'Desligar e reiniciar', '', 'energia'],
    ['rede', 'Wi‑Fi', 'outras', 'internet rede senha conectar'], ['rede', 'Bluetooth', 'bt', 'fone caixa de som mouse teclado controle parear'],
    ['geral', 'Guardar tudo no pendrive', 'pend', 'persistência pendrive salvar gravar não perder'], ['geral', 'Segurança do sistema', 'seg', 'atualizações de segurança debian correções unattended'], ['geral', 'Programas instalados', 'prog', 'desinstalar remover apagar programa opera discord steam'],
    ['geral', 'Notificações dos apps', 'noti', 'não perturbe avisos discord telegram'], ['geral', 'Energia e tampa', 'ene', 'suspender dormir tampa notebook'],
    ['aparencia', 'Mouse e touchpad', 'mouse', 'ponteiro setinha cursor velocidade sensibilidade tamanho cor aparência touchpad'], ['geral', 'Gerenciador de tarefas', 'tar', 'processos travado lento memória processador forçar fechar ctrl shift esc'], ['rede', 'Rede escondida', 'outras', ''], ['rede', 'Celular roteando', 'usb', 'cabo usb'],
    ['personalidade', 'Modo Bom, Médio e Evil', '', 'personalidade jeito'], ['personalidade', 'Quanto ela puxa conversa', 'puxa', 'tagarela quieta'], ['personalidade', 'Horário de silêncio', 'sil', 'noite'],
    ['personalidade', 'Assuntos que ela pode puxar', 'assu', ''], ['personalidade', 'Gerente', '', 'entender pedidos'],
    ['voz', 'Voz da Athena', 'vozes', 'trocar voz thalita francisca'], ['voz', 'Tom, velocidade e Filtro IA', 'tom', ''], ['voz', 'Ler as respostas em voz alta', '', 'falar'], ['voz', 'Enviar sozinho', '', 'microfone'],
    ['ia', 'Chaves de IA', '', 'groq gemini openrouter provedor modelo'], ['ia', 'Adicionar provedor', '', 'chave'],
    ['aparencia', 'Estilo dos cartões', 'cart', ''], ['aparencia', 'Centro da tela', 'centro', 'esfera'], ['aparencia', 'Posição da barra', '', 'dock em cima embaixo'], ['aparencia', 'Tamanho da interface', 'tam', 'zoom escala letra maior menor resolução tela'], ['aparencia', 'Janelas dos apps', 'jan', 'flutuantes tela cheia soltas maximizar'], ['aparencia', 'Efeitos das janelas', 'efe', 'cantos redondos animações sombra compositor'], ['aparencia', 'Cor de destaque', 'cor', 'tema'],
    ['papel', 'Papel de parede', '', 'fundo wallpaper imagem foto área de trabalho tela de fundo'], ['papel', 'Usar uma imagem minha', '', 'foto própria wallpaper fundo personalizado'],
    ['aparencia', 'Fluidez das animações', 'flu', 'fps hz'], ['aparencia', 'Modo leve', '', 'desempenho bateria'], ['aparencia', 'Descanso de tela', 'desc', 'protetor'],
    ['mundo', 'Clima e alerta de chuva', 'clima', 'cidade'], ['mundo', 'Notícias', 'noti', 'briefing'], ['mundo', 'Globo e Cérebro Athena', 'globo', 'narração'], ['mundo', 'Voos ao vivo', 'voos', 'avião'], ['mundo', 'GPS e mapa offline', 'gps', 'localização'],
    ['midia', 'Tocar músicas no', 'onde', 'youtube spotify'], ['midia', 'Protocolo festa', 'festa', ''], ['midia', 'Gerador de imagens', 'ger', 'flux'], ['midia', 'Edição de fotos', 'edi', ''],
    ['memoria', 'Memória', 'det', 'detalhes o que ela sabe'], ['memoria', 'Ensinar algo', '', 'lembrar'], ['memoria', 'Apagar tudo', '', 'memória'], ['memoria', 'Exportar a memória', '', ''],
    ['vpn', 'VPN', '', 'proton wireguard ip vazamento trava kill switch esconder ip'], ['vpn', 'Teste de vazamento', 'teste', 'dns ipv6 webrtc vazar ip'],
    ['vpn', 'Wi‑Fi com página de login', 'portal', 'hotel aeroporto shopping liberar'], ['vpn', 'Rede de casa (impressora, TV)', 'lan', 'rede local'],
    ['privacidade', 'Modo Tor', 'tor', 'onion'], ['privacidade', 'Modo anônimo', '', 'privado'], ['privacidade', 'Cérebro do modo anônimo', 'anoncer', ''],
    ['barra', 'Estilo da barra', '', 'athena macos doca windows'], ['barra', 'Tamanho da barra', '', 'ícones grande pequeno'], ['barra', 'Ocultar a doca', '', 'esconder automaticamente'], ['barra', 'Ampliar ícones da doca', '', 'zoom lupa'],
    ['aparencia', 'Tema claro ou escuro', '', 'modo noturno escuro claro automático'], ['aparencia', 'Vidro', '', 'translúcido tonalizado transparência'], ['aparencia', 'Material do vidro', '', 'líquido fosco jateado cristal lapidado vidro grosso'], ['aparencia', 'Estilo dos ícones', '', 'colorido linha'],
    ['seguranca', 'Protocolo Guardiã', '', 'vírus verificar'], ['seguranca', 'Senha do sistema', '', 'trocar senha bloqueio'], ['seguranca', 'Pedir senha ao ligar', '', ''], ['seguranca', 'O que a Athena pode fazer sozinha', 'pode', 'permissões'],
  ].map(([p, t, l, k]) => ({ p, t, l, k }));

  let aberta = false;
  function abrir(pag) {
    const voltaDoMin = P.min && !(pag && NOME[pag] && pag !== P.pag);
    if (pag && NOME[pag]) P.pag = pag;
    if (!aberta) {
      aberta = true; raiz.classList.add('on');
      animaJanela(true, voltaDoMin);
      window.dispatchEvent(new CustomEvent('athena:os-overlay', { detail: true }));
      // a janela cobre a esfera: depois que ela aparece, a esfera descansa (o PC não desenha o que não se vê)
      clearTimeout(P.zz); P.zz = setTimeout(() => {
        if (aberta && typeof athenaSphere !== 'undefined' && document.getElementById('orb-canvas').style.visibility !== 'hidden') { athenaSphere.sleep(true); P.dormiu = true; }
      }, 260);
    }
    aplicaTema(); usuario();
    pintaNav('');
    // voltando de minimizada: a mesma página, rolada no mesmo ponto
    const rolagem = voltaDoMin ? P.rolagemMin || 0 : 0;
    P.min = false;
    Promise.resolve(vai(P.pag)).then(() => { if (rolagem) $('.cfg-pagina', raiz).scrollTop = rolagem; });
    setTimeout(() => { const b = $('.cfg-busca input', raiz); b && b.focus({ preventScroll: true }); }, 60);
  }
  // ---------------------------------------------------------------- movimento (molas do 30_movimento.js)
  const MV = window.Movimento;
  let animsJanela = [];
  function animaJanela(entrando, minimizar) {
    if (!MV) return false;
    animsJanela.forEach(a => a && a.cancel()); animsJanela = [];
    const win = $('.cfg-win', raiz), fundo = $('.cfg-fundo', raiz);
    win.style.transformOrigin = minimizar ? '50% 100%' : '50% 46%';
    if (minimizar) {
      // minimizar: a janela afunda para a barra (estreita mais embaixo que em cima, como sendo puxada) e some lá;
      // ao voltar, faz o caminho de volta. Só transform e opacity.
      const ida = [
        { transform: 'none', opacity: 1 },
        { transform: 'translateY(4%) scale(.78, .62)', opacity: 1, offset: 0.42 },
        { transform: 'translateY(10%) scale(.2, .1)', opacity: 0.35, offset: 0.86 },
        { transform: 'translateY(12%) scale(.08, .04)', opacity: 0 },
      ];
      const k = entrando ? [...ida].reverse().map((q, i, arr) => ({ ...q, offset: q.offset == null ? undefined : 1 - q.offset })) : ida;
      const fim = MV.animar(win, k, { ms: entrando ? 480 : 460, curva: entrando ? 'cubic-bezier(.2, .9, .25, 1)' : 'cubic-bezier(.45, .05, .55, .95)', preencher: entrando ? 'backwards' : 'forwards' });
      animsJanela = [fim, MV.animar(fundo, entrando ? [{ opacity: 0 }, { opacity: 1 }] : [{ opacity: 1 }, { opacity: 0 }], { ms: 300, preencher: entrando ? 'backwards' : 'forwards' })];
      if (!entrando && fim) {
        const minhas = animsJanela;
        fim.finished.then(() => { if (!aberta && animsJanela === minhas) { raiz.classList.remove('on'); minhas.forEach(a => a && a.cancel()); animsJanela = []; } }, () => {});
      }
      return !!fim;
    }
    if (entrando) {
      animsJanela = [
        MV.animar(win, [{ transform: 'translateY(16px) scale(.93)' }, { transform: 'none' }], { mola: 'viva' }),
        MV.animar(win, [{ opacity: 0 }, { opacity: 1 }], { ms: 190, curva: 'cubic-bezier(.2, 0, 0, 1)' }),
        MV.animar(fundo, [{ opacity: 0 }, { opacity: 1 }], { ms: 260, curva: 'cubic-bezier(.2, 0, 0, 1)' }),
      ];
      // a barra lateral e o conteúdo chegam um tiquinho depois da janela (profundidade)
      animsJanela.push(MV.animar($('.cfg-nav', raiz), [{ transform: 'translateX(-10px)', opacity: 0.4 }, { transform: 'none', opacity: 1 }], { mola: 'viva', atraso: 20, preencher: 'backwards' }));
      return true;
    }
    const o = { mola: 'sai', preencher: 'forwards' };
    const fim = MV.animar(win, [{ transform: 'none', opacity: 1 }, { transform: 'translateY(8px) scale(.96)', opacity: 0 }], o);
    animsJanela = [fim, MV.animar(fundo, [{ opacity: 1 }, { opacity: 0 }], o)];
    const minhas = animsJanela;
    fim.finished.then(() => { if (!aberta && animsJanela === minhas) { raiz.classList.remove('on'); minhas.forEach(a => a.cancel()); animsJanela = []; } }, () => {});
    return true;
  }
  // gota da barra lateral: um único destaque que escorrega até o item escolhido (e estica no caminho)
  function moveGota(semAnim) {
    const box = $('.cfg-nav-itens', raiz), g = $('.cfg-nav-gota', box);
    if (!g) return;
    const b = $('.cfg-nav-i.on', box);
    if (!b) { g.style.opacity = '0'; return; }
    const y = b.offsetTop, antes = g._y;
    g.style.height = b.offsetHeight + 'px'; g.style.opacity = '1';
    if (semAnim || antes == null || !MV) { g.style.transition = 'none'; g.style.transform = `translateY(${y}px)`; void g.offsetWidth; g.style.transition = ''; }
    else {
      g.style.transform = `translateY(${y}px)`;
      const d = Math.abs(y - antes);
      if (d > 2) MV.animar(g.firstElementChild, [{ transform: 'scale(1, 1)' }, { transform: `scale(.96, ${1 + Math.min(0.35, d / 400)})`, offset: 0.35 }, { transform: 'scale(1, 1)' }], { mola: 'suave' });
    }
    g._y = y;
  }
  // continuidade entre redesenhos: as chaves deslizam, a gota dos segmentos escorrega e a sanfona abre macia,
  // mesmo quando a página inteira é redesenhada depois de salvar
  function fotografa(box) {
    const f = { tog: {}, seg: {}, abertas: new Set() };
    $$('[data-tog]', box).forEach(t => { const i = t.querySelector('i'); f.tog[t.dataset.tog] = i ? i.getBoundingClientRect().left - t.getBoundingClientRect().left : 0; });
    $$('[data-seg]', box).forEach(sg => { const g = sg.querySelector('.cfg-seg-gota'); if (g) { const r = g.getBoundingClientRect(), q = sg.getBoundingClientRect(); f.seg[sg.dataset.seg] = { x: r.left - q.left, w: r.width }; } });
    $$('.cfg-sanf.aberta', box).forEach(sf => f.abertas.add(sf.dataset.l || ''));
    return f;
  }
  function gotasSeg(box, f) {
    $$('.cfg-seg', box).forEach(sg => {
      let g = sg.querySelector(':scope > .cfg-seg-gota');
      if (!g) { g = document.createElement('i'); g.className = 'cfg-seg-gota'; g.setAttribute('aria-hidden', 'true'); sg.prepend(g); }
      const b = sg.querySelector('button.on');
      if (!b) { g.style.opacity = '0'; return; }
      g.style.opacity = '1';
      const x = b.offsetLeft, w = b.offsetWidth;
      const antes = f && f.seg[sg.dataset.seg];
      g.style.width = w + 'px';
      g.style.transition = 'none'; g.style.transform = `translateX(${x}px)`; void g.offsetWidth; g.style.transition = '';
      if (antes && MV && Math.abs(antes.x - x) > 1) MV.animar(g, [{ transform: `translateX(${antes.x}px) scaleX(${(antes.w / w).toFixed(3)})` }, { transform: `translateX(${x}px)` }], { mola: 'viva' });
    });
  }
  function continua(box, f) {
    gotasSeg(box, f);
    if (!f || !MV) return;
    $$('[data-tog]', box).forEach(t => {
      const i = t.querySelector('i'), antes = f.tog[t.dataset.tog];
      if (!i || antes == null) return;
      const agora = i.getBoundingClientRect().left - t.getBoundingClientRect().left;
      if (Math.abs(agora - antes) < 1) return;
      const fim = getComputedStyle(i).transform;
      MV.animar(i, [{ transform: `translateX(${antes - agora}px) ${fim === 'none' ? '' : fim}` }, { transform: fim === 'none' ? 'none' : fim }], { mola: 'quica' });
      MV.animar(t, [{ opacity: 0 }, { opacity: 1 }], { ms: 220, curva: 'linear', pseudo: '::before' });
    });
    $$('.cfg-sanf.aberta', box).forEach(sf => {
      if (f.abertas.has(sf.dataset.l || '')) return;
      const d = sf.querySelector('.cfg-dentro'), ch = sf.querySelector('.cfg-chev');
      if (d) MV.animar(d, [{ opacity: 0, transform: 'translateY(-8px)' }, { opacity: 1, transform: 'none' }], { mola: 'viva' });
      if (ch) { const t = getComputedStyle(ch).transform; if (t !== 'none') MV.animar(ch, [{ transform: 'none' }, { transform: t }], { mola: 'viva' }); }
    });
  }
  function minimizar() {
    if (!aberta) return;
    P.min = true;
    P.rolagemMin = $('.cfg-pagina', raiz).scrollTop;
    fechar(true);
  }
  function fechar(minimizando) {
    if (!aberta) return;
    if (minimizando !== true) P.min = false;
    clearTimeout(P.zz); if (P.dormiu && typeof athenaSphere !== 'undefined') { athenaSphere.sleep(false); P.dormiu = false; }
    aberta = false; devolve();
    if (!animaJanela(false, minimizando === true)) raiz.classList.remove('on');
    if (P.btLista) { P.btLista.parar(); P.btLista = null; }
    clearInterval(P.tick); P.tick = 0;
    window.dispatchEvent(new CustomEvent('athena:os-overlay', { detail: false }));
  }
  $('.cfg-fecha', raiz).onclick = fechar;
  $$('[data-sem]', raiz).forEach(b => b.onclick = () => {
    const s = b.dataset.sem;
    if (s === 'max') {
      const cheia = raiz.classList.toggle('cheia');
      b.setAttribute('aria-label', cheia ? 'Restaurar' : 'Maximizar'); b.title = cheia ? 'Restaurar' : 'Maximizar';
    } else if (s === 'min') minimizar();
    else fechar();
  });
  $('.cfg-eu', raiz).onclick = () => vai('seguranca');
  // o tema das Configurações acompanha o do sistema (claro, escuro ou automático pelo horário)
  async function aplicaTema(p) {
    if (!p) { const r = await api('/api/os/shell/prefs'); p = r && r.ok !== false ? r : { tema: 'claro' }; }
    P.shell = p;
    const sys = p.variante === 'system';
    if (sys !== !!P.sistemaClassico) { P.sistemaClassico = sys; if (aberta) pintaNav(''); }
    const h = new Date().getHours();
    const escuro = p.tema === 'escuro' || (p.tema === 'auto' && (h < 6 || h >= 18));
    // trocar de tema com a janela aberta: fade cruzado do compositor (View Transitions), sem piscar
    const trocou = aberta && raiz.classList.contains('escuro') !== escuro && (raiz.classList.contains('claro') || raiz.classList.contains('escuro'));
    const aplica = () => { raiz.classList.toggle('escuro', escuro); raiz.classList.toggle('claro', !escuro); };
    if (trocou && MV) MV.transicao(aplica); else aplica();
    // vidro líquido: a janela vira uma lente sobre a Athena (refração nas bordas, desfoque no meio).
    // Desliga no modo leve e quando o Senhor desliga a refração.
    const liq = p.liquido !== false && !document.body.classList.contains('lite') && typeof VidroLiquido !== 'undefined';
    raiz.classList.toggle('liq', liq);
    raiz.classList.toggle('ton', p.vidro === 'tonalizado');
    const win = $('.cfg-win', raiz);
    const mat = ['fosco', 'cristal'].includes(p.material) ? p.material : 'liquido';
    raiz.dataset.material = mat;
    const desf = p.vidro === 'tonalizado' ? 34 : mat === 'fosco' ? 40 : mat === 'cristal' ? 28 : 22;
    if (liq) VidroLiquido.aplicar(win, { desfoque: desf, saturacao: 1.5, brilho: escuro ? 0.92 : 1.03, borda: 34, forca: mat === 'liquido' ? 44 : 26, cromatica: mat === 'liquido' ? 0.08 : 0.04 });
    else if (typeof VidroLiquido !== 'undefined' && VidroLiquido._ligados.has(win)) VidroLiquido._ligados.get(win).soltar();
  }
  async function usuario() {
    if (P.usuario) return;
    const r = await api('/api/os/shell/sistema');
    P.usuario = (r && (r.nome_usuario || r.usuario)) || 'Você';
    P.sistema = r;
    $('.cfg-eu-av', raiz).textContent = P.usuario.charAt(0).toUpperCase();
    $('.cfg-eu b', raiz).textContent = P.usuario;
  }
  $('.cfg-fundo', raiz).onclick = fechar;
  document.addEventListener('keydown', (e) => {   // Esc fecha mesmo com o foco fora da janela
    if (aberta && e.key === 'Escape' && !raiz.contains(document.activeElement)) { e.stopPropagation(); fechar(); }
  }, true);
  raiz.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') { e.stopPropagation(); fechar(); return; }
    if (e.key === 'Tab') {        // o foco não sai da janela (é um diálogo)
      const f = $$('button:not([disabled]), input:not([disabled]), select, [tabindex="0"]', $('.cfg-win', raiz)).filter(x => x.offsetParent !== null);
      if (!f.length) return;
      const i = f.indexOf(document.activeElement);
      if (e.shiftKey && (i <= 0)) { e.preventDefault(); f[f.length - 1].focus(); }
      else if (!e.shiftKey && (i === f.length - 1 || i < 0)) { e.preventDefault(); f[0].focus(); }
    }
  });
  $('.cfg-busca input', raiz).addEventListener('input', (e) => pintaNav(e.target.value.trim()));
  $('.cfg-busca input', raiz).addEventListener('keydown', (e) => { if (e.key === 'Enter') { const b = $('.cfg-nav-i', raiz); b && b.click(); } });

  // empresta um pedaço da gaveta antiga (ex.: o mapa offline) e devolve ao fechar/trocar de página
  function empresta(id, onde) {
    const e = document.getElementById(id); if (!e || !onde) return;
    if (!P.emprestados.find(x => x.e === e)) P.emprestados.push({ e, pai: e.parentNode, prox: e.nextSibling });
    onde.appendChild(e);
  }
  function devolve() { P.emprestados.forEach(({ e, pai, prox }) => { try { pai.insertBefore(e, prox); } catch (_) {} }); P.emprestados = []; }

  async function vai(pag, linhaId, doHistorico) {
    if (!doHistorico && P.hist[P.hi] !== pag) { P.hist = P.hist.slice(0, P.hi + 1); P.hist.push(pag); P.hi = P.hist.length - 1; }
    devolve(); clearInterval(P.tick); P.tick = 0;
    if (P.btLista) { P.btLista.parar(); P.btLista = null; }
    const mudou = pag !== P.pag; P.pag = pag;
    if (mudou || !P.abertas.__pag || P.abertas.__pag !== pag) P.abertas = { __pag: pag, ...(PAGS[pag].abertas || {}) };
    if (linhaId) P.abertas[linhaId] = true;
    $$('.cfg-nav-i', raiz).forEach(b => { const on = b.dataset.p === pag && !b.classList.contains('res'); b.classList.toggle('on', on); on ? b.setAttribute('aria-current', 'page') : b.removeAttribute('aria-current'); });
    moveGota();
    const pg = PAGS[pag];
    if (pg.carrega) { try { await pg.carrega(); } catch (_) {} }
    if (P.pag !== pag) return;   // o Senhor já foi para outra página enquanto esta carregava
    pinta(true);
    // a página nova chega com mola: pela barra lateral sobe um pouco; voltar/avançar desliza para o lado
    if (MV && mudou) {
      const box = $('.cfg-pagina', raiz), dx = doHistorico ? (P.hi < P.ultimoHi ? -34 : 34) : 0;
      MV.animar($('.cfg-cab h1', box), [{ transform: `translateX(${dx * 0.5}px)`, opacity: 0 }, { transform: 'none', opacity: 1 }], { mola: 'viva' });
      MV.escalonar([...box.querySelectorAll('.cfg-corpo > *')].slice(0, 8), [{ transform: `translate(${dx}px, ${dx ? 0 : 12}px)`, opacity: 0.3 }, { transform: 'none', opacity: 1 }], { mola: 'viva', passo: 20, max: 120 });
    }
    P.ultimoHi = P.hi;
    $('.cfg-pagina', raiz).scrollTop = 0;
    if (linhaId) { const l = $(`[data-l="${linhaId}"]`, raiz); l && l.scrollIntoView({ block: 'nearest' }); l && l.classList.add('cfg-pisca'); setTimeout(() => l && l.classList.remove('cfg-pisca'), 1200); }
    if (pg.tick) P.tick = setInterval(async () => { if (aberta && P.pag === pag) { const mudouAlgo = await pg.tick(); if (mudouAlgo) pinta(); } }, pg.tickMs || 1500);
  }
  // o cabeçalho encolhe ao rolar a página (o vidro fica mais baixo e o título menor, revelando mais conteúdo);
  // volta assim que o Senhor rola para o topo. Só transform/opacity: a altura de verdade não muda (nada pula).
  const CAB_COMPACTO = 46;
  function medirCab(box) {
    const cab = box.querySelector('.cfg-cab');
    if (!cab) return;
    const H = cab.offsetHeight || 60;
    cab.style.setProperty('--cab-k', (Math.min(1, CAB_COMPACTO / H)).toFixed(3));
    cab.style.setProperty('--cab-dy', ((CAB_COMPACTO - H) / 2).toFixed(1) + 'px');
    cab.classList.toggle('compacto', box.scrollTop > 12);
    if (!box._cabOuvindo) {
      box._cabOuvindo = true;
      box.addEventListener('scroll', () => { const c = box.querySelector('.cfg-cab'); if (c) c.classList.toggle('compacto', box.scrollTop > 12); }, { passive: true });
    }
  }
  function pinta(paginaNova) {
    const pg = PAGS[P.pag], nm = NOME[P.pag];
    const foco = document.activeElement && raiz.contains(document.activeElement) ? (document.activeElement.dataset.foco || '') : '';
    devolve();
    const box = $('.cfg-pagina', raiz), rolagem = box.scrollTop;
    const foto = paginaNova === true ? null : fotografa(box);
    box.innerHTML = `<header class="cfg-cab"><span class="cfg-hist"><button type="button" data-hist="-1" aria-label="Voltar" ${P.hi > 0 ? '' : 'disabled'}>${ic('setaE', 16)}</button><button type="button" data-hist="1" aria-label="Avançar" ${P.hi < P.hist.length - 1 ? '' : 'disabled'}>${ic('setaD', 16)}</button></span><div><span class="cfg-crumb">AJUSTES // ${nm.g}</span><h1>${pg.titulo || nm.n}</h1><span class="cfg-sub">${pg.sub}</span></div>${pg.cabDir ? pg.cabDir() : ''}</header>
      <div class="cfg-corpo">${pg.corpo()}</div>${pg.nota ? pg.nota() : ''}`;
    box.scrollTop = rolagem;
    liga(box); pg.liga && pg.liga(box);
    continua(box, foto);
    $$('[data-hist]', box).forEach(b => b.onclick = () => { const i = P.hi + +b.dataset.hist; if (i < 0 || i >= P.hist.length) return; P.hi = i; vai(P.hist[i], null, true); });
    medirCab(box);
    if (foco) { const f = box.querySelector(`[data-foco="${foco}"]`); f && f.focus(); }
  }
  // sanfonas, botões de ligar e segmentos: comportamentos comuns
  function liga(box) {
    $$('[data-abre]', box).forEach(c => {
      const go = (e) => {
        if (e.target.closest('button, input, select, a, label, .cfg-seg, .cfg-sw')) return;
        const id = c.dataset.abre, pg = PAGS[P.pag];
        if (pg.clique && pg.clique[id]) { pg.clique[id](); return; }
        const ja = !!P.abertas[id];
        Object.keys(P.abertas).forEach(k => { if (k !== '__pag') P.abertas[k] = false; });   // uma aberta por vez
        P.abertas[id] = !ja; pinta();
      };
      c.onclick = go; c.onkeydown = (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); go(e); } };
    });
    $$('[data-sl]', box).forEach(r => r.addEventListener('input', () => {
      r.style.setProperty('--p', ((r.value - r.min) / (r.max - r.min) * 100).toFixed(1) + '%');
    }));
  }
  let salvoT = 0;
  function salvo() {
    const s = $('.cfg-salvo', raiz); if (!s) return;
    s.classList.add('on'); clearTimeout(salvoT); salvoT = setTimeout(() => s.classList.remove('on'), 1800);
  }
  const quando = (iso) => {
    if (!iso) return '';
    const d = new Date(typeof iso === 'number' ? iso * 1000 : iso); if (isNaN(d)) return '';
    const hoje = new Date(), ontem = new Date(Date.now() - 864e5), hh = d.toTimeString().slice(0, 5);
    if (d.toDateString() === hoje.toDateString()) return 'hoje às ' + hh;
    if (d.toDateString() === ontem.toDateString()) return 'ontem às ' + hh;
    return d.toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' }) + ' às ' + hh;
  };
  const avisa = (t, erro) => { try { logLine(erro ? 'err' : 'warn', t); } catch (_) {} };

  // ---------------------------------------------------------------- linhas novas (fase 6) do Geral
  const mb = (m) => m == null ? '' : m >= 1024 ? (m / 1024).toFixed(1).replace('.', ',') + ' GB' : m + ' MB';
  function linhaPendrive() {
    const d = P.dados.pd || {};
    if (!d.ok || !d.ao_vivo) return '';
    const T = 'Guardar tudo no pendrive';
    if (d.persistente) return linha({ id: 'pend', ic: 'disco', t: T, s: 'ligado: Wi‑Fi, VPN, memória da Athena, programas e atualizações ficam gravados no pendrive', dir: val('Ligado') });
    if (d.pronto || d.ja_tem) return linha({ id: 'pend', ic: 'disco', t: T, s: 'pronto no pendrive: reinicie para começar a guardar tudo', dir: bt(ic('reini', 16) + 'Reiniciar agora', 'reiniciar', 'prim') });
    if (!d.pendrive) return linha({ id: 'pend', ic: 'disco', t: T, s: h(d.motivo || 'não dá neste pendrive') });
    if (d.rodando) return linha({ id: 'pend', ic: 'disco', t: T, s: h(d.texto || 'Preparando…'), dir: `<span class="cfg-prog"><i style="transform:scaleX(${(d.progresso || 0) / 100})"></i></span>` });
    const livre = d.livre_gb || 0;
    if (livre < 1.1) return linha({ id: 'pend', ic: 'disco', t: T, s: 'não sobrou espaço vazio no pendrive (precisa de pelo menos 1 GB depois do sistema)' });
    const ops = [4, 8, 16, 32, 64, 128].filter(g => g < livre - 0.5).map(g => [String(g * 1024), g + ' GB']).slice(-3);
    ops.push(['tudo', `Tudo (${String(livre).replace('.', ',')} GB)`]);
    return linha({ id: 'pend', ic: 'disco', t: T, s: `hoje tudo some ao desligar · ${h(d.modelo || 'pendrive')} tem ${String(livre).replace('.', ',')} GB vazios`, dir: val('Desligado'), exp: `
      <div class="cfg-ajuda">Liga a <b>persistência</b>: a partir do próximo boot, o que muda fica gravado no pendrive — Wi‑Fi, VPN, memória da Athena, programas instalados e atualizações. <b>Nada é apagado</b>: usa só o espaço vazio depois do sistema.</div>
      <div class="cfg-campo"><span class="cfg-campo-t">Quanto do pendrive usar</span>${seg('pd-tam', ops, ops.some(o => o[0] === P.dados.pdTam) ? P.dados.pdTam : 'tudo')}</div>
      <div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Ligar a persistência</b><small>leva menos de um minuto · depois é só reiniciar</small></span>${bt('Ligar', 'pd-criar', 'prim')}</div>
      ${d.erro ? `<div class="cfg-erro">${h(d.erro)}</div>` : ''}` });
  }
  function linhaSeg() {
    const d = P.dados.seg || {};
    if (!d.ok) return '';
    const contando = d.pendentes == null && !d.ao_vivo;
    const pend = (d.pendentes || []).length;
    let s = d.ao_vivo ? 'no pendrive não precisa: cada ISO novo já vem em dia' : d.auto ? 'as correções do Debian e do Chrome entram sozinhas' : 'desligado: o Senhor instala quando quiser';
    if (d.ultima && !d.ao_vivo) s += ' · última vez ' + quando(d.ultima);
    const dir = val(d.ao_vivo ? 'No pendrive' : d.rodando ? 'Instalando…' : d.reiniciar ? 'Reiniciar' : contando ? 'Conferindo…' : pend ? `${pend} pendente${pend > 1 ? 's' : ''}` : 'Em dia');
    const prog = d.rodando ? `<div class="cfg-campo"><span class="cfg-campo-t">${h(d.texto || 'Instalando…')}</span><span class="cfg-prog"><i style="transform:scaleX(${(d.progresso || 0) / 100})"></i></span></div>` : '';
    const exp = d.ao_vivo ? '<div class="cfg-ajuda">Rodando do pendrive, nada fica gravado: as correções entram quando o Senhor instala o Athena System no SSD (ou baixa um ISO novo).</div>' : `
      <div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Instalar as correções de segurança sozinho</b><small>uma vez por dia, só na tomada · nada muda de jeito, só fecha brechas</small></span>${tog('seg-auto', d.auto, 'Instalar correções sozinho')}</div>
      ${prog}
      <div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">${contando ? 'Conferindo se há correções…' : pend ? `${pend} correç${pend > 1 ? 'ões' : 'ão'} esperando` : 'Nenhuma correção esperando'}</b><small>${contando ? 'leva uns segundos' : pend ? h(d.pendentes.slice(0, 6).join(', ')) + (pend > 6 ? '…' : '') : 'o sistema está em dia'}</small></span>${d.rodando ? '' : bt(pend ? 'Instalar agora' : 'Procurar agora', 'seg-agora', pend ? 'prim' : '')}</div>
      ${d.reiniciar ? `<div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Falta reiniciar</b><small>algumas correções (como a do kernel) só valem depois de reiniciar</small></span>${bt('Reiniciar agora', 'seg-rein')}</div>` : ''}
      ${d.erro ? `<div class="cfg-erro">${h(d.erro)}</div>` : ''}`;
    return linha({ id: 'seg', ic: 'escudo', t: 'Segurança do sistema', s, dir, exp });
  }
  function linhaProg() {
    const d = P.dados.prog || {};
    if (!d.ok) return '';
    const l = d.lista || [];
    const itens = l.map(p => `<div class="cfg-prog-l"><span class="cfg-prog-ic">${p.app ? `<img src="/api/os/icone?id=${encodeURIComponent(p.app)}" alt="" draggable="false" loading="lazy" data-ini="${h(p.nome.charAt(0).toUpperCase())}">` : h(p.nome.charAt(0).toUpperCase())}</span>
        <span class="cfg-tx"><b class="m">${h(p.nome)}</b><small>${[p.mb ? mb(p.mb) : '', p.tipo === 'flatpak' ? 'Flatpak' : p.tipo === 'local' ? 'atalho do usuário' : '', p.detalhe ? h(p.detalhe) : ''].filter(Boolean).join(' · ')}</small></span>
        <button type="button" class="cfg-bt perigo" data-a="prog-tira" data-id="${h(p.id)}">${ic('lixo', 16)}Desinstalar</button></div>`).join('');
    return linha({ id: 'prog', ic: 'caixa', t: 'Programas instalados', s: l.length ? `${l.length} programa${l.length > 1 ? 's' : ''} que o Senhor instalou · os do sistema ficam protegidos` : 'nenhum programa instalado pelo Senhor ainda',
      dir: val(String(l.length)), exp: (itens || '<div class="cfg-ajuda">Quando o Senhor instalar um programa (Opera, Discord, Steam…), ele aparece aqui e na grade.</div>') + '<div class="cfg-ajuda">Também dá na grade: botão direito no programa → Desinstalar.</div>' });
  }
  function linhaNoti() {
    const d = P.dados.noti || {};
    if (!d.ok) return '';
    const n = (d.lista || []).length;
    return linha({ id: 'noti', ic: 'sino', t: 'Notificações dos apps', s: d.tem ? (d.pausado ? 'não perturbe ligado: os avisos esperam' : 'Discord, Telegram, Firefox… aparecem no canto de cima') : 'chegam com a próxima versão do sistema',
      dir: d.pausado ? val('Não perturbe') : '', exp: d.tem ? `
      <div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Não perturbe</b><small>os avisos dos apps ficam guardados e aparecem quando o Senhor desligar</small></span>${tog('np', d.pausado, 'Não perturbe')}</div>
      <div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Histórico</b><small>${n ? n + ' aviso' + (n > 1 ? 's' : '') + ' guardado' + (n > 1 ? 's' : '') + ' · aparece no painel rápido' : 'vazio'}</small></span>${n ? bt('Limpar', 'np-limpa') : ''}</div>
      <div class="cfg-ajuda">O texto dos avisos fica só neste PC: não vai para a conversa nem para a IA.</div>` : '<div class="cfg-ajuda">Atualize o sistema (ISO novo) para os avisos dos apps aparecerem com a cara da Athena.</div>' });
  }
  function linhaEne() {
    const d = P.dados.ene || {};
    if (!d.ok) return '';
    const T = { suspender: 'Suspender', bloquear: 'Só bloquear', nada: 'Nada' };
    return linha({ id: 'ene', ic: 'lua', t: 'Energia e tampa', s: d.notebook ? `ao fechar a tampa: ${T[d.tampa] ? T[d.tampa].toLowerCase() : 'suspender'} · suspender bloqueia antes` : 'suspender: o PC dorme e volta onde parou', dir: d.notebook ? val(T[d.tampa] || 'Suspender') : '', exp: `
      ${d.notebook ? `<div class="cfg-campo"><span class="cfg-campo-t">Ao fechar a tampa do notebook</span>${seg('tampa', [['suspender', 'Suspender'], ['bloquear', 'Só bloquear'], ['nada', 'Nada']], d.tampa || 'suspender')}</div>` : ''}
      <div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Suspender agora</b><small>gasta quase nada de bateria; ao voltar, pede a senha (se houver)</small></span>${bt(ic('lua', 16) + 'Suspender', 'suspender')}</div>` });
  }

  const corAtual = () => (getComputedStyle(document.documentElement).getPropertyValue('--accent').trim() || '#4fd8ff').slice(0, 7);
  const Cursor = (() => {
    let el = null, ultimo = '', t = 0;
    function aplica() {
      const m = try_(() => AthenaOS.estado.mouse, null);
      if (!m || m.cor !== 'sistema') { if (el) { el.textContent = ''; } ultimo = ''; return; }
      const cor = corAtual(), px = Math.round(24 * ({ pequena: 0.75, grande: 1.4 }[m.tam] || 1));
      const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${px}" height="${px}" viewBox="0 0 24 24"><path d="M2 1.5v17.2l4.6-4.4 3.1 7.2 3.4-1.4-3.1-7h6.4z" fill="${cor}" stroke="#020508" stroke-width="1.4" stroke-linejoin="round"/></svg>`;
      const url = `url("data:image/svg+xml,${encodeURIComponent(svg)}") ${Math.round(px * 0.09)} ${Math.round(px * 0.07)}, default`;
      if (!el) { el = document.createElement('style'); el.id = 'athena-cursor'; document.head.appendChild(el); }
      el.textContent = `html{cursor:${url}}input,textarea,[contenteditable="true"]{cursor:text}`;
      if (cor !== ultimo) {   // os outros programas do Linux também (o athena-mouse gera a setinha nessa cor)
        ultimo = cor; clearTimeout(t);
        t = setTimeout(() => api('/api/os/opcoes', { mouse: { hex: cor } }).then(x => { if (x && x.ok && AthenaOS.estado) AthenaOS.estado.mouse = x.mouse; }), 800);
      }
    }
    return { aplica };
  })();
  window.athenaCursorCor = () => { try { Cursor.aplica(); } catch (_) {} };
  setTimeout(window.athenaCursorCor, 4000);

  function linhaMouse() {
    if (typeof AthenaOS === 'undefined' || !AthenaOS.ativo) return '';
    const m = Object.assign({ vel: 0, tam: 'normal', cor: 'padrao' }, try_(() => AthenaOS.estado.mouse, null) || {});
    const velTxt = (v) => v === 0 ? 'normal' : (v < 0 ? 'mais lenta ' : 'mais rápida ') + Math.abs(v * 10) + '%';
    const T = { pequena: 'pequena', normal: 'normal', grande: 'grande' }, C = { padrao: 'padrão', branca: 'branca', preta: 'preta', sistema: 'na cor do sistema' };
    return linha({ id: 'mouse', ic: 'mouse', t: 'Mouse e touchpad', s: `velocidade ${velTxt(m.vel)} · setinha ${T[m.tam]} e ${C[m.cor]}`, exp: `
      ${slider('mouse', 'Velocidade do ponteiro', m.vel, -10, 10, velTxt(m.vel))}
      <div class="cfg-campo"><span class="cfg-campo-t">Tamanho da setinha</span>${seg('m-tam', [['pequena', 'Pequena'], ['normal', 'Normal'], ['grande', 'Grande']], m.tam)}</div>
      <div class="cfg-campo"><span class="cfg-campo-t">Aparência da setinha</span>${seg('m-cor', [['padrao', 'Padrão'], ['branca', 'Branca'], ['preta', 'Preta'], ['sistema', 'Cor do sistema']], m.cor)}</div>
      <div class="cfg-ajuda">A velocidade vale na hora. Tamanho e aparência também (às vezes a tela da Athena pisca e volta em uns 3 segundos). Na cor do sistema, a setinha acompanha a cor de destaque e os modos. Tudo fica salvo, inclusive depois de reiniciar.</div>` });
  }

  // ================================================================ 1) GERAL
  const geral = {
    sub: 'O básico do sistema.',
    abertas: { som: true },
    async carrega() {
      const [g, p, seg, prog, noti, ene, pd] = await Promise.all([api('/api/os/ajustes'), api('/api/os/painel'), api('/api/os/seguranca'), api('/api/os/programas'), api('/api/os/notificacoes'), api('/api/os/energia'), api('/api/os/pendrive')]);
      Object.assign(P.dados, { g, p, seg, prog, noti, ene, pd });
      if (P.dados.pdTam == null) P.dados.pdTam = 'tudo';
    },
    tickMs: 1000,
    async tick() {
      let mudou = false;
      const a = P.dados.g && P.dados.g.atualizacao;
      if (a && (a.rodando || a.fase === 'baixando')) { P.dados.g.atualizacao = await api('/api/os/atualizar'); mudou = true; }
      if (P.dados.pd && P.dados.pd.rodando) { P.dados.pd = await api('/api/os/pendrive'); mudou = true; }
      if (P.dados.seg && (P.dados.seg.rodando || (P.dados.seg.pendentes == null && !P.dados.seg.ao_vivo && P.dados.seg.tem))) { P.dados.seg = await api('/api/os/seguranca'); mudou = true; }
      return mudou;
    },
    corpo() {
      const g = P.dados.g || {}, a = g.atualizacao || {}, arm = g.armazenamento || {}, dh = g.data_hora || {}, p = P.dados.p || {};
      let ban;
      if (g.ao_vivo && !g.persistente) ban = banner({ ic: 'att', t: 'Rodando do pendrive', s: 'Tudo some ao desligar · ligue "Guardar tudo no pendrive" abaixo, ou instale no SSD', dir: bt('Instalar no SSD', 'instalar', 'prim') });
      else if (a.rodando) ban = banner({ ic: 'att', t: 'Atualizando a Athena…', s: h(a.texto || 'começando'), meio: `<span class="cfg-prog"><i style="transform:scaleX(${Math.max(0, Math.min(100, a.progresso || 0)) / 100})"></i></span><span class="cfg-mono cfg-pct">${a.progresso || 0}%</span>` });
      else if (a.fase === 'pronto') ban = banner({ ic: 'ok', t: 'Atualizada!', s: 'A Athena está reiniciando com a versão nova', cor: 'verde' });
      else if (a.erro && a.token) ban = banner({ ic: 'att', t: 'A atualização não deu certo', s: h(a.erro), cor: 'erro', dir: bt('Tentar de novo', 'buscar') });
      else if (!a.token) ban = banner({ ic: 'att', t: 'Ligar as atualizações', s: 'Falta a chave do GitHub (só leitura) · é uma vez só', dir: bt('Configurar', 'cfg-token', 'prim') });
      else if (a.nova) ban = banner({ ic: 'att', t: 'Nova versão da Athena disponível', s: `${h(a.nova)} · sua memória fica do jeito que está · dá para voltar atrás`, dir: bt('Atualizar agora', 'atualizar', 'prim') });
      else ban = banner({ ic: 'ok', t: 'A Athena está em dia', s: `versão ${h(a.versao || '')}${a.ultima_busca ? ' · procurei ' + quando(a.ultima_busca) : ''}`, cor: 'verde', dir: bt('Procurar agora', 'buscar') });
      const partes = (arm.partes || []).map(x => `<div class="cfg-parte"><span>${h(x.nome)}</span>${barra(arm.total ? x.gb / arm.total * 100 : 0, 160)}<span class="cfg-mono">${String(x.gb).replace('.', ',')} GB</span></div>`).join('');
      const vol = p.volume != null ? p.volume : 50, bri = p.brilho != null ? p.brilho : null;
      const atuDentro = `
        <div class="cfg-campo"><span class="cfg-campo-t">Quando tem versão nova</span>${seg('atu-modo', [['auto', 'Instala de madrugada'], ['avisar', 'Só avisa']], a.modo || 'auto')}</div>
        <div class="cfg-campo"><span class="cfg-campo-t">Chave do GitHub ${a.token ? '<em class="cfg-ok">guardada</em>' : ''}</span>
          <div class="cfg-in-linha"><input type="text" data-senha="1" autocomplete="off" autocapitalize="off" spellcheck="false" data-foco="token" placeholder="${a.token ? 'trocar a chave (github_pat_…)' : 'cole aqui a chave (github_pat_…)'}">${bt('Salvar', 'token')}${a.token ? bt('Apagar', 'token-x', 'fraco') : ''}</div>
          <small class="cfg-ajuda">No GitHub: Settings → Developer settings → Fine-grained tokens → só o repositório <b>athena-os</b> → Contents: <b>Read-only</b>. Ela fica só neste PC.</small></div>
        <div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Backup da memória toda noite</b><small>${a.backup && a.backup.ultimo ? 'último: ' + quando(a.backup.ultimo) + ' · ' + a.backup.quantos + ' guardado(s), 7 dias' : 'ainda não fez nenhum'} · ${h((a.backup || {}).pasta || '')}</small></span>${bt('Fazer agora', 'backup')}</div>
        <div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Versão ${h(a.versao || '')}</b><small>${a.anterior ? 'a versão de antes da última atualização está guardada' : 'nenhuma versão anterior guardada ainda'}</small></span>${a.anterior ? bt('Voltar à versão anterior', 'voltar') : ''}</div>`;
      return ban + grupo([
        linha({ id: 'arm', ic: 'disco', t: 'Armazenamento', s: 'sistema, Athena e vozes, mapa offline, seus arquivos', dir: `<span class="cfg-arm">${val(`${String(arm.usado || 0).replace('.', ',')} de ${Math.round(arm.total || 0)} GB`)}${barra(arm.pct || 0)}</span>`, exp: partes }),
        linha({ id: 'som', ic: 'som', t: 'Som e tela', s: 'volume e brilho', exp: `<div class="cfg-2col">${slider('vol', 'Volume', vol, 0, 100, vol + '%')}${bri == null ? '<div class="cfg-ajuda">Brilho: esta tela não deixa mudar por aqui.</div>' : slider('bri', 'Brilho', bri, 5, 100, bri + '%')}</div><div class="cfg-ajuda">Também por voz: "Athena, abaixa o volume".</div>` }),
        linha({ id: 'atu', ic: 'att', t: 'Atualização e backup', s: 'backup da memória toda noite · ' + (a.modo === 'avisar' ? 'avisa quando sai versão nova' : 'atualiza de madrugada'), dir: val(g.ao_vivo ? 'No pendrive' : a.modo === 'avisar' ? 'Só avisa' : 'Automático'), exp: atuDentro }),
        linhaPendrive(),
        linhaSeg(),
        linhaProg(),
        linhaNoti(),
        linhaEne(),
        linha({ id: 'rel', ic: 'disco', t: 'Relatório de diagnóstico', s: P.dados.relArq ? 'salvo em ' + h(P.dados.relArq.replace(/^.*\/([^/]+\/[^/]+)$/, '$1')) + ' · mande esse arquivo para quem for ajudar' : 'tela, escala, memória e registros num arquivo de texto (sem chaves, senhas ou conversas)', dir: bt('Gerar', 'rel-gerar') }),
        linha({ id: 'tar', ic: 'tarefas', t: 'Gerenciador de tarefas', s: 'o que está gastando processador e memória · forçar fechar um app travado', dir: `<span class="cfg-kbd">Ctrl+Shift+Esc</span>${bt('Abrir', 'tarefas')}` }),
        linha({ id: 'data', ic: 'relogio', t: 'Data, hora e idioma', s: `${h(dh.cidade || 'cidade não definida')} · português do Brasil · teclado ${dh.teclado === 'br' ? 'ABNT2' : 'americano'}`, exp: `
          <div class="cfg-campo"><span class="cfg-campo-t">Cidade (clima, alerta de chuva, ISS)</span><div class="cfg-in-linha"><input type="text" data-foco="cidade" value="${h(dh.cidade || '')}" placeholder="Ex.: Recife" maxlength="60" autocomplete="off">${bt('Salvar', 'cidade')}</div></div>
          <div class="cfg-campo"><span class="cfg-campo-t">Teclado</span>${seg('teclado', [['br', 'ABNT2 (Brasil)'], ['us-intl', 'Americano internacional']], dh.teclado || 'br')}</div>
          <div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Hora certa pela internet</b><small>fuso ${h(dh.fuso || '')} · idioma: ${h(dh.idioma || 'Português do Brasil')}</small></span></div>` }),
      ]) + `<div class="cfg-bts">${bt(ic('cadeado', 18) + 'Bloquear', 'bloquear')}${bt(ic('lua', 18) + 'Suspender', 'suspender')}${bt(ic('reini', 18) + 'Reiniciar', 'reiniciar')}${g.windows && g.windows.tem ? bt(ic('janela', 18) + 'Voltar ao Windows', 'windows') : ''}${bt(ic('desl', 18) + 'Desligar', 'desligar', 'perigo')}</div>`;
    },
    liga(box) {
      const A = {
        instalar: () => api('/api/sistema/instalar', {}),
        'cfg-token': () => { P.abertas = { __pag: 'geral', atu: true }; pinta(); const i = $('[data-foco="token"]', box); setTimeout(() => $('[data-foco="token"]', raiz) && $('[data-foco="token"]', raiz).focus(), 30); },
        atualizar: async () => { const r = await api('/api/os/atualizar', { acao: 'instalar' }); if (!r.ok) avisa(r.erro, true); P.dados.g.atualizacao = await api('/api/os/atualizar'); pinta(); },
        buscar: async (b) => { b.disabled = true; b.textContent = 'Procurando…'; const r = await api('/api/os/atualizar', { acao: 'buscar' }); if (!r.ok) avisa(r.erro, true); P.dados.g.atualizacao = await api('/api/os/atualizar'); pinta(); },
        token: async () => { const i = $('[data-foco="token"]', raiz); const r = await api('/api/os/atualizar', { acao: 'token', token: i.value }); if (!r.ok && r.erro) avisa(r.erro, true); i.value = ''; P.dados.g.atualizacao = await api('/api/os/atualizar'); pinta(); },
        'token-x': async () => { await api('/api/os/atualizar', { acao: 'token', token: '' }); P.dados.g.atualizacao = await api('/api/os/atualizar'); pinta(); },
        backup: async (b) => { b.disabled = true; b.textContent = 'Guardando…'; const r = await api('/api/os/ajustes', { acao: 'backup' }); if (!r.ok) avisa(r.erro, true); P.dados.g.atualizacao = await api('/api/os/atualizar'); pinta(); },
        voltar: async (b) => {
          if (!b.classList.contains('arm')) { b.classList.add('arm'); b.textContent = 'Clique de novo para voltar'; setTimeout(() => { b.classList.remove('arm'); b.textContent = 'Voltar à versão anterior'; }, 3500); return; }
          await api('/api/os/atualizar', { acao: 'voltar' }); P.dados.g.atualizacao = await api('/api/os/atualizar'); pinta();
        },
        cidade: async () => { const i = $('[data-foco="cidade"]', raiz); const r = await api('/api/os/ajustes', { acao: 'cidade', cidade: i.value }); if (!r.ok) { avisa(r.erro, true); return; } try { weatherCity = r.cidade; loadWeather(); } catch (_) {} await geral.carrega(); pinta(); },
        bloquear: () => { fechar(); try { (AthenaOS.estado && AthenaOS.estado.senha) ? AthenaOS.travar() : AthenaOS.senhaJanela(); } catch (_) {} },
        reiniciar: () => { fechar(); Sistema.energia({ acao: 'reiniciar' }); },
        suspender: () => { fechar(); AthenaOS.suspender(); },
        'pd-criar': (b) => arma(b, 'Clique de novo para ligar', async () => { const r = await api('/api/os/pendrive', { acao: 'criar', tamanho: P.dados.pdTam || 'tudo' }); if (!r.ok) avisa(r.erro, true); P.dados.pd = await api('/api/os/pendrive'); pinta(); }),
        tarefas: () => { fechar(); Tarefas.abrir(); },
        'rel-gerar': async (b) => { b.disabled = true; b.textContent = 'Gerando…'; const r = await api('/api/os/relatorio', {}); if (!r.ok) avisa(r.erro || 'não deu para gerar', true); else P.dados.relArq = r.arquivo; pinta(); },
        'seg-agora': async (b) => { b.disabled = true; const r = await api('/api/os/seguranca', { acao: 'agora' }); if (!r.ok) avisa(r.erro, true); P.dados.seg = await api('/api/os/seguranca'); pinta(); },
        'seg-rein': () => { fechar(); Sistema.energia({ acao: 'reiniciar' }); },
        'np-limpa': async () => { await api('/api/os/notificacoes', { acao: 'limpar' }); P.dados.noti = await api('/api/os/notificacoes'); pinta(); },
        'prog-tira': (b) => Programas.desinstalar({ id: b.dataset.id }, async () => { P.dados.prog = await api('/api/os/programas'); if (P.pag === 'geral') pinta(); }),
        desligar: () => { fechar(); Sistema.energia({ acao: 'desligar' }); },
        windows: async (b) => {
          if (!b.classList.contains('arm')) { b.classList.add('arm'); b.lastChild.textContent = 'Clique de novo: reinicia no Windows'; setTimeout(() => { b.classList.remove('arm'); b.lastChild.textContent = 'Voltar ao Windows'; }, 4000); return; }
          const r = await api('/api/os/ajustes', { acao: 'windows' }); if (!r.ok) avisa(r.erro, true);
        },
      };
      $$('[data-a]', box).forEach(b => b.onclick = () => A[b.dataset.a] && A[b.dataset.a](b));
      const ti = $('[data-foco="token"]', box); ti && ti.addEventListener('keydown', (e) => { if (e.key === 'Enter') A.token(); });
      const ci = $('[data-foco="cidade"]', box); ci && ci.addEventListener('keydown', (e) => { if (e.key === 'Enter') A.cidade(); });
      $$('[data-sl]', box).forEach(r => {
        let t = 0;
        r.addEventListener('input', () => {
          $(`[data-slv="${r.dataset.sl}"]`, box).textContent = r.value + '%';
          clearTimeout(t); t = setTimeout(() => api(r.dataset.sl === 'vol' ? '/api/os/som' : '/api/os/brilho', r.dataset.sl === 'vol' ? { volume: +r.value } : { brilho: +r.value }).then(() => { if (P.dados.p) P.dados.p[r.dataset.sl === 'vol' ? 'volume' : 'brilho'] = +r.value; }), 120);
        });
      });
      $$('.cfg-prog-ic img', box).forEach(im => im.onerror = () => im.replaceWith(document.createTextNode(im.dataset.ini || '?')));
      togs(box, {
        'seg-auto': async (on) => { const r = await api('/api/os/seguranca', { acao: 'auto', on }); if (!r.ok) avisa(r.erro, true); P.dados.seg = await api('/api/os/seguranca'); pinta(); salvo(); },
        np: async (on) => { const r = await api('/api/os/notificacoes', { acao: 'nao_perturbe', on }); if (!r.ok) avisa(r.erro, true); P.dados.noti = await api('/api/os/notificacoes'); pinta(); salvo(); },
      });
      segs(box, {
        'pd-tam': (v) => { P.dados.pdTam = v; pinta(); },
        tampa: async (v) => { const r = await api('/api/os/energia', { acao: 'tampa', v }); if (!r.ok) avisa(r.erro, true); else P.dados.ene.tampa = v; pinta(); salvo(); },
        'atu-modo': async (v) => { await api('/api/os/ajustes', { acao: 'opcoes', atualizar: v }); P.dados.g.atualizacao.modo = v; pinta(); },
        teclado: async (v) => { await api('/api/os/opcoes', { teclado: v }); P.dados.g.data_hora.teclado = v; pinta(); },
      });
    },
  };
  function segs(box, mapa) {
    $$('[data-seg]', box).forEach(s => $$('button', s).forEach(b => b.onclick = (e) => {
      e.stopPropagation();
      if (!b.classList.contains('on')) {
        const foto = fotografa(s.parentNode || box);
        $$('button', s).forEach(x => { x.classList.toggle('on', x === b); x.setAttribute('aria-checked', String(x === b)); });
        gotasSeg(s.parentNode || box, foto);
      }
      const f = mapa[s.dataset.seg]; f && f(b.dataset.v);
    }));
  }
  function togs(box, mapa) {
    $$('[data-tog]', box).forEach(b => b.onclick = (e) => { e.stopPropagation(); if (b.disabled) return; const f = mapa[b.dataset.tog]; if (f) { f(!b.classList.contains('on'), b); } });
  }

  // ================================================================ 2) WI‑FI E REDE
  const rede = {
    sub: 'Internet e aparelhos sem fio do sistema.',
    abertas: { outras: true },
    async carrega() { const [d, l] = await Promise.all([api('/api/os/rede'), api('/api/os/wifi')]); P.dados.r = { atual: d.atual, redes: (l.redes || []), ligado: l.ligado !== false, pede: P.dados.r ? P.dados.r.pede : '' }; },
    corpo() {
      const r = P.dados.r || {}, a = r.atual;
      const sinal = (s) => s >= 70 ? 'ótimo' : s >= 45 ? 'bom' : s >= 25 ? 'fraco' : 'muito fraco';
      const ban = a ? banner({ esq: `<span class="cfg-ban-ic verde">${ic('wifi', 26)}</span>`, t: h(a.ssid), s: a.cabo ? 'conectado pelo cabo' : `conectado · sinal ${sinal(a.sinal)}${a.faixa ? ' · ' + a.faixa : ''}`, cor: 'verde', dir: a.cabo ? '' : bt('Desconectar', 'desc') })
        : banner({ ic: 'wifi', t: 'Sem internet', s: r.ligado ? 'escolha uma rede abaixo' : 'o Wi‑Fi está desligado', dir: r.ligado ? '' : bt('Ligar o Wi‑Fi', 'ligar', 'prim') });
      const outras = (r.redes || []).filter(x => !x.conectada);
      const lista = outras.map(x => {
        const k = x.ssid, aberto = r.pede === k;
        return `<div class="cfg-rede" data-ssid="${h(k)}"><span class="cfg-rede-ic" style="opacity:${x.sinal >= 45 ? 1 : .7}">${ic(x.sinal >= 70 ? 'wifi' : x.sinal >= 40 ? 'wifi2' : 'wifi1', 18)}</span>
          <span class="cfg-tx"><b class="m">${h(k)}</b><small>${x.salva ? 'salva' : x.segura ? 'protegida' : 'aberta'}</small></span>
          ${aberto ? `<input type="text" data-senha="1" autocomplete="off" autocapitalize="off" spellcheck="false" class="cfg-senha" data-foco="senha-${h(k)}" placeholder="senha do Wi‑Fi">` : ''}${bt(aberto ? 'Entrar' : 'Conectar', 'con')}</div>`;
      }).join('');
      const esc = r.pede === '__escondida';
      return ban + grupo([
        linha({ id: 'outras', ic: 'wifi', t: 'Outras redes', s: `${outras.length} encontrada${outras.length === 1 ? '' : 's'} por perto`, dir: `<button type="button" class="cfg-mini" data-a="rescan" title="Procurar de novo" aria-label="Procurar redes de novo">${sv(I.att, 15)}</button>`,
          exp: (lista || '<div class="cfg-ajuda">Nenhuma outra rede por perto.</div>') + (r.erro ? `<div class="cfg-erro">${h(r.erro)}</div>` : '') +
            (esc ? `<div class="cfg-rede"><span class="cfg-rede-ic">${ic('wifi', 18)}</span><input type="text" class="cfg-senha" data-foco="esc-nome" placeholder="nome da rede" autocomplete="off"><input type="text" data-senha="1" autocomplete="off" autocapitalize="off" spellcheck="false" class="cfg-senha" data-foco="esc-senha" placeholder="senha (se tiver)">${bt('Conectar', 'esc-con')}</div>`
              : `<button type="button" class="cfg-link" data-a="esc">+ Rede escondida (digitar o nome)</button>`) }),
        linha({ id: 'bt', ic: 'bt', t: 'Bluetooth', s: 'fone, caixa de som, mouse, teclado e controle', exp: '<div class="cfg-bt-lista"></div>' }),
        linha({ id: 'usb', ic: 'cel', t: 'Celular roteando (cabo USB)', s: 'ligue o "roteador USB" no celular: a Athena conecta sozinha', dir: val('Pronto'), exp: '<div class="cfg-ajuda">No Android: Configurações → Rede → Ponto de acesso → <b>Roteador USB</b>. No iPhone: Ajustes → Acesso Pessoal. Ligue o cabo e pronto: a internet chega sem precisar de nada aqui.</div>' }),
        linha({ id: 'voz', ic: 'mic', t: 'Também por voz', s: '"Athena, conecta no Wi‑Fi da sala" · "como está a internet?"' }),
      ]);
    },
    nota: () => nota('cadeado', 'As senhas do Wi‑Fi ficam guardadas só neste PC.'),
    liga(box) {
      const r = P.dados.r;
      const btc = $('.cfg-bt-lista', box);
      if (P.btLista) { P.btLista.parar(); P.btLista = null; }
      if (btc && typeof AthenaOS !== 'undefined' && AthenaOS.btLista) P.btLista = AthenaOS.btLista(btc);
      const conecta = async (ssid, senha) => {
        r.erro = ''; const row = $(`.cfg-rede[data-ssid="${CSS.escape(ssid)}"]`, box); const b = row && $('[data-a="con"]', row); if (b) { b.disabled = true; b.textContent = 'Conectando…'; }
        const res = await api('/api/os/wifi', { ssid, senha: senha || '' });
        if (res.ok) { r.pede = ''; await rede.carrega(); }
        else if (res.pede_senha) { r.pede = ssid; r.erro = senha ? 'Senha errada.' : ''; }
        else r.erro = res.erro || 'Não consegui conectar.';
        pinta(); if (r.pede) { const i = $(`[data-foco="senha-${CSS.escape(ssid)}"]`, raiz); i && i.focus(); }
      };
      $$('.cfg-rede[data-ssid]', box).forEach(row => {
        const ssid = row.dataset.ssid, x = r.redes.find(n => n.ssid === ssid) || {}, b = $('[data-a="con"]', row), i = $('.cfg-senha', row);
        const go = () => { if (i) conecta(ssid, i.value); else if (x.segura && !x.salva) { r.pede = ssid; r.erro = ''; pinta(); const j = $(`[data-foco="senha-${CSS.escape(ssid)}"]`, raiz); j && j.focus(); } else conecta(ssid, ''); };
        b.onclick = go; i && i.addEventListener('keydown', (e) => { if (e.key === 'Enter') go(); if (e.key === 'Escape') { e.stopPropagation(); r.pede = ''; pinta(); } });
      });
      const A = {
        desc: async () => { await api('/api/os/rede', { acao: 'desconectar' }); await rede.carrega(); pinta(); },
        ligar: async () => { await api('/api/os/wifi', { ligar: true }); setTimeout(async () => { await rede.carrega(); pinta(); }, 2500); },
        rescan: async (b) => { b.classList.add('gira'); const l = await api('/api/os/wifi?rescan=1'); r.redes = l.redes || r.redes; pinta(); },
        esc: () => { r.pede = '__escondida'; pinta(); const i = $('[data-foco="esc-nome"]', raiz); i && i.focus(); },
        'esc-con': async () => {
          const n = $('[data-foco="esc-nome"]', raiz).value, s = $('[data-foco="esc-senha"]', raiz).value;
          const res = await api('/api/os/rede', { acao: 'escondida', ssid: n, senha: s });
          if (res.ok) { r.pede = ''; await rede.carrega(); } else r.erro = res.erro || 'Não consegui.';
          pinta();
        },
      };
      $$('[data-a]', box).forEach(b => { if (b.dataset.a !== 'con') b.onclick = (e) => { e.stopPropagation(); A[b.dataset.a] && A[b.dataset.a](b); }; });
    },
  };

  // ================================================================ 3) PERSONALIDADE
  const MODOS = [['bom', 'BOM', 'gentil e prestativa', '#4fd8ff'], ['medio', 'MÉDIO', 'direta e irônica', '#00FF41'], ['evil', 'EVIL', 'sem filtro', '#FF0000']];
  const NIVEIS = [['quieta', 'Quieta', 'só responde', 1], ['atenta', 'Atenta', 'só o que importa', 2], ['companheira', 'Companheira', 'comenta às vezes', 3], ['tagarela', 'Tagarela', 'conversa bastante', 4]];
  const barrinhas = (n) => `<span class="cfg-nv" aria-hidden="true">${[1, 2, 3, 4].map(k => `<i style="height:${4 + k * 3}px" class="${k <= n ? 'on' : ''}"></i>`).join('')}</span>`;
  const personalidade = {
    sub: 'O jeito dela falar com o Senhor.',
    abertas: { puxa: true },
    async carrega() { try { await Tagarela.carregar(); } catch (_) {} },
    corpo() {
      const modo = try_(() => currentMode, 'bom'), c = try_(() => Tagarela.cfg, null) || { nivel: 'companheira', silencio: {}, assuntos: {}, assuntos_nomes: {} };
      const sil = c.silencio || {}, nomes = c.assuntos_nomes || {}, ks = Object.keys(nomes), liga = ks.filter(k => (c.assuntos || {})[k]).length;
      const horas = []; for (let x = 0; x < 24; x++) for (const m of ['00', '30']) horas.push(String(x).padStart(2, '0') + ':' + m);
      const sel = (id, v) => `<select class="cfg-sel" data-sel="${id}">${horas.map(x => `<option${x === v ? ' selected' : ''}>${x}</option>`).join('')}</select>`;
      return `<div class="cfg-modos" role="radiogroup" aria-label="Modo">${MODOS.map(([k, n, d, cor]) => `<button type="button" role="radio" aria-checked="${k === modo}" class="cfg-modo${k === modo ? ' on' : ''}" data-modo="${k}" style="--mc:${cor}"><b>${n}</b><small>${d}</small></button>`).join('')}</div>` + grupo([
        linha({ id: 'puxa', ic: 'balao', t: 'Quanto ela puxa conversa', s: 'quando ela fala sem o Senhor chamar', exp: `<div class="cfg-4">${NIVEIS.map(([k, n, d, b]) => `<button type="button" class="cfg-card${c.nivel === k ? ' on' : ''}" data-nivel="${k}">${barrinhas(b)}<span class="cfg-tx"><b class="m">${n}</b><small>${d}</small></span></button>`).join('')}</div>${bt('Ouvir ela agora', 'ouvir')}` }),
        linha({ id: 'sil', ic: 'lua', t: 'Horário de silêncio', s: 'nesse horário ela não puxa assunto (nem os avisos)', dir: val(sil.ligado ? `${sil.de} → ${sil.ate}` : 'Desligado'), exp: `<div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Silêncio ligado</b></span>${tog('sil', !!sil.ligado, 'Horário de silêncio')}</div>
          <div class="cfg-campo cfg-flex${sil.ligado ? '' : ' off'}"><span>das</span>${sel('de', sil.de || '23:00')}<span>às</span>${sel('ate', sil.ate || '07:00')}</div>` }),
        linha({ id: 'assu', ic: 'tag', t: 'Assuntos que ela pode puxar', s: ks.map(k => (nomes[k] || '').toLowerCase()).slice(0, 5).join(', '), dir: val(`${liga} de ${ks.length}`), exp: `<div class="cfg-chips">${ks.map(k => `<button type="button" class="cfg-chip${(c.assuntos || {})[k] ? ' on' : ''}" data-assu="${k}" title="${h((c.assuntos_dicas || {})[k] || '')}">${(c.assuntos || {})[k] ? sv(I.ok, 12) : ''}${h(nomes[k])}</button>`).join('')}</div>` }),
        linha({ id: 'ger', ic: 'escudo0', t: 'Gerente', s: 'entende pedidos de qualquer jeito e confirma antes de abrir uma ferramenta', dir: tog('ger', try_(() => gerenteOn(), true), 'Gerente') }),
      ]);
    },
    nota: () => nota('escudo0', 'Exemplo do Gerente: "bota aquela do linkin park" → tocar música · Linkin Park'),
    liga(box) {
      $$('[data-modo]', box).forEach(b => b.onclick = () => { setMode(b.dataset.modo); pinta(); });
      $$('[data-nivel]', box).forEach(b => b.onclick = () => { const v = $(`#tg-niveis button[data-n="${b.dataset.nivel}"]`); v && v.click(); setTimeout(pinta, 400); });
      $$('[data-assu]', box).forEach(b => b.onclick = () => { const v = $(`#tg-assuntos button[data-a="${b.dataset.assu}"]`); v && v.click(); setTimeout(pinta, 400); });
      $$('[data-sel]', box).forEach(s => s.onchange = () => { velho.muda(s.dataset.sel === 'de' ? 'tg-de' : 'tg-ate', s.value); setTimeout(pinta, 400); });
      const o = $('[data-a="ouvir"]', box); o && (o.onclick = () => { o.disabled = true; o.textContent = 'Pensando…'; const t = $('#tg-teste'); t && t.click(); setTimeout(() => { o.disabled = false; o.textContent = 'Ouvir ela agora'; }, 4000); });
      togs(box, { sil: () => { const r = $('#tg-sil-row'); r && r.click(); setTimeout(pinta, 400); }, ger: (on) => { setGerente(on); pinta(); } });
    },
  };

  // ================================================================ 4) VOZ
  const voz = {
    sub: 'Como ela fala e como ela ouve.',
    abertas: { vozes: true },
    async carrega() { try { P.dados.v = await api('/api/voz/vozes'); } catch (_) { P.dados.v = null; } },
    corpo() {
      const c = try_(() => Voz.cfg, {}) || {}, gr = (P.dados.v && P.dados.v.grupos) || [];
      const todas = gr.flatMap(g => g.vozes.map(v => ({ ...v, motor: g.id, pronta: g.id !== 'kokoro' || !!(g.estado && g.estado.pronta) })));
      const atual = todas.find(v => v.id === c.voz) || { nome: try_(() => Voz.nomeVoz(c.voz), 'Athena'), desc: '' };
      const semNet = todas.filter(v => v.motor === 'kokoro' && v.pronta).length;
      const ordem = [...todas].sort((a, b) => (b.id === c.voz) - (a.id === c.voz));
      const tagV = (v) => v.id === c.voz ? '<span class="cfg-pill verde">EM USO</span>' : v.motor === 'kokoro' ? (v.pronta ? '<span class="cfg-pill verde2">NO PC</span>' : '<span class="cfg-pill">BAIXAR</span>') : v.motor === 'nav' ? '<span class="cfg-pill">NO PC</span>' : '<span class="cfg-pill">ONLINE</span>';
      const onda = Array.from({ length: 42 }, (_, i) => `<i style="height:${Math.round(6 + Math.abs(Math.sin(i * 1.7) * Math.cos(i * .45)) * 18)}px"></i>`).join('');
      return banner({ esq: `<button type="button" class="cfg-play" data-a="ouvir" aria-label="Ouvir a voz atual">${sv(I.play, 18)}</button>`, t: h(atual.nome), s: h([atual.desc, 'português do Brasil'].filter(Boolean).join(' · ')), meio: `<span class="cfg-onda" aria-hidden="true">${onda}</span>`, dir: bt('Trocar', 'trocar') }) + grupo([
        linha({ id: 'vozes', ic: 'mic', t: 'Vozes', s: `${todas.length} vozes · ${semNet} funciona${semNet === 1 ? '' : 'm'} sem internet`, exp: `<div class="cfg-2g">${ordem.slice(0, 6).map(v => `<button type="button" class="cfg-card cfg-vz${v.id === c.voz ? ' on' : ''}" data-voz="${h(v.id)}" data-pronta="${v.pronta ? 1 : 0}"><span class="cfg-tx"><b class="m">${h(v.nome)}</b><small>${h(v.desc || '')}</small></span>${tagV(v)}</button>`).join('')}</div>${todas.length > 6 ? `<button type="button" class="cfg-link" data-a="trocar">Ver as ${todas.length} vozes no provador</button>` : ''}` }),
        linha({ id: 'tom', ic: 'ajuste', t: 'Tom, velocidade e Filtro IA', s: 'o quanto ela soa humana ou robótica', dir: val(`${c.tom > 0 ? '+' : ''}${c.tom || 0} · ${c.velocidade || 100}% · ${c.filtro || 0}%`), exp: `<div class="cfg-3col">${slider('tom', 'Tom', c.tom || 0, -10, 10, (c.tom > 0 ? '+' : '') + (c.tom || 0))}${slider('velocidade', 'Velocidade', c.velocidade || 100, 60, 160, (c.velocidade || 100) + '%')}${slider('filtro', 'Filtro IA', c.filtro || 0, 0, 100, (c.filtro || 0) + '%')}</div>${bt('Ouvir', 'ouvir')}` }),
        linha({ id: 'ler', ic: 'livro', t: 'Ler as respostas em voz alta', s: 'tudo o que ela responde no chat', dir: tog('ler', !!c.falar_respostas, 'Ler em voz alta') }),
        linha({ id: 'acordar', ic: 'orelha', t: 'Acordar com "Athena"', s: 'ouvir o nome dela a qualquer momento', dir: breve + tog('acordar', false, 'Acordar com Athena', 'disabled') }),
        linha({ id: 'envia', ic: 'enviar', t: 'Enviar sozinho', s: 'quando o Senhor para de falar, a mensagem já vai', dir: tog('envia', try_(() => voiceAuto, true), 'Enviar sozinho') }),
      ]);
    },
    liga(box) {
      const A = {
        ouvir: () => { try { Voz.amostra2(); } catch (_) {} },
        trocar: () => { fechar(); try { Voz.abrir(); } catch (_) {} },
      };
      $$('[data-a]', box).forEach(b => b.onclick = (e) => { e.stopPropagation(); A[b.dataset.a] && A[b.dataset.a](b); });
      $$('[data-voz]', box).forEach(b => b.onclick = async () => {
        if (b.dataset.pronta !== '1') { fechar(); try { Voz.abrir(); } catch (_) {} return; }
        await Voz.salvar({ voz: b.dataset.voz }); pinta(); try { Voz.amostra2(b.dataset.voz, 'Pronto, Senhor. A partir de agora, esta é a minha voz.'); } catch (_) {}
      });
      $$('[data-sl]', box).forEach(r => {
        const fmt = (k, v) => k === 'tom' ? (v > 0 ? '+' : '') + v : v + '%';
        r.addEventListener('input', () => { $(`[data-slv="${r.dataset.sl}"]`, box).textContent = fmt(r.dataset.sl, +r.value); });
        r.addEventListener('change', async () => { await Voz.salvar({ [r.dataset.sl]: +r.value }); pinta(); });
      });
      togs(box, { ler: (on) => { Voz.setResponder(on); setTimeout(pinta, 300); }, envia: (on) => { setVoiceAuto(on); pinta(); } });
    },
  };

  // ================================================================ 5) IA E CHAVES
  const LIMITE = { groq: 1000, gemini: 250, openrouter: 50 };
  const ia = {
    sub: 'De onde vem o cérebro dela. Se o primeiro falhar, ela passa para o próximo sozinha.',
    async carrega() { P.dados.ia = await api('/api/os/ia'); P.dados.okMsg = ''; },
    cabDir: () => (P.dados.ia && P.dados.ia.faltam && P.dados.ia.faltam.length) ? `<button type="button" class="cfg-bt prim" data-a="add">+ Adicionar provedor</button>` : '',
    corpo() {
      const d = P.dados.ia || { provedores: [], faltam: [] }, ps = d.provedores || [];
      const cor = { ok: '#4fffb0', pausado: '#e3f3fa', invalida: '#FF3B3B' };
      const esc = (d.faltam || []).find(f => f.id === P.dados.add) || {};
      const cards = (d.faltam || []).map(f => `<button type="button" class="cfg-pv${f.id === P.dados.add ? ' on' : ''}${f.outro ? ' outro' : ''}" data-pv="${h(f.id)}" aria-pressed="${f.id === P.dados.add}">
          <b>${h(f.nome)}</b><span class="cfg-pv-tag ${f.outro ? 'out' : f.pago ? 'pago' : 'gratis'}">${f.outro ? 'qualquer um' : f.pago ? 'pago' : 'grátis'}</span><small>${h(f.dica)}</small></button>`).join('');
      const form = !P.dados.add ? '' : esc.outro ? `
          <div class="cfg-pv-form">
            <div class="cfg-pv-campos">
              <label><span>Nome</span><input type="text" data-foco="out-nome" maxlength="30" placeholder="Ex.: Meu Ollama" autocomplete="off" spellcheck="false" value="${h(P.dados.outro && P.dados.outro.nome || '')}"></label>
              <label class="largo"><span>Endereço da API</span><input type="text" data-foco="out-base" placeholder="https://…/v1   (no PC: http://localhost:11434/v1)" autocomplete="off" spellcheck="false" value="${h(P.dados.outro && P.dados.outro.base || '')}"></label>
              <label><span>Modelo <em>(se souber)</em></span><input type="text" data-foco="out-modelo" placeholder="a Athena descobre sozinha" autocomplete="off" spellcheck="false" value="${h(P.dados.outro && P.dados.outro.modelo || '')}"></label>
              <label class="largo"><span>Chave <em>(se o serviço pedir)</em></span><input type="text" data-senha="1" data-foco="nova-chave" placeholder="cole a chave aqui" autocomplete="off" autocapitalize="off" spellcheck="false"></label>
            </div>
            <label class="cfg-pv-visao">${tog('out-visao', !!(P.dados.outro && P.dados.outro.visao), 'Enxerga imagens')}<span>Esse modelo enxerga imagens</span></label>
            <div class="cfg-ajuda">Funciona com qualquer serviço que siga o padrão da OpenAI. Endereço com <b>https</b> (a chave não viaja aberta), ou <b>http://localhost</b> para um modelo rodando no próprio PC.</div>
            <div class="cfg-in-linha">${bt('Testar e salvar', 'add-salvar', 'prim')}${bt('Cancelar', 'add-x', 'fraco')}</div>
          </div>` : `
          <div class="cfg-pv-form">
            <div class="cfg-ajuda"><b>${h(esc.nome || '')}</b> · ${h(esc.dica || '')}${esc.onde ? ` · a chave fica em <b>${h(esc.onde.replace(/^https?:\/\//, ''))}</b> <button type="button" class="cfg-link" data-a="site">abrir no Firefox</button>` : ''}</div>
            <div class="cfg-in-linha"><input type="text" data-senha="1" autocomplete="off" autocapitalize="off" spellcheck="false" data-foco="nova-chave" placeholder="cole a chave do ${h(esc.nome || '')} aqui">${bt('Testar e salvar', 'add-salvar', 'prim')}${bt('Cancelar', 'add-x', 'fraco')}</div>
          </div>`;
      const add = P.dados.add ? `<div class="cfg-ban cfg-add"><span class="cfg-tx"><b class="g">Novo provedor</b><small>Escolha um, pegue a chave no site dele e cole aqui. A Athena testa a chave antes de salvar e escolhe os modelos sozinha.</small></span></div>
        <div class="cfg-grupo cfg-pad"><div class="cfg-pv-grade">${cards}</div>${form}
          ${P.dados.addMsg ? `<div class="${P.dados.addMsg.ok ? 'cfg-okmsg' : 'cfg-erro'}">${h(P.dados.addMsg.t)}</div>` : ''}</div>` : '';
      const vazio = !ps.length && !P.dados.add ? banner({ ic: 'chave', t: 'Sem IA: a Athena não consegue pensar', s: 'Coloque pelo menos uma chave grátis (Groq é a mais rápida de pegar).', cor: 'erro', dir: bt('+ Adicionar provedor', 'add', 'prim') }) : '';
      const okMsg = P.dados.okMsg ? `<div class="cfg-okmsg cfg-ia-ok">✓ ${h(P.dados.okMsg)}</div>` : '';
      return vazio + okMsg + add + (ps.length ? `<div class="cfg-grupo" data-arrasta="ia">${ps.map((p, i) => {
        const lim = LIMITE[p.id], sub = p.st === 'ok' ? `${p.modelos.filter(m => m.ativo).length} modelo${p.modelos.filter(m => m.ativo).length === 1 ? '' : 's'} · ${p.hoje}${lim ? ' de ' + lim.toLocaleString('pt-BR') : ''} pedidos hoje` : h(p.motivo || '');
        const aberta = !!P.abertas['p-' + p.id];
        const dentro = aberta ? `${p.modelos.map(m => `<div class="cfg-mod${m.ativo ? '' : ' off'}"><span class="cfg-mono">${h(m.id)}</span>${m.tags.map(t => `<span class="cfg-pill ${t === 'padrão' ? 'ac' : t === 'visão' || t === 'pensa mais' || t === 'texto' ? 'azul' : 'ac'}">${t}</span>`).join('')}${tog('m:' + p.id + ':' + m.id, m.ativo, m.id)}</div>`).join('')}
          ${P.dados.troca === p.id ? `<div class="cfg-in-linha"><input type="text" data-senha="1" autocomplete="off" autocapitalize="off" spellcheck="false" data-foco="troca-${p.id}" placeholder="a chave nova">${bt('Salvar', 'troca-salvar')}${bt('Cancelar', 'troca-x', 'fraco')}</div>` : ''}
          ${P.dados.teste && P.dados.teste.id === p.id ? `<div class="${P.dados.teste.ok ? 'cfg-okmsg' : 'cfg-erro'}">${P.dados.teste.ok ? `✓ respondeu em ${P.dados.teste.ms} ms (${h(P.dados.teste.modelo)})` : h(P.dados.teste.erro)}</div>` : ''}
          <div class="cfg-acoes">${bt('Testar', 'testar')}${p.conhecido ? bt('Trocar chave', 'trocar') : ''}${bt(p.total ? `Ver os ${p.total} modelos` : 'Ver mais modelos', 'listar')}<span class="cfg-esp"></span>${p.conhecido ? bt('Remover', 'remover', 'perigo') : ''}</div>` : '';
        return `<div class="cfg-l cfg-sanf cfg-prov${aberta ? ' aberta' : ''}" data-l="p-${p.id}" data-prov="${p.id}" draggable="true">
          <div class="cfg-l-cab" role="button" tabindex="0" data-abre="p-${p.id}"><span class="cfg-ic${aberta ? ' viva' : ''}" style="color:${p.st === 'invalida' ? '#FF3B3B' : i === 0 ? 'var(--cfg-ac)' : '#7fb4ff'}">${ic('chave')}</span>
            <span class="cfg-tx"><span class="cfg-prov-n"><b>${h(p.nome)}</b>${p.final ? `<span class="cfg-mono cfg-fim">••••${h(p.final)}</span>` : ''}</span><small>${sub}</small>${lim ? `<span class="cfg-uso"><i style="width:${Math.min(100, p.hoje / lim * 100)}%"></i></span>` : ''}</span>
            <span class="cfg-st" style="color:${cor[p.st]}"><i style="background:${cor[p.st]}"></i>${p.txt}</span>${CHEV(aberta ? 'var(--cfg-ac)' : '#4b6470', aberta)}</div>
          <div class="cfg-dentro">${dentro}</div></div>`;
      }).join('')}</div>` : '');
    },
    nota: () => nota('cadeado', 'As chaves ficam só neste PC (.env). A Athena nunca mostra a chave inteira e nunca a coloca na conversa. Arraste uma linha para mudar a ordem.'),
    liga(box) {
      const d = P.dados.ia;
      const recebe = (r) => { if (r && r.provedores) { P.dados.ia = { provedores: r.provedores, faltam: r.faltam, erro: r.ok ? '' : r.erro }; } };
      const doProv = (el) => el.closest('[data-prov]') && el.closest('[data-prov]').dataset.prov;
      const A = {
        add: () => { P.dados.add = (d.faltam[0] || {}).id; P.dados.addMsg = null; pinta(); const i = $('[data-foco="nova-chave"]', raiz); i && i.focus(); },
        'add-x': () => { P.dados.add = ''; P.dados.addMsg = null; P.dados.outro = null; pinta(); },
        site: () => { const f = d.faltam.find(x => x.id === P.dados.add); f && Sistema.abrir(f.onde); },
        'add-salvar': async (b) => {
          const v = (k) => { const e = $(`[data-foco="${k}"]`, raiz); return e ? e.value.trim() : ''; };
          const corpo = { acao: 'chave', provedor: P.dados.add, chave: v('nova-chave') };
          if (P.dados.add === 'outro') {
            P.dados.outro = { nome: v('out-nome'), base: v('out-base'), modelo: v('out-modelo'), visao: !!$('[data-tog="out-visao"].on', raiz) };
            Object.assign(corpo, P.dados.outro);
          } else if (!corpo.chave) { P.dados.addMsg = { ok: false, t: 'Cole a chave primeiro.' }; pinta(); return; }
          if (b) { b.disabled = true; b.textContent = 'Testando a chave…'; }
          const r = await api('/api/os/ia', corpo); recebe(r);
          if (r.ok) {
            const nome = ((d.faltam || []).find(f => f.id === P.dados.add) || {}).nome || P.dados.outro?.nome || 'Provedor';
            P.dados.add = ''; P.dados.outro = null; P.abertas = { __pag: 'ia' };
            P.dados.addMsg = null; P.dados.okMsg = `${nome} adicionado${r.modelos && r.modelos.length ? ' · modelos: ' + r.modelos.join(', ') : ''}${r.aviso ? ' · ' + r.aviso : ''}`;
            try { logLine('ok', 'IA: ' + nome + ' adicionado'); } catch (_) {}
          } else P.dados.addMsg = { ok: false, t: r.erro || 'não deu certo' };
          pinta();
        },
        testar: async (b) => { const id = doProv(b); b.disabled = true; b.textContent = 'Testando…'; const r = await api('/api/os/ia', { acao: 'testar', provedor: id }); P.dados.teste = { id, ok: r.ok, ms: r.ms, modelo: r.modelo, erro: r.erro }; recebe(r); pinta(); },
        trocar: (b) => { P.dados.troca = doProv(b); pinta(); const i = $(`[data-foco="troca-${P.dados.troca}"]`, raiz); i && i.focus(); },
        'troca-x': () => { P.dados.troca = ''; pinta(); },
        'troca-salvar': async (b) => { const id = doProv(b); const i = $(`[data-foco="troca-${id}"]`, raiz); const r = await api('/api/os/ia', { acao: 'chave', provedor: id, chave: i.value }); recebe(r); if (r.ok) P.dados.troca = ''; else P.dados.teste = { id, ok: false, erro: r.erro }; pinta(); },
        listar: async (b) => { const id = doProv(b); b.disabled = true; b.textContent = 'Procurando…'; const r = await api('/api/os/ia', { acao: 'listar', provedor: id }); if (!r.ok) P.dados.teste = { id, ok: false, erro: r.erro }; recebe(r); pinta(); },
        remover: async (b) => {
          if (!b.classList.contains('arm')) { b.classList.add('arm'); b.textContent = 'Clique de novo'; setTimeout(() => { if (b.isConnected) { b.classList.remove('arm'); b.textContent = 'Remover'; } }, 3000); return; }
          const r = await api('/api/os/ia', { acao: 'remover', provedor: doProv(b) }); recebe(r); pinta();
        },
      };
      $$('[data-a]', raiz.querySelector('.cfg-pagina')).forEach(b => b.onclick = (e) => { e.stopPropagation(); A[b.dataset.a] && A[b.dataset.a](b); });
      const ni = $('[data-foco="nova-chave"]', box); ni && ni.addEventListener('keydown', (e) => { if (e.key === 'Enter') A['add-salvar'](); });
      $$('[data-foco^="troca-"]', box).forEach(i => i.addEventListener('keydown', (e) => { if (e.key === 'Enter') A['troca-salvar'](i); }));
      $$('[data-pv]', box).forEach(c => c.onclick = (e) => { e.stopPropagation(); P.dados.add = c.dataset.pv; P.dados.addMsg = null; pinta(); const i = $(P.dados.add === 'outro' ? '[data-foco="out-nome"]' : '[data-foco="nova-chave"]', raiz); i && i.focus(); });
      togs(box, { 'out-visao': (on, b) => { b.classList.toggle('on', on); b.setAttribute('aria-checked', on ? 'true' : 'false'); } });
      $$('[data-tog^="m:"]', box).forEach(b => b.onclick = async (e) => {
        e.stopPropagation();
        const [, pid, ...mm] = b.dataset.tog.split(':'), mid = mm.join(':'), p = d.provedores.find(x => x.id === pid);
        const lista = p.modelos.filter(m => (m.id === mid ? !m.ativo : m.ativo)).map(m => m.id);
        const r = await api('/api/os/ia', { acao: 'modelos', provedor: pid, modelos: lista }); if (!r.ok) P.dados.teste = { id: pid, ok: false, erro: r.erro }; recebe(r); pinta();
      });
      // arrastar para mudar a ordem
      let arr = null;
      $$('[data-prov]', box).forEach(row => {
        row.addEventListener('dragstart', (e) => { arr = row; row.classList.add('arrastando'); e.dataTransfer.effectAllowed = 'move'; });
        row.addEventListener('dragend', () => { row.classList.remove('arrastando'); arr = null; });
        row.addEventListener('dragover', (e) => { if (!arr || arr === row) return; e.preventDefault(); const r = row.getBoundingClientRect(); row.parentNode.insertBefore(arr, e.clientY < r.top + r.height / 2 ? row : row.nextSibling); });
        row.addEventListener('drop', async (e) => { e.preventDefault(); const ordem = $$('[data-prov]', box).map(x => x.dataset.prov); const r = await api('/api/os/ia', { acao: 'ordem', ordem }); recebe(r); pinta(); });
      });
    },
  };

  // ================================================================ 6) APARÊNCIA
  const CORES = ['#4fd8ff', '#4fffb0', '#00ff41', '#ffffff', '#ff0000'];
  const SAVER = [[0, 'Desligado'], [1, '1 min'], [2, '2 min'], [5, '5 minutos'], [10, '10 min'], [15, '15 min'], [30, '30 min']];
  // teste de fluidez (32_fluidez.js): botão, e o último resultado cena por cena
  const NOTA = { liso: ['Liso', 'ok'], quase: ['Quase', 'meio'], trava: ['Travando', 'ruim'] };
  function fluTeste() {
    const rel = try_(() => Fluidez.ultimo(), null), rod = try_(() => Fluidez.rodando, false);
    const lista = rel && rel.cenas && rel.cenas.length ? `<div class="cfg-flu">
        <div class="cfg-flu-cab"><span>Último teste · ${h(new Date(rel.quando).toLocaleString('pt-BR', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' }))} · monitor de ${rel.monitor_hz} Hz${rel.cancelado ? ' · cancelado' : ''}</span>
          <button type="button" class="cfg-bt" data-flu="copiar">Copiar relatório</button></div>
        ${rel.cenas.map(c => { const n = NOTA[Fluidez.nota(c)]; const pct = Math.max(4, Math.min(100, c.fps / Math.min(c.monitor || 60, 144) * 100));
          return `<div class="cfg-flu-l"><span class="cfg-flu-n">${h(c.cena)}</span><span class="cfg-flu-b"><i class="${n[1]}" style="transform:scaleX(${(pct / 100).toFixed(3)})"></i></span>
            <span class="cfg-flu-q">${Math.round(c.fps)} <small>qps</small></span><span class="cfg-flu-t ${n[1]}">${n[0]}</span></div>`; }).join('')}
      </div>` : '';
    return `<div class="cfg-flu-top"><span class="cfg-tx"><b>Teste de fluidez</b><small>roda cada animação por uns segundos e mede os quadros de verdade neste monitor (uns 35 s, Esc cancela)</small></span>
      <button type="button" class="cfg-bt prim" data-flu="rodar"${rod ? ' disabled' : ''}>${rod ? 'Testando…' : rel ? 'Testar de novo' : 'Testar agora'}</button></div>${lista}`;
  }
  const aparencia = {
    sub: 'Como a Athena aparece na tela.',
    abertas: {},
    async carrega() { await aplicaTema(); },
    cabDir: () => `<span class="cfg-salvo" aria-live="polite"><i></i>SALVO</span>`,
    corpo() {
      const pop = velho.v('pop-style') || 'novo', orb = velho.v('orb-visual') || 'completo', barra = try_(() => AthenaOS.estado.barra, 'embaixo') || 'embaixo';
      const acc = (try_(() => localStorage.getItem('athena_accent'), '') || '#4fd8ff').toLowerCase();
      const fps = velho.v('anim-fps') || 'auto', hz = try_(() => Fluid.hz, 60), leve = try_(() => liteOn, false), sm = try_(() => saverMin, 5);
      const bloq = try_(() => AthenaOS.estado.bloquear_descanso, true);
      const jan = try_(() => AthenaOS.estado.janelas, 'flutuantes') || 'flutuantes';
      const tam = try_(() => AthenaOS.estado.tamanho, 'normal') || 'normal';
      const tamTxt = () => {
        const d = window.devicePixelRatio || 1, w = Math.round(screen.width * d), h = Math.round(screen.height * d);
        return `tela ${w}×${h} · zoom ${Math.round(d * 100)}% · tudo na mesma proporção em qualquer tela`;
      };
      const efe = try_(() => AthenaOS.estado.efeitos, true) !== false;
      const efeTxt = () => {
        const e = String(try_(() => AthenaOS.estado.efeitos_estado, '') || '');
        if (!efe) return 'desligados: janelas retas, sem animação';
        if (e === 'falhou') return 'não ligaram nesta placa de vídeo (as janelas seguem normais)';
        if (e === 'sem-picom') return 'chegam na próxima atualização do sistema';
        if (e === 'ligado xrender') return 'cantos redondos, brilho e animações · modo simples (sem aceleração da placa)';
        return 'cantos redondos, brilho ciano e animações no ritmo do monitor';
      };
      const sp = P.shell || {};
      const mat = ['fosco', 'cristal'].includes(sp.material) ? sp.material : 'liquido';
      const miniMat = (m) => `<span class="cfg-mini-mat ${m}"><b></b><b></b><b></b><i></i></span>`;
      const tema = sp.tema || 'claro', vidro = sp.vidro || 'translucido', icn = sp.icones || (sp.estilo === 'mac' ? 'cor' : 'linha');
      const NOMES_COR = { '#4fd8ff': 'Ciano', '#4fffb0': 'Verde', '#00ff41': 'Médio', '#ffffff': 'Branco', '#ff0000': 'Evil' };
      const corLivre = !CORES.includes(acc);
      const escolha = (grupoId, v, atual, rotulo, prev) => `<button type="button" class="cfg-esc${v === atual ? ' on' : ''}" data-esc="${grupoId}" data-v="${v}" aria-pressed="${v === atual}"><span class="cfg-esc-prev">${prev}</span><span class="cfg-esc-t">${rotulo}</span></button>`;
      const janelinha = (cls) => `<span class="cfg-mini-tela ${cls}"><i class="j"><b></b><b></b><b></b><em></em><em></em></i><i class="d"></i></span>`;
      const topo = `<div class="cfg-grupo cfg-mac">
        <div class="cfg-l"><div class="cfg-l-cab alto"><span class="cfg-tx"><b>Aparência</b><small>claro, escuro ou automático (claro de dia, escuro à noite)</small></span>
          <span class="cfg-escs">${escolha('tema', 'auto', tema, 'Automático', janelinha('auto'))}${escolha('tema', 'claro', tema, 'Tom claro', janelinha('claro'))}${escolha('tema', 'escuro', tema, 'Tom escuro', janelinha('escuro'))}</span></div></div>
        <div class="cfg-l"><div class="cfg-l-cab alto"><span class="cfg-tx"><b>Vidro</b><small>como a barra, a doca e os menus aparecem por cima do fundo</small></span>
          <span class="cfg-escs">${escolha('vidro', 'translucido', vidro, 'Translúcido', '<span class="cfg-mini-vidro"><i></i></span>')}${escolha('vidro', 'tonalizado', vidro, 'Tonalizado', '<span class="cfg-mini-vidro ton"><i></i></span>')}</span></div></div>
        <div class="cfg-l"><div class="cfg-l-cab alto"><span class="cfg-tx"><b>Material do vidro</b><small>líquido: lente limpa · fosco: jateado e leitoso · cristal: grosso, borda lapidada</small></span>
          <span class="cfg-escs">${escolha('material', 'liquido', mat, 'Líquido', miniMat('liquido'))}${escolha('material', 'fosco', mat, 'Fosco', miniMat('fosco'))}${escolha('material', 'cristal', mat, 'Cristal', miniMat('cristal'))}</span></div></div>
        <div class="cfg-l"><div class="cfg-l-cab"><span class="cfg-tx"><b>Vidro líquido</b><small>o vidro entorta e separa as cores nas bordas, como uma lente (desligue em PCs mais fracos)</small></span>${tog('ap-liq', sp.liquido !== false, 'Vidro líquido')}</div></div>
        <div class="cfg-l"><div class="cfg-l-cab alto"><span class="cfg-tx"><b>Cor de destaque</b><small>a cor do modo Bom (o Evil e o Médio têm as cores deles)</small></span>
          <span class="cfg-pontos">${CORES.map(c => `<button type="button" class="cfg-ponto${c === acc ? ' on' : ''}" data-cor="${c}" style="--c:${c}" aria-label="${NOMES_COR[c] || c}"><i></i><span>${NOMES_COR[c] || ''}</span></button>`).join('')}
            <label class="cfg-ponto livre${corLivre ? ' on' : ''}" style="--c:${corLivre ? acc : '#7c8794'}" title="Outra cor (sem amarelo, Senhor 😉)"><i></i><span>Outra</span><input type="color" class="cfg-corin" value="${h(acc)}" aria-label="Escolher outra cor"></label></span></div></div>
        <div class="cfg-l"><div class="cfg-l-cab alto"><span class="cfg-tx"><b>Estilo dos ícones</b><small>na barra, na doca e no menu de apps</small></span>
          <span class="cfg-escs cfg-escs-ic">${escolha('icones', 'cor', icn, 'Colorido', '<span class="cfg-mini-ic cor"><i></i><i></i><i></i></span>')}${escolha('icones', 'vidro', icn, 'Vidro', '<span class="cfg-mini-ic vidro"><i></i><i></i><i></i></span>')}${escolha('icones', 'tinta', icn, 'Tinta', '<span class="cfg-mini-ic tinta"><i></i><i></i><i></i></span>')}${escolha('icones', 'transparente', icn, 'Transparente', '<span class="cfg-mini-ic transp"><i></i><i></i><i></i></span>')}${escolha('icones', 'linha', icn, 'Linha', '<span class="cfg-mini-ic linha"><i></i><i></i><i></i></span>')}</span></div></div>
      </div>`;
      return topo + grupo([
        linha({ id: 'cart', ic: 'cartao', t: 'Estilo dos cartões', s: 'fotos, notícias, clima, GPS, voos… (os hologramas não mudam)', exp: `<div class="cfg-estilos">
          <button type="button" class="cfg-card cfg-est${pop === 'novo' ? ' on' : ''}" data-pop="novo"><span class="cfg-prev novo"></span><span><b>Novo</b> · arredondado</span></button>
          <button type="button" class="cfg-card cfg-est${pop === 'classico' ? ' on' : ''}" data-pop="classico"><span class="cfg-prev classico"><i></i><i></i><i></i><i></i></span><span><b>Clássico</b> · marcadores</span></button></div>` }),
        linha({ id: 'centro', ic: 'globo', t: 'Centro da tela', s: 'o que fica no meio quando ninguém fala', dir: val(orb === 'esfera' ? 'Só a esfera' : 'Completo'), exp: seg('orb', [['completo', 'Completo · nome, status e botões'], ['esfera', 'Só a esfera']], orb) }),
        linha({ id: 'barra', ic: 'tela', t: 'Posição da barra', s: 'os apps e a grade: embaixo (como no celular) ou em cima', dir: `<span style="width:200px">${seg('barra', [['embaixo', 'Embaixo'], ['em-cima', 'Em cima']], barra)}</span>` }),
        linha({ id: 'tam', ic: 'tela', t: 'Tamanho da interface', s: tamTxt(), dir: `<span style="width:260px">${seg('tam', [['menor', 'Menor'], ['normal', 'Normal'], ['maior', 'Maior']], tam)}</span>` }),
        linhaMouse(),
        linha({ id: 'jan', ic: 'janelas', t: 'Janelas dos apps', s: jan === 'cheias' ? 'cada app ocupa a tela toda entre a barra e o dock' : 'soltas por cima da Athena: arraste, redimensione, Super + setas encaixa', dir: `<span style="width:220px">${seg('jan', [['flutuantes', 'Flutuantes'], ['cheias', 'Tela cheia']], jan)}</span>` }),
        linha({ id: 'efe', ic: 'brilho', t: 'Efeitos das janelas', s: efeTxt(), dir: tog('efe', efe, 'Efeitos das janelas') }),
        linha({ id: 'flu', ic: 'raio', t: 'Fluidez das animações', s: `monitor de ${hz} Hz encontrado`, dir: val(fps === '60' ? 'Até 60 quadros' : `Automática · até ${Math.min(hz, 144)} Hz`), exp: seg('fps', [['auto', 'Automática · acompanha o monitor'], ['60', 'No máximo 60 quadros']], fps) + fluTeste() }),
        linha({ id: 'leve', ic: 'pena', t: 'Modo leve', s: 'menos efeitos, 30 quadros por segundo (liga sozinho com a bateria fraca)', dir: tog('leve', leve, 'Modo leve') }),
        linha({ id: 'desc', ic: 'tela', t: 'Descanso de tela', s: 'relógio e "ATHENA SYSTEM // STANDBY"', dir: val((SAVER.find(x => x[0] === sm) || [0, sm + ' min'])[1]), exp: `<div class="cfg-chips">${SAVER.map(([v, t]) => `<button type="button" class="cfg-chip${v === sm ? ' on' : ''}" data-saver="${v}">${t}</button>`).join('')}</div>` }),
        linha({ id: 'bloq', ic: 'cadeado', t: 'Bloquear ao sair do descanso', s: 'pede a senha quando o Senhor volta', dir: tog('bloq', !!bloq, 'Bloquear ao sair do descanso') }),
      ]);
    },
    liga(box) {
      $$('[data-pop]', box).forEach(b => b.onclick = () => { setPopStyle(b.dataset.pop); pinta(); salvo(); });
      $$('[data-esc]', box).forEach(b => b.onclick = async () => {
        const k = b.dataset.esc, v = b.dataset.v;
        P.shell = { ...(P.shell || {}), [k]: v }; pinta();
        const r = await api('/api/os/shell/prefs', { [k]: v });
        if (r && r.ok !== false) { await aplicaTema(r); pinta(); salvo(); } else avisa((r && r.erro) || 'Não consegui salvar.', true);
      });
      $$('[data-cor]', box).forEach(b => b.onclick = (e) => { e.stopPropagation(); setAccent(b.dataset.cor); pinta(); salvo(); });
      const ci = $('.cfg-corin', box); ci && ci.addEventListener('change', () => { setAccent(ci.value); pinta(); salvo(); });
      $$('[data-saver]', box).forEach(b => b.onclick = () => { velho.muda('saver-min', b.dataset.saver); try { setSaverMin(+b.dataset.saver); } catch (_) {} pinta(); salvo(); });
      segs(box, {
        orb: (v) => { velho.muda('orb-visual', v); pinta(); salvo(); },
        barra: async (v) => { const r = await Shell.mudaPosicao(v); if (r && r.ok && AthenaOS.estado) AthenaOS.estado.barra = r.posicao; pinta(); salvo(); },
        tam: async (v) => {
          if (AthenaOS.estado) AthenaOS.estado.tamanho = v; pinta();
          const r = await api('/api/os/opcoes', { tamanho: v });
          if (r && r.reabre) logLine('info', 'reabrindo a tela no tamanho novo…');
          salvo();
        },
        jan: async (v) => {
          if (AthenaOS.estado) AthenaOS.estado.janelas = v; pinta();
          const r = await api('/api/os/opcoes', { janelas: v });
          if (r && r.ok && AthenaOS.estado) { AthenaOS.estado.janelas = r.janelas; AthenaOS.estado.efeitos_estado = r.efeitos_estado; }
          if (typeof Shell !== 'undefined' && Shell.atualizaJanelas) setTimeout(Shell.atualizaJanelas, 600);
          pinta(); salvo();
        },
        fps: (v) => { velho.muda('anim-fps', v); pinta(); salvo(); },
        'm-tam': (v) => mouseMuda({ tam: v }),
        'm-cor': (v) => mouseMuda({ cor: v }),
      });
      async function mouseMuda(m) {
        if (m.cor === 'sistema') m.hex = corAtual();
        const x = await api('/api/os/opcoes', { mouse: m });
        if (!x || !x.ok) { avisa((x && x.erro) || 'Não consegui mudar o mouse.', true); return; }
        if (AthenaOS.estado) AthenaOS.estado.mouse = x.mouse; Cursor.aplica(); pinta(); salvo();
        if (x.reabre) logLine('info', 'reabrindo a tela com a setinha nova…');
      }
      const ms = $('[data-sl="mouse"]', box);
      if (ms) {   // velocidade do ponteiro: -10 a 10 (salva e aplica na hora)
        let t = 0;
        ms.addEventListener('input', () => {
          const v = +ms.value; $('[data-slv="mouse"]', box).textContent = v === 0 ? 'normal' : (v < 0 ? 'mais lenta ' : 'mais rápida ') + Math.abs(v * 10) + '%';
          clearTimeout(t); t = setTimeout(async () => { const x = await api('/api/os/opcoes', { mouse: { vel: v } }); if (x && x.ok && AthenaOS.estado) AthenaOS.estado.mouse = x.mouse; salvo(); }, 150);
        });
      }
      $$('[data-flu]', box).forEach(b => b.onclick = async (e) => {
        e.stopPropagation();
        if (b.dataset.flu === 'rodar') { b.disabled = true; b.textContent = 'Testando…'; Fluidez.rodar(() => pinta()); }
        else if (b.dataset.flu === 'copiar') {
          const rel = Fluidez.ultimo(); if (!rel) return;
          try { await navigator.clipboard.writeText(Fluidez.texto(rel)); b.textContent = 'Copiado ✓'; }
          catch (_) { b.textContent = 'Não deu para copiar'; }
          setTimeout(() => { if (b.isConnected) b.textContent = 'Copiar relatório'; }, 1800);
        }
      });
      togs(box, {
        'ap-liq': async (on) => { const r = await api('/api/os/shell/prefs', { liquido: on }); if (r && r.ok !== false) { await aplicaTema(r); pinta(); salvo(); } else avisa((r && r.erro) || 'Não consegui salvar.', true); },
        leve: (on) => { setLite(on); aplicaTema(P.shell); try { localStorage.setItem('athena_lite_auto', '0'); } catch (_) {} pinta(); salvo(); },
        bloq: async (on) => { await api('/api/os/opcoes', { bloquear_descanso: on }); if (AthenaOS.estado) AthenaOS.estado.bloquear_descanso = on; pinta(); salvo(); },
        efe: async (on) => {
          if (AthenaOS.estado) AthenaOS.estado.efeitos = on;
          const r = await api('/api/os/opcoes', { efeitos: on });   // liga/desliga o compositor (leva uns 3 segundos)
          if (r && r.ok && AthenaOS.estado) { AthenaOS.estado.efeitos = r.efeitos; AthenaOS.estado.efeitos_estado = r.efeitos_estado; }
          pinta(); salvo();
        },
      });
    },
  };

  // ================================================================ 7) MUNDO E GLOBO
  const mundo = {
    sub: 'Clima, notícias, globo, voos e mapas.',
    abertas: { clima: true },
    corpo() {
      const cid = try_(() => weatherCity, '') || '', chuva = try_(() => rainAlertOn(), true), bri = try_(() => briefingAuto, true);
      const bm = try_(() => brainMode(), 'auto'), nar = try_(() => narrOn(), true), fv = try_(() => flightsView(), 'ask'), L = try_(() => gpsLoc(), null);
      const BM = { auto: 'Automático', ask: 'Só quando eu pedir', off: 'Desligado' }, FV = { ask: 'Perguntar', globe: 'Globo gigante', map: 'Mapa + globo' };
      return grupo([
        linha({ id: 'clima', ic: 'nuvem', t: 'Clima', s: 'cidade e alertas de chuva', dir: val(h(cid || 'sem cidade')), exp: `
          <div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Alerta de chuva</b><small>avisa antes, com o tempo que falta e se vem com raios</small></span>${tog('chuva', chuva, 'Alerta de chuva')}</div>
          <div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Cidade</b></span><div class="cfg-in-linha curta"><input type="text" data-foco="cidade2" value="${h(cid)}" placeholder="Ex.: Recife" maxlength="60" autocomplete="off">${bt('Salvar', 'cidade')}</div></div>` }),
        linha({ id: 'noti', ic: 'jornal', t: 'Notícias', s: 'briefing ao ligar · faixa no descanso de tela', dir: val(bri ? 'Ligado' : 'Desligado'), exp: `<div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Briefing ao abrir</b><small>ela cumprimenta e mostra os destaques do dia em cartões em volta da esfera</small></span>${tog('bri', bri, 'Briefing ao abrir')}</div>` }),
        linha({ id: 'globo', ic: 'globo', t: 'Globo e Cérebro Athena', s: 'animações no globo · narração das apresentações (atalho V)', dir: val(BM[bm] || 'Automático'), exp: `<div class="cfg-campo"><span class="cfg-campo-t">Animações no globo</span>${seg('brain', [['auto', 'Automático'], ['ask', 'Só quando eu pedir'], ['off', 'Desligado']], bm)}</div>
          <div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Narração por voz</b><small>ela lê as legendas da apresentação em voz alta</small></span>${tog('nar', nar, 'Narração')}</div>` }),
        linha({ id: 'voos', ic: 'aviao', t: 'Voos ao vivo', s: 'como os aviões aparecem', dir: val(FV[fv] || 'Perguntar'), exp: seg('voos', [['ask', 'Perguntar no chat'], ['globe', 'Globo gigante'], ['map', 'Mapa + globo (estilo ISS)']], fv) }),
        linha({ id: 'gps', ic: 'mapa', t: 'GPS e mapa offline', s: 'minha localização: ' + h(L ? (L.label || 'definida') : 'não definida'), exp: `
          <div class="cfg-campo"><span class="cfg-campo-t">Minha localização (de onde as rotas saem)</span><div class="cfg-in-linha"><input type="text" data-foco="gpsend" placeholder="Ex.: Rua do Futuro, 77, Graças, Recife" autocomplete="off">${bt('Salvar', 'gps')}${L ? bt('Apagar', 'gps-x', 'fraco') : ''}</div><small class="cfg-ajuda" data-gpsmsg>${h(L ? '📍 ' + (L.label || '') : 'Ainda não definida: o GPS sai do centro da sua cidade.')}</small></div>
          <div class="cfg-campo cfg-mapa" data-mapa></div>` }),
      ]);
    },
    liga(box) {
      const A = {
        cidade: async () => { const i = $('[data-foco="cidade2"]', raiz); const r = await api('/api/os/ajustes', { acao: 'cidade', cidade: i.value }); if (!r.ok) { avisa(r.erro, true); return; } try { weatherCity = r.cidade; loadWeather(); } catch (_) {} pinta(); },
        gps: async () => { const i = $('[data-foco="gpsend"]', raiz), v = i.value.trim(); if (!v) return; const m = $('[data-gpsmsg]', raiz); m.textContent = 'Procurando…'; const old = document.getElementById('gps-loc-in'); old.value = v; await gpsSetAddress(); pinta(); },
        'gps-x': () => { gpsSaveLoc(null); pinta(); },
      };
      $$('[data-a]', box).forEach(b => b.onclick = (e) => { e.stopPropagation(); A[b.dataset.a] && A[b.dataset.a](b); });
      const ci = $('[data-foco="cidade2"]', box); ci && ci.addEventListener('keydown', (e) => { if (e.key === 'Enter') A.cidade(); });
      const gi = $('[data-foco="gpsend"]', box); gi && gi.addEventListener('keydown', (e) => { if (e.key === 'Enter') A.gps(); });
      togs(box, {
        chuva: (on) => { setRainAlert(on); pinta(); }, bri: (on) => { setBriefingAuto(on); pinta(); }, nar: (on) => { setNarrate(on); pinta(); },
      });
      segs(box, { brain: (v) => { setBrainMode(v); velho.muda('brain-mode', v); pinta(); }, voos: (v) => { setFlightsView(v); velho.muda('flights-view', v); pinta(); } });
      empresta('mapa-cfg', $('[data-mapa]', box));
    },
  };

  // ================================================================ 8) MÚSICA E IMAGENS
  const midia = {
    sub: 'Onde ela toca música e como faz imagens.',
    abertas: { onde: true },
    async carrega() { try { P.dados.img = await api('/api/imagens/config'); } catch (_) {} },
    tick: async () => { const k = try_(() => JSON.stringify(musicActive() && musicNow()), ''); const m = k !== P.dados.mk; P.dados.mk = k; return m; }, tickMs: 3000,
    corpo() {
      P.dados.mk = try_(() => JSON.stringify(musicActive() && musicNow()), '');
      const n = try_(() => musicActive() && musicNow(), null), src = try_(() => musicSource, 'ask'), festa = try_(() => partyQuery, '');
      const img = P.dados.img || { opcoes: [], gerador: 'auto' }, gAt = (img.opcoes || []).find(o => o.id === img.gerador) || { nome: 'Automático' };
      const fonte = try_(() => (M.source || '').toUpperCase(), '') || 'YOUTUBE';
      const eq = `<span class="cfg-eq${n ? ' on' : ''}" aria-hidden="true">${[10, 16, 8, 18, 12, 15, 9].map((x, i) => `<i style="height:${x}px;--d:${i * 90}ms"></i>`).join('')}</span>`;
      const ban = banner({ esq: eq, t: n ? `${h(n.titulo || '')}${n.artista ? ` <span class="cfg-fraco">· ${h(n.artista)}</span>` : ''}` : 'Nada tocando agora', s: n ? `<span class="cfg-crumb">TOCANDO AGORA · ${h(fonte)}</span>` : 'diga "toca Chopin" ou peça uma playlist', dir: bt(n ? 'Abrir player' : 'Tocar algo', 'player') });
      return ban.replace('<span class="cfg-tx"><b class="g">', n ? '<span class="cfg-tx inv"><b class="g">' : '<span class="cfg-tx"><b class="g">') + grupo([
        linha({ id: 'onde', ic: 'nota', t: 'Tocar músicas no', s: 'quando o Senhor não diz onde: "toca Numb"', exp: `<div class="cfg-3c">${[['ask', 'Perguntar', 'YouTube ou Spotify'], ['youtube', 'YouTube', 'sempre'], ['spotify', 'Spotify', 'sempre']].map(([v, t, d]) => `<button type="button" class="cfg-card${src === v ? ' on' : ''}" data-src="${v}"><span class="cfg-tx"><b class="m">${t}</b><small>${d}</small></span></button>`).join('')}</div>` }),
        linha({ id: 'festa', ic: 'festa', t: 'Protocolo festa', s: 'o que tocar quando o Senhor diz "protocolo festa"', dir: val(h(festa || '—')), exp: `<div class="cfg-in-linha"><input type="text" data-foco="festa" value="${h(festa)}" maxlength="80" placeholder="música, artista ou playlist">${bt('Salvar', 'festa')}</div>` }),
        linha({ id: 'ger', ic: 'imagem', t: 'Gerador de imagens', s: 'ordem: Z-Image Turbo → FLUX → Qwen-Image', dir: val(h(gAt.nome)), exp: `<div class="cfg-2g">${(img.opcoes || []).map(o => `<button type="button" class="cfg-card${o.id === img.gerador ? ' on' : ''}" data-ger="${h(o.id)}"><span class="cfg-tx"><b class="m">${h(o.nome)}</b><small>${h(o.desc || '')}</small></span></button>`).join('')}</div>` }),
        linha({ id: 'edi', ic: 'lapis', t: 'Edição de fotos', s: 'Evil: os 11 estilos · outros modos: nitidez e ampliar 2K', exp: '<div class="cfg-ajuda">Anexe, arraste ou cole (Ctrl+V) uma foto na conversa para abrir o editor. No modo Evil aparecem os 11 estilos; nos outros, "Melhorar nitidez" e "Ampliar 2K".</div>' }),
      ]);
    },
    nota: () => nota('imagem', 'Para editar uma foto: anexe, arraste ou cole na conversa.'),
    liga(box) {
      const A = {
        player: () => { fechar(); try { if (musicActive()) { setMusicMode('popup'); } else { const i = document.getElementById('input'); i.value = 'toca '; i.focus(); } } catch (_) {} },
        festa: () => { const i = $('[data-foco="festa"]', raiz); setPartyQuery(i.value); velho.muda('party-query', i.value); pinta(); },
      };
      $$('[data-a]', box).forEach(b => b.onclick = (e) => { e.stopPropagation(); A[b.dataset.a] && A[b.dataset.a](b); });
      const fi = $('[data-foco="festa"]', box); fi && fi.addEventListener('keydown', (e) => { if (e.key === 'Enter') A.festa(); });
      $$('[data-src]', box).forEach(b => b.onclick = () => { setMusicSource(b.dataset.src); velho.muda('music-src', b.dataset.src); pinta(); });
      $$('[data-ger]', box).forEach(b => b.onclick = async () => { try { await Imagens.ajustar(b.dataset.ger); } catch (_) {} await midia.carrega(); pinta(); });
    },
  };

  // ================================================================ 9) MEMÓRIA
  const memoria = {
    sub: 'O que a Athena sabe sobre o Senhor.',
    abertas: { det: true },
    async carrega() { const [m, hb, pd] = await Promise.all([api('/api/memoria'), api('/api/habitos'), api('/api/padroes')]); P.dados.m = m; P.dados.hb = hb; P.dados.pd = pd; P.dados.mcat = P.dados.mcat || 'all'; },
    cabDir() {
      const m = P.dados.m || {}, r = m.resumo || {}, hb = P.dados.hb || {};
      const desde = r.desde || hb.desde, dias = desde ? Math.max(1, Math.round((Date.now() / 1000 - (typeof desde === 'number' ? desde : Date.parse(desde) / 1000)) / 86400)) : 0;
      return `<div class="cfg-stats"><span><b>${(m.fatos || []).length}</b> detalhes</span><span><b>${hb.eventos || 0}</b> hábitos</span><span><b>${dias}</b> dia${dias === 1 ? '' : 's'}</span><span class="cfg-div"></span><span class="cfg-apr">Aprendendo ${tog('apr', r.aprender !== false, 'Aprendendo')}</span></div>`;
    },
    corpo() {
      const m = P.dados.m || { fatos: [], categorias: {}, diario: [] }, cats = m.categorias || {}, fatos = (m.fatos || []).slice().sort((a, b) => String(b.criado || b.quando || '').localeCompare(String(a.criado || a.quando || '')));
      const q = sem(P.dados.mq || ''), cat = P.dados.mcat || 'all';
      const cont = {}; fatos.forEach(f => { cont[f.cat] = (cont[f.cat] || 0) + 1; });
      const ordemCats = Object.keys(cont).sort((a, b) => cont[b] - cont[a]);
      const mostra = P.dados.mtodas ? ordemCats : ordemCats.slice(0, 5);
      const lista = fatos.filter(f => (cat === 'all' || f.cat === cat) && (!q || sem(f.texto).includes(q))).slice(0, 6);
      const quandoF = (f) => { const t = f.criado || f.quando; if (!t) return ''; const d = new Date(t), dd = Math.floor((Date.now() - d) / 864e5); return dd <= 0 ? 'hoje' : dd === 1 ? 'ontem' : dd + ' dias'; };
      const pd = P.dados.pd || {}, hb = P.dados.hb || {};
      return `<label class="cfg-ensina">${sv(I.busca, 16)}<input type="text" data-foco="mq" value="${h(P.dados.mq || '')}" placeholder='Buscar ou ensinar algo: "eu gosto de café sem açúcar"' autocomplete="off" spellcheck="false"><span class="cfg-crumb">ENTER = ENSINAR</span></label>` + grupo([
        linha({ id: 'det', ic: 'cerebro', t: 'Detalhes', s: 'o que o Senhor contou: gostos, projetos, pessoas, datas', dir: val(fatos.length), exp: `<div class="cfg-chips">
            <button type="button" class="cfg-chip${cat === 'all' ? ' on' : ''}" data-mcat="all">Todas <em>${fatos.length}</em></button>
            ${mostra.map(k => `<button type="button" class="cfg-chip${cat === k ? ' on' : ''}" data-mcat="${h(k)}">${h((cats[k] || {}).rotulo || k)} <em>${cont[k]}</em></button>`).join('')}
            ${ordemCats.length > 5 && !P.dados.mtodas ? `<button type="button" class="cfg-chip" data-a="mtodas">+ ${ordemCats.length - 5}</button>` : ''}</div>
          ${lista.length ? lista.map(f => `<div class="cfg-fato" data-fato="${h(f.id)}"><span>${h(f.texto)}</span><span class="cfg-mono">${quandoF(f)}</span></div>`).join('') : `<div class="cfg-ajuda">${q ? 'Nada com isso. Aperte Enter para ensinar.' : 'Ela ainda não guardou nenhum detalhe. Converse, ou ensine algo aqui em cima.'}</div>`}` }),
        linha({ id: 'hab', ic: 'relogio', t: 'Hábitos', s: 'o que o Senhor costuma fazer e quando', dir: val(hb.eventos || 0), chev: true, clique: true }),
        linha({ id: 'pad', ic: 'tendencia', t: 'Padrões', s: 'o que ela percebeu e já se adianta', dir: val((pd.confirmados || []).length + (pd.pendentes || []).length), chev: true, clique: true }),
        linha({ id: 'dia', ic: 'diario', t: 'Diário', s: 'um resumo de cada dia juntos', dir: val((m.diario || []).length), chev: true, clique: true }),
      ]) + `<div class="cfg-bts esq">${bt('Desfazer a última', 'desfazer')}${bt('Exportar', 'exportar')}<span class="cfg-esp"></span>${bt('Apagar tudo', 'apagar', 'perigo')}</div>`;
    },
    nota: () => nota('cadeado', 'Tudo fica guardado só no seu PC. No modo anônimo ela não aprende nada.'),
    clique: { hab: () => { fechar(); Memoria.open(false, 'habitos'); }, pad: () => { fechar(); Memoria.open(false, 'padroes'); }, dia: () => { fechar(); Memoria.open(false, 'diario'); } },
    liga(box) {
      const qi = $('[data-foco="mq"]', box);
      qi.addEventListener('input', () => { P.dados.mq = qi.value; const pos = qi.selectionStart; pinta(); const j = $('[data-foco="mq"]', raiz); j.focus(); j.setSelectionRange(pos, pos); });
      qi.addEventListener('keydown', async (e) => {
        if (e.key !== 'Enter' || !qi.value.trim()) return;
        const r = await api('/api/memoria/fato', { texto: qi.value.trim() });
        if (r.fato) { P.dados.mq = ''; logLine('ok', 'memória: ensinado — ' + r.fato.texto); } else avisa(r.error || 'não guardei', true);
        await memoria.carrega(); pinta();
      });
      $$('[data-mcat]', box).forEach(b => b.onclick = () => { P.dados.mcat = b.dataset.mcat; pinta(); });
      $$('[data-fato]', box).forEach(b => b.onclick = () => { fechar(); Memoria.open(); });
      const A = {
        mtodas: () => { P.dados.mtodas = true; pinta(); },
        desfazer: async (b) => {
          const f = (P.dados.m.fatos || []).slice().sort((a, c) => String(c.criado || '').localeCompare(String(a.criado || '')))[0];
          if (!f) { avisa('não há nada para desfazer'); return; }
          if (!b.classList.contains('arm')) { b.classList.add('arm'); b.textContent = 'Esquecer "' + f.texto.slice(0, 28) + (f.texto.length > 28 ? '…' : '') + '"?'; setTimeout(() => { if (b.isConnected) { b.classList.remove('arm'); b.textContent = 'Desfazer a última'; } }, 4000); return; }
          await fetch('/api/memoria/fato/' + encodeURIComponent(f.id), { method: 'DELETE' }); logLine('ok', 'memória: esquecido — ' + f.texto); await memoria.carrega(); pinta();
        },
        exportar: () => { const a = document.createElement('a'); a.href = '/api/memoria/exportar'; a.download = ''; document.body.appendChild(a); a.click(); a.remove(); },
        apagar: async (b) => {
          if (!b.classList.contains('arm')) { b.classList.add('arm'); b.textContent = 'Clique de novo: apaga TUDO'; setTimeout(() => { if (b.isConnected) { b.classList.remove('arm'); b.textContent = 'Apagar tudo'; } }, 3500); return; }
          await api('/api/memoria/apagar', { confirma: 'APAGAR' }); logLine('warn', 'memória: tudo apagado'); await memoria.carrega(); pinta();
        },
      };
      $$('[data-a]', box).forEach(b => b.onclick = (e) => { e.stopPropagation(); A[b.dataset.a] && A[b.dataset.a](b); });
      $$('[data-tog="apr"]', raiz).forEach(b => b.onclick = async () => { await Memoria.toggleLearn(); await memoria.carrega(); pinta(); });
    },
  };

  // ================================================================ 10) TOR E ANÔNIMO
  const privacidade = {
    titulo: 'Tor e modo anônimo',
    sub: 'Navegar sem deixar rastro.',
    abertas: { tor: true },
    async carrega() { P.dados.an = await api('/api/anonimo'); },
    tick: async () => { const t = try_(() => Tor._est(), {}) || {}; const k = JSON.stringify([t.fase, t.ligado, t.detalhe, t.erro, Math.round(t.progresso || 0), (t.favoritos || []).length, try_(() => Anon.on, false)]); const m = k !== P.dados.tk; P.dados.tk = k; return m; }, tickMs: 1500,
    corpo() {
      const t = try_(() => Tor._est(), {}) || {}, an = P.dados.an || {}, anOn = try_(() => Anon.on, false);
      const fase = t.fase || 'desligado', lig = !!t.ligado;
      const st = fase === 'pronto' ? `<span class="cfg-torst ok"><i></i>CONECTADO${t.detalhe ? ' · ' + h(t.detalhe).toUpperCase() : ''}</span>` : lig ? `<span class="cfg-torst"><i></i>${h((t.detalhe || fase || 'ligando').toUpperCase())}${t.progresso ? ' · ' + Math.round(t.progresso) + '%' : ''}</span>` : t.erro ? `<span class="cfg-torst erro"><i></i>${h(t.erro).toUpperCase()}</span>` : '<span class="cfg-torst des"><i></i>DESLIGADO</span>';
      const favs = (t.favoritos || []);
      const op = (an.opcoes || []).find(o => o.id === an.provedor) || {};
      const INI = { desligado: 'Desligado', ligado: 'Sempre ligado', lembrar: 'Lembra como estava' };
      return grupo([
        linha({ id: 'tor', ic: 'tor', icCor: '#b07ad8', t: 'Modo Tor', s: st, dir: tog('tor', lig, 'Modo Tor', 'data-roxo="1"'), exp: `
          <div class="cfg-ajuda claro">Ela pesquisa e lê sites .onion sem o Tor Browser. Só texto; imagens só com o seu clique.</div>
          <div class="cfg-flex cfg-torlinha"><span class="cfg-chips"><span class="cfg-chip roxo"><b>ahmia</b> já vem pronto</span>${favs.map(f => `<span class="cfg-chip roxo"><b>${h(f.nome)}</b> ${h(f.tipo || 'salvo')}</span>`).join('')}
            ${P.dados.tfav ? `<input type="text" class="cfg-senha" data-foco="fav-nome" placeholder="nome (ex.: torch)" maxlength="30"><input type="text" class="cfg-senha" data-foco="fav-link" placeholder="link .onion">${bt('Salvar', 'fav')}` : '<button type="button" class="cfg-chip trac" data-a="tfav">+ salvar</button>'}</span>
            ${bt('Esquecer logins', 'esquecer')}${bt('Abrir downloads', 'downloads')}</div>
          <div class="cfg-checks"><span>${sv(I.ok, 13)} o site .onion vê a rede Tor, não o seu IP</span><span>${sv(I.ok, 13)} downloads só com a sua confirmação</span><span>${sv(I.ok, 13)} nenhum script das páginas roda aqui</span><span class="aviso"><b>!</b> a IA que responde lê o pedido e o texto das páginas</span></div>` }),
        linha({ id: 'anon', ic: 'mascara', t: 'Modo anônimo', s: 'atalho Ctrl+Shift+X · não usa a memória e não aprende', dir: tog('anon', anOn, 'Modo anônimo') }),
        linha({ id: 'anoncer', ic: 'cerebro', t: 'Cérebro do modo anônimo', s: 'a IA que responde quando ele está ligado', dir: val(h(op.rotulo || 'Automático')), exp: `<div class="cfg-2g">${(an.opcoes || []).map(o => `<button type="button" class="cfg-card${o.id === an.provedor ? ' on' : ''}${o.ok ? '' : ' off'}" data-anp="${h(o.id)}"><span class="cfg-tx"><b class="m">${h(o.rotulo)}</b><small>${h(o.nota || (o.ok ? 'pronto' : ''))}</small></span></button>`).join('')}</div>${an.erro ? `<div class="cfg-erro">${h(an.erro)}</div>` : ''}` }),
        linha({ id: 'anonini', ic: 'desl', t: 'Ao ligar o sistema', s: 'como o modo anônimo começa', dir: val(INI[an.iniciar] || 'Desligado'), exp: seg('anini', [['desligado', 'Começa desligado'], ['ligado', 'Sempre ligado'], ['lembrar', 'Lembra como estava']], an.iniciar || 'desligado') }),
        linha({ id: 'sai', ic: 'olho', t: 'O que sai e o que não sai', s: 'não sai: memória, perfil, conversas · ainda sai: o que o Senhor digita, o IP, as vozes', exp: `<div class="cfg-2col"><div><div class="cfg-campo-t">Com ele ligado, nada disso sai</div><ul class="cfg-ul ok"><li>A memória: fatos, hábitos e padrões</li><li>O seu nome, a sua cidade e o perfil</li><li>As conversas de antes</li><li>O aprendizado (fica pausado)</li><li>Nada fica guardado ao desligar</li></ul></div><div><div class="cfg-campo-t">O que ainda sai</div><ul class="cfg-ul no"><li>O que o Senhor digitar ou falar</li><li>O seu IP (o provedor vê de onde veio)</li><li>As vozes online recebem o texto da resposta</li></ul></div></div>` }),
      ]);
    },
    liga(box) {
      const A = {
        tfav: () => { P.dados.tfav = true; pinta(); const i = $('[data-foco="fav-nome"]', raiz); i && i.focus(); },
        fav: () => { document.getElementById('tor-fav-nome').value = $('[data-foco="fav-nome"]', raiz).value; document.getElementById('tor-fav-link').value = $('[data-foco="fav-link"]', raiz).value; Tor.salvarFav(); P.dados.tfav = false; setTimeout(pinta, 600); },
        esquecer: () => Tor.esquecerTudo(), downloads: () => Tor.abrePasta(),
      };
      $$('[data-a]', box).forEach(b => b.onclick = (e) => { e.stopPropagation(); A[b.dataset.a] && A[b.dataset.a](b); });
      togs(box, { tor: () => { Tor.alternar(); setTimeout(pinta, 500); }, anon: () => { Anon.alternar(); setTimeout(pinta, 700); } });
      $$('[data-anp]', box).forEach(b => b.onclick = async () => { await Anon.ajustar({ provedor: b.dataset.anp }); await privacidade.carrega(); pinta(); });
      segs(box, { anini: async (v) => { await Anon.ajustar({ iniciar: v }); await privacidade.carrega(); pinta(); } });
    },
  };

  // ================================================================ 11) SEGURANÇA
  const seguranca = {
    sub: 'Quem entra e o que a Athena pode fazer.',
    abertas: { pode: true },
    async carrega() { const [gd, g] = await Promise.all([api('/api/os/guardia'), api('/api/os/ajustes')]); P.dados.gd = gd; P.dados.sg = g; },
    corpo() {
      const gd = P.dados.gd || {}, est = try_(() => AthenaOS.estado, {}) || {}, shell = (P.dados.sg || {}).allow_shell;
      const n = (gd.olhados || 0).toLocaleString('pt-BR'), ach = gd.achados || [];
      const ban = gd.rodando ? banner({ ic: 'escudo0', t: 'Protocolo Guardiã: olhando…', s: 'os lugares onde um programa ruim se esconderia', cor: 'verde' })
        : !gd.quando ? banner({ ic: 'escudo0', t: 'Protocolo Guardiã', s: 'ainda não verificou este PC', dir: bt('Verificar agora', 'guardia', 'verde') })
        : ach.length ? banner({ ic: 'escudo0', t: `Protocolo Guardiã: ${ach.length} coisa${ach.length === 1 ? '' : 's'} para olhar`, s: `${quando(gd.quando)} · ${n} itens olhados`, cor: 'erro', dir: bt('Verificar de novo', 'guardia') })
        : banner({ ic: 'escudo', t: 'Protocolo Guardiã: tudo limpo', s: `${quando(gd.quando)} · ${n} itens olhados · nada suspeito`, cor: 'verde', dir: bt('Verificar agora', 'guardia', 'verde') });
      const achados = ach.length ? `<div class="cfg-grupo cfg-pad cfg-achados">${ach.map(a => `<div class="cfg-achado">${sv(I.escudo0, 14)}<span>${h(a)}</span></div>`).join('')}</div>` : '';
      const PODE = [['Abrir sites e programas', 'sozinha'], ['Criar e organizar arquivos', 'sozinha'], ['Rodar comandos no terminal', shell ? 'pede antes' : 'nunca'], ['Apagar arquivos e pastas', 'pede antes'], ['Mexer no disco do Windows', 'nunca']];
      const so = PODE.filter(x => x[1] === 'sozinha').length, pa = PODE.filter(x => x[1] === 'pede antes').length, nu = PODE.length - so - pa;
      const senha = !!est.senha, saver = try_(() => saverMin, 5);
      return ban + achados + grupo([
        linha({ id: 'pode', ic: 'mao', t: 'O que a Athena pode fazer sozinha', s: `${so} sozinha · ${pa} pede antes · ${nu} nunca`, exp: PODE.map(([t, k]) => `<div class="cfg-pode"><span>${t}</span><span class="cfg-pill ${k === 'sozinha' ? 'verde' : k === 'nunca' ? 'verm' : 'branco'}">${k}</span></div>`).join('') }),
        linha({ id: 'pedir', ic: 'cadeado', t: 'Pedir senha ao ligar', s: senha ? 'tela de bloqueio' : 'primeiro crie uma senha (em "Trocar a senha")', dir: tog('pedir', senha && est.pedir_senha !== false, 'Pedir senha ao ligar') }),
        linha({ id: 'vozd', ic: 'mic', t: 'Destravar pela voz', s: '"Athena, sou eu"', dir: breve + tog('vozd', false, 'Destravar pela voz', 'disabled') }),
        linha({ id: 'bdesc', ic: 'tela', t: 'Bloquear depois do descanso de tela', s: saver ? `quando ninguém mexe por ${saver} min` : 'o descanso de tela está desligado (Aparência)', dir: tog('bdesc', !!est.bloquear_descanso && senha, 'Bloquear depois do descanso') }),
        linha({ id: 'senha', ic: 'chave', t: senha ? 'Trocar a senha' : 'Criar uma senha', s: 'a senha do sistema', chev: true, clique: true }),
      ]);
    },
    nota: () => nota('cadeado', 'O disco do Windows fica só para leitura: a Athena olha, mas nunca muda nada nele.'),
    clique: { senha: () => { fechar(); try { AthenaOS.senhaJanela(); } catch (_) {} } },
    tick: async () => { if (!(P.dados.gd && P.dados.gd.rodando)) return false; P.dados.gd = await api('/api/os/guardia'); return true; }, tickMs: 800,
    liga(box) {
      $$('[data-a="guardia"]', box).forEach(b => b.onclick = async () => { P.dados.gd = { ...(P.dados.gd || {}), rodando: true }; pinta(); P.dados.gd = await api('/api/os/guardia', {}); pinta(); });
      const est = try_(() => AthenaOS.estado, {}) || {};
      togs(box, {
        pedir: async (on) => { if (!est.senha) { fechar(); AthenaOS.senhaJanela(); return; } await api('/api/os/opcoes', { pedir_senha: on }); est.pedir_senha = on; pinta(); },
        bdesc: async (on) => { if (!est.senha) { fechar(); AthenaOS.senhaJanela(); return; } await api('/api/os/opcoes', { bloquear_descanso: on }); est.bloquear_descanso = on; pinta(); },
      });
    },
  };

  // ================================================================ VPN absoluta (Proton grátis, WireGuard + trava)
  const fmtB = (n) => n >= 1e9 ? (n / 1e9).toFixed(1).replace('.', ',') + ' GB' : n >= 1e6 ? Math.round(n / 1e6) + ' MB' : Math.round((n || 0) / 1e3) + ' KB';
  const vpnChave = (d) => JSON.stringify([d.configurada, d.ligada, d.conectada, d.trava, d.dns_ok, d.rede_local, d.nome, d.servidor, !!d.liberado_s, d.ip, (d.arquivos || []).map(a => a.arquivo), d.sem_suporte]);
  function arma(b, txt, fn) {   // clique duas vezes nas ações que mexem na internet
    if (!b.classList.contains('arm')) { const t0 = b.innerHTML; b.classList.add('arm'); b.textContent = txt; setTimeout(() => { if (b.isConnected) { b.classList.remove('arm'); b.innerHTML = t0; } }, 3800); return; }
    fn();
  }
  const vpn = {
    titulo: 'VPN',
    sub: 'Tudo o que sai do PC passa pela VPN. Se ela cair, a internet para: nada sai pelo IP de casa.',
    abertas: { teste: true, passos: true, arq: true },
    async carrega() { P.dados.v = await api('/api/os/vpn?novo=1'); P.dados.vk = vpnChave(P.dados.v || {}); },
    tickMs: 1500,
    async tick() {
      const d = await api('/api/os/vpn'); if (!d || !d.ok) return false;
      P.dados.v = d; const k = vpnChave(d);
      if (k !== P.dados.vk) { P.dados.vk = k; return true; }
      // só números mudaram: troca no lugar (sem redesenhar a página)
      const set = (q, t) => { const e = $(`[data-vpn="${q}"]`, raiz); if (e) e.textContent = t; };
      set('rx', fmtB(d.rx)); set('tx', fmtB(d.tx)); set('bloq', String(d.bloqueados || 0)); set('hs', d.handshake_s != null ? 'há ' + d.handshake_s + ' s' : '—');
      set('lib', d.liberado_s ? `faltam ${Math.floor(d.liberado_s / 60)}:${String(d.liberado_s % 60).padStart(2, '0')}` : '');
      return false;
    },
    corpo() {
      const d = P.dados.v || {};
      if (d.sem_suporte) return banner({ ic: 'escudo0', t: 'A VPN chega com a próxima versão do sistema', s: 'Atualize o Athena System (ISO novo) para ligar a VPN absoluta.' });
      if (!d.configurada) {
        const arqs = d.arquivos || [];
        return banner({ ic: 'escudo0', t: 'Sem VPN', s: 'Configure uma vez: depois ela liga sozinha toda vez que o PC ligar, antes de qualquer coisa sair para a internet.' }) + grupo([
          linha({ id: 'passos', ic: 'livro', t: 'Como pegar a VPN grátis (Proton)', s: '3 passos, uma vez só', exp: `
            <ol class="cfg-vpn-passos">
              <li><b>Crie a conta grátis</b> da Proton VPN (plano Free: sem limite de dados). ${bt('Abrir o site da Proton', 'site')}</li>
              <li>Na conta: <b>Downloads → WireGuard configuration</b> → plataforma <b>GNU/Linux</b> → um servidor <b>Free</b> → <b>Create</b> → <b>Download</b>.</li>
              <li>Volte aqui: a Athena acha o arquivo na pasta Downloads sozinha.</li>
            </ol>` }),
          linha({ id: 'arq', ic: 'chave', t: 'Arquivo da VPN', s: arqs.length ? `achei ${arqs.length === 1 ? 'um arquivo' : arqs.length + ' arquivos'} na pasta Downloads` : 'nenhum arquivo .conf em Downloads ainda', exp: `
            ${arqs.map(a => `<div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">${h(a.arquivo)}</b><small>baixado ${quando(a.quando)}</small></span>${bt('Usar este', 'usar', 'prim').replace('data-a="usar"', `data-a="usar" data-arq="${h(a.arquivo)}"`)}</div>`).join('')}
            <div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Está em outro lugar?</b><small>escolha o arquivo .conf do WireGuard</small></span><label class="cfg-bt cfg-arq-bt">Escolher arquivo…<input type="file" accept=".conf,text/plain" data-vpn-arq hidden></label></div>
            <div class="cfg-vpn-msg" data-vpn-msg></div>` }),
        ]);
      }
      const ip = d.ip || {};
      const st = d.conectada ? 'protegido' : d.liberado_s ? 'liberado' : d.ligada ? 'conectando' : 'desligada';
      const ban = st === 'protegido' ? banner({ esq: `<span class="cfg-ban-ic verde">${ic('escudo', 26)}</span>`, t: 'Protegido', cor: 'verde',
          s: ip.ip ? `os sites veem <b>${h(ip.ip)}</b> · ${h([ip.cidade, ip.pais].filter(Boolean).join(', '))}${ip.org ? ' · ' + h(ip.org) : ''}` : 'conectado · conferindo o IP que os sites veem…' })
        : st === 'liberado' ? banner({ ic: 'wifi', t: 'Login do Wi‑Fi liberado', s: '<span data-vpn="lib"></span> · só esta rede, só para o login · depois a VPN volta sozinha', dir: bt('Já entrei: voltar a VPN', 'voltar', 'prim') })
        : st === 'conectando' ? banner({ ic: 'escudo0', t: 'Conectando à VPN…', cor: 'erro', s: 'Enquanto ela não conecta, a internet fica bloqueada: nada sai pelo IP de casa. Sem internet no Wi‑Fi? Ela conecta assim que a rede voltar.' })
        : banner({ ic: 'escudo0', t: 'VPN desligada', s: 'A internet está saindo pelo IP de casa.', dir: bt('Ligar a VPN', 'ligar', 'prim') });
      const ck = (ok, t, sub) => `<div class="cfg-vpn-ck ${ok ? 'ok' : 'nao'}">${ic(ok ? 'ok' : 'x', 15)}<span><b>${t}</b>${sub ? `<small>${sub}</small>` : ''}</span></div>`;
      const lig = d.ligada;
      return ban + grupo([
        linha({ id: 'teste', ic: 'escudo', t: 'Teste de vazamento', s: lig ? (d.trava && (d.dns_ok || !d.conectada) ? 'nada vaza: IP, DNS, IPv6 e WebRTC' : 'tem algo errado: veja abaixo') : 'a VPN está desligada', dir: lig && d.trava ? val('Trava ligada') : '', exp: `
          ${ck(lig && d.trava, 'Trava ligada: nada sai fora da VPN', lig ? `<span data-vpn="bloq">${d.bloqueados || 0}</span> tentativas barradas desde que o PC ligou` : 'ligue a VPN')}
          ${ck(lig && (d.dns_ok || !d.conectada) && d.trava, 'DNS só pela VPN', d.conectada ? 'perguntas de site vão para ' + h((d.dns || []).join(', ')) + ', dentro do túnel' : 'DNS fora do túnel é barrado pela trava')}
          ${ck(lig && d.trava, 'IPv6 fora da VPN bloqueado', 'o IPv6 de casa não sai (o da VPN, quando tem, vai pelo túnel)')}
          ${ck(true, 'WebRTC sem o IP de casa', 'Firefox e o Chrome da Athena só mostram o IP da VPN para chamadas de vídeo')}
          ${ck(lig, 'Liga sozinha antes da rede', 'quando o PC liga, a trava entra antes do Wi‑Fi: do primeiro pacote em diante')}` }),
        linha({ id: 'srv', ic: 'globo', t: 'Servidor', s: `${h(d.nome || 'Servidor VPN')} · ${h(d.servidor || '')}`, dir: d.conectada ? val('Conectado') : '', exp: `
          <div class="cfg-vpn-num"><span>Último contato<b data-vpn="hs">${d.handshake_s != null ? 'há ' + d.handshake_s + ' s' : '—'}</b></span><span>Recebido<b data-vpn="rx">${fmtB(d.rx)}</b></span><span>Enviado<b data-vpn="tx">${fmtB(d.tx)}</b></span><span>Endereço na VPN<b>${h((d.enderecos || [])[0] || '—')}</b></span></div>
          <div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">Trocar de servidor</b><small>baixe outro arquivo na conta da Proton (Downloads → WireGuard configuration) e escolha aqui</small></span><label class="cfg-bt cfg-arq-bt">Escolher arquivo…<input type="file" accept=".conf,text/plain" data-vpn-arq hidden></label></div>
          ${(d.arquivos || []).map(a => `<div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">${h(a.arquivo)}</b><small>achei em Downloads · baixado ${quando(a.quando)}</small></span>${bt('Usar este', 'usar').replace('data-a="usar"', `data-a="usar" data-arq="${h(a.arquivo)}"`)}</div>`).join('')}
          <div class="cfg-vpn-msg" data-vpn-msg></div>` }),
        linha({ id: 'portal', ic: 'wifi', t: 'Wi‑Fi com página de login', s: 'hotel, aeroporto, shopping: libera 2 minutos só para fazer o login', exp: `
          <div class="cfg-ajuda">Essas redes pedem um login numa página antes de dar internet, e com a trava essa página não abre. <b>Liberar</b> deixa só esta rede sem a VPN por <b>2 minutos</b>: nesse tempo o Wi‑Fi do lugar vê o seu IP. Depois a VPN volta sozinha (ou clique em "Já entrei").</div>
          <div class="cfg-campo cfg-flex"><span class="cfg-tx"><b class="m">${d.liberado_s ? 'Liberado' : 'Liberar para o login'}</b><small>${d.liberado_s ? '<span data-vpn="lib"></span>' : 'use só em rede pública que pede login'}</small></span>${d.liberado_s ? bt('Já entrei: voltar a VPN', 'voltar', 'prim') : lig ? bt('Liberar 2 minutos', 'liberar') : ''}</div>` }),
        linha({ id: 'lan', ic: 'tela', t: 'Rede de casa', s: 'impressora, TV e celular na mesma rede · nada disso sai para a internet', dir: tog('lan', d.rede_local, 'Rede de casa') }),
        linha({ id: 'lig', ic: 'raio', t: lig ? 'Desligar a VPN' : 'Ligar a VPN', s: lig ? 'a internet passa a sair pelo IP de casa' : 'liga agora e em todo boot, antes da rede', dir: lig ? bt('Desligar', 'desl', 'perigo') : bt('Ligar', 'ligar', 'prim') }),
        linha({ id: 'rem', ic: 'x', t: 'Remover a VPN', s: 'apaga o arquivo e a chave deste PC (a conta na Proton continua)', dir: bt('Remover', 'rem', 'perigo') }),
      ]);
    },
    nota: () => nota('cadeado', 'A chave da VPN fica só neste PC, guardada pelo sistema (só o administrador lê). Ela nunca vai para a conversa, a IA ou o registro.'),
    liga(box) {
      const msgEl = () => $('[data-vpn-msg]', box);
      const diz = (t, erro) => { const m = msgEl(); if (m) { m.textContent = t || ''; m.classList.toggle('erro', !!erro); } };
      const recarrega = async () => { await vpn.carrega(); pinta(); };
      async function depoisDeImportar(r) {
        if (!r.ok) { diz(r.erro || 'não deu certo', true); return; }
        diz('Arquivo aceito: ' + (r.nome || '') + (r.apagado ? ' (o arquivo saiu de Downloads; a VPN guardou a cópia dela)' : '') + '. Ligando a VPN…');
        if (!(P.dados.v && P.dados.v.ligada)) { const l = await api('/api/os/vpn', { acao: 'ligar' }); if (!l.ok) diz(l.erro || 'não ligou', true); }
        try { AthenaOS.aviso('VPN configurada', (r.nome || 'Servidor') + ': a trava está ligada.', 'ok'); } catch (_) {}
        await recarrega();
      }
      const A = {
        site: () => { try { window.__abreFora ? window.__abreFora('https://account.protonvpn.com/signup?plan=free') : window.open('https://account.protonvpn.com/signup?plan=free'); } catch (_) {} },
        usar: async (b) => { b.disabled = true; b.textContent = 'Conferindo…'; depoisDeImportar(await api('/api/os/vpn', { acao: 'importar', arquivo: b.dataset.arq })); },
        ligar: async (b) => { b.disabled = true; b.textContent = 'Ligando…'; const r = await api('/api/os/vpn', { acao: 'ligar' }); if (!r.ok) avisa(r.erro, true); await recarrega(); },
        desl: (b) => arma(b, 'Clique de novo: sai pelo IP de casa', async () => { const r = await api('/api/os/vpn', { acao: 'desligar' }); if (!r.ok) avisa(r.erro, true); await recarrega(); }),
        rem: (b) => arma(b, 'Clique de novo para apagar', async () => { const r = await api('/api/os/vpn', { acao: 'remover' }); if (!r.ok) avisa(r.erro, true); await recarrega(); }),
        liberar: (b) => arma(b, 'Clique de novo: 2 min sem VPN', async () => { const r = await api('/api/os/vpn', { acao: 'liberar' }); if (!r.ok) avisa(r.erro, true); await recarrega(); }),
        voltar: async (b) => { b.disabled = true; const r = await api('/api/os/vpn', { acao: 'voltar' }); if (!r.ok) avisa(r.erro, true); await recarrega(); },
      };
      $$('[data-a]', box).forEach(b => { b.onclick = (e) => { e.stopPropagation(); A[b.dataset.a] && A[b.dataset.a](b); }; });
      $$('[data-vpn-arq]', box).forEach(inp => inp.onchange = () => {
        const f = inp.files && inp.files[0]; inp.value = '';
        if (!f) return;
        if (f.size > 8000) { diz('Esse arquivo é grande demais para ser um .conf do WireGuard.', true); return; }
        const rd = new FileReader();
        rd.onload = async () => { diz('Conferindo o arquivo…'); depoisDeImportar(await api('/api/os/vpn', { acao: 'importar', texto: String(rd.result || ''), nome: f.name.replace(/\.conf$/i, '') })); };
        rd.readAsText(f);
      });
      togs(box, { lan: async (on) => { const r = await api('/api/os/vpn', { acao: 'rede_local', on }); if (!r.ok) avisa(r.erro, true); await recarrega(); salvo(); } });
      const d = P.dados.v || {};
      const lib = $('[data-vpn="lib"]', box); if (lib && d.liberado_s) lib.textContent = `faltam ${Math.floor(d.liberado_s / 60)}:${String(d.liberado_s % 60).padStart(2, '0')}`;
    },
  };
  // ================================================================ BARRA E DOCA (a barra nova do Athena System 2.0)
  const barraDoca = {
    sub: 'Estilo, tamanho e comportamento da barra e da doca.',
    async carrega() { await aplicaTema(); },
    cabDir: () => `<span class="cfg-salvo" aria-live="polite"><i></i>SALVO</span>`,
    corpo() {
      const p = P.shell || {};
      const est = p.estilo || 'athena', mac = est === 'mac';
      const escolha = (v, rotulo, prev) => `<button type="button" class="cfg-esc grande${v === est ? ' on' : ''}" data-est="${v}" aria-pressed="${v === est}"><span class="cfg-esc-prev">${prev}</span><span class="cfg-esc-t">${rotulo}</span></button>`;
      const prevAthena = '<span class="cfg-mini-barra athena"><i class="c"></i><i class="c f"></i><i class="o"></i><i class="c a"></i><i class="c b"></i></span>';
      const prevMac = '<span class="cfg-mini-barra mac"><i class="t"></i><i class="dk"></i></span>';
      return `<div class="cfg-grupo cfg-mac">
          <div class="cfg-l"><div class="cfg-l-cab alto"><span class="cfg-tx"><b>Estilo</b><small>${mac ? 'barra em cima com o nome do app e doca embaixo' : 'cápsulas de vidro com a esfera no centro'}</small></span>
            <span class="cfg-escs">${escolha('athena', 'Athena', prevAthena)}${escolha('mac', 'macOS', prevMac)}</span></div></div>
          <div class="cfg-l"><div class="cfg-l-cab"><span class="cfg-tx"><b>Tamanho</b><small>dos ícones da ${mac ? 'doca' : 'barra'}</small></span><span style="width:240px">${seg('b-tam', [['p', 'Pequeno'], ['m', 'Médio'], ['g', 'Grande']], p.tamanho || 'm')}</span></div></div>
          ${mac ? '' : `<div class="cfg-l"><div class="cfg-l-cab"><span class="cfg-tx"><b>Posição da esfera</b><small>no meio da tela ou no canto esquerdo</small></span><span style="width:220px">${seg('b-al', [['centro', 'Centro'], ['esquerda', 'Esquerda']], p.alinhamento || 'centro')}</span></div></div>`}
        </div>
        ${mac ? `<div class="cfg-grupo cfg-mac">
          <div class="cfg-l"><div class="cfg-l-cab"><span class="cfg-ic" style="${estiloIc('brilho')}">${ic('brilho')}</span><span class="cfg-tx"><b>Ampliar ao passar o mouse</b><small>os ícones da doca crescem perto do ponteiro</small></span>${tog('b-amp', p.doca_ampliar !== false, 'Ampliar ao passar o mouse')}</div></div>
          <div class="cfg-l"><div class="cfg-l-cab"><span class="cfg-ic" style="${estiloIc('setaB')}">${ic('setaB')}</span><span class="cfg-tx"><b>Ocultar e mostrar a doca automaticamente</b><small>ela some e volta quando o mouse encosta embaixo</small></span>${tog('b-ocu', !!p.doca_ocultar, 'Ocultar a doca')}</div></div>
        </div>` : `<div class="cfg-grupo cfg-mac">
          <div class="cfg-l"><div class="cfg-l-cab"><span class="cfg-ic" style="${estiloIc('busca')}">${ic('busca')}</span><span class="cfg-tx"><b>Campo "Perguntar ou buscar"</b><small>na cápsula da esquerda (sem ele, só a lupa)</small></span>${tog('b-busca', p.mostrar_busca !== false, 'Campo de busca')}</div></div>
          <div class="cfg-l"><div class="cfg-l-cab"><span class="cfg-ic" style="${estiloIc('janelas')}">${ic('janelas')}</span><span class="cfg-tx"><b>Mostrar o título das janelas</b><small>cada janela vira um botão com o nome dela</small></span>${tog('b-rot', !!p.rotulos, 'Mostrar o título das janelas')}</div></div>
        </div>`}
        <div class="cfg-grupo cfg-mac">
          <div class="cfg-l"><div class="cfg-l-cab"><span class="cfg-ic" style="${estiloIc('relogio')}">${ic('relogio')}</span><span class="cfg-tx"><b>Segundos no relógio</b><small>${mac ? 'na barra de cima' : 'na bandeja'}</small></span>${tog('b-seg', !!p.segundos_relogio, 'Segundos no relógio')}</div></div>
        </div>
        <div class="cfg-grupo cfg-mac">
          <div class="cfg-l"><div class="cfg-l-cab"><span class="cfg-ic" style="${estiloIc('paleta')}">${ic('paleta')}</span><span class="cfg-tx"><b>Área de trabalho nova</b><small>${p.mesa_nova === false ? 'desligada: a barra antiga, dentro da Athena' : 'barras de vidro, widgets e o painel da Athena (desligue para voltar à tela clássica)'}</small></span>${tog('b-mesa', p.mesa_nova !== false, 'Área de trabalho nova')}</div></div>
          <div class="cfg-l"><div class="cfg-l-cab"><span class="cfg-ic" style="${estiloIc('tela')}">${ic('tela')}</span><span class="cfg-tx"><b>Ao ligar, abrir</b><small>${typeof Mesa !== 'undefined' && Mesa.nova ? 'só a área de trabalho, ou já com o painel da Athena aberto' : 'vale quando a área de trabalho nova estiver ligada'}</small></span><span style="width:300px">${seg('b-inicio', [['mesa', 'Área de trabalho'], ['jarvis', 'Painel da Athena']], typeof Mesa !== 'undefined' && Mesa.ativo ? Mesa.inicio() : 'mesa')}</span></div></div>
        </div>
        ${nota('janelas', 'Atalhos: Super abre o menu de apps · Super+A a central rápida · Super+J o painel da Athena · Super+Z o encaixe de janelas · Super+Tab a visão de tarefas · Alt+Tab troca de janela.')}`;
    },
    liga(box) {
      const muda = async (m) => {
        P.shell = { ...(P.shell || {}), ...m }; pinta();
        const r = await api('/api/os/shell/prefs', m);
        if (r && r.ok !== false) { P.shell = r; pinta(); salvo(); } else avisa((r && r.erro) || 'Não consegui salvar.', true);
      };
      $$('[data-est]', box).forEach(b => b.onclick = () => muda({ estilo: b.dataset.est }));
      segs(box, { 'b-tam': (v) => muda({ tamanho: v }), 'b-al': (v) => muda({ alinhamento: v }), 'b-inicio': (v) => { if (typeof Mesa !== 'undefined' && Mesa.ativo) { Mesa.inicio(v); salvo(); } } });
      togs(box, {
        'b-amp': (on) => muda({ doca_ampliar: on }), 'b-ocu': (on) => muda({ doca_ocultar: on }),
        'b-busca': (on) => muda({ mostrar_busca: on }), 'b-rot': (on) => muda({ rotulos: on }), 'b-seg': (on) => muda({ segundos_relogio: on }),
        'b-mesa': (on) => muda({ mesa_nova: on }),
      });
    },
  };

  // ================================================================ PAPEL DE PAREDE
  // Os do sistema (claro e escuro de cada um, trocam com o tema) e a imagem do Senhor. A imagem é reduzida aqui mesmo
  // (no máximo 3840 px, JPEG) antes de ir para o servidor, que confere, tira os dados da foto (GPS, câmera) e guarda.
  const PAPEIS = [
    ['liquido', 'Líquido', 'as faixas de vidro do Athena System'], ['aurora', 'Aurora', 'aurora boreal sobre o lago e as montanhas'],
    ['mare', 'Maré', 'a luz dançando no fundo da água rasa'], ['orbita', 'Órbita', 'o planeta visto do espaço, com o sol na borda'],
    ['seda', 'Seda', 'um tecido de cetim em dobras'], ['dunas', 'Dunas', 'dunas de areia branca, e prateadas sob a lua'],
  ];
  const papel = {
    sub: 'O fundo da área de trabalho. Cada um tem uma versão clara e uma escura, que trocam junto com o tema.',
    previa: null, enviando: false, erro: '',
    async carrega() { await aplicaTema(); },
    cabDir: () => `<span class="cfg-salvo" aria-live="polite"><i></i>SALVO</span>`,
    corpo() {
      const p = P.shell || {}, urls = p.papel_urls || {};
      const atual = urls.nome || p.papel || 'liquido';
      const h0 = new Date().getHours();
      const temaAgora = p.tema === 'escuro' || (p.tema === 'auto' && (h0 < 6 || h0 >= 18)) ? 'escuro' : 'claro';
      const ver = this.previa || temaAgora;
      const mini = (n, t) => n === 'meu' ? (urls.meu_mini || '') : `/static/shell/papeis/${n}-${t}-mini.jpg`;
      const info = PAPEIS.find(x => x[0] === atual) || ['meu', 'Sua imagem', 'a mesma imagem no claro e no escuro'];
      const grande = atual === 'meu' ? mini('meu') : `/static/shell/papeis/${atual}-${ver}-mini.jpg`;
      const tile = ([n, nome]) => `<button type="button" class="pp-t${n === atual ? ' on' : ''}" data-papel="${n}" aria-pressed="${n === atual}" title="${h(nome)}">
          <span class="pp-img"><i style="background-image:url('${mini(n, 'claro')}')"></i><i class="esc" style="background-image:url('${mini(n, 'escuro')}')"></i><b class="pp-ok">${ic('ok', 12)}</b></span>
          <span class="pp-n">${h(nome)}</span></button>`;
      const temMeu = !!urls.meu_mini;
      return `<div class="cfg-grupo cfg-mac pp-hero">
          <div class="pp-tela" style="--img:url('${grande}')">
            <span class="pp-tela-img"></span>
            <span class="pp-w a"></span><span class="pp-w b"></span><span class="pp-w c"></span>
            <span class="pp-barra"><i></i><i></i><i class="o"></i><i></i><i></i></span>
          </div>
          <div class="pp-info">
            <span class="cfg-tx"><b>${h(info[1])}</b><small>${h(info[2])}</small></span>
            ${atual === 'meu' ? '' : `<span style="width:200px">${seg('pp-ver', [['claro', 'Claro'], ['escuro', 'Escuro']], ver)}</span>`}
          </div>
        </div>
        <div class="cfg-grupo cfg-mac pp-grupo">
          <span class="pp-tit">Do sistema</span>
          <div class="pp-grade">${PAPEIS.map(tile).join('')}</div>
        </div>
        <div class="cfg-grupo cfg-mac pp-grupo pp-meu-g">
          <span class="pp-tit">Sua imagem</span>
          ${temMeu ? `<div class="pp-meu">
              ${tile(['meu', 'Sua imagem']).replace(`<i class="esc" style="background-image:url('${mini('meu')}')"></i>`, '')}
              <div class="pp-meu-a"><span class="cfg-tx"><b>Uma imagem sua</b><small>JPG, PNG ou WEBP · fica só neste PC, sem os dados da foto</small></span>
                <span class="pp-bts">${bt(ic('imagem', 15) + 'Trocar…', 'pp-escolher')}${bt(ic('lixo', 15) + 'Remover', 'pp-remover')}</span></div>
            </div>` : `<button type="button" class="pp-solta" data-b="pp-escolher">
              <span class="pp-solta-ic">${ic('imagem', 26)}</span>
              <span class="cfg-tx"><b>Escolher uma imagem…</b><small>ou arraste uma foto para cá · JPG, PNG ou WEBP · fica só neste PC, sem os dados da foto (GPS, câmera)</small></span>
            </button>`}
          ${this.enviando ? `<div class="pp-env"><span class="pp-gira"></span>Preparando a imagem…</div>` : ''}
          ${this.erro ? `<div class="cfg-erro">${h(this.erro)}</div>` : ''}
          <input type="file" class="pp-arq" accept="image/jpeg,image/png,image/webp,image/gif,image/bmp" hidden>
        </div>`;
    },
    liga(box) {
      const pg = this;
      const escolhe = async (n) => {
        if (n === (P.shell.papel_urls || {}).nome) return;
        const antes = P.shell;
        P.shell = { ...P.shell, papel: n, papel_urls: { ...(P.shell.papel_urls || {}), nome: n } }; pg.previa = null; pinta();
        const r = await api('/api/os/shell/prefs', { papel: n });
        if (r && r.ok !== false) { P.shell = r; pinta(); salvo(); } else { P.shell = antes; pinta(); avisa((r && r.erro) || 'Não consegui trocar o papel de parede.', true); }
      };
      $$('[data-papel]', box).forEach(b => b.onclick = () => escolhe(b.dataset.papel));
      segs(box, { 'pp-ver': (v) => { pg.previa = v; pinta(); } });
      const arq = $('.pp-arq', box);
      $$('[data-a="pp-escolher"], [data-b="pp-escolher"]', box).forEach(b => b.onclick = () => arq.click());
      arq.onchange = () => { if (arq.files && arq.files[0]) envia(arq.files[0]); };
      const rem = $('[data-a="pp-remover"]', box);
      if (rem) rem.onclick = async () => {
        const r = await api('/api/os/shell/papel', { remover: true });
        if (r && r.ok !== false) { P.shell = r; pinta(); salvo(); }
      };
      // arrastar uma foto para a página
      const alvo = $('.pp-meu-g', box);
      box.ondragover = (e) => { if ([...(e.dataTransfer.items || [])].some(i => i.kind === 'file')) { e.preventDefault(); alvo.classList.add('solta'); } };
      box.ondragleave = (e) => { if (!box.contains(e.relatedTarget)) alvo.classList.remove('solta'); };
      box.ondrop = (e) => { e.preventDefault(); alvo.classList.remove('solta'); const f = e.dataTransfer.files && e.dataTransfer.files[0]; if (f) envia(f); };
      async function envia(f) {
        if (!/^image\/(jpeg|png|webp|gif|bmp)$/.test(f.type)) { pg.erro = 'Esse arquivo não é uma imagem que eu consiga usar (JPG, PNG ou WEBP).'; pinta(); return; }
        if (f.size > 60 * 1024 * 1024) { pg.erro = 'Imagem grande demais (máximo 60 MB).'; pinta(); return; }
        pg.erro = ''; pg.enviando = true; pinta();
        try {
          const bmp = await createImageBitmap(f, { imageOrientation: 'from-image' });
          if (bmp.width < 320 || bmp.height < 200) throw new Error('pequena');
          const k = Math.min(1, 3840 / Math.max(bmp.width, bmp.height));
          const cv = document.createElement('canvas'); cv.width = Math.round(bmp.width * k); cv.height = Math.round(bmp.height * k);
          const g = cv.getContext('2d'); g.imageSmoothingQuality = 'high'; g.fillStyle = '#0b1a2e'; g.fillRect(0, 0, cv.width, cv.height); g.drawImage(bmp, 0, 0, cv.width, cv.height);
          bmp.close && bmp.close();
          const dados = cv.toDataURL('image/jpeg', 0.92);
          const r = await api('/api/os/shell/papel', { imagem: dados });
          pg.enviando = false;
          if (r && r.ok !== false) { P.shell = r; pg.previa = null; pinta(); salvo(); }
          else { pg.erro = (r && r.erro) || 'Não consegui usar essa imagem.'; pinta(); }
        } catch (e) {
          pg.enviando = false;
          pg.erro = e && e.message === 'pequena' ? 'Imagem pequena demais (mínimo 320 × 200).' : 'Não consegui abrir essa imagem.';
          pinta();
        }
      }
    },
  };

  const PAGS = { geral, rede, personalidade, voz, ia, aparencia, papel, barra: barraDoca, mundo, midia, memoria, vpn, privacidade, seguranca };

  // avisos do painel rápido (como no desenho): "Atualização da Athena" e "Backup feito"
  async function avisosDeFundo() {
    try {
      const a = await api('/api/os/atualizar'); if (!a || a.ok === false) return;
      const ls = (k, v) => { try { if (v === undefined) return localStorage.getItem(k) || ''; localStorage.setItem(k, v); } catch (_) { return ''; } };
      if (a.nova && ls('athena_aviso_versao') !== a.nova) { ls('athena_aviso_versao', a.nova); AthenaOS.aviso('Atualização da Athena', `Versão nova (${a.nova}) pronta para instalar.`, 'info'); }
      const b = a.backup && a.backup.ultimo;
      if (b && ls('athena_aviso_backup') !== b) { const primeira = !ls('athena_aviso_backup'); ls('athena_aviso_backup', b); if (!primeira) AthenaOS.aviso('Backup feito', 'Memória da Athena guardada neste PC.', 'ok'); }
    } catch (_) {}
  }
  setTimeout(avisosDeFundo, 15000); setInterval(avisosDeFundo, 20 * 60 * 1000);

  // a engrenagem, o "Ajustes" do painel rápido e qualquer toggleSettings() abrem esta janela
  window.toggleSettings = () => (aberta ? fechar() : abrir());
  try { toggleSettings = window.toggleSettings; } catch (_) {}     // eslint-disable-line no-global-assign
  document.addEventListener('keydown', (e) => { if (e.ctrlKey && e.key === ',') { e.preventDefault(); aberta ? fechar() : abrir(); } });
  /** o tema (ou o papel de parede) mudou com a janela aberta: ela acompanha na hora */
  async function tema() { if (!aberta) return; await aplicaTema(); pinta(); }
  return { ativo: true, abrir, fechar, vai, tema, get aberta() { return aberta; }, _P: P };
})();
