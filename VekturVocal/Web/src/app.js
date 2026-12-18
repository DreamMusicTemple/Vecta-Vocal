// Vektur Vocal - web test version: interface, presets, MIDI, keyboard, face control.
// Dream Music Temple. Mirrors the SwiftUI interface in Shared/.
'use strict';

const DSP_SOURCE = document.getElementById('dsp-src').textContent;
const DSP = new Function(DSP_SOURCE + '\nreturn { paramTable, BiquadCoef, designEqBand, SCALES, scaleMask, M, CHAIN_NAMES, DEFAULT_CHAIN, MOD_SOURCES, LFO_SHAPES, buildLfoTable, lyricsToSyllables, speechNotes, clipToText, clipFromText, PH_NAMES, generateProgression, progressionToText, progressionFromText, chordName, chordNumeral, voiceChord };')();
// Colours come from the active interface design (CSS variables), so every control follows a theme change.
const C = { cyan: 'var(--cyan)', magenta: 'var(--magenta)', lime: 'var(--lime)', amber: 'var(--amber)' };
const LAYER_COLORS = [C.cyan, C.magenta, C.lime, C.amber];
// Canvas drawing needs real colour values: read the variable from the page.
function cssVar(name) { return getComputedStyle(document.documentElement).getPropertyValue(name).trim() || '#888'; }
const THEMES = [
  { id: 'neon', title: 'Midnight Neon', blurb: 'Dark panels with cyan, magenta, lime and amber lights. The original look.' },
  { id: 'metal', title: 'Metal Hardware', blurb: 'Brushed gunmetal, chrome knobs and orange indicator lamps, like rack hardware.' },
  { id: 'nature', title: 'Green Nature', blurb: 'Moss and bark tones with a faint landscape engraving, wooden knobs and leaf-green lights.' },
  { id: 'mecha', title: 'Japanese Manga Robot', blurb: 'Navy armour plating, bold outlines, octagonal knobs with hazard rings, red and yellow signals.' },
  { id: 'snow', title: 'Snow', blurb: 'A light theme: frosted white panels, porcelain knobs and ice-blue lights.' },
  { id: 'blueprint', title: 'Blue Print', blurb: 'Architectural blueprint paper: blue sheets, a measuring grid and white line-drawn controls.' },
  { id: 'alien', title: 'Alien Invasion', blurb: 'Deep purple night, martian green and fire orange, with a comic-book invasion blended into the panels.' },
  { id: 'savanna', title: 'Savanna Sunset', blurb: 'Golden dusk over the plains: warm amber panels, wooden knobs and a sunset landscape behind everything.' },
];
const BANK_USER = 'User Artist', BANK_FACTORY = 'DMT CYMATICS';
const store = {
  get(key, fallback) { try { const v = localStorage.getItem(key); return v === null ? fallback : JSON.parse(v); } catch (e) { return fallback; } },
  set(key, value) { try { localStorage.setItem(key, JSON.stringify(value)); return true; } catch (e) { return false; } },
};

// ---------------------------------------------------------------- tiny DOM helper

function h(tag, attrs, ...children) {
  const el = document.createElementNS(tag === 'svg' || attrs?.svg ? 'http://www.w3.org/2000/svg' : 'http://www.w3.org/1999/xhtml', tag);
  if (attrs) for (const [k, v] of Object.entries(attrs)) {
    if (k === 'svg' || v === undefined || v === null || v === false) continue;
    if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
    else if (k === 'style' && typeof v === 'object') {
      for (const [prop, val] of Object.entries(v)) {
        if (val === undefined || val === null) continue;
        if (prop.startsWith('--')) el.style.setProperty(prop, val); else el.style[prop] = val;
      }
    }
    else el.setAttribute(k, v === true ? '' : v);
  }
  for (const c of children.flat()) if (c !== null && c !== undefined && c !== false) el.append(c.nodeType ? c : String(c));
  return el;
}
const $ = (id) => document.getElementById(id);
function toast(message) {
  const t = $('toast'); t.textContent = message; t.classList.add('show');
  clearTimeout(toast.timer); toast.timer = setTimeout(() => t.classList.remove('show'), 2600);
}

// ---------------------------------------------------------------- parameters

const P = {};
for (const info of DSP.paramTable) P[info.identifier] = { info, value: info.def, subs: [] };
let node = null, ctx = null, analyser = null;
const post = (msg) => { if (node) node.port.postMessage(msg); };

const isLog = (info) => (info.unit === 3 || info.unit === 5 || info.unit === 6) && info.min > 0;
const COUNTS = new Set(['arp_octaves', 'arp_steps', 'arp_ratchet', 'arp_repeat', 'tempo', 'polyphony']);
const isStepped = (info) => info.unit === 1 || info.unit === 2 || info.unit === 10 || info.identifier === 'chord_octave' || info.identifier.endsWith('_semi') || info.identifier.endsWith('octave') || info.identifier === 'bend_range' || COUNTS.has(info.identifier);
function setP(id, v, send = true) {
  const p = P[id];
  if (!p) { console.warn('unknown parameter', id); return; }
  v = Math.min(p.info.max, Math.max(p.info.min, Number(v)));
  if (isStepped(p.info)) v = Math.round(v);
  if (!(v === v)) return;
  if (v === p.value && !send) return;
  p.value = v;
  for (const f of p.subs) f(v);
  if (send) post({ type: 'param', address: p.info.address, value: v });
  saveSessionSoon();
}
function sub(id, fn) { P[id].subs.push(fn); fn(P[id].value); }
function norm(id) {
  const { info, value } = P[id];
  if (isLog(info)) return Math.log(value / info.min) / Math.log(info.max / info.min);
  return (value - info.min) / (info.max - info.min);
}
function setNorm(id, n) {
  const { info } = P[id]; n = Math.min(1, Math.max(0, n));
  setP(id, isLog(info) ? info.min * Math.pow(info.max / info.min, n) : info.min + n * (info.max - info.min));
}
function display(id) {
  const { info, value: v } = P[id];
  switch (info.unit) {
    case 1: return v > 0.5 ? 'On' : 'Off';
    case 2: return info.labels[Math.round(v)] ?? String(Math.round(v));
    case 3: return v >= 1000 ? (v / 1000).toFixed(1) + ' kHz' : v >= 100 ? v.toFixed(0) + ' Hz' : v >= 10 ? v.toFixed(1) + ' Hz' : v.toFixed(2) + ' Hz';
    case 4: return (v >= 0 ? '+' : '') + v.toFixed(1) + ' dB';
    case 5: return v >= 1000 ? (v / 1000).toFixed(2) + ' s' : v.toFixed(0) + ' ms';
    case 6: return v.toFixed(1) + ' s';
    case 7: return (v * 100).toFixed(0) + '%';
    case 8: return (v >= 0 ? '+' : '') + (isStepped(info) ? v.toFixed(0) : v.toFixed(1)) + ' st';
    case 9: return (v >= 0 ? '+' : '') + v.toFixed(0) + ' c';
    case 10: return NOTE_NAMES[Math.round(v) % 12] + (Math.floor(Math.round(v) / 12) - 1);
    default:
      if (info.identifier === 'tempo') return v.toFixed(0) + ' BPM';
      if (COUNTS.has(info.identifier)) return v.toFixed(0);
      return isStepped(info) ? (v >= 0 ? '+' : '') + v.toFixed(0) : v.toFixed(2);
  }
}
const idByAddress = new Map(DSP.paramTable.map((p) => [p.address, p.identifier]));
const lid = (layer, name) => 'l' + (layer + 1) + '_' + name;
function sendAllParams() {
  post({ type: 'params', values: Object.values(P).map((p) => [p.info.address, p.value]) });
}

// ---------------------------------------------------------------- controls

// ---------------------------------------------------------------- modulation state (wires, LFO shapes, MIDI Learn)

const SOURCE_NAMES = { lfo1: 'LFO 1', lfo2: 'LFO 2', lfo3: 'LFO 3', lfo4: 'LFO 4', lfo5: 'LFO 5', lfo6: 'LFO 6', modwheel: 'Mod wheel',
  pressure: 'Aftertouch', bend: 'Pitch bend', velocity: 'Velocity', note: 'Note (key)', vecx: 'Vector X', vecy: 'Vector Y', random: 'Random per note' };
const SOURCE_TREE = [['LFOs', ['lfo1', 'lfo2', 'lfo3', 'lfo4', 'lfo5', 'lfo6']], ['Performance', ['modwheel', 'pressure', 'bend', 'velocity', 'note']],
  ['Vectors', ['vecx', 'vecy']], ['Random', ['random']]];
const sourceColor = (src) => { const i = DSP.MOD_SOURCES.indexOf(src); return i < 6 ? [C.cyan, C.magenta, C.lime, C.amber, C.cyan, C.magenta][i] : 'var(--silk)'; };
const DEFAULT_NODES = [[0, 0, 0.5], [0.25, 1, 1], [0.75, -1, -0.5], [1, 0, 0]];
const mod = { wires: [], nodes: [0, 1, 2, 3, 4, 5].map(() => DEFAULT_NODES.map((n) => n.slice())), listeners: new Set(),
  lfo: [0, 0, 0, 0, 0, 0], learn: { mode: 'off', target: null, pendingY: false, lastCount: 0 }, midiMap: new Map() };
const isModulatable = (id) => P[id] && P[id].info.unit !== 1 && P[id].info.unit !== 2;
const paramName = (id) => (P[id] ? P[id].info.name : id);
function onModChange(fn) { mod.listeners.add(fn); fn(); }
function modChanged(save = true) {
  post({ type: 'wires', value: mod.wires.slice(0, 64).filter((w) => P[w.dst]).map((w) => ({ src: DSP.MOD_SOURCES.indexOf(w.src), dst: P[w.dst].info.address, amt: w.amt })) });
  for (const fn of mod.listeners) fn();
  if (save) saveSessionSoon();
}
function toggleWire(src, dst) {
  const i = mod.wires.findIndex((w) => w.src === src && w.dst === dst);
  if (i >= 0) mod.wires.splice(i, 1); else if (mod.wires.length < 64) mod.wires.push({ src, dst, amt: 0.5 });
  modChanged();
}
// "lfo1>l1_vowel_x>0.400;..." and six LFO shapes "x,y,c x,y,c|...": the same text the native app saves.
const encodeWires = () => mod.wires.map((w) => `${w.src}>${w.dst}>${w.amt.toFixed(3)}`).join(';');
function parseWires(text) {
  return (text || '').split(';').map((p) => p.split('>')).filter((f) => f.length === 3 && DSP.MOD_SOURCES.includes(f[0]) && isModulatable(f[1]))
    .map((f) => ({ src: f[0], dst: f[1], amt: Math.max(-1, Math.min(1, Number(f[2]) || 0)) }));
}
const sameNodes = (a, b) => a.length === b.length && a.every((n, i) => n.every((v, k) => Math.abs(v - b[i][k]) < 1e-4));
const encodeShapes = () => mod.nodes.map((n) => (sameNodes(n, DEFAULT_NODES) ? '' : n.map((p) => p.map((v) => v.toFixed(3)).join(',')).join(' '))).join('|');
function parseShapes(text) {
  const out = [0, 1, 2, 3, 4, 5].map(() => DEFAULT_NODES.map((n) => n.slice()));
  (text || '').split('|').slice(0, 6).forEach((part, i) => {
    const nodes = part.split(' ').map((t) => t.split(',').map(Number)).filter((v) => v.length === 3 && v.every((x) => x === x));
    if (nodes.length >= 2) out[i] = nodes;
  });
  return out;
}
function sendLfoNodes(l) { post({ type: 'lfoNodes', lfo: l, nodes: mod.nodes[l] }); }
function setModState(wiresText, shapesText) {
  mod.wires = parseWires(wiresText); mod.nodes = parseShapes(shapesText);
  for (let l = 0; l < 6; ++l) sendLfoNodes(l);
  modChanged(false);
}

// MIDI Learn. A touched control waits for the next controller; the vector pad learns X, then Y.
function postMidiMap() { post({ type: 'midiMap', value: [...mod.midiMap].filter(([, id]) => P[id]).map(([cc, id]) => [cc, P[id].info.address]) }); }
// Learned controllers belong to the preset (and the session), not to the browser.
function saveMidiMap() { postMidiMap(); for (const fn of mod.listeners) fn(); saveSessionSoon(); }
function setMidiMapFrom(list) { mod.midiMap = new Map((list || []).filter(([, v]) => P[v])); postMidiMap(); for (const fn of mod.listeners) fn(); }
const mappingFor = (id) => { for (const [cc, v] of mod.midiMap) if (v === id) return cc; return null; };
function setLearnMode(mode) {
  mod.learn.mode = mode; mod.learn.target = null; mod.learn.pendingY = false;
  document.body.classList.toggle('learn-on', mode === 'learn'); document.body.classList.toggle('unlearn-on', mode === 'unlearn');
  $('learnBar').classList.toggle('show', mode !== 'off');
  learnMessage(mode === 'learn' ? 'MIDI Learn: touch a control, then move a knob or fader on your controller.'
    : mode === 'unlearn' ? 'MIDI Unlearn: touch a control to remove its MIDI mapping.' : '');
  for (const fn of mod.listeners) fn();
}
function learnMessage(t) { $('learnText').textContent = t; }
function learnTouched(id) {
  if (mod.learn.mode === 'learn') {
    mod.learn.target = id; mod.learn.pendingY = id === 'vec_x';
    learnMessage(id === 'vec_x' ? 'Vector pad: move a controller for X, then another for Y.' : 'Now move a controller for ' + paramName(id) + '.');
    document.querySelectorAll('.learn-target').forEach((e) => e.classList.remove('learn-target'));
    return true;
  }
  if (mod.learn.mode === 'unlearn') {
    let n = 0;
    for (const [cc, v] of [...mod.midiMap]) if (v === id || (id === 'vec_x' && v === 'vec_y')) { mod.midiMap.delete(cc); ++n; }
    saveMidiMap();
    learnMessage(n ? 'Removed MIDI from ' + paramName(id) + '.' : paramName(id) + ' has no MIDI mapping.');
    return true;
  }
  return false;
}
function onControlChange(ev) {
  if (!ev || ev.count === mod.learn.lastCount) return;
  mod.learn.lastCount = ev.count;
  const target = mod.learn.target;
  if (mod.learn.mode !== 'learn' || !target) return;
  for (const [cc, v] of [...mod.midiMap]) if (v === target) mod.midiMap.delete(cc);
  mod.midiMap.set(ev.cc, target); saveMidiMap();
  if (mod.learn.pendingY && target === 'vec_x') { mod.learn.target = 'vec_y'; mod.learn.pendingY = false; learnMessage('CC ' + ev.cc + ' → Vector X. Now move a different controller for Y.'); }
  else { mod.learn.target = null; learnMessage('CC ' + ev.cc + ' → ' + paramName(target) + '. Touch another control, or tap Done.'); }
}

// Long-hold source menu: a tree of sources; tapping one adds it to the control or removes it.
let srcMenu = null;
function closeSourceMenu() { if (srcMenu) { srcMenu.remove(); srcMenu = null; } }
function openSourceMenu(id, anchor) {
  closeSourceMenu();
  const body = h('div', { class: 'src-tree' });
  const render = () => {
    body.textContent = '';
    for (const [group, list] of SOURCE_TREE) {
      const count = list.filter((s) => mod.wires.some((w) => w.src === s && w.dst === id)).length;
      body.append(h('details', { open: group === 'LFOs' || count > 0 }, h('summary', null, group, count ? h('span', { class: 'src-count' }, ' ' + count) : null),
        list.map((src) => {
          const w = mod.wires.find((x) => x.src === src && x.dst === id);
          const amt = w ? h('input', { type: 'range', min: -100, max: 100, step: 1, value: Math.round(w.amt * 100), 'aria-label': 'Amount from ' + SOURCE_NAMES[src],
            oninput: (e) => { w.amt = Number(e.target.value) / 100; pct.textContent = e.target.value + '%'; modChanged(); } }) : null;
          const pct = h('span', { class: 'src-pct' }, w ? Math.round(w.amt * 100) + '%' : '');
          return h('div', { class: 'src-row' },
            h('button', { class: 'src-item', role: 'checkbox', 'aria-checked': w ? 'true' : 'false', style: { '--accent': sourceColor(src) }, onclick: () => { toggleWire(src, id); render(); } },
              h('i', { class: 'box' }), SOURCE_NAMES[src]), amt, pct);
        })));
    }
  };
  render();
  srcMenu = h('div', { class: 'src-menu', role: 'dialog', 'aria-label': 'Modulation sources for ' + paramName(id) },
    h('div', { class: 'src-head' }, h('b', null, 'Modulate'), h('span', null, paramName(id))), body,
    h('div', { class: 'row', style: { justifyContent: 'space-between' } }, button('Wire list', () => { closeSourceMenu(); showPage('mod'); $('wireList').scrollIntoView({ block: 'start' }); }, { small: true }),
      button('Close', closeSourceMenu, { small: true, filled: true, color: C.cyan })));
  document.body.append(srcMenu);
  const r = anchor.getBoundingClientRect(), mw = Math.min(300, innerWidth - 16);
  srcMenu.style.width = mw + 'px';
  srcMenu.style.left = Math.max(8, Math.min(innerWidth - mw - 8, r.left + r.width / 2 - mw / 2)) + 'px';
  const top = r.bottom + 6, mh = srcMenu.offsetHeight;
  srcMenu.style.top = (top + mh > innerHeight - 8 ? Math.max(8, r.top - mh - 6) : top) + 'px';
  setTimeout(() => document.addEventListener('pointerdown', function away(e) {
    if (srcMenu && !srcMenu.contains(e.target)) { closeSourceMenu(); document.removeEventListener('pointerdown', away, true); }
    else if (!srcMenu) document.removeEventListener('pointerdown', away, true);
  }, true), 0);
}

