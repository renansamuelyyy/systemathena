// Athena Shell · conjunto de ícones próprio (viewBox 24, traço 1.8, pontas redondas, currentColor).
// Tudo é texto SVG em linha: sem arquivos, sem rede, e o ícone herda a cor do botão.

const P = {
  // ---------------------------------------------------------------- apps embutidos
  navegador: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c2.6 2.5 3.9 5.5 3.9 9s-1.3 6.5-3.9 9c-2.6-2.5-3.9-5.5-3.9-9S9.4 5.5 12 3z"/>',
  arquivos: '<path d="M3.5 7.5A2 2 0 0 1 5.5 5.5h4l2 2.2h7a2 2 0 0 1 2 2v7.8a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z"/><path d="M3.5 10.5h17"/>',
  terminal: '<rect x="3" y="4.5" width="18" height="15" rx="2.5"/><path d="M7 9.5l3 2.5-3 2.5M12.5 15h4.5"/>',
  codigo: '<path d="M8.5 7.5L4 12l4.5 4.5M15.5 7.5L20 12l-4.5 4.5M13.6 5l-3.2 14"/>',
  fotos: '<rect x="3" y="4.5" width="18" height="15" rx="2.5"/><circle cx="9" cy="10" r="1.8"/><path d="M4 17.5l5-4.6 3.6 3.2 2.9-2.4 4.5 3.8"/>',
  notas: '<path d="M6 3.5h8.5L19 8v12.5H6z"/><path d="M14 3.5V8h5M9 12h7M9 15.5h7M9 9h3"/>',
  som: '<path d="M4 9.5h3.5L12 5.5v13l-4.5-4H4z"/><path d="M15.5 9a4.3 4.3 0 0 1 0 6M18 6.5a8 8 0 0 1 0 11"/>',
  tor: '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="5.6"/><circle cx="12" cy="12" r="2.3"/>',
  wifi: '<path d="M2.5 9a14 14 0 0 1 19 0M5.5 12.3a9.5 9.5 0 0 1 13 0M8.6 15.5a5 5 0 0 1 6.8 0"/><circle cx="12" cy="18.6" r="1" fill="currentColor"/>',
  app: '<rect x="4" y="4" width="7" height="7" rx="1.8"/><rect x="13" y="4" width="7" height="7" rx="1.8"/><rect x="4" y="13" width="7" height="7" rx="1.8"/><rect x="13" y="13" width="7" height="7" rx="1.8"/>',
  instalar: '<path d="M12 3.5v11M7.5 10l4.5 4.5 4.5-4.5"/><path d="M4.5 15.5v2.5a2 2 0 0 0 2 2h11a2 2 0 0 0 2-2v-2.5"/>',
  musica: '<path d="M9 17.5V6l11-2v11.5"/><circle cx="6.5" cy="17.5" r="2.5"/><circle cx="17.5" cy="15.5" r="2.5"/>',
  config: '<circle cx="12" cy="12" r="3"/><path d="M19.4 13.5a7.6 7.6 0 0 0 0-3l2-1.6-2-3.4-2.4.9a7.7 7.7 0 0 0-2.6-1.5L14 2.5h-4l-.4 2.4A7.7 7.7 0 0 0 7 6.4l-2.4-.9-2 3.4 2 1.6a7.6 7.6 0 0 0 0 3l-2 1.6 2 3.4 2.4-.9a7.7 7.7 0 0 0 2.6 1.5l.4 2.4h4l.4-2.4a7.7 7.7 0 0 0 2.6-1.5l2.4.9 2-3.4z"/>',
  loja: '<path d="M4.5 8.5h15l-1.2 11a1.6 1.6 0 0 1-1.6 1.5H7.3a1.6 1.6 0 0 1-1.6-1.5z"/><path d="M8.5 10.5V7a3.5 3.5 0 0 1 7 0v3.5"/>',
  // ---------------------------------------------------------------- interface
  busca: '<circle cx="10.5" cy="10.5" r="6.5"/><path d="M15.5 15.5L20.5 20.5"/>',
  energia: '<path d="M12 3v8.5"/><path d="M6.6 6.5a8 8 0 1 0 10.8 0"/>',
  desligar: '<path d="M12 3v8.5"/><path d="M6.6 6.5a8 8 0 1 0 10.8 0"/>',
  reiniciar: '<path d="M4.5 12a7.5 7.5 0 1 0 2.3-5.4"/><path d="M4.5 4v4.5H9"/>',
  suspender: '<path d="M19.5 14.2A8 8 0 0 1 9.8 4.5a8 8 0 1 0 9.7 9.7z"/>',
  bloquear: '<rect x="5" y="10.5" width="14" height="10" rx="2.2"/><path d="M8 10.5V8a4 4 0 0 1 8 0v2.5"/><circle cx="12" cy="15.5" r="1.2" fill="currentColor"/>',
  sair: '<path d="M14 4.5h3.5a2 2 0 0 1 2 2v11a2 2 0 0 1-2 2H14"/><path d="M10 8l-4 4 4 4M6 12h9.5"/>',
  sino: '<path d="M6 16.5V11a6 6 0 0 1 12 0v5.5l1.5 1.5h-15z"/><path d="M10 20.5a2.2 2.2 0 0 0 4 0"/>',
  'sino-off': '<path d="M8.3 5.8A6 6 0 0 1 18 11v4M6 11v5.5L4.5 18H16"/><path d="M10 20.5a2.2 2.2 0 0 0 4 0M3.5 3.5l17 17"/>',
  'wifi-off': '<path d="M2.5 9a14 14 0 0 1 5.7-3.2M12.8 5a14 14 0 0 1 8.7 4M5.5 12.3a9.5 9.5 0 0 1 4-2.2M15.5 10.8a9.4 9.4 0 0 1 3 1.5M8.6 15.5a5 5 0 0 1 6.8 0"/><circle cx="12" cy="18.6" r="1" fill="currentColor"/><path d="M3.5 3.5l17 17"/>',
  'volume-mudo': '<path d="M4 9.5h3.5L12 5.5v13l-4.5-4H4z"/><path d="M16 9.5l5 5M21 9.5l-5 5"/>',
  'bateria-carregando': '<rect x="2.5" y="7" width="17" height="10" rx="2.2"/><path d="M21.5 10.5v3"/><path d="M11.8 8.6L8.8 12.4h3.4l-1 3.2 3-3.8h-3.4z" fill="currentColor" stroke="none"/>',
  bluetooth: '<path d="M7 7.5l10 9-5 4v-17l5 4-10 9"/>',
  'bluetooth-off': '<path d="M7 7.5l4 3.6M13.5 13.4l3.5 3.1-5 4v-7.2M12 10.3V3.5l5 4-2.6 2.1"/><path d="M3.5 3.5l17 17"/>',
  fixar: '<path d="M9 3.5h6l-1 5 3.5 3.5v1.5h-11V12L10 8.5z"/><path d="M12 13.5v7"/>',
  desafixar: '<path d="M9 3.5h6l-1 5 3.5 3.5v1.5h-4M8.5 13.5h-2V12L9 9.5"/><path d="M12 13.5v7M3.5 3.5l17 17"/>',
  fechar: '<path d="M6.5 6.5l11 11M17.5 6.5l-11 11"/>',
  'nova-janela': '<rect x="3.5" y="5" width="13" height="13" rx="2.2"/><path d="M19.5 9v9.5a2 2 0 0 1-2 2H8M10 9v5.5M7.2 11.7h5.6"/>',
  minimizar: '<path d="M6 12h12"/>',
  maximizar: '<rect x="5.5" y="5.5" width="13" height="13" rx="2.2"/>',
  centralizar: '<rect x="3.5" y="4.5" width="17" height="15" rx="2.2"/><rect x="8" y="8.5" width="8" height="7" rx="1.2"/>',
  encaixe: '<rect x="3.5" y="4.5" width="17" height="15" rx="2.2"/><path d="M12 4.5v15M12 12h8.5"/>',
  mais: '<path d="M12 5.5v13M5.5 12h13"/>',
  'seta-dir': '<path d="M9.5 6l6 6-6 6"/>',
  'seta-esq': '<path d="M14.5 6l-6 6 6 6"/>',
  'seta-cima': '<path d="M6 14.5l6-6 6 6"/>',
  'seta-baixo': '<path d="M6 9.5l6 6 6-6"/>',
  calendario: '<rect x="3.5" y="5" width="17" height="15.5" rx="2.4"/><path d="M3.5 9.5h17M8 3v4M16 3v4"/>',
  teclado: '<rect x="2.5" y="6" width="19" height="12" rx="2.2"/><path d="M6 9.5h.01M9.3 9.5h.01M12.6 9.5h.01M15.9 9.5h.01M18 9.5h.01M6 12.5h.01M18 12.5h.01M8.5 15h7"/>',
  lixeira: '<path d="M4.5 6.5h15M9.5 6.5V4.5h5v2M6.5 6.5l.9 13a1.6 1.6 0 0 0 1.6 1.5h6a1.6 1.6 0 0 0 1.6-1.5l.9-13M10 10.5v6M14 10.5v6"/>',
  'mostrar-area': '<rect x="3.5" y="4.5" width="17" height="15" rx="2.2"/><path d="M3.5 15.5h17"/>',
  'todas-janelas': '<rect x="3.5" y="4.5" width="7.5" height="7" rx="1.6"/><rect x="13" y="4.5" width="7.5" height="7" rx="1.6"/><rect x="3.5" y="13.5" width="7.5" height="6" rx="1.6"/><rect x="13" y="13.5" width="7.5" height="6" rx="1.6"/>',
  vpn: '<path d="M12 3l7.5 3v5.5c0 4.6-3.2 8.2-7.5 9.5-4.3-1.3-7.5-4.9-7.5-9.5V6z"/><path d="M9 12l2.2 2.2L15.5 10"/>',
  aviao: '<path d="M10.5 3.5c0-.8.7-1.5 1.5-1.5s1.5.7 1.5 1.5V9l7 4v2l-7-2v4.5l2 1.5v1.5L12 20l-3.5 1.5V20l2-1.5V13l-7 2v-2l7-4z"/>',
  lua: '<path d="M19.5 14.2A8 8 0 0 1 9.8 4.5a8 8 0 1 0 9.7 9.7z"/>',
  sol: '<circle cx="12" cy="12" r="3.8"/><path d="M12 2.8v2M12 19.2v2M2.8 12h2M19.2 12h2M5.5 5.5l1.4 1.4M17.1 17.1l1.4 1.4M5.5 18.5l1.4-1.4M17.1 6.9l1.4-1.4"/>',
  microfone: '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5.5 11a6.5 6.5 0 0 0 13 0M12 17.5v3.5"/>',
  arquivo: '<path d="M6.5 3.5h7.5L18.5 8v12.5h-12z"/><path d="M13.5 3.5V8h5"/>',
  pasta: '<path d="M3.5 7.5A2 2 0 0 1 5.5 5.5h4l2 2.2h7a2 2 0 0 1 2 2v7.8a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z"/>',
  imagem: '<rect x="3.5" y="4.5" width="17" height="15" rx="2.4"/><circle cx="9" cy="10" r="1.7"/><path d="M4.5 17.5l5-4.5 3.5 3 3-2.5 4 3.5"/>',
  video: '<rect x="3" y="6" width="13" height="12" rx="2.2"/><path d="M16 10.5l5-3v9l-5-3"/>',
  documento: '<path d="M6.5 3.5h7.5L18.5 8v12.5h-12z"/><path d="M13.5 3.5V8h5M9 12h6.5M9 15.5h6.5"/>',
  tarefas: '<path d="M3.5 18.5h17"/><path d="M5 15.5l4-5 3.5 3 6.5-7.5"/>',
  info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v5.5M12 7.8v.2"/>',
  athena: '<circle cx="12" cy="12" r="8.5"/><ellipse cx="12" cy="12" rx="8.5" ry="3.4"/><path d="M12 3.5v17"/>',
  alerta: '<path d="M12 4l9 15.5H3z"/><path d="M12 10v4.5M12 17v.2"/>',
  check: '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
  calculadora: '<rect x="5" y="2.5" width="14" height="19" rx="3"/><rect x="8" y="5.5" width="8" height="3.5" rx="1"/><path d="M8.5 12.5h.01M12 12.5h.01M15.5 12.5h.01M8.5 15.5h.01M12 15.5h.01M15.5 15.5v3M8.5 18.5h.01M12 18.5h.01" stroke-width="2.4"/>',
  captura: '<path d="M4 8V6a2 2 0 0 1 2-2h2M16 4h2a2 2 0 0 1 2 2v2M20 16v2a2 2 0 0 1-2 2h-2M8 20H6a2 2 0 0 1-2-2v-2"/><path d="M8.5 9.5h1.3l1-1.5h2.4l1 1.5h1.3a1 1 0 0 1 1 1v4.3a1 1 0 0 1-1 1h-7a1 1 0 0 1-1-1v-4.3a1 1 0 0 1 1-1z"/><circle cx="12" cy="12.6" r="1.6"/>',
  contraste: '<circle cx="12" cy="12" r="8.5"/><path d="M12 3.5a8.5 8.5 0 0 1 0 17z" fill="currentColor"/>',
  tocar: '<path d="M8 5.5v13l10.5-6.5z" fill="currentColor" stroke-linejoin="round"/>',
  pausar: '<rect x="6.5" y="5" width="3.8" height="14" rx="1" fill="currentColor" stroke="none"/><rect x="13.7" y="5" width="3.8" height="14" rx="1" fill="currentColor" stroke="none"/>',
  anterior: '<path d="M11.5 7v10L4 12zM20 7v10l-7.5-5z" fill="currentColor" stroke-linejoin="round"/>',
  proxima: '<path d="M12.5 7v10L20 12zM4 7v10l7.5-5z" fill="currentColor" stroke-linejoin="round"/>',
  'volume-alto': '<path d="M4 9.5h3.5L12 5.5v13l-4.5-4H4z"/><path d="M15.5 9a4 4 0 0 1 0 6M18 6.5a7.5 7.5 0 0 1 0 11"/>',
  // clima
  nuvem: '<path d="M7 18.5h10.5a4 4 0 0 0 .6-7.95A6 6 0 0 0 6.6 9.3 4.6 4.6 0 0 0 7 18.5z"/>',
  parcial: '<circle cx="8.5" cy="8.5" r="3.2"/><path d="M8.5 2.6v1.3M3.9 4l.9.9M2.6 8.5h1.3M13.1 4l-.9.9"/><path d="M9.5 19.5h8a3.4 3.4 0 0 0 .5-6.77 5 5 0 0 0-9.4-1A3.9 3.9 0 0 0 9.5 19.5z"/>',
  chuva: '<path d="M7 15h10.5a4 4 0 0 0 .6-7.95A6 6 0 0 0 6.6 5.8 4.6 4.6 0 0 0 7 15z"/><path d="M8.5 18l-1 2.5M12.5 18l-1 2.5M16.5 18l-1 2.5"/>',
  tempestade: '<path d="M7 14.5h10.5a4 4 0 0 0 .6-7.95A6 6 0 0 0 6.6 5.3 4.6 4.6 0 0 0 7 14.5z"/><path d="M12.5 14.5l-2.2 3.6h3.2l-2 3.4"/>',
  neblina: '<path d="M4 9h16M6 13h12M4 17h16"/>',
  controles: '<rect x="3.5" y="5" width="17" height="6" rx="3"/><circle cx="16.5" cy="8" r="1.6" fill="currentColor"/><rect x="3.5" y="13" width="17" height="6" rx="3"/><circle cx="7.5" cy="16" r="1.6" fill="currentColor"/>',
};

