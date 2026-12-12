'use strict';
// Köpük Mahallesi — isometric gameplay concept (9:16, 1080x1920).
// Fixed 2:1 dimetric camera. World metres: x runs down-right on screen, y runs down-left, z up.
// Flow (zig-zag, always moving down the screen): queue along +x at the top -> turn into
// bay 1 along +y -> exit lane along +x at the bottom through the dryer arch -> off screen right.
const fs = require('fs');
const W = +(process.env.KANVAS_W || 1080), H = +(process.env.KANVAS_H || 1920);   // larger canvas only for the wide backgrounds
const K = +(process.env.K || 70), KZ = K * 1.18;
const OX = +(process.env.OX || 700), OY = +(process.env.OY || 600);
const P = (x, y, z = 0) => [OX + (x - y) * K, OY + (x + y) * K / 2 - z * KZ];
const r1 = v => Math.round(v * 10) / 10;
const ps = p => r1(p[0]) + ',' + r1(p[1]);
const polyS = pts => 'M' + pts.map(ps).join('L') + 'Z';
const poly3 = pts => polyS(pts.map(q => P(...q)));

let rs = 7;
const rnd = (a = 0, b = 1) => { rs = (rs * 16807) % 2147483647; return a + (b - a) * (rs / 2147483647); };
const seed = s => { rs = s; };

const INK = '#1f2440';
const C = {
  grass: '#a9d07c', grassDark: '#93bf66', concrete: '#ece4d2', joint: '#dcd2bd',
  asphalt: '#7d8297', asphaltLine: '#f3ead8', walk: '#d98d6b', walkJoint: '#c47a5a', curb: '#f4ead6',
  pad: '#bfe9e3', padEdge: '#34c3b9', yellow: '#f6c533', water: '#33c6bd', waterLight: '#b8f3ec',
  wall: '#f5e6c6', roof: '#e9d4a8', door: '#4f9e68', glass: '#34416b', tyre: '#2a2d3a', hub: '#c9cfd8',
  skin: '#f0b98d', shirt: '#2fb3a8', pants: '#2d3557', cap: '#f6c533', leaf: '#5fa055', leafLight: '#79b866', trunk: '#9a6a48',
  pot: '#cd7554', flower: '#e2513f', foam: '#fdfdfb', foamShade: '#c7cde3', dust: '#9c8160',
};
const o = (w = 5) => `stroke="${INK}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"`;
// PALET=canli: the stage 1 colour revision (more saturated grass and leaves, plum-grey road, warm apartment).
// Element by element, in the drawings themselves; no filter over the whole frame. Unset: the approved colours.
const PALET = process.env.PALET || '';
if (PALET === 'canli') Object.assign(C, {
  grass: '#acd94b', grassDark: '#81ac3b', grassShadow: '#81ac3b',
  asphalt: '#665875', asphaltLine: '#fbf6ea',
  leaf: '#59b43d', leafShadow: '#347e36', leafLight: '#83cc4e',
  aptFront: '#deb997', aptSide: '#ab8d7f',
});

// ---------------------------------------------------------------- colour helpers
const hx = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
const toHex = c => '#' + c.map(v => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, '0')).join('');
const mix = (a, b, t) => toHex(hx(a).map((v, i) => v + (hx(b)[i] - v) * t));
const LIGHT = (() => { const v = [-0.35, 0.55, 1.0]; const l = Math.hypot(...v); return v.map(c => c / l); })();
// one light from the upper left: top = base, +y faces a bit darker, +x faces darkest
function shade(base, n) {
  const l = Math.hypot(...n); const d = (n[0] * LIGHT[0] + n[1] * LIGHT[1] + n[2] * LIGHT[2]) / l;
  const f = 0.64 + 0.36 * Math.max(-0.2, d) / 0.86;
  return f >= 1 ? mix(base, '#ffffff', (f - 1) * 1.5) : mix(base, '#1f2440', (1 - f) * 0.9);
}
const VIS = (n) => n[0] + n[1] + 1.25 * n[2] > 1e-6;

// ---------------------------------------------------------------- geometry helpers
function hull(points) {
  const p = points.slice().sort((a, b) => a[0] - b[0] || a[1] - b[1]);
  const cr = (o, a, b) => (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0]);
  const lo = [], up = [];
  for (const q of p) { while (lo.length >= 2 && cr(lo[lo.length - 2], lo[lo.length - 1], q) <= 0) lo.pop(); lo.push(q); }
  for (let i = p.length - 1; i >= 0; i--) { const q = p[i]; while (up.length >= 2 && cr(up[up.length - 2], up[up.length - 1], q) <= 0) up.pop(); up.push(q); }
  up.pop(); lo.pop(); return lo.concat(up);
}
function roundPoly(pts, r, n = 4) {
  const out = []; const m = pts.length;
  for (let i = 0; i < m; i++) {
    const a = pts[(i - 1 + m) % m], b = pts[i], c = pts[(i + 1) % m];
    const da = Math.hypot(a[0] - b[0], a[1] - b[1]), dc = Math.hypot(c[0] - b[0], c[1] - b[1]);
    const ra = Math.min(r, da / 2), rc = Math.min(r, dc / 2);
    const p0 = [b[0] + (a[0] - b[0]) * ra / da, b[1] + (a[1] - b[1]) * ra / da];
    const p2 = [b[0] + (c[0] - b[0]) * rc / dc, b[1] + (c[1] - b[1]) * rc / dc];
    for (let k = 0; k <= n; k++) {
      const t = k / n;
      out.push([(1 - t) * (1 - t) * p0[0] + 2 * (1 - t) * t * b[0] + t * t * p2[0], (1 - t) * (1 - t) * p0[1] + 2 * (1 - t) * t * b[1] + t * t * p2[1]]);
    }
  }
  return out;
}
function smoothClosed(pts) {
  const n = pts.length; let d = 'M' + ps(pts[0]);
  for (let i = 0; i < n; i++) {
    const p0 = pts[(i - 1 + n) % n], p1 = pts[i], p2 = pts[(i + 1) % n], p3 = pts[(i + 2) % n];
    d += 'C' + ps([p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6]) + ' ' + ps([p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6]) + ' ' + ps(p2);
  }
  return d + 'Z';
}
function smoothOpen(pts) {
  const n = pts.length; let d = 'M' + ps(pts[0]);
  for (let i = 0; i < n - 1; i++) {
    const p0 = pts[Math.max(i - 1, 0)], p1 = pts[i], p2 = pts[i + 1], p3 = pts[Math.min(i + 2, n - 1)];
    d += 'C' + ps([p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6]) + ' ' + ps([p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6]) + ' ' + ps(p2);
  }
  return d;
}
// circle lying in a world plane: centre c, axes u and v (world vectors), radius r
function disc3(c, u, v, r, n = 28) {
  const pts = [];
  for (let i = 0; i < n; i++) { const a = i / n * Math.PI * 2; pts.push(P(c[0] + (u[0] * Math.cos(a) + v[0] * Math.sin(a)) * r, c[1] + (u[1] * Math.cos(a) + v[1] * Math.sin(a)) * r, c[2] + (u[2] * Math.cos(a) + v[2] * Math.sin(a)) * r)); }
  return pts;
}

