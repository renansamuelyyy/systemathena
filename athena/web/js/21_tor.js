// Athena · Modo Tor
// - o botão da cebola no topo, o selo embaixo da esfera (com a % da conexão) e o cartão nas Configurações;
// - o aviso da primeira vez;
// - o LEITOR: a página .onion em texto (ou os resultados de uma busca), com links que abrem pelo Tor;
// - as IMAGENS TRANCADAS: cada uma só é baixada quando o Senhor clica em "abrir", fica só na memória e some ao trancar.
// O que entra e sai da rede Tor é decidido no servidor (ferramentas/tor.py). Animações só em transform/opacity (144 Hz).
const Tor = (() => {
  const $ = (id) => document.getElementById(id);
  const EASE = 'cubic-bezier(.16,1,.3,1)';
  const lite = () => document.body.classList.contains('lite');
  const S = (d) => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">${d}</svg>`;
  const IC = {
    cebola: S('<path d="M12 4.2c0 2.6-6.2 4.6-6.2 9.9a6.2 6.2 0 0 0 12.4 0c0-5.3-6.2-7.3-6.2-9.9z"/><path d="M12 9.2c0 1.9-3 3.1-3 5.6a3 3 0 0 0 6 0c0-2.5-3-3.7-3-5.6z"/><path d="M12 4.2V2.2"/>'),
    cadeado: '<svg viewBox="0 0 48 48" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path class="tp-arco" d="M15 22v-7a9 9 0 0 1 18 0v7"/><rect x="9" y="22" width="30" height="20" rx="4.5"/><circle cx="24" cy="31" r="2.6" fill="currentColor"/><path d="M24 33.5v3.5"/></svg>',
    voltar: S('<path d="M15 5l-7 7 7 7"/>'), copiar: S('<rect x="8" y="8" width="12" height="12" rx="2.5"/><path d="M16 8V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h2"/>'),
    lupa: S('<circle cx="11" cy="11" r="6.5"/><path d="M20 20l-4.3-4.3"/>'), foto: S('<rect x="3" y="4.5" width="18" height="15" rx="2.5"/><circle cx="9" cy="10" r="1.8"/><path d="M21 16l-5.2-5.2L6 20"/>'),
    ampliar: S('<path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/>'), trancar: S('<rect x="5" y="11" width="14" height="9" rx="2.2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>'),
    tentar: S('<path d="M4.5 12a7.5 7.5 0 1 0 2.2-5.3"/><path d="M4.5 4.5v4h4"/>'), lixo: S('<path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12"/>'),
    escudo: S('<path d="M12 3l7.5 3v5.5c0 4.6-3.2 8.3-7.5 9.5-4.3-1.2-7.5-4.9-7.5-9.5V6z"/><path d="M9 12l2.2 2.2L15.5 10"/>'),
    chave: S('<circle cx="8" cy="15" r="4"/><path d="M11 12l8.5-8.5M16.5 6.5l2.5 2.5M14.5 8.5l2 2"/>'),
    olho: S('<path d="M2.5 12s3.5-6.5 9.5-6.5 9.5 6.5 9.5 6.5-3.5 6.5-9.5 6.5S2.5 12 2.5 12z"/><circle cx="12" cy="12" r="2.8"/>'),
    olhoX: S('<path d="M3 3l18 18"/><path d="M10.6 5.6A10.7 10.7 0 0 1 12 5.5c6 0 9.5 6.5 9.5 6.5a17 17 0 0 1-2.9 3.7M6.6 6.6C3.9 8.4 2.5 12 2.5 12s3.5 6.5 9.5 6.5a9.6 9.6 0 0 0 4.4-1"/><path d="M9.9 9.9a2.8 2.8 0 0 0 4 4"/>'),
    baixar: S('<path d="M12 4v11"/><path d="M7 10.5l5 5 5-5"/><path d="M5 19.5h14"/>'), pasta: S('<path d="M3.5 7.5a2 2 0 0 1 2-2h4l2 2.2h7a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z"/>'),
    arquivo: '<svg viewBox="0 0 48 48" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M13 5h15l9 9v27a2 2 0 0 1-2 2H13a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z"/><path d="M28 5v9h9"/><path class="tp-seta" d="M24 20v13M18.5 28l5.5 5.5 5.5-5.5"/></svg>',
    alerta: S('<path d="M12 3.5L2.5 20h19z"/><path d="M12 10v4.5"/><circle cx="12" cy="17.2" r=".6" fill="currentColor"/>'),
    enviar: S('<path d="M4.5 12h14"/><path d="M13 6.5l5.5 5.5-5.5 5.5"/>'),
  };
  const IMG_W = 190, IMG_VH = 132, IMG_H = IMG_VH + 114, GAP = 10;
  // a área útil vai até em cima dos botões do microfone/teclado (para o leitor e os cartões não ficarem por cima deles)
  function altura() {
    const LH = popupLayer.clientHeight, d = $('dock');
    if (!d || !d.offsetParent) return LH;
    const t = d.getBoundingClientRect().top - popupLayer.getBoundingClientRect().top - 8;
    return t > 380 ? Math.min(LH, t) : LH;
  }
  let est = { fase: 'desligado', ligado: false }, ocupado = false, timer = 0;
  const curto = (h) => { h = String(h || ''); const m = h.match(/^(.*?)([a-z2-7]{56})(\.onion.*)$/i); return m ? m[1] + m[2].slice(0, 8) + '…' + m[2].slice(-5) + m[3] : h; };

  /* ================================================================ estado: botão, selo, configurações */
  function pinta(d) {
    const antes = est; est = d;
    const on = d.ligado, pronto = d.fase === 'pronto', erro = d.fase === 'erro', indo = on && !pronto && !erro;
    document.body.classList.toggle('tor', on); document.body.classList.toggle('tor-pronto', on && pronto);
    const b = $('tor-btn'); b.setAttribute('aria-pressed', on ? 'true' : 'false'); b.classList.toggle('indo', indo); b.classList.toggle('erro', on && erro);
    b.title = !on ? 'Modo Tor: pesquisar e ler sites .onion' : pronto ? 'Modo Tor LIGADO e conectado: clique para desligar' : erro ? 'Modo Tor: ' + d.erro : 'Modo Tor: conectando ' + d.progresso + '%';
    $('sw-tor').classList.toggle('on', on);
    const rot = !on ? 'Desligado' : pronto ? 'Conectado à rede Tor' : erro ? 'Não conectou' : d.fase === 'baixando' ? 'Baixando o Tor · ' + d.progresso + '%' : d.fase === 'lista' ? 'Conferindo a lista de bloqueio' : 'Conectando · ' + d.progresso + '%';
    $('tor-badge-t').textContent = !on ? 'Tor' : pronto ? 'Tor' : erro ? 'Tor: erro' : d.fase === 'baixando' ? 'Tor ↓ ' + d.progresso + '%' : 'Tor ' + d.progresso + '%';
    $('tor-badge').classList.toggle('erro', on && erro);
    const frac = !on ? 0 : pronto ? 1 : Math.max(0.03, (d.progresso || 0) / 100);
    $('tor-badge-bar').style.transform = `scaleX(${pronto || erro ? 0 : frac})`;
    $('tor-est-bar').style.transform = `scaleX(${erro ? 0 : frac})`;
    $('tor-est').className = 'tor-est' + (on ? pronto ? ' ok' : erro ? ' erro' : ' indo' : '');
    $('tor-est-t').textContent = rot;
    const lst = d.lista && d.lista.n ? ' · lista do Ahmia: ' + d.lista.n.toLocaleString('pt-BR') + ' endereços bloqueados' : '';
    $('tor-est-d').textContent = !on ? 'Na primeira vez, baixa o Tor oficial (uns 20 MB) para dados/tor/.' : erro ? d.erro
      : pronto ? 'Tor ' + (d.externo ? 'externo' : d.versao) + lst : (d.detalhe || 'preparando');
    favs(d.favoritos || []);
    sessoes(d.sessoes || []);
    if (on && pronto && antes.fase !== 'pronto' && antes.ligado) { logLine('ok', 'Modo Tor: conectado à rede' + lst); pulso(); }
    if (on && erro && antes.fase !== 'erro') logLine('err', 'Modo Tor: ' + d.erro);
    clearTimeout(timer);
    if (on) timer = setTimeout(sync, pronto ? 15000 : erro ? 8000 : 700);
  }
  function pulso() {
    if (lite()) return;
    $('tor-btn').querySelector('svg').animate([{ transform: 'scale(1)' }, { transform: 'scale(1.4) rotate(-10deg)', offset: .35 }, { transform: 'scale(1)' }], { duration: 560, easing: 'cubic-bezier(.3,1.4,.5,1)' });
    $('tor-badge').animate([{ transform: 'scale(.7)', opacity: .3 }, { transform: 'scale(1)', opacity: 1 }], { duration: 480, easing: 'cubic-bezier(.3,1.5,.5,1)' });
  }
  async function pedir(corpo) {
    const r = await fetch('/api/tor', corpo ? { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(corpo) } : undefined);
    const d = await r.json(); pinta(d); return d;
  }
  async function sync() { try { await pedir(); } catch (_) { clearTimeout(timer); timer = setTimeout(sync, 5000); } }

  /* ---------- aviso da primeira vez ---------- */
  function aviso() {
    return new Promise((res) => {
      const m = document.createElement('div'); m.id = 'tor-aviso';
      m.innerHTML = `<div class="ta-bg"></div><div class="ta-box" role="dialog" aria-modal="true" aria-label="Modo Tor">
        <div class="ta-ic">${IC.cebola}</div><h2>Modo Tor</h2>
        <p>A Athena vai baixar o Tor oficial (uns 20 MB, para <code>dados/tor/</code>) e passa a pesquisar e ler sites <b>.onion</b> por ele.</p>
        <ul class="ta-ok"><li>O site vê a rede Tor, não o seu IP.</li><li>Só texto: nenhum script das páginas roda.</li>
          <li>Imagens ficam <b>trancadas</b>: só baixam com o seu clique, para a memória. Nada vai para o disco nem para a galeria.</li></ul>
        <ul class="ta-no"><li>A IA que responde (Groq, OpenRouter…) <b>lê o seu pedido e o texto das páginas</b>. O anônimo troca o provedor, mas alguém sempre lê.</li>
          <li>O seu provedor de internet vê que o Senhor usa o Tor (não o que acessa).</li>
          <li>O que o Senhor abrir é responsabilidade sua. Os endereços de abuso infantil da lista pública do Ahmia nunca são abertos; os outros filtros são seus (<code>dados/tor/filtros.py</code>).</li></ul>
        <div class="ta-bts"><button type="button" class="sec" data-a="nao">Agora não</button><button type="button" data-a="sim">Entendi, ligar</button></div></div>`;
      document.body.appendChild(m);
      const fim = (v) => {
        const sai = () => m.remove();
        if (lite()) sai(); else { m.querySelector('.ta-box').animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'translate3d(0,10px,0) scale(.97)' }], { duration: 190, fill: 'forwards' }).finished.then(sai, sai); m.querySelector('.ta-bg').animate([{ opacity: 1 }, { opacity: 0 }], { duration: 200, fill: 'forwards' }); }
        document.removeEventListener('keydown', tecla, true); res(v);
      };
      const tecla = (e) => { if (e.key === 'Escape') { e.preventDefault(); e.stopImmediatePropagation(); fim(false); } };
      document.addEventListener('keydown', tecla, true);
      m.querySelector('.ta-bg').onclick = () => fim(false);
      m.querySelectorAll('button').forEach(b => b.onclick = () => fim(b.dataset.a === 'sim'));
      if (!lite()) {
        m.querySelector('.ta-bg').animate([{ opacity: 0 }, { opacity: 1 }], { duration: 240 });
        m.querySelector('.ta-box').animate([{ opacity: 0, transform: 'translate3d(0,18px,0) scale(.95)' }, { opacity: 1, transform: 'none' }], { duration: 480, easing: (typeof SPRING_IN !== 'undefined' && SPRING_IN) ? SPRING_IN.css : EASE });
        m.querySelector('.ta-ic').animate([{ transform: 'scale(.4) rotate(-30deg)', opacity: 0 }, { transform: 'none', opacity: 1 }], { duration: 620, delay: 80, easing: 'cubic-bezier(.3,1.5,.5,1)', fill: 'backwards' });
      }
      m.querySelector('[data-a="sim"]').focus();
    });
  }

  async function alternar(forcar) {
    if (ocupado) return;
    const quer = typeof forcar === 'boolean' ? forcar : !est.ligado;
    if (quer === est.ligado) { if (quer && est.fase === 'erro') { /* tenta de novo */ } else return; }
    ocupado = true;
    try {
      if (quer && !est.aviso_visto) {
        if (!(await aviso())) return;
        await pedir({ aviso_visto: true });
      }
      if (!quer) limpar();
      const d = await pedir({ on: quer });
      if (quer) { logLine('info', 'Modo Tor: ligando' + (d.instalado ? '' : ' (primeira vez: baixando o Tor oficial)')); pulso(); }
      else logLine('info', 'Modo Tor desligado: páginas e imagens abertas por ele foram descartadas');
    } catch (e) { logLine('err', 'Modo Tor: ' + e.message); }
    finally { ocupado = false; }
  }
  function painel() { const s = $('settings'); if (!s.classList.contains('open')) toggleSettings(); setTimeout(() => { const h = $('set-tor'); if (h) h.scrollIntoView({ block: 'start', behavior: 'smooth' }); }, 60); }

  /* ---------- favoritos ---------- */
  function favs(lista) {
    const box = $('tor-favs'); if (!box) return;
    const chave = JSON.stringify(lista); if (box.dataset.k === chave) return; box.dataset.k = chave;
    box.innerHTML = '';
    [{ nome: 'ahmia', link: 'buscador que já vem pronto', fixo: true }, ...lista].forEach(f => {
      const l = document.createElement('div'); l.className = 'tor-fav';
      l.innerHTML = `<b></b><span></span>` + (f.fixo ? '' : `<button type="button" title="Apagar">${IC.lixo}</button>`);
      l.querySelector('b').textContent = f.nome; l.querySelector('span').textContent = f.fixo ? f.link : curto(f.link.replace(/^https?:\/\//, ''));
      if (!f.fixo) l.querySelector('button').onclick = async () => { try { await pedir({ apagar: f.nome }); logLine('info', 'Tor: favorito "' + f.nome + '" apagado'); } catch (_) {} };
      box.appendChild(l);
    });
  }
  function sessoes(lista) {
    const box = $('tor-sess'); if (!box) return;
    const chave = JSON.stringify(lista); if (box.dataset.k === chave) return; box.dataset.k = chave;
    box.innerHTML = lista.length ? '' : '<div class="tor-sess-v">Nenhum site com login aberto agora.</div>';
    lista.forEach(h => {
      const l = document.createElement('div'); l.className = 'tor-fav';
      l.innerHTML = `<b>${IC.chave}</b><span></span><button type="button" title="Esquecer o login deste site">${IC.lixo}</button>`;
      l.querySelector('span').textContent = curto(h);
      l.querySelector('button').onclick = async () => { try { await pedir({ esquecer: h }); logLine('ok', 'Tor: sessão de ' + curto(h) + ' esquecida'); } catch (_) {} };
      box.appendChild(l);
    });
  }
  async function salvarFav() {
    const n = $('tor-fav-nome'), l = $('tor-fav-link');
    if (!n.value.trim() || !l.value.trim()) return;
    try {
      const r = await fetch('/api/tor', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ favorito: { nome: n.value, link: l.value } }) });
      const d = await r.json(); pinta(d);
      if (!r.ok) throw new Error(d.erro_pedido || 'não salvei');
      logLine('ok', 'Tor: "' + n.value.trim() + '" salvo'); n.value = ''; l.value = '';
    } catch (e) { logLine('err', 'Tor: ' + e.message); }
  }

  /* ================================================================ o leitor (página ou resultados de busca) */
  let leitorEl = null, pilha = [], atual = null, carregando = 0;
  function leitorMonta() {
    if (leitorEl && leitorEl.isConnected) return leitorEl;
    const c = document.createElement('div'); c.className = 'img-pop tor-leitor';
    c.innerHTML = `<div class="pop-head"><span class="pop-id">▸ TOR // LEITOR</span><span class="tl-hd"><span class="pop-lock tl-st">● TEXTO</span><button class="pop-close" title="Fechar">×</button></span></div>
      <div class="tl-barra"><button class="tl-b tl-voltar" title="Voltar" disabled>${IC.voltar}</button><div class="tl-url"><span></span></div><button class="tl-b tl-sess" title="Sessão ativa neste site (cookies só na memória): clique para esquecer" hidden>${IC.chave}</button><button class="tl-b tl-copiar" title="Copiar o endereço">${IC.copiar}</button></div>
      <div class="tl-prog"><i></i></div>
      <div class="tl-corpo" tabindex="0"></div>
      <div class="pop-foot"><span class="pop-src">REDE TOR · SÓ TEXTO</span><span class="tl-info"></span></div>`;
    // encostado à esquerda da área central, do tamanho que couber: as imagens trancadas ficam em grade à direita, sem sobrepor
    const LW = popupLayer.clientWidth, LH = altura();
    const W = Math.max(320, Math.min(420, LW - 2 * (IMG_W + 10) - 44)), H = Math.max(360, Math.min(640, LH - 20));
    c.style.width = W + 'px'; c.querySelector('.tl-corpo').style.height = (H - 132) + 'px';
    c.style.left = '14px'; c.style.top = Math.max(10, Math.round((LH - H) / 2)) + 'px';
    popupLayer.appendChild(c); makeDraggable(c);
    const line = document.createElementNS(SVGNS, 'line'), dot = document.createElementNS(SVGNS, 'circle'); dot.setAttribute('r', 2.5);
    linkSvg.append(line, dot); c._line = line; c._dot = dot; saveFrac(c); updateLink(c);
    c._onClick = () => {};
    c.querySelector('.pop-close').onclick = (e) => { e.stopPropagation(); removePopup(c); leitorEl = null; };
    c.querySelector('.tl-voltar').onclick = (e) => { e.stopPropagation(); if (pilha.length) { atual = null; mostra(pilha.pop(), true); } };
    c.querySelector('.tl-copiar').onclick = async (e) => { e.stopPropagation(); try { await navigator.clipboard.writeText(atual ? atual.url : ''); logLine('info', 'Tor: endereço copiado'); } catch (_) {} };
    c.querySelector('.tl-sess').onclick = (e) => { e.stopPropagation(); esquecerSessao(e.currentTarget); };
    c.querySelector('.tl-corpo').addEventListener('click', (e) => {
      const a = e.target.closest('[data-tor]'); if (!a) return;
      e.preventDefault(); e.stopPropagation();
      if (a.dataset.img) return abreImg(a.dataset.img);
      if (a.dataset.arq) return pedeDownload(a.dataset.tor, atual && atual.url);
      navega({ link: a.dataset.tor });
    });
    requestAnimationFrame(() => c.classList.add('show'));
    leitorEl = c; return c;
  }
  const esc = (t) => String(t == null ? '' : t).replace(/[&<>"]/g, (ch) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[ch]));
  function mostra(pg, voltando) {
    const c = leitorMonta();
    if (atual && !voltando) { pilha.push(atual); if (pilha.length > 25) pilha.shift(); }
    atual = pg;
    c.querySelector('.tl-voltar').disabled = !pilha.length;
    c.querySelector('.tl-url span').textContent = curto(pg.url.replace(/^https?:\/\//, ''));
    c.querySelector('.tl-url').title = pg.url;
    c.querySelector('.pop-id').textContent = pg.tipo === 'busca' ? '▸ TOR // BUSCA · ' + String(pg.motor || '').toUpperCase().slice(0, 16) : '▸ TOR // PÁGINA';
    const corpo = c.querySelector('.tl-corpo'); let h = '';
    if (pg.tipo === 'busca') {
      h += `<div class="tl-tit">${esc(pg.resultados.length)} resultado(s) para “${esc(pg.termos)}”</div>`;
      if (!pg.resultados.length) h += `<div class="tl-vazio">A página abriu, mas não trouxe resultados.</div>` + (pg.texto ? `<div class="tl-txt">${esc(pg.texto)}</div>` : '');
      h += pg.resultados.map((r, i) => `<a class="tl-res" href="#" data-tor="${esc(r.url)}"><span class="n">${i + 1}</span><span class="c"><b>${esc(r.titulo)}</b><i>${esc(curto(r.url.replace(/^https?:\/\//, '')))}</i>${r.trecho ? `<em>${esc(r.trecho)}</em>` : ''}</span></a>`).join('');
      c.querySelector('.tl-info').textContent = pg.resultados.length + ' resultados';
    } else {
      const imgs = (pg._imgs || []), fs = pg.forms || [];
      const cima = fs.filter(f => ['captcha', 'login', 'cadastro'].includes(f.tipo)), baixo = fs.filter(f => !cima.includes(f));
      if (pg.barreira) h += `<div class="tl-barr ${esc(pg.barreira.tipo)}">${IC.escudo}<div><b>${pg.barreira.tipo === 'fila' ? 'FILA DE ESPERA DO SITE' : 'VERIFICAÇÃO DO SITE'}</b><span>${esc(pg.barreira.msg)}</span>` +
        `<small>${cima.length ? 'Resolva aqui embaixo: o que o Senhor digitar vai direto para o site, nunca para a IA.' : 'A Athena já esperou o que o site pediu.'}</small>` +
        `<button type="button" class="tl-recar">${IC.tentar}<i>Recarregar a página</i></button></div></div>`;
      if (pg.enviado) h += `<div class="tl-ok">${IC.escudo}<span>Formulário enviado. Esta é a resposta do site.</span></div>`;
      h += `<div class="tl-tit">${esc(pg.titulo || 'sem título')}</div>`;
      h += cima.map(formHtml).join('');
      if (imgs.length) h += `<div class="tl-sec">${IC.foto}<span>IMAGENS TRANCADAS (${imgs.length})</span></div><div class="tl-imgs">` +
        imgs.map((i, k) => `<a href="#" class="tl-img" data-tor="1" data-img="${esc(i.id)}" title="${esc(i.alt || i.nome)}">${IC.trancar}<span>${esc((i.alt || i.nome).slice(0, 26))}</span></a>`).join('') + `</div>`;
      const t = pg.texto || '';
      h += t ? `<div class="tl-txt">${esc(t.slice(0, 14000))}</div>` + (t.length > 14000 ? `<button type="button" class="tl-mais">Mostrar o resto do texto (${Math.round((t.length - 14000) / 1000)} mil caracteres)</button>` : '')
             : `<div class="tl-vazio">A página abriu, mas veio sem texto (pode depender de JavaScript, que a Athena não roda).</div>`;
      h += baixo.map(formHtml).join('');
      const lk = (pg.links || []).filter(l => !l.arquivo), arqs = (pg.links || []).filter(l => l.arquivo);
      if (arqs.length) h += `<div class="tl-sec">${IC.baixar}<span>ARQUIVOS (${arqs.length}) · SÓ BAIXAM COM A SUA CONFIRMAÇÃO</span></div><div class="tl-arqs">` +
        arqs.slice(0, 40).map(l => { const nome = decodeURIComponent(l.url.split('?')[0].split('/').pop() || l.url); const ext = (nome.split('.').pop() || '').toLowerCase();
          return `<a href="#" class="tl-arq${PERIGO.has(ext) ? ' perigo' : ''}" data-tor="${esc(l.url)}" data-arq="1" title="${esc(l.url)}">${IC.baixar}<span><b>${esc((l.t && l.t !== nome ? l.t : nome).slice(0, 60))}</b><i>${esc(nome.slice(0, 50))}</i></span>${PERIGO.has(ext) ? '<em>EXECUTÁVEL</em>' : ''}</a>`; }).join('') + `</div>`;
      if (lk.length) h += `<div class="tl-sec">${IC.lupa}<span>LINKS DA PÁGINA (${lk.length})</span></div><div class="tl-links">` +
        lk.slice(0, 80).map(l => `<a href="#" data-tor="${esc(l.url)}" title="${esc(l.url)}">${esc((l.t || l.url).slice(0, 70))}</a>`).join('') + `</div>`;
      c.querySelector('.tl-info').textContent = (t.length > 999 ? Math.round(t.length / 1000) + ' mil' : t.length) + ' caracteres · ' + lk.length + ' links' + (pg.tentativas > 1 ? ' · ' + pg.tentativas + 'ª tentativa' : '');
    }
    corpo.innerHTML = h; corpo.scrollTop = 0;
    const ss = c.querySelector('.tl-sess'); ss.hidden = !pg.sessao; ss.dataset.host = pg.host || ''; ss.classList.remove('certeza');
    corpo.querySelectorAll('.tl-form').forEach(ligaForm);
    const rc = corpo.querySelector('.tl-recar'); if (rc) rc.onclick = (e) => { e.stopPropagation(); atual = null; navega({ link: pg.url }); };
    const mais = corpo.querySelector('.tl-mais');
    if (mais) mais.onclick = (e) => { e.stopPropagation(); const d = document.createElement('div'); d.className = 'tl-txt'; d.textContent = (pg.texto || '').slice(14000); mais.replaceWith(d); };
    if (!lite()) {
      corpo.animate([{ opacity: 0, transform: 'translate3d(0,10px,0)' }, { opacity: 1, transform: 'none' }], { duration: 380, easing: EASE });
      corpo.querySelectorAll('.tl-barr, .tl-form').forEach((x, k) => x.animate([{ opacity: 0, transform: 'translate3d(0,8px,0) scale(.985)' }, { opacity: 1, transform: 'none' }], { duration: 460, delay: 90 + k * 70, easing: EASE, fill: 'backwards' }));
      const esc2 = corpo.querySelector('.tl-barr svg'); if (esc2) esc2.animate([{ transform: 'scale(.5) rotate(-20deg)', opacity: 0 }, { transform: 'none', opacity: 1 }], { duration: 560, delay: 120, easing: 'cubic-bezier(.3,1.5,.5,1)', fill: 'backwards' });
    }
    estadoLeitor(false);
    const foco = corpo.querySelector('.tl-form input:not([type=hidden]):not([type=checkbox]):not([type=radio])');
    if (foco && pg.barreira) setTimeout(() => { try { foco.focus({ preventScroll: true }); } catch (_) {} }, 420);
  }

  /* ================================================================ formulários do site (login, captcha, busca…) */
  // o que o Senhor digita aqui vai DIRETO para o site, pelo Tor: nunca para a IA, para o histórico ou para o registro
  const PERIGO = new Set(['exe', 'msi', 'bat', 'cmd', 'ps1', 'vbs', 'js', 'scr', 'com', 'jar', 'apk', 'dll', 'lnk', 'reg', 'hta', 'pif', 'cpl', 'msc', 'wsf', 'deb', 'rpm', 'dmg', 'pkg', 'sh', 'appimage', 'iso', 'img']);
  const FORM_IC = { login: 'chave', cadastro: 'chave', captcha: 'escudo', busca: 'lupa', formulario: 'enviar' };
  function campoHtml(f, k) {
    const id = 'tf-' + f.n.replace(/\W/g, '') + '-' + k + '-' + Math.random().toString(36).slice(2, 6);
    const rot = `<label for="${id}">${esc(f.rotulo)}${f.req ? '<i>*</i>' : ''}</label>`;
    const nome = `data-n="${esc(f.n)}"`;
    if (f.tipo === 'select') return `<div class="tf-c">${rot}<select id="${id}" ${nome}>${(f.opcoes || []).map(o => `<option value="${esc(o.v)}"${o.sel ? ' selected' : ''}>${esc(o.t || o.v)}</option>`).join('')}</select></div>`;
    if (f.tipo === 'checkbox') return `<label class="tf-chk"><input type="checkbox" ${nome} value="${esc(f.v)}"${f.checked ? ' checked' : ''}><span></span>${esc(f.rotulo)}</label>`;
    if (f.tipo === 'radio') return `<div class="tf-c"><label>${esc(f.rotulo)}</label><div class="tf-radios">${(f.opcoes || []).map(o => `<label class="tf-chk"><input type="radio" name="${id}" ${nome} value="${esc(o.v)}"${o.sel ? ' checked' : ''}><span></span>${esc(o.t || o.v)}</label>`).join('')}</div></div>`;
    if (f.tipo === 'textarea') return `<div class="tf-c">${rot}<textarea id="${id}" ${nome} rows="3" spellcheck="false" autocomplete="off">${esc(f.valor || '')}</textarea></div>`;
    const t = f.tipo === 'password' ? 'password' : ['email', 'number', 'search', 'tel', 'url', 'date'].includes(f.tipo) ? f.tipo : 'text';
    const olho = t === 'password' ? `<button type="button" class="tf-olho" title="Mostrar/ocultar" tabindex="-1">${IC.olho}</button>` : '';
    return `<div class="tf-c${f.captcha ? ' cap' : ''}">${rot}<div class="tf-in"><input id="${id}" type="${t}" ${nome} value="${esc(f.valor || '')}"${f.max ? ` maxlength="${esc(f.max)}"` : ''} spellcheck="false" autocapitalize="off" autocomplete="${t === 'password' ? 'new-password' : 'off'}" data-lpignore="true">${olho}</div></div>`;
  }
  function formHtml(f) {
    const caps = (f.captcha || []).map(c => `<button type="button" class="tf-cap" data-cap="${esc(c.id)}" title="${esc(c.alt || 'imagem do captcha')}"><span class="tf-cap-capa">${IC.escudo}<b>Mostrar captcha</b><i>a imagem vem do site agora, só para a memória</i></span><img alt="" draggable="false"></button>`).join('');
    const bts = (f.botoes && f.botoes.length ? f.botoes : [{ k: '', texto: f.tipo === 'login' ? 'Entrar' : f.tipo === 'busca' ? 'Pesquisar' : 'Enviar' }])
      .map((b, i) => `<button type="button" class="tf-env${i ? ' sec' : ''}" data-b="${esc(b.k)}">${i ? '' : IC.enviar}<span>${esc(b.texto)}</span></button>`).join('');
    return `<div class="tl-form ${esc(f.tipo)}" data-id="${esc(f.id)}"><div class="tf-hd">${IC[FORM_IC[f.tipo] || 'enviar']}<b>${esc(f.titulo)}</b><span>${esc(f.metodo)} · ${esc(curto(f.destino || ''))}</span></div>` +
      caps + `<div class="tf-campos">${f.campos.map(campoHtml).join('')}</div>` +
      `<div class="tf-pe"><small>${IC.escudo}${f.tipo === 'busca' ? 'Vai direto para o site' : 'Vai direto para o site · a IA não vê'}</small><div class="tf-bts">${bts}</div></div><div class="tf-erro"></div></div>`;
  }
  function ligaForm(el) {
    el.addEventListener('click', (e) => e.stopPropagation());
    el.querySelectorAll('.tf-olho').forEach(b => b.onclick = () => { const i = b.parentElement.querySelector('input'); const ver = i.type === 'password'; i.type = ver ? 'text' : 'password'; b.innerHTML = ver ? IC.olhoX : IC.olho; i.focus(); });
    el.querySelectorAll('.tf-cap').forEach(b => b.onclick = () => mostraCaptcha(b, el));
    el.querySelectorAll('.tf-env').forEach(b => b.onclick = () => enviaForm(el, b.dataset.b));
    el.addEventListener('keydown', (e) => { if (e.key === 'Enter' && e.target.tagName === 'INPUT') { e.preventDefault(); const b0 = el.querySelector('.tf-env'); enviaForm(el, b0 ? b0.dataset.b : ''); } });
  }
  async function mostraCaptcha(b, el) {
    if (b._url || b._indo) { if (b._url) { const i = el.querySelector('.tf-c.cap input, .tf-campos input[type=text]'); if (i) i.focus(); } return; }
    b._indo = true; b.classList.add('indo'); b.querySelector('b').textContent = 'Trazendo o captcha…';
    try {
      const r = await fetch('/api/tor/img/' + b.dataset.cap, { cache: 'no-store' });
      if (!r.ok) { let m = 'erro ' + r.status; try { m = (await r.json()).error || m; } catch (_) {} throw new Error(m); }
      const blob = await r.blob(); if (!b.isConnected) return;
      b._url = URL.createObjectURL(blob); const im = b.querySelector('img'); im.src = b._url; try { await im.decode(); } catch (_) {}
      b.classList.remove('indo'); b.classList.add('aberto');
      if (!lite()) { im.animate([{ opacity: 0, transform: 'scale(1.04)' }, { opacity: 1, transform: 'none' }], { duration: 420, easing: EASE }); b.querySelector('.tf-cap-capa').animate([{ opacity: 1 }, { opacity: 0 }], { duration: 260, fill: 'forwards' }); }
      const i = el.querySelector('.tf-c.cap input') || el.querySelector('.tf-campos input:not([type=hidden])'); if (i) i.focus({ preventScroll: true });
    } catch (e) { b.classList.remove('indo'); b.querySelector('b').textContent = 'Não veio: ' + e.message.slice(0, 80) + ' · tentar de novo'; }
    finally { b._indo = false; }
  }
  function soltaCaptchas(el) { (el || document).querySelectorAll('.tf-cap').forEach(b => { if (b._url) { URL.revokeObjectURL(b._url); b._url = null; } }); }
  async function enviaForm(el, botao) {
    if (el._indo) return;
    const er = el.querySelector('.tf-erro'); er.textContent = '';
    const falta = [...el.querySelectorAll('.tf-c')].find(c => c.querySelector('label i') && (() => { const i = c.querySelector('input,textarea'); return i && !i.value.trim(); })());
    if (falta) { er.textContent = 'Preencha: ' + falta.querySelector('label').firstChild.textContent; const i = falta.querySelector('input,textarea'); i.focus(); if (!lite()) falta.animate([{ transform: 'translate3d(-5px,0,0)' }, { transform: 'translate3d(5px,0,0)' }, { transform: 'translate3d(-3px,0,0)' }, { transform: 'none' }], { duration: 300 }); return; }
    const campos = [];
    el.querySelectorAll('[data-n]').forEach(i => { if ((i.type === 'checkbox' || i.type === 'radio') && !i.checked) return; campos.push([i.dataset.n, i.value]); });
    el._indo = true; el.classList.add('indo');
    const t0 = performance.now(), minha = ++carregando;
    estadoLeitor(true, 'ENVIANDO');
    const rel = setInterval(() => { if (minha !== carregando || !leitorEl) return clearInterval(rel); leitorEl.querySelector('.tl-st').textContent = '● ENVIANDO · ' + Math.round((performance.now() - t0) / 1000) + ' s'; }, 500);
    logLine('info', 'Tor: enviando o formulário direto para o site (o conteúdo não aparece aqui)');
    try {
      const r = await fetch('/api/tor/form', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ id: el.dataset.id, botao: botao || '', campos, anonimo: document.body.classList.contains('anon') }) });
      campos.length = 0;
      const d = await r.json();
      (d.events || []).forEach(ev => logLine(ev.type, ev.msg));
      if (minha !== carregando) return;
      if (!d.ok) { er.textContent = d.erro || 'o site não aceitou'; if (!lite()) er.animate([{ opacity: 0, transform: 'translate3d(0,-4px,0)' }, { opacity: 1, transform: 'none' }], { duration: 260 }); return; }
      el.querySelectorAll('input[type=password]').forEach(i => { i.value = ''; });
      soltaCaptchas(el);
      resultado(null, d);
    } catch (e) { if (minha === carregando) er.textContent = 'a Athena não respondeu (' + e.message + ')'; }
    finally { clearInterval(rel); el._indo = false; el.classList.remove('indo'); if (minha === carregando) estadoLeitor(false); }
  }
  async function esquecerSessao(b) {
    if (!b.classList.contains('certeza')) { b.classList.add('certeza'); b.title = 'Clique de novo para esquecer o login deste site'; logLine('warn', 'Tor: clique de novo na chave para esquecer a sessão deste site'); setTimeout(() => b.classList.remove('certeza'), 3500); return; }
    try { await pedir({ esquecer: b.dataset.host || '' }); b.hidden = true; logLine('ok', 'Tor: sessão esquecida (cookies apagados da memória)'); } catch (_) {}
  }
  function estadoLeitor(indo, txt) {
    if (!leitorEl) return;
    leitorEl.classList.toggle('indo', !!indo);
    leitorEl.querySelector('.tl-st').textContent = indo ? '● ' + (txt || 'ABRINDO') : '● TEXTO';
  }
  // clique num link do leitor: abre a próxima página direto pelo Tor (sem gastar IA)
  async function navega(o) {
    if (!est.ligado) return oferta(null, '');
    leitorMonta(); const minha = ++carregando, t0 = performance.now();
    estadoLeitor(true, 'ABRINDO');
    const rel = setInterval(() => { if (minha !== carregando || !leitorEl) return clearInterval(rel); leitorEl.querySelector('.tl-st').textContent = '● ABRINDO · ' + Math.round((performance.now() - t0) / 1000) + ' s'; }, 500);
    logLine('info', 'Tor: abrindo ' + curto(String(o.link || o.busca).replace(/^https?:\/\//, '')).slice(0, 60));
    try {
      const r = await fetch('/api/tor/abrir', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ ...o, anonimo: document.body.classList.contains('anon') }) });
      const d = await r.json();
      (d.events || []).forEach(ev => logLine(ev.type, ev.msg));
      if (minha !== carregando) return;
      if (!d.ok) { falhaLeitor(d.erro, o); return; }
      resultado(null, d);
    } catch (e) { if (minha === carregando) falhaLeitor('a Athena não respondeu (' + e.message + ')', o); }
    finally { clearInterval(rel); if (minha === carregando) estadoLeitor(false); }
  }
  function falhaLeitor(motivo, o) {
    const corpo = leitorMonta().querySelector('.tl-corpo');
    const d = document.createElement('div'); d.className = 'tl-erro';
    d.innerHTML = `<b>NÃO ABRIU</b><span></span><button type="button">${IC.tentar}<i>Tentar de novo</i></button>`;
    d.querySelector('span').textContent = motivo;
    d.querySelector('button').onclick = (e) => { e.stopPropagation(); d.remove(); navega(o); };
    corpo.prepend(d); corpo.scrollTop = 0;
    if (!lite()) d.animate([{ opacity: 0, transform: 'translate3d(0,-8px,0)' }, { opacity: 1, transform: 'none' }], { duration: 320, easing: EASE });
  }

  /* ================================================================ imagens trancadas */
  const cartoes = new Map();    // id → cartão
  let nImg = 0, infoImg = new Map();
  // grade à direita da área central: quantas colunas e linhas cabem ao lado do leitor
  function grade() {
    const LW = popupLayer.clientWidth, LH = altura();
    const lw = (leitorEl && leitorEl.isConnected) ? leitorEl.offsetLeft + leitorEl.offsetWidth + 14 : 14;
    const cols = Math.max(1, Math.min(3, Math.floor((LW - lw - 14 + GAP) / (IMG_W + GAP))));
    const rows = Math.max(1, Math.min(3, Math.floor((LH - 24 + GAP) / (IMG_H + GAP))));
    const x0 = LW - 14 - cols * IMG_W - (cols - 1) * GAP, y0 = Math.max(10, Math.round((LH - rows * IMG_H - (rows - 1) * GAP) / 2));
    return { cols, rows, n: Math.min(6, cols * rows), pos: (k) => ({ x: x0 + (k % cols) * (IMG_W + GAP), y: y0 + Math.floor(k / cols) * (IMG_H + GAP) }) };
  }
  function cartaoImg(i, abrirJa) {
    if (cartoes.has(i.id) && cartoes.get(i.id).isConnected) { const c0 = cartoes.get(i.id); if (abrirJa) abre(c0); else if (!lite()) c0.animate([{ transform: 'scale(1)' }, { transform: 'scale(1.05)' }, { transform: 'scale(1)' }], { duration: 340 }); return c0; }
    let vivos = [...cartoes.values()].filter(c => c.isConnected && !c.dataset.removing);
    const g = grade();
    if (vivos.length >= g.n) { const velho = vivos.find(c => !c.classList.contains('aberta') && !c._indo) || vivos[0]; fecha(velho); vivos = vivos.filter(c => c !== velho); }
    const W = IMG_W, VH = IMG_VH;
    const c = document.createElement('div'); c.className = 'img-pop tor-pop'; c.style.width = W + 'px';
    const label = 'IMG_' + String(++nImg).padStart(2, '0');
    c.innerHTML = `<div class="pop-head"><span class="pop-id">▸ ${label}</span><span class="tl-hd"><span class="pop-lock tp-st">● TRANCADA</span><button class="pop-close" title="Fechar e descartar">×</button></span></div>
      <div class="pop-view tp-view" style="height:${VH}px"><img class="tp-img" alt="" draggable="false"><div class="tp-scan"></div>
        <div class="tp-capa"><div class="tp-cad">${IC.cadeado}</div><b class="tp-alt"></b><span class="tp-meta"></span></div>
        <div class="tp-msg"><b></b><small></small></div></div>
      <div class="tp-acts"></div>
      <div class="pop-foot"><span class="pop-src"></span><span class="tp-t"></span></div>`;
    c.querySelector('.tp-alt').textContent = i.alt || i.nome || 'imagem';
    c.querySelector('.tp-meta').textContent = (i.nome || '') + (i.w && i.h ? ' · ' + i.w + '×' + i.h : '');
    c.querySelector('.pop-src').textContent = curto(i.host); c.querySelector('.pop-src').title = 'da página: ' + (i.titulo || i.pagina);
    c._i = i; c._label = label; c._onClick = () => { if (c._url) ampliar(c); };
    const usados = new Set(vivos.map(v => v._k)); let k = 0; while (usados.has(k) && k < g.n - 1) k++; c._k = k;
    const spot = g.pos(k); c.style.left = spot.x + 'px'; c.style.top = spot.y + 'px';
    popupLayer.appendChild(c); makeDraggable(c);
    const line = document.createElementNS(SVGNS, 'line'), dot = document.createElementNS(SVGNS, 'circle'); dot.setAttribute('r', 2.5);
    linkSvg.append(line, dot); c._line = line; c._dot = dot; saveFrac(c); updateLink(c);
    c.querySelector('.pop-close').onclick = (e) => { e.stopPropagation(); fecha(c); };
    botoes(c, [['trancar', 'Abrir imagem', () => abre(c), 'pri']]);
    requestAnimationFrame(() => c.classList.add('show'));
    cartoes.set(i.id, c);
    if (abrirJa) abre(c);
    return c;
  }
  function botoes(c, lista) {
    const box = c.querySelector('.tp-acts'); box.innerHTML = '';
    lista.forEach(([ic, txt, fn, cls]) => { const b = document.createElement('button'); b.type = 'button'; b.className = 'tp-b' + (cls ? ' ' + cls : ''); b.innerHTML = IC[ic] + '<span></span>'; b.querySelector('span').textContent = txt; b.onclick = (e) => { e.stopPropagation(); fn(b); }; box.appendChild(b); });
  }
  function solta(c) { if (c._url) { URL.revokeObjectURL(c._url); c._url = null; } const im = c.querySelector('.tp-img'); if (im) im.removeAttribute('src'); }
  function fecha(c) { solta(c); cartoes.delete(c._i.id); removePopup(c); }
  // o clique do Senhor: só aqui a imagem é baixada (pelo Tor, para a memória)
  async function abre(c) {
    if (c._indo || c._url) return;
    c._indo = true; c.classList.remove('falhou'); c.classList.add('baixando');
    const st = c.querySelector('.tp-st'), tt = c.querySelector('.tp-t'), view = c.querySelector('.tp-view'), t0 = performance.now();
    st.textContent = '● BAIXANDO'; botoes(c, []);
    c.querySelector('.tp-msg b').textContent = 'BAIXANDO PELO TOR'; c.querySelector('.tp-msg small').textContent = 'direto para a memória';
    let scan = null;
    if (!lite()) {
      const h = view.clientHeight;
      scan = c.querySelector('.tp-scan').animate([{ transform: `translate3d(0,${-h * 0.5}px,0)` }, { transform: `translate3d(0,${h * 1.05}px,0)` }], { duration: 1700, iterations: Infinity, easing: 'cubic-bezier(.45,0,.55,1)' });
      // (animar o desenho de dentro do SVG recalcula a página a cada quadro: quem pulsa é a caixinha do cadeado, na placa de vídeo)
      c.querySelector('.tp-cad').animate([{ transform: 'scale(1)', opacity: 1 }, { transform: 'scale(1.14)', opacity: .65 }, { transform: 'scale(1)', opacity: 1 }], { duration: 900, iterations: Infinity, easing: 'ease-in-out' });
    }
    const rel = setInterval(() => { if (!c.isConnected) return clearInterval(rel); tt.textContent = Math.round((performance.now() - t0) / 1000) + ' s'; }, 400);
    try {
      const r = await fetch('/api/tor/img/' + c._i.id, { cache: 'no-store' });
      if (!r.ok) { let m = 'erro ' + r.status; try { m = (await r.json()).error || m; } catch (_) {} throw new Error(m); }
      const blob = await r.blob();
      if (!c.isConnected) return;
      c._url = URL.createObjectURL(blob);
      const im = c.querySelector('.tp-img'); im.src = c._url; try { await im.decode(); } catch (_) {}
      c._w = im.naturalWidth; c._h = im.naturalHeight;
      c.classList.remove('baixando'); c.classList.add('aberta'); st.textContent = '● ABERTA';
      tt.textContent = (c._w ? c._w + '×' + c._h + ' · ' : '') + (blob.size > 1e6 ? (blob.size / 1e6).toFixed(1) + ' MB' : Math.round(blob.size / 1024) + ' KB');
      if (!lite()) {
        c.querySelector('.tp-capa').animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'scale(1.12)' }], { duration: 420, easing: EASE, fill: 'forwards' });
        im.animate([{ opacity: 0, transform: 'scale(1.06)' }, { opacity: 1, transform: 'none' }], { duration: 620, easing: EASE });
      }
      botoes(c, [['ampliar', 'Ampliar', () => ampliar(c)], ['trancar', 'Trancar', () => tranca(c), 'sec']]);
      logLine('ok', c._label + ' aberta pelo Tor (' + tt.textContent + ') · só na memória');
    } catch (e) {
      if (!c.isConnected) return;
      c.classList.remove('baixando'); c.classList.add('falhou'); st.textContent = '● NÃO ABRIU';
      c.querySelector('.tp-msg b').textContent = 'NÃO ABRIU'; c.querySelector('.tp-msg small').textContent = e.message;
      botoes(c, [['tentar', 'Tentar de novo', () => abre(c), 'pri']]);
      logLine('err', c._label + ': ' + e.message);
    } finally {
      clearInterval(rel); c._indo = false; if (scan) scan.cancel();
      c.querySelector('.tp-cad').getAnimations().forEach(x => x.cancel());
    }
  }
  function tranca(c) {
    solta(c); c.classList.remove('aberta'); c.querySelector('.tp-st').textContent = '● TRANCADA'; c.querySelector('.tp-t').textContent = '';
    c.querySelector('.tp-capa').getAnimations().forEach(a => a.cancel());
    if (!lite()) c.querySelector('.tp-capa').animate([{ opacity: 0, transform: 'scale(1.1)' }, { opacity: 1, transform: 'none' }], { duration: 380, easing: EASE });
    botoes(c, [['trancar', 'Abrir imagem', () => abre(c), 'pri']]);
    logLine('info', c._label + ' trancada: a imagem saiu da memória');
  }
  function ampliar(c) { openLightbox({ blob: c._url, src: c._url, width: c._w, height: c._h, title: c._i.alt || c._i.nome, page: c._url }, c._label); const l = $('lb-link'); if (l) { l.removeAttribute('download'); l.textContent = ''; } }
  function abreImg(id) { const i = infoImg.get(id); if (i) cartaoImg(i, false); }

  /* ================================================================ downloads (sempre com a confirmação do Senhor) */
  const fmtB = (n) => !n ? '' : n >= 1e9 ? (n / 1e9).toFixed(2) + ' GB' : n >= 1e6 ? (n / 1e6).toFixed(1) + ' MB' : Math.max(1, Math.round(n / 1024)) + ' KB';
  const dls = new Map();        // id → cartão
  let dlTimer = 0;
  async function pedeDownload(link, pagina) {
    if (!est.ligado) return oferta(null, '');
    try {
      const r = await fetch('/api/tor/download', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ link, pagina: pagina || '' }) });
      const d = await r.json(); if (!r.ok) throw new Error(d.erro || 'erro ' + r.status);
      cartaoDl(d);
    } catch (e) { logLine('err', 'Tor: ' + e.message); }
  }
  function cartaoDl(d) {
    const ja = dls.get(d.id);
    if (ja && ja.isConnected) { pintaDl(ja, d); if (!lite()) ja.animate([{ transform: 'scale(1)' }, { transform: 'scale(1.05)' }, { transform: 'scale(1)' }], { duration: 340 }); return ja; }
    let vivos = [...cartoes.values()].filter(c => c.isConnected && !c.dataset.removing);
    const g = grade();
    if (vivos.length >= g.n) { const velho = vivos.find(c => !c.classList.contains('aberta') && !c._indo && !c._dl) || vivos.find(c => !c._indo) || vivos[0]; fecha(velho); vivos = vivos.filter(c => c !== velho); }
    const c = document.createElement('div'); c.className = 'img-pop tor-pop tor-dl'; c.style.width = IMG_W + 'px';
    c.innerHTML = `<div class="pop-head"><span class="pop-id">▸ ARQUIVO</span><span class="tl-hd"><span class="pop-lock tp-st">● CONFIRME</span><button class="pop-close" title="Fechar">×</button></span></div>
      <div class="pop-view tp-view td-view" style="height:${IMG_VH}px"><div class="td-ic">${IC.arquivo}</div><b class="td-nome"></b><span class="td-meta"></span>
        <div class="td-barra"><i></i></div><span class="td-perigo">${IC.alerta}<i>EXECUTÁVEL · pode ser perigoso</i></span></div>
      <div class="tp-acts"></div>
      <div class="pop-foot"><span class="pop-src"></span><span class="tp-t"></span></div>`;
    c._i = { id: 'dl:' + d.id }; c._dl = d.id; c._label = 'ARQUIVO'; c._onClick = () => {};
    const usados = new Set(vivos.map(v => v._k)); let k = 0; while (usados.has(k) && k < g.n - 1) k++; c._k = k;
    const spot = g.pos(k); c.style.left = spot.x + 'px'; c.style.top = spot.y + 'px';
    popupLayer.appendChild(c); makeDraggable(c);
    const line = document.createElementNS(SVGNS, 'line'), dot = document.createElementNS(SVGNS, 'circle'); dot.setAttribute('r', 2.5);
    linkSvg.append(line, dot); c._line = line; c._dot = dot; saveFrac(c); updateLink(c);
    c.querySelector('.pop-close').onclick = (e) => { e.stopPropagation(); if (c._fase === 'confirmar') acaoDl(c, 'cancelar'); dls.delete(d.id); fecha(c); };
    c.querySelector('.pop-src').textContent = curto(d.host);
    requestAnimationFrame(() => c.classList.add('show'));
    cartoes.set(c._i.id, c); dls.set(d.id, c);
    pintaDl(c, d);
    if (!lite()) c.querySelector('.td-ic').animate([{ transform: 'translate3d(0,-10px,0) scale(.7)', opacity: 0 }, { transform: 'none', opacity: 1 }], { duration: 560, delay: 120, easing: 'cubic-bezier(.3,1.5,.5,1)', fill: 'backwards' });
    return c;
  }
  const FASE_TXT = { confirmar: '● CONFIRME', baixando: '● BAIXANDO', pronto: '● SALVO', falhou: '● FALHOU', cancelado: '● CANCELOU' };
  function pintaDl(c, d) {
    const antes = c._fase; c._fase = d.fase; c._d = d;
    ['confirmar', 'baixando', 'pronto', 'falhou', 'cancelado'].forEach(f => c.classList.toggle('f-' + f, f === d.fase)); c.classList.toggle('perigoso', !!d.perigoso);
    c.querySelector('.td-nome').textContent = d.nome; c.querySelector('.td-nome').title = d.url;
    c.querySelector('.tp-st').textContent = FASE_TXT[d.fase] || d.fase;
    const pct = d.total ? Math.min(1, d.bytes / d.total) : 0;
    c.querySelector('.td-barra i').style.transform = `scaleX(${d.fase === 'pronto' ? 1 : d.fase === 'baixando' ? (d.total ? Math.max(.02, pct) : .3) : 0})`;
    c.querySelector('.td-barra').classList.toggle('sem-total', d.fase === 'baixando' && !d.total);
    const meta = d.fase === 'baixando' ? fmtB(d.bytes) + (d.total ? ' de ' + fmtB(d.total) + ' · ' + Math.round(pct * 100) + '%' : '') + (d.velocidade ? ' · ' + fmtB(d.velocidade) + '/s' : '')
      : d.fase === 'pronto' ? fmtB(d.bytes) + ' · em dados/tor/downloads' : d.fase === 'falhou' ? d.erro : d.fase === 'cancelado' ? 'nada foi salvo' : (d.total ? fmtB(d.total) + ' · ' : '') + (d.ext ? '.' + d.ext.toUpperCase() + ' · ' : '') + 'ainda NÃO baixado';
    c.querySelector('.td-meta').textContent = meta; c.querySelector('.td-meta').title = meta;
    c.querySelector('.tp-t').textContent = d.fase === 'baixando' && d.total ? Math.round(pct * 100) + '%' : '';
    c._indo = d.fase === 'baixando';
    if (antes === d.fase) return;
    if (d.fase === 'confirmar') botoes(c, [['baixar', 'Baixar', () => acaoDl(c, 'confirmar'), 'pri'], ['lixo', 'Não', () => acaoDl(c, 'cancelar'), 'sec']]);
    else if (d.fase === 'baixando') botoes(c, [['lixo', 'Cancelar', () => acaoDl(c, 'cancelar'), 'sec']]);
    else if (d.fase === 'pronto') botoes(c, [['pasta', 'Abrir a pasta', () => abrePasta()]]);
    else if (d.fase === 'falhou') botoes(c, [['tentar', 'Tentar de novo', () => { dls.delete(d.id); fecha(c); pedeDownload(d.url, ''); }, 'pri']]);
    else botoes(c, []);
    const ic = c.querySelector('.td-ic');
    ic.getAnimations().forEach(a => { if (a.id === 'vai') a.cancel(); });
    if (lite()) return;
    if (d.fase === 'baixando') { const a = ic.animate([{ transform: 'translate3d(0,-3px,0)' }, { transform: 'translate3d(0,4px,0)' }, { transform: 'translate3d(0,-3px,0)' }], { duration: 1100, iterations: Infinity, easing: 'ease-in-out' }); a.id = 'vai'; }
    if (d.fase === 'pronto' && antes) { ic.animate([{ transform: 'scale(1)' }, { transform: 'scale(1.18)', offset: .4 }, { transform: 'scale(1)' }], { duration: 520, easing: 'cubic-bezier(.3,1.5,.5,1)' }); logLine('ok', 'Tor: "' + d.nome + '" salvo em dados/tor/downloads (' + fmtB(d.bytes) + ') · a Athena não abre o arquivo'); }
    if (d.fase === 'falhou' && antes) logLine('err', 'Tor: download de "' + d.nome + '": ' + d.erro);
  }
  async function acaoDl(c, acao) {
    try {
      const r = await fetch('/api/tor/download', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ [acao]: c._dl }) });
      const d = await r.json(); if (!r.ok) throw new Error(d.erro || 'erro ' + r.status);
      if (d.id) pintaDl(c, d);
      if (acao === 'confirmar') { logLine('info', 'Tor: baixando "' + c._d.nome + '"' + (c._d.perigoso ? ' (executável: a Athena nunca o abre)' : '')); vigia(); }
      if (acao === 'cancelar' && c._fase !== 'baixando') setTimeout(() => { if (c.isConnected && c._fase === 'cancelado') { dls.delete(c._dl); fecha(c); } }, 900);
    } catch (e) { logLine('err', 'Tor: ' + e.message); }
  }
  function vigia() {
    clearTimeout(dlTimer);
    const ids = [...dls.entries()].filter(([, c]) => c.isConnected && c._fase === 'baixando').map(([id]) => id);
    if (!ids.length) return;
    dlTimer = setTimeout(async () => {
      try { const r = await fetch('/api/tor/downloads?ids=' + ids.join(','), { cache: 'no-store' }); const j = await r.json(); (j.downloads || []).forEach(d => { const c = dls.get(d.id); if (c && c.isConnected) pintaDl(c, d); }); } catch (_) {}
      vigia();
    }, 450);
  }
  async function abrePasta() {
    try { const r = await fetch('/api/tor/download', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ pasta: true }) }); const d = await r.json(); if (d.ok && typeof Shell !== 'undefined' && Shell.paraApps) setTimeout(Shell.paraApps, 50); logLine(d.ok ? 'info' : 'warn', d.ok ? 'Tor: pasta de downloads aberta' : 'Tor: não abri a pasta; ela fica em ' + d.pasta); } catch (_) {}
  }

  function limpar() {
    [...cartoes.values()].forEach(c => { solta(c); if (c.isConnected) removePopup(c); }); cartoes.clear(); infoImg.clear(); dls.clear(); clearTimeout(dlTimer);
    soltaCaptchas(leitorEl);
    if (leitorEl && leitorEl.isConnected) removePopup(leitorEl); leitorEl = null; pilha = []; atual = null;
  }

  /* ================================================================ o que chega do chat */
  // "o Modo Tor está desligado": um clique liga, espera conectar e refaz o pedido sozinha
  function oferta(bubble, pedido) {
    if (!bubble) { logLine('warn', 'o Modo Tor está desligado'); return; }
    const b = document.createElement('button'); b.className = 'open-chip tor-chip'; b.type = 'button';
    const sp = () => b.querySelector('span');
    b.innerHTML = IC.cebola + '<span></span>'; sp().textContent = pedido ? 'LIGAR O MODO TOR E CONTINUAR' : 'LIGAR O MODO TOR';
    b.onclick = async () => {
      b.disabled = true;
      await alternar(true);
      if (!est.ligado) { b.disabled = false; return; }
      const t0 = Date.now();
      while (est.ligado && est.fase !== 'pronto' && est.fase !== 'erro' && Date.now() - t0 < 240000) {
        sp().textContent = (est.fase === 'baixando' ? 'BAIXANDO O TOR · ' : 'CONECTANDO · ') + (est.progresso || 0) + '%';
        await new Promise(r => setTimeout(r, 300));
      }
      if (est.fase !== 'pronto') { sp().textContent = 'O TOR NÃO CONECTOU · TENTAR DE NOVO'; b.disabled = false; return; }
      sp().textContent = 'MODO TOR LIGADO';
      if (pedido && typeof sendQuick === 'function') sendQuick(pedido);
    };
    bubble.appendChild(b);
  }
  function resultado(bubble, d) {
    if (d.tor_ctl) alternar(d.tor_ctl === 'ligar');
    if (d.tor_oferta && !est.ligado) oferta(bubble, typeof d.tor_oferta === 'string' ? d.tor_oferta : '');
    if (d.tor_fav) sync();
    if (d.tor_dl) setTimeout(() => cartaoDl(d.tor_dl), 200);
    if (bubble && d.tor_dl && !d.tor) {
      const b = document.createElement('button'); b.className = 'open-chip tor-chip'; b.type = 'button';
      b.innerHTML = IC.baixar + '<span></span>'; b.querySelector('span').textContent = 'VER ARQUIVO · ' + d.tor_dl.nome.slice(0, 28).toUpperCase();
      b.onclick = () => { const c = dls.get(d.tor_dl.id); if (c && c.isConnected) cartaoDl(c._d); else cartaoDl(d.tor_dl); };
      bubble.appendChild(b);
    }
    const imgs = d.tor_imgs || [];
    imgs.forEach(i => infoImg.set(i.id, i));
    if (d.tor) { const pg = { ...d.tor, _imgs: d.tor.tipo === 'pagina' ? imgs.filter(i => i.pagina === d.tor.url) : [] }; mostra(pg); }
    // as primeiras imagens já aparecem como cartões trancados ao lado da esfera; o resto fica na lista do leitor
    setTimeout(() => { const n = grade().n; imgs.slice(0, n).forEach((i, k) => setTimeout(() => cartaoImg(i, false), k * 150)); }, 240);
    if (bubble && d.tor) {
      const b = document.createElement('button'); b.className = 'open-chip tor-chip'; b.type = 'button';
      b.innerHTML = IC.cebola + '<span></span>'; b.querySelector('span').textContent = d.tor.tipo === 'busca' ? 'VER RESULTADOS' : 'VER NO LEITOR' + (imgs.length ? ' · ' + imgs.length + ' IMAGENS TRANCADAS' : '');
      const pg = { ...d.tor, _imgs: d.tor.tipo === 'pagina' ? imgs.filter(i => i.pagina === d.tor.url) : [] };
      b.onclick = () => { if (!est.ligado) return logLine('warn', 'o Modo Tor está desligado'); mostra(pg, atual && atual.url === pg.url); };
      bubble.appendChild(b);
    }
  }
  // links .onion nas respostas: o navegador não abre; a Athena abre pelo Tor
  document.addEventListener('click', (e) => {
    const a = e.target.closest && e.target.closest('#chat a[href]');
    if (!a || !/\.onion(?:[:\/]|$)/i.test(a.getAttribute('href') || '')) return;
    e.preventDefault(); e.stopPropagation();
    if (est.ligado) navega({ link: a.getAttribute('href') }); else { logLine('warn', 'link .onion: ligue o Modo Tor para abrir'); alternar(true); }
  }, true);

  sync();
  return { alternar, painel, salvarFav, resultado, limpar, navega, abrePasta, esquecerTudo: () => pedir({ esquecer: '' }).then(() => logLine('ok', 'Tor: todas as sessões esquecidas')), get ligado() { return est.ligado; }, get pronto() { return est.fase === 'pronto'; }, _est: () => est, _cartoes: cartoes };
})();
