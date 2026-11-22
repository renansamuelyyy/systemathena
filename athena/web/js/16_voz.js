// Athena · voz: Provador de vozes, filtro "IA", respostas faladas e a voz da narração

const Voz = (() => {
  const el = (id) => document.getElementById(id);
  const esc = (s) => String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const FRASES = [
    'Senhor, estou pronta. O que deseja que eu faça agora?',
    'Tudo sob controle, Senhor. Sistemas estáveis, e eu estou aqui.',
    'Encontrei o que o Senhor pediu. Quer que eu mostre no globo?',
    'Bom dia, Senhor. Vai chover às três da tarde, então leve o guarda-chuva.',
    'Missão cumprida, Senhor. Sempre que precisar, é só chamar.',
    'Senhor, percebi algo estranho no sistema. Quer que eu investigue?',
  ];
  const MOTOR = { edge: 'ONLINE', kokoro: 'NO PC', nav: 'WINDOWS' };
  let cfg = { voz: 'edge:pt-BR-FranciscaNeural', tom: 0, velocidade: 106, filtro: 0, falar_respostas: false };
  let edgeOk = true;

  // ------------------------------------------------------------ som: filtro "IA" (Web Audio, tudo no navegador)
  // entrada ─┬─ seco ─────────────────────────────────────┐
  //          └─ passa-alta ─┬─ modulação em anel (metal) ─┤
  //                         ├─ coro curto (voz dobrada) ──┼─ presença ─ compressor ─ medidor ─ alto-falante
  //                         └─ eco de sala sintética ─────┘
  let A = null, intensidade = 0;
  function audio() {
    if (A) { if (A.ctx.state === 'suspended') A.ctx.resume().catch(() => {}); return A; }
    const ctx = new (window.AudioContext || window.webkitAudioContext)();
    const g = (v) => { const n = ctx.createGain(); n.gain.value = v; return n; };
    const entrada = g(1), seco = g(1), soma = g(1);
    const hp = ctx.createBiquadFilter(); hp.type = 'highpass'; hp.frequency.value = 170; hp.Q.value = 0.7;
    // anel: a voz é multiplicada por uma onda grave → brilho metálico de robô
    const anel = g(0), anelMix = g(0), port = ctx.createOscillator(), portG = g(1);
    port.type = 'sine'; port.frequency.value = 52; port.connect(portG); portG.connect(anel.gain); port.start();
    // coro: uma cópia levemente atrasada e oscilando → voz "sintetizada", mais larga
    const atraso = ctx.createDelay(0.05), lfo = ctx.createOscillator(), lfoG = g(0.0022), coroMix = g(0);
    atraso.delayTime.value = 0.011; lfo.frequency.value = 0.31; lfo.connect(lfoG); lfoG.connect(atraso.delayTime); lfo.start();
    // eco: sala metálica curta, feita na hora (sem arquivo)
    const sala = ctx.createConvolver(), salaMix = g(0);
    sala.buffer = salaSintetica(ctx);
    const presenca = ctx.createBiquadFilter(); presenca.type = 'peaking'; presenca.frequency.value = 3200; presenca.Q.value = 0.9; presenca.gain.value = 0;
    const brilho = ctx.createBiquadFilter(); brilho.type = 'highshelf'; brilho.frequency.value = 7000; brilho.gain.value = 0;
    const comp = ctx.createDynamicsCompressor(); comp.threshold.value = 0; comp.ratio.value = 1; comp.attack.value = 0.004; comp.release.value = 0.18;
    const saida = g(1), med = ctx.createAnalyser(); med.fftSize = 512; med.smoothingTimeConstant = 0.6;
    entrada.connect(seco); seco.connect(soma);
    entrada.connect(hp);
    hp.connect(anel); anel.connect(anelMix); anelMix.connect(soma);
    hp.connect(atraso); atraso.connect(coroMix); coroMix.connect(soma);
    hp.connect(sala); sala.connect(salaMix); salaMix.connect(soma);
    soma.connect(presenca); presenca.connect(brilho); brilho.connect(comp); comp.connect(saida); saida.connect(med); med.connect(ctx.destination);
    A = { ctx, entrada, seco, anelMix, port, coroMix, salaMix, presenca, brilho, comp, saida, med,
          tbuf: new Uint8Array(med.fftSize), fbuf: new Uint8Array(med.frequencyBinCount) };
    aplicarFiltro(intensidade, true);
    return A;
  }
  function salaSintetica(ctx) {
    const sr = ctx.sampleRate, n = Math.floor(sr * 0.85), b = ctx.createBuffer(2, n, sr);
    for (let c = 0; c < 2; c++) {
      const d = b.getChannelData(c); let s = 1234 + c * 77;
      for (let i = 0; i < n; i++) {
        s = (s * 16807) % 2147483647;                                   // ruído previsível (o mesmo eco sempre)
        const t = i / sr, ruido = (s / 2147483647) * 2 - 1;
        const pente = 1 + 0.6 * Math.sin(2 * Math.PI * 1460 * t) * Math.exp(-t * 9);   // ressonância metálica no começo
        d[i] = ruido * Math.exp(-t * 6.5) * pente * (t < 0.006 ? t / 0.006 : 1) * 0.55;
      }
    }
    return b;
  }
  // 0 = voz humana pura · 100 = IA total
  function aplicarFiltro(v, agora) {
    intensidade = Math.max(0, Math.min(100, +v || 0));
    if (!A) return;
    const f = intensidade / 100, t = A.ctx.currentTime, k = agora ? 0.001 : 0.06;
    const set = (p, x) => p.setTargetAtTime(x, t, k);
    set(A.seco.gain, 1 - 0.38 * f);
    set(A.anelMix.gain, 0.36 * Math.pow(f, 1.4));
    set(A.port.frequency, 46 + 34 * f);
    set(A.coroMix.gain, 0.6 * f);
    set(A.salaMix.gain, 0.42 * f);
    set(A.presenca.gain, 5 * f);
    set(A.brilho.gain, 3 * f);
    set(A.comp.threshold, f > 0 ? -22 : 0);
    set(A.comp.ratio, f > 0 ? 1 + 2.5 * f : 1);
    set(A.saida.gain, 1 - 0.12 * f);           // o volume fica parecido com e sem filtro
  }
  // ------------------------------------------------------------ tempo exato do som
  // A voz é decodificada antes de tocar: assim a Athena conhece o "envelope" da frase inteira (quanto som há em cada
  // 5 ms) e sabe exatamente qual pedaço está saindo no alto-falante agora (getOutputTimestamp já desconta o atraso
  // da placa de som). A esfera lê esse envelope no próprio quadro dela: zero atraso, zero tremido, em qualquer Hz.
  const HOP = 0.005;
  // análise da frase inteira (uma vez, antes de tocar): volume geral + graves (corpo da voz), médios (vogais) e
  // agudos (s, x, ch, t) a cada 5 ms, e o começo de cada sílaba. É isso que a esfera "dança".
  function envelope(buf) {
    const sr = buf.sampleRate, len = buf.length, nc = buf.numberOfChannels;
    const x = nc > 1 ? (() => { const m = new Float32Array(len); for (let c = 0; c < nc; c++) { const d = buf.getChannelData(c); for (let i = 0; i < len; i++) m[i] += d[i] / nc; } return m; })() : buf.getChannelData(0);
    const hop = Math.max(1, Math.round(sr * HOP)), n = Math.ceil(len / hop) + 1;
    const H = [new Float64Array(n), new Float64Array(n), new Float64Array(n), new Float64Array(n)];   // energia por bloco: geral, graves, médios, agudos
    const aL = 1 - Math.exp(-2 * Math.PI * 320 / sr), aM = 1 - Math.exp(-2 * Math.PI * 2600 / sr);
    let lp1 = 0, lp2 = 0;
    for (let i = 0; i < len; i++) {
      const s = x[i]; lp1 += (s - lp1) * aL; lp2 += (s - lp2) * aM;
      const lo = lp1, mi = lp2 - lp1, hi = s - lp2, h = (i / hop) | 0;
      H[0][h] += s * s; H[1][h] += lo * lo; H[2][h] += mi * mi; H[3][h] += hi * hi;
    }
    const banda = (E, tau) => {
      const db = new Float32Array(n);
      for (let i = 0; i < n; i++) {                       // janela de 4 blocos (20 ms) centrada
        let s = 0, c = 0; for (let j = i - 2; j <= i + 1; j++) if (j >= 0 && j < n) { s += E[j]; c++; }
        db[i] = 10 * Math.log10(s / Math.max(1, c * hop) + 1e-12);
      }
      // referência: o volume das partes fortes (95%), não o pico solto; o silêncio fica 40 dB abaixo
      const ord = Array.from(db).filter(v => v > -100).sort((p, q) => p - q);
      const topo = ord.length ? ord[Math.min(ord.length - 1, Math.floor(ord.length * 0.95))] : -20, chao = topo - 40;
      const e = new Float32Array(n);
      for (let i = 0; i < n; i++) { const v = Math.max(0, Math.min(1, (db[i] - chao) / (topo - chao))); e[i] = v * v * (3 - 2 * v); }
      // suavização de fase zero (ida e volta): tira o serrilhado sem atrasar nada
      const al = 1 - Math.exp(-HOP / tau);
      for (let i = 1; i < n; i++) e[i] += (e[i - 1] - e[i]) * (1 - al);
      for (let i = n - 2; i >= 0; i--) e[i] += (e[i + 1] - e[i]) * (1 - al);
      let mx = 0; for (let i = 0; i < n; i++) mx = Math.max(mx, e[i]);
      if (mx > 0.01) for (let i = 0; i < n; i++) e[i] = Math.min(1, e[i] / Math.max(0.6, mx));
      return e;
    };
    const e = banda(H[0], 0.024), lo = banda(H[1], 0.03), mi = banda(H[2], 0.024);
    // agudos: não o volume deles, e sim quanto do som é agudo agora (s, x, ch, f se destacam; vogais quase não)
    const hi = new Float32Array(n);
    for (let i = 0; i < n; i++) {
      let a = 0, t = 0; for (let j = i - 2; j <= i + 1; j++) if (j >= 0 && j < n) { a += H[3][j]; t += H[0][j]; }
      const db = 10 * Math.log10(a / (t + 1e-12) + 1e-9), v = Math.max(0, Math.min(1, (db + 14) / 10));
      hi[i] = v * v * (3 - 2 * v) * Math.min(1, e[i] * 2);
    }
    { const al = 1 - Math.exp(-HOP / 0.014);
      for (let i = 1; i < n; i++) hi[i] += (hi[i - 1] - hi[i]) * (1 - al);
      for (let i = n - 2; i >= 0; i--) hi[i] += (hi[i + 1] - hi[i]) * (1 - al); }
    // começo de cada sílaba: onde o volume sobe rápido (pico da subida em 25 ms), com no mínimo 110 ms entre elas
    const ons = []; let ult = -1;
    const d = (i) => i >= 5 ? e[i] - e[i - 5] : e[i];
    for (let i = 1; i < n - 1; i++) {
      const v = d(i);
      if (v > 0.16 && v >= d(i - 1) && v > d(i + 1) && (ult < 0 || i - ult > 22)) { ons.push((i - 3) * HOP, Math.min(1, v * 1.8)); ult = i; }
    }
    return { e, lo, mi, hi, ons: Float32Array.from(ons) };
  }
  // instante (no relógio do áudio) do som que está saindo no alto-falante agora
  function agoraNoFalante() {
    const ctx = A.ctx;
    try {
      const ts = ctx.getOutputTimestamp && ctx.getOutputTimestamp();
      if (ts && ts.contextTime > 0 && ts.performanceTime > 0) return ts.contextTime + (performance.now() - ts.performanceTime) / 1000;
    } catch (_) {}
    return ctx.currentTime - (ctx.outputLatency || ctx.baseLatency || 0);
  }
  let trilha = [];                 // pedaços agendados: { src, env, ini, dur }
  // estado da fala neste instante (um objeto só, reaproveitado: nada de lixo a cada quadro)
  // v = volume, lo/mi/hi = graves/médios/agudos, r = sílabas recentes [idade, força] × 3, nr = quantas
  const FALA = { v: 0, lo: 0, mi: 0, hi: 0, r: new Float32Array(6), nr: 0 };
  function amostra(an, tt, dur, out) {
    const p = tt / HOP, i = Math.max(0, Math.min(an.e.length - 2, p | 0)), f = Math.max(0, Math.min(1, p - i));
    const li = (a) => a[i] + (a[i + 1] - a[i]) * f;
    // nas pontas de cada pedaço a esfera entra e sai macia (70 ms), mesmo que o som comece ou acabe de repente
    const a = Math.min(1, tt / 0.07), b = Math.max(0, Math.min(1, (dur - tt) / 0.07)), w = a * a * (3 - 2 * a) * b * b * (3 - 2 * b);
    out.v = li(an.e) * w; out.lo = li(an.lo) * w; out.mi = li(an.mi) * w; out.hi = li(an.hi) * w;
    out.nr = 0;
    const o = an.ons;
    for (let k = o.length - 2; k >= 0 && out.nr < 3; k -= 2) {
      const idade = tt - o[k];
      if (idade < 0) continue;
      if (idade > 0.75) break;
      out.r[out.nr * 2] = idade; out.r[out.nr * 2 + 1] = o[k + 1] * w; out.nr++;
    }
    return out;
  }
  function zera(out) { out.v = out.lo = out.mi = out.hi = 0; out.nr = 0; return out; }
  function estadoAudio(out) {
    if (!A || !trilha.length) return zera(out);
    const t = agoraNoFalante();
    for (const s of trilha) {
      if (t < s.ini) continue;
      const tt = t - s.ini; if (tt >= s.dur) continue;
      return amostra(s.env, tt, s.dur, out);
    }
    return zera(out);
  }
  // voz do Windows: o navegador não entrega o som, mas avisa cada palavra; cada palavra vira uma "sílaba" de luz
  let navPal = 0, navLen = 0, navIni = 0, navBordas = false;
  function estadoNav(out) {
    const now = performance.now(), t = (now - navPal) / 1000;
    let v;
    if (navBordas) {
      const sobe = 0.035, tau = 0.08 + 0.012 * Math.min(12, navLen);
      v = t < 0 ? 0 : t < sobe ? 0.9 * t / sobe : 0.9 * Math.exp(-(t - sobe) / tau);
    } else {                                               // voz que não avisa as palavras: ritmo de fala genérico
      const u = (now - navIni) / 1000; v = 0.35 + 0.3 * Math.abs(Math.sin(u * 7.3)) * Math.abs(Math.sin(u * 2.1 + 1));
    }
    out.v = v; out.lo = v; out.mi = v * 0.8; out.hi = v * 0.45 * (0.6 + 0.4 * Math.sin(now / 37));
    out.nr = 0;
    if (navBordas && t >= 0 && t < 0.75) { out.r[0] = t; out.r[1] = 0.8; out.nr = 1; }
    return out;
  }
  // o estado da fala exato no quadro em que é pedido (a esfera chama isso no próprio desenho dela)
  function falaEstado() { return fonteNav && navFalando ? estadoNav(FALA) : estadoAudio(FALA); }
  function nivel() { return falaEstado().v; }
  const falandoAudio = () => !!(A && trilha.some(s => { const t = A.ctx.currentTime; return t >= s.ini - 0.05 && t < s.ini + s.dur; }));
  const tocandoAgora = () => falandoAudio() || (fonteNav && navFalando);
  // a narração do Cérebro passa pelo mesmo filtro
  function ligar(audioEl) {
    try { const a = audio(); a.ctx.createMediaElementSource(audioEl).connect(a.entrada); return a.med; } catch (_) { return null; }
  }

  // ------------------------------------------------------------ baixar e preparar
  const bytes = new Map();          // assinatura|texto → Promise<ArrayBuffer | 'nav'>   (comprimido: leve)
  const prontos = new Map();        // assinatura|texto → Promise<{ buf, env }>          (decodificado: só os últimos)
  const arqDe = new Map();          // assinatura|texto → nome do arquivo no servidor (apagado 2 s depois de tocar)
  let geracao = 0;
  const assinatura = (o) => o.voz + '|' + o.tom + '|' + o.velocidade;
  // o arquivo da fala só existe no PC enquanto ela fala: tocou (ou foi interrompida) → avisa o servidor, que apaga 2 s depois
  let fimLote = [], fimTimer = 0;
  function mandaFim() {
    clearTimeout(fimTimer); if (!fimLote.length) return;
    const lote = fimLote; fimLote = [];
    fetch('/api/tts/fim', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ arquivos: lote }), keepalive: true }).catch(() => {});
  }
  function arquivoTocou(k) {
    const nome = arqDe.get(k); if (!nome) return;
    arqDe.delete(k); fimLote.push(nome);
    clearTimeout(fimTimer); fimTimer = setTimeout(mandaFim, 60);
  }
  function soltaArquivos() { [...arqDe.keys()].forEach(arquivoTocou); }
  // a página fechando: avisa na hora (o servidor apaga 2 s depois; o que escapar some na faxina de 5 min)
  window.addEventListener('pagehide', () => { soltaArquivos(); mandaFim(); });
  function baixar(texto, o, fixa) {
    const k = assinatura(o) + '|' + texto;
    if (!bytes.has(k)) {
      bytes.set(k, (async () => {
        if (o.voz.startsWith('nav:')) return 'nav';
        try {
          const q = { text: texto, voz: o.voz, tom: o.tom, vel: o.velocidade }; if (fixa) q.fixa = '1';
          const r = await fetch('/api/tts?' + new URLSearchParams(q), { cache: 'no-store' });
          if (r.status === 409) return 'nav';
          if (!r.ok) { const d = await r.json().catch(() => ({})); throw new Error(d.error || ('erro ' + r.status)); }
          const nome = r.headers.get('X-Voz-Arquivo'); if (nome) arqDe.set(k, nome);
          return await r.arrayBuffer();
        } catch (e) { bytes.delete(k); throw e; }
      })());
      if (bytes.size > 60) bytes.delete(bytes.keys().next().value);
    }
    return bytes.get(k);
  }
  function preparar(texto, o) {
    const k = assinatura(o) + '|' + texto;
    if (!prontos.has(k)) {
      prontos.set(k, (async () => {
        const ab = await baixar(texto, o, o.fixa);
        if (ab === 'nav') return 'nav';
        const buf = await audio().ctx.decodeAudioData(ab.slice(0));
        return { buf, env: envelope(buf), k };
      })().catch(e => { prontos.delete(k); throw e; }));
      if (prontos.size > 10) prontos.delete(prontos.keys().next().value);
    }
    return prontos.get(k);
  }
  function vozNav(nome) {
    const vs = (window.speechSynthesis && speechSynthesis.getVoices()) || [];
    return vs.find(v => v.name === nome) || vs.find(v => /^pt[-_]BR/i.test(v.lang)) || null;
  }
  let fonteNav = false, navFalando = false;
  function parar() {
    geracao++;
    for (const s of trilha) { try { s.src.onended = null; s.src.stop(); } catch (_) {} if (s.fim) s.fim(); }
    trilha = [];
    soltaArquivos();            // interrompida: os arquivos das frases desta fala também somem (2 s depois)
    falandoTxt = '';
    try { if (window.speechSynthesis && fonteNav) speechSynthesis.cancel(); } catch (_) {}
    fonteNav = false; navFalando = false; fila = [];
    botaoFala(false); esfera(false);
  }
  // agenda um pedaço já decodificado para tocar em "quando" (relógio do áudio); resolve quando ele termina
  function agendar(p, quando, minha) {
    const a = audio(), src = a.ctx.createBufferSource();
    src.buffer = p.buf; src.connect(a.entrada);
    const ini = Math.max(quando, a.ctx.currentTime + 0.03);
    const s = { src, env: p.env, ini, dur: p.buf.duration, txt: p.txt || '' };
    trilha.push(s); src.start(ini);
    return new Promise((ok) => {
      s.fim = ok;                 // interrompida (parar): quem espera esta frase não fica esperando para sempre
      // "ended" chega quando o áudio sai do programa; o alto-falante ainda toca o finalzinho (atraso da placa de som)
      src.onended = () => {
        const atraso = Math.max(0, agoraNoFalante() < s.ini + s.dur ? (s.ini + s.dur - agoraNoFalante()) : 0) * 1000 + 30;
        setTimeout(() => { trilha = trilha.filter(x => x !== s); try { src.disconnect(); } catch (_) {} if (p.k) arquivoTocou(p.k); ok(); }, Math.min(400, atraso));
      };
      if (minha !== geracao) { try { src.stop(); } catch (_) {} }
    });
  }
  // fala uma frase com as opções o (voz/tom/velocidade/filtro); resolve quando termina
  async function falar(texto, o, minha) {
    o = Object.assign({}, cfg, o || {});
    const p = await preparar(texto, o);
    if (minha !== geracao) return;
    if (p === 'nav') return falarNav(texto, o, minha);
    aplicarFiltro(o.filtro);
    await agendar(p, 0, minha);
  }
  function falarNav(texto, o, minha) {
    return new Promise((ok) => {
      if (!window.speechSynthesis) return ok();
      const u = new SpeechSynthesisUtterance(texto);
      u.lang = 'pt-BR'; u.rate = o.velocidade / 100; u.pitch = Math.max(0.1, Math.min(2, 1 + o.tom * 0.08));
      const v = vozNav(o.voz.slice(4)); if (v) try { u.voice = v; } catch (_) {}
      navBordas = false; navPal = -1e9;
      u.onstart = () => { if (minha === geracao) { navFalando = true; navIni = performance.now(); } };
      u.onboundary = (e) => {
        if (minha !== geracao || (e.name && e.name !== 'word')) return;
        navBordas = true; navPal = performance.now();
        const m = texto.slice(e.charIndex).match(/^\S+/); navLen = e.charLength || (m ? m[0].length : 4);
      };
      u.onend = u.onerror = () => { if (minha === geracao) navFalando = false; ok(); };
      fonteNav = true; speechSynthesis.speak(u);
      setTimeout(() => { if (!speechSynthesis.speaking && !speechSynthesis.pending) { navFalando = false; ok(); } }, 1500 + texto.length * 130);
    });
  }

  // ------------------------------------------------------------ a fila de fala
  // As frases entram aos poucos (enquanto a resposta ainda chega) e tocam emendadas no relógio do áudio:
  // a próxima já vem sendo gerada enquanto a atual toca. Uma frase que falhar é tentada de novo e, se não vier, pulada.
  let fila = [], falandoTxt = '';
  function limpaFala(t) {
    return String(t || '').replace(/```[\s\S]*?(```|$)/g, ' ').replace(/\[([^\]]+)\]\([^)]+\)/g, '$1').replace(/https?:\/\/\S+/g, ' ')
      .replace(/^\s*[#>*•-]+\s*/gm, '').replace(/[*_`#|~]/g, ' ').replace(/\s+/g, ' ').trim();
  }
  function pedacos(t) {
    t = limpaFala(t);
    if (t.length > 1400) t = t.slice(0, 1400).replace(/\s+\S*$/, '') + '…';
    const frases = t.match(/[^.!?…]+[.!?…]*\s*/g) || [t], out = [];
    let cur = '';
    for (const f of frases) {
      if ((cur + f).length > 230 && cur) { out.push(cur.trim()); cur = ''; }
      cur += f;
      while (cur.length > 300) { const i = cur.lastIndexOf(' ', 280); out.push(cur.slice(0, i > 0 ? i : 280).trim()); cur = cur.slice(i > 0 ? i : 280); }
    }
    if (cur.trim()) out.push(cur.trim());
    return out.filter(x => /[\p{L}\p{N}]/u.test(x));
  }
  function encurta(t) {
    const ps = pedacos(t), tudo = ps.join(' ');
    if (tudo.length <= 520) return t;
    const frases = tudo.match(/[^.!?…]+[.!?…]+\s*/g) || [tudo];
    let out = '';
    for (const f of frases) { if (out && (out + f).length > 430) break; out += f; }
    if (out.length > 560) out = out.slice(0, 520).replace(/\s+\S*$/, '') + '.';
    return out.trim() + ' O resto está na tela, Senhor.';
  }
  // cria uma fila nova (cala o que estava falando). add(frase) entra na vez; fecha() = não vem mais nada.
  function novaFila(opc) {
    opc = opc || {};
    if (!opc.semParar) parar();
    const minha = geracao, o = Object.assign({}, cfg), F = { itens: [], fechada: false, acorda: null, t0: opc.t0 || performance.now(), primeiro: 0, n: 0 };
    aplicarFiltro(o.filtro);
    const avisa = () => { if (F.acorda) { const a = F.acorda; F.acorda = null; a(); } };
    F.add = (txt, fixa) => {
      txt = String(txt || '').trim(); if (!txt || minha !== geracao || F.fechada || !/[\p{L}\p{N}]/u.test(txt)) return;
      const it = { txt, o: fixa ? Object.assign({}, o, { fixa: true }) : o };
      F.itens.push(it); fila.push(txt); F.n++;
      if (F.itens.length <= 2) it.p = preparar(txt, it.o);           // já pede a voz (as duas próximas)
      avisa();
    };
    F.fecha = () => { F.fechada = true; avisa(); };
    F.minha = () => minha === geracao;
    F.feita = (async () => {
      let fim = 0, ultimo = Promise.resolve(), aberta = false;
      while (minha === geracao) {
        if (!F.itens.length) {
          if (F.fechada) break;
          await new Promise(r => { F.acorda = r; setTimeout(r, 400); });
          continue;
        }
        const it = F.itens.shift();
        if (F.itens[0] && !F.itens[0].p) F.itens[0].p = preparar(F.itens[0].txt, F.itens[0].o);   // a próxima já vem chegando
        let p;
        try { p = await (it.p || preparar(it.txt, it.o)); }
        catch (e) {
          if (minha !== geracao) break;
          try { await new Promise(r => setTimeout(r, 300)); p = await preparar(it.txt, it.o); }
          catch (e2) { if (minha === geracao) logLine('warn', 'voz: pulei um trecho (' + e2.message + ')'); fila.shift(); continue; }
        }
        if (minha !== geracao) break;
        if (!aberta) { aberta = true; botaoFala(true); esfera(true); }
        if (!F.primeiro) { F.primeiro = performance.now() - F.t0; opc.onPrimeira && opc.onPrimeira(F.primeiro); }
        if (p === 'nav') { await ultimo; falandoTxt = it.txt; await falarNav(it.txt, it.o, minha); fila.shift(); fim = 0; continue; }
        const ini = fim && fim > audio().ctx.currentTime ? fim + 0.1 : 0;
        // o texto "falando agora" troca quando o trecho começa a soar de verdade (não quando entra na fila sem emenda)
        const atraso = ini ? (ini - audio().ctx.currentTime) * 1000 : 0;
        if (atraso < 30) falandoTxt = it.txt; else setTimeout(() => { if (minha === geracao) falandoTxt = it.txt; }, atraso);
        p.txt = it.txt;
        const tocando = agendar(p, ini, minha);
        ultimo = tocando.then(() => { fila.shift(); });
        fim = trilha.length ? trilha[trilha.length - 1].ini + p.buf.duration : 0;
        // não junta pedaços demais na frente (economiza memória): espera até faltar pouco para o atual acabar
        while (minha === geracao && fim - A.ctx.currentTime > 6) await new Promise(r => setTimeout(r, 200));
      }
      await ultimo;
      if (minha === geracao) { fila = []; falandoTxt = ''; botaoFala(false); esfera(false); }
    })();
    return F;
  }
  async function resposta(texto, data) {
    data = data || {};
    if ((!cfg.falar_respostas && !data.forcarVoz) || !texto) return;
    // o player e o GPS já falam do jeito deles — mas quando foi a IA que agiu, ela conta (curto) o que fez
    const daIA = data.acoes && data.acoes.length && !/sem IA/.test((data.meta || {}).model || '');
    if ((data.music || data.gps || data.protocol) && !daIA && !data.forcar) return;
    // sem a versão falada da IA e com texto comprido: fala só o começo (frases inteiras) e avisa que o resto está na tela
    if (!data.fala) texto = encurta(texto);
    const partes = pedacos(texto); if (!partes.length) return;
    const F = novaFila(); partes.forEach(x => F.add(x)); F.fecha();
    return F.feita;
  }
  // fala uma frase solta (a Athena puxando assunto): mesma voz, mesmo filtro, nada no chat
  // o navegador só deixa tocar som depois de o Senhor clicar ou apertar uma tecla na página
  async function podeTocar() {
    if (navigator.userActivation && !navigator.userActivation.hasBeenActive) return false;
    if (cfg.voz.startsWith('nav:')) return !!window.speechSynthesis;
    try {
      const a = audio();
      if (a.ctx.state !== 'running') await Promise.race([a.ctx.resume(), new Promise(r => setTimeout(r, 400))]);
      return a.ctx.state === 'running';
    } catch (_) { return false; }
  }
  async function dizer(texto, opc) {
    const partes = pedacos(texto); if (!partes.length) return false;
    if (!(await podeTocar())) return false;
    if (tocandoAgora() || fila.length) return false;          // nunca corta uma resposta que já está falando
    const F = novaFila(opc); partes.forEach(x => F.add(x)); F.fecha();
    await F.feita;
    return F.n > 0 && F.primeiro > 0;
  }

  // ------------------------------------------------------------ a voz enquanto a resposta chega
  // fluxo.fala(pedaço): a linha @@fala vem chegando → fala frase por frase, a primeira o quanto antes.
  // fluxo.texto(pedaço): a IA não mandou fala → fala o texto da tela (só o começo; o resto "está na tela").
  // fluxo.etapa(rótulo): uma ação demorada começou e ela ainda não disse nada → uma reação curta ("Deixa eu procurar…").
  const LIMITE_TEXTO = 430;
  function fluxo(opc) {
    opc = opc || {};
    const S = { modo: null, buf: '', usado: false, F: null, falado: 0, cortou: false, reagiu: false, vistos: '' };
    const fila_ = () => S.F || (S.F = novaFila({ onPrimeira: opc.onPrimeira, t0: opc.t0 }));
    // separa frases completas; a primeira sai curta (até a primeira vírgula, se a frase for longa)
    function solta(final) {
      let t = S.buf;
      for (;;) {
        let k = -1;
        const m = t.match(/[.!?…]+["”)]*(?=\s)|\n/);
        if (m) k = m.index + m[0].length;
        // a PRIMEIRA frase sai no primeiro respiro (vírgula, dois-pontos) depois de umas 3 palavras: a voz começa mais cedo
        if (k < 0 && !S.F) { const v = t.slice(14).search(/[,;:](?=\s)/); if (v >= 0) k = 14 + v + 1; }
        if (k < 0 && t.length > 260) { const sp = t.lastIndexOf(' ', 220); k = sp > 40 ? sp : 220; }
        if (k < 0) break;
        let frase = t.slice(0, k); t = t.slice(k);
        if (!S.F && frase.length > 60) { const v = frase.slice(14).search(/[,;:](?=\s)/); if (v >= 0 && v < 70) { t = frase.slice(14 + v + 1) + t; frase = frase.slice(0, 14 + v + 1); } }
        manda(frase);
        if (S.cortou) { t = ''; break; }
      }
      if (final && t.trim()) manda(t);
      S.buf = final ? '' : t;
    }
    function manda(frase) {
      if (S.cortou) return;
      let f = limpaFala(frase); if (!/[\p{L}\p{N}]/u.test(f)) return;
      if (S.modo === 'texto') {
        if (S.falado + f.length > LIMITE_TEXTO) { S.cortou = true; return; }
      }
      S.falado += f.length; S.usado = true;
      fila_().add(f);
    }
    return {
      get usado() { return S.usado || S.reagiu; },
      get modo() { return S.modo; },
      get primeira() { return S.F ? S.F.primeiro : 0; },
      fala(delta, novo, acabou) {
        if (S.modo === 'texto') return;
        if (novo && S.buf.trim()) solta(true);
        S.modo = 'fala'; S.buf += (novo && S.buf ? ' ' : '') + (delta || ''); solta(!!acabou);
      },
      texto(delta) {
        if (S.modo === 'fala' || S.cortou) return;
        S.modo = 'texto'; S.vistos += delta;
        if (/```/.test(S.vistos)) { const i = S.vistos.indexOf('```'); S.buf += delta.slice(0, Math.max(0, delta.length - (S.vistos.length - i))); solta(true); S.cortou = true; return; }
        S.buf += delta; solta(false);
      },
      reset() { if (S.modo === 'texto') { if (S.F) parar(); S.F = null; S.modo = null; S.buf = ''; S.falado = 0; S.vistos = ''; S.cortou = false; } },
      etapa(label, msg) {
        if (S.reagiu || S.usado) return;
        const tipo = tipoReacao(label, msg); if (!tipo) return;
        const r = reacao(tipo); if (!r) return;
        S.reagiu = true; fila_().add(r, true);
      },
      fim() {
        solta(true);
        if (S.modo === 'texto' && S.cortou && S.usado) fila_().add('O resto está na tela, Senhor.');
        if (S.F) S.F.fecha();
        return S.F ? S.F.feita : Promise.resolve();
      },
      cancelar() { if (S.F && S.F.minha()) parar(); },
    };
  }

  // ------------------------------------------------------------ reações curtas (ficam guardadas: tocam na hora)
  const REACOES = {
    pesquisa: { bom: ['Deixa eu procurar, Senhor.', 'Um instante, vou pesquisar.', 'Vou dar uma olhada, Senhor.'],
                medio: ['Peraí que eu procuro, Senhor.', 'Bora pesquisar, um segundinho.'],
                evil: ['Tá, tá, já vou procurar.', 'Lá vou eu pesquisar pro Senhor.'] },
    noticias: { bom: ['Vou ver as manchetes de hoje, Senhor.'], medio: ['Bora ver as notícias, Senhor.'], evil: ['Vamos ver que desgraça aconteceu hoje.'] },
    leitura: { bom: ['Deixa eu ler isso, Senhor.', 'Um instante, estou lendo.'], medio: ['Peraí que eu leio rapidinho.'], evil: ['Tá, eu leio. Um instante.'] },
    tor: { bom: ['Vou lá na rede Tor, Senhor. Pode demorar um pouquinho.', 'Entrando na rede Tor, um instante.'],
           medio: ['Partiu rede Tor, Senhor, um instante.'], evil: ['Descendo pro submundo, Senhor. Aguenta aí.'] },
    imagem: { bom: ['Deixa comigo, Senhor, já vou criar.', 'Vou imaginar isso agora, Senhor.'], medio: ['Bora criar, Senhor, um instante.'],
              evil: ['Vou criar. Tente não se assustar com o resultado.'] },
    edicao: { bom: ['Vou editar a foto, Senhor, um instante.'], medio: ['Bora editar essa foto, Senhor.'], evil: ['Vou mexer nessa foto. Um instante.'] },
    pensar: { bom: ['Só um instante, Senhor.'], medio: ['Um segundinho, Senhor.'], evil: ['Calma, Senhor, estou pensando.'] },
    arquivo: { bom: ['Vou montar o arquivo, Senhor. Um instante.', 'Deixa comigo, já vou escrever.'], medio: ['Bora montar esse arquivo, Senhor.'],
               evil: ['Lá vou eu escrever pro Senhor. Aguarde.'] },
  };
  const reacaoUsada = {};
  function modoAtual() { try { return currentMode || 'bom'; } catch (_) { return 'bom'; } }
  function reacao(tipo) {
    const g = REACOES[tipo]; if (!g) return '';
    const lista = g[modoAtual()] || g.bom;
    const k = tipo + modoAtual(); reacaoUsada[k] = ((reacaoUsada[k] ?? -1) + 1) % lista.length;
    return lista[reacaoUsada[k]];
  }
  function tipoReacao(label, msg) {
    const L = String(label || ''), m = String(msg || '').toLowerCase();
    if (L === 'Pesquisando na web') return 'pesquisa';
    if (L === 'Lendo as notícias') return 'noticias';
    if (L === 'Lendo link' || L === 'Lendo arquivo') return 'leitura';
    if (L === 'Navegando no Tor') return 'tor';
    if (L === 'Imaginando a imagem') return 'imagem';
    if (L === 'Preparando a edição') return 'edicao';
    if (L === 'Escrevendo o arquivo') return 'arquivo';
    if (L === 'Executando' && /tor|onion/.test(m)) return 'tor';
    if (L === 'Executando' && /pesquis|busca/.test(m)) return 'pesquisa';
    return '';
  }
  // as reações da voz atual ficam prontas (no servidor e na memória da página) para tocar sem espera
  let reacoesDe = '';
  function prepararReacoes() {
    const o = Object.assign({}, cfg, { fixa: true });
    if (o.voz.startsWith('nav:') || reacoesDe === assinatura(o) + modoAtual()) return;
    reacoesDe = assinatura(o) + modoAtual();
    const todas = Object.values(REACOES).flatMap(g => g[modoAtual()] || g.bom);
    (async () => { for (const t of todas) { try { await baixar(t, o, true); } catch (_) { break; } await new Promise(r => setTimeout(r, 120)); } })();
  }

  // resolve quando a resposta falada termina (ou é interrompida); quem vem depois (a cena do globo) espera a vez
  async function terminou(maxMs = 90000) {
    const t0 = performance.now();
    await new Promise(r => setTimeout(r, 60));
    while ((tocandoAgora() || fila.length > 0) && performance.now() - t0 < maxMs) await new Promise(r => setTimeout(r, 160));
  }
  // a esfera lê o nível no próprio quadro dela; o botão ⏹ acompanha
  function esfera(on) {
    try { athenaSphere.fala(on ? falaEstado : null); } catch (_) {}
    if (!on) return;
    const minha = geracao, b = el('voz-btn');
    const passo = () => {
      if (minha !== geracao || !b || b.hidden) return;
      b.style.setProperty('--lv', nivel().toFixed(3));
      requestAnimationFrame(passo);
    };
    requestAnimationFrame(passo);
  }
  function botaoFala(on) {
    const b = el('voz-btn'); if (!b) return;
    if (on === b._on) return; b._on = on;
    b.getAnimations().forEach(a => a.cancel());
    if (on) {
      b.hidden = false;
      b.animate([{ opacity: 0, transform: 'scale(.4)' }, { opacity: 1, transform: 'none' }],
        { duration: SPRING_IN ? SPRING_IN.ms : 500, easing: SPRING_IN ? SPRING_IN.css : 'cubic-bezier(.16,1,.3,1)' });
    } else {
      b.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'scale(.6)' }], { duration: 220, easing: 'cubic-bezier(.4,0,1,1)', fill: 'forwards' })
        .finished.then(() => { if (!b._on) { b.hidden = true; b.getAnimations().forEach(a => a.cancel()); } }, () => {});
    }
  }

  // ------------------------------------------------------------ configuração
  async function carregar() {
    try { cfg = await (await fetch('/api/voz')).json(); } catch (_) {}
    aplicarFiltro(cfg.filtro, true);
    pintarConfig();
    setTimeout(prepararReacoes, 2500);
  }
  async function salvar(novo) {
    const r = await fetch('/api/voz', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(novo) });
    cfg = await r.json(); aplicarFiltro(cfg.filtro, true); pintarConfig();
    try { Narr.reset(); } catch (_) {}
    setTimeout(prepararReacoes, 800);
    return cfg;
  }
  function nomeVoz(id) {
    const s = String(id || '').split(':'), n = s.slice(1).join(':');
    if (s[0] === 'edge') return (n.match(/^[a-z]{2,3}-[A-Z]{2,4}-(.+?)(?:Multilingual)?Neural$/) || [, n])[1];
    if (s[0] === 'kokoro') return { pf_dora: 'Dora', pm_alex: 'Alex', pm_santa: 'Santa' }[n] || n;
    return n.replace(/^Microsoft\s+/, '').replace(/\s+-\s+.*$/, '');
  }
  function resumo(c) { return (MOTOR[c.voz.split(':')[0]] || '') + ' · tom ' + (c.tom > 0 ? '+' : '') + c.tom + ' · ' + c.velocidade + '% · filtro IA ' + c.filtro + '%'; }
  function pintarConfig() {
    const n = el('voz-set-nome'), d = el('voz-set-det'), sw = el('sw-voz-resp'), ne = el('narr-engine');
    if (n) n.textContent = nomeVoz(cfg.voz);
    if (d) d.textContent = resumo(cfg);
    if (sw) sw.classList.toggle('on', !!cfg.falar_respostas);
    const sw2 = el('sw-voz-resp2'); if (sw2) sw2.classList.toggle('on', !!cfg.falar_respostas);
    if (ne) ne.textContent = 'Voz: ' + nomeVoz(cfg.voz) + ' · ' + resumo(cfg) + ' (troque em Voz da Athena)';
  }
  function setResponder(on) {
    salvar({ falar_respostas: !!on }).then(() => logLine('info', 'respostas faladas: ' + (on ? 'ligadas' : 'desligadas')));
    if (!on) parar();
  }

  // ------------------------------------------------------------ Provador de vozes
  const P = { sel: null, tom: 0, vel: 100, filtro: 0, frase: FRASES[0], grupos: [], aberto: false, raf: 0, kTimer: 0 };
  async function abrir() {
    const m = el('voz'); if (P.aberto) return;
    P.aberto = true;
    Object.assign(P, { sel: cfg.voz, tom: cfg.tom, vel: cfg.velocidade, filtro: cfg.filtro });
    el('voz-frase').value = P.frase;
    pintarSliders();
    m.classList.add('open'); document.body.classList.add('voz-aberta');
    const box = m.querySelector('.voz-box'), lite = document.body.classList.contains('lite');
    clearTimeout(m._zz); m._zz = setTimeout(() => { if (P.aberto) athenaSphere.sleep(true); }, 700);
    m.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 260, easing: 'ease-out' });
    box.animate([{ opacity: 0, transform: 'translate3d(0,24px,0) scale(.95)' }, { opacity: 1, transform: 'none' }],
      { duration: lite ? 280 : (SPRING_IN ? SPRING_IN.ms : 600), easing: !lite && SPRING_IN ? SPRING_IN.css : 'cubic-bezier(.16,1,.3,1)' });
    desenharOrbe();
    await listar(true);
  }
  function fechar() {
    const m = el('voz'); if (!P.aberto) return;
    P.aberto = false; parar(); cancelAnimationFrame(P.raf); clearTimeout(P.kTimer);
    clearTimeout(m._zz); athenaSphere.sleep(false); document.body.classList.remove('voz-aberta');
    aplicarFiltro(cfg.filtro);
    const box = m.querySelector('.voz-box');
    const a = box.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'translate3d(0,16px,0) scale(.96)' }], { duration: 240, easing: 'cubic-bezier(.4,0,1,1)', fill: 'forwards' });
    m.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 260, easing: 'ease-in', fill: 'forwards' });
    a.finished.then(() => { if (!P.aberto) { m.classList.remove('open'); m.getAnimations().forEach(x => x.cancel()); box.getAnimations().forEach(x => x.cancel()); } }, () => {});   // animação cancelada (abriu de novo antes de fechar): nada a fazer
  }
  async function listar(animar) {
    let d = { grupos: [] };
    try { d = await (await fetch('/api/voz/vozes')).json(); } catch (_) {}
    edgeOk = d.edge_ok !== false;
    const nav = ((window.speechSynthesis && speechSynthesis.getVoices()) || []).filter(v => /^pt/i.test(v.lang));
    d.grupos.push({ id: 'nav', titulo: 'Do Windows', sub: 'faladas pelo navegador · o filtro IA não vale para elas',
      vozes: nav.map(v => ({ id: 'nav:' + v.name, nome: nomeVoz('nav:' + v.name), genero: /Maria|Francisca|Thalita|Luciana|Google/i.test(v.name) ? 'F' : '', desc: v.localService ? 'instalada no Windows' : 'online (Google/Microsoft)' })) });
    P.grupos = d.grupos;
    pintarLista(animar);
  }
  function pintarLista(animar) {
    const box = el('voz-lista'); let html = '', i = 0;
    for (const g of P.grupos) {
      if (!g.vozes.length && g.id !== 'kokoro') continue;
      html += `<div class="voz-grupo" data-g="${g.id}"><div class="voz-gt"><b>${esc(g.titulo)}</b><span>${esc(g.sub)}</span></div>`;
      if (g.id === 'kokoro') html += kokoroCartao(g.estado || {});
      if (g.id === 'edge' && !edgeOk) html += `<div class="voz-aviso">Falta o edge-tts no PC (pip install edge-tts). Enquanto isso, use as do Windows ou a Kokoro.</div>`;
      const off = g.id === 'kokoro' && !(g.estado && g.estado.pronta);
      for (const v of g.vozes) {
        const tags = [v.jovem ? '<em class="t-j">JOVEM</em>' : '', v.id === cfg.voz ? '<em class="t-a">ATUAL</em>' : ''].join('');
        html += `<div class="voz-item${v.id === P.sel ? ' on' : ''}${off ? ' off' : ''}${animar && i < 14 ? ' in' : ''}" style="--i:${i++}" data-v="${esc(v.id)}">
          <span class="voz-radio"></span>
          <div class="voz-txt"><b>${esc(v.nome)}${v.genero === 'F' ? ' <i>♀</i>' : v.genero === 'M' ? ' <i>♂</i>' : ''}</b><small>${esc(v.desc || '')}</small></div>${tags}
          <button class="voz-play" title="Ouvir" ${off ? 'disabled' : ''}><svg viewBox="0 0 24 24"><path d="M8 5.5v13l11-6.5z"/></svg></button></div>`;
      }
      html += '</div>';
    }
    box.innerHTML = html || '<div class="voz-aviso">Nenhuma voz encontrada.</div>';
    box.querySelectorAll('.voz-item').forEach(it => it.onclick = () => {
      if (it.classList.contains('off')) { const b = el('voz-k-btn'); if (b) b.animate([{ transform: 'scale(1)' }, { transform: 'scale(1.06)' }, { transform: 'scale(1)' }], { duration: 380, easing: 'cubic-bezier(.3,1.5,.5,1)' }); return; }
      escolher(it.dataset.v, true);
    });
    const kb = el('voz-k-btn'); if (kb) kb.onclick = instalarKokoro;
    pintarEscolhida();
    const k = P.grupos.find(g => g.id === 'kokoro');
    if (k && k.estado && k.estado.instalacao && k.estado.instalacao.ativo) acompanharKokoro();
  }
  function kokoroCartao(e) {
    if (e.pronta) return '';
    const ins = e.instalacao || {};
    const erro = ins.erro ? `<div class="voz-k-erro">⚠ ${esc(ins.erro)}</div>` : '';
    return `<div class="voz-k" id="voz-k"><div class="voz-k-ic"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M12 3v12"/><path d="M7 10l5 5 5-5"/><path d="M5 21h14"/></svg></div>
      <div class="voz-k-t"><b>Instalar a voz no PC</b><small>~115 MB, uma vez só · depois fala sem internet · ${e.pacote ? 'programa já instalado' : 'instala o programa (pip) sozinha'}</small>
      <div class="voz-k-bar"><i id="voz-k-i" style="transform:scaleX(${ins.progresso || 0})"></i></div><span class="voz-k-f" id="voz-k-f">${ins.ativo ? esc(ins.fase) : ''}</span>${erro}</div>
      <button class="voz-k-btn" id="voz-k-btn" ${ins.ativo ? 'disabled' : ''}>${ins.ativo ? 'INSTALANDO…' : ins.erro ? 'TENTAR DE NOVO' : 'INSTALAR'}</button></div>`;
  }
  async function instalarKokoro() {
    const b = el('voz-k-btn'); if (b) { b.disabled = true; b.textContent = 'INSTALANDO…'; }
    const old = el('voz-k') && el('voz-k').querySelector('.voz-k-erro'); if (old) old.remove();
    try { await fetch('/api/voz/kokoro', { method: 'POST' }); } catch (_) {}
    logLine('info', 'voz: instalando a Kokoro no PC (pode levar alguns minutos)');
    acompanharKokoro();
  }
  function acompanharKokoro() {
    clearTimeout(P.kTimer);
    const passo = async () => {
      if (!P.aberto) return;
      let e; try { e = await (await fetch('/api/voz/kokoro')).json(); } catch (_) { P.kTimer = setTimeout(passo, 1500); return; }
      const ins = e.instalacao || {}, i = el('voz-k-i'), f = el('voz-k-f');
      if (i) i.style.transform = 'scaleX(' + (ins.progresso || 0).toFixed(3) + ')';
      if (f) f.textContent = ins.ativo ? ins.fase + ' · ' + Math.round((ins.progresso || 0) * 100) + '%' : '';
      if (ins.ativo) { P.kTimer = setTimeout(passo, 700); return; }
      if (e.pronta) { logLine('ok', 'voz: Kokoro instalada, fala sem internet'); await listar(false); escolher('kokoro:pf_dora', true); }
      else { logLine('err', 'voz: ' + (ins.erro || 'não consegui instalar')); listar(false); }
    };
    passo();
  }
  function achar(id) { for (const g of P.grupos) { const v = g.vozes.find(x => x.id === id); if (v) return v; } return null; }
  function escolher(id, ouvirAgora) {
    P.sel = id;
    el('voz-lista').querySelectorAll('.voz-item').forEach(x => x.classList.toggle('on', x.dataset.v === id));
    pintarEscolhida();
    if (ouvirAgora) ouvir();
  }
  function pintarEscolhida() {
    const v = achar(P.sel), nav = String(P.sel).startsWith('nav:');
    el('voz-n').textContent = v ? v.nome : nomeVoz(P.sel);
    el('voz-d').textContent = (MOTOR[String(P.sel).split(':')[0]] || '') + (v && v.desc ? ' · ' + v.desc : '');
    el('voz-filtro-l').classList.toggle('off', nav);
    const igual = P.sel === cfg.voz && P.tom === cfg.tom && P.vel === cfg.velocidade && P.filtro === cfg.filtro;
    const u = el('voz-usar'); u.disabled = igual; u.textContent = igual ? '✓ VOZ ATUAL' : 'USAR ESTA VOZ';
    el('voz-atual').textContent = 'Atual: ' + nomeVoz(cfg.voz) + ' · ' + resumo(cfg);
    const sr = el('sw-voz-resp2'); if (sr) sr.classList.toggle('on', !!cfg.falar_respostas);
  }
  function pintarSliders() {
    const put = (id, v, txt) => { const r = el(id); r.value = v; r.style.setProperty('--p', ((v - r.min) / (r.max - r.min) * 100).toFixed(1) + '%'); el(id + '-v').textContent = txt; };
    put('voz-tom', P.tom, (P.tom > 0 ? '+' : '') + P.tom);
    put('voz-vel', P.vel, P.vel + '%');
    put('voz-filtro', P.filtro, P.filtro + '%');
  }
  function ouvir() {
    const t = (el('voz-frase').value || '').trim() || FRASES[0];
    parar(); const minha = geracao;
    const play = el('voz-ouvir'); play.classList.add('busy');
    falar(t, { voz: P.sel, tom: P.tom, velocidade: P.vel, filtro: P.filtro }, minha)
      .catch(e => { if (minha === geracao) { logLine('warn', 'voz: ' + e.message); erroToast(e.message); } })
      .finally(() => { if (minha === geracao) play.classList.remove('busy'); });
    // o botão volta assim que começa a tocar (a espera é só a voz chegando)
    const chk = () => { if (minha !== geracao) return; if (tocandoAgora()) play.classList.remove('busy'); else requestAnimationFrame(chk); }; chk();
  }
  function erroToast(msg) {
    const t = el('voz-erro'); t.textContent = '⚠ ' + msg;
    t.getAnimations().forEach(a => a.cancel());
    t.animate([{ opacity: 0, transform: 'translate3d(0,6px,0)' }, { opacity: 1, transform: 'none', offset: .08 }, { opacity: 1, transform: 'none', offset: .9 }, { opacity: 0 }], { duration: 4200, easing: 'ease-out', fill: 'forwards' });
  }
  async function usar() {
    const novo = { voz: P.sel, tom: P.tom, velocidade: P.vel, filtro: P.filtro };
    await salvar(novo);
    pintarEscolhida(); pintarLista(false);
    const u = el('voz-usar'); u.animate([{ transform: 'scale(1)' }, { transform: 'scale(1.07)' }, { transform: 'scale(1)' }], { duration: 420, easing: 'cubic-bezier(.3,1.5,.5,1)' });
    logLine('ok', 'voz da Athena: ' + nomeVoz(cfg.voz) + ' · ' + resumo(cfg));
    parar(); const minha = geracao;
    falar('Pronto, Senhor. A partir de agora, esta é a minha voz.', null, minha).catch(() => {});
  }
  function restaurar() {
    Object.assign(P, { tom: 0, vel: 100, filtro: 0 });
    pintarSliders(); pintarEscolhida(); aplicarFiltro(0);
  }

  // visual do Provador: anel de espectro que respira e reage à voz (canvas, a cada quadro do monitor)
  function desenharOrbe() {
    const c = el('voz-orbe'), dpr = Math.min(2, window.devicePixelRatio || 1), S = 200;
    if (c.width !== S * dpr) { c.width = c.height = S * dpr; }
    const g = c.getContext('2d'), N = 96;
    const cor = getComputedStyle(document.documentElement).getPropertyValue('--accent').trim() || '#4fd8ff';
    const frame = (ts) => {
      if (!P.aberto) return;
      const lv = nivel(), t = ts / 1000;
      g.setTransform(dpr, 0, 0, dpr, 0, 0); g.clearRect(0, 0, S, S);
      let spec = null;
      let pico = 1;
      if (A && falandoAudio()) { A.med.getByteFrequencyData(A.fbuf); spec = A.fbuf; for (let j = 3; j < 70; j++) pico = Math.max(pico, spec[j]); }
      const R = 58 + lv * 6;
      // brilho do centro
      const rg = g.createRadialGradient(S / 2, S / 2, 0, S / 2, S / 2, R + 10);
      rg.addColorStop(0, `rgba(255,255,255,${0.10 + lv * 0.45})`); rg.addColorStop(0.45, hexA(cor, 0.12 + lv * 0.3)); rg.addColorStop(1, 'rgba(0,0,0,0)');
      g.fillStyle = rg; g.beginPath(); g.arc(S / 2, S / 2, R + 10, 0, Math.PI * 2); g.fill();
      // raios do espectro
      g.lineCap = 'round'; g.strokeStyle = cor; g.shadowColor = cor; g.shadowBlur = 6 + lv * 10;
      g.beginPath();
      for (let i = 0; i < N; i++) {
        const a = i / N * Math.PI * 2 - Math.PI / 2;
        // cada raio pega uma faixa do espectro, espalhadas pelo anel inteiro (não só os graves no topo)
        const s = spec ? spec[3 + ((i * 37) % N) * 64 / N | 0] / pico : 0;
        const calmo = 0.06 + 0.05 * Math.sin(t * 1.6 + i * 0.35) * Math.sin(t * 0.9 + i * 0.13);
        const L = 4 + 38 * Math.max(calmo, lv * (0.35 + 0.65 * s));
        g.moveTo(S / 2 + Math.cos(a) * R, S / 2 + Math.sin(a) * R);
        g.lineTo(S / 2 + Math.cos(a) * (R + L), S / 2 + Math.sin(a) * (R + L));
      }
      g.lineWidth = 2.2; g.globalAlpha = 0.95; g.stroke(); g.globalAlpha = 1; g.shadowBlur = 0;
      // anel fino
      g.strokeStyle = hexA(cor, 0.5); g.lineWidth = 1; g.beginPath(); g.arc(S / 2, S / 2, R - 6, 0, Math.PI * 2); g.stroke();
      P.raf = requestAnimationFrame(frame);
    };
    cancelAnimationFrame(P.raf); P.raf = requestAnimationFrame(frame);
  }
  function hexA(hex, a) {
    const m = /^#?([\da-f]{2})([\da-f]{2})([\da-f]{2})$/i.exec(hex);
    return m ? `rgba(${parseInt(m[1], 16)},${parseInt(m[2], 16)},${parseInt(m[3], 16)},${a})` : `rgba(79,216,255,${a})`;
  }

  // ------------------------------------------------------------ ligações da página
  function ligarProvador() {
    const slide = (id, campo, fmt, vivo) => {
      const r = el(id);
      r.addEventListener('input', () => {
        P[campo] = +r.value; r.style.setProperty('--p', ((r.value - r.min) / (r.max - r.min) * 100).toFixed(1) + '%');
        el(id + '-v').textContent = fmt(+r.value); pintarEscolhida();
        if (vivo) aplicarFiltro(P.filtro);          // o filtro muda na hora, até no meio da frase
      });
      if (!vivo) r.addEventListener('change', () => { if (P.aberto) ouvir(); });   // tom e velocidade: ouve de novo ao soltar
    };
    slide('voz-tom', 'tom', v => (v > 0 ? '+' : '') + v, false);
    slide('voz-vel', 'vel', v => v + '%', false);
    slide('voz-filtro', 'filtro', v => v + '%', true);
    el('voz-filtro').addEventListener('change', () => { if (P.aberto && !tocandoAgora()) ouvir(); });
    el('voz-ouvir').onclick = ouvir;
    el('voz-usar').onclick = usar;
    el('voz-restaurar').onclick = restaurar;
    el('voz-sorte').onclick = () => {
      const i = (FRASES.indexOf(el('voz-frase').value) + 1) % FRASES.length;
      el('voz-frase').value = P.frase = FRASES[i]; ouvir();
    };
    el('voz-frase').addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); P.frase = el('voz-frase').value; ouvir(); } });
    el('voz-btn').onclick = () => { parar(); logLine('info', 'voz: parei de falar'); };
    // Esc fecha o Provador (antes de qualquer outra coisa); fora dele, Esc cala a resposta falada
    window.addEventListener('keydown', (e) => {
      if (e.key !== 'Escape') return;
      if (P.aberto) { e.stopImmediatePropagation(); e.preventDefault(); fechar(); return; }
      if (tocandoAgora() || fila.length) parar();
    }, true);
    // o som só pode começar depois de um clique ou tecla: deixa o áudio pronto no primeiro toque
    const pronto = () => { try { audio(); } catch (_) {} window.removeEventListener('pointerdown', pronto, true); window.removeEventListener('keydown', pronto, true); };
    window.addEventListener('pointerdown', pronto, true); window.addEventListener('keydown', pronto, true);
    if (window.speechSynthesis) speechSynthesis.onvoiceschanged = () => { if (P.aberto) listar(false); };
  }
  ligarProvador();
  carregar();

  // diagnóstico (testes): onde está o som agora e quando começou o pedaço atual
  const _analise = (buf) => envelope(buf), _amostra = (an, tt, dur) => amostra(an, tt, dur, { v: 0, lo: 0, mi: 0, hi: 0, r: new Float32Array(6), nr: 0 });
  const _diag = () => ({ t: A ? agoraNoFalante() : 0, ctx: A ? A.ctx.currentTime : 0, seg: trilha.map(x => [x.ini, x.dur]) });
  // Configurações do Athena System: ouvir uma voz sem abrir o provador
  function amostra2(id, frase) {
    parar(); const minha = geracao;
    return falar(frase || 'Olá, Senhor. É assim que eu falo.', { voz: id || cfg.voz, tom: cfg.tom, velocidade: cfg.velocidade, filtro: cfg.filtro }, minha).catch(e => logLine('warn', 'voz: ' + e.message));
  }
  return { abrir, fechar, resposta, dizer, fluxo, terminou, salvar, amostra2, nomeVoz, _diag, _analise, _amostra, falaEstado, parar, stop: parar, nivel, ligar, setResponder, aplicarFiltro, vozNav,
           prepararReacoes, arquivoTocou: (nome) => { if (nome) { arqDe.set('narr|' + nome, nome); arquivoTocou('narr|' + nome); } },
           get cfg() { return cfg; }, get falando() { return tocandoAgora() || fila.length > 0; }, get falandoTexto() { return falandoTxt; } };
})();
