// Athena Shell · Menu Iniciar: busca ao vivo (apps, configurações e "Perguntar à Athena"), fixados em grade com páginas
// e reordenação por arrasto, baixados prontos para instalar, recomendados, "Todos os apps" com índice de letras,
// rodapé com usuário e energia. Teclado completo.

import { api, acaoShell } from './ponte.js';
import { store, normalizar, nomeBonito, TIPO_TXT, haQuanto, appPorId, itensAtuais } from './estado.js';
import { svg, esc, iconeApp, iconeMime } from './icones.js';
import { ativarArrasto } from './arrastar.js';
import { montarMenu, itensEnergia, fixar } from './menu_contexto.js';

const POR_PAGINA = 18, COLUNAS = 6;

// Termos (sem acento) → página das Configurações. A busca também casa prefixos ("blu" → Bluetooth).
export const SINONIMOS = [
  [['wifi', 'wi-fi', 'internet', 'rede', 'conexao', 'roteador'], 'rede', 'Wi-Fi e rede'],
  [['som', 'volume', 'audio', 'alto-falante', 'caixa de som', 'microfone', 'fone'], 'som', 'Som'],
  [['tela', 'brilho', 'monitor', 'resolucao', 'tamanho', 'zoom', 'escala', 'letra grande'], 'tela', 'Tela e tamanho'],
  [['bluetooth', 'parear'], 'bluetooth', 'Bluetooth'],
  [['atualizar', 'atualizacao', 'atualizacoes', 'update', 'versao'], 'atualizacoes', 'Atualizações do sistema'],
  [['papel de parede', 'wallpaper', 'plano de fundo', 'fundo de tela', 'fundo'], 'papel', 'Papel de parede'],
  [['tema', 'cor', 'aparencia', 'acento', 'escuro'], 'aparencia', 'Aparência'],
  [['mouse', 'cursor', 'ponteiro', 'setinha', 'touchpad'], 'mouse', 'Mouse e cursor'],
  [['senha', 'seguranca', 'bloqueio', 'bloquear tela'], 'seguranca', 'Segurança e senha'],
  [['data', 'hora', 'relogio', 'fuso', 'horario'], 'data-hora', 'Data e hora'],
  [['barra', 'barra de tarefas', 'doca', 'dock', 'menu iniciar'], 'barra', 'Barra de tarefas'],
  [['teclado', 'idioma', 'layout', 'abnt'], 'teclado', 'Teclado e idioma'],
  [['energia', 'bateria', 'suspender', 'economia'], 'energia', 'Energia e bateria'],
  [['vpn', 'privacidade', 'anonimo', 'tor'], 'privacidade', 'Privacidade e VPN'],
  [['notificacao', 'notificacoes', 'nao perturbe', 'avisos'], 'notificacoes', 'Notificações'],
  [['apps', 'programas', 'desinstalar', 'aplicativos', 'padrao', 'abrir com'], 'apps', 'Apps e programas'],
  [['impressora', 'imprimir', 'scanner'], 'impressoras', 'Impressoras'],
  [['voz', 'athena', 'assistente', 'falar'], 'voz', 'Voz da Athena'],
  [['armazenamento', 'disco', 'espaco', 'memoria', 'ssd', 'pendrive'], 'armazenamento', 'Armazenamento'],
  [['usuario', 'conta', 'nome', 'foto de perfil'], 'conta', 'Sua conta'],
  [['sobre', 'informacoes', 'versao do sistema'], 'sobre', 'Sobre este sistema'],
];
// Categorias do lançador. As do sistema vêm do .desktop (XDG); as embutidas da Athena, deste mapa.
export const CATEGORIAS = [
  ['todos', 'Todos os aplicativos'], ['escritorio', 'Escritório'], ['graficos', 'Gráficos'], ['internet', 'Internet'],
  ['jogos', 'Jogos'], ['multimidia', 'Multimídia'], ['desenvolvimento', 'Desenvolvimento'], ['educacao', 'Educação'],
  ['sistema', 'Sistema'], ['utilitarios', 'Utilitários'],
];
const XDG = [
  [/^(Office|Spreadsheet|WordProcessor|Presentation|Calendar|ContactManagement|Finance)$/, 'escritorio'],
  [/^(Graphics|Photography|2DGraphics|3DGraphics|RasterGraphics|VectorGraphics|Viewer|Scanning)$/, 'graficos'],
  [/^(Network|WebBrowser|Email|Chat|InstantMessaging|IRCClient|FileTransfer|P2P|RemoteAccess|News|Feed)$/, 'internet'],
  [/^(Game|ActionGame|AdventureGame|ArcadeGame|BoardGame|CardGame|LogicGame|StrategyGame|Emulator)$/, 'jogos'],
  [/^(AudioVideo|Audio|Video|Player|Recorder|Music|Midi|Mixer|TV|DiscBurning)$/, 'multimidia'],
  [/^(Development|IDE|Debugger|WebDevelopment|RevisionControl|GUIDesigner)$/, 'desenvolvimento'],
  [/^(Education|Science|Math|Astronomy|Languages|Geography)$/, 'educacao'],
  [/^(System|Settings|Monitor|PackageManager|HardwareSettings|Security|TerminalEmulator|Filesystem|DesktopSettings)$/, 'sistema'],
  [/^(Utility|Accessories|FileManager|TextEditor|Archiving|Compression|Calculator|Clock|Core)$/, 'utilitarios'],
];
const EMBUTIDOS = { navegador: 'internet', tor: 'internet', arquivos: 'utilitarios', terminal: 'sistema', codigo: 'desenvolvimento', notas: 'utilitarios', fotos: 'graficos', som: 'multimidia', musica: 'multimidia', loja: 'sistema', config: 'sistema' };
/** Categoria do lançador para um app (a primeira que casar; sem nenhuma, "utilitarios"). */
export function categoriaDe(app) {
  if (app.origem === 'athena') return EMBUTIDOS[app.icone_chave] || 'utilitarios';
  for (const c of app.categorias || []) for (const [re, k] of XDG) if (re.test(c)) return k;
  return 'utilitarios';
}

