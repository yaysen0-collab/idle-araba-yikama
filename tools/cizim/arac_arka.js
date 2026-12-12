'use strict';
// Köpük Mahallesi — the third car direction, "sag_yukari": nose pointing into the street-side wash pocket
// (world −y, up-right on screen), so the camera sees the roof, the right flank and the rear.
// Same bodies, outlines, palette, scale and frames as the approved hatchback and the two new models;
// the front details move to the rear (rear window, tail lights, plate, bumper, van rear doors).
// usage: node arac_arka.js <project-assets-izometrik-dir> <scratch-dir>
// require('./arac_arka.js') gives the drawing functions only (used by arac_detay.js).
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { spawn } = require('child_process');
const { readPNG } = require('./pngcheck.js');
const M = require('./izometrik.js');
const A = require('./arac_modelleri.js');
const { W, H, OX, OY, P, r1, ps, poly3, polyS, INK, C, o, mix, shade, hull, disc3, dust, pane, lampDisc, lampQuad, wheelFace } = M;
const MAIN = require.main === module;
const ASSETS = MAIN && path.resolve(process.argv[2]), TMP = MAIN && path.resolve(process.argv[3]);
const OLCEK = +(process.env.OLCEK || 1);   // pixel density, see asama1_cizim.js
if (MAIN) {
  const OUTDIR = path.join(ASSETS, 'araclar_arka');
  if (fs.existsSync(OUTDIR)) throw new Error('exists: ' + OUTDIR);
  fs.mkdirSync(TMP, { recursive: true });
}
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const YON = 'sag_yukari';

// ---------------------------------------------------------------- geometry shared with the other directions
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
// nose towards world −y; +w is the right flank (world +x), the one the camera sees
const F = [0, -1], Wd = [1, 0];
const toW = (l, w, z) => [w, -l, z];
const shadowOf = (L2, W2, extra = 0) => { const fp = []; for (const [l, w] of [[-L2, -W2], [L2, -W2], [L2, W2], [-L2, W2]]) { const q = toW(l, w, 0); fp.push(P(q[0], q[1])); fp.push(P(q[0] + 0.55 + extra, q[1] - 0.18 - extra * 0.3)); } return hull(fp); };
function wheels(base, ls, side, r, far) {
  let s = '';
  if (far) for (const l of ls) s += `<path d="${polyS(disc3(toW(l, -side, r), [F[0], F[1], 0], [0, 0, 1], r - 0.01))}" fill="${C.tyre}" ${o(3)}/>`;
  else for (const l of ls) {
    s += `<path d="${polyS(disc3(toW(l, side - 0.003, r + 0.03), [F[0], F[1], 0], [0, 0, 1], r + 0.1, 28).filter((_, i) => i <= 14))}" fill="${mix(base, INK, 0.55)}"/>`;
    s += wheelFace(toW(l, side + 0.012, r), F, r - 0.01);
  }
  return s;
}
const quadOn = (a, b, t0, t1, w0, w1) => poly3(quadPts(a, b, t0, t1, w0, w1));
const quadPts = (a, b, t0, t1, w0, w1) => { const at = (t, w) => toW(a[0] + (b[0] - a[0]) * t, w, a[1] + (b[1] - a[1]) * t); return [at(t0, w0), at(t0, w1), at(t1, w1), at(t1, w0)]; };
const rearPts = (l, w0, w1, z0, z1) => [toW(l, w0, z0), toW(l, w1, z0), toW(l, w1, z1), toW(l, w0, z1)];
const sideQ = (l0, l1, w, z0, z1) => [toW(l0, w, z0), toW(l1, w, z0), toW(l1, w, z1), toW(l0, w, z1)];
const rearRect = (l, w0, w1, z0, z1) => poly3([toW(l, w0, z0), toW(l, w1, z0), toW(l, w1, z1), toW(l, w0, z1)]);
const TAIL = '#e2513f';

