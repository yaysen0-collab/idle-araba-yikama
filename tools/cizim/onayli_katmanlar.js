'use strict';
// Köpük Mahallesi — Godot layers of the APPROVED frame (work/onayli-kare/onayli_kare_arayuzlu_onizleme.png).
// Same source as that frame: izometrik.js (scene), the first layer settings (iso_katmanlar_v1 / iso_onizleme_v1)
// and arayuz_katmani.js (UI). Nothing is redrawn: each piece is the same SVG, rendered alone and cropped.
// usage: node onayli_katmanlar.js <out-dir> <scratch-dir> <approved.png>
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { spawn } = require('child_process');
const { readPNG } = require('./pngcheck.js');
const M = require('./izometrik.js');
const { W, H, K, KZ, OX, OY, P, r1, ps, INK, C, o, car, dust, foamCluster, worker, lance, tipOf, ground, rectG, GROUND, items, L, seed, rnd, polyS } = M;

const OUT = path.resolve(process.argv[2]);
const TMP = path.resolve(process.argv[3]);
const APPROVED = path.resolve(process.argv[4]);
if (fs.existsSync(OUT) && fs.readdirSync(OUT).length) throw new Error('target exists and is not empty: ' + OUT);
for (const d of ['', 'cevre', 'istasyon', 'araclar', 'kopuk', 'su', 'calisanlar', 'arayuz']) fs.mkdirSync(path.join(OUT, d), { recursive: true });
fs.mkdirSync(TMP, { recursive: true });
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const STYLE = `<style>.t{font-family:'Segoe UI Black','Arial Rounded MT Bold','Trebuchet MS',sans-serif;font-weight:900}</style>`;
const svgDoc = (body, defs = '') => `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">${STYLE}<defs>${defs}</defs>${body}</svg>`;

