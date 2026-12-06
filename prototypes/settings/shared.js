// Shared by all settings prototypes: the list of every setting the app has
// (SCHEMA), a tiny state store kept in localStorage (so all concepts see the
// same values), a fake live thermal picture that obeys the display settings,
// and generic controls that render any setting.

/* ---------------------------------------------------------------- icons */
const ICON_PATHS = {
  gear: '<circle cx="12" cy="12" r="3"/><path d="M12 2.5v3M12 18.5v3M2.5 12h3M18.5 12h3M5.3 5.3l2.1 2.1M16.6 16.6l2.1 2.1M5.3 18.7l2.1-2.1M16.6 7.4l2.1-2.1"/>',
  palette: '<rect x="5" y="3" width="6" height="18" rx="1.5"/><path d="M15 6h4M15 12h4M15 18h4"/>',
  thermo: '<path d="M10 13.5V5a2 2 0 014 0v8.5a4 4 0 11-4 0z"/><path d="M12 10v6"/>',
  rotate: '<path d="M20 12a8 8 0 11-2.6-5.9"/><path d="M20 4v5h-5"/>',
  mirror: '<path d="M12 3v18M8.5 7L3 17h5.5zM15.5 7L21 17h-5.5z"/>',
  turn: '<rect x="8" y="3" width="9" height="16" rx="2"/><path d="M3 13a8 8 0 004 6.5M5 21l2-1.5L5.5 17"/>',
  eye: '<path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>',
  target: '<circle cx="12" cy="12" r="8"/><path d="M12 2v5M12 17v5M2 12h5M17 12h5"/>',
  shutter: '<circle cx="12" cy="12" r="9"/><path d="M12 3l3.5 7M21 12l-7.5 1M15 20l-4.5-6M3.5 15.5l6-4.5M6 5l4 6"/>',
  chart: '<path d="M3 20h18M5 16l4-5 4 3 6-8"/>',
  wifi: '<path d="M2 9a15 15 0 0120 0M5 12.5a10 10 0 0114 0M8.5 16a5 5 0 017 0"/><circle cx="12" cy="19.5" r=".6"/>',
  mic: '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0014 0M12 18v3"/>',
  micoff: '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0014 0M12 18v3M3 3l18 18"/>',
  search: '<circle cx="11" cy="11" r="7"/><path d="M20 20l-4-4"/>',
  close: '<path d="M6 6l12 12M18 6L6 18"/>',
  back: '<path d="M20 12H5M11 6l-6 6 6 6"/>',
  chev: '<path d="M9 6l6 6-6 6"/>',
  chevdown: '<path d="M6 9l6 6 6-6"/>',
  star: '<path d="M12 3l2.7 5.6 6.1.8-4.5 4.2 1.1 6-5.4-3-5.4 3 1.1-6L3.2 9.4l6.1-.8z"/>',
  markers: '<path d="M12 4l7 12H5z"/>',
  cam: '<rect x="3" y="6" width="18" height="13" rx="2"/><circle cx="12" cy="12.5" r="3.5"/><path d="M8 6l1.5-2h5L16 6"/>',
  more: '<circle cx="5" cy="12" r="1"/><circle cx="12" cy="12" r="1"/><circle cx="19" cy="12" r="1"/>',
  sliders: '<path d="M4 6h9M17 6h3M4 12h3M11 12h9M4 18h11M19 18h1"/><circle cx="15" cy="6" r="2"/><circle cx="9" cy="12" r="2"/><circle cx="17" cy="18" r="2"/>',
  layout: '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M3 9h18M9 9v11"/>',
  info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v6M12 7.5v.5"/>',
  bug: '<rect x="7" y="7" width="10" height="13" rx="5"/><path d="M12 7V4M4 12h3M17 12h3M5 18l2.5-1.5M19 18l-2.5-1.5M5 6l2.5 2M19 6l-2.5 2"/>',
  lens: '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="4" stroke-dasharray="2 2"/>',
  text: '<path d="M5 6V4h14v2M12 4v16M9 20h6"/>',
  clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
  bar: '<rect x="9" y="3" width="6" height="18" rx="1"/><path d="M18 6h2M18 18h2"/>',
  pin: '<path d="M12 22v-6M7 4h10l-2 6 3 3v3H6v-3l3-3z"/>',
  grid: '<rect x="4" y="4" width="7" height="7" rx="1.5"/><rect x="13" y="4" width="7" height="7" rx="1.5"/><rect x="4" y="13" width="7" height="7" rx="1.5"/><rect x="13" y="13" width="7" height="7" rx="1.5"/>',
  edit: '<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13.5 6.5l4 4"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  measure: '<path d="M3 17L17 3l4 4L7 21z"/><path d="M7 13l2 2M10 10l2 2M13 7l2 2"/>',
  share: '<circle cx="6" cy="12" r="2.5"/><circle cx="18" cy="6" r="2.5"/><circle cx="18" cy="18" r="2.5"/><path d="M8.2 10.8l7.6-3.6M8.2 13.2l7.6 3.6"/>',
  check: '<path d="M5 12l5 5 9-10"/>',
  copy: '<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V5a1 1 0 00-1-1H5a1 1 0 00-1 1v10a1 1 0 001 1h3"/>',
  drag: '<circle cx="9" cy="6" r=".8"/><circle cx="15" cy="6" r=".8"/><circle cx="9" cy="12" r=".8"/><circle cx="15" cy="12" r=".8"/><circle cx="9" cy="18" r=".8"/><circle cx="15" cy="18" r=".8"/>',
};
function icon(name, cls = '') {
  return `<svg class="i ${cls}" viewBox="0 0 24 24">${ICON_PATHS[name] || ''}</svg>`;
}

/* ---------------------------------------------------------------- schema */
// Every setting the app has today, including the ones on the Tiny1-C and
// display AGC branches. `visual` = changes the picture (live preview helps).
// `group` is the category as the current app files it; `task` is the user
// goal a concept might file it under instead.
const PALETTES = {
  Iron: [[0, '#000010'], [.15, '#2a0070'], [.35, '#9b0e8f'], [.55, '#e0432a'], [.75, '#f5a21b'], [.9, '#ffe45c'], [1, '#ffffff']],
  'White hot': [[0, '#000000'], [1, '#ffffff']],
  Rainbow: [[0, '#10008a'], [.2, '#0050ff'], [.4, '#00d0c0'], [.6, '#60e000'], [.8, '#ffd000'], [1, '#ff1000']],
};

