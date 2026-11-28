// Athena Shell · barra: estilo Windows (?parte=tarefas), barra de cima do macOS (?parte=topo) e doca (?parte=doca).
// A barra só desenha e pede: os pop-ups (menu, listas, menus de contexto, central, calendário) moram na camada,
// que recebe os pedidos pelo canal com a âncora já em coordenadas de tela.

import { MODO_DEMO, NO_HOST, api, acaoShell, canal, retanguloTela, superficie, aplicarAcento } from './ponte.js';
import { store, iniciarEstado, itensAtuais, decidirClique, marcarAbrindo, pararAbrindo, avisar, casarApp, normalizarPrefs, aplicarVidro } from './estado.js';
import { svg, esc, iconeApp, iconeJanela, esferaAthena, protegerImagens, ladrilho, definirIconesCor, iconesCor, definirEstiloIcones, estiloIcones } from './icones.js';
import { ativarArrasto, flip } from './arrastar.js';
import { esferaViva } from './esfera_viva.js';

const params = new URLSearchParams(location.search);
const PARTE = ['tarefas', 'topo', 'doca'].includes(params.get('parte')) ? params.get('parte') : 'tarefas';
document.body.dataset.parte = PARTE;
document.documentElement.classList.toggle('demo', MODO_DEMO);
document.documentElement.classList.toggle('vidro', MODO_DEMO || NO_HOST || params.get('vidro') === '1');   // no athena-shell a janela é transparente: a página pinta só a tinta do vidro
protegerImagens(document);

const $ = (s, r = document) => r.querySelector(s);
const raiz = $('#raiz');
const ALTURA = { p: 40, m: 48, g: 56 };
const ALTURA_ATHENA = { p: 42, m: 50, g: 58 };   // altura das cápsulas (a janela tem +8 embaixo e +12 em cima para a esfera)
const DOCA = { p: 44, m: 52, g: 60 };
const agoraS = () => Date.now() / 1000;

// ====================================================================== pop-ups da camada
let popupAberto = null;          // {popup, origem} que a camada disse estar aberto
let fechadoRecente = null;       // a camada fechou por perder o foco: o clique que causou isso não pode reabrir
canal.ouvir((m) => {
  if (!m || typeof m !== 'object') return;
  if (m.tipo === 'aberto') { popupAberto = { popup: m.popup, origem: m.origem }; marcarPressionado(); }
  else if (m.tipo === 'fechado') { if (m.porFoco) fechadoRecente = { popup: m.popup, origem: m.origem, t: performance.now() }; popupAberto = null; marcarPressionado(); }
  else if (m.tipo === 'prefs') recarregarPrefsLocal();
  else if (m.tipo === 'doca_mostrar') mostrarDoca();
  else if (m.tipo === 'pedir_ancoras') publicarAncoras();
});
function marcarPressionado() {
  for (const el of document.querySelectorAll('[data-origem]')) el.classList.toggle('pressionado', !!popupAberto && popupAberto.origem === el.dataset.origem);
}
/** Abre (ou fecha, se já estiver aberto pelo mesmo botão) um pop-up na camada, ancorado no elemento. */
function abrirPopup(popup, el, { dados = {}, lado, alinhar = 'centro', semFoco = false, alternar = true } = {}) {
  const origem = el && el.dataset.origem || popup;
  if (alternar && popupAberto && popupAberto.popup === popup && popupAberto.origem === origem) { canal.enviar({ tipo: 'fechar' }); return; }
  if (alternar && fechadoRecente && fechadoRecente.popup === popup && fechadoRecente.origem === origem && performance.now() - fechadoRecente.t < 350) { fechadoRecente = null; return; }
  canal.enviar({
    tipo: 'abrir', popup, origem, dados: { ...dados, parte: PARTE }, semFoco,
    ancora: el ? retanguloTela(el) : null,
    lado: lado || (PARTE === 'topo' ? 'baixo' : 'cima'), alinhar,
  });
}
/** A camada guarda onde ficam o Iniciar e a bandeja, para abrir no lugar certo quando o pedido vem do teclado. */
function publicarAncoras() {
  const anc = {};
  for (const [k, sel] of [['iniciar', '[data-origem="iniciar"]'], ['central', '[data-origem="central"]'], ['calendario', '[data-origem="calendario"]']]) {
    const el = $(sel);
    if (!el) continue;
    const ini = k === 'iniciar' ? ancoraIniciar() : null;
    anc[k] = ini || { ancora: retanguloTela(el), lado: PARTE === 'topo' ? 'baixo' : 'cima', alinhar: 'fim' };
  }
  if (Object.keys(anc).length) canal.enviar({ tipo: 'ancoras', parte: PARTE, ancoras: anc });
}

/**
 * Onde o Menu Iniciar abre: com os ícones no centro (Windows 11), centralizado no meio da tela, sobre a barra;
 * com os ícones à esquerda, colado ao botão Iniciar. Na doca, centralizado sobre ela.
 */
function ancoraIniciar() {
  const p = store.get('prefs');
  if (PARTE === 'tarefas') {
    const orbe = $('.ab-orbe');
    if (!orbe) return null;
    return { ancora: retanguloTela(orbe), lado: 'cima', alinhar: p.alinhamento === 'esquerda' ? 'inicio' : 'centro' };
  }
  if (PARTE === 'doca') {
    const t = $('.dc-trilho');
    if (!t) return null;
    // deixa o espaço da ampliação: os ícones crescem para cima e não podem ficar por baixo do menu
    const r = retanguloTela(t), folga = p.doca_ampliar ? Math.ceil(DOCA[p.tamanho] * 0.62) : 0;
    return { ancora: { ...r, y: r.y - folga, altura: r.altura + folga }, lado: 'cima', alinhar: 'centro' };
  }
  return null;
}
function abrirIniciar(dados = {}, alternar = true) {
  const a = ancoraIniciar();
  const el = $('[data-origem="iniciar"]');
  const origem = 'iniciar';
  if (alternar && popupAberto && popupAberto.popup === 'menu_iniciar') { canal.enviar({ tipo: 'fechar' }); return; }
  if (alternar && fechadoRecente && fechadoRecente.popup === 'menu_iniciar' && performance.now() - fechadoRecente.t < 350) { fechadoRecente = null; return; }
  canal.enviar({ tipo: 'abrir', popup: 'menu_iniciar', origem, dados: { ...dados, parte: PARTE }, ancora: a ? a.ancora : (el ? retanguloTela(el) : null), lado: a ? a.lado : 'cima', alinhar: a ? a.alinhar : 'centro' });
}

