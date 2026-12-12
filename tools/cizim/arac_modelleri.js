'use strict';
// Köpük Mahallesi — two new vehicle models next to the approved blue hatchback.
// Same camera, outline weight, palette and scale as the approved frame (izometrik.js).
//  - sehir: short, round city car (2,8 m): domed one-piece cabin, one big side window, two-tone roof, big round lamps.
//  - servis: small service van (3,6 m, 2,15 m with beacon): tall box body, short nose, steep windshield,
//            windowless cargo side with sliding-door seam, turquoise stripe, roof rails and amber beacon.
// run directly: writes the comparison sheet (round 1) to the path given.
const fs = require('fs');
const M = require('./izometrik.js');
const { P, ps, r1, poly3, polyS, INK, C, o, mix, shade, hull, disc3, car, dust, pane, lampDisc, lampQuad, wheelFace } = M;

const VIS = (n) => n[0] + n[1] + 1.25 * n[2] > 1e-6;
function roundPoly(pts, r, n = 4) {
  const out = []; const m = pts.length;
  for (let i = 0; i < m; i++) {
    const a = pts[(i - 1 + m) % m], b = pts[i], c = pts[(i + 1) % m];
    const da = Math.hypot(a[0] - b[0], a[1] - b[1]), dc = Math.hypot(c[0] - b[0], c[1] - b[1]);
    const ra = Math.min(r, da / 2), rc = Math.min(r, dc / 2);
    const p0 = [b[0] + (a[0] - b[0]) * ra / da, b[1] + (a[1] - b[1]) * ra / da];
    const p2 = [b[0] + (c[0] - b[0]) * rc / dc, b[1] + (c[1] - b[1]) * rc / dc];
    for (let k = 0; k <= n; k++) { const t = k / n; out.push([(1 - t) * (1 - t) * p0[0] + 2 * (1 - t) * t * b[0] + t * t * p2[0], (1 - t) * (1 - t) * p0[1] + 2 * (1 - t) * t * b[1] + t * t * p2[1]]); }
  }
  return out;
}
// same extrusion as the hatchback; optional colour for the upward faces (two-tone roof)
function extrude(profile, w0, w1, toW, F, Wd, base, opt = {}) {
  let s = ''; const all = []; const n = profile.length;
  for (let i = 0; i < n; i++) {
    const p = profile[i], q = profile[(i + 1) % n];
    const nl = q[1] - p[1], nz = -(q[0] - p[0]);
    const nw = [nl * F[0], nl * F[1], nz];
    const quad = [toW(p[0], w0, p[1]), toW(q[0], w0, q[1]), toW(q[0], w1, q[1]), toW(p[0], w1, p[1])];
    quad.forEach(v => all.push(P(...v)));
    if (!VIS(nw)) continue;
    const up = nz / Math.hypot(nl, nz);
    const c = shade(opt.top && up > 0.8 ? opt.top : base, nw);
    s += `<path d="${poly3(quad)}" fill="${c}" stroke="${c}" stroke-width="1.2"/>`;
  }
  const cap = profile.map(p => toW(p[0], w1, p[1]));
  s += `<path d="${poly3(cap)}" fill="${shade(base, [Wd[0], Wd[1], 0])}" stroke="${INK}" stroke-width="3" stroke-linejoin="round"/>`;
  s += `<path d="${polyS(hull(all))}" fill="none" ${o(5)}/>`;
  return { svg: s, hull: hull(all) };
}
const frameOf = (cx, cy, orient) => ({
  F: orient === 'x' ? [1, 0] : [0, 1], Wd: orient === 'x' ? [0, 1] : [1, 0],
  toW: (l, w, z) => orient === 'x' ? [cx + l, cy + w, z] : [cx + w, cy + l, z],
});
function shadowOf(toW, L2, W2) {
  const fp = [];
  for (const [l, w] of [[-L2, -W2], [L2, -W2], [L2, W2], [-L2, W2]]) { const q = toW(l, w, 0); fp.push(P(q[0], q[1])); fp.push(P(q[0] + 0.55, q[1] - 0.18)); }
  return hull(fp);
}
function wheels(toW, F, base, ls, side, r, far) {
  let s = '';
  if (far) for (const l of ls) s += `<path d="${polyS(disc3(toW(l, -side, r), [F[0], F[1], 0], [0, 0, 1], r - 0.01))}" fill="${C.tyre}" ${o(3)}/>`;
  else for (const l of ls) {
    s += `<path d="${polyS(disc3(toW(l, side - 0.003, r + 0.03), [F[0], F[1], 0], [0, 0, 1], r + 0.1, 28).filter((_, i) => i <= 14))}" fill="${mix(base, INK, 0.55)}"/>`;
    s += wheelFace(toW(l, side + 0.012, r), F, r - 0.01);
  }
  return s;
}