// Informações do sistema que a busca mostra (o valor vem de /api/os/shell/sistema)
export const INFOS = [
  [['sobre', 'sistema', 'versao', 'athena system', 'info'], 'Sobre este sistema', (s) => `${s.nome || 'Athena System'} ${s.versao || ''}`.trim()],
  [['memoria', 'ram'], 'Memória', (s) => s.ram_total ? `${s.ram_total} · ${s.ram_livre} livre` : ''],
  [['disco', 'armazenamento', 'espaco', 'ssd', 'hd'], 'Armazenamento', (s) => s.disco_total ? `${s.disco_livre} livres de ${s.disco_total}` : ''],
  [['processador', 'cpu'], 'Processador', (s) => s.cpu || ''],
  [['placa', 'video', 'gpu', 'grafico'], 'Placa de vídeo', (s) => s.gpu || ''],
  [['kernel', 'linux', 'debian'], 'Kernel e base', (s) => [s.kernel, s.base].filter(Boolean).join(' · ')],
  [['ip', 'endereco', 'rede local'], 'Endereço IP', (s) => s.ip || ''],
  [['resolucao', 'monitor', 'tela'], 'Tela', (s) => s.resolucao || ''],
  [['tempo ligado', 'uptime', 'ligado ha'], 'Tempo ligado', (s) => s.uptime || ''],
];
const casaTermo = (t, termo) => t === termo || (t.length >= 3 && termo.startsWith(t)) || t.startsWith(termo + ' ') || t.includes(' ' + termo);
export function infosPara(texto) {
  const t = normalizar(texto);
  if (t.length < 2) return [];
  return INFOS.filter(([termos]) => termos.some(termo => casaTermo(t, termo)));
}
/** Todas as páginas das Configurações que combinam com o texto (sem repetir). */
export function configuracoesPara(texto) {
  const t = normalizar(texto);
  if (t.length < 2) return [];
  const r = [];
  for (const [termos, pagina, rotulo] of SINONIMOS) if (termos.some(termo => casaTermo(t, termo)) && !r.some(x => x.pagina === pagina)) r.push({ pagina, rotulo });
  if (/^(sobre|sist|vers|info)/.test(t) && !r.some(x => x.pagina === 'sobre')) r.unshift({ pagina: 'sobre', rotulo: 'Sobre este sistema' });
  return r;
}
export function configuracaoPara(texto) {
  const t = normalizar(texto);
  if (t.length < 2) return null;
  for (const [termos, pagina, rotulo] of SINONIMOS) {
    for (const termo of termos) {
      if (t === termo || termo.startsWith(t) && t.length >= 3 || t.startsWith(termo + ' ') || t.includes(' ' + termo)) return { pagina, rotulo };
    }
  }
  return null;
}

