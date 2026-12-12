'use strict';
// Köpük Mahallesi — vehicle detail round: every layer of the three models in all three directions from ONE geometry.
// Clean body per colour, shadow, dirt (dust + wheel mud) and wash mask are drawn from the same hulls and wheel discs,
// so they stay aligned. The frames, reference points and file names are the ones in assets/izometrik/arac_modelleri.json;
// the wash-sweep ranges (t_min / t_max) are measured again and written into a new copy of that file.
// Details (izometrik.js DET): bigger lamps with a white core, lamps wrapping onto the near side, two-tone glass with
// glints and a crisp frame, wheels with a rim ring and hub cap; the hatchback's cabin slopes almost to its tail.
// usage: node arac_detay.js <out-dir (empty)> <scratch-dir> [assets/izometrik dir] [--model=<name>]
// --model limits the run to one model (e.g. servis_araci); the other models are left out of the output.
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { spawn } = require('child_process');
const { readPNG } = require('./pngcheck.js');
const M = require('./izometrik.js');
const A = require('./arac_modelleri.js');
const R = require('./arac_arka.js');
const { W, H, OX, OY, polyS, INK } = M;

const ARGS = process.argv.slice(2).filter(a => !a.startsWith('--'));
const ONLY = (process.argv.find(a => a.startsWith('--model=')) || '').slice(8);
const OUT = path.resolve(ARGS[0]), TMP = path.resolve(ARGS[1]);
const ASSETS = path.resolve(ARGS[2] || path.join(__dirname, '..', '..', 'assets', 'izometrik'));
if (fs.existsSync(OUT) && fs.readdirSync(OUT).length) throw new Error('target exists and is not empty: ' + OUT);
fs.mkdirSync(TMP, { recursive: true });
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const J = JSON.parse(fs.readFileSync(path.join(ASSETS, 'arac_modelleri.json'), 'utf8'));