// dust fitted to each model's own surfaces (same look as the hatchback's dust)
const DUST = {
  sehir: { side: [0.842, -1.15, 1.1, 0.32, 0.66, 6], roof: [1.56, -0.9, 0.2, 0.45, 3], flat: [[0.83, 0.85, 1.2], [0.84, -1.3, -1.12]], band: [1.3, 0.842] },
  servis: { side: [0.905, -1.6, 1.5, 0.32, 0.58, 6], panels: [[0.866, -1.6, -0.95, 1.0, 1.8, 2], [0.866, -0.75, 0.25, 1.0, 1.8, 3]], roof: [1.96, -1.5, 0.7, 0.6, 4], flat: [[0.99, 1.5, 1.7]], band: [1.7, 0.905] },
};
function dustModel(toW, kind, sd, base) {
  const D = DUST[kind]; M.seed(sd); const R = M.rnd; let s = '';
  const col = mix(base, C.dust, 0.65);
  const blot = (pts) => `<path d="${M.smoothClosed(pts.map(q => P(...q)))}" fill="${col}" opacity="0.55"/>`;
  const sideBlots = ([w, l0, l1, z0, z1, n]) => { for (let i = 0; i < n; i++) { const l = R(l0, l1), z = R(z0, z1), rl = R(0.12, 0.26), rz = R(0.05, 0.1); const pts = []; for (let k = 0; k < 7; k++) { const a = k / 7 * Math.PI * 2; pts.push(toW(l + Math.cos(a) * rl * R(0.7, 1.2), w, z + Math.sin(a) * rz * R(0.7, 1.2))); } s += blot(pts); } };
  sideBlots(D.side);
  for (const p of D.panels || []) sideBlots(p);
  const [rz, rl0, rl1, rw, rn] = D.roof;
  for (let i = 0; i < rn; i++) { const l = R(rl0, rl1), w = R(-rw, rw); const pts = []; for (let k = 0; k < 7; k++) { const a = k / 7 * Math.PI * 2; pts.push(toW(l + Math.cos(a) * R(0.12, 0.24), w + Math.sin(a) * R(0.1, 0.2), rz)); } s += blot(pts); }
  for (const [z, l0, l1] of D.flat) { const l = (l0 + l1) / 2, w = R(-0.35, 0.35); const pts = []; for (let k = 0; k < 7; k++) { const a = k / 7 * Math.PI * 2; pts.push(toW(l + Math.cos(a) * (l1 - l0) * 0.45, w + Math.sin(a) * R(0.12, 0.2), z)); } s += blot(pts); }
  const [bl, bw] = D.band;
  s += `<path d="${poly3([toW(-bl, bw, 0.26), toW(bl, bw, 0.26), toW(bl, bw, 0.36), toW(0.3, bw, 0.42), toW(-0.5, bw, 0.34), toW(-bl, bw, 0.4)])}" fill="${col}" opacity="0.6"/>`;
  return s;
}

