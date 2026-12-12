'use strict';
// Foam stamps (kopuk_1..6) and the water drop (su_damlasi), exactly as onayli_katmanlar.js draws them
// (same seeds, same foamCluster), without the rest of that script. OLCEK = pixel density (1.5 for the
// sharper test); at 1 the output matches assets/izometrik/sahne/kopuk and su byte for byte.
// usage: node kopuk_su.js <out-dir> <scratch-dir>      (writes kopuk/kopuk_N.png, su/su_damlasi.png, olcek.json)
const fs = require('fs'), path = require('path'), zlib = require('zlib'), { spawn } = require('child_process');
const { readPNG } = require('./pngcheck.js');
const M = require('./izometrik.js');
const { W, H, C, o, foamCluster, seed, rnd } = M;
const OUT = path.resolve(process.argv[2]), TMP = path.resolve(process.argv[3]);
const OLCEK = +(process.env.OLCEK || 1);
if (fs.existsSync(OUT) && fs.readdirSync(OUT).length) throw new Error('target exists: ' + OUT);
fs.mkdirSync(TMP, { recursive: true });
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';

const CX = 540, CY = 960;
const cluster = (n, rx, ry, rmin, rmax, sd) => { seed(sd); const cs = []; for (let i = 0; i < n; i++) { const a = rnd(0, Math.PI * 2), r = Math.sqrt(rnd()); cs.push([CX + Math.cos(a) * rx * r, CY + Math.sin(a) * ry * r, rnd(rmin, rmax)]); } cs.sort((p, q) => p[1] - q[1]); return cs; };
const FOAM = { kopuk_1: cluster(3, 14, 10, 12, 17, 3), kopuk_2: cluster(5, 24, 16, 13, 20, 5), kopuk_3: cluster(8, 38, 24, 15, 24, 7), kopuk_4: cluster(12, 56, 32, 16, 27, 9), kopuk_5: cluster(7, 46, 14, 11, 17, 11), kopuk_6: cluster(10, 30, 40, 14, 22, 13) };
const pieces = Object.entries(FOAM).map(([n, cs]) => ({ file: `kopuk/${n}.png`, body: foamCluster(cs) }));
pieces.push({ file: 'su/su_damlasi.png', body: `<path d="M${CX},${CY - 16}q10,16 0,26q-10,-10 0,-26Z" fill="${C.waterLight}" ${o(2.5)}/>` });

const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
const crc32 = (b) => { let c = 0xffffffff; for (const v of b) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc32(td)); return Buffer.concat([l, td, c]); };
function writePNG(file, w, h, rgba) {
  const raw = Buffer.alloc(h * (w * 4 + 1)); for (let y = 0; y < h; y++) rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = 6;
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
}
const toRGBA = (img) => { if (img.bpp === 4) return img.px; const out = Buffer.alloc(img.w * img.h * 4); for (let i = 0; i < img.w * img.h; i++) { img.px.copy(out, i * 4, i * 3, i * 3 + 3); out[i * 4 + 3] = 255; } return out; };
const render = (svg, png) => new Promise((res) => { const p = spawn(CHROME, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--allow-file-access-from-files', `--force-device-scale-factor=${OLCEK}`, `--window-size=${W},${H}`, '--virtual-time-budget=3000', '--default-background-color=00000000', `--screenshot=${png}`, 'file:///' + svg.replace(/\\/g, '/')], { stdio: 'ignore' }); p.on('exit', res); });

(async () => {
  const info = {};
  for (const [i, p] of pieces.entries()) {
    const svg = path.join(TMP, `k${i}.svg`), png = path.join(TMP, `k${i}.png`);
    fs.writeFileSync(svg, `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}"><defs></defs>${p.body}</svg>`);
    await render(svg, png);
    const img = readPNG(png), src = toRGBA(img);
    let x0 = img.w, y0 = img.h, x1 = -1, y1 = -1;
    for (let y = 0; y < img.h; y++) for (let x = 0; x < img.w; x++) if (src[(y * img.w + x) * 4 + 3] > 2) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
    const bx = x0 - 2, by = y0 - 2, w = x1 - x0 + 5, h = y1 - y0 + 5; const out = Buffer.alloc(w * h * 4);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const sx = x + bx, sy = y + by; if (sx < 0 || sy < 0 || sx >= img.w || sy >= img.h) continue; src.copy(out, (y * w + x) * 4, (sy * img.w + sx) * 4, (sy * img.w + sx) * 4 + 4); }
    writePNG(path.join(OUT, p.file), w, h, out);
    info[p.file] = { boyut: [w, h], merkez: [+(CX * OLCEK - bx).toFixed(2), +(CY * OLCEK - by).toFixed(2)] };
  }
  fs.writeFileSync(path.join(OUT, 'olcek.json'), JSON.stringify({ olcek: OLCEK, parcalar: info }, null, 2));
  console.log('olcek', OLCEK, 'pieces', pieces.length);
})();
