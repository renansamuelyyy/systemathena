// Athena Shell · lista de janelas de um app (ao passar o mouse no botão da barra ou da doca).
// Um cartão por janela (miniatura quando existir; senão o ícone grande), "×" para fechar, selo de minimizada.
// Atualiza ao vivo: janela fechada sai com animação; título novo aparece na hora.

import { api, canal } from './ponte.js';
import { store, itensAtuais } from './estado.js';
import { svg, esc, iconeJanela } from './icones.js';

export function montar(raiz, ctx) {
  const { app_id } = ctx.dados;
  raiz.classList.add('lj');
  const desenhados = new Map();

  function pintar() {
    const item = itensAtuais().find(i => i.id === app_id);
    const janelas = item ? item.janelas : [];
    if (!janelas.length) { ctx.fechar('vazio'); return; }
    const compacta = janelas.length > 6;
    raiz.classList.toggle('compacta', compacta);
    if (!raiz.firstElementChild) raiz.innerHTML = `<div class="lj-cab"><span class="lj-nome"></span><span class="lj-n rotulo-sec"></span></div><div class="lj-cartoes"></div>`;
    raiz.querySelector('.lj-nome').textContent = item.app.nome;
    raiz.querySelector('.lj-n').textContent = janelas.length > 1 ? `${janelas.length} janelas` : '';
    const caixa = raiz.querySelector('.lj-cartoes');
    const vivos = new Set(janelas.map(j => j.id));
    for (const [id, el] of desenhados) if (!vivos.has(id)) { desenhados.delete(id); el.classList.add('sai'); setTimeout(() => el.remove(), 180); }
    for (const j of janelas) {
      let el = desenhados.get(j.id);
      if (!el || el.dataset.modo !== String(compacta)) {
        if (el) el.remove();
        el = document.createElement('div');
        el.className = 'lj-cartao entra';
        el.dataset.id = j.id;
        el.dataset.modo = String(compacta);
        el.tabIndex = 0;
        el.setAttribute('role', 'button');
        el.innerHTML = compacta
          ? `${iconeJanela(j, item.app.solto ? null : item.app, 'lj-ic-p')}<span class="lj-tit"></span><em class="lj-min">minimizada</em><button type="button" class="lj-x" aria-label="Fechar janela">${svg('fechar')}</button>`
          : `<div class="lj-mini">${j.miniatura_url ? `<img src="${esc(j.miniatura_url)}" alt="" decoding="async" draggable="false">` : iconeJanela(j, item.app.solto ? null : item.app, 'lj-ic-g')}</div>
             <div class="lj-rod">${iconeJanela(j, item.app.solto ? null : item.app, 'lj-ic-p')}<span class="lj-tit"></span><button type="button" class="lj-x" aria-label="Fechar janela">${svg('fechar')}</button></div><em class="lj-min">minimizada</em>`;
        caixa.appendChild(el);
        desenhados.set(j.id, el);
        requestAnimationFrame(() => requestAnimationFrame(() => el.classList.remove('entra')));
      }
      const t = el.querySelector('.lj-tit');
      if (t.textContent !== j.titulo) { t.textContent = j.titulo; el.title = j.titulo; }
      el.classList.toggle('ativa', j.id === store.get('ativa') && !j.minimizada);
      el.classList.toggle('minimizada', !!j.minimizada);
      el.classList.toggle('urgente', !!j.urgente);
      el.setAttribute('aria-label', `${j.titulo}${j.minimizada ? ' (minimizada)' : ''}`);
      caixa.appendChild(el);   // mantém a ordem estável da barra
    }
  }

  raiz.addEventListener('click', async (e) => {
    const c = e.target.closest('.lj-cartao');
    if (!c) return;
    if (e.target.closest('.lj-x')) { e.stopPropagation(); await api('/api/os/ambiente/janela', { acao: 'fechar', id: c.dataset.id }); return; }
    ctx.fechar('acao');
    api('/api/os/ambiente/janela', { acao: 'ativar', id: c.dataset.id });
  });
  raiz.addEventListener('auxclick', (e) => { const c = e.target.closest('.lj-cartao'); if (c && e.button === 1) { e.preventDefault(); api('/api/os/ambiente/janela', { acao: 'fechar', id: c.dataset.id }); } });
  // "espiar": o sistema pode destacar a janela enquanto o mouse está no cartão
  raiz.addEventListener('pointerover', (e) => { const c = e.target.closest('.lj-cartao'); if (c && !c.contains(e.relatedTarget)) canal.enviar({ tipo: 'destacar', id: c.dataset.id }); });
  raiz.addEventListener('pointerleave', () => canal.enviar({ tipo: 'destacar', id: null }));
  raiz.addEventListener('keydown', (e) => { const c = e.target.closest('.lj-cartao'); if (c && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); c.click(); } if (c && e.key === 'Delete') api('/api/os/ambiente/janela', { acao: 'fechar', id: c.dataset.id }); });

  const desligar = store.assinar(['janelas', 'ativa', 'apps'], pintar);
  pintar();
  return {
    destruir: () => { desligar(); canal.enviar({ tipo: 'destacar', id: null }); },
    tecla: (e) => {
      const cs = [...raiz.querySelectorAll('.lj-cartao')];
      const i = cs.indexOf(document.activeElement);
      if (e.key === 'ArrowRight' || e.key === 'ArrowDown') { e.preventDefault(); cs[(i + 1) % cs.length]?.focus(); return true; }
      if (e.key === 'ArrowLeft' || e.key === 'ArrowUp') { e.preventDefault(); cs[(i - 1 + cs.length) % cs.length]?.focus(); return true; }
      return false;
    },
  };
}
