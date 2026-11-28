// Athena Shell · menus de contexto: um componente genérico (ícone, rótulo, atalho, separador, seções, submenus,
// itens desativados com motivo, itens de perigo, confirmação por segundo clique) e os menus prontos do shell.

import { api, acaoShell, canal } from './ponte.js';
import { store, itensAtuais, appPorId, recarregarApps, normalizarPrefs } from './estado.js';
import { svg, esc, iconeApp, iconeMime } from './icones.js';

// ====================================================================== componente genérico
/**
 * Desenha um menu em `raiz`. Item: {id, rotulo, icone?, iconeHtml?, atalho?, desativado?, motivo?, perigo?, marcado?,
 * radio?, submenu?: [itens], acao?: fn, confirmar?: "texto do 2º clique", fica?: bool (não fecha ao escolher)}.
 * Também: {separador: true} e {secao: "Título"}. Devolve {redesenhar(itens), focar(), tecla(e)}.
 */
export function montarMenu(raiz, itensIniciais, ctx, { titulo = null, tituloHtml = null } = {}) {
  raiz.classList.add('mn');
  let itens = itensIniciais;
  let sub = null;              // {painel, itemPai, itens}
  const confirmando = new Map(); // id → timeout

  const htmlItem = (it, k) => {
    if (it.separador) return '<div class="mn-sep" role="separator"></div>';
    if (it.secao) return `<div class="mn-secao rotulo-sec">${esc(it.secao)}</div>`;
    const conf = confirmando.has(it.id);
    const ic = it.iconeHtml || (it.icone ? svg(it.icone) : (it.marcado != null ? (it.marcado ? svg(it.radio ? 'check' : 'check') : '<span class="ic"></span>') : '<span class="ic"></span>'));
    return `<button type="button" class="mn-it${it.perigo ? ' perigo' : ''}${conf ? ' confirmando' : ''}${it.submenu ? ' tem-sub' : ''}${it.marcado ? ' marcado' : ''}" role="menuitem" data-k="${k}"
      ${it.desativado ? `aria-disabled="true" title="${esc(it.motivo || '')}"` : ''} ${it.submenu ? 'aria-haspopup="menu" aria-expanded="false"' : ''} tabindex="-1">
      <span class="mn-ic">${ic}</span><span class="mn-tx">${esc(conf ? it.confirmar : it.rotulo)}</span>
      ${it.atalho ? `<kbd>${esc(it.atalho)}</kbd>` : ''}${it.submenu ? svg('seta-dir', 'mn-seta') : ''}${conf ? '<i class="mn-conta"></i>' : ''}
    </button>`;
  };
  const desenharLista = (lista, el) => { el.innerHTML = lista.map(htmlItem).join(''); };

  raiz.innerHTML = `${tituloHtml || (titulo ? `<div class="mn-titulo">${esc(titulo)}</div>` : '')}<div class="mn-corpo"><div class="mn-lista" role="menu"></div></div>`;
  const corpo = raiz.querySelector('.mn-corpo');
  const listaEl = raiz.querySelector('.mn-lista');
  desenharLista(itens, listaEl);

  const botoes = (el) => [...el.querySelectorAll('.mn-it:not([aria-disabled])')];
  const itemDe = (b) => {
    const lista = b.closest('.mn-sub') ? sub.itens : itens;
    return lista[+b.dataset.k];
  };
  function abrirSub(b) {
    const it = itemDe(b);
    if (!it || !it.submenu) return;
    if (sub && sub.itemPai === b) return;
    fecharSub();
    const painel = document.createElement('div');
    painel.className = 'mn-sub mn-lista';
    painel.setAttribute('role', 'menu');
    desenharLista(it.submenu, painel);
    corpo.appendChild(painel);
    // alinha o submenu com o item que o abriu (transform: não mexe no layout do menu)
    const off = b.offsetTop - 4;
    painel.style.marginTop = Math.max(0, off) + 'px';
    b.setAttribute('aria-expanded', 'true');
    b.classList.add('sub-aberto');
    sub = { painel, itemPai: b, itens: it.submenu };
  }
  function fecharSub() {
    if (!sub) return;
    sub.painel.remove();
    sub.itemPai.setAttribute('aria-expanded', 'false');
    sub.itemPai.classList.remove('sub-aberto');
    sub = null;
  }
  async function escolher(b) {
    const it = itemDe(b);
    if (!it || it.desativado) return;
    if (it.submenu) { abrirSub(b); const p = botoes(sub.painel)[0]; p && p.focus(); return; }
    if (it.confirmar && !confirmando.has(it.id)) {
      // 1º clique: pede confirmação; o 2º em até 4 s executa
      confirmando.set(it.id, setTimeout(() => { confirmando.delete(it.id); redesenhar(itens); }, 4000));
      const foco = b.dataset.k;
      redesenhar(itens);
      const nb = (b.closest('.mn-sub') ? sub && sub.painel : listaEl)?.querySelector(`[data-k="${foco}"]`);
      nb && nb.focus();
      return;
    }
    if (confirmando.has(it.id)) { clearTimeout(confirmando.get(it.id)); confirmando.delete(it.id); }
    if (!it.fica) ctx.fechar('acao');
    try { await (it.acao && it.acao()); } catch (e) { console.error('[menu]', e); }
    if (it.fica) redesenhar(typeof it.depois === 'function' ? it.depois() : itens);
  }
  function redesenhar(novos) {
    itens = novos;
    const focado = document.activeElement && document.activeElement.dataset ? document.activeElement.dataset.k : null;
    const subAberto = sub ? +sub.itemPai.dataset.k : null;
    fecharSub();
    desenharLista(itens, listaEl);
    if (subAberto != null) { const b = listaEl.querySelector(`[data-k="${subAberto}"]`); if (b) abrirSub(b); }
    if (focado != null) { const b = listaEl.querySelector(`[data-k="${focado}"]`); b && b.focus({ preventScroll: true }); }
  }

  raiz.addEventListener('click', (e) => { const b = e.target.closest('.mn-it'); if (b) escolher(b); });
  // submenu abre ao parar o mouse no item (com uma pequena espera, para atravessar a diagonal sem fechar)
  let relogioSub = 0;
  raiz.addEventListener('pointerover', (e) => {
    const b = e.target.closest('.mn-it');
    if (!b) return;
    if (!b.matches(':focus')) b.focus({ preventScroll: true });
    if (b.closest('.mn-sub')) return;
    clearTimeout(relogioSub);
    relogioSub = setTimeout(() => { if (itemDe(b) && itemDe(b).submenu) abrirSub(b); else fecharSub(); }, 140);
  });

  function tecla(e) {
    const ativo = document.activeElement;
    const emSub = sub && sub.painel.contains(ativo);
    const lista = botoes(emSub ? sub.painel : listaEl);
    const i = lista.indexOf(ativo);
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault();
      const n = lista.length; if (!n) return true;
      lista[(i + (e.key === 'ArrowDown' ? 1 : -1) + n) % n].focus();
      return true;
    }
    if (e.key === 'Home' || e.key === 'End') { e.preventDefault(); (e.key === 'Home' ? lista[0] : lista[lista.length - 1])?.focus(); return true; }
    if (e.key === 'ArrowRight' && !emSub && ativo && ativo.classList.contains('tem-sub')) { e.preventDefault(); abrirSub(ativo); botoes(sub.painel)[0]?.focus(); return true; }
    if ((e.key === 'ArrowLeft' || e.key === 'Escape') && emSub) { e.preventDefault(); const pai = sub.itemPai; fecharSub(); pai.focus(); return true; }
    if ((e.key === 'Enter' || e.key === ' ') && ativo && ativo.classList.contains('mn-it')) { e.preventDefault(); escolher(ativo); return true; }
    return false;
  }
  return {
    redesenhar,
    focar: () => { const b = botoes(listaEl)[0]; b && b.focus({ preventScroll: true }); },
    tecla,
    destruir: () => { for (const t of confirmando.values()) clearTimeout(t); clearTimeout(relogioSub); },
  };
}

