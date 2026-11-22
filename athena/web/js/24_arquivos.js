// Athena · arquivos que ela cria (PDF, Word, Excel, PowerPoint, HTML, ZIP, código…) e o VISUALIZADOR.
// O visualizador abre grande no centro e a esfera vai para o canto (só transform: a placa de vídeo anima, a 144 Hz).
// Cada tipo aparece do seu jeito: PDF no leitor do navegador, Word/Markdown como página, planilha em grade (com as
// fórmulas calculadas), slides um por vez, site rodando isolado, código colorido, .zip como lista de arquivos.
// Mudanças pedidas viram versões (dá para voltar). No modo anônimo os arquivos ficam só na memória (e dá para baixar).
const Arquivos = (() => {
  const SIS = document.body.dataset.sistema === '1';   // Athena System: nada do Chrome escapa dos documentos
  const $ = (id) => document.getElementById(id);
  const EASE = 'cubic-bezier(.16,1,.3,1)', MOLA = 'cubic-bezier(.3,1.25,.5,1)';
  const lite = () => document.body.classList.contains('lite');
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const S = (p) => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">${p}</svg>`;
  const IC = {
    baixar: S('<path d="M12 4v11"/><path d="M7 10.5l5 5 5-5"/><path d="M5 19.5h14"/>'),
    pasta: S('<path d="M3.5 7.5a2 2 0 0 1 2-2h4l2 2.2h7a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z"/>'),
    copiar: S('<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h2"/>'),
    cheia: S('<path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/>'), sai: S('<path d="M9 4v5H4M15 4v5h5M9 20v-5H4M15 20v-5h5"/>'),
    fechar: S('<path d="M6 6l12 12M18 6L6 18"/>'), lista: S('<rect x="3.5" y="4" width="7" height="7" rx="1.5"/><rect x="13.5" y="4" width="7" height="7" rx="1.5"/><rect x="3.5" y="13" width="7" height="7" rx="1.5"/><rect x="13.5" y="13" width="7" height="7" rx="1.5"/>'),
    enviar: S('<path d="M4.5 12h14"/><path d="M13 6.5l5.5 5.5-5.5 5.5"/>'), lixo: S('<path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12"/>'),
    hist: S('<path d="M4.5 12a7.5 7.5 0 1 0 2.2-5.3"/><path d="M4.5 4.5v4h4"/><path d="M12 8v4l3 2"/>'), ok: S('<path d="M5 12.5l4.5 4.5L19 7.5"/>'),
    pc: S('<rect x="3" y="4.5" width="18" height="12" rx="1.5"/><path d="M9 20h6M12 16.5V20"/>'), cel: S('<rect x="7" y="3" width="10" height="18" rx="2"/><path d="M11 18h2"/>'),
    recarregar: S('<path d="M4.5 12a7.5 7.5 0 1 0 2.2-5.3"/><path d="M4.5 4.5v4h4"/>'), esq: S('<path d="M15 5l-7 7 7 7"/>'), dir: S('<path d="M9 5l7 7-7 7"/>'),
    busca: S('<circle cx="11" cy="11" r="6.5"/><path d="M20 20l-4.2-4.2"/>'), pecas: S('<path d="M12 3v3M12 18v3M3 12h3M18 12h3"/><circle cx="12" cy="12" r="5"/>'),
  };
  // ícone de cada tipo: uma folha com a "etiqueta" colorida
  const CORES = { pdf: '#ef4444', docx: '#3b82f6', md: '#a78bfa', txt: '#94a3b8', xlsx: '#22c55e', csv: '#16a34a', pptx: '#f97316',
                  html: '#f59e0b', htm: '#f59e0b', zip: '#eab308', svg: '#ec4899' };
  const corDe = (ext) => CORES[ext] || '#38bdf8';
  function iconeTipo(ext, grande) {
    const c = corDe(ext), rot = (ext || '?').slice(0, 4).toUpperCase();
    return `<svg class="ft-ic${grande ? ' g' : ''}" viewBox="0 0 40 48"><path d="M7 2h18l10 10v31a3 3 0 0 1-3 3H7a3 3 0 0 1-3-3V5a3 3 0 0 1 3-3z" fill="rgba(255,255,255,.06)" stroke="rgba(255,255,255,.35)" stroke-width="1.5"/>`
      + `<path d="M25 2v10h10" fill="none" stroke="rgba(255,255,255,.35)" stroke-width="1.5"/><rect x="1" y="26" width="30" height="13" rx="3" fill="${c}"/>`
      + `<text x="16" y="35.6" text-anchor="middle" font-family="Share Tech Mono, monospace" font-size="${rot.length > 3 ? 7.4 : 8.6}" font-weight="700" fill="#fff">${esc(rot)}</text></svg>`;
  }
  const SINONIMOS = { documento: 'documento texto relatorio', planilha: 'planilha tabela', slides: 'apresentacao slides', html: 'site pagina',
                     pacote: 'pacote projeto site', codigo: 'codigo programa script', texto: 'texto', svg: 'imagem vetor logo' };
  const fmtB = (n) => !n ? '0 KB' : n >= 1e6 ? (n / 1e6).toFixed(1).replace('.', ',') + ' MB' : Math.max(1, Math.round(n / 1024)) + ' KB';
  const quando = (t) => { const d = new Date(t * 1000), h = new Date(); const mesmo = d.toDateString() === h.toDateString();
    return mesmo ? d.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' }) : d.toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' }) + ' ' + d.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' }); };
  function resumo(a) {
    const i = a.info || {}, p = [a.tipo];
    if (i.paginas) p.push(i.paginas + (i.paginas > 1 ? ' páginas' : ' página'));
    if (i.slides) p.push(i.slides + ' slides');
    if (i.abas) p.push(i.abas > 1 ? i.abas + ' abas' : (i.linhas || 0) + ' linhas');
    if (i.arquivos) p.push(i.arquivos + ' arquivos');
    if (!i.paginas && i.palavras) p.push(i.palavras + ' palavras');
    if (a.kind === 'codigo' && i.linhas) p.push(i.linhas + ' linhas');
    p.push(fmtB(a.tamanho));
    return p.join(' · ');
  }

  // ------------------------------------------------------------ o painel
  let el = null, aberto = false, atual = null, vendo = null, cheio = false, modo = '', fechando = 0;
  function monta() {
    if (el) return el;
    el = document.createElement('div'); el.id = 'doc-view'; el.setAttribute('role', 'dialog'); el.setAttribute('aria-label', 'Visualizador de arquivos'); el.tabIndex = -1;
    el.innerHTML = `<div class="dv-cab">
        <span class="dv-ic"></span>
        <div class="dv-tit"><b class="dv-nome"></b><span class="dv-sub"></span></div>
        <div class="dv-acoes">
          <div class="dv-vers"><button type="button" class="dv-b dv-vbtn" title="Versões">${IC.hist}<i>v1</i></button><div class="dv-vlista" role="menu"></div></div>
          <button type="button" class="dv-b dv-copiar" title="Copiar o conteúdo">${IC.copiar}</button>
          <button type="button" class="dv-b dv-baixar" title="Baixar">${IC.baixar}</button>
          <button type="button" class="dv-b dv-pasta" title="Abrir a pasta">${IC.pasta}</button>
          <button type="button" class="dv-b dv-cheia" title="Tela cheia">${IC.cheia}</button>
          <button type="button" class="dv-b dv-lista" title="Todos os arquivos">${IC.lista}</button>
          <button type="button" class="dv-b dv-fechar" title="Fechar (Esc)">${IC.fechar}</button>
        </div>
      </div>
      <div class="dv-aviso" hidden></div>
      <div class="dv-corpo"></div>
      <div class="dv-gerando" hidden><div class="dg-folha"><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i></div>
        <div class="dg-txt"><b>Escrevendo o arquivo…</b><span class="dg-sec"></span><span class="dg-n"></span></div></div>
      <form class="dv-pe" autocomplete="off"><input class="dv-pedir" placeholder="Pedir uma mudança neste arquivo… (ex.: troca o título, acrescenta uma coluna)" maxlength="600" spellcheck="false">
        <button type="submit" class="dv-env" title="Pedir">${IC.enviar}</button></form>`;
    $('center').appendChild(el);
    const q = (s) => el.querySelector(s);
    q('.dv-fechar').onclick = () => fechar();
    q('.dv-cheia').onclick = () => telaCheia();
    q('.dv-lista').onclick = () => lista();
    q('.dv-baixar').onclick = () => { if (atual) baixa(atual, vendo); };
    q('.dv-pasta').onclick = () => { if (atual) pasta(atual); };
    q('.dv-copiar').onclick = copia;
    q('.dv-vbtn').onclick = (e) => { e.stopPropagation(); q('.dv-vers').classList.toggle('aberta'); };
    document.addEventListener('click', (e) => { if (el && !e.target.closest('.dv-vers')) el.querySelector('.dv-vers').classList.remove('aberta'); });
    q('.dv-pe').onsubmit = (e) => {
      e.preventDefault();
      const i = q('.dv-pedir'), t = i.value.trim(); if (!t || !atual) return;
      i.value = '';
      sendQuick('No arquivo ' + atual.nome + ': ' + t, { arquivo_atual: atual.id });
    };
    // teclado: vale com o visualizador aberto, menos quando o Senhor está digitando em algum campo
    document.addEventListener('keydown', (e) => {
      if (!aberto || (e.target && e.target.closest && e.target.closest('input, textarea, select, [contenteditable]'))) return;
      if (e.key === 'Escape') { e.preventDefault(); e.stopImmediatePropagation(); cheio ? telaCheia() : fechar(); return; }
      if (modo === 'slides') {
        if (e.key === 'ArrowRight' || e.key === 'PageDown' || e.key === ' ') { e.preventDefault(); slideVai(1); }
        if (e.key === 'ArrowLeft' || e.key === 'PageUp') { e.preventDefault(); slideVai(-1); }
      }
    }, true);
    window.addEventListener('resize', () => { if (aberto) { posEsfera(); if (modo === 'slides') escalaSlides(); } });
    return el;
  }

  // a esfera desliza para o canto direito do cabeçalho (e volta ao fechar)
  function posEsfera() {
    const orb = $('orb-wrap'), col = $('center'); if (!orb || !col || !el) return;
    const prev = document.body.style.getPropertyValue('--dv-dx');
    document.body.classList.add('dv-medindo');                 // mede sem a transformação atual
    const r = orb.getBoundingClientRect(), c = col.getBoundingClientRect(), cab = el.querySelector('.dv-cab').getBoundingClientRect();
    document.body.classList.remove('dv-medindo');
    const alvoX = c.right - 52, alvoY = cab.top + cab.height / 2 + 2;
    document.body.style.setProperty('--dv-dx', (alvoX - (r.left + r.width / 2)).toFixed(1) + 'px');
    document.body.style.setProperty('--dv-dy', (alvoY - (r.top + r.height / 2)).toFixed(1) + 'px');
    void prev;
  }

  function abre() {
    monta();
    if (aberto) return;
    aberto = true; clearTimeout(fechando);
    el.classList.remove('saindo'); el.style.display = '';
    document.body.classList.add('doc-aberto');
    posEsfera();
    if (!lite()) {
      el.animate([{ opacity: 0, transform: 'translate3d(0,26px,0) scale(.965)' }, { opacity: 1, transform: 'none' }], { duration: 560, easing: EASE });
      el.querySelector('.dv-cab').animate([{ opacity: 0, transform: 'translate3d(0,-8px,0)' }, { opacity: 1, transform: 'none' }], { duration: 500, delay: 120, easing: EASE, fill: 'backwards' });
    }
    setTimeout(() => { try { el.focus({ preventScroll: true }); } catch (_) {} }, 50);
  }
  function fechar() {
    if (!aberto || !el) return;
    aberto = false; cheio = false; el.classList.remove('cheio'); document.body.classList.remove('dv-cheio');
    document.body.classList.remove('doc-aberto');
    const fim = () => { el.style.display = 'none'; el.querySelector('.dv-corpo').innerHTML = ''; modo = ''; };
    if (lite()) return fim();
    el.classList.add('saindo');
    el.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'translate3d(0,22px,0) scale(.97)' }], { duration: 320, easing: 'cubic-bezier(.4,0,1,1)', fill: 'forwards' })
      .finished.then(() => { if (!aberto) { fim(); el.getAnimations().forEach(a => a.cancel()); } }).catch(() => {});
  }
  function telaCheia() {
    cheio = !cheio; el.classList.toggle('cheio', cheio); document.body.classList.toggle('dv-cheio', cheio);
    el.querySelector('.dv-cheia').innerHTML = cheio ? IC.sai : IC.cheia;
    el.querySelector('.dv-cheia').title = cheio ? 'Sair da tela cheia (Esc)' : 'Tela cheia';
    if (!lite()) el.animate([{ opacity: .6, transform: 'scale(.985)' }, { opacity: 1, transform: 'none' }], { duration: 380, easing: EASE });
    setTimeout(() => { posEsfera(); if (modo === 'slides') escalaSlides(); }, 30);
  }

  // ------------------------------------------------------------ cabeçalho e versões
  function pintaCab(a, v) {
    const q = (s) => el.querySelector(s);
    q('.dv-ic').innerHTML = iconeTipo(a.ext, true);
    q('.dv-nome').textContent = a.nome; q('.dv-nome').title = a.nome;
    q('.dv-sub').textContent = resumo(a) + (a.anonimo ? ' · só na memória (anônimo)' : '') + ' · ' + quando(a.atualizado);
    q('.dv-pasta').hidden = !!a.anonimo;
    q('.dv-copiar').hidden = !['documento', 'texto', 'codigo', 'html', 'svg', 'pacote'].includes(a.kind);
    q('.dv-vbtn i').textContent = 'v' + v + (a.versoes.length > 1 ? ' de ' + a.versoes.length : '');
    q('.dv-vers').classList.toggle('varias', a.versoes.length > 1);
    q('.dv-vlista').innerHTML = a.versoes.slice().reverse().map(x => `<button type="button" role="menuitem" data-v="${x.n}" class="${x.n === v ? 'on' : ''}">`
      + `<b>v${x.n}${x.n === a.versao ? ' <em>atual</em>' : ''}</b><span>${esc(x.pedido || 'primeira versão')}</span><i>${quando(x.criado)} · ${fmtB(x.tamanho)}</i></button>`).join('');
    q('.dv-vlista').querySelectorAll('button').forEach(b => b.onclick = () => { q('.dv-vers').classList.remove('aberta'); mostra(a.id, +b.dataset.v); });
    const av = q('.dv-aviso');
    if (v !== a.versao) {
      av.hidden = false;
      av.innerHTML = `<span>Vendo a <b>versão ${v}</b> (a atual é a ${a.versao}).</span><button type="button" class="dv-usar">Voltar para esta versão</button><button type="button" class="dv-atual">Ver a atual</button>`;
      av.querySelector('.dv-usar').onclick = async () => {
        const r = await fetch('/api/arquivos/' + a.id, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ versao: v }) });
        const d = await r.json(); if (d.id) { logLine('ok', 'arquivo: ' + d.nome + ' voltou para a versão ' + v); mostra(d.id, v); }
      };
      av.querySelector('.dv-atual').onclick = () => mostra(a.id);
    } else av.hidden = true;
  }

  // ------------------------------------------------------------ mostrar um arquivo
  let pedidoMostra = 0;
  async function mostra(id, v) {
    abre();
    const minha = ++pedidoMostra;
    el.classList.remove('lista', 'gerando');
    el.querySelector('.dv-gerando').hidden = true;
    el.querySelector('.dv-pe').hidden = false;
    let d;
    try {
      const r = await fetch('/api/arquivos/' + id + '/previa' + (v ? '?v=' + v : ''), { cache: 'no-store' });
      d = await r.json(); if (!r.ok) throw new Error(d.erro || 'erro ' + r.status);
    } catch (e) { if (minha === pedidoMostra) erro('Não consegui abrir: ' + e.message); return; }
    if (minha !== pedidoMostra) return;
    atual = d.arquivo; vendo = d.v; modo = d.modo;
    fetch('/api/arquivos/' + id, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ aberto: true }) }).catch(() => {});
    pintaCab(atual, vendo);
    const corpo = el.querySelector('.dv-corpo');
    corpo.className = 'dv-corpo m-' + d.modo;
    corpo.innerHTML = '';
    const base = '/api/arquivos/' + id;
    if (d.modo === 'pdf') corpo.innerHTML = `<iframe class="dv-pdf" title="PDF" src="${base}/arquivo?v=${vendo}#view=FitH&toolbar=${SIS ? 0 : 1}&navpanes=0"></iframe>`;   // Athena System: sem a barra do leitor do Chrome (baixar/imprimir)
    else if (d.modo === 'pagina') pagina(corpo, d.html);
    else if (d.modo === 'planilha') planilha(corpo, d);
    else if (d.modo === 'slides') slides(corpo, d);
    else if (d.modo === 'site') site(corpo, `${base}/site/${vendo}/index.html`);
    else if (d.modo === 'pacote') pacote(corpo, d, base);
    else if (d.modo === 'codigo') codigo(corpo, d);
    else if (d.modo === 'texto') { const p = document.createElement('pre'); p.className = 'dv-texto'; p.textContent = d.texto; corpo.appendChild(p); }
    else if (d.modo === 'imagem') corpo.innerHTML = `<div class="dv-img"><img alt="" src="${base}/arquivo?v=${vendo}"></div>`;
    if (!lite()) corpo.animate([{ opacity: 0, transform: 'translate3d(0,12px,0)' }, { opacity: 1, transform: 'none' }], { duration: 460, easing: EASE });
  }
  function erro(msg) {
    const corpo = el.querySelector('.dv-corpo'); corpo.className = 'dv-corpo m-erro';
    corpo.innerHTML = `<div class="dv-erro">${esc(msg)}</div>`;
  }

  function pagina(corpo, html) {
    // Word e Markdown: a página do documento, isolada (sem scripts), sobre um fundo de "mesa"
    // allow-same-origin sem allow-scripts: nada do documento roda, mas a Athena consegue medir a altura e cuidar dos cliques
    corpo.innerHTML = `<div class="dv-mesa"><iframe class="dv-folha" title="Documento" sandbox="allow-same-origin${SIS ? '' : ' allow-popups allow-popups-to-escape-sandbox'}"></iframe></div>`;
    const f = corpo.querySelector('iframe');
    f.srcdoc = html.replace('<head>', '<head><base target="_blank">');
    f.onload = () => {
      try {
        const doc = f.contentDocument; f.style.height = Math.max(400, doc.documentElement.scrollHeight + 8) + 'px';
        if (SIS) {   // Athena System: nada do Chrome dentro do documento (menu do botão direito, abrir link numa janela do Chrome)
          doc.addEventListener('contextmenu', (e) => e.preventDefault(), true);
          doc.addEventListener('dragstart', (e) => e.preventDefault(), true);
          doc.addEventListener('click', (e) => {
            const a = e.target.closest && e.target.closest('a[href]'); if (!a) return;
            e.preventDefault(); const u = a.getAttribute('href') || '';
            if (/^https?:/i.test(u) && window.__abreFora) window.__abreFora(a.href);
            else if (u.startsWith('#')) { const alvo = doc.getElementById(u.slice(1)); alvo && alvo.scrollIntoView({ behavior: 'smooth' }); }
          }, true);
        }
      } catch (_) {}
    };
  }

  function codigo(corpo, d) {
    const linhas = String(d.html || '').split('\n');
    if (linhas.length && linhas[linhas.length - 1] === '') linhas.pop();
    corpo.innerHTML = `<div class="dv-cod"><div class="dv-cod-cab"><span>${esc(d.linguagem || '')}</span><span>${d.linhas || linhas.length} linhas</span></div>`
      + `<pre><code>${linhas.map((l, i) => `<span class="ln"><i>${i + 1}</i>${l || ' '}</span>`).join('')}</code></pre></div>`;
  }

  function site(corpo, url) {
    corpo.innerHTML = `<div class="dv-site"><div class="dv-site-barra"><span class="dv-site-url">${IC.pecas}<b>visualização isolada · ${esc(url.split('/').pop())}</b></span>`
      + `<button type="button" class="dv-b2 on" data-l="pc" title="Tela de PC">${IC.pc}</button><button type="button" class="dv-b2" data-l="cel" title="Tela de celular">${IC.cel}</button>`
      + `<button type="button" class="dv-b2" data-r title="Recarregar">${IC.recarregar}</button></div>`
      + `<div class="dv-site-palco"><iframe class="dv-site-f" title="Site" sandbox="allow-scripts allow-forms allow-modals${SIS ? '' : ' allow-popups allow-downloads'}" referrerpolicy="no-referrer" src="${url}"></iframe></div></div>`;
    const f = corpo.querySelector('iframe'), palco = corpo.querySelector('.dv-site-palco');
    corpo.querySelectorAll('[data-l]').forEach(b => b.onclick = () => {
      corpo.querySelectorAll('[data-l]').forEach(x => x.classList.toggle('on', x === b));
      palco.classList.toggle('cel', b.dataset.l === 'cel');
    });
    corpo.querySelector('[data-r]').onclick = () => { f.src = url + (url.includes('?') ? '&' : '?') + 'r=' + Date.now(); };
  }

  // ------------------------------------------------------------ planilha: grade com abas e barra de fórmula
  function planilha(corpo, d) {
    const col = (n) => { let s = ''; n++; while (n) { const r = (n - 1) % 26; s = String.fromCharCode(65 + r) + s; n = Math.floor((n - 1) / 26); } return s; };
    corpo.innerHTML = `<div class="dv-plan" style="--pc:${esc(d.cor || '#22c55e')}"><div class="dv-fx"><b class="fx-ref">A1</b><i>fx</i><span class="fx-v"></span></div><div class="dv-grade"></div><div class="dv-abas"></div></div>`;
    const grade = corpo.querySelector('.dv-grade'), abas = corpo.querySelector('.dv-abas');
    const pinta = (k) => {
      const a = d.abas[k];
      const nc = Math.max(1, ...a.linhas.map(r => r.length));
      let h = '<table><thead><tr><th class="cnt"></th>' + Array.from({ length: nc }, (_, j) => `<th style="min-width:${Math.max(70, Math.min(320, (a.larguras[j] || 0) * 7.5 || 0))}px">${col(j)}</th>`).join('') + '</tr></thead><tbody>';
      a.linhas.forEach((r, i) => {
        h += `<tr${i === 0 && a.cab ? ' class="cab"' : ''}><th class="cnt">${i + 1}</th>`;
        for (let j = 0; j < nc; j++) { const c = r[j] || { v: '' }; h += `<td data-r="${col(j)}${i + 1}" data-f="${esc(c.f || '')}" class="${c.n ? 'n' : ''}${c.f ? ' fx' : ''}">${esc(c.v)}</td>`; }
        h += '</tr>';
      });
      grade.innerHTML = h + '</tbody></table>';
      abas.querySelectorAll('button').forEach((b, i) => b.classList.toggle('on', i === k));
      const sel = (td) => { grade.querySelectorAll('td.sel').forEach(x => x.classList.remove('sel')); td.classList.add('sel');
        corpo.querySelector('.fx-ref').textContent = td.dataset.r; corpo.querySelector('.fx-v').textContent = td.dataset.f || td.textContent; };
      grade.onclick = (e) => { const td = e.target.closest('td'); if (td) sel(td); };
      const primeiro = grade.querySelector('tbody td'); if (primeiro) sel(primeiro);
      if (a.grafico) { const g = a.grafico; corpo.querySelector('.fx-v').title = ''; abas.dataset.g = (g.titulo || 'gráfico') + ' (' + (g.tipo || 'barra') + ')'; }
    };
    abas.innerHTML = d.abas.map((a, i) => `<button type="button">${esc(a.nome)}</button>`).join('')
      + (d.abas.some(a => a.grafico) ? '<span class="dv-gnota">o gráfico aparece no arquivo do Excel</span>' : '');
    abas.querySelectorAll('button').forEach((b, i) => b.onclick = () => pinta(i));
    pinta(0);
  }

  // ------------------------------------------------------------ slides: um por vez, com miniaturas
  let sl = { d: null, i: 0 };
  function slideHtml(s, n, total, d) {
    const t = s.tipo, topicos = (xs) => '<ul>' + (xs || []).map(x => `<li>${esc(x)}</li>`).join('') + '</ul>';
    let h = '';
    if (t === 'capa' || t === 'fim' || t === 'secao') h = `<div class="sd-faixa"></div><div class="sd-meio"><i class="sd-barra"></i><h1>${esc(s.titulo || '')}</h1>${s.subtitulo ? `<p>${esc(s.subtitulo)}</p>` : ''}</div>`;
    else if (t === 'destaque') h = `<i class="sd-barra"></i>${s.titulo ? `<h3>${esc(s.titulo)}</h3>` : ''}<div class="sd-num">${esc(s.numero || '')}</div><p class="sd-ntxt">${esc(s.texto || '')}</p>`;
    else if (t === 'citacao') h = `<div class="sd-aspas">“</div><blockquote>${esc(s.texto || '')}</blockquote>${s.autor ? `<cite>— ${esc(s.autor)}</cite>` : ''}`;
    else {
      h = `<i class="sd-barra"></i><h2>${esc(s.titulo || '')}</h2>`;
      if (t === 'duas_colunas') h += '<div class="sd-cols">' + ['esquerda', 'direita'].map(l => { const c = s[l] || {}; return `<div>${c.titulo ? `<h4>${esc(c.titulo)}</h4>` : ''}${topicos(c.topicos)}</div>`; }).join('') + '</div>';
      else if (t === 'tabela') h += `<table><thead><tr>${(s.cabecalho || []).map(c => `<th>${esc(c)}</th>`).join('')}</tr></thead><tbody>${(s.linhas || []).map(r => `<tr>${r.map(c => `<td>${esc(c)}</td>`).join('')}</tr>`).join('')}</tbody></table>`;
      else h += topicos(s.topicos);
    }
    return `<div class="sd sd-${t} ${d.tema}" style="--sc:${esc(d.cor)}">${h}${t !== 'capa' ? `<span class="sd-pg">${n} / ${total}</span>` : ''}</div>`;
  }
  function slides(corpo, d) {
    sl = { d, i: 0 };
    corpo.innerHTML = `<div class="dv-slides"><div class="dv-palco"><div class="dv-slide-esc"></div><button type="button" class="dv-seta e" title="Anterior (←)">${IC.esq}</button><button type="button" class="dv-seta d" title="Próximo (→)">${IC.dir}</button></div>`
      + `<div class="dv-notas"></div><div class="dv-miniaturas">${d.slides.map((s, i) => `<button type="button" class="dv-mini" data-i="${i}"><div class="dv-mini-esc">${slideHtml(s, i + 1, d.slides.length, d)}</div><i>${i + 1}</i></button>`).join('')}</div></div>`;
    corpo.querySelector('.e').onclick = () => slideVai(-1);
    corpo.querySelector('.d').onclick = () => slideVai(1);
    corpo.querySelectorAll('.dv-mini').forEach(b => b.onclick = () => slideIr(+b.dataset.i));
    slideIr(0, true);
    requestAnimationFrame(escalaSlides);
  }
  function slideIr(i, sem) {
    const d = sl.d; if (!d) return;
    i = Math.max(0, Math.min(d.slides.length - 1, i));
    const dir = i >= sl.i ? 1 : -1; sl.i = i;
    const box = el.querySelector('.dv-slide-esc'); if (!box) return;
    box.innerHTML = slideHtml(d.slides[i], i + 1, d.slides.length, d);
    el.querySelector('.dv-notas').textContent = d.slides[i].notas ? 'Notas: ' + d.slides[i].notas : '';
    el.querySelectorAll('.dv-mini').forEach((b, k) => b.classList.toggle('on', k === i));
    const m = el.querySelector('.dv-mini.on'); if (m) m.scrollIntoView({ block: 'nearest', inline: 'nearest' });
    escalaSlides();
    if (!sem && !lite()) box.firstElementChild.animate([{ opacity: 0, transform: `translate3d(${dir * 40}px,0,0)` }, { opacity: 1, transform: 'none' }], { duration: 380, easing: EASE });
  }
  const slideVai = (k) => slideIr(sl.i + k);
  function escalaSlides() {
    // cada slide é desenhado em 1280×720 e encolhido por transform (nítido e sem recalcular o layout)
    const palco = el && el.querySelector('.dv-palco'); if (!palco) return;
    const r = palco.getBoundingClientRect(), k = Math.min((r.width - 24) / 1280, (r.height - 24) / 720);
    const box = palco.querySelector('.dv-slide-esc'); box.style.transform = `translate(-50%,-50%) scale(${Math.max(0.1, k)})`;
    el.querySelectorAll('.dv-mini-esc').forEach(m => { m.style.transform = 'scale(' + (128 / 1280) + ')'; });
  }

  // ------------------------------------------------------------ pacote (.zip): lista de arquivos + prévia de cada um
  function pacote(corpo, d, base) {
    corpo.innerHTML = `<div class="dv-pac"><div class="dv-arvore"><div class="dv-arv-t">${d.arvore.length} arquivos no pacote</div>`
      + d.arvore.map(f => `<button type="button" data-c="${esc(f.caminho)}" style="--nv:${f.caminho.split('/').length - 1}">${iconeTipo(f.ext)}<span><b>${esc(f.caminho.split('/').pop())}</b>`
      + `<i>${esc(f.caminho.includes('/') ? f.caminho.slice(0, f.caminho.lastIndexOf('/') + 1) : '')}${fmtB(f.tamanho)}</i></span></button>`).join('')
      + `</div><div class="dv-pac-ver"></div></div>`;
    const ver = corpo.querySelector('.dv-pac-ver');
    const abrirArq = async (c, comoSite) => {
      corpo.querySelectorAll('.dv-arvore button').forEach(b => b.classList.toggle('on', b.dataset.c === c));
      if (comoSite) return site(ver, `${base}/site/${vendo}/${c.split('/').map(encodeURIComponent).join('/')}`);
      const r = await fetch(`${base}/pacote/${vendo}/${c.split('/').map(encodeURIComponent).join('/')}`, { cache: 'no-store' });
      const p = await r.json();
      if (p.modo === 'pagina') pagina(ver, p.html);
      else if (p.modo === 'codigo') codigo(ver, p);
      else { ver.innerHTML = ''; const pre = document.createElement('pre'); pre.className = 'dv-texto'; pre.textContent = p.texto || ''; ver.appendChild(pre); }
      if (/\.html?$/i.test(c)) {
        const b = document.createElement('button'); b.type = 'button'; b.className = 'dv-versite'; b.innerHTML = IC.pc + '<span>Ver funcionando</span>';
        b.onclick = () => abrirArq(c, true); ver.prepend(b);
      }
    };
    corpo.querySelectorAll('.dv-arvore button').forEach(b => b.onclick = () => abrirArq(b.dataset.c, false));
    if (d.inicio) abrirArq(d.inicio, true); else if (d.arvore[0]) abrirArq(d.arvore[0].caminho, false);
  }

  // ------------------------------------------------------------ escrevendo: a folha vai se preenchendo
  let gerandoDe = null;
  function gerando(p, msg) {
    abre();
    el.classList.remove('lista');
    const g = el.querySelector('.dv-gerando');
    if (p && p.inicio) {
      gerandoDe = p; modo = 'gerando'; atual = p.id ? atual : null;
      el.querySelector('.dv-ic').innerHTML = iconeTipo(p.ext || '', true);
      el.querySelector('.dv-nome').textContent = p.nome || 'arquivo';
      el.querySelector('.dv-sub').textContent = 'escrevendo…';
      el.querySelector('.dv-aviso').hidden = true;
      el.querySelector('.dv-pe').hidden = true;
      if (!p.id) { el.querySelector('.dv-corpo').innerHTML = ''; el.querySelector('.dv-corpo').className = 'dv-corpo'; }
      g.hidden = false; g.classList.toggle('sobre', !!p.id); el.classList.add('gerando');
      g.querySelector('.dg-sec').textContent = ''; g.querySelector('.dg-n').textContent = '';
      if (!lite()) g.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 300 });
    }
    if (g.hidden) return;
    if (p && p.chars != null) {
      g.querySelector('.dg-n').textContent = p.chars ? p.chars.toLocaleString('pt-BR') + ' caracteres' : '';
      if (p.secao) g.querySelector('.dg-sec').textContent = p.secao;
      const nl = Math.min(8, 1 + Math.floor((p.chars || 0) / 600));
      g.querySelectorAll('.dg-folha i').forEach((x, k) => x.classList.toggle('on', k < nl));
    } else if (msg) {
      g.querySelector('.dg-sec').textContent = msg.replace(/^arquivo:\s*/, '');
    }
  }
  function falhou(msg) {
    if (!el || el.querySelector('.dv-gerando').hidden) return;
    const g = el.querySelector('.dv-gerando');
    g.querySelector('b').textContent = 'Não deu certo';
    g.querySelector('.dg-sec').textContent = msg || '';
    g.classList.add('erro');
    setTimeout(() => { g.classList.remove('erro'); g.querySelector('b').textContent = 'Escrevendo o arquivo…'; }, 15000);
  }

  // ------------------------------------------------------------ todos os arquivos
  async function lista() {
    abre();
    el.classList.add('lista'); el.classList.remove('gerando'); modo = 'lista'; pedidoMostra++;
    el.querySelector('.dv-gerando').hidden = true; el.querySelector('.dv-aviso').hidden = true; el.querySelector('.dv-pe').hidden = true;
    el.querySelector('.dv-ic').innerHTML = `<span class="dv-ic-lista">${IC.lista}</span>`;
    el.querySelector('.dv-nome').textContent = 'Arquivos';
    const anon = document.body.classList.contains('anon');
    el.querySelector('.dv-sub').textContent = anon ? 'modo anônimo: só os desta sessão, na memória' : 'tudo o que a Athena criou';
    el.querySelector('.dv-pasta').hidden = anon;
    el.querySelector('.dv-copiar').hidden = true;
    el.querySelector('.dv-pasta').onclick = () => pasta(null);
    const corpo = el.querySelector('.dv-corpo'); corpo.className = 'dv-corpo m-lista';
    corpo.innerHTML = `<div class="dv-bib"><label class="dv-busca">${IC.busca}<input placeholder="Buscar pelo nome ou pelo tipo…" spellcheck="false"></label><div class="dv-grid"></div></div>`;
    let todos = [];
    try { todos = (await (await fetch('/api/arquivos?anonimo=' + (anon ? 1 : 0), { cache: 'no-store' })).json()).arquivos || []; } catch (_) {}
    const grid = corpo.querySelector('.dv-grid');
    const pinta = (filtro) => {
      const f = (filtro || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
      const xs = todos.filter(a => !f || (a.nome + ' ' + a.tipo + ' ' + a.ext + ' ' + (SINONIMOS[a.kind] || '')).toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').includes(f));
      grid.innerHTML = xs.length ? xs.map((a, i) => `<div class="dv-card" data-id="${a.id}" style="--i:${Math.min(i, 14)};--tc:${corDe(a.ext)}" tabindex="0">${iconeTipo(a.ext, true)}`
        + `<div class="dv-card-t"><b title="${esc(a.nome)}">${esc(a.nome)}</b><span>${esc(resumo(a))}</span><i>${quando(a.atualizado)}${a.versoes.length > 1 ? ' · ' + a.versoes.length + ' versões' : ''}</i></div>`
        + `<div class="dv-card-a"><button type="button" class="dv-b" data-a="baixar" title="Baixar">${IC.baixar}</button><button type="button" class="dv-b" data-a="apagar" title="Apagar">${IC.lixo}</button></div></div>`).join('')
        : `<div class="dv-vazio">${todos.length ? 'Nada com esse nome.' : 'Nenhum arquivo ainda. Peça no chat: "faz um PDF com…", "monta uma planilha de…", "cria um site de…".'}</div>`;
      if (!lite()) grid.querySelectorAll('.dv-card').forEach((c, i) => c.animate([{ opacity: 0, transform: 'translate3d(0,10px,0) scale(.98)' }, { opacity: 1, transform: 'none' }], { duration: 380, delay: Math.min(i, 14) * 28, easing: EASE, fill: 'backwards' }));
    };
    grid.onclick = async (e) => {
      const card = e.target.closest('.dv-card'); if (!card) return;
      const a = todos.find(x => x.id === card.dataset.id); if (!a) return;
      const bt = e.target.closest('[data-a]');
      if (bt && bt.dataset.a === 'baixar') return baixa(a);
      if (bt && bt.dataset.a === 'apagar') {
        if (!bt.classList.contains('certeza')) { bt.classList.add('certeza'); bt.title = 'Clique de novo para apagar'; setTimeout(() => bt.classList.remove('certeza'), 3000); return; }
        await fetch('/api/arquivos/' + a.id, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ apagar: true }) });
        logLine('info', 'arquivo apagado: ' + a.nome + (a.anonimo ? '' : ' (fica 30 dias na lixeira da Athena)'));
        todos = todos.filter(x => x.id !== a.id);
        if (!lite()) await card.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'scale(.92)' }], { duration: 220, easing: 'ease-in', fill: 'forwards' }).finished.catch(() => {});
        return pinta(corpo.querySelector('input').value);
      }
      mostra(a.id);
    };
    grid.onkeydown = (e) => { if (e.key === 'Enter' && e.target.classList.contains('dv-card')) mostra(e.target.dataset.id); };
    corpo.querySelector('input').oninput = (e) => pinta(e.target.value);
    pinta('');
  }

  // ------------------------------------------------------------ ações
  function baixa(a, v) {
    const l = document.createElement('a'); l.href = `/api/arquivos/${a.id}/arquivo?dl=1${v ? '&v=' + v : ''}`; l.download = a.nome;
    document.body.appendChild(l); l.click(); l.remove();
    logLine('ok', 'baixando ' + a.nome);
  }
  async function pasta(a) {
    try { const r = await fetch('/api/arquivos/' + (a ? a.id : '000000000000'), { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ pasta: true }) });
      const d = await r.json(); if (d.ok && typeof Shell !== 'undefined' && Shell.paraApps) setTimeout(Shell.paraApps, 50); logLine(d.ok ? 'info' : 'warn', d.ok ? 'pasta dos arquivos aberta' : 'os arquivos ficam em ' + (d.pasta || 'dados/arquivos')); } catch (_) {}
  }
  async function copia() {
    if (!atual) return;
    try {
      const t = await (await fetch(`/api/arquivos/${atual.id}/fonte?v=${vendo}`, { cache: 'no-store' })).text();
      await navigator.clipboard.writeText(t);
      const b = el.querySelector('.dv-copiar'); b.innerHTML = IC.ok; b.classList.add('ok'); setTimeout(() => { b.innerHTML = IC.copiar; b.classList.remove('ok'); }, 1400);
      logLine('ok', 'conteúdo de ' + atual.nome + ' copiado');
    } catch (e) { logLine('warn', 'não consegui copiar (' + e.message + ')'); }
  }

  // ------------------------------------------------------------ no chat: o cartão do arquivo e a instalação
  function cartao(bubble, a) {
    if (!bubble) return;
    const c = document.createElement('div'); c.className = 'arq-chip'; c.style.setProperty('--tc', corDe(a.ext));
    c.innerHTML = `${iconeTipo(a.ext, true)}<div class="arq-t"><b></b><span></span></div><div class="arq-a"><button type="button" class="arq-abrir">Abrir</button><button type="button" class="dv-b arq-dl" title="Baixar">${IC.baixar}</button></div>`;
    c.querySelector('b').textContent = a.nome; c.querySelector('b').title = a.nome;
    c.querySelector('span').textContent = resumo(a) + (a.versao > 1 ? ' · versão ' + a.versao : '');
    c.querySelector('.arq-abrir').onclick = () => mostra(a.id, a.versao);
    c.querySelector('.arq-dl').onclick = () => baixa(a, a.versao);
    bubble.appendChild(c);
    if (!lite()) c.animate([{ opacity: 0, transform: 'translate3d(0,8px,0)' }, { opacity: 1, transform: 'none' }], { duration: 420, easing: EASE });
  }
  function instalar(bubble, inf) {
    abre(); modo = 'instalar';
    el.querySelector('.dv-gerando').hidden = true; el.querySelector('.dv-pe').hidden = true; el.querySelector('.dv-aviso').hidden = true;
    el.querySelector('.dv-ic').innerHTML = iconeTipo('', true); el.querySelector('.dv-nome').textContent = 'Falta um componente';
    el.querySelector('.dv-sub').textContent = 'para criar ' + inf.tipo;
    const corpo = el.querySelector('.dv-corpo'); corpo.className = 'dv-corpo m-erro';
    corpo.innerHTML = `<div class="dv-inst"><p>Para fazer arquivos de <b>${esc(inf.tipo)}</b>, a Athena precisa de <b>${esc(inf.pacotes.join(', '))}</b> no Python dela. É rápido e é uma vez só.</p>`
      + `<button type="button" class="dv-inst-b">${IC.baixar}<span>Instalar agora</span></button><span class="dv-inst-st"></span></div>`;
    const b = corpo.querySelector('.dv-inst-b'), st = corpo.querySelector('.dv-inst-st');
    b.onclick = async () => {
      b.disabled = true; st.textContent = 'instalando…';
      await fetch('/api/arquivos/instalar', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ pacotes: inf.pacotes }) });
      const t0 = Date.now();
      while (Date.now() - t0 < 600000) {
        await new Promise(r => setTimeout(r, 1500));
        const d = await (await fetch('/api/arquivos/instalar')).json();
        if (!d.rodando) { st.textContent = d.fase === 'pronto' ? 'Pronto! Peça o arquivo de novo.' : 'Não deu: ' + (d.erro || d.fase); b.disabled = d.fase === 'pronto'; break; }
        st.textContent = d.fase || 'instalando…';
      }
    };
  }

  // ------------------------------------------------------------ o que vem do chat
  function etapa(ev) {
    if (ev.label !== 'Escrevendo o arquivo') return;
    if (ev.progresso) gerando(ev.progresso, ev.msg);
    else if (ev.level === 'err') falhou(ev.msg.replace(/^arquivo:\s*/, ''));
    else gerando(null, ev.msg);
  }
  function resultado(bubble, d) {
    if (d.arquivo) { cartao(bubble, d.arquivo); mostra(d.arquivo.id, d.arquivo.versao); }
    if (d.arquivo_instalar) instalar(bubble, d.arquivo_instalar);
  }
  // o anônimo mudou: os arquivos da memória somem; se o aberto era um deles, fecha
  new MutationObserver(() => { if (aberto && atual && atual.anonimo && !document.body.classList.contains('anon')) fechar(); })
    .observe(document.body, { attributes: true, attributeFilter: ['class'] });

  return { mostra, lista, fechar, etapa, resultado, get aberto() { return aberto; }, get atualId() { return aberto && atual ? atual.id : ''; }, _icone: iconeTipo };
})();