// ---------------------------------------------------------------- PNG helpers
const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
const crc32 = (b) => { let c = 0xffffffff; for (const v of b) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc32(td)); return Buffer.concat([l, td, c]); };
function writePNG(file, w, h, rgba) {
  const raw = Buffer.alloc(h * (w * 4 + 1)); for (let y = 0; y < h; y++) rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = 6;
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
}
const render = (svg, png) => new Promise((res) => { const p = spawn(CHROME, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1', `--window-size=${W},${H}`, '--virtual-time-budget=3000', '--default-background-color=00000000', `--screenshot=${png}`, 'file:///' + svg.replace(/\\/g, '/')], { stdio: 'ignore' }); p.on('exit', () => res()); });

// ---------------------------------------------------------------- models and directions
const COLORS = { mavi: '#2f6fe0', turuncu: '#f6a12e', mercan: '#ef6a4c', yesil: '#55bf9c', mor: '#9b7fd1', krem: '#ece7da' };
const ORI = { sag_asagi: 'x', sol_asagi: 'y' };
// draw(model, yon, hex) -> { svg, bodyHull, cabHull, shadowHull, toW, F }
function draw(model, yon, hex) {
  if (yon === 'sag_yukari') {
    const fn = { hatchback: R.hatch, sehir_otomobili: R.sehir, servis_araci: R.servis }[model];
    return Object.assign(fn(hex, { noShadow: true }), { toW: R.toW, F: R.F });
  }
  const fn = { hatchback: M.car, sehir_otomobili: A.sehir, servis_araci: A.servis }[model];
  return fn(0, 0, ORI[yon], hex, { noShadow: true });
}
const KIND = { hatchback: 'hatch', sehir_otomobili: 'sehir', servis_araci: 'servis' };
function dirtBody(model, g) {
  const sil = `<path d="${polyS(g.bodyHull)}"/><path d="${polyS(g.cabHull)}"/>`;
  const kind = KIND[model];
  const dustSvg = kind === 'hatch' ? M.dust(g.toW, 21, '#b8a98d') : A.dustModel(g.toW, kind, kind === 'servis' ? 7 : 5, '#b8a98d');
  // the hatchback's wheel mud stays lighter, as before
  const mud = kind === 'hatch' ? `<g opacity="0.68">${A.wheelMud(g.toW, g.F, kind, '#b8a98d')}</g>` : A.wheelMud(g.toW, g.F, kind, '#b8a98d');
  return `<g fill="#b8a98d" opacity="0.42">${sil}</g>` + dustSvg + mud;
}
const maskBody = (model, g) => `<g fill="#ffffff"><path d="${polyS(g.bodyHull)}"/><path d="${polyS(g.cabHull)}"/>${A.wheelMask(g.toW, g.F, KIND[model])}</g>`;

const rel = (klasor, f) => (f.startsWith('res://') ? f : klasor + f).replace('res://assets/izometrik/', '');
const jobs = [];
const job = (file, body, frame, ref) => { const base = path.join(TMP, 'd' + String(jobs.length).padStart(3, '0')); fs.writeFileSync(base + '.svg', `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">${body}</svg>`); jobs.push({ file, svg: base + '.svg', png: base + '.png', frame, ref }); };
const MODELLER = Object.entries(J.modeller).filter(([n]) => !ONLY || n === ONLY);
if (!MODELLER.length) throw new Error('no such model: ' + ONLY);
for (const [model, m] of MODELLER) for (const [yon, y] of Object.entries(m.yonler)) {
  const ref = draw(model, yon, '#888888');
  for (const [renk, f] of Object.entries(y.temiz)) job(rel(m.klasor, f), draw(model, yon, COLORS[renk]).svg, m.cerceve, m.referans);
  job(rel(m.klasor, y.golge), `<path d="${polyS(ref.shadowHull)}" fill="${INK}" opacity="0.2"/>`, m.cerceve, m.referans);
  job(rel(m.klasor, y.kir), dirtBody(model, ref), m.cerceve, m.referans);
  job(rel(m.klasor, y.maske), maskBody(model, ref), m.cerceve, m.referans);
}

(async () => {
  for (const j of jobs) if (fs.existsSync(j.png)) fs.unlinkSync(j.png);
  let i = 0; await Promise.all(Array.from({ length: 4 }, async () => { while (i < jobs.length) { const j = jobs[i++]; await render(j.svg, j.png); } }));
  for (let t = 0; t < 4; t++) for (const j of jobs) if (!fs.existsSync(j.png)) await render(j.svg, j.png);
  const alpha = {};
  for (const j of jobs) {
    const img = readPNG(j.png); if (img.w !== W || img.h !== H || img.bpp !== 4) throw new Error(j.file + ' render ' + img.w + 'x' + img.h);
    const [fw, fh] = j.frame, fx = OX - j.ref[0], fy = OY - j.ref[1];
    const out = Buffer.alloc(fw * fh * 4); let spill = 0;
    for (let y = 0; y < img.h; y++) for (let x = 0; x < img.w; x++) { const k = (y * img.w + x) * 4; if (img.px[k + 3] <= 2) continue; const ax = x - fx, ay = y - fy; if (ax < 0 || ay < 0 || ax >= fw || ay >= fh) { spill++; continue; } img.px.copy(out, (ay * fw + ax) * 4, k, k + 4); }
    if (spill) throw new Error(j.file + ' spills out of the frame: ' + spill + ' px');
    writePNG(path.join(OUT, j.file), fw, fh, out); alpha[j.file] = { px: out, w: fw, h: fh };
  }
  // checks and sweep ranges per model and direction
  const report = [];
  for (const [model, m] of MODELLER) for (const [yon, y] of Object.entries(m.yonler)) {
    const mask = alpha[rel(m.klasor, y.maske)].px, kir = alpha[rel(m.klasor, y.kir)].px;
    let kirOut = 0, kirAll = 0, cleanWorst = 0;
    for (let i = 3; i < mask.length; i += 4) if (kir[i] > 8) { kirAll++; if (mask[i] < 128) kirOut++; }
    for (const f of Object.values(y.temiz)) {
      const c = alpha[rel(m.klasor, f)].px; let n = 0, out = 0;
      for (let i = 3; i < mask.length; i += 4) if (c[i] > 128) { n++; if (mask[i] < 128) out++; }
      cleanWorst = Math.max(cleanWorst, out / n);
    }
    const s = y.supurme, ax = s.axis, L2 = ax[0] * ax[0] + ax[1] * ax[1]; let tmin = 1e9, tmax = -1e9;
    for (const f of [y.maske, y.kir]) { const a = alpha[rel(m.klasor, f)]; for (let yy = 0; yy < a.h; yy++) for (let x = 0; x < a.w; x++) { if (a.px[(yy * a.w + x) * 4 + 3] < 8) continue; const t = ((x + 0.5 - s.origin[0]) * ax[0] + (yy + 0.5 - s.origin[1]) * ax[1]) / L2; tmin = Math.min(tmin, t); tmax = Math.max(tmax, t); } }
    report.push(`${model} ${yon}: dirt outside mask ${kirOut}/${kirAll} px · clean outside mask ≤ ${(100 * cleanWorst).toFixed(1)}% (outline) · t ${s.t_min}..${s.t_max} → ${tmin.toFixed(4)}..${tmax.toFixed(4)}`);
    if (kirOut > kirAll * 0.015) { console.log(report.join('\n')); throw new Error(model + ' ' + yon + ': dirt outside the mask'); }
    s.t_min = +tmin.toFixed(4); s.t_max = +tmax.toFixed(4);
  }
  J.not += ' Araç detayları ve bütün katmanlar arac_detay.js ile tek geometriden yeniden üretildi.';
  fs.writeFileSync(path.join(OUT, 'arac_modelleri.json'), JSON.stringify(J, null, 2));
  console.log(report.join('\n'));
  console.log('files', jobs.length);
})();
