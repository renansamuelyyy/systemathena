// Athena · Athena OS: a área de trabalho igual ao desenho (só no Athena OS; a Athena do Windows não muda).
// - coluna da esquerda: cartão do clima e cartão CPU / RAM / Disco (os números vêm dos painéis de sempre);
// - centro: a pílula "PRONTA · MODO BOM" e os três botões (conversa · microfone grande · voz);
// - conversa: cartão com "Automático" no topo e "Fale com a Athena…".
(() => {
  if (document.body.dataset.sistema !== '1') return;
  const $ = (s, r = document) => r.querySelector(s);
  const txt = (id) => ((document.getElementById(id) || {}).textContent || '').trim();

  // ---------------------------------------------------------------- coluna da esquerda
  const left = $('#left');
  const cartoes = document.createElement('div'); cartoes.id = 'os-cartoes';
  cartoes.innerHTML = `
    <div class="osc osc-clima"><div class="osc-c-txt"><b id="osc-temp">—</b><span id="osc-desc">—</span></div><span class="osc-c-ic" id="osc-ic"></span></div>
    <div class="osc osc-stats">
      <div class="osc-l"><span>CPU</span><i><b id="osc-cpu-b"></b></i><em id="osc-cpu">—</em></div>
      <div class="osc-l"><span>RAM</span><i><b id="osc-ram-b"></b></i><em id="osc-ram">—</em></div>
      <div class="osc-l"><span id="osc-disco-n">Disco</span><i><b id="osc-disco-b" class="verde"></b></i><em id="osc-disco">—</em></div>
    </div>`;
  left.prepend(cartoes);
  const ICT = {
    sol: '<circle cx="12" cy="12" r="4.5"/><path d="M12 2v2.5M12 19.5V22M2 12h2.5M19.5 12H22M4.9 4.9l1.8 1.8M17.3 17.3l1.8 1.8M4.9 19.1l1.8-1.8M17.3 6.7l1.8-1.8"/>',
    nuvem: '<circle cx="9" cy="9" r="4"/><path d="M9 20h9a4 4 0 0 0 0-8 6 6 0 0 0-11 1.5A3.3 3.3 0 0 0 9 20z" fill="#04090d"/>',
    chuva: '<path d="M7 15h10a4 4 0 0 0 0-8 6 6 0 0 0-11.5 1.5A3.3 3.3 0 0 0 7 15zM9 18l-1 2.5M13 18l-1 2.5M17 18l-1 2.5"/>',
    raio: '<path d="M7 14h10a4 4 0 0 0 0-8 6 6 0 0 0-11.5 1.5A3.3 3.3 0 0 0 7 14zM12.5 15l-2 3.5h3l-2 3.5"/>',
    neblina: '<path d="M4 9h16M3 13h18M5 17h14"/>',
    lua: '<path d="M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z"/>'
  };
  function iconeClima(d) {
    d = d.toLowerCase();
    const noite = new Date().getHours() >= 18 || new Date().getHours() < 6;
    const k = /trovoad|raio|tempest/.test(d) ? 'raio' : /chuv|garoa|chuvisc/.test(d) ? 'chuva' : /nebl|névoa|nevoa|bruma/.test(d) ? 'neblina'
      : /nubl|nuvem|encobert/.test(d) ? 'nuvem' : noite ? 'lua' : 'sol';
    return `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">${ICT[k]}</svg>`;
  }
  function pinta() {
    const temp = txt('w-temp'), loc = txt('w-loc'), desc = txt('w-desc');
    $('#osc-temp').textContent = temp && temp !== '—' ? temp.replace(/\s/g, '') : '—';
    const cidade = loc && !/não configurado/i.test(loc) ? loc.split(',')[0] : '';
    $('#osc-desc').textContent = cidade ? cidade + (desc && desc !== '—' ? ' · ' + desc.toLowerCase() : '') : 'clima: defina a cidade em Ajustes';
    $('#osc-ic').innerHTML = iconeClima(desc || '');
    const pc = (s) => { const m = /([\d.,]+)\s*%/.exec(s); return m ? Math.round(parseFloat(m[1].replace(',', '.'))) : null; };
    const cpu = pc(txt('cpu-val')), ram = pc(txt('ram-val'));
    if (cpu != null) { $('#osc-cpu').textContent = cpu + '%'; $('#osc-cpu-b').style.transform = `scaleX(${cpu / 100})`; }
    if (ram != null) { $('#osc-ram').textContent = ram + '%'; $('#osc-ram-b').style.transform = `scaleX(${ram / 100})`; }
    const m = /([\d.,]+)\s*\/\s*([\d.,]+)/.exec(txt('disk-mini'));
    if (m) { const p = Math.round(parseFloat(m[1].replace(',', '.')) / parseFloat(m[2].replace(',', '.')) * 100); $('#osc-disco').textContent = p + '%'; $('#osc-disco-b').style.transform = `scaleX(${p / 100})`; }
  }
  ['w-temp', 'w-loc', 'w-desc', 'cpu-val', 'ram-val', 'disk-mini'].forEach(id => { const e = document.getElementById(id); if (e) new MutationObserver(pinta).observe(e, { childList: true, characterData: true, subtree: true }); });
  pinta();
  fetch('/api/os/estado').then(r => r.json()).then(e => { if (e.ao_vivo) $('#osc-disco-n').textContent = 'Pendrive'; }).catch(() => {});

  // ---------------------------------------------------------------- centro: pílula de estado + botões
  const pil = document.createElement('div'); pil.id = 'os-estado';
  $('#orb-status').after(pil);
  const ESTADOS = [[/ouvindo/i, 'OUVINDO'], [/pensando|buscando|lendo|preparando|processando/i, 'PENSANDO'], [/falando/i, 'FALANDO'], [/erro/i, 'ERRO']];
  function pintaEstado() {
    const st = txt('orb-status'), modo = (typeof currentMode !== 'undefined' ? currentMode : 'bom');
    const e = (ESTADOS.find(([r]) => r.test(st)) || [null, st ? st.toUpperCase() : 'PRONTA'])[1];
    pil.textContent = e + ' · MODO ' + ({ bom: 'BOM', medio: 'MÉDIO', evil: 'EVIL' }[modo] || modo.toUpperCase());
    pil.dataset.e = e.toLowerCase();
  }
  new MutationObserver(pintaEstado).observe($('#orb-status'), { childList: true, characterData: true, subtree: true });
  new MutationObserver(pintaEstado).observe(document.body, { attributes: true, attributeFilter: ['class', 'data-mode'] });
  setInterval(pintaEstado, 1500); pintaEstado();
  // botão da direita: a voz dela (ler as respostas em voz alta); falando, ele vira "parar"
  const vozB = document.createElement('button');
  vozB.className = 'dock-btn'; vozB.id = 'os-voz-btn'; vozB.type = 'button';
  vozB.innerHTML = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" width="19" height="19"><path d="M4 9h4l5-4v14l-5-4H4z"/><path class="vz-a" d="M16.5 8.5a5 5 0 0 1 0 7"/><path class="vz-b" d="M19 6a8.5 8.5 0 0 1 0 12"/><path class="vz-x" d="M17 9l5 6M22 9l-5 6"/></svg>';
  $('#dock').appendChild(vozB);
  function pintaVoz() {
    const on = typeof Voz !== 'undefined' && Voz.cfg && !!Voz.cfg.falar_respostas;
    vozB.classList.toggle('off', !on);
    vozB.title = (typeof Voz !== 'undefined' && Voz.falando) ? 'Parar de falar' : on ? 'Ela fala as respostas (clique para silenciar)' : 'Ela só escreve (clique para ela falar)';
  }
  vozB.onclick = () => {
    if (typeof Voz === 'undefined') return;
    if (Voz.falando) { Voz.parar(); return; }
    Voz.setResponder(!(Voz.cfg && Voz.cfg.falar_respostas)); setTimeout(pintaVoz, 400);
  };
  setInterval(pintaVoz, 800); pintaVoz();

  // ---------------------------------------------------------------- conversa: "Automático" no topo
  const chip = document.getElementById('model-chip'), head = document.getElementById('convo-head');
  if (chip && head) head.appendChild(chip);
  const inp = document.getElementById('input'); if (inp) inp.placeholder = 'Fale com a Athena…';
  const env = document.getElementById('send-btn');
  if (env) env.innerHTML = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" width="18" height="18"><path d="M5 12h14M13 6l6 6-6 6"/></svg>';
})();