// variações por nível: Wi-Fi 0–4, volume 0–3, bateria 0–5
const ARCO_WIFI = ['M8.6 15.5a5 5 0 0 1 6.8 0', 'M5.5 12.3a9.5 9.5 0 0 1 13 0', 'M2.5 9a14 14 0 0 1 19 0'];
for (let n = 0; n <= 4; n++) {
  const arcos = ARCO_WIFI.map((d, i) => `<path d="${d}" opacity="${i < n - 1 ? 1 : 0.28}"/>`).join('');
  P['wifi-' + n] = arcos + `<circle cx="12" cy="18.6" r="1" fill="currentColor" opacity="${n ? 1 : 0.28}"/>`;
}
const ONDA_VOL = ['M15.5 9.8a3.2 3.2 0 0 1 0 4.4', 'M17.8 7.5a6.4 6.4 0 0 1 0 9', 'M20 5.3a9.6 9.6 0 0 1 0 13.4'];
for (let n = 0; n <= 3; n++) {
  P['volume-' + n] = '<path d="M4 9.5h3.5L12 5.5v13l-4.5-4H4z"/>' + ONDA_VOL.slice(0, n).map(d => `<path d="${d}"/>`).join('');
}
for (let n = 0; n <= 5; n++) {
  const w = (13 * n) / 5;
  P['bateria-' + n] = '<rect x="2.5" y="7" width="17" height="10" rx="2.2"/><path d="M21.5 10.5v3"/>' +
    (n ? `<rect x="4.5" y="9" width="${w.toFixed(1)}" height="6" rx="1" fill="currentColor" stroke="none"/>` : '');
}

