// Athena Shell · Loja de apps: Navegar (em alta, novidades, busca e categorias), Instalado e Atualizações.
// Cada app numa linha: ícone, nome (id) e versão, resumo, de onde vem, tamanho e o botão de instalar/remover com progresso.

import { MODO_DEMO, api, aplicarAcento } from './ponte.js';
import { store, iniciarEstado } from './estado.js';
import { svg, esc, iconeApp, ladrilho, protegerImagens } from './icones.js';

document.documentElement.classList.toggle('demo', MODO_DEMO);
protegerImagens(document);
const raiz = document.getElementById('raiz');

const CATS = [
  ['escritorio', 'Escritório', 'office'], ['graficos', 'Gráficos', 'graphics'], ['internet', 'Internet', 'browser'],
  ['jogos', 'Jogos', 'game'], ['multimidia', 'Multimídia', 'video'], ['desenvolvimento', 'Desenvolvimento', 'code editor'],
  ['educacao', 'Educação', 'education'], ['utilitarios', 'Utilitários', 'utility'],
];
let aba = 'navegar', cat = null, busca = '', fonte = 'todas';
let lista = [], titulo = '', carregando = false;
const tarefas = new Map();   // "fonte:id" → {estado, progresso, texto, tipo}
const confirmando = new Map();

raiz.innerHTML = `
  <header class="lj-topo">
    <label class="lj-busca">${svg('busca')}<input type="text" placeholder="Buscar apps" aria-label="Buscar apps" spellcheck="false" autocomplete="off"></label>
    <nav class="lj-abas" role="tablist">
      <button type="button" role="tab" data-aba="navegar">${svg('loja')}Navegar</button>
      <button type="button" role="tab" data-aba="instalado">${svg('check')}Instalado</button>
      <button type="button" role="tab" data-aba="atualizacoes">${svg('reiniciar')}Atualizações<i class="lj-n" hidden></i></button>
    </nav>
    <span class="lj-fontes" role="group" aria-label="De onde">
      <button type="button" data-fonte="todas">Todas</button><button type="button" data-fonte="flathub">Flathub</button><button type="button" data-fonte="debian">Debian</button>
    </span>
  </header>
  <div class="lj-corpo">
    <aside class="lj-lado">
      <div class="lj-lado-tit rotulo-sec">Categorias</div>
      ${CATS.map(([k, n]) => `<button type="button" class="lj-cat" data-cat="${k}">${esc(n)}${svg('seta-dir')}</button>`).join('')}
    </aside>
    <main class="lj-lista" aria-live="polite"></main>
  </div>`;
const $ = (s) => raiz.querySelector(s);
const chave = (a) => `${a.fonte}:${a.id}`;
const FONTE_TXT = { flathub: 'Flathub', debian: 'Repositórios Debian', athena: 'Athena System', sistema: 'Sistema', baixado: 'Baixado', appimage: 'AppImage', flatpak: 'Flathub' };

// ------------------------------------------------------------------ carregar
async function carregar() {
  carregando = true; pintar();
  if (aba === 'navegar') {
    if (busca || cat) {
      const termo = busca || CATS.find(c => c[0] === cat)[2];
      const r = await api(`/api/os/loja/buscar?q=${encodeURIComponent(termo)}&fonte=${fonte}`);
      lista = r.ok ? r.apps || [] : [];
      titulo = busca ? `Resultados para “${busca}”` : CATS.find(c => c[0] === cat)[1];
    } else {
      const r = await api('/api/os/loja/vitrine');
      const v = r.ok ? r.vitrine || {} : {};
      lista = [...(v.popular || []).map(a => ({ ...a, _grupo: 'Em alta' })), ...(v.recentes || []).map(a => ({ ...a, _grupo: 'Novidades' }))];
      if (fonte === 'debian') lista = [];
      titulo = '';
    }
  } else if (aba === 'instalado') {
    const r = await api('/api/os/apps');
    lista = (r.ok ? r.apps : []).filter(a => a.origem !== 'athena').map(a => ({
      _local: a, fonte: a.origem === 'flatpak' ? 'flathub' : a.origem, id: a.id, nome: a.nome, resumo: a.descricao || a.nome_generico || '',
      icone_url: a.icone_url, instalado: true, removivel: a.removivel,
    })).sort((x, y) => x.nome.localeCompare(y.nome, 'pt-BR'));
    titulo = `${lista.length} apps instalados`;
  } else {
    const r = await api('/api/os/loja/atualizacoes');
    lista = (r.ok ? r.atualizacoes : []).map(u => ({ fonte: 'flathub', id: u.id, nome: u.nome || u.id.split('.').pop(), versao: u.versao, resumo: 'Versão nova disponível', instalado: true, _atualizar: true }));
    titulo = lista.length ? `${lista.length} ${lista.length > 1 ? 'atualizações' : 'atualização'}` : '';
    const n = $('.lj-n'); n.hidden = !lista.length; n.textContent = lista.length;
  }
  carregando = false; pintar();
}

