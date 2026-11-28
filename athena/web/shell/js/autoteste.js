// Athena Shell · autoteste (demo.html?autoteste=1). Roda no próprio navegador, sem bibliotecas, contra o simulador e as
// páginas reais do shell (barra e camada nos iframes). Resultado em <pre id="autoteste"> e em window.__autoteste.

import { decidirClique, casarApp, itensBarra, nomeBonito } from './estado.js';
import { posicionar } from './ponte.js';
import { feriados, pascoa } from './calendario.js';
import { configuracaoPara, categoriaDe } from './menu_iniciar.js';

const espera = (ms) => new Promise(r => setTimeout(r, ms));
async function ate(cond, ms = 2500, passo = 25) {
  const fim = performance.now() + ms;
  while (performance.now() < fim) { try { if (await cond()) return true; } catch (_) { /* ainda não */ } await espera(passo); }
  try { return !!(await cond()); } catch (_) { return false; }
}

export async function rodar({ sim, F, canal, W, H, ancoraEm }) {
  const falhas = [];
  let total = 0, passou = 0;
  const bateria = {};
  let atualBateria = '';
  function ok(cond, nome, detalhe = '') {
    total++;
    bateria[atualBateria] = bateria[atualBateria] || { total: 0, passou: 0 };
    bateria[atualBateria].total++;
    if (cond) { passou++; bateria[atualBateria].passou++; } else falhas.push({ nome: `${atualBateria} › ${nome}`, detalhe: String(detalhe).slice(0, 300) });
  }
  async function grupo(nome, fn) {
    atualBateria = nome;
    try { await fn(); } catch (e) { ok(false, 'exceção', e && (e.stack || e.message)); }
    await fecharTudo();
  }
  const cam = () => F.camada.contentWindow.AthenaCamada;
  const camDoc = () => F.camada.contentDocument;
  const visivel = () => F.camada.classList.contains('on');
  async function fecharTudo() {
    if (cam() && cam().atual) { cam().fechar('teste'); await ate(() => !cam().atual && !visivel(), 1200); }
  }
  const tecla = (doc, key, extra = {}) => (doc.activeElement || doc.body).dispatchEvent(new KeyboardEvent('keydown', { key, bubbles: true, cancelable: true, ...extra }));
  const abrirPorCanal = (popup, dados, seletor, parte, extra = {}) => canal.postMessage({ tipo: 'abrir', popup, origem: 'teste:' + popup, dados, ancora: seletor ? ancoraEm(parte, seletor) : null, lado: 'cima', alinhar: 'centro', ...extra });
  const chamadas = (prefixo) => sim.chamadas.filter(c => c.caminho.startsWith(prefixo));
  const parteApps = () => sim.prefs.estilo === 'mac' ? 'doca' : 'tarefas';

  // ------------------------------------------------------------------ 1. decidirClique
  await grupo('1 decidirClique', async () => {
    ok(decidirClique([], 'x').acao === 'abrir', 'sem janela → abrir');
    const um = [{ id: 'a', empilhamento: 3, minimizada: false }];
    ok(JSON.stringify(decidirClique(um, 'a')) === '{"acao":"minimizar","id":"a"}', 'uma ativa → minimizar');
    ok(JSON.stringify(decidirClique(um, 'z')) === '{"acao":"ativar","id":"a"}', 'uma inativa → ativar');
    ok(JSON.stringify(decidirClique([{ id: 'a', minimizada: true }], 'a')) === '{"acao":"ativar","id":"a"}', 'uma minimizada → ativar (restaura)');
    const varias = [{ id: 'a', empilhamento: 2 }, { id: 'b', empilhamento: 9 }, { id: 'c', empilhamento: 5 }];
    ok(decidirClique(varias, 'z').id === 'b', 'várias sem ativa → a mais recente');
    ok(decidirClique(varias, 'a').id === 'b' && decidirClique(varias, 'b').id === 'c' && decidirClique(varias, 'c').id === 'a', 'várias com ativa → próxima do ciclo, voltando à primeira');
  });

  // ------------------------------------------------------------------ 2. casamento app ↔ janela
  await grupo('2 casamento', async () => {
    const apps = [
      { id: 'athena:navegador', origem: 'athena', classe_janela: 'firefox-esr' },
      { id: 'firefox-esr.desktop', origem: 'sistema', classe_janela: 'firefox-esr' },
      { id: 'thunar.desktop', origem: 'sistema', classe_janela: 'Thunar' },
      { id: 'athena:tor', origem: 'athena', icone_chave: 'tor', classe_janela: 'Tor Browser' },
      { id: 'vlc.desktop', origem: 'sistema', classe_janela: null },
    ];
    ok(casarApp(apps, { app_id: 'athena:navegador', classe: 'Navigator.firefox-esr' }).id === 'athena:navegador', 'id exato');
    ok(casarApp(apps, { app_id: 'vlc', classe: 'vlc.vlc' }).id === 'vlc.desktop', 'id sem .desktop');
    ok(casarApp(apps, { app_id: 'xyz', classe: 'thunar.THUNAR' }).id === 'thunar.desktop', 'classe_janela × res_class sem maiúsculas');
    ok(casarApp(apps, { app_id: 'firefox-esr', classe: 'Navigator.firefox-esr' }).id === 'firefox-esr.desktop', 'baixado/sistema vale mais que o embutido na mesma classe');
    const tor = casarApp(apps, { app_id: 'torbrowser', classe: 'Navigator.Tor Browser' });
    ok(tor && tor.id === 'athena:tor', 'Tor casa com o Tor', tor && tor.id);
    ok(!casarApp([apps[0], apps[1]], { app_id: 'torbrowser', classe: 'Navigator.Tor Browser' }), 'Tor nunca casa com o Firefox');
    ok(casarApp([apps[3]], { app_id: 'firefox-esr', classe: 'Navigator.firefox-esr' }) === null, 'Firefox nunca casa com o Tor');
    const it = itensBarra({ apps, fixados: [], janelas: [{ id: 'j1', app_id: 'gnome-calculator', classe: 'gnome-calculator.Gnome-calculator', nome: 'Calculadora' }], ativa: null });
    ok(it.length === 1 && it[0].app.solto && it[0].app.nome === 'Calculadora', 'janela sem app vira app solto');
  });

  // ------------------------------------------------------------------ 3. lista da barra
  await grupo('3 lista da barra', async () => {
    const apps = [{ id: 'a', classe_janela: 'A' }, { id: 'b', classe_janela: 'B' }, { id: 'c', classe_janela: 'C' }, { id: 'd', classe_janela: 'D' }];
    const janelas = [{ id: 'j3', app_id: 'd', classe: 'd.D' }, { id: 'j1', app_id: 'c', classe: 'c.C', minimizada: true }, { id: 'j2', app_id: 'a', classe: 'a.A' }];
    const ordem = new Map([['j1', 1], ['j2', 2], ['j3', 3]]);
    const l = itensBarra({ apps, fixados: ['b', 'a'], janelas, ativa: 'j2', ordem });
    ok(l.map(i => i.id).join() === 'b,a,c,d', 'fixados na ordem + abertos na ordem de abertura', l.map(i => i.id).join());
    ok(l[1].ativo && l[1].aberto && !l[0].aberto, 'ativo/aberto');
    ok(l[2].aberto && l[2].tudoMinimizado, 'minimizado continua na lista, como aberto');
    ok(nomeBonito('tor-browser-linux-x86_64-14.0') === 'Tor Browser' && nomeBonito('Obsidian-1.7.7.AppImage') === 'Obsidian', 'nome bonito dos baixados');
    // e na barra de verdade: o Firefox minimizado continua com o indicador de aberto
    const doc = F[parteApps()].contentDocument;
    await ate(() => doc.querySelector('.app[data-id="athena:navegador"].aberto') && doc.querySelector('.app[data-id="athena:tor"]'));
    const ff = doc.querySelector('.app[data-id="athena:navegador"]');
    ok(ff && ff.classList.contains('aberto'), 'Navegador (uma janela minimizada) aparece aberto na barra');
    const tor = doc.querySelector('.app[data-id="athena:tor"]'), nav = doc.querySelector('.app[data-id="athena:navegador"]');
    ok(tor && nav && tor !== nav, 'Tor e Firefox são botões separados');
  });

  // ------------------------------------------------------------------ 4. posicionamento
  await grupo('4 posicionamento', async () => {
    const tela = { x: 0, y: 0, largura: 1366, altura: 768 };
    const ancoras = { esquerda: { x: 2, y: 380, largura: 30, altura: 30 }, direita: { x: 1334, y: 380, largura: 30, altura: 30 }, topo: { x: 680, y: 2, largura: 30, altura: 30 }, base: { x: 680, y: 736, largura: 30, altura: 30 }, cantoSE: { x: 1, y: 1, largura: 20, altura: 20 }, cantoID: { x: 1345, y: 747, largura: 20, altura: 20 } };
    for (const [nomeA, an] of Object.entries(ancoras)) {
      for (const lado of ['cima', 'baixo', 'esquerda', 'direita']) {
        for (const alinhar of ['inicio', 'centro', 'fim']) {
          const r = posicionar(tela, an, 320, 240, lado, alinhar, 8);
          const dentro = r.x >= 8 && r.y >= 8 && r.x + r.largura <= 1358 && r.y + r.altura <= 760;
          ok(dentro, `${nomeA}/${lado}/${alinhar} dentro da tela com 8 px`, JSON.stringify(r));
        }
      }
    }
    const r = posicionar(tela, { x: 600, y: 720, largura: 48, altura: 48 }, 300, 200, 'cima', 'centro');
    ok(r.y + r.altura === 712 && r.x === 474, 'colado à âncora (8 px acima, centralizado)', JSON.stringify(r));
    const v = posicionar(tela, { x: 600, y: 40, largura: 48, altura: 30 }, 300, 200, 'cima', 'inicio');
    ok(v.y === 78, 'sem espaço em cima: vira para baixo', JSON.stringify(v));
    const g = posicionar(tela, null, 3000, 3000, 'centro');
    ok(g.largura === 1350 && g.altura === 752 && g.x === 8 && g.y === 8, 'maior que a tela encolhe', JSON.stringify(g));
  });

  // ------------------------------------------------------------------ 5. pop-ups: abrir e fechar
  await grupo('5 pop-ups', async () => {
    const casos = [
      ['menu_iniciar', () => sim.comando('menu_iniciar')],
      ['central', () => sim.comando('central')],
      ['calendario', () => sim.comando('calendario')],
      ['visao_tarefas', () => sim.comando('visao_tarefas')],
      ['encaixe', () => sim.comando('encaixe')],
      ['lista_janelas', () => abrirPorCanal('lista_janelas', { app_id: 'athena:navegador' }, '.app[data-id="athena:navegador"]', parteApps(), { semFoco: true })],
      ['contexto_app', () => abrirPorCanal('contexto_app', { app_id: 'athena:arquivos' }, '.app[data-id="athena:arquivos"]', parteApps())],
      ['contexto_barra', () => abrirPorCanal('contexto_barra', {}, null)],
      ['menu_athena', () => abrirPorCanal('menu_athena', {}, null)],
    ];
    for (const [popup, abrir] of casos) {
      abrir();
      const abriu = await ate(() => cam().atual && cam().atual.popup === popup && visivel() && !cam().atual.el.classList.contains('entra'));
      ok(abriu, `${popup} abre`);
      if (!abriu) continue;
      // nunca sai da tela
      const r = { x: parseFloat(F.camada.style.left), y: parseFloat(F.camada.style.top), w: parseFloat(F.camada.style.width), h: parseFloat(F.camada.style.height) };
      ok(r.x >= 8 && r.y >= 8 && r.x + r.w <= W - 8 + 0.5 && r.y + r.h <= H - 8 + 0.5, `${popup} dentro da tela`, JSON.stringify(r));
      const igual = await ate(() => { const pp = cam().atual.el.getBoundingClientRect(); return Math.abs(pp.width - parseFloat(F.camada.style.width)) <= 1 && Math.abs(pp.height - parseFloat(F.camada.style.height)) <= 1; }, 800);
      ok(igual, `${popup}: janela do tamanho do conteúdo`);
      // Esc fecha
      tecla(camDoc(), 'Escape');
      if (popup === 'menu_iniciar' || popup === 'visao_tarefas') { /* Esc com busca vazia já fecha */ }
      ok(await ate(() => !cam().atual && !visivel(), 1200), `${popup} fecha com Esc`);
    }
    // comando "fechar" e clique fora (perder o foco)
    sim.comando('central');
    await ate(() => cam().atual && cam().atual.popup === 'central');
    sim.comando('fechar');
    ok(await ate(() => !cam().atual), 'comando "fechar" fecha');
    sim.comando('calendario');
    const focou = await ate(() => cam().atual && cam().atual.popup === 'calendario' && camDoc().hasFocus());
    await espera(120);   // deixa terminar o foco inicial do pop-up
    const fora = F[parteApps()].contentDocument.querySelector('button');
    fora.focus();
    ok(await ate(() => !cam().atual, 1500), 'clicar fora (perder o foco) fecha', `focou=${focou} pai=${document.hasFocus()} ativo=${document.activeElement && document.activeElement.id}`);
    await fecharTudo();
    // tamanho certo depois que o conteúdo muda (o "Recentes" do clique direito chega depois)
    abrirPorCanal('contexto_app', { app_id: 'athena:arquivos' }, '.app[data-id="athena:arquivos"]', parteApps());
    await ate(() => cam().atual && cam().atual.popup === 'contexto_app');
    const bate = await ate(() => { const pp = cam().atual.el.getBoundingClientRect(); return camDoc().querySelector('.mn-secao') && Math.abs(pp.height - parseFloat(F.camada.style.height)) <= 1; }, 1500);
    ok(bate, 'a camada se ajusta quando o conteúdo cresce (ResizeObserver)');
    await fecharTudo();
    // escolher uma ação fecha
    abrirPorCanal('contexto_barra', {}, null);
    await ate(() => cam().atual && cam().atual.popup === 'contexto_barra');
    camDoc().querySelector('.mn-it').click();
    ok(await ate(() => !cam().atual), 'escolher uma ação fecha');
    // submenu pelo teclado
    abrirPorCanal('contexto_barra', {}, null);
    await ate(() => cam().atual && cam().atual.popup === 'contexto_barra');
    await espera(60);
    const itens = [...camDoc().querySelectorAll('.mn-lista > .mn-it')];
    const tam = itens.find(b => b.textContent.includes('Tamanho'));
    tam.focus();
    tecla(camDoc(), 'ArrowRight');
    ok(await ate(() => camDoc().querySelector('.mn-sub .mn-it')), 'seta para a direita abre o submenu');
    ok(camDoc().activeElement && camDoc().activeElement.closest('.mn-sub'), 'foco vai para o submenu');
    tecla(camDoc(), 'ArrowLeft');
    ok(await ate(() => !camDoc().querySelector('.mn-sub')), 'seta para a esquerda fecha o submenu');
    tecla(camDoc(), 'Escape');
    ok(await ate(() => !cam().atual), 'Esc fecha o menu');
    // assistente de encaixe
    const ativa = sim.janelas.find(j => j.ativa);
    sim.comando('encaixe');
    await ate(() => cam().atual && cam().atual.popup === 'encaixe' && camDoc().querySelector('.ec-zona[data-zona="metade-esquerda"]'));
    camDoc().querySelector('.ec-zona[data-zona="metade-esquerda"]').click();
    ok(await ate(() => camDoc().querySelector('.ec-cartao')), 'assistente aparece depois do 1º encaixe');
    const j1 = sim.janelas.find(j => j.id === ativa.id);
    const z = sim.zonas().zonas.find(o => o.id === 'metade-esquerda');
    ok(j1.x === z.x && j1.largura === z.largura, 'janela encaixada na metade esquerda');
    const outra = camDoc().querySelector('.ec-cartao').dataset.id;
    camDoc().querySelector('.ec-cartao').click();
    ok(await ate(() => !cam().atual), 'layout preenchido: o assistente fecha');
    const j2 = sim.janelas.find(j => j.id === outra), zd = sim.zonas().zonas.find(o => o.id === 'metade-direita');
    ok(j2 && j2.x === zd.x && j2.largura === zd.largura, 'a escolhida foi para a metade direita');
  });

  // ------------------------------------------------------------------ 6. busca do Menu Iniciar
  await grupo('6 busca', async () => {
    sim.comando('menu_iniciar');
    await ate(() => cam().atual && cam().atual.popup === 'menu_iniciar' && camDoc().querySelector('.mi-busca input') === camDoc().activeElement, 2000);
    const input = camDoc().querySelector('.mi-busca input');
    ok(camDoc().activeElement === input, 'busca já focada ao abrir');
    const antes = chamadas('/api/os/apps/buscar').length;
    for (const ch of 'nav') { input.value += ch; input.dispatchEvent(new Event('input')); await espera(15); }
    await ate(() => camDoc().querySelector('.mi-resultados .mi-res'));
    ok(chamadas('/api/os/apps/buscar').length - antes === 1, 'debounce: 3 letras seguidas = 1 busca', chamadas('/api/os/apps/buscar').length - antes);
    ok(camDoc().querySelector('.mi-res.sel b').textContent === 'Navegador', 'primeiro resultado (selecionado) é o melhor');
    ok([...camDoc().querySelectorAll('.mi-res-cab')].some(c => c.textContent === 'Aplicativos'), 'seção "Aplicativos"');
    ok(/Perguntar à Athena: “nav”/.test(camDoc().querySelector('.mi-perguntar').textContent), 'linha "Perguntar à Athena"');
    // AbortController: uma busca lenta é cancelada pela seguinte
    const lat = sim.latencia; sim.latencia = [160, 160];
    const n0 = chamadas('/api/os/apps/buscar').length;
    input.value = 'vl'; input.dispatchEvent(new Event('input'));
    await espera(130);
    input.value = 'vlc'; input.dispatchEvent(new Event('input'));
    await ate(() => camDoc().querySelector('.mi-res.sel b')?.textContent === 'VLC', 1500);
    sim.latencia = lat;
    ok(chamadas('/api/os/apps/buscar').length - n0 === 1 && chamadas('/api/os/apps/buscar').at(-1).caminho.includes('q=vlc'), 'a busca anterior é cancelada (AbortController)', chamadas('/api/os/apps/buscar').slice(n0).map(c => c.caminho).join(' '));
    input.value = 'wifi'; input.dispatchEvent(new Event('input'));
    ok(await ate(() => [...camDoc().querySelectorAll('.mi-res b')].some(b => b.textContent === 'Wi-Fi e rede')), 'sinônimo de configuração ("wifi") vira atalho na seção Configurações');
    input.value = 'memoria'; input.dispatchEvent(new Event('input'));
    ok(await ate(() => [...camDoc().querySelectorAll('.mi-res-cab')].some(c => c.textContent === 'Informações do sistema') && /8 GB/.test(camDoc().querySelector('.mi-info')?.textContent || '')), 'seção "Informações do sistema" com o valor (Memória: 8 GB)');
    input.value = 'sobre'; input.dispatchEvent(new Event('input'));
    ok(await ate(() => [...camDoc().querySelectorAll('.mi-res b')].some(b => b.textContent === 'Sobre este sistema')), '"sobre" mostra Sobre este sistema');
    ok(configuracaoPara('brilho').pagina === 'tela' && configuracaoPara('bluet').pagina === 'bluetooth' && configuracaoPara('atualizar').pagina === 'atualizacoes' && configuracaoPara('xyzzy') === null, 'dicionário de sinônimos');
    // Esc limpa e depois fecha
    tecla(camDoc(), 'Escape');
    ok(await ate(() => input.value === '' && camDoc().querySelector('.mi-inicio') && !camDoc().querySelector('.mi-inicio').hidden), 'Esc limpa a busca');
    tecla(camDoc(), 'Escape');
    ok(await ate(() => !cam().atual), 'Esc com a busca vazia fecha');
  });

  // ------------------------------------------------------------------ 7. arrastar e reordenar
  async function arrastar(doc, el, dx, dy) {
    const r = el.getBoundingClientRect();
    const x = r.left + r.width / 2, y = r.top + r.height / 2;
    const ev = (t, px, py) => new PointerEvent(t, { bubbles: true, cancelable: true, pointerId: 7, button: 0, buttons: t === 'pointerup' ? 0 : 1, clientX: px, clientY: py, isPrimary: true, pointerType: 'mouse' });
    el.dispatchEvent(ev('pointerdown', x, y));
    const passos = 10;
    for (let i = 1; i <= passos; i++) { doc.defaultView.dispatchEvent(ev('pointermove', x + dx * i / passos, y + dy * i / passos)); await espera(18); }
    doc.defaultView.dispatchEvent(ev('pointerup', x + dx, y + dy));
    el.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, clientX: x + dx, clientY: y + dy }));
  }
  await grupo('7 arrastar', async () => {
    const doc = F.tarefas.contentDocument;
    sim.rota('POST', '/api/os/shell/prefs', { estilo: 'athena' });
    await espera(120);
    const ordem0 = [...sim.fixados.barra];
    const abrirAntes = chamadas('/api/os/apps/abrir').length + chamadas('/api/os/ambiente/janela').length;
    const primeiro = doc.querySelector(`.app[data-id="${ordem0[0]}"]`);
    const passo = doc.querySelector(`.app[data-id="${ordem0[1]}"]`).getBoundingClientRect().left - primeiro.getBoundingClientRect().left;
    await arrastar(doc, primeiro, passo * 1.6, 0);
    ok(await ate(() => sim.fixados.barra[1] === ordem0[0]), 'barra Windows: reordenou e salvou', sim.fixados.barra.join());
    ok(chamadas('/api/os/apps/ordem').some(c => c.corpo.lista === 'barra'), 'chamou /apps/ordem (barra)');
    await espera(250);
    ok(chamadas('/api/os/apps/abrir').length + chamadas('/api/os/ambiente/janela').length === abrirAntes, 'o arrasto não virou clique');
    // a ordem da tela acompanha
    const ids = [...doc.querySelectorAll('.apps .app')].map(b => b.dataset.id).slice(0, 2);
    ok(ids[1] === ordem0[0], 'a barra mostra a ordem nova', ids.join());
    await espera(300);
    const todos = [...doc.querySelectorAll('.apps .app:not(.saindo), .apps-abertos .app:not(.saindo)')];
    const nBotoes = todos.length, nIds = new Set(todos.map(b => b.dataset.id)).size;
    ok(nBotoes === nIds && nBotoes >= 6, 'nenhum botão duplicado depois do arrasto', `${nBotoes} botões, ${nIds} apps`);
    // doca
    sim.rota('POST', '/api/os/shell/prefs', { estilo: 'mac' });
    await espera(400);
    const ddoc = F.doca.contentDocument;
    const o1 = [...sim.fixados.barra];
    const d0 = ddoc.querySelector(`.app[data-id="${o1[0]}"]`), d1 = ddoc.querySelector(`.app[data-id="${o1[1]}"]`);
    await arrastar(ddoc, d0, (d1.getBoundingClientRect().left - d0.getBoundingClientRect().left) * 1.6, 0);
    ok(await ate(() => sim.fixados.barra[1] === o1[0]), 'doca: reordenou e salvou', sim.fixados.barra.join());
    await espera(300);
    const dn = ddoc.querySelectorAll('.apps .app:not(.saindo)');
    ok(dn.length === new Set([...dn].map(b => b.dataset.id)).size, 'doca: nenhum botão duplicado');
    sim.rota('POST', '/api/os/shell/prefs', { estilo: 'athena' });
    await espera(300);
    // grade do Menu Iniciar
    sim.comando('menu_iniciar');
    await ate(() => cam().atual && cam().atual.popup === 'menu_iniciar' && camDoc().querySelector('.mi-app'));
    // espera a grade parar de mexer (entrada do pop-up e as seções que chegam depois)
    let antes = '';
    await ate(async () => { const r = JSON.stringify([...camDoc().querySelectorAll('.mi-app')].slice(0, 3).map(e => { const q = e.getBoundingClientRect(); return [q.left, q.top]; })); const igual = r === antes; antes = r; await espera(80); return igual && !cam().atual.el.classList.contains('entra'); }, 2000);
    const m0 = [...sim.fixados.menu];
    const g0 = camDoc().querySelector(`.mi-app[data-id="${m0[0]}"]`), g2 = camDoc().querySelector(`.mi-app[data-id="${m0[2]}"]`);
    await arrastar(camDoc(), g0, g2.getBoundingClientRect().left - g0.getBoundingClientRect().left, 0);
    ok(await ate(() => sim.fixados.menu.indexOf(m0[0]) === 2), 'grade do Iniciar: reordenou e salvou', sim.fixados.menu.slice(0, 4).join());
    ok(cam().atual && cam().atual.popup === 'menu_iniciar', 'o arrasto na grade não abriu o app nem fechou o menu');
  });

  // ------------------------------------------------------------------ 8. acento
  await grupo('8 acento', async () => {
    sim.mudarAcento('#FF0000');
    await espera(380);
    const cor = (doc) => doc.defaultView.getComputedStyle(doc.documentElement).getPropertyValue('--accent').trim();
    ok(cor(F.tarefas.contentDocument) === 'rgb(255, 0, 0)', 'barra: acento Evil em ≤ 350 ms', cor(F.tarefas.contentDocument));
    ok(cor(camDoc()) === 'rgb(255, 0, 0)', 'camada: acento Evil', cor(camDoc()));
    sim.mudarAcento('#00FF41');
    // no meio da troca vermelho → verde a cor nunca pode passar por amarelo/laranja
    let amarelo = [];
    for (let i = 0; i < 14; i++) {
      await espera(20);
      const m = /rgb\((\d+), (\d+), (\d+)/.exec(cor(F.tarefas.contentDocument));
      if (m && +m[1] > 110 && +m[2] > 90 && +m[3] < 90) amarelo.push(m[0]);
    }
    ok(!amarelo.length, 'troca vermelho → verde sem passar por amarelo/laranja', amarelo.join(' '));
    await espera(120);
    ok(cor(F.tarefas.contentDocument) === 'rgb(0, 255, 65)', 'acento Médio', cor(F.tarefas.contentDocument));
    sim.mudarAcento('#4fd8ff');
    await espera(380);
    ok(cor(F.tarefas.contentDocument) === 'rgb(79, 216, 255)', 'volta ao ciano');
  });

  // ------------------------------------------------------------------ 9. feriados
  await grupo('9 feriados', async () => {
    const p26 = pascoa(2026), p27 = pascoa(2027);
    ok(p26.getMonth() === 3 && p26.getDate() === 5, 'Páscoa 2026 = 5/4', p26.toDateString());
    ok(p27.getMonth() === 2 && p27.getDate() === 28, 'Páscoa 2027 = 28/3', p27.toDateString());
    const f = feriados(2026);
    ok(f.get('2026-02-17') === 'Carnaval', 'Carnaval 2026 = 17/2');
    ok(f.get('2026-06-04') === 'Corpus Christi', 'Corpus Christi 2026 = 4/6');
    ok(f.get('2026-04-03') === 'Sexta-feira Santa' && f.get('2026-11-20') === 'Dia da Consciência Negra' && f.get('2026-11-15') === 'Proclamação da República', 'fixos e Sexta-feira Santa');
    sim.comando('calendario');
    await ate(() => cam().atual && cam().atual.popup === 'calendario');
    ok(camDoc().querySelectorAll('.cal-dia.feriado:not(.fora)').length >= 1 || new Date().getMonth() === 7, 'feriados marcados no mês');
  });

  // ------------------------------------------------------------------ 10. escape de texto
  await grupo('10 escape', async () => {
    const mau = '<img src=x onerror="window.__xss=1">';
    const j = sim.janelas.find(o => o.app_id === 'athena:navegador');
    j.titulo = mau; sim._mudouAmbiente();
    canal.postMessage({ tipo: 'abrir', popup: 'lista_janelas', origem: 'x', dados: { app_id: 'athena:navegador' }, ancora: ancoraEm(parteApps(), '.app[data-id="athena:navegador"]'), lado: 'cima', alinhar: 'centro', semFoco: true });
    await ate(() => cam().atual && cam().atual.popup === 'lista_janelas');
    await espera(150);
    ok(!camDoc().querySelector('img[src="x"]') && !F.camada.contentWindow.__xss, 'título vira texto na lista de janelas');
    ok([...camDoc().querySelectorAll('.lj-tit')].some(t => t.textContent === mau), 'o texto aparece como foi escrito');
    sim.rota('POST', '/api/os/shell/prefs', { rotulos: true });
    await espera(300);
    ok(!F.tarefas.contentDocument.querySelector('img[src="x"]') && !F.tarefas.contentWindow.__xss, 'título vira texto na barra (modo rótulos)');
    ok([...F.tarefas.contentDocument.querySelectorAll('.ap-tit')].some(t => t.textContent === mau), 'barra mostra o título como texto');
    sim.rota('POST', '/api/os/shell/prefs', { rotulos: false });
    j.titulo = 'YouTube — Mozilla Firefox'; sim._mudouAmbiente();
    await espera(200);
  });

  // ------------------------------------------------------------------ 11. instalar baixado
  await grupo('11 instalar baixado', async () => {
    sim.comando('menu_iniciar');
    await ate(() => cam().atual && cam().atual.popup === 'menu_iniciar' && camDoc().querySelector('[data-instalar*="Obsidian"]'), 2500);
    const b = camDoc().querySelector('[data-instalar*="Obsidian"]');
    ok(!!b, 'Obsidian aparece em "Baixados"');
    b.click();
    ok(await ate(() => camDoc().querySelector('.mi-bx.rodando .mi-bx-barra')), 'mostra a barra de progresso');
    ok(await ate(() => camDoc().querySelector('.mi-bx.ok .mi-bx-ok'), 6000), 'termina com "Instalado"');
    ok(await ate(() => camDoc().querySelector('.mi-app[data-id="obsidian.desktop"] .mi-novo'), 3000), 'o app novo aparece com o selo NOVO');
    ok(await ate(() => !camDoc().querySelector('.mi-bx[data-caminho*="Obsidian"]'), 4000), 'o cartão sai da lista de baixados');
  });

  // ------------------------------------------------------------------ 12. animações só de compositor
  await grupo('12 animações', async () => {
    const PROIBIDAS = /^(width|height|top|left|right|bottom|margin.*|padding.*|box-shadow|inset|max-.*|min-.*|all)$/;
    for (const [nome, doc] of [['barra', F.tarefas.contentDocument], ['camada', camDoc()]]) {
      let regras = 0, ruins = [];
      const { CSSStyleRule, CSSKeyframesRule } = doc.defaultView;   // as regras são do "mundo" do iframe
      for (const folha of doc.styleSheets) {
        let lista; try { lista = folha.cssRules; } catch (_) { continue; }
        const ver = (rs) => {
          for (const r of rs) {
            if (r.cssRules && !(r instanceof CSSKeyframesRule)) ver(r.cssRules);
            if (r instanceof CSSStyleRule) {
              const tp = r.style.getPropertyValue('transition-property');
              if (tp) { regras++; for (const p of tp.split(',').map(s => s.trim())) if (PROIBIDAS.test(p)) ruins.push(`${r.selectorText}: transition ${p}`); }
            }
            if (r instanceof CSSKeyframesRule) {
              for (const k of r.cssRules) for (let i = 0; i < k.style.length; i++) { const p = k.style[i]; if (!/^(transform|opacity|translate|scale|rotate|animation-timing-function)$/.test(p)) ruins.push(`@keyframes ${r.name}: ${p}`); }   // a curva de cada trecho não é animada
            }
          }
        };
        ver(lista);
      }
      ok(regras > 5, `${nome}: folhas lidas (${regras} transições)`);
      ok(!ruins.length, `${nome}: nenhuma transição/keyframe de layout`, ruins.join(' | '));
    }
  });

  // ------------------------------------------------------------------ 13. lançador, Sobre, Loja, clima e tema
  await grupo('13 lançador, Sobre, Loja, tema', async () => {
    ok(categoriaDe({ origem: 'sistema', categorias: ['AudioVideo', 'Player'] }) === 'multimidia' && categoriaDe({ origem: 'athena', icone_chave: 'navegador' }) === 'internet' && categoriaDe({ origem: 'sistema', categorias: [] }) === 'utilitarios', 'categorias XDG e dos embutidos');
    sim.comando('menu_iniciar');
    await ate(() => cam().atual && cam().atual.popup === 'menu_iniciar' && camDoc().querySelector('[data-vai="todos"]'));
    camDoc().querySelector('[data-vai="todos"]').click();
    ok(await ate(() => camDoc().querySelectorAll('.mi-grade-todos .mi-app').length === sim.apps.length), 'Todos os apps em grade (todos os apps do catálogo)');
    camDoc().querySelector('.mi-cat[data-cat="graficos"]').click();
    const nomes = [...camDoc().querySelectorAll('.mi-grade-todos .mi-app-nome')].map(e => e.textContent);
    ok(await ate(() => camDoc().querySelector('.mi-cat[data-cat="graficos"][aria-selected="true"]')) && nomes.includes('GIMP') && nomes.includes('Fotos') && !nomes.includes('VLC'), 'aba Gráficos filtra', nomes.join());
    await fecharTudo();
    // botão Apps da doca abre direto no lançador
    sim.rota('POST', '/api/os/shell/prefs', { estilo: 'mac' });
    await espera(400);
    F.doca.contentDocument.querySelector('.dc-tudo').click();
    ok(await ate(() => cam().atual && cam().atual.popup === 'menu_iniciar' && camDoc().querySelector('.mi-todos') && !camDoc().querySelector('.mi-todos').hidden), 'botão Apps da doca abre a grade de apps');
    await fecharTudo();
    // clima e ícones de status na barra de cima
    const topo = F.topo.contentDocument;
    ok(await ate(() => /28 °C/.test(topo.querySelector('.bj-clima b')?.textContent || '') && !topo.querySelector('.bj-clima').hidden), 'clima na barra de cima');
    ok(!topo.querySelector('.bj-bt').hidden && topo.querySelector('.bj-ctl'), 'Bluetooth e central na barra de cima');
    sim.acaoShell('nao_perturbe_alternar');
    ok(await ate(() => !topo.querySelector('.bj-np').hidden), 'ícone de não perturbe aparece quando ativo');
    sim.acaoShell('nao_perturbe_alternar');
    sim.rota('POST', '/api/os/shell/prefs', { estilo: 'athena' });
    await espera(300);
    // Sobre este sistema
    sim.acaoShell('sobre');
    const sobreIf = () => document.querySelector('.jf iframe[src*="sobre"]');
    ok(await ate(() => sobreIf() && sobreIf().contentDocument && sobreIf().contentDocument.body.classList.contains('pronta')), 'janela "Sobre este sistema" abre');
    const sd = sobreIf().contentDocument;
    ok(/Athena System/.test(sd.querySelector('h1').textContent) && [...sd.querySelectorAll('dd')].some(d => d.textContent === 'Intel UHD Graphics 620'), 'mostra sistema e hardware');
    ok(sim.janelas.some(j => j.app_id === 'athena:sobre') && F.tarefas.contentDocument.querySelector('.app[data-id="solto:athena-sobre"]'), 'a janela aparece na barra');
    sd.querySelector('[data-a="fechar"]').click();
    ok(await ate(() => !sim.janelas.some(j => j.app_id === 'athena:sobre')), 'Fechar fecha a janela');
    // Loja: instalar com progresso e remover com confirmação
    sim.acaoShell('abrir_loja');
    const lojaIf = () => document.querySelector('.jf iframe[src*="loja"]');
    ok(await ate(() => lojaIf() && lojaIf().contentDocument && lojaIf().contentDocument.querySelector('.lj-app')), 'Loja abre com a vitrine');
    const ld = lojaIf().contentDocument;
    const linhaDe = (nome) => [...ld.querySelectorAll('.lj-app')].find(l => l.querySelector('.lj-nome b').textContent === nome);
    linhaDe('OBS Studio').querySelector('[data-acao="instalar"]').click();
    ok(await ate(() => linhaDe('OBS Studio').querySelector('.lj-prog')), 'instalar mostra a barra de progresso');
    ok(await ate(() => linhaDe('OBS Studio').querySelector('[data-acao="remover"]'), 6000), 'terminou: vira botão de remover');
    linhaDe('OBS Studio').querySelector('[data-acao="remover"]').click();
    ok(await ate(() => linhaDe('OBS Studio').querySelector('.confirmando')), 'remover pede confirmação');
    linhaDe('OBS Studio').querySelector('[data-acao="remover"]').click();
    ok(await ate(() => linhaDe('OBS Studio').querySelector('[data-acao="instalar"]'), 6000), 'removido: volta o botão de instalar');
    ld.querySelector('[data-aba="atualizacoes"]').click();
    ok(await ate(() => ld.querySelectorAll('.lj-app').length === 2 && ld.querySelector('.lj-tudo')), 'aba Atualizações lista as pendentes');
    const jl = sim.janelas.find(j => j.app_id === 'athena:loja'); if (jl) sim.acaoJanela('fechar', jl.id);
    // tema claro é o padrão; escuro troca na hora
    ok(F.tarefas.contentDocument.documentElement.dataset.tema === 'claro' && camDoc().documentElement.dataset.tema === 'claro', 'tema claro é o padrão');
    sim.rota('POST', '/api/os/shell/prefs', { tema: 'escuro' });
    ok(await ate(() => F.tarefas.contentDocument.documentElement.dataset.tema === 'escuro' && camDoc().documentElement.dataset.tema === 'escuro'), 'tema escuro aplica nas barras e na camada');
    sim.rota('POST', '/api/os/shell/prefs', { tema: 'claro' });
    await espera(200);
  });

  // ------------------------------------------------------------------ 14. vidro líquido, central nova e Alt+Tab
  await grupo('14 vidro líquido', async () => {
    const VL = window.VidroLiquido;
    ok(VL && VL.suporta, 'o Chromium aceita a lente (filtro SVG no backdrop-filter)');
    // o mapa: neutro no meio, empurra para dentro nas bordas
    const img = new Image(); img.src = VL.mapa(200, 80, 40, 20);
    await new Promise(r => { img.onload = r; img.onerror = r; });
    const cv = document.createElement('canvas'); cv.width = img.width; cv.height = img.height;
    const g = cv.getContext('2d'); g.drawImage(img, 0, 0);
    const px = (x, y) => [...g.getImageData(Math.round(x * img.width / 200), Math.round(y * img.height / 80), 1, 1).data];
    const meio = px(100, 40), dir = px(199, 40), cima = px(100, 1);
    ok(Math.abs(meio[0] - 128) <= 2 && Math.abs(meio[1] - 128) <= 2, 'meio do vidro: sem deslocamento', meio);
    ok(dir[0] < 60 && Math.abs(dir[1] - 128) <= 6, 'borda direita: puxa para dentro (x)', dir);
    ok(cima[1] > 196 && Math.abs(cima[0] - 128) <= 6, 'borda de cima: puxa para dentro (y)', cima);
    const id = VL.filtro(200, 80, 40, {});
    const fl = document.getElementById(id);
    ok(fl && fl.querySelectorAll('feDisplacementMap').length === 3 && fl.querySelector('feImage'), 'filtro com 3 camadas (separação das cores)');
    ok(VL.filtro(200, 80, 40, {}) === id, 'filtro fica em cache por tamanho');
    // barra: as cápsulas de vidro usam a lente
    const vids = [...document.querySelectorAll('#vidros .vidro')];
    ok(vids.length >= 3 && vids.every(v => /url\(["']?#lg-/.test(v.style.backdropFilter)), 'cápsulas da barra com vidro líquido', vids.length);
    // central: peças soltas, o vidro só embaixo delas
    sim.comando('central');
    ok(await ate(() => cam().atual && cam().atual.popup === 'central'), 'central abre');
    const pecas = camDoc().querySelectorAll('.ct-t.lg').length;
    ok(await ate(() => document.querySelectorAll('#vidros-camada .vidro').length === pecas && pecas >= 14), 'um vidro por peça da central', `${pecas} peças / ${document.querySelectorAll('#vidros-camada .vidro').length} vidros`);
    const redondos = [...document.querySelectorAll('#vidros-camada .vidro')].filter(v => parseFloat(v.style.borderRadius) === parseFloat(v.style.width) / 2 && v.style.width === v.style.height);
    ok(redondos.length === camDoc().querySelectorAll('.ct-bola').length && redondos.length >= 8, 'botões redondos com vidro redondo', redondos.length);
    ok(F.camada.classList.contains('pecas'), 'sem a sombra da janela inteira');
    const casam = await ate(() => {
      const vs = [...document.querySelectorAll('#vidros-camada .vidro')], ps = [...camDoc().querySelectorAll('.ct-t.lg')];
      return vs.length === ps.length && ps.every((p, i) => { const r = p.getBoundingClientRect(), v = vs[i].style; return Math.abs(parseFloat(v.left) - r.left) <= 1 && Math.abs(parseFloat(v.width) - r.width) <= 1 && Math.abs(parseFloat(v.top) - r.top) <= 1 && Math.abs(parseFloat(v.height) - r.height) <= 1; });
    });
    ok(casam, 'cada vidro bate com a sua peça (posição e tamanho)');
    const wifiAntes = sim.status.wifi.ligado;
    camDoc().querySelector('[data-k="wifi"]').click();
    ok(await ate(() => sim.status.wifi.ligado !== wifiAntes), 'Wi-Fi alterna');
    camDoc().querySelector('[data-k="wifi"]').click();
    camDoc().querySelector('[data-m="midia_proxima"]').click();
    ok(await ate(() => /Noite em Recife/.test(camDoc().querySelector('.ct-mtx b').textContent)), 'próxima música');
    camDoc().querySelector('[data-k="tema"]').click();
    ok(await ate(() => camDoc().documentElement.dataset.tema === 'escuro' && F.tarefas.contentDocument.documentElement.dataset.tema === 'escuro'), 'botão de modo escuro troca o tema de tudo');
    sim.rota('POST', '/api/os/shell/prefs', { tema: 'claro' });
    await fecharTudo();
    ok(await ate(() => document.querySelectorAll('#vidros-camada .vidro').length === 0 && !F.camada.classList.contains('on')), 'fechar: a janela encolhe, some e o vidro das peças vai junto');
    // outro pop-up depois da central: volta a ser a janela inteira
    sim.comando('calendario');
    ok(await ate(() => cam().atual && cam().atual.popup === 'calendario' && document.querySelectorAll('#vidros-camada .vidro').length === 1 && !F.camada.classList.contains('pecas')), 'pop-up comum: um vidro só');
    await fecharTudo();
    // Alt+Tab
    const ativaAntes = sim.janelas.find(j => j.ativa);
    sim.comando('alternador', { alt: false });
    ok(await ate(() => cam().atual && cam().atual.popup === 'alternador'), 'Alt+Tab abre o alternador');
    const its = () => [...camDoc().querySelectorAll('.alt-it')];
    ok(its().length === sim.janelas.length && its()[1].classList.contains('on'), 'uma por janela, já na segunda (a anterior)');
    ok(its()[0].dataset.id === ativaAntes.id, 'a ativa vem primeiro');
    sim.comando('alternador');
    ok(await ate(() => its()[2].classList.contains('on')), 'Alt+Tab de novo anda um');
    tecla(camDoc(), 'Tab', { shiftKey: true });
    ok(its()[1].classList.contains('on'), 'Shift+Tab volta');
    const alvo = its()[1].dataset.id;
    tecla(camDoc(), 'Enter');
    ok(await ate(() => !cam().atual && sim.janelas.find(j => j.id === alvo).ativa), 'Enter vai para a janela escolhida');
    // vidro tonalizado e refração desligada
    sim.rota('POST', '/api/os/shell/prefs', { vidro: 'tonalizado', liquido: false });
    ok(await ate(() => F.tarefas.contentDocument.documentElement.dataset.vidro === 'tonalizado' && camDoc().documentElement.dataset.vidro === 'tonalizado'), 'vidro tonalizado nas barras e na camada');
    ok(await ate(() => [...document.querySelectorAll('#vidros .vidro')].every(v => !/url\(/.test(v.style.backdropFilter))), 'refração desligada: só desfoque');
    sim.rota('POST', '/api/os/shell/prefs', { vidro: 'translucido', liquido: true });
    ok(await ate(() => [...document.querySelectorAll('#vidros .vidro')].every(v => /url\(["']?#lg-/.test(v.style.backdropFilter))), 'refração volta');
  });

  // ------------------------------------------------------------------ 15. movimento (molas estilo macOS)
  await grupo('15 movimento', async () => {
    const MV = window.Movimento;
    ok(!!MV, 'motor de molas carregado');
    const cs = getComputedStyle(document.documentElement);
    ok(['suave', 'viva', 'quica', 'rapida', 'lenta'].every(k => /^linear\(/.test(cs.getPropertyValue('--m-' + k).trim()) && parseFloat(cs.getPropertyValue('--m-' + k + '-d')) > 0.2), 'curvas de mola (linear()) com duração');
    // a física: "viva" passa um tiquinho do alvo e assenta; "suave" nunca passa
    const simula = (nome) => { const m = new MV.Mola(0, nome); m.alvo = 1; let pico = 0, t = 0; while (m.passo(1 / 144) && t < 3) { t += 1 / 144; pico = Math.max(pico, m.x); } return { pico, t }; };
    const v = simula('viva'), su = simula('suave'), q = simula('quica');
    ok(v.pico > 1.005 && v.pico < 1.04 && v.t < 1.2, 'mola viva: passa 1–4% e assenta em < 1,2 s', v);
    ok(su.pico <= 1.0005 && su.t < 1.2, 'mola suave: sem passar do ponto', su);
    ok(q.pico > 1.05 && q.pico < 1.12, 'mola que quica: passa 5–12%', q);
    // a curva do CSS bate com a física (mesmo pico)
    const curva = cs.getPropertyValue('--m-viva').trim().replace(/^linear\(|\)$/g, '').split(',').map(Number);
    ok(Math.abs(Math.max(...curva) - v.pico) < 0.006, 'curva do CSS = física da mola', [Math.max(...curva), v.pico]);
    // pop-up: quem anima é o "compositor" (a janela inteira, com o vidro), e cresce a partir da âncora
    sim.comando('central');
    ok(await ate(() => cam().atual && cam().atual.popup === 'central'), 'central abre');
    const anims = F.camada.getAnimations();
    ok(anims.some(a => JSON.stringify(a.effect.getKeyframes()).includes('scale(0.86)')), 'a janela da central cresce com mola', anims.length);
    ok(!camDoc().querySelector('.pp.entra'), 'o pop-up não escorrega sozinho em cima do vidro');
    const orig = F.camada.style.transformOrigin.split(' ').map(parseFloat);
    ok(orig[0] > parseFloat(F.camada.style.width) * 0.5, 'a central cresce do canto onde foi chamada', F.camada.style.transformOrigin);
    ok(camDoc().getAnimations().length > 5, 'o conteúdo das peças acende em cascata');
    await espera(700);
    sim.comando('fechar');
    await espera(60);
    ok(F.camada.classList.contains('on') && F.camada.getAnimations().length > 0, 'fechar: a janela continua desenhada enquanto encolhe');
    ok(await ate(() => !F.camada.classList.contains('on')), 'e some no fim');
    // abrir de novo no meio da saída não perde o pop-up
    sim.comando('calendario'); await espera(40); sim.comando('fechar'); await espera(40); sim.comando('calendario');
    ok(await ate(() => cam().atual && cam().atual.popup === 'calendario' && F.camada.classList.contains('on')), 'reabrir no meio da saída');
    await espera(500);
    ok(F.camada.classList.contains('on') && getComputedStyle(F.camada).opacity === '1', 'e fica visível');
    await fecharTudo();
    // Alt+Tab: uma gota só, que escorrega
    sim.comando('alternador', { alt: false });
    ok(await ate(() => cam().atual && cam().atual.popup === 'alternador'), 'Alt+Tab abre');
    const gotas = camDoc().querySelectorAll('.alt-gota');
    const g0 = gotas[0] && gotas[0].style.transform;
    tecla(camDoc(), 'Tab');
    ok(gotas.length === 1 && gotas[0].style.transform !== g0, 'Alt+Tab: uma gota só, que muda de lugar', [gotas.length, g0, gotas[0] && gotas[0].style.transform]);
    tecla(camDoc(), 'Escape');
    await fecharTudo();
    // doca: molas na ampliação (entra macio, sai macio)
    sim.rota('POST', '/api/os/shell/prefs', { estilo: 'mac', doca_ampliar: true });
    ok(await ate(() => F.doca.contentDocument && F.doca.contentDocument.querySelector('.dc-trilho .app')), 'doca pronta');
    await espera(400);
    const dd = F.doca.contentDocument, tr = dd.querySelector('.dc-trilho'), ap = dd.querySelector('.dc-trilho .app');
    const r = ap.getBoundingClientRect(), x = r.left + r.width / 2, y = r.top + r.height / 2;
    const PE = dd.defaultView.PointerEvent;
    tr.dispatchEvent(new PE('pointerenter', { clientX: x, clientY: y }));
    tr.dispatchEvent(new PE('pointermove', { clientX: x, clientY: y, bubbles: true }));
    await espera(40);
    const escala = () => { const m = /scale\(([\d.]+)\)/.exec(ap.style.transform); return m ? +m[1] : 1; };
    const e1 = escala();
    ok(e1 > 1 && e1 < 1.5, 'ao entrar o ícone começa a crescer (sem pulo)', e1);
    await espera(500);
    ok(escala() > 1.55, 'e chega no tamanho ampliado', escala());
    tr.dispatchEvent(new PE('pointerleave', { clientX: x, clientY: y - 200 }));
    await espera(50);
    ok(escala() > 1.05, 'ao sair volta macio', escala());
    ok(await ate(() => !ap.style.transform), 'e assenta sem transform');
    sim.rota('POST', '/api/os/shell/prefs', { estilo: 'athena' });
    await espera(300);
    // janelas: minimizar "suga" até a barra, restaurar volta
    const j = sim.janelas.find(x => !x.minimizada);
    const el = document.querySelector(`.jf[data-id="${CSS.escape(j.id)}"]`);
    sim.acaoJanela('minimizar', j.id);
    await espera(60);
    ok(el && !el.hidden && el.getAnimations().length > 0, 'minimizar: a janela voa até a barra (animação)');
    ok(await ate(() => el.hidden), 'e some no fim');
    sim.acaoJanela('ativar', j.id);
    await espera(60);
    ok(!el.hidden && el.getAnimations().length > 0, 'restaurar: volta da barra');
    ok(await ate(() => !el.getAnimations().length && getComputedStyle(el).opacity === '1'), 'e fica inteira');
  });

  await fecharTudo();
  return { total, passou, falhas, baterias: bateria, resolucao: `${W}x${H}` };
}
