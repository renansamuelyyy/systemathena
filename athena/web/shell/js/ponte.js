// Athena Shell · ponte: a única porta de entrada e saída do shell.
// API (fetch com tempo limite e uma nova tentativa), eventos SSE com reconexão, canal entre barra e camada,
// posicionamento da camada, acento em tempo real e o modo demonstração (simulador completo, sem servidor).

// ====================================================================== modo demonstração
const params = new URLSearchParams(location.search);
function simDoPai() {
  try { return window.parent !== window && window.parent.AthenaSim ? window.parent.AthenaSim : null; } catch (_) { return null; }
}
export const MODO_DEMO = params.has('demo') || !!simDoPai() || !!window.AthenaSim;
let _sim = null;
/** O simulador da demonstração: o da página-mãe (demo.html) ou um próprio, se a página foi aberta sozinha com ?demo=1. */
export function sim() {
  if (!MODO_DEMO) return null;
  if (_sim) return _sim;
  _sim = simDoPai() || window.AthenaSim || (window.AthenaSim = new Simulador());
  return _sim;
}

// ====================================================================== host nativo (sistema instalado)
// No Athena System as páginas do shell rodam dentro do athena-shell (janelas WebKitGTK transparentes). Ele expõe
// window.webkit.messageHandlers.athenaShell: posicionar/mostrar/esconder a camada, a forma do vidro, o tamanho
// das barras e o canal entre as janelas. Também injeta window.__athenaOrigem (canto da janela na tela) e
// window.__athenaMonitores.
const HOST = (() => { try { return (!MODO_DEMO && window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.athenaShell) || null; } catch (_) { return null; } })();
export const NO_HOST = !!HOST;
function hostEnviar(m) { try { HOST.postMessage(JSON.stringify(m)); } catch (e) { console.error('[shell] host', e); } }
// a página conta ao host a largura que enxerga (px CSS): com ela o host confere se o zoom (a escala da Athena) pegou
if (HOST) {
  let ultimaMedida = 0;
  const medir = () => {
    const w = window.innerWidth;
    if (w > 0 && w !== ultimaMedida) { ultimaMedida = w; hostEnviar({ acao: 'medida', largura: w, altura: window.innerHeight }); }
  };
  addEventListener('load', () => setTimeout(medir, 300));
  addEventListener('resize', () => { clearTimeout(medir.t); medir.t = setTimeout(medir, 400); });
}

// ====================================================================== API
const TEMPO_LIMITE = 8000;
/**
 * GET quando `corpo` é undefined; POST com JSON nos outros casos. Devolve sempre um objeto:
 * em falha, `{ok:false, erro}` com texto amigável (o shell nunca precisa de try/catch para mostrar um erro).
 */
export async function api(caminho, corpo, { sinal } = {}) {
  if (MODO_DEMO) {
    if (sinal && sinal.aborted) return { ok: false, erro: 'cancelado', cancelado: true };
    return sim().rota(corpo === undefined ? 'GET' : 'POST', caminho, corpo, sinal);
  }
  for (let tentativa = 0; tentativa < 2; tentativa++) {
    const ctl = new AbortController();
    const relogio = setTimeout(() => ctl.abort('tempo'), TEMPO_LIMITE);
    const soltar = () => ctl.abort('cancelado');
    if (sinal) { if (sinal.aborted) return { ok: false, erro: 'cancelado', cancelado: true }; sinal.addEventListener('abort', soltar, { once: true }); }
    try {
      const r = await fetch(caminho, corpo === undefined ? { signal: ctl.signal, cache: 'no-store' } : {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(corpo), signal: ctl.signal,
      });
      let d = null;
      try { d = await r.json(); } catch (_) { /* resposta sem JSON */ }
      if (d && typeof d === 'object') { if (!('ok' in d)) d.ok = r.ok; return d; }
      return r.ok ? { ok: true } : { ok: false, erro: `O sistema respondeu ${r.status}` };
    } catch (e) {
      if (sinal && sinal.aborted) return { ok: false, erro: 'cancelado', cancelado: true };
      if (ctl.signal.reason === 'tempo') return { ok: false, erro: 'O sistema demorou para responder' };
      if (tentativa === 1) return { ok: false, erro: 'Sem conexão com o sistema' };
      await new Promise(r => setTimeout(r, 250));   // falha de rede: uma nova tentativa
    } finally {
      clearTimeout(relogio);
      if (sinal) sinal.removeEventListener('abort', soltar);
    }
  }
  return { ok: false, erro: 'Sem conexão com o sistema' };
}

export const acaoShell = (acao, valor) => api('/api/os/shell/acao', valor === undefined ? { acao } : { acao, valor });

// ====================================================================== eventos (SSE)
/**
 * Assina um fluxo SSE. `ouvintes` = {nomeDoEvento: fn(dados), aberto?: fn()}.
 * Reconecta sozinho (1 s, 2 s, 4 s… até 15 s) e chama `aberto` a cada conexão, para quem assina recarregar o estado completo
 * (o que mudou enquanto a conexão estava caída não chega como evento).
 */
export function ouvir(caminho, ouvintes) {
  if (MODO_DEMO) return sim().assinar(caminho, ouvintes);
  let es = null, espera = 1000, parado = false, relogio = 0;
  const conectar = () => {
    if (parado) return;
    es = new EventSource(caminho);
    es.onopen = () => { espera = 1000; ouvintes.aberto && ouvintes.aberto(); };
    for (const nome of Object.keys(ouvintes)) {
      if (nome === 'aberto') continue;
      es.addEventListener(nome, (ev) => {
        let d = null;
        try { d = JSON.parse(ev.data); } catch (_) { return; }
        try { ouvintes[nome](d); } catch (e) { console.error('[shell] evento', nome, e); }
      });
    }
    es.onerror = () => {
      es.close();
      if (parado) return;
      relogio = setTimeout(conectar, espera);
      espera = Math.min(15000, espera * 2);
    };
  };
  conectar();
  return () => { parado = true; clearTimeout(relogio); es && es.close(); };
}

// ====================================================================== canal barra ↔ camada
/** BroadcastChannel entre as janelas do shell. Na demonstração, um nome próprio por página (duas abas não se misturam). */
// (criado na primeira vez que é usado: o simulador, que dá o nome na demonstração, só existe depois do módulo carregar)
let bc = null;
const ouvintesCanal = new Set();
function obterCanal() {
  if (bc) return bc;
  if (HOST) {
    // no host as janelas são WebViews separadas: o próprio athena-shell entrega a mensagem às outras
    window.__athenaCanal = (msg) => { for (const fn of ouvintesCanal) { try { fn(msg); } catch (err) { console.error('[shell] canal', err); } } };
    bc = { postMessage: (msg) => hostEnviar({ acao: 'canal', msg }) };
    return bc;
  }
  bc = new BroadcastChannel(MODO_DEMO ? 'athena-shell-demo-' + sim().idCanal : 'athena-shell');
  bc.onmessage = (e) => { for (const fn of ouvintesCanal) { try { fn(e.data); } catch (err) { console.error('[shell] canal', err); } } };
  return bc;
}
export const canal = {
  enviar(msg) { obterCanal().postMessage(msg); },
  ouvir(fn) { obterCanal(); ouvintesCanal.add(fn); return () => ouvintesCanal.delete(fn); },
};

