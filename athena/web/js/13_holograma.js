// Athena · holograma 3D: corpo humano e holograma de qualquer coisa

/* =====================================================================
   HOLOGRAMA 3D: motor de partículas com camadas
   Um modelo 3D (pontos na superfície + normais) desenhado como holograma:
   borda brilhante, miolo transparente, brilho difuso, base com anéis.
   A esfera da Athena se desfaz e as partículas voam até o modelo.
   Usado pelo Corpo humano (e, depois, pelo "holograma de qualquer coisa").
   ===================================================================== */
const Holo3D = (function () {
  const cv = document.createElement('canvas'); cv.id = 'h3d-canvas';
  document.body.appendChild(cv);
  const ctx = cv.getContext('2d');
  const bloom = document.createElement('canvas'), bctx = bloom.getContext('2d');
  const bloom2 = document.createElement('canvas'), b2ctx = bloom2.getContext('2d');   // o brilho já borrado (em tela pequena: barato)
  let msAvg = 0;
  let dpr = 1, CW = 0, CH = 0, rect = null, leve = 1, lento = 0;   // leve < 1: resolução reduzida só enquanto monta num PC sem fôlego
  let on = false, phase = 'off', T = 0, raf = 0, last = 0, opts = null, phaseT = 0;
  let N = 0, model = null, layer = null;
  // partículas (Float32Array por campo)
  let px, py, pz, nx, ny, nz, ax, ay, az, bx, by, bz, bnx, bny, bnz, kx, ky, kz, dl, du, fl, rnd, born, lsx, lsy, launched, col, bcol;
  const cam = { yaw: 0, pitch: 0.13, zoom: 1, fx: 0, fy: 0.875, fz: 0, yawT: 0, pitchT: 0.13, zoomT: 1, fxT: 0, fyT: 0.875, fzT: 0, base: 0, spin: false, userT: -99 };
  let S = 400, OX = 0, OY = 0, D = 3.2;          // escala (px/m), centro do palco e distância da câmera
  let sphereFrom = null, sphereTo = null, motes = [], drag = null, onDone = null, frameHook = null, hud = null;
  let mouse = null, hover = null, reg = null;     // região do corpo sob o mouse (realça e mostra o nome)
  let SXa, SYa, SZa, SKa, NZa, LMa, vis, LDa, zb = null, ghost = 0.14;   // projeção do quadro e mapa de profundidade
  let lastDetail = null, lastRegs = null;
  let dive = null, ZE = 1, FYO = 0, skinW = 0, swapDir = 1;   // mergulho entre camadas: pulso da câmera; pele-fantasma
  let focusO = null, fW = 0, dW = 0, fineW = 0;   // fineW: a camada "fina" (fibras densas) aparece quando as partículas pousam   // zoom de perto: a parte em foco, o resto apaga; "detalhe" = a parte remontada com mais pontos
  const PAL = [[79, 216, 255]];                   // cor 0 = a cor do tema (atualizada a cada quadro)
  // 🩺 modo sintomas: a dor pulsa no corpo (ondas vermelhas saindo do lugar); "aside" = a ficha da esquerda empurra o corpo
  let painO = null, painW = 0, PAINC = 0, PAINC2 = 0, aside = false, asideW = 0;
  function painOf(x, y, z, dk) {
    const P = painO.pts, r = painO.r;
    let best = 1e9;
    for (let k = 0; k < P.length; k++) { const dx = x - P[k][0], dy = y - P[k][1], dz = (z - P[k][2]) * dk, d2 = dx * dx + dy * dy + dz * dz; if (d2 < best) best = d2; }
    const u = Math.sqrt(best) / r;
    if (u > 1.75) return 0;
    const tt = T - painO.t0, th = Math.sin(tt * 3.4);
    const core = 0.62 * Math.exp(-u * u * 2.4) * (0.55 + 0.45 * th * th);               // o centro lateja (sem esconder a anatomia)
    const sw = ((tt * 0.8 - u * 0.62) % 1 + 1) % 1;                                   // ondas saindo do centro
    const ring = Math.pow(1 - sw, 7) * (1 - u / 1.75) * smooth(0.05, 0.45, u);
    return Math.min(1, core + ring * 0.95) * painW;
  }

  const clamp = (v, a, b) => v < a ? a : v > b ? b : v;
  const ease = (u) => u < 0.5 ? 4 * u * u * u : 1 - Math.pow(-2 * u + 2, 3) / 2;
  const smooth = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };

  function alloc(n) {
    N = n; const F = () => new Float32Array(n);
    px = F(); py = F(); pz = F(); nx = F(); ny = F(); nz = F(); ax = F(); ay = F(); az = F(); bx = F(); by = F(); bz = F();
    bnx = F(); bny = F(); bnz = F(); kx = F(); ky = F(); kz = F(); dl = F(); du = F(); fl = F(); rnd = F(); born = F(); lsx = F(); lsy = F();
    launched = new Uint8Array(n); col = new Uint8Array(n); bcol = new Uint8Array(n);
    SXa = F(); SYa = F(); SZa = F(); SKa = F(); NZa = F(); LMa = F(); vis = new Uint8Array(n); LDa = new Uint8Array(n);
    for (let i = 0; i < n; i++) rnd[i] = Math.random();
  }

  // ---------------------------------------------------------------- palco
  function stage() {
    const c = document.getElementById('center').getBoundingClientRect();
    if (!rect || c.left !== rect.left || c.top !== rect.top || c.width !== rect.width || c.height !== rect.height || rect.leve !== leve) {
      rect = { left: c.left, top: c.top, width: c.width, height: c.height, leve };
      dpr = Math.min(2, window.devicePixelRatio || 1) * leve;
      CW = Math.max(1, Math.round(c.width)); CH = Math.max(1, Math.round(c.height));
      cv.width = CW * dpr; cv.height = CH * dpr; cv.style.width = CW + 'px'; cv.style.height = CH + 'px';
      cv.style.transform = `translate3d(${c.left}px, ${c.top}px, 0)`;
      const q = 3; bloom.width = bloom2.width = Math.ceil(CW / q); bloom.height = bloom2.height = Math.ceil(CH / q);
    }
    const aW = Math.max(fW, asideW);
    const side = (opts && opts.sideW ? opts.sideW() : 0) * (1 - aW);      // espaço do cartão à direita (no zoom o cartão se recolhe)
    const free = CW - side;
    const H = (model && model.height) || 1.75, Wm = (model && model.width) || 0.75;
    S = Math.min((CH * 0.80) / H, (free * 0.86) / Wm);
    OX = free / 2 + 6; OY = CH * 0.515;
    if (aW > 0.001 && opts && opts.focusShift) OX += Math.min(opts.focusShift(), free * 0.32) * aW;
  }
  // modelo → tela (x, y em px do canvas; z: positivo = para perto; k = escala da perspectiva)
  const out = [0, 0, 0, 1];
  let cY = 1, sY = 0, cP = 1, sP = 0, SZ = 400;
  function camPrep() { cY = Math.cos(cam.yaw); sY = Math.sin(cam.yaw); cP = Math.cos(cam.pitch); sP = Math.sin(cam.pitch); ZE = cam.zoom * zMul; SZ = S * ZE; }
  let zMul = 1;
  function proj(x, y, z) {
    x -= cam.fx; y -= cam.fy + FYO; z -= cam.fz;
    const xr = x * cY + z * sY, zr = -x * sY + z * cY;
    const yr = y * cP - zr * sP, zz = y * sP + zr * cP;
    const k = D / (D - zz * ZE);
    out[0] = OX + xr * SZ * k; out[1] = OY - yr * SZ * k; out[2] = zz; out[3] = k;
    return out;
  }
  // tela → modelo (no plano z = 0 da câmera), para zoom no ponto do mouse
  function unproj(X, Y) {
    const xr = (X - OX) / SZ, yr = -(Y - OY) / SZ;
    // desfaz a inclinação e o giro com z da câmera = 0
    const y = yr * cP, zr = -yr * sP;
    const x = xr * cY - zr * sY, z = xr * sY + zr * cY;
    return [x + cam.fx, y + cam.fy + FYO, z + cam.fz];
  }

  // ---------------------------------------------------------------- esfera da Athena
  function sphereView() {
    const v = athenaSphere.view;
    return { cx: v.cx - rect.left, cy: v.cy - rect.top, RR: v.RR, rotY: v.rotY, rotX: v.rotX };
  }
  // ponto i da esfera (mesma distribuição da esfera da Athena), já na tela → modelo
  let glide = 0, glideY = 0;   // 0 → 1: a esfera vai até a frente do corpo antes de se derramar
  function spherePoint(i, v, spin, squeeze, o) {
    const golden = Math.PI * (3 - Math.sqrt(5));
    const y0 = 1 - (i / (N - 1)) * 2, r0 = Math.sqrt(Math.max(0, 1 - y0 * y0)), th = golden * i;
    let x = Math.cos(th) * r0, z = Math.sin(th) * r0, y = y0;
    const a = v.rotY + spin, ca = Math.cos(a), sa = Math.sin(a), cx = Math.cos(v.rotX), sx = Math.sin(v.rotX);
    let X = x * ca - z * sa, Z = x * sa + z * ca;
    let Y = y * cx - Z * sx; Z = y * sx + Z * cx;
    const R = v.RR * squeeze * (1 + 0.45 * glide);
    const gx = v.cx + (OX - v.cx) * glide, gy = v.cy + (glideY - v.cy) * glide;
    const sxp = gx + X * R, syp = gy + Y * R;
    // tela → modelo, sem perspectiva (a esfera é pequena e fica perto do plano da câmera)
    const m = unproj(sxp, syp);
    o[0] = m[0]; o[1] = m[1]; o[2] = m[2] + (-Z * R) / SZ;
    return o;
  }

  // ---------------------------------------------------------------- transições
  /* Leva as partículas até a camada "name" (pos/nor do modelo). kind: 'enter' (vem da esfera), 'swap' (troca de camada) */
  function target(L, kind) {
    const tmp = [0, 0, 0];
    for (let i = 0; i < N; i++) {
      bx[i] = L.pos[i * 3]; by[i] = L.pos[i * 3 + 1]; bz[i] = L.pos[i * 3 + 2];
      bnx[i] = L.nor[i * 3]; bny[i] = L.nor[i * 3 + 1]; bnz[i] = L.nor[i * 3 + 2];
      bcol[i] = L.col ? L.col[i] : 0;
      launched[i] = 0;
      if (kind === 'enter') {
        // a esfera "carrega" (0–0,55 s) e se derrama de cima para baixo dentro do corpo
        const h = 1 - clamp((by[i] - (model.minY || 0)) / (model.height || 1.75), 0, 1);
        dl[i] = 0.55 + h * 1.05 + rnd[i] * 0.28; du[i] = 0.85 + rnd[i] * 0.45;
      } else if (kind === 'exit') {
        const h = clamp((pz.length ? py[i] : 0) / (model.height || 1.75), 0, 1);
        dl[i] = h * 0.75 + rnd[i] * 0.25; du[i] = 0.7 + rnd[i] * 0.35;
      } else {
        // troca de camada: uma onda que sai do peito; cada partícula passa "pela câmera" e cai na camada nova
        const d = Math.hypot(bx[i], by[i] - 1.2, bz[i]);
        dl[i] = d * 0.42 + rnd[i] * 0.16; du[i] = 0.5 + rnd[i] * 0.32;
        const tx = -sY * swapDir, tz = cY * swapDir, push = 0.12 + rnd[i] * 0.2;
        const mx2 = (px[i] + bx[i]) / 2, my2 = (py[i] + by[i]) / 2, mz2 = (pz[i] + bz[i]) / 2;
        const rr = Math.hypot(mx2, mz2) || 1, out = 0.04 + rnd[i] * 0.05;
        kx[i] = mx2 + tx * push + (mx2 / rr) * out; kz[i] = mz2 + tz * push + (mz2 / rr) * out; ky[i] = my2 + (rnd[i] - 0.5) * 0.06;
        continue;
      }
      // ponto de controle: um redemoinho em volta do eixo do corpo
      const ang = Math.atan2(bz[i], bx[i]) + (rnd[i] > 0.5 ? 1 : -1) * (1.2 + rnd[i]);
      const rad = 0.30 + rnd[i] * 0.22;
      kx[i] = Math.cos(ang) * rad; kz[i] = Math.sin(ang) * rad; ky[i] = by[i] + (kind === 'enter' ? 0.25 : 0.05) * (rnd[i] - 0.3);
    }
    phaseT = 0;
  }

  // ---------------------------------------------------------------- abrir / fechar
  /* open(model, opções) — model tem name, height, width, minY e layers (nome → pos, nor, col opcional) */
  function open(m, o) {
    if (on) { close(true); }
    model = m; opts = o || {};
    const L = m.layers[opts.layer || Object.keys(m.layers)[0]];
    layer = opts.layer || Object.keys(m.layers)[0];
    alloc(L.pos.length / 3);
    on = true; phase = 'enter'; T = 0; phaseT = 0;
    cam.yaw = cam.yawT = cam.base = 0; cam.pitch = cam.pitchT = 0.13; cam.zoom = cam.zoomT = 1;
    cam.fx = cam.fxT = 0; cam.fy = cam.fyT = (m.minY || 0) + (m.height || 1.75) / 2; cam.fz = cam.fzT = 0; cam.spin = false; cam.userT = -99;
    rect = null; stage(); camPrep();
    sphereFrom = sphereView();
    const tmp = [0, 0, 0];
    for (let i = 0; i < N; i++) {
      spherePoint(i, sphereFrom, 0, 1, tmp);
      px[i] = tmp[0]; py[i] = tmp[1]; pz[i] = tmp[2];
      nx[i] = 0; ny[i] = 0; nz[i] = 1; fl[i] = 0;
      born[i] = i % Math.max(1, Math.round(N / 760)) === 0 ? 1 : 0;   // começa com a densidade da esfera e "carrega"
    }
    target(L, 'enter');
    motes = Array.from({ length: liteOn ? 26 : 60 }, () => ({ x: (Math.random() - 0.5) * 0.9, y: Math.random() * 1.9, z: (Math.random() - 0.5) * 0.6, v: 0.03 + Math.random() * 0.05, r: Math.random() }));
    cv.classList.add('on');
    const orb = document.getElementById('orb-canvas'); orb.style.transition = 'opacity .18s'; orb.style.opacity = '0';
    document.body.classList.add('presenting', 'h3d-on');
    last = 0; cancelAnimationFrame(raf); raf = requestAnimationFrame(frame);
  }
  /* morph(model, opções): troca o objeto na tela por outro — as partículas voam de um para o outro (sem voltar à esfera) */
  let morphing = false;
  function morph(m, o) {
    const L = m.layers[(o && o.layer) || Object.keys(m.layers)[0]];
    if (!on || phase === 'exit' || phase === 'enter' || L.pos.length / 3 !== N) { if (on) close(true); open(m, o); return; }
    try { if (opts.onClose) opts.onClose(); } catch (_) {}
    model = m; opts = o || {}; layer = (o && o.layer) || Object.keys(m.layers)[0];
    focusO = null; lastRegs = null; lastDetail = null; hover = null; aside = false; if (painO) painO.on = false;
    cam.zoomT = 1; cam.fxT = 0; cam.fzT = 0; cam.fyT = (m.minY || 0) + (m.height || 1.75) / 2; cam.pitchT = 0.13;
    rect = null; stage(); camPrep();
    swapDir = 1; phase = 'swap'; morphing = true;
    target(L, 'swap');
    dive = { t0: T, len: 1.5, dir: 1, fy: cam.fyT };
  }
  function setLayer(name) {
    if (!on || !model.layers[name] || name === layer || phase === 'enter' || phase === 'exit') return false;
    const ord = model.order || Object.keys(model.layers);
    swapDir = ord.indexOf(name) >= ord.indexOf(layer) ? 1 : -1;
    // começa de onde as partículas estão agora (mesmo no meio de outra troca)
    if (focusO) { focusO = null; lastRegs = null; reset(); if (opts.onUnfocus) opts.onUnfocus(); }
    layer = name; phase = 'swap'; camPrep();
    target(model.layers[name], 'swap');
    dive = { t0: T, len: 1.35, dir: swapDir, fy: model.focusY || cam.fy };
    hover = null;
    return true;
  }
  function close(instant) {
    if (!on) return;
    if (instant) { if (phase !== 'exit' && opts.onClose) try { opts.onClose(); } catch (_) {} finish(); return; }
    if (phase === 'exit') return;
    phase = 'exit'; phaseT = 0;
    // destino: a esfera no lugar de sempre
    sphereTo = null;
    for (let i = 0; i < N; i++) { launched[i] = 0; const h = clamp((py[i] - (model.minY || 0)) / (model.height || 1.75), 0, 1); dl[i] = (1 - h) * 0.75 + rnd[i] * 0.22; du[i] = 0.8 + rnd[i] * 0.35; }
    hover = null; mouse = null; focusO = null; lastRegs = null; aside = false; if (painO) painO.on = false;
    document.body.classList.remove('h3d-on');
    if (opts.onClose) try { opts.onClose(); } catch (_) {}
  }
  function finish() {
    on = false; phase = 'off'; cancelAnimationFrame(raf);
    ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.clearRect(0, 0, cv.width, cv.height);
    cv.classList.remove('on'); cv.style.opacity = '';
    const orb = document.getElementById('orb-canvas'); orb.style.opacity = '1';
    setTimeout(() => { if (!on) orb.style.transition = ''; }, 300);
    document.body.classList.remove('h3d-on');
    if (!Holo.active) document.body.classList.remove('presenting');
    if (opts && opts.onClosed) try { opts.onClosed(); } catch (_) {}
  }

  // ---------------------------------------------------------------- quadro
  function frame(ts) {
    raf = requestAnimationFrame(frame);
    if (ts - last < targetFrameMs() - 2) return;
    const tStart = performance.now();
    try { frameBody(ts); } finally { const c = performance.now() - tStart; msAvg = msAvg * 0.9 + c * 0.1; Fluid.note(c, ts); }
  }
  function frameBody(ts) {
    const dt = Math.min(0.05, (ts - (last || ts)) / 1000); last = ts;
    // montando, mergulhando ou trocando de camada: com quadros passando de ~22 ms (PC sem placa de vídeo boa), desenha em
    // resolução menor até assentar — em movimento não se nota; parado, volta à resolução cheia
    if (phase !== 'idle') { lento = lento * 0.85 + (dt > 0.022 ? 0.15 : 0); if (lento > 0.45 && leve === 1) leve = 0.66; }
    else if (leve !== 1) { leve = 1; lento = 0; }
    T += dt; phaseT += dt;
    stage();
    PAL[0] = [sphereRGB.r, sphereRGB.g, sphereRGB.b];
    // ---- câmera: balanço suave, ou volta inteira, ou o que o Senhor girou com o mouse
    if (phase !== 'exit') {
      const idle = T - cam.userT > 6;
      if (cam.spin) cam.base += dt * 0.42;
      cam.yawT = cam.base + (idle && !cam.spin ? Math.sin(T * 0.22) * 0.48 * smooth(0, 3, T - Math.max(2.6, cam.userT + 6)) : 0);
    } else { cam.yawT = Math.round(cam.yaw / (Math.PI * 2)) * Math.PI * 2; cam.pitchT = 0.13; cam.zoomT = 1; cam.fxT = 0; cam.fyT = (model.minY || 0) + model.height / 2; cam.fzT = 0; }
    const kc = 1 - Math.exp(-dt * (drag ? 14 : 3.2));
    cam.yaw += (cam.yawT - cam.yaw) * kc; cam.pitch += (cam.pitchT - cam.pitch) * kc;
    cam.zoom += (cam.zoomT - cam.zoom) * (1 - Math.exp(-dt * 5));
    cam.fx += (cam.fxT - cam.fx) * (1 - Math.exp(-dt * 5)); cam.fy += (cam.fyT - cam.fy) * (1 - Math.exp(-dt * 5)); cam.fz += (cam.fzT - cam.fz) * (1 - Math.exp(-dt * 5));
    // mergulho: a câmera entra no corpo (ou sai) enquanto as camadas trocam
    zMul = 1; FYO = 0;
    if (dive) {
      const u = (T - dive.t0) / dive.len;
      if (u >= 1) dive = null;
      else {
        const pl = Math.sin(Math.PI * Math.min(1, u)) * (u < 0.5 ? 1 : 1 - 0.15 * (u - 0.5));
        zMul = dive.dir > 0 ? 1 + 0.62 * pl : 1 - 0.22 * pl;
        FYO = (dive.fy - cam.fy) * 0.55 * pl;
      }
    }
    skinW += (((layer !== 'pele' && phase !== 'exit') ? 1 : 0) - skinW) * (1 - Math.exp(-dt * 3));
    fW += ((focusO ? 1 : 0) - fW) * (1 - Math.exp(-dt * 3.2));
    dW += ((focusO && focusO.detail ? 1 : 0) - dW) * (1 - Math.exp(-dt * (focusO ? 1.6 : 4)));
    if (!focusO && fW < 0.01) lastDetail = null;
    painW += ((painO && painO.on && phase !== 'exit' ? 1 : 0) - painW) * (1 - Math.exp(-dt * (painO && painO.on ? 2.2 : 4)));
    if (painO && !painO.on && painW < 0.01) painO = null;
    asideW += ((aside && phase !== 'exit' ? 1 : 0) - asideW) * (1 - Math.exp(-dt * 3.2));
    camPrep();

    // ---- partículas
    const tmp = [0, 0, 0];
    let pending = 0;
    if (phase === 'enter' || phase === 'swap' || phase === 'exit') {
      const v = phase === 'exit' ? sphereView() : sphereFrom;
      if (phase === 'enter') { glide = ease(smooth(0.05, 0.6, phaseT)); glideY = proj(0, (model.minY || 0) + model.height * 0.72, 0)[1]; }
      else glide = 0;
      for (let i = 0; i < N; i++) {
        const t0 = phaseT - dl[i];
        if (phase === 'enter' && born[i] < 1) born[i] = Math.min(1, born[i] + dt * (2.2 + rnd[i] * 2));
        if (t0 < 0) {
          pending++;
          if (phase === 'enter') {   // ainda é esfera: gira cada vez mais rápido e encolhe um pouco
            const spin = phaseT * phaseT * 1.9, sq = 1 - 0.12 * smooth(0.1, 0.55, phaseT);
            spherePoint(i, v, spin, sq, tmp); px[i] = tmp[0]; py[i] = tmp[1]; pz[i] = tmp[2];
          }
          continue;
        }
        if (!launched[i]) { launched[i] = 1; ax[i] = px[i]; ay[i] = py[i]; az[i] = pz[i]; if (phase !== 'swap') col[i] = bcol[i];
          if (phase === 'exit') {   // destino na esfera: calculado na hora (a esfera pode ter mudado de lugar)
            spherePoint(i, v, 0, 1, tmp); bx[i] = tmp[0]; by[i] = tmp[1]; bz[i] = tmp[2];
            const ang = Math.atan2(az[i], ax[i]) + 1.6 + rnd[i]; kx[i] = Math.cos(ang) * (0.28 + rnd[i] * 0.2); kz[i] = Math.sin(ang) * (0.28 + rnd[i] * 0.2); ky[i] = Math.max(ay[i], by[i]) + 0.15;
            bnx[i] = rnd[i] - 0.5; bny[i] = 0.3; bnz[i] = 0.6;
          } }
        const u = clamp(t0 / du[i], 0, 1);
        if (u < 1) pending++;
        const e = ease(u), m1 = 1 - e;
        // curva de Bézier quadrática: começo → redemoinho → destino
        px[i] = m1 * m1 * ax[i] + 2 * m1 * e * kx[i] + e * e * bx[i];
        py[i] = m1 * m1 * ay[i] + 2 * m1 * e * ky[i] + e * e * by[i];
        pz[i] = m1 * m1 * az[i] + 2 * m1 * e * kz[i] + e * e * bz[i];
        if (phase === 'swap') {   // a normal gira da camada velha para a nova; a cor troca no meio do caminho
          if (u > 0.5) col[i] = bcol[i];
          const a2 = smooth(0.35, 1, u);
          nx[i] = nx[i] + (bnx[i] - nx[i]) * a2; ny[i] = ny[i] + (bny[i] - ny[i]) * a2; nz[i] = nz[i] + (bnz[i] - nz[i]) * a2;
        } else {
          const wn = smooth(0.6, 1, u);
          nx[i] = bnx[i] * wn; ny[i] = bny[i] * wn; nz[i] = bnz[i] * wn + (1 - wn);
        }
        if (u >= 1 && fl[i] === 0 && phase !== 'exit') fl[i] = 1;        // chegou: pisca
      }
      if (phase === 'exit' && phaseT > 1.65) { const orb = document.getElementById('orb-canvas'); if (orb.style.opacity !== '1') { orb.style.transition = 'opacity .45s'; orb.style.opacity = '1'; } }
      if (pending === 0 && phaseT > 0.4) {
        if (phase === 'exit') { finish(); return; }
        if (phase === 'enter' && opts.onReady) try { opts.onReady(); } catch (_) {}
        if (phase === 'swap') { for (let i = 0; i < N; i++) { nx[i] = bnx[i]; ny[i] = bny[i]; nz[i] = bnz[i]; col[i] = bcol[i]; } if (opts.onLayer) try { opts.onLayer(layer); } catch (_) {}
          if (morphing) { morphing = false; if (opts.onReady) try { opts.onReady(); } catch (_) {} } }
        phase = 'idle'; phaseT = 0;
      }
    }
    // ---- respiração e batimento (só com o corpo montado)
    const breath = Math.sin(T * (Math.PI * 2) / 4.4);
    const bpm = (model && model.bpm) || 0, beatPh = bpm ? (T * bpm / 60) % 1 : 0;
    const beat = bpm ? Math.exp(-Math.pow(beatPh / 0.05, 2)) + 0.55 * Math.exp(-Math.pow((beatPh - 0.16) / 0.05, 2)) : 0;

    // ---- desenho
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, CW, CH);
    const fadeOut = phase === 'exit' ? 1 - smooth(1.6, 2.05, phaseT) : 1;
    const enterW = phase === 'enter' ? smooth(0, 0.35, phaseT) : 1;
    const W = fadeOut;
    if (phase !== 'exit' || phaseT < 0.6) drawBase(W * (phase === 'enter' ? smooth(1.6, 2.6, phaseT) : phase === 'exit' ? 1 - smooth(0, 0.5, phaseT) : 1), T);
    if (frameHook) try { frameHook('back', ctx, { proj, S: SZ, T, W, beat, breath, phase }); } catch (e) { console.error('[h3d]', e); }

    const B = 9, sizeK = clamp((S / 430) * Math.sqrt(cam.zoom), 0.75, 2.0);   // de perto os pontos crescem menos que o corpo
    const paths = PAL.map(() => Array.from({ length: B }, () => new Path2D()));
    const streak = new Path2D(), hlPath = new Path2D();   // hlPath: a região sob o mouse, mais clara
    const bl = !liteOn;
    const bpaths = bl ? PAL.map(() => new Path2D()) : null;
    const bq = bloom.width / CW;
    const breathOn = model && model.breath && phase !== 'enter';
    const LC = model.layers[layer];
    reg = LC && LC.reg;
    const texA = LC.tex, grpA = LC.grp, texK = LC.texK ?? 0.4, rimK = LC.rimK ?? 1, ghostL = Math.max(ghost, LC.ghost || 0);
    // fibras: cada ponto vira um traço curto na direção da fibra (os músculos ficam "riscados", como nos atlas)
    const dirA = LC.dir, hlS = (LC.hl || 0.006) * SZ, dpaths = dirA ? PAL.map(() => Array.from({ length: B }, () => new Path2D())) : null;
    const FN = LC.fine, fineOn = !!FN && phase === 'idle';
    fineW += ((fineOn ? 1 : 0) - fineW) * (1 - Math.exp(-dt * (fineOn ? 2.4 : 12)));
    if (!FN) fineW = 0;
    const hb = { d: 14 * 14, i: -1 };
    const painOn = !!painO && painW > 0.01, pDK = layer === 'pele' || layer === 'musculos' ? 1 : 0.3;   // por dentro a dor é uma "coluna"
    // a pele vira um fantasma em volta das camadas de dentro
    if (skinW > 0.02 && model.layers.pele && layer !== 'pele') drawSkinGhost(skinW * W * (1 - 0.65 * fW) * (LC.skinGhost ?? 1));
    const fRegs = focusO ? focusO.regs : lastRegs;
    // 1ª passada: projeta tudo e monta um "mapa de profundidade" com a superfície da frente.
    // Assim o que está ATRÁS do corpo (o braço do outro lado, as costas) vira só um fantasma fraco:
    // de lado, dá para ler o corpo sem a confusão de contornos sobrepostos.
    const G = 4, gw = Math.ceil(CW / G) + 2, gh = Math.ceil(CH / G) + 2;
    if (!zb || zb.length !== gw * gh) zb = new Float32Array(gw * gh);
    zb.fill(-1e9);
    const occ = phase === 'idle' || phase === 'swap';
    const sr = clamp(Math.round(0.011 * SZ / G), 1, 4);
    const CLp = LC.clip && phase === 'idle' ? LC.clip : null, FLp = LC.flat;   // corte: o lado de lá some (fica um fantasma); o miolo é "chapado"
    const Lx = -0.45, Ly = 0.62, Lz = 0.64;                  // luz suave vindo de cima, à esquerda e da frente
    for (let i = 0; i < N; i++) {
      vis[i] = 0;
      if (born[i] <= 0.01) continue;
      let x = px[i], y = py[i], z = pz[i];
      const landed = phase === 'idle' || (phase === 'swap' && launched[i] && (phaseT - dl[i]) >= du[i]);
      LDa[i] = landed ? 1 : 0;
      if (breathOn && layer === 'pele' && model.breath(x, y, z) > 0) {        // o peito sobe e desce
        const w = model.breath(x, y, z) * breath * 0.004;
        x += nx[i] * w; y += ny[i] * w; z += nz[i] * w;
      }
      if (grpA && landed && grpA[i] && model.groups) {   // órgãos vivos: o coração bate, os pulmões enchem
        const g = model.groups[grpA[i]];
        if (g) { const k = 1 + g.amp * (g.kind === 'beat' ? beat : (breath * 0.5 + 0.5)); x = g.c[0] + (x - g.c[0]) * k; y = g.c[1] + (y - g.c[1]) * k; z = g.c[2] + (z - g.c[2]) * k; }
      }
      const q = proj(x, y, z);
      if (!(q[3] > 0 && q[3] < 5)) { lsx[i] = 0; continue; }   // passou da câmera (zoom muito perto)
      SXa[i] = q[0]; SYa[i] = q[1]; SZa[i] = q[2]; SKa[i] = q[3];
      if (q[0] < -10 || q[1] < -10 || q[0] > CW + 10 || q[1] > CH + 10) { lsx[i] = q[0]; lsy[i] = q[1]; continue; }
      vis[i] = 1;
      // normal na câmera: borda (de lado para a câmera) brilha; a luz dá volume
      const nzy = -nx[i] * sY + nz[i] * cY, nxr = nx[i] * cY + nz[i] * sY;
      const nyr = ny[i] * cP - nzy * sP, nzr = ny[i] * sP + nzy * cP;
      NZa[i] = nzr; LMa[i] = Math.max(0, nxr * Lx + nyr * Ly + nzr * Lz);
      if (occ && nzr > -0.15 && !(phase === 'swap' && launched[i] && (phaseT - dl[i]) < du[i]) && !(CLp && !CLp.keep[i] && (CLp.ax === 2 ? pz[i] : px[i]) > CLp.v)) {
        const gx = (q[0] / G) | 0, gy = (q[1] / G) | 0, zz = q[2];
        for (let dy = -sr; dy <= sr; dy++) {
          const row = (gy + dy + 1) * gw;
          if (gy + dy + 1 < 0 || gy + dy + 1 >= gh) continue;
          for (let dx = -sr; dx <= sr; dx++) { const k = row + gx + dx + 1; if (zz > zb[k]) zb[k] = zz; }
        }
      }
    }
    // 2ª passada: brilho, cor e desenho
    for (let i = 0; i < N; i++) {
      if (!vis[i]) continue;
      const X = SXa[i], Y = SYa[i], nzr = NZa[i];
      const rim = Math.max(0, 1 - Math.abs(nzr));   // (a normal misturada no voo pode passar um pouco de 1)
      const travel = (phase !== 'idle' && launched[i] && (phaseT - dl[i]) < du[i]) ? 1 : 0;
      let hidden = false;
      if (occ && !travel) {
        const k = (((Y / G) | 0) + 1) * gw + ((X / G) | 0) + 1;
        // tem superfície do corpo na frente? (na borda a tolerância é maior: senão um braço fino "esconde" o próprio contorno)
        hidden = zb[k] - SZa[i] > 0.05 + 0.10 * rim;
      }
      let b = 0.2 + (1 - rimK) * 0.3 + Math.pow(rim, 1.6) * 0.7 * rimK + LMa[i] * 0.32;
      if (texA && LDa[i]) b *= 1 - texK + texK * texA[i];   // fibras dos músculos, giros do cérebro
      if (nzr < 0) b *= 0.6;
      if (LC.gain && LDa[i]) b *= LC.gain;
      if (FLp && FLp[i] && LDa[i]) b = 0.74 + LMa[i] * 0.12 + 0.12 * Math.abs(nzr);       // miolo do corte: luz de "material cortado"
      if (CLp && !CLp.keep[i] && (CLp.ax === 2 ? pz[i] : px[i]) > CLp.v) b *= 0.07;
      b *= 0.72 + 0.28 * clamp((SZa[i] - cam.fz + 0.22) / 0.44, 0, 1);   // o que está mais perto da câmera brilha mais (separa o braço do tronco)
      if (hidden) b *= ghostL;
      if (fW > 0.01 && reg) {                          // em foco: o resto apaga; a própria parte dá lugar ao detalhe
        if (!fRegs || !fRegs.has(reg[i])) b *= 1 - 0.84 * fW;
        else b *= 1 - 0.8 * dW;
      }
      const lit = !hidden && hover && reg && reg[i] === hover.reg;
      if (mouse && reg && !hidden && nzr > 0.05 && phase === 'idle') {   // ponto da frente mais perto do mouse
        const dx = X - mouse.x, dy = Y - mouse.y, d2 = dx * dx + dy * dy;
        if (d2 < hb.d) { hb.d = d2; hb.i = i; }
      }
      b *= 0.86 + 0.14 * Math.sin(T * 2.3 + rnd[i] * 40);
      if (travel) { b = Math.max(b, 0.75); if (lsx[i] && Math.abs(lsx[i] - X) + Math.abs(lsy[i] - Y) > 2.5 && Math.abs(lsx[i] - X) + Math.abs(lsy[i] - Y) < 160) { streak.moveTo(lsx[i], lsy[i]); streak.lineTo(X, Y); } }
      if (fl[i] > 0) { b = Math.min(1, b + fl[i] * 0.8); fl[i] = Math.max(0, fl[i] - dt * 2.4); if (fl[i] === 0) fl[i] = -1; }
      const asSphere = phase === 'enter' && !launched[i];
      if (asSphere) b = 0.5 + 0.45 * rnd[i];      // ainda é a esfera: brilha como ela (as novas partículas entram pelo "born")
      b *= born[i] * W * (bl ? 1 : 1.18);   // sem o brilho difuso (modo leve), pontos um pouco mais fortes
      lsx[i] = X; lsy[i] = Y;
      if (fineW > 0.01 && LDa[i] && !hidden && !lit) b *= 1 - fineW;   // a camada fina toma o lugar (o fantasma de trás continua)
      let pw = 0;
      if (painOn && !travel && !asSphere) { pw = painOf(px[i], py[i], pz[i], pDK); if (pw > 0.12) b = b * (1 - 0.45 * pw) + pw * (hidden ? 0.2 : 0.9) * W; else pw = 0; }
      if (!(b >= 0.02)) continue;
      const r = asSphere ? 1.05 + rnd[i] * 0.5 : (0.62 + 0.8 * rim + travel * 0.4 + pw * 0.35) * sizeK * clamp(SKa[i], 0.7, 1.6) * (hidden ? 0.8 : 1);
      const c = pw ? (pw > 0.42 ? PAINC : PAINC2) : col[i] < PAL.length ? col[i] : 0;
      if (pw && bl && !hidden && pw > 0.22) bpaths[c].rect(X * bq - 1.1, Y * bq - 1.1, 2.2, 2.2);
      if (lit && !pw) { const r2 = r * 1.25; hlPath.moveTo(X + r2, Y); hlPath.arc(X, Y, r2, 0, 6.2832); if (bl) bpaths[c].rect(X * bq - 1, Y * bq - 1, 2, 2); continue; }
      const bi = Math.min(B - 1, Math.floor(b * B));
      if (dirA && LDa[i] && !travel && !hidden && (dirA[i * 3] || dirA[i * 3 + 1] || dirA[i * 3 + 2])) {
        // o traço: a direção da fibra girada para a câmera (de frente para a fibra ele fica comprido; de ponta, vira ponto)
        const d0 = dirA[i * 3], d1 = dirA[i * 3 + 1], d2 = dirA[i * 3 + 2], zr = -d0 * sY + d2 * cY, k = hlS * SKa[i];
        const hx = (d0 * cY + d2 * sY) * k, hy = -(d1 * cP - zr * sP) * k;
        if (hx * hx + hy * hy > 1.2) { dpaths[c][bi].moveTo(X - hx, Y - hy); dpaths[c][bi].lineTo(X + hx, Y + hy); }
        else { const r2 = r * 0.8; paths[c][bi].moveTo(X + r2, Y); paths[c][bi].arc(X, Y, r2, 0, 6.2832); }
      } else { paths[c][bi].moveTo(X + r, Y); paths[c][bi].arc(X, Y, r, 0, 6.2832); }
      if (bl && !hidden && (rim > 0.72 || travel) && b > 0.3) { const bx2 = X * bq, by2 = Y * bq; bpaths[c].rect(bx2 - 0.8, by2 - 0.8, 1.6, 1.6); }
    }
    // camada fina: as fibras densas da frente (de costas para a câmera ou atrás do corpo: pula, o fantasma já mostra)
    if (FN && fineW > 0.01) {
      const P = FN.pos, Nn = FN.nor, dA = FN.dir, tA = FN.tex, cA = FN.col, rA = FN.reg, nF = P.length / 3, fhl = FN.hl * SZ, rr0 = sizeK * 0.85;
      const gain = LC.gain || 1, fw = fineW * W;
      for (let i = 0; i < nF; i++) {
        const n0 = Nn[i * 3], n1 = Nn[i * 3 + 1], n2 = Nn[i * 3 + 2];
        const nzy = -n0 * sY + n2 * cY, nzr = n1 * sP + nzy * cP;
        if (nzr < -0.08) continue;
        const q = proj(P[i * 3], P[i * 3 + 1], P[i * 3 + 2]); if (!(q[3] > 0 && q[3] < 5)) continue;
        const X = q[0], Y = q[1]; if (X < -6 || Y < -6 || X > CW + 6 || Y > CH + 6) continue;
        const rim = Math.max(0, 1 - Math.abs(nzr));
        if (occ) { const k = (((Y / G) | 0) + 1) * gw + ((X / G) | 0) + 1; if (zb[k] - q[2] > 0.05 + 0.10 * rim) continue; }
        const nxr = n0 * cY + n2 * sY, nyr = n1 * cP - nzy * sP;
        let b = 0.2 + (1 - rimK) * 0.3 + Math.pow(rim, 1.6) * 0.7 * rimK + Math.max(0, nxr * Lx + nyr * Ly + nzr * Lz) * 0.32;
        b *= (1 - texK + texK * tA[i]) * gain * (0.72 + 0.28 * clamp((q[2] - cam.fz + 0.22) / 0.44, 0, 1));
        if (fW > 0.01) { if (!fRegs || !fRegs.has(rA[i])) b *= 1 - 0.84 * fW; else b *= 1 - 0.8 * dW; }
        b *= (0.88 + 0.12 * Math.sin(T * 2.1 + i * 0.37)) * fw * (bl ? 1 : 1.18);
        let pw = painOn ? painOf(P[i * 3], P[i * 3 + 1], P[i * 3 + 2], 1) : 0;
        if (pw > 0.12) b = b * (1 - 0.45 * pw) + pw * 0.9 * fw; else pw = 0;
        if (b < 0.02) continue;
        const c = pw ? (pw > 0.42 ? PAINC : PAINC2) : cA[i] < PAL.length ? cA[i] : 0, bi = Math.min(B - 1, Math.floor(b * B));
        if (pw > 0.22 && bl && (i & 1)) bpaths[c].rect(X * bq - 1, Y * bq - 1, 2, 2);
        const d0 = dA[i * 3], d1 = dA[i * 3 + 1], d2 = dA[i * 3 + 2];
        if (d0 || d1 || d2) {
          const zr = -d0 * sY + d2 * cY, k = fhl * q[3], hx = (d0 * cY + d2 * sY) * k, hy = -(d1 * cP - zr * sP) * k;
          if (hx * hx + hy * hy > 1.0) {
            dpaths[c][bi].moveTo(X - hx, Y - hy); dpaths[c][bi].lineTo(X + hx, Y + hy);
            if (bl && rim > 0.75 && b > 0.35 && (i & 1)) bpaths[c].rect(X * bq - 0.7, Y * bq - 0.7, 1.4, 1.4);
            continue;
          }
        }
        const r = rr0 * (0.6 + 0.6 * rim) * clamp(q[3], 0.7, 1.6);
        paths[c][bi].moveTo(X + r, Y); paths[c][bi].arc(X, Y, r, 0, 6.2832);
      }
    }
    // a parte em foco, remontada com muitos pontos (fica nítida de pertinho)
    const DT = (focusO && focusO.detail) || lastDetail;
    if (DT && dW > 0.01) {
      lastDetail = DT;
      const P = DT.pos, Nn = DT.nor, nD = P.length / 3, gA = DT.grp, tA = DT.tex, dA = DT.dir, dhl = (DT.hl || 0.002) * SZ;
      const rk = sizeK * 0.72;
      for (let i = 0; i < nD; i++) {
        let x = P[i * 3], y = P[i * 3 + 1], z = P[i * 3 + 2];
        if (gA && gA[i] && model.groups) { const g = model.groups[gA[i]]; if (g) { const k = 1 + g.amp * (g.kind === 'beat' ? beat : (breath * 0.5 + 0.5)); x = g.c[0] + (x - g.c[0]) * k; y = g.c[1] + (y - g.c[1]) * k; z = g.c[2] + (z - g.c[2]) * k; } }
        const q = proj(x, y, z); if (!(q[3] > 0 && q[3] < 5)) continue;
        const X = q[0], Y = q[1]; if (X < -6 || Y < -6 || X > CW + 6 || Y > CH + 6) continue;
        const nzy = -Nn[i * 3] * sY + Nn[i * 3 + 2] * cY, nxr = Nn[i * 3] * cY + Nn[i * 3 + 2] * sY;
        const nyr = Nn[i * 3 + 1] * cP - nzy * sP, nzr = Nn[i * 3 + 1] * sP + nzy * cP, rim = Math.max(0, 1 - Math.abs(nzr));
        let b = (0.22 + Math.pow(rim, 1.5) * 0.6 + Math.max(0, nxr * Lx + nyr * Ly + nzr * Lz) * 0.4) * (nzr < 0 ? 0.45 : 1);
        if (tA) b *= 0.5 + 0.5 * tA[i];
        b *= dW * W * (0.9 + 0.1 * Math.sin(T * 2 + i));
        let pw = painOn ? painOf(x, y, z, pDK) : 0;
        if (pw > 0.12) b = b * (1 - 0.45 * pw) + pw * 0.85 * dW * W; else pw = 0;
        if (b < 0.03) continue;
        const c = pw ? (pw > 0.42 ? PAINC : PAINC2) : DT.col[i] < PAL.length ? DT.col[i] : 0, bi = Math.min(B - 1, Math.floor(b * B)), r = rk * (0.55 + 0.6 * rim) * clamp(q[3], 0.7, 1.8);
        if (dA && dpaths && (dA[i * 3] || dA[i * 3 + 1] || dA[i * 3 + 2])) {
          const d0 = dA[i * 3], d1 = dA[i * 3 + 1], d2 = dA[i * 3 + 2], zr = -d0 * sY + d2 * cY, k = dhl * q[3];
          const hx = (d0 * cY + d2 * sY) * k, hy = -(d1 * cP - zr * sP) * k;
          if (hx * hx + hy * hy > 1.2) { dpaths[c][bi].moveTo(X - hx, Y - hy); dpaths[c][bi].lineTo(X + hx, Y + hy); continue; }
        }
        paths[c][bi].moveTo(X + r, Y); paths[c][bi].arc(X, Y, r, 0, 6.2832);
        if (bl && rim > 0.75 && b > 0.35 && (i & 1)) bpaths[c].rect(X * bq - 0.7, Y * bq - 0.7, 1.4, 1.4);
      }
    }
    if (mouse && !drag && phase === 'idle' && hb.i >= 0) {
      const rg = reg[hb.i];
      if (!hover || hover.reg !== rg) hover = { reg: rg, t: T };
      hover.i = hb.i; hover.lost = 0;
    } else if (hover) {                              // saiu do corpo: some depois de um instante
      if (!mouse || drag) hover = null;
      else { hover.lost = hover.lost || T; if (T - hover.lost > 0.25) hover = null; }
    }
    ctx.globalCompositeOperation = 'lighter';
    if (dpaths) { ctx.lineCap = 'round'; ctx.lineWidth = clamp(1.05 * sizeK, 0.9, 2.2); }
    for (let c = 0; c < PAL.length; c++) {
      const [r, g, bb] = PAL[c];
      ctx.fillStyle = `rgb(${r},${g},${bb})`;
      for (let k = 0; k < B; k++) { ctx.globalAlpha = Math.min(1, (k + 0.6) / B) * 0.92; ctx.fill(paths[c][k]); }
      if (dpaths) { ctx.strokeStyle = ctx.fillStyle; for (let k = 0; k < B; k++) { ctx.globalAlpha = Math.min(1, (k + 0.6) / B) * 0.9; ctx.stroke(dpaths[c][k]); } }
    }
    ctx.lineCap = 'butt';
    if (hover) { const [r, g, bb] = PAL[0]; ctx.globalAlpha = 0.95 * W * smooth(0, 0.18, T - hover.t); ctx.fillStyle = `rgb(${Math.round(r + (255 - r) * 0.55)},${Math.round(g + (255 - g) * 0.55)},${Math.round(bb + (255 - bb) * 0.55)})`; ctx.fill(hlPath); }
    if (phase !== 'idle') { ctx.globalAlpha = 0.22 * W; ctx.strokeStyle = `rgb(${PAL[0].join(',')})`; ctx.lineWidth = 1; ctx.stroke(streak); }
    // brilho difuso (bloom): desenha numa tela pequena e espalha
    if (bl) {
      bctx.setTransform(1, 0, 0, 1, 0, 0); bctx.clearRect(0, 0, bloom.width, bloom.height);
      bctx.globalCompositeOperation = 'lighter';
      for (let c = 0; c < PAL.length; c++) { const [r, g, bb] = PAL[c]; bctx.fillStyle = `rgba(${r},${g},${bb},0.55)`; bctx.fill(bpaths[c]); }
      b2ctx.setTransform(1, 0, 0, 1, 0, 0); b2ctx.clearRect(0, 0, bloom2.width, bloom2.height);
      b2ctx.filter = 'blur(2.5px)'; b2ctx.drawImage(bloom, 0, 0); b2ctx.filter = 'none';
      ctx.globalAlpha = 0.9 * W; ctx.drawImage(bloom2, 0, 0, CW, CH);
    }
    ctx.globalAlpha = 1; ctx.globalCompositeOperation = 'source-over';
    // poeira de luz subindo em volta
    if (phase !== 'enter' || phaseT > 1.4) {
      ctx.fillStyle = `rgb(${PAL[0].join(',')})`; ctx.globalCompositeOperation = 'lighter';
      const mk = (model.baseR || 0.42) / 0.42, mh = model.baseR ? Math.max(0.6, (model.height || 1.75) * 1.15) : 1.95;
      for (const m of motes) {
        m.y += m.v * dt; if (m.y > 1.95) { m.y = 0; m.x = (Math.random() - 0.5) * 0.9; m.z = (Math.random() - 0.5) * 0.6; }
        const yy = (model.minY || 0) + m.y / 1.95 * mh;
        const q = proj(m.x * mk, yy, m.z * mk), a = Math.sin(Math.PI * m.y / 1.95) * (0.25 + 0.35 * m.r) * W * (phase === 'enter' ? smooth(1.4, 2.4, phaseT) : 1);
        ctx.globalAlpha = a; ctx.beginPath(); ctx.arc(q[0], q[1], (0.6 + m.r) * sizeK * 0.8, 0, 6.2832); ctx.fill();
      }
      ctx.globalCompositeOperation = 'source-over'; ctx.globalAlpha = 1;
    }
    if (frameHook) try { frameHook('front', ctx, { proj, S: SZ, T, W, beat, breath, phase, enterT: phase === 'enter' ? phaseT : 99, OX, OY, CW, CH }); } catch (e) { console.error('[h3d]', e); }
    if (hover && phase === 'idle') drawTag(hover);
  }
  function drawSkinGhost(a) {
    const L = model.layers.pele, P = L.pos, Nn = L.nor, n = P.length / 3;
    const paths = [new Path2D(), new Path2D(), new Path2D()], rk = clamp(S / 430, 0.75, 2) * 0.8;
    for (let i = 0; i < n; i += 2) {
      const nzy = -Nn[i * 3] * sY + Nn[i * 3 + 2] * cY, nzr = Nn[i * 3 + 1] * sP + nzy * cP, rim = Math.max(0, 1 - Math.abs(nzr));
      if (rim < 0.35) continue;                         // só o contorno: o miolo fica livre para ver dentro
      const q = proj(P[i * 3], P[i * 3 + 1], P[i * 3 + 2]);
      const k = rim > 0.85 ? 2 : rim > 0.6 ? 1 : 0;
      paths[k].moveTo(q[0] + rk, q[1]); paths[k].arc(q[0], q[1], rk, 0, 6.2832);
    }
    ctx.globalCompositeOperation = 'lighter'; ctx.fillStyle = `rgb(${PAL[0].join(',')})`;
    [0.10, 0.22, 0.40].forEach((al, k) => { ctx.globalAlpha = al * a; ctx.fill(paths[k]); });
    ctx.globalCompositeOperation = 'source-over'; ctx.globalAlpha = 1;
  }
  function drawTag(h) {
    const RGs = (model.layers[layer] && model.layers[layer].regions) || model.regions;
    const R = RGs && RGs[h.reg]; if (!R || !R.name) return;
    const X = lsx[h.i], Y = lsy[h.i], a = smooth(0, 0.18, T - h.t);
    const maxX = CW - (opts.sideW ? opts.sideW() : 0) - 8;   // não entra embaixo do cartão
    let left = X > OX;                            // a etiqueta vai para fora do corpo
    if (left && X + 70 + 200 > maxX) left = false;
    const ex = left ? Math.min(maxX - 20, X + 70) : Math.max(20, X - 70), ey = Y - 28;
    ctx.save(); ctx.globalAlpha = a;
    const c = `rgb(${PAL[0].join(',')})`;
    ctx.strokeStyle = c; ctx.fillStyle = c; ctx.lineWidth = 1;
    ctx.beginPath(); ctx.arc(X, Y, 4 + Math.sin(T * 6) * 0.8, 0, 6.2832); ctx.stroke();
    ctx.beginPath(); ctx.arc(X, Y, 1.6, 0, 6.2832); ctx.fill();
    ctx.beginPath(); ctx.moveTo(X + (left ? 4 : -4), Y - 3); ctx.lineTo(ex, ey); ctx.lineTo(ex + (left ? 14 : -14), ey); ctx.stroke();
    ctx.font = "600 13px 'Rajdhani', sans-serif"; const t1 = R.name.toUpperCase();
    ctx.font = "10px 'Share Tech Mono', monospace"; const w2 = ctx.measureText(R.fact || '').width;
    ctx.font = "700 13px 'Orbitron', sans-serif"; const w1 = ctx.measureText(t1).width;
    const w = Math.max(w1, w2) + 16, hgt = R.fact ? 40 : 24;
    let bx0 = left ? ex + 14 : ex - 14 - w; bx0 = clamp(bx0, 6, maxX - w);
    const by0 = ey - hgt / 2;
    ctx.fillStyle = 'rgba(2,8,14,.86)'; ctx.fillRect(bx0, by0, w, hgt);
    ctx.strokeStyle = c; ctx.globalAlpha = a * 0.7; ctx.strokeRect(bx0 + 0.5, by0 + 0.5, w - 1, hgt - 1);
    ctx.globalAlpha = a; ctx.fillStyle = c; ctx.fillRect(left ? bx0 : bx0 + w - 2, by0, 2, hgt);
    ctx.textBaseline = 'top'; ctx.fillStyle = c; ctx.font = "700 13px 'Orbitron', sans-serif"; ctx.fillText(t1, bx0 + 8, by0 + 6);
    if (R.fact) { ctx.fillStyle = 'rgba(220,235,245,.82)'; ctx.font = "10px 'Share Tech Mono', monospace"; ctx.fillText(R.fact, bx0 + 8, by0 + 24); }
    ctx.restore();
  }

  // ---------------------------------------------------------------- base holográfica (anéis no chão)
  function ring(r, y, segs, dash, rot, alpha, width) {
    ctx.beginPath();
    let pen = false;
    for (let k = 0; k <= segs; k++) {
      const a = (k / segs) * Math.PI * 2 + rot;
      if (dash && Math.floor(k / dash) % 2) { pen = false; continue; }
      const q = proj(Math.cos(a) * r, y, Math.sin(a) * r);
      pen ? ctx.lineTo(q[0], q[1]) : (ctx.moveTo(q[0], q[1]), pen = true);
    }
    ctx.globalAlpha = alpha; ctx.lineWidth = width; ctx.stroke();
  }
  function drawBase(W, t) {
    if (W < 0.02) return;
    const y = (model.minY || 0) - 0.004, c = `rgb(${PAL[0].join(',')})`;
    const grow = (phase === 'enter' ? ease(smooth(1.6, 2.6, phaseT)) : 1) * ((model.baseR || 0.42) / 0.42);   // a base acompanha o tamanho do objeto
    ctx.save(); ctx.strokeStyle = c; ctx.fillStyle = c; ctx.globalCompositeOperation = 'lighter';
    // disco de luz embaixo dos pés
    const q0 = proj(0, y, 0), q1 = proj(0.42 * grow + 0.001, y, 0), q2 = proj(0, y, 0.42 * grow + 0.001);
    const rx = Math.abs(q1[0] - q0[0]) || 1, ry = Math.abs(q2[1] - q0[1]) || 1;
    ctx.translate(q0[0], q0[1]); ctx.scale(1, Math.max(0.05, ry / rx));
    const g = ctx.createRadialGradient(0, 0, 0, 0, 0, rx);
    g.addColorStop(0, `rgba(${PAL[0].join(',')},${0.26 * W})`); g.addColorStop(0.55, `rgba(${PAL[0].join(',')},${0.08 * W})`); g.addColorStop(1, `rgba(${PAL[0].join(',')},0)`);
    ctx.fillStyle = g; ctx.beginPath(); ctx.arc(0, 0, rx, 0, 6.2832); ctx.fill();
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ring(0.25 * grow, y, 72, 0, 0, 0.55 * W, 1.2);
    ring(0.33 * grow, y, 120, 3, t * 0.25, 0.42 * W, 1.6);
    ring(0.40 * grow, y, 96, 0, 0, 0.22 * W, 1);
    ring(0.455 * grow, y, 180, 1, -t * 0.12, 0.30 * W, 1);
    // marcações (como uma bússola)
    ctx.globalAlpha = 0.5 * W; ctx.lineWidth = 1; ctx.beginPath();
    for (let k = 0; k < 48; k++) {
      const a = k / 48 * Math.PI * 2 - t * 0.06, L = k % 4 === 0 ? 0.035 : 0.016;
      const a1 = proj(Math.cos(a) * 0.40 * grow, y, Math.sin(a) * 0.40 * grow), x1 = a1[0], y1 = a1[1];
      const a2 = proj(Math.cos(a) * (0.40 + L) * grow, y, Math.sin(a) * (0.40 + L) * grow);
      ctx.moveTo(x1, y1); ctx.lineTo(a2[0], a2[1]);
    }
    ctx.stroke();
    ctx.restore();
  }

  // ---------------------------------------------------------------- mouse: girar, aproximar
  cv.addEventListener('pointerdown', (e) => {
    if (!on || phase === 'exit') return;
    drag = { x: e.clientX, y: e.clientY, yaw: cam.base, pitch: cam.pitchT, moved: false };
    cv.setPointerCapture(e.pointerId); cv.classList.add('grab');
  });
  cv.addEventListener('pointermove', (e) => {
    const r0 = cv.getBoundingClientRect(); mouse = { x: e.clientX - r0.left, y: e.clientY - r0.top };
    if (!drag) return;
    const dx = e.clientX - drag.x, dy = e.clientY - drag.y;
    if (Math.abs(dx) + Math.abs(dy) > 3) drag.moved = true;
    cam.spin = false; cam.base = drag.yaw + dx * 0.0085; cam.yawT = cam.base; cam.pitchT = clamp(drag.pitch + dy * 0.004, -0.45, 0.75);
    cam.userT = T;
    if (opts.onSpin) opts.onSpin(false);
  });
  const endDrag = (e) => {
    if (!drag) return;
    const click = !drag.moved && e && e.type === 'pointerup';
    drag = null; cv.classList.remove('grab');
    if (!click || phase !== 'idle') return;
    if (hover && opts.onPick) { try { opts.onPick(layer, hover.reg); } catch (err) { console.error(err); } }
    else if (focusO || aside) { unfocus(); if (opts.onUnfocus) opts.onUnfocus(); }
  };
  cv.addEventListener('pointerleave', () => { mouse = null; });
  cv.addEventListener('pointerup', endDrag); cv.addEventListener('pointercancel', endDrag);
  cv.addEventListener('wheel', (e) => {
    if (!on || phase === 'exit') return;
    e.preventDefault();
    const r = cv.getBoundingClientRect(), X = e.clientX - r.left, Y = e.clientY - r.top;
    const before = unproj(X, Y);
    const z0 = cam.zoomT, z1 = clamp(z0 * Math.exp(-e.deltaY * 0.0014), 0.8, focusO ? 16 : 8);
    cam.zoomT = z1;
    // aproxima no ponto do mouse
    const f = 1 - z0 / z1;
    cam.fxT += (before[0] - cam.fxT) * f; cam.fyT += (before[1] - cam.fyT) * f;
    if (z1 <= 1.02 && !focusO) { cam.fxT = 0; cam.fyT = (model.minY || 0) + model.height / 2; }
    cam.userT = T;
  }, { passive: false });
  cv.addEventListener('dblclick', () => { if (focusO) { unfocus(); if (opts.onUnfocus) opts.onUnfocus(); } reset(); });
  // ---- zoom de perto
  function regionBox(ids) {
    const L = model.layers[layer], rg = L.reg; if (!rg) return null;
    let n = 0, sx = 0, sy = 0, sz = 0, mnx = 9, mny = 9, mnz = 9, mxx = -9, mxy = -9, mxz = -9;
    for (let i = 0; i < N; i++) {
      if (!ids.has(rg[i])) continue;
      const x = L.pos[i * 3], y = L.pos[i * 3 + 1], z = L.pos[i * 3 + 2];
      n++; sx += x; sy += y; sz += z;
      if (x < mnx) mnx = x; if (y < mny) mny = y; if (z < mnz) mnz = z; if (x > mxx) mxx = x; if (y > mxy) mxy = y; if (z > mxz) mxz = z;
    }
    if (!n) return null;
    return { c: [(mnx + mxx) / 2, (mny + mxy) / 2, (mnz + mxz) / 2], r: Math.max(mxx - mnx, mxy - mny, (mxz - mnz) * 0.7) / 2, n };
  }
  function focusOn(ids, over) {
    if (!on || phase === 'exit') return null;
    const set = new Set(ids), box0 = regionBox(set); if (!box0) return null;
    const box = over ? { c: over.c || box0.c, r: Math.max(over.minR || 0, over.r || box0.r), n: box0.n } : box0;
    focusO = { regs: set, detail: null, t0: T, box }; lastRegs = set;
    cam.spin = false; cam.fxT = box.c[0]; cam.fyT = box.c[1]; cam.fzT = box.c[2];
    const avail = Math.min(CH * 0.56, (CW - 300) * 0.8);   // no zoom o cartão se recolhe: sobra a tela toda menos a ficha
    cam.zoomT = clamp(Math.max(120, avail) / (Math.max(0.03, box.r) * 2 * S), 1.3, 14);
    cam.userT = T; cam.base = Math.round(cam.yaw / (Math.PI * 2)) * Math.PI * 2 + (box.c[0] > 0.12 ? -0.35 : box.c[0] < -0.12 ? 0.35 : 0);
    hover = null;
    return box;
  }
  function unfocus() { if (!focusO) return; focusO = null; reset(); }
  function reset() { cam.zoomT = 1; cam.fxT = 0; cam.fyT = (model.minY || 0) + model.height / 2; cam.fzT = 0; cam.pitchT = 0.13; cam.base = Math.round(cam.yaw / (Math.PI * 2)) * Math.PI * 2; cam.userT = -99; }
  // aproximar de um ponto do modelo (usado nas próximas fases: órgãos, sintomas)
  function focus(x, y, z, zoom) { cam.fxT = x; cam.fyT = y; cam.fzT = z || 0; cam.zoomT = clamp(zoom || 2, 0.8, 4.5); cam.userT = T; }
  window.addEventListener('keydown', (e) => {
    if (!on || e.target.closest('input, textarea, select, [contenteditable]')) return;
    if (e.key === 'Escape' && !document.getElementById('lightbox').classList.contains('open')) {
      if (focusO || aside) { unfocus(); if (opts.onUnfocus) opts.onUnfocus(); } else close();
      e.preventDefault();
    }
  });

  return {
    open, close, morph, setLayer, reset, focus, focusOn, unfocus,
    setDetail(d) { if (focusO) focusO.detail = d; },
    // a camada atual ganhou pontos novos (ex.: a anatomia virou de lado): as partículas voam para o lugar novo
    reswap() { if (!on || phase === 'enter' || phase === 'exit') return false; if (focusO) { focusO = null; lastRegs = null; reset(); if (opts.onUnfocus) opts.onUnfocus(); }
      phase = 'swap'; camPrep(); target(model.layers[layer], 'swap'); dive = { t0: T, len: 1.2, dir: 1, fy: model.focusY || cam.fy }; hover = null; return true; },
    // a camada atual mudou (ex.: o corte andou): os pontos vão direto para o lugar novo
    refresh(idx) { if (!on || phase !== 'idle') return false; const L = model.layers[layer]; const it = idx || null, n = it ? it.length : N;
      for (let q = 0; q < n; q++) { const i = it ? it[q] : q; px[i] = bx[i] = L.pos[i * 3]; py[i] = by[i] = L.pos[i * 3 + 1]; pz[i] = bz[i] = L.pos[i * 3 + 2];
        nx[i] = bnx[i] = L.nor[i * 3]; ny[i] = bny[i] = L.nor[i * 3 + 1]; nz[i] = bnz[i] = L.nor[i * 3 + 2]; if (L.col) col[i] = bcol[i] = L.col[i]; } return true; },
    // 🩺 dor: { pts: [[x,y,z]...], r } liga as ondas vermelhas; null apaga devagar
    pain(o) { if (o) painO = { pts: o.pts, r: o.r || 0.07, t0: T, on: true }; else if (painO) painO.on = false; },
    get painPts() { return painO && painO.on ? painO.pts : null; }, get painW() { return painW; },
    aside(v) { aside = !!v; },
    get focused() { return focusO ? [...focusO.regs] : null; },
    regionsOf(names) { const RG = model && model.layers[layer] && model.layers[layer].regions; if (!RG) return []; return RG.map((r, i) => names.includes(r.name) ? i : -1).filter(i => i >= 0); },
    spin(onOff) { cam.spin = onOff === undefined ? !cam.spin : !!onOff; if (cam.spin) cam.userT = -99; return cam.spin; },
    hook(fn) { frameHook = fn; },
    get active() { return on; }, get phase() { return phase; }, get layer() { return layer; }, get N() { return N; },
    get cam() { return cam; }, get T() { return T; }, get ms() { return msAvg; }, get model() { return model; },
    // troca as cores dos pontos na hora (ex.: cores reais ↔ holograma); a cor nova "acende" com um piscar
    recolor(c) { if (!on || !c || c.length !== N) return; const L = model.layers[layer]; if (L) L.col = c; for (let i = 0; i < N; i++) { col[i] = bcol[i] = c[i]; if (fl[i] <= 0 && Math.random() < 0.35) fl[i] = 0.6; } },
    get hover() { if (!hover || !model) return null; const RGs = (model.layers[layer] && model.layers[layer].regions) || model.regions; return RGs ? RGs[hover.reg] : null; },
    point(x, y) { mouse = { x, y }; },   // (testes) simula o mouse
    xray(v) { ghost = v === undefined ? (ghost > 0.3 ? 0.14 : 0.55) : v; return ghost; },   // quanto o que está atrás aparece
    toScreen(x, y, z) { camPrep(); const q = proj(x, y, z); return [q[0], q[1]]; }, palette(list) { PAL.length = 1; list.forEach(c => PAL.push(c)); PAL.push([255, 44, 66], [255, 128, 150]); PAINC = PAL.length - 2; PAINC2 = PAL.length - 1; },
  };
})();