// ====================================================================== ações de app
async function cliqueItem(item, ev, janelasForcadas) {
  if (ev && (ev.ctrlKey || ev.shiftKey || ev.button === 1)) return abrirApp(item, true);
  const d = decidirClique(janelasForcadas || item.janelas, store.get('ativa'));
  if (d.acao === 'abrir') return abrirApp(item, false);
  const btn = elDoItem(item.id);
  if (btn && d.acao === 'ativar') { btn.classList.remove('focou'); void btn.offsetWidth; btn.classList.add('focou'); }
  const r = await api('/api/os/ambiente/janela', { acao: d.acao, id: d.id });
  if (!r.ok) avisarAqui(item, r.erro || 'Não consegui mudar a janela');
}
async function abrirApp(item, novaJanela) {
  if (item.app.solto) {   // app sem atalho no sistema: só dá para trazer a janela
    if (item.janelas[0]) api('/api/os/ambiente/janela', { acao: 'ativar', id: item.janelas[0].id });
    return;
  }
  quicar(item.id);
  marcarAbrindo(item.id, agoraS() + 8);
  const r = await api('/api/os/apps/abrir', novaJanela ? { app_id: item.id, nova_janela: true } : { app_id: item.id });
  if (!r.ok) { pararAbrindo(item.id); avisarAqui(item, r.erro || `Não consegui abrir o ${item.app.nome}`); }
  else if (r.feito === 'focou') pararAbrindo(item.id);
  else if (r.instalando) { marcarAbrindo(item.id, agoraS() + 240); instalando.add(item.id); }
}
const instalando = new Set();
function avisarAqui(item, texto) {
  avisar(item.id, texto);
  const el = elDoItem(item.id);
  if (el) abrirPopup('aviso', el, { dados: { texto }, semFoco: true, alternar: false });
}
/**
 * "Renascer" ao abrir um app (inspirado no ícone que se refaz): o desenho some, o ícone afunda e volta com mola,
 * e o desenho renasce do centro girando, passa um pouco do tamanho e assenta. Só transform/opacity.
 * Ícones sem desenho separado (imagem do sistema) fazem o quique de sempre.
 */
function renascer(el) {
  const M = window.Movimento;
  const ic = el && el.querySelector('.ap-ic .icq, .icq');
  const gl = ic && ic.querySelector('.gl');
  if (!M || !gl || M.reduzido()) return false;
  ic.getAnimations().forEach(a => a.cancel()); gl.getAnimations().forEach(a => a.cancel());
  // o ladrilho é uma gota: afunda achatando, sobe esticando e assenta tremendo (o volume se conserva)
  M.animar(ic, [
    { transform: 'scale(1)' },
    { transform: 'scale(.86, .8)', offset: 0.16 },
    { transform: 'scale(1.02, 1.1)', offset: 0.42 },
    { transform: 'scale(1.04, .97)', offset: 0.6 },
    { transform: 'scale(.99, 1.01)', offset: 0.8 },
    { transform: 'scale(1)' },
  ], { ms: 860, curva: 'cubic-bezier(.33, .1, .3, 1)', composite: 'add' });
  // quando o desenho volta, um anel de vidro se espalha do ladrilho (a "onda" de quem caiu na água)
  const pai = ic.parentElement;
  if (pai) {
    if (getComputedStyle(pai).position === 'static') pai.style.position = 'relative';
    pai.querySelectorAll(':scope > .rn-onda').forEach(x => x.remove());
    const r = ic.getBoundingClientRect(), rp = pai.getBoundingClientRect();
    for (const [atraso, ate, forca] of [[300, 1.6, 0.85], [430, 1.32, 0.45]]) {
      const o = document.createElement('i');
      o.className = 'rn-onda';
      o.style.cssText = `left:${r.left - rp.left}px;top:${r.top - rp.top}px;width:${r.width}px;height:${r.height}px;border-radius:${Math.max(parseFloat(getComputedStyle(ic).borderTopLeftRadius) || 0, r.width * 0.3)}px`;
      pai.appendChild(o);
      const a = M.animar(o, [{ opacity: 0, transform: 'scale(.92)' }, { opacity: forca, transform: 'scale(1.04)', offset: 0.18 }, { opacity: 0, transform: `scale(${ate})` }], { ms: 620, atraso, curva: 'cubic-bezier(.2, .7, .3, 1)', preencher: 'backwards' });
      if (a) a.onfinish = () => o.remove(); else o.remove();
    }
  }
  M.animar(gl, [
    { opacity: 1, transform: 'scale(1) rotate(0deg)' },
    { opacity: 0, transform: 'scale(.55) rotate(0deg)', offset: 0.12 },
    { opacity: 0, transform: 'scale(.12) rotate(-150deg)', offset: 0.3 },
    { opacity: 1, transform: 'scale(.7) rotate(-40deg)', offset: 0.52 },
    { opacity: 1, transform: 'scale(1.1) rotate(10deg)', offset: 0.76 },
    { opacity: 1, transform: 'scale(1) rotate(0deg)' },
  ], { ms: 980, curva: 'cubic-bezier(.3, .15, .25, 1)' });
  return true;
}
function quicar(id) {
  const el = elDoItem(id);
  if (!el) return;
  if (renascer(el)) return;
  el.classList.remove('quique'); void el.offsetWidth; el.classList.add('quique');
  setTimeout(() => el.classList.remove('quique'), 700);
}
const elDoItem = (id) => raiz.querySelector(`.app[data-id="${CSS.escape(id)}"]`);

// ====================================================================== lista de janelas ao passar o mouse
let relogioHover = 0, relogioSaida = 0;
function aoEntrarApp(el, item) {
  clearTimeout(relogioSaida);
  if (!item.aberto || arrasto.emAndamento()) return;
  clearTimeout(relogioHover);
  const ja = popupAberto && popupAberto.popup === 'lista_janelas';
  relogioHover = setTimeout(() => {
    if (!el.matches(':hover')) return;
    abrirPopup('lista_janelas', el, { dados: { app_id: item.id }, semFoco: true, alternar: false });
  }, ja ? 60 : 450);
}
function aoSairApp() {
  clearTimeout(relogioHover);
  clearTimeout(relogioSaida);
  relogioSaida = setTimeout(() => {
    if (popupAberto && popupAberto.popup === 'lista_janelas') canal.enviar({ tipo: 'fechar', popup: 'lista_janelas', seForaDoPonteiro: true });
  }, 300);
}