// ====================================================================== posição na tela
/** Canto de cima à esquerda desta página em coordenadas de tela (para mandar âncoras à camada). */
export function origemTela() {
  if (MODO_DEMO) return sim().origemDe(window);
  if (window.__athenaOrigem) return window.__athenaOrigem;
  return { x: window.screenX || 0, y: window.screenY || 0 };
}
/** Retângulo de um elemento desta página em coordenadas de tela. */
export function retanguloTela(el) {
  const r = el.getBoundingClientRect(), o = origemTela();
  return { x: Math.round(o.x + r.left), y: Math.round(o.y + r.top), largura: Math.round(r.width), altura: Math.round(r.height) };
}

/**
 * Regra de posicionamento da camada (a mesma do backend; a demonstração e o autoteste usam esta função).
 * Cola a caixa à âncora pelo lado pedido, alinhada no início, centro ou fim, a `folga` px da âncora e das bordas.
 * Se não couber do lado pedido, vira para o lado oposto; se não couber em nenhum, encosta na borda.
 * `lado: "centro"` centraliza no monitor. Devolve {x, y, largura, altura} (a caixa encolhe se for maior que a tela).
 */
export function posicionar(tela, ancora, largura, altura, lado = 'cima', alinhar = 'centro', folga = 8) {
  const L = Math.max(40, Math.min(largura, tela.largura - folga * 2));
  const A = Math.max(40, Math.min(altura, tela.altura - folga * 2));
  const minX = tela.x + folga, maxX = tela.x + tela.largura - folga - L;
  const minY = tela.y + folga, maxY = tela.y + tela.altura - folga - A;
  const preso = (v, a, b) => Math.round(Math.max(a, Math.min(b, v)));
  if (lado === 'centro') {
    return { x: preso(tela.x + (tela.largura - L) / 2, minX, maxX), y: preso(tela.y + (tela.altura - A) / 2, minY, maxY), largura: L, altura: A };
  }
  const an = ancora || { x: tela.x + tela.largura / 2, y: tela.y + tela.altura, largura: 0, altura: 0 };
  const vertical = lado === 'cima' || lado === 'baixo';
  const alinha = (ini, tam, tamCaixa) => alinhar === 'inicio' ? ini : alinhar === 'fim' ? ini + tam - tamCaixa : ini + tam / 2 - tamCaixa / 2;
  if (vertical) {
    const cima = an.y - folga - A, baixo = an.y + an.altura + folga;
    let y = lado === 'cima' ? cima : baixo;
    if (lado === 'cima' && y < minY && baixo <= maxY) y = baixo;
    if (lado === 'baixo' && y > maxY && cima >= minY) y = cima;
    return { x: preso(alinha(an.x, an.largura, L), minX, maxX), y: preso(y, minY, maxY), largura: L, altura: A };
  }
  const esq = an.x - folga - L, dir = an.x + an.largura + folga;
  let x = lado === 'esquerda' ? esq : dir;
  if (lado === 'esquerda' && x < minX && dir <= maxX) x = dir;
  if (lado === 'direita' && x > maxX && esq >= minX) x = esq;
  return { x: preso(x, minX, maxX), y: preso(alinha(an.y, an.altura, A), minY, maxY), largura: L, altura: A };
}

/** Pede ao sistema para posicionar/ajustar/fechar a janela da camada (ou informar o tamanho de uma barra). */
let ultimoPedidoHost = null;
export function superficie(pedido) {
  if (!HOST) return api('/api/os/superficie', pedido);
  // no host a conta é feita aqui mesmo (a mesma regra) e a janela anda na hora, sem ir ao servidor
  const a = pedido.acao;
  if (a === 'abrir' || a === 'ajustar') {
    const p = a === 'ajustar' && ultimoPedidoHost ? { ...ultimoPedidoHost, largura: pedido.largura, altura: pedido.altura } : pedido;
    if (a === 'abrir') ultimoPedidoHost = pedido; else if (ultimoPedidoHost) ultimoPedidoHost = p;
    const tela = p.tela || (window.__athenaMonitores || [])[0] || { x: 0, y: 0, largura: screen.width, altura: screen.height };
    const r = posicionar(tela, p.ancora, p.largura, p.altura, p.lado, p.alinhar, 8);
    hostEnviar({ acao: 'camada', x: r.x, y: r.y, largura: r.largura, altura: r.altura, abrir: a === 'abrir', foco: !p.sem_foco, lado: p.lado || 'cima', tipo: p.tipo || '', forma: a === 'abrir' ? (p.forma || null) : undefined });
    return Promise.resolve({ ok: true, x: r.x, y: r.y });
  }
  if (a === 'fechar') { ultimoPedidoHost = null; hostEnviar({ acao: 'camada_fechar' }); return Promise.resolve({ ok: true }); }
  hostEnviar(pedido);   // forma, barra
  return Promise.resolve({ ok: true });
}

// ====================================================================== acento
let acentoAtual = '', quadroAcento = 0;
/**
 * Troca o acento em 300 ms, por interpolação em requestAnimationFrame. A cor nunca passa "por dentro" de outra
 * (vermelho → verde passaria por amarelo/laranja): a antiga apaga em direção ao fundo e a nova acende a partir dele.
 * A variável --accent é registrada como <color> (@property), então aceita o color-mix de cada quadro.
 */
