'use strict';
// Köpük Mahallesi — Godot layers for the approved isometric concept.
// Every piece is drawn by the same code as the concept (izometrik.js), rendered on the
// 1080x1920 canvas with headless Chrome, then cropped. Positions are recorded in yerlesim.json.
// usage: node iso_katmanlar.js <out-dir>
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { spawn } = require('child_process');
const { readPNG } = require('./pngcheck.js');
const M = require('./izometrik.js');
const { W, H, K, KZ, OX, OY, P, r1, ps, poly3, INK, C, o, mix, car, dust, foamCluster, worker, lance, tipOf, ground, rectG, GROUND, items, L, seed, rnd } = M;

const OUT = path.resolve(process.argv[2] || 'godot-izometrik');
const TMP = path.resolve('out/iso/kat_tmp');
fs.mkdirSync(TMP, { recursive: true });
for (const d of ['', 'arabalar', 'nesneler', 'calisanlar', 'kopuk', 'su', 'arayuz']) fs.mkdirSync(path.join(OUT, d), { recursive: true });
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const STYLE = `<style>.t{font-family:'Segoe UI Black','Arial Rounded MT Bold','Trebuchet MS',sans-serif;font-weight:900}</style>`;
const svgDoc = (body) => `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">${STYLE}${body}</svg>`;

// ---------------------------------------------------------------- PNG writer + crop
const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
function crc32(buf) { let c = 0xffffffff; for (const b of buf) c = CRC[(c ^ b) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; }
function chunk(type, data) { const len = Buffer.alloc(4); len.writeUInt32BE(data.length); const td = Buffer.concat([Buffer.from(type, 'ascii'), data]); const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td)); return Buffer.concat([len, td, crc]); }
function writePNG(file, w, h, rgba, opaque = false) {
  const bpp = opaque ? 3 : 4; const raw = Buffer.alloc(h * (w * bpp + 1));
  for (let y = 0; y < h; y++) { raw[y * (w * bpp + 1)] = 0; for (let x = 0; x < w; x++) { const i = (y * w + x) * 4, j = y * (w * bpp + 1) + 1 + x * bpp; raw[j] = rgba[i]; raw[j + 1] = rgba[i + 1]; raw[j + 2] = rgba[i + 2]; if (!opaque) raw[j + 3] = rgba[i + 3]; } }
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = opaque ? 2 : 6;
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
}
function toRGBA(img) { if (img.bpp === 4) return img.px; const o = Buffer.alloc(img.w * img.h * 4); for (let i = 0; i < img.w * img.h; i++) { o[i * 4] = img.px[i * 3]; o[i * 4 + 1] = img.px[i * 3 + 1]; o[i * 4 + 2] = img.px[i * 3 + 2]; o[i * 4 + 3] = 255; } return o; }
function crop(img, x0, y0, w, h) {
  const src = toRGBA(img); const out = Buffer.alloc(w * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const sx = x + x0, sy = y + y0; if (sx < 0 || sy < 0 || sx >= img.w || sy >= img.h) continue; src.copy(out, (y * w + x) * 4, (sy * img.w + sx) * 4, (sy * img.w + sx) * 4 + 4); }
  return out;
}
function alphaBox(img) { const src = toRGBA(img); let x0 = img.w, y0 = img.h, x1 = -1, y1 = -1; for (let y = 0; y < img.h; y++) for (let x = 0; x < img.w; x++) if (src[(y * img.w + x) * 4 + 3] > 2) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; } return { x0, y0, x1, y1 }; }

