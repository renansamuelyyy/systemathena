// Athena · Athena System: os avisos da Athena (erros, "instalando…", "não ouvi nada"…) aparecem na tela.
// Na Athena do Windows eles vão para o painel Atividade, na coluna da esquerda; no Athena System esse painel
// não fica na tela, então eles flutuam acima do dock (ou, com apps abertos, aparecem na barra de cima).
(() => {
  if (document.body.dataset.sistema !== '1' || typeof logLine !== 'function') return;
  const caixa = document.createElement('div'); caixa.id = 'os-toasts'; caixa.setAttribute('aria-live', 'polite');
  document.body.appendChild(caixa);
  const X = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"><path d="M6 6l12 12M18 6 6 18"/></svg>';
  // o que é só "andamento" (o Senhor já vê acontecer) não vira aviso
  const RUIDO = /^\$ |^buscando |^abrindo a playlist|^lendo anexo|^GPS: calculando|^fila acabou|^🧠|^mapa: |^fluidez|^vídeo bloqueado|^versão \d+ não pode/i;
  const IMPORTA = /instalando na primeira vez|não consegui|sem internet|desligamento|reinício|reiniciando|desligando/i;
  let ultimo = '', ultimoEm = 0;
  function mostra(msg, erro) {
    const agora = Date.now();
    if (msg === ultimo && agora - ultimoEm < 4000) return;
    ultimo = msg; ultimoEm = agora;
    // com apps abertos, só a barra de cima aparece: o aviso vai para lá
    if (typeof Shell !== 'undefined' && Shell.ativo && Shell.temApps && Shell.temApps()) { Shell.mostraBolha(msg, erro); return; }
    const el = document.createElement('div'); el.className = 'ost' + (erro ? ' erro' : '');
    el.innerHTML = '<i></i><span></span><button type="button" aria-label="Fechar aviso">' + X + '</button>';
    el.querySelector('span').textContent = msg; el.title = msg;
    const tira = () => { el.classList.remove('on'); setTimeout(() => el.remove(), 320); };
    el.querySelector('button').onclick = tira;
    caixa.appendChild(el);
    while (caixa.children.length > 3) caixa.firstChild.remove();
    requestAnimationFrame(() => el.classList.add('on'));
    setTimeout(tira, erro ? 8000 : 5500);
  }
  const orig = logLine;
  logLine = function (tipo, msg) {   // eslint-disable-line no-global-assign
    orig.apply(this, arguments);
    try {
      if (!document.body.classList.contains('os-shell') || !window.__athenaBooted) return;
      const m = String(msg || '').trim(); if (!m) return;
      const erro = tipo === 'err';
      if (!(erro || (tipo === 'warn' && !RUIDO.test(m)) || IMPORTA.test(m))) return;
      const txt = m.charAt(0).toUpperCase() + m.slice(1);
      mostra(txt, erro);
      if (erro && typeof AthenaOS !== 'undefined' && AthenaOS.aviso) AthenaOS.aviso('Erro', txt, 'erro');
    } catch (_) {}
  };
})();