// ====================================================================== montagem
let arrasto = { emAndamento: () => false };
let montadoPara = '';
const temaResolvido = (p) => { if (p.tema !== 'auto') return p.tema === 'escuro' ? 'escuro' : 'claro'; const h = new Date().getHours(); return h < 6 || h >= 18 ? 'escuro' : 'claro'; };
function montar() {
  const p = store.get('prefs');
  definirEstiloIcones(p.icones, p.estilo, temaResolvido(p), getComputedStyle(document.documentElement).getPropertyValue('--accent').trim());
  const matAntes = document.documentElement.dataset.material;
  aplicarVidro(p);
  if (matAntes && matAntes !== document.documentElement.dataset.material) { ultimaForma = ''; requestAnimationFrame(informarForma); }
  const chave = [PARTE, p.estilo, p.tema, p.tamanho, p.alinhamento, p.rotulos, p.agrupar, p.mostrar_busca, p.doca_ampliar, iconesCor(), estiloIcones()].join('|');
  if (chave === montadoPara) return;
  montadoPara = chave;
  document.documentElement.dataset.estilo = p.estilo;
  document.documentElement.dataset.tema = p.tema;
  document.documentElement.dataset.tamanho = p.tamanho;
  arrasto && arrasto.desligar && arrasto.desligar();
  if (PARTE === 'tarefas') montarTarefas(p);
  else if (PARTE === 'topo') montarTopo(p);
  else montarDoca(p);
  itensDesenhados.clear();
  atualizar();
  requestAnimationFrame(publicarAncoras);
  vigiarForma();
}