// Hardware knob: printed scale with 31 notches (lit up to the value, from the centre on bipolar knobs), a body and a
// pointer. Each interface design has its own body and pointer, drawn once in <svg id="knob-defs"> and shown by CSS.
const KNOB_STYLES = ['machined', 'chrome', 'wood', 'mecha', 'porcelain', 'blueprint'];
function knob(id, label, color = C.cyan, small = false, format = null) {
  const S = 66, c = 33, r = 21, capR = r * 0.74;
  const bipolar = P[id].info.min < 0 && P[id].info.max > 0;
  const pt = (rad, deg) => [c + rad * Math.cos(deg * Math.PI / 180), c + rad * Math.sin(deg * Math.PI / 180)];
  const ticks = [];
  const scale = h('g', { svg: true });
  for (let i = 0; i <= 30; ++i) {
    const a = 135 + 270 * i / 30, major = i % 5 === 0, [x1, y1] = pt(r + 3, a), [x2, y2] = pt(r + (major ? 9 : 6.5), a);
    const ln = h('line', { svg: true, class: 'tick', x1, y1, x2, y2, 'stroke-width': major ? 1.8 : 1.1, 'stroke-linecap': 'round' });
    ticks.push({ ln, t: i / 30, major }); scale.append(ln);
  }
  const bodies = KNOB_STYLES.map((k) => h('use', { svg: true, href: '#kb-' + k, class: 'kb kb-' + k }));
  const [tx, ty] = [c + capR * 0.95, c], s14 = Math.sin(14 * Math.PI / 180), c14 = Math.cos(14 * Math.PI / 180);
  const rot = h('g', { svg: true },
    h('g', { svg: true, class: 'kp kp-machined' },
      h('line', { svg: true, x1: c + capR * 0.25, y1: c, x2: c + capR * 0.92, y2: c, style: { stroke: 'var(--knob-pointer)' }, 'stroke-width': 2.2, 'stroke-linecap': 'round' }),
      h('circle', { svg: true, cx: c + r * 0.87, cy: c, r: 2.3, style: { fill: color }, filter: 'url(#knob-glow)' })),
    h('g', { svg: true, class: 'kp kp-chrome' },
      h('line', { svg: true, x1: c + capR * 0.15, y1: c, x2: c + r - 1, y2: c, style: { stroke: 'var(--knob-pointer)' }, 'stroke-width': 2.4 })),
    h('g', { svg: true, class: 'kp kp-wood' },
      h('line', { svg: true, x1: c + r * 0.2, y1: c, x2: c + r * 0.9, y2: c, style: { stroke: 'var(--knob-pointer)' }, 'stroke-width': 3, 'stroke-linecap': 'round' }),
      h('circle', { svg: true, cx: c + r * 0.9, cy: c, r: 2, style: { fill: color }, filter: 'url(#knob-glow)' })),
    h('g', { svg: true, class: 'kp kp-mecha' },
      h('polygon', { svg: true, points: `${tx},${ty} ${c + capR * 0.2 * c14},${c - capR * 0.2 * s14 - 3} ${c + capR * 0.2 * c14},${c + capR * 0.2 * s14 + 3}`,
        style: { fill: 'var(--knob-pointer)' }, stroke: '#000', 'stroke-width': 1.5, 'stroke-linejoin': 'round' })),
    h('g', { svg: true, class: 'kp kp-blueprint' },
      h('line', { svg: true, x1: c, y1: c, x2: c + r - 1, y2: c, stroke: '#fff', 'stroke-width': 1.4 }),
      h('circle', { svg: true, cx: c + r * 0.62, cy: c, r: 2.4, fill: 'none', stroke: '#fff', 'stroke-width': 1 }),
      h('circle', { svg: true, cx: c + r * 0.62, cy: c, r: 1, style: { fill: color } })),
    h('g', { svg: true, class: 'kp kp-porcelain' },
      h('circle', { svg: true, cx: c + capR * 0.7, cy: c, r: 3, style: { fill: color } })));
  const modArc = h('path', { svg: true, class: 'mod-arc', fill: 'none', 'stroke-width': 2.4, 'stroke-linecap': 'round' });
  const svg = h('svg', { viewBox: `0 0 ${S} ${S}`, 'aria-hidden': 'true' }, scale, ...bodies, rot, modArc);
  const val = h('div', { class: 'val' }), lbl = h('div', { class: 'lbl' }, label);
  const el = h('div', { class: 'knob' + (small ? ' small' : ''), tabindex: 0, role: 'slider', 'aria-label': label }, svg, val, lbl);
  const ccBadge = h('span', { class: 'cc-badge' });
  el.append(ccBadge);
  let startY = 0, startN = 0, lastTap = 0, moved = 0, holdTimer = 0, held = false;
  const canMod = isModulatable(id);
  el.addEventListener('pointerdown', (e) => {
    e.preventDefault();
    if (learnTouched(id)) { el.classList.add('learn-target'); return; }
    el.setPointerCapture(e.pointerId); startY = e.clientY; startN = norm(id); moved = 0; held = false;
    clearTimeout(holdTimer);
    // hold still for half a second to choose modulation sources
    if (canMod) holdTimer = setTimeout(() => { if (moved < 4) { held = true; el.releasePointerCapture(e.pointerId); openSourceMenu(id, el); } }, 550);
  });
  el.addEventListener('pointermove', (e) => {
    if (!el.hasPointerCapture(e.pointerId) || held) return;
    moved = Math.max(moved, Math.abs(e.clientY - startY));
    if (moved >= 4) clearTimeout(holdTimer);
    setNorm(id, startN + (startY - e.clientY) / 170);
  });
  el.addEventListener('pointerup', () => {
    clearTimeout(holdTimer);
    if (held) return;
    if (moved < 4) { const now = performance.now(); if (now - lastTap < 350) setP(id, P[id].info.def); lastTap = now; }
  });
  el.addEventListener('pointercancel', () => clearTimeout(holdTimer));
  el.addEventListener('contextmenu', (e) => { e.preventDefault(); if (canMod) openSourceMenu(id, el); });
  // modulation ring: from the knob's position to where its wires can push it; and the learned controller, if any
  const arcPt = (a) => [c + (r + 12) * Math.cos(a * Math.PI / 180), c + (r + 12) * Math.sin(a * Math.PI / 180)];
  const drawMod = () => {
    const ws = mod.wires.filter((w) => w.dst === id);
    if (!ws.length) { modArc.setAttribute('d', ''); el.classList.remove('modulated'); }
    else {
      const n0 = Math.max(0, Math.min(1, norm(id))), total = ws.reduce((a, w) => a + Math.abs(w.amt), 0);
      const lo = Math.max(0, n0 - total), hi = Math.min(1, n0 + total);
      const [x1, y1] = arcPt(135 + 270 * lo), [x2, y2] = arcPt(135 + 270 * hi);
      modArc.setAttribute('d', `M${x1} ${y1} A${r + 12} ${r + 12} 0 ${(hi - lo) * 270 > 180 ? 1 : 0} 1 ${x2} ${y2}`);
      modArc.style.stroke = sourceColor(ws[0].src);
      el.classList.add('modulated');
    }
    const cc = mappingFor(id);
    ccBadge.textContent = cc === null ? '' : 'CC' + cc;
    el.setAttribute('aria-description', (ws.length ? 'Modulated by ' + ws.map((w) => SOURCE_NAMES[w.src]).join(', ') + '. ' : '') + (canMod ? 'Long press for modulation sources.' : ''));
  };
  onModChange(drawMod);
  el.addEventListener('wheel', (e) => { e.preventDefault(); setNorm(id, norm(id) - e.deltaY * 0.0015); }, { passive: false });
  el.addEventListener('keydown', (e) => {
    const step = isStepped(P[id].info) ? (1 / Math.max(1, P[id].info.max - P[id].info.min)) : 0.02;
    if (e.key === 'ArrowUp' || e.key === 'ArrowRight') { setNorm(id, norm(id) + step); e.preventDefault(); }
    if (e.key === 'ArrowDown' || e.key === 'ArrowLeft') { setNorm(id, norm(id) - step); e.preventDefault(); }
  });
  const refresh = () => {
    const n = Math.max(0, Math.min(1, norm(id)));
    for (const tk of ticks) {
      const lit = bipolar ? ((tk.t >= 0.5 && tk.t <= n + 1e-4) || (tk.t <= 0.5 && tk.t >= n - 1e-4)) : tk.t <= n + 1e-4;
      tk.ln.style.stroke = lit ? color : (tk.major ? 'color-mix(in srgb, var(--silk) 45%, transparent)' : 'var(--track)');
    }
    rot.setAttribute('transform', `rotate(${135 + 270 * n} ${c} ${c})`);
    if (mod.wires.some((w) => w.dst === id)) drawMod();
    const text = el.format ? el.format(P[id].value) : display(id);
    val.textContent = text;
    el.setAttribute('aria-valuetext', text);
  };
  el.format = format;
  sub(id, refresh);
  el.setLabel = (t) => { lbl.textContent = t; el.setAttribute('aria-label', t); };
  el.setFormat = (f) => { el.format = f; refresh(); };
  return el;
}
// LED push button bound to an on/off parameter.
function pill(id, label, color = C.cyan, minWidth) {
  const el = h('button', { class: 'pill', style: { '--accent': color, minWidth: minWidth ? minWidth + 'px' : undefined }, onclick: () => setP(id, P[id].value > 0.5 ? 0 : 1) }, h('i', { class: 'led', 'aria-hidden': 'true' }), label);
  sub(id, (v) => el.setAttribute('aria-pressed', v > 0.5 ? 'true' : 'false'));
  return el;
}
function choice(id, title, color = C.cyan, width) {
  const sel = h('select', { 'aria-label': title || P[id].info.name, onchange: (e) => setP(id, Number(e.target.value)) },
    P[id].info.labels.map((name, i) => h('option', { value: i }, name)));
  if (width) sel.style.width = width + 'px';
  sub(id, (v) => { sel.value = String(Math.round(v)); });
  return h('label', { class: 'select', style: { '--accent': color } }, title ? h('span', null, title) : null, sel);
}
function button(label, onclick, { color, filled, small, half } = {}) {
  return h('button', { class: 'btn' + (filled ? ' filled' : '') + (small ? ' small' : '') + (half ? ' half' : ''), style: color ? { '--accent': color, color: filled ? undefined : color } : undefined, onclick }, label);
}
function panel(title, { accent, trailing, wide } = {}, ...children) {
  const tr = h('div', { class: 'panel-trailing' }, trailing || '');
  const el = h('section', { class: 'panel' + (wide ? ' wide' : '') },
    h('div', { class: 'panel-head' }, h('div', { class: 'panel-title', style: accent ? { '--title-accent': accent } : undefined }, title), tr), ...children);
  el.setTrailing = (t) => { tr.textContent = t; };
  return el;
}
const row = (...c) => h('div', { class: 'row' }, ...c);

// Masonry packing: each panel spans as many 4 px grid rows as its height needs, so panels sit directly under the one
// above instead of lining up in rows. Re-measured whenever a panel changes size or its page is shown.
const MASONRY_ROW = 4, MASONRY_GAP = 8;
const masonryObserver = new ResizeObserver((entries) => {
  for (const e of entries) {
    const el = e.target, hgt = el.getBoundingClientRect().height;
    el.style.gridRowEnd = hgt > 0 ? 'span ' + Math.max(1, Math.ceil((hgt + MASONRY_GAP) / MASONRY_ROW)) : '';
  }
});
function masonry(grid) {
  if (grid.classList.contains('masonry')) return;
  grid.classList.add('masonry');
  for (const el of grid.children) masonryObserver.observe(el);
  new MutationObserver((ms) => ms.forEach((m) => m.addedNodes.forEach((n) => { if (n.nodeType === 1) masonryObserver.observe(n); }))).observe(grid, { childList: true });
}
const note = (t) => h('p', { class: 'note' }, t);

// ---------------------------------------------------------------- layers page

let selectedLayer = 0;
const layerDetails = [], layerCards = [], padViews = [], layerPickButtons = [];
function selectLayer(l) {
  selectedLayer = l;
  layerDetails.forEach((d, i) => { d.style.display = i === l ? '' : 'none'; });
  layerCards.forEach((c, i) => c.classList.toggle('selected', i === l));
  padViews.forEach((p, i) => { p.style.display = i === l ? '' : 'none'; });
  layerPickButtons.forEach((b, i) => b.setAttribute('aria-pressed', i === l ? 'true' : 'false'));
  if (padPanel) padPanel.setTrailing('Layer ' + (l + 1));
}
function buildLayers() {
  const page = $('page-layers');
  const mixer = h('div', { class: 'grid mixer' });
  for (let l = 0; l < 4; ++l) {
    const color = LAYER_COLORS[l];
    const card = h('div', { class: 'layer-card', style: { '--accent': color } },
      h('button', { class: 'layer-tag', 'aria-label': 'Edit layer ' + (l + 1), onclick: () => selectLayer(l) }, 'L' + (l + 1)),
      h('div', { class: 'stack' }, choice(lid(l, 'engine'), null, color), pill(lid(l, 'on'), 'On', color)),
      knob(lid(l, 'level'), 'Level', color));
    card.addEventListener('click', (e) => { if (e.target === card) selectLayer(l); });
    layerCards.push(card); mixer.append(card);
  }
  page.append(mixer, h('div', { class: 'grid', style: { marginBottom: '10px' } }, zonesPanel()));
  for (let l = 0; l < 4; ++l) {
    const color = LAYER_COLORS[l], k = (n, label) => knob(lid(l, n), label, color);
    const shapeA = k('shape_a', 'Resonance'), shapeB = k('shape_b', 'Presence');
    const vocBox = vocoderPanel(l, color);
    const shaping = panel('Layer ' + (l + 1) + ' shaping', { accent: color },
      row(k('formant_shift', 'Formant'), k('throat', 'Throat'), k('breath', 'Breath'), k('tense', 'Tense'), shapeA, shapeB, k('nasal', 'Nasal')));
    sub(lid(l, 'engine'), (v) => {
      vocBox.style.display = Math.round(v) === 3 ? '' : 'none';
      const labels = [['Resonance', 'Presence'], ['Tongue', 'Lip round'], ['Skirt', 'Grain decay'], ['Bands', 'Carrier']][Math.round(v)];
      shapeA.setLabel(labels[0]); shapeB.setLabel(labels[1]); shaping.setTrailing(display(lid(l, 'engine')));
    });
    const voices = [];
    for (let vIdx = 0; vIdx < 4; ++vIdx) {
      const pre = 'h' + (vIdx + 1) + '_', interval = lid(l, pre + 'semi');
      voices.push(h('div', { class: 'voice-row' },
        pill(lid(l, pre + 'on'), vIdx < 2 ? 'Up ' + (vIdx + 1) : 'Down ' + (vIdx - 1), color, 78),
        h('div', { class: 'quick' },
          button('Oct', () => setP(interval, P[interval].value === 12 ? 24 : 12), { small: true }),
          button('5th', () => setP(interval, P[interval].value === 7 ? 19 : 7), { small: true })),
        knob(interval, vIdx < 2 ? 'Up' : 'Down', color, true), knob(lid(l, pre + 'fine'), 'Fine', color, true), knob(lid(l, pre + 'level'), 'Level', color, true)));
    }
    const detail = h('div', { class: 'grid' },
      shaping, vocBox,
      panel('Layer ' + (l + 1) + ' tone', { accent: color }, row(k('low_cut', 'Low cut'), k('high_cut', 'High cut'), k('drive', 'Drive'), k('pan', 'Pan'), k('spread', 'Spread'))),
      panel('Envelope', { accent: color }, row(k('attack', 'Attack'), k('decay', 'Decay'), k('sustain', 'Sustain'), k('release', 'Release'))),
      panel('Autotune', { accent: color },
        row(pill(lid(l, 'tune_on'), 'Autotune', color, 100), k('tune_speed', 'Speed'), k('human', 'Humanise'), choice('key', 'Key', color), choice('scale', 'Scale', color)),
        note('Key and scale are shared by all layers and set on the Voice page too. Speed 0 ms gives the hard stepped effect. With autotune on, the extra voices also snap to the scale.')),
      panel('Pitch', { accent: color }, row(k('octave', 'Octave'), k('semi', 'Semitone'), k('fine', 'Fine'), pill(lid(l, 'bend_on'), 'Pitch bend', color, 110))),
      panel('Extra voices', { accent: color }, ...voices));
    layerDetails.push(detail); page.append(detail);
  }
}

// ---------------------------------------------------------------- voice page

let padPanel = null;
function vowelPad(layer) {
  const color = LAYER_COLORS[layer], xid = lid(layer, 'vowel_x'), yid = lid(layer, 'vowel_y');
  const pts = [['I', 0.05, 0.08], ['E', 0.12, 0.55], ['A', 0.5, 0.95], ['O', 0.88, 0.55], ['U', 0.95, 0.08]];
  const dot = h('circle', { svg: true, r: 11, style: { fill: color } });
  const svg = h('svg', { preserveAspectRatio: 'none' });
  const el = h('div', { class: 'pad', role: 'application', 'aria-label': 'Vowel pad for layer ' + (layer + 1) }, svg);
  const inset = 16;
  function draw() {
    const w = el.clientWidth - inset * 2, hgt = el.clientHeight - inset * 2;
    if (w <= 0) return;
    svg.setAttribute('viewBox', `0 0 ${el.clientWidth} ${el.clientHeight}`);
    svg.textContent = '';
    for (let i = 1; i < 4; ++i) {
      svg.append(h('line', { svg: true, x1: inset + w * i / 4, y1: inset, x2: inset + w * i / 4, y2: inset + hgt, style: { stroke: 'var(--border)' } }));
      svg.append(h('line', { svg: true, x1: inset, y1: inset + hgt * i / 4, x2: inset + w, y2: inset + hgt * i / 4, style: { stroke: 'var(--border)' } }));
    }
    svg.append(h('polygon', { svg: true, points: pts.map((p) => `${inset + p[1] * w},${inset + p[2] * hgt}`).join(' '), fill: 'none', style: { stroke: color }, 'stroke-opacity': 0.35 }));
    for (const p of pts) svg.append(h('text', { svg: true, x: inset + p[1] * w, y: inset + p[2] * hgt + 5, 'text-anchor': 'middle', style: { fill: 'var(--text)' }, 'font-size': 13, 'font-family': 'ui-monospace, Menlo, monospace', 'font-weight': 600 }, p[0]));
    dot.setAttribute('cx', inset + norm(xid) * w); dot.setAttribute('cy', inset + norm(yid) * hgt);
    svg.append(dot);
  }
  const move = (e) => {
    const r = el.getBoundingClientRect();
    setNorm(xid, (e.clientX - r.left - inset) / (r.width - inset * 2));
    setNorm(yid, (e.clientY - r.top - inset) / (r.height - inset * 2));
  };
  el.addEventListener('pointerdown', (e) => { el.setPointerCapture(e.pointerId); move(e); e.preventDefault(); });
  el.addEventListener('pointermove', (e) => { if (el.hasPointerCapture(e.pointerId)) move(e); });
  sub(xid, draw); sub(yid, draw);
  new ResizeObserver(draw).observe(el);
  return el;
}
let face = null;
function buildVoice() {
  const page = $('page-voice');
  const pick = h('div', { class: 'layer-pick' });
  const pads = h('div');
  const follows = h('div');
  for (let l = 0; l < 4; ++l) {
    const b = h('button', { style: { '--accent': LAYER_COLORS[l] }, onclick: () => selectLayer(l), 'aria-label': 'Vowel pad for layer ' + (l + 1) }, 'L' + (l + 1));
    layerPickButtons.push(b); pick.append(b);
    const view = h('div', { style: { display: 'flex', flexDirection: 'column', gap: '10px' } }, vowelPad(l), row(pill(lid(l, 'face'), 'Follow face', LAYER_COLORS[l], 130)));
    padViews.push(view); pads.append(view);
  }
  padPanel = panel('Vowel pad', { trailing: 'Layer 1' }, pick, pads, follows);
  const seqInput = h('input', { type: 'text', class: 'seq', placeholder: 'A E I O U', 'aria-label': 'Vowel sequence',
    oninput: (e) => setSequence(e.target.value) });
  seqInputEl = seqInput;
  face = new FaceControl();
  page.append(h('div', { class: 'grid' },
    padPanel,
    panel('Performance', {},
      row(knob('glide', 'Glide'), knob('vib_rate', 'Vib rate'), knob('vib_depth', 'Vib depth'), knob('vib_delay', 'Vib delay'), knob('bend_range', 'Bend'), pill('mono', 'Mono legato', C.cyan, 120)),
      note('Mod wheel adds vibrato. Pressure and MPE slide brighten the voice. Pitch bend is per channel, so MPE controllers bend each note on its own.')),
    panel('Key and scale', { accent: C.lime },
      row(choice('key', 'Key', C.lime), choice('scale', 'Scale', C.lime), choice('scale_lock', 'Scale lock', C.lime)),
      scaleStrip(),
      note('The keyboard marks the notes of the scale, with the key note in pink. Scale lock Block stops keys outside the scale from playing; Snap moves them to the nearest scale note. Autotune and the extra voices use the same key and scale.')),
    panel('Vowel sequence', {}, row(pill('vowel_seq_on', 'Sequence on', C.cyan, 130)), seqInput,
      note('Type vowels (A E I O U). Each new note sings the next one, up to 32 steps. The sequence restarts after two seconds of silence and is saved with the preset.')),
    face.panel,
    arpPanel()));
}
// Arpeggiator: mode, rate, octaves and gate, plus swing, a 16-step rest/accent pattern, probability, ratchets,
// note repeat and humanise.
function arpPanel() {
  const steps = h('div', { class: 'steps' });
  const cells = [];
  for (let i = 0; i < 16; ++i) {
    const id = 'arp_step' + (i + 1);
    const b = h('button', { class: 'step', 'aria-label': 'Step ' + (i + 1), onclick: () => setP(id, (Math.round(P[id].value) + 1) % 3) }, h('i'), String(i + 1));
    sub(id, (v) => { b.dataset.v = String(Math.round(v)); b.setAttribute('aria-valuetext', ['Rest', 'On', 'Accent'][Math.round(v)]); });
    cells.push(b); steps.append(b);
  }
  sub('arp_steps', (v) => cells.forEach((b, i) => b.classList.toggle('inactive', i >= Math.round(v))));
  return panel('Arpeggiator', { accent: C.amber, trailing: 'Tempo synced', wide: true },
    row(pill('arp_on', 'Arp', C.amber, 70), pill('latch', 'Latch', C.lime, 74), choice('arp_mode', 'Mode', C.amber), choice('arp_rate', 'Rate', C.amber), choice('arp_oct_mode', 'Octave dir', C.amber)),
    row(knob('arp_octaves', 'Octaves', C.amber), knob('arp_gate', 'Gate', C.amber), knob('arp_swing', 'Swing', C.amber), knob('arp_accent', 'Accent', C.amber),
      knob('arp_prob', 'Chance', C.amber), knob('arp_repeat', 'Repeat', C.amber), knob('arp_ratchet', 'Ratchet', C.magenta), knob('arp_ratchet_prob', 'Ratch %', C.magenta),
      knob('arp_humanize', 'Humanise', C.amber), knob('arp_steps', 'Steps', C.amber)),
    h('div', { class: 'panel-title' }, 'Pattern'), steps, tempoControl(),
    note('Hold notes and the arpeggiator plays them in turn, in time with the host or the Tempo. Tap a pattern step to cycle On, Accent (louder) and Rest. Steps sets the pattern length, so 3, 5 or 7 make patterns that drift against the bar. Chance skips steps at random, Repeat plays each note more than once, and Ratchet splits a step into fast repeats with the Ratch % chance. Chord plays all held notes together. Use Latch to keep it running after you let go.'));
}

// ---------------------------------------------------------------- MOD page: six LFOs, custom shape editor, wire list