const SCHEMA = [
  // Look
  { key: 'palette', label: 'Palette', type: 'enum', options: Object.keys(PALETTES), group: 'Display', task: 'look', icon: 'palette', visual: true, desc: 'Colours used for temperatures.' },
  { key: 'rotation', label: 'Rotate image', type: 'enum', options: [0, 90, 180, 270], fmt: v => v + '°', group: 'Display', task: 'look', icon: 'rotate', visual: true, desc: 'Turns the camera image in 90° steps.' },
  { key: 'mirror', label: 'Mirror', type: 'bool', group: 'Display', task: 'look', icon: 'mirror', visual: true, desc: 'Flips the image left to right.' },
  { key: 'uiTurns', label: 'Display orientation', type: 'enum', options: [0, 90, 180, 270], fmt: v => v + '°', group: 'Display', task: 'look', icon: 'turn', visual: true, desc: 'Turns clock, colour bar, labels and buttons for holding the phone sideways. The image keeps its own rotation.' },
  { key: 'viewTurns', label: 'Turn display', type: 'enum', options: [0, 90, 180, 270], fmt: v => v + '°', group: 'Display', task: 'look', icon: 'turn', visual: true, desc: 'Turns image, colour bar and labels together for landscape use. Photos, videos and the browser follow.' },
  { key: 'showClock', label: 'Clock', type: 'bool', group: 'Display', task: 'look', icon: 'clock', visual: true, desc: 'Date and time in the picture.' },
  { key: 'showScale', label: 'Colour bar', type: 'bool', group: 'Display', task: 'look', icon: 'bar', visual: true, desc: 'Scale with min and max temperature.' },
  { key: 'showCentre', label: 'Centre', type: 'bool', group: 'Display', task: 'look', icon: 'target', visual: true, desc: 'Temperature in the middle of the image.' },
  { key: 'showMax', label: 'Hottest', type: 'bool', group: 'Display', task: 'look', icon: 'markers', visual: true, desc: 'Red marker on the hottest spot.' },
  { key: 'showMin', label: 'Coldest', type: 'bool', group: 'Display', task: 'look', icon: 'markers', visual: true, desc: 'Blue marker on the coldest spot.' },
  { key: 'labelOutline', label: 'Label outline', type: 'enum', options: ['Shadow', 'Normal', 'Thick'], group: 'Display', task: 'look', icon: 'text', visual: true, desc: 'How marker labels stand out from the image.' },
  // Scale
  { key: 'unit', label: 'Unit', type: 'enum', options: ['°C', '°F', 'K'], group: 'Display', task: 'measure', icon: 'thermo', visual: true, desc: 'Unit for every temperature in the app, files and browser.' },
  { key: 'fixedScale', label: 'Fixed scale', type: 'bool', group: 'Display', task: 'look', icon: 'bar', visual: true, desc: 'Off: the colours follow the scene. On: a fixed range, good for comparing pictures.' },
  { key: 'fixedRange', label: 'Scale range', type: 'range2', min: -20, max: 200, step: 1, unit: '°', group: 'Display', task: 'look', icon: 'bar', visual: true, when: s => s.fixedScale, desc: 'Temperatures at the ends of the colour bar.' },
  { key: 'minSpan', label: 'Minimum colour span', type: 'range', min: 0, max: 20, step: 1, unit: '°', group: 'Display', task: 'look', icon: 'sliders', visual: true, when: s => !s.fixedScale, desc: 'Keeps evenly warm scenes calm instead of showing sensor noise.' },
  // Correction
  { key: 'autoShutter', label: 'Automatic shutter', type: 'bool', group: 'Shutter', task: 'measure', icon: 'shutter', desc: 'Re-calibrates on its own as the camera warms up.' },
  { key: 'lensShading', label: 'Lens shading correction', type: 'bool', group: 'Shutter', task: 'measure', icon: 'lens', visual: true, when: s => s.shadingMeasured, desc: 'Evens out warmer edges and a cooler centre.' },
  { key: 'measureShading', label: 'Measure lens shading', type: 'action', group: 'Shutter', task: 'measure', icon: 'lens', desc: 'Point at an evenly warm surface, hold still 3 s.' },
  // Measurement parameters (Tiny1-C branch)
  { key: 'emissivity', label: 'Emissivity', type: 'range', min: 0.1, max: 1, step: 0.01, digits: 2, group: 'Measurement', task: 'measure', icon: 'measure', tiny1c: true, visual: true, desc: '0.95 suits matte, painted and organic surfaces. Bare metal is far lower.' },
  { key: 'distance', label: 'Distance', type: 'range', min: 0.2, max: 10, step: 0.1, digits: 1, unit: ' m', group: 'Measurement', task: 'measure', icon: 'measure', tiny1c: true, desc: 'Distance to the object.' },
  { key: 'reflectedTemp', label: 'Reflected temperature', type: 'range', min: -20, max: 60, step: 1, unit: '°', group: 'Measurement', task: 'measure', icon: 'measure', tiny1c: true, desc: 'Temperature of the surroundings reflected by the object.' },
  { key: 'airTemp', label: 'Air temperature', type: 'range', min: -20, max: 60, step: 1, unit: '°', group: 'Measurement', task: 'measure', icon: 'measure', tiny1c: true, desc: 'Air between camera and object.' },
  { key: 'transmittance', label: 'Transmittance', type: 'range', min: 0.1, max: 1, step: 0.01, digits: 2, group: 'Measurement', task: 'measure', icon: 'measure', tiny1c: true, desc: 'For measuring through a window or filter.' },
  // Camera processing (Tiny1-C branch)
  { key: 'tnr', label: 'Temporal noise reduction', type: 'range', min: 0, max: 3, step: 1, group: 'Camera processing', task: 'look', icon: 'cam', tiny1c: true, visual: true, desc: 'Smooths noise over time; may blur movement.' },
  { key: 'snr', label: 'Spatial noise reduction', type: 'range', min: 0, max: 3, step: 1, group: 'Camera processing', task: 'look', icon: 'cam', tiny1c: true, visual: true, desc: 'Smooths noise in the image; may blur detail.' },
  { key: 'dde', label: 'Detail enhancement', type: 'range', min: 0, max: 8, step: 1, group: 'Camera processing', task: 'look', icon: 'cam', tiny1c: true, visual: true, desc: 'Sharpens edges.' },
  // Recording
  { key: 'recordAudio', label: 'Record sound', type: 'bool', group: 'Video', task: 'record', icon: 'mic', desc: 'Adds the microphone to videos.' },
  { key: 'csv', label: 'CSV temperature log', type: 'bool', group: 'Temperature log', task: 'record', icon: 'chart', desc: 'Adds a CSV button. Logs hottest, coldest, centre and points over time.' },
  { key: 'csvInterval', label: 'Log interval', type: 'enum', options: [0.5, 1, 5, 10], fmt: v => v + ' s', group: 'Temperature log', task: 'record', icon: 'chart', when: s => s.csv, desc: 'Time between two log rows.' },
  // Stream
  { key: 'stream', label: 'Stream to browsers', type: 'bool', group: 'Live stream', task: 'share', icon: 'wifi', desc: 'Anyone in the same Wi-Fi can open the address. No password.' },
  { key: 'remote', label: 'Allow remote control', type: 'bool', group: 'Live stream', task: 'share', icon: 'wifi', when: s => s.stream, desc: 'Viewers can set points, trigger shutter, take photos and change display settings.' },
  { key: 'streamFps', label: 'Stream frame rate', type: 'enum', options: [5, 10, 15, 25], fmt: v => v + ' fps', group: 'Live stream', task: 'share', icon: 'wifi', when: s => s.stream, desc: 'Lower saves network load.' },
  { key: 'streamUrl', label: 'http://192.168.178.31:8080/', type: 'info', group: 'Live stream', task: 'share', icon: 'share', when: s => s.stream, desc: '2 viewers connected' },
  // Advanced
  { key: 'diagnostics', label: 'Diagnostics', type: 'nav', group: 'Advanced', task: 'fix', icon: 'bug', desc: 'Raw data, model options, manual calibration, log export.' },
  { key: 'agcLab', label: 'Display AGC tuning', type: 'nav', group: 'Advanced', task: 'fix', icon: 'sliders', desc: 'Research panel for the display gain control.' },
  { key: 'about', label: 'About', type: 'nav', group: 'Advanced', task: 'fix', icon: 'info', desc: 'thermaLab · GPL-3.0' },
];
const S = Object.fromEntries(SCHEMA.map(s => [s.key, s]));
const GROUPS = ['Display', 'Shutter', 'Measurement', 'Camera processing', 'Video', 'Temperature log', 'Live stream', 'Advanced'];

