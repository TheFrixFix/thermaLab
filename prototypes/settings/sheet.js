// Shared by the round-2 "one sheet" variants (c1a–c1f): the content of each
// tab, arrange mode (picture full size while clock and colour bar are
// dragged), and icons that turn with the display orientation.

const TABS2 = [
  ['look', 'Look', 'palette'], ['scale', 'Scale', 'bar'], ['measure', 'Measure', 'thermo'],
  ['record', 'Record', 'chart'], ['live', 'Live', 'wifi'], ['more', 'More', 'more'],
];
const sub = (t, em = '') => h(`<div class="sub">${t}${em ? `<em>${em}</em>` : ''}</div>`);
const padEl = (...e) => { const d = h('<div class="pad"></div>'); d.append(...e); return d; };
const note = t => h(`<div class="note">${t}</div>`);
const chipToggle = (key, label, ic) => { const b = h(`<button class="chip">${icon(ic, 'sm')}${label}</button>`); b.onclick = () => State.set(key, !State.s[key]); return bind(b, () => b.classList.toggle('on', State.s[key])); };
const chipWrap = (...items) => { const d = h('<div class="chips pad"></div>'); d.append(...items); return d; };

/** Fills `c` with the controls of one tab. `ctx.arrange()` starts arrange mode. */
function buildTab(id, c, ctx) {
  const B = {
    look() {
      const pc = h('<div class="palcards"></div>');
      Object.keys(PALETTES).forEach(p => { const b = h(`<button><div style="background:${gradientCss(p)}"></div>${p}</button>`); b.onclick = () => State.set('palette', p); pc.append(bind(b, () => b.classList.toggle('on', State.s.palette === p))); });
      c.append(sub('Palette'), pc);
      c.append(sub('In the picture'), chipWrap(chipToggle('showClock', 'Clock', 'clock'), chipToggle('showScale', 'Colour bar', 'bar'), chipToggle('showCentre', 'Centre', 'target'), chipToggle('showMax', 'Hottest', 'markers'), chipToggle('showMin', 'Coldest', 'markers')));
      const ar = h(`<button class="arrangebtn">${icon('drag', 'sm')}Move clock and colour bar</button>`);
      ar.onclick = () => ctx.arrange();
      c.append(ar);
      c.append(sub('Orientation'), orientCards());
      c.append(sub('Label outline'), padEl(segEl('labelOutline', { full: true })));
      if (isTiny()) { c.append(sub('Camera processing', 'P2 Pro')); ['tnr', 'snr', 'dde'].forEach(k => c.append(rowEl(k, { desc: false, tag: false }))); }
    },
    scale() {
      const pv = h('<div class="scalepreview"><span style="left:0"></span><span style="right:0"></span></div>');
      c.append(sub('Colour bar now'), bind(pv, () => { pv.style.background = gradientCss(State.s.palette); }));
      const tick = setInterval(() => { if (!pv.isConnected) return clearInterval(tick); const [lo, hi] = ctx.V.scale; pv.children[0].textContent = fmtT(lo); pv.children[1].textContent = fmtT(hi); }, 300);
      c.append(h('<div style="height:24px"></div>'));
      const mode = h('<div class="seg full"><button>Follows scene</button><button>Fixed range</button></div>');
      mode.children[0].onclick = () => State.set('fixedScale', false); mode.children[1].onclick = () => State.set('fixedScale', true);
      c.append(padEl(bind(mode, () => { mode.children[0].classList.toggle('on', !State.s.fixedScale); mode.children[1].classList.toggle('on', State.s.fixedScale); })));
      c.append(rowEl('fixedRange', { desc: false }), rowEl('minSpan'));
      c.append(sub('Unit'), padEl(segEl('unit', { full: true })));
    },
    measure() {
      if (isTiny()) {
        c.append(sub('Surface', 'P2 Pro'));
        const pr = h('<div class="presets"></div>');
        [['Matte / skin', .95], ['Painted', .93], ['Wood', .9], ['Plastic', .92], ['Rusty metal', .65], ['Shiny metal', .2]].forEach(([n, v]) => {
          const b = h(`<button class="chip">${n} <b style="opacity:.6">${v}</b></button>`); b.onclick = () => State.set('emissivity', v);
          pr.append(bind(b, () => b.classList.toggle('on', Math.abs(State.s.emissivity - v) < .005)));
        });
        c.append(pr, rowEl('emissivity', { desc: false, tag: false }));
        const det = h('<details><summary style="padding:8px 16px;color:var(--dim);font-size:13px">Distance, reflected and air temperature, transmittance</summary></details>');
        ['distance', 'reflectedTemp', 'airTemp', 'transmittance'].forEach(k => det.append(rowEl(k, { desc: false, tag: false })));
        c.append(det);
      } else {
        c.append(note('The T2S+ assumes emissivity 0.95: right for matte, painted and organic surfaces. Bare metal reads far too cold.'));
      }
      c.append(sub('Calibration'));
      ['autoShutter', 'lensShading', 'measureShading'].forEach(k => c.append(rowEl(k)));
    },
    record() {
      c.append(sub('Video'), rowEl('recordAudio'), sub('Temperature log'), rowEl('csv'), rowEl('csvInterval', { desc: false }));
    },
    live() {
      const sw = rowEl('stream');
      sw.querySelector('.lbl').textContent = 'Live view in the browser';
      c.append(sw);
      const box = h(`<div class="row"><div class="qr"></div><div class="txt"><div class="lbl" style="font-family:monospace;font-size:13px">192.168.178.31:8080</div><div class="desc">Scan or open in any browser in this Wi-Fi · 2 watching</div><div style="display:flex;gap:6px;margin-top:8px"><button class="btn">Copy</button><button class="btn">Share</button></div></div></div>`);
      c.append(bind(box, () => box.style.display = State.s.stream ? '' : 'none'));
      c.append(rowEl('remote'), rowEl('streamFps', { desc: false }));
    },
    more() {
      c.append(h(`<div class="row"><span class="ic">${icon('cam')}</span><div class="txt"><div class="lbl">${State.s.camera}</div><div class="desc">${isTiny() ? 'Tiny1-C · calibrates itself' : 'Xtherm · hardware V2'}</div></div></div>`));
      ['diagnostics', 'agcLab', 'about'].forEach(k => c.append(rowEl(k, { icon: true })));
    },
  };
  B[id]();
}

