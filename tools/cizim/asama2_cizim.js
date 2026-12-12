'use strict';
// Köpük Mahallesi — "Aşama 2 · Mahalle Noktası" additions to the Kaldırım street (same camera as asama1_cizim.js):
//   a simple drying corner cut into the near sidewalk, across the road and a little right of the wash pocket,
//   a towel rack beside it, and the second worker (the drying helper) in his own colours.
// usage: node asama2_cizim.js <out-dir> <scratch-dir>   (writes PNGs + asama2.json; refuses a non-empty out-dir)
process.env.OX = '352';
process.env.OY = '980';
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { spawn } = require('child_process');
const { readPNG } = require('./pngcheck.js');
const M = require('./izometrik.js');
const { W, H, K, KZ, OX, OY, P, r1, ps, poly3, INK, C, o, box, shadowBox, worker, ground, rectG } = M;

const OUT = path.resolve(process.argv[2]), TMP = path.resolve(process.argv[3]);
if (fs.existsSync(OUT) && fs.readdirSync(OUT).length) throw new Error('target exists: ' + OUT);
fs.mkdirSync(OUT, { recursive: true }); fs.mkdirSync(TMP, { recursive: true });
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';

// ---------------------------------------------------------------- layout (world metres, same axes as asama1.json)
const LAY = {
  bay: [5.9, 3.5, 10.7, 5.7],                 // drying corner slab: from the road edge into the near sidewalk
  corner_car: [8.3, 4.5],                     // car centre while being dried, facing +x (along the street)
  corner_in: [[5.4, 2.55]],                   // pocket exit (asama1 route_out) -> across the road -> corner
  corner_out: [[11.8, 3.0]],                  // corner -> near lane -> off screen to the right
  corner_exit_x: 17.5, corner_lane_y: 3.0,
  helper: [5.6, 6.2],                         // where the helper waits between cars
  rack: [6.6, 6.5],                           // towel rack
  loop_margin: 0.45,                          // the helper walks this far outside the car's footprint
  hide: ['agac_on_2.png'],                    // the street tree standing where the corner is built
};