// ---------------------------------------------------------------------- bandeja (Windows e topo do macOS)
const ICONE_CLIMA = { sol: 'sol', limpo: 'sol', parcial: 'parcial', nublado: 'nuvem', nuvem: 'nuvem', chuva: 'chuva', garoa: 'chuva', tempestade: 'tempestade', neblina: 'neblina', noite: 'lua' };
function htmlBandeja(compacta) {
  return `
    <button type="button" class="bj bj-clima" data-acao="calendario" data-origem="clima" aria-label="Clima" hidden><span class="bj-clima-ic"></span><b></b></button>
    ${compacta ? `<button type="button" class="bj bj-bt" data-acao="central" data-origem="central-bt" aria-label="Bluetooth" hidden>${svg('bluetooth')}</button>
    <button type="button" class="bj bj-np" data-acao="central" data-origem="central-np" aria-label="Não perturbe ativo" hidden>${svg('lua')}</button>` : ''}
    <button type="button" class="bj bj-athena" data-acao="athena" aria-label="Athena"><span class="bj-ponto"></span>${svg('microfone')}</button>
    <button type="button" class="bj bj-vpn" data-acao="central" data-origem="central-vpn" aria-label="VPN ativa" hidden>${svg('vpn')}</button>
    <button type="button" class="bj bj-grupo" data-acao="central" data-origem="central" aria-label="Central rápida: Wi-Fi, volume e bateria">
      <span class="bj-wifi"></span><span class="bj-vol"></span><span class="bj-bat"></span>
    </button>
    ${compacta ? `<button type="button" class="bj bj-ctl" data-acao="central" data-origem="central-ctl" aria-label="Central rápida">${svg('controles')}</button>` : '<button type="button" class="bj bj-teclado" data-acao="central" data-origem="central-teclado" aria-label="Teclado">BR</button>'}
    <button type="button" class="bj bj-relogio" data-acao="calendario" data-origem="calendario" aria-label="Relógio e calendário"><b class="rel-h"></b>${compacta ? '' : '<small class="rel-d"></small>'}</button>
    <button type="button" class="bj bj-sino" data-acao="notificacoes" aria-label="Notificações">${svg('sino')}<i class="bj-cont" hidden></i></button>`;
}
function ligarBandeja(caixa) {
  caixa.addEventListener('click', (e) => {
    const b = e.target.closest('[data-acao]');
    if (!b) return;
    const a = b.dataset.acao;
    if (a === 'athena') acaoShell('abrir_athena');
    else if (a === 'central') abrirPopup('central', b.closest('.bj-grupo') || b, { alinhar: 'fim' });
    else if (a === 'calendario') abrirPopup('calendario', b, { alinhar: b.classList.contains('bj-clima') ? 'centro' : 'fim' });
    else if (a === 'notificacoes') acaoShell('abrir_notificacoes');
  });
  // roda do mouse sobre o grupo: volume ±5 %, com o número aparecendo no lugar do ícone
  const grupo = $('.bj-grupo', caixa);
  let relogio = 0;
  grupo && grupo.addEventListener('wheel', (e) => {
    e.preventDefault();
    const st = store.get('status'); if (!st) return;
    const n = Math.max(0, Math.min(100, st.volume.nivel + (e.deltaY < 0 ? 5 : -5)));
    store.set('status', { ...st, volume: { ...st.volume, nivel: n, mudo: false } });
    acaoShell('volume', n);
    grupo.dataset.nivel = n + '%';
    grupo.classList.add('mostra-nivel');
    clearTimeout(relogio);
    relogio = setTimeout(() => grupo.classList.remove('mostra-nivel'), 1200);
  }, { passive: false });
}
function pintarBandeja() {
  const st = store.get('status');
  if (!st) return;
  const q = (s) => raiz.querySelector(s);
  const athena = q('.bj-athena');
  if (athena) {
    athena.dataset.modo = st.athena.modo;
    athena.classList.toggle('fala', !!st.athena.falando);
    athena.classList.toggle('ouve', !!st.athena.ouvindo);
    athena.setAttribute('aria-label', `Athena${st.athena.falando ? ' falando' : st.athena.ouvindo ? ' ouvindo' : ''} · modo ${({ bom: 'Bom', medio: 'Médio', evil: 'Evil' })[st.athena.modo] || ''}`);
  }
  const vpn = q('.bj-vpn'); if (vpn) vpn.hidden = !st.vpn.ativa;
  const bt = q('.bj-bt'); if (bt) { bt.hidden = !st.bluetooth.ligado; bt.title = st.bluetooth.conectados ? `Bluetooth: ${st.bluetooth.conectados} conectado(s)` : 'Bluetooth ligado'; }
  const np = q('.bj-np'); if (np) np.hidden = !st.nao_perturbe;
  const cl = q('.bj-clima'), c = st.clima;
  if (cl) {
    cl.hidden = !c || c.temp == null;
    if (c && c.temp != null) {
      const ic = ICONE_CLIMA[c.condicao] || 'parcial';
      if (cl.dataset.ic !== ic) { cl.dataset.ic = ic; cl.querySelector('.bj-clima-ic').innerHTML = svg(ic); }
      cl.querySelector('b').textContent = `${Math.round(c.temp)} °C`;
      cl.title = `${c.descricao || ''}${c.cidade ? ' · ' + c.cidade : ''}`;
    }
  }
  const w = st.wifi, v = st.volume, b = st.bateria;
  const iw = !w.ligado ? 'wifi-off' : !w.conectado ? 'wifi-0' : 'wifi-' + Math.max(1, Math.min(4, w.sinal + 1 > 4 ? 4 : w.sinal + 1));
  const iv = v.mudo || v.nivel === 0 ? 'volume-mudo' : 'volume-' + (v.nivel < 34 ? 1 : v.nivel < 67 ? 2 : 3);
  const ib = !b.tem ? '' : b.carregando ? 'bateria-carregando' : 'bateria-' + Math.max(0, Math.min(5, Math.round(b.nivel / 20)));
  const set = (sel, nome) => { const el = q(sel); if (el && el.dataset.ic !== nome) { el.dataset.ic = nome; el.innerHTML = nome ? svg(nome) : ''; } };
  set('.bj-wifi', iw); set('.bj-vol', iv); set('.bj-bat', ib);
  const grupo = q('.bj-grupo');
  if (grupo) grupo.title = `${w.ligado ? (w.conectado ? w.rede : 'Wi-Fi sem rede') : 'Wi-Fi desligado'} · volume ${v.mudo ? 'mudo' : v.nivel + '%'}${b.tem ? ` · bateria ${b.nivel}%${b.carregando ? ' (carregando)' : ''}` : ''}`;
  const sino = q('.bj-sino');
  if (sino) {
    const c = q('.bj-cont'), n = st.notificacoes || 0;
    c.hidden = !n || st.nao_perturbe; c.textContent = n > 9 ? '9+' : n;
    if (sino.dataset.ic !== String(st.nao_perturbe)) { sino.dataset.ic = String(st.nao_perturbe); sino.firstElementChild.outerHTML = svg(st.nao_perturbe ? 'sino-off' : 'sino'); }
  }
  const tec = q('.bj-teclado'); if (tec) tec.textContent = st.teclado || 'BR';
  const ini = q('.ini');
  if (ini) ini.classList.toggle('fala', !!st.athena.falando);
  const orbe = q('.ab-orbe');
  if (orbe) esferaViva(orbe).estado(st.athena);
}
let relogioTimer = 0;
function pintarRelogio() {
  clearTimeout(relogioTimer);
  const p = store.get('prefs'), d = new Date();
  const h = d.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit', ...(p.segundos_relogio ? { second: '2-digit' } : {}) });
  const el = raiz.querySelector('.rel-h');
  if (el) {
    if (PARTE === 'topo') {
      const dia = d.toLocaleDateString('pt-BR', { weekday: 'short', day: 'numeric', month: 'short' }).replace(/\./g, '').replace(/,/g, '');
      el.textContent = `${dia} ${h}`;
    } else el.textContent = h;
  }
  const ed = raiz.querySelector('.rel-d');
  if (ed) ed.textContent = d.toLocaleDateString('pt-BR');
  const rel = raiz.querySelector('.bj-relogio');
  if (rel) rel.title = d.toLocaleDateString('pt-BR', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' });
  // acorda na virada do segundo (ou do minuto): o relógio nunca fica atrasado
  const ms = p.segundos_relogio ? 1000 - d.getMilliseconds() : (60 - d.getSeconds()) * 1000 - d.getMilliseconds();
  relogioTimer = setTimeout(pintarRelogio, ms + 15);
}

// ---------------------------------------------------------------------- Windows
function montarTarefas(p) {
  // Estilo Athena: cápsulas de vidro flutuando sobre a área de trabalho, a esfera no centro (Iniciar),
  // fixados à esquerda dela e os abertos à direita. Detalhes de HUD nos cantos.
  raiz.className = `ab al-${p.alinhamento}${p.rotulos ? ' rotulos' : ''}`;
  raiz.style.setProperty('--h', ALTURA_ATHENA[p.tamanho] + 'px');
  raiz.innerHTML = `
    <div class="ab-lado ab-esq">
      <div class="ab-cap ab-cap-busca">
        ${p.mostrar_busca
          ? `<button type="button" class="ab-busca" data-origem="iniciar-busca" aria-label="Perguntar ou buscar">${svg('busca')}<span>Perguntar ou buscar…</span><kbd>⊞</kbd></button>`
          : `<button type="button" class="ab-bt" data-origem="iniciar-busca" aria-label="Pesquisar">${svg('busca')}</button>`}
        <button type="button" class="ab-bt ab-visao" aria-label="Visão de tarefas" title="Visão de tarefas (Super+Tab)">${svg('todas-janelas')}</button>
      </div>
      <div class="ab-cap ab-cap-fix"><div class="apps" data-lista="barra" role="toolbar" aria-label="Apps fixados"></div></div>
    </div>
    <div class="ab-meio"><button type="button" class="ini ab-orbe" data-origem="iniciar" aria-label="Iniciar (Athena)"><span class="ab-aneis"><i></i><i></i></span>${esferaAthena(130)}</button></div>
    <div class="ab-lado ab-dir">
      <div class="ab-cap ab-cap-abertos vazia"><div class="apps-abertos" role="toolbar" aria-label="Apps abertos"></div></div>
      <div class="ab-cap ab-cap-bandeja">${htmlBandeja(false)}<button type="button" class="tb-area" aria-label="Mostrar a área de trabalho" title="Mostrar a área de trabalho"></button></div>
    </div>`;
  // no sistema de verdade a esfera é a Athena: abre o modo JARVIS (o menu fica na busca, no Super e no botão de apps)
  $('.ini', raiz).onclick = () => NO_HOST ? api('/api/os/shell/comando', { comando: 'jarvis_alternar' }) : abrirIniciar();
  $('[data-origem="iniciar-busca"]', raiz).onclick = () => abrirIniciar({ foco: 'busca' });
  $('.ab-visao', raiz).onclick = () => canal.enviar({ tipo: 'abrir', popup: 'visao_tarefas', origem: 'visao', dados: {}, lado: 'centro' });
  ligarBandeja($('.ab-cap-bandeja', raiz));
  ligarArea($('.tb-area', raiz));
  ligarApps($('.apps', raiz), 'barra');
  ligarApps($('.apps-abertos', raiz), 'barra', { semArrasto: true });
}
function ligarArea(el) {
  let t = 0, previa = false;
  el.addEventListener('pointerenter', () => { t = setTimeout(() => { previa = true; el.classList.add('previa'); acaoShell('mostrar_area_trabalho', 'previa'); }, 600); });
  el.addEventListener('pointerleave', () => { clearTimeout(t); if (previa) { previa = false; el.classList.remove('previa'); acaoShell('mostrar_area_trabalho', 'fim_previa'); } });
  el.addEventListener('click', () => { clearTimeout(t); previa = false; el.classList.remove('previa'); acaoShell('mostrar_area_trabalho'); });
}

// ---------------------------------------------------------------------- forma da janela
/**
 * Retângulos que a barra realmente ocupa (cápsulas, esfera, doca). O sistema usa isso como máscara (XShape) da janela:
 * fora deles o clique passa para o app de baixo e o vidro (desfoque do compositor) só aparece onde há barra.
 */
let ultimaForma = '', obsForma = null, quadroForma = 0;
/** Observa o tamanho das cápsulas (apps entrando e saindo mudam a largura): a máscara acompanha sozinha. */
function vigiarForma() {
  if (obsForma) obsForma.disconnect();
  obsForma = new ResizeObserver(() => { if (!quadroForma) quadroForma = requestAnimationFrame(() => { quadroForma = 0; informarForma(); }); });
  for (const el of raiz.querySelectorAll('.ab-cap, .ab-orbe, .dc-trilho')) obsForma.observe(el);
  // a luz que corre pela borda do vidro, seguindo o ponteiro (só com o vidro líquido)
  if (window.Movimento && document.documentElement.classList.contains('vidro')) {
    for (const el of raiz.querySelectorAll('.ab-cap, .dc-trilho, .topo-cap')) window.Movimento.brilho(el, { alcance: 90, tam: 120 });
  }
  obsForma.observe(raiz);
}
function informarForma() {
  const sel = PARTE === 'tarefas' ? '.ab-cap:not(.vazia), .ab-orbe' : PARTE === 'doca' ? '.dc-trilho' : '#raiz';
  const els = [...raiz.querySelectorAll(sel), ...(PARTE === 'topo' ? [raiz] : [])].filter(el => el.offsetParent !== null || el === raiz);
  const rets = els.map(el => {
    const r = el.getBoundingClientRect();
    const raio = el.classList.contains('ab-orbe') ? r.width / 2 : el.classList.contains('dc-trilho') ? 22 : parseFloat(getComputedStyle(el).borderTopLeftRadius) || 0;
    return { x: Math.round(r.left), y: Math.round(r.top), largura: Math.round(r.width), altura: Math.round(r.height), raio: Math.round(raio) };
  });
  const chave = JSON.stringify(rets);
  if (chave === ultimaForma) return;
  ultimaForma = chave;
  espelharFundo(els, rets);
  superficie({ acao: 'forma', parte: PARTE, retangulos: rets, escondida: raiz.classList.contains('escondida') });
}

/**
 * Sistema instalado: a barra é uma janela separada e não enxerga o que está atrás dela. Como as janelas dos apps não
 * entram embaixo da barra (struts), atrás dela sempre está o papel de parede: a página desenha o próprio papel de
 * parede alinhado com a tela e passa a lente nele (vidro líquido de verdade, sem depender do compositor).
 * Parâmetros: &fundo=<url do papel de parede>&x=&y= (onde a janela da barra está) &tw=&th= (tamanho da tela).
 */
let fundoAtual = params.get('fundo') || '';
/** O papel de parede mudou (Configurações, botão direito na área de trabalho, tema claro/escuro): a lente da barra
 *  troca de imagem sozinha, sem a página recarregar (a imagem nova é baixada e decodificada antes: nada pisca). */
async function seguirPapel(p) {
  if (!fundoAtual || !p || !p.papel_urls) return;
  const u = p.papel_urls[p.tema === 'escuro' ? 'escuro' : 'claro'];
  if (!u) return;
  const tw = +params.get('tw') || screen.width, th = +params.get('th') || screen.height;
  const px = Math.max(tw, th) * (window.__athenaEscala || window.devicePixelRatio || 1);
  const novo = px > 2100 ? u.g : u.m;
  if (!novo || novo === fundoAtual) return;
  try { const img = new Image(); img.src = novo; await img.decode(); } catch (_) {}
  fundoAtual = novo;
  ultimaForma = '';
  informarForma();
}
/** o vidro da barra puxa um pouco da cor do papel de parede que fica atrás dela */
function tingirComPapel(p) {
  const M = window.Movimento;
  if (!M || !M.tintaDoPapel || !p || !p.papel_urls) return;
  requestAnimationFrame(() => {
    const t = document.documentElement.dataset.tema === 'escuro' ? 'escuro' : 'claro';
    const u = p.papel_urls[t];
    const regiao = PARTE === 'topo' ? { x: 0, y: 0, w: 1, h: 0.08 } : { x: 0.15, y: 0.84, w: 0.7, h: 0.16 };
    M.tintaDoPapel(u && u.mini, regiao, [{ nome: '--lg-tom', k: t === 'escuro' ? 0.32 : 0.24 }, { nome: '--lg-gota', k: t === 'escuro' ? 0.25 : 0.16 }]);
  });
}
function espelharFundo(els, rets) {
  const fundo = fundoAtual;
  if (!fundo || !window.VidroLiquido || PARTE === 'topo') return;
  const ox = +params.get('x') || 0, oy = +params.get('y') || 0;
  const tela = { largura: +params.get('tw') || screen.width, altura: +params.get('th') || screen.height };
  els.forEach((el, i) => window.VidroLiquido.espelho(el, { url: fundo, tela, pos: { x: ox + rets[i].x, y: oy + rets[i].y }, raio: rets[i].raio, ...materialDaLente() }));
}
/** como a lente trata o papel de parede em cada material do vidro */
function materialDaLente() {
  const m = document.documentElement.dataset.material, escuro = document.documentElement.dataset.tema === 'escuro';
  if (m === 'fosco') return { lente: false, desfoque: 28, saturacao: 1.6, brilho: escuro ? 1.08 : 1.04 };
  if (m === 'cristal') return { lente: false, desfoque: 13, saturacao: 1.55, brilho: escuro ? 1.1 : 1.05 };
  return { desfoque: 2.4, saturacao: 1.85, brilho: 1.05 };
}

// ---------------------------------------------------------------------- macOS: barra de cima
function montarTopo(p) {
  raiz.className = 'topo';
  raiz.innerHTML = `
    <div class="tp-esq">
      <button type="button" class="ini ini-mac" data-origem="menu-athena" aria-label="Menu da Athena">${esferaAthena()}</button>
      <button type="button" class="tp-app" data-origem="menu-app" aria-label="Menu do app ativo"><b>Athena</b></button>
    </div>
    <div class="tp-dir">${htmlBandeja(true)}</div>`;
  $('.ini', raiz).onclick = (e) => abrirPopup('menu_athena', e.currentTarget, { lado: 'baixo', alinhar: 'inicio' });
  $('.tp-app', raiz).onclick = (e) => {
    const j = store.get('janelas').find(x => x.id === store.get('ativa'));
    const app = j ? (casarApp(store.get('apps'), j) || null) : null;
    abrirPopup('menu_app', e.currentTarget, { lado: 'baixo', alinhar: 'inicio', dados: { app_id: app ? app.id : null, janela_id: j ? j.id : null } });
  };
  ligarBandeja($('.tp-dir', raiz));
}
function pintarTopo() {
  const b = raiz.querySelector('.tp-app b');
  if (!b) return;
  const j = store.get('janelas').find(x => x.id === store.get('ativa') && !x.minimizada);
  const app = j ? casarApp(store.get('apps'), j) : null;
  const nome = j ? (app ? app.nome : j.nome) : 'Athena';
  if (b.textContent !== nome) b.textContent = nome;
}

// ---------------------------------------------------------------------- macOS: doca
function montarDoca(p) {
  raiz.className = `doca${p.doca_ampliar ? ' ampliar' : ''}${p.doca_ocultar ? ' ocultavel' : ''}`;
  raiz.style.setProperty('--ic', DOCA[p.tamanho] + 'px');
  raiz.innerHTML = `<div class="dc-trilho">
      <button type="button" class="dc-fixo dc-tudo" data-origem="iniciar" aria-label="Apps" title="Apps">${iconesCor() ? ladrilho('apps') : svg('app')}</button>
      <div class="apps" data-lista="barra"></div>
      <span class="dc-sep" aria-hidden="true"></span>
      <button type="button" class="dc-fixo dc-pasta" data-pasta="~/Downloads" aria-label="Downloads" title="Downloads">${iconesCor() ? ladrilho('downloads') : svg('instalar')}</button>
      <button type="button" class="dc-fixo dc-lixo" data-pasta="trash:///" aria-label="Lixeira" title="Lixeira">${iconesCor() ? ladrilho('lixeira') : svg('lixeira')}</button>
    </div>`;
  $('.dc-tudo', raiz).onclick = () => abrirIniciar({ vista: 'todos' });   // como o Launchpad: abre direto na grade de apps
  for (const b of raiz.querySelectorAll('[data-pasta]')) b.onclick = () => api('/api/os/apps/abrir', { app_id: 'athena:arquivos', arquivos: [b.dataset.pasta] });
  for (const b of raiz.querySelectorAll('.dc-fixo')) {
    b.addEventListener('pointerenter', () => abrirPopup('rotulo', b, { dados: { texto: b.title }, semFoco: true, alternar: false }));
    b.addEventListener('pointerleave', () => canal.enviar({ tipo: 'fechar', popup: 'rotulo' }));
  }
  ligarApps($('.apps', raiz), 'doca');
  if (p.doca_ampliar) ligarAmpliacao();
  if (p.doca_ocultar) ligarOcultar();
}
function informarTamanhoDoca() {
  const t = raiz.querySelector('.dc-trilho');
  if (!t) return;
  const r = t.getBoundingClientRect();
  const ic = DOCA[store.get('prefs').tamanho];
  const folgaAlto = store.get('prefs').doca_ampliar ? Math.ceil(ic * 0.62) : 0;
  const largura = Math.ceil(r.width + 24), altura = Math.ceil(ic + 16 + 6 + folgaAlto);
  if (informarTamanhoDoca.ultimo === largura + 'x' + altura) return;
  informarTamanhoDoca.ultimo = largura + 'x' + altura;
  superficie({ acao: 'barra', parte: 'doca', largura, altura, faixa: ic + 16 + 12 });
}
// Ampliação: só transform (scale + translate), calculada num único rAF a partir do pointermove; nada de layout por quadro.
function ligarAmpliacao() {
  // ampliação da doca com molas (como no macOS): cada ícone tem uma mola de escala que persegue o alvo calculado em volta
  // do ponteiro — ao entrar os ícones crescem macios, ao sair voltam juntos, sem pulo. Só transform, um rAF por quadro.
  const trilho = $('.dc-trilho', raiz);
  const MV = window.Movimento;
  let px = null, centros = null, molas = [], ic = DOCA[store.get('prefs').tamanho];
  const SEGUE = [0.16, 0.96], SOLTA = [0.32, 0.82];
  const medir = () => {
    // os centros são medidos sem a ampliação (transform não muda o layout, mas o retângulo sim: tira a escala)
    const els = [...trilho.querySelectorAll('.app, .dc-fixo')];
    const salvos = els.map(el => el.style.transform);
    els.forEach(el => { el.style.transform = ''; });
    centros = els.map(el => { const r = el.getBoundingClientRect(); return [el, r.left + r.width / 2]; });
    els.forEach((el, k) => { el.style.transform = salvos[k]; });
    const velhas = molas;
    molas = centros.map(([el], k) => { const m = velhas.find(v => v.el === el) || Object.assign(new MV.Mola(1, SEGUE), { el }); return m; });
  };
  const alvos = () => {
    const R = ic * 2.5;
    molas.forEach((m, k) => {
      const cx = centros[k][1];
      m.alvo = px == null ? 1 : 1 + 0.6 * Math.exp(-(((cx - px) / (R / 1.6)) ** 2));
    });
  };
  const pintar = () => {
    const esc = molas.map(m => m.x);
    const extra = esc.map(s => (s - 1) * ic);
    let antes = 0;
    const desloc = esc.map((_, k) => { const v = antes + extra[k] / 2; antes += extra[k]; return v; });
    const meio = antes / 2;
    molas.forEach((m, k) => {
      const s = esc[k];
      m.el.style.transform = Math.abs(s - 1) < 0.001 ? '' : `translateX(${(desloc[k] - meio).toFixed(2)}px) translateY(${(-(s - 1) * ic / 2).toFixed(2)}px) scale(${s.toFixed(4)})`;
    });
  };
  const laco = MV ? MV.laco((dt) => {
    let mexendo = false;
    for (const m of molas) if (m.passo(dt)) mexendo = true;
    pintar();
    if (!mexendo && px == null) trilho.classList.remove('ampliando');
    return mexendo;
  }) : null;
  trilho.addEventListener('pointerenter', (e) => {
    if (arrasto.emAndamento() || !laco) return;
    medir(); molas.forEach(m => m.ajustar(SEGUE));
    trilho.classList.add('ampliando');
    px = e.clientX; alvos(); laco.acordar();
  });
  trilho.addEventListener('pointermove', (e) => { if (arrasto.emAndamento() || !centros || !laco) return; px = e.clientX; alvos(); laco.acordar(); });
  trilho.addEventListener('pointerleave', () => {
    if (!laco) return;
    px = null; molas.forEach(m => m.ajustar(SOLTA)); alvos(); laco.acordar();
  });
  ligarAmpliacao.remedir = () => { if (centros && laco) { medir(); alvos(); laco.acordar(); } };
}
let relogioOcultar = 0;
function ligarOcultar() {
  const agendar = () => { clearTimeout(relogioOcultar); relogioOcultar = setTimeout(() => { if (!raiz.matches(':hover') && !popupAberto) raiz.classList.add('escondida'); informarForma(); }, 1000); };
  raiz.addEventListener('pointerenter', mostrarDoca);
  raiz.addEventListener('pointerleave', agendar);
  agendar();
}
function mostrarDoca() {
  if (!raiz.classList.contains('doca')) return;
  if (raiz.classList.contains('escondida')) { raiz.classList.remove('escondida'); informarForma(); }
  if (store.get('prefs').doca_ocultar) { clearTimeout(relogioOcultar); relogioOcultar = setTimeout(() => { if (!raiz.matches(':hover') && !popupAberto) raiz.classList.add('escondida'); informarForma(); }, 1600); }
}

// ---------------------------------------------------------------------- apps (barra e doca)
const itensDesenhados = new Map();   // chave → elemento
function ligarApps(caixa, tipo, { semArrasto = false } = {}) {
  caixa.addEventListener('click', (e) => {
    const b = e.target.closest('.app'); if (!b) return;
    const item = itensAtuais().find(i => i.id === b.dataset.id); if (!item) return;
    const jid = b.dataset.janela;
    cliqueItem(item, e, jid ? item.janelas.filter(j => j.id === jid) : null);
  });
  caixa.addEventListener('auxclick', (e) => {
    if (e.button !== 1) return;
    const b = e.target.closest('.app'); if (!b) return;
    const item = itensAtuais().find(i => i.id === b.dataset.id); if (item) { e.preventDefault(); abrirApp(item, true); }
  });
  caixa.addEventListener('contextmenu', (e) => {
    const b = e.target.closest('.app');
    if (!b) return;
    e.preventDefault(); e.stopPropagation();
    clearTimeout(relogioHover);
    abrirPopup('contexto_app', b, { dados: { app_id: b.dataset.id, janela_id: b.dataset.janela || null, estilo: tipo === 'doca' ? 'mac' : 'athena' }, alternar: false });
  });
  caixa.addEventListener('pointerover', (e) => {
    const b = e.target.closest('.app'); if (!b || b.contains(e.relatedTarget)) return;
    const item = itensAtuais().find(i => i.id === b.dataset.id);
    if (!item) return;
    if (tipo === 'doca') { if (!arrasto.emAndamento()) abrirPopup('rotulo', b, { dados: { texto: item.app.nome }, semFoco: true, alternar: false }); if (item.aberto) aoEntrarApp(b, item); }
    else aoEntrarApp(b, item);
  });
  caixa.addEventListener('pointerout', (e) => {
    const b = e.target.closest('.app'); if (!b || b.contains(e.relatedTarget)) return;
    if (tipo === 'doca') canal.enviar({ tipo: 'fechar', popup: 'rotulo' });
    aoSairApp();
  });
  const rotulos = tipo === 'barra' && store.get('prefs').rotulos;
  if (semArrasto) return;
  arrasto = rotulos ? { emAndamento: () => false } : (() => {
    const d = ativarArrasto(caixa, {
      seletor: '.app', eixo: 'x',
      podeTirar: (el) => el.classList.contains('fixado'),
      foraLado: PARTE === 'topo' ? 'baixo' : 'cima', foraLimite: 60,
      aoComecar: () => { clearTimeout(relogioHover); canal.enviar({ tipo: 'fechar', popup: 'lista_janelas' }); canal.enviar({ tipo: 'fechar', popup: 'rotulo' }); },
      aoSoltar: soltarApp, aoTirar: (id) => fixar(id, false),
      aoTerminar: () => atualizar(),   // o mapa de botões continua valendo: o arrasto só mudou a ordem no DOM
    });
    return { emAndamento: d.emAndamento, desligar: d };
  })();
}
async function soltarApp(id, indice, ids) {
  const fix = store.get('fixados').barra.filter(x => store.get('apps').some(a => a.id === x));
  const eraFixo = fix.includes(id);
  if (!eraFixo) {
    if (indice > fix.length) return false;            // continua aberto, sem fixar: volta ao lugar
    return fixar(id, true, indice);
  }
  const nova = ids.filter(x => fix.includes(x));
  const r = await api('/api/os/apps/ordem', { lista: 'barra', ids: nova });
  if (r.ok) store.set('fixados', { ...store.get('fixados'), barra: nova });
  return !!r.ok;
}
async function fixar(id, sim, posicao) {
  const r = await api('/api/os/apps/fixar', posicao == null ? { lista: 'barra', app_id: id, fixar: sim } : { lista: 'barra', app_id: id, fixar: sim, posicao });
  if (r.ok) {
    const l = store.get('fixados').barra.filter(x => x !== id);
    if (sim) l.splice(posicao == null ? l.length : posicao, 0, id);
    store.set('fixados', { ...store.get('fixados'), barra: l });
  }
  return !!r.ok;
}

/** Botões da barra: cria/atualiza/remove por chave (as transições de estado não reiniciam a cada evento). */
function pintarApps() {
  const caixa = raiz.querySelector('.apps');
  if (!caixa || arrasto.emAndamento()) return;
  const p = store.get('prefs');
  const rotulos = PARTE === 'tarefas' && p.rotulos;
  const abrindo = store.get('abrindo'), avisos = store.get('avisos');
  const itens = itensAtuais();
  // na doca os abertos não fixados vão depois do separador
  const lista = [];
  for (const it of itens) {
    if (rotulos && it.janelas.length) for (const j of it.janelas) lista.push({ chave: it.id + '#' + j.id, it, j });
    else lista.push({ chave: it.id, it, j: null });
  }
  const vivos = new Set(lista.map(x => x.chave));
  const saindo = [];
  for (const [k, el] of itensDesenhados) if (!vivos.has(k)) { saindo.push(el); itensDesenhados.delete(k); }
  const novos = [];
  const elementos = lista.map(({ chave, it, j }) => {
    let el = itensDesenhados.get(chave);
    if (!el) {
      el = document.createElement('button');
      el.type = 'button';
      el.className = 'app entrando';
      el.dataset.id = it.id;
      if (j) el.dataset.janela = j.id;
      el.dataset.origem = 'app:' + chave;
      el.innerHTML = `<span class="ap-cartao"></span><span class="ap-ic">${j ? iconeJanela(j, it.app.solto ? null : it.app) : iconeApp(it.app)}</span><span class="ap-anel"></span>${rotulos && j ? '<span class="ap-tit"></span>' : ''}<i class="ap-pilula"></i>`;
      itensDesenhados.set(chave, el);
      novos.push(el);
    }
    const ab = !!abrindo[it.id];
    el.classList.toggle('fixado', it.fixado);
    el.classList.toggle('aberto', j ? true : it.aberto);
    el.classList.toggle('ativo', j ? (j.id === store.get('ativa') && !j.minimizada) : it.ativo);
    el.classList.toggle('varias', !j && it.varias);
    el.classList.toggle('urgente', j ? !!j.urgente : it.urgente);
    el.classList.toggle('abrindo', ab);
    el.classList.toggle('quicando', ab && PARTE === 'doca');
    el.classList.toggle('min', j ? !!j.minimizada : it.tudoMinimizado);
    el.classList.toggle('falhou', !!avisos[it.id]);
    const n = it.janelas.length;
    const rot = `${it.app.nome}${n ? ` · ${n} ${n > 1 ? 'janelas' : 'janela'}` : ''}${ab ? (instalando.has(it.id) ? ' · instalando…' : ' · abrindo…') : ''}`;
    el.setAttribute('aria-label', j ? `${j.titulo} (${it.app.nome})` : rot);
    if (PARTE !== 'doca') el.title = j ? j.titulo : rot;
    if (rotulos && j) { const t = el.querySelector('.ap-tit'); if (t.textContent !== j.titulo) t.textContent = j.titulo; }
    return el;
  });
  if (PARTE === 'doca') elementos.forEach((el, i) => el.classList.toggle('primeiro-solto', i > 0 && !lista[i].it.fixado && lista[i - 1].it.fixado));
  // estilo Athena: fixados à esquerda da esfera, abertos não fixados à direita
  const caixaDir = raiz.querySelector('.apps-abertos');
  const destino = (x) => (caixaDir && !rotulos && !x.it.fixado) ? caixaDir : caixa;
  for (const el of saindo) { el.classList.add('saindo'); setTimeout(() => el.remove(), 200); }
  for (const cx of [caixa, caixaDir].filter(Boolean)) {
    const els = elementos.filter((_, i) => destino(lista[i]) === cx);
    const atual = [...cx.children].filter(e => e.classList.contains('app') && !e.classList.contains('saindo'));
    const mudou = atual.length !== els.length || atual.some((e, i) => e !== els[i]);
    if (!mudou) continue;
    flip(atual.filter(e => els.includes(e)), () => {
      const fim = [...cx.children].find(e => e.classList.contains('saindo')) || null;
      for (const el of els) cx.insertBefore(el, fim);
    });
  }
  for (const el of novos) requestAnimationFrame(() => requestAnimationFrame(() => el.classList.remove('entrando')));
  if (caixaDir) {
    const n = elementos.filter((_, i) => destino(lista[i]) === caixaDir).length;
    caixaDir.closest('.ab-cap').classList.toggle('vazia', !n);
  }
  requestAnimationFrame(informarForma);
  // separador da doca: depois do último fixado
  if (PARTE === 'doca') {
    const sep = raiz.querySelector('.dc-sep');
    sep.hidden = !elementos.length;
    requestAnimationFrame(informarTamanhoDoca);
    ligarAmpliacao.remedir && ligarAmpliacao.remedir();
  }
  marcarPressionado();
}

// ====================================================================== teclado
// Tab entra na barra; as setas andam entre os botões; Shift+F10 / tecla de menu abre o menu de contexto do botão focado.
function ligarTeclado() {
  document.addEventListener('keydown', (e) => {
    const alvo = document.activeElement;
    const botoes = [...raiz.querySelectorAll('button:not([hidden])')].filter(b => b.offsetParent !== null);
    const i = botoes.indexOf(alvo);
    if ((e.key === 'ArrowRight' || e.key === 'ArrowLeft') && i >= 0) {
      e.preventDefault();
      botoes[(i + (e.key === 'ArrowRight' ? 1 : -1) + botoes.length) % botoes.length].focus();
    } else if ((e.key === 'ContextMenu' || (e.shiftKey && e.key === 'F10')) && alvo && alvo.closest) {
      e.preventDefault();
      const r = alvo.getBoundingClientRect();
      alvo.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, clientX: r.left + r.width / 2, clientY: r.top + r.height / 2 }));
    } else if (PARTE === 'tarefas' && e.key.length === 1 && !e.ctrlKey && !e.altKey && !e.metaKey && /\S/.test(e.key)) {
      // digitar com a barra focada abre o menu já buscando
      e.preventDefault();
      abrirIniciar({ foco: 'busca', texto: e.key }, false);
    }
  });
  // clique direito na área vazia da barra (Windows)
  raiz.addEventListener('contextmenu', (e) => {
    if (e.target.closest('.app, .bj')) return;
    e.preventDefault();
    if (PARTE === 'tarefas') {
      const caixa = { x: e.clientX, y: e.clientY };
      canal.enviar({ tipo: 'abrir', popup: 'contexto_barra', origem: 'barra', dados: { parte: PARTE }, ancora: { ...pontoTela(caixa), largura: 1, altura: 1 }, lado: 'cima', alinhar: 'inicio' });
    }
  });
}
function pontoTela({ x, y }) {
  const r = retanguloTela(document.documentElement);
  return { x: Math.round(r.x + x), y: Math.round(r.y + y) };
}