// ====================================================================== ações comuns
async function salvarPrefs(mudanca) {
  store.set('prefs', normalizarPrefs({ ...store.get('prefs'), ...mudanca }));
  const r = await api('/api/os/shell/prefs', mudanca);
  canal.enviar({ tipo: 'prefs' });
  return r;
}
async function fixar(lista, app_id, sim) {
  const r = await api('/api/os/apps/fixar', { lista, app_id, fixar: sim });
  if (r.ok) {
    const f = { ...store.get('fixados') };
    f[lista] = sim ? [...f[lista].filter(x => x !== app_id), app_id] : f[lista].filter(x => x !== app_id);
    store.set('fixados', f);
  }
  return r;
}
const abrirApp = (app_id, extra = {}) => api('/api/os/apps/abrir', { app_id, ...extra });
const janelaAcao = (acao, id) => api('/api/os/ambiente/janela', { acao, id });

export function itensEnergia() {
  return [
    { id: 'bloquear', rotulo: 'Bloquear', icone: 'bloquear', acao: () => acaoShell('bloquear') },
    { id: 'suspender', rotulo: 'Suspender', icone: 'suspender', acao: () => acaoShell('suspender') },
    { id: 'reiniciar', rotulo: 'Reiniciar', icone: 'reiniciar', confirmar: 'Clique de novo para reiniciar', acao: () => acaoShell('reiniciar') },
    { id: 'desligar', rotulo: 'Desligar', icone: 'desligar', perigo: true, confirmar: 'Clique de novo para desligar', acao: () => acaoShell('desligar') },
    { separador: true },
    { id: 'sair', rotulo: 'Sair', icone: 'sair', confirmar: 'Clique de novo para sair', acao: () => acaoShell('sair') },
  ];
}

