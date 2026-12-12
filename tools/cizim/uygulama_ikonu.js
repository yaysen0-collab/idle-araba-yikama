'use strict';
// Köpük Mahallesi app icon (1024x1024, opaque, no rounded corners — iOS masks it).
// Teal background, soft light rays, the game's own clean blue hatchback with its shadow, foam bubbles and sparkles.
// usage: node uygulama_ikonu.js <project dir> <out.png> <scratch dir>
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { spawn } = require('child_process');
const { readPNG } = require('./pngcheck.js');

const PROJ = process.argv[2], OUT = path.resolve(process.argv[3]), TMP = path.resolve(process.argv[4]);
if (fs.existsSync(OUT)) throw new Error('exists, not overwriting: ' + OUT);
fs.mkdirSync(TMP, { recursive: true });
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const S = 1024, INK = '#1f2440', TEAL = '#34c3b9', TEAL_D = '#1f9e95';
const b64 = (f) => 'data:image/png;base64,' + fs.readFileSync(path.join(PROJ, f)).toString('base64');
const car = b64('assets/izometrik/sahne/araclar/araba_temiz_mavi_sag_asagi.png');   // 480x340, ref (240,215)
const shadow = b64('assets/izometrik/sahne/araclar/araba_golge_sag_asagi.png');

const bubble = (x, y, r) => `<circle cx="${x}" cy="${y}" r="${r}" fill="#fdfdfb" stroke="${INK}" stroke-width="${Math.max(6, r * 0.12)}"/><path d="M${x - r * 0.45},${y - r * 0.2} q${r * 0.15},${-r * 0.3} ${r * 0.45},${-r * 0.35}" fill="none" stroke="#c7cde3" stroke-width="${Math.max(5, r * 0.1)}" stroke-linecap="round"/>`;
const star = (x, y, r) => `<path d="M${x},${y - r} Q${x + r * 0.18},${y - r * 0.18} ${x + r},${y} Q${x + r * 0.18},${y + r * 0.18} ${x},${y + r} Q${x - r * 0.18},${y + r * 0.18} ${x - r},${y} Q${x - r * 0.18},${y - r * 0.18} ${x},${y - r}Z" fill="#fff6c8" stroke="${INK}" stroke-width="6" stroke-linejoin="round"/>`;
let rays = '';
for (let i = 0; i < 12; i++) { const a0 = (i * 30) * Math.PI / 180, a1 = (i * 30 + 13) * Math.PI / 180; rays += `<path d="M512,560 L${512 + 1100 * Math.cos(a0)},${560 + 1100 * Math.sin(a0)} L${512 + 1100 * Math.cos(a1)},${560 + 1100 * Math.sin(a1)}Z" fill="#ffffff" opacity="0.08"/>`; }
// the car drawn 1.9x, its ground reference at (512, 700)
const k = 1.9, cx = 512 - 240 * k, cy = 700 - 215 * k;
const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${S}" height="${S}" viewBox="0 0 ${S} ${S}">
<defs><radialGradient id="g" cx="50%" cy="45%" r="70%"><stop offset="0" stop-color="#5fd8cf"/><stop offset="1" stop-color="${TEAL_D}"/></radialGradient></defs>
<rect width="${S}" height="${S}" fill="url(#g)"/>${rays}
<ellipse cx="512" cy="760" rx="380" ry="70" fill="${INK}" opacity="0.18"/>
<image href="${shadow}" x="${cx}" y="${cy}" width="${480 * k}" height="${340 * k}"/>
<image href="${car}" x="${cx}" y="${cy}" width="${480 * k}" height="${340 * k}"/>
${bubble(210, 300, 92)}${bubble(330, 205, 58)}${bubble(805, 250, 74)}${bubble(880, 380, 40)}${bubble(150, 470, 44)}
${bubble(300, 820, 70)}${bubble(745, 840, 86)}${bubble(560, 880, 52)}${bubble(880, 760, 46)}
${star(640, 300, 44)}${star(420, 140, 30)}${star(930, 590, 34)}
</svg>`;

const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let q = 0; q < 8; q++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
const crc32 = (b) => { let c = 0xffffffff; for (const v of b) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc32(td)); return Buffer.concat([l, td, c]); };
(async () => {
  const sp = path.join(TMP, 'ikon.svg'), pp = path.join(TMP, 'ikon.png');
  fs.writeFileSync(sp, svg);
  await new Promise((res) => { const p = spawn(CHROME, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1', `--window-size=${S},${S}`, '--virtual-time-budget=3000', `--screenshot=${pp}`, 'file:///' + sp.replace(/\\/g, '/')], { stdio: 'ignore' }); p.on('exit', res); });
  const img = readPNG(pp);
  if (img.w !== S || img.h !== S) throw new Error('rendered ' + img.w + 'x' + img.h);
  // opaque RGB (App Store icons must not have an alpha channel)
  const raw = Buffer.alloc(S * (S * 3 + 1));
  for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) { const i = (y * S + x) * img.bpp, j = y * (S * 3 + 1) + 1 + x * 3; raw[j] = img.px[i]; raw[j + 1] = img.px[i + 1]; raw[j + 2] = img.px[i + 2]; }
  const ih = Buffer.alloc(13); ih.writeUInt32BE(S, 0); ih.writeUInt32BE(S, 4); ih[8] = 8; ih[9] = 2;
  fs.mkdirSync(path.dirname(OUT), { recursive: true });
  fs.writeFileSync(OUT, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
  console.log('wrote', OUT);
})();
