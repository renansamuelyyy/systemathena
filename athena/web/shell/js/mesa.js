// Athena System 2.0 · área de trabalho (widgets). Lê o mesmo servidor da Athena:
// clima (/api/weather), sistema (/api/stats), tarefas (/api/tasks) e notícias (/api/news/highlights).
// Clicar num widget conversa com a Athena (abre o painel dela com a pergunta).
(() => {
  'use strict';
  const $ = (s, r = document) => r.querySelector(s);
  const MV = window.Movimento;
  const esc = (t) => String(t == null ? '' : t).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const api = async (url, corpo) => {
    const op = corpo === undefined ? { cache: 'no-store' } : { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(corpo) };
    try { const r = await fetch(url, op); return r.ok ? await r.json() : null; } catch (_) { return null; }
  };
  const acao = (a, valor) => api('/api/os/shell/acao', { acao: a, valor });
  let prefs = {}, cidade = '';

  // ---------------------------------------------------------------- tema e papel de parede
  const temaDe = (p) => p.tema === 'escuro' ? 'escuro' : p.tema === 'auto' ? ((h) => (h < 6 || h >= 18 ? 'escuro' : 'claro'))(new Date().getHours()) : 'claro';
  // o papel de parede do tema: até 4K nas telas grandes, Full HD nas outras (menos memória e mais rápido para abrir)
  const urlFundo = (t) => {
    const u = prefs.papel_urls && prefs.papel_urls[t];
    if (!u) return `/static/shell/fundo-liquido-${t}.svg`;
    const px = Math.max(screen.width, screen.height) * (window.devicePixelRatio || 1);
    return px > 2100 ? u.g : u.m;
  };
  const carregada = new Map();
  function preparar(url) {     // baixa e decodifica antes de trocar: a troca nunca pisca
    if (!carregada.has(url)) {
      const img = new Image(); img.decoding = 'async'; img.src = url;
      carregada.set(url, (img.decode ? img.decode() : new Promise((ok) => { img.onload = ok; })).catch(() => {}));
    }
    return carregada.get(url);
  }
  let fundoAtual = '';
  // papel novo (mesmo tema): o novo aparece por cima do antigo num fade suave, e o antigo sai
  async function trocarFundo(url) {
    if (url === fundoAtual) return;
    fundoAtual = url;
    await preparar(url);
    if (url !== fundoAtual) return;
    const velho = $('#fundo');
    if (!velho.style.backgroundImage || !MV) { velho.style.backgroundImage = `url("${url}")`; return; }
    if (MV.reduzido()) {
      const novo = velho.cloneNode(false);
      novo.removeAttribute('id'); novo.className = 'fundo-novo'; novo.style.backgroundImage = `url("${url}")`; velho.after(novo);
      const a = MV.animar(novo, [{ opacity: 0 }, { opacity: 1 }], { ms: 300 });
      const fim = () => { velho.style.backgroundImage = `url("${url}")`; novo.remove(); };
      if (a) a.onfinish = fim; else fim();
      return;
    }
    lenteVarre(velho, url);
  }
  /**
   * A troca de papel com uma lente de vidro grosso: uma faixa de vidro atravessa a tela da esquerda para a direita;
   * atrás dela já está o papel novo, e dentro dela o papel novo aparece ampliado (refratado), com as bordas acesas.
   * Tudo por transform: a "cortina" que revela o novo anda para um lado e a imagem dentro dela anda para o outro
   * (a imagem fica parada na tela); a lente faz o mesmo, com a imagem dela ampliada.
   */
  let varrendo = null;
  function lenteVarre(velho, url) {
    if (varrendo) varrendo();
    const W = innerWidth, L = Math.round(Math.min(420, Math.max(220, W * 0.22)));
    const ms = 1150, curva = 'cubic-bezier(.55, .05, .3, 1)';
    const cortina = document.createElement('div'); cortina.className = 'fundo-cortina';
    const img = document.createElement('div'); img.className = 'fundo-novo'; img.style.backgroundImage = `url("${url}")`;
    cortina.appendChild(img);
    // a cortina é mais larga que a tela para a esquerda (no fim do caminho ela ainda cobre a borda esquerda)
    cortina.style.left = -L + 'px'; cortina.style.width = (W + L) + 'px';
    img.style.left = L + 'px'; img.style.width = W + 'px';
    const lente = document.createElement('div'); lente.className = 'fundo-lente'; lente.style.width = L + 'px';
    lente.innerHTML = `<div class="fl-img" style="background-image:url('${url}')"></div><i class="fl-borda e"></i><i class="fl-borda d"></i><i class="fl-brilho"></i>`;
    velho.after(cortina, lente);
    const fi = lente.querySelector('.fl-img');
    fi.style.width = W + 'px';
    const de = -W - L / 2, ate = L / 2;   // a borda da cortina sai de fora da tela (esquerda) e passa da direita
    const opts = { duration: ms, easing: curva, fill: 'both' };
    const as = [
      cortina.animate([{ transform: `translateX(${de}px)` }, { transform: `translateX(${ate}px)` }], opts),
      img.animate([{ transform: `translateX(${-de}px)` }, { transform: `translateX(${-ate}px)` }], opts),
      // a lente fica centrada na borda da cortina
      lente.animate([{ transform: `translateX(${de + W - L / 2}px)` }, { transform: `translateX(${ate + W - L / 2}px)` }], opts),
      // dentro da lente: a imagem anda ao contrário (fica no lugar) e é ampliada em volta do centro da lente
      fi.animate([{ transform: `translateX(${-(de + W - L / 2)}px) scale(1.14)` }, { transform: `translateX(${-(ate + W - L / 2)}px) scale(1.14)` }], opts),
    ];
    const fim = () => { velho.style.backgroundImage = `url("${url}")`; cortina.remove(); lente.remove(); varrendo = null; };
    varrendo = () => { as.forEach(a => a.cancel()); fim(); };
    as[0].onfinish = fim;
  }
  async function pintarTema() {
    const t = temaDe(prefs);
    const mudou = document.documentElement.dataset.tema !== t;
    const url = urlFundo(t);
    if (mudou) await preparar(url);
    const aplica = () => {
      document.documentElement.dataset.tema = t;
      document.documentElement.classList.toggle('escuro', t === 'escuro');
      if (mudou || !$('#fundo').style.backgroundImage) { fundoAtual = url; $('#fundo').style.backgroundImage = `url("${url}")`; }
      document.documentElement.style.setProperty('--cima', prefs.estilo === 'mac' ? '30px' : '0px');
      // embaixo fica a barra (ou a doca do estilo mac): a coluna de widgets termina antes dela
      const tam = ['p', 'm', 'g'].includes(prefs.tamanho) ? prefs.tamanho : 'm';
      const baixo = prefs.estilo === 'mac' ? { p: 44, m: 52, g: 60 }[tam] + 28 : { p: 42, m: 50, g: 58 }[tam] + 14;
      document.documentElement.style.setProperty('--baixo', baixo + 16 + 'px');
    };
    if (mudou && document.documentElement.dataset.tema && MV) MV.transicao(aplica); else aplica();
    if (!mudou) trocarFundo(url);
    // o vidro dos widgets puxa um pouco da cor do papel atrás deles (a coluna da esquerda)
    if (MV && MV.tintaDoPapel) requestAnimationFrame(() => {
      const u = prefs.papel_urls && prefs.papel_urls[t];
      MV.tintaDoPapel(u && u.mini, { x: 0, y: 0, w: 0.3, h: 1 }, [{ nome: '--vidro', k: t === 'escuro' ? 0.3 : 0.2 }, { nome: '--campo', k: t === 'escuro' ? 0.2 : 0.12 }]);
    });
    // deixa o do outro tema pronto (a troca claro/escuro fica instantânea)
    setTimeout(() => preparar(urlFundo(t === 'escuro' ? 'claro' : 'escuro')), 1500);
  }

  // ---------------------------------------------------------------- clima
  const IC = {
    sol: '<svg viewBox="0 0 24 24" fill="none" stroke="#ffb020" stroke-width="1.8" stroke-linecap="round"><circle cx="12" cy="12" r="4.2" fill="#ffc94a"/><path d="M12 2.5v2M12 19.5v2M4.6 4.6l1.4 1.4M18 18l1.4 1.4M2.5 12h2M19.5 12h2M4.6 19.4 6 18M18 6l1.4-1.4"/></svg>',
    noite: '<svg viewBox="0 0 24 24"><path d="M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z" fill="#cfe3ff"/></svg>',
    nuvem: '<svg viewBox="0 0 24 24"><path d="M7 18h10.5a4 4 0 0 0 .4-8A6 6 0 0 0 6.3 11 3.5 3.5 0 0 0 7 18z" fill="#eef3f9" stroke="#9fb2c4" stroke-width="1.2"/></svg>',
    parcial: '<svg viewBox="0 0 24 24"><circle cx="9" cy="9" r="4" fill="#ffc94a"/><path d="M8.5 19h9a3.5 3.5 0 0 0 .3-7A5 5 0 0 0 8.2 13.2 3 3 0 0 0 8.5 19z" fill="#eef3f9" stroke="#9fb2c4" stroke-width="1.2"/></svg>',
    chuva: '<svg viewBox="0 0 24 24"><path d="M7 15h10.5a4 4 0 0 0 .4-8A6 6 0 0 0 6.3 8 3.5 3.5 0 0 0 7 15z" fill="#e3ebf3" stroke="#8aa0b4" stroke-width="1.2"/><path d="M9 18l-1 3M13 18l-1 3M17 18l-1 3" stroke="#3b8ef0" stroke-width="1.8" stroke-linecap="round"/></svg>',
    tempestade: '<svg viewBox="0 0 24 24"><path d="M7 14h10.5a4 4 0 0 0 .4-8A6 6 0 0 0 6.3 7 3.5 3.5 0 0 0 7 14z" fill="#cfd9e3" stroke="#7d93a8" stroke-width="1.2"/><path d="M12.5 14l-2.5 4h3l-2 4" fill="none" stroke="#4fd8ff" stroke-width="1.8" stroke-linejoin="round"/></svg>',
    neblina: '<svg viewBox="0 0 24 24" fill="none" stroke="#9fb2c4" stroke-width="1.8" stroke-linecap="round"><path d="M4 9h16M6 13h12M4 17h16"/></svg>',
  };
  function condicao(desc) {
    const d = (desc || '').toLowerCase();
    if (/trovo|tempest/.test(d)) return 'tempestade';
    if (/chuv|garoa/.test(d)) return 'chuva';
    if (/neblin|nevoeiro|névoa/.test(d)) return 'neblina';
    if (/parcial/.test(d)) return 'parcial';
    if (/nubl|encobert|nuve/.test(d)) return 'nuvem';
    const h = new Date().getHours();
    return h < 6 || h >= 18 ? 'noite' : 'sol';
  }
  async function clima() {
    if (!cidade) { const st = await api('/api/os/shell/status'); cidade = (st && st.clima && st.clima.cidade) || ''; }
    const d = await api('/api/weather' + (cidade ? '?city=' + encodeURIComponent(cidade) : ''));
    const w = $('.wg-clima');
    if (!d || d.temp == null) { $('.wc-desc', w).textContent = 'sem previsão agora'; return; }
    $('.wc-cidade', w).textContent = d.city || cidade || '';
    $('.wc-temp', w).textContent = Math.round(d.temp) + '°';
    $('.wc-desc', w).textContent = d.description || '';
    $('.wc-ic', w).innerHTML = IC[condicao(d.description)];
    $('.wc-sens', w).textContent = d.feels_like != null ? Math.round(d.feels_like) + '°' : '--°';
    $('.wc-umi', w).textContent = d.humidity != null ? Math.round(d.humidity) + '%' : '--%';
    $('.wc-vento', w).textContent = d.wind != null ? Math.round(d.wind) : '--';
  }

  // ---------------------------------------------------------------- sistema
  async function sistema() {
    const d = await api('/api/stats');
    if (!d) return;
    const anel = (k, v) => {
      const a = $(`.ws-anel[data-k="${k}"]`);
      $('b', a).textContent = Math.round(v) + '%';
      $('circle.v', a).style.strokeDashoffset = (113.1 * (1 - Math.max(0, Math.min(100, v)) / 100)).toFixed(1);
    };
    anel('cpu', d.cpu_percent || 0);
    anel('ram', d.ram_percent || 0);
    const pct = d.disk_total_gb ? (100 * d.disk_used_gb / d.disk_total_gb) : 0;
    $('.ws-disco em').style.width = pct.toFixed(1) + '%';
    $('.ws-disco b').textContent = Math.round(pct) + '%';
  }

  // ---------------------------------------------------------------- tarefas
  async function tarefas() {
    const d = await api('/api/tasks');
    const lista = Array.isArray(d) ? d.filter((t) => !t.done) : [];
    $('.wt-n').textContent = lista.length;
    $('.wt-tit').textContent = lista.length === 1 ? 'tarefa' : 'tarefas';
    $('.wt-lista').innerHTML = lista.length ? lista.slice(0, 3).map((t) => `<li>${esc(t.text)}</li>`).join('') : '<li class="vazio">Tudo em dia, Senhor.</li>';
  }

  // ---------------------------------------------------------------- notícias
  async function noticias() {
    const d = await api('/api/news/highlights');
    const vistos = new Set();
    const itens = ((d && d.items) || []).filter((n) => n.title && !vistos.has(n.title) && vistos.add(n.title)).slice(0, 3);
    $('.wn-lista').innerHTML = itens.length
      ? itens.map((n) => `<li><button type="button" data-t="${esc(n.title)}"><span class="wn-cat">${esc(n.cat_name || n.source || 'Notícia')}</span><span class="wn-t">${esc(n.title)}</span></button></li>`).join('')
      : '<li class="wn-vazio">Sem notícias agora.</li>';
  }

  // ---------------------------------------------------------------- cliques: conversar com a Athena
  document.addEventListener('click', (e) => {
    const n = e.target.closest('.wn-lista button');
    if (n) { acao('perguntar_athena', 'Me conta mais sobre esta notícia: ' + n.dataset.t); return; }
    const w = e.target.closest('.wg[role="button"]');
    if (!w) return;
    if (w.dataset.wg === 'clima') acao('perguntar_athena', 'Como vai ficar o tempo hoje e amanhã?');
    else if (w.dataset.wg === 'tarefas') acao('perguntar_athena', 'Quais são as minhas tarefas de hoje?');
  });
  document.addEventListener('keydown', (e) => {
    if ((e.key === 'Enter' || e.key === ' ') && e.target.matches('.wg[role="button"]')) { e.preventDefault(); e.target.click(); }
  });
  // ---------------------------------------------------------------- botão direito na área de trabalho
  const ICM = {
    papel: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4.5" width="18" height="15" rx="3"/><circle cx="9" cy="10" r="1.8"/><path d="m4 17 4.6-4.2a1.5 1.5 0 0 1 2 0L15 17"/><path d="m13.5 15.5 2-1.8a1.5 1.5 0 0 1 2 0L20.5 16"/></svg>',
    prox: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M4 12a8 8 0 0 1 13.7-5.6L20 8.7"/><path d="M20 4v4.7h-4.7"/><path d="M20 12a8 8 0 0 1-13.7 5.6L4 15.3"/><path d="M4 20v-4.7h4.7"/></svg>',
    aparencia: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="8.5"/><path d="M12 3.5v17" /><path d="M12 3.5a8.5 8.5 0 0 1 0 17z" fill="currentColor" stroke="none"/></svg>',
  };
  const ORDEM_PAPEIS = ['liquido', 'aurora', 'mare', 'orbita', 'seda', 'dunas'];
  let menu = null;
  function fecharMenu() {
    if (!menu) return;
    const m = menu; menu = null;
    const a = MV ? MV.animar(m, [{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'scale(.96)' }], { ms: 140, curva: 'ease-in', preencher: 'forwards' }) : null;
    if (a) a.onfinish = () => m.remove(); else m.remove();
  }
  function abrirMenu(x, y) {
    fecharMenu();
    const m = document.createElement('div');
    m.className = 'mesa-menu'; m.setAttribute('role', 'menu');
    m.innerHTML = `<button type="button" role="menuitem" data-m="papel">${ICM.papel}Mudar papel de parede…</button>
      <button type="button" role="menuitem" data-m="prox">${ICM.prox}Próximo papel de parede</button>
      <i role="separator"></i>
      <button type="button" role="menuitem" data-m="aparencia">${ICM.aparencia}Aparência…</button>`;
    document.body.appendChild(m);
    const w = m.offsetWidth, h = m.offsetHeight;
    const px = Math.min(x, innerWidth - w - 8), py = Math.min(y, innerHeight - h - 8);
    m.style.left = px + 'px'; m.style.top = py + 'px';
    m.style.transformOrigin = `${x - px}px ${y - py}px`;
    if (MV) {
      MV.animar(m, [{ opacity: 0, transform: 'scale(.9)' }, { opacity: 1, transform: 'none' }], { mola: 'viva' });
      MV.escalonar(m.querySelectorAll('button'), [{ opacity: 0, transform: 'translateY(-3px)' }, { opacity: 1, transform: 'none' }], { mola: 'viva', passo: 22, atraso: 30 });
    }
    menu = m;
    m.querySelector('button').focus({ preventScroll: true });
    m.addEventListener('click', async (e) => {
      const b = e.target.closest('[data-m]'); if (!b) return;
      fecharMenu();
      if (b.dataset.m === 'papel') acao('abrir_config_pagina', 'papel');
      else if (b.dataset.m === 'aparencia') acao('abrir_config_pagina', 'aparencia');
      else {
        const i = ORDEM_PAPEIS.indexOf(prefs.papel);
        api('/api/os/shell/prefs', { papel: ORDEM_PAPEIS[(i + 1) % ORDEM_PAPEIS.length] });
      }
    });
    m.addEventListener('keydown', (e) => {
      const bs = [...m.querySelectorAll('button')], i = bs.indexOf(document.activeElement);
      if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); bs[(i + (e.key === 'ArrowDown' ? 1 : bs.length - 1)) % bs.length].focus(); }
      else if (e.key === 'Escape') fecharMenu();
    });
  }
  document.addEventListener('contextmenu', (e) => {
    e.preventDefault();
    if (e.target.closest('.wg, .mesa-menu')) return;            // nos widgets, nada
    abrirMenu(e.clientX, e.clientY);
  });
  document.addEventListener('pointerdown', (e) => { if (menu && !e.target.closest('.mesa-menu')) fecharMenu(); }, true);
  addEventListener('blur', fecharMenu);

  // ---------------------------------------------------------------- começo e atualizações
  async function iniciar() {
    const p = await api('/api/os/shell/prefs');
    if (p) prefs = p;
    pintarTema();
    if (MV) MV.escalonar(document.querySelectorAll('.wg'), [{ transform: 'translateY(14px) scale(.96)', opacity: 0 }, { transform: 'none', opacity: 1 }], { mola: 'viva', passo: 70, max: 300, atraso: 120 });
    await Promise.all([clima(), sistema(), tarefas(), noticias()]);
    setInterval(sistema, 4000);
    setInterval(tarefas, 30000);
    setInterval(clima, 15 * 60000);
    setInterval(noticias, 20 * 60000);
    setInterval(() => { if (prefs.tema === 'auto') pintarTema(); }, 60000);
    const conectar = () => {
      let es;
      try { es = new EventSource('/api/os/shell/eventos'); } catch (_) { return; }
      es.addEventListener('prefs', (e) => { try { prefs = JSON.parse(e.data); pintarTema(); } catch (_) {} });
      es.addEventListener('musica', (e) => { try { dispatchEvent(new CustomEvent('athena-musica', { detail: JSON.parse(e.data) })); } catch (_) {} });
      // reconectou (o servidor reiniciou?): busca o estado da música de novo
      es.addEventListener('open', () => fetch('/api/os/shell/musica', { cache: 'no-store' }).then((r) => r.json()).then((d) => dispatchEvent(new CustomEvent('athena-musica', { detail: d }))).catch(() => {}));
      es.onerror = () => { es.close(); setTimeout(conectar, 4000); };
    };
    conectar();
  }
  iniciar();
  // a luz da borda nos widgets de vidro
  if (MV) document.querySelectorAll('#widgets > .wg').forEach((w) => MV.brilho(w, { alcance: 120, tam: 200 }));
})();