// ---------------------------------------------------------------- city car
const SEHIR = {
  L2: 1.42, W2: 0.84,
  body: roundPoly([[-1.36, 0.22], [1.36, 0.22], [1.44, 0.56], [1.18, 0.82], [-1.26, 0.84], [-1.44, 0.56]], 0.3, 5),
  cabin: roundPoly([[-1.2, 0.8], [0.74, 0.8], [0.3, 1.54], [-0.96, 1.56]], 0.34, 6),
  wheelL: [-0.86, 0.86], wheelR: 0.3,
};
const SEHIR_WIN = roundPoly([[-1.0, 0.94], [0.56, 0.94], [0.24, 1.42], [-0.82, 1.44]], 0.16, 5);
function sehir(cx, cy, orient, color, opt = {}) {
  const { F, Wd, toW } = frameOf(cx, cy, orient);
  const base = opt.dirty ? mix(color, '#b8a98d', 0.38) : color;
  const roof = opt.dirty ? mix('#fbf4e4', '#b8a98d', 0.38) : '#fbf4e4';
  let s = '';
  const sh = shadowOf(toW, SEHIR.L2 + 0.04, SEHIR.W2 + 0.04);
  if (!opt.noShadow) s += `<path d="${polyS(sh)}" fill="${INK}" opacity="0.2"/>`;
  s += wheels(toW, F, base, SEHIR.wheelL, 0.85, SEHIR.wheelR, true);
  const body = extrude(SEHIR.body, -0.84, 0.84, toW, F, Wd, base); s += body.svg;
  const cab = extrude(SEHIR.cabin, -0.7, 0.7, toW, F, Wd, base, { top: roof }); s += cab.svg;
  // one big rounded side window (no B-pillar) and a wide windshield
  s += pane(SEHIR_WIN.map(([l, z]) => toW(l, 0.705, z)));
  const ws = (t, w) => { const a = [0.7, 0.86], b = [0.36, 1.44]; return toW(a[0] + (b[0] - a[0]) * t, w, a[1] + (b[1] - a[1]) * t); };
  s += pane([ws(0.14, -0.58), ws(0.14, 0.58), ws(0.84, 0.54), ws(0.84, -0.54)]);
  // big round "eye" lamps with a white core, a small smile grille, round side markers front (lamp) and rear (tail)
  const nose = (w, z) => toW(1.43, w, z);
  for (const w of [-0.5, 0.5]) s += lampDisc(nose(w, 0.56), [Wd[0], Wd[1], 0], [0, 0, 1], 0.18, 'head');
  s += `<path d="${poly3([nose(-0.2, 0.32), nose(0.2, 0.32), nose(0.16, 0.4), nose(-0.16, 0.4)])}" fill="${INK}" opacity="0.8"/>`;
  s += lampDisc(toW(1.24, 0.845, 0.58), [F[0], F[1], 0], [0, 0, 1], 0.085, 'head');
  s += lampDisc(toW(-1.28, 0.845, 0.6), [F[0], F[1], 0], [0, 0, 1], 0.095, 'tail');
  s += wheels(toW, F, base, SEHIR.wheelL, 0.84, SEHIR.wheelR, false);
  if (!opt.dirty) s += `<path d="${ps(P(...toW(-1.0, 0.842, 0.68))).replace(/^/, 'M')}L${ps(P(...toW(0.9, 0.842, 0.66)))}" stroke="#ffffff" stroke-width="5" stroke-linecap="round" opacity="0.45"/>`;
  if (opt.dirty) s += dustModel(toW, 'sehir', opt.seed || 5, base) + wheelMud(toW, F, 'sehir', base);
  return { svg: s, toW, F, Wd, bodyHull: body.hull, cabHull: cab.hull, shadowHull: sh, length: 2.84, width: 1.68, height: 1.56 };
}