function render(svgFile, pngFile) {
  return new Promise((res) => {
    const p = spawn(CHROME, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1', `--window-size=${W},${H}`, '--virtual-time-budget=3000', '--default-background-color=00000000', `--screenshot=${pngFile}`, 'file:///' + svgFile.replace(/\\/g, '/')], { stdio: 'ignore' });
    p.on('exit', () => res());
  });
}
async function renderAll(jobs, n = 3) {
  for (const j of jobs) if (fs.existsSync(j.png)) fs.unlinkSync(j.png);
  let i = 0; await Promise.all(Array.from({ length: n }, async () => { while (i < jobs.length) { const j = jobs[i++]; await render(j.svg, j.png); } }));
  for (let t = 0; t < 4; t++) for (const j of jobs) if (!fs.existsSync(j.png)) await render(j.svg, j.png);
  const miss = jobs.filter(j => !fs.existsSync(j.png)); if (miss.length) throw new Error('not rendered: ' + miss.map(j => j.p.name));
}

// ---------------------------------------------------------------- pieces
const pieces = [];   // {name, file, body, mode: 'full'|'bbox'|'frame', frame, anchorScreen, world, opaque, meta}
const add = (p) => pieces.push(p);

// 1) background: ground (without bay 2's pad) + everything that always stays behind the cars
const groundNoBay2 = GROUND.replace(/<!--alan2-->[\s\S]*<!--\/alan2-->/, '');
const bay2Locked = GROUND.match(/<!--alan2-->([\s\S]*)<!--\/alan2-->/)[1];
const bg = items.filter(i => i[2] === 'bg').sort((a, b) => a[0] - b[0]).map(i => i[1]).join('');
add({ name: 'arka_plan', file: 'arka_plan.png', body: groundNoBay2 + bg, mode: 'full', opaque: true });
add({ name: 'alan2_kilitli_zemin', file: 'alan2_kilitli_zemin.png', body: bay2Locked, mode: 'full' });
{
  const [x0, y0, x1, y1] = L.bay2; let s = '';
  s += ground(rectG(x0, y0, x1, y1), C.pad, `stroke="${C.padEdge}" stroke-width="10"`);
  s += ground(rectG(x0, y0, x1, y1), 'none', `stroke="${INK}" stroke-width="4"`);
  s += ground(rectG(x0 + 1.6, y0 + 0.5, x0 + 2.4, y1 - 0.5), mix(C.pad, C.padEdge, 0.35));
  for (let y = y0 + 0.7; y < y1 - 0.6; y += 0.35) s += `<path d="M${ps(P(x0 + 1.7, y))}L${ps(P(x0 + 2.3, y))}" stroke="${mix(C.padEdge, INK, 0.3)}" stroke-width="3"/>`;
  add({ name: 'alan2_acik_zemin', file: 'alan2_acik_zemin.png', body: s, mode: 'full' });
}

// 2) standing objects that cars can pass in front of / behind: y-sorted sprites
const OBJ_WORLD = {
  ray_arka: [2.6, 3.15], ray_on_direk: [2.6, 9.65], basinc_unitesi: [7.32, 3.7], kopuk_tanki: [7.31, 4.87],
  kemer_arka_direk: [11.27, 10.15], kemer_kiris: [11.6, 11.6], kemer_on_direk: [11.27, 13.1],
  agac_bahce: [-1.6, 6.6], saksi_bahce: [0.8, 3.6], bank: [0.7, 9.15], lamba: [8.2, 14.2],
  agac_alt_1: [4.0, 15.4], agac_alt_2: [9.6, 17.0], agac_alt_3: [19.5, 16.8], koni: [7.85, 9.7],
};
const NOTES = {
  ray_arka: '1. alanın arka sarı rayı (uzak direk + kiriş + püskürtme uçları)', ray_on_direk: 'rayın yakın direği',
  basinc_unitesi: 'sarı basınç ünitesi, turkuaz hortum makarası', kopuk_tanki: 'köpük tankı',
  kemer_arka_direk: 'kurutma kemerinin uzak direği + gölgesi (arabaların arkasında)', kemer_kiris: 'kurutma kemerinin üst kirişi ve üfleme uçları (altından geçen arabanın üstünde)',
  kemer_on_direk: 'kurutma kemerinin yakın direği (arabaların önünde)', koni: 'trafik konisi: 2. alan kilitliyken (7.85, 9.7) ve (11.35, 3.1)',
};
const seen = {};
for (const [, svg, name] of items) {
  if (!OBJ_WORLD[name] || seen[name]) continue;
  if (name === 'koni' && svg.includes('cx="1287')) continue;
  seen[name] = 1;
  const w = OBJ_WORLD[name];
  add({ name, file: 'nesneler/' + name + '.png', body: svg, mode: 'bbox', world: w, anchorScreen: P(w[0], w[1], 0), note: NOTES[name] });
}

// 3) cars: one frame for every car layer, anchor = car centre on the ground
const FRAME = { w: 480, h: 340, ax: 240, ay: 215 };
const COLORS = { mavi: '#2f6fe0', turuncu: '#f6a12e', mercan: '#ef6a4c', yesil: '#55bf9c', mor: '#9b7fd1' };
const ORIENT = { sag_asagi: 'x', sol_asagi: 'y' };
const carMeta = {};
for (const [yon, ori] of Object.entries(ORIENT)) {
  const ref = car(0, 0, ori, '#888888', { noShadow: true });
  const frame = { x0: Math.round(OX - FRAME.ax), y0: Math.round(OY - FRAME.ay), w: FRAME.w, h: FRAME.h };
  const rel = (q) => [r1(q[0] - frame.x0), r1(q[1] - frame.y0)];
  carMeta[yon] = {
    world_forward: ori === 'x' ? '+x (ekranda sağ-aşağı)' : '+y (ekranda sol-aşağı)',
    nose_ground: rel(P(...ref.toW(1.75, 0, 0))), rear_ground: rel(P(...ref.toW(-1.75, 0, 0))),
    nose_mid_height: rel(P(...ref.toW(1.75, 0, 0.7))), rear_mid_height: rel(P(...ref.toW(-1.75, 0, 0.7))),
    side_front_hit: rel(P(...ref.toW(0.2, 0.9, 0.7))), side_rear_hit: rel(P(...ref.toW(-1.1, 0.9, 0.9))),
    files: {},
  };
  for (const [renk, hex] of Object.entries(COLORS)) {
    const f = `arabalar/araba_temiz_${renk}_${yon}.png`;
    add({ name: f, file: f, body: car(0, 0, ori, hex, { noShadow: true }).svg, mode: 'frame', frame });
    carMeta[yon].files['temiz_' + renk] = f;
  }
  const g = `arabalar/araba_golge_${yon}.png`;
  add({ name: g, file: g, body: `<path d="${M.polyS(ref.shadowHull)}" fill="${INK}" opacity="0.2"/>`, mode: 'frame', frame });
  const sil = `<path d="${M.polyS(ref.bodyHull)}"/><path d="${M.polyS(ref.cabHull)}"/>`;
  const k = `arabalar/araba_kir_${yon}.png`;
  add({ name: k, file: k, body: `<g fill="#b8a98d" opacity="0.42">${sil}</g>` + dust(ref.toW, 21, '#b8a98d'), mode: 'frame', frame });
  const m = `arabalar/araba_yikama_maskesi_${yon}.png`;
  add({ name: m, file: m, body: `<g fill="#ffffff">${sil}</g>`, mode: 'frame', frame });
  Object.assign(carMeta[yon].files, { golge: g, kir: k, yikama_maskesi: m });
}

// 4) workers: feet at the canvas origin of the world (OX, OY)
const workerMeta = {};
{
  const b = P(0, 0, 0);
  const defs = {
    calisan_durulayan: { hand: [b[0] - 30, b[1] - KZ * 0.98], dir: [-71, -55], col: '#c9cfd8', flip: true, note: 'turkuaz hortumla durular; sola bakar, lans sola-yukarı (arabanın sağ yanına). Diğer taraf için flip_h.' },
    calisan_kopukleyen: { hand: [b[0] - 30, b[1] - KZ * 1.0], dir: [-75, -8], col: C.yellow, flip: true, note: 'sarı köpük lansı, sola bakar (arabanın arka yanına)' },
    calisan_havlu: { hand: [b[0] + 44, b[1] - KZ * 1.5], towel: true, note: 'havlu sallar (kurutma çıkışı)' },
    calisan_bekleyen: { hand: [b[0] + 0.28 * KZ, b[1] - KZ * 0.78], note: 'boş bekler' },
  };
  for (const [name, d] of Object.entries(defs)) {
    let tool = null, tip = null;
    if (d.dir) { const target = [d.hand[0] + d.dir[0], d.hand[1] + d.dir[1]]; tool = lance(target, d.col); tip = tipOf(d.hand, target); }
    if (d.towel) tool = (h) => `<path d="M${r1(h[0] - 6)},${r1(h[1] - 4)}l34,-10l8,34l-30,10Z" fill="${C.water}" ${o(3.5)}/>`;
    const svg = worker(0, 0, { flip: d.flip, hand: d.hand, tool });
    add({ name, file: `calisanlar/${name}.png`, body: svg, mode: 'bbox', anchorScreen: b, meta: { hand: d.hand, tip }, note: d.note });
  }
}

// 5) foam pieces, water bits, sparkle, air streak — drawn around the canvas centre
const CX = 540, CY = 960;
const cluster = (n, rx, ry, rmin, rmax, sd) => { seed(sd); const cs = []; for (let i = 0; i < n; i++) { const a = rnd(0, Math.PI * 2), r = Math.sqrt(rnd()); cs.push([CX + Math.cos(a) * rx * r, CY + Math.sin(a) * ry * r, rnd(rmin, rmax)]); } cs.sort((p, q) => p[1] - q[1]); return cs; };
const FOAM = [
  ['kopuk_1', cluster(3, 14, 10, 12, 17, 3)], ['kopuk_2', cluster(5, 24, 16, 13, 20, 5)], ['kopuk_3', cluster(8, 38, 24, 15, 24, 7)],
  ['kopuk_4', cluster(12, 56, 32, 16, 27, 9)], ['kopuk_5', cluster(7, 46, 14, 11, 17, 11)], ['kopuk_6', cluster(10, 30, 40, 14, 22, 13)],
];
for (const [n, cs] of FOAM) add({ name: n, file: `kopuk/${n}.png`, body: foamCluster(cs), mode: 'bbox', anchorScreen: [CX, CY] });
{
  seed(77); const cs = []; for (let i = 0; i < 26; i++) { const t = i / 25; cs.push([CX + 110 - t * 220 + rnd(-6, 6), CY + t * 110 + rnd(-8, 8), rnd(10, 17)]); }
  add({ name: 'kopuk_zemin', file: 'kopuk/kopuk_zemin.png', body: foamCluster(cs), mode: 'bbox', anchorScreen: [CX, CY + 50], note: 'arabanın yanında yere akan köpük şeridi (sol-aşağı arabanın sağ yanı boyunca)' });
}
add({ name: 'su_damlasi', file: 'su/su_damlasi.png', body: `<path d="M${CX},${CY - 16}q10,16 0,26q-10,-10 0,-26Z" fill="${C.waterLight}" ${o(2.5)}/>`, mode: 'bbox', anchorScreen: [CX, CY] });
{
  seed(41); let s = ''; for (let i = 0; i < 9; i++) { const a = rnd(-2.4, 0.6), r = rnd(22, 50); s += `<circle cx="${r1(CX + Math.cos(a) * r)}" cy="${r1(CY + Math.sin(a) * r * 0.8)}" r="${r1(rnd(4, 8))}" fill="${i % 2 ? C.waterLight : C.water}" ${o(2.5)}/>`; }
  add({ name: 'su_sicramasi', file: 'su/su_sicramasi.png', body: s, mode: 'bbox', anchorScreen: [CX, CY], note: 'jetin çarptığı yerde; çarpma noktası = anchor' });
}
add({ name: 'parilti', file: 'su/parilti.png', body: (() => { const r = 20, p = [CX, CY]; return `<path d="M${p[0]},${p[1] - r}Q${p[0]},${p[1]} ${p[0] + r},${p[1]}Q${p[0]},${p[1]} ${p[0]},${p[1] + r}Q${p[0]},${p[1]} ${p[0] - r},${p[1]}Q${p[0]},${p[1]} ${p[0]},${p[1] - r}Z" fill="#ffffff" ${o(3)}/>`; })(), mode: 'bbox', anchorScreen: [CX, CY] });
add({ name: 'hava_cizgisi', file: 'su/hava_cizgisi.png', body: `<path d="M${CX - 35},${CY - 14}Q${CX + 10},${CY - 30} ${CX + 35},${CY + 14}" fill="none" stroke="#ffffff" stroke-width="7" stroke-linecap="round" opacity="0.9"/>`, mode: 'bbox', anchorScreen: [CX, CY] });

// 6) UI icons (the HUD itself is built in Godot)
const ICON = {
  ikon_lira: `<circle cx="${CX}" cy="${CY}" r="28" fill="${C.yellow}" ${o(4)}/><text x="${CX}" y="${CY + 12}" class="t" font-size="34" text-anchor="middle" fill="${INK}">₺</text>`,
  ikon_gelir: `<path d="M${CX - 26},${CY + 15}l18,-18l12,12l22,-22" fill="none" stroke="${C.padEdge}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/><path d="M${CX + 14},${CY - 15}h14v14" fill="none" stroke="${C.padEdge}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>`,
  ikon_kopuk: foamCluster([[CX - 8, CY + 3, 8], [CX + 6, CY - 5, 9], [CX + 8, CY + 8, 6]]),
  ikon_kurutma: `<path d="M${CX - 14},${CY - 7}h18a6,6 0 1 0 -6,-6M${CX - 14},${CY + 2}h24a7,7 0 1 1 -7,7M${CX - 14},${CY + 11}h8" fill="none" stroke="${INK}" stroke-width="4.5" stroke-linecap="round"/>`,
  ikon_gelistir: `<circle cx="${CX}" cy="${CY}" r="34" fill="#fbf4e4" ${o(4.5)}/><path d="M${CX},${CY + 18}V${CY - 16}M${CX - 14},${CY - 3}l14,-14l14,14" fill="none" stroke="${INK}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>`,
  alan2_arti: `<circle cx="${CX}" cy="${CY + 14}" r="58" fill="${INK}" opacity="0.15"/><circle cx="${CX}" cy="${CY}" r="56" fill="#fbf4e4" ${o(6)}/><path d="M${CX - 26},${CY}H${CX + 26}M${CX},${CY - 26}V${CY + 26}" stroke="${C.padEdge}" stroke-width="15" stroke-linecap="round"/>`,
};
for (const [n, s] of Object.entries(ICON)) add({ name: n, file: `arayuz/${n}.png`, body: s, mode: 'bbox', anchorScreen: [CX, CY] });

// ---------------------------------------------------------------- render, crop, record
(async () => {
  const jobs = pieces.map((p, i) => { const base = path.join(TMP, 'k' + String(i).padStart(2, '0')); fs.writeFileSync(base + '.svg', svgDoc(p.body)); return { svg: base + '.svg', png: base + '.png', p }; });
  await renderAll(jobs);
  const report = [];
  for (const j of jobs) {
    const p = j.p; const img = readPNG(j.png); const dst = path.join(OUT, p.file);
    if (img.w !== W || img.h !== H) throw new Error(p.name + ': rendered ' + img.w + 'x' + img.h);
    if (p.mode === 'full') { writePNG(dst, W, H, toRGBA(img), !!p.opaque); p.top_left = [0, 0]; p.size = [W, H]; }
    else if (p.mode === 'frame') { writePNG(dst, p.frame.w, p.frame.h, crop(img, p.frame.x0, p.frame.y0, p.frame.w, p.frame.h)); p.top_left = [p.frame.x0, p.frame.y0]; p.size = [p.frame.w, p.frame.h];
      const bb = alphaBox(img); if (bb.x0 < p.frame.x0 || bb.y0 < p.frame.y0 || bb.x1 >= p.frame.x0 + p.frame.w || bb.y1 >= p.frame.y0 + p.frame.h) throw new Error(p.name + ' spills out of the car frame ' + JSON.stringify(bb)); }
    else { const bb = alphaBox(img); if (bb.x1 < 0) throw new Error(p.name + ' is empty'); const pad = 3; const x0 = bb.x0 - pad, y0 = bb.y0 - pad, w = bb.x1 - bb.x0 + 1 + pad * 2, h = bb.y1 - bb.y0 + 1 + pad * 2; writePNG(dst, w, h, crop(img, x0, y0, w, h)); p.top_left = [x0, y0]; p.size = [w, h]; }
    report.push(`${p.file} ${p.size[0]}x${p.size[1]} @${p.top_left}`);
  }
  // ------------------------------------------------------------ yerlesim.json
  const sp = (q) => [r1(q[0]), r1(q[1])];
  const rel = (p, q) => [r1(q[0] - p.top_left[0]), r1(q[1] - p.top_left[1])];
  const QY = (L.queueY0 + L.queueY1) / 2, EY = (L.exitY0 + L.exitY1) / 2;
  const slot = (x, y, yon) => ({ world: [x, y], screen: sp(P(x, y, 0)), yon });
  const byName = Object.fromEntries(pieces.map(p => [p.name, p]));
  const J = {
    canvas: [W, H],
    units: 'px, 1080x1920 tasarım çözünürlüğü; dünya birimi metre',
    projection: {
      type: 'izometrik (2:1 dimetrik), sabit kamera', K, KZ: r1(KZ), origin: [OX, OY],
      formula: 'ekran_x = OX + (x - y) * K ; ekran_y = OY + (x + y) * K / 2 - z * KZ',
      axes: '+x ekranda sağ-aşağı, +y ekranda sol-aşağı, +z yukarı',
      light: 'sol-üstten tek ışık; kısa gölgeler sağ-aşağı düşer',
      y_sort: 'Arabalar, çalışanlar ve nesneler/ altındaki her şey zemin noktalarının ekran y değerine göre sıralanır (Godot: y_sort_enabled; Sprite2D.position = anchor, offset = -anchor_in_sprite, centered = false).',
    },
    layout_world: {
      kuyruk_seridi_y: [L.queueY0, L.queueY1], alan1: L.bay1, alan2: L.bay2, cikis_seridi_y: [L.exitY0, L.exitY1], kurutma_kemeri_x: [L.dryerX, L.dryerX + 0.6],
      not: 'Akış zikzak ve hep ekranda aşağı doğru: kuyruk +x boyunca, alanlar +y boyunca, çıkış +x boyunca.',
    },
    slots: {
      dogma: slot(-14.0, QY, 'sag_asagi'), kuyruk: [-1.4, -5.35, -9.3, -13.25].map(x => slot(x, QY, 'sag_asagi')),
      donus_noktasi: slot(4.8, QY, 'sag_asagi'), alan1: slot(4.8, 6.5, 'sol_asagi'), alan2_donus: slot(9.6, QY, 'sag_asagi'), alan2: slot(9.6, 6.5, 'sol_asagi'),
      cikis_birlesme_alan1: slot(4.8, EY, 'sag_asagi'), cikis_birlesme_alan2: slot(9.6, EY, 'sag_asagi'),
      kurutma: slot(11.3, EY, 'sag_asagi'), kurutma_bekleme: slot(7.3, EY, 'sag_asagi'), cikis_ekran_disi: slot(21.0, EY, 'sag_asagi'),
      not: 'Kuyruk aralığı 3,95 m (araba 3,4 m). Dönüş noktalarında yon değişir; sağ-aşağı ↔ sol-aşağı geçişi tek karede yapılabilir ya da kısa bir yay boyunca.',
    },
    layers: [
      { file: 'arka_plan.png', z: 0, top_left: [0, 0], size: [W, H], note: 'Opak. Zemin, şeritler, 1. alan zemini, kaldırımlar, arkadaki evler, yeşil kapılı ofis, üst ağaçlar. Araba/çalışan/arayüz yok.' },
      { file: 'alan2_kilitli_zemin.png', z: 1, top_left: [0, 0], size: [W, H], note: '2. alan kilitliyken: kesik turkuaz çizgili boş zemin.' },
      { file: 'alan2_acik_zemin.png', z: 1, top_left: [0, 0], size: [W, H], note: '2. alan açılınca: 1. alanla aynı turkuaz zemin ve ızgara.' },
    ],
    sprites: pieces.filter(p => p.file.startsWith('nesneler/')).map(p => ({ file: p.file, top_left: p.top_left, size: p.size, anchor_world: p.world, anchor_screen: sp(p.anchorScreen), anchor_in_sprite: rel(p, p.anchorScreen), note: p.note })),
    extra_instances: { 'nesneler/koni.png': [[7.85, 9.7], [11.35, 3.1]].map(w => ({ anchor_world: w, anchor_screen: sp(P(w[0], w[1], 0)) })) },
    equipment_points: {
      basinc_unitesi_hortum_cikisi: { world: [7.32, 3.85, 0.5], screen: sp(P(7.32, 3.85, 0.5)) },
      kopuk_tanki_hortum_cikisi: { world: [7.0, 4.6, 0.4], screen: sp(P(7.0, 4.6, 0.4)) },
      ofis_hortum_makarasi: { world: [2.51, -2.6, 1.1], screen: sp(P(2.51, -2.6, 1.1)) },
      calisan_alan1_durulayan: { world: [7.5, 7.0], screen: sp(P(7.5, 7.0, 0)) },
      calisan_alan1_kopukleyen: { world: [6.45, 4.75], screen: sp(P(6.45, 4.75, 0)) },
      calisan_kurutma: { world: [12.7, 13.75], screen: sp(P(12.7, 13.75, 0)) },
    },
    cars: {
      frame: [FRAME.w, FRAME.h], anchor_in_frame: [FRAME.ax, FRAME.ay],
      note: 'Bütün araba katmanları aynı 480x340 çerçevede ve aynı hizada. anchor_in_frame = arabanın zemindeki merkezi. Sıra: gölge, temiz, kir (alpha ile silinir), köpük parçaları (kırpılmaz; konumu maskenin içinden seçilir, kenardan taşabilir), su bandı.',
      wash: 'Su cephesi burundan arkaya ilerler: nose_* → rear_* (çerçeve koordinatı). Kir katmanının alpha’sı bu eksen boyunca silinir; yikama_maskesi su bandını ve ıslak parlamayı arabaya kırpar; köpük taşabilsin diye kırpılmaz.',
      orientations: carMeta, colors: COLORS,
    },
    workers: pieces.filter(p => p.file.startsWith('calisanlar/')).map(p => ({ file: p.file, size: p.size, feet_in_sprite: rel(p, p.anchorScreen), hand_in_sprite: rel(p, p.meta.hand), nozzle_in_sprite: p.meta.tip ? rel(p, p.meta.tip) : null, note: p.note })),
    foam: pieces.filter(p => p.file.startsWith('kopuk/')).map(p => ({ file: p.file, size: p.size, center_in_sprite: rel(p, p.anchorScreen), note: p.note })),
    water: pieces.filter(p => p.file.startsWith('su/')).map(p => ({ file: p.file, size: p.size, center_in_sprite: rel(p, p.anchorScreen), note: p.note })),
    water_jet: { colors: { outline: INK, body: C.water, core: '#ffffff' }, widths_px: { outline: 22, body: 15, core: 5 }, shape: 'nozzle → hedef arası hafif yukarı kavisli eğri (orta nokta 22 px yukarıda)' },
    hose: { colors: { outline: INK, body: C.water }, widths_px: { outline: 15, body: 9 } },
    ui_icons: pieces.filter(p => p.file.startsWith('arayuz/')).map(p => ({ file: p.file, size: p.size })),
    palette: { ink: INK, cream: '#fbf4e4', turquoise: C.padEdge, water: C.water, yellow: C.yellow, door_green: C.door, foam: C.foam, foam_shade: C.foamShade, grass: C.grass },
    concept: 'kopuk_izometrik_konsept.png (onaylanan kare)',
  };
  fs.writeFileSync(path.join(OUT, 'yerlesim.json'), JSON.stringify(J, null, 2));
  console.log(report.join('\n'));
  console.log('pieces', pieces.length);
})();