// ------------------------------------------------------------------ desenhar
function botao(a) {
  const t = tarefas.get(chave(a));
  if (t && (t.estado === 'fila' || t.estado === 'rodando')) {
    return `<span class="lj-prog" title="${esc(t.texto || '')}"><i style="transform:scaleX(${Math.max(0.04, (t.progresso || 0) / 100)})"></i></span><small class="lj-prog-tx">${esc(t.estado === 'fila' ? 'Na fila' : (t.progresso || 0) + '%')}</small>`;
  }
  if (t && t.estado === 'erro') return `<button type="button" class="lj-acao erro" data-acao="instalar" title="${esc(t.texto || '')}">Tentar de novo</button>`;
  if (a._atualizar) return `<button type="button" class="lj-acao" data-acao="atualizar" aria-label="Atualizar ${esc(a.nome)}">${svg('reiniciar')}</button>`;
  if (a.instalado) {
    if (a._local && !a.removivel) return `<span class="lj-do-sistema">do sistema</span>`;
    const conf = confirmando.has(chave(a));
    return `<button type="button" class="lj-acao remover${conf ? ' confirmando' : ''}" data-acao="remover" aria-label="Remover ${esc(a.nome)}" title="${conf ? 'Clique de novo para remover' : 'Remover'}">${conf ? 'Remover?' : svg('lixeira')}</button>`;
  }
  return `<button type="button" class="lj-acao instalar" data-acao="instalar" aria-label="Instalar ${esc(a.nome)}">${svg('instalar')}</button>`;
}
function icone(a) {
  if (a._local) return iconeApp(a._local, 'lj-ic');
  if (a.icone_url) return `<span class="icq img lj-ic"><img src="${esc(a.icone_url)}" alt="" loading="lazy" decoding="async" draggable="false" data-reserva="app"></span>`;
  return `<span class="icq cor lj-ic">${ladrilho('app')}</span>`;
}
function tamanho(b) { return b ? (b > 1e9 ? (b / 1e9).toFixed(1).replace('.', ',') + ' GB' : Math.round(b / 1e6) + ' MB') : ''; }
function pintar() {
  for (const b of raiz.querySelectorAll('[data-aba]')) b.setAttribute('aria-selected', b.dataset.aba === aba);
  for (const b of raiz.querySelectorAll('[data-fonte]')) b.classList.toggle('on', b.dataset.fonte === fonte);
  for (const b of raiz.querySelectorAll('[data-cat]')) b.classList.toggle('on', b.dataset.cat === cat && aba === 'navegar');
  $('.lj-fontes').hidden = aba !== 'navegar';
  const main = $('.lj-lista');
  if (carregando && !lista.length) { main.innerHTML = '<div class="lj-vazio">Carregando…</div>'; return; }
  if (!lista.length) {
    main.innerHTML = `<div class="lj-vazio">${aba === 'atualizacoes' ? `${svg('check')}<b>Tudo em dia</b><span>Nenhuma atualização pendente.</span>` : aba === 'instalado' ? 'Nenhum app instalado por você ainda.' : busca ? `Nada encontrado para “${esc(busca)}”.` : 'A vitrine não carregou. Confira a internet.'}</div>`;
    return;
  }
  let h = titulo ? `<div class="lj-tit"><b>${esc(titulo)}</b>${aba === 'atualizacoes' ? '<button type="button" class="lj-tudo" data-acao="atualizar-tudo">Atualizar tudo</button>' : ''}</div>` : '';
  // agrupa (na vitrine: "Em alta" e "Novidades"), cada grupo num cartão
  const grupos = [];
  lista.forEach((a, i) => { const g = a._grupo || ''; if (!grupos.length || grupos[grupos.length - 1][0] !== g) grupos.push([g, []]); grupos[grupos.length - 1][1].push([a, i]); });
  for (const [g, itens] of grupos) {
    if (g) h += `<div class="lj-tit"><b>${esc(g)}</b></div>`;
    h += '<div class="lj-cartao">' + itens.map(([a, i]) => `<div class="lj-app" data-i="${i}">
      ${icone(a)}
      <div class="lj-tx">
        <div class="lj-nome"><b>${esc(a.nome)}</b><span class="lj-id">(${esc(a.id)})</span>${a.versao ? `<span class="lj-ver">${esc(a.versao)}</span>` : ''}${a.verificado ? `<span class="lj-verif" title="Desenvolvedor verificado">${svg('check')}</span>` : ''}</div>
        <p>${esc(a.resumo || '')}</p>
        <small>${esc([FONTE_TXT[a.fonte] || a.fonte, a.desenvolvedor].filter(Boolean).join(' · '))}</small>
      </div>
      <div class="lj-dir">${botao(a)}<small class="lj-tam">${esc(tamanho(a.tamanho))}</small></div>
    </div>`).join('') + '</div>';
  }
  main.innerHTML = h;
}