export function aplicarAcento(hex, duracao = 300) {
  if (!hex || !/^#[0-9a-f]{3,8}$/i.test(hex) || hex.toLowerCase() === acentoAtual) return;
  const de = acentoAtual || hex;
  acentoAtual = hex.toLowerCase();
  const raiz = document.documentElement.style;
  cancelAnimationFrame(quadroAcento);
  if (de === hex || duracao <= 0) { raiz.setProperty('--accent', hex); return; }
  const t0 = performance.now();
  const passo = (agora) => {
    const t = Math.min(1, (agora - t0) / duracao);
    // 0 → 0,5: a cor antiga vai até 35 % sobre o fundo; 0,5 → 1: a nova sobe de 35 % a 100 %
    const cor = t < 0.5 ? `color-mix(in srgb, ${de} ${Math.round(100 - t * 2 * 65)}%, #04070b)` : `color-mix(in srgb, ${hex} ${Math.round(35 + (t - 0.5) * 2 * 65)}%, #04070b)`;
    raiz.setProperty('--accent', t >= 1 ? hex : cor);
    if (t < 1) quadroAcento = requestAnimationFrame(passo);
  };
  quadroAcento = requestAnimationFrame(passo);
}

// ====================================================================== simulador (modo demonstração)
const agora = () => Date.now() / 1000;
const espera = (ms) => new Promise(r => setTimeout(r, ms));
const tile = (cor, letra) => 'data:image/svg+xml,' + encodeURIComponent(
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${cor}"/><stop offset="1" stop-color="${cor}" stop-opacity=".72"/></linearGradient></defs><rect x="3" y="3" width="42" height="42" rx="11" fill="url(#g)"/><text x="24" y="32" font-family="sans-serif" font-size="22" font-weight="700" text-anchor="middle" fill="#fff">${letra}</text></svg>`);

function appSim(id, nome, extra = {}) {
  return {
    id, nome, nome_generico: '', descricao: '', icone_url: '/api/os/apps/icone/' + id, icone_chave: null, categorias: [], palavras: [],
    classe_janela: null, origem: 'sistema', acoes: [], terminal: false, novo: false, removivel: false, abertas: 0, instalado_em: null, ...extra,
  };
}

export class Simulador {
  constructor({ largura = 1366, altura = 768, automatico = true, latencia = [60, 180] } = {}) {
    this.idCanal = Math.random().toString(36).slice(2, 9);
    this.tela = { largura, altura };
    this.latencia = latencia;
    this.chamadas = [];          // tudo que o shell pediu (o autoteste confere)
    this.assinaturas = new Map(); // caminho → Set de ouvintes
    this.janelasIframe = new Map(); // window → {x, y} (posição das páginas dentro da tela simulada)
    this.aoSuperficie = null;     // a demonstração posiciona a camada
    this.aoPrefs = null;
    this.aoMudar = null;          // a demonstração redesenha as janelas falsas
    this.aoAcao = null;           // a demonstração mostra a prévia da área de trabalho etc.
    this.prefs = { estilo: 'athena', tema: 'claro', vidro: 'translucido', liquido: true, icones: null, tamanho: 'm', alinhamento: 'centro', rotulos: false, agrupar: true, doca_ampliar: true, doca_ocultar: false, mostrar_busca: true, segundos_relogio: false };
    this.status = {
      wifi: { ligado: true, conectado: true, rede: 'Casa_5G', sinal: 3 }, bluetooth: { ligado: true, conectados: 1 },
      volume: { nivel: 62, mudo: false }, brilho: { nivel: 80, disponivel: true },
      bateria: { tem: true, nivel: 84, carregando: false, minutos: 312 },
      vpn: { ativa: false, local: 'Brasil' }, nao_perturbe: false, notificacoes: 3, teclado: 'BR',
      athena: { falando: false, ouvindo: false, modo: 'bom' }, acento: '#4fd8ff', usuario: { nome: 'Renan' }, hora_rede: true,
      clima: { temp: 28, condicao: 'parcial', descricao: 'Parcialmente nublado', cidade: 'Recife' },
      midia: { tem: true, tocando: true, titulo: 'Lofi para estudar', artista: 'Lofi Girl · YouTube', app: 'Navegador', cor: '#e0447c' },
    };
    const A = (k, nome, classe, ex = {}) => appSim('athena:' + k, nome, { origem: 'athena', icone_chave: k, classe_janela: classe, ...ex });
    this.apps = [
      A('navegador', 'Navegador', 'firefox-esr', { nome_generico: 'Navegador web', descricao: 'Firefox: navegue na internet', palavras: ['internet', 'web', 'firefox', 'site'], acoes: [{ id: 'new-window', nome: 'Nova janela' }, { id: 'new-private-window', nome: 'Nova janela privativa' }] }),
      A('arquivos', 'Arquivos', 'Thunar', { nome_generico: 'Gerenciador de arquivos', descricao: 'Pastas, downloads e documentos', palavras: ['pasta', 'thunar', 'downloads'] }),
      A('terminal', 'Terminal', 'Xfce4-terminal', { palavras: ['console', 'bash', 'shell', 'comando'] }),
      A('codigo', 'Código', 'Code', { descricao: 'Editor de código', palavras: ['programar', 'vscode', 'editor'] }),
      A('notas', 'Notas', 'Mousepad', { descricao: 'Bloco de notas', palavras: ['texto', 'editor', 'anotar'] }),
      A('fotos', 'Fotos', 'Ristretto', { palavras: ['imagem', 'galeria'] }),
      A('tor', 'Tor Browser', 'Tor Browser', { descricao: 'Navegação anônima pela rede Tor', palavras: ['anonimo', 'onion', 'privado'] }),
      A('loja', 'Loja', 'athena-loja', { descricao: 'Instalar e remover apps', palavras: ['instalar', 'apps', 'programas', 'flathub'] }),
      appSim('libreoffice-writer.desktop', 'LibreOffice Writer', { icone_url: tile('#2a6fd6', 'W'), classe_janela: 'libreoffice-writer', nome_generico: 'Processador de texto', descricao: 'Crie e edite documentos', categorias: ['Office', 'WordProcessor'], palavras: ['documento', 'word', 'texto'], instalado_em: agora() - 86400 * 40 }),
      appSim('vlc.desktop', 'VLC', { icone_url: tile('#e0447c', 'V'), classe_janela: 'vlc', nome_generico: 'Reprodutor de mídia', descricao: 'Vídeos e músicas', categorias: ['AudioVideo', 'Player'], palavras: ['video', 'filme', 'musica'], acoes: [{ id: 'play-dvd', nome: 'Reproduzir DVD' }] }),
      appSim('gimp.desktop', 'GIMP', { icone_url: 'data:image/png;base64,AAAA', classe_janela: 'Gimp', nome_generico: 'Editor de imagens', descricao: 'Edição de fotos e desenhos', categorias: ['Graphics'], palavras: ['foto', 'imagem', 'photoshop'] }), // ícone quebrado de propósito: testa a reserva
      appSim('discord.desktop', 'Discord', { icone_url: tile('#5865f2', 'D'), classe_janela: 'discord', origem: 'baixado', nome_generico: 'Chat de voz e texto', categorias: ['Network', 'Chat'], removivel: true, instalado_em: agora() - 86400 * 3 }),
      appSim('com.spotify.Client.desktop', 'Spotify', { icone_url: tile('#1db954', 'S'), classe_janela: 'Spotify', origem: 'flatpak', removivel: true, palavras: ['musica', 'playlist'], categorias: ['AudioVideo', 'Audio'], nome_generico: 'Música' }),
      appSim('org.gnome.Chess.desktop', 'Xadrez', { icone_url: tile('#4b5563', '♞'), classe_janela: 'gnome-chess', origem: 'flatpak', removivel: true, categorias: ['Game', 'BoardGame'], nome_generico: 'Jogo de xadrez' }),
      appSim('org.gnome.Calculator.desktop', 'Calculadora', { icone_url: tile('#0f766e', '='), classe_janela: 'gnome-calculator', categorias: ['Utility', 'Calculator'], nome_generico: 'Calculadora' }),
      appSim('org.inkscape.Inkscape.desktop', 'Inkscape', { icone_url: tile('#111827', 'I'), classe_janela: 'Inkscape', categorias: ['Graphics', 'VectorGraphics'], nome_generico: 'Editor de vetores' }),
      appSim('thunderbird.desktop', 'Thunderbird', { icone_url: tile('#1d4ed8', 'T'), classe_janela: 'thunderbird', categorias: ['Network', 'Email'], nome_generico: 'E-mail' }),
    ];
    this.fixados = { barra: ['athena:navegador', 'athena:arquivos', 'athena:terminal', 'athena:codigo'], menu: ['athena:navegador', 'athena:arquivos', 'athena:terminal', 'athena:codigo', 'athena:notas', 'athena:fotos', 'athena:tor', 'libreoffice-writer.desktop', 'vlc.desktop', 'gimp.desktop', 'discord.desktop', 'com.spotify.Client.desktop'] };
    const t = agora();
    this.recentes = [{ app_id: 'vlc.desktop', quando: t - 86400 * 2 }, { app_id: 'discord.desktop', quando: t - 3600 * 5 }, { app_id: 'athena:codigo', quando: t - 3600 }, { app_id: 'athena:terminal', quando: t - 60 * 25 }, { app_id: 'athena:arquivos', quando: t - 60 * 4 }].map(r => ({ ...r, data: new Date(r.quando * 1000).toISOString() }));
    this.instalaveis = [
      { caminho: '/home/renan/Downloads/tor-browser-linux-x86_64-14.0.tar.xz', nome_sugerido: 'tor-browser-linux-x86_64-14.0', tipo: 'tar.xz', tamanho: 112_400_000 },
      { caminho: '/home/renan/Downloads/Obsidian-1.7.7.AppImage', nome_sugerido: 'Obsidian-1.7.7.AppImage', tipo: 'appimage', tamanho: 121_800_000 },
    ];
    this.jobs = new Map();
    const L = (id, nome, resumo, cor, letra, extra = {}) => ({ fonte: 'flathub', id, nome, resumo, icone_url: tile(cor, letra), desenvolvedor: extra.dev || '', verificado: !!extra.verif, instalado: !!extra.inst, versao: extra.ver || '', tamanho: extra.tam || 0, tags: extra.tags || '' });
    this.lojaApps = [
      L('com.obsproject.Studio', 'OBS Studio', 'Grave a tela e faça lives', '#302e31', 'O', { dev: 'OBS Project', verif: true, ver: '31.0.2', tam: 412e6, tags: 'video gravar' }),
      L('org.blender.Blender', 'Blender', 'Criação 3D livre e de código aberto', '#265787', 'B', { dev: 'Blender Foundation', verif: true, ver: '4.3.2', tam: 384e6, tags: 'graphics 3d' }),
      L('com.discordapp.Discord', 'Discord', 'Converse, jogue e passe o tempo', '#5865f2', 'D', { dev: 'Discord', ver: '0.0.131', tam: 287e6, inst: true, tags: 'chat browser' }),
      L('com.spotify.Client', 'Spotify', 'Música e podcasts', '#1db954', 'S', { dev: 'Spotify', ver: '1.2.53', tam: 211e6, inst: true, tags: 'audio video' }),
      L('org.telegram.desktop', 'Telegram', 'Mensagens rápidas e seguras', '#229ed9', 'T', { dev: 'Telegram', verif: true, ver: '5.10', tam: 168e6, tags: 'chat browser' }),
      L('com.valvesoftware.Steam', 'Steam', 'Loja e biblioteca de jogos', '#1b2838', 'S', { dev: 'Valve', ver: '1.0.0.81', tam: 41e6, tags: 'game jogos' }),
      L('com.visualstudio.code', 'Visual Studio Code', 'Editor de código', '#0f72c5', '<', { dev: 'Microsoft', ver: '1.96', tam: 356e6, tags: 'code editor' }),
      L('org.kde.krita', 'Krita', 'Pintura digital', '#3b3bb3', 'K', { dev: 'KDE', verif: true, ver: '5.2.6', tam: 189e6, tags: 'graphics desenho' }),
      L('org.libreoffice.LibreOffice', 'LibreOffice', 'Escritório completo', '#18a303', 'L', { dev: 'The Document Foundation', verif: true, ver: '24.8', tam: 912e6, tags: 'office' }),
      L('org.audacityteam.Audacity', 'Audacity', 'Edite áudio', '#1e40af', 'A', { dev: 'Audacity Team', ver: '3.7.1', tam: 79e6, tags: 'audio video' }),
      L('org.gnome.Chess', 'Xadrez', 'Jogue xadrez', '#4b5563', '♞', { dev: 'GNOME', verif: true, ver: '47.0', tam: 6e6, inst: true, tags: 'game' }),
      L('org.kde.kalzium', 'Kalzium', 'Tabela periódica', '#0e7490', 'K', { dev: 'KDE', ver: '24.12', tam: 52e6, tags: 'education' }),
    ];
    this.lojaDebian = [
      { fonte: 'debian', id: 'htop', nome: 'htop', resumo: 'Visualizador de processos interativo', versao: '3.3.0-5', tamanho: 0.4e6, instalado: false, tags: 'utility' },
      { fonte: 'debian', id: 'gimp', nome: 'gimp', resumo: 'Programa de manipulação de imagens do GNU', versao: '2.10.38', tamanho: 152e6, instalado: true, tags: 'graphics' },
      { fonte: 'debian', id: 'vlc', nome: 'vlc', resumo: 'Reprodutor multimídia', versao: '3.0.21', tamanho: 42e6, instalado: true, tags: 'video' },
    ];
    this.lojaAtualizacoes = [{ id: 'com.spotify.Client', nome: 'Spotify', versao: '1.2.55' }, { id: 'com.discordapp.Discord', nome: 'Discord', versao: '0.0.132' }];
    this.lojaTarefas = new Map();
    this.sistema = {
      nome: 'Athena System', versao: 'v53', base: 'Debian GNU/Linux 13 (trixie)', kernel: '6.12.48-amd64', sessao: 'X11 · xfwm4',
      maquina: 'Notebook do Renan', cpu: 'Intel Core i5-8250U · 8 núcleos', ram_total: '8 GB', ram_livre: '4,1 GB', gpu: 'Intel UHD Graphics 620',
      disco_total: '238 GB', disco_livre: '161 GB', resolucao: '1366 × 768 · 60 Hz', ip: '192.168.0.23', uptime: '2 h 41 min', usuario: 'renan',
      navegador: 'Chromium 131', athena: 'Athena 2.0 (Groq · Gemini · OpenRouter)',
    };
    this.arquivosRecentes = {
      'athena:arquivos': [['/home/renan/Downloads', 'Downloads', 'inode/directory'], ['/home/renan/Documentos/Faculdade', 'Faculdade', 'inode/directory'], ['/home/renan/Imagens/Capturas', 'Capturas', 'inode/directory']],
      'athena:notas': [['/home/renan/Documentos/ideias.txt', 'ideias.txt', 'text/plain'], ['/home/renan/Documentos/compras.md', 'compras.md', 'text/markdown']],
      'athena:codigo': [['/home/renan/projetos/athena/web_ui.py', 'web_ui.py', 'text/x-python'], ['/home/renan/projetos/esquadro/index.html', 'index.html', 'text/html']],
      'libreoffice-writer.desktop': [['/home/renan/Documentos/Relatório final.odt', 'Relatório final.odt', 'application/vnd.oasis.opendocument.text']],
    };
    this.abrindo = new Map();
    this.ultimoId = 0x03200000;
    this.empilha = 0;
    this.janelas = [];
    const novas = [
      ['athena:navegador', 'Navigator.firefox-esr', 'Esquadro · Sites e Sistemas — Mozilla Firefox', 120, 90, 900, 560],
      ['athena:navegador', 'Navigator.firefox-esr', 'YouTube — Mozilla Firefox', 180, 130, 860, 520, true],
      ['thunar', 'Thunar.Thunar', 'Downloads - Thunar', 420, 160, 720, 460],
      ['xfce4-terminal', 'xfce4-terminal.Xfce4-terminal', 'renan@athena: ~', 300, 260, 640, 380],
      ['torbrowser', 'Navigator.Tor Browser', 'Explore. Privately. — Tor Browser', 520, 110, 780, 520],
      ['gnome-calculator', 'gnome-calculator.Gnome-calculator', 'Calculadora', 980, 300, 300, 420],
    ];
    for (const [app_id, classe, titulo, x, y, w, h, min] of novas) this._criarJanela(app_id, classe, titulo, { x, y, largura: w, altura: h, minimizada: !!min });
    this._ativar(this.janelas[2].id);
    if (automatico) this._vida();
  }

  // ------------------------------------------------------------------ infraestrutura
  origemDe(win) { return this.janelasIframe.get(win) || { x: 0, y: 0 }; }
  monitor() {
    const { largura, altura } = this.tela, p = this.prefs;
    const hBarra = ({ p: 42, m: 50, g: 58 }[p.tamanho] || 50) + 8;   // cápsulas + 8 px de folga embaixo
    const hDoca = ({ p: 44, m: 52, g: 60 }[p.tamanho] || 52) + 16 + 12;
    const area = p.estilo === 'mac' ? { x: 0, y: 30, largura, altura: altura - 30 - (p.doca_ocultar ? 2 : hDoca) } : { x: 0, y: 0, largura, altura: altura - hBarra };
    return { indice: 0, x: 0, y: 0, largura, altura, nome: 'simulado', principal: true, area_util: area };
  }
  assinar(caminho, ouvintes) {
    if (!this.assinaturas.has(caminho)) this.assinaturas.set(caminho, new Set());
    this.assinaturas.get(caminho).add(ouvintes);
    setTimeout(() => ouvintes.aberto && ouvintes.aberto(), 0);
    return () => this.assinaturas.get(caminho).delete(ouvintes);
  }
  emitir(caminho, evento, dados) {
    for (const o of this.assinaturas.get(caminho) || []) {
      if (o[evento]) { try { o[evento](JSON.parse(JSON.stringify(dados))); } catch (e) { console.error('[sim]', e); } }
    }
  }
  comando(comando, extra = {}) { this.emitir('/api/os/shell/eventos', 'comando', { comando, ...extra }); }
  _mudouAmbiente() {
    this.versao = (this.versao || 0) + 1;
    this.emitir('/api/os/ambiente/eventos', 'estado', this.ambiente());
    this.aoMudar && this.aoMudar();
  }
  _mudouStatus() { this.emitir('/api/os/shell/eventos', 'status', this.status); }
  _mudouApps(tipo = 'apps', extra = {}) { this.emitir('/api/os/apps/eventos', tipo, { tipo, ...extra }); }

  // ------------------------------------------------------------------ janelas
  _criarJanela(app_id, classe, titulo, geo) {
    const id = '0x' + (this.ultimoId += 0x200001).toString(16).padStart(8, '0');
    const app = this.apps.find(a => a.id === app_id);
    this.janelas.push({
      id, classe, app_id, titulo, nome: app ? app.nome : titulo.split(' — ')[0], icone: app && app.icone_chave || 'app', icone_url: '', pid: 4000 + this.janelas.length,
      mesa: 0, minimizada: !!geo.minimizada, maximizada: false, tela_cheia: false, ativa: false, urgente: false,
      x: geo.x, y: geo.y, largura: geo.largura, altura: geo.altura, monitor: 0, cobre: false, empilhamento: ++this.empilha,
    });
    return id;
  }
  _j(id) { return this.janelas.find(j => j.id === id); }
  _ativar(id) {
    const j = this._j(id); if (!j) return;
    j.minimizada = false; j.urgente = false; j.empilhamento = ++this.empilha;
    for (const o of this.janelas) o.ativa = o === j;
  }
  _reativar() {
    const vis = this.janelas.filter(j => !j.minimizada).sort((a, b) => b.empilhamento - a.empilhamento);
    for (const o of this.janelas) o.ativa = false;
    if (vis[0]) vis[0].ativa = true;
  }
  ambiente() {
    const m = this.monitor();
    for (const j of this.janelas) j.cobre = !j.minimizada && (j.maximizada || j.tela_cheia);
    const ativa = this.janelas.find(j => j.ativa);
    return { ok: true, disponivel: true, versao: this.versao || 1, ativa: ativa ? ativa.id : null, monitores: [m], janelas: JSON.parse(JSON.stringify(this.janelas)) };
  }
  zonas() {
    const a = this.monitor().area_util, g = 6;
    const X = a.x + g, Y = a.y + g, W = a.largura - g * 2, H = a.altura - g * 2;
    const meio = Math.floor((W - g) / 2), terco = Math.floor((W - g * 2) / 3), alt2 = Math.floor((H - g) / 2);
    const z = (id, rotulo, x, y, largura, altura) => ({ id, rotulo, monitor: 0, x, y, largura, altura });
    const zonas = [
      z('metade-esquerda', 'Metade esquerda', X, Y, meio, H), z('metade-direita', 'Metade direita', X + meio + g, Y, W - meio - g, H),
      z('terco-1', 'Terço 1', X, Y, terco, H), z('terco-2', 'Terço 2', X + terco + g, Y, terco, H), z('terco-3', 'Terço 3', X + (terco + g) * 2, Y, W - (terco + g) * 2, H),
      z('dois-tercos-esquerda', 'Dois terços à esquerda', X, Y, terco * 2 + g, H), z('dois-tercos-direita', 'Dois terços à direita', X + terco + g, Y, W - terco - g, H),
      z('quarto-sup-esq', 'Quarto superior esquerdo', X, Y, meio, alt2), z('quarto-sup-dir', 'Quarto superior direito', X + meio + g, Y, W - meio - g, alt2),
      z('quarto-inf-esq', 'Quarto inferior esquerdo', X, Y + alt2 + g, meio, H - alt2 - g), z('quarto-inf-dir', 'Quarto inferior direito', X + meio + g, Y + alt2 + g, W - meio - g, H - alt2 - g),
      z('centro', 'Centralizar', Math.round(a.x + a.largura * 0.18), Math.round(a.y + a.altura * 0.11), Math.round(a.largura * 0.64), Math.round(a.altura * 0.78)),
      z('maximizar', 'Maximizar', 0, 0, 0, 0),
    ];
    const layouts = [
      { id: 'metade', rotulo: 'Duas metades', zonas: ['metade-esquerda', 'metade-direita'] },
      { id: 'dois-tercos', rotulo: 'Dois terços e um terço', zonas: ['dois-tercos-esquerda', 'terco-3'] },
      { id: 'tercos', rotulo: 'Três terços', zonas: ['terco-1', 'terco-2', 'terco-3'] },
      { id: 'meio-e-quartos', rotulo: 'Metade e dois quartos', zonas: ['metade-esquerda', 'quarto-sup-dir', 'quarto-inf-dir'] },
      { id: 'quartos', rotulo: 'Quatro quartos', zonas: ['quarto-sup-esq', 'quarto-sup-dir', 'quarto-inf-esq', 'quarto-inf-dir'] },
    ];
    return { ok: true, zonas, layouts };
  }
  acaoJanela(acao, id, zona) {
    const j = this._j(id);
    if (!j) return { ok: false, erro: 'janela não existe' };
    const a = this.monitor().area_util;
    if (acao === 'ativar' || acao === 'restaurar') this._ativar(id);
    else if (acao === 'minimizar') { j.minimizada = true; j.ativa = false; this._reativar(); }
    else if (acao === 'fechar') { this.janelas = this.janelas.filter(o => o !== j); this._reativar(); }
    else if (acao === 'maximizar' || (acao === 'alternar_maximizar' && !j.maximizada)) { j.antes = j.antes || { x: j.x, y: j.y, largura: j.largura, altura: j.altura }; Object.assign(j, { x: a.x, y: a.y, largura: a.largura, altura: a.altura, maximizada: true }); this._ativar(id); }
    else if (acao === 'desmaximizar' || acao === 'alternar_maximizar') { if (j.antes) Object.assign(j, j.antes); j.antes = null; j.maximizada = false; }
    else if (acao === 'tela_cheia') { j.tela_cheia = !j.tela_cheia; this._ativar(id); }
    else if (acao === 'encaixar') {
      const z = this.zonas().zonas.find(o => o.id === zona);
      if (!z) return { ok: false, erro: 'zona inválida' };
      if (z.id === 'maximizar') return this.acaoJanela('maximizar', id);
      Object.assign(j, { x: z.x, y: z.y, largura: z.largura, altura: z.altura, maximizada: false });
      this._ativar(id);
    } else return { ok: false, erro: 'ação inválida' };
    this._mudouAmbiente();
    return { ok: true };
  }

  // ------------------------------------------------------------------ apps
  _janelasDoApp(app) {
    return this.janelas.filter(j => j.app_id === app.id || (app.classe_janela && j.classe.split('.').pop().toLowerCase() === app.classe_janela.toLowerCase()));
  }
  _appsPublicos() {
    for (const a of this.apps) a.abertas = this._janelasDoApp(a).length;
    return JSON.parse(JSON.stringify(this.apps));
  }
  abrir(app_id, nova_janela, arquivos) {
    const app = this.apps.find(a => a.id === app_id);
    if (!app) return { ok: false, erro: 'App não encontrado' };
    if (app_id === 'athena:loja') { this.acaoShell('abrir_loja'); return { ok: true, feito: 'abriu' }; }
    const js = this._janelasDoApp(app).sort((a, b) => b.empilhamento - a.empilhamento);
    if (js.length && !nova_janela && !(arquivos && arquivos.length)) { this._ativar(js[0].id); this._mudouAmbiente(); return { ok: true, feito: 'focou', id: js[0].id }; }
    if (this.abrindo.has(app_id)) return { ok: true, feito: 'aguardando' };
    const ate = agora() + 8;
    this.abrindo.set(app_id, ate);
    this.recentes.push({ app_id, quando: agora(), data: new Date().toISOString() });
    this.recentes = this.recentes.slice(-12);
    this._mudouApps('abrindo', { app_id, ate });
    const falha = app.id === 'gimp.desktop' && !this._gimpTentou;   // a 1ª abertura do GIMP falha: testa o aviso
    if (falha) { this._gimpTentou = true; setTimeout(() => { this.abrindo.delete(app_id); this._mudouApps('falhou', { app_id }); }, 2600); return { ok: true, feito: 'abriu' }; }
    setTimeout(() => {
      this.abrindo.delete(app_id);
      const m = this.monitor().area_util;
      const n = this.janelas.length;
      const titulo = arquivos && arquivos.length ? arquivos[0].split('/').pop() + ' — ' + app.nome : app.nome;
      const classe = (app.classe_janela || app.id.replace('.desktop', '')) + '.' + (app.classe_janela || app.nome);
      const id = this._criarJanela(app.id, classe, titulo, { x: m.x + 80 + (n % 6) * 46, y: m.y + 40 + (n % 5) * 34, largura: 760, altura: 480 });
      this._ativar(id);
      this._mudouAmbiente();
    }, 900);
    return { ok: true, feito: 'abriu' };
  }

  // ------------------------------------------------------------------ rotas
  async rota(metodo, caminho, corpo, sinal) {
    const [min, max] = this.latencia;
    // o "compositor" (posicionar/mostrar/esconder pop-ups) é local e responde em milissegundos no sistema de verdade
    if (caminho === '/api/os/superficie') await espera(3);
    else if (max > 0) await espera(min + Math.random() * (max - min));
    if (sinal && sinal.aborted) return { ok: false, erro: 'cancelado', cancelado: true };
    this.chamadas.push({ metodo, caminho, corpo: corpo ? JSON.parse(JSON.stringify(corpo)) : undefined, quando: performance.now() });
    if (this.chamadas.length > 600) this.chamadas.splice(0, 200);
    const [rota, qs] = caminho.split('?');
    const q = new URLSearchParams(qs || '');
    const c = corpo || {};
    switch (rota) {
      case '/api/os/ambiente': return this.ambiente();
      case '/api/os/ambiente/zonas': return this.zonas();
      case '/api/os/ambiente/janela': return this.acaoJanela(c.acao, c.id, c.zona);
      case '/api/os/apps': return { ok: true, versao: this.apps.length, apps: this._appsPublicos(), fixados: JSON.parse(JSON.stringify(this.fixados)), recentes: JSON.parse(JSON.stringify(this.recentes)) };
      case '/api/os/apps/abrir': return this.abrir(c.app_id, !!c.nova_janela, c.arquivos);
      case '/api/os/apps/buscar': {
        const t = (q.get('q') || '').toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '');
        const pont = (a) => {
          const n = (a.nome + ' ' + a.nome_generico).toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '');
          if (n.startsWith(t)) return 3;
          if (n.split(/\s+/).some(p => p.startsWith(t))) return 2;
          if ((a.palavras || []).some(p => p.startsWith(t)) || (a.descricao || '').toLowerCase().includes(t)) return 1;
          return 0;
        };
        const r = this._appsPublicos().map(a => [pont(a), a]).filter(([p]) => p > 0).sort((a, b) => b[0] - a[0]).map(([, a]) => a);
        return { ok: true, apps: r.slice(0, +(q.get('limite') || 8)) };
      }
      case '/api/os/apps/recomendados': return { ok: true, apps: ['vlc.desktop', 'com.spotify.Client.desktop', 'discord.desktop', ...this.apps.filter(a => a.novo).map(a => a.id)].slice(0, +(q.get('limite') || 6)) };
      case '/api/os/apps/arquivos-recentes': {
        const l = this.arquivosRecentes[q.get('app_id')] || [];
        return { ok: true, arquivos: l.map(([caminho, nome, tipo_mime], i) => ({ caminho, nome, tipo_mime, quando: new Date(Date.now() - (i + 1) * 3.6e6).toISOString(), existe: true })) };
      }
      case '/api/os/apps/fixar': {
        const l = this.fixados[c.lista]; if (!l) return { ok: false, erro: 'lista inválida' };
        const i = l.indexOf(c.app_id);
        if (c.fixar && i < 0) l.splice(c.posicao == null ? l.length : Math.max(0, Math.min(l.length, c.posicao)), 0, c.app_id);
        if (!c.fixar && i >= 0) l.splice(i, 1);
        this._mudouApps('fixados', { lista: c.lista });
        return { ok: true };
      }
      case '/api/os/apps/ordem': {
        const l = this.fixados[c.lista];
        if (!l || !Array.isArray(c.ids) || c.ids.length !== l.length || [...c.ids].sort().join() !== [...l].sort().join()) return { ok: false, erro: 'ordem inválida' };
        this.fixados[c.lista] = [...c.ids];
        this._mudouApps('fixados', { lista: c.lista });
        return { ok: true };
      }
      case '/api/os/apps/remover': {
        const a = this.apps.find(o => o.id === c.app_id);
        if (!a || !a.removivel) return { ok: false, erro: 'Este app não pode ser removido' };
        this.apps = this.apps.filter(o => o !== a);
        for (const k of ['barra', 'menu']) this.fixados[k] = this.fixados[k].filter(x => x !== a.id);
        this._mudouApps('apps');
        return { ok: true };
      }
      case '/api/os/apps/instalaveis': return { ok: true, apps: JSON.parse(JSON.stringify(this.instalaveis)) };
      case '/api/os/apps/instalar': {
        const item = this.instalaveis.find(i => i.caminho === c.caminho);
        if (!item) return { ok: false, erro: 'só instalo arquivos da sua pasta pessoal' };
        const job = 'job' + Math.random().toString(36).slice(2, 8);
        const j = { id: job, estado: 'rodando', progresso: 0, texto: 'Abrindo o pacote', app_id: null };
        this.jobs.set(job, j);
        const t0 = Date.now();
        const passo = setInterval(() => {
          const p = Math.min(100, Math.round((Date.now() - t0) / 30));
          j.progresso = p; j.texto = p < 40 ? 'Abrindo o pacote' : p < 85 ? 'Copiando os arquivos' : 'Criando o atalho';
          if (p >= 100) {
            clearInterval(passo);
            const tor = /tor-browser/.test(item.nome_sugerido);
            const novo = tor ? appSim('athena-torbrowser.desktop', 'Tor Browser', { origem: 'baixado', icone_chave: 'tor', classe_janela: 'Tor Browser', novo: true, removivel: true, instalado_em: agora() })
              : appSim('obsidian.desktop', 'Obsidian', { origem: 'appimage', icone_url: tile('#7c5ce0', 'O'), classe_janela: 'obsidian', novo: true, removivel: true, nome_generico: 'Notas em Markdown', instalado_em: agora() });
            this.apps = this.apps.filter(a => a.id !== novo.id).concat(novo);
            if (!this.fixados.menu.includes(novo.id)) this.fixados.menu.push(novo.id);
            this.instalaveis = this.instalaveis.filter(i => i !== item);
            Object.assign(j, { estado: 'ok', texto: novo.nome + ' instalado', app_id: novo.id });
            this._mudouApps('apps');
          }
        }, 120);
        return { ok: true, job };
      }
      case '/api/os/superficie': {
        if (['abrir', 'ajustar', 'fechar', 'barra', 'forma'].includes(c.acao)) {
          const r = this.aoSuperficie ? this.aoSuperficie(c) : null;
          return { ok: true, ...(r || {}) };
        }
        return { ok: false, erro: 'ação inválida' };
      }
      case '/api/os/shell/prefs':
        if (metodo === 'GET') return { ok: true, ...this.prefs };
        for (const [k, v] of Object.entries(c)) if (k in this.prefs) this.prefs[k] = v;
        if (this.prefs.estilo !== 'mac') this.prefs.estilo = 'athena';
        this.aoPrefs && this.aoPrefs({ ...this.prefs });
        this.emitir('/api/os/shell/eventos', 'prefs', this.prefs);
        this._mudouAmbiente();
        return { ok: true, ...this.prefs };
      case '/api/os/shell/status': return { ok: true, ...JSON.parse(JSON.stringify(this.status)) };
      case '/api/os/shell/sistema': return { ok: true, ...this.sistema };
      case '/api/os/loja/vitrine': return { ok: true, vitrine: { popular: this.lojaApps.slice(0, 7), recentes: this.lojaApps.slice(7) } };
      case '/api/os/loja/buscar': {
        const t = (q.get('q') || '').toLowerCase(), fonte = q.get('fonte') || 'todas';
        const r = this.lojaApps.concat(this.lojaDebian).filter(a => (fonte === 'todas' || a.fonte === fonte) && t.split(/\s+/).some(p => (a.nome + ' ' + a.resumo + ' ' + a.id + ' ' + (a.tags || '')).toLowerCase().includes(p)));
        return { ok: true, apps: r };
      }
      case '/api/os/loja/atualizacoes': return { ok: true, atualizacoes: this.lojaAtualizacoes.map(u => ({ ...u })) };
      case '/api/os/loja/tarefas': return { ok: true, tarefas: [...this.lojaTarefas.values()].map(t => ({ ...t })) };
      case '/api/os/loja/instalar': case '/api/os/loja/remover': case '/api/os/loja/atualizar': {
        const tipo = rota.split('/').pop();
        const id = 'tl' + Math.random().toString(36).slice(2, 8);
        const t = { id, tipo, fonte: c.fonte || 'flathub', app: c.id || 'todos', estado: 'fila', progresso: 0, texto: 'Na fila…' };
        this.lojaTarefas.set(id, t);
        const t0 = Date.now() + 500;
        const passo = setInterval(() => {
          const p = Math.round((Date.now() - t0) / 35);
          if (p < 0) return;
          t.estado = 'rodando'; t.progresso = Math.min(100, p); t.texto = tipo === 'remover' ? 'Removendo' : 'Baixando e instalando';
          if (p >= 100) {
            clearInterval(passo); t.estado = 'ok'; t.texto = 'Pronto';
            for (const a of this.lojaApps.concat(this.lojaDebian)) if (a.id === c.id) a.instalado = tipo !== 'remover';
            if (tipo === 'atualizar') this.lojaAtualizacoes = c.id ? this.lojaAtualizacoes.filter(u => u.id !== c.id) : [];
          }
        }, 100);
        return { ok: true, tarefa: id };
      }
      case '/api/os/shell/acao': return this.acaoShell(c.acao, c.valor);
      default:
        if (rota.startsWith('/api/os/apps/instalacao/')) {
          const j = this.jobs.get(rota.split('/').pop());
          return j ? { ok: true, ...j } : { ok: false, erro: 'Job não encontrado' };
        }
        return { ok: false, erro: 'rota desconhecida na demonstração: ' + rota };
    }
  }
  acaoShell(acao, valor) {
    const s = this.status;
    this.aoAcao && this.aoAcao(acao, valor);
    switch (acao) {
      case 'wifi_alternar': s.wifi.ligado = !s.wifi.ligado; s.wifi.conectado = s.wifi.ligado; break;
      case 'bt_alternar': s.bluetooth.ligado = !s.bluetooth.ligado; break;
      case 'volume': s.volume.nivel = Math.max(0, Math.min(100, Math.round(+valor || 0))); s.volume.mudo = false; break;
      case 'mudo_alternar': s.volume.mudo = !s.volume.mudo; break;
      case 'brilho': s.brilho.nivel = Math.max(5, Math.min(100, Math.round(+valor || 0))); break;
      case 'nao_perturbe_alternar': s.nao_perturbe = !s.nao_perturbe; break;
      case 'vpn_alternar': s.vpn.ativa = !s.vpn.ativa; break;
      case 'aviao_alternar': { const liga = s.wifi.ligado || s.bluetooth.ligado; s.wifi.ligado = s.wifi.conectado = !liga; s.bluetooth.ligado = !liga; break; }
      case 'ouvir_alternar': s.athena.ouvindo = !s.athena.ouvindo; break;
      case 'midia_alternar': s.midia.tocando = !s.midia.tocando; break;
      case 'midia_anterior': case 'midia_proxima': {
        const fx = [['Lofi para estudar', 'Lofi Girl · YouTube', '#e0447c'], ['Noite em Recife', 'Chillhop · Spotify', '#2f7fe0'], ['Chuva e café', 'Ambient · YouTube', '#0e9f8e']];
        const i = (fx.findIndex(x => x[0] === s.midia.titulo) + (acao === 'midia_proxima' ? 1 : fx.length - 1)) % fx.length;
        Object.assign(s.midia, { titulo: fx[i][0], artista: fx[i][1], cor: fx[i][2], tocando: true }); break;
      }
      case 'captura_tela': break;
      case 'mostrar_area_trabalho':
        if (valor === 'previa' || valor === 'fim_previa') break;
        if (this.janelas.some(j => !j.minimizada)) { this._areaAntes = this.janelas.filter(j => !j.minimizada).map(j => j.id); for (const j of this.janelas) { j.minimizada = true; j.ativa = false; } }
        else { for (const id of this._areaAntes || []) { const j = this._j(id); if (j) j.minimizada = false; } this._reativar(); }
        this._mudouAmbiente();
        break;
      case 'sobre': case 'abrir_loja': {
        const [app_id, classe, titulo, w, h] = acao === 'sobre' ? ['athena:sobre', 'athena-sobre.Athena-sobre', 'Sobre este sistema', 620, 640] : ['athena:loja', 'athena-loja.Athena-loja', 'Loja de apps', 980, 640];
        const ja = this.janelas.find(j => j.app_id === app_id);
        if (ja) this._ativar(ja.id);
        else {
          const m = this.monitor().area_util;
          const id = this._criarJanela(app_id, classe, titulo, { x: Math.round(m.x + (m.largura - w) / 2), y: Math.round(m.y + Math.max(8, (m.altura - h) / 2)), largura: w, altura: Math.min(h, m.altura - 16) });
          this._j(id).icone = acao === 'sobre' ? 'info' : 'loja';
          this._ativar(id);
        }
        this._mudouAmbiente();
        break;
      }
      case 'fechar_sobre': { const j = this.janelas.find(o => o.app_id === 'athena:sobre'); if (j) this.acaoJanela('fechar', j.id); break; }
      case 'bloquear': case 'suspender': case 'reiniciar': case 'desligar': case 'sair': case 'abrir_config': case 'abrir_config_pagina':
      case 'abrir_athena': case 'perguntar_athena': case 'abrir_notificacoes': case 'abrir_tarefas': case 'forcar_encerrar':
        break;
      default: return { ok: false, erro: 'ação inválida' };
    }
    this._mudouStatus();
    return { ok: true };
  }

  // ------------------------------------------------------------------ a demonstração "vive"
  _vida() {
    this._vivo = setInterval(() => {
      this.status.athena.falando = true; this._mudouStatus();
      setTimeout(() => { this.status.athena.falando = false; this._mudouStatus(); }, 4000);
    }, 20000);
    const titulos = ['YouTube — Mozilla Firefox', 'Música lofi para estudar - YouTube — Mozilla Firefox', 'Novidades do Debian 13 - YouTube — Mozilla Firefox'];
    let k = 0;
    this._vivo2 = setInterval(() => {
      const j = this.janelas.find(o => o.titulo.includes('YouTube'));
      if (j) { j.titulo = titulos[++k % titulos.length]; this._mudouAmbiente(); }
    }, 13000);
  }
  parar() { clearInterval(this._vivo); clearInterval(this._vivo2); }
  // atalhos para os botões da demonstração
  simularAbrir(app_id = 'vlc.desktop') { return this.abrir(app_id, true); }
  simularFecharUma() { const j = this.janelas.find(o => o.ativa) || this.janelas[this.janelas.length - 1]; if (j) this.acaoJanela('fechar', j.id); }
  simularUrgente() { const j = this.janelas.find(o => !o.ativa); if (j) { j.urgente = true; this._mudouAmbiente(); } }
  simularFala(seg = 4) { this.status.athena.falando = true; this._mudouStatus(); setTimeout(() => { this.status.athena.falando = false; this._mudouStatus(); }, seg * 1000); }
  simularInstalarNovo() {
    const id = 'org.gnome.Calendar.desktop';
    if (!this.apps.some(a => a.id === id)) {
      this.apps.push(appSim(id, 'Agenda', { icone_url: tile('#2f9e8f', 'A'), origem: 'flatpak', novo: true, removivel: true, nome_generico: 'Calendário', instalado_em: agora() }));
      this.fixados.menu.push(id);
      this._mudouApps('apps');
    }
  }
  mudarAcento(hex) { this.status.acento = hex; this.status.athena.modo = hex.toLowerCase() === '#ff0000' ? 'evil' : hex.toLowerCase() === '#00ff41' ? 'medio' : 'bom'; this._mudouStatus(); }
}
