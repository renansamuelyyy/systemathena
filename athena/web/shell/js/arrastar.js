// Athena Shell · arrastar e soltar com animação FLIP (barra, doca e grade do Menu Iniciar).
// Durante o arrasto nada muda de lugar no DOM: o item segue o ponteiro com transform e os vizinhos abrem espaço com
// transform, a partir dos retângulos lidos UMA vez no começo. Só no fim a ordem do DOM muda (sem salto visual).

const DURACAO = 190;

/** FLIP genérico: lê posições, aplica a mudança, inverte com transform e anima até o lugar novo. */
export function flip(elementos, mudar, duracao = 220) {
  const antes = new Map();
  for (const el of elementos) antes.set(el, el.getBoundingClientRect());
  mudar();
  const mexidos = [];
  for (const el of elementos) {
    if (!el.isConnected) continue;
    const a = antes.get(el), d = el.getBoundingClientRect();
    const dx = a.left - d.left, dy = a.top - d.top;
    if (Math.abs(dx) < 0.5 && Math.abs(dy) < 0.5) continue;
    el.style.transition = 'none';
    el.style.transform = `translate(${dx}px, ${dy}px)`;
    mexidos.push(el);
  }
  if (!mexidos.length) return;
  // um único reflow para todos, depois a animação roda só no compositor
  void document.body.offsetWidth;
  for (const el of mexidos) {
    el.style.transition = `transform ${duracao}ms cubic-bezier(.2,.8,.2,1)`;
    el.style.transform = '';
    setTimeout(() => { if (el.style.transform === '') el.style.transition = ''; }, duracao + 30);
  }
}

/**
 * Liga o arrasto num contêiner.
 * opções: seletor (itens), eixo ("x" ou "grade"), limiar (px para começar), podeTirar(el), foraLimite (px para fora da barra),
 * foraLado ("cima" | "baixo"), aoSoltar(id, indiceNovo, idsNaOrdem) → Promise<bool>, aoTirar(id) → Promise<bool>,
 * aoComecar(), aoTerminar(). Devolve uma função que desliga tudo e um getter `ativo`.
 */