export function montar(raiz, ctx) {
  const tam = store.get('prefs').tamanho;
  raiz.classList.add('mi', 'tam-' + tam);
  raiz.innerHTML = `
    <div class="mi-topo">
      <label class="mi-busca">${svg('busca')}<input type="text" spellcheck="false" autocomplete="off" placeholder="Pesquisar apps, configurações ou perguntar à Athena" aria-label="Pesquisar"></label>
      <div class="mi-filtros" role="tablist" aria-label="Filtrar a busca" hidden>
        <button type="button" class="mi-filtro on" data-f="tudo" role="tab" aria-selected="true">${svg('busca')}<span>Tudo</span></button>
        <button type="button" class="mi-filtro" data-f="apps" role="tab" aria-selected="false">${svg('app')}<span>Apps</span></button>
        <button type="button" class="mi-filtro" data-f="ajustes" role="tab" aria-selected="false">${svg('config')}<span>Ajustes</span></button>
        <button type="button" class="mi-filtro" data-f="athena" role="tab" aria-selected="false">${svg('athena')}<span>Athena</span></button>
      </div>
    </div>
    <div class="mi-meio">
      <section class="mi-vista mi-inicio" aria-label="Início">
        <div class="mi-cab"><span class="rotulo-sec">Fixados</span><button type="button" class="mi-link" data-vai="todos">Todos os apps ${svg('seta-dir')}</button></div>
        <div class="mi-paginas"><div class="mi-trilho"></div></div>
        <div class="mi-pontos" role="tablist" aria-label="Páginas"></div>
        <div class="mi-bloco mi-bx-bloco" hidden><div class="mi-cab"><span class="rotulo-sec">Baixados · prontos para instalar</span></div><div class="mi-baixados"></div></div>
        <div class="mi-bloco"><div class="mi-cab"><span class="rotulo-sec">Recomendados</span></div><div class="mi-recs"></div></div>
      </section>
      <section class="mi-vista mi-todos" hidden aria-label="Todos os apps">
        <div class="mi-cab mi-cab-todos"><button type="button" class="mi-link volta" data-vai="inicio">${svg('seta-esq')} Voltar</button><span class="rotulo-sec">Aplicativos</span><span class="mi-conta"></span></div>
        <div class="mi-cats" role="tablist" aria-label="Categorias"></div>
        <div class="mi-grade mi-grade-todos" role="grid" aria-label="Todos os apps"></div>
      </section>
      <section class="mi-vista mi-resultados" hidden aria-label="Resultados"></section>
    </div>
    <div class="mi-rodape">
      <div class="mi-usuario"><span class="mi-avatar"></span><b class="mi-nome"></b></div>
      <div class="mi-rod-dir">
        <button type="button" class="mi-rbtn" data-r="config" aria-label="Configurações" title="Configurações">${svg('config')}</button>
        <button type="button" class="mi-rbtn" data-r="energia" aria-label="Energia" title="Energia">${svg('energia')}</button>
      </div>
    </div>
    <div class="mi-flyout" hidden></div>`;
  const $ = (s) => raiz.querySelector(s);
  const input = $('input');
  const meio = $('.mi-meio');
  const vistas = { inicio: $('.mi-inicio'), todos: $('.mi-todos'), resultados: $('.mi-resultados') };
  let vista = 'inicio', pagina = 0, arrastos = [], vivo = true;
  let baixados = [];
  const instalando = new Map();   // caminho → {estado, progresso, texto, erro}

  // ------------------------------------------------------------------ vistas
  function irPara(v) {
    if (v === vista) return;
    const de = vista;
    for (const [k, el] of Object.entries(vistas)) el.hidden = k !== v;
    vista = v;
    meio.scrollTop = 0;
    if (v === 'todos') pintarTodos();
    // troca de vista com mola: "Todos os apps" chega da direita, o Início volta da esquerda; os ícones em cascata
    const MV = window.Movimento;
    if (MV && v !== 'resultados') {
      const dx = v === 'todos' ? 28 : de === 'todos' ? -28 : 0;
      MV.animar(vistas[v], [{ transform: `translateX(${dx}px) scale(${dx ? 1 : .985})`, opacity: 0 }, { transform: 'none', opacity: 1 }], { mola: 'viva' });
      MV.escalonar([...vistas[v].querySelectorAll('.mi-app, .mi-cat')].slice(0, 30), [{ transform: 'translateY(10px) scale(.92)', opacity: 0.25 }, { transform: 'none', opacity: 1 }], { mola: 'viva', passo: 9, max: 160 });
    } else if (MV) MV.animar(vistas[v], [{ opacity: 0 }, { opacity: 1 }], { mola: 'rapida' });
  }
  raiz.addEventListener('click', (e) => {
    const vai = e.target.closest('[data-vai]');
    if (vai) { irPara(vai.dataset.vai); if (vai.dataset.vai === 'todos') setTimeout(() => raiz.querySelector('.mi-grade-todos .mi-app')?.focus(), 30); }
  });

  // ------------------------------------------------------------------ abrir apps
  async function abrir(app_id, nova = false, extra = {}) {
    ctx.fechar('acao');
    await api('/api/os/apps/abrir', { app_id, ...(nova ? { nova_janela: true } : {}), ...extra });
  }

  // ------------------------------------------------------------------ fixados (grade com páginas)
  function fixadosMenu() {
    const apps = store.get('apps');
    return store.get('fixados').menu.map(id => apps.find(a => a.id === id)).filter(Boolean);
  }
  function htmlApp(a, cls = 'mi-app') {
    return `<button type="button" class="${cls}" data-id="${esc(a.id)}" tabindex="-1" title="${esc(a.descricao || a.nome)}">${iconeApp(a, 'mi-ic')}<span class="mi-app-nome">${esc(a.nome)}</span>${a.novo ? '<em class="mi-novo">novo</em>' : ''}</button>`;
  }
  function pintarFixados() {
    if (arrastos.some(d => d.emAndamento())) return;
    const lista = fixadosMenu();
    const paginas = Math.max(1, Math.ceil(lista.length / POR_PAGINA));
    pagina = Math.min(pagina, paginas - 1);
    const trilho = $('.mi-trilho');
    let foco = document.activeElement && document.activeElement.closest('.mi-trilho') ? document.activeElement.dataset.id : null;
    trilho.innerHTML = Array.from({ length: paginas }, (_, p) => `<div class="mi-grade" data-pag="${p}" role="grid" aria-label="Fixados, página ${p + 1}">${lista.slice(p * POR_PAGINA, (p + 1) * POR_PAGINA).map(a => htmlApp(a)).join('')}</div>`).join('');
    if (!lista.length) trilho.innerHTML = '<div class="mi-vazio">Nada fixado ainda. Clique com o botão direito num app em "Todos os apps" e escolha "Fixar no Iniciar".</div>';
    trilho.style.transform = `translateX(${-pagina * 100}%)`;
    const pontos = $('.mi-pontos');
    pontos.hidden = paginas < 2;
    pontos.innerHTML = Array.from({ length: paginas }, (_, p) => `<button type="button" role="tab" aria-selected="${p === pagina}" aria-label="Página ${p + 1}" data-pag="${p}"></button>`).join('');
    const grade = trilho.querySelector(`.mi-grade[data-pag="${pagina}"]`);
    const alvo = (foco && grade && grade.querySelector(`[data-id="${CSS.escape(foco)}"]`)) || (grade && grade.querySelector('.mi-app'));
    if (alvo) alvo.tabIndex = 0;
    if (foco && alvo) alvo.focus({ preventScroll: true });
    ligarArrasto();
  }
  function irPagina(p, focar = false) {
    const total = $('.mi-trilho').children.length;
    pagina = Math.max(0, Math.min(total - 1, p));
    $('.mi-trilho').style.transform = `translateX(${-pagina * 100}%)`;
    $('.mi-pontos').querySelectorAll('button').forEach((b, i) => b.setAttribute('aria-selected', i === pagina));
    for (const b of raiz.querySelectorAll('.mi-trilho .mi-app')) b.tabIndex = -1;
    const pri = raiz.querySelector(`.mi-grade[data-pag="${pagina}"] .mi-app`);
    if (pri) { pri.tabIndex = 0; if (focar) pri.focus({ preventScroll: true }); }
  }
  $('.mi-pontos').addEventListener('click', (e) => { const b = e.target.closest('[data-pag]'); if (b) irPagina(+b.dataset.pag); });
  // roda do mouse sobre a grade troca de página (se houver mais de uma)
  $('.mi-paginas').addEventListener('wheel', (e) => {
    if ($('.mi-trilho').children.length < 2 || Math.abs(e.deltaY) < 20) return;
    const agora = performance.now();
    if (agora - (irPagina.ultima || 0) < 350) return;
    irPagina.ultima = agora;
    e.preventDefault();
    irPagina(pagina + (e.deltaY > 0 ? 1 : -1));
  }, { passive: false });
  function ligarArrasto() {
    arrastos.forEach(d => d());
    arrastos = [...raiz.querySelectorAll('.mi-grade')].map(grade => ativarArrasto(grade, {
      seletor: '.mi-app', eixo: 'grade',
      aoSoltar: async (id, _idx, idsPagina) => {
        const todos = store.get('fixados').menu.filter(x => appPorId(x));
        const p = +grade.dataset.pag;
        const nova = [...todos.slice(0, p * POR_PAGINA), ...idsPagina, ...todos.slice(p * POR_PAGINA + idsPagina.length)];
        const r = await api('/api/os/apps/ordem', { lista: 'menu', ids: nova });
        if (r.ok) store.set('fixados', { ...store.get('fixados'), menu: nova });
        return !!r.ok;
      },
      aoTerminar: () => pintarFixados(),
    }));
  }

  // ------------------------------------------------------------------ baixados prontos para instalar
  function pintarBaixados() {
    const bloco = $('.mi-bx-bloco');
    const lista = baixados.slice(0, 4);
    for (const c of instalando.keys()) if (!lista.some(b => b.caminho === c)) lista.push({ caminho: c, nome_sugerido: c.split('/').pop(), tipo: '' });
    bloco.hidden = !lista.length;
    $('.mi-baixados').innerHTML = lista.map(b => {
      const st = instalando.get(b.caminho);
      const nome = nomeBonito(b.nome_sugerido);
      const tor = /tor browser/i.test(nome);
      const tam = b.tamanho ? ` · ${(b.tamanho / 1e6).toFixed(0)} MB` : '';
      const pe = !st ? `<button type="button" class="mi-bx-btn" data-instalar="${esc(b.caminho)}">${svg('instalar')}Instalar</button>`
        : st.estado === 'rodando' ? `<span class="mi-bx-barra" role="progressbar" aria-valuenow="${st.progresso}" aria-valuemin="0" aria-valuemax="100"><i style="transform:scaleX(${Math.max(.03, st.progresso / 100)})"></i></span>`
        : st.estado === 'ok' ? `<span class="mi-bx-ok">${svg('check')}Instalado</span>`
        : `<button type="button" class="mi-bx-btn erro" data-instalar="${esc(b.caminho)}">Tentar de novo</button>`;
      return `<div class="mi-bx ${st ? st.estado : ''}" data-caminho="${esc(b.caminho)}">
        <span class="icq ${tor ? 'tor' : ''}">${svg(tor ? 'tor' : 'instalar')}</span>
        <div class="mi-bx-tx"><b>${esc(nome)}</b><small>${esc(st ? (st.estado === 'erro' ? st.texto : st.texto || '') : (TIPO_TXT[b.tipo] || b.tipo) + tam)}</small></div>${pe}</div>`;
    }).join('');
  }
  async function instalar(caminho) {
    const st = instalando.get(caminho);
    if (st && st.estado === 'rodando') return;
    instalando.set(caminho, { estado: 'rodando', progresso: 2, texto: 'Começando…' });
    pintarBaixados();
    const r = await api('/api/os/apps/instalar', { caminho });
    if (!r.ok) { instalando.set(caminho, { estado: 'erro', texto: r.erro || 'Não consegui começar' }); return pintarBaixados(); }
    const vigia = setInterval(async () => {
      if (!vivo) return clearInterval(vigia);
      const j = await api('/api/os/apps/instalacao/' + encodeURIComponent(r.job));
      if (!j || j.ok === false) return;
      instalando.set(caminho, { estado: j.estado, progresso: j.progresso || 0, texto: j.texto || '' });
      if (j.estado !== 'rodando') {
        clearInterval(vigia);
        if (j.estado === 'ok') {
          const d = await api('/api/os/apps/instalaveis');
          if (d.ok) baixados = d.apps || [];
          setTimeout(() => { if (!vivo) return; const el = raiz.querySelector(`.mi-bx[data-caminho="${CSS.escape(caminho)}"]`); if (el) el.classList.add('sai'); setTimeout(() => { instalando.delete(caminho); vivo && pintarBaixados(); }, 220); }, 2500);
        }
      }
      pintarBaixados();
    }, 600);
  }
  $('.mi-baixados').addEventListener('click', (e) => { const b = e.target.closest('[data-instalar]'); if (b) instalar(b.dataset.instalar); });

  // ------------------------------------------------------------------ recomendados
  let recomendados = [];
  function pintarRecs() {
    const apps = store.get('apps');
    const vistos = new Set();
    const lista = [];
    for (const r of [...store.get('recentes')].reverse()) {
      const a = apps.find(x => x.id === r.app_id);
      if (a && !vistos.has(a.id)) { vistos.add(a.id); lista.push([a, haQuanto(r.quando)]); }
    }
    for (const id of recomendados) { const a = apps.find(x => x.id === id); if (a && !vistos.has(a.id)) { vistos.add(a.id); lista.push([a, a.novo ? 'Novo' : (a.nome_generico || 'Sugestão')]); } }
    for (const a of apps) if (a.novo && !vistos.has(a.id)) { vistos.add(a.id); lista.push([a, 'Novo']); }
    $('.mi-recs').innerHTML = lista.slice(0, 6).map(([a, sub]) => `<button type="button" class="mi-rec" data-id="${esc(a.id)}">${iconeApp(a, 'mi-ic-p')}<span><b>${esc(a.nome)}</b><small class="${sub === 'Novo' ? 'novo' : ''}">${esc(sub)}</small></span></button>`).join('')
      || '<div class="mi-vazio">Os apps que o Senhor usar aparecem aqui.</div>';
  }

  // ------------------------------------------------------------------ todos os apps
  let categoria = 'todos';
  function pintarTodos() {
    const apps = [...store.get('apps')].sort((a, b) => a.nome.localeCompare(b.nome, 'pt-BR', { sensitivity: 'base' }));
    const porCat = new Map(CATEGORIAS.map(([k]) => [k, []]));
    for (const a of apps) { porCat.get('todos').push(a); porCat.get(categoriaDe(a)).push(a); }
    if (!porCat.get(categoria).length) categoria = 'todos';
    $('.mi-cats').innerHTML = CATEGORIAS.filter(([k]) => porCat.get(k).length).map(([k, nome]) =>
      `<button type="button" role="tab" class="mi-cat" data-cat="${k}" aria-selected="${k === categoria}">${esc(nome)}</button>`).join('');
    const lista = porCat.get(categoria);
    $('.mi-conta').textContent = `${lista.length} ${lista.length === 1 ? 'app' : 'apps'}`;
    const grade = $('.mi-grade-todos');
    grade.innerHTML = lista.map(a => htmlApp(a)).join('');
    const pri = grade.querySelector('.mi-app'); if (pri) pri.tabIndex = 0;
  }
  $('.mi-todos').addEventListener('click', (e) => {
    const c = e.target.closest('.mi-cat');
    if (!c) return;
    categoria = c.dataset.cat;
    pintarTodos();
    const g = $('.mi-grade-todos'); g.classList.remove('vista-entra'); void g.offsetWidth; g.classList.add('vista-entra');
    meio.scrollTop = 0;
  });

  // ------------------------------------------------------------------ busca
  let buscaCtl = null, relogioBusca = 0, resultados = [], selecionado = 0;
  // ---- filtros que "gotejam" da barra de busca quando o Senhor começa a digitar (e voltam para dentro dela ao apagar)
  const filtros = $('.mi-filtros'), buscaEl = $('.mi-busca');
  let filtro = 'tudo', filtrosOn = false, filtrosAnim = Promise.resolve(), ultimoT = '';
  // a cor das gotas: a mesma "água" do vidro das cápsulas (branco translúcido, mais fraco no escuro)
  const corGota = () => (document.documentElement.dataset.tema === 'escuro' || document.documentElement.classList.contains('escuro')) ? { cor: 'rgba(150, 178, 205, .9)', opacidade: 0.42 } : { cor: 'rgba(255, 255, 255, .95)', opacidade: 0.62 };
  function mostrarFiltros(on) {
    if (on === filtrosOn) return;
    filtrosOn = on;
    const MV = window.Movimento;
    filtrosAnim = filtrosAnim.then(async () => {
      if (on !== filtrosOn) return;
      const chips = [...filtros.children];
      if (on) {
        filtros.hidden = false;
        if (MV && MV.gota) await MV.gota(buscaEl, chips, { ...corGota(), passo: 60 });
      } else {
        if (MV && MV.gota) await MV.gota(buscaEl, chips, { ...corGota(), passo: 40, juntar: true });
        if (!filtrosOn) { filtros.hidden = true; chips.forEach(c => { c.style.opacity = ''; }); }
      }
    });
  }
  filtros.addEventListener('click', (e) => {
    const b = e.target.closest('.mi-filtro'); if (!b || b.dataset.f === filtro) return;
    filtro = b.dataset.f;
    for (const x of filtros.children) { const on = x === b; x.classList.toggle('on', on); x.setAttribute('aria-selected', String(on)); }
    const MV = window.Movimento;
    if (MV) MV.animar(b, [{ transform: 'scale(.9)' }, { transform: 'none' }], { mola: 'quica', composite: 'add' });
    if (ultimoT) buscar(ultimoT);
    input.focus({ preventScroll: true });
  });
  input.addEventListener('input', () => {
    clearTimeout(relogioBusca);
    const t = input.value.trim();
    mostrarFiltros(!!t);
    if (!t) { ultimoT = ''; if (buscaCtl) buscaCtl.abort(); irPara('inicio'); return; }
    relogioBusca = setTimeout(() => buscar(t), 90);
  });
  async function buscar(t) {
    if (buscaCtl) buscaCtl.abort();
    const ctl = buscaCtl = new AbortController();
    const r = await api(`/api/os/apps/buscar?q=${encodeURIComponent(t)}&limite=8`, undefined, { sinal: ctl.signal });
    if (ctl.signal.aborted || !vivo || input.value.trim() !== t) return;
    ultimoT = t;
    pintarResultados(t, r.ok ? r.apps || [] : []);
  }
  // informações do sistema para a seção "Informações do sistema" (busca uma vez, na primeira busca)
  let sistema = null, pedindoSistema = null;
  const obterSistema = () => sistema ? Promise.resolve(sistema) : (pedindoSistema = pedindoSistema || api('/api/os/shell/sistema').then(d => { sistema = d && d.ok !== false ? d : {}; return sistema; }));
  function pintarResultados(t, apps) {
    irPara('resultados');
    const so = (k) => filtro === 'tudo' || filtro === k;
    if (!so('apps')) apps = [];
    const confs = so('ajustes') ? configuracoesPara(t) : [];
    const infos = so('ajustes') ? infosPara(t) : [];
    resultados = [];
    let h = '';
    const linha = (r, icHtml, nome, dir, cls = '') => {
      resultados.push(r);
      return `<button type="button" class="mi-linha mi-res ${cls}" data-r="${resultados.length - 1}" ${r.id ? `data-id="${esc(r.id)}"` : ''} tabindex="-1">${icHtml}<span><b>${nome}</b></span>${dir ? `<small class="mi-dir">${dir}</small>` : ''}</button>`;
    };
    if (apps.length) {
      h += '<div class="rotulo-sec mi-res-cab">Aplicativos</div>';
      for (const a of apps) h += linha({ tipo: 'app', id: a.id }, iconeApp(a, 'mi-ic-p'), esc(a.nome), esc(a.nome_generico || a.descricao || ''));
    }
    if (confs.length) {
      h += '<div class="rotulo-sec mi-res-cab">Configurações do sistema</div>';
      for (const c of confs) h += linha({ tipo: c.pagina === 'sobre' ? 'sobre' : 'config', pagina: c.pagina }, `<span class="icq mi-ic-p">${svg(c.pagina === 'sobre' ? 'info' : 'config')}</span>`, esc(c.rotulo), c.pagina === 'sobre' ? 'Informações sobre este sistema' : 'Abrir nas Configurações');
    }
    if (infos.length) {
      h += '<div class="rotulo-sec mi-res-cab">Informações do sistema</div>';
      for (const [, rotulo, valor] of infos) h += linha({ tipo: 'sobre' }, `<span class="icq mi-ic-p">${svg('info')}</span>`, esc(rotulo), `<span class="mi-info" data-info="${esc(rotulo)}">${esc(sistema ? valor(sistema) : '…')}</span>`);
      if (!sistema) obterSistema().then(sis => {
        if (!vivo) return;
        for (const el of vistas.resultados.querySelectorAll('.mi-info')) { const it = INFOS.find(x => x[1] === el.dataset.info); if (it) el.textContent = it[2](sis) || '—'; }
      });
    }
    if (filtro !== 'athena' && !apps.length && !confs.length && !infos.length) h += `<div class="mi-vazio">Nenhum ${filtro === 'apps' ? 'app' : filtro === 'ajustes' ? 'ajuste' : 'app ou configuração'} com “${esc(t)}”.</div>`;
    if (filtro !== 'athena') h += '<div class="mi-res-sep"></div>';
    h += linha({ tipo: 'athena', texto: t }, `<span class="icq mi-ic-p">${svg('microfone')}</span>`, `Perguntar à Athena: “${esc(t)}”`, 'Ela pesquisa, abre e faz por você', 'mi-perguntar');
    vistas.resultados.innerHTML = h;
    selecionar(0);
  }
  function selecionar(i) {
    const els = [...vistas.resultados.querySelectorAll('.mi-res')];
    if (!els.length) return;
    selecionado = (i + els.length) % els.length;
    els.forEach((el, k) => el.classList.toggle('sel', k === selecionado));
    els[selecionado].scrollIntoView({ block: 'nearest' });
  }
  function executar(i, nova = false) {
    const r = resultados[i];
    if (!r) return;
    if (r.tipo === 'app') return abrir(r.id, nova);
    ctx.fechar('acao');
    if (r.tipo === 'config') acaoShell('abrir_config_pagina', r.pagina);
    else if (r.tipo === 'sobre') acaoShell('sobre');
    else acaoShell('perguntar_athena', r.texto);
  }
  vistas.resultados.addEventListener('click', (e) => {
    const r = e.target.closest('.mi-res');
    if (r) executar(+r.dataset.r, e.ctrlKey);
  });

  // ------------------------------------------------------------------ clique nos apps (grade, recomendados, todos)
  raiz.addEventListener('click', (e) => {
    const b = e.target.closest('.mi-app, .mi-rec, .mi-resultados .mi-linha[data-id]');
    if (b) abrir(b.dataset.id, e.ctrlKey || e.shiftKey);
  });
  raiz.addEventListener('auxclick', (e) => { const b = e.target.closest('.mi-app, .mi-rec, .mi-linha[data-id]'); if (b && e.button === 1) { e.preventDefault(); abrir(b.dataset.id, true); } });

  // ------------------------------------------------------------------ menu flutuante (clique direito e energia)
  const flyout = $('.mi-flyout');
  let menuFly = null;
  function abrirFlyout(itens, x, y, deBaixo = false) {
    fecharFlyout();
    flyout.hidden = false;
    flyout.className = 'mi-flyout';
    const caixa = document.createElement('div');
    flyout.appendChild(caixa);
    menuFly = montarMenu(caixa, itens, { fechar: () => { fecharFlyout(); ctx.fechar('acao'); } });
    // coloca dentro do menu, sem sair dele
    const r = raiz.getBoundingClientRect(), f = caixa.getBoundingClientRect();
    const px = Math.min(Math.max(8, x - r.left), r.width - f.width - 8);
    const py = deBaixo ? Math.max(8, y - r.top - f.height - 8) : Math.min(Math.max(8, y - r.top), r.height - f.height - 8);
    flyout.style.transform = `translate(${px}px, ${py}px)`;
    requestAnimationFrame(() => flyout.classList.add('on'));
    menuFly.focar();
  }
  function fecharFlyout() { if (menuFly) { menuFly.destruir && menuFly.destruir(); menuFly = null; } flyout.hidden = true; flyout.innerHTML = ''; }
  raiz.addEventListener('pointerdown', (e) => { if (menuFly && !flyout.contains(e.target) && !e.target.closest('[data-r="energia"]')) fecharFlyout(); });
  raiz.addEventListener('contextmenu', (e) => {
    const b = e.target.closest('[data-id]');
    if (!b || e.target.closest('.mi-flyout')) return;
    e.preventDefault();
    const a = appPorId(b.dataset.id);
    if (!a) return;
    const fix = store.get('fixados');
    const itens = [
      { id: 'abrir', rotulo: 'Abrir', icone: 'seta-dir', acao: () => abrir(a.id) },
      { id: 'nova', rotulo: 'Nova janela', icone: 'nova-janela', acao: () => abrir(a.id, true) },
      { separador: true },
      fix.menu.includes(a.id)
        ? { id: 'desafixar-menu', rotulo: 'Desafixar do Iniciar', icone: 'desafixar', fica: true, acao: () => fixar('menu', a.id, false) }
        : { id: 'fixar-menu', rotulo: 'Fixar no Iniciar', icone: 'fixar', fica: true, acao: () => fixar('menu', a.id, true) },
      fix.barra.includes(a.id)
        ? { id: 'desafixar-barra', rotulo: 'Desafixar da barra', icone: 'desafixar', fica: true, acao: () => fixar('barra', a.id, false) }
        : { id: 'fixar-barra', rotulo: 'Fixar na barra', icone: 'fixar', fica: true, acao: () => fixar('barra', a.id, true) },
    ];
    if (a.removivel) itens.push({ separador: true }, { id: 'remover', rotulo: 'Desinstalar', icone: 'lixeira', perigo: true, confirmar: `Clique de novo para desinstalar o ${a.nome}`, fica: true, acao: () => api('/api/os/apps/remover', { app_id: a.id }) });
    for (const it of itens) if (it.fica) { const f = it.acao; it.acao = async () => { await f(); fecharFlyout(); }; }
    abrirFlyout(itens, e.clientX, e.clientY);
  });
  raiz.querySelector('.mi-rodape').addEventListener('click', (e) => {
    const b = e.target.closest('[data-r]');
    if (!b) return;
    if (b.dataset.r === 'config') { ctx.fechar('acao'); acaoShell('abrir_config'); }
    else {
      if (menuFly) return fecharFlyout();
      const r = b.getBoundingClientRect();
      abrirFlyout(itensEnergia(), r.right - 200, r.top, true);
    }
  });

  // ------------------------------------------------------------------ rodapé
  function pintarUsuario() {
    const st = store.get('status');
    const nome = (st && st.usuario && st.usuario.nome) || 'Você';
    $('.mi-avatar').textContent = nome.charAt(0).toUpperCase();
    $('.mi-nome').textContent = nome;
  }

  // ------------------------------------------------------------------ teclado
  function tecla(e) {
    if (menuFly) {
      if (e.key === 'Escape') { e.preventDefault(); fecharFlyout(); return true; }
      if (menuFly.tecla(e)) return true;
    }
    const ativo = document.activeElement;
    if (e.key === 'Escape') {
      if (input.value) { e.preventDefault(); input.value = ''; input.dispatchEvent(new Event('input')); input.focus(); return true; }
      if (vista === 'todos') { e.preventDefault(); irPara('inicio'); input.focus(); return true; }
      return false;   // a camada fecha
    }
    if (vista === 'resultados' && (ativo === input || vistas.resultados.contains(ativo))) {
      if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); selecionar(selecionado + (e.key === 'ArrowDown' ? 1 : -1)); return true; }
      if (e.key === 'Enter') { e.preventDefault(); executar(selecionado, e.ctrlKey); return true; }
    }
    // grade de fixados: setas andam (6 colunas), virando de página nas bordas
    if (ativo && ativo.classList.contains('mi-app')) {
      const grade = ativo.parentElement, botoes = [...grade.children];
      const i = botoes.indexOf(ativo);
      let n = null;
      if (e.key === 'ArrowRight') n = i + 1; else if (e.key === 'ArrowLeft') n = i - 1;
      else if (e.key === 'ArrowDown') n = i + COLUNAS; else if (e.key === 'ArrowUp') n = i - COLUNAS;
      if (n != null) {
        e.preventDefault();
        const naGradeFix = !!ativo.closest('.mi-trilho');
        if (naGradeFix && n >= botoes.length && e.key === 'ArrowRight' && pagina < $('.mi-trilho').children.length - 1) { irPagina(pagina + 1, true); return true; }
        if (naGradeFix && n < 0 && e.key === 'ArrowLeft' && pagina > 0) { irPagina(pagina - 1); const g = raiz.querySelector(`.mi-grade[data-pag="${pagina}"]`); g.lastElementChild.focus(); return true; }
        if (n < 0 && e.key === 'ArrowUp') { (naGradeFix ? input : (raiz.querySelector('.mi-cat[aria-selected="true"]') || input)).focus(); return true; }
        if (naGradeFix && n >= botoes.length && e.key === 'ArrowDown') { raiz.querySelector('.mi-bx-btn, .mi-rec')?.focus(); return true; }
        const alvo = botoes[Math.max(0, Math.min(botoes.length - 1, n))];
        ativo.tabIndex = -1; alvo.tabIndex = 0; alvo.focus();
        return true;
      }
      if (e.key === 'Enter') { e.preventDefault(); abrir(ativo.dataset.id, e.ctrlKey); return true; }
    }
    if (ativo === input && e.key === 'ArrowDown' && vista === 'inicio') { e.preventDefault(); raiz.querySelector('.mi-trilho .mi-app[tabindex="0"]')?.focus(); return true; }
    if (ativo && (ativo.classList.contains('mi-linha') || ativo.classList.contains('mi-rec')) && (e.key === 'ArrowDown' || e.key === 'ArrowUp')) {
      e.preventDefault();
      const todos = [...raiz.querySelectorAll('.mi-rec')];
      const i = todos.indexOf(ativo);
      const alvo = todos[i + (e.key === 'ArrowDown' ? 1 : -1)];
      if (alvo) alvo.focus(); else if (e.key === 'ArrowUp') input.focus();
      return true;
    }
    if (ativo && (ativo.classList.contains('mi-linha') || ativo.classList.contains('mi-rec')) && e.key === 'Enter' && ativo.dataset.id) { e.preventDefault(); abrir(ativo.dataset.id, e.ctrlKey); return true; }
    // digitar com o foco fora da busca leva o texto para ela
    if (ativo !== input && e.key.length === 1 && !e.ctrlKey && !e.altKey && !e.metaKey && /\S/.test(e.key)) {
      e.preventDefault();
      input.focus();
      input.value += e.key;
      input.dispatchEvent(new Event('input'));
      return true;
    }
    return false;
  }

  // ------------------------------------------------------------------ vida
  const desligar = store.assinar(['apps', 'fixados', 'recentes'], () => { pintarFixados(); pintarRecs(); if (vista === 'todos') pintarTodos(); });
  const desligarSt = store.assinar('status', pintarUsuario);
  pintarFixados(); pintarRecs(); pintarUsuario();
  const pronto = Promise.all([
    api('/api/os/apps/instalaveis').then(d => { if (d.ok) baixados = d.apps || []; pintarBaixados(); }),
    api('/api/os/apps/recomendados?limite=6').then(d => { if (d.ok) recomendados = d.apps || []; pintarRecs(); }),
  ]);
  // não segura a abertura mais que 150 ms esperando esses dois (o menu se ajusta quando chegarem)
  const prontoRapido = Promise.race([pronto, new Promise(r => setTimeout(r, 150))]);
  if (ctx.dados.texto) { input.value = ctx.dados.texto; buscar(ctx.dados.texto.trim()); filtros.hidden = false; filtrosOn = true; }
  else if (ctx.dados.vista === 'todos') irPara('todos');
  return {
    pronto: prontoRapido,
    // ao abrir: os ícones da primeira página chegam em cascata, como no Launchpad
    entrar: (MV) => {
      const v = vistas[vista];
      const els = [...v.querySelectorAll(vista === 'inicio' ? '.mi-grade:first-child .mi-app, .mi-secao, .mi-rec' : '.mi-app, .mi-cat')].slice(0, 32);
      MV.escalonar(els, [{ transform: 'translateY(10px) scale(.92)', opacity: 0.25 }, { transform: 'none', opacity: 1 }], { mola: 'viva', passo: 9, max: 160 });
    },
    focar: () => { input.focus(); const n = input.value.length; input.setSelectionRange(n, n); },
    tecla,
    destruir: () => { vivo = false; desligar(); desligarSt(); arrastos.forEach(d => d()); if (buscaCtl) buscaCtl.abort(); fecharFlyout(); },
  };
}
