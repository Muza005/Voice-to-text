// Voice to text: motion kit.
// The spring engine and every component below are ported from the DesignBookmark motion files
// in design/motion (same springs, timings and drawing). What changed: the demo autoplay loops are
// gone, the components are driven by the design's own state through attributes (aria-expanded,
// aria-checked, data-v ...) and they read colours from --ms-* variables set by each screen.
// When a component finishes an action (hold confirmed, toast swiped away, file recognised)
// it clicks its [data-ms-done] child, which carries the screen's own handler.
(function () {
  if (window.MS) return;

  // ---------- spring engine (motion/*.html, "Tiny spring engine shared by every component") ----------
  const Motion = (() => {
    const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
    const S = (x, k = 400, c = 30) => ({ x, v: 0, t: x, k, c });
    const tune = (s, k, c) => { s.k = k; s.c = reduce ? 2 * Math.sqrt(k) : c; };
    // Animation level (Settings > Анимации): 0 off, 1 partial, 2 smooth, 3 most smooth.
    // 0: every spring jumps to its value. 1: springs are critically damped, so nothing overshoots.
    let L = 3, moving = false, awake = performance.now(), held = 0;
    const step = (s, dt) => {
      if (L === 0) { s.x = s.t; s.v = 0; return; }
      const c = L === 1 ? Math.max(s.c, 2 * Math.sqrt(s.k)) : s.c;
      const a = -s.k * (s.x - s.t) - c * s.v; s.v += a * dt; s.x += s.v * dt;
      if (!moving && (Math.abs(s.v) > 1e-3 || Math.abs(s.x - s.t) > 1e-3)) moving = true;
    };
    const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
    const timers = [];
    const after = (sec, fn) => { const t = { t: sec, fn }; timers.push(t); return t; };
    const cancel = t => { const i = timers.indexOf(t); if (i > -1) timers.splice(i, 1); };
    const comps = [];
    let last = performance.now();
    function loop(now) {
      const dt = Math.min((now - last) / 1000, 1 / 30); last = now;
      for (let i = timers.length - 1; i >= 0; i--) {
        if ((timers[i].t -= dt) <= 0) { const f = timers.splice(i, 1)[0].fn; try { f(); } catch (e) { console.error(e); } }
      }
      for (let i = comps.length - 1; i >= 0; i--) if (comps[i].el && !comps[i].el.isConnected) comps.splice(i, 1);
      // Sleep: nothing moved last frame, no timer is waiting, nobody touched the page lately and no
      // component is busy (an icon tween, dust, a held button). Then the loop does no work at all.
      const wasMoving = moving; moving = false;
      if (wasMoving || timers.length || held || now - awake < 1500 || comps.some(c => c.busy && c.busy())) {
        const sub = 4;
        for (let k = 0; k < sub; k++) comps.forEach(c => c.frame(dt / sub));
        comps.forEach(c => { try { c.render(); } catch (e) { console.error(e); } });
      }
      requestAnimationFrame(loop);
    }
    requestAnimationFrame(loop);
    const wake = () => { awake = performance.now(); };
    ['pointerdown', 'pointermove', 'keydown', 'wheel', 'focusin', 'dragover'].forEach(e => addEventListener(e, wake, { capture: true, passive: true }));
    addEventListener('pointerdown', () => { held++; }, true); addEventListener('pointerup', () => { held = Math.max(0, held - 1); }, true); addEventListener('pointercancel', () => { held = 0; }, true);
    return { S, tune, step, clamp, after, cancel, reduce, wake, register: c => { comps.push(c); wake(); },
      get level() { return L; }, set level(v) { L = v; wake(); } };
  })();
  const { S, tune, step, clamp, after, cancel } = Motion;
  const css = (id, text) => { if (document.getElementById(id)) return; const s = document.createElement('style'); s.id = id; s.textContent = text; document.head.appendChild(s); };
  const h = (html) => { const t = document.createElement('template'); t.innerHTML = html.trim(); return t.content.firstElementChild; };
  const done = (el) => { const d = el.querySelector('[data-ms-done]'); if (d) d.click(); };
  const CHECK = 'M5 12.5l4.5 4.5L19 7.5';
  const v = (el, name, fb) => (getComputedStyle(el).getPropertyValue(name).trim() || fb);

  // Base tokens (motion tokens.css, dark). Screens override them on their root.
  css('ms-tokens', `:root{--ms-surface:#262626;--ms-fill-1:rgba(255,255,255,.05);--ms-fill-2:rgba(255,255,255,.09);--ms-fill-3:rgba(255,255,255,.14);
--ms-text:#fff;--ms-text-2:rgba(255,255,255,.78);--ms-muted:#9a9a9a;--ms-muted-2:#828282;--ms-green:#34d17a;--ms-green-text:#3ce085;--ms-on-green:#04140a;
--ms-orange:#ff9f0a;--ms-red:#ff5a5f;--ms-on-green:#ffffff;--ms-inverse:#fff;--ms-on-inverse:#000;--ms-blue:#3ec9ff;--ms-purple:#c69bff}`);

  const kinds = [];
  const def = (sel, mount) => kinds.push({ sel, mount });

  // ================= Toggle Switch =================
  css('ms-toggle', `[data-ms-toggle]{position:relative;width:52px;height:32px;flex:none;border:0;border-radius:16px;background:var(--ms-fill-3);cursor:pointer;padding:0}
[data-ms-toggle]>i{position:absolute;left:3px;top:3px;height:26px;width:26px;border-radius:13px;background:#fff;will-change:transform,width}`);
  def('[data-ms-toggle]', el => {
    const k = document.createElement('i'); el.appendChild(k);
    const s = { p: S(0, 320, 18), w: S(0, 300, 20), on: null };
    const update = () => {
      const on = el.getAttribute('aria-checked') === 'true';
      if (on === s.on) return;
      const first = s.on === null; s.on = on;
      s.p.t = on ? 1 : 0;
      if (first) s.p.x = s.p.t; else { s.w.t = 0; s.w.v = 60; }
    };
    update();
    Motion.register({ el, frame(dt) { step(s.p, dt); step(s.w, dt); }, render() {
      const grow = clamp(s.w.x, 0, 1) * 10, x = s.p.x * 20;
      k.style.width = (26 + grow).toFixed(2) + 'px';
      k.style.transform = `translateX(${(s.on ? x - grow * clamp(s.p.x, 0, 1) : x).toFixed(2)}px)`;
      el.style.background = `color-mix(in srgb, var(--ms-green) ${(clamp(s.p.x, 0, 1) * 100).toFixed(1)}%, var(--ms-fill-3))`;
    } });
    return { update };
  });

  // ================= Tab Pill =================
  // container [data-ms-tabs] (position:relative) with a [data-ms-pill] and buttons marked aria-pressed / aria-selected
  def('[data-ms-tabs]', el => {
    const pill = el.querySelector('[data-ms-pill]');
    const A = S(0), B = S(0), T = S(0), H = S(0);
    let cur = -1, snap = true;
    const tabs = () => [...el.querySelectorAll('button')];
    const update = () => {
      const ts = tabs(); const i = ts.findIndex(b => b.getAttribute('aria-pressed') === 'true' || b.getAttribute('aria-selected') === 'true');
      if (i < 0) return;
      const b = ts[i]; const dir = i > cur ? 1 : -1;
      if (i === cur && !snap && Math.abs(A.t - b.offsetLeft) < 1) return;
      cur = i; A.t = b.offsetLeft; B.t = b.offsetLeft + b.offsetWidth; T.t = b.offsetTop; H.t = b.offsetHeight;
      const sp = (el.getAttribute('data-springs') || '620 40 170 19').split(/[\s,]+/).map(Number);
      if (dir > 0) { tune(B, sp[0], sp[1]); tune(A, sp[2], sp[3]); } else { tune(A, sp[0], sp[1]); tune(B, sp[2], sp[3]); }
      if (snap || !b.offsetWidth) { A.x = A.t; B.x = B.t; snap = !b.offsetWidth; }
      T.x = T.t; H.x = H.t;
    };
    new ResizeObserver(() => { snap = true; cur = -1; update(); }).observe(el);
    update();
    Motion.register({ el, frame(dt) { step(A, dt); step(B, dt); }, render() {
      pill.style.transform = `translate(${A.x.toFixed(2)}px,${T.x.toFixed(2)}px)`;
      pill.style.width = Math.max(0, B.x - A.x).toFixed(2) + 'px';
      pill.style.height = H.x.toFixed(2) + 'px';
    } });
    return { update };
  });

  // ================= Segmented Control =================
  def('[data-ms-seg]', el => {
    const hl = el.querySelector('[data-ms-hl]');
    const X = S(0, 300, 20); let cur = -1, init = true;
    const btns = () => [...el.querySelectorAll('button')];
    const update = () => { const i = btns().findIndex(b => b.getAttribute('aria-pressed') === 'true' || b.getAttribute('aria-selected') === 'true'); if (i > -1) cur = i; };
    update();
    Motion.register({ el, frame(dt) {
      const b = btns()[cur]; if (!b) return;
      X.t = b.offsetLeft; if (init && b.offsetWidth) { X.x = X.t; init = false; }
      step(X, dt);
    }, render() {
      const b = btns()[cur]; if (!b) return;
      const sp = clamp(Math.abs(X.v) / 1400, 0, .22);
      hl.style.width = b.offsetWidth + 'px'; hl.style.height = b.offsetHeight + 'px'; hl.style.top = b.offsetTop + 'px';
      hl.style.transform = `translateX(${X.x.toFixed(2)}px) scale(${(1 + sp).toFixed(4)},${(1 - sp * .5).toFixed(4)})`;
    } });
    return { update };
  });

  // ================= Spring Dropdown =================
  css('ms-dd', `[data-ms-menu]{overflow:hidden;visibility:hidden;transform-origin:50% 0;will-change:transform,height,opacity}
[data-ms-menu]>[role=option],[data-ms-menu]>[role=menuitem],[data-ms-menu]>[data-ms-row]{position:relative;z-index:1;opacity:0;will-change:transform,opacity}
[data-ms-menu]>[data-ms-hl]{position:absolute;left:6px;right:6px;top:0;border-radius:10px;background:var(--ms-fill-2);opacity:0;pointer-events:none;will-change:transform,height}
[data-ms-tick] path{stroke-dasharray:22;stroke-dashoffset:22}
[data-ms-roll]{position:relative;display:inline-block;height:20px;overflow:hidden;vertical-align:middle}
[data-ms-roll]>span{position:absolute;left:0;top:0;line-height:20px;white-space:nowrap;will-change:transform,opacity}
[data-ms-chev]{will-change:transform}`);
  def('[data-ms-dd]', el => {
    const trig = el.querySelector('[data-ms-trig]'), menu = el.querySelector('[data-ms-menu]');
    const chev = el.querySelector('[data-ms-chev]'), roll = el.querySelector('[data-ms-roll]');
    let hl = menu.querySelector(':scope>[data-ms-hl]');
    if (!hl) { hl = document.createElement('i'); hl.setAttribute('data-ms-hl', ''); menu.prepend(hl); }
    const PAD = 6;
    const H = S(0, 300, 23), C = S(0, 300, 18), O = S(0, 400, 34), TS = S(1, 500, 18), R = S(1, 340, 26), RW = S(0, 300, 24);
    const HT = S(PAD, 620, 36), HB = S(PAD + 40, 620, 36), HO = S(0, 400, 32);
    let open = false, hov = -1, MH = 0, vChangedAt = -9, clock = 0, rows = [], closeT = null;
    const opts = () => [...menu.querySelectorAll(':scope>[role=option],:scope>[role=menuitem]')];
    const items = () => [...menu.children].filter(c => c !== hl);
    const sync = () => {
      const its = items();
      rows = its.map(n => n.__ms_row || (n.__ms_row = { el: n, s: S(0, 300, 24), k: S(0, 260, 26), tick: n.querySelector('[data-ms-tick] path') }));
      rows.forEach(r => { r.tick = r.el.querySelector('[data-ms-tick] path'); const sel = r.el.getAttribute('aria-selected') === 'true'; if (r.k.t !== (sel ? 1 : 0)) { r.k.t = sel ? 1 : 0; if (!open) r.k.x = r.k.t; } });
    };
    // roll: two slots, the picked value rolls up into the trigger
    let slots = null, front = 0, rv = null;
    if (roll) { roll.innerHTML = '<span></span><span></span>'; slots = [...roll.children]; }
    // no room below inside the scrolling area: open upward, rows fall in from below
    let upward = false; const top0 = menu.style.top;
    const flip = () => {
      let sc = el.parentElement; while (sc && sc !== document.body) { const ov = getComputedStyle(sc).overflowY; if (ov === 'auto' || ov === 'scroll') break; sc = sc.parentElement; }
      const lim = sc && sc !== document.body ? sc.getBoundingClientRect() : { top: 0, bottom: innerHeight };
      const tr = trig.getBoundingClientRect();
      upward = tr.bottom + 8 + MH > lim.bottom && tr.top - 8 - MH > lim.top;
      if (upward) { menu.style.top = 'auto'; menu.style.bottom = (trig.offsetHeight + 6) + 'px'; menu.style.transformOrigin = '50% 100%'; }
      else { menu.style.top = top0; menu.style.bottom = ''; menu.style.transformOrigin = ''; }
    };
    const measure = () => { menu.style.height = 'auto'; const m = menu.scrollHeight; menu.style.height = H.x.toFixed(2) + 'px'; return m; };
    function hover(i, snap) {
      const o = opts(); if (i < 0 || i >= o.length || (i === hov && !snap)) return;
      const top = o[i].offsetTop, bot = top + o[i].offsetHeight;
      if (snap || hov < 0) { HT.x = HT.t = top; HB.x = HB.t = bot; HT.v = HB.v = 0; }
      else { const down = i > hov; tune(down ? HB : HT, 620, 36); tune(down ? HT : HB, 200, 20); HT.t = top; HB.t = bot; }
      hov = i; HO.t = 1;
    }
    function setOpen(o) {
      if (open === o) return;
      open = o; sync();
      if (o) { MH = measure(); flip(); }
      H.t = o ? MH : 0; C.t = o ? 1 : 0; O.t = o ? 1 : 0;
      const n = rows.length;
      rows.forEach((r, i) => after(o ? .05 + i * .045 : (n - 1 - i) * .02, () => { r.s.t = open ? 1 : 0; }));
      if (o) { const sel = opts().findIndex(x => x.getAttribute('aria-selected') === 'true'); hover(sel > -1 ? sel : 0, true); }
      else { hov = -1; HO.t = 0; }
    }
    const update = () => {
      sync();
      if (roll) {
        const val = roll.getAttribute('data-v') || '';
        if (val !== rv) {
          const first = rv === null; rv = val;
          if (first) { slots[0].textContent = val; R.x = R.t = 1; front = 0; }
          else { front ^= 1; slots[front].textContent = val; R.x = 0; R.v = 0; R.t = 1; vChangedAt = clock; TS.x = .955; }
          RW.t = slots[front].offsetWidth || RW.t; if (first) RW.x = RW.t;
        }
      }
      const o = trig.getAttribute('aria-expanded') === 'true';
      if (closeT) { cancel(closeT); closeT = null; }
      if (!o && open && clock - vChangedAt < .3) closeT = after(.24, () => { closeT = null; setOpen(false); });
      else setOpen(o);
    };
    trig.addEventListener('pointerdown', () => { TS.x = .965; });
    menu.addEventListener('pointermove', e => { const o = opts(); const i = o.findIndex(x => x.contains(e.target)); if (open && i > -1) hover(i); });
    addEventListener('pointerdown', e => { if (open && trig.getAttribute('aria-expanded') === 'true' && e.isTrusted && !e.composedPath().includes(el)) trig.click(); }, true);
    el.addEventListener('keydown', e => {
      if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); if (!open) trig.click(); else hover(hov + (e.key === 'ArrowDown' ? 1 : -1)); }
      else if ((e.key === 'Enter' || e.key === ' ') && open && hov > -1 && e.target === trig) { e.preventDefault(); opts()[hov].click(); }
      else if (e.key === 'Escape' && open) trig.click();
    });
    update();
    Motion.register({ el, frame(dt) {
      clock += dt;
      [H, C, O, TS, R, RW, HT, HB, HO].forEach(s => step(s, dt));
      rows.forEach(r => { step(r.s, dt); step(r.k, dt); });
    }, render() {
      trig.style.transform = `scale(${TS.x.toFixed(4)})`;
      if (chev) chev.style.transform = `rotate(${(180 * C.x).toFixed(2)}deg)`;
      const hh = Math.max(0, H.x), o = clamp(O.x, 0, 1);
      menu.style.height = hh.toFixed(2) + 'px';
      menu.style.opacity = o.toFixed(3);
      menu.style.visibility = hh < 1 ? 'hidden' : 'visible';
      menu.style.pointerEvents = open ? 'auto' : 'none';
      menu.style.transform = `scaleX(${(.9 + .1 * clamp(MH ? H.x / MH : 0, 0, 1.06)).toFixed(4)})`;
      rows.forEach(r => {
        r.el.style.opacity = clamp(r.s.x, 0, 1).toFixed(3);
        r.el.style.transform = `translateY(${((r.s.x - 1) * (upward ? -14 : 14)).toFixed(2)}px)`;
        if (r.tick) r.tick.style.strokeDashoffset = (22 * (1 - clamp(r.k.x, 0, 1))).toFixed(2);
      });
      hl.style.opacity = (clamp(HO.x, 0, 1) * o).toFixed(3);
      const ht = Math.min(HT.x, HB.x - 16), hb = Math.max(HB.x, ht + 16);
      hl.style.height = (hb - ht).toFixed(2) + 'px';
      hl.style.transform = `translateY(${ht.toFixed(2)}px)`;
      if (slots) {
        const r = R.x, a = slots[front], b = slots[front ^ 1];
        roll.style.width = RW.x.toFixed(2) + 'px';
        a.style.opacity = clamp(r, 0, 1).toFixed(3); a.style.transform = `translateY(${((1 - r) * 20).toFixed(2)}px)`;
        b.style.opacity = clamp(1 - r, 0, 1).toFixed(3); b.style.transform = `translateY(${(-r * 20).toFixed(2)}px)`;
      }
    } });
    return { update };
  });

  // ================= Copy Button =================
  css('ms-copy', `[data-ms-copy]{display:flex;align-items:center;gap:6px;overflow:hidden;flex:none}
[data-ms-copy] .ms-ic{position:relative;width:18px;height:18px;flex:none}
[data-ms-copy] .ms-ic svg{position:absolute;inset:0;width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.9;stroke-linecap:round;stroke-linejoin:round;will-change:transform,opacity}
[data-ms-copy] .ms-ok{color:var(--ms-green-text);stroke-width:2.4}
[data-ms-copy] .ms-lcopy{stroke-width:1.9}
[data-ms-copy] .ms-roll{position:relative;height:18px;overflow:hidden;display:block}
[data-ms-copy] .ms-w{display:flex;flex-direction:column;will-change:transform}
[data-ms-copy] .ms-w b{display:block;height:18px;line-height:18px;font-weight:500;white-space:nowrap}
[data-ms-copy] .ms-w b+b{color:var(--ms-green-text)}`);
  def('[data-ms-copy]', el => {
    const a = el.getAttribute('data-a'), b = el.getAttribute('data-b');
    const ic = h(`<span class="ms-ic"><svg viewBox="0 0 24 24" aria-hidden="true"><rect x="8.5" y="8.5" width="11" height="11" rx="3"/><path d="M15.5 8.5V7a2.5 2.5 0 0 0-2.5-2.5H7A2.5 2.5 0 0 0 4.5 7v6A2.5 2.5 0 0 0 7 15.5h1.5"/></svg><svg class="ms-ok" viewBox="0 0 24 24" aria-hidden="true"><path d="${CHECK}"/></svg></span>`);
    el.appendChild(ic);
    let [iCopy, iOk] = ic.children;
    const lj = (window.MS_ICONS || {}).copy;
    if (lj) {
      const node = iconBuild(lj, 18); node.el.removeAttribute('width'); node.el.removeAttribute('height'); node.el.setAttribute('class', 'ms-lcopy');
      ic.replaceChild(node.el, iCopy); iCopy = node.el;
      let st = 'normal'; const play = x => { if (x === st) return; st = x; iconAll(node, x); };
      el.addEventListener('pointerenter', () => play('animate')); el.addEventListener('pointerleave', () => play('normal'));
      iconPaint(node); const run = n => Object.keys(n.anims).length > 0 || n.kids.some(run); let was = true;
      Motion.register({ el, frame(dt) { iconStep(node, dt); }, render() { const r = run(node); if (r || was) iconPaint(node); was = r; } });
    }
    let roll = null, w = null, wa = null, wb = null;
    if (a) { roll = h(`<span class="ms-roll"><span class="ms-w"><b></b><b></b></span></span>`); w = roll.firstChild; [wa, wb] = w.children; wa.textContent = a; wb.textContent = b; el.appendChild(roll); }
    const R = S(0, 260, 20), I = S(0, 420, 18), RW = S(0, 300, 24);
    let on = null;
    const update = () => {
      const o = el.getAttribute('data-on') === '1';
      if (o === on) return; const first = on === null; on = o;
      R.t = I.t = o ? 1 : 0; if (roll) RW.t = o ? wb.offsetWidth : wa.offsetWidth;
      if (first) { R.x = R.t; I.x = I.t; RW.x = RW.t; }
    };
    update();
    Motion.register({ el, frame(dt) { if (roll && !RW.x) RW.x = RW.t = (on ? wb : wa).offsetWidth; [R, I, RW].forEach(s => step(s, dt)); }, render() {
      if (roll) { roll.style.width = RW.x.toFixed(2) + 'px'; w.style.transform = `translateY(${(-18 * R.x).toFixed(2)}px)`; }
      const i = clamp(I.x, -.2, 1.2);
      iCopy.style.opacity = clamp(1 - i * 1.6, 0, 1).toFixed(3);
      iCopy.style.transform = `scale(${(1 - .5 * clamp(i, 0, 1)).toFixed(3)}) rotate(${(-40 * clamp(i, 0, 1)).toFixed(1)}deg)`;
      iOk.style.opacity = clamp(i * 1.6 - .4, 0, 1).toFixed(3);
      iOk.style.transform = `scale(${(.4 + .6 * i).toFixed(3)})`;
    } });
    return { update };
  });

  // ================= Hold Button =================
  css('ms-hold', `[data-ms-hold]{position:relative;border:0;padding:0;cursor:pointer;overflow:hidden;touch-action:none;-webkit-tap-highlight-color:transparent;outline:none;will-change:width,transform;flex:none}
[data-ms-hold]:focus-visible{outline:2px solid var(--ms-text-2);outline-offset:2px}
[data-ms-hold] .ms-fill{position:absolute;left:0;top:0;bottom:0;width:0;background:var(--ms-hold-fill,var(--ms-inverse));border-radius:inherit}
[data-ms-hold] .ms-label{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;gap:8px;white-space:nowrap;transition:opacity .2s,filter .2s}
[data-ms-hold] .ms-label svg{width:16px;height:16px;flex:none}
[data-ms-hold] .ms-label.ms-top{color:var(--ms-hold-on,var(--ms-on-inverse))}
[data-ms-hold].ms-done .ms-label{opacity:0;filter:blur(4px)}
[data-ms-hold].ms-done{background:var(--ms-hold-done,var(--ms-green))!important}
[data-ms-hold].ms-done .ms-fill{opacity:0}
[data-ms-hold] .ms-check{position:absolute;left:50%;top:50%;width:22px;height:22px;margin:-11px 0 0 -11px;color:var(--ms-on-green,#000);opacity:0}
[data-ms-hold] .ms-check path{stroke-dasharray:24;stroke-dashoffset:24}
[data-ms-hold].ms-done .ms-check{opacity:1;transition:opacity .1s .12s}
[data-ms-hold].ms-done .ms-check path{stroke-dashoffset:0;transition:stroke-dashoffset .45s cubic-bezier(.65,0,.35,1) .16s}`);
  def('[data-ms-hold]', el => {
    const label = el.getAttribute('data-label') || '', d = el.getAttribute('data-icon');
    const ico = d ? `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="${d}"/></svg>` : '';
    const base = h(`<span class="ms-label">${ico}<span></span></span>`); base.lastChild.textContent = label;
    const fill = h('<span class="ms-fill"></span>');
    const top = h(`<span class="ms-label ms-top" aria-hidden="true">${ico}<span></span></span>`); top.lastChild.textContent = label;
    const chk = h(`<svg class="ms-check" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="${CHECK}"/></svg>`);
    el.append(base, fill, top, chk);
    if (!el.getAttribute('aria-label')) el.setAttribute('aria-label', label);
    const HOLD = 1.2, FULL = el.offsetWidth || parseFloat(el.style.width) || 200, DOT = el.offsetHeight || 40;
    const p = S(0, 260, 14), W = S(FULL, 320, 20), sc = S(1, 520, 20), shake = S(0, 700, 9);
    let mode = 'idle', holding = false;
    const start = () => { if (mode !== 'idle') return; holding = true; mode = 'holding'; sc.t = .96; };
    const stop = () => { if (mode !== 'holding') return; holding = false; mode = 'idle'; sc.t = 1; if (p.x < 1) { tune(p, 260, 14); p.t = 0; shake.v += 260 * Math.min(1, p.x * 2 + .3); } };
    function complete() {
      holding = false; mode = 'done'; el.classList.add('ms-done');
      tune(W, 320, 20); W.t = DOT; sc.t = 1; sc.v += 2.5;
      after(.62, () => done(el));
      after(1.7, () => { el.classList.remove('ms-done'); tune(W, 256, 20); W.t = FULL; p.x = p.v = p.t = 0; mode = 'idle'; });
    }
    el.addEventListener('pointerdown', e => { start(); try { el.setPointerCapture(e.pointerId); } catch (_) {} });
    el.addEventListener('pointerup', stop); el.addEventListener('pointercancel', stop); el.addEventListener('lostpointercapture', stop);
    el.addEventListener('keydown', e => { if ((e.key === ' ' || e.key === 'Enter') && !e.repeat) { e.preventDefault(); start(); } });
    el.addEventListener('keyup', e => { if (e.key === ' ' || e.key === 'Enter') stop(); });
    el.addEventListener('contextmenu', e => e.preventDefault());
    el.addEventListener('click', e => { if (e.target === el) e.stopPropagation(); });
    Motion.register({ el, frame(dt) {
      if (holding) { p.x = Math.min(1, p.x + dt / HOLD); p.v = 0; p.t = p.x; if (p.x >= 1) complete(); } else step(p, dt);
      step(W, dt); step(sc, dt); step(shake, dt);
    }, render() {
      const w = W.x, fw = Math.max(0, p.x) * w;
      el.style.width = w + 'px';
      el.style.transform = `translateX(${shake.x}px) scale(${sc.x})`;
      fill.style.width = fw + 'px';
      top.style.clipPath = `inset(0 ${Math.max(0, w - fw)}px 0 0)`;
    } });
    return { update() {} };
  });

  // ================= Jelly Slider =================
  css('ms-jelly', `[data-ms-jelly]{position:relative;user-select:none;-webkit-user-select:none}
[data-ms-jelly] .ms-rail{position:relative;height:32px;touch-action:none;cursor:pointer}
[data-ms-jelly] .ms-track{position:absolute;left:0;right:0;top:13px;height:6px;border-radius:999px;background:var(--ms-fill-3);overflow:hidden}
[data-ms-jelly] .ms-track i{position:absolute;left:0;top:0;bottom:0;width:0;background:var(--ms-inverse);border-radius:999px}
[data-ms-jelly] .ms-goo{position:absolute;left:-40px;right:-40px;top:-80px;height:140px;pointer-events:none}
[data-ms-jelly] .ms-blob{position:absolute;left:0;top:0;background:var(--ms-inverse);border-radius:50%;will-change:transform}
[data-ms-jelly] .ms-drop{width:36px;height:36px}
[data-ms-jelly] .ms-thumb{width:28px;height:28px}
[data-ms-jelly] .ms-dl{position:absolute;left:0;top:0;width:36px;height:36px;display:grid;place-items:center;font-size:11px;font-weight:600;font-variant-numeric:tabular-nums;color:var(--ms-on-inverse);pointer-events:none;will-change:transform,opacity;white-space:nowrap;letter-spacing:-.02em}
[data-ms-jelly] .ms-hit{position:absolute;top:4px;width:24px;height:24px;border-radius:50%;outline:none}
[data-ms-jelly] .ms-marks{position:relative;height:8px;margin-top:8px}
[data-ms-jelly] .ms-marks i{position:absolute;top:0;left:calc(12px + (100% - 24px) * var(--p,0));width:1.5px;height:4px;margin-left:-.75px;border-radius:1px;background:var(--ms-fill-3);transition:background .2s ease,height .25s cubic-bezier(.3,1.5,.5,1)}
[data-ms-jelly] .ms-marks i.major{height:8px;background:var(--ms-muted-2)}
[data-ms-jelly] .ms-marks i.on{background:var(--ms-text-2)}
[data-ms-jelly] .ms-marks i.major.on{background:var(--ms-text)}
[data-ms-jelly] .ms-nums{position:relative;height:14px;margin-top:6px;font-size:11px;font-weight:500;line-height:14px;color:var(--ms-muted-2);font-variant-numeric:tabular-nums;letter-spacing:.01em}
[data-ms-jelly] .ms-nums span{position:absolute;top:0;left:calc(12px + (100% - 24px) * var(--p,0));transform:translateX(-50%);transition:color .2s ease}
[data-ms-jelly] .ms-nums span.on{color:var(--ms-text-2)}
[data-ms-jelly][data-disabled="true"]{opacity:.4;pointer-events:none}`);
  let gooN = 0;
  def('[data-ms-jelly]', el => {
    const MIN = +el.getAttribute('data-min') || 0, MAX = +(el.getAttribute('data-max') || 100), STEP = +el.getAttribute('data-step') || 1;
    const MAJ = (el.getAttribute('data-majors') || '').split(',').filter(Boolean).map(Number);
    const NUMS = (el.getAttribute('data-nums') || '').split(',').filter(Boolean).map(Number);
    const MSTEP = +el.getAttribute('data-mark-step') || STEP;
    const suf = el.getAttribute('data-suffix') || '';
    const out = el.querySelector('[data-ms-out]');
    const id = 'msgoo' + (++gooN);
    const box = h(`<div><svg width="0" height="0" style="position:absolute" aria-hidden="true"><filter id="${id}" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur in="SourceGraphic" stdDeviation="8" result="b"/><feColorMatrix in="b" mode="matrix" values="1 0 0 0 0  0 1 0 0 0  0 0 1 0 0  0 0 0 22 -10" result="g"/><feComposite in="SourceGraphic" in2="g" operator="atop"/></filter></svg>
<div class="ms-rail"><div class="ms-track"><i></i></div><div class="ms-goo" style="filter:url(#${id})"><div class="ms-blob ms-drop"></div><div class="ms-blob ms-thumb"></div></div><div class="ms-dl"></div><div class="ms-hit" role="slider" tabindex="0"></div></div>
<div class="ms-marks" aria-hidden="true"></div><div class="ms-nums" aria-hidden="true"></div></div>`);
    while (box.firstChild) el.appendChild(box.firstChild);
    const rail = el.querySelector('.ms-rail'), fill = el.querySelector('.ms-track i'), thumb = el.querySelector('.ms-thumb'), drop = el.querySelector('.ms-drop'), dl = el.querySelector('.ms-dl'), hit = el.querySelector('.ms-hit');
    hit.setAttribute('aria-label', el.getAttribute('data-label') || ''); hit.setAttribute('aria-valuemin', MIN); hit.setAttribute('aria-valuemax', MAX);
    const frac = v => (v - MIN) / (MAX - MIN);
    const marks = [];
    for (let m = MIN; m <= MAX + 1e-9; m += MSTEP) { const i = document.createElement('i'); i.style.setProperty('--p', frac(m)); if (MAJ.includes(m)) i.className = 'major'; el.querySelector('.ms-marks').appendChild(i); marks.push([m, i]); }
    if (!NUMS.length) el.querySelector('.ms-nums').style.display = 'none';
    const nums = NUMS.map(n => { const s = document.createElement('span'); s.textContent = n; s.style.setProperty('--p', frac(n)); el.querySelector('.ms-nums').appendChild(s); return [n, s]; });
    let lit = null;
    const light = val => { if (val === lit) return; lit = val; marks.forEach(([m, i]) => i.classList.toggle('on', m <= val)); nums.forEach(([n, s]) => s.classList.toggle('on', n <= val)); };
    const R = 12, TR = 14, D = 18, OX = 40, OY = 80, CY = 16, RISE = -38, REST = .5;
    let Wd = rail.clientWidth || 0;
    const span = () => Math.max(Wd - 2 * R, 1);
    const toX = val => R + frac(val) * span();
    const toV = x => MIN + clamp((x - R) / span(), 0, 1) * (MAX - MIN);
    const snapV = val => clamp(Math.round((val - MIN) / STEP) * STEP + MIN, MIN, MAX);
    let value = +el.getAttribute('data-value') || MIN, ratio = frac(value), sent = value;
    const X = S(toX(value), 900, 50), DX = S(toX(value), 260, 18), DY = S(CY, 420, 22), DS = S(REST, 420, 22), PS = S(1, 520, 16);
    const rubber = (x, mn, mx, d = 18) => x < mn ? mn - (1 - 1 / ((mn - x) * .55 / d + 1)) * d : x > mx ? mx + (1 - 1 / ((x - mx) * .55 / d + 1)) * d : x;
    const localX = e => e.clientX - rail.getBoundingClientRect().left;
    let dragging = false, hover = false, lifted = false;
    const emit = (val, drag) => {
      if (!out) return; const s = val + '|' + (drag ? 1 : 0); if (out.value === s) return;
      Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(out, s);
      out.dispatchEvent(new Event('input', { bubbles: true }));
    };
    const sync = () => { const up = dragging || lifted; DY.t = up ? CY + RISE : CY; DS.t = up ? 1 : REST; PS.t = dragging ? 1.16 : hover ? 1.08 : 1; };
    const goTo = val => { tune(X, 420, 34); X.t = toX(val); };
    rail.addEventListener('pointerdown', e => { dragging = true; try { rail.setPointerCapture(e.pointerId); } catch (_) {} tune(X, 900, 50); X.t = rubber(localX(e), R, Wd - R); sync(); hit.focus({ preventScroll: true }); emit(snapV(toV(X.t)), true); });
    rail.addEventListener('pointermove', e => { if (dragging) { X.t = rubber(localX(e), R, Wd - R); emit(snapV(toV(X.t)), true); } });
    const end = () => { if (!dragging) return; dragging = false; tune(X, 300, 14); const val = snapV(toV(clamp(X.t, R, Wd - R))); X.t = toX(val); sync(); emit(val, false); };
    rail.addEventListener('pointerup', end); rail.addEventListener('pointercancel', end);
    rail.addEventListener('pointerenter', e => { if (e.pointerType === 'mouse') { hover = true; sync(); } });
    rail.addEventListener('pointerleave', () => { hover = false; sync(); });
    hit.addEventListener('keydown', e => {
      const dd = { ArrowRight: STEP, ArrowUp: STEP, ArrowLeft: -STEP, ArrowDown: -STEP, PageUp: STEP * 2, PageDown: -STEP * 2 }[e.key];
      const abs = { Home: MIN, End: MAX }[e.key];
      if (dd === undefined && abs === undefined) return;
      e.preventDefault(); const next = abs !== undefined ? abs : snapV(snapV(toV(X.t)) + dd); goTo(next); lifted = true; sync(); emit(next, false);
    });
    hit.addEventListener('focus', () => { if (hit.matches(':focus-visible')) { lifted = true; sync(); } });
    hit.addEventListener('blur', () => { lifted = false; sync(); });
    new ResizeObserver(() => { const w = rail.clientWidth; if (!w || w === Wd) return; Wd = w; X.x = X.t = DX.x = DX.t = R + ratio * span(); X.v = DX.v = 0; }).observe(rail);
    const update = () => {
      const val = +el.getAttribute('data-value');
      if (!dragging && !isNaN(val) && Math.abs(snapV(toV(X.t)) - val) > 1e-6) { goTo(val); }
    };
    Motion.register({ el, frame(dt) { DX.t = X.x; if (Wd > 2 * R) ratio = (X.t - R) / span(); step(X, dt); step(DX, dt); step(DY, dt); step(DS, dt); step(PS, dt); }, render() {
      const x = X.x; value = Math.round(toV(x));
      const st = 1 + Math.min(Math.abs(X.v) / 2400, .4);
      thumb.style.transform = `translate(${x - TR + OX}px,${CY - TR + OY}px) scale(${st * PS.x},${PS.x / st})`;
      const tilt = clamp((DX.x - X.x) * .9, -28, 28);
      const dTr = `translate(${DX.x - D}px,${DY.x - D}px) rotate(${tilt}deg) scale(${DS.x})`;
      drop.style.transform = `translate(${OX}px,${OY}px) ` + dTr;
      dl.style.transform = dTr; dl.style.opacity = clamp((DS.x - .7) / .25, 0, 1);
      const shown = snapV(value) + suf; if (dl.textContent !== shown) dl.textContent = shown;
      fill.style.width = clamp(x, 0, Math.max(Wd, 0)) * clamp((x - R) / R, 0, 1) + 'px';
      hit.style.left = x - R + 'px'; hit.setAttribute('aria-valuenow', snapV(value));
      light(value);
    } });
    return { update };
  });

  // ================= Letter Limit ring =================
  css('ms-limit', `[data-ms-limit]{display:flex;align-items:center;gap:6px;font-variant-numeric:tabular-nums}
[data-ms-limit] .ms-meter{width:20px;height:20px;transform:rotate(-90deg);will-change:transform;flex:none}
[data-ms-limit] .ms-meter circle{fill:none;stroke-width:2.6}
[data-ms-limit] .ms-trk{stroke:var(--ms-fill-3)}
[data-ms-limit] .ms-fil{stroke:var(--ms-text-2);stroke-linecap:round;stroke-dasharray:1 1;transition:stroke .2s}
[data-ms-limit] .ms-count{display:inline-block;will-change:transform;transition:color .2s}
[data-ms-limit].is-near .ms-fil{stroke:var(--ms-orange)}[data-ms-limit].is-near .ms-count{color:var(--ms-orange)}
[data-ms-limit].is-full .ms-fil{stroke:var(--ms-red)}[data-ms-limit].is-full .ms-count{color:var(--ms-red)}`);
  def('[data-ms-limit]', el => {
    const MAX = +el.getAttribute('data-max') || 100, NEAR = +el.getAttribute('data-near') || MAX * .9;
    const box = h(`<span><svg class="ms-meter" viewBox="0 0 24 24" aria-hidden="true"><circle class="ms-trk" cx="12" cy="12" r="9"/><circle class="ms-fil" cx="12" cy="12" r="9" pathLength="1"/></svg><span class="ms-count"></span></span>`);
    while (box.firstChild) el.appendChild(box.firstChild);
    const fil = el.querySelector('.ms-fil'), cnt = el.querySelector('.ms-count'), meter = el.querySelector('.ms-meter');
    const F = S(0, 280, 22), CP = S(1, 520, 16), SH = S(0, 700, 12);
    let n = null;
    const update = () => {
      const c = +el.getAttribute('data-count') || 0; if (c === n) return;
      const first = n === null; n = c;
      cnt.textContent = c.toLocaleString('ru-RU') + (el.getAttribute('data-suffix') || '');
      el.classList.toggle('is-near', c >= NEAR && c < MAX); el.classList.toggle('is-full', c >= MAX);
      F.t = c ? Math.max(.03, c / MAX) : 0; if (first) F.x = F.t; else { CP.x = Math.max(CP.x, 1.12); if (c >= MAX) SH.v += 34; }
    };
    update();
    Motion.register({ el, frame(dt) { [F, CP, SH].forEach(s => step(s, dt)); }, render() {
      fil.style.strokeDashoffset = (1 - clamp(F.x, 0, 1)).toFixed(4);
      const sh = SH.x * .5;
      cnt.style.transform = `translateX(${sh.toFixed(2)}px) scale(${CP.x.toFixed(4)})`;
      meter.style.transform = `translateX(${sh.toFixed(2)}px) rotate(-90deg)`;
    } });
    return { update };
  });

  // ================= Thinking text (Kokonut AI Text Loading) =================
  css('ms-wave', `@keyframes kokonut-ai-wave{50%{opacity:.3}}
[data-ms-wave]{position:relative;display:inline-flex;white-space:pre}
[data-ms-wave] .ms-word{display:inline-flex;white-space:pre}
[data-ms-wave] .ms-word.ms-out{position:absolute;left:0;top:0;transition:opacity .15s cubic-bezier(.23,1,.32,1),transform .15s cubic-bezier(.23,1,.32,1),filter .15s cubic-bezier(.23,1,.32,1);opacity:0;transform:translateY(-6px);filter:blur(3px)}
[data-ms-wave] .ms-l{display:inline-block;opacity:0;transform:translateY(8px);filter:blur(4px);transition:opacity .28s cubic-bezier(.23,1,.32,1),transform .28s cubic-bezier(.23,1,.32,1),filter .28s cubic-bezier(.23,1,.32,1)}
[data-ms-wave] .ms-l.ms-in{opacity:1;transform:none;filter:blur(0)}
[data-ms-wave][data-on="1"] .ms-l>span{display:inline-block;animation:kokonut-ai-wave 1.6s ease-in-out infinite both}
@media (prefers-reduced-motion:reduce){[data-ms-wave] .ms-l>span{animation:none!important}}`);
  def('[data-ms-wave]', el => {
    let cur = null, word = null;
    const update = () => {
      const t = el.getAttribute('data-text') || ''; if (t === cur) return;
      const first = cur === null; cur = t;
      if (word) { const old = word; old.classList.add('ms-out'); setTimeout(() => old.remove(), 160); }
      word = document.createElement('span'); word.className = 'ms-word';
      [...t].forEach((ch, i) => { const l = document.createElement('span'); l.className = 'ms-l'; const w = document.createElement('span'); w.textContent = ch; w.style.animationDelay = (i * .07) + 's'; l.appendChild(w); word.appendChild(l); });
      el.appendChild(word);
      const ls = [...word.children];
      if (first) ls.forEach(l => l.classList.add('ms-in'));
      else requestAnimationFrame(() => ls.forEach((l, i) => setTimeout(() => l.classList.add('ms-in'), i * 18)));
    };
    update();
    return { update };
  });

  // ================= Recording progress (Step Progress springs) =================
  // One part per chunk. The fill of the live part follows the time on the line spring (160 22);
  // a finished part turns green on its fill spring (260 24) and pops (500 14).
  css('ms-recbar', `[data-ms-recbar]{display:flex;gap:3px}
[data-ms-recbar] .ms-sg{position:relative;flex:1;height:6px;border-radius:3px;background:var(--ms-rec-track,var(--ms-fill-3));overflow:hidden;will-change:transform}
[data-ms-recbar] .ms-sg i{position:absolute;left:0;top:0;bottom:0;width:0;border-radius:3px}`);
  def('[data-ms-recbar]', el => {
    let segs = [], n = 0;
    const build = N => { el.textContent = ''; segs = Array.from({ length: N }, () => { const d = h('<span class="ms-sg"><i></i></span>'); el.appendChild(d); return { d, i: d.firstChild, L: S(0, 160, 22), f: S(0, 260, 24), p: S(1, 500, 14), was: false }; }); n = N; };
    let first = true;
    const update = () => {
      const sec = +el.getAttribute('data-sec') || 0, seg = +el.getAttribute('data-seg') || 60, max = +el.getAttribute('data-max') || 900;
      const N = Math.round(max / seg); if (N !== n) { build(N); first = true; }
      segs.forEach((s, i) => {
        const d = clamp((sec - i * seg) / seg, 0, 1), fin = d >= 1;
        s.L.t = d; if (first) s.L.x = d;
        if (fin && !s.was) { s.f.t = 1; if (!first) { s.p.x = .7; s.p.v = 6; } else s.f.x = 1; }
        if (!fin) s.f.t = 0; s.was = fin;
      });
      first = false;
    };
    update();
    let sig = '';
    const rest = s => Math.abs(s.x - s.t) < 1e-3 && Math.abs(s.v) < 1e-3;
    Motion.register({ el, frame(dt) { segs.forEach(s => { step(s.L, dt); step(s.f, dt); step(s.p, dt); }); }, render() {
      const col = el.getAttribute('data-color') || 'var(--ms-text)', okc = el.getAttribute('data-done-color') || 'var(--ms-green)';
      const lvl = el.getAttribute('data-level') || 'ok';
      const now = col + okc + lvl + segs.length, still = segs.every(s => rest(s.L) && rest(s.f) && rest(s.p));
      if (still && now === sig) return; sig = still ? now : '';
      segs.forEach(s => {
        s.i.style.width = (clamp(s.L.x, 0, 1) * 100).toFixed(2) + '%';
        const f = lvl === 'ok' ? clamp(s.f.x, 0, 1) : 0;
        s.i.style.background = `color-mix(in srgb, ${okc} ${(f * 100).toFixed(1)}%, ${col})`;
        s.d.style.transform = `scaleY(${s.p.x.toFixed(4)})`;
      });
    } });
    return { update };
  });

  // ================= Toast (Notification Stack card: enter, swipe to dismiss) =================
  // Kokonut constants: dismiss at 100px or 0.11 px/ms, snap back on a critically damped 520 spring,
  // flight keeps release speed (min 1400 px/s, +4200 px/s²), opacity 1 - |x|/240 (min .3), 300ms ease-out.
  css('ms-toast', `[data-ms-toast]{touch-action:pan-y;cursor:grab}`);
  def('[data-ms-toast]', el => {
    const EASE = 'cubic-bezier(0.23, 1, 0.32, 1)';
    const base = getComputedStyle(el).transform === 'none' ? '' : el.style.transform;
    const tf = x => (base ? base + ' ' : '') + `translateX(${x}px)`;
    el.animate([{ opacity: 0, transform: (base ? base + ' ' : '') + 'translateY(16px) scale(.96)' }, { opacity: 1, transform: base || 'none' }], { duration: 300, easing: EASE });
    let drag = null, x = 0, raf = 0;
    const paint = nx => { x = nx; el.style.transform = tf(x); el.style.opacity = x === 0 ? '' : String(Math.max(1 - Math.abs(x) / 240, .3)); };
    el.addEventListener('pointerdown', e => { if (e.target.closest('a,button')) return; cancelAnimationFrame(raf); drag = { sx: e.clientX, ox: x, samples: [{ t: performance.now(), x }] }; try { el.setPointerCapture(e.pointerId); } catch (_) {} });
    el.addEventListener('pointermove', e => { if (!drag) return; const nx = drag.ox + e.clientX - drag.sx; drag.samples.push({ t: performance.now(), x: nx }); paint(nx); });
    const up = () => {
      if (!drag) return; const sm = drag.samples.filter(s => performance.now() - s.t < 80); drag = null;
      const vel = sm.length > 1 ? (sm[sm.length - 1].x - sm[0].x) / Math.max(1, sm[sm.length - 1].t - sm[0].t) : 0;
      const dir = Math.abs(x) > 100 ? Math.sign(x) : Math.abs(vel) > .11 ? Math.sign(vel) : 0;
      let last = performance.now();
      if (dir) {
        let sp = Math.max(Math.abs(vel) * 1000, 1400); const dist = el.offsetWidth * 1.1;
        const tick = now => { const dt = Math.min((now - last) / 1000, 1 / 30); last = now; sp += 4200 * dt; x += dir * sp * dt; el.style.transform = tf(x); el.style.opacity = String(Math.max(1 - Math.abs(x) / dist, 0)); if (Math.abs(x) < dist) raf = requestAnimationFrame(tick); else done(el); };
        raf = requestAnimationFrame(tick);
      } else {
        const k = 520, c = 2 * Math.sqrt(k); let v = vel * 1000;
        const tick = now => { const dt = Math.min((now - last) / 1000, 1 / 30); last = now; v += (-k * x - c * v) * dt; const nx = x + v * dt; if (Math.abs(nx) < .5 && Math.abs(v) < 5) { paint(0); return; } paint(nx); raf = requestAnimationFrame(tick); };
        raf = requestAnimationFrame(tick);
      }
    };
    el.addEventListener('pointerup', up); el.addEventListener('pointercancel', up);
    return { update() {} };
  });

  // ================= Tag "arrow with folded corner" (design/components/tag-fold.md, CSS used as is) =================
  css('ms-tagfold', `@property --f{syntax:"<length>";inherits:true;initial-value:8px}
.tag-fold{--c:83 76 224;--f:8px;--a:13px;--tip:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 14 24'%3E%3Cpath d='M14 0H13Q12 0 11.3 .7L1.2 10.8Q0 12 1.2 13.2L11.3 23.3Q12 24 13 24H14Z'/%3E%3C/svg%3E");
position:relative;display:inline-flex;align-items:center;justify-content:center;height:24px;padding:0 16px 0 20px;margin:0;box-sizing:border-box;border:0;border-radius:0 3px 3px 0;
background:rgb(var(--c));color:#fff;font:600 11px/1 Inter,system-ui,sans-serif;white-space:nowrap;cursor:pointer;
-webkit-mask:var(--tip) 0 0/auto 100% no-repeat,linear-gradient(#000 0 0) var(--a) 0/calc(100% - var(--a)) 100% no-repeat;
mask:var(--tip) 0 0/auto 100% no-repeat,linear-gradient(#000 0 0) var(--a) 0/calc(100% - var(--a)) 100% no-repeat;
clip-path:polygon(0 0,calc(100% - var(--f)) 0,100% var(--f),100% 100%,0 100%);
transition:--f .3s cubic-bezier(.2,.8,.2,1),background-color .2s,opacity .2s}
.tag-fold::after{content:"";position:absolute;top:0;right:0;width:var(--f);height:var(--f);background:color-mix(in srgb,rgb(var(--c)) 60%,#000);border-bottom-left-radius:2px;clip-path:polygon(0 0,100% 100%,0 100%)}
.tag-fold>span{position:relative;top:0;line-height:1;display:block;padding-bottom:1px}
.tag-fold:hover,.tag-fold.is-hover{--f:0px;background:color-mix(in srgb,rgb(var(--c)) 88%,#fff)}
.tag-list:has(.is-active) .tag-fold:not(.is-active),.tag-fold.is-dim{opacity:.45}
.tag-list:has(.is-active) .tag-fold:not(.is-active):hover{opacity:.8}
.tag-fold--sm{--f:6px;--a:10px;height:18px;padding:0 11px 0 14px;font-size:10px;cursor:default}
.tag-fold--sm>span{top:0;padding-bottom:1px}
.tag-fold--sm::after{border-bottom-left-radius:1.5px}
.tag-fold:focus-visible{outline:none;background:color-mix(in srgb,rgb(var(--c)) 80%,#fff)}
.tag-list{display:flex;flex-wrap:wrap;gap:6px}
.record-tags{display:inline-flex;align-items:center;gap:5px}`);

  // ================= Smooth height (spring-soft 260 24) =================
  // [data-ms-autoh] wraps one inner element; its height follows the inner height on a spring, so blocks
  // that change content grow and shrink smoothly. data-open="0" folds it to 0. New content fades in
  // (opacity, 6px rise, blur, the Spring fade 420 32) with the 45ms stagger from the tokens.
  def('[data-ms-autoh]', el => {
    const inner = el.firstElementChild; if (!inner) return { update() {} };
    const Hs = S(0, 260, 24); let open = el.getAttribute('data-open') !== '0', first = true;
    const target = () => open ? inner.offsetHeight : 0;
    const reveal = nodes => nodes.forEach((n, i) => { if (n.nodeType !== 1 || Motion.reduce) return; n.animate([{ opacity: 0, transform: 'translateY(6px)', filter: 'blur(4px)' }, { opacity: 1, transform: 'none', filter: 'blur(0)' }], { duration: 380, delay: i * 45, easing: 'cubic-bezier(.16,1,.3,1)', fill: 'backwards' }); });
    new ResizeObserver(() => { Hs.t = target(); if (first) { Hs.x = Hs.t; first = false; } }).observe(inner);
    new MutationObserver(ms => { if (el.hasAttribute('data-no-reveal')) return; const add = []; ms.forEach(m => m.addedNodes.forEach(n => { if (n.nodeType === 1 && n.parentElement && (n.parentElement === inner || n.parentElement.parentElement === inner)) add.push(n); })); reveal(add); }).observe(inner, { childList: true, subtree: true });
    const update = () => {
      const o = el.getAttribute('data-open') !== '0'; if (o === open) return; open = o; Hs.t = target();
      if (o) reveal([...(inner.children.length === 1 ? inner.firstElementChild.children : inner.children)]);
    };
    Hs.x = Hs.t = target(); first = !Hs.t && open;
    Motion.register({ el, frame(dt) { step(Hs, dt); }, render() {
      const moving = Math.abs(Hs.x - Hs.t) > .5 || Math.abs(Hs.v) > 5;
      el.style.height = Math.max(0, Hs.x).toFixed(2) + 'px';
      el.style.overflow = moving || !open ? 'hidden' : 'visible';
    } });
    return { update };
  });

  // ================= Springy Input (API key) =================
  css('ms-springy', `[data-ms-springy]{display:flex;flex-direction:column;gap:10px;align-items:flex-start}
[data-ms-springy] .field{position:relative;width:100%;height:60px;border-radius:30px;background:var(--ms-field,#0f1115);box-shadow:0 0 0 1px var(--ms-rim,#2a2f38) inset;transition:box-shadow .25s,background .3s;overflow:hidden;will-change:width,transform}
[data-ms-springy] .field.focus{box-shadow:0 0 0 1.5px var(--ms-focus,#a5a8ff) inset}
[data-ms-springy] .field.err{box-shadow:0 0 0 1.5px var(--ms-orange) inset}
[data-ms-springy] .field.ok{background:var(--ms-green)}
[data-ms-springy] .flabel{position:absolute;left:22px;top:20px;font-size:16px;color:var(--ms-muted);transform-origin:left top;pointer-events:none;white-space:nowrap;transition:opacity .2s}
[data-ms-springy] .box{position:absolute;left:22px;right:62px;top:27px;height:24px}
[data-ms-springy] .layer{position:absolute;inset:0;overflow:hidden;white-space:pre;pointer-events:none}
[data-ms-springy] .layer-in{position:absolute;left:0;top:0;height:24px;line-height:24px;white-space:pre}
[data-ms-springy] .ch{display:inline-block;font-size:16px;font-weight:500;color:var(--ms-text);line-height:24px;font-kerning:none;transform-origin:50% 80%}
[data-ms-springy] .ch.in{animation:msdrop .5s cubic-bezier(.2,.8,.2,1) both;animation-delay:var(--d,0ms)}
[data-ms-springy] .ch.out{position:absolute;top:0;animation:msout .34s cubic-bezier(.5,0,.75,0) forwards}
[data-ms-springy] .ch.nope{animation:msnope .46s ease both;animation-delay:var(--d,0ms)}
[data-ms-springy] .ch.fly{animation:msfly .42s cubic-bezier(.5,0,.75,0) forwards;animation-delay:var(--d,0ms)}
@keyframes msdrop{0%{transform:translateY(14px) rotate(-16deg) scale(.5);opacity:0;filter:blur(3px)}55%{transform:translateY(-3px) rotate(4deg) scale(1.1);opacity:1;filter:none}80%{transform:translateY(1px) rotate(-1deg) scale(.98)}100%{transform:none}}
@keyframes msout{to{transform:translateY(-18px) rotate(20deg) scale(.5);opacity:0;filter:blur(3px)}}
@keyframes msnope{0%,100%{transform:none}20%{transform:translateX(-4px) rotate(-8deg)}40%{transform:translateX(4px) rotate(6deg)}60%{transform:translateX(-2px)}80%{transform:translateX(1px)}}
@keyframes msfly{to{transform:translateY(-28px) scale(.6);opacity:0;filter:blur(4px)}}
[data-ms-springy] .inp{position:absolute;inset:0;width:100%;height:100%;border:0;outline:none;background:none;padding:0;font:500 16px/24px inherit;font-family:inherit;font-kerning:none;letter-spacing:0;color:transparent;caret-color:transparent}
[data-ms-springy] .inp::selection{background:var(--ms-fill-3);color:transparent}
[data-ms-springy] .caret{position:absolute;left:0;top:2px;width:2px;height:20px;border-radius:2px;background:var(--ms-text);opacity:0;pointer-events:none;transform-origin:left center}
[data-ms-springy] .caret.blink{animation:msblink 1s steps(1) infinite}
@keyframes msblink{50%{opacity:0}}
[data-ms-springy] .go{position:absolute;right:8px;top:8px;width:44px;height:44px;border-radius:50%;border:0;background:var(--ms-inverse);color:var(--ms-on-inverse);display:grid;place-items:center;cursor:pointer;transition:transform .35s cubic-bezier(.34,1.56,.64,1),opacity .25s}
[data-ms-springy] .go svg{width:20px;height:20px}
[data-ms-springy] .go.idle{transform:scale(.82);opacity:.35}
[data-ms-springy] .go:active{transform:scale(.88)}
[data-ms-springy] .field.ok .go,[data-ms-springy] .field.ok .flabel,[data-ms-springy] .field.ok .box{opacity:0;pointer-events:none}
[data-ms-springy] .done{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;gap:8px;color:var(--ms-on-green,#000);font-size:16px;font-weight:500;white-space:nowrap;opacity:0;transform:scale(.9);pointer-events:none}
[data-ms-springy] .done svg{width:20px;height:20px}
[data-ms-springy] .done path{stroke-dasharray:24;stroke-dashoffset:24}
[data-ms-springy] .field.ok .done{opacity:1;transform:none;transition:opacity .3s .15s,transform .6s cubic-bezier(.16,1,.3,1) .15s}
[data-ms-springy] .field.ok .done path{stroke-dashoffset:0;transition:stroke-dashoffset .45s cubic-bezier(.65,0,.35,1) .3s}
[data-ms-springy] .help{font-size:13px;color:var(--ms-muted-2);min-height:18px;transition:color .2s}
[data-ms-springy] .help.err{color:var(--ms-orange)}`);
  def('[data-ms-springy]', el => {
    const A = n => el.getAttribute('data-' + n) || '';
    const RE = new RegExp(A('pattern') || '.+'), MASK = A('mask') === '1', OKW = +A('ok-w') || 260;
    el.insertAdjacentHTML('afterbegin', `<form class="field" novalidate><label class="flabel"></label><div class="box"><div class="layer"><div class="layer-in"></div></div><input class="inp" type="text" autocomplete="off" spellcheck="false"><span class="caret"></span></div>
<button class="go idle" type="submit"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14M13 6l6 6-6 6"/></svg></button>
<div class="done" aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="${CHECK}"/></svg><span></span></div></form><p class="help" aria-live="polite"></p>`);
    const $ = s => el.querySelector(s);
    const field = $('.field'), input = $('.inp'), layer = $('.layer-in'), caret = $('.caret'), label = $('.flabel'), go = $('.go'), help = $('.help');
    const id = 'msin' + Math.random().toString(36).slice(2, 7); input.id = id; label.htmlFor = id; label.textContent = A('label');
    go.setAttribute('aria-label', A('go-label') || 'Проверить'); help.id = id + 'h'; input.setAttribute('aria-describedby', help.id);
    const C = S(0, 700, 32), LB = S(0, 420, 26), W = S(0, 300, 20), shake = S(0, 700, 10);
    let spans = [], prev = '', scroll = 0, lastMove = 0, focused = false, busy = false;
    const glyph = (ch, i, all) => MASK && i < all.length - 4 ? '•' : (ch === ' ' ? ' ' : ch);
    function sync() {
      const next = input.value; if (next === prev) return;
      let a = 0; while (a < prev.length && a < next.length && prev[a] === next[a]) a++;
      let b = 0; while (b < prev.length - a && b < next.length - a && prev[prev.length - 1 - b] === next[next.length - 1 - b]) b++;
      const gone = spans.splice(a, prev.length - a - b);
      gone.forEach(s => { const left = s.offsetLeft; s.classList.remove('in', 'nope'); s.style.left = left + 'px'; s.classList.add('out'); setTimeout(() => s.remove(), 360); });
      const ins = next.slice(a, next.length - b), ref = spans[a] || null;
      const fresh = [...ins].map((ch, i) => { const s = document.createElement('span'); s.className = 'ch in'; s.style.setProperty('--d', Math.min(i, 30) * 18 + 'ms'); layer.insertBefore(s, ref); return s; });
      spans.splice(a, 0, ...fresh);
      spans.forEach((s, i) => { const g = glyph(next[i], i, next); if (s.textContent !== g) s.textContent = g; });
      prev = next; lastMove = performance.now();
      field.classList.remove('err'); help.classList.remove('err'); help.textContent = '';
      go.classList.toggle('idle', !next);
    }
    const caretTarget = () => { const i = input.selectionEnd ?? spans.length; if (!spans.length) return 0; if (i < spans.length) return spans[i].offsetLeft; const l = spans[spans.length - 1]; return l.offsetLeft + l.offsetWidth; };
    input.addEventListener('input', sync);
    input.addEventListener('focus', () => { focused = true; field.classList.add('focus'); });
    input.addEventListener('blur', () => { focused = false; field.classList.remove('focus'); });
    ['keydown', 'keyup', 'click', 'select'].forEach(ev => input.addEventListener(ev, () => { lastMove = performance.now(); }));
    field.addEventListener('submit', e => {
      e.preventDefault(); if (busy) return;
      const val = input.value.trim();
      if (!RE.test(val)) {
        spans.forEach((s, i) => { s.classList.remove('in', 'nope'); void s.offsetWidth; s.style.setProperty('--d', i * 14 + 'ms'); s.classList.add('nope'); });
        field.classList.add('err'); help.classList.add('err'); help.textContent = val ? A('err') : A('err-empty'); shake.v += 420; input.focus(); return;
      }
      busy = true;
      spans.forEach((s, i) => { s.classList.remove('in', 'nope'); void s.offsetWidth; s.style.setProperty('--d', i * 16 + 'ms'); s.classList.add('fly'); });
      after(.25 + spans.length * .016, () => {
        W.x = el.clientWidth; W.v = 0; tune(W, 300, 20); W.t = OKW;
        $('.done span').textContent = (A('ok') || '').replace('{last4}', val.slice(-4));
        field.classList.add('ok'); help.textContent = ''; input.blur();
        const out = el.querySelector('[data-ms-out]'); if (out) { Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(out, val.slice(-4)); out.dispatchEvent(new Event('input', { bubbles: true })); }
      });
      after(2.8 + spans.length * .016, reset);
    });
    function reset() {
      field.classList.remove('ok'); tune(W, 240, 20); W.t = el.clientWidth;
      after(.6, () => { W.x = W.t = 0; W.v = 0; });
      input.value = ''; prev = ''; spans.forEach(s => s.remove()); spans = []; help.textContent = ''; go.classList.add('idle'); busy = false;
    }
    Motion.register({ el, frame(dt) { C.t = caretTarget(); LB.t = focused || input.value ? 1 : 0; step(C, dt); step(LB, dt); step(W, dt); step(shake, dt); }, render() {
      const box = layer.parentElement.clientWidth, want = Math.max(0, C.t - box + 6);
      scroll += (want - scroll) * .25; if (Math.abs(want - scroll) < .3) scroll = want;
      layer.style.transform = `translateX(${-scroll}px)`; input.scrollLeft = scroll;
      const speed = Math.abs(C.v), stretch = Math.min(speed / 80, 7);
      caret.style.width = 2 + stretch + 'px';
      caret.style.transform = `translateX(${C.x - scroll - (C.v > 0 ? stretch : 0)}px)`;
      const idle = performance.now() - lastMove > 550 && speed < 5;
      caret.style.opacity = focused && !busy ? 1 : 0; caret.classList.toggle('blink', focused && idle);
      const f = LB.x; label.style.transform = `translateY(${-13 * f}px) scale(${1 - .3 * f})`;
      field.style.width = W.x > 1 ? W.x + 'px' : ''; field.style.transform = `translateX(${shake.x}px)`;
    } });
    return { update() {} };
  });

  // ================= Morph Island (recording indicator) =================
  // One pill whose width, height and radius are springs (width 380 24 stiffer than height 300 22),
  // content cross-fades with blur while the shape morphs. data-state picks the activity.
  css('ms-island', `[data-ms-island]{position:relative;width:126px;height:36px;border-radius:18px;background:var(--ms-object,#2c2c2c);overflow:hidden;cursor:pointer;will-change:width,height,transform}
[data-ms-island] .ic{position:absolute;left:50%;top:50%;display:flex;align-items:center;opacity:0;filter:blur(6px);transform:translate(-50%,-50%) scale(.9);transition:opacity .14s ease,filter .14s ease,transform .2s ease;pointer-events:none;white-space:nowrap}
[data-ms-island] .ic.on{opacity:1;filter:none;transform:translate(-50%,-50%) scale(1);pointer-events:auto;transition:opacity .35s ease .09s,filter .35s ease .09s,transform .6s cubic-bezier(.16,1,.3,1) .09s}`);
  def('[data-ms-island]', el => {
    const SIZE = JSON.parse(el.getAttribute('data-sizes') || '{}');
    const contents = [...el.querySelectorAll('[data-s]')];
    const W = S(126, 380, 24), H = S(36, 300, 22), press = S(1, 520, 18);
    let state = null;
    const go = next => {
      const sz = SIZE[next] || [126, 36];
      if (state === null) { W.x = W.t = sz[0]; H.x = H.t = sz[1]; }
      else if (next === state) { press.v -= 2; return; }
      else { const grow = sz[0] * sz[1] > W.t * H.t; tune(W, 380, 24); tune(H, 300 * (grow ? 1 : 1.3), 22); W.t = sz[0]; H.t = sz[1]; press.v -= grow ? 1.6 : 1; }
      state = next; contents.forEach(c => c.classList.toggle('on', c.dataset.s === next));
    };
    const update = () => go(el.getAttribute('data-state') || 'idle');
    el.addEventListener('pointerdown', () => { press.t = .96; });
    addEventListener('pointerup', () => { press.t = 1; });
    update();
    Motion.register({ el, frame(dt) { step(W, dt); step(H, dt); step(press, dt); }, render() {
      const hh = Math.max(H.x, 20), give = clamp(-H.v / 7000, -.05, .05);
      el.style.width = W.x * (1 + give) + 'px'; el.style.height = hh + 'px';
      el.style.borderRadius = Math.min(hh / 2, 32) + 'px'; el.style.transform = `scale(${press.x})`;
    } });
    return { update };
  });

  // ================= Date Range (snap + fade) =================
  // Calendar from date-range.html in a popover that opens on the Spring dropdown springs.
  // History looks back, so days AFTER today are the ones that cannot be picked. Russian labels.
  css('ms-cal', `[data-ms-cal]{position:relative}
[data-ms-cal] .ms-pop{position:absolute;right:0;top:52px;z-index:30;width:320px;box-sizing:border-box;padding:16px 14px 14px;border-radius:24px;background:var(--ms-surface);box-shadow:0 0 0 1px var(--ms-rim,#2a2f38),0 24px 60px rgba(0,0,0,.5);transform-origin:85% 0;visibility:hidden;will-change:transform,opacity}
[data-ms-cal] .head{display:flex;align-items:center;justify-content:space-between;padding:0 4px 0 6px;height:32px}
[data-ms-cal] .title{font-size:14px;font-weight:600;letter-spacing:-.01em;color:var(--ms-text)}
[data-ms-cal] .nav{display:flex;gap:6px}
[data-ms-cal] .arrow{width:32px;height:32px;border:0;border-radius:50%;background:var(--ms-fill-1);color:var(--ms-text);display:grid;place-items:center;cursor:pointer;transition:background-color .15s,opacity .2s}
[data-ms-cal] .arrow:hover{background:var(--ms-fill-2)}
[data-ms-cal] .arrow:disabled{opacity:.3;cursor:default;background:var(--ms-fill-1)}
[data-ms-cal] .arrow svg{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
[data-ms-cal] .week{display:grid;grid-template-columns:repeat(7,1fr);margin-top:12px;height:20px;font-size:12px;font-weight:500;color:var(--ms-muted-2);text-align:center}
[data-ms-cal] .view{position:relative;margin-top:4px;overflow:hidden;touch-action:none;user-select:none;-webkit-user-select:none;will-change:height}
[data-ms-cal] .month{position:absolute;left:0;top:0;width:100%;will-change:transform,opacity}
[data-ms-cal] .layer{position:absolute;inset:0;pointer-events:none}
[data-ms-cal] .band{position:absolute;left:0;top:0;height:36px;background:var(--ms-fill-2);opacity:0;will-change:transform,width,opacity}
[data-ms-cal] .dot{position:absolute;left:0;top:0;width:36px;height:36px;margin:-18px 0 0 -18px;border-radius:50%;background:var(--ms-inverse);color:var(--ms-on-inverse);display:grid;place-items:center;font-size:13px;font-weight:500;font-variant-numeric:tabular-nums;visibility:hidden;will-change:transform,clip-path}
[data-ms-cal] .dot.today::after{content:"";position:absolute;left:50%;bottom:2px;width:4px;height:4px;margin-left:-2px;border-radius:50%;background:var(--ms-on-inverse)}
[data-ms-cal] .day{position:absolute;left:0;top:0;height:40px;display:grid;place-items:center;cursor:pointer;font-size:13px;font-weight:500;color:var(--ms-text-2);font-variant-numeric:tabular-nums;will-change:transform;transition:color .19s cubic-bezier(.55,.055,.675,.19)}
[data-ms-cal] .day.in{color:var(--ms-text);transition-timing-function:cubic-bezier(.215,.61,.355,1)}
[data-ms-cal] .day.past{color:var(--ms-muted-2);opacity:.45;cursor:default}
[data-ms-cal] .day.today::after{content:"";position:absolute;left:50%;bottom:4px;width:4px;height:4px;margin-left:-2px;border-radius:50%;background:var(--ms-muted)}
[data-ms-cal] .foot{display:flex;align-items:center;justify-content:space-between;margin-top:10px;padding:0 4px 0 6px;height:32px}
[data-ms-cal] .sum{font-size:13px;font-weight:500;color:var(--ms-text-2)}
[data-ms-cal] .chip{height:28px;padding:0 12px;border-radius:999px;background:color-mix(in srgb,var(--ms-green) 18%,transparent);color:var(--ms-green-text);display:grid;place-items:center;font-size:12px;font-weight:600;opacity:0;will-change:transform,opacity}
[data-ms-cal] .roll{display:inline-grid;overflow:hidden}
[data-ms-cal] .roll span{grid-area:1/1;white-space:nowrap;will-change:transform,opacity,filter}`);
  def('[data-ms-cal]', el => {
    const btn = el.querySelector('[data-ms-cal-btn]'), out = el.querySelector('[data-ms-out]');
    const pop = h(`<div class="ms-pop" role="dialog" aria-label="Период"><div class="head"><span class="title roll"></span><div class="nav"><button type="button" class="arrow prev" aria-label="Предыдущий месяц"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M14.5 6l-6 6 6 6"/></svg></button><button type="button" class="arrow next" aria-label="Следующий месяц"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9.5 6l6 6-6 6"/></svg></button></div></div>
<div class="week"><span>Пн</span><span>Вт</span><span>Ср</span><span>Чт</span><span>Пт</span><span>Сб</span><span>Вс</span></div><div class="view" role="grid" aria-label="Выберите начало и конец периода"></div><div class="foot"><span class="sum roll"></span><span class="chip"><span class="roll nights"></span></span></div></div>`);
    el.appendChild(pop);
    const view = pop.querySelector('.view'), prev = pop.querySelector('.prev'), next = pop.querySelector('.next'), chip = pop.querySelector('.chip');
    const T = { fade: [420, 32], soft: [260, 24], push: [420, 41] };
    const mk = (x, t) => { const s = S(x, ...t); tune(s, ...t); return s; };
    const f2 = n => n.toFixed(2);
    const reduce = Motion.reduce, FADE = .19, PREVIEW = .5, CAP = 18, CH = 40, R = 18;
    let clock = 0;
    const outE = u => 1 - Math.pow(1 - u, 3), innE = u => u * u * u;
    const F = (x = 0) => ({ from: x, to: x, t0: -1e3 });
    const val = f => { const u = reduce ? 1 : clamp((clock - f.t0) / FADE, 0, 1); return f.from + (f.to - f.from) * (f.to >= f.from ? outE(u) : innE(u)); };
    const fadeTo = (f, to) => { if (f.to === to) return; f.from = val(f); f.to = to; f.t0 = clock; };
    const snap = (f, x) => { f.from = f.to = x; f.t0 = -1e3; };
    const isDone = f => clock - f.t0 >= FADE;
    function roller(e) {
      const a = e.appendChild(document.createElement('span')), b = e.appendChild(document.createElement('span'));
      const P = mk(0, T.fade); let cur = a, old = b, dir = 1;
      return {
        set(t, d = 1) { if (cur.textContent === t) return; if (P.x > .02 && cur.textContent) { cur.textContent = t; return; } dir = d; old.textContent = t; [cur, old] = [old, cur]; P.x = P.t = 1; P.v = 0; P.t = 0; },
        put(t) { cur.textContent = t; old.textContent = ''; P.x = P.t = P.v = 0; },
        frame: dt => step(P, dt),
        render() { const p = clamp(P.x, 0, 1);
          cur.style.transform = `translateY(${f2(p * 100 * dir)}%)`; cur.style.opacity = (1 - p).toFixed(3); cur.style.filter = `blur(${f2(p * 2)}px)`; cur.style.visibility = 'visible';
          old.style.transform = `translateY(${f2((p - 1) * 100 * dir)}%)`; old.style.opacity = p.toFixed(3); old.style.filter = `blur(${f2((1 - p) * 2)}px)`; old.style.visibility = p < .002 ? 'hidden' : 'visible'; },
      };
    }
    const title = roller(pop.querySelector('.title')), sum = roller(pop.querySelector('.sum')), nights = roller(pop.querySelector('.nights'));
    // three months up to today; day numbers count real days from the first one
    const now = new Date(), TY = now.getFullYear(), TM = now.getMonth();
    const YM = [-2, -1, 0].map(k => { const d = new Date(TY, TM + k, 1); return [d.getFullYear(), d.getMonth()]; });
    const BASE = Date.UTC(YM[0][0], YM[0][1], 1);
    const MONTHS = YM.map(([y, m]) => {
      const d0 = new Date(Date.UTC(y, m, 1)), len = new Date(Date.UTC(y, m + 1, 0)).getUTCDate();
      const nm = d0.toLocaleString('ru', { month: 'long', timeZone: 'UTC' });
      return { name: nm[0].toUpperCase() + nm.slice(1), short: d0.toLocaleString('ru', { month: 'short', timeZone: 'UTC' }).replace('.', ''), offset: (d0.getUTCDay() + 6) % 7, len, year: y, first: Math.round((Date.UTC(y, m, 1) - BASE) / 864e5) };
    });
    const TODAY = Math.round((Date.UTC(TY, TM, now.getDate()) - BASE) / 864e5);
    const monthOf = d => MONTHS.findIndex(M => d >= M.first && d < M.first + M.len);
    const label = d => { const M = MONTHS[monthOf(d)]; return (d - M.first + 1) + ' ' + M.short; };
    const plural = n => n % 10 === 1 && n % 100 !== 11 ? 'день' : n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 10 || n % 100 >= 20) ? 'дня' : 'дней';
    let a = null, b = null, hover = null, mode = 'idle', drag = false, mi = MONTHS.length - 1, active = null;
    const bands = [], dots = [], live = [];
    const Hh = mk(5 * CH, T.soft), CHIP = F(0);
    const band = () => bands.find(x => x.live);
    const killBand = () => { const x = band(); if (x) { x.live = false; fadeTo(x.f, 0); } };
    function setPreview(e) { let x = band(); if (e === null || e <= a) { if (x && x.f.to !== 1) { x.live = false; snap(x.f, 0); } return; } if (!x) { x = { a, b: e, f: F(0), live: true }; bands.push(x); } x.a = a; x.b = e; snap(x.f, PREVIEW); }
    function commitBand() { let x = band(); if (!x) { x = { a, b, f: F(0), live: true }; bands.push(x); } x.a = a; x.b = b; fadeTo(x.f, 1); }
    function setDot(role, d) {
      const m = dots.find(x => x.role === role); if (m && m.d === d) { fadeTo(m.f, 1); return; }
      if (m) { m.role = null; fadeTo(m.f, 0); } if (d === null) return;
      let n = dots.find(x => x.role === null && x.d === d); if (!n) { n = { d, f: F(0), role }; dots.push(n); } n.role = role; fadeTo(n.f, 1);
    }
    const emit = () => { if (!out) return; const s = a === null || b === null ? '' : [a, b].map(d => BASE / 864e5 + d).join('|') + '|' + rangeText(); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(out, s); out.dispatchEvent(new Event('input', { bubbles: true })); };
    const rangeText = () => { const same = monthOf(a) === monthOf(b); return same ? (a - MONTHS[monthOf(a)].first + 1) + '–' + label(b) : label(a) + ' – ' + label(b); };
    function texts() {
      if (a === null) sum.set('Выберите начало');
      else if (b === null) sum.set(label(a) + ', конец?');
      else sum.set(rangeText());
      if (b !== null) { const n = b - a + 1, t = n + ' ' + plural(n); if (val(CHIP) < .02) nights.put(t); else nights.set(t); fadeTo(CHIP, 1); } else fadeTo(CHIP, 0);
      paint();
    }
    function build(i) {
      const M = MONTHS[i], e = view.appendChild(document.createElement('div')); e.className = 'month';
      const rows = Math.ceil((M.offset + M.len) / 7);
      const bl = e.appendChild(document.createElement('div')); bl.className = 'layer';
      const cells = Array.from({ length: M.len }, (_, k) => {
        const c = e.appendChild(document.createElement('div')); c.className = 'day'; c.textContent = k + 1;
        const d = M.first + k; c.setAttribute('role', 'gridcell'); c.setAttribute('aria-label', label(d));
        if (d > TODAY) c.classList.add('past'); if (d === TODAY) c.classList.add('today');
        return { e: c, d, col: (M.offset + k) % 7, row: Math.floor((M.offset + k) / 7) };
      });
      const dl = e.appendChild(document.createElement('div')); dl.className = 'layer';
      return { M, el: e, rows, bl, dl, bandEls: [], dotEls: [], cells, X: mk(0, T.push), A: mk(1, T.push) };
    }
    const cw = () => view.clientWidth / 7;
    const place = o => { const w = cw(); o.cells.forEach(c => { c.e.style.width = f2(w) + 'px'; c.e.style.transform = `translate(${f2(c.col * w)}px,${c.row * CH}px)`; }); };
    const track = (o, d) => (o.M.offset + d - o.M.first) * cw() + cw() / 2;
    function paint() { const x = band(), on = x && x.f.to === 1; live.forEach(o => o.cells.forEach(c => c.e.classList.toggle('in', !!on && c.d >= x.a && c.d <= x.b))); }
    function goM(i, dir) {
      if (i < 0 || i >= MONTHS.length || i === mi) return;
      const old = active, W = view.clientWidth; old.X.t = -dir * W; old.A.t = 0;
      after(.9, () => { old.el.remove(); live.splice(live.indexOf(old), 1); });
      mi = i; active = build(i); live.push(active); place(active); paint();
      active.X.x = old.X.x + dir * W; active.X.t = 0; active.X.v = old.X.v; active.A.x = .4; active.A.t = 1; active.A.v = 0;
      Hh.t = active.rows * CH; title.set(MONTHS[i].name + ' ' + MONTHS[i].year, dir);
      prev.disabled = mi === 0; next.disabled = mi === MONTHS.length - 1;
    }
    prev.onclick = () => goM(mi - 1, -1); next.onclick = () => goM(mi + 1, 1);
    const dayAt = e => { const r = view.getBoundingClientRect(), w = cw(), col = Math.floor((e.clientX - r.left - active.X.x) / w), row = Math.floor((e.clientY - r.top) / CH); const c = active.cells.find(c => c.col === col && c.row === row); return c && c.d <= TODAY ? c.d : null; };
    function clear(silent) { killBand(); setDot('a', null); setDot('b', null); a = b = hover = null; mode = 'idle'; drag = false; texts(); if (!silent) emit(); }
    function commit(d) { b = d; hover = null; mode = 'done'; drag = false; commitBand(); setDot('b', b); texts(); emit(); }
    function down(d) {
      if (d === null) return;
      if (mode !== 'idle' && d === a) { clear(); return; }
      if (mode === 'end' && d > a) { commit(d); return; }
      killBand(); setDot('b', null); a = d; b = null; hover = null; mode = 'end'; drag = true; setDot('a', a); texts();
    }
    const move = d => { if (mode !== 'end' || d === hover) return; hover = d; setPreview(d); };
    const up = () => { if (!drag) return; drag = false; if (mode === 'end' && hover !== null && hover > a) commit(hover); };
    view.addEventListener('pointerdown', e => { view.setPointerCapture(e.pointerId); down(dayAt(e)); });
    view.addEventListener('pointermove', e => { if (!drag && !(e.pointerType === 'mouse' && mode === 'end')) return; move(dayAt(e)); });
    view.addEventListener('pointerleave', e => { if (!drag && e.pointerType === 'mouse' && mode === 'end') move(null); });
    view.addEventListener('pointerup', up); view.addEventListener('pointercancel', up);
    // popover: Spring dropdown springs (height-free version: scale + fade)
    const O = S(0, 400, 34), Pm = S(0, 300, 23); let open = false;
    const setOpen = o => { open = o; O.t = o ? 1 : 0; Pm.t = o ? 1 : 0; btn.setAttribute('aria-expanded', o); if (o) live.forEach(place); };
    btn.addEventListener('click', () => setOpen(!open));
    addEventListener('pointerdown', e => { if (open && e.isTrusted && !e.composedPath().includes(el)) setOpen(false); }, true);
    el.addEventListener('keydown', e => { if (e.key === 'Escape' && open) { setOpen(false); btn.focus(); } });
    // the screen cleared the period (its × button): clear here too, only on that change
    let lastV = el.getAttribute('data-v') || '';
    const update = () => { const v = el.getAttribute('data-v') || ''; if (v === lastV) return; lastV = v; if (v === '' && a !== null) clear(true); };
    active = build(mi); live.push(active); place(active); Hh.x = Hh.t = active.rows * CH;
    title.set(MONTHS[mi].name + ' ' + MONTHS[mi].year); texts(); next.disabled = true;
    Motion.register({ el, frame(dt) {
      clock += dt; step(Hh, dt); step(O, dt); step(Pm, dt); title.frame(dt); sum.frame(dt); nights.frame(dt);
      live.forEach(o => { step(o.X, dt); step(o.A, dt); });
      for (let i = bands.length - 1; i >= 0; i--) if (!bands[i].live && isDone(bands[i].f) && val(bands[i].f) < .001) bands.splice(i, 1);
      for (let i = dots.length - 1; i >= 0; i--) if (dots[i].role === null && isDone(dots[i].f)) dots.splice(i, 1);
    }, render() {
      const o = clamp(O.x, 0, 1);
      pop.style.opacity = o.toFixed(3); pop.style.visibility = o < .01 && !open ? 'hidden' : 'visible'; pop.style.pointerEvents = open ? 'auto' : 'none';
      pop.style.transform = `translateY(${((1 - Pm.x) * -8).toFixed(2)}px) scale(${(.9 + .1 * clamp(Pm.x, 0, 1.06)).toFixed(4)},${(.6 + .4 * clamp(Pm.x, 0, 1.06)).toFixed(4)})`;
      if (o < .01 && !open) return;
      view.style.height = f2(Hh.x) + 'px';
      const cp = val(CHIP); chip.style.opacity = cp.toFixed(3); chip.style.transform = `scale(${f2(.9 + .1 * cp)})`;
      title.render(); sum.render(); nights.render();
      const w = cw(), rowLen = 7 * w;
      live.forEach(oo => {
        oo.el.style.transform = `translateX(${f2(oo.X.x)}px)`; oo.el.style.opacity = clamp(oo.A.x, 0, 1).toFixed(3);
        const m0 = oo.M.offset * w, m1 = (oo.M.offset + oo.M.len) * w;
        bands.forEach((x, i) => {
          const els = oo.bandEls[i] || (oo.bandEls[i] = Array.from({ length: oo.rows }, () => { const e = oo.bl.appendChild(document.createElement('span')); e.className = 'band'; return e; }));
          const al = val(x.f), sy = .9 + .1 * clamp(al / PREVIEW, 0, 1);
          const lo0 = track(oo, x.a) - CAP, hi0 = track(oo, x.b) + CAP, lo = Math.max(lo0, m0), hi = Math.min(hi0, m1);
          els.forEach((e, r) => {
            const r0 = r * rowLen, l = Math.max(lo, r0 + 2), rr = Math.min(hi, r0 + rowLen - 2);
            if (al < .002 || rr - l < 1) { e.style.opacity = 0; return; }
            e.style.opacity = al.toFixed(3); e.style.width = f2(rr - l) + 'px';
            e.style.transform = `translate(${f2(l - r0)}px,${r * CH + 2}px) scaleY(${sy.toFixed(4)})`;
            const capL = l === lo0 ? CAP : 8, capR = rr === hi0 ? CAP : 8; e.style.borderRadius = `${capL}px ${capR}px ${capR}px ${capL}px`;
          });
        });
        for (let i = bands.length; i < oo.bandEls.length; i++) oo.bandEls[i].forEach(e => { e.style.opacity = 0; });
        dots.forEach((x, i) => {
          const e = oo.dotEls[i] || (oo.dotEls[i] = oo.dl.appendChild(document.createElement('span')));
          e.className = 'dot' + (x.d === TODAY ? ' today' : '');
          const p = val(x.f), k = x.d - oo.M.first;
          if (p < .002 || k < 0 || k >= oo.M.len) { e.style.visibility = 'hidden'; return; }
          const n = String(k + 1); if (e.textContent !== n) e.textContent = n;
          const x0 = track(oo, x.d), row = Math.floor(x0 / rowLen);
          e.style.visibility = 'visible'; e.style.transform = `translate(${f2(x0 - row * rowLen)}px,${row * CH + CH / 2}px)`; e.style.clipPath = `circle(${f2(R * p)}px at 50% 50%)`;
        });
        for (let i = dots.length; i < oo.dotEls.length; i++) oo.dotEls[i].style.visibility = 'hidden';
      });
    } });
    return { update };
  });

  // ================= Lucide Animated icons =================
  // [data-ms-icon="name"] renders the icon from motion/icons.js; hovering the button or link around it
  // plays the original variants ("animate"), leaving plays them back ("normal"). Motion defaults kept:
  // a single target on a transform is a spring 500 25, keyframes are a 0.8s tween, opacity a 0.3s tween.
  const bez = (x1, y1, x2, y2) => { const cx = 3 * x1, bx = 3 * (x2 - x1) - cx, ax = 1 - cx - bx, cy = 3 * y1, by = 3 * (y2 - y1) - cy, ay = 1 - cy - by;
    const sx = t => ((ax * t + bx) * t + cx) * t, sy = t => ((ay * t + by) * t + cy) * t, dx = t => (3 * ax * t + 2 * bx) * t + cx;
    return x => { if (x <= 0 || x >= 1) return x; let t = x; for (let i = 0; i < 8; i++) { const e = sx(t) - x, d = dx(t); if (Math.abs(e) < 1e-5 || !d) break; t -= e / d; } return sy(clamp(t, 0, 1)); }; };
  const EASES = { linear: t => t, easeIn: bez(.42, 0, 1, 1), easeOut: bez(0, 0, .58, 1), easeInOut: bez(.42, 0, .58, 1), circOut: t => Math.sqrt(1 - (t - 1) * (t - 1)), backOut: bez(.33, 1.53, .69, .99), anticipate: bez(.36, 0, .66, -.56) };
  const easeOf = e => Array.isArray(e) && typeof e[0] === 'number' ? bez(...e) : EASES[e] || EASES.easeOut;
  const num = v => typeof v === 'number' ? v : parseFloat(v);
  const nums = s => (String(s).match(/-?\d*\.?\d+(e-?\d+)?/g) || []).map(Number);
  const lerpStr = (a, b, t) => { const na = nums(a), nb = nums(b); if (na.length !== nb.length) return t < .5 ? a : b; let i = 0; return String(b).replace(/-?\d*\.?\d+(e-?\d+)?/g, () => { const v = na[i] + (nb[i] - na[i]) * t; i++; return +v.toFixed(3); }); };
  const TF = ['x', 'y', 'translateX', 'translateY', 'rotate', 'scale', 'scaleX', 'scaleY'];
  const ATTR = ['d', 'x1', 'x2', 'y1', 'y2', 'fill'];
  const iconNodes = [];
  function iconAnim(node, state, extraDelay) {
    const m = node.m, v = m.variants && m.variants[state]; if (!v) return;
    const base = Object.assign({}, m.transition || {}, v.transition || {});
    Object.keys(v).forEach(k => {
      if (k === 'transition' || k === 'originX' || k === 'originY') return;
      const tr = Object.assign({}, base, base[k] && typeof base[k] === 'object' ? base[k] : {});
      let target = v[k]; const kf = Array.isArray(target);
      const cur = node.val[k];
      const delay = (num(tr.delay) || 0) + (extraDelay || 0);
      const isNum = !(k === 'd' || k === 'fill');
      let a;
      if (!kf && isNum && (tr.type === 'spring' || (!tr.type && !tr.duration && !tr.ease && TF.includes(k)))) {
        let k1 = tr.stiffness || 500, c1 = tr.damping != null ? tr.damping : 25, mass = tr.mass || 1;
        if (tr.type === 'spring' && tr.duration && !tr.stiffness) { k1 = Math.pow(2 * Math.PI / tr.duration, 2); c1 = 2 * (1 - (tr.bounce != null ? tr.bounce : .25)) * Math.sqrt(k1); }
        a = { kind: 'spring', s: { x: num(cur != null ? cur : target), v: node.vel[k] || 0, t: num(target), k: k1 / mass, c: c1 / mass }, delay };
      } else {
        const frames = kf ? target.slice() : [cur != null ? cur : target, target];
        if (frames[0] === null || frames[0] === undefined) frames[0] = cur;
        const dur = tr.duration != null ? num(tr.duration) : kf ? .8 : .3;
        a = { kind: 'tween', frames, times: tr.times, ease: easeOf(tr.ease || (kf ? 'easeInOut' : 'easeOut')), dur: Math.max(dur, .001), t: 0, delay, repeat: tr.repeat === Infinity || tr.repeat === 'Infinity' ? Infinity : (tr.repeat || 0), isNum };
      }
      node.anims[k] = a;
    });
    // children of a parent variant with staggerChildren / delayChildren
    if (base.staggerChildren || base.delayChildren) node.kids.forEach((c, i) => c.m && iconAnim(c, state, (num(base.delayChildren) || 0) + i * (num(base.staggerChildren) || 0)));
  }
  function iconStep(node, dt) {
    Object.keys(node.anims).forEach(k => {
      const a = node.anims[k];
      if (a.delay > 0) { a.delay -= dt; return; }
      if (a.kind === 'spring') { const s = a.s; step(s, dt); node.val[k] = s.x; node.vel[k] = s.v; if (Math.abs(s.x - s.t) < .001 && Math.abs(s.v) < .01) { node.val[k] = s.t; node.vel[k] = 0; delete node.anims[k]; } return; }
      a.t += dt; let p = a.t / a.dur;
      if (p >= 1 && a.repeat > 0) { a.repeat--; a.t = 0; p = 0; }
      p = clamp(p, 0, 1);
      const fr = a.frames, n = fr.length - 1, times = a.times || fr.map((_, i) => i / n);
      let i = 0; while (i < n - 1 && p > times[i + 1]) i++;
      const lp = times[i + 1] === times[i] ? 1 : clamp((p - times[i]) / (times[i + 1] - times[i]), 0, 1), e = a.ease(lp);
      node.val[k] = a.isNum ? num(fr[i]) + (num(fr[i + 1]) - num(fr[i])) * e : lerpStr(fr[i], fr[i + 1], e);
      if (p >= 1 && !a.repeat) delete node.anims[k];
    });
    node.kids.forEach(c => iconStep(c, dt));
  }
  function iconPaint(node) {
    if (node.m) {
      const v = node.val, el = node.el;
      const tx = (num(v.x) || 0) + (num(v.translateX) || 0), ty = (num(v.y) || 0) + (num(v.translateY) || 0);
      const sc = v.scale != null ? num(v.scale) : 1, sx = (v.scaleX != null ? num(v.scaleX) : 1) * sc, sy = (v.scaleY != null ? num(v.scaleY) : 1) * sc;
      const r = num(v.rotate) || 0;
      el.style.transform = `translate(${tx.toFixed(3)}px,${ty.toFixed(3)}px) scale(${sx.toFixed(4)},${sy.toFixed(4)}) rotate(${r.toFixed(3)}deg)`;
      if (v.opacity != null) el.style.opacity = clamp(num(v.opacity), 0, 1).toFixed(3);
      if (v.pathLength != null || v.pathOffset != null) {
        const pl = clamp(v.pathLength != null ? num(v.pathLength) : 1, 0, 1), po = num(v.pathOffset) || 0;
        el.setAttribute('pathLength', '1'); el.style.strokeDasharray = `${pl.toFixed(4)} 1`; el.style.strokeDashoffset = (-po).toFixed(4);
        el.style.visibility = pl <= .001 ? 'hidden' : '';
      }
      ATTR.forEach(k => { if (v[k] != null) el.setAttribute(k, v[k]); });
    }
    node.kids.forEach(iconPaint);
  }
  function iconBuild(j, size) {
    const NS = 'http://www.w3.org/2000/svg';
    const make = d => {
      const el = document.createElementNS(NS, d.tag);
      Object.entries(d.a || {}).forEach(([k, v]) => el.setAttribute(k, v));
      const node = { el, m: d.m, val: {}, vel: {}, anims: {}, kids: [] };
      if (d.m && d.m.variants) {
        const init = d.m.variants[typeof d.m.initial === 'string' ? d.m.initial : 'normal'] || {};
        Object.keys(init).forEach(k => { if (k !== 'transition') node.val[k] = Array.isArray(init[k]) ? init[k][init[k].length - 1] : init[k]; });
        const st = d.m.variants.normal || {};
        const ox = init.originX != null ? init.originX : st.originX, oy = init.originY != null ? init.originY : st.originY;
        el.style.transformBox = 'fill-box';
        el.style.transformOrigin = `${ox != null ? (typeof ox === 'number' ? ox * 100 + '%' : ox) : '50%'} ${oy != null ? (typeof oy === 'number' ? oy * 100 + '%' : oy) : '50%'}`;
      }
      (d.k || []).forEach(c => { const ch = make(c); node.kids.push(ch); el.appendChild(ch.el); });
      return node;
    };
    const root = make(j); root.el.setAttribute('width', size); root.el.setAttribute('height', size); root.el.setAttribute('aria-hidden', 'true');
    root.el.style.flex = 'none'; root.el.style.overflow = 'visible';
    return root;
  }
  const iconAll = (node, state) => { if (node.m) iconAnim(node, state); node.kids.forEach(c => iconAll(c, state)); };
  def('[data-ms-icon]', el => {
    let j = (window.MS_ICONS || {})[el.getAttribute('data-ms-icon')];
    // no animated version of this icon: draw the static Lucide path given in data-d
    if (!j && el.getAttribute('data-d')) j = { tag: 'svg', a: { fill: 'none', stroke: 'currentColor', 'stroke-width': '2', 'stroke-linecap': 'round', 'stroke-linejoin': 'round', viewBox: '0 0 24 24' }, k: [{ tag: 'path', a: { d: el.getAttribute('data-d') }, k: [] }] };
    if (!j) return { update() {} };
    const size = +el.getAttribute('data-size') || 18;
    let root = iconBuild(j, size); el.textContent = ''; el.appendChild(root.el);
    let name = el.getAttribute('data-ms-icon');
    el.style.display = 'inline-flex'; el.style.flex = 'none';
    const host = el.closest('button,a,[data-ms-icon-host]') || el;
    let state = 'normal';
    const play = s => { if (s === state || Motion.reduce || Motion.level < 2) return; state = s; iconAll(root, s); };
    host.addEventListener('pointerenter', () => play('animate'));
    host.addEventListener('pointerleave', () => play('normal'));
    host.addEventListener('focus', () => play('animate')); host.addEventListener('blur', () => play('normal'));
    const update = () => {
      const n2 = el.getAttribute('data-ms-icon');
      if (n2 !== name && (window.MS_ICONS || {})[n2]) { name = n2; root = iconBuild(window.MS_ICONS[n2], size); el.textContent = ''; el.appendChild(root.el); state = 'normal'; iconPaint(root); }
      const f = el.getAttribute('data-play'); if (f === '1') { state = 'x'; play('animate'); } else if (f === '0') play('normal'); };
    iconPaint(root);
    const running = n => Object.keys(n.anims).length > 0 || n.kids.some(running);
    let was = true; // paint only while something moves, plus the frame where it stops
    Motion.register({ el, busy: () => running(root), frame(dt) { iconStep(root, dt); }, render() { const r = running(root); if (r || was) iconPaint(root); was = r; } });
    return { update };
  });

  // ================= Rolling value =================
  css('ms-num', `[data-ms-num]{position:relative;display:inline-grid;overflow:hidden;font-variant-numeric:tabular-nums}
[data-ms-num]>span{grid-area:1/1;text-align:center;white-space:nowrap;will-change:transform,opacity,filter}
[data-ms-num][data-align="left"]{justify-items:start}[data-ms-num][data-align="left"]>span{text-align:left}`);
  def('[data-ms-num]', el => {
    el.textContent = ''; const a = el.appendChild(document.createElement('span')), b = el.appendChild(document.createElement('span'));
    const P = S(0, 420, 32); let cur = a, old = b, dir = 1, val = null;
    const update = () => {
      const v = el.getAttribute('data-v') || ''; if (v === val) return;
      if (val === null) { cur.textContent = v; val = v; return; }
      dir = parseFloat(v) >= parseFloat(val) ? 1 : -1; val = v;
      old.textContent = v; [cur, old] = [old, cur]; P.x = 1; P.v = 0; P.t = 0;
    };
    update();
    Motion.register({ el, frame(dt) { step(P, dt); }, render() {
      const p = clamp(P.x, 0, 1);
      cur.style.transform = `translateY(${(p * 100 * dir).toFixed(2)}%)`; cur.style.opacity = (1 - p).toFixed(3); cur.style.filter = p > .01 ? `blur(${(p * 2).toFixed(2)}px)` : ''; cur.style.visibility = 'visible';
      old.style.transform = `translateY(${((p - 1) * 100 * dir).toFixed(2)}%)`; old.style.opacity = p.toFixed(3); old.style.visibility = p < .002 ? 'hidden' : 'visible';
    } });
    return { update };
  });

  // ================= Step Progress =================
  css('ms-steps', `[data-ms-steps] .ms-track{position:relative;height:32px;margin:0 14px}
[data-ms-steps] .ms-track::before{content:"";position:absolute;left:0;right:0;top:14px;height:4px;border-radius:2px;background:var(--ms-fill-3)}
[data-ms-steps] .ms-bar{position:absolute;left:0;top:14px;height:4px;border-radius:2px;background:var(--ms-green);will-change:width}
[data-ms-steps] .ms-dots{position:absolute;inset:0}
[data-ms-steps] .ms-dot{position:absolute;top:0;width:32px;height:32px;margin-left:-16px;border-radius:50%;background:var(--ms-surface);color:var(--ms-muted);display:grid;place-items:center;font-size:13px;font-weight:600;will-change:transform}
[data-ms-steps] .ms-dot b{position:absolute;font-weight:inherit}
[data-ms-steps] .ms-dot svg{position:absolute;width:16px;height:16px;fill:none;stroke:var(--ms-on-green);stroke-width:2.8;stroke-linecap:round;stroke-linejoin:round}
[data-ms-steps] .ms-names{position:relative;height:18px;margin:10px 14px 0}
[data-ms-steps] .ms-names span{position:absolute;top:0;transform:translateX(-50%);font-size:12px;color:var(--ms-muted);white-space:nowrap;transition:color .3s}
[data-ms-steps] .ms-names span.on{color:var(--ms-text)}`);
  def('[data-ms-steps]', el => {
    const NAMES = (el.getAttribute('data-names') || '').split(','), N = NAMES.length;
    el.insertAdjacentHTML('beforeend', '<div class="ms-track"><span class="ms-bar"></span><div class="ms-dots"></div></div><div class="ms-names"></div>');
    const bar = el.querySelector('.ms-bar'), dotsEl = el.querySelector('.ms-dots'), namesEl = el.querySelector('.ms-names');
    const steps = NAMES.map((name, i) => {
      const d = document.createElement('span'); d.className = 'ms-dot'; d.style.left = (i / (N - 1) * 100) + '%';
      const num = document.createElement('b'); num.textContent = i + 1; d.appendChild(num);
      d.insertAdjacentHTML('beforeend', `<svg viewBox="0 0 24 24"><path d="${CHECK}"/></svg>`);
      const path = d.querySelector('path'); path.style.strokeDasharray = 22; dotsEl.appendChild(d);
      const nm = document.createElement('span'); nm.textContent = name; nm.style.left = (i / (N - 1) * 100) + '%'; namesEl.appendChild(nm);
      return { d, num, path, nm, f: S(0, 260, 24), c: S(0, 140, 20), p: S(1, 500, 14), on: S(0, 300, 26) };
    });
    const L = S(0, 160, 22); let cur = -1;
    function go(i) {
      i = clamp(i, 0, N); if (i === cur) return; cur = i;
      L.t = Math.min(i, N - 1) / (N - 1);
      steps.forEach((s, k) => {
        const dn = k < i; s.f.t = dn ? 1 : 0; s.on.t = k === i ? 1 : 0; s.nm.classList.toggle('on', k <= i);
        if (dn) after(.12, () => { s.c.t = 1; }); else s.c.t = 0;
      });
      if (steps[i]) { steps[i].p.x = .7; steps[i].p.v = 6; } else { const s = steps[N - 1]; s.p.x = .7; s.p.v = 6; }
    }
    const update = () => go(+el.getAttribute('data-cur') || 0);
    update();
    Motion.register({ el, frame(dt) { step(L, dt); steps.forEach(s => { step(s.f, dt); step(s.c, dt); step(s.p, dt); step(s.on, dt); }); }, render() {
      bar.style.width = (clamp(L.x, 0, 1) * 100).toFixed(3) + '%';
      steps.forEach(s => {
        const f = clamp(s.f.x, 0, 1), o = clamp(s.on.x, 0, 1);
        s.d.style.background = f > .01 ? `color-mix(in srgb, var(--ms-green) ${(f * 100).toFixed(1)}%, var(--ms-surface))` : o > .01 ? `color-mix(in srgb, var(--ms-inverse) ${(o * 100).toFixed(1)}%, var(--ms-surface))` : '';
        s.d.style.color = o > .5 ? 'var(--ms-on-inverse)' : '';
        s.num.style.opacity = (1 - f).toFixed(3);
        s.path.style.strokeDashoffset = (22 * (1 - clamp(s.c.x, 0, 1))).toFixed(2);
        s.d.style.transform = `scale(${s.p.x.toFixed(4)})`;
      });
    } });
    return { update };
  });

  // ================= Notification Stack (Kokonut) =================
  // PEEK 10, VISIBLE_BEHIND 2, GAP 8; cards behind scale 1 - depth * .05 and are bottom aligned so a strip
  // of each peeks out; hover or focus fans the stack out; 300ms cubic-bezier(.23,1,.32,1); swipe a card away.
  css('ms-stack', `[data-ms-stack]{position:relative;outline:none;transition:height .3s cubic-bezier(.23,1,.32,1)}
[data-ms-stack] .ms-card{position:absolute;left:0;right:0;top:0;transform-origin:top;transition:transform .3s cubic-bezier(.23,1,.32,1),opacity .3s cubic-bezier(.23,1,.32,1);touch-action:pan-y}
[data-ms-stack] .ms-in{display:flex;align-items:center;gap:12px;cursor:grab}`);
  def('[data-ms-stack]', el => {
    let items; try { items = JSON.parse(el.getAttribute('data-json')); } catch (e) { return { update() {} }; }
    const PEEK = 10, VIS = 2, GAP = 8, EASE = 'cubic-bezier(0.23, 1, 0.32, 1)';
    const tpl = el.getAttribute('data-card-style') || '';
    let list = [], hovered = false, leaving = new Set();
    const make = (it, i) => {
      const c = document.createElement('div'); c.className = 'ms-card';
      const inn = document.createElement('div'); inn.className = 'ms-in'; inn.setAttribute('style', tpl);
      inn.innerHTML = `<span style="width:8px;height:8px;border-radius:50%;flex:none;background:${it.dot}"></span><span style="flex:1"></span>` + (it.action ? '<span style="font-weight:600;text-decoration:underline"></span>' : '');
      inn.children[1].textContent = it.text; if (it.action) inn.children[2].textContent = it.action;
      c.appendChild(inn); el.appendChild(c);
      const o = { id: i + ':' + Math.random(), c, inn, x: 0 };
      swipe(o); return o;
    };
    const fill = () => { list = items.map(make); layout(); };
    function layout() {
      const laid = list.filter(o => !leaving.has(o.id));
      const hOf = o => o.c.offsetHeight || 76;
      const front = laid[0] ? hOf(laid[0]) : 0;
      const expanded = hovered && laid.length > 1;
      el.style.height = (expanded ? laid.reduce((a, o) => a + hOf(o), 0) + Math.max(laid.length - 1, 0) * GAP : front + Math.min(laid.length - 1, VIS) * PEEK) + 'px';
      let run = 0; const offs = laid.map(o => { const y = run; run += hOf(o) + GAP; return y; });
      list.forEach(o => {
        const idx = laid.indexOf(o); if (idx < 0) return;
        const hidden = !(expanded || idx <= VIS), sc = expanded ? 1 : 1 - idx * .05;
        const y = expanded ? offs[idx] : front + idx * PEEK - hOf(o) * sc;
        o.c.style.transform = `translateY(${y}px) scale(${sc})`; o.c.style.opacity = hidden ? 0 : 1;
        o.c.style.zIndex = list.length - idx; o.c.style.pointerEvents = hidden ? 'none' : '';
      });
    }
    function dismiss(o) {
      leaving.add(o.id); layout();
      setTimeout(() => { o.c.remove(); list = list.filter(x => x !== o); leaving.delete(o.id); layout(); if (!list.length) setTimeout(fill, 900); }, 220);
    }
    function swipe(o) {
      let drag = null, raf = 0;
      const paint = x => { o.x = x; o.inn.style.transition = 'none'; o.inn.style.transform = x === 0 ? '' : `translateX(${x}px)`; o.inn.style.opacity = x === 0 ? '' : String(Math.max(1 - Math.abs(x) / 240, .3)); };
      o.inn.addEventListener('pointerdown', e => { cancelAnimationFrame(raf); drag = { sx: e.clientX, ox: o.x, samples: [{ t: performance.now(), x: o.x }] }; try { o.inn.setPointerCapture(e.pointerId); } catch (_) {} });
      o.inn.addEventListener('pointermove', e => { if (!drag) return; const nx = drag.ox + e.clientX - drag.sx; drag.samples.push({ t: performance.now(), x: nx }); paint(nx); });
      const up = () => {
        if (!drag) return; const sm = drag.samples.filter(q => performance.now() - q.t < 80); drag = null;
        const vel = sm.length > 1 ? (sm[sm.length - 1].x - sm[0].x) / Math.max(1, sm[sm.length - 1].t - sm[0].t) : 0;
        const dir = Math.abs(o.x) > 100 ? Math.sign(o.x) : Math.abs(vel) > .11 ? Math.sign(vel) : 0;
        let last = performance.now();
        if (dir) {
          let sp = Math.max(Math.abs(vel) * 1000, 1400); const dist = o.inn.offsetWidth * 1.1; let left = false;
          const tick = now => { const dt = Math.min((now - last) / 1000, 1 / 30); last = now; sp += 4200 * dt; o.x += dir * sp * dt; o.inn.style.transform = `translateX(${o.x}px)`; o.inn.style.opacity = String(Math.max(1 - Math.abs(o.x) / dist, 0)); if (!left && Math.abs(o.x) > dist * .3) { left = true; dismiss(o); } if (Math.abs(o.x) < dist) raf = requestAnimationFrame(tick); };
          raf = requestAnimationFrame(tick);
        } else {
          const k = 520, cc = 2 * Math.sqrt(k); let v = vel * 1000;
          const tick = now => { const dt = Math.min((now - last) / 1000, 1 / 30); last = now; v += (-k * o.x - cc * v) * dt; const nx = o.x + v * dt; if (Math.abs(nx) < .5 && Math.abs(v) < 5) { paint(0); return; } paint(nx); raf = requestAnimationFrame(tick); };
          raf = requestAnimationFrame(tick);
        }
      };
      o.inn.addEventListener('pointerup', up); o.inn.addEventListener('pointercancel', up);
    }
    el.tabIndex = 0;
    el.addEventListener('pointerenter', () => { hovered = true; layout(); });
    el.addEventListener('pointerleave', () => { hovered = false; layout(); });
    el.addEventListener('focusin', () => { hovered = true; layout(); });
    el.addEventListener('focusout', () => { hovered = false; layout(); });
    fill(); requestAnimationFrame(layout);
    return { update() {} };
  });

  // ================= File Drop =================
  css('ms-drop', `[data-ms-drop]{position:relative}
[data-ms-drop] .ms-zone{position:absolute;left:50%;top:50%;width:min(296px,calc(100% - 32px));height:216px;transform:translate(-50%,-50%);border-radius:28px;background:var(--ms-surface);cursor:pointer;overflow:hidden;will-change:transform}
[data-ms-drop] .ms-zone::after{content:"";position:absolute;inset:0;background:var(--ms-fill-2);opacity:var(--h,0);pointer-events:none}
[data-ms-drop] .ms-core{position:absolute;left:50%;top:38px;width:72px;height:72px;margin-left:-36px;border-radius:50%;background:var(--ms-fill-2);z-index:1;will-change:transform}
[data-ms-drop] .ms-g{position:absolute;inset:0;border-radius:50%;background:var(--ms-green);transform:scale(0)}
[data-ms-drop] .ms-ring{position:absolute;inset:0;width:100%;height:100%;transform:rotate(-90deg);opacity:0}
[data-ms-drop] .ms-ring .t{stroke:var(--ms-fill-3)}[data-ms-drop] .ms-ring .a{stroke:var(--ms-inverse)}
[data-ms-drop] .ms-ic{position:absolute;inset:0;display:grid;place-items:center;color:var(--ms-text)}
[data-ms-drop] .ms-ic svg{width:26px;height:26px;display:block}
[data-ms-drop] .ms-pct{font-size:19px;font-weight:600;letter-spacing:-.02em;font-variant-numeric:tabular-nums;opacity:0}
[data-ms-drop] .ms-ok{color:var(--ms-on-green,#000);opacity:0}[data-ms-drop] .ms-ok svg{width:30px;height:30px}[data-ms-drop] .ms-ok path{stroke-dasharray:24;stroke-dashoffset:24}
[data-ms-drop] .ms-line{position:absolute;left:16px;right:16px;z-index:1;overflow:hidden;text-align:center;pointer-events:none}
[data-ms-drop] .ms-line span{position:absolute;left:0;right:0;top:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
[data-ms-drop] .ms-t{top:130px;height:24px}[data-ms-drop] .ms-t span{line-height:24px;font-size:16px;font-weight:600;letter-spacing:-.015em;color:var(--ms-text)}
[data-ms-drop] .ms-s{top:157px;height:20px}[data-ms-drop] .ms-s span{line-height:20px;font-size:13px;color:var(--ms-muted);font-variant-numeric:tabular-nums}
[data-ms-drop] .ms-file{position:absolute;left:0;top:0;z-index:2;display:flex;align-items:center;gap:8px;height:44px;padding:0 16px 0 12px;border-radius:14px;background:var(--ms-inverse);color:var(--ms-on-inverse);font-size:13px;font-weight:600;white-space:nowrap;opacity:0;pointer-events:none}
[data-ms-drop] .ms-file svg{width:20px;height:20px;flex:none}`);
  def('[data-ms-drop]', el => {
    const A = n => el.getAttribute('data-' + n) || '';
    const IDLE_T = A('idle'), IDLE_S = A('idle-sub'), NAME = A('name'), DURTXT = A('dur'), PARTS = +A('parts') || 4;
    const box = h(`<div><div class="ms-zone" role="button" tabindex="0"><div class="ms-core"><i class="ms-g"></i>
<svg class="ms-ring" viewBox="0 0 72 72" fill="none" stroke-width="3" stroke-linecap="round"><circle class="t" cx="36" cy="36" r="33"/><circle class="a" cx="36" cy="36" r="33"/></svg>
<span class="ms-ic ms-up"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 19V5M5.5 11.5 12 5l6.5 6.5"/></svg></span>
<span class="ms-ic ms-pct">0</span><span class="ms-ic ms-ok"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="${CHECK}"/></svg></span></div>
<div class="ms-line ms-t"><span></span></div><div class="ms-line ms-s"><span></span></div></div>
<div class="ms-file" aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M9 18V6l10-2v12"/><circle cx="6.5" cy="18" r="2.5"/><circle cx="16.5" cy="16" r="2.5"/></svg><span></span></div></div>`);
    while (box.firstChild) el.appendChild(box.firstChild);
    const $ = s => el.querySelector(s);
    const zone = $('.ms-zone'), core = $('.ms-core'), g = $('.ms-g'), ring = $('.ms-ring'), arc = $('.ms-ring .a'), up = $('.ms-up'), pct = $('.ms-pct'), ok = $('.ms-ok'), tick = $('.ms-ok path'), file = $('.ms-file');
    zone.setAttribute('aria-label', IDLE_T); file.lastChild.textContent = NAME;
    const CIRC = 2 * Math.PI * 33, DUR = 2.1; arc.style.strokeDasharray = CIRC.toFixed(2);
    const line = sel => { const e = $(sel); e.firstChild.textContent = sel === '.ms-t' ? IDLE_T : IDLE_S; return { el: e, cur: e.firstChild, old: null, o: S(1, 360, 30) }; };
    const T = line('.ms-t'), U = line('.ms-s');
    const say = (l, text) => { if (l.cur.textContent === text) return; if (l.old) l.old.remove(); l.old = l.cur; l.cur = document.createElement('span'); l.cur.textContent = text; l.el.appendChild(l.cur); l.o.x = 0; l.o.v = 0; l.o.t = 1; };
    const FX = S(0, 90, 15), FY = S(0, 90, 15), FS = S(1, 520, 34), FO = S(0, 500, 40);
    const ZS = S(1, 380, 16), ZH = S(0, 300, 26), CS = S(1, 420, 14);
    const UP = S(1, 420, 30), PO = S(0, 420, 30), RO = S(0, 300, 30), G = S(0, 260, 21), K = S(0, 200, 26);
    let phase = 'idle', p = 0, tUp = 0, near = false, overAt = -9, clock = 0, run = 0, name = NAME;
    const pace = x => x < .35 ? x * 1.4 : x < .6 ? .49 + (x - .35) * .4 : .59 + (x - .6) * 1.025;
    const BUSY = A('busy') || 'Распознаю', DONE_T = A('done-t') || 'Готово, текст в поле', BUSY_SUB = A('busy-sub');
    const partTxt = q => BUSY_SUB || ('Часть ' + Math.min(PARTS, Math.floor(q * PARTS) + 1) + ' из ' + PARTS + ', ' + DURTXT);
    function begin(n) { name = n; phase = 'upload'; p = 0; tUp = 0; near = false; UP.t = 0; PO.t = 1; RO.t = 1; G.t = 0; K.t = 0; CS.x = 1.2; ZS.x = .965; say(T, BUSY + ' ' + name); say(U, partTxt(0)); }
    function fin() { const me = run; phase = 'done'; p = 1; PO.t = 0; RO.t = 0; G.t = 1; K.t = 1; CS.x = .84; say(T, DONE_T); say(U, name + ', ' + DURTXT); after(2.6, () => { if (me === run) { done(el); phase = 'idle'; G.t = 0; K.t = 0; UP.t = 1; PO.t = 0; RO.t = 0; say(T, IDLE_T); say(U, IDLE_S); } }); }
    function ghost() {
      const me = ++run, live = () => me === run;
      const b = el.getBoundingClientRect(), c = core.getBoundingClientRect();
      const tx = c.left - b.left + c.width / 2, ty = c.top - b.top + c.height / 2;
      phase = 'carry';
      FX.x = el.clientWidth + 90; FY.x = ty + 190; FX.v = FY.v = 0; FS.x = FS.t = 1; FO.x = FO.t = 1;
      tune(FX, 90, 15); tune(FY, 90, 15); FX.t = tx + 78; FY.t = ty + 62;
      after(.7, () => { if (live()) near = true; });
      after(1.25, () => { if (live()) { tune(FX, 150, 18); tune(FY, 150, 18); FX.t = tx + 8; FY.t = ty + 6; } });
      after(2, () => { if (!live()) return; tune(FX, 520, 36); tune(FY, 520, 36); FX.t = tx; FY.t = ty; FS.t = 0; after(.16, () => { if (live()) FO.t = 0; }); begin(NAME); });
    }
    const take = f => { if (!f || phase === 'upload') return; run++; FO.t = 0; begin(f.name.length > 20 ? f.name.slice(0, 10) + '…' + f.name.slice(-8) : f.name); };
    zone.addEventListener('dragover', e => { e.preventDefault(); overAt = clock; if (phase === 'carry') { run++; phase = 'idle'; near = false; FO.t = 0; } });
    zone.addEventListener('drop', e => { e.preventDefault(); overAt = -9; take(e.dataTransfer && e.dataTransfer.files[0]); });
    zone.addEventListener('pointerdown', () => { ZS.x = .975; });
    after(.4, ghost);
    Motion.register({ el, busy: () => phase === 'upload' || phase === 'carry' || near, frame(dt) {
      clock += dt;
      if (phase === 'upload') { tUp += dt; p = clamp(pace(tUp / DUR), 0, 1); if (tUp >= DUR) fin(); }
      ZH.t = phase !== 'upload' && phase !== 'done' && (near || clock - overAt < .2) ? 1 : 0;
      [FX, FY, FS, FO, ZS, ZH, CS, UP, PO, RO, G, K, T.o, U.o].forEach(s => step(s, dt));
    }, render() {
      const hh = clamp(ZH.x, 0, 1);
      zone.style.setProperty('--h', hh.toFixed(3));
      zone.style.transform = `translate(-50%,-50%) scale(${(ZS.x * (1 + .025 * ZH.x)).toFixed(4)})`;
      core.style.transform = `translateY(${(-5 * ZH.x).toFixed(2)}px) scale(${CS.x.toFixed(4)})`;
      const bob = -3.5 * hh * (.5 + .5 * Math.sin(clock * 7));
      up.style.opacity = clamp(UP.x, 0, 1).toFixed(3);
      up.style.transform = `translateY(${(bob + (1 - UP.x) * -12).toFixed(2)}px) scale(${(.6 + .4 * UP.x).toFixed(3)})`;
      pct.style.opacity = clamp(PO.x, 0, 1).toFixed(3); pct.style.transform = `scale(${(.7 + .3 * PO.x).toFixed(3)})`;
      ring.style.opacity = clamp(RO.x, 0, 1).toFixed(3);
      arc.style.strokeDashoffset = (CIRC * (1 - p)).toFixed(2);
      g.style.transform = `scale(${Math.max(0, G.x).toFixed(4)})`;
      ok.style.opacity = clamp(K.x * 4, 0, 1).toFixed(3);
      tick.style.strokeDashoffset = (24 * (1 - clamp(K.x, 0, 1))).toFixed(2);
      if (phase === 'upload') { const n = String(Math.round(p * 100)); if (pct.textContent !== n) pct.textContent = n; const s = partTxt(p); if (U.cur.textContent !== s) U.cur.textContent = s; }
      [T, U].forEach(l => {
        const o = clamp(l.o.x, 0, 1);
        l.cur.style.opacity = clamp((o - .35) / .65, 0, 1).toFixed(3);
        l.cur.style.transform = `translateY(${((1 - l.o.x) * 16).toFixed(2)}px)`;
        if (l.old) { if (o > .985) { l.old.remove(); l.old = null; } else { l.old.style.opacity = clamp(1 - o * 1.8, 0, 1).toFixed(3); l.old.style.transform = `translateY(${(-l.o.x * 16).toFixed(2)}px)`; } }
      });
      file.style.opacity = clamp(FO.x, 0, 1).toFixed(3);
      file.style.transform = `translate(${FX.x.toFixed(2)}px,${FY.x.toFixed(2)}px) translate(-50%,-50%) rotate(${clamp(FX.v * .04, -16, 16).toFixed(2)}deg) scale(${Math.max(0, FS.x).toFixed(4)})`;
    } });
    return { update() {} };
  });

  // ================= Sidebar Collapse =================
  // [data-ms-side] data-open="1|0" data-w-open data-w-closed; labels [data-ms-lb]; toggle [data-ms-col] (its svg turns over);
  // [data-ms-logo] fades as it closes; highlight [data-ms-hl] follows the [aria-current="page"] item inside [data-ms-nav].
  def('[data-ms-side]', el => {
    const WO = +el.getAttribute('data-w-open') || 212, WC = +el.getAttribute('data-w-closed') || 64;
    const W = S(WO, 260, 24), R = S(0, 300, 22), Y = S(0, 380, 28), HH = S(0, 380, 28);
    let open = null, labels = [], hlInit = true;
    const col = el.querySelector('[data-ms-col]'), logo = el.querySelector('[data-ms-logo]'), hl = el.querySelector('[data-ms-hl]'), nav = el.querySelector('[data-ms-nav]');
    const collect = () => { labels = [...el.querySelectorAll('[data-ms-lb]')].map(n => n.__ms_lb || (n.__ms_lb = { el: n, s: S(open === false ? 0 : 1, 300, 26) })); };
    const update = () => {
      collect();
      const o = el.getAttribute('data-open') !== '0';
      if (o !== open) {
        const first = open === null; open = o;
        W.t = o ? WO : WC; R.t = o ? 0 : 1;
        if (first) { W.x = W.t; R.x = R.t; labels.forEach(l => { l.s.x = l.s.t = o ? 1 : 0; }); }
        else labels.forEach((l, i) => o ? after(.06 + i * .04, () => { if (open) l.s.t = 1; }) : (l.s.t = 0));
      }
    };
    update();
    Motion.register({ el, frame(dt) {
      if (hl && nav) { const a = nav.querySelector('[aria-current="page"]'); if (a) { Y.t = a.offsetTop; HH.t = a.offsetHeight; if (hlInit) { Y.x = Y.t; HH.x = HH.t; hlInit = false; } } }
      [W, R, Y, HH].forEach(s => step(s, dt)); labels.forEach(l => step(l.s, dt));
    }, render() {
      el.style.width = W.x.toFixed(2) + 'px';
      if (col && col.querySelector('svg')) col.querySelector('svg').style.transform = `rotate(${(180 * R.x).toFixed(2)}deg)`;
      if (logo) logo.style.opacity = clamp(1 - R.x * 2, 0, 1).toFixed(3);
      labels.forEach(l => { const o = clamp(l.s.x, 0, 1); l.el.style.opacity = o.toFixed(3); l.el.style.transform = `translateX(${((1 - o) * -10).toFixed(2)}px)`; });
      if (hl) { hl.style.transform = `translateY(${Y.x.toFixed(2)}px)`; hl.style.height = HH.x.toFixed(2) + 'px'; }
    } });
    return { update };
  });

  // ================= Storage Meter (usage) =================
  css('ms-storage', `[data-ms-storage] .ms-total{display:flex;align-items:flex-end;gap:4px;color:var(--ms-text);font-weight:600;letter-spacing:-.03em}
[data-ms-storage] .ms-num{display:inline-flex;font-size:34px;line-height:40px;height:40px;font-variant-numeric:tabular-nums}
[data-ms-storage] .ms-sep{display:inline-block;width:.28em;text-align:center}
[data-ms-storage] .ms-cur{margin:0 2px 0 0;font-size:34px;line-height:40px}
[data-ms-storage] .ms-unit{margin-bottom:8px;font-size:14px;font-weight:500;letter-spacing:0;color:var(--ms-muted)}
[data-ms-storage] .ms-rc{display:inline-block;height:40px;overflow:hidden;width:.62em;-webkit-mask-image:linear-gradient(180deg,transparent 0,#000 16%,#000 84%,transparent 100%);mask-image:linear-gradient(180deg,transparent 0,#000 16%,#000 84%,transparent 100%)}
[data-ms-storage] .ms-rs{display:block;will-change:transform}
[data-ms-storage] .ms-rs i{display:block;height:40px;line-height:40px;font-style:normal;text-align:center}
[data-ms-storage] .ms-bar{position:relative;height:14px;margin:14px 0 12px;border-radius:999px;background:var(--ms-fill-2);overflow:hidden}
[data-ms-storage] .ms-seg{position:absolute;left:0;top:0;height:14px;border-radius:999px;will-change:transform,width,opacity}
[data-ms-storage] .ms-cats{position:relative;display:flex;flex-direction:column}
[data-ms-storage] .ms-cats>div{position:relative;z-index:1}
[data-ms-storage] .ms-hl{position:absolute;left:0;right:0;top:0;border-radius:18px;background:var(--ms-fill-1);will-change:transform,height}
[data-ms-storage] .ms-row{display:flex;align-items:center;gap:10px;width:100%;height:44px;padding:0 12px;border:0;border-radius:12px;background:none;cursor:pointer;font:500 14px inherit;font-family:inherit;color:var(--ms-text-2);text-align:left;transition:background .2s,color .2s}
[data-ms-storage] .ms-row[aria-expanded="false"]:hover,[data-ms-storage] .ms-row[aria-expanded="true"]{color:var(--ms-text)}
[data-ms-storage] .ms-dot{width:10px;height:10px;border-radius:50%;flex:none;will-change:transform}
[data-ms-storage] .ms-nm{flex:1}
[data-ms-storage] .ms-sz{color:var(--ms-muted);font-variant-numeric:tabular-nums;white-space:nowrap}
[data-ms-storage] .ms-pan{overflow:hidden;height:0}
[data-ms-storage] .ms-pin{display:flex;align-items:center;gap:10px;height:50px;padding:0 12px 6px 32px;font-size:13px;color:var(--ms-muted);line-height:18px}`);
  def('[data-ms-storage]', el => {
    let D; try { D = JSON.parse(el.getAttribute('data-json')); } catch (e) { return { update() {} }; }
    el.innerHTML = `<div class="ms-total"><span class="ms-cur">$</span><span class="ms-num"></span><span class="ms-unit">${D.unit || ''}</span></div><div class="ms-bar"></div><div class="ms-cats"><span class="ms-hl" aria-hidden="true"></span></div>`;
    const num = el.querySelector('.ms-num'), bar = el.querySelector('.ms-bar'), cats = el.querySelector('.ms-cats'), hl = el.querySelector('.ms-hl');
    const cols = [];
    const str = (D.total || 0).toFixed(2).replace('.', '');
    [...(D.total || 0).toFixed(2)].map((ch, i, a) => ch === '.' ? 'dot' : i).forEach(k => {
      if (k === 'dot') { const d = document.createElement('span'); d.className = 'ms-sep'; d.textContent = '.'; num.appendChild(d); return; }
      const c = document.createElement('span'), s = document.createElement('span'); c.className = 'ms-rc'; s.className = 'ms-rs'; s.innerHTML = [...'0123456789'].map(d => `<i>${d}</i>`).join('');
      c.appendChild(s); num.appendChild(c); const y = S(0); tune(y, 260, 22 + cols.length * 2); cols.push({ s, y });
    });
    cols.forEach((c, i) => after(.3 + (cols.length - 1 - i) * .05, () => { c.y.t = +str[i]; }));
    const HT = S(0), HH = S(94); tune(HT, 300, 26); tune(HH, 260, 24);
    const CAP = D.parts.reduce((a, p) => a + p.v, 0) || 1;
    const C = D.parts.map((p, i) => {
      const seg = document.createElement('i'); seg.className = 'ms-seg'; seg.style.background = p.color; bar.appendChild(seg);
      const wrap = document.createElement('div');
      wrap.innerHTML = `<button class="ms-row" aria-expanded="false"><span class="ms-dot" style="background:${p.color}"></span><span class="ms-nm"></span><span class="ms-sz"></span></button><div class="ms-pan"><div class="ms-pin"></div></div>`;
      wrap.querySelector('.ms-nm').textContent = p.name; wrap.querySelector('.ms-sz').textContent = p.label; wrap.querySelector('.ms-pin').textContent = p.detail || '';
      cats.appendChild(wrap);
      const c = { i, p, seg, row: wrap.querySelector('.ms-row'), pan: wrap.querySelector('.ms-pan'), pin: wrap.querySelector('.ms-pin'), dot: wrap.querySelector('.ms-dot'), W: S(0), H: S(1), O: S(1), P: S(0), Dd: S(1) };
      tune(c.W, 260, 24); tune(c.H, 520, 16); tune(c.O, 420, 32); tune(c.P, 260, 24); tune(c.Dd, 520, 16);
      after(.15 + i * .06, () => { c.W.t = p.v; });
      c.row.addEventListener('click', () => { c.row.animate([{ scale: 1 }, { scale: .97 }, { scale: 1 }], { duration: 260, easing: 'cubic-bezier(.3,1.6,.5,1)' }); pick(i); });
      return c;
    });
    let sel = -1;
    function pick(i) {
      if (i === sel) i = -1; sel = i;
      if (i > -1) { HT.t = i * 44; HH.t = 94; }
      C.forEach(c => { const on = c.i === i; c.row.setAttribute('aria-expanded', on); c.P.t = on ? 1 : 0; c.O.t = i < 0 || on ? 1 : .32; if (on) { c.Dd.x = .4; c.H.x = Math.min(c.H.x, .5); } });
    }
    let hlO = S(0, 420, 32);
    Motion.register({ el, frame(dt) { cols.forEach(c => step(c.y, dt)); [HT, HH, hlO].forEach(s => step(s, dt)); hlO.t = sel > -1 ? 1 : 0; C.forEach(c => [c.W, c.H, c.O, c.P, c.Dd].forEach(s => step(s, dt))); }, render() {
      cols.forEach(c => { c.s.style.transform = `translateY(${(-c.y.x * 40).toFixed(2)}px)`; });
      hl.style.transform = `translateY(${HT.x.toFixed(2)}px)`; hl.style.height = HH.x.toFixed(2) + 'px'; hl.style.opacity = clamp(hlO.x, 0, 1).toFixed(3);
      const k = bar.clientWidth / CAP; let x = 0;
      C.forEach(c => {
        const w = Math.max(0, c.W.x * k);
        c.seg.style.width = Math.max(0, w - 3).toFixed(2) + 'px';
        c.seg.style.transform = `translateX(${x.toFixed(2)}px) scaleY(${clamp(.86 + .14 * c.H.x, .5, 1.1).toFixed(4)})`;
        c.seg.style.opacity = clamp(c.O.x, 0, 1).toFixed(3); x += w;
        const pp = clamp(c.P.x, 0, 1.06);
        c.pan.style.height = (50 * pp).toFixed(2) + 'px';
        c.pin.style.opacity = clamp(c.P.x * 1.8 - .8, 0, 1).toFixed(3);
        c.pin.style.transform = `translateY(${((1 - clamp(c.P.x, 0, 1)) * -8).toFixed(2)}px)`;
        c.dot.style.transform = `scale(${Math.max(0, c.Dd.x).toFixed(4)})`;
      });
    } });
    return { update() {} };
  });

  // ================= Dust Delete =================
  // Setting data-ms-dust="1" on an element breaks it into 2px grains of its own colours that blow away
  // right to left (same physics as dust-delete.html). The element is redrawn on a canvas first:
  // its background, border radius and every word of its text at their real places.
  function rasterize(card, g, ox, oy) {
    const r = card.getBoundingClientRect(), cs = getComputedStyle(card);
    const rad = parseFloat(cs.borderTopLeftRadius) || 0;
    const paintBox = (el, er, st) => {
      const bg = st.backgroundColor; const bw = parseFloat(st.borderTopWidth) || 0;
      if (bg && bg !== 'rgba(0, 0, 0, 0)' && bg !== 'transparent') { g.fillStyle = bg; g.beginPath(); g.roundRect(er.left - ox, er.top - oy, er.width, er.height, parseFloat(st.borderTopLeftRadius) || 0); g.fill(); }
      if (bw > 0 && st.borderTopStyle !== 'none') { g.strokeStyle = st.borderTopColor; g.lineWidth = bw; g.beginPath(); g.roundRect(er.left - ox + bw / 2, er.top - oy + bw / 2, er.width - bw, er.height - bw, Math.max(0, (parseFloat(st.borderTopLeftRadius) || 0) - bw / 2)); g.stroke(); }
    };
    paintBox(card, r, cs);
    card.querySelectorAll('*').forEach(e => { if (e.closest('svg') && e.tagName !== 'svg') return; const st = getComputedStyle(e); if (st.visibility === 'hidden' || st.display === 'none' || +st.opacity === 0) return; const er = e.getBoundingClientRect(); if (er.width && er.height) paintBox(e, er, st);
      if (e.tagName === 'svg') { g.strokeStyle = st.color; g.globalAlpha = .7; g.lineWidth = 1.6; g.beginPath(); g.roundRect(er.left - ox + er.width * .2, er.top - oy + er.height * .2, er.width * .6, er.height * .6, 3); g.stroke(); g.globalAlpha = 1; } });
    const walker = document.createTreeWalker(card, NodeFilter.SHOW_TEXT);
    let n; const rg = document.createRange();
    while ((n = walker.nextNode())) {
      const p = n.parentElement; if (!p || !n.textContent.trim()) continue;
      const st = getComputedStyle(p); if (st.visibility === 'hidden' || st.display === 'none') continue;
      g.fillStyle = st.color; g.font = `${st.fontStyle} ${st.fontWeight} ${st.fontSize} ${st.fontFamily}`; g.textBaseline = 'alphabetic';
      const re = /\S+/g; let m; const t = n.textContent;
      while ((m = re.exec(t))) {
        rg.setStart(n, m.index); rg.setEnd(n, m.index + m[0].length);
        const rr = rg.getClientRects()[0]; if (!rr || rr.bottom < r.top || rr.top > r.bottom) continue;
        const fs = parseFloat(st.fontSize); g.fillText(m[0], rr.left - ox, rr.top - oy + (rr.height + fs * .7) / 2);
      }
    }
    return rad;
  }
  let dustCv = null, dustJobs = [];
  function dust(card) {
    if (Motion.level === 0) { card.style.visibility = 'hidden'; return; }
    if (Motion.level === 1) { card.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 220, fill: 'forwards' }); setTimeout(() => { card.style.visibility = 'hidden'; }, 220); return; }
    const reduce = Motion.reduce, D = Math.min(2, devicePixelRatio || 1);
    if (!dustCv) {
      dustCv = document.createElement('canvas'); dustCv.setAttribute('aria-hidden', 'true');
      dustCv.style.cssText = 'position:fixed;left:0;top:0;width:100vw;height:100vh;pointer-events:none;z-index:9999';
      document.body.appendChild(dustCv);
      Motion.register({ busy: () => dustJobs.length > 0, frame() {}, render: dustRender });
    }
    const W = innerWidth, H = innerHeight;
    if (dustCv.width !== Math.round(W * D) || dustCv.height !== Math.round(H * D)) { dustCv.width = Math.round(W * D); dustCv.height = Math.round(H * D); dustCv.__f = null; }
    const r = card.getBoundingClientRect();
    const o = document.createElement('canvas'); o.width = Math.ceil(r.width * D) + 2; o.height = Math.ceil(r.height * D) + 2;
    const g = o.getContext('2d'); g.setTransform(D, 0, 0, D, 0, 0); rasterize(card, g, r.left, r.top);
    const d32 = new Uint32Array(g.getImageData(0, 0, o.width, o.height).data.buffer), pts = [];
    for (let y = 0; y < r.height; y += 2) for (let x = 0; x < r.width; x += 2) { const ix = Math.round(x * D), iy = Math.round(y * D); const col = d32[iy * o.width + ix]; if ((col >>> 24) > 24) pts.push(x + r.left, y + r.top, col); }
    const n = pts.length / 3, F = () => new Float32Array(n);
    const P = { n, hx: F(), hy: F(), vx: F(), vy: F(), dl: F(), col: new Uint32Array(n), t0: performance.now() / 1000 };
    const w = r.width, CH = r.height;
    for (let i = 0; i < n; i++) {
      const hx = pts[i * 3], hy = pts[i * 3 + 1]; P.hx[i] = hx; P.hy[i] = hy; P.col[i] = pts[i * 3 + 2];
      P.dl[i] = reduce ? 0 : ((r.left + w - hx) / w) * .56 + Math.random() * .16 + Math.abs(hy - (r.top + CH / 2)) * .0012;
      P.vx[i] = -(50 + Math.random() * 150); P.vy[i] = -(25 + Math.random() * 75);
    }
    card.style.visibility = 'hidden';
    dustJobs.push(P);
  }
  function dustRender() {
    if (!dustJobs.length) return;
    const D = Math.min(2, devicePixelRatio || 1), c = dustCv.getContext('2d');
    if (!dustCv.__f) { dustCv.__f = c.createImageData(dustCv.width, dustCv.height); dustCv.__32 = new Uint32Array(dustCv.__f.data.buffer); }
    const f32 = dustCv.__32, CWp = dustCv.width, CHp = dustCv.height, sz = Math.max(1, Math.round(2 * D)), now = performance.now() / 1000;
    f32.fill(0);
    dustJobs = dustJobs.filter(P => {
      let alive = 0;
      for (let i = 0; i < P.n; i++) {
        const age = now - P.t0 - P.dl[i]; let x, y, a;
        if (age <= 0) { x = P.hx[i]; y = P.hy[i]; a = 1; alive++; }
        else { x = P.hx[i] + P.vx[i] * age + Math.sin(age * 4 + i) * 10 * age; y = P.hy[i] + P.vy[i] * age + 60 * age * age; a = 1 - age / (Motion.reduce ? .2 : 1.15); if (a > 0) alive++; }
        if (a <= 0) continue;
        const ix = Math.round(x * D), iy = Math.round(y * D); if (ix < 0 || iy < 0 || ix + sz >= CWp || iy + sz >= CHp) continue;
        const col = P.col[i], cc = ((col & 0x00ffffff) | (Math.round((col >>> 24) * a) << 24)) >>> 0;
        for (let yy = 0; yy < sz; yy++) { const row = (iy + yy) * CWp + ix; for (let xx = 0; xx < sz; xx++) f32[row + xx] = cc; }
      }
      return alive > 0;
    });
    c.putImageData(dustCv.__f, 0, 0);
  }
  def('[data-ms-dust]', el => {
    let fired = false;
    // React reuses list nodes: when the attribute goes back to 0 the node shows another item, so show it again
    const update = () => { const on = el.getAttribute('data-ms-dust') === '1'; if (on && !fired) { fired = true; dust(el); } else if (!on && fired) { fired = false; el.style.visibility = ''; } };
    update();
    return { update };
  });

  // ---------- mounting ----------
  const ATTRS = ['aria-expanded', 'aria-selected', 'aria-pressed', 'aria-checked', 'aria-current', 'data-on', 'data-v', 'data-value', 'data-open', 'data-count', 'data-sec', 'data-text', 'data-ms-dust', 'data-disabled', 'data-seg', 'data-level', 'data-cur', 'data-state', 'data-play', 'data-ms-icon'];
  function scan(root) {
    kinds.forEach(k => {
      const list = root.matches && root.matches(k.sel) ? [root] : [];
      (root.querySelectorAll ? root.querySelectorAll(k.sel) : []).forEach(e => list.push(e));
      list.forEach(e => { e.__ms = e.__ms || {}; const key = k.sel; if (e.__ms[key]) return; try { e.__ms[key] = k.mount(e); } catch (err) { console.error('motion kit', key, err); e.__ms[key] = { update() {} }; } });
    });
  }
  function bump(node) {
    for (let n = node; n && n !== document; n = n.parentNode) if (n.__ms) Object.values(n.__ms).forEach(m => m && m.update && m.update());
  }
  const pending = new Set(); let queued = false;
  const flush = () => { Motion.wake(); queued = false; const ns = [...pending]; pending.clear(); ns.forEach(n => n.isConnected && bump(n)); };
  function start() {
    scan(document.body);
    new MutationObserver(ms => {
      ms.forEach(m => {
        if (m.type === 'childList') { m.addedNodes.forEach(n => { if (n.nodeType === 1) scan(n); }); pending.add(m.target); }
        else pending.add(m.target);
      });
      if (!queued) { queued = true; requestAnimationFrame(flush); }
    }).observe(document.body, { subtree: true, childList: true, attributes: true, attributeFilter: ATTRS, characterData: false });
  }
  if (document.body) start(); else addEventListener('DOMContentLoaded', start);
  // Auto pick: what a fresh install would choose for this computer.
  function detect() {
    const cores = navigator.hardwareConcurrency || 4, mem = navigator.deviceMemory || 8;
    let gpu = '', soft = false;
    try { const g = document.createElement('canvas').getContext('webgl'); const x = g && g.getExtension('WEBGL_debug_renderer_info'); gpu = x ? g.getParameter(x.UNMASKED_RENDERER_WEBGL) : (g ? g.getParameter(g.RENDERER) : ''); soft = !g || /swiftshader|llvmpipe|software|basic render/i.test(gpu); } catch (e) { soft = true; }
    const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
    let level = 3, why = 'мощности хватает на всё';
    if (reduced) { level = 1; why = 'в системе включено «уменьшить движение»'; }
    // maximum is the default; only clearly weak machines step down one level, never further
    else if (soft || cores <= 2 || (cores <= 4 && mem <= 4)) { level = 2; why = soft ? 'нет видеокарты, рисует процессор' : 'немного памяти и ядер'; }
    return { level, why, cores, mem: navigator.deviceMemory ? mem : null, gpu: String(gpu).replace(/\s*\(.*?\)\s*/g, ' ').replace(/ANGLE|Direct3D11|vs_5_0|ps_5_0/g, '').trim() };
  }
  const KEY = 'vt-motion';
  function apply(level) {
    Motion.level = level;
    document.documentElement.setAttribute('data-motion', level);
    window.dispatchEvent(new CustomEvent('vt-motion', { detail: level }));
  }
  css('ms-levels', `[data-motion="0"] *,[data-motion="0"] *::before,[data-motion="0"] *::after{animation:none!important;transition:none!important}
[data-motion="1"] *,[data-motion="1"] *::before,[data-motion="1"] *::after{animation-duration:.18s!important;animation-iteration-count:1!important}
[data-motion="1"] .runbtn::before,[data-motion="1"] .shine{display:none!important;background-image:none!important}
[data-motion="1"] *,[data-motion="2"] *{backdrop-filter:none!important;-webkit-backdrop-filter:none!important}
[data-motion="1"] .runbtn:hover,[data-motion="1"] .recon{box-shadow:none!important;filter:none!important}
[data-motion="1"] .ep-edit .blk{animation:none!important}
[data-motion="1"] [data-intro="run"] [data-enter],[data-motion="2"] [data-intro="run"] [data-enter]{filter:none!important}`);
  let saved = null; try { saved = localStorage.getItem(KEY); } catch (e) {}
  const auto = detect();
  apply(saved !== null && saved !== 'auto' ? +saved : auto.level);
  addEventListener('storage', e => { if (e.key === KEY) apply(e.newValue === null || e.newValue === 'auto' ? auto.level : +e.newValue); });
  const setLevel = v => { try { localStorage.setItem(KEY, String(v)); } catch (e) {} apply(v === 'auto' ? auto.level : +v); };
  window.MS = { Motion, scan, dust, detect: () => auto, setLevel, get level() { return Motion.level; }, get choice() { try { return localStorage.getItem(KEY) || 'auto'; } catch (e) { return 'auto'; } } };
})();
