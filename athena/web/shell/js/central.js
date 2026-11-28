// Athena Shell · central rápida (Super+A), no estilo "Central de Controle" com vidro líquido: cada controle é uma peça
// de vidro solta sobre a área de trabalho (Wi-Fi, Bluetooth, VPN, o que está tocando, Não perturbe, Athena ouvindo,
// modo avião, tela, som, tema, calculadora, captura de tela e energia).
// Os retângulos das peças vão para o sistema (forma), que desenha o vidro só embaixo delas.
// Enquanto um controle está sendo arrastado, o status que chega do sistema não mexe nele (nada de "pulos").

import { acaoShell, api } from './ponte.js';
import { store } from './estado.js';
import { svg } from './icones.js';
import { montarMenu, itensEnergia } from './menu_contexto.js';

export function montar(raiz, ctx) {
  raiz.classList.add('ct', 'ct-liq');
  const bola = (k, area, rot) => `<button type="button" class="ct-t ct-bola lg lg-aro lg-toque" data-k="${k}" style="grid-area:${area}" aria-pressed="false" aria-label="${rot}" title="${rot}"><span class="ct-bola-ic"></span></button>`;
  const pilula = (k, area) => `<button type="button" class="ct-t ct-pilula lg lg-aro lg-toque" data-k="${k}" style="grid-area:${area}" aria-pressed="false"><span class="ct-bola-ic"></span><span class="ct-tx"><b></b><small></small></span></button>`;
  const faixa = (f, area, rot, icE, icD) => `
    <div class="ct-t ct-faixa lg lg-aro" data-f="${f}" style="grid-area:${area}">
      <span class="ct-ft">${rot}<em class="ct-val"></em></span>
      <div class="ct-linha">
        ${f === 'volume' ? `<button type="button" class="ct-fic" data-mudo aria-label="Mudo"></button>` : `<span class="ct-fic">${svg(icE)}</span>`}
        <div class="ct-trilho" role="slider" tabindex="0" aria-label="${rot}" aria-valuemin="${f === 'brilho' ? 5 : 0}" aria-valuemax="100"><i class="ct-cheio"></i></div>
        <span class="ct-fic">${svg(icD)}</span>
      </div>
    </div>`;
  raiz.innerHTML = `
    <div class="ct-grade" role="group" aria-label="Controles rápidos">
      ${pilula('wifi', 'wifi')}
      <div class="ct-t ct-midia lg lg-aro" style="grid-area:midia">
        <div class="ct-capa"></div>
        <div class="ct-mtx"><b></b><small></small></div>
        <div class="ct-mbts">
          <button type="button" data-m="midia_anterior" aria-label="Anterior">${svg('anterior')}</button>
          <button type="button" data-m="midia_alternar" class="ct-play" aria-label="Tocar ou pausar"></button>
          <button type="button" data-m="midia_proxima" aria-label="Próxima">${svg('proxima')}</button>
        </div>
      </div>
      ${bola('bt', 'bt', 'Bluetooth')}${bola('vpn', 'vpn', 'VPN')}
      ${pilula('np', 'foco')}
      ${bola('ouvir', 'ouvir', 'Athena ouvindo')}${bola('aviao', 'aviao', 'Modo avião')}
      ${faixa('brilho', 'tela', 'Tela', 'sol', 'sol')}
      ${faixa('volume', 'som', 'Som', 'volume-1', 'volume-alto')}
      ${bola('tema', 'tema', 'Modo escuro')}${bola('calc', 'calc', 'Calculadora')}${bola('print', 'print', 'Captura de tela')}
      <button type="button" class="ct-t ct-bola lg lg-aro lg-toque" data-r="energia" style="grid-area:energia" aria-label="Energia" title="Energia"><span class="ct-bola-ic">${svg('energia')}</span></button>
    </div>
    <div class="ct-rod2">
      <span class="ct-t ct-bat lg lg-aro"></span>
      <button type="button" class="ct-t ct-editar lg lg-aro lg-toque" data-r="config">${svg('config')}Configurações</button>
    </div>
    <div class="ct-fly" hidden></div>`;
  const $ = (s) => raiz.querySelector(s);
  const arrastando = new Set();
  const valores = { volume: 0, brilho: 0 };

  // ------------------------------------------------------------------ botões que alternam
  function estados(st) {
    const aviao = !st.wifi.ligado && !st.bluetooth.ligado;
    const p = store.get('prefs') || {};
    return {
      wifi: { on: st.wifi.ligado, ic: st.wifi.ligado ? 'wifi' : 'wifi-off', nome: 'Wi‑Fi', sub: st.wifi.ligado ? (st.wifi.conectado ? st.wifi.rede : 'Sem rede') : 'Desligado', acao: () => acaoShell('wifi_alternar') },
      bt: { on: st.bluetooth.ligado, ic: st.bluetooth.ligado ? 'bluetooth' : 'bluetooth-off', nome: 'Bluetooth', sub: st.bluetooth.ligado ? (st.bluetooth.conectados ? `${st.bluetooth.conectados} conectado${st.bluetooth.conectados > 1 ? 's' : ''}` : 'Ligado') : 'Desligado', acao: () => acaoShell('bt_alternar') },
      vpn: { on: st.vpn.ativa, ic: 'vpn', nome: 'VPN', sub: st.vpn.ativa ? (st.vpn.local || 'Ativa') : 'Desligada', acao: () => acaoShell('vpn_alternar') },
      np: { on: st.nao_perturbe, ic: 'lua', nome: 'Não perturbe', sub: st.nao_perturbe ? 'Ativo' : 'Desligado', acao: () => acaoShell('nao_perturbe_alternar') },
      ouvir: { on: st.athena.ouvindo, ic: 'microfone', nome: 'Athena ouvindo', sub: st.athena.ouvindo ? 'Escutando você' : 'Microfone em espera', acao: () => acaoShell('ouvir_alternar') },
      aviao: {
        on: aviao, ic: 'aviao', nome: 'Modo avião', sub: aviao ? 'Ativo' : 'Desligado',
        // Wi-Fi e Bluetooth desligados juntos (ou os dois de volta)
        acao: async () => { const s = store.get('status'); const ligar = !s.wifi.ligado && !s.bluetooth.ligado; if (s.wifi.ligado !== ligar) await acaoShell('wifi_alternar'); if (s.bluetooth.ligado !== ligar) await acaoShell('bt_alternar'); },
      },
      tema: { on: p.tema === 'escuro', ic: 'contraste', nome: 'Modo escuro', sub: p.tema === 'escuro' ? 'Ligado' : 'Desligado', acao: () => api('/api/os/shell/prefs', { tema: p.tema === 'escuro' ? 'claro' : 'escuro' }) },
      calc: { on: false, ic: 'calculadora', nome: 'Calculadora', sub: '', acao: () => { const a = (store.get('apps') || []).find(x => (x.categorias || []).includes('Calculator') || /calcul/i.test(x.id)); if (a) api('/api/os/apps/abrir', { app_id: a.id }); ctx.fechar('acao'); } },
      print: { on: false, ic: 'captura', nome: 'Captura de tela', sub: '', acao: () => { ctx.fechar('acao'); setTimeout(() => acaoShell('captura_tela'), 180); } },
    };
  }
  let atuais = {};
  function pintar() {
    const st = store.get('status');
    if (!st) return;
    atuais = estados(st);
    for (const el of raiz.querySelectorAll('[data-k]')) {
      const b = atuais[el.dataset.k]; if (!b) continue;
      el.classList.toggle('on', !!b.on);
      if (el.dataset.k !== 'calc' && el.dataset.k !== 'print') el.setAttribute('aria-pressed', String(!!b.on));
      else el.removeAttribute('aria-pressed');
      const ic = el.querySelector('.ct-bola-ic');
      if (ic.dataset.ic !== b.ic) { ic.dataset.ic = b.ic; ic.innerHTML = svg(b.ic); }
      const nome = el.querySelector('b');
      if (nome) { nome.textContent = b.nome; el.querySelector('small').textContent = b.sub; }
      el.title = b.sub ? `${b.nome}: ${b.sub}` : b.nome;
    }
    // o que está tocando
    const m = st.midia || { tem: false };
    const midia = $('.ct-midia');
    midia.classList.toggle('vazia', !m.tem);
    midia.classList.toggle('tocando', !!(m.tem && m.tocando));
    const capa = $('.ct-capa');
    capa.style.setProperty('--capa', m.cor || '#2f7fe0');
    if (!capa.firstChild) capa.innerHTML = svg('musica');
    // capa de verdade (a Athena manda a do YouTube/Spotify; o endereço já vem conferido pelo servidor)
    const img = m.tem && typeof m.capa === 'string' && /^https:\/\//.test(m.capa) ? m.capa : '';
    if (capa.dataset.img !== img) {
      capa.dataset.img = img;
      capa.classList.toggle('com-img', !!img);
      capa.style.setProperty('--img', img ? `url("${img.replace(/["\\]/g, '')}")` : 'none');
    }
    $('.ct-mtx b').textContent = m.tem ? m.titulo : 'Nada tocando';
    $('.ct-mtx small').textContent = m.tem ? m.artista : 'Toque algo e aparece aqui';
    const play = $('.ct-play'), icp = m.tem && m.tocando ? 'pausar' : 'tocar';
    if (play.dataset.ic !== icp) { play.dataset.ic = icp; play.innerHTML = svg(icp); play.setAttribute('aria-label', m.tocando ? 'Pausar' : 'Tocar'); }
    for (const b of raiz.querySelectorAll('[data-m]')) b.disabled = !m.tem;
    // controles deslizantes
    if (!arrastando.has('volume')) definir('volume', st.volume.mudo ? 0 : st.volume.nivel, false);
    const mudo = $('[data-mudo]');
    const icv = st.volume.mudo || st.volume.nivel === 0 ? 'volume-mudo' : 'volume-' + (st.volume.nivel < 34 ? 1 : st.volume.nivel < 67 ? 2 : 3);
    if (mudo.dataset.ic !== icv) { mudo.dataset.ic = icv; mudo.innerHTML = svg(icv); }
    mudo.setAttribute('aria-pressed', String(!!st.volume.mudo));
    $('[data-f="brilho"]').classList.toggle('sem', !st.brilho.disponivel);
    if (st.brilho.disponivel && !arrastando.has('brilho')) definir('brilho', st.brilho.nivel, false);
    // bateria
    const b = st.bateria;
    $('.ct-bat').innerHTML = b.tem
      ? `${svg(b.carregando ? 'bateria-carregando' : 'bateria-' + Math.round(b.nivel / 20))}<b>${b.nivel}%</b><small>${b.carregando ? 'carregando' : b.minutos ? `${Math.floor(b.minutos / 60)} h ${String(b.minutos % 60).padStart(2, '0')} min` : ''}</small>`
      : `${svg('energia')}<small>Na tomada</small>`;
  }
  raiz.addEventListener('click', (e) => {
    const el = e.target.closest('[data-k]');
    if (el) { const b = atuais[el.dataset.k]; if (b) { if (!['calc', 'print'].includes(el.dataset.k)) el.classList.toggle('on'); b.acao(); } return; }
    const m = e.target.closest('[data-m]');
    if (m && !m.disabled) acaoShell(m.dataset.m);
  });
  $('[data-mudo]').addEventListener('click', () => acaoShell('mudo_alternar'));

  // ------------------------------------------------------------------ controles deslizantes
  function definir(f, v, enviar) {
    v = Math.max(f === 'brilho' ? 5 : 0, Math.min(100, Math.round(v)));
    valores[f] = v;
    const fx = $(`[data-f="${f}"]`);
    fx.querySelector('.ct-cheio').style.transform = `scaleX(${v / 100})`;
    fx.querySelector('.ct-val').textContent = v + '%';
    fx.querySelector('.ct-trilho').setAttribute('aria-valuenow', v);
    if (enviar) enviarLimitado(f, v);
  }
  const ultimoEnvio = { volume: 0, brilho: 0 }, pendente = {};
  function enviarLimitado(f, v, final = false) {
    const agora = performance.now();
    clearTimeout(pendente[f]);
    // no máximo uma chamada a cada 80 ms durante o arrasto, e sempre uma no fim
    if (final || agora - ultimoEnvio[f] >= 80) { ultimoEnvio[f] = agora; acaoShell(f, v); }
    else pendente[f] = setTimeout(() => { ultimoEnvio[f] = performance.now(); acaoShell(f, valores[f]); }, 80 - (agora - ultimoEnvio[f]));
  }
  for (const fx of raiz.querySelectorAll('.ct-faixa')) {
    const f = fx.dataset.f, trilho = fx.querySelector('.ct-trilho');
    let ret = null;
    const valorEm = (x) => ((x - ret.left) / ret.width) * 100;
    trilho.addEventListener('pointerdown', (e) => {
      if (e.button !== 0) return;
      ret = trilho.getBoundingClientRect();   // uma leitura; durante o arrasto só transform
      arrastando.add(f);
      trilho.setPointerCapture(e.pointerId);
      fx.classList.add('arrastando');
      definir(f, valorEm(e.clientX), true);
    });
    trilho.addEventListener('pointermove', (e) => { if (arrastando.has(f)) definir(f, valorEm(e.clientX), true); });
    const fim = () => { if (!arrastando.has(f)) return; arrastando.delete(f); fx.classList.remove('arrastando'); enviarLimitado(f, valores[f], true); };
    trilho.addEventListener('pointerup', fim);
    trilho.addEventListener('pointercancel', fim);
    trilho.addEventListener('keydown', (e) => {
      const d = { ArrowRight: 5, ArrowUp: 5, ArrowLeft: -5, ArrowDown: -5, PageUp: 10, PageDown: -10 }[e.key];
      if (d == null && e.key !== 'Home' && e.key !== 'End') return;
      e.preventDefault(); e.stopPropagation();
      definir(f, e.key === 'Home' ? 0 : e.key === 'End' ? 100 : valores[f] + d, false);
      enviarLimitado(f, valores[f], true);
    });
    trilho.addEventListener('wheel', (e) => { e.preventDefault(); definir(f, valores[f] + (e.deltaY < 0 ? 5 : -5), false); enviarLimitado(f, valores[f], true); }, { passive: false });
  }

  // ------------------------------------------------------------------ energia e configurações
  const fly = $('.ct-fly');
  let menu = null;
  const fecharFly = () => { if (menu) { menu.destruir(); menu = null; } fly.hidden = true; fly.classList.remove('on'); fly.innerHTML = ''; };
  raiz.addEventListener('click', (e) => {
    const b = e.target.closest('[data-r]'); if (!b) return;
    if (b.dataset.r === 'config') { ctx.fechar('acao'); acaoShell('abrir_config'); return; }
    if (menu) return fecharFly();
    fly.hidden = false;
    const caixa = document.createElement('div'); fly.appendChild(caixa);
    menu = montarMenu(caixa, itensEnergia(), { fechar: () => { fecharFly(); ctx.fechar('acao'); } });
    // o menu abre logo acima do botão de energia
    const rb = b.getBoundingClientRect(), rr = raiz.getBoundingClientRect();
    fly.style.transform = `translate(${Math.round(Math.max(8, rb.right - rr.left - caixa.offsetWidth))}px, ${Math.round(Math.max(8, rb.top - rr.top - caixa.offsetHeight - 8))}px)`;
    requestAnimationFrame(() => fly.classList.add('on'));
    menu.focar();
  });
  raiz.addEventListener('pointerdown', (e) => { if (menu && !fly.contains(e.target) && !e.target.closest('[data-r="energia"]')) fecharFly(); });

  const desligar = store.assinar(['status', 'prefs'], pintar);
  pintar();
  // texto que muda de largura (bateria, fontes carregando) mexe nas pílulas do rodapé: o vidro acompanha
  let quadroForma = 0;
  const obsPecas = new ResizeObserver(() => { if (!quadroForma) quadroForma = requestAnimationFrame(() => { quadroForma = 0; ctx.reformar && ctx.reformar(); }); });
  raiz.querySelectorAll('.ct-t.lg').forEach(el => obsPecas.observe(el));
  return {
    // ao abrir: o conteúdo das peças acende em cascata (as peças ficam paradas em cima do próprio vidro)
    entrar: (MV) => {
      // nunca peça vazia: o conteúdo já nasce meio visível e só "assenta" (ícones dão um pulinho de mola)
      MV.escalonar(raiz.querySelectorAll('.ct-bola-ic, .ct-capa'), [{ transform: 'scale(.72)', opacity: 0.35 }, { transform: 'none', opacity: 1 }], { mola: 'quica', passo: 14, max: 130 });
      MV.escalonar(raiz.querySelectorAll('.ct-tx, .ct-mtx, .ct-ft, .ct-linha, .ct-mbts'), [{ transform: 'translateY(4px)', opacity: 0.4 }, { transform: 'none', opacity: 1 }], { mola: 'viva', passo: 12, max: 120, atraso: 10 });
    },
    destruir: () => { desligar(); fecharFly(); Object.values(pendente).forEach(clearTimeout); obsPecas.disconnect(); cancelAnimationFrame(quadroForma); },
    focar: () => $('.ct-t[data-k]')?.focus(),
    /** Peças de vidro (para o sistema desenhar o vidro só embaixo delas), relativas ao pop-up. */
    forma: () => [...raiz.querySelectorAll('.ct-t.lg')].filter(el => el.offsetParent !== null).map(el => {
      let x = 0, y = 0, n = el;
      while (n && n !== raiz) { x += n.offsetLeft; y += n.offsetTop; n = n.offsetParent; }
      const w = el.offsetWidth, h = el.offsetHeight;
      const raio = el.classList.contains('ct-bola') ? w / 2 : parseFloat(getComputedStyle(el).borderTopLeftRadius) || 0;
      return { x, y, largura: w, altura: h, raio: Math.round(Math.min(raio, w / 2, h / 2)) };
    }),
    tecla: (e) => {
      if (e.key === 'Tab' || e.key.startsWith('Arrow')) raiz.classList.add('teclado');
      if (menu) { if (e.key === 'Escape') { e.preventDefault(); fecharFly(); return true; } return menu.tecla(e); }
      const bs = [...raiz.querySelectorAll('.ct-grade > button, .ct-faixa .ct-trilho, .ct-rod2 button')];
      const i = bs.indexOf(document.activeElement);
      if (i >= 0 && ['ArrowRight', 'ArrowLeft'].includes(e.key) && !document.activeElement.classList.contains('ct-trilho')) {
        e.preventDefault();
        bs[(i + (e.key === 'ArrowRight' ? 1 : -1) + bs.length) % bs.length].focus();
        return true;
      }
      if (i >= 0 && ['ArrowDown', 'ArrowUp'].includes(e.key) && !document.activeElement.classList.contains('ct-trilho')) {
        e.preventDefault();
        // vai para a peça mais perto na linha de baixo/cima
        const r = document.activeElement.getBoundingClientRect(), cx = r.left + r.width / 2;
        const desce = e.key === 'ArrowDown';
        const cand = bs.filter(b => { const q = b.getBoundingClientRect(); return desce ? q.top >= r.bottom - 2 : q.bottom <= r.top + 2; });
        if (cand.length) {
          const linha = desce ? Math.min(...cand.map(b => b.getBoundingClientRect().top)) : Math.max(...cand.map(b => b.getBoundingClientRect().bottom));
          const naLinha = cand.filter(b => { const q = b.getBoundingClientRect(); return desce ? Math.abs(q.top - linha) < 30 : Math.abs(q.bottom - linha) < 30; });
          naLinha.sort((a, b) => Math.abs(a.getBoundingClientRect().left + a.offsetWidth / 2 - cx) - Math.abs(b.getBoundingClientRect().left + b.offsetWidth / 2 - cx))[0].focus();
        }
        return true;
      }
      return false;
    },
  };
}
