'use strict';
// Preview sheet for the new vehicle layers: clean, dirty (clean + dirt) and mask alignment per direction, plus colours.
// usage: node arac_onizleme.js <layer-dir>
const fs = require('fs');
const path = require('path');
const DIR = path.resolve(process.argv[2]);
const J = JSON.parse(fs.readFileSync(path.join(DIR, 'yerlesim.json'), 'utf8'));
const NAMES = { sehir_otomobili: 'Şehir otomobili', servis_araci: 'Servis aracı' };
const cell = (layers, cap, mask) => `<figure><div class="f">${layers.map(f => `<img src="${f}">`).join('')}${mask ? `<img class="m" src="${mask}">` : ''}</div><figcaption>${cap}</figcaption></figure>`;
let h = `<!doctype html><html><head><meta charset="utf-8"><style>
body{margin:0;background:#f4efe3;font:700 20px 'Segoe UI',sans-serif;color:#1f2440;padding:14px 18px}
h2{margin:6px 0 6px;font:900 26px 'Segoe UI Black',sans-serif}
.r{display:flex;gap:10px;flex-wrap:wrap}figure{margin:0}
.f{position:relative;width:280px;height:210px;background:#ece4d2;border:3px solid #1f2440;border-radius:14px;overflow:hidden}
.f img{position:absolute;left:0;top:0;width:280px;height:210px}
.m{opacity:.5;filter:brightness(0) invert(57%) sepia(70%) saturate(600%) hue-rotate(130deg)}
figcaption{padding:3px 2px 8px;font-size:17px}</style></head><body>`;
for (const [model, m] of Object.entries(J.modeller)) {
  h += `<h2>${NAMES[model]}</h2><div class="r">`;
  for (const [yon, y] of Object.entries(m.yonler)) {
    const D = y.dosyalar; const t = Object.keys(D).find(k => k.startsWith('temiz_')); const yy = yon.replace('_', '-');
    h += cell([D.golge, D[t]], `${yy} · temiz`) + cell([D.golge, D[t], D.kir], `${yy} · temiz + kir`) + cell([D[t]], `${yy} · yıkama maskesi hizası`, D.yikama_maskesi);
  }
  h += `</div><div class="r">`;
  const S = m.yonler.sag_asagi.dosyalar;
  for (const [k, f] of Object.entries(S).filter(([k]) => k.startsWith('temiz_'))) h += cell([S.golge, f], k.replace('temiz_', ''));
  h += `</div>`;
}
fs.writeFileSync(path.join(DIR, 'onizleme.html'), h + '</body></html>');
console.log('onizleme.html');