// Tick box bound to an on/off parameter.
function checkbox(id, label, color = C.cyan) {
  const el = h('button', { class: 'check', role: 'checkbox', style: { '--accent': color }, onclick: () => setP(id, P[id].value > 0.5 ? 0 : 1) }, h('i', { class: 'box' }), label);
  sub(id, (v) => el.setAttribute('aria-checked', v > 0.5 ? 'true' : 'false'));
  return el;
}
function lfoShapeValue(l, shape, ph) {
  switch (shape) {
    case 0: return Math.sin(2 * Math.PI * ph);
    case 1: return ph < 0.25 ? 4 * ph : ph < 0.75 ? 2 - 4 * ph : 4 * ph - 4;
    case 2: return 2 * ph - 1;
    case 3: return 1 - 2 * ph;
    case 4: return ph < 0.5 ? 1 : -1;
    case 5: return ph < 0.25 ? 1 : -1;
    case 6: return 0.8 * Math.sin(2 * Math.PI * ph * 1.3) * Math.cos(2 * Math.PI * ph * 0.7);   // picture of smooth noise
    case 7: return [0.6, -0.3, 0.9, -0.8, 0.1, -0.5, 0.7, -0.1][Math.min(7, Math.floor(ph * 8))];  // picture of sample & hold
    default: return lfoTables[l][Math.round(ph * 256)];
  }
}
const lfoTables = [0, 1, 2, 3, 4, 5].map(() => new Float32Array(257));
function lfoPanel(l) {
  const id = (p) => 'lfo' + (l + 1) + '_' + p, color = [C.cyan, C.magenta, C.lime, C.amber, C.cyan, C.magenta][l];
  const W = 300, H = 120, pad = 10;
  const svg = h('svg', { viewBox: `0 0 ${W} ${H}`, class: 'lfo-scope', 'aria-label': 'LFO ' + (l + 1) + ' shape' });
  const editHint = note('Tap to add a point. Drag points to move them; drag the small diamonds to bend the curve. Double tap a point to remove it.');
  const resetBtn = button('Reset shape', () => { mod.nodes[l] = DEFAULT_NODES.map((n) => n.slice()); nodesChanged(); }, { small: true });
  const X = (x) => pad + x * (W - 2 * pad), Y = (y) => H / 2 - y * (H / 2 - pad);
  const nodes = () => mod.nodes[l];
  const custom = () => Math.round(P[id('shape')].value) === 8;
  function nodesChanged() { DSP.buildLfoTable(nodes(), lfoTables[l]); sendLfoNodes(l); draw(); saveSessionSoon(); }
  const live = h('circle', { svg: true, r: 4, style: { fill: color } });
  function draw() {
    svg.textContent = '';
    svg.append(h('line', { svg: true, x1: pad, y1: H / 2, x2: W - pad, y2: H / 2, style: { stroke: 'var(--border)' } }));
    for (const gx of [0.25, 0.5, 0.75]) svg.append(h('line', { svg: true, x1: X(gx), y1: pad, x2: X(gx), y2: H - pad, style: { stroke: 'var(--border)' }, 'stroke-dasharray': '2 3' }));
    const shape = Math.round(P[id('shape')].value);
    let d = '';
    for (let i = 0; i <= 200; ++i) { const ph = i / 200; d += (i ? 'L' : 'M') + X(ph).toFixed(1) + ' ' + Y(lfoShapeValue(l, shape, ph)).toFixed(1); }
    svg.append(h('path', { svg: true, d, fill: 'none', style: { stroke: color }, 'stroke-width': 2 }));
    if (custom()) {
      const ns = nodes();
      for (let k = 0; k < ns.length - 1; ++k) {
        const mx = (ns[k][0] + ns[k + 1][0]) / 2, cy = ns[k][2];
        svg.append(h('line', { svg: true, x1: X(ns[k][0]), y1: Y(ns[k][1]), x2: X(mx), y2: Y(cy), style: { stroke: 'var(--dim)' }, 'stroke-dasharray': '2 2' }));
        svg.append(h('line', { svg: true, x1: X(mx), y1: Y(cy), x2: X(ns[k + 1][0]), y2: Y(ns[k + 1][1]), style: { stroke: 'var(--dim)' }, 'stroke-dasharray': '2 2' }));
        svg.append(h('rect', { svg: true, x: X(mx) - 4, y: Y(cy) - 4, width: 8, height: 8, transform: `rotate(45 ${X(mx)} ${Y(cy)})`, style: { fill: 'var(--well)', stroke: color } }));
      }
      for (const n of ns) svg.append(h('circle', { svg: true, cx: X(n[0]), cy: Y(n[1]), r: 5.5, style: { fill: color, stroke: 'var(--text)' }, 'stroke-width': 1 }));
    }
    svg.append(live);
  }
  // editing the custom shape
  let drag = null, lastTapT = 0, lastTapNode = -1;
  const toLocal = (e) => { const r = svg.getBoundingClientRect(); return [((e.clientX - r.left) / r.width * W - pad) / (W - 2 * pad), (H / 2 - (e.clientY - r.top) / r.height * H) / (H / 2 - pad)]; };
  svg.addEventListener('pointerdown', (e) => {
    if (!custom()) return;
    e.preventDefault();
    const [x, y] = toLocal(e), ns = nodes(), r = svg.getBoundingClientRect(), sx = (W - 2 * pad) / W * r.width, sy = (H / 2 - pad) / H * r.height;
    const near = (px, py) => Math.hypot((px - x) * sx, (py - y) * sy) < 14;
    let hit = ns.findIndex((n) => near(n[0], n[1]));
    if (hit >= 0) {
      const now = performance.now();
      if (lastTapNode === hit && now - lastTapT < 350 && hit > 0 && hit < ns.length - 1) { ns.splice(hit, 1); nodesChanged(); lastTapNode = -1; return; }
      lastTapNode = hit; lastTapT = now; drag = { kind: 'node', i: hit };
    } else {
      const ci = ns.findIndex((n, k) => k < ns.length - 1 && near((n[0] + ns[k + 1][0]) / 2, n[2]));
      if (ci >= 0) drag = { kind: 'curve', i: ci };
      else if (ns.length < 32 && x > 0 && x < 1) {
        let k = ns.findIndex((n) => n[0] > x); if (k < 1) k = ns.length - 1;
        const yy = Math.max(-1, Math.min(1, y));
        ns.splice(k, 0, [x, yy, (yy + ns[k][1]) / 2]);
        ns[k - 1][2] = (ns[k - 1][1] + yy) / 2;
        drag = { kind: 'node', i: k }; nodesChanged();
      }
    }
    if (drag) svg.setPointerCapture(e.pointerId);
  });
  svg.addEventListener('pointermove', (e) => {
    if (!drag || !svg.hasPointerCapture(e.pointerId)) return;
    const [x, y] = toLocal(e), ns = nodes(), i = drag.i;
    if (drag.kind === 'node') {
      if (i > 0 && i < ns.length - 1) ns[i][0] = Math.max(ns[i - 1][0] + 0.005, Math.min(ns[i + 1][0] - 0.005, x));
      ns[i][1] = Math.max(-1, Math.min(1, y));
    } else ns[i][2] = Math.max(-1.5, Math.min(1.5, y));
    nodesChanged();
  });
  svg.addEventListener('pointerup', () => { drag = null; });
  const rateKnob = knob(id('rate'), 'Rate', color), syncChoice = choice(id('sync_rate'), 'Sync rate', color);
  sub(id('sync'), (v) => { rateKnob.style.display = v > 0.5 ? 'none' : ''; syncChoice.style.display = v > 0.5 ? '' : 'none'; });
  const editBox = h('div', { class: 'row' }, resetBtn, editHint);
  sub(id('shape'), () => { editBox.style.display = custom() ? '' : 'none'; svg.classList.toggle('editable', custom()); draw(); });
  lfoPanels.push({ l, live, X, Y, draw });
  DSP.buildLfoTable(nodes(), lfoTables[l]);
  return panel('LFO ' + (l + 1), { accent: color, trailing: ['0.25', '0.5', '2', '6', '1', '3'][l] + ' Hz default' },
    row(choice(id('shape'), 'Shape', color), pill(id('sync'), 'Tempo sync', color, 110), syncChoice),
    row(rateKnob, knob(id('phase'), 'Phase', color), checkbox(id('hold'), 'Hold', color), checkbox(id('retrig'), 'Retrig', color)),
    svg, editBox);
}
const lfoPanels = [];
function redrawLfos() { for (const p of lfoPanels) { DSP.buildLfoTable(mod.nodes[p.l], lfoTables[p.l]); p.draw(); } }
// The live dot follows each LFO's output (at the right edge, height = value).
function animateLfos() {
  requestAnimationFrame(animateLfos);
  if (!$('page-mod').classList.contains('active')) return;
  for (const p of lfoPanels) { p.live.setAttribute('cx', p.X(1)); p.live.setAttribute('cy', p.Y(mod.lfo[p.l] || 0)); }
}
function buildWireList() {
  const box = h('div', { class: 'wires' });
  const render = () => {
    box.textContent = '';
    if (!mod.wires.length) { box.append(note('No modulation yet. Press and hold any dial (on any page) to choose sources for it, or add one here.')); }
    mod.wires.forEach((w, i) => {
      const srcSel = h('select', { 'aria-label': 'Source', onchange: (e) => { w.src = e.target.value; modChanged(); } },
        DSP.MOD_SOURCES.map((s) => h('option', { value: s, selected: s === w.src }, SOURCE_NAMES[s])));
      const pct = h('span', { class: 'src-pct' }, Math.round(w.amt * 100) + '%');
      const amt = h('input', { type: 'range', min: -100, max: 100, step: 1, value: Math.round(w.amt * 100), 'aria-label': 'Amount',
        oninput: (e) => { w.amt = Number(e.target.value) / 100; pct.textContent = e.target.value + '%'; modChanged(); } });
      box.append(h('div', { class: 'wire', style: { '--accent': sourceColor(w.src) } },
        h('label', { class: 'select' }, srcSel), h('span', { class: 'wire-arrow' }, '→'), h('b', { class: 'wire-dst' }, paramName(w.dst)),
        h('div', { class: 'wire-amt' }, amt, pct), button('Remove', () => { mod.wires.splice(i, 1); modChanged(); }, { small: true, color: C.magenta })));
    });
  };
  mod.listeners.add(render); render();
  // add a wire without leaving the page
  const modIds = DSP.paramTable.filter((p) => p.unit !== 1 && p.unit !== 2).map((p) => p.identifier);
  const addSrc = h('select', { 'aria-label': 'New wire source' }, DSP.MOD_SOURCES.map((s) => h('option', { value: s }, SOURCE_NAMES[s])));
  const addDst = h('select', { 'aria-label': 'New wire destination' }, modIds.map((d) => h('option', { value: d }, paramName(d))));
  addDst.value = 'l1_vowel_x';
  const panelEl = panel('Wire list', { accent: C.amber, trailing: 'Source → destination', wide: true }, box,
    h('div', { class: 'row' }, h('label', { class: 'select' }, h('span', null, 'Source'), addSrc), h('label', { class: 'select' }, h('span', null, 'Destination'), addDst),
      button('Add wire', () => { if (!mod.wires.some((w) => w.src === addSrc.value && w.dst === addDst.value)) toggleWire(addSrc.value, addDst.value); }, { color: C.lime }),
      button('Remove all', () => { if (mod.wires.length && confirm('Remove every modulation wire?')) { mod.wires = []; modChanged(); } }, { color: C.magenta })),
    note('Amount is a share of the destination control\'s full range, from −100% to +100%. Several wires on one control add together. LFOs swing both ways; the mod wheel, aftertouch, velocity and the vector axes push one way only.'));
  panelEl.id = 'wireList';
  return panelEl;
}
function buildMod() {
  $('page-mod').append(h('div', { class: 'grid' }, ...[0, 1, 2, 3, 4, 5].map(lfoPanel), buildWireList()));
  requestAnimationFrame(animateLfos);
}

// ---------------------------------------------------------------- vectors page

// Equal-power weights for the four layers, the same formula as the engine.
function vectorWeights(x, y) {
  x = Math.max(0, Math.min(1, x)); y = Math.max(0, Math.min(1, y));
  return [Math.sqrt((1 - x) * (1 - y)), Math.sqrt(x * (1 - y)), Math.sqrt((1 - x) * y), Math.sqrt(x * y)];
}
const vec = { state: 0, x: 0.5, y: 0.5, progress: 0, path: null, pad: null, dot: null, pathSvg: null, rec: null, recLabel: null, status: null, bar: null, playBtn: null, mix: [] };
function drawVectorPath() {
  if (!vec.pathSvg) return;
  vec.pathSvg.textContent = '';
  const p = vec.path;
  if (!p || p.xy.length < 4) return;
  const inset = 6.5, span = 100 - inset * 2, pts = [];
  for (let i = 0; i < p.xy.length; i += 2) pts.push((inset + p.xy[i] * span).toFixed(2) + ',' + (inset + p.xy[i + 1] * span).toFixed(2));
  vec.pathSvg.append(h('polyline', { svg: true, points: pts.join(' '), fill: 'none', style: { stroke: 'var(--magenta)' }, 'stroke-opacity': 0.75, 'stroke-width': 0.6, 'stroke-dasharray': '1.5 1.2', 'stroke-linecap': 'round' }));
}
function buildVectors() {
  const inset = 6.5;   // percent of the pad kept for the corner labels
  const svg = h('svg', { viewBox: '0 0 100 100', preserveAspectRatio: 'none' });
  for (let l = 0; l < 4; ++l) {
    const cx = l % 2 ? 100 - inset : inset, cy = l < 2 ? inset : 100 - inset;
    const gid = 'vglow' + l;
    svg.append(h('defs', { svg: true }, h('radialGradient', { svg: true, id: gid }, h('stop', { svg: true, offset: 0, style: { stopColor: LAYER_COLORS[l], stopOpacity: 0.35 } }), h('stop', { svg: true, offset: 1, style: { stopColor: LAYER_COLORS[l], stopOpacity: 0 } }))));
    svg.append(h('circle', { svg: true, cx, cy, r: 45, fill: `url(#${gid})` }));
  }
  for (let i = 1; i < 8; ++i) {
    const g = inset + (100 - inset * 2) * i / 8;
    svg.append(h('line', { svg: true, x1: g, y1: inset, x2: g, y2: 100 - inset, style: { stroke: 'var(--border)' }, 'stroke-width': 0.25 }));
    svg.append(h('line', { svg: true, x1: inset, y1: g, x2: 100 - inset, y2: g, style: { stroke: 'var(--border)' }, 'stroke-width': 0.25 }));
  }
  svg.append(h('rect', { svg: true, x: inset, y: inset, width: 100 - inset * 2, height: 100 - inset * 2, fill: 'none', style: { stroke: 'var(--track)' }, 'stroke-width': 0.3 }));
  vec.pathSvg = h('g', { svg: true }); svg.append(vec.pathSvg);
  const finger = h('div', { class: 'finger' }), dot = h('div', { class: 'dot' });
  const corners = [0, 1, 2, 3].map((l) => h('span', { class: 'corner', style: { color: LAYER_COLORS[l], left: l % 2 ? undefined : '6px', right: l % 2 ? '6px' : undefined, top: l < 2 ? '4px' : undefined, bottom: l < 2 ? undefined : '4px' } }, 'L' + (l + 1)));
  const pad = h('div', { class: 'vpad', role: 'application', 'aria-label': 'Vector pad' }, svg, ...corners, finger, dot);
  vec.pad = pad; vec.dot = dot;
  const place = (el, x, y) => { el.style.left = (inset + x * (100 - inset * 2)) + '%'; el.style.top = (inset + y * (100 - inset * 2)) + '%'; };
  const move = (e) => {
    const r = pad.getBoundingClientRect(), span = 1 - inset / 50;
    setP('vec_x', ((e.clientX - r.left) / r.width - inset / 100) / span);
    setP('vec_y', ((e.clientY - r.top) / r.height - inset / 100) / span);
  };
  pad.addEventListener('pointerdown', (e) => { e.preventDefault(); if (learnTouched('vec_x')) return; pad.setPointerCapture(e.pointerId); move(e); });
  pad.addEventListener('pointermove', (e) => { if (pad.hasPointerCapture(e.pointerId)) move(e); });
  const placeFinger = () => place(finger, P.vec_x.value, P.vec_y.value);
  sub('vec_x', placeFinger); sub('vec_y', placeFinger);
  vec.place = place;
  sub('vec_on', (v) => pad.classList.toggle('off', v < 0.5));
  place(dot, 0.5, 0.5);
  const mix = h('div', { class: 'vmix' });
  for (let l = 0; l < 4; ++l) {
    const bar = h('i', { style: { background: LAYER_COLORS[l] } }), label = h('span', null, 'L' + (l + 1));
    mix.append(h('div', null, h('div', { class: 'meter' }, bar), label));
    vec.mix.push({ bar, label });
  }
  const onLabel = h('span', null, 'Vectors');
  const onPill = pill('vec_on', '', C.cyan, 130); onPill.append(onLabel);
  sub('vec_on', (v) => { onLabel.textContent = v > 0.5 ? 'Vectors on' : 'Vectors off'; });

  // recorder
  const lens = h('div', { class: 'row' });
  ['1 bar', '4 bars', '8 bars', '16 bars'].forEach((name, i) => {
    const b = h('button', { class: 'pill', style: { '--accent': C.magenta, minWidth: '66px' }, onclick: () => setP('vec_len', i), 'aria-label': 'Record length ' + name }, h('i', { class: 'led' }), name);
    sub('vec_len', (v) => b.setAttribute('aria-pressed', Math.round(v) === i ? 'true' : 'false'));
    lens.append(b);
  });
  vec.recLabel = h('span', null, 'RECORD');
  vec.rec = h('button', { class: 'rec', 'data-state': '0', onclick: () => {
    if (vec.state === 1 || vec.state === 2) post({ type: 'vector', cmd: 'stop' });
    else post({ type: 'vector', cmd: 'record', bars: [1, 4, 8, 16][Math.round(P.vec_len.value)] });
  } }, h('i'), vec.recLabel);
  vec.playBtn = button('Play', () => post({ type: 'vector', cmd: vec.state === 3 ? 'stop' : 'play' }), { color: C.cyan });
  const clear = button('Clear', () => { post({ type: 'vector', cmd: 'clear' }); vec.path = null; drawVectorPath(); saveSessionSoon(); }, { color: 'var(--dim)' });
  vec.bar = h('i'); const progress = h('div', { class: 'progress' }, vec.bar);
  vec.progressEl = progress;
  vec.status = h('div', { class: 'vstatus' }, 'Nothing recorded');
  $('page-vectors').append(h('div', { class: 'grid' },
    panel('Vector pad', { accent: C.cyan, trailing: 'Layer mix' },
      h('div', { class: 'row', style: { justifyContent: 'space-between' } }, onPill, button('Centre', () => { setP('vec_x', 0.5); setP('vec_y', 0.5); })),
      pad, mix,
      note('Drag across the pad to blend the four layers: each corner is one layer, the centre is an even mix. The mix keeps the overall loudness steady as you move. Layers that are switched off stay silent wherever the pad is.')),
    panel('Record movement', { accent: C.magenta },
      lens, h('div', { class: 'row' }, vec.rec, vec.playBtn, clear), progress, vec.status, tempoControl(),
      note('Press Record, then move the pad. Recording starts on the next bar when the host is playing, or straight away on its own, and stops after the chosen length. The movement then loops in time. Moving the pad during playback does not change the loop; press Stop to play the pad by hand again. The loop is saved with presets and the session.')),
    panel('Layers at the corners', { accent: C.lime },
      ...[0, 1, 2, 3].map((l) => {
        const eng = h('span', { class: 'eng' }), lv = h('span', { class: 'lv' });
        sub(lid(l, 'engine'), () => { eng.textContent = display(lid(l, 'engine')); });
        sub(lid(l, 'level'), () => { lv.textContent = 'Level ' + display(lid(l, 'level')); });
        return h('div', { class: 'corner-row' }, h('b', { style: { color: LAYER_COLORS[l] } }, 'L' + (l + 1)), pill(lid(l, 'on'), 'On', LAYER_COLORS[l], 64), eng, lv);
      }),
      note('Corners: L1 top left, L2 top right, L3 bottom left, L4 bottom right. Switch layers on and choose their engines on the Layers page.'))));
  updateVectorUI();
}
function updateVectorUI() {
  if (!vec.rec) return;
  const st = vec.state, on = P.vec_on.value > 0.5;
  vec.place(vec.dot, vec.x, vec.y);
  const w = on ? vectorWeights(vec.x, vec.y) : [1, 1, 1, 1];
  vec.mix.forEach((m, l) => { m.bar.style.width = (w[l] * 100) + '%'; m.label.textContent = 'L' + (l + 1) + ' ' + Math.round(w[l] * w[l] * 100) + '%'; });
  vec.rec.dataset.state = String(st);
  vec.recLabel.textContent = st === 1 ? 'ARMED' : st === 2 ? 'RECORDING' : 'RECORD';
  vec.rec.setAttribute('aria-label', st === 1 || st === 2 ? 'Stop recording' : 'Record vector movement');
  vec.playBtn.textContent = st === 3 ? 'Stop' : 'Play';
  vec.bar.style.width = (Math.max(0, Math.min(1, vec.progress)) * 100) + '%';
  vec.progressEl.classList.toggle('rec-on', st === 2);
  const bars = [1, 4, 8, 16][Math.round(P.vec_len.value)];
  vec.status.textContent = st === 1 ? 'Waiting for the next bar…' : st === 2 ? 'Recording ' + bars + (bars === 1 ? ' bar' : ' bars')
    : st === 3 ? 'Looping the recorded movement' : (vec.path ? 'Stopped. ' + Math.round(vec.path.lengthBeats / 4) + ' bar loop ready' : 'Nothing recorded');
}

const NOTE_NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
// Notes of the current key and scale as a mask with bit 0 = C.
function scaleMaskFromC() {
  const key = Math.round(P.key.value), mask = DSP.scaleMask(Math.round(P.scale.value));
  let out = 0;
  for (let s = 0; s < 12; ++s) if ((mask >> s) & 1) out |= 1 << ((s + key) % 12);
  return out;
}
function scaleStrip() {
  const cells = NOTE_NAMES.map((n) => h('span', { class: 'note-cell' }, n));
  const el = h('div', { class: 'scale-strip', role: 'img' }, cells);
  const draw = () => {
    const m = scaleMaskFromC(), root = Math.round(P.key.value) % 12;
    cells.forEach((c, i) => { c.className = 'note-cell' + ((m >> i) & 1 ? (i === root ? ' root' : ' in') : ''); });
    el.setAttribute('aria-label', 'Notes in the scale: ' + NOTE_NAMES.filter((_, i) => (m >> i) & 1).join(', '));
  };
  sub('key', draw); sub('scale', draw);
  return el;
}
let vowelSequence = 'A E I O U', seqInputEl = null;
function setSequence(text, updateInput = false) {
  vowelSequence = text;
  const map = { A: 0, E: 1, I: 2, O: 3, U: 4 };
  post({ type: 'sequence', value: [...text.toUpperCase()].filter((c) => c in map).map((c) => map[c]) });
  if (updateInput && seqInputEl) seqInputEl.value = text;
  saveSessionSoon();
}