// ====================================================================== atualização
let quadroAtualizar = 0;
function atualizar() {
  if (quadroAtualizar) return;
  quadroAtualizar = requestAnimationFrame(() => {
    quadroAtualizar = 0;
    pintarApps();
    pintarBandeja();
    if (PARTE === 'topo') pintarTopo();
  });
}
async function recarregarPrefsLocal() {
  const d = await api('/api/os/shell/prefs');
  if (d && d.ok !== false) { const { ok, ...p } = d; store.set('prefs', normalizarPrefs({ ...store.get('prefs'), ...p })); }
}

store.assinar(['apps', 'fixados', 'janelas', 'ativa', 'abrindo', 'avisos'], atualizar);
store.assinar('status', (d) => { if (d.status) aplicarAcento(d.status.acento); atualizar(); });
let temaAntes = null;
store.assinar('prefs', () => {
  // trocar o tema (claro/escuro) ou o estilo: fade cruzado (View Transitions) em vez de trocar de uma vez
  const p = store.get('prefs'), chave = p.tema + '|' + p.estilo;
  const trocou = temaAntes != null && temaAntes !== chave;
  temaAntes = chave;
  if (trocou && window.Movimento) window.Movimento.transicao(() => { montar(); pintarRelogio(); });
  else { montar(); pintarRelogio(); }
  seguirPapel(p);
  tingirComPapel(p);
});
window.addEventListener('resize', () => { publicarAncoras(); informarForma(); ligarAmpliacao.remedir && ligarAmpliacao.remedir(); });

ligarTeclado();
// apertar dá retorno físico: o ícone afunda um pouco e volta com mola (a esfera também, sem parar de girar)
if (window.Movimento) {
  window.Movimento.apertavel(raiz, '.ab-orbe', { alvo: '.ic.esfera', fator: 0.86 });
  window.Movimento.apertavel(raiz, '.ab-bt, .bj, .ab-busca', { alvo: 'svg, .ic', fator: 0.88 });
  window.Movimento.apertavel(raiz, '.app, .dc-fixo', { alvo: '.ap-ic, .ic', fator: 0.9 });
}
iniciarEstado().then(() => { montar(); pintarRelogio(); atualizar(); document.body.classList.add('pronta'); setTimeout(informarForma, 300); });
