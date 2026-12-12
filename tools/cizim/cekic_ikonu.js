// Hammer icon for the Geliştir button. Same cream circle, ink outline, ink 7 px round strokes as the
// approved arrow icon (onayli_katmanlar.js), rendered on the full 1080x1920 frame and cropped to the
// exact rectangle of arayuz/gelistir_ikon.png (361,1767, 78x78) so it sits where the arrow sat.
// usage: node cekic_ikonu.js <out.png> <tmp dir> [preview.png]
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { spawn } = require('child_process');
const { readPNG } = require('./pngcheck.js');
const M = require('./izometrik.js');
const { W, H, INK, o } = M;

const OUT = path.resolve(process.argv[2]);
const TMP = path.resolve(process.argv[3]);
const PREVIEW = process.argv[4] ? path.resolve(process.argv[4]) : null;
if (fs.existsSync(OUT)) throw new Error('exists, not overwriting: ' + OUT);
fs.mkdirSync(TMP, { recursive: true });
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';

const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
const crc32 = (buf) => { let c = 0xffffffff; for (const b of buf) c = CRC[(c ^ b) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (type, data) => { const len = Buffer.alloc(4); len.writeUInt32BE(data.length); const td = Buffer.concat([Buffer.from(type, 'ascii'), data]); const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td)); return Buffer.concat([len, td, crc]); };
function writePNG(file, w, h, rgba) {
  const raw = Buffer.alloc(h * (w * 4 + 1));
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const i = (y * w + x) * 4, j = y * (w * 4 + 1) + 1 + x * 4; raw[j] = rgba[i]; raw[j + 1] = rgba[i + 1]; raw[j + 2] = rgba[i + 2]; raw[j + 3] = rgba[i + 3]; }
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6;
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
}
const toRGBA = (img) => { if (img.bpp === 4) return img.px; const out = Buffer.alloc(img.w * img.h * 4); for (let i = 0; i < img.w * img.h; i++) { out[i * 4] = img.px[i * 3]; out[i * 4 + 1] = img.px[i * 3 + 1]; out[i * 4 + 2] = img.px[i * 3 + 2]; out[i * 4 + 3] = 255; } return out; };
function crop(img, x0, y0, w, h) { const src = toRGBA(img); const out = Buffer.alloc(w * h * 4); for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const sx = x + x0, sy = y + y0; src.copy(out, (y * w + x) * 4, (sy * img.w + sx) * 4, (sy * img.w + sx) * 4 + 4); } return out; }
const render = (src, png) => new Promise((res) => { const p = spawn(CHROME, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--allow-file-access-from-files', '--force-device-scale-factor=1', `--window-size=${W},${H}`, '--virtual-time-budget=3000', '--default-background-color=00000000', `--screenshot=${png}`, 'file:///' + src.replace(/\\/g, '/')], { stdio: 'ignore' }); p.on('exit', () => res()); });

const CREAM = '#fbf4e4', TEAL = '#34c3b9';
const bx = 330, by = 1748, bw = 420, bh = 116;
const cx = bx + 70, cy = by + bh / 2;
const S = `fill="none" stroke="${INK}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"`;
// hammer drawn upright around (0,0), then tilted 45° so the head sits top-right
const hammer =
  `<g transform="translate(${cx - 2},${cy + 2}) rotate(45)">` +
  `<path d="M0,-7V20" ${S}/>` +                                                     // handle
  `<rect x="-16" y="-21" width="30" height="14" rx="4" fill="${CREAM}" stroke="${INK}" stroke-width="7" stroke-linejoin="round"/>` + // head
  `</g>`;
const icon = `<circle cx="${cx}" cy="${cy}" r="34" fill="${CREAM}" ${o(4.5)}/>` + hammer;
const doc = (body) => `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">${body}</svg>`;

(async () => {
  const svg = path.join(TMP, 'cekic.svg'), png = path.join(TMP, 'cekic.png');
  fs.writeFileSync(svg, doc(icon));
  await render(svg, png);
  const img = readPNG(png);
  if (img.w !== W || img.h !== H) throw new Error('rendered ' + img.w + 'x' + img.h);
  // nothing may spill outside the approved icon rectangle
  const X0 = 361, Y0 = 1767, CW = 78, CH = 78, src = toRGBA(img);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if (src[(y * W + x) * 4 + 3] > 0 && (x < X0 || y < Y0 || x >= X0 + CW || y >= Y0 + CH)) throw new Error('spills at ' + x + ',' + y);
  writePNG(OUT, CW, CH, crop(img, X0, Y0, CW, CH));
  console.log('wrote', OUT);
  if (PREVIEW) {
    // the whole button (approved base + new icon + label), cropped, at 2x for review
    const pv = path.join(TMP, 'onizleme.svg'), pp = path.join(TMP, 'onizleme.png');
    const btn = `<rect x="${bx}" y="${by + 8}" width="${bw}" height="${bh}" rx="58" fill="${INK}" opacity="0.25"/><rect x="${bx}" y="${by}" width="${bw}" height="${bh}" rx="58" fill="${TEAL}" ${o(6)}/><rect x="${bx + 14}" y="${by + 12}" width="${bw - 28}" height="${bh / 2 - 12}" rx="${bh / 4}" fill="#ffffff" opacity="0.18"/>`;
    const txt = `<text x="${bx + 250}" y="${by + 76}" font-family="Segoe UI Black" font-weight="900" font-size="52" text-anchor="middle" fill="${CREAM}" stroke="${INK}" stroke-width="9" paint-order="stroke">Geliştir</text>`;
    fs.writeFileSync(pv, doc(`<rect width="${W}" height="${H}" fill="#bfe3a0"/>` + btn + icon + txt));
    await render(pv, pp);
    const im2 = readPNG(pp);
    writePNG(PREVIEW, 460, 150, crop(im2, bx - 20, by - 15, 460, 150));
    console.log('preview', PREVIEW);
  }
})();