// Face control in the browser uses MediaPipe Face Landmarker, loaded only when started.
class FaceControl {
  constructor() {
    this.running = false;
    this.values = { jaw: 0, pucker: 0, smile: 0, brow: 0, tilt: 0 };
    this.meters = {};
    const rows = [['jaw', 'Jaw open', 'Vowel open'], ['pucker', 'Lip pucker', 'Vowel back'], ['smile', 'Smile', 'Vowel front'], ['brow', 'Brow raise', 'Vibrato'], ['tilt', 'Head tilt', 'Pitch bend']];
    this.video = h('video', { class: 'face-preview', playsinline: true, muted: true, autoplay: true, 'aria-label': 'Camera preview' });
    this.video.style.display = 'none';
    this.btn = button('Start face control', () => (this.running ? this.stop() : this.start()), { color: C.magenta, filled: true });
    this.btn.style.setProperty('--accent', C.magenta);
    this.status = note('Uses the front camera. Video is processed in this browser tab, is never recorded and is not uploaded. Needs an internet connection the first time to load the face model.');
    this.panel = panel('Face control', { accent: C.magenta },
      row(this.btn, this.video),
      ...rows.map(([k, name, target]) => {
        const bar = h('i', { style: { background: C.magenta } });
        this.meters[k] = bar;
        return h('div', { class: 'meter-row' }, h('span', { class: 'name' }, name), h('span', { class: 'meter' }, bar), h('span', { class: 'num', style: { color: 'var(--dim)', width: '84px' } }, target));
      }),
      this.status,
      note('Layers with Follow face switched on take their vowel from your mouth while tracking runs. Experimental in the web version.'));
  }
  async start() {
    if (!window.isSecureContext || !navigator.mediaDevices?.getUserMedia) { toast('Face control needs a secure (https) page and camera access.'); return; }
    this.btn.textContent = 'Loading…';
    try {
      if (!this.landmarker) {
        const base = 'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.14';
        const vision = await import(base + '/vision_bundle.mjs');
        const files = await vision.FilesetResolver.forVisionTasks(base + '/wasm');
        this.landmarker = await vision.FaceLandmarker.createFromOptions(files, {
          baseOptions: { modelAssetPath: 'https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task', delegate: 'GPU' },
          outputFaceBlendshapes: true, outputFacialTransformationMatrixes: true, runningMode: 'VIDEO', numFaces: 1,
        });
      }
      this.stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'user', width: 640, height: 480 }, audio: false });
      this.video.srcObject = this.stream; this.video.style.display = '';
      await this.video.play();
      this.running = true; this.btn.textContent = 'Stop face control'; this.btn.classList.remove('filled');
      this.panel.setTrailing('TRACKING');
      this.loop();
    } catch (err) {
      console.error(err);
      this.btn.textContent = 'Start face control';
      toast('Face control could not start: ' + (err.message || err));
    }
  }
  loop() {
    if (!this.running) return;
    const t = performance.now();
    if (this.video.readyState >= 2 && t !== this.lastTime) {
      this.lastTime = t;
      const res = this.landmarker.detectForVideo(this.video, t);
      const shapes = res.faceBlendshapes?.[0]?.categories;
      if (shapes) {
        const get = (n) => shapes.find((c) => c.categoryName === n)?.score ?? 0;
        const m = res.facialTransformationMatrixes?.[0]?.data;
        const roll = m ? Math.atan2(m[1], m[0]) : 0;
        const v = { jaw: get('jawOpen'), pucker: get('mouthPucker'), smile: (get('mouthSmileLeft') + get('mouthSmileRight')) / 2, brow: get('browInnerUp'), tilt: Math.max(-1, Math.min(1, -roll / 0.5)) };
        this.values = v;
        post({ type: 'face', ...v, active: true });
        for (const k in v) this.meters[k].style.width = (Math.min(1, Math.abs(v[k])) * 100) + '%';
      }
    }
    requestAnimationFrame(() => this.loop());
  }
  stop() {
    this.running = false;
    if (this.stream) for (const tr of this.stream.getTracks()) tr.stop();
    this.video.style.display = 'none'; this.btn.textContent = 'Start face control'; this.btn.classList.add('filled');
    this.panel.setTrailing('');
    post({ type: 'face', jaw: 0, pucker: 0, smile: 0, brow: 0, tilt: 0, active: false });
    for (const k in this.meters) this.meters[k].style.width = '0%';
  }
}

// ---------------------------------------------------------------- studio and FX pages

const meterEls = {};
function meterRow(name, key, color = C.lime, rev = false) {
  const bar = h('i', { style: { background: color } }), num = h('span', { class: 'num' }, '');
  meterEls[key] = { bar, num };
  return h('div', { class: 'meter-row' }, h('span', { class: 'name', style: { width: '20px', font: '10px var(--mono)', color: 'var(--dim)' } }, name), h('span', { class: 'meter' + (rev ? ' rev' : '') }, bar), num);
}
let eqCanvas = null, dragBand = null;
function buildStudio() {
  const page = $('page-studio');
  eqCanvas = h('canvas', { class: 'analyser', 'aria-label': 'Spectrum analyser and equaliser curve' });
  const bands = h('div', { class: 'bands' });
  const names = ['Low cut', 'Bell 2', 'Bell 3', 'Bell 4', 'Bell 5', 'High shelf'];
  for (let b = 0; b < 6; ++b) {
    const id = 'eq' + (b + 1) + '_';
    bands.append(h('div', { class: 'band' }, h('div', { class: 'panel-title' }, names[b]),
      row(knob(id + 'freq', 'Freq', C.magenta, true), b ? knob(id + 'gain', 'Gain', C.magenta, true) : null, knob(id + 'q', 'Q', C.magenta, true))));
  }
  eqCanvas.addEventListener('pointerdown', (e) => { eqCanvas.setPointerCapture(e.pointerId); dragBand = null; eqDrag(e); });
  eqCanvas.addEventListener('pointermove', (e) => { if (eqCanvas.hasPointerCapture(e.pointerId)) eqDrag(e); });
  eqCanvas.addEventListener('pointerup', () => { dragBand = null; });
  page.append(h('div', { class: 'grid' },
    panel('Equaliser and spectrum', { accent: C.cyan, trailing: 'Drag a band to move it', wide: true }, eqCanvas,
      h('div', { class: 'legend' }, pill('eq_on', 'EQ', C.cyan, 60), h('span', null, h('i', { style: { background: C.cyan } }), 'Spectrum'), h('span', null, h('i', { style: { background: C.magenta } }), 'EQ curve')),
      bands),
    panel('Microphone model', { accent: C.amber, trailing: 'Dry signal' }, choice('mic_model', null, C.amber),
      row(knob('mic_prox', 'Proximity', C.amber), knob('mic_drive', 'Drive', C.amber))),
    panel('Speaker model', { accent: C.magenta, trailing: 'Played back through' }, choice('spk_model', null, C.magenta),
      row(knob('spk_drive', 'Drive', C.magenta), knob('spk_mix', 'Mix', C.magenta)),
      note('Sends the voice through a speaker or cabinet: from studio monitors and hi-fi to guitar cab, megaphone, old TV and a spinning rotary speaker. Mix blends the speaker with the direct sound. Off bypasses it.')),
    panel('De-esser', { accent: C.lime },
      row(pill('deess_on', 'On', C.lime, 60), knob('deess_freq', 'Freq', C.lime), knob('deess_thresh', 'Thresh', C.lime), knob('deess_range', 'Range', C.lime)),
      meterRow('GR', 'deess', C.lime, true)),
    panel('Pop tamer', { accent: C.magenta },
      row(pill('pop_on', 'On', C.magenta, 60), knob('pop_cutoff', 'Cutoff', C.magenta), knob('pop_sens', 'Sens', C.magenta)),
      note('Holds back sudden low-frequency thumps on note starts and plosive sounds.')),
    panel('Audio input', { accent: C.lime },
      row(liveInputButton(), knob('input_level', 'Input level', C.lime)),
      note('Live input plays your microphone or audio interface through the studio chain, and Vocoder layers set to Audio input sing with it. Use headphones to avoid feedback. In the native app this is the same; in Vektur Vocal FX the audio comes from the host track.')),
    panel('Output', { accent: C.cyan }, meterRow('L', 'L'), meterRow('R', 'R'), row(knob('master', 'Master'), pill('limiter_on', 'Limiter', C.magenta, 90)))));
}
// Tempo for the arpeggiator, vector recorder, delay sync and glitch. The native plug-in follows the host instead.
function tempoControl() {
  const k = knob('tempo', 'Tempo', C.lime);
  const info = h('span', { class: 'note' }, 'No host here: Vektur Vocal keeps its own time at this tempo.');
  return h('div', { class: 'row' }, k, info);
}
let chain = DSP.DEFAULT_CHAIN.slice();
const CHAIN_SWITCH = [null, 'pop_on', 'deess_on', 'eq_on', 'chorus_on', 'spectral_on', 'granular_on', 'glitch_on', 'delay_on', 'reverb_on', 'haas_on', null];
const CHAIN_MODEL = { 0: 'mic_model', 11: 'spk_model' };
let chainBox = null;
function setChain(order, save = true) {
  const used = new Set(), out = [];
  for (const id of order) if (id >= 0 && id < DSP.M.Count && !used.has(id)) { used.add(id); out.push(id); }
  for (const id of DSP.DEFAULT_CHAIN) if (!used.has(id)) out.push(id);
  chain = out;
  post({ type: 'chain', value: chain });
  renderChain();
  if (save) saveSessionSoon();
}
function moveModule(id, by) {
  const i = chain.indexOf(id), j = i + by;
  if (i < 0 || j < 0 || j >= chain.length) return;
  const next = chain.slice(); [next[i], next[j]] = [next[j], next[i]];
  setChain(next);
}
const chainSlots = new Map();   // module id -> { el, num, up, down }, built once and reordered
function renderChain() {
  if (!chainBox) return;
  chain.forEach((id, i) => {
    let slot = chainSlots.get(id);
    if (!slot) {
      const sw = CHAIN_SWITCH[id];
      const num = h('span', { class: 'chain-num' });
      const up = h('button', { class: 'arrow', 'aria-label': 'Move ' + DSP.CHAIN_NAMES[id] + ' earlier', onclick: () => moveModule(id, -1) }, '‹');
      const down = h('button', { class: 'arrow', 'aria-label': 'Move ' + DSP.CHAIN_NAMES[id] + ' later', onclick: () => moveModule(id, 1) }, '›');
      const el = h('div', { class: 'chain-slot' }, num, sw ? pill(sw, DSP.CHAIN_NAMES[id], C.lime, 104) : modelIndicator(id), h('div', { class: 'chain-arrows' }, up, down));
      slot = { el, num, up, down };
      chainSlots.set(id, slot);
    }
    slot.num.textContent = String(i + 1);
    slot.up.disabled = i === 0;
    slot.down.disabled = i === chain.length - 1;
    chainBox.append(slot.el);   // appending an existing node moves it, so this reorders
  });
}
// Microphone and speaker have no on switch: they light when a model is chosen (Off bypasses them).
function modelIndicator(id) {
  const el = h('span', { class: 'pill', role: 'status', style: { '--accent': C.lime, minWidth: '104px' } }, h('i', { class: 'led' }), DSP.CHAIN_NAMES[id]);
  sub(CHAIN_MODEL[id], (v) => el.setAttribute('aria-pressed', v > 0.5 ? 'true' : 'false'));
  return el;
}
function buildFX() {
  chainBox = h('div', { class: 'row chain' });
  const specAmount = knob('spectral_amount', 'Smear', C.magenta);
  sub('spectral_mode', (v) => {
    const m = Math.round(v);
    specAmount.setLabel(['Smear', 'Shift', 'Robot', 'Whisper', 'Threshold'][m]);
    specAmount.setFormat(m === 1 ? (x) => ((x - 0.5) * 48 >= 0 ? '+' : '') + ((x - 0.5) * 48).toFixed(1) + ' st' : null);
  });
  $('page-fx').append(
    panel('Signal chain', { accent: C.lime, trailing: 'Layers → chain → limiter', wide: true }, chainBox,
      h('div', { class: 'row', style: { justifyContent: 'space-between' } },
        note('Effects run left to right, top row first. Use the arrows to move a module earlier or later. For example, put Glitch after Delay to cut up the echoes, or Granular before Reverb to blur the grains together.'),
        button('Default order', () => setChain([]), { half: true }))),
    h('div', { class: 'grid', style: { marginTop: '8px' } },
      panel('Chorus', { accent: C.cyan, trailing: 'Ensemble' },
        row(pill('chorus_on', 'On', C.cyan, 60), choice('chorus_mode', 'Mode'), knob('chorus_mix', 'Mix')),
        note('A two-mode bucket-brigade style ensemble. I is slow and wide, II is faster, I + II is a quick shimmer. Turns a single voice into a section.')),
      panel('Spectral', { accent: C.magenta },
        row(pill('spectral_on', 'On', C.magenta, 60), choice('spectral_mode', 'Mode', C.magenta), specAmount, pill('spectral_freeze', 'Freeze', C.cyan, 84), knob('spectral_mix', 'Mix', C.magenta)),
        note('Works on the frequency spectrum. Blur smears it over time, Shift moves every partial up or down without changing speed, Robot and Whisper replace the phase, Gate keeps only the strongest partials. Freeze holds the current spectrum. Adds 21 ms of delay while on.')),
      panel('Granular', { accent: C.lime },
        row(pill('granular_on', 'On', C.lime, 60), knob('granular_size', 'Size', C.lime), knob('granular_density', 'Density', C.lime), knob('granular_pitch', 'Pitch', C.lime),
          knob('granular_spray', 'Spray', C.lime), knob('granular_reverse', 'Reverse', C.lime), knob('granular_mix', 'Mix', C.lime)),
        note('Plays up to 32 short grains taken from the last three seconds. Spray scatters them in time and across the stereo field; Reverse is the chance of a grain playing backwards.')),
      panel('Glitch', { accent: C.amber },
        row(pill('glitch_on', 'On', C.amber, 60), choice('glitch_div', 'Every', C.amber), knob('glitch_chance', 'Chance', C.amber), knob('glitch_crush', 'Crush', C.amber), knob('glitch_mix', 'Mix', C.amber)),
        note('On each beat division a glitch may fire: a stutter repeat, a reverse, a tape stop or a gate chop. Crush lowers the bit depth and sample rate. Follows the tempo.')),
      panel('Haas', { accent: C.magenta },
        row(pill('haas_on', 'On', C.magenta, 60), knob('haas_time', 'Width', C.magenta)),
        note('Delays the right channel by up to 40 ms so the sound spreads wide. Keep it under about 15 ms if the mix may be heard in mono.')),
      panel('Delay', { accent: C.cyan },
        row(pill('delay_on', 'On', C.cyan, 60), choice('delay_type', 'Type'), choice('delay_sync', 'Sync'), knob('tempo', 'Tempo', C.lime)),
        row(knob('delay_time', 'Time'), knob('delay_feedback', 'Feedback'), knob('delay_tone', 'Tone'), knob('delay_mix', 'Mix')),
        note('Tape wobbles and saturates. Ping-pong bounces left and right. Bucket is dark and gritty. Formant passes each echo through a moving vowel. Sync and Glitch follow the tempo (the host tempo in the plug-in, the Tempo knob here).')),
      panel('Reverb', { accent: C.magenta },
        row(pill('reverb_on', 'On', C.magenta, 60), choice('reverb_type', 'Type', C.magenta)),
        row(knob('reverb_predelay', 'Pre-delay', C.magenta), knob('reverb_decay', 'Decay', C.magenta), knob('reverb_size', 'Size', C.magenta), knob('reverb_damp', 'Damping', C.magenta), knob('reverb_mix', 'Mix', C.magenta)),
        note('Plate, Chamber, Hall, Spring, Shimmer (adds an octave above the tail) and Cathedral.'))));
  renderChain();
}

// analyser + EQ drawing
const LOW_HZ = 30, HIGH_HZ = 20000, RANGE_DB = 18;
const fx = (hz, w) => Math.log(hz / LOW_HZ) / Math.log(HIGH_HZ / LOW_HZ) * w;
const fhz = (x, w) => LOW_HZ * Math.pow(HIGH_HZ / LOW_HZ, Math.max(0, Math.min(1, x / Math.max(1, w))));
const fy = (db, hgt) => hgt * 0.5 - db / RANGE_DB * hgt * 0.5;
function eqDrag(e) {
  const r = eqCanvas.getBoundingClientRect(), x = e.clientX - r.left, y = e.clientY - r.top;
  if (dragBand === null) {
    let best = 0, bestD = 1e9;
    for (let b = 0; b < 6; ++b) { const d = Math.abs(fx(P['eq' + (b + 1) + '_freq'].value, r.width) - x); if (d < bestD) { bestD = d; best = b; } }
    dragBand = best;
  }
  setP('eq' + (dragBand + 1) + '_freq', fhz(x, r.width));
  if (dragBand) setP('eq' + (dragBand + 1) + '_gain', (r.height * 0.5 - y) / (r.height * 0.5) * RANGE_DB);
}
let specBuf = null;
function drawAnalyser() {
  requestAnimationFrame(drawAnalyser);
  if (!eqCanvas || !$('page-studio').classList.contains('active')) return;
  const dpr = window.devicePixelRatio || 1, w = eqCanvas.clientWidth, hgt = eqCanvas.clientHeight;
  if (eqCanvas.width !== Math.round(w * dpr) || eqCanvas.height !== Math.round(hgt * dpr)) { eqCanvas.width = Math.round(w * dpr); eqCanvas.height = Math.round(hgt * dpr); }
  const g = eqCanvas.getContext('2d');
  g.setTransform(dpr, 0, 0, dpr, 0, 0); g.clearRect(0, 0, w, hgt);
  const col = { border: cssVar('--border'), track: cssVar('--track'), cyan: cssVar('--cyan'), magenta: cssVar('--magenta'), well: cssVar('--well'), text: cssVar('--text') };
  g.strokeStyle = col.border; g.lineWidth = 1; g.beginPath();
  for (const hz of [50, 100, 200, 500, 1000, 2000, 5000, 10000]) { const x = fx(hz, w); g.moveTo(x, 0); g.lineTo(x, hgt); }
  for (const db of [-12, -6, 6, 12]) { const y = fy(db, hgt); g.moveTo(0, y); g.lineTo(w, y); }
  g.stroke();
  g.strokeStyle = col.track; g.beginPath(); g.moveTo(0, hgt / 2); g.lineTo(w, hgt / 2); g.stroke();
  const sr = ctx ? ctx.sampleRate : 48000;
  if (analyser && settings.analyser) {
    if (!specBuf) specBuf = new Float32Array(analyser.frequencyBinCount);
    analyser.getFloatFrequencyData(specBuf);
    const bins = 96, binHz = sr / analyser.fftSize;
    g.beginPath(); g.moveTo(0, hgt);
    for (let i = 0; i < bins; ++i) {
      const f0 = LOW_HZ * Math.pow(HIGH_HZ / LOW_HZ, i / bins), f1 = LOW_HZ * Math.pow(HIGH_HZ / LOW_HZ, (i + 1) / bins);
      let k0 = Math.max(1, Math.floor(f0 / binHz)), k1 = Math.min(specBuf.length - 1, Math.max(k0, Math.floor(f1 / binHz)));
      let m = -140; for (let k = k0; k <= k1; ++k) m = Math.max(m, specBuf[k]);
      const level = Math.max(0, Math.min(1, (m + 96) / 84));
      g.lineTo((i + 0.5) / bins * w, hgt * (1 - level));
    }
    g.lineTo(w, hgt); g.closePath();
    g.globalAlpha = 0.16; g.fillStyle = col.cyan; g.fill(); g.globalAlpha = 1; g.strokeStyle = col.cyan; g.lineWidth = 1.5; g.stroke();
  }
  // EQ curve, same filter designs as the engine
  const on = P.eq_on.value > 0.5, c = new DSP.BiquadCoef(), pts = 128, resp = new Float64Array(pts), freqs = [];
  for (let i = 0; i < pts; ++i) freqs.push(fhz(i / (pts - 1) * w, w));
  if (on) for (let b = 0; b < 6; ++b) {
    const id = 'eq' + (b + 1) + '_';
    DSP.designEqBand(c, b, P[id + 'freq'].value, P[id + 'gain'].value, P[id + 'q'].value, sr);
    for (let i = 0; i < pts; ++i) resp[i] += 20 * Math.log10(Math.max(1e-9, c.magnitude(Math.min(freqs[i], sr * 0.49), sr)));
  }
  g.beginPath();
  for (let i = 0; i < pts; ++i) { const x = i / (pts - 1) * w, y = fy(Math.max(-24, Math.min(24, resp[i])), hgt); i ? g.lineTo(x, y) : g.moveTo(x, y); }
  g.strokeStyle = col.magenta; g.lineWidth = 2.5; g.stroke();
  g.font = '600 11px ui-monospace, Menlo, monospace'; g.textAlign = 'center'; g.textBaseline = 'middle';
  for (let b = 0; b < 6; ++b) {
    const id = 'eq' + (b + 1) + '_', x = fx(P[id + 'freq'].value, w), y = fy(b ? P[id + 'gain'].value : 0, hgt);
    g.beginPath(); g.arc(x, y, 11, 0, Math.PI * 2);
    g.fillStyle = dragBand === b ? col.magenta : col.well; g.fill(); g.strokeStyle = col.magenta; g.lineWidth = 2; g.stroke();
    g.fillStyle = col.text; g.fillText(String(b + 1), x, y);
  }
}
function onMeters(m) {
  const set = (key, frac, text, color) => { const el = meterEls[key]; if (!el) return; el.bar.style.width = (Math.max(0, Math.min(1, frac)) * 100) + '%'; el.num.textContent = text; if (color) el.bar.style.background = color; };
  for (const [key, peak] of [['L', m.peakL], ['R', m.peakR]]) {
    const db = 20 * Math.log10(Math.max(peak, 1e-6));
    set(key, (db + 60) / 60, db.toFixed(1) + ' dB', peak > 0.89 ? C.magenta : C.lime);
  }
  set('deess', m.deEss / 24, '-' + m.deEss.toFixed(1) + ' dB');
  $('voices').textContent = m.voices + ' voices';
  if (m.lfo) mod.lfo = m.lfo;
  if (m.cc) onControlChange(m.cc);
  if (m.mapped) for (const [a, v] of m.mapped) { const id = idByAddress.get(a); if (id && P[id].value !== v) setP(id, v, false); }
  if (m.vecState !== undefined) {
    vec.state = m.vecState; vec.x = m.vecX; vec.y = m.vecY; vec.progress = m.vecProgress;
    if (vec.path) vec.path.playing = m.vecState === 3;
    if ($('page-vectors').classList.contains('active')) updateVectorUI();
  }
}
function onVectorPath(m) {
  vec.path = m.xy && m.xy.length >= 4 ? { xy: Array.from(m.xy, (v) => Math.round(v * 10000) / 10000), lengthBeats: m.lengthBeats, playing: true } : null;
  drawVectorPath(); saveSessionSoon();
}

// ---------------------------------------------------------------- sing page: lyrics, singer, clips and the piano roll