// ====================================================================== menus prontos
/** Clique direito num app da barra ou da doca. */
export const contextoApp = {
  montar(raiz, ctx) {
    const { app_id, janela_id, estilo } = ctx.dados;
    const item = itensAtuais().find(i => i.id === app_id);
    const app = (item && item.app) || appPorId(app_id);
    if (!app) { raiz.textContent = 'App não encontrado'; return {}; }
    const mac = estilo === 'mac';
    const fix = store.get('fixados');
    const janelas = item ? (janela_id ? item.janelas.filter(j => j.id === janela_id) : item.janelas) : [];
    const montarItens = (recentes) => {
      const l = [];
      if (recentes && recentes.length) {
        l.push({ secao: 'Recentes' });
        for (const a of recentes.slice(0, 6)) l.push({ id: 'rec:' + a.caminho, rotulo: a.nome, iconeHtml: iconeMime(a.tipo_mime), acao: () => abrirApp(app.id, { arquivos: [a.caminho] }) });
        l.push({ separador: true });
      }
      for (const a of app.acoes || []) l.push({ id: 'acao:' + a.id, rotulo: a.nome, icone: /priv/i.test(a.id + a.nome) ? 'bloquear' : 'seta-dir', acao: () => abrirApp(app.id, { acao: a.id }) });
      if (!app.solto) l.push({ id: 'nova', rotulo: 'Nova janela', icone: 'nova-janela', atalho: 'Ctrl+clique', acao: () => abrirApp(app.id, { nova_janela: true }) });
      if (!app.solto) {
        l.push({ separador: true });
        const naBarra = fix.barra.includes(app.id), noMenu = fix.menu.includes(app.id);
        l.push(naBarra
          ? { id: 'desafixar-barra', rotulo: mac ? 'Remover da doca' : 'Desafixar da barra de tarefas', icone: 'desafixar', acao: () => fixar('barra', app.id, false) }
          : { id: 'fixar-barra', rotulo: mac ? 'Manter na doca' : 'Fixar na barra de tarefas', icone: 'fixar', acao: () => fixar('barra', app.id, true) });
        l.push(noMenu
          ? { id: 'desafixar-menu', rotulo: 'Desafixar do Iniciar', icone: 'desafixar', acao: () => fixar('menu', app.id, false) }
          : { id: 'fixar-menu', rotulo: 'Fixar no Iniciar', icone: 'fixar', acao: () => fixar('menu', app.id, true) });
      }
      if (janelas.length) {
        l.push({ separador: true });
        l.push(janelas.length === 1
          ? { id: 'fechar', rotulo: 'Fechar janela', icone: 'fechar', perigo: true, acao: () => janelaAcao('fechar', janelas[0].id) }
          : { id: 'fechar-todas', rotulo: `Fechar todas as janelas (${janelas.length})`, icone: 'fechar', perigo: true, acao: () => Promise.all(janelas.map(j => janelaAcao('fechar', j.id))) });
      }
      return l;
    };
    const tituloHtml = `<div class="mn-titulo com-ic">${iconeApp(app, 'mn-tit-ic')}<b>${esc(app.nome)}</b></div>`;
    const menu = montarMenu(raiz, montarItens(null), ctx, { tituloHtml });
    // "Recentes" chega depois, sem atrasar a abertura (a camada se ajusta pelo ResizeObserver)
    let vivo = true;
    if (!app.solto) {
      api(`/api/os/apps/arquivos-recentes?app_id=${encodeURIComponent(app.id)}&limite=6`).then(r => {
        if (vivo && r.ok && r.arquivos && r.arquivos.length) menu.redesenhar(montarItens(r.arquivos.filter(a => a.existe !== false)));
      });
    }
    return { ...menu, destruir: () => { vivo = false; menu.destruir(); } };
  },
};

