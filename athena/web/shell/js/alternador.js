// Athena Shell · alternador de janelas (Alt+Tab), em vidro líquido: uma cápsula com os ícones das janelas abertas,
// da mais recente para a mais antiga. A escolhida ganha uma "gota" de vidro por trás e o nome embaixo.
// Alt+Tab anda para a frente, Alt+Shift+Tab para trás; soltar o Alt (ou Enter, ou clique) vai para a janela; Esc cancela.

import { api } from './ponte.js';
import { store, casarApp } from './estado.js';
import { iconeJanela, esc } from './icones.js';

export function montar(raiz, ctx) {
  raiz.classList.add('alt', 'lg', 'lg-aro');
  raiz.tabIndex = -1;
  const lista = [...(store.get('janelas') || [])].sort((a, b) => {
    // a ativa primeiro; depois as de cima da pilha; minimizadas por último
    const at = store.get('ativa');
    if (a.id === at) return -1; if (b.id === at) return 1;
    if (!!a.minimizada !== !!b.minimizada) return a.minimizada ? 1 : -1;
    return (b.empilhamento || 0) - (a.empilhamento || 0);
  });
  if (!lista.length) { raiz.innerHTML = `<div class="alt-vazio">Nenhuma janela aberta</div>`; setTimeout(() => ctx.fechar('vazio'), 900); return {}; }
  const apps = store.get('apps') || [];
  raiz.innerHTML = `<div class="alt-lista" role="listbox" aria-label="Janelas abertas">${lista.map((j, i) => {
    const app = casarApp(apps, j);
    const nome = (app && app.nome) || j.titulo;
    return `<button type="button" class="alt-it${j.minimizada ? ' min' : ''}" role="option" data-i="${i}" data-id="${esc(j.id)}" aria-label="${esc(nome)}: ${esc(j.titulo)}" title="${esc(j.titulo)}">${iconeJanela(j, app, 'alt-icq')}<span class="alt-nome">${esc(nome)}</span></button>`;
  }).join('')}<span class="alt-gota" aria-hidden="true"><i></i></span></div>`;
  const itens = [...raiz.querySelectorAll('.alt-it')];
  // uma gota só, que escorrega de um app para o outro com mola e estica no caminho (como o vidro líquido do macOS)
  const gota = raiz.querySelector('.alt-gota'), gotaI = gota.querySelector('i');
  let sel = -1;
  const marcar = (i) => {
    const antes = sel;
    sel = (i + itens.length) % itens.length;
    itens.forEach((b, k) => { b.classList.toggle('on', k === sel); b.setAttribute('aria-selected', String(k === sel)); });
    const x = itens[sel].offsetLeft;
    if (antes < 0) { gota.style.transition = 'none'; gota.style.transform = `translateX(${x}px)`; void gota.offsetWidth; gota.style.transition = ''; return; }
    gota.style.transform = `translateX(${x}px)`;
    const MV = window.Movimento, salto = Math.abs(sel - antes);
    if (MV && salto) MV.animar(gotaI, [{ transform: 'scale(1, 1)' }, { transform: `scale(${1 + Math.min(0.22, 0.1 * salto)}, .93)`, offset: 0.35 }, { transform: 'scale(1, 1)' }], { mola: 'suave' });
  };
  marcar(lista.length > 1 ? (ctx.dados.passo === -1 ? lista.length - 1 : 1) : 0);
  const ir = () => {
    const j = lista[sel]; if (!j) return;
    ctx.fechar('acao');
    api('/api/os/ambiente/janela', { acao: 'ativar', id: j.id });
  };
  raiz.addEventListener('click', (e) => { const b = e.target.closest('.alt-it'); if (b) { marcar(+b.dataset.i); ir(); } });
  raiz.addEventListener('pointermove', (e) => { const b = e.target.closest('.alt-it'); if (b && +b.dataset.i !== sel) marcar(+b.dataset.i); });
  const comAlt = ctx.dados.alt !== false;
  return {
    andar: (passo) => marcar(sel + passo),
    focar: () => raiz.focus(),
    tecla: (e) => {
      if (e.key === 'Tab') { e.preventDefault(); marcar(sel + (e.shiftKey ? -1 : 1)); return true; }
      if (e.key === 'ArrowRight' || e.key === 'ArrowDown') { e.preventDefault(); marcar(sel + 1); return true; }
      if (e.key === 'ArrowLeft' || e.key === 'ArrowUp') { e.preventDefault(); marcar(sel - 1); return true; }
      if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); ir(); return true; }
      return false;
    },
    // soltar o Alt confirma (só quando foi aberto pelo atalho, com o Alt apertado)
    soltou: (e) => { if (comAlt && (e.key === 'Alt' || e.key === 'AltGraph' || e.key === 'Meta')) ir(); },
  };
}