const SNAPS = [['1/4', 1], ['1/8', 0.5], ['1/16', 0.25], ['1/32', 0.125], ['Off', 0]];
const BAR_CHOICES = [1, 2, 4, 8, 16];
const newClip = (i) => ({ name: 'Clip ' + (i + 1), bars: 4, loop: true, lyrics: '', notes: [] });
const sing = {
  clips: [0, 1, 2, 3, 4, 5, 6, 7].map(newClip), sel: 0, playing: -1, queued: -1, pos: 0, posAt: 0, tempo: 120, singing: false,
  selNotes: new Set(), snap: store.get('vv.snap', 0.25), lastLen: 1,
  view: { x0: 0, ppb: 60, top: 79, pps: 14 }, canvas: null, slotEls: [], onClipChange: new Set(),
};
const clipTextOf = (c) => DSP.clipToText(c);
const NOTE_NAME = (p) => NOTE_NAMES[((p % 12) + 12) % 12] + (Math.floor(p / 12) - 1);
function postClip(i) { post({ type: 'clip', slot: i, text: clipTextOf(sing.clips[i]) }); }
function postAllClips() { post({ type: 'clips', value: sing.clips.map(clipTextOf) }); post({ type: 'clipSelect', slot: sing.sel }); }
function clipChanged(i = sing.sel, { redraw = true } = {}) {
  postClip(i);
  if (redraw) for (const fn of sing.onClipChange) fn();
  saveSessionSoon();
}
// Clips from saved text (session, preset). Missing slots stay empty.
function setClipsFromTexts(texts) {
  sing.clips = [0, 1, 2, 3, 4, 5, 6, 7].map((i) => (texts && texts[i] ? Object.assign(newClip(i), DSP.clipFromText(texts[i])) : newClip(i)));
  for (const c of sing.clips) if (!c.lyrics && !c.notes.length && /^Clip\b/.test(c.name)) { /* empty slot */ }
  sing.selNotes.clear();
  postAllClips();
  for (const fn of sing.onClipChange) fn();
}
const clipsText = () => sing.clips.map(clipTextOf).join('~');
const clipsHaveContent = () => sing.clips.some((c) => c.lyrics || c.notes.length);
// A preset's clip text: clips joined with '~'. A clip with lyrics and no notes gets spoken notes (factory presets do this).
function clipsFromPresetText(text) {
  const parts = String(text || '').split('~');
  const tempo = P.tempo ? P.tempo.value : 120;
  return parts.map((t) => {
    if (!t) return '';
    const c = DSP.clipFromText(t);
    if (!c.notes.length && c.lyrics) {
      c.notes = DSP.speechNotes(c.lyrics, 52, 1, false, tempo);
      const len = c.notes.length ? c.notes[c.notes.length - 1].start + c.notes[c.notes.length - 1].length : 4;
      c.bars = BAR_CHOICES.find((b) => b * 4 >= len) || 16;
    }
    return DSP.clipToText(c);
  });
}

function singerPanel() {
  return panel('Singer', { accent: C.magenta, trailing: 'TYPED WORDS, SUNG' },
    row(pill('sing_on', 'Singer', C.magenta, 90), choice('sing_voice', 'Voice', C.magenta)),
    h('div', { class: 'knobs' }, knob('sing_level', 'Level', C.magenta), knob('sing_choir', 'Choir', C.cyan), knob('sing_formant', 'Formant', C.lime),
      knob('sing_breath', 'Breath', C.cyan), knob('sing_robot', 'Robot', C.amber), knob('sing_human', 'Humanise', C.lime),
      knob('sing_artic', 'Consonants', C.amber), knob('sing_pan', 'Pan', C.cyan)),
    h('div', { class: 'sub-head' }, 'Glide and vibrato'),
    h('div', { class: 'knobs' }, knob('sing_glide', 'Glide time', C.cyan), knob('sing_vib_rate', 'Vib rate', C.magenta),
      knob('sing_vib_depth', 'Vib depth', C.magenta), knob('sing_vib_delay', 'Vib delay', C.magenta)),
    row(choice('sing_keys', 'Keys sing lyrics', C.lime)),
    note('Glide time sets how long a glide note takes to slide from the note before it. A note\'s vibrato amount (set on the piano roll) is a share of Vib depth; the mod wheel adds more. With Keys sing lyrics on, each key you play sings the next syllable of the selected clip\'s lyrics.'));
}