export const NOMES = Object.keys(P);

// ====================================================================== ícones coloridos (estilo macOS)
// Desenho próprio: quadrado arredondado com degradê e o glifo em branco. Sem amarelo nem laranja.
const CORES = {
  navegador: ['#5aa9ff', '#1d4ed8'], arquivos: ['#62d6ff', '#0a74c0'], terminal: ['#2b3642', '#0a0f15', '#4fffb0'],
  codigo: ['#8e80ff', '#4733d6'], notas: ['#3ddbc4', '#0b8a7b'], fotos: ['#ff86c0', '#c0185a'], musica: ['#ff6f91', '#cf1748'],
  som: ['#45e08d', '#10914a'], tor: ['#b07ad0', '#5a2b78'], config: ['#aab3bf', '#4e5865'], loja: ['#62b0ff', '#2257e6'],
  instalar: ['#62b0ff', '#2257e6'], app: ['#64748b', '#2a3441'], wifi: ['#5aa9ff', '#1d4ed8'], tarefas: ['#45e08d', '#10914a'],
  pasta: ['#7fd3ff', '#2f8fd6'], busca: ['#64748b', '#2a3441'], microfone: ['#13202c', '#04070b', '#4fd8ff'],
};
let modoCor = false;
/** Liga/desliga os ícones coloridos (o estilo macOS usa por padrão). Quem desenha precisa redesenhar depois. */
export function definirIconesCor(sim) { modoCor = !!sim; }
export const iconesCor = () => modoCor;

