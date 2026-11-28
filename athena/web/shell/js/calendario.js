// Athena Shell · relógio e calendário: hora grande, data por extenso, mês com feriados nacionais do Brasil
// (fixos e os móveis pela Páscoa), hora certa pela internet e atalho para ajustar data e hora.

import { acaoShell } from './ponte.js';
import { store } from './estado.js';
import { svg, esc } from './icones.js';

/** Domingo de Páscoa (algoritmo de Meeus/Jones/Butcher, calendário gregoriano). */
export function pascoa(ano) {
  const a = ano % 19, b = Math.floor(ano / 100), c = ano % 100, d = Math.floor(b / 4), e = b % 4;
  const f = Math.floor((b + 8) / 25), g = Math.floor((b - f + 1) / 3), h = (19 * a + b - d - g + 15) % 30;
  const i = Math.floor(c / 4), k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7, m = Math.floor((a + 11 * h + 22 * l) / 451);
  const mes = Math.floor((h + l - 7 * m + 114) / 31), dia = ((h + l - 7 * m + 114) % 31) + 1;
  return new Date(ano, mes - 1, dia);
}
/** Feriados nacionais: Map "AAAA-MM-DD" → nome. Carnaval é ponto facultativo, mas todo mundo quer ver no calendário. */
export function feriados(ano) {
  const f = new Map();
  const chave = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  const fixo = (m, d, nome) => f.set(chave(new Date(ano, m - 1, d)), nome);
  fixo(1, 1, 'Confraternização Universal'); fixo(4, 21, 'Tiradentes'); fixo(5, 1, 'Dia do Trabalho');
  fixo(9, 7, 'Independência do Brasil'); fixo(10, 12, 'Nossa Senhora Aparecida'); fixo(11, 2, 'Finados');
  fixo(11, 15, 'Proclamação da República'); fixo(11, 20, 'Dia da Consciência Negra'); fixo(12, 25, 'Natal');
  const p = pascoa(ano);
  const desloc = (dias, nome) => { const d = new Date(p); d.setDate(d.getDate() + dias); f.set(chave(d), nome); };
  desloc(-48, 'Carnaval (segunda)'); desloc(-47, 'Carnaval'); desloc(-2, 'Sexta-feira Santa'); desloc(0, 'Páscoa'); desloc(60, 'Corpus Christi');
  return f;
}

const MESES = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];

