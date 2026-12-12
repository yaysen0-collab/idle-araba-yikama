'use strict';
// Preview of the hatchback wheel mud: per direction the dirty car, the car with the dirt layer removed,
// the mask alignment, then the front wheel at 3x: old dirt, new dirt, no dirt, mask.
// usage: node hatch_camur_onizleme.js <araclar-dir> <before-dir> <out.html>
const fs = require('fs');
const M = require('./izometrik.js');
const [DIR, BEFORE, OUT] = process.argv.slice(2);
const url = (d, f) => 'file:///' + d.replace(/\\/g, '/') + '/' + f;
const FR = { x0: M.OX - 240, y0: M.OY - 215 };
function cell(layers, cap, zoom, mask) {
  const inner = layers.map(f => `<img src="${f}">`).join('') + (mask ? `<img class="m" src="${mask}">` : '');
  const st = zoom ? `left:${120 - zoom[0] * 3}px;top:${95 - zoom[1] * 3}px;transform:scale(3)` : 'left:0;top:0;transform:scale(.5)';
  return `<figure><div class="f"><div class="c" style="${st}">${inner}</div></div><figcaption>${cap}</figcaption></figure>`;
}
let h = `<!doctype html><html><head><meta charset="utf-8"><style>
body{margin:0;background:#f4efe3;font:700 18px 'Segoe UI',sans-serif;color:#1f2440;padding:12px 16px}
h2{margin:6px 0;font:900 24px 'Segoe UI Black',sans-serif}.r{display:flex;gap:10px}figure{margin:0}
.f{position:relative;width:240px;height:190px;background:#ece4d2;border:3px solid #1f2440;border-radius:12px;overflow:hidden}
.c{position:absolute;width:480px;height:340px;transform-origin:0 0}.c img{position:absolute;left:0;top:0}
.m{opacity:.5;filter:brightness(0) invert(57%) sepia(70%) saturate(600%) hue-rotate(130deg)}
figcaption{padding:3px 2px 8px;font-size:15px}</style></head><body>`;
for (const [yon, ori] of [['sag_asagi', 'x'], ['sol_asagi', 'y']]) {
  const ref = M.car(0, 0, ori, '#888888', { noShadow: true });
  const w = M.P(...ref.toW(1.08, 0.9, 0.33)); const z = [w[0] - FR.x0, w[1] - FR.y0];
  const g = url(DIR, `araba_golge_${yon}.png`), t = url(DIR, `araba_temiz_mavi_${yon}.png`), k = url(DIR, `araba_kir_${yon}.png`), m = url(DIR, `araba_yikama_maskesi_${yon}.png`), old = url(BEFORE, `araba_kir_${yon}.png`);
  h += `<h2>Hatchback · ${yon.replace('_', '-')}</h2><div class="r">`
    + cell([g, t, k], 'temiz + kir (yeni)') + cell([g, t], 'kir katmanı kaldırıldı') + cell([t], 'yeni maske hizası', null, m)
    + cell([g, t, old], 'ön tekerlek · eski kir', z) + cell([g, t, k], 'ön tekerlek · yeni kir', z) + cell([g, t], 'ön tekerlek · kir kaldırıldı', z) + cell([t], 'ön tekerlek · maske', z, m)
    + '</div>';
}
fs.writeFileSync(OUT, h + '</body></html>');
console.log('ok');