// ====================================================================== ícones em camadas de vidro
// Variações: "vidro" (claro ou escuro, segue o tema), "tinta" (vidro na cor de destaque) e "transparente" (vidro puro).
// O fundo é uma placa de vidro (degradê, aro aceso em cima e escuro embaixo, reflexo no alto) e o desenho é uma segunda
// camada de vidro por cima: traço com degradê da cor do app, uma sombra colorida embaixo e um fio de luz por cima.
let estiloIc = 'cor', temaIc = 'claro', acentoIc = '#4fd8ff';
export function definirEstiloIcones(icones, estiloBarra, tema, acento) {
  const e = icones || (estiloBarra === 'mac' ? 'cor' : 'linha');
  modoCor = e !== 'linha';
  estiloIc = ['vidro', 'tinta', 'transparente'].includes(e) ? e : 'cor';
  temaIc = tema === 'escuro' ? 'escuro' : 'claro';
  if (/^#[0-9a-f]{6}$/i.test(acento || '')) acentoIc = acento;
}
export const estiloIcones = () => `${estiloIc}-${temaIc}-${acentoIc}`;
const hexRgb = (h) => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
const misturar = (h1, h2, k) => { const a = hexRgb(h1), b = hexRgb(h2); return '#' + a.map((v, i) => Math.round(v * (1 - k) + b[i] * k).toString(16).padStart(2, '0')).join(''); };
function ladrilhoVidro(nome, id) {
  const esc = temaIc === 'escuro', v = estiloIc;
  const [a, b, g] = CORES[nome] || CORES.app;
  // a cor do desenho: a do app (o terminal e o microfone têm a cor no próprio desenho)
  let glA = g ? misturar(g, '#ffffff', 0.15) : misturar(a, '#ffffff', 0.08), glB = g ? misturar(g, '#000000', 0.35) : b;
  let b1, b2, aroA, aroB, reflexo, sombra;
  if (v === 'vidro') {
    if (esc) { b1 = '#2c3a49'; b2 = '#0c131b'; aroA = 'rgba(255,255,255,.45)'; aroB = 'rgba(255,255,255,.05)'; reflexo = 0.16; glA = misturar(glA, '#ffffff', 0.38); glB = misturar(glB.startsWith('#') ? glB : a, '#ffffff', 0.22); }
    else { b1 = '#ffffff'; b2 = '#dbe5ee'; aroA = '#ffffff'; aroB = 'rgba(20,50,80,.18)'; reflexo = 0.65; }
    sombra = `${glB}`;
  } else if (v === 'tinta') {
    b1 = misturar(acentoIc, '#ffffff', 0.3); b2 = misturar(acentoIc, '#000000', 0.32);
    aroA = 'rgba(255,255,255,.7)'; aroB = 'rgba(0,0,0,.12)'; reflexo = 0.38; glA = '#ffffff'; glB = 'rgba(255,255,255,.78)'; sombra = misturar(acentoIc, '#000000', 0.55);
  } else {   // transparente (no claro, o desenho ganha uma sombra mais forte para ler bem sobre o vidro claro)
    b1 = esc ? 'rgba(255,255,255,.2)' : 'rgba(255,255,255,.34)'; b2 = esc ? 'rgba(255,255,255,.05)' : 'rgba(255,255,255,.1)';
    aroA = 'rgba(255,255,255,.9)'; aroB = 'rgba(255,255,255,.18)'; reflexo = 0.42; glA = '#ffffff'; glB = 'rgba(255,255,255,.72)'; sombra = '#0a1a2a';
  }
  const defs = `<defs>
    <linearGradient id="${id}b" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${b1}"/><stop offset="1" stop-color="${b2}"/></linearGradient>
    <linearGradient id="${id}r" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${aroA}"/><stop offset=".55" stop-color="${aroB}"/><stop offset="1" stop-color="${aroB}"/></linearGradient>
    <radialGradient id="${id}h" cx=".5" cy="0" r=".75"><stop offset="0" stop-color="#fff" stop-opacity="${reflexo}"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient>
    <linearGradient id="${id}g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${glA}"/><stop offset="1" stop-color="${glB}"/></linearGradient>
    <filter id="${id}f" x="-30%" y="-30%" width="160%" height="170%"><feDropShadow dx="0" dy="1.1" stdDeviation="1.1" flood-color="${sombra}" flood-opacity="${v === 'vidro' && !esc ? 0.38 : v === 'transparente' && !esc ? 0.6 : 0.45}"/></filter>
  </defs>`;
  const placa = `<rect x="2" y="2" width="44" height="44" rx="11.5" fill="url(#${id}b)"/><rect x="2" y="2" width="44" height="22" rx="11.5" fill="url(#${id}h)"/>` +
    `<rect x="2.6" y="2.6" width="42.8" height="42.8" rx="11" fill="none" stroke="url(#${id}r)" stroke-width="1.2"/><!--f-->`;
  const caminho = P[nome] || P.app;
  let desenho;
  if (nome === 'apps') {
    const cs = ['#4fd8ff', '#4fffb0', '#5aa9ff', '#45e08d', '#62d6ff', '#3ddbc4', '#ff6f91', '#62b0ff', '#4fd8ff'];
    desenho = `<g filter="url(#${id}f)">${cs.map((c, i) => `<rect x="${12.5 + (i % 3) * 9.3}" y="${12.5 + Math.floor(i / 3) * 9.3}" width="6.4" height="6.4" rx="2.2" fill="${v === 'vidro' ? c : glA}" fill-opacity="${v === 'vidro' ? 1 : 0.92}"/>`).join('')}</g>`;
  } else if (nome === 'athena' || nome === 'microfone') {
    desenho = `<g transform="translate(6 6) scale(1.5)" fill="${v === 'vidro' ? (esc ? '#4fd8ff' : '#0b86b8') : glA}" filter="url(#${id}f)">${esferaAthena().replace(/^<svg[^>]*>/, '').replace(/<\/svg>$/, '')}</g>`;
  } else {
    // a camada do desenho: traço com degradê + um fio de luz por cima (um pouco para cima e para a esquerda)
    desenho = `<g transform="translate(9.6 9.6) scale(1.2)" fill="none" stroke-linecap="round" stroke-linejoin="round">
      <g stroke="url(#${id}g)" stroke-width="2.3" filter="url(#${id}f)">${caminho}</g>
      <g stroke="#fff" stroke-opacity="${v === 'vidro' && !esc ? 0.7 : 0.5}" stroke-width=".7" transform="translate(-.32 -.42)">${caminho}</g></g>`;
  }
  return defs + placa + desenho;
}

const bloco = (id, a, b) => `<defs><linearGradient id="${id}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${a}"/><stop offset="1" stop-color="${b}"/></linearGradient></defs>`;
let seqGrad = 0;
/** Ícone colorido de app (SVG 48×48). */
export function ladrilho(nome) {
  const id = 'g' + (++seqGrad).toString(36);
  const fundo = (a, b) => `${bloco(id, a, b)}<rect x="2" y="2" width="44" height="44" rx="11.5" fill="url(#${id})"/><rect x="2.5" y="2.5" width="43" height="43" rx="11" fill="none" stroke="rgba(255,255,255,.22)"/><!--f-->`;
  const glifo = (n, cor = '#fff', larg = 2) => `<g transform="translate(9.6 9.6) scale(1.2)" fill="none" stroke="${cor}" stroke-width="${larg}" stroke-linecap="round" stroke-linejoin="round">${P[n] || P.app}</g>`;
  let corpo;
  if (estiloIc !== 'cor' && nome !== 'lixeira' && nome !== 'downloads' && nome !== 'tor') {
    corpo = ladrilhoVidro(nome, id);
  } else if (nome === 'apps') {
    // lançador: 3×3 pontos coloridos sobre o escuro
    const cs = ['#4fd8ff', '#4fffb0', '#ff86c0', '#8e80ff', '#5aa9ff', '#45e08d', '#b07ad0', '#62d6ff', '#ff6f91'];
    corpo = fundo('#3a4553', '#161d26') + cs.map((c, i) => `<rect x="${12 + (i % 3) * 9.5}" y="${12 + Math.floor(i / 3) * 9.5}" width="6.5" height="6.5" rx="2" fill="${c}"/>`).join('');
  } else if (nome === 'lixeira') {
    corpo = `${bloco(id, 'rgba(225,235,245,.55)', 'rgba(150,165,180,.35)')}<path d="M13 15h22l-2.2 25a3 3 0 0 1-3 2.7H18.2a3 3 0 0 1-3-2.7z" fill="url(#${id})" stroke="rgba(255,255,255,.6)"/><rect x="11" y="11" width="26" height="5" rx="2.5" fill="rgba(235,242,250,.75)"/><path d="M19.5 20v17M24 20v17M28.5 20v17" stroke="rgba(255,255,255,.55)" stroke-width="1.6" stroke-linecap="round"/>`;
  } else if (nome === 'downloads') {
    corpo = `${bloco(id, '#8fdcff', '#3a9be0')}<path d="M5 14a4 4 0 0 1 4-4h10l4 4h16a4 4 0 0 1 4 4v18a4 4 0 0 1-4 4H9a4 4 0 0 1-4-4z" fill="url(#${id})"/><path d="M5 19h38" stroke="rgba(255,255,255,.35)"/><path d="M24 22v11M19.5 28.5L24 33l4.5-4.5" fill="none" stroke="rgba(10,40,70,.55)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>`;
  } else if (nome === 'athena' || nome === 'microfone') {
    corpo = fundo('#16232f', '#05090e') + `<g transform="translate(6 6) scale(1.5)" fill="#4fd8ff">${esferaAthena().replace(/^<svg[^>]*>/, '').replace(/<\/svg>$/, '')}</g>`;
  } else {
    const [a, b, g] = CORES[nome] || CORES.app;
    corpo = fundo(a, b) + glifo(nome, g || '#fff', 2);
  }
  // o desenho por cima do fundo fica num grupo próprio (.gl): ao abrir o app ele some e "renasce" girando
  const k = corpo.indexOf('<!--f-->');
  corpo = k >= 0 ? `${corpo.slice(0, k)}<g class="gl">${corpo.slice(k + 8)}</g>` : `<g class="gl">${corpo}</g>`;
  return `<svg class="ic ladrilho" viewBox="0 0 48 48" aria-hidden="true">${corpo}</svg>`;
}

/** SVG de interface, como texto. `extra` vai no atributo class. */
export function svg(nome, extra = '') {
  const d = P[nome] || P.app;
  return `<svg class="ic ${extra}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
}
export const temIcone = (nome) => !!nome && Object.prototype.hasOwnProperty.call(P, nome);

/** Escapa texto vindo de fora (títulos de janela, nomes de apps e arquivos) para usar em HTML. */
export function esc(t) {
  return String(t ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

const ehTor = (app) => !!app && (app.icone_chave === 'tor' || /torbrowser|tor-browser/i.test(app.id || '') || app.app_id === 'torbrowser');

/**
 * Ícone de app. Embutidos da Athena e ícones que o conjunto conhece: SVG próprio no quadrado de acento (o Tor em roxo).
 * Os outros: a imagem do servidor; se ela falhar, o SVG "app" entra no mesmo quadrado, sem mudar o tamanho.
 */
export function iconeApp(app, classe = '') {
  if (!app) return modoCor ? `<span class="icq cor ${classe}">${ladrilho('app')}</span>` : `<span class="icq ${classe}">${svg('app')}</span>`;
  const chave = app.icone_chave;
  if (modoCor) {
    if (ehTor(app)) return `<span class="icq cor ${classe}">${ladrilho('tor')}</span>`;
    if (app.origem === 'athena' || temIcone(chave)) return `<span class="icq cor ${classe}">${ladrilho(temIcone(chave) ? chave : 'app')}</span>`;
    if (app.icone_url) return `<span class="icq img ${classe}"><img src="${esc(app.icone_url)}" alt="" decoding="async" loading="lazy" draggable="false" data-reserva="app"></span>`;
    return `<span class="icq cor ${classe}">${ladrilho('app')}</span>`;
  }
  if (ehTor(app)) return `<span class="icq tor ${classe}">${svg('tor')}</span>`;
  if (app.origem === 'athena' || temIcone(chave)) return `<span class="icq ${classe}">${svg(temIcone(chave) ? chave : 'app')}</span>`;
  if (app.icone_url) return `<span class="icq img ${classe}"><img src="${esc(app.icone_url)}" alt="" decoding="async" loading="lazy" draggable="false" data-reserva="app"></span>`;
  return `<span class="icq ${classe}">${svg('app')}</span>`;
}

/** Ícone de janela: o que o programa publica no X; sem ele, o do app; sem app, o genérico. */
export function iconeJanela(janela, app, classe = '') {
  if (janela && janela.app_id === 'torbrowser') return modoCor ? `<span class="icq cor ${classe}">${ladrilho('tor')}</span>` : `<span class="icq tor ${classe}">${svg('tor')}</span>`;
  if (modoCor && app && !janela.icone_url) return iconeApp(app, classe);
  if (janela && janela.icone_url) return `<span class="icq img ${classe}"><img src="${esc(janela.icone_url)}" alt="" decoding="async" draggable="false" data-reserva="${esc(app && temIcone(app.icone_chave) ? app.icone_chave : 'app')}"></span>`;
  if (app) return iconeApp(app, classe);
  if (janela && temIcone(janela.icone)) return modoCor ? `<span class="icq cor ${classe}">${ladrilho(janela.icone)}</span>` : `<span class="icq ${classe}">${svg(janela.icone)}</span>`;
  return modoCor ? `<span class="icq cor ${classe}">${ladrilho('app')}</span>` : `<span class="icq ${classe}">${svg('app')}</span>`;
}

/** Troca imagens quebradas pelo SVG de reserva (um ouvinte só, na captura: "error" não borbulha). */
export function protegerImagens(raiz = document) {
  raiz.addEventListener('error', (e) => {
    const im = e.target;
    if (!(im instanceof HTMLImageElement) || !im.dataset.reserva) return;
    const caixa = im.parentElement;
    if (!caixa) return;
    caixa.classList.remove('img');
    if (modoCor) { caixa.classList.add('cor'); caixa.innerHTML = ladrilho(im.dataset.reserva); } else caixa.innerHTML = svg(im.dataset.reserva);
  }, true);
}

/** Ícone por tipo de arquivo (lista de recentes). */
export function iconeMime(mime = '') {
  if (mime === 'inode/directory') return svg('pasta');
  if (mime.startsWith('image/')) return svg('imagem');
  if (mime.startsWith('video/')) return svg('video');
  if (mime.startsWith('audio/')) return svg('musica');
  if (/pdf|document|text|msword|opendocument/.test(mime)) return svg('documento');
  return svg('arquivo');
}

/**
 * Esfera da Athena (botão Iniciar): pontos distribuídos numa esfera (espiral de Fibonacci), inclinada e projetada;
 * os de trás menores e mais apagados, como a esfera da tela principal. Pulsa com o acento quando a Athena fala
 * (classe "fala" no botão; a animação é só transform/opacity no grupo).
 */
const _esferas = new Map();
export function esferaAthena(N = 46) {
  if (_esferas.has(N)) return _esferas.get(N);
  const R = 9.6, ax = 0.42, ay = 0.5;
  // com muitos pontos, cada ponto fica menor (a esfera continua leve e definida)
  const k = Math.sqrt(46 / N);
  const pts = [];
  for (let i = 0; i < N; i++) {
    const y = 1 - (i / (N - 1)) * 2, r = Math.sqrt(1 - y * y), t = i * 2.39996323;
    let x = Math.cos(t) * r, z = Math.sin(t) * r, yy = y;
    // inclina (eixo x) e gira (eixo y) para não parecer um globo de pé
    [yy, z] = [yy * Math.cos(ax) - z * Math.sin(ax), yy * Math.sin(ax) + z * Math.cos(ax)];
    [x, z] = [x * Math.cos(ay) + z * Math.sin(ay), -x * Math.sin(ay) + z * Math.cos(ay)];
    const f = (z + 1) / 2;   // 0 = atrás, 1 = na frente
    pts.push([z, `<circle cx="${(12 + x * R).toFixed(2)}" cy="${(12 + yy * R).toFixed(2)}" r="${((0.42 + f * 0.62) * Math.max(0.55, k)).toFixed(2)}" opacity="${(0.22 + f * 0.78).toFixed(2)}"/>`]);
  }
  pts.sort((a, b) => a[0] - b[0]);   // os da frente por cima
  const svgTxt = `<svg class="ic esfera" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><g class="pontos">${pts.map(p => p[1]).join('')}</g></svg>`;
  _esferas.set(N, svgTxt);
  return svgTxt;
}