// ---------------------------------------------------------------- hatchback (approved model)
const HB = { body: M.BODY, cabin: M.CABIN };
function hatch(color, opt = {}) {
  const base = opt.dirty ? mix(color, '#b8a98d', 0.38) : color; let s = '';
  const sh = shadowOf(1.75, 0.9);
  if (!opt.noShadow) s += `<path d="${polyS(sh)}" fill="${INK}" opacity="0.2"/>`;
  s += wheels(base, [-1.08, 1.08], 0.9, 0.33, true).replace(/0\.32/g, '0.32');
  const body = extrude(HB.body, -0.88, 0.88, toW, F, Wd, base); s += body.svg;
  const cab = extrude(HB.cabin, -0.74, 0.74, toW, F, Wd, base); s += cab.svg;
  const sideW = (pts) => pts.map(([l, z]) => toW(l, 0.745, z));
  s += pane(sideW(M.HB_WIN.front)) + pane(sideW(M.HB_WIN.rear), { noGlint: true });
  // rear window on the long sloped hatch, a small roof spoiler and a wiper: reads as a hatchback from behind
  const HA = [-1.14, 1.52], HZ = [-1.52, 0.86];
  s += pane(quadPts(HA, HZ, 0.1, 0.62, -0.6, 0.6), { band: 0.45 });
  const wp = quadPts(HA, HZ, 0.56, 0.3, 0.02, 0.36);
  s += `<path d="M${ps(P(...wp[0]))}L${ps(P(...wp[2]))}" fill="none" ${o(3.5)}/>`;
  s += `<path d="M${ps(P(...toW(-1.1, -0.64, 1.55)))}L${ps(P(...toW(-1.1, 0.64, 1.55)))}" fill="none" stroke="${INK}" stroke-width="9" stroke-linecap="round"/>`;
  s += `<path d="M${ps(P(...toW(-1.1, -0.6, 1.55)))}L${ps(P(...toW(-1.1, 0.6, 1.55)))}" fill="none" stroke="${mix(base, INK, 0.35)}" stroke-width="3.5" stroke-linecap="round"/>`;
  // tail lights, plate and bumper on the rear face; lamps wrapping onto the near side
  for (const sg of [-1, 1]) s += lampQuad(rearPts(-1.735, sg * 0.36, sg * 0.76, 0.46, 0.63), 'tail');
  s += `<path d="${rearRect(-1.735, -0.22, 0.22, 0.34, 0.44)}" fill="#f4ead6" ${o(2)}/>`;
  s += `<path d="${rearRect(-1.72, -0.8, 0.8, 0.25, 0.31)}" fill="${INK}" opacity="0.7"/>`;
  s += lampQuad([toW(1.5, 0.89, 0.47), toW(1.72, 0.89, 0.46), toW(1.7, 0.89, 0.6), toW(1.44, 0.89, 0.62)], 'head');
  s += lampQuad([toW(-1.73, 0.89, 0.54), toW(-1.5, 0.89, 0.55), toW(-1.5, 0.89, 0.7), toW(-1.68, 0.89, 0.7)], 'tail');
  for (const l of [-1.08, 1.08]) {
    s += `<path d="${polyS(disc3(toW(l, 0.885, 0.36), [F[0], F[1], 0], [0, 0, 1], 0.42, 28).filter((_, i) => i <= 14))}" fill="${mix(base, INK, 0.55)}"/>`;
    s += wheelFace(toW(l, 0.9, 0.33), F, 0.32);
  }
  s += `<path d="M${ps(P(...toW(-1.3, 0.886, 0.74)))}L${ps(P(...toW(1.2, 0.886, 0.72)))}" stroke="#ffffff" stroke-width="5" stroke-linecap="round" opacity="0.45"/>`;
  return { svg: s, bodyHull: body.hull, cabHull: cab.hull, shadowHull: sh, L: 3.48 };
}
// light wheel mud on the hatchback's near tyres (same look as its other directions), clipped to the tyre
function hatchMud() {
  const col = mix('#b8a98d', C.dust, 0.65); let defs = '', s = '';
  const arc = (c, r, a0, a1, n, wob = 0) => { const pts = []; for (let i = 0; i <= n; i++) { const a = a0 + (a1 - a0) * i / n; const rr = r * (1 + (i > 0 && i < n ? wob * Math.sin(i * 2.7) : 0)); pts.push(P(c[0] + F[0] * Math.cos(a) * rr, c[1] + F[1] * Math.cos(a) * rr, c[2] + Math.sin(a) * rr)); } return pts; };
  for (const l of [-1.08, 1.08]) {
    const id = 'ty' + (l > 0 ? 'f' : 'r');
    defs += `<clipPath id="${id}"><path d="${polyS(disc3(toW(l, 0.9, 0.33), [F[0], F[1], 0], [0, 0, 1], 0.32))}"/></clipPath>`;
    const c = toW(l, 0.91, 0.33);
    const low = arc(c, 0.36, Math.PI + 0.05, 2 * Math.PI - 0.05, 20);
    const top = arc(c, 0.09, 2 * Math.PI - 0.05, Math.PI + 0.05, 12, 0.08);
    s += `<g clip-path="url(#${id})"><path d="${polyS(low.concat(top))}" fill="${col}"/></g>`;
  }
  return { defs, svg: `<g opacity="0.42">${s}</g>`, mask: `<g fill="#fff">${s.replace(/fill="[^"]*"/g, '')}</g>` };
}

