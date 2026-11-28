// Athena Shell · central rápida (Super+A): botões que alternam (Wi-Fi, Bluetooth, Não perturbe, VPN, Modo avião,
// Athena ouvindo), controles de volume e brilho aplicados ao vivo, bateria e atalhos para Configurações e energia.
// Enquanto um controle está sendo arrastado, o status que chega do sistema não mexe nele (nada de "pulos").

import { acaoShell } from './ponte.js';
import { store } from './estado.js';
import { svg, esc } from './icones.js';
import { montarMenu, itensEnergia } from './menu_contexto.js';

export function montar(raiz, ctx) {
  raiz.classList.add('ct');
  raiz.innerHTML = `
    <div class="ct-botoes" role="group" aria-label="Atalhos rápidos"></div>
    <div class="ct-faixas">
      <div class="ct-faixa" data-f="volume"><button type="button" class="ct-fic" data-mudo aria-label="Mudo"></button><div class="ct-trilho" role="slider" tabindex="0" aria-label="Volume" aria-valuemin="0" aria-valuemax="100"><i class="ct-cheio"></i><b class="ct-pino"></b></div><span class="ct-val"></span></div>
      <div class="ct-faixa" data-f="brilho"><span class="ct-fic">${svg('sol')}</span><div class="ct-trilho" role="slider" tabindex="0" aria-label="Brilho" aria-valuemin="5" aria-valuemax="100"><i class="ct-cheio"></i><b class="ct-pino"></b></div><span class="ct-val"></span></div>
    </div>
    <div class="ct-rod">
      <span class="ct-bat"></span>
      <span class="ct-rod-dir">
        <button type="button" class="ct-rbtn" data-r="config" aria-label="Configurações" title="Configurações">${svg('config')}</button>
        <button type="button" class="ct-rbtn" data-r="energia" aria-label="Energia" title="Energia">${svg('energia')}</button>
      </span>
    </div>
    <div class="ct-fly" hidden></div>`;
  const $ = (s) => raiz.querySelector(s);
  const arrastando = new Set();
  const valores = { volume: 0, brilho: 0 };

  function botoes(st) {
    const aviao = !st.wifi.ligado && !st.bluetooth.ligado;
    return [
      { k: 'wifi', on: st.wifi.ligado, ic: st.wifi.ligado ? 'wifi' : 'wifi-off', nome: 'Wi-Fi', sub: st.wifi.ligado ? (st.wifi.conectado ? st.wifi.rede : 'Sem rede') : 'Desligado', acao: () => acaoShell('wifi_alternar') },
      { k: 'bt', on: st.bluetooth.ligado, ic: st.bluetooth.ligado ? 'bluetooth' : 'bluetooth-off', nome: 'Bluetooth', sub: st.bluetooth.ligado ? (st.bluetooth.conectados ? `${st.bluetooth.conectados} conectado${st.bluetooth.conectados > 1 ? 's' : ''}` : 'Ligado') : 'Desligado', acao: () => acaoShell('bt_alternar') },
      { k: 'np', on: st.nao_perturbe, ic: st.nao_perturbe ? 'sino-off' : 'sino', nome: 'Não perturbe', sub: st.nao_perturbe ? 'Ativo' : 'Desligado', acao: () => acaoShell('nao_perturbe_alternar') },
      { k: 'vpn', on: st.vpn.ativa, ic: 'vpn', nome: 'VPN', sub: st.vpn.ativa ? (st.vpn.local || 'Ativa') : 'Desligada', acao: () => acaoShell('vpn_alternar') },
      { k: 'aviao', on: aviao, ic: 'aviao', nome: 'Modo avião', sub: aviao ? 'Ativo' : 'Desligado',
        // Wi-Fi e Bluetooth desligados juntos (ou os dois de volta)
        acao: async () => { const s = store.get('status'); const ligar = !s.wifi.ligado && !s.bluetooth.ligado; if (s.wifi.ligado !== ligar) await acaoShell('wifi_alternar'); if (s.bluetooth.ligado !== ligar) await acaoShell('bt_alternar'); } },
      { k: 'ouvir', on: st.athena.ouvindo, ic: 'microfone', nome: 'Athena ouvindo', sub: st.athena.ouvindo ? 'Escutando você' : 'Microfone em espera', acao: () => acaoShell('ouvir_alternar') },
    ];
  }
  let lista = [];
  function pintar() {
    const st = store.get('status');
    if (!st) return;
    lista = botoes(st);
    const caixa = $('.ct-botoes');
    if (caixa.children.length !== lista.length) caixa.innerHTML = lista.map(b => `<button type="button" class="ct-b" data-k="${b.k}" aria-pressed="false"><span class="ct-b-ic"></span><span class="ct-b-tx"><b></b><small></small></span></button>`).join('');
    lista.forEach((b, i) => {
      const el = caixa.children[i];
      el.classList.toggle('on', !!b.on);
      el.setAttribute('aria-pressed', String(!!b.on));
      if (el.dataset.ic !== b.ic) { el.dataset.ic = b.ic; el.querySelector('.ct-b-ic').innerHTML = svg(b.ic); }
      el.querySelector('b').textContent = b.nome;
      el.querySelector('small').textContent = b.sub;
      el.title = `${b.nome}: ${b.sub}`;
    });
    if (!arrastando.has('volume')) definir('volume', st.volume.mudo ? 0 : st.volume.nivel, false);
    const mudo = $('[data-mudo]');
    const icv = st.volume.mudo || st.volume.nivel === 0 ? 'volume-mudo' : 'volume-' + (st.volume.nivel < 34 ? 1 : st.volume.nivel < 67 ? 2 : 3);
    if (mudo.dataset.ic !== icv) { mudo.dataset.ic = icv; mudo.innerHTML = svg(icv); }
    mudo.setAttribute('aria-pressed', String(!!st.volume.mudo));
    $('[data-f="brilho"]').hidden = !st.brilho.disponivel;
    if (st.brilho.disponivel && !arrastando.has('brilho')) definir('brilho', st.brilho.nivel, false);
    const b = st.bateria;
    $('.ct-bat').innerHTML = b.tem
      ? `${svg(b.carregando ? 'bateria-carregando' : 'bateria-' + Math.round(b.nivel / 20))}<b>${b.nivel}%</b><small>${b.carregando ? 'carregando' : b.minutos ? `${Math.floor(b.minutos / 60)} h ${String(b.minutos % 60).padStart(2, '0')} min restantes` : ''}</small>`
      : `${svg('energia')}<small>Ligado na tomada</small>`;
  }
  $('.ct-botoes').addEventListener('click', (e) => { const el = e.target.closest('.ct-b'); if (!el) return; const b = lista.find(x => x.k === el.dataset.k); if (b) { el.classList.toggle('on'); b.acao(); } });
  $('[data-mudo]').addEventListener('click', () => acaoShell('mudo_alternar'));

  // ------------------------------------------------------------------ controles deslizantes
  function definir(f, v, enviar) {
    v = Math.max(f === 'brilho' ? 5 : 0, Math.min(100, Math.round(v)));
    valores[f] = v;
    const faixa = $(`[data-f="${f}"]`);
    faixa.querySelector('.ct-cheio').style.transform = `scaleX(${v / 100})`;
    faixa.querySelector('.ct-pino').style.transform = `translateX(calc(${v / 100} * (var(--trilho) - 16px)))`;
    faixa.querySelector('.ct-val').textContent = v + '%';
    faixa.querySelector('.ct-trilho').setAttribute('aria-valuenow', v);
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
  for (const faixa of raiz.querySelectorAll('.ct-faixa')) {
    const f = faixa.dataset.f, trilho = faixa.querySelector('.ct-trilho');
    let ret = null;
    const valorEm = (x) => ((x - ret.left - 8) / (ret.width - 16)) * 100;
    trilho.addEventListener('pointerdown', (e) => {
      if (e.button !== 0) return;
      ret = trilho.getBoundingClientRect();   // uma leitura; durante o arrasto só transform
      arrastando.add(f);
      trilho.setPointerCapture(e.pointerId);
      trilho.classList.add('arrastando');
      definir(f, valorEm(e.clientX), true);
    });
    trilho.addEventListener('pointermove', (e) => { if (arrastando.has(f)) definir(f, valorEm(e.clientX), true); });
    const fim = () => { if (!arrastando.has(f)) return; arrastando.delete(f); trilho.classList.remove('arrastando'); enviarLimitado(f, valores[f], true); };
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

  // ------------------------------------------------------------------ rodapé
  const fly = $('.ct-fly');
  let menu = null;
  const fecharFly = () => { if (menu) { menu.destruir(); menu = null; } fly.hidden = true; fly.innerHTML = ''; };
  $('.ct-rod').addEventListener('click', (e) => {
    const b = e.target.closest('[data-r]'); if (!b) return;
    if (b.dataset.r === 'config') { ctx.fechar('acao'); acaoShell('abrir_config'); return; }
    if (menu) return fecharFly();
    fly.hidden = false;
    const caixa = document.createElement('div'); fly.appendChild(caixa);
    menu = montarMenu(caixa, itensEnergia(), { fechar: () => { fecharFly(); ctx.fechar('acao'); } });
    requestAnimationFrame(() => fly.classList.add('on'));
    menu.focar();
  });
  raiz.addEventListener('pointerdown', (e) => { if (menu && !fly.contains(e.target) && !e.target.closest('[data-r="energia"]')) fecharFly(); });

  const desligar = store.assinar('status', pintar);
  pintar();
  return {
    destruir: () => { desligar(); fecharFly(); Object.values(pendente).forEach(clearTimeout); },
    focar: () => $('.ct-b')?.focus(),
    tecla: (e) => {
      if (menu) { if (e.key === 'Escape') { e.preventDefault(); fecharFly(); return true; } return menu.tecla(e); }
      const bs = [...raiz.querySelectorAll('.ct-b')];
      const i = bs.indexOf(document.activeElement);
      if (i >= 0 && ['ArrowRight', 'ArrowLeft', 'ArrowDown', 'ArrowUp'].includes(e.key)) {
        e.preventDefault();
        const passo = { ArrowRight: 1, ArrowLeft: -1, ArrowDown: 3, ArrowUp: -3 }[e.key];
        const n = i + passo;
        if (n >= bs.length) $('.ct-trilho').focus(); else bs[(n + bs.length) % bs.length].focus();
        return true;
      }
      return false;
    },
  };
}