// ---------------------------------------------------------------- service van
const SERVIS = {
  L2: 1.8, W2: 0.9,
  body: roundPoly([[-1.8, 0.24], [1.8, 0.24], [1.86, 0.62], [1.62, 0.98], [-1.8, 0.98]], 0.14, 4),
  box: roundPoly([[-1.8, 0.94], [1.48, 0.94], [1.06, 1.94], [-1.78, 1.96]], 0.16, 4),
  wheelL: [-1.2, 1.22], wheelR: 0.34,
};
// Köpük bubble mark on the van's cargo side, drawn IN that side's plane (forward axis F along the body, z up):
// upright, and it follows the face's diagonal perspective in every direction. Offsets are in logo pixels
// (x: towards screen-right along the body, y: down), 1 logo px = 1/80 m; each bubble has an ink rim.
const BUBBLES = [[-12, 4, 13], [6, -6, 15], [14, 10, 10], [-2, 14, 10]];
function bubbleLogo(toW, F, l0, w, z0, fill = '#ffffff') {
  const k = 1 / 80, U = [F[0], F[1], 0], V = [0, 0, 1];
  const a = P(...toW(l0, w, z0)), b = P(...toW(l0 + 1, w, z0));
  const sg = b[0] >= a[0] ? 1 : -1;          // body direction that runs towards screen-right
  const disc = (dx, dy, r) => polyS(disc3(toW(l0 + sg * dx * k, w, z0 - dy * k), U, V, r * k, 24));
  return BUBBLES.map(([dx, dy, r]) => `<path d="${disc(dx, dy, r + 3)}" fill="${INK}"/>`).join('') +
    BUBBLES.map(([dx, dy, r]) => `<path d="${disc(dx, dy, r)}" fill="${fill}"/>`).join('');
}
const SERVIS_WIN = [[0.42, 1.08], [1.3, 1.08], [0.98, 1.78], [0.42, 1.78]];
function servis(cx, cy, orient, color, opt = {}) {
  const { F, Wd, toW } = frameOf(cx, cy, orient);
  const base = opt.dirty ? mix(color, '#b8a98d', 0.38) : color;
  let s = '';
  const sh = shadowOf(toW, SERVIS.L2 + 0.04, SERVIS.W2 + 0.02);
  // a taller body throws a slightly longer shadow
  const sh2 = hull(sh.concat(shadowOf((l, w, z) => { const q = toW(l, w, z); return [q[0] + 0.25, q[1] - 0.08, q[2]]; }, SERVIS.L2, SERVIS.W2)));
  if (!opt.noShadow) s += `<path d="${polyS(sh2)}" fill="${INK}" opacity="0.2"/>`;
  s += wheels(toW, F, base, SERVIS.wheelL, 0.9, SERVIS.wheelR, true);
  const body = extrude(SERVIS.body, -0.9, 0.9, toW, F, Wd, base); s += body.svg;
  const box = extrude(SERVIS.box, -0.86, 0.86, toW, F, Wd, base); s += box.svg;
  const side = (pts, w = 0.865) => poly3(pts.map(([l, z]) => toW(l, w, z)));
  // cab door window only; the cargo side has no windows
  s += pane(SERVIS_WIN.map(([l, z]) => toW(l, 0.865, z)), { band: 0.34 });
  // steep windshield
  const ws = (t, w) => { const a = [1.42, 1.06], b = [1.1, 1.84]; return toW(a[0] + (b[0] - a[0]) * t, w, a[1] + (b[1] - a[1]) * t); };
  s += pane([ws(0.06, -0.72), ws(0.06, 0.72), ws(0.94, 0.7), ws(0.94, -0.7)], { band: 0.34 });
  // cab door seam + sliding cargo door seam and its rail
  s += `<path d="M${ps(P(...toW(0.34, 0.866, 0.3)))}L${ps(P(...toW(0.34, 0.866, 1.86)))}M${ps(P(...toW(-0.86, 0.866, 0.3)))}L${ps(P(...toW(-0.86, 0.866, 1.88)))}" fill="none" ${o(2.5)}/>`;
  s += `<path d="M${ps(P(...toW(-1.6, 0.866, 1.3)))}L${ps(P(...toW(0.26, 0.866, 1.3)))}" fill="none" stroke="${mix(base, INK, 0.45)}" stroke-width="4" stroke-linecap="round"/>`;
  // turquoise stripe along the side and the Köpük bubble mark on the cargo panel
  s += `<path d="${side([[-1.8, 0.62], [1.62, 0.62], [1.7, 0.78], [-1.8, 0.78]], 0.905)}" fill="${C.water}" stroke="${INK}" stroke-width="2.5" stroke-linejoin="round"/>`;
  s += bubbleLogo(toW, F, -0.36, 0.868, 1.46, opt.dirty ? '#e9e2d2' : '#ffffff');
  // nose: lamps, grille, bumper
  const nose = (w, z) => toW(1.85, w, z);
  s += `<path d="${poly3([nose(-0.34, 0.34), nose(0.34, 0.34), nose(0.34, 0.5), nose(-0.34, 0.5)])}" fill="${INK}" opacity="0.8"/>`;
  for (const sg of [-1, 1]) s += lampQuad([nose(sg * 0.44, 0.5), nose(sg * 0.8, 0.5), nose(sg * 0.8, 0.7), nose(sg * 0.44, 0.7)], 'head');
  // lamps wrapping onto the near side: headlight at the nose, tall tail light at the back
  s += lampQuad([toW(1.6, 0.906, 0.5), toW(1.84, 0.906, 0.5), toW(1.82, 0.906, 0.68), toW(1.58, 0.906, 0.7)], 'head');
  s += lampQuad([toW(-1.79, 0.906, 0.44), toW(-1.64, 0.906, 0.44), toW(-1.64, 0.906, 0.94), toW(-1.79, 0.906, 0.94)], 'tail');
  // roof rails and amber beacon (highest point 2,15 m)
  for (const w of [-0.6, 0.6]) s += `<path d="M${ps(P(...toW(-1.6, w, 1.96)))}L${ps(P(...toW(-1.6, w, 2.04)))}L${ps(P(...toW(0.9, w, 2.04)))}L${ps(P(...toW(0.9, w, 1.95)))}" fill="none" stroke="${INK}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/><path d="M${ps(P(...toW(-1.6, w, 2.04)))}L${ps(P(...toW(0.9, w, 2.04)))}" fill="none" stroke="#c9cfd8" stroke-width="3" stroke-linecap="round"/>`;
  s += M.box(...(orient === 'x' ? [cx + 0.82, cy - 0.16] : [cx - 0.16, cy + 0.82]), 1.95, 0.32, 0.32, 0.2, '#f08a3c', { lw: 3.5 });
  s += wheels(toW, F, base, SERVIS.wheelL, 0.9, SERVIS.wheelR, false);
  if (opt.dirty) s += dustModel(toW, 'servis', opt.seed || 7, base) + wheelMud(toW, F, 'servis', base);
  return { svg: s, toW, F, Wd, bodyHull: body.hull, cabHull: box.hull, shadowHull: sh2, length: 3.66, width: 1.8, height: 2.15 };
}
function hatch(cx, cy, orient, color, opt = {}) { const c = car(cx, cy, orient, color, opt); return Object.assign(c, { length: 3.48, width: 1.76, height: 1.52 }); }

