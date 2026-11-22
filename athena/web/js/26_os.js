// Athena · Athena OS (fase 2): primeira vez, tela de bloqueio e painel rápido (Wi‑Fi, som, brilho, bateria).
// Só age no Athena OS (body com data-sistema="1"). Senhas (do Wi‑Fi e do sistema) vão direto para o servidor
// local: nunca para a conversa, para a IA ou para o registro de atividade.
const AthenaOS = (() => {
  if (document.body.dataset.sistema !== '1') return { ativo: false };
  const $ = (s, r = document) => r.querySelector(s);
  const h = (s) => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  async function api(url, corpo) {
    const op = corpo === undefined ? { cache: 'no-store' }
      : { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(corpo) };
    const r = await fetch(url, op);
    try { return await r.json(); } catch (_) { return { ok: false, erro: 'resposta inválida (' + r.status + ')' }; }
  }
  const IC = {
    wifi: (n) => {   // n = 0..3 barras acesas (-1 = sem rede)
      const arcos = ['M8.5 16a6 6 0 0 1 7 0', 'M5 12.5a11 11 0 0 1 14 0', 'M2 9a16 16 0 0 1 20 0'];
      let s = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round">';
      arcos.forEach((d, i) => { s += `<path d="${d}" opacity="${n > i ? 1 : .25}"/>`; });
      s += `<path d="M12 19.5h.01" stroke-width="3" opacity="${n >= 0 ? 1 : .25}"/>`;
      if (n < 0) s += '<path d="M4 4l16 16" stroke-width="2"/>';
      return s + '</svg>';
    },
    som: (v, mudo) => '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 9h4l5-4v14l-5-4H4z"/>' +
      (mudo || v === 0 ? '<path d="M17 9l5 6M22 9l-5 6"/>' : (v > 0 ? '<path d="M16.5 8.5a5 5 0 0 1 0 7"/>' : '') + (v > 50 ? '<path d="M19 6a8.5 8.5 0 0 1 0 12"/>' : '')) + '</svg>',
    bat: (p, tomada) => `<svg viewBox="0 0 26 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"><rect x="2" y="7" width="19" height="10" rx="2.5"/><path d="M23.5 10.5v3" stroke-linecap="round"/><rect x="4.2" y="9.2" width="${Math.max(1, 14.6 * p / 100).toFixed(1)}" height="5.6" rx="1" fill="currentColor" stroke="none" opacity=".9"/>${tomada ? '<path d="M12.5 8.5 9.5 12.5h3l-1 3 3-4h-3z" fill="#04121a" stroke="none"/>' : ''}</svg>`,
    sol: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/></svg>',
    cadeado: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/></svg>',
    reiniciar: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 11a8 8 0 1 0-2.3 5.7"/><path d="M20 4v7h-7"/></svg>',
    desligar: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M12 3v8"/><path d="M6.4 6.4a8 8 0 1 0 11.2 0"/></svg>',
    tor: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9"><circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="5"/><circle cx="12" cy="12" r="1.4" fill="currentColor"/></svg>',
    anon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M2.6 8.2c3.1-1.5 6.3-1.4 9.4.5 3.1-1.9 6.3-2 9.4-.5-.2 4.6-2 8-5.1 8-2.1 0-3-1.8-4.3-1.8s-2.2 1.8-4.3 1.8c-3.1 0-4.9-3.4-5.1-8z"/></svg>',
    lua: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z"/></svg>',
    ajustes: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"><path d="M4 7h10M18 7h2M4 17h4M12 17h8M14 4v6M8 14v6"/></svg>',
    seta: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14M13 6l6 6-6 6"/></svg>',
    volta: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="m15 6-6 6 6 6"/></svg>',
    nuvem: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M7 18h10a4 4 0 0 0 0-8 6 6 0 0 0-11.5 1.5A3.3 3.3 0 0 0 7 18z"/></svg>',
    play: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M7 4l13 8-13 8z"/></svg>',
    mudo: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M4 9h4l5-4v14l-5-4H4zM17 9l5 6M22 9l-5 6"/></svg>',
    mic: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3a3 3 0 0 0-3 3v6a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3zM5 11a7 7 0 0 0 14 0M12 18v3"/></svg>',
    sino: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9M10.3 21a1.9 1.9 0 0 0 3.4 0"/></svg>',
    ok: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="m5 12 5 5 9-10"/></svg>',
    tranca: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><rect x="6" y="11" width="12" height="9" rx="2"/><path d="M9 11V8a3 3 0 0 1 6 0v3"/></svg>',
    bt: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m7 7 10 10-5 4V3l5 4L7 17"/></svg>',
    btOff: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m7 7 10 10-5 4V3l5 4L7 17" opacity=".45"/><path d="M4 4l16 16"/></svg>',
    np: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9M10.3 21a1.9 1.9 0 0 0 3.4 0"/><path d="M3 3l18 18"/></svg>',
    lua2: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z"/></svg>',
    x: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M6 6l12 12M18 6 6 18"/></svg>',
    escudo: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l8 3v6c0 4.5-3.4 8.3-8 9-4.6-.7-8-4.5-8-9V6z"/><path d="m9 12 2 2 4-4"/></svg>',
    escudoX: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l8 3v6c0 4.5-3.4 8.3-8 9-4.6-.7-8-4.5-8-9V6z"/><path d="M9.5 9.5l5 5M14.5 9.5l-5 5"/></svg>',
    escudo0: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l8 3v6c0 4.5-3.4 8.3-8 9-4.6-.7-8-4.5-8-9V6z"/></svg>',
    // aparelhos Bluetooth
    fone: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M4 14v-2a8 8 0 0 1 16 0v2"/><rect x="3" y="14" width="5" height="7" rx="2"/><rect x="16" y="14" width="5" height="7" rx="2"/></svg>',
    caixa: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect x="5" y="2.5" width="14" height="19" rx="3"/><circle cx="12" cy="14.5" r="3.5"/><path d="M12 7h.01"/></svg>',
    mouse: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect x="6" y="3" width="12" height="18" rx="6"/><path d="M12 7v4"/></svg>',
    teclado: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="6" width="20" height="12" rx="2.5"/><path d="M6 10h.01M10 10h.01M14 10h.01M18 10h.01M7 14h10"/></svg>',
    controle: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M7 7h10a5 5 0 0 1 4.8 6.4l-1 3.4a2.5 2.5 0 0 1-4.3.9L14.6 16H9.4l-1.9 1.7a2.5 2.5 0 0 1-4.3-.9l-1-3.4A5 5 0 0 1 7 7z"/><path d="M8 10v3M6.5 11.5h3M15.5 11h.01M17.5 12.5h.01"/></svg>',
    celular: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect x="7" y="2.5" width="10" height="19" rx="2"/><path d="M11 18h2"/></svg>',
    computador: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4"/></svg>',
    outro: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m7 7 10 10-5 4V3l5 4L7 17"/></svg>'
  };
  IC.tela = IC.computador; IC.mesa = IC.mouse; IC.impressora = IC.computador;
  const barras = (s) => s >= 70 ? 3 : s >= 45 ? 2 : s >= 15 ? 1 : 0;
  let est = {}, pain = {};

  // ================================================================ Wi‑Fi (usado no painel e na primeira vez)
  function wifiLista(caixa, aoConectar) {
    caixa.innerHTML = '<div class="osw-lista"><div class="osw-vazio">Procurando redes…</div></div><div class="osw-msg"></div>';
    const lista = $('.osw-lista', caixa), msg = $('.osw-msg', caixa);
    const diz = (t, tipo) => { msg.textContent = t || ''; msg.dataset.tipo = tipo || ''; };
    let aberta = null;
    async function carrega(rescan) {
      const r = await api('/api/os/wifi' + (rescan ? '?rescan=1' : '')).catch(() => ({ ok: false, erro: 'sem resposta' }));
      if (!r.ok) { lista.innerHTML = `<div class="osw-vazio">${h(r.erro || 'Não consegui ver as redes.')}</div>`; return; }
      if (!r.ligado) { lista.innerHTML = '<div class="osw-vazio">O Wi‑Fi está desligado. <button type="button" class="osw-ligar">Ligar</button></div>';
        $('.osw-ligar', lista).onclick = async () => { await api('/api/os/wifi', { ligar: true }); setTimeout(() => carrega(true), 1500); }; return; }
      if (!r.redes.length) { lista.innerHTML = '<div class="osw-vazio">Nenhuma rede por perto.</div>'; return; }
      lista.innerHTML = r.redes.map((n, i) => `
        <div class="osw-rede${n.conectada ? ' on' : ''}" data-i="${i}">
          <button type="button" class="osw-linha">
            <span class="osw-sinal">${IC.wifi(barras(n.sinal))}</span>
            <span class="osw-nome">${h(n.ssid)}<small>${n.conectada ? 'conectada' : n.salva ? 'salva' : n.segura ? 'protegida' : 'aberta'}</small></span>
            ${n.segura && !n.conectada ? `<span class="osw-tr">${IC.tranca}</span>` : ''}${n.conectada ? `<span class="osw-ok">${IC.ok}</span>` : ''}
          </button>
          <form class="osw-senha" autocomplete="off"><input type="text" data-senha="1" autocomplete="off" autocapitalize="off" spellcheck="false" placeholder="Senha de &quot;${h(n.ssid)}&quot;" aria-label="Senha do Wi‑Fi"><button type="submit">Conectar</button></form>
        </div>`).join('');
      lista.querySelectorAll('.osw-rede').forEach(el => {
        const n = r.redes[+el.dataset.i];
        $('.osw-linha', el).onclick = () => {
          if (n.conectada) return;
          if (n.segura && !n.salva) {
            if (aberta && aberta !== el) aberta.classList.remove('abre');
            el.classList.toggle('abre'); aberta = el;
            if (el.classList.contains('abre')) setTimeout(() => $('input', el).focus(), 60);
          } else conecta(n.ssid, '', el);
        };
        $('form', el).onsubmit = (e) => { e.preventDefault(); const i = $('input', el); conecta(n.ssid, i.value, el); };
      });
    }
    async function conecta(ssid, senha, el) {
      diz('Conectando em "' + ssid + '"…'); el.classList.add('carrega');
      const r = await api('/api/os/wifi', { ssid, senha }).catch(() => ({ ok: false, erro: 'sem resposta' }));
      el.classList.remove('carrega');
      const inp = $('input', el); if (inp) inp.value = '';
      if (r.ok) { diz('Conectada em "' + ssid + '".', 'ok'); aviso('Conectada', 'Wi‑Fi "' + ssid + '".', 'ok'); antes = null; await carrega(false); atualizaPainel(); aoConectar && aoConectar(ssid); }
      else { diz(r.erro === 'senha errada' ? 'Senha errada. Tente de novo.' : (r.erro || 'Não consegui conectar.'), 'erro');
        if (r.pede_senha) { el.classList.add('abre'); setTimeout(() => inp && inp.focus(), 60); } }
    }
    carrega(false);
    return { recarregar: () => carrega(true) };
  }

  // ================================================================ painel rápido
  const pilula = document.createElement('button');
  pilula.type = 'button'; pilula.id = 'os-pilula'; pilula.title = 'Painel rápido: Wi‑Fi, som, brilho e bateria';
  const dir = $('#topbar .right'); if (dir) dir.prepend(pilula);
  const painel = document.createElement('div');
  painel.id = 'os-painel'; painel.setAttribute('role', 'dialog'); painel.setAttribute('aria-label', 'Painel rápido');
  document.body.appendChild(painel);

  function pintaPilula() {
    const w = pain.wifi, b = pain.bateria, v = pain.vpn;
    const vIc = !v || v.estado === 'desligada' ? '' : `<span class="osp-ic osp-vpn ${v.estado}" title="${v.estado === 'protegido' ? 'VPN: protegido' + (v.pais ? ' · ' + h(v.pais) : '') : v.estado === 'liberado' ? 'VPN liberada para o login do Wi‑Fi' : 'VPN conectando: a internet fica bloqueada até ela conectar'}">${v.estado === 'protegido' ? IC.escudo : v.estado === 'liberado' ? IC.escudo0 : IC.escudoX}</span>`;
    pilula.innerHTML = vIc + `<span class="osp-ic">${IC.wifi(w ? (w.cabo ? 3 : barras(w.sinal)) : -1)}</span>` +
      (pain.volume != null ? `<span class="osp-ic">${IC.som(pain.volume, pain.mudo)}</span>` : '') +
      (b ? `<span class="osp-ic osp-bat${b.pct <= 15 && !b.tomada ? ' baixa' : ''}">${IC.bat(b.pct, b.tomada)}</span><b>${b.pct}%</b>` : '');
  }
  let btEst = null, notis = null;
  async function atualizaPainel() {
    if (est.bloqueado) return;
    const r = await api('/api/os/painel').catch(() => null);
    if (!r || r.ok === false) return;
    pain = r; pintaPilula(); vigia();
    if (painel.classList.contains('on') && !painel.classList.contains('vw')) pintaBlocos();
  }
  async function extrasPainel() {   // Bluetooth e notificações: só quando o painel abre (o bluetoothctl leva um instante)
    const [b, n] = await Promise.all([api('/api/os/bluetooth').catch(() => null), api('/api/os/notificacoes').catch(() => null)]);
    if (b && b.ok) btEst = b;
    if (n && n.ok) notis = n;
    if (painel.classList.contains('on') && !painel.classList.contains('vw')) pintaBlocos();
  }
  // avisos do sistema: ficam guardados neste PC (últimos 12)
  let avisos = [];
  try { avisos = JSON.parse(localStorage.getItem('athena-os-avisos') || '[]'); } catch (_) {}
  function aviso(titulo, texto, tipo) {
    avisos.unshift({ titulo, texto, tipo: tipo || 'info', t: Date.now(), hora: new Date().toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' }) });
    avisos = avisos.slice(0, 12);
    try { localStorage.setItem('athena-os-avisos', JSON.stringify(avisos)); } catch (_) {}
    pilula.classList.toggle('novo', true);
    if (painel.classList.contains('on') && !painel.classList.contains('vw')) pintaBlocos();
  }
  let antes = null;
  function vigia() {   // muda algo importante → vira aviso
    const w = pain.wifi, b = pain.bateria;
    if (antes) {
      if (antes.wifi && !w) aviso('Sem internet', 'A conexão com "' + antes.wifi + '" caiu.', 'erro');
      if (!antes.wifi && w) aviso('Conectada', w.cabo ? 'Internet pelo cabo.' : 'Wi‑Fi "' + w.ssid + '".', 'ok');
      if (b && antes.bat != null && !b.tomada && antes.bat > 15 && b.pct <= 15) aviso('Bateria baixa', b.pct + '%: ligue o carregador.', 'erro');
      if (b && antes.tomada === false && b.tomada) aviso('Carregando', 'Bateria em ' + b.pct + '%.', 'ok');
      const v = pain.vpn && pain.vpn.estado;
      if (antes.vpn === 'protegido' && v === 'conectando') aviso('VPN fora do ar', 'A internet ficou bloqueada até ela voltar: nada sai pelo IP de casa.', 'erro');
      if (antes.vpn === 'conectando' && v === 'protegido') aviso('VPN conectada', 'Protegido' + (pain.vpn.pais ? ' · saindo pela ' + pain.vpn.pais : '') + '.', 'ok');
    }
    antes = { wifi: w ? w.ssid : null, bat: b ? b.pct : null, tomada: b ? b.tomada : null, vpn: pain.vpn ? pain.vpn.estado : null };
  }
  const ligado = (id) => { const b = document.getElementById(id); return !!b && b.getAttribute('aria-pressed') === 'true'; };
  function pintaBlocos() {
    const w = pain.wifi, b = pain.bateria;
    const quieta = typeof Tagarela !== 'undefined' && Tagarela.cfg && Tagarela.cfg.nivel === 'quieta';
    const falaResp = typeof Voz !== 'undefined' && Voz.cfg && !!Voz.cfg.falar_respostas;
    const bt = btEst, btCon = bt && bt.aparelhos ? bt.aparelhos.filter(x => x.conectado) : [];
    const btSub = !bt ? '…' : !bt.tem ? 'sem Bluetooth' : !bt.ligado ? 'desligado' : btCon.length ? (btCon.length > 1 ? btCon.length + ' conectados' : btCon[0].nome) : 'ligado';
    const np = notis && notis.pausado;
    const blocos = [   // os 6 do desenho + Bluetooth e Não perturbe
      { k: 'wifi', nome: 'Wi‑Fi', sub: w ? w.ssid : 'desconectado', ic: IC.wifi(w ? (w.cabo ? 3 : barras(w.sinal)) : -1), on: !!w },
      { k: 'bt', nome: 'Bluetooth', sub: btSub, ic: bt && bt.tem && bt.ligado ? IC.bt : IC.btOff, on: !!(bt && bt.tem && bt.ligado) },
      { k: 'quieta', nome: 'Athena quieta', sub: 'só fala se chamar', ic: IC.mudo, on: quieta },
      { k: 'vozresp', nome: 'Voz da Athena', sub: 'lê as respostas', ic: IC.mic, on: falaResp },
      { k: 'tor', nome: 'Modo Tor', sub: ligado('tor-btn') ? 'ligado' : 'desligado', ic: IC.tor, on: ligado('tor-btn'), tor: true },
      { k: 'anon', nome: 'Anônimo', sub: ligado('anon-btn') ? 'ligado' : 'desligado', ic: IC.anon, on: ligado('anon-btn') },
      { k: 'np', nome: 'Não perturbe', sub: np ? 'apps em silêncio' : 'avisos dos apps', ic: np ? IC.np : IC.sino, on: !!np },
      (() => {
        const v = pain.vpn;
        const sub = !v ? 'configurar' : v.estado === 'protegido' ? 'protegido' + (v.pais ? ' · ' + v.pais : '') : v.estado === 'liberado' ? 'login do Wi‑Fi · ' + Math.ceil((v.liberado_s || 0) / 60) + ' min'
          : v.estado === 'conectando' ? 'conectando · nada vaza' : 'desligada';
        return { k: 'vpn', nome: 'VPN', sub, ic: v && v.estado === 'protegido' ? IC.escudo : v && v.estado === 'conectando' ? IC.escudoX : IC.escudo0, on: !!(v && v.estado === 'protegido'), alerta: !!(v && v.estado === 'conectando') };
      })()
    ];
    const batTxt = b ? (b.tomada ? `${b.pct}% · na tomada` : `${b.pct}%` + (b.resta_min ? ` · ${Math.floor(b.resta_min / 60)} h ${b.resta_min % 60} min restantes` : '')) : '';
    // avisos do sistema + notificações dos apps (Discord, Firefox…), os mais novos primeiro
    const daApp = ((notis && notis.lista) || []).map(n => ({ titulo: n.titulo || n.app, texto: n.texto, tipo: n.urgencia === 'alta' ? 'erro' : 'app', app: n.app, t: n.t * 1000,
      hora: new Date(n.t * 1000).toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' }) }));
    const todos = avisos.map(a => ({ ...a, t: a.t || 0 })).concat(daApp).sort((x, y) => y.t - x.t);
    const sliders = [
      pain.volume != null ? `<div class="osp-sl"><button type="button" class="osp-mudo" title="${pain.mudo ? 'Ligar o som' : 'Mudo'}" aria-label="Mudo">${IC.som(pain.volume, pain.mudo)}</button><input type="range" min="0" max="100" value="${pain.volume}" aria-label="Volume" data-k="volume"><span>${pain.mudo ? 'mudo' : pain.volume}</span></div>` : '',
      pain.brilho != null ? `<div class="osp-sl"><span class="osp-sic">${IC.sol}</span><input type="range" min="5" max="100" value="${pain.brilho}" aria-label="Brilho" data-k="brilho"><span>${pain.brilho}</span></div>` : ''
    ].join('');
    painel.innerHTML = `
      <div class="osp-blocos">${blocos.map(x => `<button type="button" class="osp-b${x.on ? ' on' : ''}${x.tor ? ' tor' : ''}${x.info ? ' info' : ''}${x.alerta ? ' alerta' : ''}" data-k="${x.k}"><span class="osp-bic">${x.ic}</span><span class="osp-bt"><b>${x.nome}</b><small>${h(x.sub)}</small></span></button>`).join('')}</div>
      ${sliders || batTxt ? `<div class="osp-sls">${sliders}${batTxt ? `<div class="osp-batl${b.pct <= 15 && !b.tomada ? ' baixa' : ''}"><span class="osp-sic">${IC.bat(b.pct, b.tomada)}</span><span>Bateria</span><b>${h(batTxt)}</b></div>` : ''}</div>` : ''}
      <div class="osp-avisos"><div class="osp-at"><span>AVISOS${np ? ' · NÃO PERTURBE' : ''}</span>${todos.length ? '<button type="button" class="osp-limpa">Limpar</button>' : ''}</div>
        <div class="osp-avl">${todos.length ? todos.slice(0, 6).map(a => `<div class="osp-av ${a.tipo}"><i></i><span><b>${h(a.titulo)}</b>${a.texto ? `<small>${h(a.texto)}</small>` : ''}</span><em>${a.app ? `<u>${h(a.app)}</u>` : ''}${h(a.hora)}</em></div>`).join('') : '<div class="osp-av vazio">Nenhum aviso.</div>'}</div>
      </div>
      <div class="osp-energia">
        <button type="button" data-k="bloquear" title="Bloquear (Win+L)">${IC.cadeado}<span>Bloquear</span></button>
        <button type="button" data-k="suspender" title="Suspender: o PC dorme e acorda onde parou">${IC.lua2}<span>Suspender</span></button>
        <button type="button" data-k="reiniciar">${IC.reiniciar}<span>Reiniciar</span></button>
        <button type="button" data-k="desligar" class="perigo">${IC.desligar}<span>Desligar</span></button>
      </div>`;
    painel.querySelectorAll('[data-k]').forEach(el => { if (el.tagName === 'BUTTON') el.onclick = () => acao(el.dataset.k); });
    painel.querySelectorAll('input[type=range]').forEach(inp => {
      let t = 0;
      inp.oninput = () => {
        inp.nextElementSibling.textContent = inp.value; inp.style.setProperty('--p', ((inp.value - inp.min) / (inp.max - inp.min) * 100) + '%');
        clearTimeout(t); t = setTimeout(() => api(inp.dataset.k === 'volume' ? '/api/os/som' : '/api/os/brilho', { [inp.dataset.k]: +inp.value, ...(inp.dataset.k === 'volume' ? { mudo: false } : {}) })
          .then(r => { if (r && r.ok) { Object.assign(pain, r); pintaPilula(); } }), 70);
      };
      inp.style.setProperty('--p', ((inp.value - inp.min) / (inp.max - inp.min) * 100) + '%');
    });
    const lp = $('.osp-limpa', painel);
    if (lp) lp.onclick = async () => { avisos = []; try { localStorage.removeItem('athena-os-avisos'); } catch (_) {} await api('/api/os/notificacoes', { acao: 'limpar' }).catch(() => {}); if (notis) notis.lista = []; pintaBlocos(); };
    const m = $('.osp-mudo', painel);
    if (m) m.onclick = async () => { const r = await api('/api/os/som', { mudo: !pain.mudo }); if (r.ok) { Object.assign(pain, r); pintaPilula(); pintaBlocos(); } };
  }
  function vistaWifi() {
    painel.classList.add('vw');
    painel.innerHTML = `<div class="osp-topo"><button type="button" class="osp-volta" aria-label="Voltar">${IC.volta}</button><b>Wi‑Fi</b><button type="button" class="osp-atual">Atualizar</button></div><div class="osp-wifi"></div>
      <div class="osp-dica">Sem a sua rede? <b>Ctrl+Alt+W</b> abre o Wi‑Fi completo (rede escondida, cabo).</div>`;
    const w = wifiLista($('.osp-wifi', painel));
    $('.osp-volta', painel).onclick = () => { painel.classList.remove('vw'); pintaBlocos(); };
    $('.osp-atual', painel).onclick = () => w.recarregar();
  }
  // ================================================================ Bluetooth (painel e Configurações usam a mesma lista)
  const NOME_TIPO = { fone: 'fone', caixa: 'caixa de som', mouse: 'mouse', teclado: 'teclado', controle: 'controle', celular: 'celular', computador: 'computador', tela: 'tela', outro: 'aparelho' };
  function btLista(caixa, aoMudar) {
    caixa.classList.add('obt');
    caixa.innerHTML = '<div class="obt-topo"><span class="obt-est"></span><button type="button" class="obt-tog" role="switch" aria-label="Ligar o Bluetooth"><i></i></button></div><div class="obt-par" hidden></div><div class="obt-corpo"><div class="osw-vazio">Olhando o Bluetooth…</div></div>';
    const corpo = $('.obt-corpo', caixa), par = $('.obt-par', caixa), tog = $('.obt-tog', caixa), estTx = $('.obt-est', caixa);
    let d = null, vivo = true, timer = 0, armado = '', ocupado = '';
    const msg = (t, tipo) => { par.hidden = !t; par.dataset.tipo = tipo || ''; par.innerHTML = t || ''; };
    function linha(a) {
      const sub = a.conectado ? 'conectado' + (a.bateria != null ? ` · bateria ${a.bateria}%` : '') : a.pareado ? 'pareado · ' + NOME_TIPO[a.tipo] : NOME_TIPO[a.tipo] + ' · toque para parear';
      const bts = a.pareado
        ? `<button type="button" class="obt-bt${a.conectado ? '' : ' prim'}" data-a="${a.conectado ? 'desconectar' : 'conectar'}">${a.conectado ? 'Desconectar' : 'Conectar'}</button><button type="button" class="obt-x${armado === a.mac ? ' arm' : ''}" data-a="esquecer" title="${armado === a.mac ? 'Clique de novo para esquecer' : 'Esquecer este aparelho'}" aria-label="Esquecer">${armado === a.mac ? 'Esquecer?' : IC.x}</button>`
        : `<button type="button" class="obt-bt prim" data-a="parear">Parear</button>`;
      return `<div class="obt-ap${a.conectado ? ' on' : ''}${ocupado === a.mac ? ' carrega' : ''}" data-mac="${h(a.mac)}"><span class="obt-ic">${IC[a.tipo] || IC.outro}</span>
        <span class="osw-nome">${h(a.nome)}<small>${h(sub)}</small></span>${bts}</div>`;
    }
    function pinta() {
      if (!d) return;
      tog.hidden = !d.tem; tog.classList.toggle('on', !!d.ligado); tog.setAttribute('aria-checked', d.ligado ? 'true' : 'false');
      if (!d.tem) { estTx.textContent = ''; corpo.innerHTML = '<div class="osw-vazio">Este PC não tem Bluetooth (ou ele está desligado na BIOS).</div>'; return; }
      estTx.textContent = d.ligado ? (d.procurando ? 'procurando aparelhos…' : 'ligado') : 'desligado';
      if (!d.ligado) { corpo.innerHTML = '<div class="osw-vazio">O Bluetooth está desligado. <button type="button" class="obt-liga">Ligar</button></div>'; $('.obt-liga', corpo).onclick = () => liga(true); return; }
      const meus = d.aparelhos.filter(a => a.pareado), perto = d.aparelhos.filter(a => !a.pareado);
      corpo.innerHTML = `<div class="obt-sec"><span>MEUS APARELHOS</span></div>${meus.length ? meus.map(linha).join('') : '<div class="obt-nada">Nenhum ainda: coloque o aparelho no modo de parear e clique em Procurar.</div>'}
        <div class="obt-sec"><span>POR PERTO</span><button type="button" class="obt-procura${d.procurando ? ' on' : ''}"${d.procurando ? ' disabled' : ''}>${d.procurando ? '<i></i>Procurando' : 'Procurar'}</button></div>
        ${perto.length ? perto.map(linha).join('') : `<div class="obt-nada">${d.procurando ? 'Procurando… deixe o aparelho perto e no modo de parear.' : 'Clique em Procurar para ver os aparelhos por perto.'}</div>`}`;
      $('.obt-procura', corpo).onclick = procura;
      corpo.querySelectorAll('.obt-ap').forEach(el => el.querySelectorAll('button[data-a]').forEach(b => b.onclick = (e) => { e.stopPropagation(); faz(b.dataset.a, el.dataset.mac); }));
      // fase do pareamento
      const p = d.par || {};
      const nomeP = (d.aparelhos.find(a => a.mac === p.mac) || {}).nome || 'o aparelho';
      if (p.fase === 'pareando') msg(`<i class="obt-gira"></i>Pareando com <b>${h(nomeP)}</b>…`);
      else if (p.fase === 'codigo') msg(`Digite <b class="obt-cod">${h(p.codigo)}</b> em <b>${h(nomeP)}</b> e aperte <b>Enter</b> nele.`, 'cod');
      else if (p.fase === 'confirma') msg(`Confira se o código <b class="obt-cod">${h(p.codigo)}</b> aparece em <b>${h(nomeP)}</b>.`, 'cod');
      else if (p.fase === 'conectando') msg(`<i class="obt-gira"></i>Conectando <b>${h(nomeP)}</b>…`);
      else if (p.fase === 'ok' && Date.now() / 1000 - p.t < 30) msg(`<b>${h(nomeP)}</b> pareado e conectado.`, 'ok');
      else if (p.fase === 'pareado' && Date.now() / 1000 - p.t < 30) msg(`<b>${h(nomeP)}</b> pareado. Ligue o aparelho e clique em Conectar.`, 'ok');
      else if (p.fase === 'erro' && Date.now() / 1000 - p.t < 30) msg(`Não pareou com <b>${h(nomeP)}</b>: ${h(p.erro || 'tente de novo')}.`, 'erro');
      else if (!ocupado) msg('');
    }
    async function carrega() {
      clearTimeout(timer);
      if (!vivo || !caixa.isConnected) { vivo = false; return; }
      const r = await api('/api/os/bluetooth').catch(() => null);
      if (r && r.ok) { const antes = JSON.stringify(d); d = r; btEst = r; if (JSON.stringify(d) !== antes) pinta(); }
      const ativo = d && (d.procurando || ['pareando', 'codigo', 'confirma', 'conectando'].includes((d.par || {}).fase));
      timer = setTimeout(carrega, ativo ? 1200 : 4000);
    }
    async function liga(on) { tog.disabled = true; const r = await api('/api/os/bluetooth', { acao: 'ligar', on }); tog.disabled = false; if (!r.ok) msg(h(r.erro || 'não deu'), 'erro'); else { await carrega(); if (on) procura(); } aoMudar && aoMudar(); }
    async function procura() { const r = await api('/api/os/bluetooth', { acao: 'procurar' }); if (!r.ok) msg(h(r.erro), 'erro'); setTimeout(carrega, 300); }
    async function faz(a, mac) {
      if (a === 'esquecer' && armado !== mac) { armado = mac; pinta(); setTimeout(() => { if (armado === mac) { armado = ''; pinta(); } }, 3500); return; }
      armado = ''; if (a !== 'parear') { ocupado = mac; pinta(); }
      const nome = (d.aparelhos.find(x => x.mac === mac) || {}).nome || 'aparelho';
      if (a === 'conectar') msg(`<i class="obt-gira"></i>Conectando <b>${h(nome)}</b>…`);
      const r = await api('/api/os/bluetooth', { acao: a, mac }).catch(() => ({ ok: false, erro: 'sem resposta' }));
      ocupado = '';
      if (!r.ok) msg(h(r.erro || 'não deu certo'), 'erro');
      else if (a === 'conectar') { msg(`<b>${h(nome)}</b> conectado.`, 'ok'); aviso('Bluetooth', nome + ' conectado.', 'ok'); }
      else if (a !== 'parear') msg('');
      await carrega(); aoMudar && aoMudar();
    }
    tog.onclick = () => liga(!(d && d.ligado));
    carrega();
    return { recarregar: carrega, procurar: procura, parar: () => { vivo = false; clearTimeout(timer); } };
  }
  let btVista = null;
  function vistaBluetooth() {
    painel.classList.add('vw');
    painel.innerHTML = `<div class="osp-topo"><button type="button" class="osp-volta" aria-label="Voltar">${IC.volta}</button><b>Bluetooth</b></div><div class="osp-bt-caixa"></div>
      <div class="osp-dica">Fone, caixa de som, mouse, teclado e controle. O som vai sozinho para o fone quando ele conecta.</div>`;
    btVista && btVista.parar();
    btVista = btLista($('.osp-bt-caixa', painel));
    $('.osp-volta', painel).onclick = () => { btVista && btVista.parar(); painel.classList.remove('vw'); pintaBlocos(); };
  }
  // suspender: a tela de bloqueio entra antes (se há senha) e o PC dorme
  async function suspender() {
    if (est.senha) travar();
    const r = await api('/api/os/energia', { acao: 'suspender' }).catch(() => ({ ok: false, erro: 'sem resposta' }));
    if (!r.ok) aviso('Suspender', r.erro || 'o sistema não deixou', 'erro');
  }
  function acao(k) {
    if (k === 'wifi') return vistaWifi();
    if (k === 'bt') return vistaBluetooth();
    if (k === 'vpn') { fecha(); return typeof Cfg !== 'undefined' && Cfg.abrir && Cfg.abrir('vpn'); }
    if (k === 'np') {
      const on = !(notis && notis.pausado);
      api('/api/os/notificacoes', { acao: 'nao_perturbe', on }).then(r => { if (r && r.ok) { notis = notis || { lista: [] }; notis.pausado = on; pintaBlocos(); } else if (r && r.erro) aviso('Não perturbe', r.erro, 'erro'); });
      return;
    }
    if (k === 'suspender') { fecha(); return suspender(); }
    if (k === 'tor') { typeof Tor !== 'undefined' && Tor.alternar(); return setTimeout(pintaBlocos, 400); }
    if (k === 'anon') { typeof Anon !== 'undefined' && Anon.alternar(); return setTimeout(pintaBlocos, 400); }
    if (k === 'descanso') { fecha(); return typeof enterSaver === 'function' && setTimeout(enterSaver, 250); }
    if (k === 'quieta') {
      const agora = Tagarela.cfg && Tagarela.cfg.nivel;
      let volta = 'atenta'; try { volta = localStorage.getItem('athena-os-nivel') || 'atenta'; } catch (_) {}
      if (agora !== 'quieta') { try { localStorage.setItem('athena-os-nivel', agora || 'atenta'); } catch (_) {} }
      fetch('/api/tagarela', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ nivel: agora === 'quieta' ? volta : 'quieta' }) })
        .then(() => Tagarela.carregar && Tagarela.carregar()).then(() => setTimeout(pintaBlocos, 200));
      return;
    }
    if (k === 'vozresp') { Voz.setResponder(!(Voz.cfg && Voz.cfg.falar_respostas)); return setTimeout(pintaBlocos, 500); }
    if (k === 'bat') return;
    if (k === 'ajustes') { fecha(); return typeof toggleSettings === 'function' && toggleSettings(); }
    if (k === 'bloquear') { fecha(); return est.senha ? travar() : senhaJanela(); }
    if (k === 'reiniciar' || k === 'desligar') { fecha(); return Sistema.energia({ acao: k }); }
  }
  function abre(vista) {
    window.dispatchEvent(new CustomEvent('athena:os-overlay', { detail: true })); pilula.classList.remove('novo'); painel.classList.remove('vw');
    if (vista === 'bluetooth') vistaBluetooth(); else pintaBlocos();
    painel.classList.add('on'); pilula.classList.add('on'); atualizaPainel(); extrasPainel();
  }
  function fecha() { if (!painel.classList.contains('on')) return; btVista && btVista.parar(); painel.classList.remove('on'); pilula.classList.remove('on'); window.dispatchEvent(new CustomEvent('athena:os-overlay', { detail: false })); }
  pilula.onclick = (e) => { e.stopPropagation(); painel.classList.contains('on') ? fecha() : abre(); };
  document.addEventListener('pointerdown', (e) => { if (painel.classList.contains('on') && !painel.contains(e.target) && e.target !== pilula && !pilula.contains(e.target)) fecha(); }, true);
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && painel.classList.contains('on')) { fecha(); e.stopPropagation(); } }, true);

  // ================================================================ esfera de pontinhos (bloqueio e primeira vez)
  function esfera(cv, n, raio) {
    const dpr = Math.min(2, window.devicePixelRatio || 1), S = raio * 2 + 20;
    cv.width = S * dpr; cv.height = S * dpr; cv.style.width = S + 'px'; cv.style.height = S + 'px';
    const c = cv.getContext('2d'); c.scale(dpr, dpr);
    const cor = getComputedStyle(document.body).getPropertyValue('--accent').trim() || '#4fd8ff';
    const g = Math.PI * (3 - Math.sqrt(5)), tl = 0.42, ct = Math.cos(tl), st = Math.sin(tl);
    for (let i = 0; i < n; i++) {
      const y = 1 - (i / (n - 1)) * 2, r = Math.sqrt(1 - y * y), th = g * i;
      const x = Math.cos(th) * r, z = Math.sin(th) * r, y2 = y * ct - z * st, z2 = y * st + z * ct, k = (z2 + 1) / 2;
      c.globalAlpha = 0.18 + k * 0.82; c.fillStyle = cor;
      c.beginPath(); c.arc(S / 2 + x * raio, S / 2 + y2 * raio, 0.7 + k * 1.3, 0, 7); c.fill();
    }
  }

  // ================================================================ tela de bloqueio
  const bloq = document.createElement('div');
  bloq.id = 'os-bloq'; bloq.setAttribute('role', 'dialog'); bloq.setAttribute('aria-label', 'Tela de bloqueio');
  bloq.innerHTML = `
    <div class="osb-topo"><div class="osb-hora">--:--</div><div class="osb-data">—</div><div class="osb-info"></div></div>
    <div class="osb-esfera"><canvas></canvas></div>
    <form class="osb-form" autocomplete="off">
      <div class="osb-ola">Bem-vindo de volta, <b>Senhor</b>.</div>
      <button type="button" class="osb-usar">${IC.cadeado}<span>Usar senha</span></button>
      <div class="osb-campo">${IC.cadeado}<input type="text" data-senha="1" autocomplete="off" autocapitalize="off" spellcheck="false" placeholder="Senha" aria-label="Senha do Athena System"><button type="submit" aria-label="Entrar">${IC.seta}</button></div>
      <div class="osb-msg" aria-live="polite"></div>
    </form>`;
  document.body.appendChild(bloq);
  let relogioBloq = 0, conversaAntes = false, travarAoSair = false;
  function pintaBloqRelogio() {
    const d = new Date();
    $('.osb-hora', bloq).textContent = d.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
    $('.osb-data', bloq).textContent = d.toLocaleDateString('pt-BR', { weekday: 'long', day: 'numeric', month: 'long' });
  }
  async function infoBloq() {
    const partes = [];
    const clima = (($('#weather-pill') || {}).textContent || '').trim();
    if (clima && clima !== '—') partes.push(`<span>${IC.nuvem}${h(clima)}</span>`);
    try {
      const t = await (await fetch('/api/tasks', { cache: 'no-store' })).json();
      const n = Array.isArray(t) ? t.filter(x => !x.done).length : 0;
      if (n) partes.push(`<span>${n} ${n === 1 ? 'tarefa para hoje' : 'tarefas para hoje'}</span>`);
    } catch (_) {}
    const b = pain.bateria;
    if (b) partes.push(`<span>bateria ${b.pct}%${b.tomada ? ' · na tomada' : ''}</span>`);
    $('.osb-info', bloq).innerHTML = partes.join('<i>·</i>');
  }
  function campoSenha(on) {
    bloq.classList.toggle('campo', on);
    if (on) setTimeout(() => $('input', bloq).focus(), 60);
  }
  function mostraBloq() {
    if (typeof Conversa !== 'undefined' && Conversa.ligado) { conversaAntes = true; Conversa.desligar(); }
    try { typeof Voz !== 'undefined' && Voz.parar && Voz.parar(); } catch (_) {}
    fecha();
    infoBloq(); campoSenha(false);
    pintaBloqRelogio(); clearInterval(relogioBloq); relogioBloq = setInterval(pintaBloqRelogio, 5000);
    if (!bloq.dataset.esfera) { esfera($('canvas', bloq), 360, 95); bloq.dataset.esfera = '1'; }
    document.body.classList.add('os-travado');
    bloq.classList.add('on');
  }
  $('.osb-usar', bloq).onclick = () => campoSenha(true);
  async function travar() {
    const r = await api('/api/os/bloquear', {});
    if (r.ok) { est.bloqueado = true; mostraBloq(); }
  }
  $('form', bloq).onsubmit = async (e) => {
    e.preventDefault();
    const inp = $('input', bloq), msg = $('.osb-msg', bloq);
    if (!inp.value) return;
    const r = await api('/api/os/destravar', { senha: inp.value }).catch(() => ({ ok: false, erro: 'sem resposta' }));
    inp.value = '';
    if (r.ok) {
      est.bloqueado = false; msg.textContent = '';
      bloq.classList.remove('on'); document.body.classList.remove('os-travado'); clearInterval(relogioBloq);
      if (conversaAntes && typeof Conversa !== 'undefined') { conversaAntes = false; Conversa.ligar(); }
      atualizaPainel();
      return;
    }
    msg.textContent = r.espera ? `Muitas tentativas. Espere ${r.espera} s.` : 'Senha errada.';
    const f = $('.osb-campo', bloq); f.classList.remove('treme'); void f.offsetWidth; f.classList.add('treme');
    inp.focus();
  };
  // travado: nenhuma tecla chega na Athena por trás (só o campo de senha)
  ['keydown', 'keyup', 'keypress'].forEach(t => window.addEventListener(t, (e) => {
    if (!est.bloqueado || !bloq.classList.contains('on')) return;
    const inp = $('input', bloq);
    if (e.target !== inp) {
      e.stopPropagation();
      if (t === 'keydown' && (e.key.length === 1 || e.key === 'Enter')) { if (!bloq.classList.contains('campo')) { campoSenha(true); e.preventDefault(); } else inp.focus(); }
      else e.preventDefault();
    }
    else if (t === 'keydown') e.stopPropagation();
  }, true));
  // atalhos: Super+L ou Ctrl+Alt+L bloqueia
  window.addEventListener('keydown', (e) => {
    if (est.bloqueado || est.primeira_vez) return;
    if ((e.key === 'l' || e.key === 'L') && (e.metaKey || (e.ctrlKey && e.altKey))) { e.preventDefault(); est.senha ? travar() : senhaJanela(); }
  }, true);
  // descanso de tela: ao entrar, já trava (se o Senhor pediu); ao sair, aparece a senha
  if (typeof enterSaver === 'function' && typeof exitSaver === 'function') {
    const entra = enterSaver, sai = exitSaver;
    enterSaver = function () {   // eslint-disable-line no-global-assign
      const estava = typeof saverOn !== 'undefined' && saverOn;
      entra.apply(this, arguments);
      if (!estava && est.senha && est.bloquear_descanso && !est.primeira_vez && !est.bloqueado) {
        travarAoSair = true; api('/api/os/bloquear', {}).then(r => { if (r.ok) est.bloqueado = true; });
      }
    };
    exitSaver = function () {    // eslint-disable-line no-global-assign
      const antes = typeof saverOn !== 'undefined' && saverOn;
      sai.apply(this, arguments);
      const depois = typeof saverOn !== 'undefined' && saverOn;
      if (antes && !depois && travarAoSair) { travarAoSair = false; mostraBloq(); }
    };
  }

  // ================================================================ criar / trocar a senha (janela pequena)
  function senhaJanela() {
    const j = document.createElement('div');
    j.className = 'os-janela';
    j.innerHTML = `<form class="osj-caixa" autocomplete="off">
      <b>${est.senha ? 'Trocar a senha' : 'Criar uma senha'}</b>
      <small>Ela aparece na tela de bloqueio. Fica só neste PC.</small>
      ${est.senha ? '<input type="text" data-senha="1" autocomplete="off" autocapitalize="off" spellcheck="false" name="atual" placeholder="Senha atual">' : ''}
      <input type="text" data-senha="1" autocomplete="off" autocapitalize="off" spellcheck="false" name="nova" placeholder="Senha nova (4 ou mais)">
      <input type="text" data-senha="1" autocomplete="off" autocapitalize="off" spellcheck="false" name="conf" placeholder="Repita a senha">
      <div class="osj-msg"></div>
      <div class="osj-bts">${est.senha ? '<button type="button" class="osj-tira">Tirar a senha</button>' : ''}<span></span><button type="button" class="osj-cancela">Cancelar</button><button type="submit" class="prim">Salvar</button></div>
    </form>`;
    document.body.appendChild(j);
    requestAnimationFrame(() => j.classList.add('on'));
    const f = $('form', j), msg = $('.osj-msg', j);
    const some = () => { j.classList.remove('on'); setTimeout(() => j.remove(), 260); };
    $('.osj-cancela', j).onclick = some;
    j.addEventListener('pointerdown', (e) => { if (e.target === j) some(); });
    j.addEventListener('keydown', (e) => { if (e.key === 'Escape') { e.stopPropagation(); some(); } });
    const manda = async (nova) => {
      const r = await api('/api/os/senha', { nova, atual: f.atual ? f.atual.value : '' });
      if (r.ok) { est.senha = !!r.senha; some(); logLine('ok', r.senha ? 'senha do Athena System salva' : 'senha do Athena System removida'); aviso(r.senha ? 'Senha salva' : 'Senha removida', r.senha ? 'Ela aparece na tela de bloqueio.' : 'O PC não pede mais senha.', 'ok'); pintaAjustes(); }
      else msg.textContent = r.erro || 'Não consegui.';
    };
    f.onsubmit = (e) => { e.preventDefault(); if (f.nova.value !== f.conf.value) { msg.textContent = 'As duas senhas não são iguais.'; return; } manda(f.nova.value); };
    const t = $('.osj-tira', j); if (t) t.onclick = () => manda('');
    setTimeout(() => (f.atual || f.nova).focus(), 60);
  }

  // ================================================================ Ajustes → Athena System: senha e bloqueio
  function pintaAjustes() {
    const lugar = document.querySelector('.sis-atalhos');
    if (!lugar) return;
    let s = document.getElementById('os-aj');
    if (!s) { s = document.createElement('div'); s.id = 'os-aj'; lugar.after(s); }
    const sw = (k, on, nome, sub) => `<label class="osa-l"><span><b>${nome}</b><small>${sub}</small></span><input type="checkbox" data-k="${k}" ${on ? 'checked' : ''}${est.senha ? '' : ' disabled'}></label>`;
    s.innerHTML = `<div class="osa-tit">Senha e bloqueio</div>
      ${sw('pedir_senha', est.pedir_senha, 'Pedir senha ao ligar', 'tela de bloqueio quando o PC liga')}
      ${sw('bloquear_descanso', est.bloquear_descanso, 'Bloquear depois do descanso de tela', 'pede a senha quando o Senhor volta')}
      <div class="osa-tit" style="margin-top:6px">Posição da barra</div>
      <div class="osa-pos"><button type="button" data-p="embaixo"${est.barra !== 'em-cima' ? ' class="on"' : ''}>Embaixo</button><button type="button" data-p="em-cima"${est.barra === 'em-cima' ? ' class="on"' : ''}>Em cima</button></div>
      <div class="osa-bts"><button type="button" class="osa-senha">${est.senha ? 'Trocar a senha' : 'Criar uma senha'}</button>${est.senha ? '<button type="button" class="osa-travar">Bloquear agora</button>' : ''}</div>
      <div class="mode-hint">Atalho para bloquear: <b>Super+L</b> ou <b>Ctrl+Alt+L</b>.</div>`;
    s.querySelectorAll('input[data-k]').forEach(i => i.onchange = async () => { const r = await api('/api/os/opcoes', { [i.dataset.k]: i.checked }); if (r.ok) Object.assign(est, r); });
    $('.osa-senha', s).onclick = senhaJanela;
    s.querySelectorAll('.osa-pos button').forEach(b => b.onclick = async () => {
      if (typeof Shell === 'undefined' || !Shell.mudaPosicao) return;
      const r = await Shell.mudaPosicao(b.dataset.p); if (r && r.ok) { est.barra = r.posicao; pintaAjustes(); }
    });
    const tv = $('.osa-travar', s); if (tv) tv.onclick = travar;
  }

  // ================================================================ primeira vez: Idioma → Wi‑Fi (e a memória) → Sua senha → Minha voz
  const PASSOS = [['idioma', 'Idioma'], ['wifi', 'Wi‑Fi'], ['senha', 'Sua senha'], ['voz', 'Minha voz']];
  const BARRA = { idioma: 0, wifi: 1, memoria: 1, senha: 2, voz: 3 };
  let bv = null;
  function primeiraVez() {
    bv = document.createElement('div');
    bv.id = 'os-bv';
    bv.innerHTML = `
      <div class="osv-esq">
        <div class="osv-esfera"><canvas></canvas></div>
        <span class="osv-rot">ATHENA SYSTEM · PRIMEIRA VEZ</span>
        <h1>Olá, Senhor.<br>Eu sou a Athena.</h1>
        <p>Este PC agora é meu, e eu sou sua. Três coisas rápidas e já começamos.</p>
      </div>
      <div class="osv-cartao">
        <div class="osv-passos">${PASSOS.map(([k, n]) => `<span data-p="${k}"><i></i>${n}</span>`).join('')}</div>
        <div class="osv-corpo"></div>
      </div>`;
    document.body.appendChild(bv);
    document.body.classList.add('os-bv-on');
    esfera($('canvas', bv), 420, 120);
    requestAnimationFrame(() => bv.classList.add('on'));
    vaiPara(BARRA[est.passo] != null ? est.passo : 'idioma', true);
  }
  function vaiPara(p, inicio) {
    if (!inicio) api('/api/os/opcoes', { passo: p });
    est.passo = p;
    const idx = BARRA[p];
    bv.querySelectorAll('.osv-passos span').forEach((s, i) => { s.classList.toggle('feito', i < idx); s.classList.toggle('agora', i === idx); });
    const corpo = $('.osv-corpo', bv);
    corpo.classList.remove('entra'); void corpo.offsetWidth; corpo.classList.add('entra');
    ({ idioma: pIdioma, wifi: pWifi, memoria: pMemoria, senha: pSenha, voz: pVoz })[p](corpo);
  }
  const bts = (esq, dir) => `<div class="osv-bts">${esq || '<span></span>'}${dir || ''}</div>`;
  const op = (k, titulo, sub, sel) => `<button type="button" class="osv-op${sel ? ' sel' : ''}" data-k="${k}"><span><b>${titulo}</b><small>${sub}</small></span>${sel ? `<i>${IC.ok}</i>` : ''}</button>`;
  function pIdioma(c) {
    const tec = est.teclado || 'br';
    c.innerHTML = `<h2>Em que língua a gente conversa?</h2><p>Eu falo e escrevo em português do Brasil.</p>
      <div class="osv-ops">${op('pt', 'Português (Brasil)', 'a minha língua', true)}</div>
      <div class="osv-sub">TECLADO</div>
      <div class="osv-ops dois">${op('br', 'ABNT2', 'o comum no Brasil, com Ç', tec === 'br')}${op('us-intl', 'Americano internacional', 'acentos com \' e ~ antes da letra', tec === 'us-intl')}</div>
      <input class="osv-teste" type="text" placeholder="Teste aqui: ação, café, você" aria-label="Testar o teclado" autocomplete="off" spellcheck="false">
      ${bts('', '<button type="button" class="prim">Continuar</button>')}`;
    c.querySelectorAll('.osv-ops.dois .osv-op').forEach(b => b.onclick = async () => {
      const r = await api('/api/os/opcoes', { teclado: b.dataset.k });
      if (r.ok) { est.teclado = b.dataset.k; pIdioma(c); setTimeout(() => $('.osv-teste', c).focus(), 60); }
    });
    $('.prim', c).onclick = () => vaiPara('wifi');
  }
  function pWifi(c) {   // como no desenho: lista, senha embaixo da lista, "Usar cabo ou celular" e "Conectar"
    const proximo = () => vaiPara(est.tem_chave ? 'senha' : 'memoria');
    c.innerHTML = `<h2>Em qual Wi‑Fi eu me conecto?</h2><p>Preciso da internet para pensar e para falar com o Senhor.</p>
      <div class="osv-redes"><div class="osw-vazio">Procurando redes…</div></div>
      <div class="osv-senhaw"><label></label><input type="text" data-senha="1" autocomplete="off" autocapitalize="off" spellcheck="false" aria-label="Senha do Wi‑Fi"></div>
      <div class="osv-msg"></div>
      ${bts('<button type="button" class="txt osv-pula">Usar cabo ou celular</button>', '<button type="button" class="prim osv-con">Conectar</button>')}`;
    const lista = $('.osv-redes', c), campo = $('.osv-senhaw', c), inp = $('input', campo), msg = $('.osv-msg', c), con = $('.osv-con', c);
    let redes = [], sel = null;
    const diz = (t, e) => { msg.textContent = t || ''; msg.dataset.tipo = e ? 'erro' : ''; };
    function pinta() {
      lista.innerHTML = redes.map((n, i) => `<button type="button" class="osv-rede${sel === i ? ' sel' : ''}" data-i="${i}">
        <span class="osw-sinal">${IC.wifi(barras(n.sinal))}</span><b>${h(n.ssid)}</b>
        <small>${n.conectada ? 'conectada' : /celular|iphone|android|galaxy|moto|redmi|xiaomi/i.test(n.ssid) ? 'roteador do celular' : n.segura ? 'protegida' : 'aberta'}</small></button>`).join('') || '<div class="osw-vazio">Nenhuma rede por perto.</div>';
      lista.querySelectorAll('.osv-rede').forEach(el => el.onclick = () => { sel = +el.dataset.i; pinta(); });
      const n = redes[sel];
      const pede = n && n.segura && !n.salva && !n.conectada;
      campo.classList.toggle('on', !!pede);
      if (n) $('label', campo).textContent = `Senha de "${n.ssid}"`;
      con.textContent = n && n.conectada ? 'Continuar' : 'Conectar';
      con.disabled = !n;
      if (pede) setTimeout(() => inp.focus(), 50);
    }
    (async () => {
      const r = await api('/api/os/wifi').catch(() => ({ ok: false }));
      if (!r.ok) { lista.innerHTML = `<div class="osw-vazio">${h(r.erro || 'Não consegui ver as redes.')}</div>`; return; }
      redes = r.redes || []; const ja = redes.findIndex(x => x.conectada); sel = ja >= 0 ? ja : (redes.length ? 0 : null); pinta();
    })();
    const conecta = async () => {
      const n = redes[sel]; if (!n) return;
      if (n.conectada) return proximo();
      con.disabled = true; diz('Conectando em "' + n.ssid + '"…');
      const r = await api('/api/os/wifi', { ssid: n.ssid, senha: inp.value }).catch(() => ({ ok: false, erro: 'sem resposta' }));
      inp.value = ''; con.disabled = false;
      if (r.ok) { diz('Conectada em "' + n.ssid + '".'); aviso('Conectada', 'Wi‑Fi "' + n.ssid + '".', 'ok'); await atualizaPainel(); setTimeout(proximo, 700); }
      else diz(r.erro === 'senha errada' ? 'Senha errada. Tente de novo.' : (r.erro || 'Não consegui conectar.'), true);
    };
    con.onclick = conecta;
    inp.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); conecta(); } });
    $('.osv-pula', c).onclick = () => {
      lista.innerHTML = `<div class="osv-nota"><b>Cabo de rede:</b> é só ligar, eu conecto sozinha.<br><b>Celular:</b> ligue o cabo USB e ative o "roteador USB" (ancoragem) no celular.<br>Rede escondida ou com login? <b>Ctrl+Alt+W</b> abre o Wi‑Fi completo.</div>`;
      campo.classList.remove('on'); con.textContent = 'Continuar'; con.disabled = false; con.onclick = proximo;
    };
  }
  function pMemoria(c) {   // ainda no passo Wi‑Fi: com internet, trazer quem eu sou
    c.innerHTML = `<h2>Trago a minha memória?</h2><p>Se este PC tinha a Athena no Windows, eu trago o que já sei sobre o Senhor e as chaves que me fazem pensar.</p>
      <div class="osv-ops">
        ${est.ao_vivo ? op('win', 'Trazer do Windows', 'leio a pasta da Athena no Windows, sem mudar nada lá') : ''}
        ${op('chave', 'Colar uma chave', 'Groq, Gemini ou OpenRouter (grátis)')}
      </div>
      <form class="osv-chave" autocomplete="off">
        <select aria-label="Provedor"><option value="groq">Groq</option><option value="gemini">Gemini</option><option value="openrouter">OpenRouter</option></select>
        <input type="text" data-senha="1" autocomplete="off" autocapitalize="off" spellcheck="false" placeholder="Cole a chave aqui" aria-label="Chave"><button type="submit" class="prim">Salvar</button>
      </form>
      <div class="osv-msg"></div>
      ${bts('<button type="button" class="sec osv-zero">Depois</button>', '')}`;
    const msg = $('.osv-msg', c);
    const diz = (t, e) => { msg.textContent = t; msg.dataset.tipo = e ? 'erro' : ''; };
    const win = c.querySelector('[data-k="win"]');
    if (win) win.onclick = async () => {
      win.disabled = true; diz('Procurando a Athena no Windows…');
      await api('/api/os/opcoes', { passo: 'senha' });
      const r = await api('/api/sistema/importar', {}).catch(() => ({ ok: false, erro: 'sem resposta' }));
      if (r.ok) { diz((r.mensagem || 'Memória trazida.') + ' Religando…'); aviso('Memória trazida', r.mensagem || 'Do Windows.', 'ok'); setTimeout(() => location.reload(), 4500); }
      else { win.disabled = false; diz(r.erro || 'Não consegui.', true); api('/api/os/opcoes', { passo: 'memoria' }); }
    };
    c.querySelector('[data-k="chave"]').onclick = () => { c.querySelector('.osv-chave').classList.add('on'); setTimeout(() => c.querySelector('.osv-chave input').focus(), 60); };
    c.querySelector('.osv-chave').onsubmit = async (e) => {
      e.preventDefault();
      const f = e.target, chave = f.querySelector('input').value.trim();
      if (!chave) return;
      await api('/api/os/opcoes', { passo: 'senha' });
      const r = await api('/api/os/chave', { provedor: f.querySelector('select').value, chave }).catch(() => ({ ok: false, erro: 'sem resposta' }));
      f.querySelector('input').value = '';
      if (r.ok) { diz(`Chave salva (termina em ${r.final}). Religando…`); setTimeout(() => location.reload(), 4500); }
      else { diz(r.erro || 'Não consegui.', true); api('/api/os/opcoes', { passo: 'memoria' }); }
    };
    $('.osv-zero', c).onclick = () => { diz('Sem chave eu não consigo pensar. Dá para colocar depois em Ajustes.', true); setTimeout(() => vaiPara('senha'), 1800); };
  }
  function pSenha(c) {
    c.innerHTML = `<h2>Uma senha para este PC?</h2><p>Ela aparece na tela de bloqueio. Fica só neste PC.${est.ao_vivo ? ' No modo Experimentar, some quando desligar.' : ''}</p>
      <form class="osv-senha" autocomplete="off">
        <input type="text" data-senha="1" autocomplete="off" autocapitalize="off" spellcheck="false" name="nova" placeholder="Senha (4 ou mais)" aria-label="Senha">
        <input type="text" data-senha="1" autocomplete="off" autocapitalize="off" spellcheck="false" name="conf" placeholder="Repita a senha" aria-label="Repita a senha">
        <div class="osv-msg"></div>
        ${bts('<button type="button" class="sec osv-sem">Sem senha</button>', '<button type="submit" class="prim">Criar senha</button>')}
      </form>`;
    const f = $('form', c), msg = $('.osv-msg', c);
    f.onsubmit = async (e) => {
      e.preventDefault();
      if (f.nova.value !== f.conf.value) { msg.textContent = 'As duas senhas não são iguais.'; return; }
      const r = await api('/api/os/senha', { nova: f.nova.value });
      if (r.ok) { est.senha = true; vaiPara('voz'); } else msg.textContent = r.erro || 'Não consegui.';
    };
    $('.osv-sem', c).onclick = () => vaiPara('voz');
    setTimeout(() => f.nova.focus(), 80);
  }
  async function pVoz(c) {
    c.innerHTML = `<h2>Que voz eu uso?</h2><p>Toque para ouvir. Dá para trocar depois em Ajustes → Voz.</p><div class="osv-vozes"><div class="osw-vazio">Carregando as vozes…</div></div>
      <div class="osv-msg"></div>${bts(est.ao_vivo ? '<button type="button" class="sec osv-inst">Instalar o Athena System</button>' : '', '<button type="button" class="prim osv-vai">Começar</button>')}`;
    let atual = '';
    try { atual = ((await (await fetch('/api/voz')).json()) || {}).voz || ''; } catch (_) {}
    let lista = [];
    try {
      const d = await (await fetch('/api/voz/vozes')).json();
      for (const g of d.grupos || []) {
        if (g.id === 'edge') lista.push(...g.vozes.map(v => ({ ...v, sub: v.desc || 'online · natural' })));
        if (g.id === 'kokoro' && (g.estado || {}).pronta) lista.push(...g.vozes.map(v => ({ ...v, sub: 'no PC · funciona sem internet' })));
      }
    } catch (_) {}
    const caixa = $('.osv-vozes', c), msg = $('.osv-msg', c);
    if (!lista.length) caixa.innerHTML = '<div class="osw-vazio">Sem internet as vozes não carregam. Dá para escolher depois em Ajustes → Voz.</div>';
    else {
      if (!atual || !lista.some(v => v.id === atual)) atual = lista[0].id;
      const pinta = () => {
        caixa.innerHTML = lista.slice(0, 6).map(v => `<div class="osv-voz${v.id === atual ? ' sel' : ''}" data-v="${h(v.id)}">
          <button type="button" class="osv-play" aria-label="Ouvir ${h(v.nome)}">${IC.play}</button>
          <button type="button" class="osv-vn"><b>${h(v.nome)}</b><small>${h(v.sub || '')}</small></button>${v.id === atual ? `<i>${IC.ok}</i>` : ''}</div>`).join('');
        caixa.querySelectorAll('.osv-voz').forEach(el => {
          const id = el.dataset.v;
          $('.osv-vn', el).onclick = () => { atual = id; pinta(); toca(id); };
          $('.osv-play', el).onclick = () => toca(id);
        });
      };
      let audio = null;
      const toca = (id) => {
        try { audio && audio.pause(); } catch (_) {}
        audio = new Audio('/api/tts?' + new URLSearchParams({ text: 'Olá, Senhor. Esta pode ser a minha voz.', voz: id, fixa: '1' }));
        audio.play().catch(() => { msg.textContent = 'Não consegui tocar agora (sem internet?).'; msg.dataset.tipo = 'erro'; });
      };
      pinta();
    }
    const salva = async () => {
      if (!lista.length) return;
      try {
        const r = await fetch('/api/voz', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ voz: atual }) });
        const cfg = await r.json();
        if (typeof Voz !== 'undefined' && Voz.cfg) Object.assign(Voz.cfg, cfg);
      } catch (_) {}
    };
    $('.osv-vai', c).onclick = async () => { await salva(); termina(); };
    const i = $('.osv-inst', c); if (i) i.onclick = async () => { await salva(); await termina(); api('/api/sistema/instalar', {}); };
  }
  async function termina() {
    await api('/api/os/opcoes', { primeira_vez_ok: true });
    est.primeira_vez = false;
    bv.classList.remove('on'); document.body.classList.remove('os-bv-on');
    setTimeout(() => { bv.remove(); bv = null; }, 700);
    pintaAjustes();
    window.dispatchEvent(new CustomEvent('athena:os-pronto'));
    try { typeof Voz !== 'undefined' && Voz.dizer && Voz.dizer('Tudo pronto, Senhor. Estou aqui.'); } catch (_) {}
  }

  // ================================================================ começo
  (async () => {
    est = await api('/api/os/estado').catch(() => ({}));
    if (est.bloqueado) mostraBloq();
    else await atualizaPainel();
    if (est.primeira_vez) primeiraVez();
    pintaAjustes();
    setInterval(atualizaPainel, 20000);
  })();
  return { ativo: true, abre, fecha, travar, senhaJanela, aviso, btLista, suspender, IC, get estado() { return est; } };
})();

// campos de senha mascarados (data-senha): não deixam copiar/recortar o que foi digitado, como um campo de senha de verdade
['copy', 'cut'].forEach(ev => document.addEventListener(ev, (e) => { if (e.target && e.target.matches && e.target.matches('input[data-senha]')) e.preventDefault(); }, true));