/* ---------------------------------------------------------------- state */
const DEFAULTS = {
  palette: 'Iron', rotation: 0, mirror: false, viewTurns: 0,
  showClock: true, showScale: true, showCentre: true, showMax: true, showMin: true, labelOutline: 'Normal',
  unit: '°C', fixedScale: false, fixedMin: 15, fixedMax: 60, minSpan: 4,
  autoShutter: true, lensShading: true, shadingMeasured: true,
  emissivity: 0.95, distance: 1, reflectedTemp: 25, airTemp: 25, transmittance: 1,
  tnr: 1, snr: 1, dde: 2,
  recordAudio: false, csv: false, csvInterval: 1,
  stream: false, remote: false, streamFps: 15,
  camera: 'T2S+', // switch in harness: 'T2S+' (Xtherm) or 'P2 Pro' (Tiny1-C)
  clockPos: [0.03, 0.04], scalePos: null, uiTurns: 0,
  points: [],
};
const STORE_KEY = 'thermalab.proto.settings';
const State = {
  s: Object.assign({}, DEFAULTS, JSON.parse(localStorage.getItem(STORE_KEY) || '{}')),
  subs: new Set(),
  get(k) { return this.s[k]; },
  set(k, v) {
    if (typeof k === 'object') Object.assign(this.s, k); else this.s[k] = v;
    localStorage.setItem(STORE_KEY, JSON.stringify(this.s));
    this.subs.forEach(f => f(this.s, k));
  },
  on(f) { this.subs.add(f); return () => this.subs.delete(f); },
  reset() { localStorage.removeItem(STORE_KEY); this.s = Object.assign({}, DEFAULTS); this.subs.forEach(f => f(this.s)); },
};
// The harness resets or switches camera in all frames through storage events.
window.addEventListener('storage', e => {
  if (e.key !== STORE_KEY) return;
  State.s = Object.assign({}, DEFAULTS, JSON.parse(e.newValue || '{}'));
  State.subs.forEach(f => f(State.s));
});
const isTiny = () => State.s.camera === 'P2 Pro';
/** Whether a setting applies now (camera family and dependencies). */
function available(key) {
  const d = S[key];
  if (!d) return true;
  if (d.tiny1c && !isTiny()) return false;
  if (key === 'autoShutter' && isTiny()) return true;
  return true;
}
function enabled(key) {
  const d = S[key];
  return !d || !d.when || d.when(State.s);
}

/* ---------------------------------------------------------------- units */
function fromC(c, unit = State.s.unit) { return unit === '°F' ? c * 9 / 5 + 32 : unit === 'K' ? c + 273.15 : c; }
function fmtT(c, digits = 1) { const u = State.s.unit; return fromC(c).toFixed(digits) + (u === 'K' ? ' K' : u); }
function fmtSpan(c) { const u = State.s.unit; return (u === '°F' ? c * 9 / 5 : c).toFixed(0) + (u === 'K' ? ' K' : u); }
/** Current value of a setting as short text, for chips and badges. */
function valueText(key) {
  const d = S[key], v = State.s[key];
  if (key === 'fixedRange') return `${fromC(State.s.fixedMin).toFixed(0)}…${fmtT(State.s.fixedMax, 0)}`;
  if (key === 'minSpan') return fmtSpan(v);
  if (key === 'reflectedTemp' || key === 'airTemp') return fmtT(v, 0);
  if (!d) return String(v);
  if (d.type === 'bool') return v ? 'On' : 'Off';
  if (d.fmt) return d.fmt(v);
  if (d.type === 'range') return (d.digits ? v.toFixed(d.digits) : v) + (d.unit && d.unit !== '°' ? d.unit : '');
  return String(v);
}

