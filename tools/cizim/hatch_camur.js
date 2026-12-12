'use strict';
// Light wheel mud for the approved hatchback (both directions). Only the dirt layer and the wash mask change.
// 1. re-render the current dirt / mask from the same source and prove they match the exported files pixel for pixel
// 2. draw the mud alone, keep it only where the clean render shows tyre or hub pixels (never on the body)
// 3. dirt = old dirt + mud (alpha over); mask = old mask + the mud-covered wheel area
// usage: node hatch_camur.js <araclar-dir> <scratch-dir>
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { spawn } = require('child_process');
const { readPNG } = require('./pngcheck.js');
const M = require('./izometrik.js');
const { W, H, OX, OY, P, polyS, INK, C, mix, car, dust } = M;

const DIR = path.resolve(process.argv[2]), TMP = path.resolve(process.argv[3]);
// the exported layers as they were before this change (a backup), used to prove the re-render matches them
const BEFORE = path.resolve(process.argv[4] || process.argv[2]);
fs.mkdirSync(TMP, { recursive: true });
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const FR = { x0: OX - 240, y0: OY - 215, w: 480, h: 340 };
const MUD_OP = 0.42;                                  // "hafif": lighter than the new models' 0.6

const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
const crc32 = (b) => { let c = 0xffffffff; for (const v of b) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc32(td)); return Buffer.concat([l, td, c]); };
function writePNG(file, w, h, rgba) {
  const raw = Buffer.alloc(h * (w * 4 + 1)); for (let y = 0; y < h; y++) rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = 6;
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
}
const rgbaOf = (img) => { if (img.bpp === 4) return img.px; const o = Buffer.alloc(img.w * img.h * 4); for (let i = 0; i < img.w * img.h; i++) { img.px.copy(o, i * 4, i * 3, i * 3 + 3); o[i * 4 + 3] = 255; } return o; };
function cropFrame(img) { const src = rgbaOf(img), out = Buffer.alloc(FR.w * FR.h * 4); for (let y = 0; y < FR.h; y++) src.copy(out, y * FR.w * 4, ((y + FR.y0) * img.w + FR.x0) * 4, ((y + FR.y0) * img.w + FR.x0 + FR.w) * 4); return out; }
const render = (svg, png) => new Promise((res) => { const p = spawn(CHROME, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1', `--window-size=${W},${H}`, '--virtual-time-budget=3000', '--default-background-color=00000000', `--screenshot=${png}`, 'file:///' + svg.replace(/\\/g, '/')], { stdio: 'ignore' }); p.on('exit', res); });
async function frameOf(name, body) {
  const svg = path.join(TMP, name + '.svg'), png = path.join(TMP, name + '.png');
  fs.writeFileSync(svg, `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">${body}</svg>`);
  for (let t = 0; t < 4 && !fs.existsSync(png); t++) await render(svg, png);
  return cropFrame(readPNG(png));
}

// mud polygons in the hatchback's wheel geometry (wheels at l = ±1.08, centre z = 0.33, tyre r = 0.32, near side w = 0.9)
function arc(F, c, r, a0, a1, n = 18, wob = 0) {
  const pts = []; for (let i = 0; i <= n; i++) { const a = a0 + (a1 - a0) * i / n; const rr = r * (1 + (i > 0 && i < n ? wob * Math.sin(i * 2.7) : 0)); pts.push(P(c[0] + F[0] * Math.cos(a) * rr, c[1] + F[1] * Math.cos(a) * rr, c[2] + Math.sin(a) * rr)); }
  return pts;
}
// near wheels: clipped to the exact tyre disc the clean layer draws (nothing covers it, so no colour test needed)
const tyre = (ref, l) => polyS(M.disc3(ref.toW(l, 0.9, 0.33), [ref.F[0], ref.F[1], 0], [0, 0, 1], 0.32));
function hatchMud(ref, part) {
  const col = mix('#b8a98d', C.dust, 0.65); const F = ref.F; let s = '', defs = '';
  for (const l of [-1.08, 1.08]) {
    if (part === 'near') {
      const id = 't' + (l > 0 ? 'f' : 'r');
      defs += `<clipPath id="${id}"><path d="${tyre(ref, l)}"/></clipPath>`;
      const c = ref.toW(l, 0.91, 0.33);
      const low = arc(F, c, 0.36, Math.PI + 0.05, 2 * Math.PI - 0.05, 20);
      const top = arc(F, c, 0.09, 2 * Math.PI - 0.05, Math.PI + 0.05, 12, 0.08);   // inner edge inside the hub: no bare tyre ring between hub and mud
      s += `<g clip-path="url(#${id})"><path d="${polyS(low.concat(top))}" fill="${col}"/><path d="${polyS(arc(F, ref.toW(l + 0.02, 0.91, 0.28), 0.075, 0, 2 * Math.PI, 16, 0.12).slice(0, 16))}" fill="${col}"/></g>`;
    } else s += `<path d="${polyS(arc(F, ref.toW(l, -0.9, 0.33), 0.31, 1.5 * Math.PI - 0.7, 1.5 * Math.PI + 0.7, 10))}" fill="${col}"/>`;
  }
  return `<defs>${defs}</defs><g opacity="${MUD_OP}">${s}</g>`;
}
const isWheelPx = (r, g, b) => {          // tyre #2a2d3a, hub #c9cfd8, outline ink #1f2440 (and their blends)
  const near = (q, t) => Math.abs(r - q[0]) + Math.abs(g - q[1]) + Math.abs(b - q[2]) < t;
  return near([42, 45, 58], 60) || near([201, 207, 216], 60) || near([31, 36, 64], 50);
};
const same = (a, b) => { let n = 0; for (let i = 0; i < a.length; i++) if (Math.abs(a[i] - b[i]) > 1) n++; return n; };

(async () => {
  const report = [];
  for (const [yon, ori] of [['sag_asagi', 'x'], ['sol_asagi', 'y']]) {
    const ref = car(0, 0, ori, '#888888', { noShadow: true });
    const sil = `<path d="${polyS(ref.bodyHull)}"/><path d="${polyS(ref.cabHull)}"/>`;
    const kirOld = await frameOf('kir_' + yon, `<g fill="#b8a98d" opacity="0.42">${sil}</g>` + dust(ref.toW, 21, '#b8a98d'));
    const maskOld = await frameOf('maske_' + yon, `<g fill="#ffffff">${sil}</g>`);
    const mud = await frameOf('camur_on_' + yon, hatchMud(ref, 'near'));
    const far = await frameOf('camur_arka_' + yon, hatchMud(ref, 'far'));
    const discs = await frameOf('teker_' + yon, `<g fill="#fff"><path d="${tyre(ref, -1.08)}"/><path d="${tyre(ref, 1.08)}"/></g>`);
    const fileKir = path.join(DIR, `araba_kir_${yon}.png`), fileMask = path.join(DIR, `araba_yikama_maskesi_${yon}.png`);
    const exKir = rgbaOf(readPNG(path.join(BEFORE, path.basename(fileKir)))), exMask = rgbaOf(readPNG(path.join(BEFORE, path.basename(fileMask))));
    const d1 = same(kirOld, exKir), d2 = same(maskOld, exMask);
    if (d1 || d2) throw new Error(`${yon}: re-render differs from the exported layer (dirt ${d1}, mask ${d2} channel values): stopping`);
    const clean = rgbaOf(readPNG(path.join(DIR, `araba_temiz_mavi_${yon}.png`)));
    // far wheels: keep mud only where the clean layer shows tyre pixels (the body covers the rest); merge into the near mud
    let kept = 0, dropped = 0; const onWheel = new Uint8Array(mud.length / 4);
    for (let i = 0; i < mud.length; i += 4) {
      if (discs[i + 3] > 0) onWheel[i / 4] = 1;
      if (mud[i + 3]) kept++;
      if (!far[i + 3]) continue;
      if (clean[i + 3] > 200 && isWheelPx(clean[i], clean[i + 1], clean[i + 2])) { onWheel[i / 4] = 1; kept++; const ma = far[i + 3] / 255, ba = mud[i + 3] / 255, oa = ma + ba * (1 - ma); for (let k = 0; k < 3; k++) mud[i + k] = Math.round((far[i + k] * ma + mud[i + k] * ba * (1 - ma)) / oa); mud[i + 3] = Math.round(oa * 255); }
      else dropped++;
    }
    // dirt = old dirt + mud (alpha over), mask = old mask + mud area
    const kirNew = Buffer.from(kirOld), maskNew = Buffer.from(maskOld);
    let added = 0;
    for (let i = 0; i < mud.length; i += 4) {
      const ma = mud[i + 3] / 255; if (!ma) continue;
      const ba = kirNew[i + 3] / 255, oa = ma + ba * (1 - ma);
      for (let k = 0; k < 3; k++) kirNew[i + k] = Math.round((mud[i + k] * ma + kirNew[i + k] * ba * (1 - ma)) / oa);
      kirNew[i + 3] = Math.round(oa * 255);
      const want = Math.min(255, Math.round(mud[i + 3] / MUD_OP * 2.5));   // soft mud edges still count as covered
      if (want > maskNew[i + 3]) { if (maskNew[i + 3] < 128 && want >= 128) added++; maskNew[i] = maskNew[i + 1] = maskNew[i + 2] = 255; maskNew[i + 3] = want; }
    }
    writePNG(fileKir, FR.w, FR.h, kirNew); writePNG(fileMask, FR.w, FR.h, maskNew);
    // checks: dirt only grew on wheel pixels, every dirt pixel sits inside the mask
    let grewOff = 0, dirtOut = 0, dirtAll = 0;
    for (let i = 0; i < kirNew.length; i += 4) {
      if (kirNew[i + 3] !== kirOld[i + 3] && !onWheel[i / 4]) grewOff++;
      if (kirNew[i + 3] > 8) { dirtAll++; if (maskNew[i + 3] < 128) dirtOut++; }
    }
    report.push(`${yon}: re-render identical to exported dirt+mask · mud on ${kept} wheel px (${dropped} px off-wheel dropped) · mask +${added} px · dirt changed off wheels: ${grewOff} px · dirt outside mask ${dirtOut}/${dirtAll} px`);
  }
  console.log(report.join('\n'));
})();