// ---------------------------------------------------------------- phone-size details shared by every car model and direction
// Bigger lamps with a white core, two-tone glass with a crisp frame and two glints, wheels with a light rim ring and hub cap.
const DET = { head: '#fff1b0', core: '#ffffff', tail: '#ff3b30', tailCore: '#ffb0a3', glassTop: '#6a7fc4', rim: '#e6ebf2', rimShade: '#98a2b6', cap: '#fafbfd' };
let _clipN = 0;
function boxOf(pts) { let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9; for (const [x, y] of pts) { x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x); y1 = Math.max(y1, y); } return { x0, y0, x1, y1 }; }
// window pane from world points: dark glass, a lighter sky band over its upper part, two slanted glints, ink frame
function pane(world, opt = {}) {
  const pts = world.map(q => P(...q)); const b = boxOf(pts); const d = polyS(pts); const id = 'gl' + (++_clipN);
  const w = b.x1 - b.x0, h = b.y1 - b.y0;
  let s = `<clipPath id="${id}"><path d="${d}"/></clipPath><path d="${d}" fill="${C.glass}"/><g clip-path="url(#${id})">`;
  s += `<rect x="${r1(b.x0 - 2)}" y="${r1(b.y0 - 2)}" width="${r1(w + 4)}" height="${r1(h * (opt.band ?? 0.4) + 2)}" fill="${DET.glassTop}"/>`;
  if (!opt.noGlint) for (const [t, k] of [[0.26, 0.15], [0.5, 0.06]]) {
    const x = b.x0 + w * t, gw = Math.max(w * k, k > 0.1 ? 7 : 4), sk = h * 0.55 * (opt.slant ?? 1);
    s += `<path d="M${r1(x)},${r1(b.y1 + 2)}L${r1(x + gw)},${r1(b.y1 + 2)}L${r1(x + gw + sk)},${r1(b.y0 - 2)}L${r1(x + sk)},${r1(b.y0 - 2)}Z" fill="#ffffff" opacity="0.62"/>`;
  }
  return s + `</g><path d="${d}" fill="none" ${o(3)}/>`;
}
// round lamp in a world plane (centre c, axes u and v): warm or red fill, ink ring, bright core
function lampDisc(c, u, v, r, kind = 'head') {
  const f = kind === 'head' ? DET.head : DET.tail, k = kind === 'head' ? DET.core : DET.tailCore;
  return `<path d="${polyS(disc3(c, u, v, r, 22))}" fill="${f}" ${o(3)}/><path d="${polyS(disc3(c, u, v, r * 0.5, 14))}" fill="${k}"/>`;
}
// lamp from four world corners (lower-left, lower-right, upper-right, upper-left): fill, ink outline, bright core in its upper half
function lampQuad(world, kind = 'head') {
  const pts = world.map(q => P(...q)); const f = kind === 'head' ? DET.head : DET.tail, k = kind === 'head' ? DET.core : DET.tailCore;
  const cx = pts.reduce((a, p) => a + p[0], 0) / pts.length, cy = pts.reduce((a, p) => a + p[1], 0) / pts.length;
  const core = pts.map(([x, y]) => [cx + (x - cx) * 0.6, cy + (y - cy) * 0.42 - 1.5]);
  return `<path d="${polyS(pts)}" fill="${f}" ${o(3)}/><path d="${polyS(core)}" fill="${k}"/>`;
}
// near-side wheel face: tyre, light rim ring, darker inner rim, hub cap (centre c, u = forward axis in the ground plane)
function wheelFace(c, u, r) {
  const V = [0, 0, 1], U = [u[0], u[1], 0];
  return `<path d="${polyS(disc3(c, U, V, r))}" fill="${C.tyre}" ${o(3.5)}/>` +
    `<path d="${polyS(disc3(c, U, V, r * 0.64, 22))}" fill="${DET.rim}" ${o(2.5)}/>` +
    `<path d="${polyS(disc3(c, U, V, r * 0.46, 18))}" fill="${DET.rimShade}"/>` +
    `<path d="${polyS(disc3(c, U, V, r * 0.24, 14))}" fill="${DET.cap}" ${o(2)}/>`;
}