/* ---------------------------------------------------------------- thermal mock */
function lut(name) {
  const stops = PALETTES[name], out = new Uint8ClampedArray(256 * 3);
  const hex = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
  for (let i = 0; i < 256; i++) {
    const t = i / 255;
    let j = 0; while (j < stops.length - 2 && t > stops[j + 1][0]) j++;
    const [t0, c0] = stops[j], [t1, c1] = stops[j + 1];
    const f = Math.min(1, Math.max(0, (t - t0) / (t1 - t0)));
    const a = hex(c0), b = hex(c1);
    for (let k = 0; k < 3; k++) out[i * 3 + k] = a[k] + (b[k] - a[k]) * f;
  }
  return out;
}
function gradientCss(name, dir = 'to right') {
  return `linear-gradient(${dir}, ${PALETTES[name].map(([t, c]) => `${c} ${t * 100}%`).join(',')})`;
}

const SW = 256, SH = 192;
const base = new Float32Array(SW * SH);
function makeField(t, out) {
  const mx = 150 + 14 * Math.sin(t / 2.3), my = 100 + 5 * Math.sin(t / 3.1);
  const eps = isTiny() ? State.s.emissivity : 0.95;
  const shading = !State.s.lensShading || !State.s.shadingMeasured;
  for (let y = 0; y < SH; y++) for (let x = 0; x < SW; x++) {
    const i = y * SW + x;
    let v = base[i];
    const dx = (x - mx) / 30, dy = (y - my) / 36, r = dx * dx + dy * dy;
    if (r < 1) v = 58 - 6 * r; // mug
    const hx = (x - mx - 38) / 9, hy = (y - my) / 18; // handle
    if (hx * hx + hy * hy < 1 && hx * hx + hy * hy > .35) v = 50;
    const sy = (y - (my - 50 - 8 * Math.sin(t * 1.3 + x / 9))) / 22, sx = (x - mx) / 10; // steam
    if (sy * sy + sx * sx < 1 && y < my - 30) v = Math.max(v, 27 + 3 * (1 - sy * sy - sx * sx));
    if (r < 1 || v > 30) v = 21 + (v - 21) * (0.6 + 0.4 * eps / 0.95);
    if (shading) v += shadeMap[i];
    out[i] = v + (Math.random() - .5) * .3;
  }
}
const shadeMap = new Float32Array(SW * SH);
(function () {
  for (let y = 0; y < SH; y++) for (let x = 0; x < SW; x++) {
    let t = 21 + 1.2 * y / SH;
    const dx = (x - 50) / 26, dy = (y - 150) / 50;
    if (dx * dx + dy * dy < 1) t = 33 - 2 * (dx * dx + dy * dy);
    const lx = x - 226, ly = y - 26;
    t += 45 * Math.exp(-(lx * lx + ly * ly) / 60);
    if (y > 165) t -= 1.5;
    const ex = (x - SW / 2) / (SW / 2), ey = (y - SH / 2) / (SH / 2);
    base[y * SW + x] = t;
    shadeMap[y * SW + x] = 1.3 * (ex * ex + ey * ey);
  }
})();

/**
 * Mounts the live thermal picture into `el` (a .viewer). Returns an object
 * with `hit(clientX, clientY)` naming the element under a touch (clock,
 * scale, centre, max, min, point:n, image) and helpers for concepts that
 * attach UI to them.
 *
 * Two orientation models:
 * - default (today's app): `viewTurns` turns image and overlay together.
 * - `opts.split`: `rotation` turns only the image, `uiTurns` (display
 *   orientation) turns only the overlay: clock, colour bar and labels are
 *   laid out in a frame turned by uiTurns, so they read upright when the
 *   phone is held sideways, while the image keeps its own rotation.
 */