// ---------------------------------------------------------------- city car
function sehir(color, opt = {}) {
  const S = A.SEHIR; const base = color; let s = '';
  const sh = shadowOf(S.L2 + 0.04, S.W2 + 0.04);
  if (!opt.noShadow) s += `<path d="${polyS(sh)}" fill="${INK}" opacity="0.2"/>`;
  s += wheels(base, S.wheelL, 0.85, S.wheelR, true);
  const body = extrude(S.body, -0.84, 0.84, toW, F, Wd, base); s += body.svg;
  const cab = extrude(S.cabin, -0.7, 0.7, toW, F, Wd, base, { top: '#fbf4e4' }); s += cab.svg;
  s += pane(A.SEHIR_WIN.map(([l, z]) => toW(l, 0.705, z)));
  s += pane(quadPts([-0.96, 1.56], [-1.2, 0.8], 0.2, 0.8, -0.5, 0.5), { band: 0.45 });
  for (const w of [-0.5, 0.5]) s += lampDisc(toW(-1.43, w, 0.56), [Wd[0], Wd[1], 0], [0, 0, 1], 0.14, 'tail');
  s += `<path d="${rearRect(-1.43, -0.2, 0.2, 0.34, 0.43)}" fill="#f4ead6" ${o(2)}/>`;
  s += lampDisc(toW(1.24, 0.845, 0.58), [F[0], F[1], 0], [0, 0, 1], 0.085, 'head');
  s += lampDisc(toW(-1.28, 0.845, 0.6), [F[0], F[1], 0], [0, 0, 1], 0.095, 'tail');
  s += wheels(base, S.wheelL, 0.84, S.wheelR, false);
  s += `<path d="M${ps(P(...toW(-1.0, 0.842, 0.68)))}L${ps(P(...toW(0.9, 0.842, 0.66)))}" stroke="#ffffff" stroke-width="5" stroke-linecap="round" opacity="0.45"/>`;
  return { svg: s, bodyHull: body.hull, cabHull: cab.hull, shadowHull: sh, L: 2.84 };
}

