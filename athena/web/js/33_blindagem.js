// Athena System · blindagem: a tela da Athena é desenhada pelo Chrome, mas nada do Chrome aparece para o Senhor.
// Sem busca do Chrome (F3/Ctrl+F), sem zoom, sem menu do botão direito, sem "abrir arquivo" ao arrastar, sem a
// bolinha de endereço no canto ao passar em links, sem dicas brancas do Chrome, sem autocompletar e sem sublinhado de
// ortografia, sem a janela de cor e a lista de opções do Chrome, sem tela cheia do Chrome, sem janela de download.
// Fora do Athena System (Windows) nada daqui roda.
(() => {
  if (document.body.dataset.sistema !== '1') return;
  const editavel = (el) => !!el && (el.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(el.tagName));

  // ------------------------------------------------------------ 1. atalhos do Chrome
  // (preventDefault sem parar o evento: os atalhos da própria Athena — Ctrl+, Ctrl+Espaço, Ctrl+Shift+X… — continuam)
  const F_BLOQ = new Set(['F1', 'F3', 'F5', 'F6', 'F7', 'F10', 'F11', 'F12', 'BrowserBack', 'BrowserForward', 'BrowserRefresh', 'BrowserSearch', 'BrowserHome']);
  const CTRL_BLOQ = new Set(['f', 'g', 'p', 's', 'u', 'o', 'h', 'j', 'd', 'l', 'r', 'e', 'k', 'n', 't', 'w', 'q', 'b', 'm', 'i', '=', '+', '-', '0', '_', 'pageup', 'pagedown', 'tab']);
  const CTRL_SHIFT_OK = new Set(['z', 'v', 'x', ' ', 'arrowleft', 'arrowright', 'arrowup', 'arrowdown', 'home', 'end']);
  document.addEventListener('keydown', (e) => {
    const k = (e.key || '').length === 1 ? e.key.toLowerCase() : (e.key || '').toLowerCase();
    let bloq = false;
    if (F_BLOQ.has(e.key) || /^f(1[3-9]|2[0-4])$/.test(k)) bloq = true;
    else if (e.ctrlKey && !e.altKey && !e.metaKey) bloq = e.shiftKey ? !CTRL_SHIFT_OK.has(k) : CTRL_BLOQ.has(k);
    else if (e.altKey && !e.ctrlKey && /^(arrowleft|arrowright|home|f|e|d)$/.test(k)) bloq = true;
    else if (e.shiftKey && k === 'escape') bloq = true;      // gerenciador de tarefas do Chrome
    else if (e.key === 'Alt' || e.key === 'AltGraph') bloq = !editavel(e.target);   // Alt sozinho não foca menu nenhum
    if (bloq) e.preventDefault();
  }, true);

  // botões laterais do mouse (voltar/avançar): o Chrome navegaria no histórico da janela da Athena
  const lateraisMouse = (e) => { if (e.button === 3 || e.button === 4) e.preventDefault(); };
  window.addEventListener('mouseup', lateraisMouse, true); window.addEventListener('mousedown', lateraisMouse, true);

  // ------------------------------------------------------------ 2. zoom (Ctrl + roda do mouse)
  // a roda só passa a ser vigiada enquanto o Ctrl está apertado: assim a rolagem normal continua leve (sem ouvinte que trava)
  let vigiaZoom = false;
  const semZoom = (e) => { if (e.ctrlKey) e.preventDefault(); };
  const ligaZoom = (on) => {
    if (on === vigiaZoom) return; vigiaZoom = on;
    if (on) window.addEventListener('wheel', semZoom, { passive: false, capture: true });
    else window.removeEventListener('wheel', semZoom, { capture: true });
  };
  window.addEventListener('keydown', (e) => { if (e.key === 'Control') ligaZoom(true); }, true);
  window.addEventListener('keyup', (e) => { if (e.key === 'Control') ligaZoom(false); }, true);
  window.addEventListener('blur', () => ligaZoom(false));

  // ------------------------------------------------------------ 3. botão direito: o menu do Chrome nunca aparece.
  // Nos campos de texto aparece o menu da Athena (desfazer, recortar, copiar, colar, selecionar tudo).
  const menuTxt = document.createElement('div'); menuTxt.id = 'ath-menu'; menuTxt.setAttribute('role', 'menu'); document.body.appendChild(menuTxt);
  let alvoTxt = null;
  const fechaMenuTxt = () => { menuTxt.classList.remove('on'); alvoTxt = null; };
  const temSel = (el) => { try { return el.isContentEditable ? !!String(getSelection()).length : el.selectionEnd > el.selectionStart; } catch (_) { return false; } };
  async function acaoTxt(k) {
    const el = alvoTxt; fechaMenuTxt(); if (!el) return;
    el.focus({ preventScroll: true });
    if (k === 'colar') {
      try { const t = await navigator.clipboard.readText(); if (t) document.execCommand('insertText', false, t); }
      catch (_) { logLine('warn', 'para colar, use Ctrl+V'); }
      return;
    }
    if (k === 'copiar' || k === 'recortar') {   // copiar pelo nosso caminho (o do Chrome pede permissão em alguns casos)
      try {
        const t = el.isContentEditable ? String(getSelection()) : el.value.slice(el.selectionStart, el.selectionEnd);
        if (t) await navigator.clipboard.writeText(t);
        if (k === 'recortar' && t) document.execCommand('delete');
      } catch (_) { document.execCommand(k === 'copiar' ? 'copy' : 'cut'); }
      return;
    }
    document.execCommand({ desfazer: 'undo', tudo: 'selectAll' }[k]);
  }
  menuTxt.addEventListener('pointerdown', (e) => { e.preventDefault(); e.stopPropagation(); });   // não tira o foco do campo
  menuTxt.addEventListener('click', (e) => { const b = e.target.closest('button[data-k]'); if (b && !b.disabled) acaoTxt(b.dataset.k); });
  window.addEventListener('contextmenu', (e) => {
    e.preventDefault();
    const el = e.target && e.target.closest ? e.target.closest('input, textarea, [contenteditable=""], [contenteditable="true"]') : null;
    if (!el || el.disabled || (el.tagName === 'INPUT' && /^(button|submit|checkbox|radio|range|color|file|hidden|image|reset)$/i.test(el.type))) { fechaMenuTxt(); return; }
    alvoTxt = el;
    const senha = el.hasAttribute('data-senha') || el.type === 'password', ro = el.readOnly, sel = temSel(el);
    const it = (k, t, atalho, on) => `<button type="button" role="menuitem" data-k="${k}"${on ? '' : ' disabled'}><span>${t}</span><kbd>${atalho}</kbd></button>`;
    menuTxt.innerHTML = it('desfazer', 'Desfazer', 'Ctrl+Z', !ro) + '<i></i>'
      + it('recortar', 'Recortar', 'Ctrl+X', sel && !ro && !senha) + it('copiar', 'Copiar', 'Ctrl+C', sel && !senha)
      + it('colar', 'Colar', 'Ctrl+V', !ro) + '<i></i>' + it('tudo', 'Selecionar tudo', 'Ctrl+A', true);
    menuTxt.classList.add('on');
    const w = menuTxt.offsetWidth, h = menuTxt.offsetHeight;
    menuTxt.style.left = Math.min(e.clientX, innerWidth - w - 8) + 'px'; menuTxt.style.top = Math.min(e.clientY, innerHeight - h - 8) + 'px';
  }, true);
  ['pointerdown', 'wheel', 'blur', 'resize'].forEach(ev => window.addEventListener(ev, (e) => { if (menuTxt.classList.contains('on') && !(e.target && menuTxt.contains(e.target))) fechaMenuTxt(); }, true));
  window.addEventListener('keydown', (e) => { if (e.key === 'Escape' && menuTxt.classList.contains('on')) { e.stopPropagation(); fechaMenuTxt(); } }, true);

  // ------------------------------------------------------------ 4. arrastar um arquivo para a tela não abre o arquivo no Chrome
  document.addEventListener('dragover', (e) => { if (!e.defaultPrevented && !editavel(e.target)) { e.preventDefault(); if (e.dataTransfer) e.dataTransfer.dropEffect = 'none'; } });
  document.addEventListener('drop', (e) => { if (!e.defaultPrevented && !editavel(e.target)) e.preventDefault(); });

  // ------------------------------------------------------------ 5. links: sem a bolinha de endereço do Chrome no canto
  const externo = (u) => {
    try { const x = new URL(u, location.href); return /^https?:$/.test(x.protocol) && x.origin !== location.origin && !/\.onion$/i.test(x.hostname) ? x.href : null; }
    catch (_) { return null; }
  };
  window.__abreFora = (u) => abreFora(u);   // documentos abertos na Athena (iframe) usam o mesmo caminho
  async function abreFora(url) {
    try {
      const r = await (await fetch('/api/sistema/abrir', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ url }) })).json();
      if (r.ok && typeof Shell !== 'undefined' && Shell.paraApps) setTimeout(Shell.paraApps, 50);
      if (!r.ok) logLine('err', 'não consegui abrir no Firefox: ' + (r.erro || '?'));
    } catch (e) { logLine('err', 'não consegui abrir no Firefox: ' + e.message); }
  }
  const linkDe = (el) => el && el.closest ? el.closest('a[href], a[data-href]') : null;
  const hrefDe = (a) => a.getAttribute('href') ?? a.dataset.href;
  function guardaHref(a) {   // sem href o Chrome não mostra o endereço; a Athena abre o link ela mesma
    if (!a.hasAttribute('href')) return;
    a.dataset.href = a.getAttribute('href'); a.removeAttribute('href');
    if (!a.hasAttribute('tabindex')) a.tabIndex = 0;
    if (!a.hasAttribute('role')) a.setAttribute('role', 'link');
    a.classList.add('ath-link');
  }
  document.addEventListener('pointerover', (e) => { const a = linkDe(e.target); if (a) guardaHref(a); }, true);
  document.addEventListener('focusin', (e) => { const a = linkDe(e.target); if (a) guardaHref(a); }, true);
  function segueLink(a, e) {
    const href = hrefDe(a); if (!href) return;
    if (a.hasAttribute('download') || /[?&]dl=1\b/.test(href)) { e.preventDefault(); baixa(href, a.getAttribute('download')); return; }
    const fora = externo(href);
    if (fora) { e.preventDefault(); abreFora(fora); return; }
    if (href.startsWith('#')) { e.preventDefault(); if (href.length > 1) location.hash = href; return; }
    e.preventDefault();   // página interna em outra janela/aba do Chrome: não (a Athena tem tudo na própria tela)
    if (!a.target || a.target === '_self') location.href = href;
  }
  // depois dos cliques dos próprios elementos (eles podem ter tratado o link): por isso na subida, não na descida
  document.addEventListener('click', (e) => { if (e.defaultPrevented || e.button !== 0) return; const a = linkDe(e.target); if (a && !a.hasAttribute('href')) segueLink(a, e); });
  document.addEventListener('auxclick', (e) => { if (e.button !== 1) return; const a = linkDe(e.target); if (!a) return; guardaHref(a); if (!e.defaultPrevented) segueLink(a, e); }, true);
  document.addEventListener('keydown', (e) => { if (e.key === 'Enter' && e.target && e.target.matches && e.target.matches('a.ath-link')) { e.preventDefault(); e.target.click(); } });
  // links clicados por código (exportar conversa, baixar da galeria, backup da memória…)
  const clickOrig = HTMLAnchorElement.prototype.click;
  HTMLAnchorElement.prototype.click = function () {
    const href = hrefDe(this);
    if (href && (this.hasAttribute('download') || /[?&]dl=1\b/.test(href))) { baixa(href, this.getAttribute('download')); return; }
    const fora = href && externo(href);
    if (fora) { abreFora(fora); return; }
    return clickOrig.call(this);
  };
  // janelas novas do Chrome: nunca. Sites vão para o Firefox (25_sistema.js); o resto não abre.
  const abreAntes = window.open;
  window.open = function (url, alvo, rec) {
    if (externo(url || '')) return abreAntes.call(window, url, alvo, rec);
    console.warn('[athena] janela do Chrome bloqueada:', url);
    return null;
  };

  // ------------------------------------------------------------ 6. downloads: direto na pasta Downloads, sem a janela do Chrome
  function nomeDoCabecalho(r) {
    const cd = r.headers.get('Content-Disposition') || '';
    const m = /filename\*=UTF-8''([^;]+)|filename="?([^";]+)"?/i.exec(cd);
    try { return m ? decodeURIComponent(m[1] || m[2]) : ''; } catch (_) { return m ? (m[1] || m[2]) : ''; }
  }
  function baixa(href, nome) {
    const pedido = fetch(href);   // começa agora: um endereço blob: pode ser apagado logo depois do clique
    pedido.then(async (r) => {
      if (!r.ok) throw new Error('HTTP ' + r.status);
      const b = await r.blob();
      let n = nome || nomeDoCabecalho(r) || decodeURIComponent((new URL(r.url || href, location.href).pathname.split('/').pop() || '')) || 'arquivo';
      if (!/\.[a-z0-9]{1,6}$/i.test(n)) { const ext = (b.type.split('/')[1] || '').split(/[;+]/)[0]; if (ext && ext.length <= 5) n += '.' + ext.replace('plain', 'txt').replace('jpeg', 'jpg'); }
      const fd = new FormData(); fd.append('arquivo', b, n);
      const j = await (await fetch('/api/os/baixar', { method: 'POST', headers: { 'X-Athena': '1' }, body: fd })).json();
      if (!j.ok) throw new Error(j.erro || 'não salvou');
      logLine('ok', 'salvo em Downloads: ' + j.nome);
    }).catch((e) => logLine('err', 'não consegui salvar o arquivo: ' + e.message));
  }

  // ------------------------------------------------------------ 7. dicas (title) com a cara da Athena, não a caixa branca do Chrome
  const dica = document.createElement('div'); dica.id = 'ath-dica'; dica.setAttribute('role', 'tooltip'); document.body.appendChild(dica);
  let dicaEl = null, dicaT = 0;
  const tiraTitle = (el) => { const t = el.getAttribute('title'); el.removeAttribute('title'); if (t) { el.dataset.dica = t; if (!el.hasAttribute('aria-label') && !el.textContent.trim()) el.setAttribute('aria-label', t); } };
  document.querySelectorAll('[title]').forEach(tiraTitle);
  new MutationObserver((ms) => {
    for (const m of ms) {
      if (m.type === 'attributes') { if (m.target.hasAttribute && m.target.hasAttribute('title')) tiraTitle(m.target); continue; }
      for (const n of m.addedNodes) {
        if (n.nodeType !== 1) continue;
        if (n.hasAttribute('title')) tiraTitle(n);
        n.querySelectorAll && n.querySelectorAll('[title]').forEach(tiraTitle);
        ajustaCampos(n);
      }
    }
  }).observe(document.body, { subtree: true, childList: true, attributes: true, attributeFilter: ['title'] });
  function escondeDica() { clearTimeout(dicaT); dicaEl = null; dica.classList.remove('on'); }
  function mostraDica(el) {
    if (!el.isConnected || !el.dataset.dica) return;
    dica.textContent = el.dataset.dica;
    const r = el.getBoundingClientRect(), w = dica.offsetWidth, h = dica.offsetHeight;
    let x = r.left + r.width / 2 - w / 2, y = r.bottom + 8;
    if (y + h > innerHeight - 6) y = r.top - h - 8;
    x = Math.max(6, Math.min(innerWidth - w - 6, x));
    dica.style.transform = `translate(${Math.round(x)}px, ${Math.round(y)}px)`;
    dica.classList.add('on');
  }
  document.addEventListener('pointerover', (e) => {
    const el = e.target.closest && e.target.closest('[data-dica]');
    if (el === dicaEl) return;
    escondeDica();
    if (!el || e.pointerType === 'touch') return;
    dicaEl = el; dicaT = setTimeout(() => mostraDica(el), 450);
  }, true);
  document.addEventListener('pointerout', (e) => { if (dicaEl && !(e.relatedTarget && dicaEl.contains(e.relatedTarget))) { if (!dicaEl.contains(e.target) || e.target === dicaEl) escondeDica(); } }, true);
  ['pointerdown', 'keydown', 'wheel'].forEach((ev) => document.addEventListener(ev, escondeDica, { capture: true, passive: true }));

  // ------------------------------------------------------------ 8. campos de texto: sem lista de "já digitado" e sem sublinhado de ortografia do Chrome
  function ajustaCampos(raiz) {
    const els = raiz.matches && raiz.matches('input, textarea') ? [raiz] : [...(raiz.querySelectorAll ? raiz.querySelectorAll('input, textarea') : [])];
    for (const el of els) {
      if (el.type === 'color') continue;
      if (!el.hasAttribute('autocomplete')) el.setAttribute('autocomplete', 'off');
      el.spellcheck = false;
    }
  }
  ajustaCampos(document.body);

  // ------------------------------------------------------------ 9. cor: paleta da Athena no lugar da janela de cor do Chrome
  const CORES = ['#4fd8ff', '#00b4ff', '#3b82f6', '#00e0c6', '#4fffb0', '#00ff41', '#ffffff', '#9fb6c1', '#ff3b5c', '#ff0000', '#ff5fd2', '#0090a8'];
  let paleta = null;
  function abrePaleta(inp) {
    fechaPaleta();
    paleta = document.createElement('div'); paleta.id = 'ath-paleta'; paleta.setAttribute('role', 'dialog'); paleta.setAttribute('aria-label', 'Escolher cor');
    paleta.innerHTML = '<div class="ap-grade">' + CORES.map((c) => `<button type="button" class="ap-cor" style="--c:${c}" data-c="${c}" aria-label="${c}"></button>`).join('') +
      `</div><label class="ap-hex">#<input maxlength="6" spellcheck="false" autocomplete="off" value="${(inp.value || '#4fd8ff').slice(1)}"></label>`;
    document.body.appendChild(paleta);
    const r = inp.getBoundingClientRect(), w = paleta.offsetWidth, h = paleta.offsetHeight;
    let x = Math.min(innerWidth - w - 8, Math.max(8, r.left)), y = r.bottom + 8; if (y + h > innerHeight - 8) y = Math.max(8, r.top - h - 8);
    paleta.style.left = x + 'px'; paleta.style.top = y + 'px';
    const usa = (c) => { inp.value = c; inp.dispatchEvent(new Event('input', { bubbles: true })); inp.dispatchEvent(new Event('change', { bubbles: true })); };
    paleta.querySelectorAll('.ap-cor').forEach((b) => b.onclick = () => { usa(b.dataset.c); fechaPaleta(); });
    const hx = paleta.querySelector('input');
    hx.oninput = () => { const v = hx.value.replace(/[^0-9a-f]/gi, ''); if (v.length === 6) usa('#' + v.toLowerCase()); };
    hx.onkeydown = (e) => { if (e.key === 'Enter') fechaPaleta(); };
    setTimeout(() => (paleta && paleta.querySelector('.ap-cor')) && paleta.querySelector('.ap-cor').focus(), 0);
  }
  function fechaPaleta() { if (paleta) { paleta.remove(); paleta = null; } }
  document.addEventListener('click', (e) => {
    const inp = e.target.closest && e.target.closest('input[type="color"]');
    if (inp) { e.preventDefault(); abrePaleta(inp); return; }
    if (paleta && !paleta.contains(e.target)) fechaPaleta();
  }, true);
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && paleta) { e.preventDefault(); e.stopPropagation(); fechaPaleta(); return; }
    const inp = e.target && e.target.matches && e.target.matches('input[type="color"]') ? e.target : null;
    if (inp && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); abrePaleta(inp); }
  }, true);

  // ------------------------------------------------------------ 10. tela cheia própria (a do Chrome mostra "Pressione Esc para sair")
  let cheio = null;
  const avisaTela = () => document.dispatchEvent(new Event('fullscreenchange'));
  Element.prototype.requestFullscreen = function () {
    if (cheio && cheio !== this) cheio.classList.remove('ath-tela-cheia');
    cheio = this; this.classList.add('ath-tela-cheia'); document.body.classList.add('ath-tem-tela-cheia'); avisaTela();
    return Promise.resolve();
  };
  Object.defineProperty(Document.prototype, 'fullscreenElement', { configurable: true, get() { return cheio; } });
  Document.prototype.exitFullscreen = function () {
    if (cheio) { cheio.classList.remove('ath-tela-cheia'); cheio = null; document.body.classList.remove('ath-tem-tela-cheia'); avisaTela(); }
    return Promise.resolve();
  };
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && cheio) { e.preventDefault(); document.exitFullscreen(); } }, true);

  // ------------------------------------------------------------ 11. se a tela precisar recarregar com o servidor reiniciando:
  // a página de reserva é da Athena ("Reconectando…"), nunca a página de erro do Chrome
  if ('serviceWorker' in navigator) navigator.serviceWorker.register('/sw.js', { scope: '/' }).catch(() => {});
})();
