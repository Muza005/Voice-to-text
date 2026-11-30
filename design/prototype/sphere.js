// Thinking Sphere, ported from DesignBookmark (design/motion/thinking-sphere.html).
// The drawing, springs, depth of field, hover push, drag spin and the "Ready." flight are the
// original code. Added for Voice to text: phases "thinking" (same motion as idle, only the
// colour comes from CSS) and "burst" (dots scatter outward and fade before the result appears).
// Usage: VTSphere.mount(canvas, { onTap }) -> { setPhase(p) }, p = idle | thinking | burst.
(function () {
  if (window.VTSphere) return;
  const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
  const lerp = (a, b, t) => a + (b - a) * t;
  const lvl = () => (window.MS ? window.MS.level : 3);
  const Sp = (x, k, c) => ({ x, v: 0, t: x, k, c });
  const st = (s, dt) => { s.v += (-s.k * (s.x - s.t) - s.c * s.v) * dt; s.x += s.v * dt; };

  function mount(cv, opts) {
    opts = opts || {};
    if (cv.__vt) return cv.__vt;
    const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
    const gl = cv.getContext('webgl2', { premultipliedAlpha: true, antialias: false });
    if (!gl) { cv.__vt = { setPhase() {} }; return cv.__vt; }

    const sh = (type, src) => { const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s); return s; };
    const prog = gl.createProgram();
    gl.attachShader(prog, sh(gl.VERTEX_SHADER, `#version 300 es
in vec4 a; in float b; uniform vec2 uRes; out float vA; out float vS;
void main(){ vec2 c = a.xy/uRes*2. - 1.; gl_Position = vec4(c.x, -c.y, 0., 1.); gl_PointSize = a.z; vA = a.w; vS = max(b, 1.8/a.z); }`));
    gl.attachShader(prog, sh(gl.FRAGMENT_SHADER, `#version 300 es
precision highp float; in float vA; in float vS; uniform vec3 uCol; out vec4 o;
void main(){ float r = length(gl_PointCoord - .5)*2.; float e = (1. - smoothstep(1. - vS, 1., r))*vA; o = vec4(uCol*e, e); }`));
    gl.linkProgram(prog);
    const uRes = gl.getUniformLocation(prog, 'uRes'), uCol = gl.getUniformLocation(prog, 'uCol');

    const N = 1600, STRIDE = 5, buf = new Float32Array(N * STRIDE);
    const vbo = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, vbo); gl.bufferData(gl.ARRAY_BUFFER, buf.byteLength, gl.DYNAMIC_DRAW);
    const vao = gl.createVertexArray(); gl.bindVertexArray(vao);
    const la = gl.getAttribLocation(prog, 'a'), lb = gl.getAttribLocation(prog, 'b');
    gl.enableVertexAttribArray(la); gl.vertexAttribPointer(la, 4, gl.FLOAT, false, STRIDE * 4, 0);
    gl.enableVertexAttribArray(lb); gl.vertexAttribPointer(lb, 1, gl.FLOAT, false, STRIDE * 4, 16);
    gl.bindVertexArray(null);

    const bx = new Float32Array(N), by = new Float32Array(N), bz = new Float32Array(N);
    const s = new Float32Array(N), v = new Float32Array(N), dl = new Float32Array(N), tx = new Float32Array(N), ty = new Float32Array(N);
    const jx = new Float32Array(N), jy = new Float32Array(N), sw = new Float32Array(N), bd = new Float32Array(N);
    const GA = Math.PI * (3 - Math.sqrt(5));
    for (let i = 0; i < N; i++) {
      const y = 1 - (i / (N - 1)) * 2, r = Math.sqrt(1 - y * y), th = GA * i;
      bx[i] = Math.cos(th) * r; by[i] = y; bz[i] = Math.sin(th) * r;
      jx[i] = (Math.random() - .5) * 70; jy[i] = 40 + Math.random() * 60; sw[i] = .7 + Math.random() * .6;
      bd[i] = 1.6 + Math.random() * 2.4;
    }
    // The surface noise is a product of sines of (fixed angle per dot + angle per frame). The fixed
    // halves are computed once here, so a frame needs no Math.sin per dot: sin(a+b) = sa*cb + ca*sb.
    const nS = new Float32Array(N * 8);
    for (let i = 0; i < N; i++) {
      const a1 = bx[i] * 2.3, a2 = by[i] * 2.9 + 1.3, a3 = bz[i] * 2.1 + .5, a4 = bx[i] * 5.1 + by[i] * 3.7, o = i * 8;
      nS[o] = Math.sin(a1); nS[o + 1] = Math.cos(a1); nS[o + 2] = Math.sin(a2); nS[o + 3] = Math.cos(a2);
      nS[o + 4] = Math.sin(a3); nS[o + 5] = Math.cos(a3); nS[o + 6] = Math.sin(a4); nS[o + 7] = Math.cos(a4);
    }

    let W = 0, H = 0, dpr = 1, minx = 0, maxx = 1;
    function targets() {
      if (!W) return;
      const o = document.createElement('canvas'); o.width = Math.ceil(W); o.height = Math.ceil(H);
      const x = o.getContext('2d');
      const TEXT = cv.getAttribute('data-text') || 'Ready.';
      const fs = +cv.getAttribute('data-fs') || Math.round(clamp(W * .19, 52, 70));
      x.fillStyle = 'white'; x.font = `600 ${fs}px Onest, Inter, system-ui, sans-serif`; x.textAlign = 'center'; x.textBaseline = 'middle';
      if ('letterSpacing' in x) x.letterSpacing = `${-fs * .036}px`;
      x.fillText(TEXT, W / 2, H / 2 + 2);
      const img = x.getImageData(0, 0, o.width, o.height).data; let list = [];
      for (let g = 1.2; g < 4; g += .08) {
        list = [];
        for (let y = 0; y < o.height; y += g) for (let xx = 0; xx < o.width; xx += g) { const k = ((y | 0) * o.width + (xx | 0)) * 4 + 3; if (img[k] > 140) list.push(xx, y); }
        if (list.length / 2 <= N) break;
      }
      const M = list.length / 2; if (!M) return;
      const idx = Array.from({ length: M }, (_, i) => i);
      for (let i = M - 1; i > 0; i--) { const j = (Math.random() * (i + 1)) | 0; [idx[i], idx[j]] = [idx[j], idx[i]]; }
      minx = 1e9; maxx = -1e9;
      for (let i = 0; i < N; i++) { const k = idx[i % M]; tx[i] = list[k * 2] - W / 2; ty[i] = list[k * 2 + 1] - H / 2; minx = Math.min(minx, tx[i]); maxx = Math.max(maxx, tx[i]); }
    }
    function resize() {
      const r = cv.getBoundingClientRect(); if (!r.width) return;
      W = r.width; H = r.height; dpr = Math.min(2, devicePixelRatio || 1);
      cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr);
      // the pane is still moving (smooth height): recompute the "Ready." dots once it settles
      clearTimeout(tT); tT = setTimeout(targets, minx === 0 && maxx === 1 ? 0 : 180);
    }
    let tT = 0;
    new ResizeObserver(resize).observe(cv); resize();
    if (document.fonts) document.fonts.ready.then(targets);

    let col = [1, 1, 1], tcol = null, colAt = -1;
    const readCol = () => { const m = getComputedStyle(cv).color.match(/[\d.]+/g); if (m) tcol = m.slice(0, 3).map(n => +n / 255); if (!colAt || colAt < 0) col = tcol.slice(); };

    let t = 0, mode = 0, modeAt = -10, yaw = 0, yawV = .38, drag = null, hoverOn = false, mx = 0, my = 0, userAt = -100;
    let phase = 'idle', speed = Sp(1, 60, 14), amp = Sp(1, 60, 14), burst = 0;
    const CX = Sp(0, 170, 26), CY = Sp(0, 170, 26), RR = Sp(0, 170, 26);
    const pitch = Sp(.32, 90, 14), hx = Sp(0, 120, 16), hy = Sp(0, 120, 16), hov = Sp(0, 200, 26);
    function setMode(m) {
      mode = m; modeAt = t; const span = Math.max(1, maxx - minx);
      for (let i = 0; i < N; i++) dl[i] = m ? t + .12 + (tx[i] - minx) / span * .85 + Math.random() * .16 : t + Math.random() * .42;
    }
    const touch = () => { userAt = t; };
    const local = e => { const b = cv.getBoundingClientRect(); return [(e.clientX - b.left) * W / b.width, (e.clientY - b.top) * H / b.height]; };
    cv.addEventListener('pointerdown', e => { touch(); cv.setPointerCapture(e.pointerId); const [x, y] = local(e); drag = { x0: x, y0: y, x, y, t, ms: performance.now(), moved: false, vx: 0 }; });
    cv.addEventListener('pointermove', e => {
      const [x, y] = local(e); mx = x; my = y;
      if (e.pointerType === 'mouse') hoverOn = true;
      if (!drag) return;
      const dx = x - drag.x, dy = y - drag.y, dt = Math.max(1 / 60, (performance.now() - drag.ms) / 1000);
      if (Math.hypot(x - drag.x0, y - drag.y0) > 6) drag.moved = true;
      if (drag.moved) { yaw += dx * .011; drag.vx = lerp(drag.vx, dx * .011 / dt, .5); yawV = clamp(drag.vx, -4, 4); pitch.t = clamp(pitch.t + dy * .006, -.6, 1.1); }
      drag.x = x; drag.y = y; drag.t = t; drag.ms = performance.now();
    });
    const end = () => {
      if (!drag) return;
      if (!drag.moved) { if (opts.onTap && phase === 'idle') { if (mode) setMode(0); opts.onTap(); } else if (phase === 'idle') setMode(mode ? 0 : 1); }
      else pitch.t = clamp(pitch.t, -.2, .8);
      drag = null; touch();
    };
    cv.addEventListener('pointerup', end); cv.addEventListener('pointercancel', end);
    cv.addEventListener('pointerleave', () => { hoverOn = false; });
    cv.addEventListener('keydown', e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); touch(); if (opts.onTap && phase === 'idle') opts.onTap(); else setMode(mode ? 0 : 1); } });

    let wasAuto = false, aStart = 0, ctl = null; // ctl: an outside script drives mode and centre (splash)
    function draw(dt) {
      if (!W) return;
      const idle = phase === 'idle';
      const auto = idle && !reduce && !ctl && t - userAt > 8;
      if (auto) {
        if (!wasAuto) { aStart = t; if (mode) setMode(0); }
        const p = (t - aStart) % 7.6;
        if (p > 3.2 && p < 5.6 && !mode) setMode(1);
        if ((p < 3.2 || p >= 5.6) && mode && t - modeAt > 1) setMode(0);
      }
      wasAuto = auto;
      if (!idle && mode) setMode(0);

      speed.t = 1; amp.t = 1; // processing changes colour only (user, 27 Nov)
      st(speed, dt); st(amp, dt);
      if (phase === 'burst') burst = Math.min(1, burst + dt / .75); else burst = Math.max(0, burst - dt / .4);

      const base = (reduce ? .06 : .38) * speed.x;
      if (!drag) { yawV += (base - yawV) * (1 - Math.exp(-dt * 1.4)); pitch.t += (.32 - pitch.t) * (1 - Math.exp(-dt * .8)); }
      yaw += yawV * dt;
      if (ctl && ctl.c) { CX.t = ctl.c[0]; CY.t = ctl.c[1]; RR.t = ctl.c[2]; }
      else { CX.t = W / 2; CY.t = H / 2; RR.t = Math.min(92, W * .24, H * .26); }
      if (!CX.on) { CX.x = CX.t; CY.x = CY.t; RR.x = RR.t; CX.on = 1; }
      st(CX, dt); st(CY, dt); st(RR, dt);
      const cx = CX.x, cy = CY.x, R = RR.x;
      hov.t = hoverOn && !drag ? 1 : 0; st(hov, dt);
      hx.t = hoverOn ? clamp((mx - cx) / W, -.5, .5) : 0; hy.t = hoverOn ? clamp((my - cy) / H, -.5, .5) : 0;
      st(hx, dt); st(hy, dt); st(pitch, dt);
      const ry = yaw + hx.x * .5, rx = pitch.x + hy.x * .4;
      const cyw = Math.cos(ry), syw = Math.sin(ry), cxp = Math.cos(rx), sxp = Math.sin(rx);
      const tsp = 1 + (speed.x - 1) * .45;
      const tt = reduce ? 0 : t * tsp, gb = reduce ? 0 : .025 * amp.x * Math.sin(t * 1.7 * tsp);
      const F = 520, zf = R * .75, k = 72, c = 11;
      const be = burst * burst * (3 - 2 * burst);
      let cnt = 0; const K = lvl() === 3 ? 1 : lvl() === 2 ? 2 : 3; // fewer dots on lighter levels
      const s1 = Math.sin(tt * .9), c1 = Math.cos(tt * .9), s2 = Math.sin(-tt * .7), c2 = Math.cos(-tt * .7);
      const s3 = Math.sin(tt * 1.1), c3 = Math.cos(tt * 1.1), s4 = Math.sin(-tt * 1.3), c4 = Math.cos(-tt * 1.3);
      for (let i = 0; i < N; i += K) {
        const px = bx[i], py = by[i], pz = bz[i], o = i * 8;
        const nz = (.1 * (nS[o] * c1 + nS[o + 1] * s1) * (nS[o + 2] * c2 + nS[o + 3] * s2) * (nS[o + 4] * c3 + nS[o + 5] * s3)
                 + .018 * (nS[o + 6] * c4 + nS[o + 7] * s4)) * amp.x;
        const r = R * (1 + nz + gb);
        let x = (px * cyw - pz * syw) * r, z = (px * syw + pz * cyw) * r, y = py * r;
        const y2 = y * cxp - z * sxp; z = y * sxp + z * cxp; y = y2;
        const sc = F / (F - z); let sx = cx + x * sc, sy = cy + y * sc;
        const front = clamp((z / R + 1) / 2, 0, 1);
        if (hov.x > .01) { const dx = sx - mx, dy = sy - my, d = Math.hypot(dx, dy) + .001; if (d < 64) { const f = (1 - d / 64) ** 2 * 18 * hov.x * (.3 + .7 * front) * (1 - s[i]); sx += dx / d * f; sy += dy / d * f; } }
        const blur = clamp(Math.abs(z - zf) / (R * 1.5), 0, 1);
        let size = (1.35 + .7 * front) * sc + blur * blur * 6.5;
        let al = (.16 + .84 * front) * (1 - blur * .45) / (1 + blur * blur * 2.2);
        let soft = blur;
        const tg = t >= dl[i] ? mode : 1 - mode;
        if (s[i] !== tg || v[i] !== 0) {
          const h = dt / 2;
          for (let n = 0; n < 2; n++) { v[i] += (-k * (s[i] - tg) - c * v[i]) * h; s[i] += v[i] * h; }
          if (Math.abs(s[i] - tg) < 1e-4 && Math.abs(v[i]) < 1e-3) { s[i] = tg; v[i] = 0; }
        }
        let X = sx, Y = sy; const u = clamp(s[i], 0, 1);
        if (s[i] > 0) {
          const ox = sx - cx, oy = sy - cy, ol = Math.hypot(ox, oy) + .001;
          const p1x = sx - oy / ol * 80 * sw[i], p1y = sy + ox / ol * 80 * sw[i] - 20;
          const TX = cx + tx[i], TY = cy + ty[i];
          const p2x = TX + jx[i], p2y = TY - jy[i];
          const e = 1 - u, b0 = e * e * e, b1 = 3 * e * e * u, b2 = 3 * e * u * u, b3 = u * u * u;
          X = b0 * sx + b1 * p1x + b2 * p2x + b3 * TX; Y = b0 * sy + b1 * p1y + b2 * p2y + b3 * TY;
          if (s[i] > 1) { const o = (s[i] - 1) * 1.2; X += (TX - p2x) * o; Y += (TY - p2y) * o; }
          const fly = Math.sin(u * Math.PI);
          size = lerp(size, 2.1, u) + fly * .6; al = lerp(al, 1, u); soft = lerp(soft, 0, Math.min(1, u * 1.6));
        }
        if (be > 0) {
          const ox = X - cx, oy = Y - cy;
          X = cx + ox * (1 + be * bd[i]) + jx[i] * be * .6; Y = cy + oy * (1 + be * bd[i]) - jy[i] * be * .3;
          al *= 1 - be; size *= 1 + be * .8; soft = lerp(soft, 1, be);
        }
        const q = (cnt++) * STRIDE; buf[q] = X * dpr; buf[q + 1] = Y * dpr; buf[q + 2] = size * dpr; buf[q + 3] = clamp(al, 0, 1); buf[q + 4] = soft * .85;
      }
      if (t - colAt > .1) { readCol(); colAt = t; }
      if (tcol) for (let j = 0; j < 3; j++) col[j] += (tcol[j] - col[j]) * (1 - Math.exp(-dt * 6));
      gl.viewport(0, 0, cv.width, cv.height); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT);
      gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
      gl.useProgram(prog); gl.bindVertexArray(vao); gl.bindBuffer(gl.ARRAY_BUFFER, vbo); gl.bufferSubData(gl.ARRAY_BUFFER, 0, buf, 0, cnt * STRIDE);
      gl.uniform2f(uRes, cv.width, cv.height); gl.uniform3f(uCol, col[0], col[1], col[2]);
      gl.drawArrays(gl.POINTS, 0, cnt);
    }

    let last = performance.now(), drawnStill = false, seen = true;
    if (window.IntersectionObserver) new IntersectionObserver((en) => { seen = en[en.length - 1].isIntersecting; }).observe(cv);
    addEventListener('vt-motion', () => { drawnStill = false; });
    new ResizeObserver(() => { drawnStill = false; }).observe(cv);
    function loop(now) {
      if (!cv.isConnected) return;
      requestAnimationFrame(loop);
      // hidden (the result text replaced it) or the window is in the tray: draw nothing
      if (document.hidden || !cv.offsetParent || !cv.offsetWidth || !seen) { last = now; return; }
      const L = lvl();
      // level 0 shows one still frame, level 1 redraws 15 times a second
      if ((L === 0 && drawnStill) || (L === 1 && now - last < 66) || (L === 2 && now - last < 32)) return;
      let dt = Math.min((now - last) / 1000, L === 1 ? .1 : L === 2 ? .05 : 1 / 30); last = now;
      if (L === 0) { dt = 0; drawnStill = true; } else drawnStill = false;
      t += dt; draw(dt);
    }
    requestAnimationFrame(loop);

    const api = {
      setPhase(p) {
        if (p === phase) return;
        if (p === 'idle') { burst = 0; userAt = t; }
        phase = p;
      },
      get phase() { return phase; },
      // driven from outside (the launch screen)
      control(on) { ctl = on ? (ctl || {}) : null; },
      setMode(m) { setMode(m); },
      moveTo(x, y, r, k, c) { ctl = ctl || {}; ctl.c = [x, y, r]; if (k) { CX.k = CY.k = RR.k = k; CX.c = CY.c = RR.c = c; } },
      jump(x, y, r) { CX.x = CX.t = x; CY.x = CY.t = y; RR.x = RR.t = r; CX.v = CY.v = RR.v = 0; CX.on = 1; ctl = ctl || {}; ctl.c = [x, y, r]; },
      get progress() { let a = 0; for (let i = 0; i < N; i++) a += clamp(s[i], 0, 1); return a / N; },
      snapshot() { return { t, yaw, yawV, pitch: pitch.x }; },
      adopt(o) { t = o.t; yaw = o.yaw; yawV = o.yawV; pitch.x = pitch.t = o.pitch; userAt = t; },
      get size() { return [W, H]; }
    };
    cv.__vt = api;
    return api;
  }

  // Launch screen. The big sphere spins in the middle of the window, turns into the app name,
  // then, while it is turning back into a sphere, flies to the result pane, shrinks and lands exactly
  // on the pane's own sphere. hooks.landed() lets the screen fade its parts in; hooks.done() comes once
  // the pane's sphere has taken over (same time, spin and tilt, so the hand-over cannot be seen).
  function splash(ov, tg, hooks) {
    const a = mount(ov, {}), b = mount(tg, {});
    let alive = true; const T = [];
    const at = (sec, fn) => T.push(setTimeout(() => { if (alive && ov.isConnected) fn(); }, sec * 1000));
    if (lvl() < 2) { requestAnimationFrame(() => { hooks.landed && hooks.landed(); requestAnimationFrame(() => hooks.done && hooks.done()); }); return { stop() {} }; }
    const start = () => {
      const [W, H] = a.size; if (!W) { requestAnimationFrame(start); return; }
      const big = Math.min(150, W * .13, H * .2);
      a.control(true); a.jump(W / 2, H / 2, 0);
      // the window itself is still settling for the first ~0.4 s: start the sphere after that
      at(.45, () => a.moveTo(W / 2, H / 2, big, 90, 15));
      at(2.7, () => a.setMode(1));
      at(5.0, () => a.setMode(0));
      at(5.25, () => {
        const o = ov.getBoundingClientRect(), g = tg.getBoundingClientRect(), sx = W / o.width;
        const tx = (g.left - o.left + g.width / 2) * sx, ty = (g.top - o.top + g.height / 2) * sx;
        const [tw, th] = b.size, tr = Math.min(92, tw * .24, th * .26);
        a.moveTo(tx, ty, tr, 34, 11.5);   // soft spring: lands in about 1.3 s with no overshoot you can see
        const land = () => {
          if (!alive) return;
          const near = a.progress < .01;
          if (near) { hooks.landed && hooks.landed(); at(1.1, () => { b.adopt(a.snapshot()); requestAnimationFrame(() => { alive = false; hooks.done && hooks.done(); }); }); }
          else requestAnimationFrame(land);
        };
        at(1.3, land);
      });
    };
    start();
    return { stop() { alive = false; T.forEach(clearTimeout); } };
  }

  // Mount every sphere canvas on the page (including later renders).
  function scan() {
    document.querySelectorAll('canvas[data-vt-sphere]').forEach((cv) => {
      if (!cv.__vt) mount(cv, { onTap: () => { const b = document.querySelector('[data-vt-run]'); if (b) b.click(); } });
      const want = cv.getAttribute('data-phase') || 'idle';
      cv.__vt.setPhase(want);
    });
  }
  new MutationObserver(scan).observe(document.documentElement, { subtree: true, childList: true, attributes: true, attributeFilter: ['data-phase'] });
  document.addEventListener('DOMContentLoaded', scan);
  window.VTSphere = { mount, scan, splash };
})();