// ---------------------------------------------------------------- service van
function servis(color, opt = {}) {
  const S = A.SERVIS; const base = color; let s = '';
  const sh = hull(shadowOf(S.L2 + 0.04, S.W2 + 0.02).concat(shadowOf(S.L2, S.W2, 0.25)));
  if (!opt.noShadow) s += `<path d="${polyS(sh)}" fill="${INK}" opacity="0.2"/>`;
  s += wheels(base, S.wheelL, 0.9, S.wheelR, true);
  const body = extrude(S.body, -0.9, 0.9, toW, F, Wd, base); s += body.svg;
  const box = extrude(S.box, -0.86, 0.86, toW, F, Wd, base); s += box.svg;
  const side = (pts, w = 0.865) => poly3(pts.map(([l, z]) => toW(l, w, z)));
  s += pane(A.SERVIS_WIN.map(([l, z]) => toW(l, 0.865, z)), { band: 0.34 });
  s += `<path d="M${ps(P(...toW(0.34, 0.866, 0.3)))}L${ps(P(...toW(0.34, 0.866, 1.86)))}M${ps(P(...toW(-0.86, 0.866, 0.3)))}L${ps(P(...toW(-0.86, 0.866, 1.88)))}" fill="none" ${o(2.5)}/>`;
  s += `<path d="M${ps(P(...toW(-1.6, 0.866, 1.3)))}L${ps(P(...toW(0.26, 0.866, 1.3)))}" fill="none" stroke="${mix(base, INK, 0.45)}" stroke-width="4" stroke-linecap="round"/>`;
  s += `<path d="${side([[-1.8, 0.62], [1.62, 0.62], [1.7, 0.78], [-1.8, 0.78]], 0.905)}" fill="${C.water}" stroke="${INK}" stroke-width="2.5" stroke-linejoin="round"/>`;
  s += A.bubbleLogo(toW, F, -0.36, 0.868, 1.46);
  // rear: two doors with windows, tall tail lights, bumper
  const R = -1.805;
  s += `<path d="M${ps(P(...toW(R, 0, 0.3)))}L${ps(P(...toW(R, 0, 1.9)))}" fill="none" ${o(2.5)}/>`;
  for (const [w0, w1] of [[0.1, 0.66], [-0.66, -0.1]]) s += pane(rearPts(R, w0, w1, 1.32, 1.78), { band: 0.4 });
  for (const [w0, w1] of [[0.62, 0.82], [-0.82, -0.62]]) s += lampQuad(rearPts(R, w0, w1, 0.44, 0.96), 'tail');
  s += `<path d="${rearRect(R + 0.01, -0.86, 0.86, 0.26, 0.38)}" fill="${INK}" opacity="0.7"/>`;
  s += `<path d="${rearRect(R, -0.22, 0.22, 0.42, 0.52)}" fill="#f4ead6" ${o(2)}/>`;
  for (const w of [-0.6, 0.6]) s += `<path d="M${ps(P(...toW(-1.6, w, 1.96)))}L${ps(P(...toW(-1.6, w, 2.04)))}L${ps(P(...toW(0.9, w, 2.04)))}L${ps(P(...toW(0.9, w, 1.95)))}" fill="none" stroke="${INK}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/><path d="M${ps(P(...toW(-1.6, w, 2.04)))}L${ps(P(...toW(0.9, w, 2.04)))}" fill="none" stroke="#c9cfd8" stroke-width="3" stroke-linecap="round"/>`;
  s += M.box(-0.16, -1.14, 1.95, 0.32, 0.32, 0.2, '#f08a3c', { lw: 3.5 });
  s += lampQuad(sideQ(1.6, 1.84, 0.906, 0.5, 0.7), 'head');
  s += lampQuad(sideQ(-1.79, -1.64, 0.906, 0.44, 0.94), 'tail');
  s += wheels(base, S.wheelL, 0.9, S.wheelR, false);
  return { svg: s, bodyHull: body.hull, cabHull: box.hull, shadowHull: sh, L: 3.66 };
}

// ---------------------------------------------------------------- export
const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
const crc32 = (b) => { let c = 0xffffffff; for (const v of b) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc32(td)); return Buffer.concat([l, td, c]); };
function writePNG(file, w, h, rgba) {
  const raw = Buffer.alloc(h * (w * 4 + 1)); for (let y = 0; y < h; y++) rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = 6;
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
}
const render = (svg, png) => new Promise((res) => { const p = spawn(CHROME, ['--headless=new', '--disable-gpu', '--hide-scrollbars', `--force-device-scale-factor=${OLCEK}`, `--window-size=${W},${H}`, '--virtual-time-budget=3000', '--default-background-color=00000000', `--screenshot=${png}`, 'file:///' + svg.replace(/\\/g, '/')], { stdio: 'ignore' }); p.on('exit', res); });