function mountViewer(el, opts = {}) {
  const split = !!opts.split;
  const canvas = document.createElement('canvas');
  el.appendChild(canvas);
  const ctx = canvas.getContext('2d');
  const img = document.createElement('canvas'); img.width = SW; img.height = SH;
  const ictx = img.getContext('2d');
  const idata = ictx.createImageData(SW, SH);
  const field = new Float32Array(SW * SH);
  let L = lut(State.s.palette), lastPal = State.s.palette;
  const api = { canvas, rects: {}, uiRects: {}, scale: [20, 60], stats: {}, highlight: null, guides: null, locked: false };
  let cw = 0, ch = 0;
  const dpr = Math.min(2, window.devicePixelRatio || 1);
  const vt = () => split ? 0 : State.s.viewTurns;   // CSS turn of the whole canvas
  const ut = () => split ? State.s.uiTurns : 0;     // overlay turn inside the canvas

  function fit() {
    const s = State.s, odd = (s.rotation / 90) % 2 === 1, vodd = (vt() / 90) % 2 === 1;
    const sceneW = odd ? SH : SW, sceneH = odd ? SW : SH;
    const boxW = el.clientWidth, boxH = el.clientHeight;
    if (!boxW || !boxH) return;
    const dispW = vodd ? sceneH : sceneW, dispH = vodd ? sceneW : sceneH;
    const k = Math.min(boxW / dispW, boxH / dispH);
    cw = Math.round(sceneW * k); ch = Math.round(sceneH * k);
    canvas.width = cw * dpr; canvas.height = ch * dpr;
    canvas.style.width = cw + 'px'; canvas.style.height = ch + 'px';
    canvas.style.transform = `rotate(${vt()}deg)`;
  }
  new ResizeObserver(fit).observe(el);
  State.on((s, k) => { if (k === 'rotation' || k === 'viewTurns' || !k) fit(); });

  // sensor (x,y) -> canvas px, honouring image rotation and mirror
  function toCanvas(x, y) {
    const s = State.s; let u = x / SW, v = y / SH;
    if (s.mirror) u = 1 - u;
    const r = (s.rotation / 90) % 4;
    let a = u, b = v;
    if (r === 1) { a = 1 - v; b = u; } else if (r === 2) { a = 1 - u; b = 1 - v; } else if (r === 3) { a = v; b = 1 - u; }
    return [a * cw, b * ch];
  }
  function fromCanvas(px, py) {
    const s = State.s; let a = px / cw, b = py / ch, u, v;
    const r = (s.rotation / 90) % 4;
    if (r === 0) { u = a; v = b; } else if (r === 1) { u = b; v = 1 - a; } else if (r === 2) { u = 1 - a; v = 1 - b; } else { u = 1 - b; v = a; }
    if (s.mirror) u = 1 - u;
    return [u * SW, v * SH];
  }
  // client coords -> canvas-local px (undoing the CSS turn)
  function local(cx, cy) {
    const r = canvas.getBoundingClientRect();
    const mx = cx - (r.left + r.width / 2), my = cy - (r.top + r.height / 2);
    const a = -vt() * Math.PI / 180;
    return [mx * Math.cos(a) - my * Math.sin(a) + cw / 2, mx * Math.sin(a) + my * Math.cos(a) + ch / 2];
  }
  // The overlay frame: the canvas turned by uiTurns. fw x fh is its size.
  const frame = () => { const o = (ut() / 90) % 2 === 1; return [o ? ch : cw, o ? cw : ch]; };
  function toUi(px, py) {
    const [fw, fh] = frame(), a = -ut() * Math.PI / 180, x = px - cw / 2, y = py - ch / 2;
    return [x * Math.cos(a) - y * Math.sin(a) + fw / 2, x * Math.sin(a) + y * Math.cos(a) + fh / 2];
  }
  function fromUi(x, y) {
    const [fw, fh] = frame(), a = ut() * Math.PI / 180; x -= fw / 2; y -= fh / 2;
    return [x * Math.cos(a) - y * Math.sin(a) + cw / 2, x * Math.sin(a) + y * Math.cos(a) + ch / 2];
  }
  // rect in frame coords -> bounding rect in canvas coords
  function uiRectToCanvas([x, y, w, h]) {
    const pts = [[x, y], [x + w, y], [x, y + h], [x + w, y + h]].map(p => fromUi(...p));
    const xs = pts.map(p => p[0]), ys = pts.map(p => p[1]);
    return [Math.min(...xs), Math.min(...ys), Math.max(...xs) - Math.min(...xs), Math.max(...ys) - Math.min(...ys)];
  }
  api.local = local;
  api.frame = frame;
  /** Client coords -> overlay-frame coords, for dragging clock and bar. */
  api.uiAt = (cx, cy) => toUi(...local(cx, cy));
  api.hit = (cx, cy) => {
    const [x, y] = local(cx, cy);
    if (x < 0 || y < 0 || x > cw || y > ch) return null;
    const order = ['clock', 'scale', ...State.s.points.map((_, i) => 'point:' + i), 'max', 'min', 'centre'];
    for (const k of order) {
      const q = api.rects[k]; if (!q) continue;
      const pad = 12;
      if (x > q[0] - pad && x < q[0] + q[2] + pad && y > q[1] - pad && y < q[1] + q[3] + pad) return k;
    }
    return 'image';
  };
  /** Client-space centre of a named element, for anchoring popovers. */
  api.clientRect = name => {
    const q = api.rects[name]; if (!q) return null;
    const r = canvas.getBoundingClientRect(), a = vt() * Math.PI / 180;
    const cx = q[0] + q[2] / 2 - cw / 2, cy = q[1] + q[3] / 2 - ch / 2;
    return { x: cx * Math.cos(a) - cy * Math.sin(a) + r.left + r.width / 2, y: cx * Math.sin(a) + cy * Math.cos(a) + r.top + r.height / 2 };
  };
  api.sensorAt = (cx, cy) => fromCanvas(...local(cx, cy));

  // long-press adds a measurement point
  if (opts.points !== false) {
    let timer = null;
    canvas.addEventListener('pointerdown', e => {
      if (api.locked || api.hit(e.clientX, e.clientY) !== 'image') return;
      timer = setTimeout(() => {
        const [sx, sy] = api.sensorAt(e.clientX, e.clientY);
        const pts = State.s.points.slice(0, 7); pts.push([sx | 0, sy | 0]);
        State.set('points', pts); toast('Point P' + pts.length + ' added');
      }, 550);
    });
    ['pointerup', 'pointercancel', 'pointermove'].forEach(t => canvas.addEventListener(t, e => {
      if (t === 'pointermove' && Math.abs(e.movementX) + Math.abs(e.movementY) < 3) return;
      clearTimeout(timer);
    }));
  }

  function label(text, x, y, color, align = 'left') {
    const s = State.s;
    ctx.font = `600 ${12 * dpr}px system-ui`;
    ctx.textAlign = align; ctx.textBaseline = 'middle';
    if (s.labelOutline === 'Shadow') { ctx.shadowColor = '#000'; ctx.shadowBlur = 4 * dpr; ctx.fillStyle = color; ctx.fillText(text, x, y); ctx.shadowBlur = 0; return; }
    ctx.lineWidth = (s.labelOutline === 'Thick' ? 4.5 : 2.5) * dpr; ctx.strokeStyle = '#000'; ctx.lineJoin = 'round';
    ctx.strokeText(text, x, y); ctx.fillStyle = color; ctx.fillText(text, x, y);
  }
  // Markers sit on the image; glyph and label are turned with the overlay.
  function marker(kind, sx, sy, t) {
    const [px, py] = toCanvas(sx + .5, sy + .5);
    const [ux] = toUi(px, py), [fw] = frame();
    const m = 7 * dpr;
    ctx.save();
    ctx.translate(px * dpr, py * dpr); ctx.rotate(ut() * Math.PI / 180);
    ctx.lineWidth = 2 * dpr; ctx.strokeStyle = '#000';
    if (kind === 'centre') {
      ctx.beginPath(); ctx.moveTo(-m, 0); ctx.lineTo(m, 0); ctx.moveTo(0, -m); ctx.lineTo(0, m);
      ctx.lineWidth = 4 * dpr; ctx.stroke(); ctx.strokeStyle = '#fff'; ctx.lineWidth = 2 * dpr; ctx.stroke();
    } else if (kind === 'point') {
      ctx.beginPath(); ctx.arc(0, 0, 8 * dpr, 0, 7); ctx.fillStyle = '#ffd23a'; ctx.fill(); ctx.stroke();
      ctx.fillStyle = '#000'; ctx.font = `700 ${10 * dpr}px system-ui`; ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.fillText(t.n, 0, .5);
    } else {
      const up = kind === 'max';
      ctx.beginPath();
      if (up) { ctx.moveTo(0, -m); ctx.lineTo(m, m * .7); ctx.lineTo(-m, m * .7); }
      else { ctx.moveTo(0, m); ctx.lineTo(m, -m * .7); ctx.lineTo(-m, -m * .7); }
      ctx.closePath(); ctx.fillStyle = up ? '#ff4a3d' : '#3d8bff'; ctx.fill(); ctx.stroke();
    }
    const txt = kind === 'point' ? `P${t.n} ${fmtT(t.v)}` : fmtT(t);
    const right = ux > fw - 90;
    label(txt, (right ? -12 : 12) * dpr, 0, kind === 'max' ? '#ffb0a8' : kind === 'min' ? '#a8ccff' : '#fff', right ? 'right' : 'left');
    ctx.restore();
    api.rects[kind === 'point' ? 'point:' + (t.n - 1) : kind] = [px - 9, py - 9, 18, 18];
  }

  // Default and stored places of clock and colour bar, in frame fractions.
  const BAR_W = 12;
  api.barRect = () => {
    const [fw, fh] = frame(), bh = Math.min(fh * .55, 200);
    const p = State.s.scalePos || [(fw - BAR_W - 40) / fw, (fh - bh) / 2 / fh];
    return [p[0] * fw, p[1] * fh, BAR_W, bh];
  };
  api.clockRect = () => { const [fw, fh] = frame(); return [State.s.clockPos[0] * fw, State.s.clockPos[1] * fh, 132, 16]; };

  let t0 = performance.now(), frameNo = 0, maxP = [0, 0], minP = [0, 0];
  function draw() {
    const s = State.s;
    if (!cw) { fit(); requestAnimationFrame(draw); return; }
    if (lastPal !== s.palette) { L = lut(s.palette); lastPal = s.palette; }
    if (frameNo++ % 3 === 0) makeField((performance.now() - t0) / 1000, field);
    let mn = 1e9, mx = -1e9, mni = 0, mxi = 0;
    for (let i = 0; i < field.length; i++) { const v = field[i]; if (v < mn) { mn = v; mni = i; } if (v > mx) { mx = v; mxi = i; } }
    const tgtMax = [mxi % SW, (mxi / SW) | 0], tgtMin = [mni % SW, (mni / SW) | 0];
    maxP = maxP.map((v, i) => Math.abs(tgtMax[i] - v) > 40 ? tgtMax[i] : v + (tgtMax[i] - v) * .15);
    minP = minP.map((v, i) => Math.abs(tgtMin[i] - v) > 40 ? tgtMin[i] : v + (tgtMin[i] - v) * .15);
    let lo, hi;
    if (s.fixedScale) { lo = s.fixedMin; hi = s.fixedMax; }
    else { lo = mn; hi = mx; if (hi - lo < s.minSpan) { const c = (hi + lo) / 2; lo = c - s.minSpan / 2; hi = c + s.minSpan / 2; } }
    api.scale = [lo, hi]; api.stats = { max: mx, min: mn, centre: field[(SH / 2) * SW + SW / 2] };
    const d = idata.data, k = 255 / Math.max(.1, hi - lo);
    for (let i = 0, j = 0; i < field.length; i++, j += 4) {
      const q = Math.max(0, Math.min(255, (field[i] - lo) * k | 0)) * 3;
      d[j] = L[q]; d[j + 1] = L[q + 1]; d[j + 2] = L[q + 2]; d[j + 3] = 255;
    }
    ictx.putImageData(idata, 0, 0);
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.save();
    ctx.translate(canvas.width / 2, canvas.height / 2);
    ctx.rotate(s.rotation * Math.PI / 180);
    if (s.mirror) ctx.scale(-1, 1);
    const odd = (s.rotation / 90) % 2 === 1;
    const w = odd ? canvas.height : canvas.width, h = odd ? canvas.width : canvas.height;
    ctx.drawImage(img, -w / 2, -h / 2, w, h);
    ctx.restore();
    api.rects = {};
    if (s.showCentre) marker('centre', SW / 2, SH / 2, api.stats.centre);
    if (s.showMax) marker('max', maxP[0], maxP[1], mx);
    if (s.showMin) marker('min', minP[0], minP[1], mn);
    s.points.forEach((p, i) => marker('point', p[0], p[1], { n: i + 1, v: field[p[1] * SW + p[0]] }));

    // overlay frame: clock, colour bar, guides
    const [fw, fh] = frame();
    ctx.save();
    ctx.translate(canvas.width / 2, canvas.height / 2); ctx.rotate(ut() * Math.PI / 180); ctx.translate(-fw * dpr / 2, -fh * dpr / 2);
    if (s.showClock) {
      const now = new Date(), txt = now.toISOString().slice(0, 10) + ' ' + now.toTimeString().slice(0, 8);
      const r = api.clockRect();
      label(txt, r[0] * dpr, (r[1] + 8) * dpr, '#fff');
      api.uiRects.clock = r; api.rects.clock = uiRectToCanvas(r);
    }
    if (s.showScale) {
      const [x, y, bw, bh] = api.barRect();
      const g = ctx.createLinearGradient(0, (y + bh) * dpr, 0, y * dpr);
      PALETTES[s.palette].forEach(([t, c]) => g.addColorStop(t, c));
      ctx.fillStyle = g; ctx.fillRect(x * dpr, y * dpr, bw * dpr, bh * dpr);
      ctx.strokeStyle = '#000'; ctx.lineWidth = dpr; ctx.strokeRect(x * dpr, y * dpr, bw * dpr, bh * dpr);
      const leftSide = x > fw - 60; // labels go inside when the bar hugs the right edge
      const lx = leftSide ? x - 4 : x + bw + 4, al = leftSide ? 'right' : 'left';
      label(fromC(hi).toFixed(1), lx * dpr, (y + 6) * dpr, '#fff', al);
      label(fromC(lo).toFixed(1), lx * dpr, (y + bh - 6) * dpr, '#fff', al);
      if (s.fixedScale) label('fixed', (x + bw / 2) * dpr, (y + bh + 14) * dpr, '#d4a84b', 'center');
      const r = [x - 4, y, bw + 44, bh];
      api.uiRects.scale = r; api.rects.scale = uiRectToCanvas(r);
    }
    if (api.guides) {
      ctx.strokeStyle = '#d4a84b'; ctx.lineWidth = dpr; ctx.setLineDash([5 * dpr, 4 * dpr]);
      api.guides.forEach(([axis, v]) => { ctx.beginPath(); if (axis === 'x') { ctx.moveTo(v * dpr, 0); ctx.lineTo(v * dpr, fh * dpr); } else { ctx.moveTo(0, v * dpr); ctx.lineTo(fw * dpr, v * dpr); } ctx.stroke(); });
      ctx.setLineDash([]);
    }
    [].concat(api.highlight || []).forEach(n => {
      const q = api.uiRects[n]; if (!q || !State.s[n === 'clock' ? 'showClock' : 'showScale']) return;
      ctx.strokeStyle = '#d4a84b'; ctx.lineWidth = 1.5 * dpr; ctx.setLineDash([4 * dpr, 3 * dpr]);
      ctx.strokeRect((q[0] - 6) * dpr, (q[1] - 6) * dpr, (q[2] + 12) * dpr, (q[3] + 12) * dpr); ctx.setLineDash([]);
    });
    ctx.restore();
    if (typeof api.highlight === 'string' && !api.uiRects[api.highlight] && api.rects[api.highlight]) {
      const q = api.rects[api.highlight];
      ctx.strokeStyle = '#d4a84b'; ctx.lineWidth = 2 * dpr; ctx.setLineDash([4 * dpr, 3 * dpr]);
      ctx.strokeRect((q[0] - 6) * dpr, (q[1] - 6) * dpr, (q[2] + 12) * dpr, (q[3] + 12) * dpr); ctx.setLineDash([]);
    }
    if (api.onFrame) api.onFrame(api);
    requestAnimationFrame(draw);
  }
  requestAnimationFrame(draw);
  return api;
}