// ---------------------------------------------------------------- PNG helpers (same as asama1_cizim.js)
const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
const crc32 = (b) => { let c = 0xffffffff; for (const v of b) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc32(td)); return Buffer.concat([l, td, c]); };
function writePNG(file, w, h, rgba) {
  const raw = Buffer.alloc(h * (w * 4 + 1));
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const i = (y * w + x) * 4, j = y * (w * 4 + 1) + 1 + x * 4; raw[j] = rgba[i]; raw[j + 1] = rgba[i + 1]; raw[j + 2] = rgba[i + 2]; raw[j + 3] = rgba[i + 3]; }
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = 6;
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
}
const rgba = (img) => { if (img.bpp === 4) return img.px; const out = Buffer.alloc(img.w * img.h * 4); for (let i = 0; i < img.w * img.h; i++) { img.px.copy(out, i * 4, i * 3, i * 3 + 3); out[i * 4 + 3] = 255; } return out; };
const render = (svg, png) => new Promise((res) => { const p = spawn(CHROME, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1', `--window-size=${W},${H}`, '--virtual-time-budget=3000', '--default-background-color=00000000', `--screenshot=${png}`, 'file:///' + svg.replace(/\\/g, '/')], { stdio: 'ignore' }); p.on('exit', () => res()); });
const G = (x, y, z = 0) => P(x, y, z);
const TEAL = '#2fb3a8', CORAL = '#ef7f5a', TOWEL_A = '#f4ead6', TOWEL_B = '#2f6fe0';

// ---------------------------------------------------------------- the drying corner (ground layer)
function cornerGround() {
  const [x0, y0, x1, y1] = LAY.bay;
  let s = '';
  // concrete slab replacing the curb and the sidewalk there
  s += ground(rectG(x0, y0, x1, y1), C.concrete, `stroke="${INK}" stroke-width="5"`);
  for (let x = x0 + 1.2; x < x1 - 0.3; x += 1.2) s += `<path d="M${ps(G(x, y0 + 0.06))}L${ps(G(x, y1 - 0.06))}" stroke="${C.joint}" stroke-width="3"/>`;
  // a lowered curb lip along the road edge
  s += ground(rectG(x0 + 0.05, y0, x1 - 0.05, y0 + 0.14), C.curb);
  // painted stall corners (teal L marks) around where the car stands
  const [cx, cy] = LAY.corner_car, hx = 2.05, hy = 1.0, a = 0.55, w = 0.09;
  for (const [sx, sy] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) {
    const px = cx + sx * hx, py = cy + sy * hy;
    s += ground(rectG(Math.min(px, px - sx * a), py - w / 2, Math.max(px, px - sx * a), py + w / 2), TEAL);
    s += ground(rectG(px - w / 2, Math.min(py, py - sy * a), px + w / 2, Math.max(py, py - sy * a)), TEAL);
  }
  // drain grate near the back edge
  const g0 = [x0 + 0.5, y1 - 0.55];
  s += ground(rectG(g0[0], g0[1], g0[0] + 0.7, g0[1] + 0.32), '#9aa3ad', `stroke="${INK}" stroke-width="3"`);
  for (let k = 1; k < 5; k++) s += `<path d="M${ps(G(g0[0] + k * 0.14, g0[1] + 0.05))}L${ps(G(g0[0] + k * 0.14, g0[1] + 0.27))}" stroke="${INK}" stroke-width="2.5"/>`;
  return s;
}

// towel rack: two posts, a bar, two towels hanging (one cream, one blue)
function rack() {
  const [x, y] = LAY.rack; const z = 1.15, x1 = x + 1.1;
  let s = `<ellipse cx="${r1(G(x + 0.55, y)[0])}" cy="${r1(G(x + 0.55, y)[1] + 4)}" rx="62" ry="15" fill="${INK}" opacity="0.18"/>`;
  const post = (px) => `<path d="M${ps(G(px, y, 0))}L${ps(G(px, y, z))}" stroke="${INK}" stroke-width="11" stroke-linecap="round"/><path d="M${ps(G(px, y, 0))}L${ps(G(px, y, z))}" stroke="#c9cfd8" stroke-width="5" stroke-linecap="round"/>`;
  s += post(x) + post(x1);
  s += `<path d="M${ps(G(x, y, z))}L${ps(G(x1, y, z))}" stroke="${INK}" stroke-width="11" stroke-linecap="round"/><path d="M${ps(G(x, y, z))}L${ps(G(x1, y, z))}" stroke="#c9cfd8" stroke-width="5" stroke-linecap="round"/>`;
  const towel = (u0, u1, col, stripe) => {
    const q = [[x + u0, y, z], [x + u1, y, z], [x + u1, y, z - 0.62], [x + u0, y, z - 0.7]];
    return `<path d="${poly3(q)}" fill="${col}" ${o(3.5)}/><path d="M${ps(G(x + u0, y, z - 0.52))}L${ps(G(x + u1, y, z - 0.46))}" stroke="${stripe}" stroke-width="4"/>`;
  };
  s += towel(0.12, 0.5, TOWEL_A, C.water) + towel(0.6, 0.98, TOWEL_B, '#ffffff');
  return s;
}

// ---------------------------------------------------------------- the helper: same figure, own colours
const WPOS = [6.4, -1.3];
const feet = G(...WPOS);
const hand = [feet[0] - 30, feet[1] - KZ * 0.98];
const rest = [feet[0] - 20, feet[1] - KZ * 0.72];
const cloth = (h) => `<path d="M${r1(h[0] - 4)},${r1(h[1] - 6)}l-30,4q-6,18 -2,36q8,-6 14,0q8,-6 16,-2l6,-34Z" fill="#f4ead6" ${o(3.5)}/><path d="M${r1(h[0] - 30)},${r1(h[1] + 6)}l24,-3M${r1(h[0] - 31)},${r1(h[1] + 16)}l25,-3" stroke="${C.water}" stroke-width="4" stroke-linecap="round"/>`;
const clothPro = (h) => cloth(h).replace(/#f4ead6/, '#2f6fe0').replace(new RegExp(C.water, 'g'), '#ffffff');
function helper(opt) {
  const keep = { shirt: C.shirt, cap: C.cap };
  C.shirt = CORAL; C.cap = TEAL;
  try { return worker(...WPOS, { flip: true, ...opt }); } finally { C.shirt = keep.shirt; C.cap = keep.cap; }
}
const poses = {
  bez: { body: helper({ hand, tool: cloth }), tip: [hand[0] - 16, hand[1] + 14], hand, note: 'yardımcı · kurulama: bez' },
  bez_mikro: { body: helper({ hand, tool: clothPro }), tip: [hand[0] - 16, hand[1] + 14], hand, note: 'yardımcı · kurulama: Mikrofiber Bez (Market)' },
  bos: { body: helper({ hand: rest, tool: cloth }), tip: rest, hand: rest, note: 'yardımcı · bekleme' },
  bos_mikro: { body: helper({ hand: rest, tool: clothPro }), tip: rest, hand: rest, note: 'yardımcı · bekleme: mikrofiber bezle' },
};

// ---------------------------------------------------------------- pieces
const pieces = [];
const add = (p) => pieces.push(p);
add({ file: 'kurulama_kosesi_zemin.png', body: cornerGround(), note: 'kurulama köşesi: kaldırıma açılmış beton zemin, turkuaz park köşeleri, ızgara (zemin katmanı, araçların altında)' });
add({ file: 'kurulama_askisi.png', body: rack(), anchor: G(LAY.rack[0] + 0.55, LAY.rack[1]), note: 'havlu askısı (derinlik sıralı)' });
for (const [name, p] of Object.entries(poses)) add({ file: `calisan2_${name}.png`, body: p.body, anchor: feet, tip: p.tip, hand: p.hand, note: p.note });

(async () => {
  const jobs = pieces.map((p, i) => { const base = path.join(TMP, 'b' + i); fs.writeFileSync(base + '.svg', `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">${p.body}</svg>`); return { svg: base + '.svg', png: base + '.png', p }; });
  let i = 0; await Promise.all(Array.from({ length: 3 }, async () => { while (i < jobs.length) { const j = jobs[i++]; await render(j.svg, j.png); } }));
  for (let t = 0; t < 3; t++) for (const j of jobs) if (!fs.existsSync(j.png)) await render(j.svg, j.png);
  for (const j of jobs) {
    const p = j.p, img = readPNG(j.png), px = rgba(img);
    if (img.w !== W || img.h !== H) throw new Error(p.file + ' rendered ' + img.w + 'x' + img.h);
    let x0 = W, y0 = H, x1 = -1, y1 = -1;
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if (px[(y * W + x) * 4 + 3] > 2) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
    if (x1 < 0) throw new Error(p.file + ' empty');
    x0 -= 2; y0 -= 2; const w = x1 - x0 + 3, h = y1 - y0 + 3; const out = Buffer.alloc(w * h * 4);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const sx = x + x0, sy = y + y0; if (sx < 0 || sy < 0 || sx >= W || sy >= H) continue; px.copy(out, (y * w + x) * 4, (sy * W + sx) * 4, (sy * W + sx) * 4 + 4); }
    writePNG(path.join(OUT, p.file), w, h, out); p.pos = [x0, y0]; p.size = [w, h];
  }
  const sp = (q) => [r1(q[0]), r1(q[1])];
  const J = {
    not: 'Aşama 2 · Mahalle Noktası: Kaldırım sokağına eklenen kurulama köşesi, havlu askısı ve ikinci çalışan (kurulama yardımcısı). asama2_cizim.js üretti; kamera asama1.json ile aynı.',
    kamera: { K, KZ: r1(KZ), orijin: [OX, OY] },
    yerlesim: LAY,
    zemin: ['kurulama_kosesi_zemin.png'],
    parcalar: Object.fromEntries(pieces.map(p => [p.file, { konum: p.pos, boyut: p.size, ...(p.anchor ? { sira_y: r1(p.anchor[1]), zemin_noktasi: sp(p.anchor), ayak_sprite: [r1(p.anchor[0] - p.pos[0]), r1(p.anchor[1] - p.pos[1])] } : {}), ...(p.tip ? { uc_sprite: [r1(p.tip[0] - p.pos[0]), r1(p.tip[1] - p.pos[1])] } : {}), ...(p.hand ? { el_sprite: [r1(p.hand[0] - p.pos[0]), r1(p.hand[1] - p.pos[1])] } : {}), not: p.note }])),
  };
  fs.writeFileSync(path.join(OUT, 'asama2.json'), JSON.stringify(J, null, 2));
  console.log('pieces', pieces.length, 'out', OUT);
})();
