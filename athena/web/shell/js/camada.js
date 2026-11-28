// Athena Shell · camada: a janela dos pop-ups. Fica invisível até alguém pedir um pop-up; então desenha o conteúdo,
// mede, pede ao sistema para posicionar a janela colada à âncora e anima a entrada. Fecha ao perder o foco, com Esc,
// ao escolher uma ação ou pelo comando "fechar".

import { MODO_DEMO, NO_HOST, canal, superficie, aplicarAcento } from './ponte.js';
import { store, iniciarEstado, aplicarVidro } from './estado.js';
import { esc, protegerImagens, definirIconesCor, definirEstiloIcones } from './icones.js';
import * as menuIniciar from './menu_iniciar.js';
import * as listaJanelas from './lista_janelas.js';
import * as menus from './menu_contexto.js';
import * as encaixe from './encaixe.js';
import * as visao from './visao_tarefas.js';
import * as calendario from './calendario.js';
import * as central from './central.js';
import * as alternador from './alternador.js';

document.documentElement.classList.toggle('demo', MODO_DEMO);
document.documentElement.classList.toggle('vidro', MODO_DEMO || NO_HOST || new URLSearchParams(location.search).get('vidro') === '1');
protegerImagens(document);

const palco = document.getElementById('palco');
const medidor = document.getElementById('medir');

// pequenos pop-ups sem módulo próprio
const rotulo = { montar(raiz, ctx) { raiz.classList.add('pp-rotulo'); raiz.textContent = ctx.dados.texto || ''; return {}; } };
const aviso = {
  montar(raiz, ctx) {
    raiz.classList.add('pp-aviso');
    raiz.innerHTML = `<i></i><span>${esc(ctx.dados.texto || '')}</span>`;
    const t = setTimeout(() => ctx.fechar('tempo'), 4000);
    return { destruir: () => clearTimeout(t) };
  },
};

export const POPUPS = {
  menu_iniciar: menuIniciar, lista_janelas: listaJanelas, encaixe, visao_tarefas: visao, calendario, central, alternador,
  contexto_app: menus.contextoApp, contexto_barra: menus.contextoBarra, menu_athena: menus.menuAthena, menu_app: menus.menuApp,
  energia: menus.menuEnergia, rotulo, aviso,
};

let atual = null;          // {popup, origem, el, inst, semFoco, pedido}
let seq = 0;
let ancoras = {};          // parte → {iniciar, central, calendario}: para os pedidos que vêm do teclado
let ponteiroDentro = false;

// ====================================================================== abrir / trocar / fechar
function monitor() {
  // no host, o monitor em px CSS (a página tem zoom = escala da Athena); fora dele, o que o motor de janelas diz
  const m = (NO_HOST && window.__athenaMonitores ? window.__athenaMonitores : (store.get('monitores') || []))[0];
  return m || { x: 0, y: 0, largura: screen.width, altura: screen.height, area_util: { x: 0, y: 0, largura: screen.width, altura: screen.height } };
}

