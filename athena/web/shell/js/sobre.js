// Athena Shell · "Sobre este sistema": a janela com o que o Senhor tem na máquina (software e hardware),
// com "Copiar detalhes" para colar num suporte ou num grupo.

import { MODO_DEMO, api, aplicarAcento, acaoShell } from './ponte.js';
import { store, iniciarEstado } from './estado.js';
import { svg, esc, esferaAthena } from './icones.js';

document.documentElement.classList.toggle('demo', MODO_DEMO);
const raiz = document.getElementById('raiz');

const SECOES = [
  ['Software', [['Versão do Athena System', 'versao'], ['Base', 'base'], ['Kernel', 'kernel'], ['Sessão gráfica', 'sessao'], ['Assistente', 'athena'], ['Navegador do sistema', 'navegador']]],
  ['Hardware', [['Computador', 'maquina'], ['Processador', 'cpu'], ['Memória', (s) => s.ram_total && `${s.ram_total} (${s.ram_livre} livre)`], ['Placa de vídeo', 'gpu'], ['Armazenamento', (s) => s.disco_total && `${s.disco_livre} livres de ${s.disco_total}`], ['Tela', 'resolucao']]],
  ['Agora', [['Endereço na rede', 'ip'], ['Ligado há', 'uptime'], ['Usuário', 'usuario']]],
];
const valor = (s, k) => (typeof k === 'function' ? k(s) : s[k]) || '—';

function pintar(s) {
  raiz.innerHTML = `
    <header class="jn-cab"><b>Sobre este sistema</b>
      <span class="jn-acoes">
        <button type="button" class="jn-bt" data-a="config">${svg('config')}Configurações</button>
        <button type="button" class="jn-bt" data-a="copiar">${svg('arquivo')}<span>Copiar detalhes</span></button>
      </span></header>
    <section class="sb-topo">
      <div class="sb-logo">${esferaAthena(160)}</div>
      <div class="sb-nome"><h1>${esc(s.nome || 'Athena System')}</h1><span class="sb-versao">${esc(s.versao || '')}</span>
        <p>${esc(s.base ? 'baseado no ' + s.base : '')}</p></div>
    </section>
    ${SECOES.map(([titulo, linhas]) => `<section class="sb-sec"><h2>${titulo}</h2><dl>
      ${linhas.map(([rot, k]) => `<dt>${esc(rot)}</dt><dd>${esc(valor(s, k))}</dd>`).join('')}</dl></section>`).join('')}
    <footer class="jn-rod"><span class="sb-ok" aria-live="polite"></span><button type="button" class="jn-bt" data-a="fechar">${svg('fechar')}Fechar</button></footer>`;
}

function texto(s) {
  return [`${s.nome || 'Athena System'} ${s.versao || ''}`.trim(), ...SECOES.flatMap(([t, ls]) => [``, `[${t}]`, ...ls.map(([r, k]) => `${r}: ${valor(s, k)}`)])].join('\n');
}

raiz.addEventListener('click', async (e) => {
  const b = e.target.closest('[data-a]');
  if (!b) return;
  if (b.dataset.a === 'copiar') {
    const t = texto(dados);
    let ok = false;
    try { await navigator.clipboard.writeText(t); ok = true; } catch (_) {
      // sem permissão de área de transferência (página sem foco): seleciona e copia do jeito antigo
      const ta = document.createElement('textarea'); ta.value = t; document.body.appendChild(ta); ta.select();
      try { ok = document.execCommand('copy'); } catch (__) { ok = false; }
      ta.remove();
    }
    const aviso = raiz.querySelector('.sb-ok');
    aviso.textContent = ok ? 'Detalhes copiados' : 'Não consegui copiar';
    aviso.classList.toggle('erro', !ok);
    setTimeout(() => { aviso.textContent = ''; }, 2500);
  } else if (b.dataset.a === 'config') acaoShell('abrir_config');
  else if (b.dataset.a === 'fechar') { acaoShell('fechar_sobre'); try { window.close(); } catch (_) { /* janela do sistema */ } }
});

let dados = {};
const aplicarTema = (d) => { document.documentElement.dataset.tema = d.prefs.tema; document.documentElement.dataset.estilo = d.prefs.estilo; };
store.assinar('prefs', aplicarTema);
store.assinar('status', (d) => { if (d.status) aplicarAcento(d.status.acento); });
iniciarEstado().then(async () => {
  aplicarTema(store.dados);
  const r = await api('/api/os/shell/sistema');
  dados = r && r.ok !== false ? r : {};
  pintar(dados);
  document.body.classList.add('pronta');
});
