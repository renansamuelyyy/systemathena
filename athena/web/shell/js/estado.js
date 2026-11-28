// Athena Shell · estado: store reativa pequena e as regras puras do shell
// (casar janela com app, montar a lista da barra, decidir o clique). As regras não tocam no DOM: o autoteste as chama direto.

import { api, ouvir } from './ponte.js';

// ====================================================================== store
/** get/set/assinar. As notificações são agrupadas numa microtarefa: vários `set` seguidos = um aviso por assinante. */
export function criarStore(inicial = {}) {
  const dados = { ...inicial };
  const assinantes = new Map();       // chave → Set(fn); "*" recebe qualquer mudança
  let pendentes = null;
  const notificar = () => {
    const mudou = pendentes; pendentes = null;
    const chamados = new Set();
    for (const k of [...mudou, '*']) {
      for (const fn of assinantes.get(k) || []) {
        if (chamados.has(fn)) continue;
        chamados.add(fn);
        try { fn(dados, mudou); } catch (e) { console.error('[shell] assinante', e); }
      }
    }
  };
  return {
    get: (k) => dados[k],
    get dados() { return dados; },
    set(k, v) {
      const mudancas = typeof k === 'object' ? k : { [k]: v };
      for (const [chave, valor] of Object.entries(mudancas)) {
        dados[chave] = valor;
        if (!pendentes) { pendentes = new Set(); queueMicrotask(notificar); }
        pendentes.add(chave);
      }
    },
    assinar(chaves, fn) {
      const lista = Array.isArray(chaves) ? chaves : [chaves];
      for (const k of lista) { if (!assinantes.has(k)) assinantes.set(k, new Set()); assinantes.get(k).add(fn); }
      return () => lista.forEach(k => assinantes.get(k).delete(fn));
    },
  };
}

export const PREFS_PADRAO = { estilo: 'athena', tema: 'claro', vidro: 'translucido', material: 'liquido', liquido: true, icones: null, tamanho: 'm', alinhamento: 'centro', rotulos: false, agrupar: true, doca_ampliar: true, doca_ocultar: false, mostrar_busca: true, segundos_relogio: false };

export const store = criarStore({
  apps: [], fixados: { barra: [], menu: [] }, recentes: [], versaoApps: 0,
  janelas: [], ativa: null, monitores: [], disponivel: false,
  prefs: { ...PREFS_PADRAO }, status: null,
  abrindo: {},        // app_id → até quando (s): indicador de carregando
  avisos: {},         // app_id → texto do aviso de falha (some sozinho)
  pronto: false,
});

// ====================================================================== regras puras
export const normalizar = (t) => String(t || '').toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '').trim();
export const resClass = (j) => { const c = String(j && j.classe || ''); const i = c.indexOf('.'); return i >= 0 ? c.slice(i + 1) : c; };
export const ehTorJanela = (j) => !!j && (j.app_id === 'torbrowser' || /tor browser/i.test(resClass(j)));
export const ehTorApp = (a) => !!a && (a.icone_chave === 'tor' || /torbrowser|tor-browser/i.test(a.id) || /^tor browser$/i.test(a.classe_janela || ''));

/**
 * Qual app do catálogo é dono desta janela? Ordem: id exato; id sem ".desktop"; classe_janela × res_class
 * (sem maiúsculas). O Tor Browser nunca casa com o Firefox (e vice-versa), por mais parecida que seja a classe.
 * Entre vários candidatos pela classe, vale o baixado/instalado pelo Senhor (é o que o sistema abre).
 */
export function casarApp(apps, janela) {
  if (!janela) return null;
  const tor = ehTorJanela(janela);
  const ok = (a) => ehTorApp(a) === tor;
  const id = janela.app_id || '';
  let a = apps.find(x => x.id === id && ok(x));
  if (a) return a;
  const idSem = (x) => x.id.replace(/\.desktop$/, '').toLowerCase();
  a = apps.find(x => id && idSem(x) === id.toLowerCase() && ok(x));
  if (a) return a;
  const rc = resClass(janela).toLowerCase();
  const pela = apps.filter(x => x.classe_janela && x.classe_janela.toLowerCase() === rc && ok(x));
  if (pela.length > 1) return pela.find(x => x.origem !== 'athena') || pela[0];
  if (pela.length) return pela[0];
  if (tor) return apps.find(x => ehTorApp(x) && x.origem !== 'athena') || apps.find(ehTorApp) || null;
  return null;
}