/** Abre um pop-up. Se já há um aberto, troca o conteúdo com crossfade, sem fechar a janela. */
export async function abrir(pedido) {
  const mod = POPUPS[pedido.popup];
  if (!mod) { console.warn('[camada] pop-up desconhecido', pedido.popup); return; }
  // um pop-up "de passar o mouse" (lista de janelas, rótulo) nunca toma o lugar de um que o Senhor abriu clicando
  if (pedido.semFoco && atual && !atual.semFoco && !atual.saindo) return;
  const meu = ++seq;
  const m = monitor();
  const el = document.createElement('div');
  // a janela inteira (vidro + conteúdo) entra e sai pelo "compositor" (picom no sistema, a página-mãe na demonstração):
  // aqui dentro o pop-up não anima sozinho, senão o conteúdo escorregaria em cima do vidro parado
  el.className = 'pp';
  el.dataset.popup = pedido.popup;
  el.style.setProperty('--max-h', Math.max(200, (m.area_util || m).altura - 16) + 'px');
  el.style.setProperty('--max-w', Math.max(240, (m.area_util || m).largura - 16) + 'px');
  if (pedido.lado === 'baixo') el.classList.add('de-cima');
  if (pedido.lado === 'centro') el.classList.add('do-centro');
  medidor.appendChild(el);
  const ctx = criarCtx(pedido, el);
  let inst = {};
  try { inst = (mod.montar || mod.default)(el, ctx) || {}; } catch (e) { console.error('[camada] falha ao montar', pedido.popup, e); el.remove(); return; }
  if (inst.pronto) { try { await inst.pronto; } catch (_) { /* mostra o que tiver */ } }
  if (meu !== seq) { inst.destruir && inst.destruir(); el.remove(); return; }
  const r = el.getBoundingClientRect();
  const largura = Math.max(el.offsetWidth, Math.ceil(r.width)), altura = Math.max(el.offsetHeight, Math.ceil(r.height));   // offset*: sem a escala da animação de entrada
  const area = pedido.lado === 'centro' ? { x: m.x, y: m.y, largura: m.largura, altura: m.altura } : (m.area_util ? { ...m.area_util } : m);
  const tela = pedido.lado === 'centro' ? area : { x: m.x, y: m.y, largura: m.largura, altura: m.altura };
  const formaInicial = inst.forma ? inst.forma() : null;
  const pos = await superficie({ acao: 'abrir', tipo: pedido.popup, largura, altura, forma: formaInicial, ancora: pedido.ancora || null, lado: pedido.lado || 'cima', alinhar: pedido.alinhar || 'centro', sem_foco: !!pedido.semFoco, tela });
  if (meu !== seq) { inst.destruir && inst.destruir(); el.remove(); return; }
  if (saindoEl) { saindoEl.remove(); saindoEl = null; }
  const anterior = atual;
  atual = { popup: pedido.popup, origem: pedido.origem || pedido.popup, el, inst, semFoco: !!pedido.semFoco, pedido, largura, altura };
  palco.appendChild(el);
  if (window.Movimento && document.documentElement.classList.contains('vidro')) {
    window.Movimento.brilho(el, { alcance: 60, tam: 180 });
    if (!anterior) window.Movimento.brilho.varrer(el, { atraso: 140 });   // uma passada de luz quando o vidro aparece
  }
  document.body.classList.add('aberta');
  if (anterior) {
    anterior.el.classList.add('troca');
    anterior.inst.destruir && anterior.inst.destruir();
    setTimeout(() => anterior.el.remove(), 130);
    el.classList.add('troca-entra');
  }
  requestAnimationFrame(() => requestAnimationFrame(() => el.classList.remove('troca-entra')));
  if (!anterior && window.Movimento && inst.entrar) inst.entrar(window.Movimento);   // detalhes por dentro (cascata etc.)
  observar(el);
  ultimaForma = JSON.stringify(formaInicial);
  enviarForma();   // se algo mudou entre medir e mostrar (ex.: a fonte terminou de carregar), corrige o vidro
  canal.enviar({ tipo: 'aberto', popup: atual.popup, origem: atual.origem });
  if (!pedido.semFoco) {
    try { window.focus(); } catch (_) { /* demonstração */ }
    setTimeout(() => {
      if (atual && atual.el === el) {
        if (inst.focar) inst.focar();
        else { const f = el.querySelector('[autofocus], input, button:not([disabled]), [tabindex="0"]'); f && f.focus({ preventScroll: true }); }
      }
    }, 20);
  }
  return pos;
}

/** Fecha: o "compositor" anima a saída da janela inteira (encolhe e some); o conteúdo fica desenhado até ela sumir. */
let saindoEl = null;
export function fechar(motivo = 'acao') {
  if (!atual || atual.saindo) return;
  const a = atual;
  a.saindo = true;
  // (não mexe em "seq": fechar a lista de janelas não pode cancelar o Menu Iniciar que está abrindo no mesmo instante)
  a.el.classList.add('saindo');
  a.inst.destruir && a.inst.destruir();
  pararObservar();
  atual = null;
  document.body.classList.remove('aberta');
  ultimaForma = '';
  superficie({ acao: 'fechar' });
  if (saindoEl) saindoEl.remove();
  saindoEl = a.el;
  setTimeout(() => { if (saindoEl === a.el) { a.el.remove(); saindoEl = null; } }, 420);
  canal.enviar({ tipo: 'fechado', popup: a.popup, origem: a.origem, porFoco: motivo === 'foco' });
}