const MODELS = {
  hatchback: { fn: hatch, frame: [480, 340], ref: [240, 215], colors: { mavi: '#2f6fe0', turuncu: '#f6a12e', mercan: '#ef6a4c', yesil: '#55bf9c', mor: '#9b7fd1' }, prefix: 'araba' },
  sehir_otomobili: { fn: sehir, frame: [560, 420], ref: [260, 290], colors: { mercan: '#ef6a4c', mavi: '#2f6fe0', turuncu: '#f6a12e', yesil: '#55bf9c', mor: '#9b7fd1' }, prefix: 'sehir_otomobili' },
  servis_araci: { fn: servis, frame: [560, 420], ref: [260, 290], colors: { krem: '#ece7da', mavi: '#2f6fe0', yesil: '#55bf9c' }, prefix: 'servis_araci' },
};
module.exports = { hatch, sehir, servis, F, Wd, toW, MODELS };
if (MAIN) (async () => {
  const jobs = []; const meta = {};
  const job = (file, body, frame, ref, defs = '') => { const base = path.join(TMP, 'r' + jobs.length); fs.writeFileSync(base + '.svg', `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}"><defs>${defs}</defs>${body}</svg>`); jobs.push({ file, svg: base + '.svg', png: base + '.png', frame, ref }); };
  for (const [name, m] of Object.entries(MODELS)) {
    const ref = m.fn('#888888', { noShadow: true });
    const dir = `araclar_arka/${name}/`;
    const files = { temiz: {} };
    for (const [renk, hex] of Object.entries(m.colors)) { const f = `${dir}${m.prefix}_temiz_${renk}_${YON}.png`; job(f, m.fn(hex, { noShadow: true }).svg, m.frame, m.ref); files.temiz[renk] = f; }
    const sil = `<path d="${polyS(ref.bodyHull)}"/><path d="${polyS(ref.cabHull)}"/>`;
    files.golge = `${dir}${m.prefix}_golge_${YON}.png`; job(files.golge, `<path d="${polyS(ref.shadowHull)}" fill="${INK}" opacity="0.2"/>`, m.frame, m.ref);
    files.kir = `${dir}${m.prefix}_kir_${YON}.png`; files.maske = `${dir}${m.prefix}_yikama_maskesi_${YON}.png`;
    if (name === 'hatchback') {
      const mud = hatchMud();
      job(files.kir, `<g fill="#b8a98d" opacity="0.42">${sil}</g>` + dust(toW, 21, '#b8a98d') + mud.svg, m.frame, m.ref, mud.defs);
      job(files.maske, `<g fill="#ffffff">${sil}</g>` + mud.mask, m.frame, m.ref, mud.defs);
    } else {
      const kind = name === 'servis_araci' ? 'servis' : 'sehir';
      job(files.kir, `<g fill="#b8a98d" opacity="0.42">${sil}</g>` + A.dustModel(toW, kind, kind === 'servis' ? 7 : 5, '#b8a98d') + A.wheelMud(toW, F, kind, '#b8a98d'), m.frame, m.ref);
      job(files.maske, `<g fill="#ffffff">${sil}${A.wheelMask(toW, F, kind)}</g>`, m.frame, m.ref);
    }
    const fr = [OX - m.ref[0], OY - m.ref[1]];
    meta[name] = { files, frame: m.frame, ref: m.ref, nose: [r1(P(...toW(ref.L / 2, 0, 0))[0] - fr[0]), r1(P(...toW(ref.L / 2, 0, 0))[1] - fr[1])], rear: [r1(P(...toW(-ref.L / 2, 0, 0))[0] - fr[0]), r1(P(...toW(-ref.L / 2, 0, 0))[1] - fr[1])] };
  }
  let i = 0; await Promise.all(Array.from({ length: 3 }, async () => { while (i < jobs.length) { const j = jobs[i++]; await render(j.svg, j.png); } }));
  for (let t = 0; t < 3; t++) for (const j of jobs) if (!fs.existsSync(j.png)) await render(j.svg, j.png);
  const alpha = {};
  for (const j of jobs) {
    const img = readPNG(j.png); const IW = img.w, IH = img.h;
    // at OLCEK != 1 the frame grows by OLCEK (one pixel of slack); refHi is the reference point inside it
    const fx = Math.floor((OX - j.ref[0]) * OLCEK), fy = Math.floor((OY - j.ref[1]) * OLCEK);
    const fw = OLCEK === 1 ? j.frame[0] : Math.ceil(j.frame[0] * OLCEK) + 1, fh = OLCEK === 1 ? j.frame[1] : Math.ceil(j.frame[1] * OLCEK) + 1;
    j.refHi = [+(OX * OLCEK - fx).toFixed(2), +(OY * OLCEK - fy).toFixed(2)]; j.size = [fw, fh];
    const out = Buffer.alloc(fw * fh * 4); let spill = 0;
    for (let y = 0; y < IH; y++) for (let x = 0; x < IW; x++) { const k = (y * IW + x) * 4; if (img.px[k + 3] <= 2) continue; const ax = x - fx, ay = y - fy; if (ax < 0 || ay < 0 || ax >= fw || ay >= fh) { spill++; continue; } img.px.copy(out, (ay * fw + ax) * 4, k, k + 4); }
    if (spill) throw new Error(j.file + ' spills ' + spill);
    writePNG(path.join(ASSETS, j.file), fw, fh, out); alpha[j.file] = { px: out, w: fw, h: fh };
  }
  if (OLCEK !== 1) {
    const O = { olcek: OLCEK, parcalar: Object.fromEntries(jobs.map(j => [j.file, { boyut: j.size, referans: j.refHi }])) };
    fs.writeFileSync(path.join(ASSETS, 'olcek.json'), JSON.stringify(O, null, 2));
    console.log('olcek', OLCEK, 'layers', jobs.length);
    return;
  }
  // sweep range per model, and add the direction to arac_modelleri.json
  const J = JSON.parse(fs.readFileSync(path.join(ASSETS, 'arac_modelleri.json'), 'utf8'));
  for (const [name, m] of Object.entries(meta)) {
    const ax = [m.rear[0] - m.nose[0], m.rear[1] - m.nose[1]], L2 = ax[0] * ax[0] + ax[1] * ax[1];
    let tmin = 1e9, tmax = -1e9;
    for (const f of [m.files.kir, m.files.maske]) { const a = alpha[f]; for (let y = 0; y < a.h; y++) for (let x = 0; x < a.w; x++) { if (a.px[(y * a.w + x) * 4 + 3] < 8) continue; const t = ((x + 0.5 - m.nose[0]) * ax[0] + (y + 0.5 - m.nose[1]) * ax[1]) / L2; tmin = Math.min(tmin, t); tmax = Math.max(tmax, t); } }
    const res = (f) => 'res://assets/izometrik/' + f;
    J.modeller[name].yonler[YON] = {
      temiz: Object.fromEntries(Object.entries(m.files.temiz).map(([k, f]) => [k, res(f)])), golge: res(m.files.golge), kir: res(m.files.kir), maske: res(m.files.maske),
      supurme: { origin: m.nose, axis: ax, t_min: +tmin.toFixed(4), t_max: +tmax.toFixed(4) },
    };
    console.log(name, 't', tmin.toFixed(3), tmax.toFixed(3));
  }
  J.not += ' sag_yukari: cebe burnu dönük yön (arac_arka.js), dosya yolları tam res:// yolu.';
  fs.writeFileSync(path.join(ASSETS, 'arac_modelleri.json'), JSON.stringify(J, null, 2));
  console.log('files', jobs.length);
})();
