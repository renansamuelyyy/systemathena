// Athena · Modo anônimo: liga/desliga (máscara no topo, Ctrl+Shift+X ou Configurações), acompanha o servidor,
// mostra a moldura e o selo, marca as mensagens anônimas e apaga a conversa anônima ao desligar.
// O que importa de verdade (o que vai ou não para a IA) é decidido no servidor: nucleo/anonimo.py.
const Anon = (() => {
  const $ = (id) => document.getElementById(id);
  const MASK = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M2.6 8.2c3.1-1.5 6.3-1.4 9.4.5 3.1-1.9 6.3-2 9.4-.5-.2 4.6-2 8-5.1 8-2.1 0-3-1.8-4.3-1.8s-2.2 1.8-4.3 1.8c-3.1 0-4.9-3.4-5.1-8z"/><path d="M6.6 11.2c.9-.8 2.3-.8 3.2 0M14.2 11.2c.9-.8 2.3-.8 3.2 0"/></svg>';
  const EASE = 'cubic-bezier(.16,1,.3,1)';
  const lite = () => document.body.classList.contains('lite');
  let on = false, ocupado = false, logNormal = null;

  /* ---------- chat ---------- */
  function divisoria(txt, cls) {
    const chat = $('chat'), d = document.createElement('div');
    d.className = 'anon-div ' + (cls || '');
    d.innerHTML = MASK + '<span></span>'; d.querySelector('span').textContent = txt;
    chat.appendChild(d); chat.scrollTop = chat.scrollHeight;
    d.animate([{ opacity: 0, transform: 'translate3d(0,8px,0)' }, { opacity: 1, transform: 'none' }], { duration: 420, easing: EASE });
    return d;
  }
  // ao desligar: as mensagens anônimas somem da tela (e da lista que vai para "exportar conversa")
  function apagarConversa() {
    const chat = $('chat'), els = [...chat.querySelectorAll('.msg.anon, .anon-div')];
    const fim = () => { els.forEach(e => e.remove()); divisoria('anônimo desligado · conversa apagada', 'fora'); };
    if (!els.length || lite()) { fim(); return; }
    let n = els.length;
    const um = () => { if (--n === 0) fim(); };
    els.forEach((e, i) => e.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'translate3d(0,-6px,0) scale(.97)' }],
      { duration: 300, delay: Math.min(i, 10) * 28, easing: 'cubic-bezier(.4,0,1,1)', fill: 'forwards' }).finished.then(um, um));
  }

  /* ---------- efeitos ---------- */
  function varrer() {
    if (lite()) return;
    $('anon-sweep').animate([{ transform: 'translate3d(-50vw,0,0)', opacity: 0 }, { opacity: 1, offset: .22 }, { opacity: 1, offset: .72 },
      { transform: 'translate3d(105vw,0,0)', opacity: 0 }], { duration: 950, easing: 'cubic-bezier(.45,0,.25,1)' });
  }
  function pulso() {
    const s = $('anon-btn').querySelector('svg');
    s.animate([{ transform: 'scale(1)' }, { transform: 'scale(1.35) rotate(-8deg)', offset: .35 }, { transform: 'scale(1)' }], { duration: 520, easing: 'cubic-bezier(.3,1.4,.5,1)' });
  }

  function aplicar(v, animar) {
    const mudou = v !== on;
    on = v;
    document.body.classList.toggle('anon', on);
    $('sw-anon').classList.toggle('on', on);
    const b = $('anon-btn');
    b.setAttribute('aria-pressed', on ? 'true' : 'false');
    b.title = on ? 'Modo anônimo LIGADO: clique para desligar (Ctrl+Shift+X)' : 'Modo anônimo: nada do Senhor sai daqui (Ctrl+Shift+X)';
    if (!mudou) return;
    // a conversa anônima não entra no registro da conversa normal (exportar conversa)
    if (on) { logNormal = conversationLog; conversationLog = []; } else { conversationLog = logNormal || conversationLog; logNormal = null; }
    if (animar) { pulso(); if (on) varrer(); }
  }

  /* ---------- configurações ---------- */
  function preencher(d) {
    const sel = $('anon-prov');
    sel.innerHTML = '';
    (d.opcoes || []).forEach(o => {
      const op = document.createElement('option');
      op.value = o.id; op.textContent = o.rotulo + (o.ok ? '' : ' (não configurado)');
      sel.appendChild(op);
    });
    sel.value = d.provedor;
    $('anon-ini').value = d.iniciar;
    const sub = $('anon-prov-sub'), op = (d.opcoes || []).find(o => o.id === d.provedor);
    sub.className = 'sw-sub ' + (d.pronto ? 'pronto' : 'erro');
    sub.textContent = d.pronto ? ('Pronto' + (op && op.nota ? ' · ' + op.nota : '') + '. As conversas anônimas vão só para ele.')
                               : (d.erro || 'Não configurado.');
  }
  async function pedir(corpo) {
    const r = await fetch('/api/anonimo', corpo ? { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(corpo) } : undefined);
    const d = await r.json(); preencher(d); return d;
  }

  async function alternar(forcar, motivo) {
    if (ocupado) return;
    ocupado = true;
    const quer = typeof forcar === 'boolean' ? forcar : !on;
    try {
      const d = await pedir({ on: quer });
      if (d.ativo === on) return;
      try { Voz.parar(); } catch (_) {}
      if (!d.ativo) apagarConversa();
      aplicar(d.ativo, true);
      if (d.ativo) {
        divisoria(motivo ? motivo + ' · anônimo ligado' : 'modo anônimo ligado');
        if (!d.pronto) divisoria('atenção: ' + (d.erro || 'o provedor do anônimo não está pronto'), 'aviso');
        logLine(d.pronto ? 'ok' : 'warn', 'modo anônimo ligado: sem memória, sem perfil e sem aprender' + (d.pronto ? '' : ' · o provedor escolhido não está configurado'));
      } else {
        logLine('info', 'modo anônimo desligado: a conversa anônima foi apagada');
      }
      window.dispatchEvent(new CustomEvent('athena:anon', { detail: d.ativo }));   // o seletor de modelo acompanha
    } catch (e) {
      logLine('err', 'modo anônimo: ' + e.message);
    } finally { ocupado = false; }
  }
  async function ajustar(o) {
    try {
      await pedir(o);
      logLine('info', 'modo anônimo: ' + (o.provedor ? 'cérebro → ' + $('anon-prov').selectedOptions[0].textContent : 'ao abrir → ' + $('anon-ini').selectedOptions[0].textContent.toLowerCase()));
    } catch (e) { logLine('err', 'modo anônimo: ' + e.message); }
  }
  // o servidor manda: ao abrir a página (pode ter começado ligado) e de tempos em tempos
  async function sync() {
    try {
      const d = await pedir();
      if (d.ativo !== on) {
        aplicar(d.ativo, false);
        if (d.ativo) divisoria('modo anônimo ligado');
        window.dispatchEvent(new CustomEvent('athena:anon', { detail: d.ativo }));
      }
    } catch (_) {}
  }

  document.addEventListener('keydown', (e) => {
    if (e.ctrlKey && e.shiftKey && !e.altKey && !e.metaKey && e.code === 'KeyX') { e.preventDefault(); alternar(); }
  });
  sync();
  setInterval(() => { if (!document.hidden && !ocupado) sync(); }, 20000);

  return { get on() { return on; }, alternar, ajustar, sync };
})();
