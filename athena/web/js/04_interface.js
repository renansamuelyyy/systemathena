// Athena · painéis, colunas e cores do tema

/* ---------- painéis colapsáveis ---------- */
function togglePanel(btn) {
  const panel = btn.closest('.panel');
  panel.classList.toggle('collapsed');
  const id = panel.dataset.panelId;
  if (id) localStorage.setItem('athena_panel_' + id, panel.classList.contains('collapsed') ? '1' : '0');
}
document.querySelectorAll('.panel[data-panel-id]').forEach(p => {
  if (localStorage.getItem('athena_panel_' + p.dataset.panelId) === '1') p.classList.add('collapsed');
});

/* ---------- ocultar colunas ---------- */
function toggleCol(id) {
  const el = document.getElementById(id);
  const handle = document.getElementById(id === 'left' ? 'handle-left' : 'handle-right');
  const btn = document.getElementById(id === 'left' ? 'toggle-left-btn' : 'toggle-right-btn');
  const hiding = el.style.display !== 'none';
  el.style.display = hiding ? 'none' : '';
  handle.style.display = hiding ? 'none' : '';
  btn.classList.toggle('toggled', hiding);
  localStorage.setItem('athena_hide_' + id, hiding ? '1' : '0');
  applyGridColumns();
}
function applyGridColumns() {
  const leftHidden = document.getElementById('left').style.display === 'none';
  const rightHidden = document.getElementById('convo').style.display === 'none';
  const lw = leftHidden ? '0px' : 'var(--left-width)';
  const lh = leftHidden ? '0px' : '6px';
  const rw = rightHidden ? '0px' : 'var(--right-width)';
  const rh = rightHidden ? '0px' : '6px';
  document.getElementById('layout').style.gridTemplateColumns = `${lw} ${lh} 1fr ${rh} ${rw}`;
}
['left','convo'].forEach(id => {
  if (localStorage.getItem('athena_hide_' + id) === '1') {
    document.getElementById(id).style.display = 'none';
    document.getElementById(id === 'left' ? 'handle-left' : 'handle-right').style.display = 'none';
    document.getElementById(id === 'left' ? 'toggle-left-btn' : 'toggle-right-btn').classList.add('toggled');
  }
});
applyGridColumns();

/* ---------- redimensionar colunas (arrastar) ---------- */
(function initResize() {
  const layout = document.getElementById('layout');
  const savedLeft = localStorage.getItem('athena_left_w');
  const savedRight = localStorage.getItem('athena_right_w');
  if (savedLeft) document.documentElement.style.setProperty('--left-width', savedLeft);
  if (savedRight) document.documentElement.style.setProperty('--right-width', savedRight);

  let resizing = null;
  document.getElementById('handle-left').addEventListener('mousedown', (e) => { resizing = 'left'; e.preventDefault(); });
  document.getElementById('handle-right').addEventListener('mousedown', (e) => { resizing = 'right'; e.preventDefault(); document.body.classList.add('os-puxando'); });
  window.addEventListener('mousemove', (e) => {
    if (!resizing) return;
    const rect = layout.getBoundingClientRect();
    if (resizing === 'left') {
      const w = Math.min(460, Math.max(220, e.clientX - rect.left));
      document.documentElement.style.setProperty('--left-width', w + 'px');
    } else {
      // no Athena System a conversa pode crescer até quase metade da tela
      const max = document.body.dataset.sistema === '1' ? Math.max(520, Math.round(rect.width * 0.55)) : 520;
      const w = Math.min(max, Math.max(280, rect.right - e.clientX));
      document.documentElement.style.setProperty('--right-width', w + 'px');
    }
    applyGridColumns();
  });
  window.addEventListener('mouseup', () => {
    if (resizing) {
      localStorage.setItem('athena_left_w', document.documentElement.style.getPropertyValue('--left-width'));
      localStorage.setItem('athena_right_w', document.documentElement.style.getPropertyValue('--right-width'));
    }
    resizing = null;
    document.body.classList.remove('os-puxando');
  });
})();

/* ---------- tema de cor ---------- */
const PRESETS = ['#4fd8ff', '#ff0000', '#4fffb0', '#c084fc', '#ffb347', '#ffffff'];
function buildSwatches() {
  const wrap = document.getElementById('swatches');
  wrap.innerHTML = '';
  PRESETS.forEach(c => {
    const s = document.createElement('div');
    s.className = 'swatch';
    s.style.background = c;
    s.dataset.hex = c;
    s.onclick = () => setAccent(c);
    wrap.appendChild(s);
  });
}
function hexToRgba(hex, alpha) {
  const r = parseInt(hex.slice(1,3),16), g = parseInt(hex.slice(3,5),16), b = parseInt(hex.slice(5,7),16);
  return `rgba(${r},${g},${b},${alpha})`;
}
let sphereRGB = {r:79, g:216, b:255};
// Troca da cor do HUD: por 2 quadros as transições de cor ficam desligadas. Sem isto, cada troca de modo
// disparava centenas de transições de borda/sombra ao mesmo tempo (o navegador recalculava a tela toda por
// ~160 ms). A cor muda no mesmo instante; a esfera continua fazendo a passagem suave dela.
function trocaCorSemTransicao() {
  if (document.body.classList.contains('party')) return;   // na festa as transições de cor já estão desligadas (07_modos.css)
  const h = document.documentElement; h.classList.add('troca-cor');
  clearTimeout(h._tcT); h._tcT = setTimeout(() => requestAnimationFrame(() => requestAnimationFrame(() => h.classList.remove('troca-cor'))), 0);
}
function setAccent(hex) {
  trocaCorSemTransicao();
  document.documentElement.style.setProperty('--accent', hex);
  document.documentElement.style.setProperty('--accent-glow', hexToRgba(hex, 0.25));
  document.documentElement.style.setProperty('--accent-dim', hexToRgba(hex, 0.35));
  document.getElementById('custom-color').value = hex;
  localStorage.setItem('athena_accent', hex);
  document.querySelectorAll('.swatch').forEach(s => s.classList.toggle('selected', s.dataset.hex === hex));
  sphereRGB = { r: parseInt(hex.slice(1,3),16), g: parseInt(hex.slice(3,5),16), b: parseInt(hex.slice(5,7),16) };
  try { window.athenaCursorCor && window.athenaCursorCor(); } catch (_) {}   // setinha na cor do sistema (Athena System)
  if (document.body && document.body.dataset.sistema === '1') {   // botões das janelas (minimizar e maximizar) na mesma cor
    clearTimeout(setAccent._t); setAccent._t = setTimeout(() => fetch('/api/os/opcoes', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ cor_destaque: hex }) }).catch(() => {}), 900);
  }
}
/* (a galeria de imagens fica em 17_galeria.js) */
function toggleSettings() { document.getElementById('settings').classList.toggle('open'); }