// axis-aligned box: visible faces are top, +x and +y
function box(x0, y0, z0, dx, dy, dz, col, opt = {}) {
  const x1 = x0 + dx, y1 = y0 + dy, z1 = z0 + dz; let s = '';
  const sw = opt.lw ?? 5;
  const faces = [
    [[[x1, y0, z0], [x1, y1, z0], [x1, y1, z1], [x1, y0, z1]], [1, 0, 0], opt.colX],
    [[[x0, y1, z0], [x1, y1, z0], [x1, y1, z1], [x0, y1, z1]], [0, 1, 0], opt.colY],
    [[[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], [0, 0, 1], opt.colTop],
  ];
  for (const [f, n, c] of faces) {
    const fill = c || shade(col, n);
    s += `<path d="${poly3(f)}" fill="${fill}" stroke="${fill}" stroke-width="1"/>`;
  }
  const all = [];
  for (const x of [x0, x1]) for (const y of [y0, y1]) for (const z of [z0, z1]) all.push(P(x, y, z));
  // inner edges thin, silhouette thick
  if (sw > 0) {
    s += `<path d="M${ps(P(x1, y1, z0))}L${ps(P(x1, y1, z1))}M${ps(P(x0, y1, z1))}L${ps(P(x1, y1, z1))}L${ps(P(x1, y0, z1))}" fill="none" ${o(sw * 0.55)}/>`;
    s += `<path d="${polyS(hull(all))}" fill="none" ${o(sw)}/>`;
  }
  return s;
}
function shadowBox(x0, y0, dx, dy, h, op = 0.2) {
  const sx = h * 0.42, sy = -h * 0.12;
  const pts = [];
  for (const [x, y] of [[x0, y0], [x0 + dx, y0], [x0 + dx, y0 + dy], [x0, y0 + dy]]) { pts.push(P(x, y)); pts.push(P(x + sx, y + sy)); }
  return `<path d="${polyS(hull(pts))}" fill="${INK}" opacity="${op}"/>`;
}

// extruded convex profile (l,z) across w0..w1, mapped to the world with toW
function extrude(profile, w0, w1, toW, F, Wd, base) {
  let s = ''; const all = [];
  const n = profile.length;
  for (let i = 0; i < n; i++) {
    const p = profile[i], q = profile[(i + 1) % n];
    const dl = q[0] - p[0], dz = q[1] - p[1];
    const nl = dz, nz = -dl;
    const nw = [nl * F[0], nl * F[1], nz];
    const quad = [toW(p[0], w0, p[1]), toW(q[0], w0, q[1]), toW(q[0], w1, q[1]), toW(p[0], w1, p[1])];
    quad.forEach(v => all.push(P(...v)));
    if (!VIS(nw)) continue;
    const c = shade(base, nw);
    s += `<path d="${poly3(quad)}" fill="${c}" stroke="${c}" stroke-width="1.2"/>`;
  }
  const cap = profile.map(p => toW(p[0], w1, p[1]));
  const capCol = shade(base, [Wd[0], Wd[1], 0]);
  s += `<path d="${poly3(cap)}" fill="${capCol}" stroke="${INK}" stroke-width="3" stroke-linejoin="round"/>`;
  s += `<path d="${polyS(hull(all))}" fill="none" ${o(5)}/>`;
  return { svg: s, hull: hull(all) };
}

// ---------------------------------------------------------------- car
const CAR = { L: 3.4, W: 1.76 };
const BODY = roundPoly([[-1.7, 0.24], [1.7, 0.24], [1.74, 0.62], [1.46, 0.88], [-1.56, 0.92], [-1.74, 0.64]], 0.2, 4);
// hatch: the cabin's rear slopes almost to the tail (no sedan boot step), the clearest difference from the other models
const CABIN = roundPoly([[-1.52, 0.86], [0.86, 0.86], [0.34, 1.5], [-1.14, 1.52]], 0.16, 4);
// side panes of the hatchback (l, z), shared by every direction
const HB_WIN = { front: [[-0.22, 0.98], [0.66, 0.98], [0.28, 1.4], [-0.22, 1.4]], rear: [[-1.32, 0.98], [-0.38, 0.98], [-0.38, 1.4], [-1.07, 1.4]] };

function car(cx, cy, orient, color, opt = {}) {
  const F = orient === 'x' ? [1, 0] : [0, 1];
  const Wd = orient === 'x' ? [0, 1] : [1, 0];
  const toW = (l, w, z) => orient === 'x' ? [cx + l, cy + w, z] : [cx + w, cy + l, z];
  const base = opt.dirty ? mix(color, '#b8a98d', 0.38) : color;
  let s = '';
  // short shadow, down-right
  const fp = [];
  for (const [l, w] of [[-1.75, -0.9], [1.75, -0.9], [1.75, 0.9], [-1.75, 0.9]]) { const q = toW(l, w, 0); fp.push(P(q[0], q[1])); fp.push(P(q[0] + 0.55, q[1] - 0.18)); }
  if (!opt.noShadow) s += `<path d="${polyS(hull(fp))}" fill="${INK}" opacity="0.2"/>`;
  // far-side wheel bottoms peeking out
  for (const l of [-1.08, 1.08]) s += `<path d="${polyS(disc3(toW(l, -0.9, 0.33), [F[0], F[1], 0], [0, 0, 1], 0.32))}" fill="${C.tyre}" ${o(3)}/>`;
  const body = extrude(BODY, -0.88, 0.88, toW, F, Wd, base);
  s += body.svg;
  const cab = extrude(CABIN, -0.74, 0.74, toW, F, Wd, base);
  s += cab.svg;
  // windows: two side panes and the windshield (two-tone glass, glints, ink frame)
  const sideW = (pts, w = 0.745) => pts.map(([l, z]) => toW(l, w, z));
  s += pane(sideW(HB_WIN.front)) + pane(sideW(HB_WIN.rear), { noGlint: true });
  const ws = (t, w) => { const a = [0.82, 0.9], b = [0.36, 1.46]; return toW(a[0] + (b[0] - a[0]) * t, w, a[1] + (b[1] - a[1]) * t); };
  s += pane([ws(0.12, -0.6), ws(0.12, 0.6), ws(0.86, 0.6), ws(0.86, -0.6)]);
  // nose: grille, wide headlights with a white core, a sliver of each lamp wrapping onto the near side
  const nose = (w, z) => toW(1.735, w, z);
  s += `<path d="${poly3([nose(-0.28, 0.3), nose(0.28, 0.3), nose(0.28, 0.42), nose(-0.28, 0.42)])}" fill="${INK}" opacity="0.8"/>`;
  for (const sg of [-1, 1]) s += lampQuad([nose(sg * 0.34, 0.44), nose(sg * 0.74, 0.46), nose(sg * 0.74, 0.6), nose(sg * 0.38, 0.6)].map(q => q), 'head');
  s += lampQuad([toW(1.5, 0.89, 0.47), toW(1.72, 0.89, 0.46), toW(1.7, 0.89, 0.6), toW(1.44, 0.89, 0.62)], 'head');
  // rear: tail light wrapping onto the near side (seen in every direction)
  s += lampQuad([toW(-1.73, 0.89, 0.54), toW(-1.5, 0.89, 0.55), toW(-1.5, 0.89, 0.7), toW(-1.68, 0.89, 0.7)], 'tail');
  // near-side wheels with arches
  for (const l of [-1.08, 1.08]) {
    s += `<path d="${polyS(disc3(toW(l, 0.885, 0.36), [F[0], F[1], 0], [0, 0, 1], 0.42, 28).filter((_, i) => i <= 14))}" fill="${mix(base, INK, 0.55)}"/>`;
    s += wheelFace(toW(l, 0.9, 0.33), F, 0.32);
  }
  // body highlight line along the side
  if (!opt.dirty) s += `<path d="M${ps(P(...toW(-1.3, 0.886, 0.74)))}L${ps(P(...toW(1.2, 0.886, 0.72)))}" stroke="#ffffff" stroke-width="5" stroke-linecap="round" opacity="0.45"/>`;
  if (opt.dirty) s += dust(toW, opt.seed || 3, base);
  return { svg: s, toW, F, Wd, bodyHull: body.hull, cabHull: cab.hull, shadowHull: hull(fp) };
}
// dusty blotches on roof, hood and the visible side
function dust(toW, sd, base) {
  seed(sd); let s = '';
  const col = mix(base, C.dust, 0.65);
  const blot = (pts) => `<path d="${smoothClosed(pts.map(q => P(...q)))}" fill="${col}" opacity="0.55"/>`;
  for (let i = 0; i < 7; i++) {
    const l = rnd(-1.4, 1.3), z = rnd(0.34, 0.7), rl = rnd(0.14, 0.3), rz = rnd(0.05, 0.1);
    const pts = []; for (let k = 0; k < 7; k++) { const a = k / 7 * Math.PI * 2; pts.push(toW(l + Math.cos(a) * rl * rnd(0.7, 1.2), 0.887, z + Math.sin(a) * rz * rnd(0.7, 1.2))); }
    s += blot(pts);
  }
  for (let i = 0; i < 5; i++) {
    const roof = rnd() < 0.5; const l = roof ? rnd(-0.85, 0.2) : rnd(-1.5, -1.2 + 2.4 * rnd()), w = rnd(-0.5, 0.5), z = roof ? 1.525 : 0.93;
    if (!roof && l > -1.2 && l < 0.9) continue;
    const pts = []; for (let k = 0; k < 7; k++) { const a = k / 7 * Math.PI * 2; pts.push(toW(l + Math.cos(a) * rnd(0.12, 0.24), w + Math.sin(a) * rnd(0.1, 0.2), z)); }
    s += blot(pts);
  }
  // muddy splash band above the sills
  s += `<path d="${poly3([toW(-1.6, 0.887, 0.26), toW(1.6, 0.887, 0.26), toW(1.6, 0.887, 0.36), toW(0.4, 0.887, 0.42), toW(-0.6, 0.887, 0.34), toW(-1.6, 0.887, 0.4)])}" fill="${col}" opacity="0.6"/>`;
  return s;
}

// ---------------------------------------------------------------- foam, water, people
function foamCluster(cs) {
  let s = `<g fill="${INK}">` + cs.map(c => `<circle cx="${r1(c[0])}" cy="${r1(c[1])}" r="${r1(c[2] + 4)}"/>`).join('') + '</g>';
  s += `<g fill="${C.foamShade}">` + cs.map(c => `<circle cx="${r1(c[0])}" cy="${r1(c[1])}" r="${r1(c[2])}"/>`).join('') + '</g>';
  s += `<g fill="${C.foam}">` + cs.map(c => `<circle cx="${r1(c[0] - c[2] * 0.1)}" cy="${r1(c[1] - c[2] * 0.13)}" r="${r1(c[2] * 0.86)}"/>`).join('') + '</g>';
  s += `<g fill="#ffffff">` + cs.filter((_, i) => i % 3 === 0).map(c => `<circle cx="${r1(c[0] - c[2] * 0.38)}" cy="${r1(c[1] - c[2] * 0.42)}" r="${r1(c[2] * 0.2)}"/>`).join('') + '</g>';
  return s;
}
function worker(x, y, opt = {}) {
  const b = P(x, y, 0), h = KZ; const f = opt.flip ? -1 : 1;
  let s = `<g>`;
  s += `<ellipse cx="${r1(b[0] + 0.2 * h)}" cy="${r1(b[1] + 0.03 * h)}" rx="${r1(0.36 * h)}" ry="${r1(0.12 * h)}" fill="${INK}" opacity="0.2"/>`;
  const X = (u) => b[0] + u * h * f, Y = (v) => b[1] - v * h;
  // legs
  for (const u of [-0.1, 0.1]) s += `<rect x="${r1(X(u) - 0.075 * h)}" y="${r1(Y(0.72))}" width="${r1(0.15 * h)}" height="${r1(0.72 * h)}" rx="${r1(0.06 * h)}" fill="${C.pants}" ${o(3.5)}/>`;
  // torso
  s += `<rect x="${r1(b[0] - 0.25 * h)}" y="${r1(Y(1.28))}" width="${r1(0.5 * h)}" height="${r1(0.62 * h)}" rx="${r1(0.16 * h)}" fill="${C.shirt}" ${o(4)}/>`;
  s += `<path d="M${r1(X(-0.12))},${r1(Y(1.25))}L${r1(X(-0.12))},${r1(Y(0.72))}M${r1(X(0.12))},${r1(Y(1.25))}L${r1(X(0.12))},${r1(Y(0.72))}" stroke="${C.yellow}" stroke-width="${r1(0.06 * h)}"/>`;
  // arm towards the tool
  const sh = [X(0.2), Y(1.15)];
  const hand = opt.hand || [X(0.55), Y(0.95)];
  // tool first so the hand overlaps it
  if (opt.tool) s += opt.tool(hand);
  s += `<path d="M${ps(sh)}L${ps(hand)}" stroke="${INK}" stroke-width="${r1(0.15 * h)}" stroke-linecap="round"/>`;
  s += `<path d="M${ps(sh)}L${ps(hand)}" stroke="${C.shirt}" stroke-width="${r1(0.15 * h - 7)}" stroke-linecap="round"/>`;
  s += `<circle cx="${r1(hand[0])}" cy="${r1(hand[1])}" r="${r1(0.075 * h)}" fill="${C.skin}" ${o(3)}/>`;
  // other arm resting
  s += `<path d="M${r1(X(-0.22))},${r1(Y(1.12))}L${r1(X(-0.27))},${r1(Y(0.8))}" stroke="${INK}" stroke-width="${r1(0.14 * h)}" stroke-linecap="round"/>`;
  s += `<path d="M${r1(X(-0.22))},${r1(Y(1.12))}L${r1(X(-0.27))},${r1(Y(0.8))}" stroke="${C.shirt}" stroke-width="${r1(0.14 * h - 7)}" stroke-linecap="round"/>`;
  // head + cap
  const hc = [X(0.02), Y(1.52)], hr = 0.25 * h;
  s += `<circle cx="${r1(hc[0])}" cy="${r1(hc[1])}" r="${r1(hr)}" fill="${C.skin}" ${o(4)}/>`;
  s += `<path d="M${r1(hc[0] - hr * 1.02)},${r1(hc[1] - hr * 0.1)}A${r1(hr)},${r1(hr)} 0 0 1 ${r1(hc[0] + hr * 1.02)},${r1(hc[1] - hr * 0.1)}L${r1(hc[0] + f * hr * 1.5)},${r1(hc[1] - hr * 0.02)}Z" fill="${C.cap}" ${o(4)}/>`;
  s += `<circle cx="${r1(hc[0] + f * hr * 0.25)}" cy="${r1(hc[1] + hr * 0.25)}" r="3.6" fill="${INK}"/><circle cx="${r1(hc[0] + f * hr * 0.62)}" cy="${r1(hc[1] + hr * 0.22)}" r="3.6" fill="${INK}"/>`;
  s += `<path d="M${r1(hc[0] + f * hr * 0.3)},${r1(hc[1] + hr * 0.55)}Q${r1(hc[0] + f * hr * 0.5)},${r1(hc[1] + hr * 0.72)} ${r1(hc[0] + f * hr * 0.7)},${r1(hc[1] + hr * 0.5)}" fill="none" ${o(2.5)}/>`;
  return s + '</g>';
}
function lance(to, col = '#c9cfd8') {
  return (hand) => {
    const d = [to[0] - hand[0], to[1] - hand[1]]; const L = Math.hypot(...d);
    const tip = [hand[0] + d[0] / L * 70, hand[1] + d[1] / L * 70];
    return `<path d="M${ps(hand)}L${ps(tip)}" stroke="${INK}" stroke-width="12" stroke-linecap="round"/><path d="M${ps(hand)}L${ps(tip)}" stroke="${col}" stroke-width="6" stroke-linecap="round"/>` +
      `<path d="M${ps([hand[0] + d[0] / L * 6, hand[1] + d[1] / L * 6])}L${ps([hand[0] + d[0] / L * 24, hand[1] + d[1] / L * 24])}" stroke="${INK}" stroke-width="16" stroke-linecap="round"/><path d="M${ps([hand[0] + d[0] / L * 6, hand[1] + d[1] / L * 6])}L${ps([hand[0] + d[0] / L * 24, hand[1] + d[1] / L * 24])}" stroke="${C.yellow}" stroke-width="10" stroke-linecap="round"/>`;
  };
}
const tipOf = (hand, to) => { const d = [to[0] - hand[0], to[1] - hand[1]]; const L = Math.hypot(...d); return [hand[0] + d[0] / L * 70, hand[1] + d[1] / L * 70]; };
function hosePath(pts, w = 9) {
  const d = smoothOpen(pts);
  return `<path d="${d}" fill="none" stroke="${INK}" stroke-width="${w + 6}" stroke-linecap="round" stroke-linejoin="round"/><path d="${d}" fill="none" stroke="${C.water}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"/>`;
}
function tree(x, y, s = 1, sd = 1) {
  seed(sd); const b = P(x, y, 0); let out = '';
  out += C.grassShadow ? `<ellipse cx="${r1(b[0] + 50 * s)}" cy="${r1(b[1] + 4)}" rx="${r1(95 * s)}" ry="${r1(34 * s)}" fill="${C.grassShadow}"/>`
    : `<ellipse cx="${r1(b[0] + 50 * s)}" cy="${r1(b[1] + 4)}" rx="${r1(95 * s)}" ry="${r1(34 * s)}" fill="${INK}" opacity="0.18"/>`;
  out += `<path d="M${r1(b[0] - 11 * s)},${r1(b[1])}L${r1(b[0] - 8 * s)},${r1(b[1] - 120 * s)}L${r1(b[0] + 8 * s)},${r1(b[1] - 120 * s)}L${r1(b[0] + 11 * s)},${r1(b[1])}Z" fill="${C.trunk}" ${o(4)}/>`;
  const cs = [[0, -175, 70], [-55, -140, 52], [55, -145, 54], [-25, -215, 50], [30, -210, 48], [0, -125, 50]].map(([dx, dy, r]) => [b[0] + dx * s, b[1] + dy * s, r * s * rnd(0.92, 1.08)]);
  out += `<g fill="${INK}">` + cs.map(c => `<circle cx="${r1(c[0])}" cy="${r1(c[1])}" r="${r1(c[2] + 4.5)}"/>`).join('') + '</g>';
  if (C.leafShadow) {
    // three tones: shadow underneath, the main leaf shifted up-left, a lit patch
    out += `<g fill="${C.leafShadow}">` + cs.map(c => `<circle cx="${r1(c[0])}" cy="${r1(c[1])}" r="${r1(c[2])}"/>`).join('') + '</g>';
    out += `<g fill="${C.leaf}">` + cs.map(c => `<circle cx="${r1(c[0] - c[2] * 0.1)}" cy="${r1(c[1] - c[2] * 0.12)}" r="${r1(c[2] * 0.86)}"/>`).join('') + '</g>';
    out += `<g fill="${C.leafLight}">` + cs.filter((c, i) => [0, 3, 4].includes(i)).map(c => `<circle cx="${r1(c[0] - c[2] * 0.28)}" cy="${r1(c[1] - c[2] * 0.32)}" r="${r1(c[2] * 0.46)}"/>`).join('') + '</g>';
    return out;
  }
  out += `<g fill="${C.leaf}">` + cs.map(c => `<circle cx="${r1(c[0])}" cy="${r1(c[1])}" r="${r1(c[2])}"/>`).join('') + '</g>';
  out += `<g fill="${C.leafLight}">` + cs.map(c => `<circle cx="${r1(c[0] - c[2] * 0.22)}" cy="${r1(c[1] - c[2] * 0.25)}" r="${r1(c[2] * 0.62)}"/>`).join('') + '</g>';
  return out;
}
function potPlant(x, y, sd = 2) {
  const b = P(x, y, 0); seed(sd); let s = '';
  s += `<ellipse cx="${r1(b[0] + 14)}" cy="${r1(b[1] + 2)}" rx="30" ry="11" fill="${INK}" opacity="0.18"/>`;
  s += `<path d="M${r1(b[0] - 22)},${r1(b[1] - 40)}L${r1(b[0] + 22)},${r1(b[1] - 40)}L${r1(b[0] + 16)},${r1(b[1])}L${r1(b[0] - 16)},${r1(b[1])}Z" fill="${C.pot}" ${o(4)}/>`;
  const cs = [[-12, -56, 17], [12, -58, 17], [0, -72, 17]].map(([dx, dy, r]) => [b[0] + dx, b[1] + dy, r]);
  s += `<g fill="${INK}">` + cs.map(c => `<circle cx="${r1(c[0])}" cy="${r1(c[1])}" r="${c[2] + 4}"/>`).join('') + '</g>';
  s += `<g fill="${C.leaf}">` + cs.map(c => `<circle cx="${r1(c[0])}" cy="${r1(c[1])}" r="${c[2]}"/>`).join('') + '</g>';
  s += [[-10, -62], [9, -70], [2, -54]].map(([dx, dy]) => `<circle cx="${r1(b[0] + dx)}" cy="${r1(b[1] + dy)}" r="5.5" fill="${C.flower}"/>`).join('');
  return s;
}
function house(x0, y0, dx, dy, h, wall, roofCol, opt = {}) {
  let s = shadowBox(x0, y0, dx, dy, h + 1.2, 0.16);
  s += box(x0, y0, 0, dx, dy, h, wall);
  // windows on the +y face
  for (let i = 0; i < (opt.win || 2); i++) {
    const wx = x0 + dx * (i + 0.5) / (opt.win || 2) - 0.55;
    s += `<path d="${poly3([[wx, y0 + dy + 0.01, 1.2], [wx + 1.1, y0 + dy + 0.01, 1.2], [wx + 1.1, y0 + dy + 0.01, 2.2], [wx, y0 + dy + 0.01, 2.2]])}" fill="#9fd3e0" ${o(3)}/>`;
  }
  // gable roof, ridge along x
  const ym = y0 + dy / 2, rz = h + 1.3, ov = 0.25;
  // back slope first (only its strip above the ridge line is seen), then the front slope over it
  const back = [[x0 - ov, y0 - ov, h - 0.1], [x0 + dx + ov, y0 - ov, h - 0.1], [x0 + dx + ov, ym, rz], [x0 - ov, ym, rz]];
  s += `<path d="${poly3(back)}" fill="${shade(roofCol, [0, -0.7, 0.7])}" ${o(5)}/>`;
  const front = [[x0 - ov, y0 + dy + ov, h - 0.1], [x0 + dx + ov, y0 + dy + ov, h - 0.1], [x0 + dx + ov, ym, rz], [x0 - ov, ym, rz]];
  s += `<path d="${poly3(front)}" fill="${shade(roofCol, [0, 0.7, 0.7])}" ${o(5)}/>`;
  const gable = [[x0 + dx, y0, h], [x0 + dx, y0 + dy, h], [x0 + dx, ym, rz]];
  s += `<path d="${poly3(gable)}" fill="${shade(wall, [1, 0, 0])}" ${o(4)}/>`;
  const edge = [[x0 + dx + ov, y0 - ov, h - 0.1], [x0 + dx + ov, ym, rz], [x0 + dx + ov, y0 + dy + ov, h - 0.1]];
  s += `<path d="M${edge.map(q => ps(P(...q))).join('L')}" fill="none" stroke="${shade(roofCol, [1, 0, 0.3])}" stroke-width="12" stroke-linejoin="round"/>`;
  s += `<path d="M${edge.map(q => ps(P(...q))).join('L')}" fill="none" ${o(4)}/>`;
  return s;
}
function ground(pts, fill, extra = '') { return `<path d="${poly3(pts.map(([x, y]) => [x, y, 0]))}" fill="${fill}" ${extra}/>`; }
const rectG = (x0, y0, x1, y1) => [[x0, y0], [x1, y0], [x1, y1], [x0, y1]];

// ================================================================ scene
const L = {
  queueY0: -0.2, queueY1: 2.6, lotX0: -3.4,
  bay1: [2.8, 2.8, 6.8, 10.0], bay2: [7.6, 2.8, 11.6, 10.0],
  exitY0: 10.2, exitY1: 13.0, dryerX: 11.0,
  office: [-3.3, -4.8, 2.5, -1.4],
};
let S = '';
// --- ground
S += `<rect width="${W}" height="${H}" fill="${C.grass}"/>`;
// grass texture tufts
seed(11);
for (let i = 0; i < 70; i++) { const x = rnd(0, W), y = rnd(0, H); S += `<path d="M${r1(x)},${r1(y)}l6,-12l6,12" fill="none" stroke="${C.grassDark}" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>`; }
// public street (top, where the queue comes from) + its far sidewalk
S += ground(rectG(-40, -1.6, L.lotX0, L.queueY1 + 0.2), C.walk);
S += ground(rectG(-40, L.queueY0, L.lotX0 + 0.01, L.queueY1), C.asphalt);
for (let x = -30; x < L.lotX0 - 1; x += 2.6) S += ground(rectG(x, 1.12, x + 1.3, 1.28), C.asphaltLine, 'opacity="0.0"');
// lot concrete slab
S += ground(rectG(L.lotX0, -1.4, 40, L.exitY1), C.concrete, `stroke="${INK}" stroke-width="5"`);
// slab joints
for (let x = -2; x < 30; x += 3) S += `<path d="M${ps(P(x, L.queueY1 + 0.2))}L${ps(P(x, L.exitY0 - 0.2))}" stroke="${C.joint}" stroke-width="3"/>`;
// queue lane paint (two edge lines) and turn arrow
S += ground(rectG(L.lotX0, L.queueY0, 7.0, L.queueY0 + 0.12), C.yellow);
S += ground(rectG(L.lotX0, L.queueY1 - 0.12, 2.8, L.queueY1), C.yellow);
// garden (left of bay 1)
S += ground(rectG(-40, L.queueY1 + 0.25, 2.5, L.exitY0 - 0.25), C.grass, `stroke="${INK}" stroke-width="5"`);
S += ground(rectG(-40, L.queueY1 + 0.25, 2.5, L.exitY0 - 0.25), 'none', `stroke="${C.curb}" stroke-width="8" transform="translate(0,-4)"`);
// grass right of bay 2
S += ground(rectG(11.9, -1.1, 40, L.exitY0 - 0.25), C.grass, `stroke="${INK}" stroke-width="5"`);
// bay 1 pad (active)
S += '<!--alan1-->';
{
  const [x0, y0, x1, y1] = L.bay1;
  S += ground(rectG(x0, y0, x1, y1), C.pad, `stroke="${C.padEdge}" stroke-width="10"`);
  S += ground(rectG(x0, y0, x1, y1), 'none', `stroke="${INK}" stroke-width="4"`);
  S += ground(rectG(x0 + 1.6, y0 + 0.5, x0 + 2.4, y1 - 0.5), mix(C.pad, C.padEdge, 0.35));
  // grate
  for (let y = y0 + 0.7; y < y1 - 0.6; y += 0.35) S += `<path d="M${ps(P(x0 + 1.7, y))}L${ps(P(x0 + 2.3, y))}" stroke="${mix(C.padEdge, INK, 0.3)}" stroke-width="3"/>`;
}
// bay 2 pad (future): dashed outline + plus
S += '<!--/alan1-->';
S += '<!--alan2-->';
{
  const [x0, y0, x1, y1] = L.bay2;
  S += ground(rectG(x0, y0, x1, y1), '#f6f0e1', `opacity="0.9"`);
  S += ground(rectG(x0 + 0.15, y0 + 0.15, x1 - 0.15, y1 - 0.15), 'none', `stroke="${C.padEdge}" stroke-width="8" stroke-dasharray="26 20" stroke-linecap="round"`);
}
S += '<!--/alan2-->';
// exit lane: dryer pad stripes and chevrons
S += '<!--kurutma-->';
for (let i = 0; i < 6; i++) {
  const x = L.dryerX - 0.4 + i * 0.3;
  S += ground([[x, L.exitY0 + 0.15], [x + 0.15, L.exitY0 + 0.15], [x + 0.15, L.exitY1 - 0.15], [x, L.exitY1 - 0.15]], i % 2 ? C.yellow : '#f3e3b1');
}
S += '<!--/kurutma-->';
for (const x of [16.15, 18.4]) {
  const yc = (L.exitY0 + L.exitY1) / 2;
  S += `<path d="M${ps(P(x, yc - 0.9))}L${ps(P(x + 0.8, yc))}L${ps(P(x, yc + 0.9))}" fill="none" stroke="#ffffff" stroke-width="12" stroke-linecap="round" stroke-linejoin="round"/>`;
}
S += ground(rectG(L.lotX0, L.exitY0, 40, L.exitY0 + 0.1), C.yellow);
// sidewalk below the lot
S += ground(rectG(-40, L.exitY1, 40, L.exitY1 + 1.7), C.walk, `stroke="${INK}" stroke-width="5"`);
for (let x = -20; x < 40; x += 1.2) S += `<path d="M${ps(P(x, L.exitY1 + 0.1))}L${ps(P(x, L.exitY1 + 1.6))}" stroke="${C.walkJoint}" stroke-width="2.5"/>`;
S += ground(rectG(-40, L.exitY1, 40, L.exitY1 + 0.18), C.curb);
// puddles on bay 1
S += '<!--birikinti-->';
S += `<path d="${smoothClosed([[6.0, 8.6], [6.6, 8.9], [6.5, 9.6], [5.6, 9.7], [5.2, 9.2]].map(([x, y]) => P(x, y)))}" fill="${C.waterLight}" opacity="0.85"/>`;
S += `<path d="${smoothClosed([[3.1, 8.9], [3.6, 9.0], [3.6, 9.6], [3.0, 9.6]].map(([x, y]) => P(x, y)))}" fill="${C.waterLight}" opacity="0.85"/>`;
S += '<!--/birikinti-->';

// --- objects, back to front
const items = [];
const add = (depth, svg, name = '') => items.push([depth, svg, name]);
const GROUND = S;

// neighbour houses behind the street
add(-12, house(-14.5, -7.2, 4.2, 3.6, 2.8, '#f2d6c4', '#d9704f', { win: 2 }), 'bg');
add(-8, house(-9.6, -6.0, 4.0, 3.4, 2.6, '#cfe3e6', '#4f8fb0', { win: 2 }), 'bg');
add(-3, tree(-5.0, -2.6, 0.95, 4), 'bg');
add(-2, tree(5.6, -2.6, 1.0, 8), 'bg');
add(-1, tree(9.2, -3.4, 0.9, 9), 'bg');

// office with the green door
{
  const [x0, y0, x1, y1] = L.office; const h = 3.1;
  let s = shadowBox(x0, y0, x1 - x0, y1 - y0, h, 0.18);
  s += box(x0, y0, 0, x1 - x0, y1 - y0, h, C.wall);
  // parapet + roof
  s += `<path d="${poly3([[x0 + 0.25, y0 + 0.25, h], [x1 - 0.25, y0 + 0.25, h], [x1 - 0.25, y1 - 0.25, h], [x0 + 0.25, y1 - 0.25, h]])}" fill="${C.roof}" ${o(3)}/>`;
  // green door on the front (+y) face
  const fy = y1 + 0.01;
  s += `<path d="${poly3([[1.0, fy, 0], [1.95, fy, 0], [1.95, fy, 2.15], [1.0, fy, 2.15]])}" fill="${C.door}" ${o(4)}/>`;
  s += `<path d="${poly3([[1.15, fy, 1.25], [1.8, fy, 1.25], [1.8, fy, 1.95], [1.15, fy, 1.95]])}" fill="#9fd3e0" ${o(3)}/>`;
  s += `<circle cx="${r1(P(1.82, fy, 1.0)[0])}" cy="${r1(P(1.82, fy, 1.0)[1])}" r="5" fill="${C.yellow}" ${o(2.5)}/>`;
  // shop window with striped awning
  s += `<path d="${poly3([[-2.6, fy, 0.9], [0.4, fy, 0.9], [0.4, fy, 2.1], [-2.6, fy, 2.1]])}" fill="#9fd3e0" ${o(4)}/>`;
  for (let i = 0; i < 6; i++) {
    const xa = -2.8 + i * 0.55, xb = xa + 0.55;
    s += `<path d="${poly3([[xa, fy, 2.55], [xb, fy, 2.55], [xb, fy + 0.6, 2.2], [xa, fy + 0.6, 2.2]])}" fill="${i % 2 ? '#ffffff' : C.water}" stroke="${INK}" stroke-width="3" stroke-linejoin="round"/>`;
  }
  // side wall (+x): tap and hose reel
  const fx = x1 + 0.01;
  s += `<path d="${polyS(disc3([fx, -2.6, 1.1], [0, 1, 0], [0, 0, 1], 0.42))}" fill="${C.water}" ${o(4)}/>`;
  s += `<path d="${polyS(disc3([fx + 0.01, -2.6, 1.1], [0, 1, 0], [0, 0, 1], 0.16, 16))}" fill="${C.yellow}" ${o(3)}/>`;
  // round bubble sign on the roof edge
  const sc = P(-0.6, y1 - 0.2, h + 1.0);
  s += `<path d="M${ps(P(-0.6, y1 - 0.2, h))}L${ps([sc[0], sc[1] + 40])}" ${o(6)}/>`;
  s += `<circle cx="${r1(sc[0])}" cy="${r1(sc[1])}" r="52" fill="${C.water}" ${o(5)}/>`;
  s += foamCluster([[sc[0] - 18, sc[1] - 4, 17], [sc[0] + 6, sc[1] - 14, 20], [sc[0] + 22, sc[1] + 6, 14], [sc[0] - 2, sc[1] + 14, 14]]);
  add(-1.6, s, 'bg');
}
add(-1.3, potPlant(0.6, -1.05, 3), 'bg');
add(-1.2, potPlant(2.25, -1.05, 5), 'bg');

// queue cars (dusty), moving down-right along +x
const QY = (L.queueY0 + L.queueY1) / 2;
const qCars = [[-9.3, '#9b7fd1', 21], [-5.35, '#55bf9c', 22], [-1.4, '#ef6a4c', 23]];
for (const [x, col, sd] of qCars) add(x + QY, car(x, QY, 'x', col, { dirty: true, seed: sd }).svg, 'konsept');

// yellow wash frame on the far side of bay 1 (rail with spray bar) + pressure unit between the bays
{
  const [x0, y0, , y1] = L.bay1;
  let s = '';
  s += box(x0 - 0.35, y0 + 0.2, 0, 0.3, 0.3, 2.7, C.yellow, { lw: 4 });
  add(x0 - 0.2 + y1 - 0.35, box(x0 - 0.35, y1 - 0.5, 0, 0.3, 0.3, 2.7, C.yellow, { lw: 4 }), 'ray_on_direk');
  s += box(x0 - 0.38, y0 + 0.2, 2.55, 0.36, y1 - y0 - 0.4, 0.3, C.yellow, { lw: 4 });
  for (let y = y0 + 1.0; y < y1 - 0.8; y += 1.1) s += `<path d="${polyS(disc3([x0 - 0.02, y, 2.5], [0, 1, 0], [0, 0, 1], 0.1, 12))}" fill="${C.water}" ${o(2.5)}/>`;
  add(x0 - 0.2 + y0 + 0.3, s, 'ray_arka');
}
// pressure unit + foam tank between bays
{
  let s = shadowBox(6.95, 2.7, 0.75, 1.0, 1.2, 0.18) + box(6.95, 2.7, 0, 0.75, 1.0, 1.2, C.yellow, { lw: 4.5 });
  s += `<path d="${polyS(disc3([7.32, 3.71, 0.72], [1, 0, 0], [0, 0, 1], 0.28))}" fill="${C.water}" ${o(3.5)}/>`;
  s += `<path d="${polyS(disc3([7.32, 3.72, 0.72], [1, 0, 0], [0, 0, 1], 0.1, 12))}" fill="${INK}"/>`;
  s += `<path d="${poly3([[7.71, 2.85, 0.75], [7.71, 3.3, 0.75], [7.71, 3.3, 1.05], [7.71, 2.85, 1.05]])}" fill="${INK}" opacity="0.75"/>`;
  add(6.95 + 2.7 + 0.5, s, 'basinc_unitesi');
  let t = shadowBox(7.0, 4.25, 0.62, 0.62, 1.0, 0.18) + box(7.0, 4.25, 0.15, 0.62, 0.62, 0.85, '#fdfbf3', { lw: 4.5 });
  t += box(7.0, 4.25, 0.98, 0.62, 0.62, 0.12, C.yellow, { lw: 4 });
  t += foamCluster([P(7.3, 4.55, 1.12)].map(p => [p[0], p[1] - 4, 13]).concat([[P(7.3, 4.55, 1.12)[0] + 16, P(7.3, 4.55, 1.12)[1] - 12, 10]]));
  add(7.0 + 4.25 + 0.6, t, 'kopuk_tanki');
}

// bay 1 car: being foamed at the rear, rinsed bright at the nose
const BC = [4.8, 6.5];
{
  const c = car(BC[0], BC[1], 'y', '#2f6fe0', {});
  let s = c.svg;
  const toW = c.toW;
  // wet sheen just behind the water front
  s += `<path d="${poly3([toW(0.05, 0.887, 0.3), toW(0.55, 0.887, 0.3), toW(0.55, 0.887, 0.86), toW(0.05, 0.887, 0.88)])}" fill="${C.water}" opacity="0.35"/>`;
  for (const [l, z] of [[0.7, 0.62], [1.0, 0.48], [1.3, 0.7], [0.55, 0.42]]) {
    const p = P(...toW(l, 0.89, z)); s += `<path d="M${r1(p[0])},${r1(p[1] - 9)}q5,8 0,14q-5,-6 0,-14Z" fill="${C.waterLight}" ${o(2)}/>`;
  }
  // foam: rear half of roof, trunk, rear side
  seed(31); const cs = [];
  for (let i = 0; i < 16; i++) { const p = P(...toW(rnd(-1.0, 0.15), rnd(-0.6, 0.6), 1.56)); cs.push([p[0], p[1] - rnd(4, 14), rnd(17, 28)]); }
  for (let i = 0; i < 9; i++) { const p = P(...toW(rnd(-1.65, -1.05), rnd(-0.75, 0.75), 0.95)); cs.push([p[0], p[1] - 6, rnd(16, 24)]); }
  for (let i = 0; i < 18; i++) { const p = P(...toW(rnd(-1.65, 0.0), 0.9, rnd(0.34, 0.86))); cs.push([p[0], p[1], rnd(13, 22)]); }
  for (let i = 0; i < 6; i++) { const p = P(...toW(rnd(-1.1, -0.3), 0.76, rnd(0.98, 1.38))); cs.push([p[0], p[1], rnd(14, 20)]); }
  cs.sort((a, b) => a[1] - b[1]);
  s += foamCluster(cs);
  // foam drips on the pad
  seed(77); const drip = []; for (let l = -1.85; l < -0.2; l += 0.16) { const p = P(...toW(l, rnd(0.95, 1.12), 0)); drip.push([p[0], p[1] - 3, rnd(9, 14)]); } for (let w = -0.6; w < 0.9; w += 0.2) { const p = P(...toW(-1.9, w, 0)); drip.push([p[0], p[1] - 3, rnd(9, 13)]); }
  add(BC[0] + BC[1] - 0.01, foamCluster(drip), 'konsept');
  add(BC[0] + BC[1], s, 'konsept');
  c.frontPt = P(...toW(0.1, 0.9, 0.7)); c.foamPt = P(...toW(-1.1, 0.9, 0.9));
  L.bayCar = c;
}
// workers on the near side of bay 1
{
  const toW = L.bayCar.toW;
  // rinser near the nose, water front hitting the side
  const target = P(...toW(0.12, 0.9, 0.72));
  const wb = P(6.8, 8.85, 0); const hand = [wb[0] - 30, wb[1] - KZ * 0.98];
  const tip = tipOf(hand, target);
  let s = hosePath([P(7.32, 3.85, 0.5), P(7.3, 4.1, 0.05), P(7.35, 5.8, 0), P(7.3, 7.6, 0), P(7.2, 8.9, 0), [wb[0] + 10, wb[1] - 6], [hand[0] + 4, hand[1] + 18]]);
  s += worker(6.8, 8.85, { flip: true, hand, tool: lance(target) });
  // turquoise jet: thick, slightly arched, splashing on the car
  const mid = [(tip[0] + target[0]) / 2, (tip[1] + target[1]) / 2 - 22];
  const jet = `M${ps(tip)}Q${ps(mid)} ${ps(target)}`;
  s += `<path d="${jet}" fill="none" stroke="${INK}" stroke-width="22" stroke-linecap="round"/><path d="${jet}" fill="none" stroke="${C.water}" stroke-width="15" stroke-linecap="round"/><path d="${jet}" fill="none" stroke="#ffffff" stroke-width="5" stroke-linecap="round" opacity="0.9"/>`;
  seed(41);
  for (let i = 0; i < 9; i++) { const a = rnd(-2.4, 0.6), r = rnd(22, 50); const p = [target[0] + Math.cos(a) * r, target[1] + Math.sin(a) * r * 0.8]; s += `<circle cx="${r1(p[0])}" cy="${r1(p[1])}" r="${r1(rnd(4, 8))}" fill="${i % 2 ? C.waterLight : C.water}" ${o(2.5)}/>`; }
  add(6.8 + 8.85, s, 'konsept');
  // foamer at the rear corner, spraying foam onto the rear side
  const ftarget = P(...toW(-1.0, 0.9, 1.0));
  const fb = P(6.45, 4.75, 0); const fh = [fb[0] - 30, fb[1] - KZ * 1.0];
  const ftip = tipOf(fh, ftarget);
  let f = hosePath([P(7.0, 4.6, 0.4), P(6.95, 4.9, 0.02), [fb[0] + 18, fb[1] - 4], [fh[0] + 6, fh[1] + 20]], 7);
  f += worker(6.45, 4.75, { flip: true, hand: fh, tool: lance(ftarget, C.yellow) });
  const fs2 = []; for (let i = 1; i <= 4; i++) { const t = i / 5; fs2.push([ftip[0] + (ftarget[0] - ftip[0]) * t, ftip[1] + (ftarget[1] - ftip[1]) * t - Math.sin(t * Math.PI) * 14, 9 + i * 3]); }
  f += foamCluster(fs2);
  add(6.45 + 4.75, f, 'konsept');
}

// bay 2 marker: plus badge + small price tag, and two cones
{
  const c = P(9.6, 6.4, 0);
  let s = `<circle cx="${r1(c[0])}" cy="${r1(c[1] + 6)}" r="58" fill="${INK}" opacity="0.15"/>`;
  s += `<circle cx="${r1(c[0])}" cy="${r1(c[1] - 8)}" r="56" fill="#fbf4e4" ${o(6)}/>`;
  s += `<path d="M${r1(c[0] - 26)},${r1(c[1] - 8)}H${r1(c[0] + 26)}M${r1(c[0])},${r1(c[1] - 34)}V${r1(c[1] + 18)}" stroke="${C.padEdge}" stroke-width="15" stroke-linecap="round"/>`;
  s += `<rect x="${r1(c[0] - 62)}" y="${r1(c[1] + 58)}" width="124" height="50" rx="25" fill="#fbf4e4" ${o(4.5)}/>`;
  s += `<text x="${r1(c[0])}" y="${r1(c[1] + 94)}" class="t" font-size="32" text-anchor="middle" fill="${INK}">₺600</text>`;
  add(9.6 + 6.4, s, 'konsept');
  for (const [x, y] of [[7.85, 9.7], [11.35, 3.1]]) {
    const b = P(x, y, 0);
    add(x + y, `<ellipse cx="${r1(b[0] + 10)}" cy="${r1(b[1] + 2)}" rx="26" ry="9" fill="${INK}" opacity="0.2"/><path d="M${r1(b[0] - 22)},${r1(b[1])}L${r1(b[0] - 7)},${r1(b[1] - 56)}L${r1(b[0] + 7)},${r1(b[1] - 56)}L${r1(b[0] + 22)},${r1(b[1])}Z" fill="#f08a3c" ${o(4)}/><path d="M${r1(b[0] - 14)},${r1(b[1] - 26)}L${r1(b[0] + 14)},${r1(b[1] - 26)}" stroke="#ffffff" stroke-width="7"/>`, 'koni');
  }
}

// garden: tree, bench, flowers
add(-1.5 + 6.5, tree(-1.6, 6.6, 1.0, 5), 'agac_bahce');
add(0.6 + 4.0, potPlant(0.8, 3.6, 7), 'saksi_bahce');
{
  let s = shadowBox(-0.4, 8.6, 2.2, 0.55, 0.5, 0.15);
  s += box(-0.4, 8.6, 0.42, 2.2, 0.55, 0.12, '#e9a35b', { lw: 4 });
  for (const x of [-0.25, 1.55]) s += box(x, 8.7, 0, 0.12, 0.35, 0.42, '#6a6f86', { lw: 3 });
  add(-0.4 + 8.9, s, 'bank');
}

// dryer arch over the exit lane + control box with the third worker
{
  const x0 = L.dryerX, ya = L.exitY0 - 0.25, yb = L.exitY1 - 0.1;
  let s = shadowBox(x0, ya, 0.6, yb - ya + 0.4, 2.8, 0.14);
  s += box(x0, ya, 0, 0.55, 0.4, 2.7, C.yellow, { lw: 4.5 });
  add(x0 + ya + 0.1, s, 'kemer_arka_direk'); s = '';
  s += box(x0 - 0.05, ya, 2.45, 0.65, yb - ya + 0.4, 0.55, C.yellow, { lw: 5 });
  for (let y = ya + 0.8; y < yb; y += 0.75) {
    s += `<path d="${polyS(disc3([x0 + 0.61, y, 2.72], [0, 1, 0], [0, 0, 1], 0.17, 16))}" fill="${INK}"/>`;
    s += `<path d="${polyS(disc3([x0 + 0.615, y, 2.72], [0, 1, 0], [0, 0, 1], 0.08, 10))}" fill="${C.water}"/>`;
  }
  add(x0 + 0.6 + (ya + yb) / 2, s, 'kemer_kiris');
  add(x0 + yb + 0.2, box(x0, yb, 0, 0.55, 0.4, 2.7, C.yellow, { lw: 4.5 }), 'kemer_on_direk');
  // air streaks
  let a = '';
  for (const [y, z] of [[10.9, 1.9], [11.6, 2.1], [12.3, 1.8]]) {
    const p = P(x0 + 0.9, y, z), q = P(x0 + 1.9, y, z - 0.4);
    a += `<path d="M${ps(p)}Q${r1((p[0] + q[0]) / 2 + 10)},${r1((p[1] + q[1]) / 2 - 14)} ${ps(q)}" fill="none" stroke="#ffffff" stroke-width="7" stroke-linecap="round" opacity="0.9"/>`;
  }
  L.air = a;
}
// car leaving the dryer: bright, clean, sparkling
{
  const ex = 13.95, ey = (L.exitY0 + L.exitY1) / 2;
  const c = car(ex, ey, 'x', '#f6a12e', {});
  let s = c.svg + L.air;
  const star = (p, r) => `<path d="M${r1(p[0])},${r1(p[1] - r)}Q${r1(p[0])},${r1(p[1])} ${r1(p[0] + r)},${r1(p[1])}Q${r1(p[0])},${r1(p[1])} ${r1(p[0])},${r1(p[1] + r)}Q${r1(p[0])},${r1(p[1])} ${r1(p[0] - r)},${r1(p[1])}Q${r1(p[0])},${r1(p[1])} ${r1(p[0])},${r1(p[1] - r)}Z" fill="#ffffff" ${o(3)}/>`;
  s += star(P(...c.toW(0.2, 0.2, 1.8)), 20) + star(P(...c.toW(1.5, 0.9, 1.15)), 15) + star(P(...c.toW(-1.2, 0.9, 1.2)), 12);
  add(ex + ey, s, 'konsept');
}
// third worker at the exit, waving the car out with a towel
{
  const b = P(12.7, 13.75, 0); const hand = [b[0] + 44, b[1] - KZ * 1.5];
  const towel = (h) => `<path d="M${r1(h[0] - 6)},${r1(h[1] - 4)}l34,-10l8,34l-30,10Z" fill="${C.water}" ${o(3.5)}/>`;
  add(12.7 + 13.75, worker(12.7, 13.75, { hand, tool: towel }), 'konsept');
}
// sidewalk details: lamp, tree, houses at the bottom
add(8.2 + 14.2, (() => { const b = P(8.2, 14.2, 0); return `<ellipse cx="${r1(b[0] + 30)}" cy="${r1(b[1] + 3)}" rx="40" ry="10" fill="${INK}" opacity="0.18"/><rect x="${r1(b[0] - 7)}" y="${r1(b[1] - 260)}" width="14" height="260" rx="6" fill="#5d6380" ${o(4)}/><path d="M${r1(b[0] - 30)},${r1(b[1] - 262)}h60l-12,-32h-36Z" fill="${C.yellow}" ${o(4)}/>`; })(), 'lamba');
add(4 + 15.6, tree(4.0, 15.4, 1.05, 12), 'agac_alt_1');
add(36, tree(19.5, 16.8, 1.0, 14), 'agac_alt_3');
add(9.6 + 17.4, tree(9.6, 17.0, 0.95, 13), 'agac_alt_2');

items.sort((a, b) => a[0] - b[0]);
for (const [, s] of items) S += s;

// ================================================================ HUD (designed for this game)
const HUD = (() => {
  let s = '';
  // top: one compact group, balance + income per minute
  const gx = 300, gy = 44, gw = 480, gh = 92;
  s += `<rect x="${gx}" y="${gy + 6}" width="${gw}" height="${gh}" rx="46" fill="${INK}" opacity="0.22"/>`;
  s += `<rect x="${gx}" y="${gy}" width="${gw}" height="${gh}" rx="46" fill="#fbf4e4" ${o(5)}/>`;
  s += `<circle cx="${gx + 50}" cy="${gy + 46}" r="28" fill="${C.yellow}" ${o(4)}/><text x="${gx + 50}" y="${gy + 58}" class="t" font-size="34" text-anchor="middle" fill="${INK}">₺</text>`;
  s += `<text x="${gx + 92}" y="${gy + 62}" class="t" font-size="46" fill="${INK}">2.480</text>`;
  s += `<path d="M${gx + 262},${gy + 18}V${gy + 74}" stroke="${INK}" stroke-width="3" opacity="0.35"/>`;
  s += `<path d="M${gx + 290},${gy + 60}l18,-18l12,12l22,-22" fill="none" stroke="${C.padEdge}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/><path d="M${gx + 330},${gy + 30}h14v14" fill="none" stroke="${C.padEdge}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>`;
  s += `<text x="${gx + 356}" y="${gy + 60}" class="t" font-size="34" fill="${INK}">450/dk</text>`;
  // station gauges: small rings beside the station, current job only
  const gauge = (cx, cy, frac, col, icon) => {
    const r = 34; const a0 = -Math.PI / 2, a1 = a0 + frac * Math.PI * 2;
    const large = frac > 0.5 ? 1 : 0;
    let g = `<circle cx="${cx}" cy="${cy + 4}" r="${r + 9}" fill="${INK}" opacity="0.2"/>`;
    g += `<circle cx="${cx}" cy="${cy}" r="${r + 9}" fill="#fbf4e4" ${o(4.5)}/>`;
    g += `<circle cx="${cx}" cy="${cy}" r="${r - 4}" fill="none" stroke="#e3d6b8" stroke-width="10"/>`;
    g += `<path d="M${r1(cx + Math.cos(a0) * (r - 4))},${r1(cy + Math.sin(a0) * (r - 4))}A${r - 4},${r - 4} 0 ${large} 1 ${r1(cx + Math.cos(a1) * (r - 4))},${r1(cy + Math.sin(a1) * (r - 4))}" fill="none" stroke="${col}" stroke-width="10" stroke-linecap="round"/>`;
    return g + icon(cx, cy);
  };
  const foamIcon = (cx, cy) => foamCluster([[cx - 8, cy + 3, 8], [cx + 6, cy - 5, 9], [cx + 8, cy + 8, 6]]);
  const airIcon = (cx, cy) => `<path d="M${cx - 14},${cy - 7}h18a6,6 0 1 0 -6,-6M${cx - 14},${cy + 2}h24a7,7 0 1 1 -7,7M${cx - 14},${cy + 11}h8" fill="none" stroke="${INK}" stroke-width="4.5" stroke-linecap="round"/>`;
  const b1 = P(2.2, 4.0, 1.4);
  s += gauge(r1(b1[0]), r1(b1[1]), 0.62, C.padEdge, foamIcon);
  const d1 = P(L.dryerX - 0.7, L.exitY1 + 0.5, 2.6);
  s += gauge(r1(d1[0]), r1(d1[1]), 0.85, '#e8a13a', airIcon);
  // bottom: one thumb-reachable "Geliştir" button
  const bx = 330, by = 1748, bw = 420, bh = 116;
  s += `<rect x="${bx}" y="${by + 8}" width="${bw}" height="${bh}" rx="58" fill="${INK}" opacity="0.25"/>`;
  s += `<rect x="${bx}" y="${by}" width="${bw}" height="${bh}" rx="58" fill="${C.padEdge}" ${o(6)}/>`;
  s += `<rect x="${bx + 14}" y="${by + 12}" width="${bw - 28}" height="${bh / 2 - 12}" rx="${bh / 4}" fill="#ffffff" opacity="0.18"/>`;
  s += `<circle cx="${bx + 70}" cy="${by + bh / 2}" r="34" fill="#fbf4e4" ${o(4.5)}/><path d="M${bx + 70},${by + bh / 2 + 18}V${by + bh / 2 - 16}M${bx + 56},${by + bh / 2 - 3}l14,-14l14,14" fill="none" stroke="${INK}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>`;
  s += `<text x="${bx + 250}" y="${by + 76}" class="t" font-size="52" text-anchor="middle" fill="#fbf4e4" stroke="${INK}" stroke-width="9" paint-order="stroke" stroke-linejoin="round">Geliştir</text>`;
  s += `<circle cx="${bx + bw - 12}" cy="${by + 10}" r="22" fill="${C.flower}" ${o(4)}/><text x="${bx + bw - 12}" y="${by + 21}" class="t" font-size="28" text-anchor="middle" fill="#ffffff">1</text>`;
  return s;
})();

const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">
<style>.t{font-family:'Segoe UI Black','Arial Rounded MT Bold','Trebuchet MS',sans-serif;font-weight:900}</style>
${S}
${HUD}
</svg>`;
if (require.main === module) {
  fs.writeFileSync(process.argv[2] || 'izometrik.svg', svg);
  console.log('ok', (svg.length / 1024).toFixed(0) + 'KB');
}
module.exports = { DET, pane, lampDisc, lampQuad, wheelFace, HB_WIN, CABIN, BODY, house, hull, W, H, K, KZ, OX, OY, P, ps, r1, poly3, polyS, INK, C, o, mix, shade, car, dust, foamCluster, worker, lance, tipOf, tree, potPlant, box, shadowBox, disc3, smoothClosed, smoothOpen, ground, rectG, GROUND, items, L, seed, rnd };
