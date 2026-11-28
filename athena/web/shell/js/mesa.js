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
  function pintarTema() {
    const t = temaDe(prefs);
    const mudou = document.documentElement.dataset.tema !== t;
    const aplica = () => {
      document.documentElement.dataset.tema = t;
      document.documentElement.classList.toggle('escuro', t === 'escuro');
      $('#fundo').style.backgroundImage = `url("/static/shell/fundo-liquido-${t}.svg")`;
      document.documentElement.style.setProperty('--cima', prefs.estilo === 'mac' ? '30px' : '0px');
      // embaixo fica a barra (ou a doca do estilo mac): a coluna de widgets termina antes dela
      const tam = ['p', 'm', 'g'].includes(prefs.tamanho) ? prefs.tamanho : 'm';
      const baixo = prefs.estilo === 'mac' ? { p: 44, m: 52, g: 60 }[tam] + 28 : { p: 42, m: 50, g: 58 }[tam] + 14;
      document.documentElement.style.setProperty('--baixo', baixo + 16 + 'px');
    };
    if (mudou && document.documentElement.dataset.tema && MV) MV.transicao(aplica); else aplica();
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
  document.addEventListener('contextmenu', (e) => e.preventDefault());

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
})();