/** Clique direito na área vazia da barra (Windows). */
export const contextoBarra = {
  montar(raiz, ctx) {
    const itens = () => {
      const p = store.get('prefs');
      const tam = (t, n) => ({ id: 'tam-' + t, rotulo: n, marcado: p.tamanho === t, radio: true, acao: () => salvarPrefs({ tamanho: t }) });
      const est = (e, n) => ({ id: 'est-' + e, rotulo: n, marcado: p.estilo === e, radio: true, acao: () => salvarPrefs({ estilo: e }) });
      return [
        { id: 'config', rotulo: 'Configurações da barra', icone: 'config', acao: () => acaoShell('abrir_config_pagina', 'barra') },
        { id: 'tarefas', rotulo: 'Gerenciador de tarefas', icone: 'tarefas', atalho: 'Ctrl+Shift+Esc', acao: () => acaoShell('abrir_tarefas') },
        { separador: true },
        { id: 'rotulos', rotulo: 'Mostrar rótulos', marcado: !!p.rotulos, acao: () => salvarPrefs({ rotulos: !p.rotulos }) },
        { id: 'tamanho', rotulo: 'Tamanho', icone: 'maximizar', submenu: [tam('p', 'Pequeno'), tam('m', 'Médio'), tam('g', 'Grande')] },
        { id: 'estilo', rotulo: 'Estilo', icone: 'encaixe', submenu: [est('athena', 'Athena (cápsulas e esfera)'), est('mac', 'macOS (barra em cima e doca)')] },
        { id: 'tema', rotulo: 'Tema', icone: 'sol', submenu: [
          { id: 'tema-claro', rotulo: 'Claro', marcado: p.tema !== 'escuro', radio: true, acao: () => salvarPrefs({ tema: 'claro' }) },
          { id: 'tema-escuro', rotulo: 'Escuro', marcado: p.tema === 'escuro', radio: true, acao: () => salvarPrefs({ tema: 'escuro' }) }] },
      ];
    };
    return montarMenu(raiz, itens(), ctx);
  },
};

/** macOS: menu da esfera (o "menu Apple"). */
export const menuAthena = {
  montar(raiz, ctx) {
    return montarMenu(raiz, [
      { id: 'sobre', rotulo: 'Sobre este computador', icone: 'info', acao: () => acaoShell('sobre') },
      { separador: true },
      { id: 'config', rotulo: 'Configurações…', icone: 'config', atalho: 'Super+I', acao: () => acaoShell('abrir_config') },
      { id: 'loja', rotulo: 'Loja de apps…', icone: 'loja', acao: () => acaoShell('abrir_loja') },
      { separador: true },
      { id: 'forcar', rotulo: 'Forçar encerrar…', icone: 'alerta', atalho: 'Ctrl+Alt+Esc', acao: () => acaoShell('forcar_encerrar') },
      { separador: true },
      ...itensEnergia(),
    ], ctx);
  },
};

/** macOS: menu do app ativo (nome em negrito na barra de cima). */
export const menuApp = {
  montar(raiz, ctx) {
    const { app_id, janela_id } = ctx.dados;
    const app = app_id ? appPorId(app_id) : null;
    if (!app && !janela_id) {
      return montarMenu(raiz, [
        { id: 'athena', rotulo: 'Falar com a Athena', icone: 'microfone', acao: () => acaoShell('abrir_athena') },
        { id: 'config', rotulo: 'Configurações', icone: 'config', acao: () => acaoShell('abrir_config') },
        { id: 'tudo', rotulo: 'Mostrar a área de trabalho', icone: 'mostrar-area', acao: () => acaoShell('mostrar_area_trabalho') },
      ], ctx, { titulo: 'Athena' });
    }
    const item = app ? itensAtuais().find(i => i.id === app.id) : null;
    const janelas = item ? item.janelas : [];
    const l = [];
    for (const a of (app && app.acoes) || []) l.push({ id: 'acao:' + a.id, rotulo: a.nome, icone: 'seta-dir', acao: () => abrirApp(app.id, { acao: a.id }) });
    if (app) l.push({ id: 'nova', rotulo: 'Nova janela', icone: 'nova-janela', atalho: 'Ctrl+N', acao: () => abrirApp(app.id, { nova_janela: true }) });
    l.push({ separador: true });
    l.push({ id: 'ocultar', rotulo: 'Ocultar', icone: 'minimizar', atalho: 'Super+H', acao: () => Promise.all((janelas.length ? janelas : [{ id: janela_id }]).map(j => janelaAcao('minimizar', j.id))) });
    if (janela_id) l.push({ id: 'max', rotulo: 'Maximizar / restaurar', icone: 'maximizar', acao: () => janelaAcao('alternar_maximizar', janela_id) });
    l.push({ separador: true });
    l.push({ id: 'fechar', rotulo: 'Fechar', icone: 'fechar', perigo: true, atalho: 'Alt+F4', acao: () => janelaAcao('fechar', janela_id || (janelas[0] && janelas[0].id)) });
    return montarMenu(raiz, l, ctx, { tituloHtml: app ? `<div class="mn-titulo com-ic">${iconeApp(app, 'mn-tit-ic')}<b>${esc(app.nome)}</b></div>` : null });
  },
};

/** Menu de energia sozinho (Super+X, ou quando outro componente quer só ele). */
export const menuEnergia = { montar(raiz, ctx) { return montarMenu(raiz, itensEnergia(), ctx); } };

export { salvarPrefs, fixar, recarregarApps };
