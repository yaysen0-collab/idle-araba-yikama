'use strict';
// Rebuilds the concept moment from the exported layers only (positions from yerlesim.json),
// y-sorted the way Godot will do it. Output: <dir>/onizleme.html (render it to onizleme.png).
const fs = require('fs');
const path = require('path');
const DIR = path.resolve(process.argv[2] || 'godot-izometrik');
const J = JSON.parse(fs.readFileSync(path.join(DIR, 'yerlesim.json'), 'utf8'));
const { K, KZ, origin } = J.projection;
const P = (x, y, z = 0) => [origin[0] + (x - y) * K, origin[1] + (x + y) * K / 2 - z * KZ];

const els = [];   // [sortY, html]
const img = (file, x, y, extra = '') => `<img src="${file}" style="position:absolute;left:${x}px;top:${y}px;${extra}">`;
const put = (sortY, file, x, y, extra) => els.push([sortY, img(file, x, y, extra)]);

for (const s of J.sprites) put(s.anchor_screen[1], s.file, s.top_left[0], s.top_left[1]);
const cone = J.sprites.find(s => s.file === 'nesneler/koni.png');
for (const c of J.extra_instances['nesneler/koni.png']) {
  if (Math.abs(c.anchor_screen[0] - cone.anchor_screen[0]) < 1 && Math.abs(c.anchor_screen[1] - cone.anchor_screen[1]) < 1) continue;
  put(c.anchor_screen[1], cone.file, c.anchor_screen[0] - cone.anchor_in_sprite[0], c.anchor_screen[1] - cone.anchor_in_sprite[1]);
}
const CF = J.cars.anchor_in_frame;
function carAt(x, y, yon, renk, opt = {}) {
  const a = P(x, y), O = J.cars.orientations[yon].files; const tl = [a[0] - CF[0], a[1] - CF[1]];
  let h = img(O.golge, tl[0], tl[1]) + img(O['temiz_' + renk], tl[0], tl[1]);
  if (opt.dirty) h += img(O.kir, tl[0], tl[1]);
  els.push([a[1], h]);
  return { a, tl };
}
const QY = (J.layout_world.kuyruk_seridi_y[0] + J.layout_world.kuyruk_seridi_y[1]) / 2;
const EY = (J.layout_world.cikis_seridi_y[0] + J.layout_world.cikis_seridi_y[1]) / 2;
carAt(-9.3, QY, 'sag_asagi', 'mor', { dirty: true });
carAt(-5.35, QY, 'sag_asagi', 'yesil', { dirty: true });
carAt(-1.4, QY, 'sag_asagi', 'mercan', { dirty: true });
const bay = carAt(4.8, 6.5, 'sol_asagi', 'mavi');
// foam on the rear half (rear = up-right for a car heading down-left), clipped to the wash mask
{
  const foam = J.foam.reduce((m, f) => (m[path.basename(f.file, '.png')] = f, m), {});
  const mask = J.cars.orientations.sol_asagi.files.yikama_maskesi;
  const stamp = (name, x, y, z) => { const f = foam[name]; const p = P(x, y, z); return img(f.file, p[0] - f.center_in_sprite[0] - bay.tl[0], p[1] - f.center_in_sprite[1] - bay.tl[1]); };
  let inner = '';
  // roof and trunk (car centre 4.8, 6.5; rear end at y = 4.8)
  for (const [n, x, y, z] of [['kopuk_4', 4.8, 5.4, 1.55], ['kopuk_3', 4.5, 6.1, 1.55], ['kopuk_3', 5.1, 5.9, 1.55], ['kopuk_4', 4.8, 4.95, 0.95], ['kopuk_6', 5.7, 5.2, 0.6], ['kopuk_5', 5.7, 5.95, 0.6], ['kopuk_2', 5.7, 6.4, 0.75], ['kopuk_3', 5.62, 5.6, 1.15]]) inner += stamp(n, x, y, z);
  els.push([bay.a[1] + 0.5, `<div style="position:absolute;left:${bay.tl[0]}px;top:${bay.tl[1]}px;width:${J.cars.frame[0]}px;height:${J.cars.frame[1]}px">${inner}</div>`]);
  const zf = foam.kopuk_zemin; const zp = P(5.85, 5.7, 0);
  els.push([bay.a[1] + 0.3, img(zf.file, zp[0] - zf.center_in_sprite[0], zp[1] - zf.center_in_sprite[1])]);
}
// workers (feet at the slot) + rinse jet drawn the way Godot's Line2D would
const W = Object.fromEntries(J.workers.map(w => [path.basename(w.file, '.png'), w]));
const worker = (name, x, y) => { const w = W[name]; const f = P(x, y); put(f[1], w.file, f[0] - w.feet_in_sprite[0], f[1] - w.feet_in_sprite[1]); return { f, w }; };
const r = worker('calisan_durulayan', 7.5, 7.0);
worker('calisan_kopukleyen', 6.45, 4.75);
worker('calisan_havlu', 12.7, 13.75);
{
  const tip = [r.f[0] - r.w.feet_in_sprite[0] + r.w.nozzle_in_sprite[0], r.f[1] - r.w.feet_in_sprite[1] + r.w.nozzle_in_sprite[1]];
  const hit = P(5.68, 6.62, 0.72); const mid = [(tip[0] + hit[0]) / 2, (tip[1] + hit[1]) / 2 - 22];
  const d = `M${tip}Q${mid} ${hit}`; const jc = J.water_jet;
  els.push([r.f[1] + 0.1, `<svg style="position:absolute;left:0;top:0" width="1080" height="1920"><path d="${d}" fill="none" stroke="${jc.colors.outline}" stroke-width="22" stroke-linecap="round"/><path d="${d}" fill="none" stroke="${jc.colors.body}" stroke-width="15" stroke-linecap="round"/><path d="${d}" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round"/></svg>`]);
  const sp = J.water.find(f => f.file.endsWith('su_sicramasi.png'));
  els.push([r.f[1] + 0.2, img(sp.file, hit[0] - sp.center_in_sprite[0], hit[1] - sp.center_in_sprite[1])]);
}
const exit = carAt(13.95, EY, 'sag_asagi', 'turuncu');
{
  const pa = J.water.find(f => f.file.endsWith('parilti.png'));
  for (const [x, y, z] of [[14.15, 11.8, 1.8], [15.45, 12.5, 1.15]]) { const p = P(x, y, z); els.push([exit.a[1] + 0.3, img(pa.file, p[0] - pa.center_in_sprite[0], p[1] - pa.center_in_sprite[1])]); }
}
// bay 2 plus (UI)
{ const a = J.ui_icons.find(i => i.file.endsWith('alan2_arti.png')); const c = P(9.6, 6.4, 0); els.push([99999, img(a.file, c[0] - a.size[0] / 2, c[1] - 8 - 56 - 3)]); }

els.sort((a, b) => a[0] - b[0]);
const html = `<!doctype html><html><head><meta charset="utf-8"><title>Köpük Mahallesi · katman önizlemesi</title></head>
<body style="margin:0;background:#222"><div style="position:relative;width:1080px;height:1920px;overflow:hidden">
${img('arka_plan.png', 0, 0)}${img('alan2_kilitli_zemin.png', 0, 0)}
${els.map(e => e[1]).join('\n')}
</div></body></html>`;
fs.writeFileSync(path.join(DIR, 'onizleme.html'), html);
console.log('onizleme.html', els.length, 'elements');
