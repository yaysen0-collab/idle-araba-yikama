'use strict';
// Godot layers for the two approved new vehicle models (city car, service van), both directions:
// clean body per colour, aligned dirt, shadow and wash mask, all in one shared frame per model set.
// usage: node arac_katmanlar.js <out-dir> <scratch-dir>
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { spawn } = require('child_process');
const { readPNG } = require('./pngcheck.js');
const M = require('./izometrik.js');
const A = require('./arac_modelleri.js');
const { W, H, OX, OY, P, r1, polyS, INK } = M;

const OUT = path.resolve(process.argv[2]), TMP = path.resolve(process.argv[3]);
if (fs.existsSync(OUT) && fs.readdirSync(OUT).length) throw new Error('target exists: ' + OUT);
fs.mkdirSync(TMP, { recursive: true });
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const FRAME = { w: 560, h: 420, ax: 260, ay: 290 };          // the van is taller than the hatchback's 480x340 frame
const fr = { x0: OX - FRAME.ax, y0: OY - FRAME.ay };

// ---------------------------------------------------------------- PNG helpers
const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
const crc32 = (b) => { let c = 0xffffffff; for (const v of b) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc32(td)); return Buffer.concat([l, td, c]); };
function writePNG(file, w, h, rgba) {
  const raw = Buffer.alloc(h * (w * 4 + 1)); for (let y = 0; y < h; y++) rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = 6;
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
}
function cropFrame(img) {
  const out = Buffer.alloc(FRAME.w * FRAME.h * 4); let spill = 0;
  for (let y = 0; y < img.h; y++) for (let x = 0; x < img.w; x++) {
    const i = (y * img.w + x) * 4; if (img.px[i + 3] <= 2) continue;
    const fx = x - fr.x0, fy = y - fr.y0;
    if (fx < 0 || fy < 0 || fx >= FRAME.w || fy >= FRAME.h) { spill++; continue; }
    img.px.copy(out, (fy * FRAME.w + fx) * 4, i, i + 4);
  }
  return { out, spill };
}
const render = (src, png) => new Promise((res) => { const p = spawn(CHROME, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1', `--window-size=${W},${H}`, '--virtual-time-budget=3000', '--default-background-color=00000000', `--screenshot=${png}`, 'file:///' + src.replace(/\\/g, '/')], { stdio: 'ignore' }); p.on('exit', () => res()); });
async function renderAll(jobs, n = 3) {
  for (const j of jobs) if (fs.existsSync(j.png)) fs.unlinkSync(j.png);
  let i = 0; await Promise.all(Array.from({ length: n }, async () => { while (i < jobs.length) { const j = jobs[i++]; await render(j.svg, j.png); } }));
  for (let t = 0; t < 4; t++) for (const j of jobs) if (!fs.existsSync(j.png)) await render(j.svg, j.png);
  const miss = jobs.filter(j => !fs.existsSync(j.png)); if (miss.length) throw new Error('not rendered: ' + miss.map(j => j.file));
}

// ---------------------------------------------------------------- what to export
const MODELS = {
  sehir_otomobili: { fn: A.sehir, colors: { mercan: '#ef6a4c', mavi: '#2f6fe0', turuncu: '#f6a12e', yesil: '#55bf9c', mor: '#9b7fd1' }, seed: 5, kind: 'sehir' },
  servis_araci: { fn: A.servis, colors: { krem: '#ece7da', mavi: '#2f6fe0', yesil: '#55bf9c' }, seed: 7, kind: 'servis' },
};
const DIRS = { sag_asagi: 'x', sol_asagi: 'y' };
const jobs = []; const meta = {};
const job = (file, body) => { const base = path.join(TMP, 'a' + String(jobs.length).padStart(2, '0')); fs.writeFileSync(base + '.svg', `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">${body}</svg>`); jobs.push({ file, svg: base + '.svg', png: base + '.png' }); };
const rel = (q) => [r1(q[0] - fr.x0), r1(q[1] - fr.y0)];
for (const [model, d] of Object.entries(MODELS)) {
  meta[model] = { yonler: {} };
  for (const [yon, ori] of Object.entries(DIRS)) {
    const ref = d.fn(0, 0, ori, '#888888', { noShadow: true });
    const files = {};
    for (const [renk, hex] of Object.entries(d.colors)) { const f = `${model}/${model}_temiz_${renk}_${yon}.png`; job(f, d.fn(0, 0, ori, hex, { noShadow: true }).svg); files['temiz_' + renk] = f; }
    const sil = `<path d="${polyS(ref.bodyHull)}"/><path d="${polyS(ref.cabHull)}"/>`;
    files.kir = `${model}/${model}_kir_${yon}.png`; job(files.kir, `<g fill="#b8a98d" opacity="0.42">${sil}</g>` + A.dustModel(ref.toW, d.kind, d.seed, '#b8a98d') + A.wheelMud(ref.toW, ref.F, d.kind, '#b8a98d'));
    files.golge = `${model}/${model}_golge_${yon}.png`; job(files.golge, `<path d="${polyS(ref.shadowHull)}" fill="${INK}" opacity="0.2"/>`);
    files.yikama_maskesi = `${model}/${model}_yikama_maskesi_${yon}.png`; job(files.yikama_maskesi, `<g fill="#ffffff">${sil}${A.wheelMask(ref.toW, ref.F, d.kind)}</g>`);
    const L2 = ref.length / 2;
    meta[model].yonler[yon] = {
      yon: ori === 'x' ? 'sağ-aşağı (+x): kuyruk, kurulama, çıkış' : 'sol-aşağı (+y): yıkama alanları',
      burun_zemin: rel(P(...ref.toW(L2, 0, 0))), arka_zemin: rel(P(...ref.toW(-L2, 0, 0))),
      burun_yan_orta: rel(P(...ref.toW(L2, 0, ref.height * 0.4))), arka_yan_orta: rel(P(...ref.toW(-L2, 0, ref.height * 0.4))),
      dosyalar: files,
    };
    Object.assign(meta[model], { uzunluk_m: ref.length, genislik_m: ref.width, yukseklik_m: ref.height });
  }
}

(async () => {
  await renderAll(jobs);
  const report = []; const alpha = {};
  for (const j of jobs) {
    const img = readPNG(j.png); if (img.w !== W || img.h !== H || img.bpp !== 4) throw new Error(j.file + ' render ' + img.w + 'x' + img.h);
    const { out, spill } = cropFrame(img); if (spill) throw new Error(j.file + ' spills out of the frame: ' + spill + ' px');
    writePNG(path.join(OUT, j.file), FRAME.w, FRAME.h, out); alpha[j.file] = out;
  }
  // alignment checks per model and direction
  for (const [model, m] of Object.entries(meta)) for (const [yon, y] of Object.entries(m.yonler)) {
    const mask = alpha[y.dosyalar.yikama_maskesi], kir = alpha[y.dosyalar.kir];
    const clean = alpha[Object.values(y.dosyalar).find(f => f.includes('_temiz_'))];
    let kirOut = 0, kirAll = 0, maskPx = 0, cleanPx = 0, cleanOut = 0;
    for (let i = 3; i < mask.length; i += 4) {
      if (mask[i] > 128) maskPx++;
      if (kir[i] > 8) { kirAll++; if (mask[i] < 128) kirOut++; }
      if (clean[i] > 128) { cleanPx++; if (mask[i] < 128) cleanOut++; }
    }
    y.kontrol = { kir_maske_disinda_px: kirOut, kir_px: kirAll, temiz_px: cleanPx, temiz_maske_disinda_px: cleanOut, maske_px: maskPx };
    report.push(`${model} ${yon}: dirt outside mask ${kirOut}/${kirAll} px · clean outside mask ${cleanOut}/${cleanPx} px (${(100 * cleanOut / cleanPx).toFixed(1)}%: outline)`);
  }
  const J = {
    sahne_cozunurlugu: [W, H],
    kamera: 'onaylı karenin çapraz 2D açısı (yerlesim.json projeksiyonu ile aynı: K = 70, KZ = 82,6, orijin 700,600)',
    cerceve: [FRAME.w, FRAME.h], cerceve_ici_zemin_noktasi: [FRAME.ax, FRAME.ay],
    not: 'Her modelin bütün katmanları aynı 560x420 çerçevede ve aynı hizada. Sprite: centered = false, position = arabanın zemin merkezi - cerceve_ici_zemin_noktasi. Mevcut hatchback’in katmanları 480x340 çerçevede (zemin noktası 240,215): work/onayli-kare/godot-katmanlar/araclar. Sıra: gölge, temiz, kir; köpük üstte; su bandı yikama_maskesi ile kırpılır. Kirin alpha’sı burundan arkaya silinir (burun_* → arka_*).',
    sigma: { kurulama_kemeri: 'kiriş altı 2,45 m; iç genişlik 2,55 m', servis_araci: 'yükseklik 2,15 m (tepe lambası), genişlik 1,8 m' },
    modeller: meta,
  };
  fs.writeFileSync(path.join(OUT, 'yerlesim.json'), JSON.stringify(J, null, 2));
  console.log(report.join('\n'));
  console.log('files', jobs.length);
})();
