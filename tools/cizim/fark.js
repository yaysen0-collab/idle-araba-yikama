// compare two 1080x1920 PNGs: stats + a diff picture (differences in red over a faded copy)
const { readPNG } = require('./pngcheck.js');
const fs = require('fs'), zlib = require('zlib');
const [a, b, out] = process.argv.slice(2);
const A = readPNG(a), B = readPNG(b);
if (A.w !== B.w || A.h !== B.h) throw new Error('size differs');
const n = A.w * A.h; let sum = 0, over8 = 0, over32 = 0, maxd = 0;
const raw = Buffer.alloc(A.h * (A.w * 3 + 1));
const boxes = {};
for (let y = 0; y < A.h; y++) for (let x = 0; x < A.w; x++) {
  const i = (y * A.w + x), ia = i * A.bpp, ib = i * B.bpp;
  const d = Math.max(Math.abs(A.px[ia] - B.px[ib]), Math.abs(A.px[ia + 1] - B.px[ib + 1]), Math.abs(A.px[ia + 2] - B.px[ib + 2]));
  sum += d; if (d > 8) over8++; if (d > 32) { over32++; const k = ((y / 120) | 0) + ',' + ((x / 120) | 0); boxes[k] = (boxes[k] || 0) + 1; } if (d > maxd) maxd = d;
  const j = y * (A.w * 3 + 1) + 1 + x * 3; const g = (A.px[ia] + A.px[ia + 1] + A.px[ia + 2]) / 3 * 0.35 + 165;
  if (d > 32) { raw[j] = 230; raw[j + 1] = 30; raw[j + 2] = 30; } else if (d > 8) { raw[j] = 245; raw[j + 1] = 170; raw[j + 2] = 60; } else { raw[j] = raw[j + 1] = raw[j + 2] = g; }
}
console.log(`mean diff ${(sum / n).toFixed(3)} | px >8: ${(100 * over8 / n).toFixed(3)}% | px >32: ${(100 * over32 / n).toFixed(3)}% | max ${maxd}`);
console.log('cells (row,col of 120px) with >32 diffs:', Object.entries(boxes).sort((p, q) => q[1] - p[1]).slice(0, 12).map(([k, v]) => k + ':' + v).join('  '));
if (out) {
  const crcT = []; for (let k = 0; k < 256; k++) { let c = k; for (let j = 0; j < 8; j++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; crcT[k] = c >>> 0; }
  const crc = (buf) => { let c = 0xffffffff; for (const v of buf) c = crcT[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const ch = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc(td)); return Buffer.concat([l, td, c]); };
  const ih = Buffer.alloc(13); ih.writeUInt32BE(A.w, 0); ih.writeUInt32BE(A.h, 4); ih[8] = 8; ih[9] = 2;
  fs.writeFileSync(out, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), ch('IHDR', ih), ch('IDAT', zlib.deflateSync(raw)), ch('IEND', Buffer.alloc(0))]));
}
