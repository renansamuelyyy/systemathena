// Athena Shell · encaixe de janelas (Super+Z), como os layouts do Windows 11: 5 layouts em miniatura proporcional ao
// monitor; passar o mouse acende a zona, clicar encaixa. Depois do primeiro encaixe num layout de 2 a 4 zonas,
// o "assistente" oferece as outras janelas para preencher o espaço que sobrou, uma zona de cada vez.

import { api } from './ponte.js';
import { store, itensAtuais, casarApp } from './estado.js';
import { svg, esc, iconeJanela } from './icones.js';

export function montar(raiz, ctx) {
  raiz.classList.add('ec');
  const janela_id = ctx.dados.janela_id;
  let zonas = [], layouts = [], area = null, vivo = true;
  let assistente = null;   // {layout, livres:[ids], preenchidas:[{zona, janela}]}

  const jan = (id) => (store.get('janelas') || []).find(j => j.id === id);
  const app = (j) => casarApp(store.get('apps'), j);
  function pct(z) {
    return `left:${((z.x - area.x) / area.largura * 100).toFixed(2)}%;top:${((z.y - area.y) / area.altura * 100).toFixed(2)}%;width:${(z.largura / area.largura * 100).toFixed(2)}%;height:${(z.altura / area.altura * 100).toFixed(2)}%`;
  }
  const proporcao = () => area ? (area.altura / area.largura) : 0.56;

  function pintarEscolha() {
    const j = jan(janela_id);
    raiz.innerHTML = `
      <div class="ec-cab">${j ? iconeJanela(j, app(j), 'ec-ic') : ''}<span><span class="rotulo-sec">Encaixar janela</span><b class="ec-tit"></b></span></div>
      <div class="ec-layouts" role="listbox" aria-label="Layouts">
        ${layouts.map((l, li) => `<div class="ec-layout" style="--prop:${proporcao()}" title="${esc(l.rotulo || '')}" role="group" aria-label="${esc(l.rotulo || '')}">
          ${l.zonas.map((zid, zi) => { const z = zonas.find(o => o.id === zid); return z ? `<button type="button" class="ec-zona" data-layout="${li}" data-zona="${esc(zid)}" style="${pct(z)}" aria-label="${esc(z.rotulo)}" tabindex="${li === 0 && zi === 0 ? 0 : -1}"><i></i></button>` : ''; }).join('')}
        </div>`).join('')}
      </div>
      <div class="ec-extras">
        <button type="button" class="ec-extra" data-extra="maximizar">${svg('maximizar')}Maximizar</button>
        <button type="button" class="ec-extra" data-extra="centro">${svg('centralizar')}Centralizar</button>
      </div>`;
    raiz.querySelector('.ec-tit').textContent = j ? j.titulo : '';
  }

  function pintarAssistente() {
    const a = assistente;
    const l = a.layout;
    const proxima = a.livres[0];
    const usadas = new Set(a.preenchidas.map(p => p.janela));
    const outras = (store.get('janelas') || []).filter(j => !usadas.has(j.id));
    if (!proxima || !outras.length) { ctx.fechar('acao'); return; }
    raiz.innerHTML = `
      <div class="ec-cab"><span class="icq">${svg('encaixe')}</span><span><span class="rotulo-sec">Assistente de encaixe</span><b>Escolha a janela para o espaço restante</b></span></div>
      <div class="ec-ass">
        <div class="ec-layout grande" style="--prop:${proporcao()}">
          ${l.zonas.map(zid => { const z = zonas.find(o => o.id === zid); const p = a.preenchidas.find(x => x.zona === zid); const jj = p && jan(p.janela);
            return `<div class="ec-zona ${p ? 'cheia' : zid === proxima ? 'livre' : ''}" style="${pct(z)}">${jj ? `<span>${esc(jj.nome || jj.titulo)}</span>` : zid === proxima ? '<span>aqui</span>' : ''}</div>`; }).join('')}
        </div>
        <div class="ec-cartoes">
          ${outras.map((j, k) => `<button type="button" class="ec-cartao" data-id="${esc(j.id)}" tabindex="${k === 0 ? 0 : -1}">
            <span class="ec-mini">${j.miniatura_url ? `<img src="${esc(j.miniatura_url)}" alt="" draggable="false">` : iconeJanela(j, app(j), 'ec-ic-g')}</span>
            <span class="ec-c-tit"></span>${j.minimizada ? '<em>minimizada</em>' : ''}</button>`).join('')}
        </div>
      </div>`;
    raiz.querySelectorAll('.ec-cartao').forEach((b, k) => { b.querySelector('.ec-c-tit').textContent = outras[k].titulo; b.title = outras[k].titulo; });
    requestAnimationFrame(() => raiz.querySelector('.ec-cartao')?.focus());
  }

  async function encaixar(id, zona) {
    const r = await api('/api/os/ambiente/janela', { acao: 'encaixar', id, zona });
    return !!r.ok;
  }

  raiz.addEventListener('click', async (e) => {
    const z = e.target.closest('.ec-zona[data-zona]');
    if (z && !assistente) {
      const l = layouts[+z.dataset.layout];
      if (!(await encaixar(janela_id, z.dataset.zona)) || !vivo) return;
      if (l.zonas.length > 1 && (store.get('janelas') || []).length > 1) {
        assistente = { layout: l, livres: l.zonas.filter(x => x !== z.dataset.zona), preenchidas: [{ zona: z.dataset.zona, janela: janela_id }] };
        pintarAssistente();
      } else ctx.fechar('acao');
      return;
    }
    const x = e.target.closest('[data-extra]');
    if (x && !assistente) {
      if (x.dataset.extra === 'maximizar') await api('/api/os/ambiente/janela', { acao: 'maximizar', id: janela_id });
      else await encaixar(janela_id, 'centro');
      ctx.fechar('acao');
      return;
    }
    const c = e.target.closest('.ec-cartao');
    if (c && assistente) {
      const zona = assistente.livres.shift();
      await encaixar(c.dataset.id, zona);
      assistente.preenchidas.push({ zona, janela: c.dataset.id });
      if (!vivo) return;
      if (!assistente.livres.length) ctx.fechar('acao'); else pintarAssistente();
    }
  });

  function tecla(e) {
    const sel = assistente ? '.ec-cartao' : '.ec-zona[data-zona], .ec-extra';
    const els = [...raiz.querySelectorAll(sel)];
    const i = els.indexOf(document.activeElement);
    if (['ArrowRight', 'ArrowDown', 'ArrowLeft', 'ArrowUp'].includes(e.key)) {
      e.preventDefault();
      const n = els[(i + (e.key === 'ArrowRight' || e.key === 'ArrowDown' ? 1 : -1) + els.length) % els.length];
      els.forEach(x => x.tabIndex = -1);
      if (n) { n.tabIndex = 0; n.focus(); }
      return true;
    }
    return false;
  }

  const j0 = jan(janela_id);
  const m = (store.get('monitores') || [])[j0 ? j0.monitor || 0 : 0];
  area = m ? (m.area_util || m) : { x: 0, y: 0, largura: 1366, altura: 720 };
  const pronto = api(`/api/os/ambiente/zonas?monitor=${j0 ? j0.monitor || 0 : 0}`).then(d => {
    if (!vivo) return;
    zonas = d.ok ? d.zonas || [] : [];
    layouts = d.ok ? (d.layouts || []).slice(0, 5) : [];
    pintarEscolha();
  });
  raiz.innerHTML = '<div class="ec-carregando">Carregando layouts…</div>';
  const desligar = store.assinar('janelas', () => { if (assistente) pintarAssistente(); else if (!jan(janela_id)) ctx.fechar('vazio'); });
  return {
    pronto,
    focar: () => raiz.querySelector('.ec-zona[tabindex="0"], .ec-cartao')?.focus(),
    tecla,
    destruir: () => { vivo = false; desligar(); },
  };
}