/** Image rotation and display orientation side by side, so the difference shows. */
function orientCards() {
  const el = h(`<div class="orient">
    <div class="card"><b>${icon('rotate', 'sm')}Image</b><small>Turns the camera picture, e.g. when the camera is plugged in upside down.</small></div>
    <div class="card"><b>${icon('turn', 'sm')}Display</b><small>Turns clock, colour bar, labels and buttons for holding the phone sideways.</small></div></div>`);
  const [a, b] = el.children;
  a.append(segEl('rotation', { full: true }));
  const m = h(`<button class="chip" style="justify-content:center">${icon('mirror', 'sm')}Mirror</button>`); m.onclick = () => State.set('mirror', !State.s.mirror);
  a.append(bind(m, () => m.classList.toggle('on', State.s.mirror)));
  b.append(segEl('uiTurns', { full: true }));
  return el;
}

/* ---------------------------------------------------------------- display orientation */
function uiRotation() {
  document.body.classList.add('uirot');
  State.on(() => document.documentElement.style.setProperty('--ui-rot', State.s.uiTurns + 'deg'));
  document.documentElement.style.setProperty('--ui-rot', State.s.uiTurns + 'deg');
}

/* ---------------------------------------------------------------- arrange mode */
/**
 * Full-size picture with draggable clock and colour bar. Everything marked
 * `.hide-arrange` disappears meanwhile; `onEnd` runs when Done is tapped.
 */
function makeArrange(V, { onStart, onEnd } = {}) {
  let bar = null, drag = null, saved = null;
  const SNAP = 10, M = 8;
  function start() {
    saved = { clockPos: State.s.clockPos, scalePos: State.s.scalePos, showClock: State.s.showClock, showScale: State.s.showScale };
    onStart && onStart();
    document.body.classList.add('arranging');
    V.locked = true; V.highlight = ['clock', 'scale'];
    bar = h(`<div class="arrangebar"><div class="r"><span class="hint">Drag clock and colour bar. They snap to edges and the centre.</span></div>
      <div class="r"></div><div class="r" style="justify-content:flex-end"><button class="btn" data-reset>Reset</button><button class="btn" data-cancel>Cancel</button><button class="btn primary" data-done>Done</button></div></div>`);
    bar.children[1].append(chipToggle('showClock', 'Clock', 'clock'), chipToggle('showScale', 'Colour bar', 'bar'));
    bar.querySelector('[data-reset]').onclick = () => State.set({ clockPos: DEFAULTS.clockPos, scalePos: null, showClock: true, showScale: true });
    bar.querySelector('[data-cancel]').onclick = () => { State.set(saved); end(); };
    bar.querySelector('[data-done]').onclick = end;
    document.body.append(bar);
  }
  function end() {
    document.body.classList.remove('arranging');
    V.locked = false; V.highlight = null; V.guides = null;
    bar && bar.remove(); bar = null;
    onEnd && onEnd();
  }
  V.canvas.addEventListener('pointerdown', e => {
    if (!bar) return;
    const what = V.hit(e.clientX, e.clientY);
    if (what !== 'clock' && what !== 'scale') return;
    const r = V.uiRects[what], [ux, uy] = V.uiAt(e.clientX, e.clientY);
    drag = { what, dx: ux - r[0], dy: uy - r[1], w: r[2], h: r[3] };
    V.canvas.setPointerCapture(e.pointerId);
  });
  V.canvas.addEventListener('pointermove', e => {
    if (!drag) return;
    const [fw, fh] = V.frame(), [ux, uy] = V.uiAt(e.clientX, e.clientY);
    let x = ux - drag.dx, y = uy - drag.dy;
    const guides = [];
    // snap to left edge, centre and right edge; top, middle and bottom
    for (const [tx, gx] of [[M, M], [(fw - drag.w) / 2, fw / 2], [fw - drag.w - M, fw - M]]) if (Math.abs(x - tx) < SNAP) { x = tx; guides.push(['x', gx]); break; }
    for (const [ty, gy] of [[M, M], [(fh - drag.h) / 2, fh / 2], [fh - drag.h - M, fh - M]]) if (Math.abs(y - ty) < SNAP) { y = ty; guides.push(['y', gy]); break; }
    x = Math.max(0, Math.min(fw - drag.w, x)); y = Math.max(0, Math.min(fh - drag.h, y));
    V.guides = guides;
    if (drag.what === 'clock') State.set('clockPos', [x / fw, y / fh]);
    else State.set('scalePos', [(x + 4) / fw, y / fh]); // bar sits 4 px inside its touch rect
  });
  const stop = () => { drag = null; V.guides = null; };
  V.canvas.addEventListener('pointerup', stop);
  V.canvas.addEventListener('pointercancel', stop);
  return { start, end, active: () => !!bar };
}
