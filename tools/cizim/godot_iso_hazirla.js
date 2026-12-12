'use strict';
// Copies the approved isometric layers and the vehicle layers into the Godot project and writes
// assets/izometrik/arac_modelleri.json (frames, reference points, wash-sweep ranges per model and direction).
// Source folders are only read.
const fs = require('fs');
const path = require('path');
const { readPNG } = require('./pngcheck.js');
// the folder that holds this repository (kopuk-mahallesi) and the approved source frames; WORK_DIR overrides it
const WORK = process.env.WORK_DIR || path.resolve(__dirname, '..', '..', '..');
const SCENE_SRC = WORK + '/onayli-kare/godot-katmanlar';
const CARS_SRC = WORK + '/arac-modelleri/godot-katmanlar';
const DST = WORK + '/kopuk-mahallesi/assets/izometrik';
if (fs.existsSync(DST)) throw new Error('already exists: ' + DST);

const copyDir = (a, b) => { fs.mkdirSync(b, { recursive: true }); for (const f of fs.readdirSync(a)) { const s = path.join(a, f), d = path.join(b, f); if (fs.statSync(s).isDirectory()) copyDir(s, d); else fs.copyFileSync(s, d); } };
for (const d of ['cevre', 'istasyon', 'araclar', 'kopuk', 'su', 'calisanlar', 'arayuz']) copyDir(`${SCENE_SRC}/${d}`, `${DST}/sahne/${d}`);
fs.copyFileSync(`${SCENE_SRC}/yerlesim.json`, `${DST}/sahne/yerlesim.json`);
for (const d of ['sehir_otomobili', 'servis_araci']) copyDir(`${CARS_SRC}/${d}`, `${DST}/araclar_yeni/${d}`);
fs.copyFileSync(`${CARS_SRC}/yerlesim.json`, `${DST}/araclar_yeni/yerlesim.json`);

// wash sweep: origin = nose on the ground, axis = rear - nose (frame px). t over every washable pixel -> t_min..t_max
function sweep(dir, files, nose, rear) {
  const ax = [rear[0] - nose[0], rear[1] - nose[1]], L2 = ax[0] * ax[0] + ax[1] * ax[1];
  let tmin = 1e9, tmax = -1e9;
  for (const f of [files.yikama_maskesi, files.kir]) {
    const im = readPNG(path.join(dir, f));
    for (let y = 0; y < im.h; y++) for (let x = 0; x < im.w; x++) {
      if (im.px[(y * im.w + x) * 4 + 3] < 8) continue;
      const t = ((x + 0.5 - nose[0]) * ax[0] + (y + 0.5 - nose[1]) * ax[1]) / L2;
      if (t < tmin) tmin = t; if (t > tmax) tmax = t;
    }
  }
  return { origin: nose, axis: ax, t_min: +tmin.toFixed(4), t_max: +tmax.toFixed(4) };
}
const out = { not: 'godot_iso_hazirla.js üretti. Her model: çerçeve, zemin referans noktası, yönlere göre katman dosyaları ve yıkama süpürmesi (burundan arkaya).', modeller: {} };
const S = JSON.parse(fs.readFileSync(`${SCENE_SRC}/yerlesim.json`, 'utf8'));
{
  const m = { klasor: 'res://assets/izometrik/sahne/', cerceve: S.araclar.cerceve, referans: S.araclar.cerceve_ici_zemin_noktasi, uzunluk_m: 3.48, genislik_m: 1.76, yukseklik_m: 1.52, yonler: {} };
  for (const [yon, y] of Object.entries(S.araclar.yonler)) {
    const D = y.dosyalar; const temiz = {};
    for (const [k, f] of Object.entries(D)) if (k.startsWith('temiz_')) temiz[k.slice(6)] = f;
    m.yonler[yon] = { temiz, golge: D.golge, kir: D.kir, maske: D.yikama_maskesi, supurme: sweep(SCENE_SRC, D, y.burun_zemin, y.arka_zemin) };
  }
  out.modeller.hatchback = m;
}
const A = JSON.parse(fs.readFileSync(`${CARS_SRC}/yerlesim.json`, 'utf8'));
for (const [name, mm] of Object.entries(A.modeller)) {
  const m = { klasor: 'res://assets/izometrik/araclar_yeni/', cerceve: A.cerceve, referans: A.cerceve_ici_zemin_noktasi, uzunluk_m: mm.uzunluk_m, genislik_m: mm.genislik_m, yukseklik_m: mm.yukseklik_m, yonler: {} };
  for (const [yon, y] of Object.entries(mm.yonler)) {
    const D = y.dosyalar; const temiz = {};
    for (const [k, f] of Object.entries(D)) if (k.startsWith('temiz_')) temiz[k.slice(6)] = f;
    m.yonler[yon] = { temiz, golge: D.golge, kir: D.kir, maske: D.yikama_maskesi, supurme: sweep(CARS_SRC, D, y.burun_zemin, y.arka_zemin) };
  }
  out.modeller[name] = m;
}
fs.writeFileSync(`${DST}/arac_modelleri.json`, JSON.stringify(out, null, 2));
for (const [n, m] of Object.entries(out.modeller)) console.log(n, m.cerceve, m.referans, Object.entries(m.yonler).map(([y, v]) => y + ' t ' + v.supurme.t_min + '..' + v.supurme.t_max).join(' | '));