// mud on the wheels: lower part of each near tyre, a blot on the hub, the very bottom of the far tyres
const WHEEL = { hatch: () => ({ ls: [-1.08, 1.08], r: 0.33, near: 0.9, far: 0.9 }), sehir: () => ({ ls: SEHIR.wheelL, r: SEHIR.wheelR, near: 0.84, far: 0.85 }), servis: () => ({ ls: SERVIS.wheelL, r: SERVIS.wheelR, near: 0.9, far: 0.9 }) };
function arc(toW, F, c, r, a0, a1, n = 18, wob = 0) {
  const pts = []; for (let i = 0; i <= n; i++) { const a = a0 + (a1 - a0) * i / n; const rr = r * (1 + (i > 0 && i < n ? wob * Math.sin(i * 2.7) : 0)); pts.push(P(c[0] + F[0] * Math.cos(a) * rr, c[1] + F[1] * Math.cos(a) * rr, c[2] + Math.sin(a) * rr)); }
  return pts;
}
function wheelMud(toW, F, kind, base) {
  const G = WHEEL[kind](); const col = mix(base, C.dust, 0.65); let s = '';
  for (const l of G.ls) {
    // near tyre: lower ~60 % with a ragged upper edge
    const c = toW(l, G.near + 0.02, G.r);
    const low = arc(toW, F, c, G.r - 0.01, Math.PI - 0.32, 2 * Math.PI + 0.32, 20);
    const top = arc(toW, F, c, (G.r - 0.01) * 0.5, 2 * Math.PI + 0.32, Math.PI - 0.32, 8, 0.35);
    s += `<path d="${polyS(low.concat(top))}" fill="${col}" opacity="0.62"/>`;
    // hub blot
    const hc = toW(l + 0.03, G.near + 0.025, G.r - 0.05);
    s += `<path d="${polyS(arc(toW, F, hc, G.r * 0.26, 0, 2 * Math.PI, 14, 0.18))}" fill="${col}" opacity="0.58"/>`;
    // far tyre: only its very bottom shows under the body
    const fc = toW(l, -G.far, G.r);
    s += `<path d="${polyS(arc(toW, F, fc, G.r - 0.01, 1.5 * Math.PI - 0.75, 1.5 * Math.PI + 0.75, 10))}" fill="${col}" opacity="0.6"/>`;
  }
  return s;
}
// wheel discs for the wash mask (near and far), so water and the dirt wipe also cover the tyres
function wheelMask(toW, F, kind) {
  const G = WHEEL[kind](); let s = '';
  for (const l of G.ls) for (const w of [G.near + 0.02, -G.far]) s += `<path d="${polyS(arc(toW, F, toW(l, w, G.r), G.r + 0.01, 0, 2 * Math.PI, 24))}"/>`;
  return s;
}
module.exports = { bubbleLogo, sehir, servis, hatch, SEHIR, SERVIS, SEHIR_WIN, SERVIS_WIN, roundPoly, dustModel, wheelMud, wheelMask };

