'use strict';
// Köpük Mahallesi — Market product icons: original cartoon bottles, cans, sponge and cloth
// in the game's style (navy outlines, flat colours, one highlight). Labels are our own: a small
// foam-bubble mark plus a pictogram for what the product is for. No real brand.
// usage: node urun_ikonlari.js <out-dir> <scratch-dir>   (writes <id>.png, 200x220 each)
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { spawn } = require('child_process');
const { readPNG } = require('./pngcheck.js');
const OUT = path.resolve(process.argv[2]), TMP = path.resolve(process.argv[3]);
fs.mkdirSync(OUT, { recursive: true }); fs.mkdirSync(TMP, { recursive: true });
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const INK = '#1f2440', CREAM = '#fbf4e4', TEAL = '#33c6bd', WHITE = '#ffffff';
const o = (w = 5) => `stroke="${INK}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"`;
const CW = 200, CH = 220;

const bubbles = (x, y, s = 1) => [[0, 0, 7], [11, -5, 8], [20, 3, 6]].map(([dx, dy, r]) => `<circle cx="${x + dx * s}" cy="${y + dy * s}" r="${r * s}" fill="${WHITE}" ${o(2.5)}/>`).join('');
const shine = (x, y, h) => `<path d="M${x},${y} v${h}" stroke="${WHITE}" stroke-width="7" stroke-linecap="round" opacity="0.55"/>`;
const shadow = `<ellipse cx="100" cy="204" rx="58" ry="10" fill="${INK}" opacity="0.18"/>`;
const star = (x, y, r) => `<path d="M${x},${y - r}Q${x},${y} ${x + r},${y}Q${x},${y} ${x},${y + r}Q${x},${y} ${x - r},${y}Q${x},${y} ${x},${y - r}Z" fill="${WHITE}" ${o(2.5)}/>`;
// label: cream panel, our bubble mark and a pictogram
const label = (x, y, w, h, picto, col) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="10" fill="${CREAM}" ${o(3.5)}/><rect x="${x}" y="${y + h - 14}" width="${w}" height="14" rx="6" fill="${col}" opacity="0.85"/>` + bubbles(x + 12, y + 14, 0.7) + picto;

// pictograms
const P = {
  wave: (cx, cy) => `<path d="M${cx - 18},${cy} q9,-10 18,0 t18,0" fill="none" stroke="${TEAL}" stroke-width="5" stroke-linecap="round"/><path d="M${cx - 18},${cy + 9} q9,-10 18,0 t18,0" fill="none" stroke="${TEAL}" stroke-width="5" stroke-linecap="round"/>`,
  wheel: (cx, cy) => `<circle cx="${cx}" cy="${cy}" r="15" fill="#2a2d3a" ${o(3)}/><circle cx="${cx}" cy="${cy}" r="7" fill="#c9cfd8" ${o(2)}/>` + [0, 72, 144, 216, 288].map(a => { const r = a * Math.PI / 180; return `<path d="M${cx + Math.cos(r) * 7},${cy + Math.sin(r) * 7}L${cx + Math.cos(r) * 13},${cy + Math.sin(r) * 13}" stroke="#c9cfd8" stroke-width="2.5"/>`; }).join(''),
  tire: (cx, cy) => `<circle cx="${cx}" cy="${cy}" r="15" fill="#2a2d3a" ${o(3)}/><circle cx="${cx}" cy="${cy}" r="6" fill="#f6c533" ${o(2)}/><path d="M${cx - 11},${cy - 11} l4,4 M${cx + 11},${cy - 11} l-4,4 M${cx - 11},${cy + 11} l4,-4 M${cx + 11},${cy + 11} l-4,-4" stroke="#6a6f86" stroke-width="3"/>`,
  window: (cx, cy) => `<path d="M${cx - 18},${cy + 10} L${cx - 12},${cy - 12} L${cx + 12},${cy - 12} L${cx + 18},${cy + 10} Z" fill="#9fd3e0" ${o(3)}/><path d="M${cx - 6},${cy - 6} l6,10" stroke="${WHITE}" stroke-width="3.5" stroke-linecap="round"/>`,
  dash: (cx, cy) => `<path d="M${cx - 20},${cy + 10} q0,-18 20,-18 q20,0 20,18 z" fill="#6a6f86" ${o(3)}/><circle cx="${cx}" cy="${cy + 2}" r="8" fill="none" stroke="${CREAM}" stroke-width="3"/><path d="M${cx},${cy + 2} v-8" stroke="${CREAM}" stroke-width="3"/>`,
  seat: (cx, cy) => `<path d="M${cx - 8},${cy - 18} h12 q5,0 5,5 v14 h6 q5,0 5,5 v6 h-34 v-10 q0,-5 5,-5 h1 z" fill="#d9704f" ${o(3)}/>`,
  shine: (cx, cy) => `<path d="M${cx - 16},${cy + 8} q16,-24 32,0" fill="${'#f6c533'}" ${o(3)}/>` + star(cx + 2, cy - 10, 9),
  melon: (cx, cy) => `<path d="M${cx - 18},${cy - 6} a18,18 0 0 0 36,0 z" fill="#f2a64a" ${o(3)}/><path d="M${cx - 14},${cy - 6} a14,14 0 0 0 28,0" fill="none" stroke="#a6d36a" stroke-width="4"/>` + [-7, 0, 7].map(d => `<ellipse cx="${cx + d}" cy="${cy + 2}" rx="2" ry="3" fill="${INK}"/>`).join(''),
};

// bottle shapes
function tallBottle(body, cap, picto, col) {
  return shadow + `<rect x="88" y="22" width="24" height="22" rx="5" fill="${cap}" ${o()}/><rect x="84" y="40" width="32" height="12" rx="4" fill="${cap}" ${o(4)}/>`
    + `<path d="M76,58 q0,-8 10,-8 h28 q10,0 10,8 l8,14 v118 q0,12 -12,12 h-40 q-12,0 -12,-12 v-118 z" fill="${body}" ${o()}/>`
    + shine(82, 84, 90) + label(68, 100, 64, 64, picto(100, 140), col);
}
function triggerBottle(body, head, picto, col) {
  return shadow + `<path d="M88,34 h30 q10,0 10,8 v8 h-46 v-6 q0,-10 6,-10 z" fill="${head}" ${o()}/><path d="M118,36 h22 l6,6 v6 h-28 z" fill="${head}" ${o(4)}/><circle cx="146" cy="45" r="4" fill="${INK}"/>`
    + `<path d="M98,50 v16 q-6,10 6,14 q8,2 8,-8 v-22" fill="${head}" ${o(4)}/>`
    + `<rect x="92" y="50" width="22" height="14" fill="${head}" ${o(4)}/>`
    + `<path d="M74,78 q0,-14 14,-14 h30 q14,0 14,14 v112 q0,12 -12,12 h-34 q-12,0 -12,-12 z" fill="${body}" ${o()}/>`
    + shine(82, 92, 86) + label(70, 108, 66, 62, picto(103, 148), col);
}
function aerosol(body, cap, picto, col) {
  return shadow + `<path d="M84,40 q0,-14 16,-14 q16,0 16,14 v8 h-32 z" fill="${cap}" ${o()}/><rect x="96" y="16" width="10" height="12" rx="3" fill="${cap}" ${o(4)}/>`
    + `<path d="M76,60 q0,-12 12,-12 h24 q12,0 12,12 v130 q0,12 -12,12 h-24 q-12,0 -12,-12 z" fill="${body}" ${o()}/>`
    + `<path d="M76,70 h48" stroke="${INK}" stroke-width="3" opacity="0.35"/>`
    + shine(84, 80, 100) + label(70, 104, 60, 66, picto(100, 144), col);
}
function roundBottle(body, cap, picto, col) {
  return shadow + `<rect x="88" y="30" width="24" height="20" rx="5" fill="${cap}" ${o()}/>`
    + `<path d="M84,50 h32 q0,14 14,22 q18,10 18,40 v76 q0,14 -14,14 h-68 q-14,0 -14,-14 v-76 q0,-30 18,-40 q14,-8 14,-22 z" fill="${body}" opacity="0.92" ${o()}/>`
    + `<path d="M56,150 h88 v38 q0,14 -14,14 h-60 q-14,0 -14,-14 z" fill="#2f8fd0" opacity="0.35"/>`
    + shine(66, 110, 70) + label(66, 104, 68, 62, picto(104, 144), col);
}
const sponge = (top, bottom) => shadow + `<path d="M40,120 q0,-30 30,-34 l70,-8 q24,-2 26,24 l2,40 q2,26 -24,30 l-74,8 q-28,2 -30,-24 z" fill="${bottom}" ${o()}/>`
  + `<path d="M42,118 q0,-28 28,-32 l70,-8 q22,-2 24,22 l0,6 q-2,-18 -24,-16 l-70,8 q-26,4 -28,30 z" fill="${top}" ${o(3)}/>`
  + [[70, 130], [95, 122], [120, 128], [80, 150], [110, 146], [138, 140], [92, 168]].map(([x, y]) => `<ellipse cx="${x}" cy="${y}" rx="5" ry="3.5" fill="${INK}" opacity="0.25"/>`).join('')
  + bubbles(118, 70, 1.2);
const cloth = (col) => shadow + `<path d="M36,92 l112,-18 l20,104 l-112,20 z" fill="${col}" ${o()}/>`
  + Array.from({ length: 6 }, (_, i) => `<path d="M${50 + i * 18},${92 - i * 3} l${17},${100}" stroke="${WHITE}" stroke-width="2.5" opacity="0.45"/>`).join('')
  + Array.from({ length: 6 }, (_, i) => `<path d="M${40 + i * 3},${108 + i * 16} l${112},${-18}" stroke="${WHITE}" stroke-width="2.5" opacity="0.45"/>`).join('')
  + `<path d="M148,74 l20,104 l-26,-12 z" fill="${'#1d4e9e'}" ${o(4)}/>` + `<rect x="58" y="166" width="38" height="16" rx="5" fill="${CREAM}" ${o(3)} transform="rotate(-9 77 174)"/>`;

const ICONS = {
  cilali_sampuan: tallBottle('#2f6fe0', TEAL, P.wave, TEAL) + star(132, 60, 12),
  jant_temizleyici: triggerBottle('#f08a3c', '#3b3f52', P.wheel, '#f08a3c'),
  uygulama_sungeri: sponge('#f6c533', TEAL),
  mikrofiber_bez: cloth('#2f6fe0'),
  lastik_tampon: aerosol('#3b3f52', '#c9cfd8', P.tire, '#f6c533'),
  cam_suyu: roundBottle('#9fd3e0', '#2f6fe0', P.window, '#2f6fe0'),
  torpido_parlatici: aerosol('#9b7fd1', '#fbf4e4', P.dash, '#9b7fd1'),
  ic_temizleyici: triggerBottle('#55bf9c', '#fbf4e4', P.seat, '#55bf9c'),
  hizli_wax: triggerBottle('#f6c533', '#d9704f', P.shine, '#d9704f'),
  kavun_koku: aerosol('#a6d36a', '#f2a64a', P.melon, '#f2a64a'),
};

// ---------------------------------------------------------------- render all on one sheet, crop cells
const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
const crc32 = (b) => { let c = 0xffffffff; for (const v of b) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc32(td)); return Buffer.concat([l, td, c]); };
function writePNG(file, w, h, rgba) {
  const raw = Buffer.alloc(h * (w * 4 + 1)); for (let y = 0; y < h; y++) rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = 6;
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
}
const ids = Object.keys(ICONS);
const SW = CW * ids.length;
const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${SW}" height="${CH}" viewBox="0 0 ${SW} ${CH}">${ids.map((id, i) => `<g transform="translate(${i * CW},0)">${ICONS[id]}</g>`).join('')}</svg>`;
const sv = path.join(TMP, 'ikonlar.svg'), png = path.join(TMP, 'ikonlar.png');
fs.writeFileSync(sv, svg);
fs.writeFileSync(path.join(TMP, 'ikonlar_onizleme.svg'), svg.replace('<svg ', '<svg style="background:#f6ecd6" '));
const p = spawn(CHROME, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1', `--window-size=${SW},${CH}`, '--virtual-time-budget=2000', '--default-background-color=00000000', `--screenshot=${png}`, 'file:///' + sv.replace(/\\/g, '/')], { stdio: 'ignore' });
p.on('exit', () => {
  const img = readPNG(png);
  ids.forEach((id, i) => {
    const out = Buffer.alloc(CW * CH * 4);
    for (let y = 0; y < CH; y++) img.px.copy(out, y * CW * 4, (y * img.w + i * CW) * 4, (y * img.w + i * CW + CW) * 4);
    writePNG(path.join(OUT, id + '.png'), CW, CH, out);
  });
  console.log('icons', ids.length, '->', OUT);
});