export function ativarArrasto(container, op) {
  const o = { eixo: 'x', limiar: 4, foraLimite: 60, foraLado: 'cima', podeTirar: () => false, ...op };
  let s = null;           // sessão de arrasto em andamento
  let quadro = 0;

  const itens = () => [...container.querySelectorAll(o.seletor)].filter(el => !el.hidden && el.offsetParent !== null);

  function baixo(e) {
    if (e.button !== 0 || s) return;
    const el = e.target.closest(o.seletor);
    if (!el || !container.contains(el) || el.dataset.semArrasto != null) return;
    s = { el, id: el.dataset.id, x0: e.clientX, y0: e.clientY, x: e.clientX, y: e.clientY, pid: e.pointerId, ativo: false };
  }

  function comecar() {
    const lista = itens();
    s.lista = lista;
    s.ret = lista.map(el => el.getBoundingClientRect());
    s.ini = lista.indexOf(s.el);
    s.alvo = s.ini;
    s.ativo = true;
    s.fora = false;
    try { s.el.setPointerCapture(s.pid); } catch (_) { /* ponteiro já solto */ }
    container.classList.add('em-arrasto');
    s.el.classList.add('arrastando');
    for (const el of lista) { el.style.willChange = 'transform'; if (el !== s.el) el.style.transition = `transform ${DURACAO}ms cubic-bezier(.2,.8,.2,1)`; }
    o.aoComecar && o.aoComecar(s.id);
  }

  function indiceAlvo() {
    const r = s.ret[s.ini];
    const cx = r.left + r.width / 2 + (s.x - s.x0), cy = r.top + r.height / 2 + (s.y - s.y0);
    if (o.eixo === 'x') {
      let n = 0;
      s.ret.forEach((q, k) => { if (k !== s.ini && q.left + q.width / 2 < cx) n++; });
      return n;
    }
    // grade: a vaga mais perto do centro do item arrastado
    let melhor = s.ini, dist = Infinity;
    s.ret.forEach((q, k) => { const d = (q.left + q.width / 2 - cx) ** 2 + (q.top + q.height / 2 - cy) ** 2; if (d < dist) { dist = d; melhor = k; } });
    return melhor;
  }

  function ordemCom(alvo, sess = s) {
    const ids = sess.lista.map(el => el.dataset.id);
    const [x] = ids.splice(sess.ini, 1);
    ids.splice(alvo, 0, x);
    return ids;
  }

  function pintar() {
    quadro = 0;
    if (!s || !s.ativo) return;
    const dx = s.x - s.x0, dy = s.y - s.y0;
    const saiu = o.podeTirar(s.el) && (o.foraLado === 'cima' ? -dy > o.foraLimite : dy > o.foraLimite);
    if (saiu !== s.fora) { s.fora = saiu; s.el.classList.toggle('fora', saiu); }
    s.el.style.transform = o.eixo === 'x' ? `translate(${dx}px, ${Math.max(-140, Math.min(140, dy))}px)` : `translate(${dx}px, ${dy}px)`;
    s.alvo = saiu ? s.ini : indiceAlvo();
    // vizinhos: cada um vai para a vaga que ocupa na ordem nova
    const ordem = ordemCom(s.alvo);
    s.lista.forEach((el, k) => {
      if (el === s.el) return;
      const novo = ordem.indexOf(el.dataset.id);
      const a = s.ret[k], b = s.ret[novo];
      el.style.transform = novo === k ? '' : `translate(${b.left - a.left}px, ${b.top - a.top}px)`;
    });
  }

  function mover(e) {
    if (!s || e.pointerId !== s.pid) return;
    s.x = e.clientX; s.y = e.clientY;
    if (!s.ativo) {
      if (Math.hypot(s.x - s.x0, s.y - s.y0) < o.limiar) return;
      comecar();
    }
    e.preventDefault();
    if (!quadro) quadro = requestAnimationFrame(pintar);
  }

  function limpar(lista) {
    for (const el of lista) { el.style.transition = 'none'; el.style.transform = ''; el.style.willChange = ''; el.classList.remove('arrastando', 'fora'); }
    void container.offsetWidth;
    for (const el of lista) el.style.transition = '';
    container.classList.remove('em-arrasto');
  }

  /** O arrasto nunca vira clique: engole o próximo click que vier deste item. */
  function engolirClique(el) {
    const f = (ev) => { ev.stopImmediatePropagation(); ev.preventDefault(); };
    el.addEventListener('click', f, { capture: true, once: true });
    setTimeout(() => el.removeEventListener('click', f, { capture: true }), 60);
  }

  async function soltar(e, cancelar = false) {
    if (!s || (e && e.pointerId !== s.pid)) return;
    // o último movimento pode não ter sido desenhado ainda (PC ocupado): calcula o lugar com a posição de soltar
    if (quadro) { cancelAnimationFrame(quadro); quadro = 0; }
    if (s.ativo && !cancelar && e && typeof e.clientX === 'number') { s.x = e.clientX; s.y = e.clientY; pintar(); }
    const sess = s; s = null;
    if (!sess.ativo) return;
    engolirClique(sess.el);
    const { el, lista, ret, ini } = sess;
    if (cancelar) {
      for (const x of lista) { x.style.transition = `transform ${DURACAO}ms cubic-bezier(.2,.8,.2,1)`; x.style.transform = ''; }
      setTimeout(() => limpar(lista), DURACAO + 20);
      o.aoTerminar && o.aoTerminar(false);
      return;
    }
    if (sess.fora) {
      // "nuvem" de saída: some com opacity e scale, sem mexer no layout
      el.style.transition = 'transform 220ms ease-out, opacity 220ms ease-out';
      el.style.transform += ' scale(.55)';
      el.style.opacity = '0';
      const ok = o.aoTirar ? await o.aoTirar(sess.id) : false;
      setTimeout(() => { el.style.opacity = ''; limpar(lista); o.aoTerminar && o.aoTerminar(ok); }, 240);
      return;
    }
    const alvo = sess.alvo;
    const ids = ordemCom(alvo, sess);
    // o item arrastado desliza até a vaga dele; depois o DOM troca de ordem sem salto (as posições já coincidem)
    const vaga = ret[alvo], orig = ret[ini];
    el.style.transition = `transform ${DURACAO}ms cubic-bezier(.2,.8,.2,1)`;
    el.style.transform = `translate(${vaga.left - orig.left}px, ${vaga.top - orig.top}px)`;
    await new Promise(r => setTimeout(r, DURACAO));
    limpar(lista);
    if (alvo !== ini) {
      const pai = el.parentElement;
      const porId = new Map(lista.map(x => [x.dataset.id, x]));
      const depois = lista[lista.length - 1].nextSibling;
      for (const id of ids) pai.insertBefore(porId.get(id), depois);
    }
    const ok = alvo === ini ? true : (o.aoSoltar ? await o.aoSoltar(sess.id, alvo, ids) : true);
    if (!ok && alvo !== ini) {
      // o sistema recusou: desfaz com animação
      const pai = el.parentElement;
      const depois = lista[lista.length - 1].nextSibling;
      flip(lista, () => { for (const x of lista) pai.insertBefore(x, depois); });
    }
    o.aoTerminar && o.aoTerminar(ok);
  }

  const tecla = (e) => { if (e.key === 'Escape' && s && s.ativo) { e.preventDefault(); e.stopPropagation(); soltar(null, true); } };
  const cancelarPonteiro = (e) => soltar(e, true);
  container.addEventListener('pointerdown', baixo);
  window.addEventListener('pointermove', mover, { passive: false });
  window.addEventListener('pointerup', soltar);
  window.addEventListener('pointercancel', cancelarPonteiro);
  window.addEventListener('keydown', tecla, true);
  const desligar = () => {
    container.removeEventListener('pointerdown', baixo);
    window.removeEventListener('pointermove', mover);
    window.removeEventListener('pointerup', soltar);
    window.removeEventListener('pointercancel', cancelarPonteiro);
    window.removeEventListener('keydown', tecla, true);
  };
  desligar.emAndamento = () => !!(s && s.ativo);
  return desligar;
}