/* ---------------------------------------------------------------- controls */
// Controls register here and refresh themselves on every state change.
const live = new Set();
State.on(() => { for (const f of live) { if (!f.el.isConnected) { live.delete(f); continue; } f(); } });
function bind(el, update) { update.el = el; live.add(update); update(); return el; }
function h(html) { const t = document.createElement('template'); t.innerHTML = html.trim(); return t.content.firstElementChild; }

function switchEl(key) {
  const el = h('<button class="switch" role="switch"></button>');
  el.onclick = e => { e.stopPropagation(); State.set(key, !State.s[key]); };
  return bind(el, () => el.classList.toggle('on', !!State.s[key]));
}
function segEl(key, { full = false, options } = {}) {
  const d = S[key], el = h(`<div class="seg ${full ? 'full' : ''}"></div>`);
  (options || d.options).forEach(o => {
    const b = h(`<button>${d.fmt ? d.fmt(o) : o}</button>`);
    b.onclick = e => { e.stopPropagation(); State.set(key, o); };
    el.appendChild(b);
  });
  return bind(el, () => [...el.children].forEach((b, i) => b.classList.toggle('on', (options || d.options)[i] === State.s[key])));
}
function sliderEl(key) {
  const d = S[key];
  if (d.type === 'range2') {
    const el = h('<div style="display:grid;gap:4px"><input type="range"><input type="range"></div>');
    const [a, b] = el.children;
    [a, b].forEach(i => { i.min = d.min; i.max = d.max; i.step = d.step; });
    a.oninput = () => State.set('fixedMin', Math.min(+a.value, State.s.fixedMax - 1));
    b.oninput = () => State.set('fixedMax', Math.max(+b.value, State.s.fixedMin + 1));
    return bind(el, () => { a.value = State.s.fixedMin; b.value = State.s.fixedMax; });
  }
  const el = h('<input type="range">');
  el.min = d.min; el.max = d.max; el.step = d.step;
  el.oninput = () => State.set(key, +el.value);
  el.onclick = e => e.stopPropagation();
  return bind(el, () => { el.value = State.s[key]; });
}
function paletteChips() {
  const el = h('<div class="chips"></div>');
  Object.keys(PALETTES).forEach(p => {
    const b = h(`<button class="chip"><span class="swatch" style="background:${gradientCss(p)}"></span>${p}</button>`);
    b.onclick = () => State.set('palette', p);
    el.appendChild(b);
  });
  return bind(el, () => [...el.children].forEach((b, i) => b.classList.toggle('on', Object.keys(PALETTES)[i] === State.s.palette)));
}