// ------------------------------------------------------------------ ações
async function acompanhar(k, tarefaId) {
  for (;;) {
    await new Promise(r => setTimeout(r, 700));
    const r = await api('/api/os/loja/tarefas');
    const t = (r.tarefas || []).find(x => x.id === tarefaId);
    if (!t) continue;
    tarefas.set(k, t);
    pintar();
    if (t.estado === 'ok' || t.estado === 'erro') break;
  }
  const t = tarefas.get(k);
  if (t.estado === 'ok') {
    tarefas.delete(k);
    const a = lista.find(x => chave(x) === k);
    if (a) { if (t.tipo === 'instalar') a.instalado = true; else if (t.tipo === 'remover') { a.instalado = false; if (aba === 'instalado') lista = lista.filter(x => x !== a); } else if (t.tipo === 'atualizar') lista = lista.filter(x => x !== a); }
    pintar();
  }
}
raiz.addEventListener('click', async (e) => {
  const ab = e.target.closest('[data-aba]');
  if (ab) { aba = ab.dataset.aba; cat = null; busca = ''; $('.lj-busca input').value = ''; lista = []; return carregar(); }
  const f = e.target.closest('[data-fonte]');
  if (f) { fonte = f.dataset.fonte; return carregar(); }
  const c = e.target.closest('[data-cat]');
  if (c) { aba = 'navegar'; cat = cat === c.dataset.cat ? null : c.dataset.cat; busca = ''; $('.lj-busca input').value = ''; return carregar(); }
  const b = e.target.closest('[data-acao]');
  if (!b) return;
  if (b.dataset.acao === 'atualizar-tudo') { const r = await api('/api/os/loja/atualizar', {}); if (r.ok) for (const a of lista) { tarefas.set(chave(a), { estado: 'fila', progresso: 0 }); } pintar(); if (r.ok) lista.forEach(a => acompanhar(chave(a), r.tarefa)); return; }
  const a = lista[+b.closest('.lj-app').dataset.i];
  const k = chave(a);
  if (b.dataset.acao === 'remover' && !confirmando.has(k)) {
    confirmando.set(k, setTimeout(() => { confirmando.delete(k); pintar(); }, 4000));
    return pintar();
  }
  if (confirmando.has(k)) { clearTimeout(confirmando.get(k)); confirmando.delete(k); }
  tarefas.set(k, { estado: 'fila', progresso: 0, texto: 'Na fila…' });
  pintar();
  let r;
  if (b.dataset.acao === 'remover' && a._local) r = await api('/api/os/apps/remover', { app_id: a.id });
  else if (b.dataset.acao === 'remover') r = await api('/api/os/loja/remover', { fonte: a.fonte, id: a.id });
  else if (b.dataset.acao === 'atualizar') r = await api('/api/os/loja/atualizar', { id: a.id });
  else r = await api('/api/os/loja/instalar', { fonte: a.fonte, id: a.id });
  if (!r.ok) { tarefas.set(k, { estado: 'erro', texto: r.erro || 'Não deu certo' }); return pintar(); }
  if (r.tarefa) acompanhar(k, r.tarefa);
  else { tarefas.delete(k); if (a._local) lista = lista.filter(x => x !== a); pintar(); }
});
let relBusca = 0;
$('.lj-busca input').addEventListener('input', (e) => {
  clearTimeout(relBusca);
  relBusca = setTimeout(() => { busca = e.target.value.trim(); aba = 'navegar'; cat = null; carregar(); }, 250);
});

const aplicarTema = (d) => { document.documentElement.dataset.tema = d.prefs.tema; document.documentElement.dataset.estilo = d.prefs.estilo; };
store.assinar('prefs', aplicarTema);
store.assinar('status', (d) => { if (d.status) aplicarAcento(d.status.acento); });
store.assinar('apps', () => { if (aba === 'instalado') carregar(); });
iniciarEstado().then(() => {
  aplicarTema(store.dados);
  carregar();
  api('/api/os/loja/atualizacoes').then(r => { const n = (r.atualizacoes || []).length; const el = $('.lj-n'); el.hidden = !n; el.textContent = n; });
  document.body.classList.add('pronta');
});
window.AthenaLoja = { get lista() { return lista; }, get aba() { return aba; } };