// ================================================================ round 1: comparison sheet
if (require.main === module) {
  const out = process.argv[2] || 'arac_modelleri.svg';
  const SW = 1500, SH = 1180;
  const at = (dx, dy, svg) => `<g transform="translate(${dx},${dy})">${svg}</g>`;
  const O = P(0, 0, 0);
  let s = `<rect width="${SW}" height="${SH}" fill="#f4efe3"/>`;
  // row 1: the three models on the lot concrete, same scale as the approved frame (1080x1920 canvas px)
  const strip = (x, y, w, h) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="22" fill="${C.concrete}" stroke="${INK}" stroke-width="4"/>`;
  s += strip(30, 90, 1440, 470);
  const models = [
    ['Hatchback (mevcut)', hatch(0, 0, 'x', '#2f6fe0'), '3,5 × 1,8 m · tavan 1,5 m'],
    ['Şehir otomobili', sehir(0, 0, 'x', '#ef6a4c'), '2,8 × 1,7 m · tavan 1,6 m'],
    ['Servis aracı', servis(0, 0, 'x', '#ece7da'), '3,7 × 1,8 m · tepe lambası 2,15 m'],
  ];
  models.forEach(([name, m, dims], i) => {
    const cx = 270 + i * 480, cy = 400;
    s += at(cx - O[0], cy - O[1], m.svg);
    s += `<text x="${cx}" y="${cy + 120}" class="t" font-size="30" text-anchor="middle" fill="${INK}">${name}</text>`;
    s += `<text x="${cx}" y="${cy + 152}" class="r" font-size="22" text-anchor="middle" fill="${INK}" opacity="0.75">${dims}</text>`;
  });
  s += `<text x="40" y="60" class="t" font-size="34" fill="${INK}">Köpük Mahallesi · araç modelleri — oyundaki boyut (1080×1920 sahne pikseli)</text>`;

  // row 2: the van inside the approved frame's dryer arch and wash bay (same pieces, same world positions)
  const items = M.items, byName = (n) => items.filter(i => i[2] === n).map(i => i[1]).join('');
  const sect = (n) => M.GROUND.match(new RegExp(`<!--${n}-->([\\s\\S]*?)<!--\\/${n}-->`))[1];
  const EY = (M.L.exitY0 + M.L.exitY1) / 2;
  const clip = (id, x, y, w, h) => `<clipPath id="${id}"><rect x="${x}" y="${y}" width="${w}" height="${h}" rx="22"/></clipPath>`;
  let defs = clip('c1', 30, 640, 700, 500) + clip('c2', 770, 640, 700, 500);
  // panel A: dryer arch. Scene region around the arch, shifted into the panel.
  const A = P(11.3, EY, 0), PA = [380, 980];
  const vanA = servis(11.3, EY, 'x', '#ece7da');
  let pa = `<rect x="-2000" y="-2000" width="6000" height="6000" fill="${C.concrete}"/>` + sect('kurutma') + byName('kemer_arka_direk') + vanA.svg + byName('kemer_kiris') + byName('kemer_on_direk');
  s += `<g clip-path="url(#c1)">${at(PA[0] - A[0], PA[1] - A[1], pa)}</g><rect x="30" y="640" width="700" height="500" rx="22" fill="none" stroke="${INK}" stroke-width="4"/>`;
  s += `<rect x="40" y="652" width="250" height="46" rx="23" fill="#fbf4e4" stroke="${INK}" stroke-width="3"/>`;
  s += `<text x="58" y="684" class="t" font-size="26" fill="${INK}">Kurulama kemeri</text>`;
  s += `<rect x="40" y="1084" width="680" height="40" rx="20" fill="#fbf4e4" stroke="${INK}" stroke-width="3"/>`;
  s += `<text x="56" y="1112" class="r" font-size="21" fill="${INK}">kiriş altı 2,45 m · araç 2,15 m — iç genişlik 2,55 m · araç 1,8 m</text>`;
  // panel B: wash bay 1 with the yellow rail, van parked on the pad (sol-aşağı)
  const B = P(4.8, 6.5, 0), PB = [1120, 960];
  const vanB = servis(4.8, 6.5, 'y', '#ece7da');
  let pb = `<rect x="-2000" y="-2000" width="6000" height="6000" fill="${C.concrete}"/>` + sect('alan1') + byName('ray_arka') + vanB.svg + byName('ray_on_direk');
  s += `<g clip-path="url(#c2)">${at(PB[0] - B[0], PB[1] - B[1], pb)}</g><rect x="770" y="640" width="700" height="500" rx="22" fill="none" stroke="${INK}" stroke-width="4"/>`;
  s += `<rect x="780" y="652" width="230" height="46" rx="23" fill="#fbf4e4" stroke="${INK}" stroke-width="3"/>`;
  s += `<text x="798" y="684" class="t" font-size="26" fill="${INK}">1. yıkama alanı</text>`;
  s += `<rect x="780" y="1084" width="680" height="40" rx="20" fill="#fbf4e4" stroke="${INK}" stroke-width="3"/>`;
  s += `<text x="796" y="1112" class="r" font-size="21" fill="${INK}">zemin 4 × 7,2 m · araç 1,8 × 3,7 m — ray kirişi aracın dışında</text>`;
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${SW}" height="${SH}" viewBox="0 0 ${SW} ${SH}"><style>.t{font-family:'Segoe UI Black','Arial Rounded MT Bold','Trebuchet MS',sans-serif;font-weight:900}.r{font-family:'Segoe UI','Trebuchet MS',sans-serif;font-weight:600}</style><defs>${defs}</defs>${s}</svg>`;
  fs.writeFileSync(out, svg);
  console.log('sheet', out);
}
