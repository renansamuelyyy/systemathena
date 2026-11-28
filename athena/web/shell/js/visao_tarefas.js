// Athena Shell · visão de tarefas (Super+Tab): todas as janelas em grade, agrupadas por monitor quando houver mais de um.
// Clicar ativa; "×" fecha; setas e Enter funcionam; digitar filtra pelo título. Entrada em cascata (≤ 220 ms no total).

import { api } from './ponte.js';
import { store, casarApp, ordemDasJanelas } from './estado.js';
import { svg, esc, iconeJanela } from './icones.js';

export function montar(raiz, ctx) {
  raiz.classList.add('vt');
  const m = ctx.monitor();
  raiz.style.width = Math.max(320, m.largura - 16) + 'px';
  raiz.style.height = Math.max(240, m.altura - 16) + 'px';
  raiz.innerHTML = `
    <div class="vt-topo"><span class="rotulo-sec">Visão de tarefas</span>
      <label class="vt-filtro">${svg('busca')}<input type="text" placeholder="Digite para filtrar pelo título" aria-label="Filtrar janelas" spellcheck="false" autocomplete="off"></label>
      <span class="vt-dica">Enter abre · Delete fecha · Esc sai</span></div>
    <div class="vt-corpo"></div>`;
  const input = raiz.querySelector('input');
  const corpo = raiz.querySelector('.vt-corpo');
  let primeira = true;

  function pintar() {
    const f = input.value.trim().toLowerCase();
    const ordem = ordemDasJanelas();
    const js = [...(store.get('janelas') || [])].sort((a, b) => (ordem.get(a.id) || 0) - (ordem.get(b.id) || 0))
      .filter(j => !f || j.titulo.toLowerCase().includes(f) || (j.nome || '').toLowerCase().includes(f));
    const mons = store.get('monitores') || [];
    const grupos = mons.length > 1 ? mons.map(mm => [mm, js.filter(j => (j.monitor || 0) === mm.indice)]) : [[null, js]];
    const focado = document.activeElement && document.activeElement.dataset ? document.activeElement.dataset.id : null;
    let k = 0;
    corpo.innerHTML = js.length ? grupos.map(([mm, lista]) => lista.length ? `
      ${mm ? `<div class="rotulo-sec vt-mon">${esc(mm.nome || 'Monitor ' + (mm.indice + 1))}</div>` : ''}
      <div class="vt-grade">${lista.map(j => {
        const a = casarApp(store.get('apps'), j);
        const atraso = primeira ? Math.min(220, (k++) * 18) : 0;
        return `<div class="vt-cartao${j.id === store.get('ativa') && !j.minimizada ? ' ativa' : ''}${j.minimizada ? ' minimizada' : ''}" data-id="${esc(j.id)}" tabindex="-1" role="button" style="transition-delay:${atraso}ms">
          <div class="vt-mini">${j.miniatura_url ? `<img src="${esc(j.miniatura_url)}" alt="" draggable="false">` : iconeJanela(j, a, 'vt-ic-g')}${j.minimizada ? '<em>minimizada</em>' : ''}</div>
          <div class="vt-rod">${iconeJanela(j, a, 'vt-ic-p')}<span><b class="vt-tit"></b><small>${esc(a ? a.nome : j.nome)}</small></span>
          <button type="button" class="vt-x" aria-label="Fechar janela">${svg('fechar')}</button></div></div>`;
      }).join('')}</div>` : '').join('') : `<div class="vt-vazio">${f ? 'Nenhuma janela com esse título.' : 'Nenhuma janela aberta.'}</div>`;
    // títulos são texto do usuário: entram por textContent
    for (const c of corpo.querySelectorAll('.vt-cartao')) { const j = js.find(x => x.id === c.dataset.id); c.querySelector('.vt-tit').textContent = j.titulo; c.title = j.titulo; c.setAttribute('aria-label', j.titulo); }
    const cs = [...corpo.querySelectorAll('.vt-cartao')];
    const alvo = (focado && cs.find(c => c.dataset.id === focado)) || cs.find(c => c.classList.contains('ativa')) || cs[0];
    if (alvo) { alvo.tabIndex = 0; if (document.activeElement !== input) alvo.focus({ preventScroll: true }); }
    if (primeira) {
      corpo.classList.add('cascata');
      requestAnimationFrame(() => requestAnimationFrame(() => { corpo.classList.remove('cascata'); setTimeout(() => cs.forEach(c => c.style.transitionDelay = ''), 260); }));
      primeira = false;
    }
  }

  corpo.addEventListener('click', (e) => {
    const c = e.target.closest('.vt-cartao');
    if (!c) return;
    if (e.target.closest('.vt-x')) { e.stopPropagation(); c.classList.add('sai'); api('/api/os/ambiente/janela', { acao: 'fechar', id: c.dataset.id }); return; }
    ctx.fechar('acao');
    api('/api/os/ambiente/janela', { acao: 'ativar', id: c.dataset.id });
  });
  input.addEventListener('input', pintar);

  function tecla(e) {
    const cs = [...corpo.querySelectorAll('.vt-cartao')];
    const at = document.activeElement;
    const i = cs.indexOf(at);
    if (e.key === 'Escape' && input.value) { e.preventDefault(); input.value = ''; pintar(); return true; }
    if (['ArrowRight', 'ArrowLeft', 'ArrowDown', 'ArrowUp'].includes(e.key) && cs.length) {
      e.preventDefault();
      // quantas colunas tem a grade agora (lido uma vez, sem animação em andamento)
      const top0 = cs[0].offsetTop; let col = cs.findIndex(c => c.offsetTop !== top0); if (col < 0) col = cs.length;
      const passo = e.key === 'ArrowRight' ? 1 : e.key === 'ArrowLeft' ? -1 : e.key === 'ArrowDown' ? col : -col;
      const n = cs[Math.max(0, Math.min(cs.length - 1, (i < 0 ? 0 : i + passo)))];
      cs.forEach(c => c.tabIndex = -1); n.tabIndex = 0; n.focus();
      return true;
    }
    if (e.key === 'Enter' && at && at.classList.contains('vt-cartao')) { e.preventDefault(); at.click(); return true; }
    if (e.key === 'Enter' && at === input && cs[0]) { e.preventDefault(); cs[0].click(); return true; }
    if (e.key === 'Delete' && at && at.classList.contains('vt-cartao')) { e.preventDefault(); at.querySelector('.vt-x').click(); return true; }
    if (at !== input && e.key.length === 1 && !e.ctrlKey && !e.altKey && /\S/.test(e.key)) { e.preventDefault(); input.focus(); input.value += e.key; pintar(); return true; }
    if (e.key === 'Tab' && !e.shiftKey && at === input && cs[0]) { e.preventDefault(); (cs.find(c => c.tabIndex === 0) || cs[0]).focus(); return true; }
    return false;
  }

  const desligar = store.assinar(['janelas', 'ativa'], pintar);
  pintar();
  return { tecla, destruir: desligar, focar: () => (corpo.querySelector('.vt-cartao[tabindex="0"]') || input).focus({ preventScroll: true }) };
}
