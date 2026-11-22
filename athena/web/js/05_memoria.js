// Athena · Memória (fatos, hábitos, padrões)

// ================= MEMÓRIA: o que a Athena sabe sobre o Senhor =================
const Memoria = (() => {
  const HUE = { quem: 190, gostos: 340, nao_gosta: 2, manias: 275, rotina: 42, pessoas: 160, projetos: 210, estudos: 235, metas: 28,
                datas: 305, lugares: 125, coisas: 195, saude: 150, humor: 52, piadas: 58, jeito: 178, outros: 200 };
  const el = (id) => document.getElementById(id);
  let P = null, H = null, D = null, tab = 'fatos', cat = 'all', lastDel = null, undoT = 0, freshId = null, learnOn = true, polled = Date.now() / 1000;
  const esc = (s) => String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);
  function quando(iso) {
    if (!iso) return '';
    const d = new Date(iso), s = (Date.now() - d) / 1000;
    if (s < 60) return 'agora';
    if (s < 3600) return 'há ' + Math.round(s / 60) + ' min';
    if (s < 86400) return 'há ' + Math.round(s / 3600) + ' h';
    if (s < 172800) return 'ontem';
    if (s < 30 * 86400) return 'há ' + Math.round(s / 86400) + ' dias';
    return d.toLocaleDateString('pt-BR');
  }
  function haQuanto(iso) {
    if (!iso) return '—';
    const dias = Math.max(0, Math.floor((Date.now() - new Date(iso)) / 86400000));
    return dias < 1 ? 'hoje' : dias === 1 ? '1 dia' : dias < 60 ? dias + ' dias' : Math.round(dias / 30) + ' meses';
  }
  async function load() {
    const r = await fetch('/api/memoria'); D = await r.json();
    setLearnUI(D.resumo.aprender);
    return D;
  }
  function setLearnUI(on) {
    learnOn = !!on;
    ['sw-mem', 'sw-mem2'].forEach(id => el(id) && el(id).classList.toggle('on', learnOn));
    const L = el('mem-learn'); if (L) L.classList.toggle('off', !learnOn);
    if (el('mem-learn-st')) el('mem-learn-st').textContent = learnOn ? 'LIGADO' : 'PAUSADO';
  }
  // número novo: troca na hora e dá um "pulinho" (só transform e opacity: não recalcula o painel a cada quadro)
  function countUp(node, to) {
    const from = node.dataset.v; node.dataset.v = to;
    node.textContent = to.toLocaleString('pt-BR');
    if (from === undefined || +from === to || !node.animate) return;
    node.animate([{ opacity: .3, transform: 'translate3d(0,6px,0) scale(.92)' }, { opacity: 1, transform: 'none' }], { duration: 420, easing: 'cubic-bezier(.16,1,.3,1)' });
  }
  function renderStats() {
    const r = D.resumo;
    countUp(el('mem-n-f'), r.fatos); countUp(el('mem-n-d'), r.diario);
    el('mem-n-s').textContent = haQuanto(r.desde);
    const por = Object.entries(r.por_categoria).sort((a, b) => b[1] - a[1]), tot = Math.max(1, r.fatos);
    el('mem-mix').innerHTML = por.map(([k, n], i) => `<i style="width:${(n / tot * 100).toFixed(2)}%;background:hsl(${HUE[k] ?? 200},88%,60%);animation-delay:${i * 60}ms" title="${esc(D.categorias[k]?.rotulo)}: ${n}"></i>`).join('');
    el('mem-mixleg').textContent = por.length ? por.slice(0, 3).map(([k, n]) => (D.categorias[k]?.emoji || '') + ' ' + (D.categorias[k]?.rotulo || k) + ' ' + n).join('  ·  ') : 'nada ainda';
    const sub = el('mem-set-sub'); if (sub) sub.textContent = r.fatos ? `${r.fatos} detalhe(s) guardado(s) sobre o Senhor` : 'Ela guarda os detalhes das conversas, até os pequenos';
    el('mem-foot-t').textContent = r.pendentes ? `Aprendendo ${r.pendentes} trecho(s) de conversa...` : 'Tudo fica guardado só no seu PC.';
  }
  function renderChips() {
    const box = el('mem-chips');
    if (tab !== 'fatos') { box.style.display = 'none'; return; }
    box.style.display = '';
    const por = D.resumo.por_categoria;
    const keys = (D.ordem || Object.keys(D.categorias)).filter(k => por[k]);
    box.innerHTML = `<button class="mem-chip ${cat === 'all' ? 'on' : ''}" style="--h:195" data-c="all">Tudo<em>${D.resumo.fatos}</em></button>` +
      keys.map(k => `<button class="mem-chip ${cat === k ? 'on' : ''}" style="--h:${HUE[k]}" data-c="${k}">${D.categorias[k].emoji} ${esc(D.categorias[k].rotulo)}<em>${por[k]}</em></button>`).join('');
    box.querySelectorAll('.mem-chip').forEach(b => b.onclick = () => { cat = b.dataset.c; renderChips(); renderBody(true); });
  }
  function renderBody(anim) {
    const body = el('mem-body'), q = (el('mem-q').value || '').trim().toLowerCase();
    const norm = (s) => s.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
    const nq = norm(q);
    let html = '', i = 0;
    const stag = (n) => anim ? `style="--h:VAR;animation-delay:${Math.min(n, 24) * 28}ms"` : 'style="--h:VAR"';
    if (tab === 'habitos') {
      html = habitosHTML();
    } else if (tab === 'padroes') {
      html = padroesHTML();
    } else if (tab === 'fatos') {
      const lst = D.fatos.filter(f => (cat === 'all' || f.cat === cat) && (!nq || norm(f.texto).includes(nq)));
      if (!D.fatos.length) {
        html = `<div class="mem-empty"><div><div class="big">🧠</div><b>Ainda não sei quase nada sobre o Senhor</b>Converse comigo do jeito que quiser: cada detalhe, até os pequenos, vai ficando guardado aqui.<br>Ou ensine agora mesmo no campo de baixo.</div></div>`;
      } else if (!lst.length) {
        html = `<div class="mem-empty"><div><div class="big">🔍</div><b>Nada encontrado</b>Tente outra palavra ou outra categoria.</div></div>`;
      } else {
        for (const k of (D.ordem || Object.keys(D.categorias))) {
          const g = lst.filter(f => f.cat === k); if (!g.length) continue;
          g.sort((a, b) => (b.vezes - a.vezes) || (b.visto || '').localeCompare(a.visto || ''));
          html += `<div class="mem-sec" style="--h:${HUE[k]}">${D.categorias[k].emoji} ${esc(D.categorias[k].rotulo)} · ${g.length}</div>`;
          for (const f of g) {
            const meta = [f.vezes > 1 ? `<span class="x3">${f.vezes}× MENCIONADO</span>` : '', `<span>${esc(quando(f.visto))}</span>`,
              f.origem === 'pedido' ? '<span class="pin">📌 O SENHOR PEDIU</span>' : f.origem === 'painel' ? '<span class="pin">✎ ENSINADO AQUI</span>' : f.origem === 'padrao' ? '<span class="pin">🔎 PERCEBIDO E CONFIRMADO</span>' : ''].filter(Boolean).join('<span>·</span>');
            const an = anim && i < 12;   // só os primeiros entram em cascata (o resto já está fora da tela)
            html += `<div class="mem-item ${an ? 'in' : ''} ${f.id === freshId ? 'fresh' : ''}" data-id="${f.id}" ${(an ? stag(i) : 'style="--h:VAR"').replace('VAR', HUE[k])}>`; i++; html += `
              <div class="mem-txt"><p>${esc(f.texto)}</p><div class="mem-meta">${meta}</div></div>
              <div class="mem-act"><button title="Corrigir" data-a="edit">✎</button><button class="del" title="Esquecer" data-a="del">✕</button></div></div>`;
          }
        }
      }
    } else {
      const lst = D.diario.filter(x => !nq || norm(x.texto).includes(nq));
      if (!lst.length) html = `<div class="mem-empty"><div><div class="big">📖</div><b>O diário ainda está em branco</b>Aqui vão ficar as coisas que a gente fizer junto, Senhor: os sites, as conquistas, os momentos.</div></div>`;
      let dia = '';
      for (const x of lst) {
        const d = new Date(x.data), hoje = new Date(), ont = new Date(Date.now() - 86400000);
        const lab = d.toDateString() === hoje.toDateString() ? 'Hoje' : d.toDateString() === ont.toDateString() ? 'Ontem' : d.toLocaleDateString('pt-BR', { day: '2-digit', month: 'long', year: 'numeric' });
        if (lab !== dia) { html += (dia ? '</div>' : '') + `<div class="mem-day">${lab}</div><div class="mem-tl">`; dia = lab; }
        html += `<div class="mem-ev ${anim ? 'mem-item in' : ''}" data-id="${x.id}" style="--h:195;${anim ? `animation-delay:${Math.min(i++, 24) * 28}ms` : ''}"><span class="t">${d.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' })}</span><p>${esc(x.texto)}</p>
          <div class="mem-act"><button class="del" title="Apagar do diário" data-a="ddel">✕</button></div></div>`;
      }
      if (dia) html += '</div>';
    }
    body.innerHTML = html;
    body.querySelectorAll('.mem-ev.mem-item').forEach(e => { e.classList.remove('mem-item'); e.style.animation = anim ? 'memIn .5s cubic-bezier(.16,1,.3,1) backwards' : ''; e.style.animationDelay = e.style.animationDelay; });
    body.querySelectorAll('[data-a]').forEach(b => b.onclick = async (ev) => {
      ev.stopPropagation(); const a = b.dataset.a, pid = b.closest('[data-pid]');
      if (a === 'sim' || a === 'nao' || a === 'desfaz') { await responder(pid.dataset.pid, a === 'sim', pid); setTimeout(() => refresh(false), 300); return; }
      if (a === 'gerar') {
        b.classList.add('busy'); b.textContent = 'Escrevendo';
        const r = await fetch('/api/padroes/relatorio', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ mode: currentMode }) });
        if (!r.ok) { b.classList.remove('busy'); b.textContent = '⚠ a IA não respondeu; tentar de novo'; return; }
        relIdx = 0; logLine('ok', '📜 relatório do Senhor escrito'); await refresh(true); return;
      }
      if (a === 'old') return;
      act(a, b.closest('[data-id]'));
    });
    body.querySelectorAll('select[data-a=old]').forEach(sel => sel.onchange = () => { relIdx = +sel.value; renderBody(false); });
    body.querySelectorAll('.mem-item p').forEach(p => p.ondblclick = () => act('edit', p.closest('[data-id]')));
    if (freshId) { const n = body.querySelector(`[data-id="${freshId}"]`); if (n) n.scrollIntoView({ block: 'center', behavior: 'smooth' }); setTimeout(() => { freshId = null; body.querySelectorAll('.fresh').forEach(x => x.classList.remove('fresh')); }, 2600); }
  }
  function sumir(node, then) { node.classList.add('out'); node.addEventListener('animationend', () => then(), { once: true }); setTimeout(then, 450); }
  async function act(a, node) {
    if (!node) return;
    const id = node.dataset.id;
    if (a === 'del') {
      const f = D.fatos.find(x => x.id === id);
      let done = false;
      sumir(node, async () => {
        if (done) return; done = true;
        await fetch('/api/memoria/fato/' + id, { method: 'DELETE' });
        lastDel = { id, texto: f ? f.texto : '' }; showUndo('Esquecido: ' + (f ? f.texto : ''));
        logLine('warn', 'memória: esquecido — ' + (f ? f.texto : id));
        await refresh(false);
      });
    } else if (a === 'ddel') {
      let done = false;
      sumir(node, async () => { if (done) return; done = true; await fetch('/api/memoria/diario/' + id, { method: 'DELETE' }); await refresh(false); });
    } else if (a === 'edit') {
      const p = node.querySelector('p'), f = D.fatos.find(x => x.id === id); if (!p || !f || p.isContentEditable) return;
      node.classList.add('editing'); p.contentEditable = 'true'; p.focus();
      const r = document.createRange(); r.selectNodeContents(p); const sel = getSelection(); sel.removeAllRanges(); sel.addRange(r);
      const meta = node.querySelector('.mem-meta'), s = document.createElement('select');
      s.innerHTML = (D.ordem || Object.keys(D.categorias)).map(k => [k, D.categorias[k]]).map(([k, v]) => `<option value="${k}" ${k === f.cat ? 'selected' : ''}>${v.emoji} ${esc(v.rotulo)}</option>`).join('');
      meta.prepend(s);
      let fim = false;
      const salvar = async (ok) => {
        if (fim) return; fim = true;
        p.contentEditable = 'false'; node.classList.remove('editing');
        const novo = p.textContent.trim();
        if (ok && (novo !== f.texto || s.value !== f.cat) && novo) {
          await fetch('/api/memoria/fato/' + id, { method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ texto: novo, cat: s.value }) });
          logLine('ok', 'memória: corrigido — ' + novo); freshId = id;
        }
        await refresh(false);
      };
      p.onkeydown = (e) => { if (e.key === 'Enter') { e.preventDefault(); salvar(true); } if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); salvar(false); } };
      p.onblur = () => setTimeout(() => { if (document.activeElement !== s) salvar(true); }, 120);
      s.onchange = () => salvar(true);
    }
  }
  function showUndo(t) {
    el('mem-undo-t').textContent = t; el('mem-undo').classList.add('show');
    clearTimeout(undoT); undoT = setTimeout(() => el('mem-undo').classList.remove('show'), 6000);
  }
  async function undo() {
    if (!lastDel) return;
    await fetch('/api/memoria/fato/' + lastDel.id + '/restaurar', { method: 'POST' });
    freshId = lastDel.id; lastDel = null; el('mem-undo').classList.remove('show');
    logLine('ok', 'memória: lembrança restaurada'); await refresh(false);
  }
  async function refresh(anim) {
    await load();
    if (tab === 'habitos') { try { H = await (await fetch('/api/habitos')).json(); } catch (_) { H = null; } }
    if (tab === 'padroes') { try { P = await (await fetch('/api/padroes')).json(); } catch (_) { P = null; } }
    renderStats(); renderChips(); renderBody(anim);
  }
  // markdown simples do relatório (negrito, itálico, listas)
  function md(t) {
    const linhas = esc(t).split(/\n/); let out = '', lista = false;
    for (let l of linhas) {
      l = l.replace(/\*\*(.+?)\*\*/g, '<b>$1</b>').replace(/(^|\s)_(.+?)_(?=\s|$|[.,!])/g, '$1<em>$2</em>').replace(/(^|\s)\*(?!\*)(.+?)\*(?=\s|$|[.,!])/g, '$1<em>$2</em>');
      if (/^\s*[-•]\s+/.test(l)) { if (!lista) { out += '<ul>'; lista = true; } out += '<li>' + l.replace(/^\s*[-•]\s+/, '') + '</li>'; }
      else { if (lista) { out += '</ul>'; lista = false; } if (l.trim()) out += '<p>' + l + '</p>'; }
    }
    return out + (lista ? '</ul>' : '');
  }
  let relIdx = 0;
  function padroesHTML() {
    if (!P) return '<div class="mem-empty"><div><div class="big">🔎</div><b>Não consegui ler os padrões agora</b></div></div>';
    let h = '';
    const rel = P.relatorios[relIdx];
    if (rel) {
      const dt = new Date(rel.data);
      h += `<div class="pd-rel"><h4>📜 Relatório do Senhor <small>${dt.toLocaleDateString('pt-BR', { day: '2-digit', month: 'long' })}</small></h4><div class="txt">${md(rel.texto)}</div>
        <div class="pd-btns"><button class="pd-btn" data-a="gerar">↻ Gerar um novo agora</button>${P.relatorios.length > 1 ? `<span class="pd-old">ANTERIORES<select data-a="old">${P.relatorios.map((r, i) => `<option value="${i}" ${i === relIdx ? 'selected' : ''}>${new Date(r.data).toLocaleDateString('pt-BR')}</option>`).join('')}</select></span>` : ''}</div></div>`;
    } else {
      h += `<div class="pd-rel"><h4>📜 Relatório do Senhor</h4><div class="txt"><p>Toda semana eu escrevo aqui o que percebi sobre o Senhor: o que o Senhor diz, o que faz e o que muda. O primeiro sai quando eu tiver dados suficientes, ou agora, se o Senhor quiser.</p></div>
        <div class="pd-btns"><button class="pd-btn" data-a="gerar">✨ Gerar o primeiro agora</button></div></div>`;
    }
    const item = (x, i, ok) => `<div class="pd-item ${ok ? 'ok' : ''} mem-item in" data-pid="${esc(x.id)}" style="--h:45;animation-delay:${120 + i * 40}ms"><span class="q">${ok ? '✅' : x.origem === 'ia' ? '💡' : '🤔'}</span>
      <div class="tx"><p>${esc(x.texto)}</p><small>${ok ? 'CONFIRMADO PELO SENHOR · VIROU DETALHE DA MEMÓRIA' : `<span class="pd-forca"><i style="transform:scaleX(${(x.forca || .4).toFixed(2)})"></i></span>${esc((x.evid || '').toUpperCase())}${x.origem === 'ia' ? ' · INTUIÇÃO DA ATHENA' : ''}`}</small></div>
      ${ok ? '<div class="pd-yn"><button class="n" data-a="desfaz">Desfazer</button></div>' : '<div class="pd-yn"><button class="y" data-a="sim">✓ Acertou</button><button class="n" data-a="nao">✗ Errou</button></div>'}</div>`;
    h += `<div class="mem-sec" style="--h:45">🤔 Palpites para o Senhor confirmar · ${P.pendentes.length}</div>`;
    h += P.pendentes.length ? P.pendentes.map((x, i) => item(x, i, false)).join('') : '<div class="hab-none">Nenhum palpite pendente. Eu aviso quando perceber algo novo.</div>';
    if (P.confirmados.length) { h += `<div class="mem-sec" style="--h:150">✅ Confirmados · ${P.confirmados.length}</div>` + P.confirmados.map((x, i) => item(x, i, true)).join(''); }
    if (P.negados) h += `<div class="mem-foot" style="padding:8px 0 0">${P.negados} palpite(s) que eu errei — não insisto neles.</div>`;
    return h;
  }
  async function responder(id, acertou, node) {
    if (node) node.classList.add('out');
    const r = await fetch('/api/padroes/responder', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ id, acertou }) });
    const d = await r.json().catch(() => ({}));
    logLine(acertou ? 'ok' : 'warn', '🔎 palpite ' + (acertou ? 'confirmado' : 'descartado') + ': ' + (d.palpite ? d.palpite.texto : id));
    return d;
  }
  function habitosHTML() {
    if (!H || H.eventos < 3) return `<div class="mem-empty"><div><div class="big">🔭</div><b>Ainda estou observando o Senhor</b>Conforme o Senhor ouve música, pede rotas, abre notícias e conversa comigo, eu vou montando o retrato dos seus hábitos aqui.</div></div>`;
    const bars = (lst, hue, fmt) => { const mx = Math.max(1, ...lst.map(x => x.v)); return lst.map((x, i) => `<div class="hab-row" style="--h:${hue}"><span>${esc(x.nome)}</span><div class="hab-bar"><i style="transform:scaleX(${(x.v / mx).toFixed(3)});animation-delay:${120 + i * 50}ms"></i></div><em>${fmt(x)}</em></div>`).join(''); };
    const mu = H.musica, parteAgora = (() => { const h = new Date().getHours(); return h < 5 ? 'madrugada' : h < 12 ? 'manhã' : h < 18 ? 'tarde' : 'noite'; })();
    let out = '<div class="hab-grid">', k = 0;
    const card = (hue, ttl, sub, inner, wide) => `<div class="hab-card ${wide ? 'wide' : ''}" style="--h:${hue};animation-delay:${(k++) * 70}ms"><h4>${ttl}${sub ? `<small>${sub}</small>` : ''}</h4>${inner}</div>`;
    // 🎵 música
    let m = '';
    if (mu.artistas.length) {
      m += bars(mu.artistas.slice(0, 6).map(a => ({ nome: a.nome, v: a.score })), 330, x => x.v.toFixed(0) + ' pts');
      m += '<div class="hab-parts">' + ['manhã', 'tarde', 'noite', 'madrugada'].map(p => `<div class="hab-part ${p === parteAgora ? 'agora' : ''}" style="--h:330"><small>${p}${p === parteAgora ? ' · agora' : ''}</small><div>${esc((mu.por_parte[p] || []).slice(0, 2).join(', ') || '—')}</div></div>`).join('') + '</div>';
      if (mu.favoritas.length) m += `<div class="hab-sub">Favoritas: <b>${mu.favoritas.slice(0, 3).map(f => esc(f.musica || f.artista)).join(' · ')}</b></div>`;
      if (mu.evita.length || mu.odeio.length) m += `<div class="hab-tags" style="--h:0">${[...mu.odeio.map(x => x.split(' — ')[1] || x), ...mu.evita].slice(0, 6).map(x => `<span class="no">${esc(x)}</span>`).join('')}</div>`;
    } else m = '<div class="hab-none">Ainda não ouvi música com o Senhor.</div>';
    out += card(330, '🎵 Gosto musical', mu.artistas.length ? 'aprendido pelo que o Senhor ouve' : '', m, true);
    // 📍 lugares
    const MOD = { car: 'de carro', moto: 'de moto', foot: 'a pé', walk: 'a pé', bike: 'de bike' };
    out += card(125, '📍 Lugares', '', H.lugares.length ? bars(H.lugares.slice(0, 5).map(l => ({ nome: l.nome + (l.parte ? ' · ' + l.parte : '') + (l.modo ? ' · ' + (MOD[l.modo] || l.modo) : ''), v: l.n })), 125, x => x.v + '×') : '<div class="hab-none">Nenhuma rota ainda.</div>');
    // 💬 assuntos
    out += card(205, '💬 Assuntos', '', H.assuntos.length ? bars(H.assuntos.slice(0, 5).map(a => ({ nome: a.nome, v: a.n })), 205, x => x.v + '×') : '<div class="hab-none">Ainda conversando.</div>');
    // 📰 notícias e ⚡ recursos
    out += card(42, '📰 Notícias que abre', '', H.noticias.length ? bars(H.noticias.slice(0, 5).map(a => ({ nome: a.nome, v: a.n })), 42, x => x.v + '×') : '<div class="hab-none">Nenhuma notícia aberta ainda.</div>');
    out += card(275, '⚡ O que mais usa', '', H.recursos.length ? `<div class="hab-tags" style="--h:275">${H.recursos.slice(0, 10).map(r => `<span>${esc(r.nome)} · ${r.n}</span>`).join('')}</div>` : '<div class="hab-none">—</div>');
    // 🕒 quando
    const g = H.grade, mx = Math.max(1, ...g.flat()), DIAS = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];
    let heat = '<div class="hab-heat" style="--h:190"><b></b>' + Array.from({ length: 24 }, (_, h) => `<span class="hh">${h % 3 ? '' : h}</span>`).join('');
    g.forEach((row, d) => { heat += `<b>${DIAS[d]}</b>` + row.map((v, h) => `<i style="--a:${(0.06 + 0.94 * Math.pow(v / mx, 0.6)).toFixed(3)}" title="${DIAS[d]} ${h}h: ${v}"></i>`).join(''); });
    heat += '</div>';
    const quando = [H.pico_hora ? 'costuma usar a Athena entre <b>' + H.pico_hora + '</b>' : '', H.dia_mais ? 'mais às <b>' + H.dia_mais + 's</b>' : ''].filter(Boolean).join(' · ');
    out += card(190, '🕒 Quando o Senhor me usa', '', heat + (quando ? `<div class="hab-sub">${quando.charAt(0).toUpperCase() + quando.slice(1)}</div>` : ''), true);
    return out + '</div>';
  }
  function moveTabPill() {
    const box = el('mem-tabs'), b = box.querySelector('button.on'), pill = box.querySelector('.mem-pill');
    pill.style.transform = `translateX(${b.offsetLeft}px) scaleX(${(b.offsetWidth / 100).toFixed(4)})`;
  }
  async function open(destacarNovo, aba) {
    const m = el('memoria');
    if (!m.classList.contains('open') || aba) {
      // abre sempre no começo (Detalhes, todas as categorias, sem busca) ou na aba pedida
      tab = aba || 'fatos'; cat = 'all'; el('mem-q').value = ''; relIdx = 0;
      el('mem-tabs').querySelectorAll('button').forEach(x => x.classList.toggle('on', x.dataset.t === tab));
    }
    if (!m.classList.contains('open')) {
      m.classList.add('open'); document.body.classList.add('mem-aberta');
      const box = m.querySelector('.mem-box'), lite = document.body.classList.contains('lite');
      // o globo por trás dorme enquanto o painel está aberto (a placa de vídeo fica toda para o painel)
      clearTimeout(m._zz); m._zz = setTimeout(() => { if (m.classList.contains('open')) athenaSphere.sleep(true); }, 700);
      m.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 260, easing: 'ease-out' });
      box.animate([{ opacity: 0, transform: 'translate3d(0,24px,0) scale(.95)' }, { opacity: 1, transform: 'none' }],
        { duration: lite ? 280 : (typeof SPRING_IN !== 'undefined' && SPRING_IN ? SPRING_IN.ms : 600), easing: !lite && typeof SPRING_IN !== 'undefined' && SPRING_IN ? SPRING_IN.css : 'cubic-bezier(.16,1,.3,1)' });
    }
    el('mem-btn').classList.remove('new');
    if (destacarNovo && D && D.fatos[0]) freshId = null;
    await refresh(true);
    if (destacarNovo && D.fatos.length) { const novo = [...D.fatos].sort((a, b) => (b.criado || '').localeCompare(a.criado || ''))[0]; freshId = novo.id; renderBody(false); }
    requestAnimationFrame(moveTabPill);
  }
  function close() {
    const m = el('memoria'); if (!m.classList.contains('open')) return;
    clearTimeout(m._zz); athenaSphere.sleep(false); document.body.classList.remove('mem-aberta');
    const box = m.querySelector('.mem-box');
    const a = box.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'translate3d(0,16px,0) scale(.96)' }], { duration: 240, easing: 'cubic-bezier(.4,0,1,1)', fill: 'forwards' });
    m.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 260, easing: 'ease-in', fill: 'forwards' });
    a.finished.then(() => { m.classList.remove('open'); m.getAnimations().forEach(x => x.cancel()); box.getAnimations().forEach(x => x.cancel()); }, () => {});   // animação cancelada (abriu de novo antes de fechar): nada a fazer
  }
  async function toggleLearn() {
    const r = await fetch('/api/memoria/aprender', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ on: !learnOn }) });
    const e = await r.json(); setLearnUI(e.aprender);
    logLine(e.aprender ? 'ok' : 'warn', e.aprender ? 'memória: aprendendo sobre o Senhor' : 'memória: aprendizado pausado (o que ela já sabe continua)');
    if (el('memoria').classList.contains('open')) refresh(false);
  }
  async function add() {
    const inp = el('mem-new'), t = inp.value.trim(); if (!t) { inp.focus(); return; }
    const r = await fetch('/api/memoria/fato', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ texto: t, cat: el('mem-new-cat').value }) });
    const d = await r.json();
    if (!r.ok) { showUndo('⚠ ' + (d.error || 'não guardei')); return; }
    inp.value = ''; freshId = d.fato.id; cat = 'all';
    logLine('ok', 'memória: ensinado — ' + d.fato.texto);
    await refresh(false);
  }
  async function wipe(b) {
    if (!b.classList.contains('armed')) { b.classList.add('armed'); b.textContent = 'CLIQUE DE NOVO PARA APAGAR TUDO'; setTimeout(() => { b.classList.remove('armed'); b.textContent = 'APAGAR TUDO'; }, 3500); return; }
    b.classList.remove('armed'); b.textContent = 'APAGAR TUDO';
    await fetch('/api/memoria/apagar', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ confirma: 'APAGAR' }) });
    logLine('warn', 'memória: tudo apagado'); await refresh(true);
  }
  // aviso discreto quando ela aprende algo novo (o aprendizado roda em segundo plano)
  let toastT = 0, fila = [], mostrando = false;
  function toast(txt, o) {
    if (mostrando) { fila.push([txt, o]); return; }   // um aviso de cada vez
    mostrando = true;
    o = o || {};
    el('mem-toast-t').textContent = txt; el('mem-toast-s').textContent = o.titulo || 'A ATHENA APRENDEU'; el('mem-toast-ic').textContent = o.icone || '🧠';
    const b = el('mem-toast-b'); b.hidden = !o.botao; if (o.botao) { b.textContent = o.botao; b.onclick = (e) => { e.stopPropagation(); clearTimeout(toastT); el('mem-toast')._fim(); o.acao && o.acao(); }; }
    const t = el('mem-toast'); t.onclick = () => { clearTimeout(toastT); t._fim(); (o.clique || (() => open(true)))(); };
    t.classList.add('show');
    const fim = () => { t.classList.remove('show'); setTimeout(() => { mostrando = false; const n = fila.shift(); if (n) toast(n[0], n[1]); }, 650); };
    clearTimeout(toastT); toastT = setTimeout(fim, o.ms || 6500);
    t._fim = fim;
    el('mem-btn').classList.add('new');
  }
  async function poll() {
    try {
      const r = await fetch('/api/memoria/novidades?desde=' + polled); const d = await r.json();
      polled = d.agora;
      for (const n of d.itens) {
        const lst = [...n.novos, ...n.atualizados];
        lst.forEach(t => logLine('ok', '🧠 memória: ' + t));
        if (n.diario) logLine('ok', '🧠 diário: ' + n.diario);
        // o aviso embaixo aparece no máximo 1 vez a cada 45 min; o resto fica só na Atividade e no pontinho do 🧠
        let ultimo = 0; try { ultimo = +localStorage.getItem('athena_mem_toast') || 0; } catch (_) {}
        if ((lst.length || n.diario) && Date.now() - ultimo < 45 * 60000) { el('mem-btn').classList.add('new'); continue; }
        try { localStorage.setItem('athena_mem_toast', Date.now()); } catch (_) {}
        if (lst.length) toast(lst.length === 1 ? lst[0].replace(/^O Senhor /, '') : `${lst.length} detalhes novos — ${lst[0].replace(/^O Senhor /, '')}`);
        else if (n.diario) toast('No diário: ' + n.diario);
      }
      if (d.itens.length && el('memoria').classList.contains('open')) refresh(false);
    } catch (_) {}
  }
  function afterChat(bubble, data) {
    [8000, 25000, 60000].forEach(ms => setTimeout(poll, ms));
    // de vez em quando, depois de uma conversa normal, ela pergunta se acertou um palpite
    if (bubble && data && !data.memoria && !data.music && !data.gps && !data.decide && !data.body) setTimeout(() => talvezPerguntar(bubble), 2200);
  }
  async function talvezPerguntar(bubble) {
    try {
      const d = await (await fetch('/api/padroes/perguntar')).json(); const x = d.palpite; if (!x) return;
      const box = document.createElement('div'); box.className = 'pd-ask';
      box.innerHTML = `<small>🤔 PERCEBI UMA COISA SOBRE O SENHOR</small><p>${esc(x.texto)} Acertei?</p><div class="pd-yn"><button class="y">✓ Acertou</button><button class="n">✗ Errou</button></div>`;
      box.querySelector('.y').onclick = async () => { await responder(x.id, true); box.classList.add('done'); box.querySelector('p').innerHTML = '✅ Guardado: ' + esc(x.texto); box.querySelector('.pd-yn').remove(); };
      box.querySelector('.n').onclick = async () => { await responder(x.id, false); box.classList.add('done'); box.querySelector('p').textContent = 'Anotado, Senhor: errei essa. Não insisto mais nela.'; box.querySelector('.pd-yn').remove(); };
      bubble.appendChild(box); chatEl.scrollTop = chatEl.scrollHeight;
      logLine('info', '🔎 palpite para o Senhor confirmar: ' + x.texto);
    } catch (_) {}
  }
  let avisoDesde = Date.now() / 1000 - 600;
  async function avisos() {
    if (document.hidden) return;
    try {
      const d = await (await fetch('/api/padroes/avisos?desde=' + avisoDesde)).json(); avisoDesde = d.agora;
      for (const a of d.avisos) {
        logLine('info', '🔎 ' + a.texto);
        if (a.tipo === 'relatorio') toast(a.texto, { titulo: 'RELATÓRIO DO SENHOR', icone: '📜', botao: '📜 Ler', acao: () => open(false, 'padroes'), clique: () => open(false, 'padroes'), ms: 12000 });
        else if (a.tipo === 'rotina_chuva') toast(a.texto, { titulo: 'A ATHENA SE ADIANTOU', icone: '☔', ms: 14000, clique: () => {} });
        else toast(a.texto, { titulo: 'A ATHENA SE ADIANTOU', icone: '🎵', botao: a.acao && a.acao.rotulo, ms: 12000, clique: () => {},
                              acao: () => { if (a.acao && a.acao.msg) { document.getElementById('input').value = a.acao.msg; document.getElementById('send-btn').click(); } } });
      }
    } catch (_) {}
  }
  setTimeout(avisos, 15000); setInterval(avisos, 5 * 60000);
  // a resposta do chat pode trazer uma ação da memória
  function handle(bubble, m) {
    if (!m) return;
    if (m.acao === 'abrir') setTimeout(() => open(false, m.aba), 500);
    else if (m.acao === 'lembrou' && m.fato) {
      const b = document.createElement('button'); b.className = 'open-chip mem-chip-b'; b.textContent = '🧠 GUARDADO NA MEMÓRIA';
      b.onclick = () => { freshId = m.fato.id; open(); }; bubble.appendChild(b);
      el('mem-btn').classList.add('new');
    } else if (m.acao === 'esqueceu' && m.ids) {
      const b = document.createElement('button'); b.className = 'open-chip mem-chip-b'; b.textContent = '↺ DESFAZER (' + m.ids.length + ')';
      b.onclick = async () => { for (const id of m.ids) await fetch('/api/memoria/fato/' + id + '/restaurar', { method: 'POST' }); b.textContent = '✓ RESTAURADO'; b.disabled = true; logLine('ok', 'memória: lembrança restaurada'); };
      bubble.appendChild(b);
    } else if (m.acao === 'aprender') setLearnUI(m.on);
  }
  // categorias do campo "ensinar"
  fetch('/api/memoria').then(r => r.json()).then(d => {
    D = d; setLearnUI(d.resumo.aprender);
    el('mem-new-cat').innerHTML = (d.ordem || Object.keys(d.categorias)).map(k => [k, d.categorias[k]]).map(([k, v]) => `<option value="${k}" ${k === 'outros' ? 'selected' : ''}>${v.emoji} ${esc(v.rotulo)}</option>`).join('');
    const sub = el('mem-set-sub'); if (sub && d.resumo.fatos) sub.textContent = `${d.resumo.fatos} detalhe(s) guardado(s) sobre o Senhor`;
  }).catch(() => {});
  el('mem-new').addEventListener('keydown', (e) => { if (e.key === 'Enter') add(); });
  el('mem-q').addEventListener('input', () => renderBody(false));
  el('mem-tabs').querySelectorAll('button').forEach(b => b.onclick = () => {
    el('mem-tabs').querySelectorAll('button').forEach(x => x.classList.toggle('on', x === b)); tab = b.dataset.t; moveTabPill();
    if (tab === 'habitos' || tab === 'padroes') refresh(true); else { renderChips(); renderBody(true); }
  });
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && el('memoria').classList.contains('open') && !document.querySelector('.mem-item.editing')) { e.stopImmediatePropagation(); close(); }
  }, true);
  return { open, close, toggleLearn, add, wipe, undo, handle, afterChat, poll, avisos, toast };
})();