/** Runs an action/nav setting (all fake). */
function runAction(key) {
  if (key === 'measureShading') {
    toast('Measuring lens shading… hold still');
    setTimeout(() => { State.set({ shadingMeasured: true, lensShading: true }); toast('Lens shading measured'); }, 1800);
  } else if (key === 'shutter') { toast('Shutter…'); }
  else toast(S[key] ? S[key].label + ' would open here' : key);
}

/**
 * A full list row for any setting: label, description and the fitting
 * control. `opts.desc` false hides the description; `opts.icon` shows the icon.
 */
function rowEl(key, opts = {}) {
  const d = S[key];
  const showDesc = opts.desc !== false && d.desc;
  const ic = opts.icon ? `<span class="ic">${icon(d.icon)}</span>` : '';
  const tag = d.tiny1c && opts.tag !== false ? '<span class="tag">P2 Pro</span>' : '';
  let el;
  if (d.type === 'bool') {
    el = h(`<div class="row action">${ic}<div class="txt"><div class="lbl">${d.label}${tag}</div>${showDesc ? `<div class="desc">${d.desc}</div>` : ''}</div></div>`);
    el.appendChild(switchEl(key));
    el.onclick = () => State.set(key, !State.s[key]);
  } else if (d.type === 'action' || d.type === 'nav') {
    el = h(`<div class="row action">${ic}<div class="txt"><div class="lbl">${d.label}</div>${showDesc ? `<div class="desc">${d.desc}</div>` : ''}</div>${d.type === 'nav' ? icon('chev', 'sm') : ''}</div>`);
    el.onclick = () => runAction(key);
  } else if (d.type === 'info') {
    el = h(`<div class="row">${ic}<div class="txt"><div class="lbl" style="font-family:monospace;font-size:13px">${d.label}</div><div class="desc">${d.desc}</div></div><button class="ic">${icon('copy', 'sm')}</button><button class="ic">${icon('share', 'sm')}</button></div>`);
  } else if (key === 'palette' && opts.chips !== false) {
    el = h(`<div class="row stack"><div class="head">${ic}<div class="lbl">${d.label}</div></div></div>`);
    el.appendChild(paletteChips());
  } else {
    el = h(`<div class="row stack"><div class="head">${ic}<div class="lbl">${d.label}${tag}</div><span class="val"></span></div>${showDesc ? `<div class="desc">${d.desc}</div>` : ''}</div>`);
    const val = el.querySelector('.val');
    el.appendChild(d.type === 'enum' ? segEl(key, { full: true }) : sliderEl(key));
    bind(val, () => { val.textContent = d.type === 'enum' ? '' : valueText(key); });
  }
  return bind(el, () => {
    el.style.display = available(key) && enabled(key) ? '' : 'none';
  });
}

