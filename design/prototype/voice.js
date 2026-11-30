// Voice wave, ported from Kokonut UI ai-voice (design/motion/voice-input.tsx, MIT).
// Same constants: 48 bars + 1, 3 px bars, 2 px gap, a sample every 70 ms scrolling left,
// speech simulator with syllables and pauses, edge mask, bars settle right to left when stopped.
// Usage: <div data-vt-voice data-live="1" style="color:...; height:32px"></div>
(function () {
  if (window.VTVoice) return;
  const BAR_COUNT = 48, BAR_PITCH = 5, SAMPLE_MS = 70, REST = 0.12;
  const EASE_OUT = 'cubic-bezier(0.23, 1, 0.32, 1)';
  const MASK = 'linear-gradient(to right, transparent, black 18%, black 92%, transparent)';
  const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const STILL = Array.from({ length: BAR_COUNT + 1 }, (_, i) => 0.25 + 0.5 * Math.abs(Math.sin(i * 0.55) * Math.cos(i * 0.21)));
  function sim() {
    let speaking = false, switchAt = 0, gate = 0;
    return (time) => {
      if (time >= switchAt) { speaking = !speaking; switchAt = time + (speaking ? 700 + Math.random() * 1600 : 180 + Math.random() * 500); }
      gate += ((speaking ? 1 : 0) - gate) * 0.35;
      const t = time / 1000;
      const syl = Math.abs(Math.sin(t * Math.PI * 4.4 + Math.sin(t * 1.7) * 2));
      return REST + gate * syl * (0.65 + Math.random() * 0.35) * (1 - REST);
    };
  }
  // The edge fade lives in a stylesheet, not in the element's style, so a re-render of the screen
  // can never wipe it. It is always on, live or not.
  const css = document.createElement('style');
  css.textContent = `[data-vt-voice]{-webkit-mask-image:${MASK};mask-image:${MASK}}`;
  (document.head || document.documentElement).appendChild(css);
  function mount(host) {
    if (host.__vtv) return host.__vtv;
    host.style.position = 'relative'; host.style.overflow = 'hidden';
    const row = document.createElement('div');
    row.style.cssText = 'display:flex;height:100%;align-items:center;gap:2px;will-change:transform';
    const bars = [];
    for (let i = 0; i <= BAR_COUNT; i++) {
      const b = document.createElement('span');
      b.style.cssText = `height:100%;width:3px;flex:none;border-radius:999px;background:currentColor;transform:scaleY(${REST});transition-timing-function:${EASE_OUT}`;
      row.appendChild(b); bars.push(b);
    }
    host.appendChild(row);
    const set = (lv) => bars.forEach((b, i) => { b.style.transform = `scaleY(${(lv[i] ?? REST).toFixed(3)})`; });
    let frame = 0, live = false, seen = true;
    // off screen (scrolled away, panel slid out, another board in front): no drawing at all
    if (window.IntersectionObserver) new IntersectionObserver((en) => { seen = en[en.length - 1].isIntersecting; }).observe(host);
    function start() {
      live = true;
      bars.forEach((b) => { b.style.transition = 'none'; b.style.opacity = '.6'; });
      // levels 0 and 1 (Settings > Анимации) and the system's reduce-motion show a still wave
      if (reduce || (window.MS && window.MS.level < 2)) { set(STILL); return; }
      const simulate = sim(), samples = bars.map(() => REST);
      let phase = 0, last = performance.now(), fresh = true;
      const tick = (now) => {
        if (!host.isConnected || !live) return;
        if (document.hidden || !host.offsetParent || !seen) { last = now; frame = requestAnimationFrame(tick); return; }
        // "Плавно" draws the wave 30 times a second, "Максимально" every frame
        if (window.MS && window.MS.level === 2 && now - last < 32) { frame = requestAnimationFrame(tick); return; }
        const dt = Math.min(now - last, 100); last = now;
        phase += dt / SAMPLE_MS;
        while (phase >= 1) { phase -= 1; samples.shift(); samples.push(simulate(now)); fresh = true; }
        row.style.transform = `translateX(${(-phase * BAR_PITCH).toFixed(2)}px)`;
        // bar heights change only when a new sample arrives (every 70 ms), the scroll is one transform
        if (fresh) { set(samples); fresh = false; }
        frame = requestAnimationFrame(tick);
      };
      frame = requestAnimationFrame(tick);
    }
    function stop() {
      live = false; cancelAnimationFrame(frame);
      row.style.transform = 'translateX(0px)';
      bars.forEach((b, i) => { b.style.transition = `transform 500ms ${EASE_OUT}`; b.style.transitionDelay = `${(BAR_COUNT - i) * 6}ms`; b.style.opacity = '.15'; });
      set(bars.map(() => REST));
    }
    const api = { start, stop, get live() { return live; } };
    host.__vtv = api; return api;
  }
  function scan() {
    document.querySelectorAll('[data-vt-voice]').forEach((h) => {
      const api = mount(h);
      const want = h.getAttribute('data-live') === '1';
      if (want && !api.live) api.start(); else if (!want && api.live) api.stop();
      else if (!want && !h.__init) api.stop();
      h.__init = true;
    });
  }
  new MutationObserver(scan).observe(document.documentElement, { subtree: true, childList: true, attributes: true, attributeFilter: ['data-live'] });
  document.addEventListener('DOMContentLoaded', scan);
  addEventListener('vt-motion', () => document.querySelectorAll('[data-vt-voice]').forEach((h) => { const a = h.__vtv; if (a && a.live) { a.stop(); a.start(); } }));
  window.VTVoice = { mount, scan };
})();
