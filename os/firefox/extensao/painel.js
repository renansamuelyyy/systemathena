// Athena ao lado do Firefox: lê o texto da aba aberta e conversa sobre ela com a Athena (servidor local).
const ATHENA = 'http://127.0.0.1:8080';
const fio = document.getElementById('fio'), pag = document.getElementById('pag'), q = document.getElementById('q');
let historico = [], abaAtual = null, ocupada = false;

function el(cls, txt) { const d = document.createElement('div'); d.className = 'msg ' + cls; d.textContent = txt; return d; }
function limpaFio() {
  historico = [];
  fio.innerHTML = '<div class="vazio"><p>Eu leio a página aberta e respondo sobre ela, Senhor.</p><button type="button" id="resumir">Resumir esta página</button></div>';
  document.getElementById('resumir').onclick = () => pergunta('');
}
async function aba() { const [t] = await browser.tabs.query({ active: true, currentWindow: true }); return t; }
async function textoDa(t) {
  if (!t || !/^https?:/.test(t.url || '')) return '';
  try {
    const [r] = await browser.tabs.executeScript(t.id, { code: '(document.querySelector("article, main") || document.body).innerText.slice(0, 20000)' });
    return r || '';
  } catch (_) { return ''; }
}
async function atualizaAba() {
  const t = await aba();
  if (!t) return;
  if (abaAtual && abaAtual.id === t.id && abaAtual.url === t.url) return;
  abaAtual = { id: t.id, url: t.url };
  pag.textContent = t.title || t.url || '';
  limpaFio();
}
async function pergunta(texto) {
  if (ocupada) return;
  const t = await aba();
  const corpo = await textoDa(t);
  if (!corpo) { fio.querySelector('.vazio') && fio.querySelector('.vazio').remove(); fio.appendChild(el('ela erro', 'Abra um site para eu ler, Senhor (páginas internas do Firefox eu não consigo ler).')); return; }
  const v = fio.querySelector('.vazio'); if (v) v.remove();
  if (texto) fio.appendChild(el('eu', texto));
  const pensando = el('ela pensando', 'lendo…'); fio.appendChild(pensando); fio.scrollTop = fio.scrollHeight;
  ocupada = true;
  try {
    const r = await (await fetch(ATHENA + '/api/os/pagina', { method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ url: t.url, titulo: t.title, texto: corpo, pergunta: texto, historico }) })).json();
    pensando.remove();
    if (!r.ok) { fio.appendChild(el('ela erro', r.erro || 'Não consegui agora.')); return; }
    const m = el('ela', '');
    if (!texto) { const b = document.createElement('b'); b.textContent = 'Resumo, Senhor:'; m.appendChild(b); }
    m.appendChild(document.createTextNode(r.resposta));
    fio.appendChild(m);
    historico.push({ role: 'user', content: texto || 'Resuma esta página.' }, { role: 'assistant', content: r.resposta });
    if (!texto) {
      const c = document.createElement('div'); c.className = 'chips';
      ['Quais os pontos principais?', 'Isso é confiável?', 'Explica mais simples'].forEach(s => {
        const b = document.createElement('button'); b.type = 'button'; b.className = 'chip'; b.textContent = s; b.onclick = () => { c.remove(); pergunta(s); }; c.appendChild(b);
      });
      fio.appendChild(c);
    }
  } catch (_) {
    pensando.remove();
    fio.appendChild(el('ela erro', 'Não achei a Athena neste PC (ela está ligada?).'));
  } finally { ocupada = false; fio.scrollTop = fio.scrollHeight; }
}
document.getElementById('form').onsubmit = (e) => { e.preventDefault(); const t = q.value.trim(); if (!t) return; q.value = ''; pergunta(t); };
browser.tabs.onActivated.addListener(atualizaAba);
browser.tabs.onUpdated.addListener((id, mud) => { if (mud.url || mud.status === 'complete') atualizaAba(); });
limpaFio(); atualizaAba();
