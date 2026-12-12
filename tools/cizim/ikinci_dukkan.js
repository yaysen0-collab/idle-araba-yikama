'use strict';
// Map marker for the (not yet open) second shop: the existing İlk Dükkân building, cut out of the İlk Dükkân
// wide background along its outline and scaled down, so the marker uses the neighbourhood's own drawing.
// usage: node ikinci_dukkan.js <out.png> [scale]
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { readPNG } = require('./pngcheck.js');

const OUT = path.resolve(process.argv[2]);
const SCALE = +(process.argv[3] || 0.38);
if (fs.existsSync(OUT)) throw new Error('exists: ' + OUT);
const SRC = path.join(__dirname, '..', '..', 'assets', 'asama3', 'arka_plan_genis.png');
// building outline in the source image (px): left wall, sign, roof back edge, right wall, front wall foot
const POLY = [[916, 1380], [916, 1128], [966, 1086], [1093, 1042], [1548, 1273], [1548, 1517], [1373, 1602]];

const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
const crc32 = (b) => { let c = 0xffffffff; for (const v of b) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc32(td)); return Buffer.concat([l, td, c]); };
function writePNG(file, w, h, rgba) {
  const raw = Buffer.alloc(h * (w * 4 + 1)); for (let y = 0; y < h; y++) rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = 6;
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
}
const inside = (x, y) => { let c = false; for (let i = 0, j = POLY.length - 1; i < POLY.length; j = i++) { const [xi, yi] = POLY[i], [xj, yj] = POLY[j]; if ((yi > y) !== (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) c = !c; } return c; };

const img = readPNG(SRC);
const bpp = img.bpp;
const x0 = Math.min(...POLY.map(p => p[0])), y0 = Math.min(...POLY.map(p => p[1]));
const x1 = Math.max(...POLY.map(p => p[0])), y1 = Math.max(...POLY.map(p => p[1]));
const W = Math.ceil((x1 - x0) * SCALE), H = Math.ceil((y1 - y0) * SCALE);
const out = Buffer.alloc(W * H * 4);
// area average with 4x4 supersampling per source pixel edge (premultiplied), antialiased cut edge
const SS = 4;
for (let oy = 0; oy < H; oy++) for (let ox = 0; ox < W; ox++) {
  let r = 0, g = 0, b = 0, a = 0, n = 0;
  for (let sy = 0; sy < SS; sy++) for (let sx = 0; sx < SS; sx++) {
    const fx = x0 + (ox + (sx + 0.5) / SS) / SCALE, fy = y0 + (oy + (sy + 0.5) / SS) / SCALE; n++;
    if (!inside(fx, fy)) continue;
    const ix = Math.min(img.w - 1, Math.floor(fx)), iy = Math.min(img.h - 1, Math.floor(fy)), k = (iy * img.w + ix) * bpp;
    const al = bpp === 4 ? img.px[k + 3] / 255 : 1;
    r += img.px[k] * al; g += img.px[k + 1] * al; b += img.px[k + 2] * al; a += al;
  }
  const o = (oy * W + ox) * 4;
  if (a > 0) { out[o] = Math.round(r / a); out[o + 1] = Math.round(g / a); out[o + 2] = Math.round(b / a); }
  out[o + 3] = Math.round(255 * a / n);
}
writePNG(OUT, W, H, out);
console.log('ikinci_dukkan', W + 'x' + H, 'scale', SCALE);