/* ---------------------------------------------------------------- chrome */
function statusbar() {
  return h(`<div class="statusbar"><span>9:41</span><span>▾ ▴ ◼ 87%</span></div>`);
}
let videoMode = false, recording = false, recStart = 0;
/** Standard bottom toolbar; `onSettings` decides what the right button does.
 *  As in the app: in video mode a mic button sits at the right end of the
 *  PHOTO / VIDEO row; while recording the row shows the timer and mic state. */
function toolbar({ onSettings, settingsIcon = 'gear', settingsLabel = 'Settings', extra } = {}) {
  const el = h(`<div class="toolbar">
    <div class="modes"><button data-m="0">PHOTO</button><button data-m="1">VIDEO</button>
      <span class="rectime"></span><button class="micbtn"></button></div>
    <div class="tools">
      <button class="toolbtn" data-a="shutter">${icon('shutter')}<span>Shutter</span></button>
      <button class="release"></button>
      <button class="toolbtn" data-a="settings">${icon(settingsIcon)}<span>${settingsLabel}</span></button>
    </div></div>`);
  if (extra) el.querySelector('.modes').after(extra);
  const row = el.querySelector('.modes'), modes = row.querySelectorAll('[data-m]'), rel = el.querySelector('.release');
  const mic = row.querySelector('.micbtn'), time = row.querySelector('.rectime');
  const upd = () => {
    modes.forEach(b => b.classList.toggle('on', (b.dataset.m === '1') === videoMode));
    rel.className = 'release' + (recording ? ' rec' : videoMode ? ' video' : '');
    row.classList.toggle('recording', recording);
    mic.style.display = videoMode && !recording ? '' : 'none';
    mic.innerHTML = icon(State.s.recordAudio ? 'mic' : 'micoff');
    mic.classList.toggle('on', State.s.recordAudio);
    mic.title = State.s.recordAudio ? 'Sound on: tap to record without sound' : 'Sound off: tap to record sound';
  };
  const tick = () => {
    if (!recording) return;
    const t = Math.floor((Date.now() - recStart) / 1000);
    time.innerHTML = `● ${String(Math.floor(t / 60)).padStart(2, '0')}:${String(t % 60).padStart(2, '0')}` + icon(State.s.recordAudio ? 'mic' : 'micoff', 'sm');
    time.classList.toggle('mute', !State.s.recordAudio);
    setTimeout(tick, 500);
  };
  modes.forEach(b => b.onclick = () => { videoMode = b.dataset.m === '1'; upd(); });
  mic.onclick = () => { State.set('recordAudio', !State.s.recordAudio); toast(State.s.recordAudio ? 'Videos record sound' : 'Videos without sound'); };
  rel.onclick = () => {
    if (videoMode) { recording = !recording; recStart = Date.now(); tick(); if (!recording) toast('Video saved'); }
    else { flash(); toast('Photo saved'); }
    upd();
  };
  el.querySelector('[data-a=shutter]').onclick = () => toast(isTiny() ? 'P2 Pro: shutter click' : 'Shutter…');
  el.querySelector('[data-a=settings]').onclick = onSettings;
  bind(el, upd);
  return el;
}
/** Status badges (LIVE, CSV, Shutter) for the top bar. */
function badgesEl() {
  const el = h('<div style="display:flex;gap:6px"></div>');
  return bind(el, () => {
    el.innerHTML = '';
    if (State.s.stream) el.appendChild(h('<span class="badge" style="background:var(--teal)">LIVE · 2</span>'));
    if (State.s.csv) el.appendChild(h('<span class="badge" style="background:#555">CSV</span>'));
    if (State.s.fixedScale) el.appendChild(h('<span class="badge" style="background:#5a4a20;color:var(--gold)">FIXED</span>'));
  });
}
let toastTimer;
function toast(msg) {
  let el = document.querySelector('.toast');
  if (!el) { el = h('<div class="toast"></div>'); document.body.appendChild(el); }
  el.textContent = msg; el.classList.add('show');
  clearTimeout(toastTimer); toastTimer = setTimeout(() => el.classList.remove('show'), 1600);
}
function flash() {
  let el = document.querySelector('.flash');
  if (!el) { el = h('<div class="flash"></div>'); document.body.appendChild(el); }
  el.style.transition = 'none'; el.style.opacity = .8;
  requestAnimationFrame(() => { el.style.transition = 'opacity .35s'; el.style.opacity = 0; });
}
/** A classic full-screen settings page; returns {el, open(), close()}. */
function pageEl(title, build) {
  const el = h(`<div class="page"><div class="appbar"><button data-x>${icon('back')}</button><span>${title}</span></div><div class="body"></div></div>`);
  document.body.appendChild(el);
  const p = { el, body: el.querySelector('.body'), open() { p.body.innerHTML = ''; build(p.body); el.classList.add('open'); }, close() { el.classList.remove('open'); } };
  el.querySelector('[data-x]').onclick = p.close;
  return p;
}
function sectionEl(title) { return h(`<div class="section">${title}</div>`); }