function criarCtx(pedido, el) {
  return {
    dados: pedido.dados || {},
    popup: pedido.popup,
    pedido,
    el,
    store,
    monitor,
    fechar: (motivo) => { if (atual && atual.el === el) fechar(motivo); },
    /** Troca este pop-up por outro (ex.: submenu "Energia" do Menu Iniciar), na mesma âncora. */
    trocar: (popup, dados = {}, extra = {}) => abrir({ ...pedido, ...extra, popup, dados: { ...pedido.dados, ...dados }, semFoco: false }),
    /** Reposiciona agora (o ResizeObserver já cuida das mudanças de tamanho). */
    ajustar: () => medirEAjustar(),
    /** As peças de vidro mudaram de tamanho/lugar (sem mudar o tamanho do pop-up): manda a forma de novo. */
    reformar: () => { if (atual && atual.el === el) enviarForma(); },
  };
}

// ====================================================================== mudança de tamanho com o pop-up aberto
let obs = null, quadroAjuste = 0;
function observar(el) {
  pararObservar();
  obs = new ResizeObserver(() => {
    if (quadroAjuste) return;
    quadroAjuste = requestAnimationFrame(() => { quadroAjuste = 0; medirEAjustar(); });
  });
  obs.observe(el);
}
function pararObservar() { if (obs) { obs.disconnect(); obs = null; } }
function medirEAjustar() {
  if (!atual || atual.saindo) return;
  const el = atual.el, r = el.getBoundingClientRect();
  const largura = Math.max(el.offsetWidth, Math.ceil(r.width)), altura = Math.max(el.offsetHeight, Math.ceil(r.height));
  if (largura === atual.largura && altura === atual.altura) return;
  atual.largura = largura; atual.altura = altura;
  superficie({ acao: 'ajustar', largura, altura });
  enviarForma();
}
/** Pop-ups feitos de peças soltas (a central): o vidro só embaixo das peças. Os outros: a janela inteira. */
let ultimaForma = '';
function enviarForma() {
  if (!atual) return;
  const rets = atual.inst.forma ? atual.inst.forma() : null;
  const chave = JSON.stringify(rets);
  if (chave === ultimaForma) return;
  ultimaForma = chave;
  superficie({ acao: 'forma', parte: 'camada', retangulos: rets });
}

// ====================================================================== pedidos: canal (barra), comandos (teclado)
canal.ouvir((m) => {
  if (!m || typeof m !== 'object') return;
  if (m.tipo === 'abrir') abrir(m);
  else if (m.tipo === 'fechar') {
    if (!atual) return;
    if (m.popup && atual.popup !== m.popup) return;
    if (m.seForaDoPonteiro && ponteiroDentro) return;
    fechar('pedido');
  } else if (m.tipo === 'ancoras') ancoras[m.parte] = m.ancoras;
});

function ancoraDe(chave) {
  const p = store.get('prefs');
  const partes = p.estilo === 'mac' ? ['topo', 'doca'] : ['tarefas'];
  for (const parte of partes) if (ancoras[parte] && ancoras[parte][chave]) return ancoras[parte][chave];
  for (const v of Object.values(ancoras)) if (v[chave]) return v[chave];
  const m = monitor();
  return { ancora: { x: m.x + m.largura / 2, y: m.y + m.altura, largura: 0, altura: 0 }, lado: 'cima', alinhar: 'centro' };
}
export function comando(c) {
  if (!c || !c.comando) return;
  const k = c.comando;
  if (k === 'fechar') { seq++; return fechar('pedido'); }   // o comando "fechar" também cancela um pop-up a caminho
  if (k === 'menu_iniciar' || k === 'menu_iniciar_busca') {
    if (atual && atual.popup === 'menu_iniciar' && k === 'menu_iniciar') return fechar('pedido');
    const a = ancoraDe('iniciar');
    return abrir({ popup: 'menu_iniciar', origem: 'iniciar', ...a, dados: k === 'menu_iniciar_busca' ? { foco: 'busca', texto: c.texto || '' } : {} });
  }
  if (k === 'central' || k === 'calendario') {
    if (atual && atual.popup === k) return fechar('pedido');
    return abrir({ popup: k, origem: k, ...ancoraDe(k), alinhar: 'fim' });
  }
  if (k === 'alternador' || k === 'alternador_voltar') {
    // Alt+Tab: abre já no próximo (ou no anterior, com Shift); com ele aberto, cada Alt+Tab anda um
    if (atual && atual.popup === 'alternador') return atual.inst.andar && atual.inst.andar(k === 'alternador' ? 1 : -1);
    return abrir({ popup: 'alternador', origem: 'alternador', lado: 'centro', dados: { passo: k === 'alternador' ? 1 : -1, alt: c.alt !== false } });
  }
  if (k === 'visao_tarefas') {
    if (atual && atual.popup === 'visao_tarefas') return fechar('pedido');
    return abrir({ popup: 'visao_tarefas', origem: 'visao', lado: 'centro', dados: {} });
  }
  if (k === 'encaixe') {
    const j = (store.get('janelas') || []).find(x => x.id === store.get('ativa') && !x.minimizada);
    if (!j) return;
    const e = NO_HOST ? (window.__athenaEscala || 1) : 1;   // janelas vêm em px da tela; a camada mede em px CSS
    return abrir({ popup: 'encaixe', origem: 'encaixe', dados: { janela_id: j.id }, ancora: { x: Math.round((j.x + j.largura / 2) / e), y: Math.round(j.y / e), largura: 0, altura: 0 }, lado: 'baixo', alinhar: 'centro' });
  }
}