export function montar(raiz, ctx) {
  raiz.classList.add('cal');
  const hoje = new Date();
  let ano = hoje.getFullYear(), mes = hoje.getMonth();
  raiz.innerHTML = `
    <div class="cal-relogio"><b class="cal-hora"></b><span class="cal-data"></span><span class="cal-clima" hidden></span></div>
    <div class="cal-mes">
      <div class="cal-nav"><button type="button" class="cal-seta" data-d="-1" aria-label="Mês anterior">${svg('seta-esq')}</button>
        <button type="button" class="cal-titulo" aria-label="Voltar para hoje"></button>
        <button type="button" class="cal-seta" data-d="1" aria-label="Próximo mês">${svg('seta-dir')}</button></div>
      <div class="cal-sem">${['D', 'S', 'T', 'Q', 'Q', 'S', 'S'].map(d => `<span>${d}</span>`).join('')}</div>
      <div class="cal-dias" role="grid"></div>
      <div class="cal-feriado" aria-live="polite"></div>
    </div>
    <div class="cal-rod"><span class="cal-rede"></span><button type="button" class="cal-ajustar" title="Ajustar data e hora" aria-label="Ajustar data e hora">${svg('config')}Ajustar</button></div>`;
  const $ = (s) => raiz.querySelector(s);

  let pintado = null;
  function pintarMes() {
    // o mês desliza para o lado em que o Senhor andou (só transform/opacity, com mola)
    const agora = ano * 12 + mes, dir = pintado == null || pintado === agora ? 0 : agora > pintado ? 1 : -1;
    pintado = agora;
    if (dir && window.Movimento) {
      requestAnimationFrame(() => {
        window.Movimento.animar($('.cal-dias'), [{ transform: `translateX(${dir * 26}px)`, opacity: 0 }, { transform: 'none', opacity: 1 }], { mola: 'viva' });
        window.Movimento.animar($('.cal-titulo'), [{ transform: `translateY(${dir * 6}px)`, opacity: 0 }, { transform: 'none', opacity: 1 }], { mola: 'viva' });
      });
    }
    const fer = feriados(ano);
    const primeiro = new Date(ano, mes, 1).getDay();
    const dias = new Date(ano, mes + 1, 0).getDate();
    const anteriores = new Date(ano, mes, 0).getDate();
    const celulas = [];
    for (let i = 0; i < 42; i++) {
      const n = i - primeiro + 1;
      let d, fora = false;
      if (n < 1) { d = new Date(ano, mes - 1, anteriores + n); fora = true; }
      else if (n > dias) { d = new Date(ano, mes + 1, n - dias); fora = true; }
      else d = new Date(ano, mes, n);
      const k = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
      const eHoje = d.toDateString() === new Date().toDateString();
      const nome = fer.get(k) || (fora ? feriados(d.getFullYear()).get(k) : null);
      celulas.push(`<span class="cal-dia${fora ? ' fora' : ''}${eHoje ? ' hoje' : ''}${nome ? ' feriado' : ''}${d.getDay() === 0 ? ' dom' : ''}" ${nome ? `title="${esc(nome)}" data-feriado="${esc(nome)}"` : ''} role="gridcell" ${eHoje ? 'aria-current="date"' : ''}>${d.getDate()}${nome ? '<i></i>' : ''}</span>`);
    }
    // só 6 linhas quando o mês precisa
    const linhas = Math.ceil((primeiro + dias) / 7);
    $('.cal-dias').innerHTML = celulas.slice(0, linhas * 7).join('');
    $('.cal-titulo').textContent = `${MESES[mes].charAt(0).toUpperCase() + MESES[mes].slice(1)} de ${ano}`;
    const doMes = [...fer.entries()].filter(([k]) => +k.slice(5, 7) === mes + 1).map(([k, n]) => `${+k.slice(8)} · ${n}`);
    $('.cal-feriado').textContent = doMes.join('   ');
  }
  function pintarHora() {
    const d = new Date();
    const seg = store.get('prefs').segundos_relogio;
    $('.cal-hora').textContent = d.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit', ...(seg ? { second: '2-digit' } : {}) });
    $('.cal-data').textContent = d.toLocaleDateString('pt-BR', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' });
    const st = store.get('status');
    const rede = st ? st.hora_rede : null;
    const c = st && st.clima, cl = $('.cal-clima');
    cl.hidden = !c || c.temp == null;
    if (c && c.temp != null) cl.innerHTML = `${svg({ sol: 'sol', limpo: 'sol', parcial: 'parcial', nublado: 'nuvem', nuvem: 'nuvem', chuva: 'chuva', garoa: 'chuva', tempestade: 'tempestade', neblina: 'neblina', noite: 'lua' }[c.condicao] || 'parcial')}<b>${Math.round(c.temp)} °C</b><span>${esc([c.descricao, c.cidade].filter(Boolean).join(' · '))}</span>`;
    $('.cal-rede').innerHTML = `<i class="${rede ? 'ok' : ''}"></i>Hora pela internet: ${rede ? 'ativa' : 'desligada'}`;
  }
  raiz.addEventListener('click', (e) => {
    const s = e.target.closest('.cal-seta');
    if (s) { mes += +s.dataset.d; if (mes < 0) { mes = 11; ano--; } if (mes > 11) { mes = 0; ano++; } pintarMes(); return; }
    if (e.target.closest('.cal-titulo')) { ano = new Date().getFullYear(); mes = new Date().getMonth(); pintarMes(); return; }
    if (e.target.closest('.cal-ajustar')) { ctx.fechar('acao'); acaoShell('abrir_config_pagina', 'data-hora'); }
  });
  raiz.addEventListener('wheel', (e) => { if (!e.target.closest('.cal-mes')) return; e.preventDefault(); mes += e.deltaY > 0 ? 1 : -1; if (mes < 0) { mes = 11; ano--; } if (mes > 11) { mes = 0; ano++; } pintarMes(); }, { passive: false });
  pintarMes(); pintarHora();
  const relogio = setInterval(pintarHora, 1000);
  const desligar = store.assinar('status', pintarHora);
  return {
    entrar: (MV) => MV.escalonar(raiz.querySelectorAll('.cal-dia'), [{ opacity: 0.3, transform: 'scale(.7)' }, { opacity: 1, transform: 'none' }], { mola: 'quica', passo: 3, max: 120 }),
    destruir: () => { clearInterval(relogio); desligar(); },
    focar: () => $('.cal-titulo').focus(),
    tecla: (e) => {
      if (e.key === 'PageDown' || e.key === 'PageUp') { e.preventDefault(); raiz.querySelector(`.cal-seta[data-d="${e.key === 'PageDown' ? 1 : -1}"]`).click(); return true; }
      if (e.key === 'Home') { e.preventDefault(); $('.cal-titulo').click(); return true; }
      return false;
    },
  };
}