function lyricsPanel() {
  const ta = h('textarea', { rows: 4, 'aria-label': 'Lyrics', placeholder: 'Type words to sing or speak. Example: we are the fu-ture - - a-live', spellcheck: 'false' });
  const chips = h('div', { class: 'syl-chips' }), count = h('span', { class: 'note' });
  const refresh = () => {
    const c = sing.clips[sing.sel];
    if (document.activeElement !== ta) ta.value = c.lyrics;
    const syl = DSP.lyricsToSyllables(c.lyrics);
    chips.textContent = '';
    syl.slice(0, 120).forEach((s, i) => chips.append(h('span', { class: 'syl' + (s.cont ? ' cont' : ''), title: [...s.onset.map((p) => DSP.PH_NAMES[p]), DSP.PH_NAMES[s.vowel], ...s.coda.map((p) => DSP.PH_NAMES[p])].join(' ') },
      h('small', null, i + 1), s.cont ? '~' : s.text)));
    count.textContent = syl.length + ' syllables · ' + c.notes.length + ' notes' + (c.notes.length > syl.length && syl.length ? ' (the lyrics repeat)' : '');
  };
  sing.onClipChange.add(refresh);
  let tmr = 0;
  ta.addEventListener('input', () => { sing.clips[sing.sel].lyrics = ta.value.replace(/[|~"]/g, ''); clearTimeout(tmr); tmr = setTimeout(() => clipChanged(), 150); });
  const pitchSel = h('select', { 'aria-label': 'Speaking pitch' }, Array.from({ length: 37 }, (_, i) => 36 + i).map((p) => h('option', { value: p, selected: p === 52 }, NOTE_NAME(p))));
  const speed = h('input', { type: 'range', min: 0.5, max: 2, step: 0.05, value: 1, 'aria-label': 'Speaking speed' });
  const mono = h('input', { type: 'checkbox', 'aria-label': 'Monotone' });
  const speak = () => {
    const c = sing.clips[sing.sel];
    if (!c.lyrics.trim()) { toast('Type some words first.'); return; }
    const notes = DSP.speechNotes(c.lyrics, Number(pitchSel.value), Number(speed.value), mono.checked, P.tempo.value);
    const end = notes.length ? notes[notes.length - 1].start + notes[notes.length - 1].length : 4;
    c.notes = notes; c.bars = BAR_CHOICES.find((b) => b * 4 >= end) || 16;
    sing.selNotes.clear(); clipChanged(); fitRoll();
  };
  const perSyllable = () => {
    const c = sing.clips[sing.sel], syl = DSP.lyricsToSyllables(c.lyrics);
    if (!syl.length) { toast('Type some words first.'); return; }
    const step = sing.snap > 0 ? Math.max(0.25, sing.snap * 2) : 0.5, p = Number(pitchSel.value) + 12;
    c.notes = syl.map((s, i) => ({ start: i * step, length: step * 0.95, pitch: p, velocity: 0.8, glide: s.cont, vibrato: 0 }));
    c.bars = BAR_CHOICES.find((b) => b * 4 >= syl.length * step) || 16;
    sing.selNotes.clear(); clipChanged(); fitRoll();
  };
  refresh();
  return panel('Lyrics', { accent: C.lime, trailing: 'SPEAK OR SING' }, ta, count, chips,
    row(button('Speak it', speak, { color: C.lime, filled: true }), button('One note per syllable', perSyllable, { color: C.cyan })),
    row(h('label', { class: 'select' }, h('span', null, 'Pitch'), pitchSel), h('label', { class: 'inline' }, 'Speed', speed), h('label', { class: 'inline' }, mono, 'Monotone (robot)')),
    note('Each note on the piano roll sings the next syllable. Split words yourself with hyphens (beau-ti-ful). A lone - holds the last vowel over another note, so a word can slide across several pitches. Spell sounds exactly with phonemes in brackets: [HH AH - L OW]. Speak it writes notes timed and pitched like speech (commas and full stops pause; a question rises).'));
}

function clipsPanel() {
  const grid = h('div', { class: 'clip-slots' });
  sing.slotEls = [];
  for (let i = 0; i < 8; ++i) {
    const name = h('span', { class: 'clip-name' }), info = h('small', null);
    const play = h('button', { class: 'clip-play', 'aria-label': 'Launch clip ' + (i + 1), onclick: (e) => { e.stopPropagation(); launchClip(i); } }, '▶');
    const el = h('div', { class: 'clip-slot', role: 'button', tabindex: 0, 'aria-label': 'Edit clip ' + (i + 1), onclick: () => selectClip(i),
      onkeydown: (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); selectClip(i); } } }, play, h('span', { class: 'clip-text' }, name, info));
    sing.slotEls.push({ el, name, info });
    grid.append(el);
  }
  const nameIn = h('input', { type: 'text', 'aria-label': 'Clip name', maxlength: 24, oninput: (e) => { sing.clips[sing.sel].name = e.target.value.replace(/[|~"]/g, '') || 'Clip'; clipChanged(sing.sel); } });
  const barsSel = h('select', { 'aria-label': 'Clip length', onchange: (e) => { sing.clips[sing.sel].bars = Number(e.target.value); clipChanged(); } },
    BAR_CHOICES.map((b) => h('option', { value: b }, b + (b === 1 ? ' bar' : ' bars'))));
  const loopBtn = h('button', { class: 'pill', style: { '--accent': C.lime }, onclick: () => { const c = sing.clips[sing.sel]; c.loop = !c.loop; clipChanged(); } }, h('i', { class: 'led' }), 'Loop');
  const refresh = () => {
    const c = sing.clips[sing.sel];
    if (document.activeElement !== nameIn) nameIn.value = c.name;
    barsSel.value = String(c.bars); loopBtn.setAttribute('aria-pressed', c.loop ? 'true' : 'false');
    updateSlots();
  };
  sing.onClipChange.add(refresh);
  refresh();
  return panel('Clips', { accent: C.amber, trailing: 'LAUNCH' }, grid,
    row(button('Stop clips', stopClips, { color: C.magenta }), choice('clip_quant', 'Launch', C.amber), pill('clip_follow', 'Follow host', C.amber, 110)),
    h('div', { class: 'sub-head' }, 'Selected clip'),
    row(h('label', { class: 'select grow' }, h('span', null, 'Name'), nameIn), h('label', { class: 'select' }, h('span', null, 'Length'), barsSel), loopBtn),
    note('Tap a clip to edit it on the piano roll; tap ▶ to launch it. Launch sets when a clip starts: immediately, on the next beat, or on the next bar, so clips change in time. With Follow host on (in a host such as AUM, Cubasis, GarageBand or Logic), clips play only while the host plays, and bar 1 of a clip lines up with the host\'s bars.'));
}
function updateSlots() {
  sing.slotEls.forEach(({ el, name, info }, i) => {
    const c = sing.clips[i];
    name.textContent = c.name;
    info.textContent = c.notes.length ? c.notes.length + ' notes · ' + c.bars + (c.bars === 1 ? ' bar' : ' bars') : (c.lyrics ? 'lyrics' : 'empty');
    el.classList.toggle('selected', i === sing.sel); el.classList.toggle('playing', i === sing.playing); el.classList.toggle('queued', i === sing.queued);
    el.classList.toggle('empty', !c.notes.length && !c.lyrics);
  });
}
function selectClip(i) { sing.sel = i; sing.selNotes.clear(); post({ type: 'clipSelect', slot: i }); for (const fn of sing.onClipChange) fn(); fitRoll(); saveSessionSoon(); }
function launchClip(i) {
  if (!node) { toast('Start audio first.'); return; }
  if (sing.sel !== i) selectClip(i);
  post({ type: 'clipLaunch', slot: i });
}
function stopClips() { post({ type: 'clipStop' }); }

// The piano roll: one finger edits, two fingers pan and pinch-zoom (spread across to zoom time, up and down to zoom pitch).
function pianoRollPanel() {
  const cv = h('canvas', { class: 'roll', tabindex: 0, 'aria-label': 'Piano roll. Tap empty space to add a note, drag a note to move it, drag its right edge to change its length, double-tap to delete. Two fingers pan and zoom.' });
  sing.canvas = cv;
  const V = sing.view, GUT = 46, RULER = 22;
  const clip = () => sing.clips[sing.sel];
  let W = 0, H = 0, dpr = 1;
  const bx = (b) => GUT + (b - V.x0) * V.ppb;
  const py = (p) => RULER + (V.top - p) * V.pps;
  const toBeat = (x) => V.x0 + (x - GUT) / V.ppb;
  const toPitch = (y) => Math.floor(V.top - (y - RULER) / V.pps) + 1;
  const snapB = (b) => (sing.snap > 0 ? Math.round(b / sing.snap) * sing.snap : Math.round(b * 64) / 64);
  const clampView = () => {
    const len = clip().bars * 4;
    V.ppb = Math.max(12, Math.min(480, V.ppb)); V.pps = Math.max(6, Math.min(40, V.pps));
    const visBeats = (W - GUT) / V.ppb, visRows = (H - RULER) / V.pps;
    V.x0 = Math.max(-0.5, Math.min(Math.max(0, len - visBeats * 0.5), V.x0));
    V.top = Math.max(Math.min(127, 24 + visRows), Math.min(127, V.top));
  };
  const syllablesForNotes = () => {
    const c = clip(), syl = DSP.lyricsToSyllables(c.lyrics), order = c.notes.map((n, i) => i).sort((a, b) => c.notes[a].start - c.notes[b].start);
    const out = new Array(c.notes.length).fill('');
    if (!syl.length) { order.forEach((i) => { out[i] = 'ah'; }); return out; }
    order.forEach((i, k) => { const s = syl[k % syl.length]; out[i] = s.cont ? '~' : s.text; });
    return out;
  };
  const draw = () => {
    const r = cv.getBoundingClientRect();
    dpr = window.devicePixelRatio || 1;
    if (Math.round(r.width * dpr) !== cv.width || Math.round(r.height * dpr) !== cv.height) { cv.width = Math.round(r.width * dpr); cv.height = Math.round(r.height * dpr); }
    W = r.width; H = r.height;
    if (!W || !H) return;
    clampView();
    const g = cv.getContext('2d');
    g.setTransform(dpr, 0, 0, dpr, 0, 0);
    const well = cssVar('--well'), track = cssVar('--track'), silk = cssVar('--silk'), text = cssVar('--text');
    const cyan = cssVar('--cyan'), magenta = cssVar('--magenta'), lime = cssVar('--lime'), amber = cssVar('--amber');
    g.fillStyle = well; g.fillRect(0, 0, W, H);
    const c = clip(), len = c.bars * 4, mask = scaleMaskFromC();
    const pLo = Math.floor(V.top - (H - RULER) / V.pps), pHi = Math.ceil(V.top);
    // rows: black keys darker, scale notes faintly lit
    for (let p = pLo; p <= pHi; ++p) {
      const y = py(p), pc = ((p % 12) + 12) % 12, black = [1, 3, 6, 8, 10].includes(pc);
      if (black) { g.fillStyle = 'rgba(0,0,0,0.18)'; g.fillRect(GUT, y, W - GUT, V.pps); }
      if ((mask >> pc) & 1 && P.scale.value > 0) { g.fillStyle = 'rgba(128,255,128,0.04)'; g.fillRect(GUT, y, W - GUT, V.pps); }
      g.fillStyle = pc === 0 ? 'rgba(255,255,255,0.10)' : 'rgba(255,255,255,0.03)'; g.fillRect(GUT, y + V.pps - 1, W - GUT, 1);
    }
    // beat and bar lines
    const b0 = Math.floor(V.x0), b1 = Math.ceil(toBeat(W));
    const sub = V.ppb > 140 ? 0.25 : V.ppb > 60 ? 0.5 : 1;
    for (let b = Math.floor(b0 / sub) * sub; b <= b1; b += sub) {
      const x = bx(b), bar = Math.abs(b % 4) < 1e-6, beat = Math.abs(b % 1) < 1e-6;
      g.fillStyle = bar ? silk : beat ? track : 'rgba(255,255,255,0.05)';
      g.globalAlpha = bar ? 0.55 : 0.8; g.fillRect(Math.round(x), RULER, 1, H - RULER); g.globalAlpha = 1;
    }
    // past the clip's end
    const xe = bx(len);
    if (xe < W) { g.fillStyle = 'rgba(0,0,0,0.35)'; g.fillRect(Math.max(GUT, xe), RULER, W - Math.max(GUT, xe), H - RULER); }
    // notes, glides and vibrato
    const labels = syllablesForNotes();
    const order = c.notes.map((n, i) => i).sort((a, b) => c.notes[a].start - c.notes[b].start);
    g.font = '600 11px system-ui, sans-serif'; g.textBaseline = 'middle';
    order.forEach((i, k) => {
      const n = c.notes[i], x = bx(n.start), w = Math.max(3, n.length * V.ppb), y = py(n.pitch);
      if (x > W || x + w < GUT) return;
      if (n.glide && k > 0) {
        const pn = c.notes[order[k - 1]], x0 = bx(pn.start + pn.length), y0 = py(pn.pitch) + V.pps / 2;
        g.strokeStyle = amber; g.lineWidth = 2; g.setLineDash([4, 3]); g.beginPath(); g.moveTo(Math.min(x0, x), y0);
        g.bezierCurveTo(x - 10, y0, Math.min(x0, x) + 10, y + V.pps / 2, x + 2, y + V.pps / 2); g.stroke(); g.setLineDash([]);
      }
      const sel = sing.selNotes.has(i);
      g.fillStyle = sel ? magenta : cyan; g.globalAlpha = 0.35 + 0.6 * n.velocity;
      g.beginPath(); g.roundRect ? g.roundRect(x + 0.5, y + 1, w - 1, V.pps - 2, 3) : g.rect(x + 0.5, y + 1, w - 1, V.pps - 2); g.fill();
      g.globalAlpha = 1; g.strokeStyle = sel ? '#fff' : 'rgba(0,0,0,0.5)'; g.lineWidth = sel ? 1.5 : 1; g.stroke();
      if (n.vibrato > 0.01 && w > 12) {
        g.strokeStyle = 'rgba(255,255,255,0.85)'; g.lineWidth = 1.2; g.beginPath();
        const amp = Math.min(V.pps * 0.3, 2 + n.vibrato * 4), yy = y + V.pps - 3.5;
        for (let xx = x + 4; xx < x + w - 3; xx += 1) { const yv = yy - amp * 0.5 * (1 + Math.sin((xx - x) * 0.6)); xx === x + 4 ? g.moveTo(xx, yv) : g.lineTo(xx, yv); }
        g.stroke();
      }
      if (w > 14 && V.pps >= 10) { g.fillStyle = '#05070c'; g.save(); g.beginPath(); g.rect(x, y, w - 3, V.pps); g.clip(); g.fillText(labels[i], x + 4, y + V.pps / 2 + 0.5); g.restore(); }
    });
    // piano keys gutter
    for (let p = pLo; p <= pHi; ++p) {
      const y = py(p), pc = ((p % 12) + 12) % 12, black = [1, 3, 6, 8, 10].includes(pc);
      g.fillStyle = black ? '#1a1d24' : '#d9dde6'; g.fillRect(0, y, GUT - 2, V.pps - 1);
      if (pc === 0 || V.pps >= 16) { g.fillStyle = black ? '#c9ced8' : '#11141a'; g.font = '600 10px system-ui, sans-serif'; g.fillText(NOTE_NAME(p), 4, y + V.pps / 2); }
    }
    // ruler with bar numbers and the playhead
    g.fillStyle = cssVar('--panel'); g.fillRect(0, 0, W, RULER);
    g.fillStyle = text; g.font = '600 10px system-ui, sans-serif';
    for (let b = Math.max(0, Math.floor(b0 / 4) * 4); b <= b1; b += 4) { const x = bx(b); if (x >= GUT) { g.fillRect(x, 12, 1, RULER - 12); g.fillText(String(b / 4 + 1), x + 3, 8); } }
    if (sing.playing === sing.sel) {
      const beats = (sing.pos + (performance.now() - sing.posAt) / 1000 * sing.tempo / 60);
      const ph = c.loop ? beats % len : Math.min(beats, len), x = bx(ph);
      if (x >= GUT && x <= W) { g.fillStyle = lime; g.fillRect(x - 1, 0, 2, H); }
    }
    g.fillStyle = cssVar('--panel'); g.fillRect(0, 0, GUT, RULER);
    g.fillStyle = silk; g.fillText(sing.snap ? SNAPS.find((s) => s[1] === sing.snap)[0] : 'FREE', 4, 11);
  };
  sing.drawRoll = draw;
  const hitNote = (x, y) => {
    const c = clip();
    for (let i = c.notes.length - 1; i >= 0; --i) {
      const n = c.notes[i], nx = bx(n.start), nw = Math.max(3, n.length * V.ppb), ny = py(n.pitch);
      if (x >= nx - 2 && x <= nx + nw + 2 && y >= ny && y <= ny + V.pps) return { i, edge: x > nx + nw - Math.min(12, nw * 0.35) };
    }
    return null;
  };
  // pointers
  const pts = new Map();
  let mode = null, start = null, lastTap = { t: 0, i: -1, x: 0, y: 0 }, pending = 0;
  const changed = () => { if (!pending) pending = requestAnimationFrame(() => { pending = 0; clipChanged(sing.sel, { redraw: false }); draw(); refreshInspector(); }); };
  const local = (e) => { const r = cv.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top]; };
  cv.addEventListener('pointerdown', (e) => {
    cv.setPointerCapture(e.pointerId); cv.focus({ preventScroll: true });
    const [x, y] = local(e);
    pts.set(e.pointerId, [x, y]);
    if (pts.size === 2) {
      const [[ax, ay], [bxp, byp]] = [...pts.values()];
      mode = 'pinch';
      start = { mx: (ax + bxp) / 2, my: (ay + byp) / 2, dx: Math.abs(ax - bxp), dy: Math.abs(ay - byp), v: { ...V } };
      return;
    }
    if (pts.size > 2) return;
    const hit = y > RULER && x > GUT ? hitNote(x, y) : null;
    const c = clip();
    if (y <= RULER || x <= GUT) { mode = 'pan'; start = { x, y, v: { ...V } }; return; }
    if (hit) {
      const now = performance.now();
      if (now - lastTap.t < 320 && lastTap.i === hit.i) { // double tap: delete
        c.notes.splice(hit.i, 1); sing.selNotes.clear(); mode = null; lastTap.t = 0; changed(); return;
      }
      lastTap = { t: now, i: hit.i, x, y };
      if (!sing.selNotes.has(hit.i)) { if (!e.shiftKey) sing.selNotes.clear(); sing.selNotes.add(hit.i); }
      else if (e.shiftKey) { sing.selNotes.delete(hit.i); draw(); refreshInspector(); mode = null; return; }
      const n = c.notes[hit.i];
      mode = hit.edge ? 'resize' : 'move';
      start = { x, y, beat: toBeat(x), pitch: toPitch(y), orig: [...sing.selNotes].map((k) => ({ k, s: c.notes[k].start, l: c.notes[k].length, p: c.notes[k].pitch })), anchor: n.start };
      draw(); refreshInspector();
      return;
    }
    mode = 'empty'; start = { x, y, v: { ...V }, moved: 0 };
  });
  cv.addEventListener('pointermove', (e) => {
    if (!pts.has(e.pointerId)) {   // hover cursor
      const [x, y] = local(e), hit = y > RULER && x > GUT ? hitNote(x, y) : null;
      cv.style.cursor = hit ? (hit.edge ? 'ew-resize' : 'grab') : 'crosshair';
      return;
    }
    const [x, y] = local(e);
    pts.set(e.pointerId, [x, y]);
    const c = clip();
    if (mode === 'pinch' && pts.size >= 2) {
      const [[ax, ay], [bxp, byp]] = [...pts.values()];
      const mx = (ax + bxp) / 2, my = (ay + byp) / 2, dx = Math.abs(ax - bxp), dy = Math.abs(ay - byp), s = start;
      // zoom along the axis the fingers spread on, about the point between them; then pan with the midpoint
      const sx = s.dx > 40 ? dx / s.dx : 1, sy = s.dy > 40 ? dy / s.dy : 1;
      const beatAt = s.v.x0 + (s.mx - GUT) / s.v.ppb, pitchAt = s.v.top - (s.my - RULER) / s.v.pps;
      V.ppb = s.v.ppb * sx; V.pps = s.v.pps * sy; clampView();
      V.x0 = beatAt - (mx - GUT) / V.ppb; V.top = pitchAt + (my - RULER) / V.pps;
      clampView(); draw(); return;
    }
    if (mode === 'pan' || (mode === 'empty' && (Math.abs(x - start.x) + Math.abs(y - start.y) > 8 || start.moved))) {
      if (mode === 'empty') start.moved = 1;
      V.x0 = start.v.x0 - (x - start.x) / V.ppb; V.top = start.v.top + (y - start.y) / V.pps; clampView(); draw(); return;
    }
    if (mode === 'move') {
      const db = snapB(start.anchor + toBeat(x) - start.beat) - start.anchor, dp = toPitch(y) - start.pitch;
      const len = c.bars * 4;
      for (const o of start.orig) { const n = c.notes[o.k]; n.start = Math.max(0, Math.min(len - 1 / 32, o.s + db)); n.pitch = Math.max(24, Math.min(108, o.p + dp)); }
      changed(); return;
    }
    if (mode === 'resize') {
      const step = sing.snap > 0 ? sing.snap : 1 / 32;
      for (const o of start.orig) {
        const n = c.notes[o.k];
        n.length = Math.max(step, Math.round((o.l + toBeat(x) - start.beat) / step) * step);
        sing.lastLen = n.length;
      }
      changed();
    }
  });
  const up = (e) => {
    if (!pts.has(e.pointerId)) return;
    pts.delete(e.pointerId);
    if (mode === 'pinch') { if (pts.size === 0) mode = null; else { mode = 'done'; } return; }
    if (mode === 'empty' && !start.moved) {
      const [x, y] = local(e), c = clip();
      const len = sing.snap > 0 ? Math.max(sing.snap, sing.lastLen) : sing.lastLen;
      const b = sing.snap > 0 ? Math.floor(toBeat(x) / sing.snap) * sing.snap : toBeat(x);
      if (b >= 0 && b < c.bars * 4 && c.notes.length < 256) {
        const prev = c.notes.filter((n) => n.start < b).sort((a, z) => z.start - a.start)[0];
        c.notes.push({ start: b, length: Math.min(len, c.bars * 4 - b), pitch: toPitch(y), velocity: 0.8, glide: !!prev && insp.glideDefault, vibrato: insp.vibDefault });
        sing.selNotes = new Set([c.notes.length - 1]);
        changed(); for (const fn of sing.onClipChange) fn();
      }
    } else if (mode === 'move' || mode === 'resize') { for (const fn of sing.onClipChange) fn(); }
    if (pts.size === 0) mode = null;
  };
  cv.addEventListener('pointerup', up); cv.addEventListener('pointercancel', up);
  cv.addEventListener('wheel', (e) => {
    e.preventDefault();
    const [x, y] = local(e);
    if (e.ctrlKey || e.metaKey || e.altKey) {   // trackpad pinch arrives as ctrl + wheel
      const f = Math.exp(-e.deltaY * 0.01);
      if (e.altKey) { const p = V.top - (y - RULER) / V.pps; V.pps *= f; clampView(); V.top = p + (y - RULER) / V.pps; }
      else { const b = toBeat(x); V.ppb *= f; clampView(); V.x0 = b - (x - GUT) / V.ppb; }
    } else {
      const dx = e.shiftKey ? e.deltaY : e.deltaX, dy = e.shiftKey ? 0 : e.deltaY;
      V.x0 += dx / V.ppb; V.top -= dy / V.pps;
    }
    clampView(); draw();
  }, { passive: false });
  cv.addEventListener('keydown', (e) => {
    const c = clip(), sel = [...sing.selNotes];
    if ((e.key === 'Delete' || e.key === 'Backspace') && sel.length) { c.notes = c.notes.filter((_, i) => !sing.selNotes.has(i)); sing.selNotes.clear(); changed(); for (const fn of sing.onClipChange) fn(); e.preventDefault(); }
    else if (e.key === 'ArrowUp' || e.key === 'ArrowDown') { const d = (e.key === 'ArrowUp' ? 1 : -1) * (e.shiftKey ? 12 : 1); for (const i of sel) c.notes[i].pitch = Math.max(24, Math.min(108, c.notes[i].pitch + d)); changed(); e.preventDefault(); }
    else if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') { const d = (e.key === 'ArrowRight' ? 1 : -1) * (sing.snap || 0.125); for (const i of sel) c.notes[i].start = Math.max(0, c.notes[i].start + d); changed(); e.preventDefault(); }
    else if ((e.key === 'a' || e.key === 'A') && (e.metaKey || e.ctrlKey)) { sing.selNotes = new Set(c.notes.map((_, i) => i)); draw(); refreshInspector(); e.preventDefault(); }
  });
  new ResizeObserver(draw).observe(cv);
  // inspector: glide, vibrato and velocity for the selected notes
  const insp = { glideDefault: false, vibDefault: 0 };
  const glide = h('input', { type: 'checkbox', 'aria-label': 'Glide into the selected notes' });
  const vib = h('input', { type: 'range', min: 0, max: 1, step: 0.01, value: 0, 'aria-label': 'Vibrato of the selected notes' });
  const vel = h('input', { type: 'range', min: 0.05, max: 1, step: 0.01, value: 0.8, 'aria-label': 'Velocity of the selected notes' });
  const selInfo = h('span', { class: 'note' });
  const forSel = (fn) => { const c = clip(); for (const i of sing.selNotes) if (c.notes[i]) fn(c.notes[i]); changed(); };
  glide.onchange = () => { insp.glideDefault = glide.checked; forSel((n) => { n.glide = glide.checked; }); };
  vib.oninput = () => { insp.vibDefault = Number(vib.value); forSel((n) => { n.vibrato = Number(vib.value); }); };
  vel.oninput = () => forSel((n) => { n.velocity = Number(vel.value); });
  const refreshInspector = () => {
    const c = clip(), sel = [...sing.selNotes].map((i) => c.notes[i]).filter(Boolean);
    selInfo.textContent = sel.length ? sel.length === 1 ? NOTE_NAME(sel[0].pitch) + ' at beat ' + (sel[0].start + 1).toFixed(2) : sel.length + ' notes selected' : 'No note selected: new notes use these settings';
    if (sel.length) { glide.checked = sel.every((n) => n.glide); vib.value = String(sel[0].vibrato); vel.value = String(sel[0].velocity); }
    else { glide.checked = insp.glideDefault; vib.value = String(insp.vibDefault); }
  };
  sing.onClipChange.add(() => { draw(); refreshInspector(); });
  const snapSel = h('select', { 'aria-label': 'Snap', onchange: (e) => { sing.snap = Number(e.target.value); store.set('vv.snap', sing.snap); draw(); } },
    SNAPS.map(([n, v]) => h('option', { value: v, selected: v === sing.snap }, n)));
  const zoom = (fx, fy) => { const cxp = GUT + (W - GUT) / 2, cyp = RULER + (H - RULER) / 2, b = toBeat(cxp), p = V.top - (cyp - RULER) / V.pps; V.ppb *= fx; V.pps *= fy; clampView(); V.x0 = b - (cxp - GUT) / V.ppb; V.top = p + (cyp - RULER) / V.pps; clampView(); draw(); };
  const tools = h('div', { class: 'roll-tools' },
    h('label', { class: 'select' }, h('span', null, 'Snap'), snapSel),
    button('−', () => zoom(1 / 1.4, 1), { small: true }), h('span', { class: 'note' }, 'Time'), button('+', () => zoom(1.4, 1), { small: true }),
    button('−', () => zoom(1, 1 / 1.25), { small: true }), h('span', { class: 'note' }, 'Pitch'), button('+', () => zoom(1, 1.25), { small: true }),
    button('Fit', () => fitRoll(), { small: true }),
    button('Select all', () => { sing.selNotes = new Set(clip().notes.map((_, i) => i)); draw(); refreshInspector(); }, { small: true }),
    button('Delete', () => { const c = clip(); c.notes = c.notes.filter((_, i) => !sing.selNotes.has(i)); sing.selNotes.clear(); changed(); for (const fn of sing.onClipChange) fn(); }, { small: true, color: C.magenta }),
    button('Clear clip', () => { const c = clip(); if (!c.notes.length || confirmClear()) { c.notes = []; sing.selNotes.clear(); changed(); for (const fn of sing.onClipChange) fn(); } }, { small: true }));
  const inspector = h('div', { class: 'roll-tools' }, selInfo,
    h('label', { class: 'inline' }, glide, 'Glide in'), h('label', { class: 'inline' }, 'Vibrato', vib), h('label', { class: 'inline' }, 'Velocity', vel));
  refreshInspector();
  return panel('Piano roll', { accent: C.cyan, wide: true, trailing: 'NOTES SING THE LYRICS' }, tools, cv, inspector,
    note('Tap empty space to add a note; drag a note to move it, drag its right edge to change its length, double-tap it to delete. One finger on empty space scrolls; two fingers pan, and pinch to zoom: spread sideways to zoom time, up and down to zoom pitch. On a computer: scroll to move, pinch or Ctrl + scroll to zoom time, Alt + scroll to zoom pitch, arrow keys to nudge, Delete to remove. Glide in slides from the note before; dashed lines show the glides and wavy lines show vibrato.'));
}
let clearArmed = 0;
function confirmClear() { const now = performance.now(); if (now - clearArmed < 2500) return true; clearArmed = now; toast('Tap Clear clip again to remove every note.'); return false; }
function fitRoll() {
  const cv = sing.canvas; if (!cv) return;
  const c = sing.clips[sing.sel], V = sing.view, r = cv.getBoundingClientRect();
  if (!r.width) { sing.needsFit = true; return; }   // hidden: fit when the page is shown
  sing.needsFit = false;
  const W = r.width, H = r.height || 320;
  V.ppb = Math.max(12, (W - 46) / (c.bars * 4)); V.x0 = 0;
  if (c.notes.length) {
    const lo = Math.min(...c.notes.map((n) => n.pitch)), hi = Math.max(...c.notes.map((n) => n.pitch));
    V.pps = Math.max(8, Math.min(24, (H - 22) / Math.max(12, hi - lo + 5)));
    V.top = hi + Math.max(2, ((H - 22) / V.pps - (hi - lo + 1)) / 2);
  } else { V.pps = 14; V.top = 79; }
  if (sing.drawRoll) sing.drawRoll();
}
function animateRoll() {
  if ($('page-sing').classList.contains('active') && sing.drawRoll && sing.playing === sing.sel) sing.drawRoll();
  requestAnimationFrame(animateRoll);
}
function buildSing() {
  $('page-sing').append(h('div', { class: 'grid' }, pianoRollPanel(), clipsPanel(), lyricsPanel(), singerPanel()));
  requestAnimationFrame(() => { fitRoll(); animateRoll(); });
}
function onSingMeters(m) {
  if (m.clipPlaying === undefined) return;
  const changed = m.clipPlaying !== sing.playing || m.clipQueued !== sing.queued;
  sing.playing = m.clipPlaying; sing.queued = m.clipQueued; sing.pos = m.clipPos; sing.posAt = performance.now(); sing.tempo = m.tempo || 120;
  if (changed) updateSlots();
}

// ---------------------------------------------------------------- key zones (layers page)

function zonesPanel() {
  const strip = h('div', { class: 'zone-strip', 'aria-hidden': 'true' });
  const LO = 21, HI = 108;   // the drawn range: a piano's keys (zones still reach 0 to 127)
  const bars = [];
  for (let l = 0; l < 4; ++l) {
    const bar = h('div', { class: 'zone-bar', style: { '--accent': LAYER_COLORS[l] } }, h('span', null, 'L' + (l + 1)));
    const rowEl = h('div', { class: 'zone-row' }, bar);
    // drag a bar's ends (or its middle) to move the range
    rowEl.addEventListener('pointerdown', (e) => {
      const r = rowEl.getBoundingClientRect(), noteAt = (x) => Math.round(LO + (HI - LO) * Math.max(0, Math.min(1, (x - r.left) / r.width)));
      const lo = P[lid(l, 'zone_lo')].value, hi = P[lid(l, 'zone_hi')].value, n0 = noteAt(e.clientX);
      const mode = Math.abs(n0 - lo) <= 2 ? 'lo' : Math.abs(n0 - hi) <= 2 ? 'hi' : (n0 > lo && n0 < hi ? 'move' : (n0 < lo ? 'lo' : 'hi'));
      rowEl.setPointerCapture(e.pointerId);
      const move = (ev) => {
        const n = noteAt(ev.clientX);
        if (mode === 'lo') setP(lid(l, 'zone_lo'), Math.min(n, P[lid(l, 'zone_hi')].value));
        else if (mode === 'hi') setP(lid(l, 'zone_hi'), Math.max(n, P[lid(l, 'zone_lo')].value));
        else { const d = Math.max(-lo, Math.min(127 - hi, n - n0)); setP(lid(l, 'zone_lo'), lo + d); setP(lid(l, 'zone_hi'), hi + d); }
      };
      move(e);
      rowEl.onpointermove = (ev) => { if (rowEl.hasPointerCapture(ev.pointerId)) move(ev); };
      rowEl.onpointerup = () => { rowEl.onpointermove = null; };
    });
    const draw = () => {
      const lo = Math.max(LO, P[lid(l, 'zone_lo')].value), hi = Math.min(HI, P[lid(l, 'zone_hi')].value);
      bar.style.left = ((lo - LO) / (HI - LO) * 100) + '%';
      bar.style.width = (Math.max(0, hi - lo) / (HI - LO) * 100) + '%';
      bar.style.opacity = P[lid(l, 'on')].value > 0.5 ? '1' : '0.35';
    };
    for (const id of [lid(l, 'zone_lo'), lid(l, 'zone_hi'), lid(l, 'on')]) sub(id, draw);
    bars.push(rowEl);
  }
  // octave marks
  const marks = h('div', { class: 'zone-marks' });
  for (let n = 24; n <= 108; n += 12) marks.append(h('span', { style: { left: ((n - LO) / (HI - LO) * 100) + '%' } }, 'C' + (n / 12 - 1)));
  strip.append(marks, ...bars);
  const rowsEl = [0, 1, 2, 3].map((l) => h('div', { class: 'zone-line' }, h('b', { style: { color: LAYER_COLORS[l] } }, 'L' + (l + 1)),
    knob(lid(l, 'zone_lo'), 'Lowest key', LAYER_COLORS[l], true), knob(lid(l, 'zone_hi'), 'Highest key', LAYER_COLORS[l], true)));
  const split = (ranges) => { ranges.forEach(([a, b], l) => { setP(lid(l, 'zone_lo'), a); setP(lid(l, 'zone_hi'), b); }); setP('zones_on', 1); };
  return panel('Key zones', { accent: C.lime, wide: true, trailing: 'KEYBOARD SPLITS' },
    row(pill('zones_on', 'Key zones', C.lime, 110),
      button('Full range', () => split([[0, 127], [0, 127], [0, 127], [0, 127]]), { small: true }),
      button('Split at C4', () => { split([[0, 59], [60, 127], [0, 127], [0, 127]]); setP(lid(1, 'on'), 1); }, { small: true }),
      button('Four zones', () => { split([[0, 47], [48, 59], [60, 71], [72, 127]]); for (let l = 0; l < 4; ++l) setP(lid(l, 'on'), 1); }, { small: true })),
    strip, h('div', { class: 'zone-lines' }, ...rowsEl),
    note('With Key zones on, each layer plays only the keys inside its range, so you can split the keyboard: a bass voice on the left hand and a choir on the right, or layers that overlap and cross-fade. Drag the ends of a coloured bar, or drag its middle to move it. Zones are saved with the preset.'));
}

// pro vocoder controls for one layer (shown when the layer's engine is Vocoder)
function vocoderPanel(l, color) {
  const k = (n, label) => knob(lid(l, n), label, color);
  return panel('Layer ' + (l + 1) + ' vocoder', { accent: color, trailing: 'PRO' },
    row(choice(lid(l, 'voc_source'), 'Voice from', color), choice(lid(l, 'voc_bands'), 'Bands', color), choice(lid(l, 'voc_carrier'), 'Carrier', color),
      pill(lid(l, 'voc_freeze'), 'Freeze', color, 90)),
    row(k('voc_attack', 'Attack'), k('voc_release', 'Release'), k('voc_width', 'Band width'), k('voc_shift', 'Formant'), k('voc_sib', 'Sibilance'), k('voc_emph', 'Emphasis')),
    note('Bands: how finely the voice is split (Shape A sets it when this is on Shape A). Carrier: the sound the voice is printed on: Shape B blends saw, pulse and noise; Supersaw is seven detuned saws for huge chords; Noise whispers. Attack and Release: how fast the bands follow the voice (fast for crisp words, slow for smooth pads). Band width: narrow bands ring, wide bands blend. Formant moves the voice up or down without changing the notes. Sibilance adds back S and T sounds. Emphasis lifts the upper bands for clarity. Freeze holds the current spectrum. Audio input uses Live input on the Studio page.'));
}

// ---------------------------------------------------------------- chords page

const chordsUI = { prog: { bars: 8, seed: 1, chords: [] }, sel: -1, playing: false, current: -1, blocks: null, editor: null, onChange: new Set() };
const DEG_NAMES = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII'];
const QUALITY_NAMES = ['From the scale', 'Major', 'Minor', 'Diminished', 'Augmented', 'Dominant 7th', 'Power (no third)'];
const SUS_NAMES = ['None', 'Sus2', 'Sus4'], EXT_NAMES = ['Auto (Density)', 'Triad', '7th', '9th', '11th', '13th'], INV_NAMES = ['Auto (smoothest)', 'Root position', '1st inversion', '2nd inversion', '3rd inversion'];
const chordMask = () => DSP.scaleMask(Math.round(P.scale.value));
const chordKey = () => Math.round(P.key.value);
const chordLabel = (c) => DSP.chordName(c, chordKey(), chordMask(), P.chord_density.value);
function chordsChanged(save = true) {
  post({ type: 'chords', text: DSP.progressionToText(chordsUI.prog) });
  for (const fn of chordsUI.onChange) fn();
  if (save) saveSessionSoon();
}
function setChordsText(text, save = false) {
  chordsUI.prog = text ? DSP.progressionFromText(text) : { bars: 8, seed: 1, chords: [] };
  chordsUI.sel = -1;
  chordsChanged(save);
}
function generateChords() {
  const bars = [4, 8, 16, 32, 64, 128][Math.round(P.chord_bars.value)];
  const seed = (Math.random() * 4294967295) >>> 0 || 1;
  chordsUI.prog = DSP.generateProgression(bars, Math.round(P.chord_rhythm.value), seed);
  chordsUI.sel = -1;
  chordsChanged();
  if (!chordsUI.playing && node) post({ type: 'chordPlay' });
}
function auditionChord(c) {
  if (!node) { toast('Start audio first.'); return; }
  const notes = DSP.voiceChord(c, chordKey(), chordMask(), P.chord_density.value, Math.round(P.chord_octave.value), P.chord_bass.value > 0.5, []);
  for (const n of notes) post({ type: 'midi', data: [0x9E, n, 90] });
  setTimeout(() => { for (const n of notes) post({ type: 'midi', data: [0x8E, n, 0] }); }, 900);
}
function chordGeneratorPanel() {
  const playBtn = h('button', { class: 'pill', style: { '--accent': C.lime, minWidth: '100px' }, onclick: () => {
    if (!node) { toast('Start audio first.'); return; }
    if (!chordsUI.prog.chords.length) { generateChords(); return; }
    post({ type: chordsUI.playing ? 'chordStop' : 'chordPlay' });
  } }, h('i', { class: 'led' }), 'Play');
  chordsUI.playBtn = playBtn;
  return panel('Chord generator', { accent: C.amber, trailing: 'IN THE SELECTED SCALE' },
    row(choice('key', 'Key', C.amber), choice('scale', 'Scale', C.amber)),
    row(choice('chord_bars', 'Length', C.cyan), choice('chord_rhythm', 'Chord rhythm', C.cyan)),
    row(button('Generate', generateChords, { color: C.amber, filled: true }), playBtn, choice('clip_quant', 'Start', C.lime), pill('clip_follow', 'Follow host', C.lime, 110)),
    note('Generate writes a new progression in the key and scale (shared with the Voice page): phrases of four or eight bars that move the way songs do and come home at the end, repeating with variations over longer lengths. The chords play the layers through the keys, so Latch, the arpeggiator, key zones and Keys sing lyrics all work with them. Change the key or scale at any time and the chords follow.'));
}
function chordFeelPanel() {
  return panel('Feel', { accent: C.magenta, trailing: 'LIVE' },
    h('div', { class: 'knobs' }, knob('chord_density', 'Density', C.magenta), knob('chord_human', 'Humanise', C.cyan), knob('chord_natural', 'Naturalise', C.lime),
      knob('chord_legato', 'Legato smoother', C.amber), knob('chord_octave', 'Octave', C.cyan)),
    row(pill('chord_bass', 'Bass note', C.cyan, 110)),
    note('Density: from plain triads up through 7ths and 9ths to lush 11th and 13th chords built from the scale. Humanise: small timing differences, with the notes of a chord rolled from the bottom up. Naturalise: varies how hard each note is played. Legato smoother: lets notes ring into the next chord and holds notes the two chords share, so the changes blend. All four work live while the chords play.'));
}
function chordTimelinePanel() {
  const box = h('div', { class: 'chord-rows' });
  chordsUI.blocks = box;
  const draw = () => {
    box.textContent = '';
    const p = chordsUI.prog, beatsPerRow = 32, total = p.bars * 4;
    if (!p.chords.length) { box.append(note('No chords yet. Press Generate.')); return; }
    for (let r0 = 0; r0 < total; r0 += beatsPerRow) {
      const rowEl = h('div', { class: 'chord-row' }, h('span', { class: 'chord-bar-no' }, String(r0 / 4 + 1)));
      const grid = h('div', { class: 'chord-grid' });
      p.chords.forEach((c, i) => {
        const a = Math.max(c.start, r0), b = Math.min(c.start + c.len, r0 + beatsPerRow, total);
        if (b <= a) return;
        const el = h('button', { class: 'chord-block' + (i === chordsUI.sel ? ' selected' : '') + (i === chordsUI.current ? ' playing' : ''),
          style: { gridColumn: (a - r0 + 1) + ' / span ' + Math.max(1, Math.round(b - a)) }, 'aria-label': 'Chord ' + (i + 1) + ', ' + chordLabel(c),
          onclick: () => { chordsUI.sel = i; draw(); renderChordEditor(); } },
          h('b', null, chordLabel(c)), h('small', null, DSP.chordNumeral(c, chordMask())));
        el.dataset.index = i;
        grid.append(el);
      });
      rowEl.append(grid); box.append(rowEl);
    }
  };
  chordsUI.drawBlocks = draw;
  chordsUI.onChange.add(draw);
  for (const id of ['key', 'scale', 'chord_density']) P[id].subs.push(() => { if (chordsUI.blocks) { draw(); renderChordEditor(); } });
  draw();
  return panel('Progression', { accent: C.cyan, wide: true, trailing: 'TAP A CHORD TO EDIT IT' }, box);
}
function renderChordEditor() {
  const ed = chordsUI.editor; if (!ed) return;
  ed.textContent = '';
  const c = chordsUI.prog.chords[chordsUI.sel];
  if (!c) { ed.append(note('Tap a chord in the progression to change it.')); return; }
  const set = (k, v) => { c[k] = v; chordsChanged(); renderChordEditor(); };
  const sel = (label, names, k) => h('label', { class: 'select' }, h('span', null, label),
    h('select', { 'aria-label': label, onchange: (e) => set(k, Number(e.target.value)) }, names.map((n, i) => h('option', { value: i, selected: c[k] === i }, n))));
  const degNames = DEG_NAMES.map((d, i) => d + '  ·  ' + DSP.chordName({ ...c, degree: i, offset: 0 }, chordKey(), chordMask(), P.chord_density.value));
  const keyShift = h('span', { class: 'row' }, button('−', () => set('offset', Math.max(-11, c.offset - 1)), { small: true }),
    h('span', { class: 'note' }, (c.offset > 0 ? '+' : '') + c.offset + ' st'), button('+', () => set('offset', Math.min(11, c.offset + 1)), { small: true }));
  const oct = h('span', { class: 'row' }, button('−', () => set('oct', Math.max(-2, c.oct - 1)), { small: true }),
    h('span', { class: 'note' }, 'Octave ' + (c.oct > 0 ? '+' : '') + c.oct), button('+', () => set('oct', Math.min(2, c.oct + 1)), { small: true }));
  const i = chordsUI.sel, list = chordsUI.prog.chords;
  ed.append(
    h('div', { class: 'chord-title' }, h('b', null, chordLabel(c)), h('span', null, DSP.chordNumeral(c, chordMask()) + ' · bar ' + (Math.floor(c.start / 4) + 1) + ', ' + c.len + (c.len === 1 ? ' beat' : ' beats'))),
    row(sel('Chord (scale degree)', degNames, 'degree'), sel('Quality', QUALITY_NAMES, 'quality')),
    row(sel('Suspension', SUS_NAMES, 'sus'), sel('Extensions', EXT_NAMES, 'ext'), sel('Inversion', INV_NAMES, 'inv')),
    row(h('span', { class: 'note' }, 'Key shift'), keyShift, oct),
    row(button('Audition', () => auditionChord(c), { color: C.lime }),
      button('Re-roll', () => { let d = c.degree; for (let k = 0; k < 8 && d === c.degree; ++k) d = Math.floor(Math.random() * 7); c.degree = d; c.offset = 0; c.quality = 0; chordsChanged(); renderChordEditor(); }),
      button('Split', () => { if (c.len < 1) return; const half = Math.round(c.len / 2 * 4) / 4; list.splice(i + 1, 0, { ...c, start: c.start + half, len: c.len - half }); c.len = half; chordsChanged(); renderChordEditor(); }, { small: false }),
      button('Merge with next', () => { const n = list[i + 1]; if (!n) return; c.len += n.len; list.splice(i + 1, 1); chordsChanged(); renderChordEditor(); }),
      button('Reset chord', () => { Object.assign(c, { offset: 0, quality: 0, sus: 0, ext: 0, inv: 0, oct: 0 }); chordsChanged(); renderChordEditor(); })),
    note('Chord: which note of the scale it is built on. Quality: built from the scale, or forced major, minor and so on. Suspension swaps the third for the second or fourth. Extensions: Auto follows the Density dial, or fix this chord as a triad, 7th, 9th, 11th or 13th. Inversion: Auto picks the smoothest move from the chord before. Key shift moves just this chord up or down in semitones, for chords borrowed from another key.'));
}
function chordEditorPanel() {
  chordsUI.editor = h('div', { class: 'chord-editor' });
  renderChordEditor();
  return panel('Selected chord', { accent: C.lime, trailing: 'EDIT' }, chordsUI.editor);
}
function buildChords() {
  $('page-chords').append(h('div', { class: 'grid' }, chordGeneratorPanel(), chordFeelPanel(), chordTimelinePanel(), chordEditorPanel()));
}
function onChordMeters(m) {
  if (m.chordPlaying === undefined) return;
  if (m.chordPlaying !== chordsUI.playing) {
    chordsUI.playing = m.chordPlaying;
    if (chordsUI.playBtn) chordsUI.playBtn.setAttribute('aria-pressed', m.chordPlaying ? 'true' : 'false');
  }
  if (m.chord !== chordsUI.current) {
    chordsUI.current = m.chord;
    if (chordsUI.blocks && $('page-chords').classList.contains('active'))
      for (const el of chordsUI.blocks.querySelectorAll('.chord-block')) el.classList.toggle('playing', Number(el.dataset.index) === m.chord);
  }
}

// ---------------------------------------------------------------- keyboard (touch, mouse, computer keys, Web MIDI)

const kb = { octave: store.get('vv.octave', 3), whiteCount: 0, keyEls: new Map(), pointers: new Map(), held: new Map() };
const WHITE_STEPS = [0, 2, 4, 5, 7, 9, 11], BLACK_AFTER = { 0: 1, 1: 3, 3: 6, 4: 8, 5: 10 };
function noteOn(n, vel = 100) { post({ type: 'midi', data: [0x90, n, vel] }); kb.keyEls.get(n)?.classList.add('down'); }
function noteOff(n) { post({ type: 'midi', data: [0x80, n, 0] }); kb.keyEls.get(n)?.classList.remove('down'); }
function buildKeys() {
  const keys = $('keys'), w = keys.clientWidth;
  const count = Math.max(8, Math.floor(w / 46));
  if (count === kb.whiteCount && keys.childElementCount) return;
  kb.whiteCount = count; keys.textContent = ''; kb.keyEls.clear();
  const kw = 100 / count, base = (kb.octave + 1) * 12;
  for (let i = 0; i < count; ++i) {
    const n = base + Math.floor(i / 7) * 12 + WHITE_STEPS[i % 7];
    const el = h('div', { class: 'white', style: { left: (i * kw) + '%', width: kw + '%' } });
    kb.keyEls.set(n, el); keys.append(el);
    const s = BLACK_AFTER[i % 7];
    if (s !== undefined && i < count - 1) {
      const bn = base + Math.floor(i / 7) * 12 + s;
      const be = h('div', { class: 'black', style: { left: ((i + 0.7) * kw) + '%', width: (kw * 0.6) + '%' } });
      kb.keyEls.set(bn, be); keys.append(be);
    }
  }
  $('octLabel').textContent = 'C' + kb.octave;
  paintScale();
}
// Keys in the scale get a coloured strip (pink on the key note); with Scale lock on Block the others are hatched.
function paintScale() {
  const mask = scaleMaskFromC(), root = Math.round(P.key.value) % 12, blocking = Math.round(P.scale_lock.value) === 1;
  for (const [n, el] of kb.keyEls) {
    const pc = n % 12, inside = (mask >> pc) & 1;
    el.classList.toggle('in', !!inside && pc !== root);
    el.classList.toggle('root', !!inside && pc === root);
    el.classList.toggle('out', !inside);
    el.classList.toggle('blocked', !inside && blocking);
  }
}
// Vertical wheel. The bend wheel springs back to the centre on release.
function wheel(label, springs, color, send) {
  const thumb = h('i', { style: { background: color, boxShadow: '0 0 6px ' + color } });
  const el = h('div', { class: 'wheel', role: 'slider', tabindex: 0, 'aria-label': springs ? 'Pitch bend wheel' : 'Modulation wheel' }, thumb);
  let value = 0, startY = 0, startV = 0;
  const draw = () => {
    const pos = springs ? (1 - value) / 2 : 1 - value;
    thumb.style.top = `calc(${pos * 100}% - ${pos * 8}px)`;
    el.style.backgroundPositionY = (value * 40) + 'px';
    el.setAttribute('aria-valuetext', Math.round(value * 100) + '%');
  };
  const set = (v) => { value = springs ? Math.max(-1, Math.min(1, v)) : Math.max(0, Math.min(1, v)); draw(); send(value); };
  el.addEventListener('pointerdown', (e) => { el.setPointerCapture(e.pointerId); startY = e.clientY; startV = value; e.preventDefault(); });
  el.addEventListener('pointermove', (e) => { if (el.hasPointerCapture(e.pointerId)) set(startV - (e.clientY - startY) / el.clientHeight * (springs ? 2 : 1)); });
  const end = () => { if (springs) set(0); };
  el.addEventListener('pointerup', end); el.addEventListener('pointercancel', end);
  el.addEventListener('keydown', (e) => {
    if (e.key === 'ArrowUp') { set(value + 0.1); e.preventDefault(); }
    if (e.key === 'ArrowDown') { set(value - 0.1); e.preventDefault(); }
  });
  draw();
  return h('div', { class: 'wheel-wrap' }, el, h('span', null, label));
}
function buildPerformanceStrip() {
  const perf = $('perf');
  const bendSwitches = h('div', { class: 'bend-switches' });
  for (let l = 0; l < 4; ++l) {
    const id = lid(l, 'bend_on');
    const b = h('button', { class: 'bend-sw', style: { '--accent': LAYER_COLORS[l] }, 'aria-label': 'Layer ' + (l + 1) + ' follows pitch bend', onclick: () => setP(id, P[id].value > 0.5 ? 0 : 1) },
      h('i', { class: 'led' }), 'L' + (l + 1));
    sub(id, (v) => b.setAttribute('aria-pressed', v > 0.5 ? 'true' : 'false'));
    bendSwitches.append(b);
  }
  perf.append(
    wheel('Bend', true, C.cyan, (v) => { const raw = Math.max(0, Math.min(16383, Math.round((v + 1) * 8191.5))); post({ type: 'midi', data: [0xe0, raw & 0x7f, raw >> 7] }); }),
    wheel('Mod', false, C.magenta, (v) => post({ type: 'midi', data: [0xb0, 1, Math.round(v * 127)] })),
    h('div', { class: 'perf-col' }, pill('latch', 'Latch', C.lime, 70), bendSwitches));
}
function noteAt(e) {
  const keys = $('keys'), r = keys.getBoundingClientRect(), kw = r.width / kb.whiteCount;
  const x = Math.max(0, Math.min(r.width - 1, e.clientX - r.left)), y = e.clientY - r.top, base = (kb.octave + 1) * 12;
  if (y < r.height * 0.58) {
    const slot = Math.floor((x - kw * 0.7) / kw), within = x - kw * (slot + 0.7);
    const s = BLACK_AFTER[((slot % 7) + 7) % 7];
    if (slot >= 0 && slot < kb.whiteCount - 1 && within >= 0 && within <= kw * 0.6 && s !== undefined) return base + Math.floor(slot / 7) * 12 + s;
  }
  const i = Math.min(kb.whiteCount - 1, Math.floor(x / kw));
  return base + Math.floor(i / 7) * 12 + WHITE_STEPS[i % 7];
}
function setupKeyboard() {
  const keys = $('keys');
  const vel = (e) => { const r = keys.getBoundingClientRect(); return Math.round(50 + 70 * Math.max(0, Math.min(1, (e.clientY - r.top) / r.height))); };
  keys.addEventListener('pointerdown', (e) => { keys.setPointerCapture(e.pointerId); const n = noteAt(e); kb.pointers.set(e.pointerId, n); noteOn(n, vel(e)); e.preventDefault(); });
  keys.addEventListener('pointermove', (e) => {
    if (!kb.pointers.has(e.pointerId)) return;
    const n = noteAt(e), old = kb.pointers.get(e.pointerId);
    if (n !== old) { noteOff(old); noteOn(n, vel(e)); kb.pointers.set(e.pointerId, n); }
  });
  const end = (e) => { if (kb.pointers.has(e.pointerId)) { noteOff(kb.pointers.get(e.pointerId)); kb.pointers.delete(e.pointerId); } };
  keys.addEventListener('pointerup', end); keys.addEventListener('pointercancel', end);
  $('octUp').onclick = () => shiftOctave(1); $('octDown').onclick = () => shiftOctave(-1);
  buildPerformanceStrip();
  for (const id of ['key', 'scale', 'scale_lock']) P[id].subs.push(paintScale);
  new ResizeObserver(() => buildKeys()).observe(keys);
  // computer keyboard: A W S E D F T G Y H U J K O L P ; play notes, Z and X change octave
  const map = 'awsedftgyhujkolp;';
  window.addEventListener('keydown', (e) => {
    if (e.repeat || e.metaKey || e.ctrlKey || e.altKey || /input|textarea|select/i.test(document.activeElement?.tagName || '')) return;
    if (e.key === 'z') return shiftOctave(-1);
    if (e.key === 'x') return shiftOctave(1);
    const i = map.indexOf(e.key.toLowerCase());
    if (i < 0) return;
    const n = (kb.octave + 1) * 12 + i;
    kb.held.set(e.code, n); noteOn(n, 100);
  });
  window.addEventListener('keyup', (e) => { if (kb.held.has(e.code)) { noteOff(kb.held.get(e.code)); kb.held.delete(e.code); } });
  window.addEventListener('blur', () => post({ type: 'panic' }));
}
function shiftOctave(d) {
  post({ type: 'panic' });
  kb.octave = Math.max(0, Math.min(6, kb.octave + d)); store.set('vv.octave', kb.octave);
  kb.whiteCount = 0; buildKeys();
}
let midiStatus = 'Not connected';
async function setupMIDI() {
  if (!navigator.requestMIDIAccess) { midiStatus = 'Web MIDI is not available in this browser (use Chrome or Edge on desktop or Android).'; return; }
  try {
    const access = await navigator.requestMIDIAccess({ sysex: false });
    const hook = () => {
      const names = [];
      access.inputs.forEach((input) => {
        names.push(input.name);
        input.onmidimessage = (m) => {
          const [s, d1, d2] = m.data;
          if (s >= 0x80 && s < 0xf0) post({ type: 'midi', data: [s, d1 ?? 0, d2 ?? 0] });
        };
      });
      midiStatus = names.length ? 'Listening to: ' + names.join(', ') : 'No MIDI inputs found. Connect a controller.';
    };
    hook(); access.onstatechange = hook;
  } catch (err) { midiStatus = 'MIDI permission was refused.'; }
}

// ---------------------------------------------------------------- presets

let currentPreset = { id: null, bank: BANK_FACTORY, name: 'Init Voice', notes: '' };
const factoryOriginal = (id) => FACTORY_PRESETS.find((p) => p.id === id);
function userPresets() { return store.get('vv.presets.user', []); }
function factoryPresets() { const o = store.get('vv.presets.factoryEdits', {}); return FACTORY_PRESETS.map((p) => o[p.id] || p); }
function presetsIn(bank) {
  return bank === BANK_USER ? userPresets().sort((a, b) => a.name.localeCompare(b.name)) : factoryPresets();
}
function snapshot() { const v = {}; for (const id in P) v[id] = P[id].value; return v; }
// Everything a preset (and the session) keeps. Only the interface design, quality and display choices stay in the browser.
function presetState() {
  return { values: snapshot(), vowelSequence, chainOrder: chainText(), vectorPath: vectorPathForSave(), modWires: encodeWires(), lfoShapes: encodeShapes(),
    clips: clipsHaveContent() ? clipsText() : undefined, chords: chordsUI.prog.chords.length ? DSP.progressionToText(chordsUI.prog) : undefined,
    midiMap: [...mod.midiMap] };
}
// Init: every setting back to its default, with no clips, chords, modulation, vector loop or learned controllers.
function initPreset() {
  applyValues({}, 'A E I O U', '', null, '', '');
  setClipsFromTexts([]); setChordsText(''); setMidiMapFrom([]);
  currentPreset = { id: 'init', bank: BANK_FACTORY, name: 'Init', notes: 'Every setting at its default.' };
  updatePresetName(); saveSessionSoon(); fitRoll();
  toast('Init: a blank sound');
}
function applyValues(values, sequence, chainOrder, vectorPath = null, wires = '', shapes = '') {
  for (const id in P) setP(id, values[id] ?? P[id].info.def, false);
  setModState(wires, shapes); redrawLfos();
  sendAllParams();
  if (sequence !== undefined) setSequence(sequence, true);
  setChain(parseChain(chainOrder), false);
  setVectorPath(vectorPath);
}
function setVectorPath(p) {
  vec.path = p && p.xy && p.xy.length >= 4 ? { xy: p.xy.slice(), lengthBeats: p.lengthBeats, playing: p.playing !== false } : null;
  post({ type: 'vectorPath', xy: vec.path ? vec.path.xy : [], lengthBeats: vec.path ? vec.path.lengthBeats : 0, play: vec.path ? vec.path.playing : false });
  drawVectorPath();
}
const vectorPathForSave = () => (vec.path ? { xy: vec.path.xy, lengthBeats: vec.path.lengthBeats, playing: vec.state === 3 || (vec.path.playing && !node) } : null);
const parseChain = (text) => (text || '').split(',').map((x) => parseInt(x, 10)).filter((x) => !isNaN(x));
const chainText = () => chain.join(',');
function loadPreset(p) {
  applyValues(p.values, p.vowelSequence, p.chainOrder, p.vectorPath, p.modWires, p.lfoShapes);
  // a preset with clips brings its clips; one without leaves the clips you have
  if (p.clips) { setClipsFromTexts(clipsFromPresetText(p.clips)); sing.sel = 0; post({ type: 'clipSelect', slot: 0 }); for (const fn of sing.onClipChange) fn(); fitRoll(); }
  if (p.chords) setChordsText(p.chords);
  setMidiMapFrom(p.midiMap || []);
  currentPreset = { id: p.id, bank: p.bank, name: p.name, notes: p.notes };
  updatePresetName(); saveSessionSoon();
}
function writePreset(p) {
  p.modified = new Date().toISOString();
  if (p.bank === BANK_USER) {
    const list = userPresets().filter((x) => x.id !== p.id); list.push(p);
    if (!store.set('vv.presets.user', list)) toast('Could not save: browser storage is full or blocked.');
  } else {
    const edits = store.get('vv.presets.factoryEdits', {}); edits[p.id] = p;
    if (!store.set('vv.presets.factoryEdits', edits)) toast('Could not save: browser storage is full or blocked.');
  }
}
function newId() { return (crypto.randomUUID ? crypto.randomUUID() : 'p' + Date.now() + Math.random().toString(16).slice(2)); }
function stepPreset(d) {
  const list = presetsIn(currentPreset.bank);
  if (!list.length) return;
  const i = list.findIndex((p) => p.id === currentPreset.id);
  loadPreset(list[((i < 0 ? (d > 0 ? -1 : 0) : i) + d + list.length) % list.length]);
}
function updatePresetName() { $('presetName').textContent = currentPreset.name; $('presetBank').textContent = currentPreset.bank.toUpperCase(); saveSessionSoon(); }

const browser = { bank: BANK_USER, selected: null };
function openPresets() {
  browser.bank = currentPreset.bank;
  browser.selected = presetsIn(browser.bank).find((p) => p.id === currentPreset.id) || null;
  renderBrowser(); $('presetSheet').classList.add('open');
}
function renderBrowser() {
  const body = $('presetBody'); body.textContent = '';
  const list = presetsIn(browser.bank);
  const sel = browser.selected;
  const nameInput = h('input', { type: 'text', value: sel ? sel.name : currentPreset.name, 'aria-label': 'Preset name' });
  const notesInput = h('textarea', { rows: 6, 'aria-label': 'Preset notes' }, sel ? sel.notes : currentPreset.notes);
  const listEl = h('div', { class: 'preset-list', role: 'listbox' },
    list.length ? null : note('No presets here yet. Use Save current sound as new to store the current sound in User Artist.'),
    list.map((p) => h('button', { class: 'preset-item', role: 'option', 'aria-selected': sel && sel.id === p.id ? 'true' : 'false',
      onclick: () => { browser.selected = p; renderBrowser(); }, ondblclick: () => loadPreset(p) },
      h('b', null, p.name, p.id === currentPreset.id ? h('span', { class: 'playing' }, '  ●') : null), h('small', null, p.artist.toUpperCase()))));
  body.append(h('div', { class: 'row', style: { marginBottom: '8px' } },
    button('Init', () => { initPreset(); $('presetSheet').classList.remove('open'); }, { color: C.lime, filled: true }),
    h('span', { class: 'note' }, 'Start from a blank sound: every setting at its default, no clips, chords, modulation or learned controllers.')));
  const actions = row();
  if (sel) {
    actions.append(
      button('Load', () => { loadPreset(sel); renderBrowser(); }, { color: C.cyan, filled: true }),
      button('Save name and notes', () => {
        const p = { ...sel, name: nameInput.value.trim() || sel.name, notes: notesInput.value };
        writePreset(p); browser.selected = p;
        if (currentPreset.id === p.id) { currentPreset.name = p.name; currentPreset.notes = p.notes; updatePresetName(); }
        renderBrowser(); toast('Saved');
      }),
      button('Overwrite with current sound', () => {
        const p = { ...sel, name: nameInput.value.trim() || sel.name, notes: notesInput.value, ...presetState() };
        writePreset(p); browser.selected = p; currentPreset = { id: p.id, bank: p.bank, name: p.name, notes: p.notes };
        updatePresetName(); renderBrowser(); toast('Saved');
      }, { color: C.amber }),
      button('Export preset', () => exportPreset(sel)),
      button('Copy to User Artist', () => {
        const p = { ...sel, id: newId(), name: sel.name + ' copy', bank: BANK_USER, artist: BANK_USER };
        writePreset(p); browser.bank = BANK_USER; browser.selected = p; renderBrowser();
      }));
    if (sel.bank === BANK_USER) actions.append(button('Delete', () => {
      if (!confirm('Delete "' + sel.name + '"?')) return;
      store.set('vv.presets.user', userPresets().filter((x) => x.id !== sel.id)); browser.selected = null; renderBrowser();
    }, { color: C.magenta }));
    else if (JSON.stringify(factoryOriginal(sel.id)) !== JSON.stringify(sel)) actions.append(button('Restore original', () => {
      if (!confirm('Restore the original "' + factoryOriginal(sel.id).name + '"?')) return;
      const edits = store.get('vv.presets.factoryEdits', {}); delete edits[sel.id]; store.set('vv.presets.factoryEdits', edits);
      browser.selected = factoryOriginal(sel.id); renderBrowser();
    }, { color: C.magenta }));
  }
  const fileInput = h('input', { type: 'file', accept: 'application/json,.json,.vvpreset', multiple: true, style: { display: 'none' }, onchange: importPresets });
  body.append(
    h('div', null,
      h('div', { class: 'bank-tabs' }, [BANK_USER, BANK_FACTORY].map((b) => h('button', { 'aria-pressed': browser.bank === b ? 'true' : 'false', onclick: () => { browser.bank = b; browser.selected = null; renderBrowser(); } }, b))),
      listEl),
    h('div', null,
      h('div', { class: 'field-label' }, 'NAME'), nameInput,
      h('div', { class: 'field-label' }, 'NOTES'), notesInput,
      h('div', { style: { height: '10px' } }), actions,
      h('div', { style: { height: '10px' } }),
      row(button('Save current sound as new', () => {
        const p = { id: newId(), name: nameInput.value.trim() || 'Untitled', notes: notesInput.value, bank: BANK_USER, artist: BANK_USER, ...presetState() };
        writePreset(p); currentPreset = { id: p.id, bank: p.bank, name: p.name, notes: p.notes }; updatePresetName();
        browser.bank = BANK_USER; browser.selected = p; renderBrowser(); toast('Saved to User Artist');
      }, { color: C.lime, filled: true }),
      button('Import presets', () => fileInput.click()), button('Export User Artist bank', exportPresets), fileInput),
      h('div', { style: { height: '10px' } }),
      note('A preset stores every control on every page, the vowel sequence, the signal chain order, any recorded vector movement, modulation wires, hand-drawn LFO shapes, its name and these notes. Export preset saves the selected preset as a .vvpreset file to share; Import presets reads single preset files and bank files into User Artist. New presets go to the User Artist bank. DMT CYMATICS presets can be renamed and edited too, and Restore original brings one back. In the web version presets are kept in this browser; use Export to back them up.')));
}
function exportPresets() {
  const blob = new Blob([JSON.stringify({ format: 'VekturVocalPresets', version: 1, presets: userPresets() }, null, 2)], { type: 'application/json' });
  const a = h('a', { href: URL.createObjectURL(blob), download: 'Vektur Vocal - User Artist.json' });
  document.body.append(a); a.click(); a.remove();
}
// One preset as a .vvpreset file (JSON), the same format as the native app's Export.
function exportPreset(p) {
  const file = { format: 'VekturVocalPreset', version: 2, preset: { ...p, modified: p.modified || new Date().toISOString() } };
  const blob = new Blob([JSON.stringify(file, null, 2)], { type: 'application/json' });
  const a = h('a', { href: URL.createObjectURL(blob), download: (p.name || 'Preset').replace(/[\\/:*?"<>|]/g, '-') + '.vvpreset' });
  document.body.append(a); a.click(); a.remove();
  toast('Exported ' + p.name);
}
function importPresets(e) {
  const files = [...e.target.files]; if (!files.length) return;
  Promise.all(files.map((f) => f.text().then((t) => JSON.parse(t)).catch(() => null))).then((datas) => {
    const incoming = [];
    for (const data of datas) { if (!data) continue; if (data.preset) incoming.push(data.preset); else if (data.presets) incoming.push(...data.presets); else if (data.values) incoming.push(data); }
    const good = incoming.filter((p) => p && p.values && p.name);
    if (!good.length) { toast('That file is not a Vektur Vocal preset file.'); return; }
    const list = userPresets();
    for (const p of good) { const copy = { ...p, bank: BANK_USER, artist: BANK_USER }; if (list.some((x) => x.id === copy.id) || String(copy.id).startsWith('dmt-cymatics')) copy.id = newId(); list.push(copy); }
    store.set('vv.presets.user', list); browser.bank = BANK_USER; renderBrowser(); toast('Imported ' + good.length + (good.length === 1 ? ' preset' : ' presets'));
    e.target.value = '';
  });
}

// session autosave so a page reload keeps the sound
let saveTimer = 0;
function saveSessionNow() {
  clearTimeout(saveTimer);
  store.set('vv.session', { ...presetState(), clips: sing.clips.map(clipTextOf), chords: DSP.progressionToText(chordsUI.prog), selClip: sing.sel, preset: currentPreset });
}
function saveSessionSoon() { clearTimeout(saveTimer); saveTimer = setTimeout(saveSessionNow, 400); }
window.addEventListener('pagehide', saveSessionNow);
document.addEventListener('visibilitychange', () => { if (document.hidden) saveSessionNow(); });

// ---------------------------------------------------------------- settings and manual

const settings = Object.assign({ quality: 2, polyphony: 8, analyser: true, keyboard: true, theme: 'neon', tuning: 0, midiMap: [] }, store.get('vv.settings', {}));
function saveSettings() { store.set('vv.settings', settings); }
function applySettings() {
  post({ type: 'quality', value: settings.quality });
  $('kbd').classList.toggle('hidden', !settings.keyboard); $('kbdBtn').classList.toggle('active', settings.keyboard);
  $('kbdLabel').textContent = settings.keyboard ? 'HIDE KEYS' : 'SHOW KEYS';
  $('kbdBtn').setAttribute('aria-label', settings.keyboard ? 'Hide keyboard' : 'Show keyboard');
  applyTheme();
  if (settings.keyboard) requestAnimationFrame(buildKeys);
}
function applyTheme() {
  const t = THEMES.some((x) => x.id === settings.theme) ? settings.theme : 'neon';
  document.documentElement.dataset.theme = t;
  const meta = document.querySelector('meta[name="theme-color"]'); if (meta) meta.content = cssVar('--bg');
  document.documentElement.style.colorScheme = t === 'snow' ? 'light' : 'dark';
}
// The design picker: a small preview of each design's panel, knob and lights.
function themePicker() {
  const box = h('div', { class: 'themes' });
  for (const t of THEMES) {
    const probe = h('div', { 'data-theme': t.id, style: { display: 'contents' } });
    const sw = h('span', { class: 'swatch', style: { background: 'linear-gradient(180deg, var(--panel-top), var(--panel))' } },
      h('span', { class: 'k', style: { background: 'radial-gradient(circle at 35% 30%, var(--knob-rim), var(--knob-body))' } }),
      h('span', { class: 'dots' }, ...['--cyan', '--magenta', '--lime', '--amber'].map((v) => h('i', { style: { background: `var(${v})` } }))));
    probe.append(sw);
    const b = h('button', { class: 'theme-card', 'aria-pressed': settings.theme === t.id ? 'true' : 'false',
      onclick: () => { settings.theme = t.id; saveSettings(); applySettings(); for (const c of box.children) c.setAttribute('aria-pressed', c === b ? 'true' : 'false'); } },
      probe, h('span', null, h('b', null, t.title), h('small', null, t.blurb)));
    box.append(b);
  }
  return box;
}
function openSettings() { renderSettings(); $('settingsSheet').classList.add('open'); }
// The user manual: chapter headings open to section headings, which open to the text.
function manualContents() {
  const all = [];
  const chapters = MANUAL.map((c) => {
    const d = h('details', { class: 'man-chapter' }, h('summary', null, c.title),
      c.sections.map((sct) => { const sd = h('details', { class: 'man-section' }, h('summary', null, sct.title), h('p', null, sct.body)); all.push(sd); return sd; }));
    all.push(d); return d;
  });
  return h('div', { class: 'manual' },
    row(button('Expand all', () => all.forEach((d) => { d.open = true; })), button('Collapse all', () => all.forEach((d) => { d.open = false; }))),
    chapters);
}
function renderSettings() {
  const body = $('settingsBody'); body.textContent = '';
  const line = (a, b) => h('div', { class: 'line' }, h('span', null, a), h('span', null, b));
  const qSel = h('select', { 'aria-label': 'Quality', onchange: (e) => { settings.quality = Number(e.target.value); saveSettings(); applySettings(); } },
    ['Eco', 'Standard', 'High', 'Ultra'].map((n, i) => h('option', { value: i, selected: settings.quality === i }, n)));
  const polyNum = h('span', null, P.polyphony.value + ' notes');
  const poly = h('span', { class: 'row' }, button('−', () => { setP('polyphony', P.polyphony.value - 1); polyNum.textContent = P.polyphony.value + ' notes'; }, { small: true }), polyNum,
    button('+', () => { setP('polyphony', P.polyphony.value + 1); polyNum.textContent = P.polyphony.value + ' notes'; }, { small: true }));
  const toggle = (key, label) => h('div', { class: 'line' }, h('span', null, label),
    h('button', { class: 'pill', 'aria-pressed': settings[key] ? 'true' : 'false', onclick: (e) => { settings[key] = !settings[key]; e.currentTarget.setAttribute('aria-pressed', settings[key] ? 'true' : 'false'); saveSettings(); applySettings(); } }, h('i', { class: 'led' }), 'On'));
  body.append(h('div', { class: 'settings' },
    h('section', null, h('h3', null, 'Sound quality'),
      h('div', { class: 'line' }, h('span', null, 'Quality'), h('label', { class: 'select' }, qSel)),
      h('div', { class: 'line' }, h('span', null, 'Polyphony'), poly),
      note('Higher quality updates pitch, vowel shape and filters more often: every 64 samples on Eco, 32 on Standard, 16 on High and 8 on Ultra. Eco also runs the Articulatory engine at the device sample rate instead of twice the rate. Lower the polyphony if you hear crackles. Each note plays every layer that is switched on. Polyphony is saved with each preset; quality stays the same for every preset.')),
    h('section', null, h('h3', null, 'Audio input'), h('div', { class: 'line' }, h('span', null, 'Live input'), liveInputButton()),
      note('Plays your microphone or audio interface through the studio chain, and lets Vocoder layers set to Audio input sing with it. Use headphones to avoid feedback.')),
    h('section', null, h('h3', null, 'Interface design'), themePicker(), note('Each design has its own colours, panels and knobs. The choice is remembered in this browser.')),
    h('section', null, h('h3', null, 'Display'), toggle('analyser', 'Spectrum analyser'), toggle('keyboard', 'Performance strip and keyboard')),
    h('section', null, h('h3', null, 'Master frequency'),
      h('div', { class: 'line' }, h('span', null, 'Tuning reference'), h('label', { class: 'select' },
        h('select', { 'aria-label': 'Master frequency', onchange: (e) => setP('tuning', Number(e.target.value)) },
          ['Standard 440 Hz (A = 440)', '432 Hz (A = 432)', 'Special 528 Hz (C = 528, A = 444)'].map((n, i) => h('option', { value: i, selected: Math.round(P.tuning.value) === i }, n))))),
      note('Sets the pitch every note is tuned from. Standard is concert pitch. 432 Hz lowers everything by about a third of a semitone. Special 528 Hz tunes C to 528 Hz, which puts A at 444 Hz. Autotune, Scale lock and the extra voices follow it. Saved with each preset.')),
    h('section', null, h('h3', null, 'MIDI'),
      h('div', { class: 'line' }, h('span', null, 'MIDI Learn'), h('span', { class: 'row' },
        button('MIDI Learn', () => { $('settingsSheet').classList.remove('open'); setLearnMode('learn'); }, { color: C.lime }),
        button('MIDI Unlearn', () => { $('settingsSheet').classList.remove('open'); setLearnMode('unlearn'); }, { color: C.magenta }))),
      ...[...mod.midiMap].sort((a, b) => a[0] - b[0]).map(([cc, id]) => h('div', { class: 'line' }, h('span', null, 'CC ' + cc + ' → ' + paramName(id)),
        button('Remove', () => { mod.midiMap.delete(cc); saveMidiMap(); renderSettings(); }, { small: true }))),
      mod.midiMap.size ? h('div', { class: 'line' }, h('span', null, mod.midiMap.size + ' learned controllers'), button('Clear all', () => { mod.midiMap.clear(); saveMidiMap(); renderSettings(); }, { small: true, color: C.magenta })) : null,
      note('MIDI Learn: press it, touch any dial or the vector pad, then move a knob or fader on your controller. The vector pad learns two controllers, X then Y. MIDI Unlearn: press it, then touch a control to remove its controller. Learned controllers work on every MIDI channel and are saved with each preset (Init clears them).'),
      line('Status', midiStatus), line('Notes', 'All channels, velocity sensitive'), line('Pitch bend', 'Per channel (MPE ready)'),
      line('Mod wheel (CC 1)', 'Vibrato depth'), line('Pressure and CC 74', 'Brightness'), line('Sustain (CC 64)', 'Hold notes'),
      line('Computer keys', 'A W S E D F T G Y H U J K O L P ;  ·  Z X octave')),
    h('section', null, h('h3', null, 'User Manual'), manualContents()),
    h('section', null, h('h3', null, 'About'), line('Product', 'Vektur Vocal'), line('Developer', 'Dream Music Temple'), line('Factory presets', 'DMT CYMATICS'),
      line('Version', 'Web test build ' + BUILD_DATE), line('Plug-in formats', 'AUv3 instrument and effect (native app)'), line('Audio', ctx ? ctx.sampleRate + ' Hz' : 'Not started'))));
}

// Live input: the microphone or audio interface, fed into the worklet's input.
const live = { on: false, stream: null, source: null, buttons: [] };
function liveInputButton() {
  const b = h('button', { class: 'pill', style: { '--accent': C.lime, minWidth: '120px' }, 'aria-pressed': live.on ? 'true' : 'false', onclick: () => setLiveInput(!live.on) },
    h('i', { class: 'led' }), 'Live input');
  live.buttons.push(b);
  return b;
}
async function setLiveInput(on) {
  if (on && !node) { toast('Start audio first.'); return; }
  if (on) {
    if (!navigator.mediaDevices?.getUserMedia) { toast('Audio input needs a secure (https) page in a current browser.'); return; }
    try {
      live.stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: false, noiseSuppression: false, autoGainControl: false } });
      live.source = ctx.createMediaStreamSource(live.stream);
      live.source.connect(node);
      live.on = true;
      toast('Live input on. Use headphones to avoid feedback.');
    } catch (err) { toast('Live input could not start: ' + (err.message || err)); live.on = false; }
  } else {
    if (live.source) live.source.disconnect();
    if (live.stream) for (const t of live.stream.getTracks()) t.stop();
    live.source = null; live.stream = null; live.on = false;
  }
  live.buttons = live.buttons.filter((b) => b.isConnected);
  for (const b of live.buttons) b.setAttribute('aria-pressed', live.on ? 'true' : 'false');
}

// ---------------------------------------------------------------- start-up

const PAGES = ['layers', 'voice', 'sing', 'chords', 'vectors', 'mod', 'studio', 'fx'];
function showPage(name) {
  closeSourceMenu();
  for (const p of PAGES) {
    $('page-' + p).classList.toggle('active', p === name);
    $('tab-' + p).setAttribute('aria-selected', p === name ? 'true' : 'false');
  }
  store.set('vv.page', name);
  if (name === 'sing') requestAnimationFrame(() => { if (sing.needsFit) fitRoll(); else if (sing.drawRoll) sing.drawRoll(); });
}
function buildUI() {
  applyTheme();
  buildLayers(); buildVoice(); buildSing(); buildChords(); buildVectors(); buildMod(); buildStudio(); buildFX();
  document.querySelectorAll('main .grid').forEach(masonry);
  selectLayer(0);
  for (const p of PAGES) $('tab-' + p).onclick = () => showPage(p);
  $('learnDone').onclick = () => setLearnMode('off');
  showPage(store.get('vv.page', 'layers'));
  $('prevPreset').onclick = () => stepPreset(-1); $('nextPreset').onclick = () => stepPreset(1);
  $('presetBtn').onclick = openPresets; $('settingsBtn').onclick = openSettings;
  $('kbdBtn').onclick = () => { settings.keyboard = !settings.keyboard; saveSettings(); applySettings(); };
  for (const id of ['presetSheet', 'settingsSheet']) {
    $(id).addEventListener('click', (e) => { if (e.target.id === id) $(id).classList.remove('open'); });
  }
  $('presetDone').onclick = () => $('presetSheet').classList.remove('open');
  $('settingsDone').onclick = () => $('settingsSheet').classList.remove('open');
  window.addEventListener('keydown', (e) => { if (e.key === 'Escape') { $('presetSheet').classList.remove('open'); $('settingsSheet').classList.remove('open'); } });
  setupKeyboard();
  postMidiMap();
  const session = store.get('vv.session', null);
  if (session && session.values) {
    applyValues(session.values, session.vowelSequence ?? 'A E I O U', session.chainOrder, session.vectorPath, session.modWires, session.lfoShapes);
    if (Array.isArray(session.clips)) setClipsFromTexts(session.clips);
    if (session.chords) setChordsText(session.chords);
    // learned controllers: the session's, or (from older versions) the ones kept in settings
    setMidiMapFrom(session.midiMap || settings.midiMap || []);
    if (session.selClip >= 0 && session.selClip < 8) { sing.sel = session.selClip; for (const fn of sing.onClipChange) fn(); }
    currentPreset = session.preset || currentPreset;
  }
  else loadPreset(FACTORY_PRESETS[0]);
  if (seqInputEl) seqInputEl.value = vowelSequence;
  updatePresetName();
  requestAnimationFrame(drawAnalyser);
}

async function startAudio() {
  const btn = $('startBtn'); btn.disabled = true; btn.textContent = 'Starting…';
  try {
    ctx = new (window.AudioContext || window.webkitAudioContext)({ latencyHint: 'interactive' });
    if (!ctx.audioWorklet) throw new Error('This browser does not support AudioWorklet. Use a current Safari, Chrome, Edge or Firefox.');
    const url = URL.createObjectURL(new Blob([DSP_SOURCE], { type: 'application/javascript' }));
    await ctx.audioWorklet.addModule(url);
    node = new AudioWorkletNode(ctx, 'vecta-vocal', { numberOfInputs: 1, numberOfOutputs: 1, outputChannelCount: [2] });
    analyser = ctx.createAnalyser(); analyser.fftSize = 4096; analyser.smoothingTimeConstant = 0.6;
    node.connect(analyser); analyser.connect(ctx.destination);
    node.port.onmessage = (e) => { if (e.data.type === 'meters') { onMeters(e.data); onSingMeters(e.data); onChordMeters(e.data); } else if (e.data.type === 'vectorPath') onVectorPath(e.data); };
    // iPhone and iPad: playing a silent media element lets Web Audio sound even with the ring/silent switch on.
    try { const a = $('unmute'); a.loop = true; await a.play(); } catch (e) { /* not needed elsewhere */ }
    await ctx.resume();
    sendAllParams(); setSequence(vowelSequence); applySettings(); post({ type: 'chain', value: chain });
    postMidiMap(); modChanged(false); for (let l = 0; l < 6; ++l) sendLfoNodes(l);
    postAllClips(); post({ type: 'chords', text: DSP.progressionToText(chordsUI.prog) });
    if (vec.path) post({ type: 'vectorPath', xy: vec.path.xy, lengthBeats: vec.path.lengthBeats, play: vec.path.playing });
    $('start').remove();
    setupMIDI();
    document.addEventListener('visibilitychange', () => { if (!document.hidden && ctx.state !== 'running') ctx.resume(); });
  } catch (err) {
    console.error(err);
    btn.disabled = false; btn.textContent = 'Try again';
    $('startNote').textContent = 'Audio could not start: ' + (err.message || err);
  }
}

buildUI();
$('startBtn').onclick = startAudio;