/** App "solto": janela sem app no catálogo (vira um botão próprio na barra, com o nome e o ícone dela). */
export function appSolto(janela) {
  return { id: 'solto:' + (resClass(janela) || janela.id).toLowerCase(), nome: janela.nome || janela.titulo || 'App', icone_chave: janela.icone, icone_url: '', origem: 'solto', acoes: [], solto: true, removivel: false, classe_janela: resClass(janela) };
}

/**
 * Lista da barra: fixados (na ordem salva) e depois os abertos não fixados (na ordem em que abriram).
 * `ordem` = Map janela.id → sequência em que apareceu (o estado guarda). Minimizada continua na lista até fechar.
 */
export function itensBarra({ apps, fixados, janelas, ativa, ordem = new Map() }) {
  const porApp = new Map();
  const seq = (j) => ordem.has(j.id) ? ordem.get(j.id) : Number.MAX_SAFE_INTEGER;
  const js = [...janelas].sort((a, b) => seq(a) - seq(b) || (a.id < b.id ? -1 : 1));
  for (const j of js) {
    const app = casarApp(apps, j) || appSolto(j);
    if (!porApp.has(app.id)) porApp.set(app.id, { app, janelas: [] });
    porApp.get(app.id).janelas.push(j);
  }
  const item = (app, janelasDoApp, fixado) => ({
    id: app.id, app, janelas: janelasDoApp, fixado,
    aberto: janelasDoApp.length > 0,
    ativo: janelasDoApp.some(j => j.id === ativa && !j.minimizada),
    varias: janelasDoApp.length > 1,
    urgente: janelasDoApp.some(j => j.urgente),
    tudoMinimizado: janelasDoApp.length > 0 && janelasDoApp.every(j => j.minimizada),
  });
  const lista = [];
  const usados = new Set();
  for (const id of fixados || []) {
    const app = apps.find(a => a.id === id);
    if (!app || usados.has(id)) continue;
    usados.add(id);
    lista.push(item(app, (porApp.get(id) || { janelas: [] }).janelas, true));
  }
  for (const [id, { app, janelas: jj }] of porApp) {
    if (usados.has(id)) continue;
    usados.add(id);
    lista.push(item(app, jj, false));
  }
  return lista;
}

/**
 * O que um clique no botão de um app faz (como no Windows):
 * sem janela → abrir; uma janela → minimiza se for a ativa, senão ativa (e restaura);
 * várias → sem nenhuma ativa, ativa a mais recente (maior empilhamento); com uma ativa, ativa a seguinte do ciclo
 * (ordem estável de abertura, a mesma da lista de janelas), voltando à primeira depois da última.
 */
export function decidirClique(janelas, ativaId) {
  if (!janelas || !janelas.length) return { acao: 'abrir' };
  if (janelas.length === 1) {
    const j = janelas[0];
    return j.id === ativaId && !j.minimizada ? { acao: 'minimizar', id: j.id } : { acao: 'ativar', id: j.id };
  }
  const i = janelas.findIndex(j => j.id === ativaId && !j.minimizada);
  if (i < 0) {
    const recente = [...janelas].sort((a, b) => (b.empilhamento || 0) - (a.empilhamento || 0))[0];
    return { acao: 'ativar', id: recente.id };
  }
  return { acao: 'ativar', id: janelas[(i + 1) % janelas.length].id };
}