// ====================================================================== foco, teclado, ponteiro
let relogioFoco = 0;
// no athena-shell a camada não é uma janela "de foco": quem avisa do clique fora é o próprio host (ele segura o teclado)
window.__athenaFora = () => { if (atual && !atual.semFoco) fechar('foco'); };
window.addEventListener('blur', () => {
  if (NO_HOST || !atual || atual.semFoco) return;
  clearTimeout(relogioFoco);
  // tolerância: um submenu ou a troca de pop-up pode tirar o foco por um instante
  relogioFoco = setTimeout(() => { if (atual && !atual.semFoco && !document.hasFocus()) fechar('foco'); }, 80);
});
window.addEventListener('focus', () => clearTimeout(relogioFoco));
document.addEventListener('keydown', (e) => {
  if (!atual) return;
  if (atual.inst.tecla && atual.inst.tecla(e)) return;
  if (e.key === 'Escape') { e.preventDefault(); fechar('esc'); }
});
document.addEventListener('keyup', (e) => { if (atual && atual.inst.soltou) atual.inst.soltou(e); });
document.addEventListener('pointerenter', () => { ponteiroDentro = true; }, true);
document.documentElement.addEventListener('pointerenter', () => { ponteiroDentro = true; });
document.documentElement.addEventListener('pointerleave', () => {
  ponteiroDentro = false;
  // pop-up de passar o mouse: sair dele fecha (com tolerância para voltar ao botão da barra)
  if (atual && atual.semFoco && atual.popup === 'lista_janelas') {
    const a = atual;
    setTimeout(() => { if (atual === a && !ponteiroDentro) fechar('ponteiro'); }, 300);
  }
});
document.addEventListener('contextmenu', (e) => { if (!e.target.closest('input, textarea')) e.preventDefault(); });

// ====================================================================== início
store.assinar('status', (d) => { if (d.status) aplicarAcento(d.status.acento); });
// estilo macOS: ícones coloridos e vidro claro nos pop-ups
const aplicarEstilo = (d) => { const p = d.prefs; const h = new Date().getHours(); definirEstiloIcones(p.icones, p.estilo, p.tema === 'auto' ? (h < 6 || h >= 18 ? 'escuro' : 'claro') : p.tema, getComputedStyle(document.documentElement).getPropertyValue('--accent').trim()); document.documentElement.dataset.estilo = p.estilo; document.documentElement.dataset.tema = p.tema; aplicarVidro(p); };
store.assinar('prefs', aplicarEstilo);
// o vidro dos pop-ups puxa um pouco da cor do papel de parede (a parte do meio da tela, onde eles abrem)
store.assinar('prefs', (d) => {
  const M = window.Movimento, p = d.prefs;
  if (!M || !M.tintaDoPapel || !p || !p.papel_urls) return;
  requestAnimationFrame(() => {
    const t = document.documentElement.dataset.tema === 'escuro' ? 'escuro' : 'claro';
    const u = p.papel_urls[t];
    M.tintaDoPapel(u && u.mini, { x: 0.2, y: 0.3, w: 0.6, h: 0.6 }, [{ nome: '--lg-pp', k: t === 'escuro' ? 0.28 : 0.16 }, { nome: '--lg-gota', k: t === 'escuro' ? 0.22 : 0.14 }]);
  });
});
aplicarEstilo(store.dados);
iniciarEstado({ aoComando: comando }).then(() => {
  canal.enviar({ tipo: 'pedir_ancoras' });
  document.body.classList.add('pronta');
});
window.AthenaCamada = { abrir, fechar, comando, get atual() { return atual ? { popup: atual.popup, origem: atual.origem, semFoco: atual.semFoco, el: atual.el } : null; } };