/* =====================================================================
   🫀 CORPO HUMANO (holograma)
   Fase 1: a esfera se transforma no corpo, que fica de pé numa base
   holográfica, respira, tem batimento e gira com o mouse.
   ===================================================================== */
const Corpo = (function () {
  let model = null, building = null, card = null, ecg = null, ecgHist = [], title = null, lastBeat = 0, spinOn = false;
  let vessels = null, seq = null, tour = null;     // caminhos dos vasos; troca em sequência; mergulho automático
  // as camadas, de fora para dentro
  const LAYERS = [
    { k: 'pele', n: 'Pele', ic: '◯', kicker: 'MODELO ANATÔMICO · 1,75 M',
      stats: [['OSSOS', 206], ['MÚSCULOS', 600, '', '+'], ['SANGUE', 5, ' L'], ['RESPIRAÇÃO', 16, '/min'], ['ÁGUA', 60, '%'], ['NEURÔNIOS', 86, ' bi']] },
    { k: 'musculos', n: 'Músculos', ic: '◍', kicker: 'SISTEMA MUSCULAR · ~40% DO PESO',
      stats: [['MÚSCULOS', 600, '', '+'], ['DO PESO', 40, '%'], ['MAIOR', 'GLÚTEO'], ['MAIS LONGO', 'SARTÓRIO'], ['MAIS FORTE', 'MASSETER'], ['MENOR', 'ESTAPÉDIO']] },
    { k: 'esqueleto', n: 'Esqueleto', ic: '⟡', kicker: 'SISTEMA ESQUELÉTICO · ~15% DO PESO',
      stats: [['OSSOS', 206], ['VÉRTEBRAS', 33], ['COSTELAS', 24], ['MAIOR', 'FÊMUR'], ['MENOR', 'ESTRIBO'], ['AO NASCER', '~300']] },
    { k: 'orgaos', n: 'Órgãos', ic: '❖', kicker: 'ÓRGÃOS INTERNOS · CORAÇÃO E VASOS AO VIVO',
      stats: [['CORAÇÃO', 300, ' g'], ['FÍGADO', 1.5, ' kg'], ['PULMÕES', 6, ' L'], ['INTESTINO', 7.5, ' m'], ['RINS', 180, ' L/dia'], ['CÉREBRO', 1.4, ' kg']] },
  ];
  const layerInfo = (k) => LAYERS.find(l => l.k === k) || LAYERS[0];
  // ficha do zoom de perto (o que cada órgão faz)
  const INFO = {
    'Coração': ['Bombeia ~5 litros de sangue por minuto', '4 câmaras: 2 átrios e 2 ventrículos', 'Fica no meio do peito, virado um pouco para a esquerda'],
    'Pulmão direito': ['Troca oxigênio por gás carbônico', 'Tem 3 lobos', 'Centenas de milhões de alvéolos nos dois pulmões'],
    'Pulmão esquerdo': ['Troca oxigênio por gás carbônico', 'Tem 2 lobos: é menor para caber o coração', 'Centenas de milhões de alvéolos nos dois pulmões'],
    'Fígado': ['Filtra o sangue e produz a bile', 'Guarda energia (glicogênio) e vitaminas', 'Consegue se regenerar'],
    'Estômago': ['Mistura a comida com ácido e enzimas', 'Estica para guardar ~1 a 1,5 litro', 'A comida fica ali de 2 a 4 horas'],
    'Cérebro': ['Controla o corpo, os pensamentos e a memória', 'Usa ~20% da energia do corpo', 'Os "giros" aumentam a área do córtex'],
    'Rim direito': ['Filtra o sangue e produz a urina', 'Controla a água e o sal do corpo', 'Fica um pouco mais baixo que o esquerdo, por causa do fígado'],
    'Rim esquerdo': ['Filtra o sangue e produz a urina', 'Controla a água e o sal do corpo', 'Fica nas costas, na altura das últimas costelas'],
    'Intestino delgado': ['Onde a maior parte dos nutrientes é absorvida', 'Tem ~6 metros, todo dobrado', 'Por dentro tem milhões de vilosidades'],
    'Intestino grosso': ['Absorve a água e forma as fezes', 'Tem ~1,5 metro e contorna o delgado', 'O apêndice fica no começo dele, à direita'],
    'Baço': ['Filtra o sangue e recicla glóbulos velhos', 'Ajuda na defesa do corpo', 'Fica protegido pelas costelas, à esquerda'],
    'Pâncreas': ['Produz a insulina (controla o açúcar no sangue)', 'E sucos que digerem gordura, proteína e açúcar', 'Fica atrás do estômago'],
    'Vesícula biliar': ['Guarda a bile que o fígado produz', 'Solta a bile para digerir gordura', 'Fica embaixo do fígado'],
    'Bexiga': ['Guarda a urina', 'Aguenta ~400 a 600 ml', 'Fica na pelve, atrás do púbis'],
    'Apêndice': ['Um tubinho de ~8 cm no começo do intestino grosso', 'Fica embaixo, à direita da barriga', 'Quando inflama (apendicite) precisa de cirurgia'],
    'Tireoide': ['Controla o metabolismo com hormônios', 'Tem forma de borboleta', 'Fica na frente do pescoço'],
    'Traqueia e brônquios': ['Leva o ar até os pulmões', 'Tem anéis de cartilagem que a mantêm aberta', 'Se divide em dois brônquios'],
    'Esôfago': ['Leva a comida até o estômago', 'Empurra em ondas (peristaltismo)', 'Tem ~25 cm'],
    'Artérias': ['Levam o sangue do coração para o corpo', 'A aorta é a maior: ~2,5 cm de largura', 'O pulso que se sente é delas'],
    'Veias': ['Trazem o sangue de volta ao coração', 'Têm válvulas para o sangue não voltar', 'A veia cava é a maior'],
    // músculos (vale para os dois lados)
    'Bíceps': ['Dobra o cotovelo e gira o antebraço (palma para cima)', 'Tem duas cabeças, presas na escápula', 'Desce até o rádio, logo abaixo do cotovelo'],
    'Tríceps': ['Estica o cotovelo', 'Tem três cabeças: é 2/3 do volume do braço', 'Termina no olécrano, a ponta do cotovelo'],
    'Peitoral maior': ['Leva o braço para a frente e para dentro', 'Sai do esterno, da clavícula e das costelas', 'As fibras convergem num tendão no úmero'],
    'Deltoide': ['Levanta o braço para os lados, a frente e trás', 'Tem três partes: anterior, média e posterior', 'É o que dá o formato redondo ao ombro'],
    'Reto abdominal': ['Dobra o tronco para a frente', 'Os "gomos" são separados por faixas de tendão', 'A linha alba divide o lado direito do esquerdo'],
    'Glúteo máximo': ['Estende o quadril: subir escada, levantar', 'É o maior músculo do corpo', 'Ajuda a manter o tronco de pé'],
    'Gastrocnêmio': ['Fica na ponta do pé e dobra o joelho', 'Tem duas cabeças (a "batata da perna")', 'Termina no tendão de Aquiles'],
    'Sóleo': ['Fica embaixo do gastrocnêmio', 'Trabalha sem parar para ficarmos de pé', 'Ajuda a bombear o sangue das pernas de volta'],
    'Trapézio': ['Sobe, desce e aproxima as escápulas', 'Vai da nuca até o meio das costas', 'Tem forma de losango (os dois lados juntos)'],
    'Reto femoral': ['Estica o joelho e levanta a coxa', 'É o único do quadríceps que cruza o quadril', 'Junto com os vastos, forma o quadríceps'],
    'Vasto lateral': ['Estica o joelho', 'É o maior dos quatro do quadríceps', 'Fica no lado de fora da coxa'],
    'Vasto medial': ['Estica o joelho e estabiliza a patela', 'É a "gota" logo acima do joelho, por dentro', 'Trabalha mais no fim da extensão'],
    'Bíceps femoral': ['Dobra o joelho e estende o quadril', 'Fica atrás da coxa, do lado de fora', 'É um dos isquiotibiais'],
    'Semitendinoso': ['Dobra o joelho e estende o quadril', 'Fica atrás da coxa, do lado de dentro', 'Tem um tendão longo e fino'],
    'Tendão de Aquiles': ['O tendão mais forte do corpo', 'Liga a panturrilha ao calcanhar', 'Aguenta várias vezes o peso do corpo ao correr'],
    'Grande dorsal': ['Puxa o braço para baixo e para trás', 'O músculo mais largo das costas', 'Sai da fáscia toracolombar e vai até o úmero'],
    'Oblíquo externo': ['Gira e inclina o tronco', 'As fibras descem na diagonal, como mãos no bolso', 'Ajuda a fazer força na tosse e no esforço'],
    'Linha alba': ['Faixa de tendão no meio da barriga', 'Vai do esterno até o púbis', 'Une os músculos dos dois lados do abdome'],
    'Fáscia toracolombar': ['Lâmina de tendão no fim das costas', 'Liga o grande dorsal, o glúteo e o abdome', 'Ajuda a estabilizar a coluna lombar'],
    'Eretor da espinha': ['Mantém a coluna de pé', 'Corre dos dois lados da coluna, da pelve à nuca', 'Estica e inclina o tronco para trás'],
    'Sartório': ['O músculo mais longo do corpo', 'Cruza a coxa na diagonal', 'Ajuda a cruzar as pernas'],
    'Masseter': ['Fecha a boca com força', 'Pelo tamanho, é o músculo mais forte do corpo', 'Dá para sentir ao apertar os dentes'],
    'Trato iliotibial': ['Faixa forte de tecido, não é músculo', 'Vai do quadril até o lado de fora do joelho', 'Estabiliza o joelho ao correr'],
    'Tibial anterior': ['Levanta a ponta do pé', 'Fica na frente da perna, ao lado da canela', 'Trabalha a cada passo, para o pé não arrastar'],
    'Serrátil anterior': ['Segura a escápula junto das costelas', 'Tem "dentes" que parecem dedos', 'Ajuda a levantar o braço acima da cabeça'],
    'Adutores': ['Fecham as pernas', 'Ficam na parte de dentro da coxa', 'São cinco músculos'],
    'Esternocleidomastoideo': ['Vira e inclina a cabeça', 'Sai de trás da orelha', 'Vai até o esterno e a clavícula'],
    'Flexores do antebraço': ['Fecham a mão e dobram o punho', 'Ficam na frente do antebraço', 'Seus tendões passam pelo punho até os dedos'],
    'Extensores do antebraço': ['Abrem a mão e esticam o punho', 'Ficam atrás do antebraço', 'Seus tendões passam no dorso da mão'],
    'Braquiorradial': ['Dobra o cotovelo com a mão de lado', 'Fica no lado de fora do antebraço', 'Vai do úmero até o punho'],
  };
  const infoOf = (name) => INFO[name] || INFO[name.replace(/ (direito|esquerdo|direita|esquerda|direitos|esquerdos)$/, '')];
  // trabalhador para o "detalhe" do zoom (fica aberto, responde rápido)
  let dWorker = null, dReq = 0;
  const dWaiting = new Map();
  function detailOf(layer, names, n) {
    return new Promise((resolve) => {
      try {
        if (!dWorker) {
          const src = holoGeoFactory.toString() + '\nconst G = holoGeoFactory();\n' +
            'onmessage = (e) => { const d = G.detail(e.data.layer, e.data.names, e.data.n); const tr = d ? ["pos", "nor", "col", "tex", "grp", "dir"].filter(f => d[f]).map(f => d[f].buffer) : []; postMessage({ id: e.data.id, d }, tr); };';
          dWorker = new Worker(URL.createObjectURL(new Blob([src], { type: 'text/javascript' })));
          dWorker.onmessage = (e) => { const f = dWaiting.get(e.data.id); if (f) { dWaiting.delete(e.data.id); f(e.data.d); } };
          dWorker.onerror = () => { dWaiting.forEach(f => f(null)); dWaiting.clear(); dWorker = null; };
        }
        const id = ++dReq; dWaiting.set(id, resolve);
        dWorker.postMessage({ id, layer, names, n });
        setTimeout(() => { if (dWaiting.has(id)) { dWaiting.delete(id); resolve(null); } }, 15000);
      } catch (_) { try { resolve(HoloGeo.detail(layer, names, n)); } catch (__) { resolve(null); } }
    });
  }
  // ---- zoom de perto: a câmera voa até a parte; ela é remontada com muitos pontos e ganha uma ficha
  let focusBox = null, focusMy = 0;
  const BACK = /^(?:Rim|Glúteo|Trapézio|Tríceps|Panturrilha|Gastrocnêmio|Bíceps femoral|Semitendinoso|Infraespinal|Fáscia|Coluna|Escápula|Grande dorsal|Eretor|Posteriores|Tendão de Aquiles|Sacro)/;
  const VIEW = { 'Masseter direito': -0.9, 'Oblíquo externo direito': -0.55, 'Serrátil anterior direito': -0.75, 'Trato iliotibial direito': -1.2, 'Cérebro': -1.2, 'Coração': 0.3, 'Fígado': -0.45, 'Estômago': 0.4, 'Crânio': -0.7, 'Pulmão direito': -0.5, 'Pulmão esquerdo': 0.5, 'Intestino delgado': 0.3, 'Pelve direita': 0.5 };
  async function focusNames(layerKey, names, label) {
    if (!Holo3D.active || !model) return;
    if (Holo3D.layer !== layerKey) {
      goto(layerKey);
      await new Promise(r => { const t0 = performance.now(); const w = () => (Holo3D.layer === layerKey && Holo3D.phase === 'idle') || performance.now() - t0 > 9000 ? r() : setTimeout(w, 120); w(); });
    }
    const ids = Holo3D.regionsOf(names);
    if (!ids.length) return;
    const box = Holo3D.focusOn(ids); if (!box) return;
    { const c = Holo3D.cam, v = BACK.test(names.join(' ')) ? Math.PI : VIEW[names[0]];   // o melhor ângulo para ver a parte
      if (v !== undefined) { c.base += v; c.yawT = c.base; } }
    const RG = model.layers[layerKey].regions, first = RG[ids[0]];
    showFocus(label || (ids.length > 1 ? names.map(n => n.replace(/ (direito|esquerdo|direita|esquerda)$/, '')).filter((v, i, a) => a.indexOf(v) === i).join(' e ') : first.name), first.fact, infoOf(first.name), layerKey);
    logLine('info', 'holograma: zoom em ' + (label || first.name).toLowerCase());
    if (layerKey === 'pele') return;
    const my = ++focusMy;
    const d = await detailOf(layerKey, names, liteOn ? 2600 : Math.min(5200, 2400 + ids.length * 1400));
    if (my === focusMy && d && Holo3D.focused) Holo3D.setDetail(d);
  }
  function showFocus(name, fact, lines, layerKey) {
    hideFocus(true);
    if (card) card.classList.add('cp-away');
    focusBox = document.createElement('div'); focusBox.id = 'h3d-focus';
    focusBox.innerHTML = `<div class="hf-k">◎ ZOOM · ${layerInfo(layerKey).n.toUpperCase()}</div><b></b><p class="hf-fact"></p><ul></ul>
      <button class="hf-back">◂ VOLTAR <small>(Esc ou clique fora)</small></button>`;
    focusBox.querySelector('b').textContent = name;
    focusBox.querySelector('.hf-fact').textContent = fact || '';
    const ul = focusBox.querySelector('ul');
    (lines || []).forEach((t, k) => { const li = document.createElement('li'); li.textContent = t; li.style.animationDelay = (0.25 + k * 0.12) + 's'; ul.appendChild(li); });
    focusBox.querySelector('.hf-back').onclick = () => { Holo3D.unfocus(); hideFocus(); };
    document.getElementById('center').appendChild(focusBox);
    requestAnimationFrame(() => focusBox && focusBox.classList.add('show'));
  }
  function hideFocus(now) {
    focusMy++; if (card) card.classList.remove('cp-away');
    if (sx) endSymptom();
    if (!focusBox) return; const f = focusBox; focusBox = null; f.classList.remove('show'); setTimeout(() => f.remove(), now ? 0 : 350);
  }

  // ---------------------------------------------------------------- 🩺 modo sintomas (fase 3)
  // 1) por fora: a câmera vai até o lugar e a dor pulsa em ondas vermelhas na pele
  // 2) por dentro: mergulha camada por camada até o que fica embaixo (órgãos, músculos ou ossos), com zoom
  // a ficha da esquerda: o que fica aí · pode ser · o que ajuda · ⚠ quando procurar atendimento · SAMU 192
  let sx = null, sxSeq = 0;
  const sleep = (ms) => new Promise(r => setTimeout(r, ms));
  const waitLayer = (k) => new Promise(r => { const t0 = performance.now(); const w = () => (Holo3D.layer === k && Holo3D.phase === 'idle') || performance.now() - t0 > 9000 ? r() : setTimeout(w, 120); w(); });
  const keepCam = () => { Holo3D.cam.userT = Holo3D.T + 1e6; };   // sem o balanço automático: o lugar da dor fica de frente
  async function symptom(b) {
    if (!Holo3D.active || !model) return;
    stopTour();
    if (Holo3D.focused) Holo3D.unfocus();
    hideFocus(true);
    const my = ++sxSeq;
    sx = { b, my, stage: 1 };
    showSymptom(b);
    Holo3D.aside(true);
    if (Holo3D.layer !== 'pele') { goto('pele'); await waitLayer('pele'); if (!sx || sx.my !== my) return; }
    const P = b.pts, c = [0, 1, 2].map(k => P.reduce((a, p) => a + p[k], 0) / P.length);
    const span = P.length > 1 ? Math.hypot(P[0][0] - P[1][0], P[0][1] - P[1][1]) : 0;
    const cam = Holo3D.cam;
    cam.spin = false; if (card) card.querySelector('.cp-spin').classList.remove('on');
    cam.base = Math.round(cam.yaw / (Math.PI * 2)) * Math.PI * 2 + (b.view || 0); cam.yawT = cam.base; cam.pitchT = 0.1;
    Holo3D.pain({ pts: P, r: b.r });
    Holo3D.focus(c[0], c[1], c[2], Math.max(1.5, Math.min(3.4, 0.5 / (b.r * 2.6 + span + 0.1))));
    keepCam();
    logLine(b.urgent ? 'err' : 'warn', '🩺 sintoma: ' + b.title.toLowerCase() + (b.urgent ? ' · EMERGÊNCIA: ligue 192' : ''));
    await sleep(b.urgent ? 2600 : 3600); if (!sx || sx.my !== my) return;
    sx.stage = 2; setSxStage(2);
    if (Holo3D.layer !== b.layer) { goto(b.layer); await waitLayer(b.layer); if (!sx || sx.my !== my) return; }
    await sxFocus(b.names);
  }
  async function sxFocus(names, chip) {
    if (!sx) return;
    const my = sx.my, b = sx.b;
    const ids = Holo3D.regionsOf(names); if (!ids.length) return;
    const P = b.pts, pc = [0, 1, 2].map(k => P.reduce((a, p) => a + p[k], 0) / P.length);
    const span = P.length > 1 ? Math.hypot(P[0][0] - P[1][0], P[0][1] - P[1][1]) : 0;
    // "Tudo": a câmera fica na área da dor (com um pouco de contexto); um chip: a câmera vai até aquela parte
    const over = chip && chip.dataset.n !== '*' ? null : { c: [pc[0], pc[1], P.length > 1 ? 0.01 : pc[2] * 0.45], r: Math.max(b.r * 1.7, span / 2 + b.r * 1.2) };
    if (!Holo3D.focusOn(ids, over)) return;
    const cam = Holo3D.cam; cam.base = Math.round(cam.yaw / (Math.PI * 2)) * Math.PI * 2 + (b.view || 0); cam.yawT = cam.base; keepCam();
    if (focusBox) focusBox.querySelectorAll('.sx-chips button').forEach(x => x.classList.toggle('on', chip ? x === chip : names.includes(x.dataset.n) || x.dataset.n === '*'));
    const d = await detailOf(Holo3D.layer, names, liteOn ? 2600 : Math.min(5200, 2400 + ids.length * 1200));
    if (sx && sx.my === my && d && Holo3D.focused) Holo3D.setDetail(d);
  }
  function endSymptom() {
    if (!sx) return;
    sx = null; sxSeq++;
    Holo3D.pain(null); Holo3D.aside(false);
    if (!Holo3D.focused) Holo3D.reset();
    Holo3D.cam.userT = Holo3D.T;
  }
  function setSxStage(k) {
    if (!focusBox || !focusBox.classList.contains('sx')) return;
    focusBox.querySelectorAll('.sx-steps i').forEach((x, j) => { x.classList.toggle('on', j < k); x.classList.toggle('cur', j === k - 1); });
  }
  function showSymptom(b) {
    if (card) card.classList.add('cp-away');
    focusBox = document.createElement('div'); focusBox.id = 'h3d-focus'; focusBox.className = 'sx' + (b.urgent ? ' urgent' : '');
    const esc = (t) => String(t).replace(/[&<>"]/g, (ch) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[ch]));
    const li = (arr) => arr.map((t, k) => `<li style="animation-delay:${(0.35 + k * 0.08).toFixed(2)}s">${esc(t)}</li>`).join('');
    const chipName = (n) => n.replace(/ (direito|esquerdo|direita|esquerda|direitos|esquerdos)$/, '');
    const uniq = [...new Set(b.names.map(chipName))];
    focusBox.innerHTML = `
      <div class="hf-k">🩺 MODO SINTOMAS <span class="sx-live">● AO VIVO</span></div>
      ${b.urgent ? `<div class="sx-urg"><b>⚠ PODE SER EMERGÊNCIA</b><span>${esc(b.urgent)}</span><em>📞 LIGUE 192 · SAMU</em></div>` : ''}
      <b class="sx-t"></b>
      <p class="hf-fact">${esc(b.where)} · aí ficam ${esc(b.under)}</p>
      <div class="sx-steps"><i class="on cur">1 · ONDE DÓI</i><i>2 · POR DENTRO</i></div>
      ${!b.urgent && b.alert ? `<div class="sx-alert">⚠ ${esc(b.alert)}</div>` : ''}
      <div class="sx-scroll">
        <h6>O QUE FICA AÍ <small>(toque para ver de perto)</small></h6>
        <div class="sx-chips">${uniq.length > 1 ? '<button data-n="*">Tudo</button>' : ''}${uniq.map(n => `<button data-n="${esc(n)}">${esc(n)}</button>`).join('')}</div>
        <h6>PODE SER</h6><ul>${li(b.causes)}</ul>
        <h6>O QUE COSTUMA AJUDAR</h6><ul class="sx-ok">${li(b.tips)}</ul>
        <div class="sx-red"><h6>⚠ PROCURE ATENDIMENTO SE</h6>${b.strong ? '<p>A dor está muito forte: o melhor é ser avaliado hoje.</p>' : ''}<ul>${li(b.red)}</ul>
          <div class="sx-192"><span>🚑</span> Emergência: <b>SAMU 192</b></div></div>
        <p class="sx-note">Informação geral para orientar. Não é diagnóstico e não substitui um médico.</p>
      </div>
      <button class="hf-back">◂ VOLTAR <small>(Esc ou clique fora)</small></button>`;
    focusBox.querySelector('.sx-t').textContent = b.title;
    focusBox.querySelectorAll('.sx-chips button').forEach(btn => btn.onclick = async () => {
      if (!sx) return;
      if (sx.stage < 2) { sx.stage = 2; setSxStage(2); }
      const n = btn.dataset.n, names = n === '*' ? b.names : b.names.filter(x => chipName(x) === n);
      if (Holo3D.layer !== b.layer) { goto(b.layer); await waitLayer(b.layer); }
      sxFocus(names, btn);
    });
    focusBox.querySelector('.hf-back').onclick = () => { Holo3D.unfocus(); hideFocus(); };
    document.getElementById('center').appendChild(focusBox);
    requestAnimationFrame(() => focusBox && focusBox.classList.add('show'));
  }
  // a mira da dor por cima do holograma: brilho que lateja, anéis girando e o nome do lugar
  function drawPain(ctx, o) {
    const P = Holo3D.painPts, w = Holo3D.painW * o.W; if (!P || w < 0.02 || !sx) return;
    const cm = Holo3D.cam, b = sx.b;
    ctx.save(); ctx.globalCompositeOperation = 'lighter';
    P.forEach((p, k) => {
      const n = Math.abs(p[2]) > 0.03 ? [0, Math.sign(p[2])] : [Math.sign(p[0]), 0];        // para onde a pele aponta ali
      const face = Math.min(1, Math.max(0.12, 0.45 + 2.2 * (-n[0] * Math.sin(cm.yaw) + n[1] * Math.cos(cm.yaw))));
      const q = o.proj(p[0], p[1], p[2]), X = q[0], Y = q[1];
      const R = Math.min(170, Math.max(22, b.r * o.S * 1.05)), th = Math.sin(o.T * 3.4);
      const g = ctx.createRadialGradient(X, Y, 0, X, Y, R * 1.25);
      g.addColorStop(0, `rgba(255,60,80,${(0.22 + 0.16 * th * th) * w * face})`); g.addColorStop(0.5, `rgba(255,40,70,${0.07 * w * face})`); g.addColorStop(1, 'rgba(255,40,70,0)');
      ctx.fillStyle = g; ctx.beginPath(); ctx.arc(X, Y, R * 1.25, 0, 6.2832); ctx.fill();
      ctx.strokeStyle = `rgba(255,90,105,${0.75 * w * face})`; ctx.lineWidth = 1.2;
      for (let j = 0; j < 3; j++) {                      // anel tracejado girando
        const a0 = o.T * 0.9 + j * 2.0944;
        ctx.beginPath(); ctx.arc(X, Y, R * 0.92, a0, a0 + 1.35); ctx.stroke();
      }
      ctx.lineWidth = 1; ctx.strokeStyle = `rgba(255,120,130,${0.45 * w * face})`;
      ctx.beginPath(); ctx.arc(X, Y, R * 0.62 * (1 + 0.06 * th), 0, 6.2832); ctx.stroke();
      [[1, 0], [-1, 0], [0, 1], [0, -1]].forEach(([dx, dy]) => { ctx.beginPath(); ctx.moveTo(X + dx * R * 1.0, Y + dy * R * 1.0); ctx.lineTo(X + dx * R * 1.16, Y + dy * R * 1.16); ctx.stroke(); });
      if (k === 0) {                                     // o nome do lugar, puxado para o lado de fora
        ctx.globalCompositeOperation = 'source-over';
        const txt = (b.urgent ? '⚠ ' : '') + b.title.toUpperCase();
        ctx.font = "700 11px 'Share Tech Mono', monospace";
        ctx.textBaseline = 'middle';
        const tw = ctx.measureText(txt).width + 14, fb = focusBox && focusBox.getBoundingClientRect(), cb = document.getElementById('center').getBoundingClientRect();
        const leftLim = fb ? fb.right - cb.left + 10 : 0;
        let mode = X + R * 1.2 + 26 + tw < o.CW - 12 ? 1 : X - R * 1.2 - 26 - tw > leftLim ? -1 : 0;   // direita · esquerda · em cima
        const ex = mode ? X + mode * (R * 1.2 + 26) : Math.max(leftLim + tw / 2, Math.min(o.CW - 12 - tw / 2, X)), ey = mode ? Y - R * 0.55 : Y - R * 1.3 - 16;
        ctx.globalAlpha = Math.min(1, w * 1.2) * face; ctx.strokeStyle = 'rgba(255,90,105,.9)';
        ctx.beginPath(); ctx.moveTo(mode ? X + mode * R * 0.75 : X, mode ? Y - R * 0.4 : Y - R * 0.95); ctx.lineTo(ex, mode ? ey : ey + 10); ctx.stroke();
        const bx = mode === 1 ? ex : mode === -1 ? ex - tw : ex - tw / 2;
        ctx.fillStyle = 'rgba(30,4,10,.82)'; ctx.fillRect(bx, ey - 10, tw, 20); ctx.strokeRect(bx + 0.5, ey - 9.5, tw - 1, 19);
        ctx.fillStyle = '#ffd6dc'; ctx.fillText(txt, bx + 7, ey + 0.5);
        ctx.globalCompositeOperation = 'lighter';
      }
    });
    ctx.restore();
  }
  const HEART = [0.034, 1.300, 0.032];       // coração: um pouco à esquerda do paciente (direita da tela)
  // regiões do corpo (x > 0 = lado ESQUERDO do paciente, que aparece à direita na tela, como em exames)
  const REGIONS = [
    { name: 'Cabeça', fact: 'crânio: 22 ossos · cérebro ~1,4 kg' },
    { name: 'Pescoço', fact: '7 vértebras cervicais' },
    { name: 'Tórax', fact: 'coração e pulmões · 12 pares de costelas' },
    { name: 'Abdome', fact: 'estômago, fígado e ~7 m de intestino' },
    { name: 'Pelve', fact: 'quadril: a base do tronco' },
    { name: 'Ombro direito', fact: 'a articulação mais móvel do corpo' }, { name: 'Ombro esquerdo', fact: 'a articulação mais móvel do corpo' },
    { name: 'Braço direito', fact: 'úmero · bíceps e tríceps' }, { name: 'Braço esquerdo', fact: 'úmero · bíceps e tríceps' },
    { name: 'Antebraço direito', fact: 'rádio e ulna' }, { name: 'Antebraço esquerdo', fact: 'rádio e ulna' },
    { name: 'Mão direita', fact: '27 ossos em cada mão' }, { name: 'Mão esquerda', fact: '27 ossos em cada mão' },
    { name: 'Coxa direita', fact: 'fêmur: o maior osso do corpo' }, { name: 'Coxa esquerda', fact: 'fêmur: o maior osso do corpo' },
    { name: 'Joelho direito', fact: 'a maior articulação do corpo' }, { name: 'Joelho esquerdo', fact: 'a maior articulação do corpo' },
    { name: 'Perna direita', fact: 'tíbia e fíbula · panturrilha' }, { name: 'Perna esquerda', fact: 'tíbia e fíbula · panturrilha' },
    { name: 'Pé direito', fact: '26 ossos em cada pé' }, { name: 'Pé esquerdo', fact: '26 ossos em cada pé' },
  ];
  function regionOf(x, y, z) {
    const L = x > 0 ? 1 : 0, ax = Math.abs(x);
    if (y > 1.515 && ax < 0.11) return 0;
    if (y > 1.445 && ax < 0.085) return 1;
    if (y > 0.70 && ax > 0.205) return y > 1.13 ? 7 + L : y > 0.885 ? 9 + L : 11 + L;     // braço, antebraço, mão
    if (y > 1.33 && ax > 0.135) return 5 + L;                                              // ombro
    if (y > 1.185) return 2;
    if (y > 0.985) return 3;
    if (y > 0.865) return 4;
    if (y > 0.545) return 13 + L;
    if (y > 0.43) return 15 + L;
    if (y > 0.10) return 17 + L;
    return 19 + L;
  }

  // monta os pontos num Worker (a tela não trava); se o Worker falhar, monta aqui mesmo
  // monta os pontos de TODAS as camadas num Worker (a tela não trava); se o Worker falhar, monta aqui mesmo
  function buildAll(N, fineK) {
    const local = () => HoloGeo.anatomy(N, fineK);
    return new Promise((resolve) => {
      try {
        const src = holoGeoFactory.toString() + '\nconst G = holoGeoFactory();\n' +
          'onmessage = (e) => { const A = G.anatomy(e.data.N, e.data.fineK); const tr = [];\n' +
          '  ["pele", "musculos", "esqueleto", "orgaos"].forEach(k => ["pos", "nor", "col", "reg", "tex", "grp", "dir"].forEach(f => { if (A[k][f]) tr.push(A[k][f].buffer); }));\n' +
          '  const F = A.musculos.fine; if (F) ["pos", "nor", "col", "reg", "tex", "dir"].forEach(f => tr.push(F[f].buffer));\n' +
          '  postMessage(A, tr); };';
        const url = URL.createObjectURL(new Blob([src], { type: 'text/javascript' }));
        const w = new Worker(url);
        const fail = () => { try { w.terminate(); } catch (_) {} URL.revokeObjectURL(url); resolve(local()); };
        const to = setTimeout(fail, 20000);
        w.onmessage = (e) => { clearTimeout(to); w.terminate(); URL.revokeObjectURL(url); resolve(e.data); };
        w.onerror = () => { clearTimeout(to); fail(); };
        w.postMessage({ N, fineK });
      } catch (_) { resolve(local()); }
    });
  }
  async function getModel() {
    if (model) return model;
    if (!building) building = (async () => {
      const N = liteOn ? 4600 : 6800, t0 = performance.now();
      const A = await buildAll(N, liteOn ? 1.5 : 2.4);   // músculos: + uma camada fina com 2,4× pontos (só para desenhar as fibras)
      const pele = A.pele;
      pele.reg = new Uint8Array(N);
      for (let i = 0; i < N; i++) pele.reg[i] = regionOf(pele.pos[i * 3], pele.pos[i * 3 + 1], pele.pos[i * 3 + 2]);
      pele.regions = REGIONS;
      Object.assign(A.musculos, { rimK: 0.3, texK: 0.9, ghost: 0.12, gain: 1.38, skinGhost: 0.25 });
      Object.assign(A.esqueleto, { rimK: 0.85, ghost: 0.34 });
      Object.assign(A.orgaos, { rimK: 0.75, texK: 0.3, ghost: 0.34 });
      model = { name: 'corpo', height: 1.75, width: 0.80, minY: 0, bpm: 70, N, regions: REGIONS, focusY: 1.2,
        order: ['pele', 'musculos', 'esqueleto', 'orgaos'],
        // o peito e a barriga sobem e descem (mais no tórax, na frente)
        breath: (x, y, z) => (y > 0.98 && y < 1.47 && Math.abs(x) < 0.21 && z > -0.03) ? Math.sin(Math.PI * (y - 0.98) / 0.49) : 0,
        // órgãos que se mexem: 1 = coração (bate), 2 e 3 = pulmões (enchem)
        groups: { 1: { c: [0.03, 1.285, 0.036], kind: 'beat', amp: 0.075 }, 2: { c: [-0.08, 1.32, 0.0], kind: 'breath', amp: 0.045 }, 3: { c: [0.084, 1.32, -0.008], kind: 'breath', amp: 0.045 } },
        layers: { pele, musculos: A.musculos, esqueleto: A.esqueleto, orgaos: A.orgaos }, palette: A.palette };
      vessels = HoloGeo.vessels();
      logLine('info', `holograma do corpo: 4 camadas × ${N.toLocaleString('pt-BR')} pontos` + (A.musculos.fine ? ` + ${(A.musculos.fine.pos.length / 3).toLocaleString('pt-BR')} fibras` : '') + ` montadas em ${Math.round(performance.now() - t0)} ms`);
      return model;
    })();
    return building;
  }

  // ---------------------------------------------------------------- cartão
  function cardW() {
    const c = document.getElementById('center').getBoundingClientRect();
    return c.width < 640 ? 0 : Math.round(Math.min(300, Math.max(250, c.width * 0.30)));
  }
  function makeCard(m) {
    card = document.createElement('div'); card.className = 'img-pop holo corpo-card';
    card.innerHTML = `
      <div class="pop-head"><span class="pop-id">▸ HOLOGRAMA // CORPO</span>
        <span style="display:flex;gap:8px;align-items:center"><span class="pop-lock">● AO VIVO</span><button class="pop-close" title="Fechar (Esc)">×</button></span></div>
      <div class="iss-top"><div class="iss-kicker cp-kicker">MODELO ANATÔMICO · 1,75 M</div>
        <div class="cp-vital"><span class="cp-heart">❤</span><div class="st-big"><span data-k="bpm">0</span><small>BPM</small></div><div class="cp-vlab">FREQUÊNCIA<br>CARDÍACA</div></div>
        <canvas class="cp-ecg"></canvas></div>
      <div class="cp-layers">${LAYERS.map((L, i) => `<button data-l="${L.k}" title="Camada ${i + 1}: ${L.n} (tecla ${i + 1})"><i>${i + 1}</i><b>${L.n.toUpperCase()}</b></button>`).join('')}
        <div class="cp-lbar"><span></span></div></div>
      <div class="iss-grid cp-grid"></div>
      <div class="iss-actions"><button class="cp-dive" title="Passa por todas as camadas, de fora para dentro">▼ MERGULHAR</button><button class="cp-xray" title="Mostra mais o que está atrás">◐ RAIO-X</button></div>
      <div class="iss-actions"><button class="cp-spin">⟲ GIRAR 360°</button><button class="cp-center">◎ CENTRALIZAR</button></div>
      <div class="cp-hint">clique numa parte para ver de pertinho · arraste para girar · roda do mouse aproxima · duplo clique centraliza</div>
      <div class="pop-foot"><span>HOLOGRAMA ATHENA</span><span>${m.N.toLocaleString('pt-BR')} PONTOS</span></div>`;
    const $ = (q) => card.querySelector(q);
    $('.pop-close').onclick = (e) => { e.stopPropagation(); close(); };
    $('.cp-spin').onclick = () => { spinOn = Holo3D.spin(); $('.cp-spin').classList.toggle('on', spinOn); };
    $('.cp-center').onclick = () => { Holo3D.reset(); spinOn = Holo3D.spin(false); $('.cp-spin').classList.remove('on'); };
    card.querySelectorAll('.cp-layers button').forEach(b => b.onclick = () => { stopTour(); goto(b.dataset.l); });
    $('.cp-dive').onclick = () => tour ? stopTour() : startTour();
    $('.cp-xray').onclick = () => { const g = Holo3D.xray(); $('.cp-xray').classList.toggle('on', g > 0.3); };
    card._onRemove = () => { card = null; if (Holo3D.active && Holo3D.phase !== 'exit') Holo3D.close(); };
    ecg = $('.cp-ecg'); ecgHist = [];
    popupLayer.appendChild(card);
    place();
  }
  function place() {
    if (!card) return;
    const c = document.getElementById('center').getBoundingClientRect(), w = cardW() || Math.min(280, c.width - 28);
    card.style.width = w + 'px'; card.style.left = (c.width - w - 14) + 'px'; card.style.top = '14px';
    card.style.maxHeight = (c.height - 28) + 'px';
  }
  function showCard() {
    if (!card) return;
    card.classList.add('show');
    const bpmEl = card.querySelector('[data-k="bpm"]'); if (bpmEl && model) bpmEl.textContent = String(model.bpm);
    paintLayer(Holo3D.layer || 'pele');
  }
  // cartão: camada ativa, dados da camada (contando) e a barrinha de profundidade
  let statTick = 0;
  function paintLayer(k) {
    if (!card) return;
    const info = layerInfo(k), idx = LAYERS.indexOf(info);
    card.querySelectorAll('.cp-layers button').forEach(b => b.classList.toggle('on', b.dataset.l === k));
    const bar = card.querySelector('.cp-lbar span'); if (bar) setBar(bar, (idx + 1) / LAYERS.length);
    card.querySelector('.cp-kicker').textContent = info.kicker;
    const grid = card.querySelector('.cp-grid');
    grid.innerHTML = info.stats.map(([lab, v, suf, pre]) => typeof v === 'number'
      ? `<div><b>${lab}</b><span data-n="${v}" data-s="${suf || ''}" data-p="${pre || ''}">0</span></div>` : `<div><b>${lab}</b><span class="txt">${v}</span></div>`).join('');
    grid.classList.remove('swap'); void grid.offsetWidth; grid.classList.add('swap');
    const t0 = performance.now(), my = ++statTick, els = [...grid.querySelectorAll('[data-n]')];
    const tick = () => {
      if (!card || my !== statTick) return;
      const u = Math.min(1, (performance.now() - t0) / 1100), e = 1 - Math.pow(1 - u, 3);
      els.forEach(el => {
        const n = +el.dataset.n, dec = n % 1 ? 1 : 0, v = u >= 1 ? n : n * e;
        el.textContent = v.toLocaleString('pt-BR', { minimumFractionDigits: dec, maximumFractionDigits: dec }) + (u >= 1 ? el.dataset.p : '') + el.dataset.s;
      });
      if (u < 1) requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
    const dv = card.querySelector('.cp-dive');
    if (dv) dv.textContent = tour ? '■ PARAR' : idx === LAYERS.length - 1 ? '▲ VOLTAR' : '▼ MERGULHAR';
    setTitle(k);
  }
  // troca de camada; passa pelas do meio ("passando as camadas")
  // troca de camada DIRETO para a escolhida (uma animação só); viaAll = passa por todas no caminho
  function goto(k, viaAll) {
    if (!Holo3D.active || !model || !model.layers[k]) return;
    if (Holo3D.phase === 'enter') { pendingLayer = k; return; }
    const ord = model.order, a = ord.indexOf(Holo3D.layer), b = ord.indexOf(k);
    if (a < 0 || b < 0 || a === b) return;
    clearTimeout(seq);
    const path = []; const st = b > a ? 1 : -1;
    if (!viaAll) path.push(k);
    else for (let i = a + st; ; i += st) { path.push(ord[i]); if (i === b) break; }
    const step = () => {
      const L = path.shift(); if (!L) return;
      if (Holo3D.setLayer(L)) { paintLayer(L); labelsAt = -1; logLine('info', 'holograma: camada ' + layerInfo(L).n.toLowerCase()); }
      if (path.length) seq = setTimeout(step, 1100);
    };
    step();
  }
  let pendingLayer = null, labelsAt = -1, labelsLayer = '';
  function startTour() {
    const ord = model.order, a = ord.indexOf(Holo3D.layer);
    if (a === ord.length - 1) { goto('pele'); return; }
    tour = { i: a };
    const next = () => {
      if (!tour || !Holo3D.active) return;
      tour.i++;
      if (tour.i >= ord.length) { stopTour(); return; }
      goto(ord[tour.i]);
      tour.t = setTimeout(next, tour.i === ord.length - 1 ? 0 : 3400);
      if (tour.i === ord.length - 1) setTimeout(stopTour, 200);
    };
    next();
    paintLayer(Holo3D.layer);
  }
  function stopTour() { if (tour) { clearTimeout(tour.t); tour = null; if (card) paintLayer(Holo3D.layer); } }

  // eletrocardiograma: P, QRS e T na fase do batimento (0 = R)
  function ecgAt(ph) {
    const g = (c, w, a) => a * Math.exp(-Math.pow((ph - c) / w, 2));
    return g(-0.16, 0.035, 0.12) + g(-0.025, 0.012, -0.14) + g(0, 0.012, 1) + g(0.03, 0.014, -0.28) + g(0.25, 0.06, 0.3);
  }
  function drawEcg(T, bpm) {
    if (!ecg || !ecg.isConnected) return;
    const w = ecg.clientWidth, h = ecg.clientHeight; if (!w || !h) return;
    const d = Math.min(2, window.devicePixelRatio || 1);
    if (ecg.width !== Math.round(w * d)) { ecg.width = Math.round(w * d); ecg.height = Math.round(h * d); }
    const c = ecg.getContext('2d'); c.setTransform(d, 0, 0, d, 0, 0); c.clearRect(0, 0, w, h);
    const span = 2.6, col = `rgb(${sphereRGB.r},${sphereRGB.g},${sphereRGB.b})`;
    // grade
    c.strokeStyle = col; c.globalAlpha = 0.09; c.lineWidth = 1; c.beginPath();
    for (let x = 0; x < w; x += 12) { c.moveTo(x + 0.5, 0); c.lineTo(x + 0.5, h); }
    for (let y = 0; y < h; y += 12) { c.moveTo(0, y + 0.5); c.lineTo(w, y + 0.5); }
    c.stroke();
    // traço: o mais recente na direita, com brilho
    const per = 60 / bpm;
    c.globalAlpha = 1; c.lineWidth = 1.6; c.shadowColor = col; c.shadowBlur = 6; c.strokeStyle = col; c.beginPath();
    for (let x = 0; x <= w; x += 1) {
      const t = T - span * (1 - x / w);
      let ph = (t % per) / per; if (ph > 0.5) ph -= 1;
      const y = h * 0.62 - ecgAt(ph) * h * 0.5;
      x ? c.lineTo(x, y) : c.moveTo(x, y);
    }
    c.stroke(); c.shadowBlur = 0;
    // ponto que escreve
    let ph = (T % per) / per; if (ph > 0.5) ph -= 1;
    c.fillStyle = '#fff'; c.beginPath(); c.arc(w - 1.5, h * 0.62 - ecgAt(ph) * h * 0.5, 2.2, 0, 6.2832); c.fill();
  }

  // ---------------------------------------------------------------- desenho por cima (coração, régua)
  function hook(where, ctx, o) {
    if (where !== 'front') return;
    const show = o.phase === 'idle' || o.phase === 'swap' ? 1 : o.phase === 'enter' ? Math.max(0, Math.min(1, (o.enterT - 2.0) / 0.8)) : 0;
    const rgb = `${sphereRGB.r},${sphereRGB.g},${sphereRGB.b}`;
    // coração: brilho vermelho batendo (aparece através do holograma)
    if (show > 0.01 && !sx) {          // (no modo sintomas o único brilho vermelho é o da dor)
      const q = o.proj(HEART[0], HEART[1], HEART[2]), R = 0.06 * o.S * (1 + o.beat * 0.22), hk = Holo3D.layer === 'orgaos' ? 0.55 : Holo3D.layer === 'pele' ? 1 : 0.8;
      const g = ctx.createRadialGradient(q[0], q[1], 0, q[0], q[1], R);
      g.addColorStop(0, `rgba(255,70,95,${(0.30 + 0.45 * o.beat) * show * o.W * hk})`); g.addColorStop(0.45, `rgba(255,40,80,${(0.10 + 0.18 * o.beat) * show * o.W * hk})`); g.addColorStop(1, 'rgba(255,40,80,0)');
      ctx.globalCompositeOperation = 'lighter'; ctx.fillStyle = g; ctx.beginPath(); ctx.arc(q[0], q[1], R, 0, 6.2832); ctx.fill();
      ctx.globalCompositeOperation = 'source-over';
    }
    // régua de altura ao lado (some no zoom de perto)
    if (show > 0.01 && !Holo3D.focused && !sx) {
      const y0 = o.proj(0, 0, 0)[1], y1 = o.proj(0, 1.75, 0)[1];   // proj devolve sempre o mesmo vetor: copia o número
      const X = Math.max(40, o.OX - 0.50 * o.S);
      if (y0 - y1 > 120) {
        ctx.save(); ctx.globalAlpha = 0.55 * show * o.W; ctx.strokeStyle = `rgb(${rgb})`; ctx.fillStyle = `rgb(${rgb})`; ctx.lineWidth = 1;
        ctx.beginPath(); ctx.moveTo(X + 0.5, y0); ctx.lineTo(X + 0.5, y1); ctx.stroke();
        ctx.font = "10px 'Share Tech Mono', monospace"; ctx.textAlign = 'right'; ctx.textBaseline = 'middle';
        for (let k = 0; k <= 35; k++) {
          const v = k * 0.05, y = y0 + (y1 - y0) * (v / 1.75), big = k % 5 === 0;
          ctx.beginPath(); ctx.moveTo(X, y + 0.5); ctx.lineTo(X + (big ? 9 : 4), y + 0.5); ctx.stroke();
          if (big && k > 0 && k < 35) ctx.fillText(v.toFixed(2).replace('.', ','), X - 4, y);
        }
        ctx.globalAlpha = 0.9 * show * o.W; ctx.font = "11px 'Share Tech Mono', monospace";
        ctx.fillText('1,75 M', X - 4, y1);
        ctx.restore();
      }
    }
    if (show > 0.01) { drawFlow(ctx, o); if (!sx) drawIntroLabels(ctx, o); drawPain(ctx, o); }
    // cartão: batimento ao vivo
    if (card && model) {
      drawEcg(o.T, model.bpm);
      const per = 60 / model.bpm, ph = (o.T % per) / per;
      const hb = card.querySelector('.cp-heart');
      if (hb) { const k = 1 + 0.28 * Math.exp(-Math.pow(ph / 0.06, 2)) + 0.15 * Math.exp(-Math.pow((ph - 0.16) / 0.06, 2)); hb.style.transform = `scale(${k.toFixed(3)})`; }
      if (o.phase === 'idle' && o.T - lastBeat > 0.5) {
        lastBeat = o.T;
        const el = card.querySelector('[data-k="bpm"]');
        if (el) el.textContent = String(model.bpm + Math.round(Math.sin(o.T * 0.37) * 2));
      }
    }
  }

  // ---------------------------------------------------------------- sangue correndo (camada dos órgãos)
  let flowW = 0, flowT = 0, flowPaths = null;
  function prepPaths() {
    const mk = (pl) => { const L = [0]; for (let i = 1; i < pl.length; i++) L.push(L[i - 1] + Math.hypot(pl[i][0] - pl[i - 1][0], pl[i][1] - pl[i - 1][1], pl[i][2] - pl[i - 1][2])); return { pl, L, len: L[L.length - 1] }; };
    flowPaths = { a: vessels.arteries.map(mk), v: vessels.veins.map(mk) };
  }
  function at(P, u, out) {   // ponto na fração u (0..1) do caminho
    const d = u * P.len; let i = 1; while (i < P.L.length - 1 && P.L[i] < d) i++;
    const t = (d - P.L[i - 1]) / ((P.L[i] - P.L[i - 1]) || 1), a = P.pl[i - 1], b = P.pl[i];
    out[0] = a[0] + (b[0] - a[0]) * t; out[1] = a[1] + (b[1] - a[1]) * t; out[2] = a[2] + (b[2] - a[2]) * t; return out;
  }
  function drawFlow(ctx, o) {
    const dt = Math.max(0, Math.min(0.1, o.T - flowT)); flowT = o.T;
    const fz = Holo3D.focused, vesselsFocus = focusBox && /artéria|veia/i.test(focusBox.querySelector('b').textContent);
    flowW += (((Holo3D.layer === 'orgaos' && o.phase === 'idle' && (!fz || vesselsFocus)) ? 1 : 0) - flowW) * Math.min(1, dt * 2.5);
    if (flowW < 0.02 || !vessels) return;
    if (!flowPaths) prepPaths();
    const p3 = [0, 0, 0], rK = Math.max(1.1, Math.min(2.4, o.S / 330));
    ctx.save(); ctx.globalCompositeOperation = 'lighter';
    // artérias: o sangue sai do coração e acelera a cada batida
    const push = o.T * 0.16 + (o.T * 0.0) , surge = o.beat * 0.02;
    [['a', '255,72,72', 0.16, 1], ['v', '96,140,255', 0.09, 0.8]].forEach(([k, rgb, spd, al]) => {
      ctx.fillStyle = `rgb(${rgb})`;
      flowPaths[k].forEach(P => {
        const n = Math.max(3, Math.round(P.len / 0.04));
        for (let j = 0; j < n; j++) {
          const u = ((j / n) + (o.T * spd + (k === 'a' ? surge : 0)) / P.len * 0.4) % 1;
          at(P, u, p3);
          const q = o.proj(p3[0], p3[1], p3[2]);
          const a = flowW * o.W * al * (0.55 + 0.45 * Math.sin(u * 40 - o.T * 6));
          ctx.globalAlpha = a * 0.22; ctx.beginPath(); ctx.arc(q[0], q[1], rK * 2.6, 0, 6.2832); ctx.fill();
          ctx.globalAlpha = a; ctx.beginPath(); ctx.arc(q[0], q[1], rK, 0, 6.2832); ctx.fill();
        }
      });
    });
    ctx.restore();
  }
  // ao chegar numa camada, os nomes principais aparecem por alguns segundos
  const INTRO = {
    musculos: [['Deltoide', 0.186, 1.39, 0.03], ['Peitoral maior', 0.08, 1.33, 0.09], ['Reto abdominal', -0.03, 1.10, 0.1], ['Bíceps', -0.21, 1.27, 0.04], ['Quadríceps', 0.11, 0.70, 0.06], ['Panturrilha', -0.1, 0.36, 0.0]],
    esqueleto: [['Crânio', 0.0, 1.66, 0.08], ['Costelas', -0.12, 1.30, 0.05], ['Coluna', 0.0, 1.10, -0.04], ['Pelve', 0.12, 0.99, 0.0], ['Fêmur', -0.12, 0.70, 0.0], ['Tíbia', 0.096, 0.30, 0.01]],
    orgaos: [['Cérebro', 0.0, 1.69, 0.05], ['Pulmões', -0.12, 1.36, 0.04], ['Coração', 0.05, 1.27, 0.07], ['Fígado', -0.1, 1.16, 0.07], ['Estômago', 0.08, 1.13, 0.07], ['Intestinos', 0.04, 1.0, 0.07], ['Bexiga', 0.0, 0.885, 0.06]],
  };
  function drawIntroLabels(ctx, o) {
    const L = Holo3D.layer, list = INTRO[L];
    if (!list || o.phase !== 'idle' || Holo3D.hover || Holo3D.focused) { if (Holo3D.hover || Holo3D.focused) labelsAt = -99; return; }
    if (labelsLayer !== L || labelsAt === -1) { labelsLayer = L; labelsAt = o.T; }
    const t = o.T - labelsAt; if (t > 5.2 || labelsAt < 0) return;
    const rgb = `${sphereRGB.r},${sphereRGB.g},${sphereRGB.b}`;
    ctx.save(); ctx.font = "600 12px 'Rajdhani', sans-serif"; ctx.textBaseline = 'middle';
    list.forEach(([name, x, y, z], k) => {
      const a = Math.min(1, Math.max(0, (t - k * 0.14) / 0.3)) * Math.min(1, Math.max(0, (5.2 - t) / 0.6)) * o.W;
      if (a <= 0.01) return;
      const cm = Holo3D.cam, zr = -(x - cm.fx) * Math.sin(cm.yaw) + (z - cm.fz) * Math.cos(cm.yaw);   // de frente para a câmera?
      const q = o.proj(x, y, z), X = q[0], Y = q[1], right = x >= 0, face = Math.min(1, Math.max(0, (zr + 0.005) / 0.035));
      if (face <= 0.01) return;                    // a parte foi para trás do corpo (girou): o nome some
      const ex = X + (right ? 1 : -1) * (0.13 * o.S + 18), w = ctx.measureText(name.toUpperCase()).width + 12;
      ctx.globalAlpha = a * face; ctx.strokeStyle = `rgb(${rgb})`; ctx.fillStyle = `rgb(${rgb})`; ctx.lineWidth = 1;
      ctx.beginPath(); ctx.arc(X, Y, 2.2, 0, 6.2832); ctx.fill();
      ctx.beginPath(); ctx.moveTo(X, Y); ctx.lineTo(ex, Y); ctx.stroke();
      const bx = right ? ex : ex - w;
      ctx.fillStyle = 'rgba(2,8,14,.8)'; ctx.fillRect(bx, Y - 9, w, 18);
      ctx.strokeRect(bx + 0.5, Y - 8.5, w - 1, 17);
      ctx.fillStyle = '#eaf6ff'; ctx.fillText(name.toUpperCase(), bx + 6, Y + 0.5);
    });
    ctx.restore();
  }

  // ---------------------------------------------------------------- abrir / fechar
  async function open(startLayer) {
    if (Holo3D.active && Holo3D.phase !== 'exit') { if (startLayer) goto(startLayer); else Holo3D.reset(); return; }
    if (Holo.active) Holo.stop(); clearPopups(); try { closeStrip(false); } catch (_) {}   // o corpo ocupa o centro: cartões ao vivo (ISS, céu, terremotos) não ficam por baixo dele
    setOrbStatus('Montando o holograma...', true);
    const m = await getModel();
    setOrbStatus('Pronta');
    makeCard(m);
    titleIn();
    Holo3D.hook(hook);
    spinOn = false; pendingLayer = startLayer && startLayer !== 'pele' ? startLayer : null; labelsAt = -1;
    Holo3D.palette(m.palette);
    Holo3D.open(m, {
      layer: 'pele', sideW: () => { const w = cardW(); return w ? w + 28 : 0; },
      onReady: () => {
        if (pendingLayer) { const k = pendingLayer; pendingLayer = null; setTimeout(() => goto(k), 450); }
        else if (pendingTour) { pendingTour = false; setTimeout(startTour, 700); }
        else if (pendingFocus) { const f = pendingFocus; pendingFocus = null; setTimeout(f, 400); }
      },
      onClose: () => { stopTour(); clearTimeout(seq); titleOut(); hideFocus(); endSymptom(); if (card) { const c = card; card = null; c._onRemove = null; removePopup(c); } },
      onClosed: () => { Holo3D.hook(null); },
      onSpin: (v) => { spinOn = v; if (card) card.querySelector('.cp-spin').classList.toggle('on', v); },
      onPick: (layerKey, regIdx) => {   // clicou numa parte: zoom nela (clicar de novo na mesma parte sai)
        const RG = model.layers[layerKey].regions || REGIONS, R = RG[regIdx]; if (!R) return;
        const cur = Holo3D.focused;
        if (cur && cur.length === 1 && cur[0] === regIdx) { Holo3D.unfocus(); hideFocus(); return; }
        stopTour(); focusNames(layerKey, [R.name]);
      },
      onUnfocus: () => hideFocus(),
      focusShift: () => focusBox ? (focusBox.offsetWidth || 300) * 0.55 : 0,
    });
    setTimeout(showCard, 1500);
    logLine('ok', 'holograma: corpo humano · arraste para girar, roda do mouse para aproximar, Esc fecha');
  }
  function close() { if (Holo3D.active) Holo3D.close(); }
  function titleIn() {
    titleOut(true);
    title = document.createElement('div'); title.id = 'h3d-title';
    title.innerHTML = '<small>🫀 HOLOGRAMA · ANATOMIA</small><b>Corpo humano</b><em class="h3d-depth"></em>';
    document.getElementById('center').appendChild(title);
    setTimeout(() => title && title.classList.add('show'), 900);
  }
  function setTitle(k) {
    if (!title) return;
    const info = layerInfo(k), i = LAYERS.indexOf(info);
    title.querySelector('small').textContent = i ? `🫀 CAMADA ${i + 1}/${LAYERS.length} · ${info.ic}` : '🫀 HOLOGRAMA · ANATOMIA';
    const b = title.querySelector('b'), txt = i ? info.n : 'Corpo humano';
    if (b.textContent !== txt) { b.classList.remove('flip'); void b.offsetWidth; b.textContent = txt; b.classList.add('flip'); }
    title.querySelector('.h3d-depth').innerHTML = LAYERS.map((L, j) => `<i class="${j <= i ? 'on' : ''}${j === i ? ' cur' : ''}"></i>`).join('');
  }
  function titleOut(now) { if (!title) return; const t = title; title = null; t.classList.remove('show'); setTimeout(() => t.remove(), now ? 0 : 500); }
  window.addEventListener('resize', place);
  function handle(b) {
    if (!b) return;
    if (b.action === 'open') open();
    else if (b.action === 'close') close();
    else if (b.action === 'layer') { if (Holo3D.active && Holo3D.phase !== 'exit') { stopTour(); goto(b.layer); } else open(b.layer); }
    else if (b.action === 'focus') {
      const go = () => focusNames(b.layer, b.names, b.label);
      if (Holo3D.active && Holo3D.phase !== 'exit') go();
      else { open(); pendingFocus = go; }
    }
    else if (b.action === 'dive') { if (Holo3D.active && Holo3D.phase !== 'exit') startTour(); else { open(); pendingTour = true; } }
    else if (b.action === 'symptom') {
      const go = () => symptom(b);
      if (Holo3D.active && Holo3D.phase !== 'exit') go();
      else { open(); pendingFocus = go; }
    }
  }
  let pendingTour = false, pendingFocus = null;
  // teclas 1–4 trocam de camada (fora dos campos de texto)
  window.addEventListener('keydown', (e) => {
    if (!Holo3D.active || !card || e.target.closest('input, textarea, select, [contenteditable]')) return;
    const k = { '1': 'pele', '2': 'musculos', '3': 'esqueleto', '4': 'orgaos' }[e.key];
    if (k) { stopTour(); goto(k); e.preventDefault(); }
  });
  // monta os pontos em segundo plano depois que a tela carregou: o holograma abre na hora
  setTimeout(() => { if (!model) getModel().catch(() => {}); }, 9000);
  return { open, close, handle, goto, focus: focusNames, symptom, tour: () => startTour(), get active() { return Holo3D.active; }, get sx() { return sx ? { stage: sx.stage, key: sx.b.key } : null; } };
})();

/* =====================================================================
   🐷 HOLOGRAMA DE QUALQUER COISA
   "holograma de um porco" → o servidor acha um modelo 3D de verdade (ou a IA esculpe),
   transforma em pontinhos e a esfera vira o objeto (mesmo motor do corpo: girar, zoom, partes).
   ===================================================================== */
const HoloThing = (function () {
  let job = null, pollT = 0, build = null, card = null, title = null, cur = null, look = 'real', spinOn = false, labelsAt = -1;
  const TIPO_IC = { animal: '🐾', objeto: '📦', veiculo: '🚗', planta: '🌿', comida: '🍽️', construcao: '🏛️', personagem: '🐉' };
  const SRC = { objaverse: 'OBJAVERSE', sketchfab: 'SKETCHFAB', ia: 'ESCULPIDO PELA IA' };
  const ANIMAL = ['animal', 'personagem'];
  try { look = localStorage.getItem('athena_holo_look') === 'holo' ? 'holo' : 'real'; } catch (_) {}

  // ---------------------------------------------------------------- montando (barra de progresso no palco)
  function buildBox(q) {
    if (!build) {
      build = document.createElement('div'); build.id = 'holo-build';
      build.innerHTML = '<div class="hb-k"><i></i><span class="hb-what"></span></div><div class="hb-stage"></div><div class="hb-bar"><span></span></div>';
      document.getElementById('center').appendChild(build);
      requestAnimationFrame(() => build && build.classList.add('show'));
    }
    build.classList.remove('err');
    build.querySelector('.hb-what').textContent = '🧊 HOLOGRAMA · ' + String(q || '').toUpperCase();
    return build;
  }
  function buildStage(t, pct) {
    if (!build) return;
    build.querySelector('.hb-stage').textContent = t;
    if (pct != null) setBar(build.querySelector('.hb-bar span'), Math.max(0.03, pct));
  }
  function buildDone(err) {
    if (!build) return;
    const b = build; build = null;
    if (err) { b.classList.add('err'); b.querySelector('.hb-stage').textContent = err; setTimeout(() => { b.classList.remove('show'); setTimeout(() => b.remove(), 500); }, 6500); }
    else { b.classList.remove('show'); setTimeout(() => b.remove(), 500); }
  }

  // ---------------------------------------------------------------- pedido → trabalho no servidor
  async function start(h) {
    if (!h) return;
    clearTimeout(pollT);
    let jid = h.job;
    if (!jid) {
      try { const r = await (await fetch('/api/holo/start', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ q: h.q, attempt: h.attempt || 0 }) })).json(); jid = r.job; }
      catch (e) { logLine('err', 'holograma: ' + e.message); return; }
    }
    job = { id: jid, q: h.q, attempt: h.attempt || 0, t0: performance.now() };
    if (Holo.active) Holo.stop();
    if (!Holo3D.active) clearPopups(true);       // um holograma já na tela fica até o próximo ficar pronto (aí um vira o outro)
    buildBox(h.q); buildStage('Entendendo o pedido…', 0.02);
    setOrbStatus('Montando o holograma...', true);
    if (card) card.classList.add('busy');
    poll(job);
  }
  async function poll(j) {
    if (j !== job) return;
    let d = null;
    try { d = await (await fetch('/api/holo/job/' + j.id)).json(); } catch (_) {}
    if (j !== job) return;
    if (d && !d.error && !d.done) { buildStage(d.stage, d.pct); pollT = setTimeout(() => poll(j), 320); return; }
    if (!d || d.error || !d.result) {
      const msg = (d && d.error) || 'Não consegui montar o holograma agora, Senhor.';
      setOrbStatus('Pronta'); buildDone(msg); logLine('err', 'holograma: ' + msg); if (card) card.classList.remove('busy'); job = null; return;
    }
    buildStage('Pintando os pontos…', 0.97);
    try {
      const raw = await (await fetch('/api/holo/model/' + d.result.key)).json();
      const m = await makeModel(raw, d.result);
      if (j !== job) return;
      d.result.q = d.result.q || j.q;
      buildDone(); setOrbStatus('Pronta');
      open(m, d.result);
      const secs = ((performance.now() - j.t0) / 1000).toFixed(1).replace('.', ',');
      logLine('ok', `holograma: ${d.result.nome} · ${SRC[(d.result.source || {}).src] || 'modelo 3D'} · ${m.N.toLocaleString('pt-BR')} pontos em ${secs}s`);
      (d.result.skipped || []).forEach(s => logLine('info', 'holograma: pulei um modelo (' + s + ')'));
    } catch (e) {
      console.error(e); setOrbStatus('Pronta'); buildDone('Não consegui desenhar o modelo: ' + e.message); logLine('err', 'holograma: ' + e.message);
    }
    job = null;
  }

  // ---------------------------------------------------------------- pontos + cores
  const b64 = (s, T) => { if (!s) return null; const bin = atob(s), u = new Uint8Array(bin.length); for (let i = 0; i < bin.length; i++) u[i] = bin.charCodeAt(i); return new T(u.buffer); };
  function loadImg(src) {
    return new Promise((ok) => { const im = new Image(); im.onload = () => ok(im); im.onerror = () => ok(null); im.src = src; });
  }
  async function makeModel(raw, res) {
    let N = raw.n;
    const pos0 = b64(raw.pos, Float32Array), nor8 = b64(raw.nor, Int8Array), rgb0 = b64(raw.rgb, Uint8Array), part0 = b64(raw.part, Int16Array);
    const uv = b64(raw.uv, Float32Array), tex = b64(raw.tex, Int16Array);
    // cor de cada ponto: textura (lida aqui no navegador) × cor do material
    const rgb = new Float32Array(N * 3);
    for (let i = 0; i < N * 3; i++) rgb[i] = rgb0[i] / 255;
    const T = [];
    if (uv && tex && raw.ntex) {
      const cv = document.createElement('canvas'), g = cv.getContext('2d', { willReadFrequently: true });
      for (let k = 0; k < raw.ntex; k++) {
        const im = await loadImg(`/api/holo/tex/${res.key}/${k}`);
        if (!im) { T.push(null); continue; }
        const w = Math.min(512, im.naturalWidth || 512), h = Math.min(512, im.naturalHeight || 512);
        cv.width = w; cv.height = h; g.clearRect(0, 0, w, h); g.drawImage(im, 0, 0, w, h);
        try { T.push({ w, h, d: g.getImageData(0, 0, w, h).data }); } catch (_) { T.push(null); }
      }
      texSample(rgb, uv, tex, T, N);
    }
    // modo leve: menos pontos (pula de forma espalhada)
    let keep = null;
    if (liteOn && N > 7000) { keep = []; const st = N / 7000; for (let f = 0; f < N; f += st) keep.push(f | 0); }
    const n = keep ? keep.length : N;
    const pos = new Float32Array(n * 3), nor = new Float32Array(n * 3), part = new Uint16Array(n), crgb = new Float32Array(n * 3);
    for (let j = 0; j < n; j++) {
      const i = keep ? keep[j] : j;
      for (let a = 0; a < 3; a++) { pos[j * 3 + a] = pos0[i * 3 + a]; nor[j * 3 + a] = nor8[i * 3 + a] / 127; crgb[j * 3 + a] = rgb[i * 3 + a]; }
      part[j] = part0[i];
    }
    N = n;
    const pal = quantize(crgb, N, 11);
    // partes com nome viram regiões (passar o mouse mostra o nome; clicar aproxima)
    const parts = raw.parts || [], named = parts.filter(p => p.name).length;
    const useReg = parts.length >= 2 && parts.length <= 400;
    const regions = useReg ? parts.map(p => ({ name: p.name || '', fact: '' })) : null;
    const dims = raw.dims || [raw.width, raw.height, raw.width];
    const m = {
      name: res.nome, N, height: raw.height * 1.06, width: Math.max(0.5, Math.hypot(dims[0], dims[2]) * 1.02), minY: 0,
      baseR: Math.max(0.22, Math.hypot(dims[0], dims[2]) * 0.5 * 0.92), raw, res, pal, named, parts, regions, texData: T, details: {},
      colReal: pal.idx, colHolo: new Uint8Array(N), keep, layerState: '', lpend: null, cutK: 0,
      layers: { pele: { pos, nor, col: look === 'holo' ? new Uint8Array(N) : pal.idx, reg: useReg ? part : null, regions, rimK: 0.85, ghost: 0.16 } },
      order: ['pele', 'estrutura', 'corte', 'explodir', 'dentro'],
      animal: ANIMAL.includes(res.tipo), anat: null, anatState: '', flip: false,
    };
    m.centers = partCenters(m, pos, nor, part, parts);
    m.layers.pele.cols = { real: pal.idx, holo: m.colHolo };
    m.layers.pele.part = part;
    if (useReg) m.layers.explodir = explodeLayer(m);
    return m;
  }
  function texSample(rgb, uv, tex, T, N) {
    for (let i = 0; i < N; i++) {
      const t = tex[i] >= 0 ? T[tex[i]] : null; if (!t) continue;
      let u = uv[i * 2], v = uv[i * 2 + 1]; u -= Math.floor(u); v -= Math.floor(v);
      const k = ((Math.min(t.h - 1, (v * t.h) | 0) * t.w) + Math.min(t.w - 1, (u * t.w) | 0)) * 4;
      rgb[i * 3] *= t.d[k] / 255; rgb[i * 3 + 1] *= t.d[k + 1] / 255; rgb[i * 3 + 2] *= t.d[k + 2] / 255;
    }
  }
  // k-means simples no RGB: até K cores, que o holograma deixa mais luminosas (no "lighter" o escuro some)
  function quantize(rgb, N, K) {
    const pick = [], step = Math.max(1, Math.floor(N / 2000));
    for (let i = 0; i < N; i += step) pick.push(i);
    const C = [[rgb[0], rgb[1], rgb[2]]];
    while (C.length < K) {          // começa pelas cores mais diferentes entre si
      let best = -1, bi = 0;
      for (const i of pick) { let dm = 9; for (const c of C) { const d = (rgb[i * 3] - c[0]) ** 2 + (rgb[i * 3 + 1] - c[1]) ** 2 + (rgb[i * 3 + 2] - c[2]) ** 2; if (d < dm) dm = d; } if (dm > best) { best = dm; bi = i; } }
      if (best < 0.004) break;
      C.push([rgb[bi * 3], rgb[bi * 3 + 1], rgb[bi * 3 + 2]]);
    }
    const idx = new Uint8Array(N), near = (i) => { let dm = 9, k = 0; for (let c = 0; c < C.length; c++) { const d = (rgb[i * 3] - C[c][0]) ** 2 + (rgb[i * 3 + 1] - C[c][1]) ** 2 + (rgb[i * 3 + 2] - C[c][2]) ** 2; if (d < dm) { dm = d; k = c; } } return k; };
    for (let it = 0; it < 6; it++) {
      const S = C.map(() => [0, 0, 0, 0]);
      for (const i of pick) { const k = near(i); S[k][0] += rgb[i * 3]; S[k][1] += rgb[i * 3 + 1]; S[k][2] += rgb[i * 3 + 2]; S[k][3]++; }
      S.forEach((s, k) => { if (s[3]) C[k] = [s[0] / s[3], s[1] / s[3], s[2] / s[3]]; });
    }
    for (let i = 0; i < N; i++) idx[i] = near(i) + 1;      // 0 = a cor do tema
    const cols = C.map(([r, g, b]) => holoTone(r, g, b));
    return { idx, cols, C };
  }
  function holoTone(r, g, b) {
    // em HSL: claridade mínima (os pontos somam luz, o preto sumiria), um pouco mais de saturação
    const mx = Math.max(r, g, b), mn = Math.min(r, g, b); let h = 0, s = 0, l = (mx + mn) / 2;
    if (mx !== mn) { const d = mx - mn; s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn);
      h = mx === r ? (g - b) / d + (g < b ? 6 : 0) : mx === g ? (b - r) / d + 2 : (r - g) / d + 4; h /= 6; }
    l = 0.40 + l * 0.42; s = Math.min(1, s * 1.15);
    const q = l < 0.5 ? l * (1 + s) : l + s - l * s, p = 2 * l - q;
    const f = (t) => { t = (t + 1) % 1; return t < 1 / 6 ? p + (q - p) * 6 * t : t < 0.5 ? q : t < 2 / 3 ? p + (q - p) * (2 / 3 - t) * 6 : p; };
    return [Math.round(f(h + 1 / 3) * 255), Math.round(f(h) * 255), Math.round(f(h - 1 / 3) * 255)];
  }
  // centro (e para onde aponta) de cada parte com nome: as etiquetas da chegada saem daí
  function partCenters(m, pos, nor, part, parts) {
    const acc = parts.map(() => [0, 0, 0, 0, 0, 0, 0]);
    for (let i = 0; i < m.N; i++) { const a = acc[part[i]]; if (!a) continue; a[0] += pos[i * 3]; a[1] += pos[i * 3 + 1]; a[2] += pos[i * 3 + 2]; a[3] += nor[i * 3]; a[4] += nor[i * 3 + 1]; a[5] += nor[i * 3 + 2]; a[6]++; }
    return acc.map((a, k) => a[6] ? { k, name: parts[k].name, n: a[6], c: [a[0] / a[6], a[1] / a[6], a[2] / a[6]] } : null).filter(Boolean);
  }

  // ---------------------------------------------------------------- abrir / fechar
  function open(m, res) {
    const fly = !!cur && Holo3D.active && Holo3D.phase === 'idle' && Holo3D.N === m.N;   // de um objeto para outro: as partículas voam
    if (Holo3D.active && !fly) Holo3D.close(true);      // (o corpo, ou no meio de uma animação: fecha antes)
    if (res && res.key) seen.add(res.key);             // depois do close: o modelo novo não entra na limpeza do anterior
    cur = m; spinOn = false; labelsAt = -1;
    makeCard(m, res); titleIn(m, res);
    Holo3D.palette(palOf(m));
    Holo3D[fly ? 'morph' : 'open'](m, {
      layer: 'pele', sideW: () => card ? card.offsetWidth + 28 : 0,
      onReady: () => { labelsAt = Holo3D.T; loadLayers(m); if (m.animal) setTimeout(() => cur === m && loadAnatomy(m), 900); },
      onLayer: (name) => { if (cur !== m) return; paintLayers(); const c = Holo3D.cam; c.zoomT = name === 'explodir' ? 0.8 : 1;
        c.fyT = name === 'explodir' && m.explodeFy != null ? m.explodeFy : (m.minY || 0) + m.height / 2; if (name === 'explodir') explodeAt = Holo3D.T;
        if (name === 'dentro') { dentroAt = Holo3D.T; c.zoomT = 1.08; } },
      onClose: () => { if (cur !== m) return; titleOut(); if (card) { const c = card; card = null; c._onRemove = null; removePopup(c); } cur = null; forgetSeen(); },
      onSpin: (v) => { spinOn = v; if (card) card.querySelector('.ht-spin').classList.toggle('on', v); },
      onPick: (L, reg) => {      // clicou numa parte: aproxima (clicar de novo, ou fora, volta)
        const f = Holo3D.focused;
        if (f && f.length === 1 && f[0] === reg) { Holo3D.unfocus(); paintAnat(-1); return; }
        if (Holo3D.layer === 'dentro') anatFocus(reg); else focusPart(reg);
      },
      onUnfocus: () => { paintParts(-1); paintAnat(-1); },
      // no zoom o cartão continua na tela: o objeto vai para o meio do espaço que sobra à esquerda dele
      focusShift: () => card ? -(card.offsetWidth + 28) / 2 : 0,
    });
    Holo3D.hook(hook);        // (depois do open: abrir fecha o holograma anterior, que solta o gancho dele)
    setTimeout(() => card && card.classList.add('show'), fly ? 500 : 1300);
  }
  function close() { if (Holo3D.active && cur) Holo3D.close(); }
  // fechou o holograma: os modelos baixados nesta visita saem do disco (abrir de novo baixa de novo)
  const seen = new Set();
  function forgetSeen() {
    const keys = [...seen]; seen.clear();
    if (!keys.length) return;
    // o que ainda estava sendo calculado (camadas, anatomia) termina depois: uma 2ª passada pega as sobras
    setTimeout(() => { if (!cur || !keys.includes(cur.res.key)) fetch('/api/holo/forget', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ keys: keys.filter(k => !seen.has(k)) }) }).catch(() => {}); }, 20000);
    fetch('/api/holo/forget', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ keys }) })
      .then(r => r.json()).then(d => { if (d.files) logLine('info', `holograma: apaguei ${keys.length === 1 ? 'o modelo baixado' : keys.length + ' modelos baixados'} (${(d.bytes / 1e6).toFixed(1).replace('.', ',')} MB liberados)`); })
      .catch(() => {});
  }
  function setLook(v) {
    look = v; try { localStorage.setItem('athena_holo_look', v); } catch (_) {}
    if (!cur) return;
    Object.values(cur.layers).forEach(L => { if (L.cols) L.col = v === 'holo' ? L.cols.holo : L.cols.real; });
    const L = cur.layers[Holo3D.layer];
    Holo3D.recolor(L && L.cols ? L.col : (v === 'holo' ? cur.colHolo : cur.colReal));
    Object.values(cur.details).forEach(d => { if (d) d.col = v === 'holo' ? d.holo : d.real; });
    if (cur.anat) Object.values(cur.anat.details).forEach(d => { if (d) d.col = v === 'holo' ? d.holo : d.real; });
    if (card) card.querySelector('.ht-look').innerHTML = v === 'holo' ? '🎨 CORES REAIS' : '◈ SÓ HOLOGRAMA';
  }

  /* ================= camadas (Fase 2): superfície · estrutura · corte · explodir ================= */
  const CUTC = [255, 214, 158];                 // o "material" do miolo cortado
  const LAYERS = ['pele', 'estrutura', 'corte', 'explodir', 'dentro'];
  let explodeAt = -1;
  function nearPal(m, r, g, b) {
    const C = m.pal.C; let dm = 9, k = 0;
    for (let c = 0; c < C.length; c++) { const e = (r - C[c][0]) ** 2 + (g - C[c][1]) ** 2 + (b - C[c][2]) ** 2; if (e < dm) { dm = e; k = c; } }
    return k + 1;
  }
  // as partes se afastam do centro (as de longe vão mais longe), como num manual de montagem
  function explodeLayer(m) {
    const P = m.layers.pele, N = m.N, part = P.part;
    let cx = 0, cy = 0, cz = 0;
    for (let i = 0; i < N; i++) { cx += P.pos[i * 3]; cy += P.pos[i * 3 + 1]; cz += P.pos[i * 3 + 2]; }
    cx /= N; cy /= N; cz /= N;
    const big = Math.max(...(m.raw.dims || [1, 1, 1]));
    const off = m.parts.map(() => [0, 0, 0]);
    m.centers.forEach(c => {
      const d = [c.c[0] - cx, c.c[1] - cy, c.c[2] - cz], L = Math.hypot(...d);
      if (L < big * 0.04) return;                                 // a peça do meio fica onde está
      const k = 0.55 + 0.12 * big / Math.max(L, 0.05);           // as perto do meio também se soltam um pouco
      off[c.k] = d.map(v => v * Math.min(k, 2.2));
    });
    const mo = Math.max(...off.map(o => Math.hypot(...o)), 1e-6), lim = big * 0.34;   // não espalha demais (cabe na tela)
    if (mo > lim) off.forEach(o => { for (let a = 0; a < 3; a++) o[a] *= lim / mo; });
    const pos = new Float32Array(N * 3);
    for (let i = 0; i < N; i++) { const o = off[part[i]] || [0, 0, 0]; pos[i * 3] = P.pos[i * 3] + o[0]; pos[i * 3 + 1] = Math.max(0, P.pos[i * 3 + 1] + o[1]); pos[i * 3 + 2] = P.pos[i * 3 + 2] + o[2]; }
    m.explodeCenters = m.centers.map(c => ({ ...c, c: [c.c[0] + off[c.k][0], c.c[1] + off[c.k][1], c.c[2] + off[c.k][2]] }));
    let y0 = 9, y1 = -9; for (let i = 0; i < N; i++) { const y = pos[i * 3 + 1]; if (y < y0) y0 = y; if (y > y1) y1 = y; }
    m.explodeFy = (y0 + y1) / 2;
    return { pos, nor: P.nor, col: P.col, cols: P.cols, reg: P.reg, regions: P.regions, rimK: 0.85, ghost: 0.16, skinGhost: 0 };
  }
  async function loadLayers(m) {
    if (m.layerState) return;
    m.layerState = 'loading'; paintLayers();
    try {
      const r = await fetch('/api/holo/layers/' + m.res.key);
      if (!r.ok) throw new Error('sem camadas');
      const raw = await r.json();
      if (cur !== m) return;
      // estrutura: linhas de luz (cores reais vindas da textura também)
      const E = raw.estrutura, sel = m.keep, n = m.N;
      const ep = b64(E.pos, Float32Array), en = b64(E.nor, Int8Array), ec = b64(E.rgb, Uint8Array), epart = b64(E.part, Int16Array);
      const rgb = new Float32Array(E.n * 3); for (let i = 0; i < E.n * 3; i++) rgb[i] = ec[i] / 255;
      if (E.uv && E.tex) texSample(rgb, b64(E.uv, Float32Array), b64(E.tex, Int16Array), m.texData, E.n);
      const pos = new Float32Array(n * 3), nor = new Float32Array(n * 3), real = new Uint8Array(n), reg = new Uint16Array(n);
      for (let j = 0; j < n; j++) {
        const i = sel ? sel[j] : j;
        for (let a = 0; a < 3; a++) { pos[j * 3 + a] = ep[i * 3 + a]; nor[j * 3 + a] = en[i * 3 + a] / 127; }
        real[j] = nearPal(m, rgb[i * 3], rgb[i * 3 + 1], rgb[i * 3 + 2]); reg[j] = epart[i];
      }
      const cols = { real, holo: new Uint8Array(n) };
      m.layers.estrutura = { pos, nor, cols, col: look === 'holo' ? cols.holo : cols.real, reg: m.layers.pele.reg ? reg : null, regions: m.regions, rimK: 0.55, ghost: 0.3, skinGhost: 0.5, gain: 1.15 };
      // corte: um quarto dos pontos vira a fatia; o resto é a superfície, que some do lado de lá do plano
      const C = raw.corte, ns = Math.ceil(n / 3), sec = new Uint32Array(ns), keepM = new Uint8Array(n);
      for (let j = 0; j < ns; j++) { sec[j] = Math.min(n - 1, j * 3); keepM[sec[j]] = 1; }
      m.cut = { ax: C.ax, vals: C.vals, raw: C.cuts, built: [], sec };
      const P = m.layers.pele;
      m.layers.corte = { pos: new Float32Array(P.pos), nor: new Float32Array(P.nor), cols: { real: new Uint8Array(P.cols.real), holo: new Uint8Array(n) },
        reg: P.reg ? new Uint16Array(P.reg) : null, regions: m.regions, flat: new Uint8Array(n), rimK: 0.85, ghost: 0.14, skinGhost: 0,
        clip: { ax: C.ax, v: 0, keep: keepM } };
      m.layers.corte.col = look === 'holo' ? m.layers.corte.cols.holo : m.layers.corte.cols.real;
      m.cutK = Math.floor(C.vals.length / 2);
      setCut(m, m.cutK, false);
      m.layerState = 'ok';
      logLine('ok', `holograma: camadas prontas (estrutura · ${C.vals.length} cortes${m.layers.explodir ? ' · explodir' : ''})`);
    } catch (e) {
      m.layerState = 'err';
      logLine('warn', 'holograma: camadas indisponíveis para este modelo (' + e.message + ')');
    }
    paintLayers();
    if (m.lpend && cur === m) { const l = m.lpend; m.lpend = null; setLayer(l); }
  }
  function cutData(m, k) {
    if (m.cut.built[k]) return m.cut.built[k];
    const R = m.cut.raw[k], n = R.n;
    const pos = b64(R.pos, Float32Array), n8 = b64(R.nor, Int8Array), c8 = b64(R.rgb, Uint8Array), fl = b64(R.flag, Uint8Array), part = b64(R.part, Int16Array);
    const rgb = new Float32Array(n * 3); for (let i = 0; i < n * 3; i++) rgb[i] = c8[i] / 255;
    if (R.uv && R.tex) texSample(rgb, b64(R.uv, Float32Array), b64(R.tex, Int16Array), m.texData, n);
    const real = new Uint8Array(n), cutIx = m.pal.cols.length + 1;
    for (let i = 0; i < n; i++) real[i] = fl[i] ? cutIx : nearPal(m, rgb[i * 3], rgb[i * 3 + 1], rgb[i * 3 + 2]);
    return (m.cut.built[k] = { n, pos, n8, fl, real, part });
  }
  function setCut(m, k, live = true) {
    const L = m.layers.corte; if (!L) return;
    k = Math.max(0, Math.min(m.cut.vals.length - 1, k | 0)); m.cutK = k;
    const D = cutData(m, k), sec = m.cut.sec, nreg = m.parts.length;
    for (let j = 0; j < sec.length; j++) {
      const i = sec[j], q = j % D.n;
      for (let a = 0; a < 3; a++) { L.pos[i * 3 + a] = D.pos[q * 3 + a]; L.nor[i * 3 + a] = D.n8[q * 3 + a] / 127; }
      L.cols.real[i] = D.real[q]; L.cols.holo[i] = 0; L.flat[i] = D.fl[q];
      if (L.reg) L.reg[i] = D.fl[q] ? nreg : D.part[q];               // o miolo não é "parte" nenhuma
    }
    L.clip.v = m.cut.vals[k] + 0.004;
    if (live && Holo3D.layer === 'corte') Holo3D.refresh(sec);
    if (card) { const c = card.querySelector('.ht-cut'); if (c) { c.querySelector('input').value = k; c.querySelector('b').textContent = Math.round(k / (m.cut.vals.length - 1) * 100) + '%'; } }
  }
  function setLayer(name) {
    const m = cur; if (!m || !LAYERS.includes(name)) return false;
    if (name === 'explodir' && !m.layers.explodir) { logLine('info', 'holograma: este modelo veio numa peça só (não dá para explodir)'); flashBtn(name); return false; }
    if (name === 'dentro' && !m.animal) name = 'corte';                       // objeto não tem órgãos: por dentro = o corte
    if (name === 'dentro' && !m.layers.dentro) {
      if (m.anatState === 'err') { flashBtn(name); return false; }
      m.lpend = name; loadAnatomy(m); paintLayers(); return false;
    }
    if (!m.layers[name]) { m.lpend = name; if (!m.layerState) loadLayers(m); paintLayers(); return false; }
    if (Holo3D.focused) Holo3D.unfocus();
    const ok = Holo3D.setLayer(name);
    if (!ok && Holo3D.phase !== 'idle') { m.lpend = name; setTimeout(() => { if (cur === m && m.lpend === name) { m.lpend = null; setLayer(name); } }, 700); }
    paintLayers(name);
    return ok;
  }
  function flashBtn(name) { const b = card && card.querySelector(`.ht-lrow button[data-l="${name}"]`); if (b) { b.classList.remove('nope'); void b.offsetWidth; b.classList.add('nope'); } }
  function paintLayers(target) {
    if (!card || !cur) return;
    const m = cur, now = target || Holo3D.layer || 'pele';
    card.querySelectorAll('.ht-lrow button').forEach(b => {
      const l = b.dataset.l;
      b.classList.toggle('on', l === now);
      b.classList.toggle('wait', ((l === 'estrutura' || l === 'corte') && m.layerState === 'loading' && m.lpend === l) || (l === 'dentro' && m.anatState === 'loading' && m.lpend === l));
      b.classList.toggle('off', (l === 'explodir' && !m.layers.explodir) || ((l === 'estrutura' || l === 'corte') && m.layerState === 'err') || (l === 'dentro' && m.anatState === 'err'));
    });
    const an = card.querySelector('.ht-anat'); if (an) an.classList.toggle('show', now === 'dentro' && !!m.anat);
    card.classList.toggle('in-dentro', now === 'dentro' && !!m.anat);
    const pp = card.querySelector('.ht-parts'); if (pp) pp.classList.toggle('hide', now === 'dentro');
    const c = card.querySelector('.ht-cut'); if (c) c.classList.toggle('show', now === 'corte' && !!m.cut);
    if (m.cut && c) { c.querySelector('input').max = m.cut.vals.length - 1; c.querySelector('input').value = m.cutK; c.querySelector('b').textContent = Math.round(m.cutK / (m.cut.vals.length - 1) * 100) + '%'; }
  }
  window.addEventListener('keydown', (e) => {
    if (!cur || !Holo3D.active || e.target.closest('input, textarea, select, [contenteditable]')) return;
    const l = { '1': 'pele', '2': 'estrutura', '3': 'corte', '4': 'explodir', '5': 'dentro' }[e.key];
    if (l) { setLayer(l); e.preventDefault(); }
    if (Holo3D.layer === 'corte' && cur.cut && (e.key === 'ArrowLeft' || e.key === 'ArrowRight')) { setCut(cur, cur.cutK + (e.key === 'ArrowRight' ? 1 : -1)); e.preventDefault(); }
  });

  /* ================= por dentro (Fase 3): esqueleto e órgãos dentro do bicho ================= */
  let dentroAt = -1;
  const palOf = (m) => m.pal.cols.concat([CUTC], m.anatCols || []);
  const short = (t) => { t = String(t || ''); if (t.length <= 58) return t; const c = t.slice(0, 57); return c.slice(0, Math.max(30, c.lastIndexOf(' '))) + '…'; };
  async function loadAnatomy(m, again) {
    if (m.anatState === 'loading' || (m.layers.dentro && !again)) return;
    m.anatState = 'loading'; paintLayers();
    try {
      const r = await fetch(`/api/holo/anatomy/${m.res.key}${m.flip ? '?flip=1' : ''}`);
      if (!r.ok) throw new Error(((await r.json().catch(() => ({}))).error) || 'sem anatomia');
      const raw = await r.json();
      if (cur !== m) return;
      buildAnat(m, raw);
      m.anatState = 'ok';
      if (!again) logLine('ok', `holograma: por dentro pronto · ${raw.parts.length} partes · ${raw.ia ? 'anatomia pela IA' : 'anatomia padrão de mamífero'}`);
      if (again) { if (Holo3D.layer === 'dentro') { Holo3D.reswap(); dentroAt = Holo3D.T; } else setLayer('dentro'); }
    } catch (e) {
      m.anatState = m.layers.dentro ? 'ok' : 'err';
      logLine('warn', 'holograma: não deu para montar o por dentro (' + e.message + ')');
    }
    paintLayers();
    if (m.lpend === 'dentro' && cur === m && m.layers.dentro) { m.lpend = null; setLayer('dentro'); }
  }
  function buildAnat(m, raw) {
    const n = m.N, sel = m.keep, parts = raw.parts || [];
    const ap = b64(raw.pos, Float32Array), an = b64(raw.nor, Int8Array), ac = b64(raw.rgb, Uint8Array), apart = b64(raw.part, Int16Array);
    const base = m.pal.cols.length + 2, cols = [], pidx = parts.map(() => -1), pcol = parts.map(() => [220, 220, 220]);
    const pos = new Float32Array(n * 3), nor = new Float32Array(n * 3), real = new Uint8Array(n), holo = new Uint8Array(n), reg = new Uint16Array(n), grp = new Uint8Array(n);
    // o coração bate e os pulmões (ou brânquias) enchem, como no corpo humano
    const gOf = parts.map(p => /cora[cç][aã]o/i.test(p.name) ? 1 : /pulm|br[aâ]nqui/i.test(p.name) ? 2 : 0);
    const acc = parts.map(() => [0, 0, 0, 0]), gacc = [null, [0, 0, 0, 0], [0, 0, 0, 0]];
    for (let j = 0; j < n; j++) {
      const i = sel ? sel[j] : j, p = Math.max(0, Math.min(parts.length - 1, apart[i]));
      if (pidx[p] < 0) { pidx[p] = cols.length; pcol[p] = [ac[i * 3], ac[i * 3 + 1], ac[i * 3 + 2]]; cols.push(holoTone(ac[i * 3] / 255, ac[i * 3 + 1] / 255, ac[i * 3 + 2] / 255)); }
      for (let a = 0; a < 3; a++) { pos[j * 3 + a] = ap[i * 3 + a]; nor[j * 3 + a] = an[i * 3 + a] / 127; }
      real[j] = base + pidx[p]; holo[j] = parts[p].kind === 'osso' ? 0 : real[j]; reg[j] = p; grp[j] = gOf[p];
      const A = acc[p]; A[0] += pos[j * 3]; A[1] += pos[j * 3 + 1]; A[2] += pos[j * 3 + 2]; A[3]++;
      if (gOf[p]) { const G = gacc[gOf[p]]; G[0] += pos[j * 3]; G[1] += pos[j * 3 + 1]; G[2] += pos[j * 3 + 2]; G[3]++; }
    }
    m.groups = [null, ...gacc.slice(1).map((G, k) => G[3] ? { kind: k ? 'breath' : 'beat', amp: k ? 0.07 : 0.11, c: [G[0] / G[3], G[1] / G[3], G[2] / G[3]] } : null)];
    m.bpm = raw.bpm || 80;
    m.anatCols = cols;
    Holo3D.palette(palOf(m));
    const regions = parts.map(p => ({ name: p.name, fact: short(p.fato) }));
    const L = { pos, nor, cols: { real, holo }, reg, regions, rimK: 0.45, ghost: 0.2, skinGhost: 1, gain: 1.2, grp };
    L.col = look === 'holo' ? holo : real;
    m.layers.dentro = L;
    const centers = acc.map((A, k) => A[3] ? { k, name: parts[k].name, kind: parts[k].kind, n: A[3], c: [A[0] / A[3], A[1] / A[3], A[2] / A[3]] } : null).filter(Boolean);
    m.anat = { parts, centers, pcol, cidx: pidx.map(x => base + Math.max(0, x)), details: {}, resumo: raw.resumo || '', bpm: raw.bpm || 0, ia: !!raw.ia };
    fillAnat(m);
  }
  function fillAnat(m) {
    if (!card || !m.anat) return;
    const A = m.anat, $ = (q) => card.querySelector(q);
    $('.ha-src').textContent = A.ia ? '🧠 ANATOMIA PELA IA' : '🧠 ANATOMIA DE MAMÍFERO (MODELO)';
    $('.ha-bpm').style.display = A.bpm ? '' : 'none';
    $('.ha-bpm b').textContent = A.bpm || '';
    if (A.bpm) $('.ha-bpm i').style.animationDuration = (60 / A.bpm).toFixed(2) + 's';
    $('.ha-sum').textContent = A.resumo;
    const chip = (c) => `<button data-k="${c.k}"><i style="background:rgb(${A.pcol[c.k].join(',')});color:rgb(${A.pcol[c.k].join(',')})"></i>${esc(c.name)}</button>`;
    $('.ha-bones').innerHTML = A.centers.filter(c => c.kind === 'osso').map(chip).join('');
    $('.ha-orgs').innerHTML = A.centers.filter(c => c.kind !== 'osso').map(chip).join('');
    card.querySelectorAll('.ht-anat .ht-chips button').forEach(b => b.onclick = () => {
      const k = +b.dataset.k, f = Holo3D.focused;
      if (Holo3D.layer === 'dentro' && f && f.length === 1 && f[0] === k) { Holo3D.unfocus(); paintAnat(-1); return; }
      anatFocus(k);
    });
    paintAnat(-1);
  }
  async function anatFocus(k) {
    const m = cur; if (!m || !m.anat) return;
    if (Holo3D.layer !== 'dentro') { setLayer('dentro'); setTimeout(() => { if (cur === m && Holo3D.layer === 'dentro') anatFocus(k); }, 1500); return; }
    dentroAt = -1;
    Holo3D.focusOn([k], { minR: focusR() * 0.75 }); paintAnat(k);
    // de pertinho: a parte é refeita com muitos pontos (o tubo do intestino, as costelas uma a uma…)
    const A = m.anat, key = k + (m.flip ? 'f' : '');
    let d = A.details[key];
    if (d === undefined) {
      A.details[key] = null;
      try {
        const r = await fetch(`/api/holo/anatomy/${m.res.key}/part/${k}${m.flip ? '?flip=1' : ''}`);
        if (r.ok) {
          const raw = await r.json(), n = raw.n, pos = b64(raw.pos, Float32Array), n8 = b64(raw.nor, Int8Array);
          const nor = new Float32Array(n * 3); for (let i = 0; i < n * 3; i++) nor[i] = n8[i] / 127;
          const ci = A.cidx[k], real = new Uint8Array(n).fill(ci), holo = new Uint8Array(n).fill(A.parts[k].kind === 'osso' ? 0 : ci);
          A.details[key] = { pos, nor, real, holo, hl: 0.002 };
        }
      } catch (_) {}
    }
    d = A.details[key];
    if (!d || cur !== m || m.anat !== A) return;
    const f = Holo3D.focused; if (!f || f[0] !== k || Holo3D.layer !== 'dentro') return;
    d.col = look === 'holo' ? d.holo : d.real;
    Holo3D.setDetail(d);
  }
  function paintAnat(k) {
    if (!card || !cur || !cur.anat) return;
    card.querySelectorAll('.ht-anat .ht-chips button').forEach(b => b.classList.toggle('on', +b.dataset.k === k));
    const f = card.querySelector('.ha-fact'), P = cur.anat.parts[k];
    f.classList.toggle('show', !!(P && P.fato));
    if (P) { f.querySelector('b').textContent = P.name; f.querySelector('span').textContent = P.fato || ''; }
  }
  function flipAnatomy(m) {
    if (!m.animal || m.anatState === 'loading') return;
    m.flip = !m.flip; loadAnatomy(m, true);
    logLine('info', 'holograma: virei o esqueleto e os órgãos (a cabeça agora fica do outro lado)');
  }

  // etiquetas com linha (chegada: as maiores por 5 s; explodido: todas as partes com nome)
  function drawLabels(ctx, o, list, alphaOf) {
    const rgb = `${sphereRGB.r},${sphereRGB.g},${sphereRGB.b}`, cm = Holo3D.cam;
    ctx.save(); ctx.font = "600 12px 'Rajdhani', sans-serif"; ctx.textBaseline = 'middle';
    const q0 = o.proj(cm.fx, cur.height / 2, cm.fz), cx = q0[0], placed = [];
    list.forEach((c, k) => {
      const a = alphaOf(k) * o.W;
      if (a <= 0.01) return;
      const zr = -(c.c[0] - cm.fx) * Math.sin(cm.yaw) + (c.c[2] - cm.fz) * Math.cos(cm.yaw);
      const q = o.proj(c.c[0], c.c[1], c.c[2]), X = q[0], right = X >= cx;
      let Y = q[1];
      const ex = X + (right ? 1 : -1) * (36 + (k % 5) * 6), w = ctx.measureText(c.name.toUpperCase()).width + 12;
      const maxX = o.CW - (card ? card.offsetWidth + 28 : 0) - 6;
      const bx = Math.max(6, Math.min(maxX - w, right ? ex + 10 : ex - 10 - w));
      let LY = Y;                                  // outra etiqueta no caminho? desce até achar espaço
      for (let g = 0; g < 10 && placed.some(r => bx < r[0] + r[2] + 4 && r[0] < bx + w + 4 && LY - 23 < r[1] + 20 && r[1] < LY - 3); g++) LY += 22;
      placed.push([bx, LY - 23, w]);
      ctx.globalAlpha = a * (zr > -0.2 ? 1 : 0.55); ctx.strokeStyle = `rgb(${rgb})`; ctx.fillStyle = `rgb(${rgb})`; ctx.lineWidth = 1;
      ctx.beginPath(); ctx.arc(X, Y, 2.2, 0, 6.2832); ctx.fill();
      ctx.beginPath(); ctx.moveTo(X, Y); ctx.lineTo(ex, LY - 14); ctx.lineTo(right ? bx : bx + w, LY - 14); ctx.stroke();
      ctx.fillStyle = 'rgba(2,8,14,.82)'; ctx.fillRect(bx, LY - 23, w, 18); ctx.strokeRect(bx + 0.5, LY - 22.5, w - 1, 17);
      ctx.fillStyle = '#eaf6ff'; ctx.fillText(c.name.toUpperCase(), bx + 6, LY - 13.5);
    });
    ctx.restore();
  }
  // o plano do corte: uma moldura de luz atravessando o objeto
  function drawCutPlane(ctx, o) {
    const m = cur, d = m.raw.dims || [1, 1, 1], ax = m.cut.ax, v = m.cut.vals[m.cutK], pad = 0.06;
    const ua = ax === 2 ? 0 : 2, hu = d[ua] / 2 + pad, h = d[1] + pad;
    const P = (u, y) => { const p = [0, y, 0]; p[ua] = u; p[ax] = v; const q = o.proj(p[0], p[1], p[2]); return [q[0], q[1]]; };   // (proj reaproveita o mesmo vetor: copia)
    const c = [P(-hu, -0.01), P(hu, -0.01), P(hu, h), P(-hu, h)];
    const rgb = `${sphereRGB.r},${sphereRGB.g},${sphereRGB.b}`, a = o.W * Math.min(1, (o.T - (m.cutT || 0)) * 3);
    ctx.save();
    ctx.globalAlpha = 0.05 * a; ctx.fillStyle = `rgb(${rgb})`;
    ctx.beginPath(); c.forEach((q, i) => i ? ctx.lineTo(q[0], q[1]) : ctx.moveTo(q[0], q[1])); ctx.closePath(); ctx.fill();
    ctx.globalAlpha = 0.55 * a; ctx.strokeStyle = `rgb(${rgb})`; ctx.lineWidth = 1; ctx.setLineDash([6, 5]); ctx.stroke(); ctx.setLineDash([]);
    ctx.lineWidth = 2; ctx.globalAlpha = 0.9 * a;
    for (const [i, j] of [[0, 1], [1, 2], [2, 3], [3, 0]]) {        // cantoneiras
      const A = c[i], B = c[j], L = Math.hypot(B[0] - A[0], B[1] - A[1]) || 1, k = Math.min(16, L / 4) / L;
      ctx.beginPath(); ctx.moveTo(A[0], A[1]); ctx.lineTo(A[0] + (B[0] - A[0]) * k, A[1] + (B[1] - A[1]) * k); ctx.stroke();
      ctx.beginPath(); ctx.moveTo(B[0], B[1]); ctx.lineTo(B[0] + (A[0] - B[0]) * k, B[1] + (A[1] - B[1]) * k); ctx.stroke();
    }
    ctx.font = "10px 'Share Tech Mono', monospace"; ctx.fillStyle = `rgb(${rgb})`; ctx.globalAlpha = 0.85 * a;
    ctx.fillText('CORTE ' + Math.round(m.cutK / (m.cut.vals.length - 1) * 100) + '%', c[3][0] + 6, c[3][1] - 6);
    ctx.restore();
  }

  function hook(where, ctx, o) {
    if (!cur || o.phase !== 'idle') return;
    const ly = Holo3D.layer;
    if (where === 'front' && ly === 'corte' && cur.cut) drawCutPlane(ctx, o);
    if (where !== 'front' || Holo3D.hover || Holo3D.focused) return;
    if (ly === 'explodir' && cur.explodeCenters) {
      const list = cur.explodeCenters.filter(c => c.name).sort((a, b) => b.n - a.n).slice(0, 12);
      drawLabels(ctx, o, list, (k) => Math.min(1, Math.max(0, (o.T - explodeAt - 0.2 - k * 0.08) / 0.3)));
      return;
    }
    if (ly === 'dentro' && cur.anat && dentroAt >= 0) {         // chegando por dentro: o nome dos órgãos principais
      const t = o.T - dentroAt; if (t > 6.5) { dentroAt = -1; return; }
      const list = cur.anat.centers.filter(c => c.kind === 'orgao').sort((a, b) => b.n - a.n).slice(0, 7);
      drawLabels(ctx, o, list, (k) => Math.min(1, Math.max(0, (t - 0.25 - k * 0.12) / 0.3)) * Math.min(1, Math.max(0, (6.5 - t) / 0.6)));
      return;
    }
    if (labelsAt < 0 || ly !== 'pele') return;
    const t = o.T - labelsAt; if (t > 5.6) { labelsAt = -1; return; }
    const list = cur.centers.filter(c => c.name).sort((a, b) => b.n - a.n).slice(0, 5);
    if (list.length < 2) return;
    drawLabels(ctx, o, list, (k) => Math.min(1, Math.max(0, (t - k * 0.16) / 0.3)) * Math.min(1, Math.max(0, (5.6 - t) / 0.6)));
  }
  // ---------------------------------------------------------------- cartão
  function makeCard(m, res) {
    if (card) { const c = card; card = null; c._onRemove = null; removePopup(c); }
    clearPopups(); try { closeStrip(false); } catch (_) {}   // pronto: cartões ao vivo que sobraram saem (antes ficavam por baixo do holograma)
    const src = res.source || {}, ic = TIPO_IC[res.tipo] || '🧊';
    const named = m.centers.filter(c => c.name).sort((a, b) => b.n - a.n);
    const dims = m.raw.dims || [1, 1, 1], prop = dims.map(v => (v / Math.max(...dims) * 100).toFixed(0)).join(' × ');
    card = document.createElement('div'); card.className = 'img-pop holo corpo-card thing-card';
    card.innerHTML = `
      <div class="pop-head"><span class="pop-id">▸ HOLOGRAMA // <span class="ht-id"></span></span>
        <span style="display:flex;gap:8px;align-items:center"><span class="pop-lock">● AO VIVO</span><button class="pop-close" title="Fechar (Esc)">×</button></span></div>
      <div class="iss-top"><div class="iss-kicker">${ic} ${SRC[src.src] || 'MODELO 3D'}${src.author ? ' · ' + esc(src.author).toUpperCase() : ''}</div>
        <div class="ht-name"></div><div class="ht-en"></div>
        <div class="ht-wiki"></div></div>
      <div class="iss-grid ht-grid">
        <div><b>PONTOS</b><span>${m.N.toLocaleString('pt-BR')}</span></div>
        <div><b>${m.raw.tris ? 'TRIÂNGULOS' : 'FORMAS'}</b><span>${m.raw.tris ? m.raw.tris.toLocaleString('pt-BR') : m.parts.length}</span></div>
        <div><b>PARTES</b><span>${m.parts.length}</span></div>
        <div style="grid-column: span 3"><b>PROPORÇÃO · COMPR. × ALT. × LARG.</b><span>${prop}</span></div></div>
      ${named.length ? `<div class="ht-parts"><div class="ht-ph">PARTES · clique para ver de perto</div><div class="ht-chips">${named.slice(0, 14).map(c => `<button data-k="${c.k}">${esc(c.name)}</button>`).join('')}</div></div>` : ''}
      <div class="ht-layers"><div class="ht-ph">CAMADAS · teclas 1–${m.animal ? 5 : 4}</div><div class="ht-lrow${m.animal ? ' five' : ''}">
        <button data-l="pele" title="Superfície (1)"><i>◉</i>SUPERFÍCIE</button><button data-l="estrutura" title="Estrutura em linhas de luz (2)"><i>⌗</i>ESTRUTURA</button>
        <button data-l="corte" title="Corte: por dentro (3) · setas ← → movem o corte"><i>◧</i>CORTE</button><button data-l="explodir" title="Partes separadas (4)"><i>✷</i>EXPLODIR</button>${m.animal ? '<button data-l="dentro" title="Esqueleto e órgãos (5)"><i>🫀</i>POR DENTRO · ESQUELETO E ÓRGÃOS</button>' : ''}</div>
        <div class="ht-cut"><span>◧ POSIÇÃO DO CORTE</span><input type="range" min="0" max="16" step="1" value="8"><b>50%</b></div>
        ${m.animal ? `<div class="ht-anat"><div class="ha-top"><span class="ha-src"></span><span class="ha-bpm"><i>♥</i><b>--</b> BPM</span></div>
          <div class="ha-sum"></div>
          <div class="ht-ph">ESQUELETO</div><div class="ht-chips ha-bones"></div>
          <div class="ht-ph">ÓRGÃOS · clique para ver de perto</div><div class="ht-chips ha-orgs"></div>
          <div class="ha-fact"><b></b><span></span></div>
          <button class="ha-flip" title="A cabeça ficou do lado errado? Vira o esqueleto e os órgãos">⇄ CABEÇA DO OUTRO LADO</button></div>` : ''}</div>
      <div class="iss-actions"><button class="ht-look">${look === 'holo' ? '🎨 CORES REAIS' : '◈ SÓ HOLOGRAMA'}</button><button class="ht-next" title="Procura outro modelo 3D (o último da lista é a versão esculpida pela IA)">↻ OUTRO MODELO</button></div>
      <div class="iss-actions"><button class="ht-spin">⟲ GIRAR 360°</button><button class="ht-center">◎ CENTRALIZAR</button><button class="ht-xray" title="Mostra mais o que está atrás">◐ RAIO-X</button></div>
      <div class="cp-hint">arraste para girar · roda do mouse aproxima · clique numa parte para ver de pertinho</div>
      <div class="pop-foot"><span class="ht-cred"></span><span>${m.N.toLocaleString('pt-BR')} PONTOS</span></div>`;
    const $ = (q) => card.querySelector(q);
    $('.ht-id').textContent = String(res.nome || '').toUpperCase();
    $('.ht-name').textContent = res.nome || '';
    $('.ht-en').textContent = res.en && fold(res.en) !== fold(res.nome || '') ? res.en : '';
    const w = res.wiki;
    if (w && w.text) { $('.ht-wiki').textContent = w.text; if (w.url) { const a = document.createElement('a'); a.href = w.url; a.target = '_blank'; a.rel = 'noopener'; a.textContent = ' Wikipédia ↗'; $('.ht-wiki').appendChild(a); } }
    else $('.ht-wiki').remove();
    const cred = $('.ht-cred');
    if (src.src === 'ia') cred.textContent = 'FORMAS SIMPLES · IA DA ATHENA';
    else { cred.textContent = (src.license || 'MODELO 3D').toUpperCase() + ' '; if (src.url) { const a = document.createElement('a'); a.href = src.url; a.target = '_blank'; a.rel = 'noopener'; a.textContent = 'ORIGINAL ↗'; cred.appendChild(a); } }
    $('.pop-close').onclick = (e) => { e.stopPropagation(); close(); };
    $('.ht-look').onclick = () => setLook(look === 'holo' ? 'real' : 'holo');
    $('.ht-next').onclick = () => { if (job) return; const r = cur && cur.res; if (r) start({ q: r.q || r.nome, attempt: (r.attempt || 0) + 1 }); };
    $('.ht-spin').onclick = () => { spinOn = Holo3D.spin(); $('.ht-spin').classList.toggle('on', spinOn); };
    $('.ht-center').onclick = () => { Holo3D.unfocus(); Holo3D.reset(); spinOn = Holo3D.spin(false); $('.ht-spin').classList.remove('on'); paintParts(-1); };
    $('.ht-xray').onclick = () => { const g = Holo3D.xray(); $('.ht-xray').classList.toggle('on', g > 0.3); };
    card.querySelectorAll('.ht-lrow button').forEach(b => b.onclick = () => setLayer(b.dataset.l));
    const cutIn = card.querySelector('.ht-cut input');
    cutIn.oninput = () => { if (cur && cur.cut) { cur.cutT = Holo3D.T; setCut(cur, +cutIn.value); } };
    setTimeout(() => paintLayers(), 0);
    if (m.animal) $('.ha-flip').onclick = () => flipAnatomy(m);
    card.querySelectorAll('.ht-parts .ht-chips button').forEach(b => b.onclick = () => {
      const k = +b.dataset.k, f = Holo3D.focused;
      if (f && f.length === 1 && f[0] === k) { Holo3D.unfocus(); paintParts(-1); return; }
      focusPart(k);
    });
    card._onRemove = () => { card = null; if (Holo3D.active && Holo3D.phase !== 'exit' && cur) Holo3D.close(); };
    popupLayer.appendChild(card);
    place();
  }
  const focusR = () => Math.max(0.26, ((cur && cur.height) || 1) * 0.3);   // de perto, mas com a vizinhança da parte na tela
  // de pertinho: a parte é remontada com muitos pontos (o servidor reamostra só ela, na mesma escala)
  async function focusPart(k) {
    const m = cur; if (!m) return;
    Holo3D.focusOn([k], { minR: focusR() }); paintParts(k);
    let d = m.details[k];
    if (d === undefined) {
      m.details[k] = null;
      try {
        const r = await fetch(`/api/holo/detail/${m.res.key}/${k}`);
        if (r.ok) {
          const raw = await r.json(), n = raw.n;
          const pos = b64(raw.pos, Float32Array), n8 = b64(raw.nor, Int8Array), c8 = b64(raw.rgb, Uint8Array);
          const nor = new Float32Array(n * 3), rgb = new Float32Array(n * 3);
          for (let i = 0; i < n * 3; i++) { nor[i] = n8[i] / 127; rgb[i] = c8[i] / 255; }
          if (raw.uv && raw.tex) texSample(rgb, b64(raw.uv, Float32Array), b64(raw.tex, Int16Array), m.texData, n);
          const C = m.pal.C, real = new Uint8Array(n);
          for (let i = 0; i < n; i++) { let dm = 9, kk = 0; for (let c = 0; c < C.length; c++) { const e = (rgb[i * 3] - C[c][0]) ** 2 + (rgb[i * 3 + 1] - C[c][1]) ** 2 + (rgb[i * 3 + 2] - C[c][2]) ** 2; if (e < dm) { dm = e; kk = c; } } real[i] = kk + 1; }
          d = m.details[k] = { pos, nor, real, holo: new Uint8Array(n), hl: 0.002 };
        }
      } catch (_) {}
    }
    d = m.details[k];
    if (!d || cur !== m) return;
    const f = Holo3D.focused; if (!f || f[0] !== k) return;     // (o Senhor já foi para outra parte)
    d.col = look === 'holo' ? d.holo : d.real;
    Holo3D.setDetail(d);
  }
  function paintParts(k) { if (card) card.querySelectorAll('.ht-parts .ht-chips button').forEach(b => b.classList.toggle('on', +b.dataset.k === k)); }
  function place() {
    if (!card) return;
    const c = document.getElementById('center').getBoundingClientRect(), w = Math.min(300, Math.max(250, c.width * 0.27));
    card.style.width = w + 'px'; card.style.left = (c.width - w - 14) + 'px'; card.style.top = '14px'; card.style.maxHeight = (c.height - 28) + 'px';
  }
  window.addEventListener('resize', place);
  function titleIn(m, res) {
    titleOut(true);
    title = document.createElement('div'); title.id = 'h3d-title'; title.className = 'ht-title';
    const src = res.source || {};
    title.innerHTML = `<small>${TIPO_IC[res.tipo] || '🧊'} HOLOGRAMA · ${SRC[src.src] || 'MODELO 3D'}</small><b></b>`;
    title.querySelector('b').textContent = res.nome || '';
    document.getElementById('center').appendChild(title);
    setTimeout(() => title && title.classList.add('show'), 900);
  }
  function titleOut(now) { if (!title) return; const t = title; title = null; t.classList.remove('show'); setTimeout(() => t.remove(), now ? 0 : 500); }
  function esc(s) { return String(s).replace(/[&<>"]/g, ch => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[ch])); }
  function fold(s) { return String(s).normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().trim(); }

  return {
    start, close,
    handle(h) { if (h && h.q) start(h); },
    get active() { return !!cur && Holo3D.active; }, get model() { return cur; }, get busy() { return !!job; },
    look: setLook,
    layer(name) { if (cur) setLayer(name); },
    get kind() { return cur && Holo3D.active ? (cur.animal ? 'animal' : 'objeto') : false; },
    flip() { if (cur && cur.animal) flipAnatomy(cur); },
    cut(k) { if (cur && cur.cut) setCut(cur, k); },
  };
})();