/** "tor-browser-linux-x86_64-14.0" → "Tor Browser"; "Obsidian-1.7.7.AppImage" → "Obsidian". */
export function nomeBonito(n) {
  const s = String(n || '');
  if (/tor-?browser/i.test(s)) return 'Tor Browser';
  const limpo = s.replace(/\.(appimage|deb|flatpakref|tar\.(xz|gz|bz2|zst)|tar|zip)$/i, '')
    .replace(/[-_.](linux|x86[-_]?64|amd64|x64|i[36]86|arm64|aarch64|setup|installer|portable|stable)(?=[-_.]|$)/gi, '')
    .replace(/[-_.]v?\d+(\.\d+)*.*$/, '')
    .replace(/[-_]+/g, ' ').trim();
  return (limpo || s).replace(/^./, c => c.toUpperCase());
}
export const TIPO_TXT = { deb: 'pacote .deb', appimage: 'AppImage', flatpakref: 'Flathub', zip: '.zip', 'tar.xz': '.tar.xz', 'tar.gz': '.tar.gz', 'tar.bz2': '.tar.bz2', 'tar.zst': '.tar.zst', tar: '.tar' };

/** "agora", "há 5 min", "há 2 h", "ontem", "há 3 dias" (a partir de segundos desde 1970). */
export function haQuanto(seg, agora = Date.now() / 1000) {
  const d = Math.max(0, agora - seg);
  if (d < 60) return 'agora';
  if (d < 3600) return `há ${Math.floor(d / 60)} min`;
  if (d < 86400) return `há ${Math.floor(d / 3600)} h`;
  if (d < 172800) return 'ontem';
  return `há ${Math.floor(d / 86400)} dias`;
}

// ====================================================================== carregamento e eventos
const ordemJanelas = new Map();
let seqJanela = 0;
export const ordemDasJanelas = () => ordemJanelas;

function aplicarAmbiente(d) {
  if (!d || d.ok === false) return;
  const novas = [];
  for (const j of d.janelas || []) if (!ordemJanelas.has(j.id)) { ordemJanelas.set(j.id, ++seqJanela); novas.push(j); }
  const vivas = new Set((d.janelas || []).map(j => j.id));
  for (const id of [...ordemJanelas.keys()]) if (!vivas.has(id)) ordemJanelas.delete(id);
  // uma janela NOVA de um app que estava "abrindo" apareceu: o indicador para (janela antiga do mesmo app não conta:
  // "nova janela" num app já aberto também mostra o carregando até a nova surgir)
  const abrindo = { ...store.get('abrindo') };
  let mexeu = false;
  const apps = store.get('apps');
  for (const app_id of Object.keys(abrindo)) {
    if (novas.some(j => { const a = casarApp(apps, j); return a && a.id === app_id; })) { delete abrindo[app_id]; mexeu = true; }
  }
  store.set({ janelas: d.janelas || [], ativa: d.ativa || null, monitores: d.monitores || [], disponivel: d.disponivel !== false, ...(mexeu ? { abrindo } : {}) });
}

export async function recarregarApps() {
  const d = await api('/api/os/apps');
  if (d && d.ok) store.set({ apps: d.apps || [], fixados: d.fixados || { barra: [], menu: [] }, recentes: d.recentes || [], versaoApps: d.versao || 0 });
}
export async function recarregarAmbiente() { aplicarAmbiente(await api('/api/os/ambiente')); }
/** Preferências normalizadas: "windows" (nome antigo) vira "athena". */
export function normalizarPrefs(p) {
  const r = { ...PREFS_PADRAO, ...p };
  if (r.estilo !== 'mac') r.estilo = 'athena';
  // "auto": claro de dia, escuro à noite (das 18 h às 6 h). A escolha fica em tema_escolhido.
  r.tema_escolhido = ['auto', 'escuro', 'claro'].includes(r.tema) ? r.tema : 'claro';
  if (r.tema === 'auto') { const h = new Date().getHours(); r.tema = h >= 18 || h < 6 ? 'escuro' : 'claro'; }
  if (r.tema !== 'escuro') r.tema = 'claro';
  if (r.vidro !== 'tonalizado') r.vidro = 'translucido';
  if (!['liquido', 'fosco', 'cristal'].includes(r.material)) r.material = 'liquido';
  r.liquido = r.liquido !== false;
  return r;
}
export async function recarregarPrefs() {
  const d = await api('/api/os/shell/prefs');
  if (d && d.ok !== false) { const { ok, ...p } = d; store.set('prefs', normalizarPrefs(p)); }
}
export async function recarregarStatus() {
  const d = await api('/api/os/shell/status');
  if (d && d.ok !== false) { const { ok, ...s } = d; store.set('status', s); }
}

