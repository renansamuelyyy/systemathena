// Athena · Modo conversa: o microfone fica aberto e o Senhor fala com ela como com uma pessoa.
// - Chrome: o reconhecimento de voz do navegador escreve enquanto o Senhor fala; uma pausa curta (~0,6 s) = terminou.
// - Modo anônimo (ou navegador sem reconhecimento): o Whisper, com detecção de fala e silêncio aqui na página.
// - Se o Senhor falar enquanto ela fala, ela para na hora e escuta (o que for eco da própria voz dela é ignorado).
// Botão no dock (ao lado do microfone) ou Ctrl+Shift+Espaço. Animações só em transform/opacity.
const Conversa = (() => {
  const $ = (id) => document.getElementById(id);
  // o reconhecimento do navegador só funciona de verdade no Chrome e no Edge. No Athena System a tela é o Google Chrome;
  // se ele não instalou e a tela abriu no Chromium (sem o serviço do Google), a conversa usa o Whisper direto
  const chromeDeVerdade = ((navigator.userAgentData && navigator.userAgentData.brands) || []).some(b => /Google Chrome/.test(b.brand));
  const SR = document.body.dataset.sistema === '1' && !chromeDeVerdade ? null
    : (window.SpeechRecognition || window.webkitSpeechRecognition);
  const anon = () => document.body.classList.contains('anon');
  const PAUSA_MS = 600;                 // silêncio que encerra a frase (Chrome)
  const SILENCIO_MS = 700;              // silêncio que encerra a frase (Whisper)
  let on = false, motor = '', rec = null, base = 0, txtAtual = '', ultMuda = 0, timer = 0, reinicios = 0, falandoSenhor = false;
  let W = null;                         // Whisper: { stream, ctx, an, rec, chunks, iv, ... }

  // ------------------------------------------------------------ UI
  function pinta() {
    const b = $('conv-btn'); if (!b) return;
    b.classList.toggle('on', on); b.setAttribute('aria-pressed', on ? 'true' : 'false');
    b.title = on ? 'Modo conversa LIGADO (' + (motor === 'chrome' ? 'reconhecimento do Chrome' : 'Whisper') + '): clique para desligar · Ctrl+Shift+Espaço'
                 : 'Modo conversa: falar com ela sem apertar nada · Ctrl+Shift+Espaço';
    document.body.classList.toggle('conversa', on);
  }
  function dica(t) { const h = $('mic-hint'); if (h) h.textContent = t || ''; }
  function nivel(v) { const b = $('conv-btn'); if (b) b.style.setProperty('--lv', Math.max(0, Math.min(1, v)).toFixed(3)); try { athenaSphere.listen(v); } catch (_) {} }
  function ocioso() { if (!on) return; dica(Voz.falando ? 'MODO CONVERSA · PODE INTERROMPER' : 'MODO CONVERSA · PODE FALAR'); }

  // ------------------------------------------------------------ eco: o microfone ouvindo a própria voz dela
  const palavras = (t) => String(t || '').toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '').match(/[a-z0-9]+/g) || [];
  let ditoRecente = '';
  function ehEco(t) {
    const ps = palavras(t); if (!ps.length) return true;
    const dela = new Set(palavras(ditoRecente + ' ' + (Voz.falandoTexto || '')));
    if (!dela.size) return false;
    const iguais = ps.filter(p => dela.has(p)).length;
    return iguais / ps.length >= 0.6;
  }
  setInterval(() => { try { if (Voz.falandoTexto) ditoRecente = (ditoRecente + ' ' + Voz.falandoTexto).slice(-600); else if (!Voz.falando) ditoRecente = ''; } catch (_) {} }, 250);

  // ------------------------------------------------------------ enviar o que o Senhor disse
  function envia(t) {
    t = String(t || '').trim(); txtAtual = ''; falandoSenhor = false; nivel(0);
    try { duckMusic(false); } catch (_) {}
    if (!t || !/[\p{L}\p{N}]/u.test(t)) { ocioso(); try { setOrbStatus('Pronta'); } catch (_) {} return; }
    logLine('ok', 'conversa: "' + shorten(t, 70) + '"');
    dica('');
    if (typeof sendQuick === 'function') sendQuick(t);
    setTimeout(ocioso, 600);
  }

  // ------------------------------------------------------------ Chrome: reconhecimento contínuo
  function chromeLiga() {
    rec = new SR(); rec.lang = 'pt-BR'; rec.continuous = true; rec.interimResults = true; rec.maxAlternatives = 1;
    base = 0; txtAtual = '';
    rec.onstart = () => { reinicios = 0; ocioso(); };
    rec.onresult = (e) => {
      let fin = '', inter = '';
      for (let i = base; i < e.results.length; i++) { if (e.results[i].isFinal) fin += e.results[i][0].transcript; else inter += e.results[i][0].transcript; }
      const t = (fin + ' ' + inter).replace(/\s+/g, ' ').trim();
      if (!t) return;
      // ela está falando: o que for eco dela é ignorado; o Senhor falando por cima → ela para e escuta
      if (Voz.falando && !falandoSenhor) {
        if (palavras(t).length < 2) return;                          // espera mais uma palavra para decidir
        if (ehEco(t)) { if (e.results[e.results.length - 1].isFinal) base = e.results.length; return; }
        Voz.parar(); logLine('info', 'conversa: o Senhor interrompeu, ela parou de falar');
      }
      if (!falandoSenhor) { falandoSenhor = true; try { duckMusic(true); setOrbStatus('Ouvindo...', true); } catch (_) {} }
      if (t !== txtAtual) { txtAtual = t; ultMuda = performance.now(); }
      dica(shorten(t.toUpperCase(), 52)); nivel(0.55);
      clearTimeout(timer);
      const ultimoFinal = e.results[e.results.length - 1].isFinal;
      // final do Chrome: manda quase na hora; só provisório: espera a pausa
      timer = setTimeout(() => {
        if (!on || !txtAtual) return;
        base = e.results.length; envia(txtAtual);
      }, ultimoFinal ? 220 : PAUSA_MS);
    };
    rec.onerror = (ev) => {
      if (ev.error === 'not-allowed' || ev.error === 'service-not-allowed') { logLine('err', 'conversa: o navegador não liberou o microfone'); desligar(); }
      else if (ev.error === 'network') { logLine('warn', 'conversa: sem internet para o reconhecimento do Chrome; trocando para o Whisper'); trocaWhisper(); }
      else if (ev.error === 'audio-capture') { logLine('err', 'conversa: nenhum microfone encontrado'); desligar(); }
    };
    // o Chrome encerra sozinho de tempos em tempos (silêncio longo): religa sem o Senhor perceber
    rec.onend = () => {
      if (!on || motor !== 'chrome') return;
      if (txtAtual) { const t = txtAtual; clearTimeout(timer); envia(t); }
      if (++reinicios > 8) { logLine('warn', 'conversa: o reconhecimento caiu muitas vezes; usando o Whisper'); trocaWhisper(); return; }
      setTimeout(() => { if (on && motor === 'chrome') { base = 0; try { rec.start(); } catch (_) {} } }, 200);
    };
    try { rec.start(); } catch (_) {}
  }
  function chromeDesliga() { if (rec) { const r = rec; rec = null; r.onend = null; try { r.abort(); } catch (_) {} } clearTimeout(timer); }

  // ------------------------------------------------------------ Whisper: detecta a fala e o silêncio aqui
  async function whisperLiga() {
    let stream;
    try { stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true } }); }
    catch (e) { logLine('err', 'conversa: microfone — ' + (e.name === 'NotAllowedError' ? 'permissão negada' : e.message)); desligar(); return; }
    if (!on) { stream.getTracks().forEach(t => t.stop()); return; }
    const ctx = new (window.AudioContext || window.webkitAudioContext)();
    const an = ctx.createAnalyser(); an.fftSize = 1024; ctx.createMediaStreamSource(stream).connect(an);
    const buf = new Float32Array(an.fftSize), t0 = performance.now();
    const mime = ['audio/webm;codecs=opus', 'audio/webm', 'audio/ogg;codecs=opus', 'audio/mp4'].find(t => window.MediaRecorder && MediaRecorder.isTypeSupported(t)) || '';
    W = { stream, ctx, an, rec: null, chunks: [], floor: 0.008, alto: 0, ultVoz: 0, gravando: false, enviando: false };
    const tick = () => {
      if (!W || !on) return;
      an.getFloatTimeDomainData(buf);
      let sum = 0; for (let i = 0; i < buf.length; i++) sum += buf[i] * buf[i];
      const rms = Math.sqrt(sum / buf.length), agora = performance.now();
      if (agora - t0 < 600) { W.floor = Math.max(W.floor, rms); return; }
      if (!W.gravando && rms < W.floor * 1.5) W.floor = W.floor * 0.995 + rms * 0.005;   // o ruído do ambiente muda devagar
      const falandoEla = Voz.falando;
      const lim = falandoEla ? Math.max(0.05, W.floor * 4.5) : Math.max(0.02, W.floor * 2.6);
      const loud = rms > lim;
      W.alto = loud ? W.alto + 40 : 0;
      nivel(loud ? Math.min(1, rms * 9) : 0);
      if (loud) W.ultVoz = agora;
      if (!W.gravando && W.alto >= (falandoEla ? 300 : 80) && !W.enviando) {
        if (falandoEla) { Voz.parar(); logLine('info', 'conversa: o Senhor interrompeu, ela parou de falar'); }
        W.rec = new MediaRecorder(stream, mime ? { mimeType: mime } : undefined); W.chunks = [];
        W.rec.ondataavailable = (e) => { if (e.data.size) W.chunks.push(e.data); };
        W.rec.onstop = transcreve; W.rec.start(200); W.gravando = true; W.ini = agora; falandoSenhor = true;
        try { duckMusic(true); setOrbStatus('Ouvindo...', true); } catch (_) {}
        dica('OUVINDO…');
      }
      if (W.gravando && (agora - W.ultVoz > SILENCIO_MS || agora - W.ini > 30000)) { W.gravando = false; try { W.rec.stop(); } catch (_) {} }
    };
    W.iv = setInterval(tick, 40);
    ocioso();
  }
  async function transcreve() {
    if (!W) return;
    const blob = new Blob(W.chunks, { type: (W.rec && W.rec.mimeType) || 'audio/webm' });
    falandoSenhor = false; try { duckMusic(false); } catch (_) {}
    if (blob.size < 2500 || performance.now() - W.ini < 350) { ocioso(); try { setOrbStatus('Pronta'); } catch (_) {} return; }     // estalo, tosse: não manda
    W.enviando = true; dica('ENTENDENDO…');
    try {
      const fd = new FormData(); fd.append('audio', blob, 'voz');
      const t0 = performance.now(), r = await fetch('/api/transcribe', { method: 'POST', body: fd }), d = await r.json();
      if (!r.ok) throw new Error(d.error || ('erro ' + r.status));
      logLine('info', 'conversa: transcrito em ' + ((performance.now() - t0) / 1000).toFixed(1) + ' s (Whisper)');
      envia(d.text);
    } catch (e) { logLine('err', 'conversa: ' + e.message); ocioso(); }
    finally { if (W) W.enviando = false; }
  }
  function whisperDesliga() {
    if (!W) return;
    clearInterval(W.iv); try { if (W.rec && W.rec.state !== 'inactive') { W.rec.onstop = null; W.rec.stop(); } } catch (_) {}
    W.stream.getTracks().forEach(t => t.stop()); W.ctx.close().catch(() => {}); W = null;
  }
  function trocaWhisper() { chromeDesliga(); motor = 'whisper'; pinta(); whisperLiga(); }

  // ------------------------------------------------------------ ligar / desligar
  async function ligar() {
    if (on) return;
    try { if (V.state === 'listening') stopListening(true); } catch (_) {}
    on = true;
    // Chrome escreve enquanto o Senhor fala (mais rápido), mas o áudio passa pelo Google: no anônimo, só o Whisper
    motor = SR && !anon() ? 'chrome' : 'whisper';
    if (motor === 'whisper') {
      let g = false; try { g = await voiceEngine(); } catch (_) {}
      if (!g) {
        if (anon() || !SR) {
          logLine('err', anon() ? 'conversa: no modo anônimo ela só ouve pelo Whisper, e falta a GROQ_API_KEY no .env' : 'conversa: este navegador não reconhece voz e não há GROQ_API_KEY para o Whisper');
          on = false; pinta(); return;
        }
        motor = 'chrome';
      }
    }
    pinta();
    try { Voz.prepararReacoes(); } catch (_) {}
    logLine('ok', 'Modo conversa ligado (' + (motor === 'chrome' ? 'reconhecimento do Chrome' : 'Whisper') + '): é só falar');
    if (motor === 'chrome') chromeLiga(); else whisperLiga();
    const b = $('conv-btn');
    if (b && !document.body.classList.contains('lite')) b.animate([{ transform: 'scale(1)' }, { transform: 'scale(1.18)', offset: .4 }, { transform: 'scale(1)' }], { duration: 480, easing: 'cubic-bezier(.3,1.5,.5,1)' });
  }
  function desligar() {
    if (!on) return;
    on = false; chromeDesliga(); whisperDesliga(); nivel(0); dica(''); falandoSenhor = false;
    try { duckMusic(false); } catch (_) {}
    pinta(); logLine('info', 'Modo conversa desligado');
    try { setOrbStatus('Pronta'); } catch (_) {}
  }
  function alternar() { on ? desligar() : ligar(); }
  // o anônimo mudou com o modo ligado: troca o motor (anônimo = só Whisper)
  new MutationObserver(() => { if (!on) return; const quer = SR && !anon() ? 'chrome' : 'whisper'; if (quer !== motor) { desligar(); ligar(); } })
    .observe(document.body, { attributes: true, attributeFilter: ['class'] });
  document.addEventListener('keydown', (e) => { if (e.ctrlKey && e.shiftKey && e.code === 'Space') { e.preventDefault(); alternar(); } });
  setTimeout(pinta, 0);
  return { ligar, desligar, alternar, get ligado() { return on; }, get ouvindo() { return on && falandoSenhor; }, get motor() { return motor; }, _eco: ehEco };
})();