// ---------------------------------------------------------------- PNG helpers
const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
const crc32 = (buf) => { let c = 0xffffffff; for (const b of buf) c = CRC[(c ^ b) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (type, data) => { const len = Buffer.alloc(4); len.writeUInt32BE(data.length); const td = Buffer.concat([Buffer.from(type, 'ascii'), data]); const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td)); return Buffer.concat([len, td, crc]); };
function writePNG(file, w, h, rgba, opaque = false) {
  const bpp = opaque ? 3 : 4; const raw = Buffer.alloc(h * (w * bpp + 1));
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const i = (y * w + x) * 4, j = y * (w * bpp + 1) + 1 + x * bpp; raw[j] = rgba[i]; raw[j + 1] = rgba[i + 1]; raw[j + 2] = rgba[i + 2]; if (!opaque) raw[j + 3] = rgba[i + 3]; }
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = opaque ? 2 : 6;
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
}
const toRGBA = (img) => { if (img.bpp === 4) return img.px; const o = Buffer.alloc(img.w * img.h * 4); for (let i = 0; i < img.w * img.h; i++) { o[i * 4] = img.px[i * 3]; o[i * 4 + 1] = img.px[i * 3 + 1]; o[i * 4 + 2] = img.px[i * 3 + 2]; o[i * 4 + 3] = 255; } return o; };
function crop(img, x0, y0, w, h) { const src = toRGBA(img); const out = Buffer.alloc(w * h * 4); for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const sx = x + x0, sy = y + y0; if (sx < 0 || sy < 0 || sx >= img.w || sy >= img.h) continue; src.copy(out, (y * w + x) * 4, (sy * img.w + sx) * 4, (sy * img.w + sx) * 4 + 4); } return out; }
function alphaBox(img) { const src = toRGBA(img); let x0 = img.w, y0 = img.h, x1 = -1, y1 = -1; for (let y = 0; y < img.h; y++) for (let x = 0; x < img.w; x++) if (src[(y * img.w + x) * 4 + 3] > 2) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; } return { x0, y0, x1, y1 }; }
const render = (src, png, w = W, h = H) => new Promise((res) => { const p = spawn(CHROME, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--allow-file-access-from-files', '--force-device-scale-factor=1', `--window-size=${w},${h}`, '--virtual-time-budget=3000', '--default-background-color=00000000', `--screenshot=${png}`, 'file:///' + src.replace(/\\/g, '/')], { stdio: 'ignore' }); p.on('exit', () => res()); });
async function renderAll(jobs, n = 3) {
  for (const j of jobs) if (fs.existsSync(j.png)) fs.unlinkSync(j.png);
  let i = 0; await Promise.all(Array.from({ length: n }, async () => { while (i < jobs.length) { const j = jobs[i++]; await render(j.svg, j.png); } }));
  for (let t = 0; t < 4; t++) for (const j of jobs) if (!fs.existsSync(j.png)) await render(j.svg, j.png);
  const miss = jobs.filter(j => !fs.existsSync(j.png)); if (miss.length) throw new Error('not rendered: ' + miss.map(j => j.p.file));
}

// ---------------------------------------------------------------- pieces
const pieces = [];   // {file, body, defs, mode: full|bbox|frame, anchor (screen point), group, note, opaque}
const add = (p) => { pieces.push(p); return p; };
const sect = (name) => { const m = GROUND.match(new RegExp(`<!--${name}-->([\\s\\S]*?)<!--\\/${name}-->`)); if (!m) throw new Error('no section ' + name); return m[1]; };
const strip = (g, ...names) => names.reduce((a, n) => a.replace(new RegExp(`<!--${n}-->[\\s\\S]*?<!--\\/${n}-->`), ''), g);

// 1) fixed environment
const bgItems = items.filter(i => i[2] === 'bg').sort((a, b) => a[0] - b[0]).map(i => i[1]).join('');
add({ file: 'cevre/arka_plan.png', body: strip(GROUND, 'alan1', 'alan2', 'kurutma', 'birikinti') + bgItems, mode: 'full', opaque: true, group: 'cevre',
  note: 'Opak. Yol, zemin, kaldırımlar, arkadaki evler, yeşil kapılı ofis, ofis saksıları, üst ağaçlar. İstasyon zeminleri, araç, çalışan, köpük, su ve arayüz yok.' });
const OBJ = {
  agac_bahce: ['cevre', [-1.6, 6.6], 'bahçe ağacı'], saksi_bahce: ['cevre', [0.8, 3.6], 'bahçe saksısı'], bank: ['cevre', [0.7, 9.15], 'bank'],
  lamba: ['cevre', [8.2, 14.2], 'sokak lambası'], agac_alt_1: ['cevre', [4.0, 15.4], 'alt ağaç (sol kenarda kesik: yalnız görünen dilim)'],
  agac_alt_2: ['cevre', [9.6, 17.0], 'alt ağaç'], agac_alt_3: ['cevre', [19.5, 16.8], 'alt ağaç'], koni: ['cevre', [7.85, 9.7], 'trafik konisi (2. alan kilitliyken)'],
  ray_arka: ['istasyon', [2.6, 3.15], '1. alanın sarı rayı: uzak direk + kiriş + püskürtme uçları (arabanın arkasında)'],
  ray_on_direk: ['istasyon', [2.6, 9.65], 'rayın yakın direği'],
  basinc_unitesi: ['istasyon', [7.32, 3.7], 'sarı basınç ünitesi'], kopuk_tanki: ['istasyon', [7.31, 4.87], 'köpük tankı'],
  kemer_arka_direk: ['istasyon', [11.27, 10.15], 'kurutma kemeri uzak direk + gölge: arabanın ARKASINDA'],
  kemer_kiris: ['istasyon', [11.6, 11.6], 'kurutma kemeri üst kirişi ve üfleme uçları: altından geçen arabanın ÖNÜNDE'],
  kemer_on_direk: ['istasyon', [11.27, 13.1], 'kurutma kemeri yakın direği: geçen arabanın ÖNÜNDE'],
};
const seen = {};
for (const [, svg, name] of items) {
  if (!OBJ[name] || seen[name]) continue;
  if (name === 'koni' && svg.includes('cx="1287')) continue;          // the second cone is off screen
  seen[name] = 1; const [g, w, note] = OBJ[name];
  add({ file: `${g}/${name}.png`, body: svg, mode: 'bbox', anchor: P(w[0], w[1], 0), world: w, group: g, note, sort: true });
}
// 2) station floors
add({ file: 'istasyon/alan1_zemin.png', body: sect('alan1'), mode: 'bbox', group: 'istasyon', note: '1. yıkama alanının turkuaz zemini ve ızgarası (zemin katmanı, arabaların altında)' });
add({ file: 'istasyon/alan1_su_birikintisi.png', body: sect('birikinti'), mode: 'bbox', group: 'istasyon', note: '1. alandaki su birikintileri (zemin katmanı)' });
add({ file: 'istasyon/alan2_kilitli_zemin.png', body: sect('alan2'), mode: 'bbox', group: 'istasyon', note: '2. alan kilitliyken kesik çizgili zemin (onaylı karede görünen)' });
{
  const [x0, y0, x1, y1] = L.bay2; let s = '';
  s += ground(rectG(x0, y0, x1, y1), C.pad, `stroke="${C.padEdge}" stroke-width="10"`);
  s += ground(rectG(x0, y0, x1, y1), 'none', `stroke="${INK}" stroke-width="4"`);
  s += ground(rectG(x0 + 1.6, y0 + 0.5, x0 + 2.4, y1 - 0.5), M.mix(C.pad, C.padEdge, 0.35));
  for (let y = y0 + 0.7; y < y1 - 0.6; y += 0.35) s += `<path d="M${ps(P(x0 + 1.7, y))}L${ps(P(x0 + 2.3, y))}" stroke="${M.mix(C.padEdge, INK, 0.3)}" stroke-width="3"/>`;
  add({ file: 'istasyon/alan2_acik_zemin.png', body: s, mode: 'bbox', group: 'istasyon', note: '2. alan açılınca (onaylı karede yok; 1. alanla aynı çizim)' });
}
add({ file: 'istasyon/kurutma_zemini.png', body: sect('kurutma'), mode: 'bbox', group: 'istasyon', note: 'kurutma kemerinin altındaki sarı çizgili zemin' });

// 3) cars: one 480x340 frame for every car layer
const FRAME = { w: 480, h: 340, ax: 240, ay: 215 };
const COLORS = { mavi: '#2f6fe0', turuncu: '#f6a12e', mercan: '#ef6a4c', yesil: '#55bf9c', mor: '#9b7fd1' };
const ORIENT = { sag_asagi: 'x', sol_asagi: 'y' };
const frame = { x0: OX - FRAME.ax, y0: OY - FRAME.ay, w: FRAME.w, h: FRAME.h };
const carMeta = {};
const refs = {};
for (const [yon, ori] of Object.entries(ORIENT)) {
  const ref = refs[yon] = car(0, 0, ori, '#888888', { noShadow: true });
  const rel = (q) => [r1(q[0] - frame.x0), r1(q[1] - frame.y0)];
  carMeta[yon] = { yon: ori === 'x' ? 'sağ-aşağı (+x): kuyruk, kurutma, çıkış' : 'sol-aşağı (+y): yıkama alanları',
    burun_zemin: rel(P(...ref.toW(1.75, 0, 0))), arka_zemin: rel(P(...ref.toW(-1.75, 0, 0))), dosyalar: {} };
  for (const [renk, hex] of Object.entries(COLORS)) { const f = `araclar/araba_temiz_${renk}_${yon}.png`; add({ file: f, body: car(0, 0, ori, hex, { noShadow: true }).svg, mode: 'frame', group: 'araclar' }); carMeta[yon].dosyalar['temiz_' + renk] = f; }
  const sil = `<path d="${polyS(ref.bodyHull)}"/><path d="${polyS(ref.cabHull)}"/>`;
  const g = `araclar/araba_golge_${yon}.png`, k = `araclar/araba_kir_${yon}.png`, m = `araclar/araba_yikama_maskesi_${yon}.png`;
  add({ file: g, body: `<path d="${polyS(ref.shadowHull)}" fill="${INK}" opacity="0.2"/>`, mode: 'frame', group: 'araclar' });
  add({ file: k, body: `<g fill="#b8a98d" opacity="0.42">${sil}</g>` + dust(ref.toW, 21, '#b8a98d'), mode: 'frame', group: 'araclar' });
  add({ file: m, body: `<g fill="#ffffff">${sil}</g>`, mode: 'frame', group: 'araclar' });
  Object.assign(carMeta[yon].dosyalar, { golge: g, kir: k, yikama_maskesi: m });
}

// 4) foam and water exactly as in the approved frame
const CX = 540, CY = 960;
const cluster = (n, rx, ry, rmin, rmax, sd) => { seed(sd); const cs = []; for (let i = 0; i < n; i++) { const a = rnd(0, Math.PI * 2), r = Math.sqrt(rnd()); cs.push([CX + Math.cos(a) * rx * r, CY + Math.sin(a) * ry * r, rnd(rmin, rmax)]); } cs.sort((p, q) => p[1] - q[1]); return cs; };
const FOAM = { kopuk_1: cluster(3, 14, 10, 12, 17, 3), kopuk_2: cluster(5, 24, 16, 13, 20, 5), kopuk_3: cluster(8, 38, 24, 15, 24, 7), kopuk_4: cluster(12, 56, 32, 16, 27, 9), kopuk_5: cluster(7, 46, 14, 11, 17, 11), kopuk_6: cluster(10, 30, 40, 14, 22, 13) };
for (const [n, cs] of Object.entries(FOAM)) add({ file: `kopuk/${n}.png`, body: foamCluster(cs), mode: 'bbox', anchor: [CX, CY], group: 'kopuk', note: 'tek köpük öbeği (Godot’ta araba üstüne damga)' });
const V1DIR = process.env.V1DIR; const V1 = fs.readFileSync(path.join(V1DIR, 'onizleme.html'), 'utf8').split('\n');
const v1el = (needle) => { const l = V1.find(x => x.includes(needle)); if (!l) throw new Error('v1 element ' + needle); return l; };
const iso = (line) => `<!doctype html><html><head><meta charset="utf-8"><base href="file:///${V1DIR.replace(/\\/g, '/')}/"><style>body{margin:0;background:transparent}</style></head><body><div style="position:relative;width:1080px;height:1920px;overflow:hidden">${line}</div></body></html>`;
// the foam on the washed car: the same stamps the approved frame used, clipped to the car silhouette
const BAY = [4.8, 6.5];
const STAMPS = [['kopuk_4', 4.8, 5.4, 1.55], ['kopuk_3', 4.5, 6.1, 1.55], ['kopuk_3', 5.1, 5.9, 1.55], ['kopuk_4', 4.8, 4.95, 0.95], ['kopuk_6', 5.7, 5.2, 0.6], ['kopuk_5', 5.7, 5.95, 0.6], ['kopuk_2', 5.7, 6.4, 0.75], ['kopuk_3', 5.62, 5.6, 1.15]];
{
  const bay = car(BAY[0], BAY[1], 'y', '#888888', { noShadow: true });
  const clip = `<clipPath id="kf"><path d="${polyS(bay.bodyHull)}"/><path d="${polyS(bay.cabHull)}"/></clipPath>`;
  let g = '';
  for (const [n, x, y, z] of STAMPS) { const p = P(x, y, z); g += `<g transform="translate(${r1(p[0] - CX)},${r1(p[1] - CY)})">${foamCluster(FOAM[n])}</g>`; }
  add({ file: 'kopuk/alan1_araba_kopugu.png', html: iso(v1el('mask-image')), mode: 'bbox', group: 'kopuk', note: 'onaylı karedeki yıkanan arabanın köpüğü (araba siluetine kırpılmış, tek parça)' });
}
{ seed(77); const cs = []; for (let i = 0; i < 12; i++) cs.push([CX - 110 + i * 20 + rnd(-4, 4), CY + i * 9 + rnd(-3, 3), rnd(9, 14)]); const zp = P(5.95, 5.6, 0); const anchor = [CX, CY + 50];
  add({ file: 'kopuk/kopuk_zemin.png', html: iso(v1el('kopuk/kopuk_zemin.png')), mode: 'bbox', group: 'kopuk', note: 'yıkanan arabanın yanından yere akan köpük (onaylı karedeki yerinde)' }); }

// 5) workers: body and handheld equipment as separate layers (equipment sits UNDER the body: the hand overlaps it)
const WK = {
  durulayan: { world: [6.8, 8.85], hand: [-30, -0.98], dir: [-140, -46], col: '#c9cfd8', flip: true, alet: 'lans_durulama', note: 'durulayan çalışan' },
  kopukleyen: { world: [6.45, 4.75], hand: [-30, -1.0], dir: [-120, -60], col: C.yellow, flip: true, alet: 'lans_kopuk', note: 'köpükleyen çalışan' },
  havlu_sallayan: { world: [12.7, 13.75], hand: [44, -1.5], towel: true, alet: 'havlu', note: 'kurutma çıkışında havlu sallayan çalışan' },
};
const workerMeta = {};
for (const [name, d] of Object.entries(WK)) {
  const feetS = P(d.world[0], d.world[1], 0); const feet = P(0, 0, 0); const shift = [feetS[0] - feet[0], feetS[1] - feet[1]]; const hand = [feet[0] + d.hand[0], feet[1] + d.hand[1] * KZ];
  let tool, tip = null;
  if (d.dir) { const target = [hand[0] + d.dir[0], hand[1] + d.dir[1]]; tool = lance(target, d.col); tip = tipOf(hand, target); }
  else tool = (h) => `<path d="M${r1(h[0] - 6)},${r1(h[1] - 4)}l34,-10l8,34l-30,10Z" fill="${C.water}" ${o(3.5)}/>`;
  add({ file: `calisanlar/${name}.png`, body: worker(0, 0, { flip: d.flip, hand }), mode: 'bbox', anchor: feet, shift, world: d.world, group: 'calisanlar', note: d.note + ' (elindeki alet ayrı)', sort: true });
  add({ file: `calisanlar/${d.alet}.png`, body: tool(hand), mode: 'bbox', anchor: feet, shift, world: d.world, group: 'calisanlar', note: d.towel ? 'kurulama havlusu' : 'lans (hortum ucu)', under: `calisanlar/${name}.png` });
  const sh = (q) => q && [q[0] + shift[0], q[1] + shift[1]];
  workerMeta[name] = { feet: feetS, hand: sh(hand), tip: sh(tip) };
}
// rinse jet and splash exactly where the approved frame has them
{
  const tip = workerMeta.durulayan.tip; const hit = P(5.68, 6.62, 0.72); const mid = [(tip[0] + hit[0]) / 2, (tip[1] + hit[1]) / 2 - 22];
  const d = `M${ps(tip)}Q${ps(mid)} ${ps(hit)}`;
  add({ file: 'su/su_jeti.png', html: iso(v1el('<svg')), mode: 'bbox', group: 'su', note: 'durulayanın lansından arabaya su jeti (Godot’ta Line2D ile de çizilebilir: renk ve kalınlıklar aşağıda)', meta: { from: [460, 1044.95], to: hit } });
  add({ file: 'su/su_sicramasi.png', html: iso(v1el('su/su_sicramasi.png')), mode: 'bbox', anchor: hit, group: 'su', note: 'jetin çarptığı yerdeki damlalar' });
}
const star = (p, r) => `<path d="M${p[0]},${p[1] - r}Q${p[0]},${p[1]} ${p[0] + r},${p[1]}Q${p[0]},${p[1]} ${p[0]},${p[1] + r}Q${p[0]},${p[1]} ${p[0] - r},${p[1]}Q${p[0]},${p[1]} ${p[0]},${p[1] - r}Z" fill="#ffffff" ${o(3)}/>`;
add({ file: 'su/parilti.png', body: star([CX, CY], 20), mode: 'bbox', anchor: [CX, CY], group: 'su', note: 'temiz araba parıltısı' });
add({ file: 'su/su_damlasi.png', body: `<path d="M${CX},${CY - 16}q10,16 0,26q-10,-10 0,-26Z" fill="${C.waterLight}" ${o(2.5)}/>`, mode: 'bbox', anchor: [CX, CY], group: 'su', note: 'tek damla (onaylı karede yok, animasyon için)' });

// 6) UI without numbers or words (same geometry as arayuz_katmani.js)
const CREAM = '#fbf4e4', TEAL = '#34c3b9', TEAL_DARK = '#1f9e95', YEL = '#f6c533';
const gx = 186, gy = 40, gw = 510, gh = 92, bx = 330, by = 1748, bw = 420, bh = 116;
add({ file: 'arayuz/ust_cubuk_zemin.png', body: `<rect x="${gx}" y="${gy + 6}" width="${gw}" height="${gh}" rx="46" fill="${INK}" opacity="0.22"/><rect x="${gx}" y="${gy}" width="${gw}" height="${gh}" rx="46" fill="${CREAM}" ${o(5)}/><path d="M${gx + 258},${gy + 18}V${gy + 74}" stroke="${INK}" stroke-width="3" opacity="0.3"/>`, mode: 'bbox', group: 'arayuz', note: 'üst gelir çubuğu zemini + ayırıcı, rakamsız' });
add({ file: 'arayuz/ikon_bakiye.png', body: `<circle cx="${gx + 50}" cy="${gy + 46}" r="28" fill="${YEL}" ${o(4)}/><text x="${gx + 50}" y="${gy + 58}" class="t" font-size="34" text-anchor="middle" fill="${INK}">₺</text>`, mode: 'bbox', group: 'arayuz', note: 'bakiye simgesi (₺ işareti simgenin parçası, rakam değil)' });
add({ file: 'arayuz/ikon_gelir.png', body: `<path d="M${gx + 282},${gy + 60}l16,-16l11,11l20,-20" fill="none" stroke="${TEAL_DARK}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/><path d="M${gx + 318},${gy + 34}h13v13" fill="none" stroke="${TEAL_DARK}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>`, mode: 'bbox', group: 'arayuz', note: 'dakikalık gelir simgesi' });
add({ file: 'arayuz/gelistir_zemin.png', body: `<rect x="${bx}" y="${by + 8}" width="${bw}" height="${bh}" rx="58" fill="${INK}" opacity="0.25"/><rect x="${bx}" y="${by}" width="${bw}" height="${bh}" rx="58" fill="${TEAL}" ${o(6)}/><rect x="${bx + 14}" y="${by + 12}" width="${bw - 28}" height="${bh / 2 - 12}" rx="${bh / 4}" fill="#ffffff" opacity="0.18"/>`, mode: 'bbox', group: 'arayuz', note: 'Geliştir düğmesinin zemini (gölge ve parlama dahil), yazısız' });
add({ file: 'arayuz/gelistir_ikon.png', body: `<circle cx="${bx + 70}" cy="${by + bh / 2}" r="34" fill="${CREAM}" ${o(4.5)}/><path d="M${bx + 70},${by + bh / 2 + 18}V${by + bh / 2 - 16}M${bx + 56},${by + bh / 2 - 3}l14,-14l14,14" fill="none" stroke="${INK}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>`, mode: 'bbox', group: 'arayuz', note: 'Geliştir düğmesinin ok simgesi' });
{ const c = P(9.6, 6.4, 0); const src = path.resolve('out/onayli_kare/katmanlar_v1/arayuz/alan2_arti.png'); const im = readPNG(src);
  add({ file: 'arayuz/alan2_arti.png', mode: 'copy', src, pos: [c[0] - im.w / 2, c[1] - 8 - 56 - 3], size: [im.w, im.h], group: 'arayuz', note: '2. alan artısı (dokunulabilir düğme)' }); }
const TEXT = [
  { id: 'bakiye', ornek: '2.480', x: gx + 92, baseline: gy + 62, size: 46, color: INK, align: 'left' },
  { id: 'dakikalik_gelir', ornek: '450/dk', x: gx + 344, baseline: gy + 60, size: 34, color: INK, align: 'left' },
  { id: 'gelistir_yazisi', ornek: 'Geliştir', x: bx + 250, baseline: by + 76, size: 52, color: CREAM, outline: INK, outline_px: 9, align: 'center' },
];

// ---------------------------------------------------------------- render, crop
(async () => {
  for (const p of pieces.filter(p => p.mode === 'copy')) fs.copyFileSync(p.src, path.join(OUT, p.file));
  const jobs = pieces.filter(p => p.mode !== 'copy').map((p, i) => { const base = path.join(TMP, 'p' + String(i).padStart(2, '0')); const ext = p.html ? '.html' : '.svg'; fs.writeFileSync(base + ext, p.html || svgDoc(p.body, p.defs || '')); return { svg: base + ext, png: base + '.png', p }; });
  await renderAll(jobs);
  for (const j of jobs) {
    const p = j.p, img = readPNG(j.png), dst = path.join(OUT, p.file);
    if (img.w !== W || img.h !== H) throw new Error(p.file + ' rendered ' + img.w + 'x' + img.h);
    if (p.mode === 'full') { writePNG(dst, W, H, toRGBA(img), !!p.opaque); p.pos = [0, 0]; p.size = [W, H]; continue; }
    if (p.mode === 'frame') {
      const bb = alphaBox(img); if (bb.x0 < frame.x0 || bb.y0 < frame.y0 || bb.x1 >= frame.x0 + frame.w || bb.y1 >= frame.y0 + frame.h) throw new Error(p.file + ' spills out of the car frame');
      writePNG(dst, frame.w, frame.h, crop(img, frame.x0, frame.y0, frame.w, frame.h)); p.pos = [frame.x0, frame.y0]; p.size = [frame.w, frame.h]; continue;
    }
    const bb = alphaBox(img); if (bb.x1 < 0) throw new Error(p.file + ' is empty');
    const x0 = bb.x0 - 2, y0 = bb.y0 - 2, w = bb.x1 - bb.x0 + 5, h = bb.y1 - bb.y0 + 5;
    writePNG(dst, w, h, crop(img, x0, y0, w, h)); p.pos = [x0, y0]; p.size = [w, h];
    if (p.shift) { p.pos = [x0 + p.shift[0], y0 + p.shift[1]]; p.anchor = [p.anchor[0] + p.shift[0], p.anchor[1] + p.shift[1]]; }
  }
  const byFile = Object.fromEntries(pieces.map(p => [p.file, p]));
  const sp = (q) => [r1(q[0]), r1(q[1])];

  // ------------------------------------------------------------ the approved frame as a draw list
  // ground layers in fixed order, then everything that stands (cars, workers, objects) sorted by its ground point's screen y,
  // then UI. This is exactly the order the approved frame was composed in.
  const scene = [];
  const put = (file, pos, sortY, note) => scene.push({ dosya: file, konum: sp(pos), sira_y: sortY == null ? null : r1(sortY), not: note });
  const QY = (L.queueY0 + L.queueY1) / 2, EY = (L.exitY0 + L.exitY1) / 2;
  const sorted = [];
  const sput = (file, pos, sortY, note) => sorted.push({ dosya: file, konum: sp(pos), sira_y: Math.round(sortY * 1000) / 1000, not: note });
  for (const p of pieces.filter(p => p.sort)) sput(p.file, p.pos, p.anchor[1]);
  for (const p of pieces.filter(p => p.under)) { const body = byFile[p.under]; sput(p.file, p.pos, body.anchor[1] - 0.01, 'çalışanın altında'); }
  const carAt = (x, y, yon, renk, dirty, note) => { const a = P(x, y, 0); const tl = [a[0] - FRAME.ax, a[1] - FRAME.ay]; const D = carMeta[yon].dosyalar;
    sput(D.golge, tl, a[1], note + ' · gölge'); sput(D['temiz_' + renk], tl, a[1] + 0.0001, note + ' · temiz'); if (dirty) sput(D.kir, tl, a[1] + 0.0002, note + ' · kir'); return a; };
  carAt(-9.3, QY, 'sag_asagi', 'mor', true, 'bekleme 3');
  carAt(-5.35, QY, 'sag_asagi', 'yesil', true, 'bekleme 2');
  carAt(-1.4, QY, 'sag_asagi', 'mercan', true, 'bekleme 1');
  const bayA = carAt(BAY[0], BAY[1], 'sol_asagi', 'mavi', false, 'yıkama (1. alan)');
  sput('kopuk/alan1_araba_kopugu.png', byFile['kopuk/alan1_araba_kopugu.png'].pos, bayA[1] + 0.5, 'yıkanan arabanın köpüğü');
  sput('kopuk/kopuk_zemin.png', byFile['kopuk/kopuk_zemin.png'].pos, bayA[1] - 1, 'yere akan köpük');
  const rf = workerMeta.durulayan.feet;
  sput('su/su_jeti.png', byFile['su/su_jeti.png'].pos, rf[1] + 0.1, 'su jeti');
  sput('su/su_sicramasi.png', byFile['su/su_sicramasi.png'].pos, rf[1] + 0.2, 'sıçrama');
  const exA = carAt(13.95, EY, 'sag_asagi', 'turuncu', false, 'çıkış (kurutmadan çıkan)');
  const pa = byFile['su/parilti.png'];
  for (const [x, y, z] of [[14.15, 11.8, 1.8], [15.45, 12.5, 1.15]]) { const p = P(x, y, z); sput('su/parilti.png', [p[0] - (pa.anchor[0] - pa.pos[0]), p[1] - (pa.anchor[1] - pa.pos[1])], exA[1] + 0.3, 'parıltı'); }
  sorted.sort((a, b) => a.sira_y - b.sira_y);
  put('cevre/arka_plan.png', [0, 0], null, 'z 0');
  for (const f of ['istasyon/alan1_zemin.png', 'istasyon/kurutma_zemini.png', 'istasyon/alan1_su_birikintisi.png', 'istasyon/alan2_kilitli_zemin.png']) put(f, byFile[f].pos, null, 'zemin');
  scene.push(...sorted);
  for (const f of ['arayuz/alan2_arti.png', 'arayuz/ust_cubuk_zemin.png', 'arayuz/ikon_bakiye.png', 'arayuz/ikon_gelir.png', 'arayuz/gelistir_zemin.png', 'arayuz/gelistir_ikon.png']) put(f, byFile[f].pos, null, 'arayüz');

  const pt = (name, x, y, yon, note) => ({ ad: name, dunya: [x, y], ekran: sp(P(x, y, 0)), yon, not: note });
  const J = {
    kaynak: { onayli_kare: 'work/onayli-kare/onayli_kare_arayuzlu_onizleme.png', cizim: 'izometrik.js + iso_katmanlar_v1.js / iso_onizleme_v1.js + arayuz_katmani.js (oturum klasörü)', not: 'Bütün parçalar onaylı kareyi üreten aynı çizimden tek tek dışa aktarıldı; hiçbiri yeniden çizilmedi.' },
    sahne_cozunurlugu: [W, H],
    birim: 'px (1080x1920); dünya birimi metre',
    projeksiyon: { tur: 'sabit çapraz 2D (2:1 izometrik)', K, KZ: r1(KZ), orijin: [OX, OY], formul: 'ekran_x = OX + (x - y) * K ; ekran_y = OY + (x + y) * K / 2 - z * KZ', eksenler: '+x sağ-aşağı, +y sol-aşağı, +z yukarı' },
    cizim_sirasi: 'Önce "zemin" katmanları sabit sırayla; sonra ayakta duran her şey (araba katmanları, çalışanlar, aletler, kemer/ray parçaları, ağaçlar...) sira_y değerine göre küçükten büyüğe (Godot: y_sort_enabled, Sprite2D.position = konum, centered = false, y-sort noktası = sira_y); en üstte arayüz. "sahne" listesi onaylı kareyi bu sırayla birebir kurar.',
    sahne: scene,
    katmanlar: pieces.map(p => ({ dosya: p.file, grup: p.group, konum: p.pos, boyut: p.size, ...(p.anchor ? { zemin_noktasi: sp(p.anchor), zemin_noktasi_sprite_icinde: [r1(p.anchor[0] - p.pos[0]), r1(p.anchor[1] - p.pos[1])] } : {}), ...(p.world ? { dunya: p.world } : {}), ...(p.under ? { altinda_kaldigi: p.under } : {}), ...(p.note ? { not: p.note } : {}) })),
    araclar: { cerceve: [FRAME.w, FRAME.h], cerceve_ici_zemin_noktasi: [FRAME.ax, FRAME.ay], sira: 'gölge, temiz, kir; köpük üstte; su bandı yikama_maskesi ile kırpılır', yikama: 'Kir katmanının alpha’sı burundan arkaya silinir (burun_zemin → arka_zemin, çerçeve koordinatı).', yonler: carMeta, renkler: COLORS },
    calisanlar: Object.fromEntries(Object.entries(workerMeta).map(([n, m]) => [n, { govde: `calisanlar/${n}.png`, alet: `calisanlar/${WK[n].alet}.png`, ayak: sp(m.feet), el: sp(m.hand), ...(m.tip ? { lans_ucu: sp(m.tip) } : {}), dunya: WK[n].world }])),
    su_jeti: { baslangic: sp(byFile['su/su_jeti.png'].meta.from), bitis: sp(byFile['su/su_jeti.png'].meta.to), renkler: { dis: INK, govde: C.water, cekirdek: '#ffffff' }, kalinlik_px: { dis: 22, govde: 15, cekirdek: 5 }, egri: 'orta nokta 22 px yukarıda (quadratic)' },
    noktalar: {
      not: 'Araç zemin merkezi. yon = araba katmanının yönü.',
      giris: pt('giris', -14.0, QY, 'sag_asagi', 'ekran dışından kuyruğa giriş'),
      bekleme: [-1.4, -5.35, -9.3, -13.25].map((x, i) => pt('bekleme_' + (i + 1), x, QY, 'sag_asagi', i < 3 ? 'onaylı karede dolu' : 'ekran dışında')),
      alan1_donus: pt('alan1_donus', 4.8, QY, 'sag_asagi→sol_asagi', 'kuyruktan 1. alana dönüş'),
      yikama_alan1: pt('yikama_alan1', BAY[0], BAY[1], 'sol_asagi', 'onaylı karede mavi araba'),
      alan2_donus: pt('alan2_donus', 9.6, QY, 'sag_asagi→sol_asagi', '2. alan açılınca'),
      yikama_alan2: pt('yikama_alan2', 9.6, 6.5, 'sol_asagi', '2. alan açılınca'),
      cikis_seridine_donus_alan1: pt('cikis_seridine_donus_alan1', 4.8, EY, 'sol_asagi→sag_asagi', ''),
      cikis_seridine_donus_alan2: pt('cikis_seridine_donus_alan2', 9.6, EY, 'sol_asagi→sag_asagi', ''),
      kurulama_bekleme: pt('kurulama_bekleme', 7.3, EY, 'sag_asagi', 'kemerin önünde sıra'),
      kurulama: pt('kurulama', 11.3, EY, 'sag_asagi', 'kemerin altında'),
      cikis: pt('cikis', 13.95, EY, 'sag_asagi', 'onaylı karede turuncu araba'),
      cikis_ekran_disi: pt('cikis_ekran_disi', 21.0, EY, 'sag_asagi', 'sağ kenardan çıkış'),
    },
    arayuz_metinleri: { not: 'Godot’ta gerçek metin (Label). x = sol kenar ya da merkez (align), baseline = yazı taban çizgisi. Onaylı karede yazı tipi Segoe UI Black (900); iOS’a gömülemez, aynı kalınlıkta açık lisanslı bir yazı tipi seçilmeli.', metinler: TEXT },
    eksik: ['Hortum: onaylı karede çalışanlarla ekipman arasında hortum çizgisi yok; bu yüzden hortum katmanı yok. Godot’ta su_jeti renkleriyle Line2D çizilebilir.'],
  };
  fs.writeFileSync(path.join(OUT, 'yerlesim.json'), JSON.stringify(J, null, 2));

  // ------------------------------------------------------------ recompose from yerlesim.json and compare
  const esc = (t) => t.replace(/&/g, '&amp;').replace(/</g, '&lt;');
  let html = `<!doctype html><html><head><meta charset="utf-8"><style>body{margin:0}img{position:absolute}</style></head><body><div style="position:relative;width:${W}px;height:${H}px;overflow:hidden">`;
  for (const e of scene) html += `<img src="${e.dosya}" style="left:${e.konum[0]}px;top:${e.konum[1]}px">`;
  let tx = '';
  for (const t of TEXT) tx += `<text x="${t.x}" y="${t.baseline}" class="t" font-size="${t.size}" fill="${t.color}"${t.align === 'center' ? ' text-anchor="middle"' : ''}${t.outline ? ` stroke="${t.outline}" stroke-width="${t.outline_px}" paint-order="stroke" stroke-linejoin="round"` : ''}>${esc(t.ornek)}</text>`;
  html += `<svg style="position:absolute;left:0;top:0" width="${W}" height="${H}">${STYLE}${tx}</svg></div></body></html>`;
  fs.writeFileSync(path.join(OUT, 'onizleme.html'), html);
  console.log('pieces', pieces.length, 'scene', scene.length);
})();