/** Marca um app como "abrindo" (por clique aqui ou pelo evento do sistema) até `ate` (s). */
export function marcarAbrindo(app_id, ate) {
  store.set('abrindo', { ...store.get('abrindo'), [app_id]: ate });
  const ms = Math.max(0, ate * 1000 - Date.now()) + 50;
  setTimeout(() => {
    const a = store.get('abrindo');
    if (a[app_id] && a[app_id] <= Date.now() / 1000 + 0.01) { const n = { ...a }; delete n[app_id]; store.set('abrindo', n); }
  }, ms);
}
export function pararAbrindo(app_id) {
  const a = store.get('abrindo');
  if (a[app_id]) { const n = { ...a }; delete n[app_id]; store.set('abrindo', n); }
}
export function avisar(app_id, texto, ms = 4000) {
  store.set('avisos', { ...store.get('avisos'), [app_id]: texto });
  setTimeout(() => { const n = { ...store.get('avisos') }; delete n[app_id]; store.set('avisos', n); }, ms);
}

let iniciado = null;
/** Carrega tudo e assina os três fluxos de eventos. `aoComando` recebe os atalhos de teclado (só a camada usa). */
export function iniciarEstado({ aoComando, aoStatus } = {}) {
  if (iniciado) return iniciado;
  ouvir('/api/os/apps/eventos', {
    aberto: () => recarregarApps(),
    apps: () => recarregarApps(),
    fixados: () => recarregarApps(),
    abrindo: (d) => d && d.app_id && marcarAbrindo(d.app_id, d.ate || Date.now() / 1000 + 8),
    falhou: (d) => {
      if (!d || !d.app_id) return;
      pararAbrindo(d.app_id);
      const app = store.get('apps').find(a => a.id === d.app_id);
      avisar(d.app_id, `Não consegui abrir o ${app ? app.nome : 'app'}`);
    },
  });
  ouvir('/api/os/ambiente/eventos', { aberto: () => recarregarAmbiente(), estado: aplicarAmbiente });
  ouvir('/api/os/shell/eventos', {
    aberto: () => { recarregarStatus(); recarregarPrefs(); },
    status: (s) => { const { ok, ...r } = s; store.set('status', r); aoStatus && aoStatus(r); },
    prefs: (p) => { const { ok, ...r } = p; store.set('prefs', normalizarPrefs(r)); },
    comando: (c) => aoComando && aoComando(c),
    nivel: (n) => dispatchEvent(new CustomEvent('athena-nivel', { detail: n })),
  });
  iniciado = Promise.all([recarregarApps(), recarregarAmbiente(), recarregarPrefs(), recarregarStatus()]).then(() => store.set('pronto', true));
  return iniciado;
}

/** Itens da barra com o estado atual (atalho usado pela barra e pela camada). */
export function itensAtuais() {
  const d = store.dados;
  return itensBarra({ apps: d.apps, fixados: d.fixados.barra, janelas: d.janelas, ativa: d.ativa, ordem: ordemJanelas });
}
export const appPorId = (id) => store.get('apps').find(a => a.id === id) || null;
/** Janelas de um item da barra (inclusive app solto), na ordem estável. */
export function janelasDe(app_id) {
  const it = itensAtuais().find(i => i.id === app_id);
  return it ? it.janelas : [];
}

/** Vidro na página: tom (translúcido/tonalizado) e a refração do vidro líquido (pode ser desligada em PCs fracos). */
export function aplicarVidro(p) {
  const h = document.documentElement;
  h.dataset.vidro = p.vidro || 'translucido';
  h.dataset.material = ['fosco', 'cristal'].includes(p.material) ? p.material : 'liquido';
  h.classList.toggle('lg-sem-refracao', p.liquido === false);
}
