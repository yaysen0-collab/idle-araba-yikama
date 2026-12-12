'use strict';
// Köpük Mahallesi — "Aşama 1 · Kaldırım", laid out after the user's hand sketch:
//   an apartment behind the road, right next to it a one-car wash pocket opening onto the street,
//   the next customer waiting on the street to the left, the washed car backing out and leaving to the right.
// Same drawing code and camera scale as the approved frame (izometrik.js); only the camera origin moves
// so the apartment, the pocket and the waiting spot share one frame.
// usage: node asama1_cizim.js <out-dir> <scratch-dir>   (writes PNGs + asama1.json)
process.env.OX = String(352 + (+process.env.KAYMA_X || 0));   // KAYMA_X/Y: larger canvas, same world
process.env.OY = String(980 + (+process.env.KAYMA_Y || 0));
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { spawn } = require('child_process');
const { readPNG } = require('./pngcheck.js');
const M = require('./izometrik.js');
const { W, H, K, KZ, OX, OY, P, r1, ps, poly3, polyS, INK, C, o, box, shadowBox, tree, potPlant, worker, lance, tipOf, foamCluster, ground, rectG, smoothOpen, smoothClosed, disc3, house, items, seed, rnd, mix, shade } = M;

const OUT = path.resolve(process.argv[2]), TMP = path.resolve(process.argv[3]);
// OLCEK: pixel density (1.5 = the same drawing with 1.5x as many pixels; positions are written for that density)
const OLCEK = +(process.env.OLCEK || 1);
if (fs.existsSync(OUT) && fs.readdirSync(OUT).length) throw new Error('target exists: ' + OUT);
fs.mkdirSync(OUT, { recursive: true }); fs.mkdirSync(TMP, { recursive: true });
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';

// ---------------------------------------------------------------- layout (world metres; +x down-right, +y down-left)
const LAY = {
  sidewalk_far: [-1.6, -0.05], curb_far: 0.12, road: [0.12, 3.5], centre_line: 1.95, curb_near: 3.67, sidewalk_near: [3.67, 5.1],
  lane_y: 1.0,
  apartment: [-3.3, -4.8, 2.5, -1.4], apartment_h: 6.4,
  pocket: [2.8, -4.6, 5.6, 0.12],               // one-car wash pocket, mouth on the street (y = 0.12)
  pocket_car: [4.2, -2.2],                       // car centre while washing, nose into the pocket (−y)
  waiting: [-1.2, 1.0],                          // next customer waits here, facing +x
  // routes (car centres): in = waiting -> B (straight) -> C (turn) -> pocket; out = pocket -> E (reverse) -> F (reverse turn) -> exit
  route_in: [[2.6, 1.0], [4.2, -0.4]],
  route_out: [[4.2, 0.4], [2.9, 1.25]],
  spawn_x: -15.0, exit_x: 13.0,
  mouth: [2.4, -0.8, 6.0, 2.2],                  // pocket mouth area, one car at a time
  worker: [6.4, -1.3], bucket: [7.2, -1.6], unit: [5.9, -2.6, 0.75, 0.9], tap: [2.51, -1.95, 0.8],
  // the worker's loop around a car in the pocket (front-right, back-right, back-left, front-left)
  loop: [[5.45, -0.15], [5.45, -4.3], [3.0, -4.3], [3.0, -0.15]],
};
const GREEN = '#6aa84f';

// ---------------------------------------------------------------- PNG helpers
const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
const crc32 = (b) => { let c = 0xffffffff; for (const v of b) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc32(td)); return Buffer.concat([l, td, c]); };
function writePNG(file, w, h, rgba, opaque) {
  const bpp = opaque ? 3 : 4; const raw = Buffer.alloc(h * (w * bpp + 1));
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const i = (y * w + x) * 4, j = y * (w * bpp + 1) + 1 + x * bpp; raw[j] = rgba[i]; raw[j + 1] = rgba[i + 1]; raw[j + 2] = rgba[i + 2]; if (!opaque) raw[j + 3] = rgba[i + 3]; }
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = opaque ? 2 : 6;
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
}
const rgba = (img) => { if (img.bpp === 4) return img.px; const o = Buffer.alloc(img.w * img.h * 4); for (let i = 0; i < img.w * img.h; i++) { img.px.copy(o, i * 4, i * 3, i * 3 + 3); o[i * 4 + 3] = 255; } return o; };
const render = (svg, png) => new Promise((res) => { const p = spawn(CHROME, ['--headless=new', '--disable-gpu', '--hide-scrollbars', `--force-device-scale-factor=${OLCEK}`, `--window-size=${W},${H}`, '--virtual-time-budget=3000', '--default-background-color=00000000', `--screenshot=${png}`, 'file:///' + svg.replace(/\\/g, '/')], { stdio: 'ignore' }); p.on('exit', res); });
const STYLE = `<style>.t{font-family:'Segoe UI Black','Arial Rounded MT Bold','Trebuchet MS',sans-serif;font-weight:900}</style>`;

// ---------------------------------------------------------------- drawing
const hose = (pts, col, w) => { const d = smoothOpen(pts); return `<path d="${d}" fill="none" stroke="${INK}" stroke-width="${w + 6}" stroke-linecap="round" stroke-linejoin="round"/><path d="${d}" fill="none" stroke="${col}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"/>`; };
const G = (x, y, z = 0) => P(x, y, z);

function groundSvg() {
  let s = `<rect width="${W}" height="${H}" fill="${C.grass}"/>`;
  seed(11);
  for (let i = 0; i < Math.round(80 * W * H / (1080 * 1920)); i++) { const x = rnd(0, W), y = rnd(0, H); s += `<path d="M${r1(x)},${r1(y)}l6,-12l6,12" fill="none" stroke="${C.grassDark}" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>`; }
  const [px0, py0, px1, py1] = LAY.pocket;
  // paved yard right of the pocket (worker, bucket, tap)
  s += ground(rectG(px1, -4.6, 9.5, LAY.sidewalk_far[0]), C.concrete, `stroke="${INK}" stroke-width="4"`);
  // far sidewalk, curb, road, near curb, near sidewalk
  s += ground(rectG(-40, LAY.sidewalk_far[0], 40, LAY.curb_far), C.walk, `stroke="${INK}" stroke-width="5"`);
  for (let x = -30; x < 40; x += 1.2) s += `<path d="M${ps(G(x, LAY.sidewalk_far[0] + 0.1))}L${ps(G(x, LAY.sidewalk_far[1] - 0.05))}" stroke="${C.walkJoint}" stroke-width="2.5"/>`;
  s += ground(rectG(-40, LAY.sidewalk_far[1], 40, LAY.curb_far), C.curb);
  s += ground(rectG(-40, LAY.road[0], 40, LAY.road[1]), C.asphalt, `stroke="${INK}" stroke-width="5"`);
  for (let x = -30; x < 40; x += 2.6) s += ground(rectG(x, LAY.centre_line - 0.07, x + 1.3, LAY.centre_line + 0.07), C.asphaltLine);
  s += ground(rectG(-40, LAY.road[1], 40, LAY.curb_near), C.curb, `stroke="${INK}" stroke-width="4"`);
  s += ground(rectG(-40, LAY.curb_near, 40, LAY.sidewalk_near[1]), C.walk, `stroke="${INK}" stroke-width="5"`);
  for (let x = -30; x < 40; x += 1.2) s += `<path d="M${ps(G(x, LAY.curb_near + 0.1))}L${ps(G(x, LAY.sidewalk_near[1] - 0.1))}" stroke="${C.walkJoint}" stroke-width="2.5"/>`;
  // the pocket: a plain concrete driveway cut through the sidewalk, nothing else
  s += ground(rectG(px0, py0, px1, py1 + 0.02), C.concrete, `stroke="${INK}" stroke-width="5"`);
  for (let y = py0 + 1.5; y < py1 - 0.3; y += 1.5) s += `<path d="M${ps(G(px0 + 0.05, y))}L${ps(G(px1 - 0.05, y))}" stroke="${C.joint}" stroke-width="3"/>`;
  s += `<path d="M${ps(G(4.2, py0 + 0.05))}L${ps(G(4.2, py1 - 0.05))}" stroke="${C.joint}" stroke-width="3"/>`;
  return s;
}

// the apartment: an ordinary home (the washer lives here), green front door, an outdoor tap on the pocket-side wall
function apartment() {
  const [x0, y0, x1, y1] = LAY.apartment, h = LAY.apartment_h; const fy = y1 + 0.01, fx = x1 + 0.01;
  let s = shadowBox(x0, y0, x1 - x0, y1 - y0, h, 0.18);
  // PALET=canli: warm street face, a darker pocket-side face (exact colours, not the computed shade)
  s += C.aptFront ? box(x0, y0, 0, x1 - x0, y1 - y0, h, C.aptFront, { colY: C.aptFront, colX: C.aptSide }) : box(x0, y0, 0, x1 - x0, y1 - y0, h, '#f2dcc0');
  // floor bands
  for (const z of [2.45, 4.45]) {
    s += `<path d="M${ps(P(x0, fy, z))}L${ps(P(x1, fy, z))}L${ps(P(fx, y0, z))}" fill="none" stroke="${mix(C.aptFront || '#f2dcc0', INK, C.aptFront ? 0.2 : 0.25)}" stroke-width="5"/>`;
  }
  // roof parapet + small water tank
  s += `<path d="${poly3([[x0 + 0.25, y0 + 0.25, h], [x1 - 0.25, y0 + 0.25, h], [x1 - 0.25, y1 - 0.25, h], [x0 + 0.25, y1 - 0.25, h]])}" fill="${C.roof}" ${o(3)}/>`;
  s += box(-2.6, -4.2, h, 0.8, 0.8, 0.7, '#c9cfd8', { lw: 3.5 });
  // ground floor: ordinary windows and the green front door
  for (const xa of [-2.8, -1.45, -0.1]) {
    s += `<path d="${poly3([[xa, fy, 0.85], [xa + 0.85, fy, 0.85], [xa + 0.85, fy, 1.9], [xa, fy, 1.9]])}" fill="#9fd3e0" ${o(3.5)}/>`;
    s += `<path d="M${ps(P(xa + 0.42, fy, 0.85))}L${ps(P(xa + 0.42, fy, 1.9))}" stroke="${INK}" stroke-width="2.5"/>`;
  }
  s += `<path d="${poly3([[1.0, fy, 0], [1.95, fy, 0], [1.95, fy, 2.15], [1.0, fy, 2.15]])}" fill="${C.door}" ${o(4)}/>`;
  s += `<path d="${poly3([[1.15, fy, 1.25], [1.8, fy, 1.25], [1.8, fy, 1.95], [1.15, fy, 1.95]])}" fill="#9fd3e0" ${o(3)}/>`;
  s += `<circle cx="${r1(P(1.82, fy, 1.0)[0])}" cy="${r1(P(1.82, fy, 1.0)[1])}" r="5" fill="${C.yellow}" ${o(2.5)}/>`;
  // upper floors: windows with flower boxes on the street face, windows on the pocket side
  for (const z of [2.9, 4.9]) {
    for (const xa of [-2.8, -1.45, -0.1, 1.25]) {
      s += `<path d="${poly3([[xa, fy, z], [xa + 0.85, fy, z], [xa + 0.85, fy, z + 1.05], [xa, fy, z + 1.05]])}" fill="#9fd3e0" ${o(3.5)}/>`;
      s += `<path d="M${ps(P(xa + 0.42, fy, z))}L${ps(P(xa + 0.42, fy, z + 1.05))}" stroke="${INK}" stroke-width="2.5"/>`;
      s += box(xa - 0.05, fy, z - 0.25, 0.95, 0.22, 0.22, C.pot, { lw: 3 });
      s += [[0.2, 0.06], [0.48, 0.1], [0.75, 0.05]].map(([dx, dz]) => { const p = P(xa + dx, fy + 0.11, z + dz); return `<circle cx="${r1(p[0])}" cy="${r1(p[1])}" r="7" fill="${C.leaf}" ${o(2)}/>`; }).join('');
    }
    for (const ya of [-4.3, -2.6]) s += `<path d="${poly3([[fx, ya, z], [fx, ya + 0.85, z], [fx, ya + 0.85, z + 1.05], [fx, ya, z + 1.05]])}" fill="#8fc3d0" ${o(3.5)}/>`;
  }
  s += `<path d="${poly3([[fx, -3.9, 0.9], [fx, -2.4, 0.9], [fx, -2.4, 1.9], [fx, -3.9, 1.9]])}" fill="#8fc3d0" ${o(3.5)}/>`;
  // outdoor tap on the pocket-side wall
  const [tx, ty, tz] = LAY.tap;
  s += `<path d="${poly3([[fx, ty - 0.18, tz - 0.12], [fx, ty + 0.18, tz - 0.12], [fx, ty + 0.18, tz + 0.18], [fx, ty - 0.18, tz + 0.18]])}" fill="#c9cfd8" ${o(3)}/>`;
  { const a = P(fx + 0.02, ty, tz), b = P(fx + 0.22, ty, tz - 0.05); s += `<path d="M${ps(a)}L${ps(b)}" stroke="${INK}" stroke-width="11" stroke-linecap="round"/><path d="M${ps(a)}L${ps(b)}" stroke="#c79a4e" stroke-width="6" stroke-linecap="round"/><circle cx="${r1(P(fx + 0.06, ty, tz + 0.16)[0])}" cy="${r1(P(fx + 0.06, ty, tz + 0.16)[1])}" r="7" fill="#d24a3a" ${o(2.5)}/>`; }
  return s;
}

// Extra neighbourhood for the wide backgrounds only (taller iPhones, the draggable map): rows of houses with
// trees behind the far side and beyond the near side. Nothing is added on the normal 1080x1920 canvas.
function ekCevre(kat) {
  if (W <= 1080) return '';
  let s = ''; seed(kat === 'arka' ? 71 : 72);
  const rows = kat === 'arka' ? [-27, -20] : [16, 23];
  const pal = [['#f6dca0', '#4f9e68'], ['#f2d6c4', '#d9704f'], ['#dfe8f2', '#4a7fc1'], ['#f3e3c3', '#c9893f'], ['#e8f0d8', '#7a5aa8']];
  for (const y of rows) for (let x = y - 14; x <= y + 20; x += 6.5) {
    const sx = OX + (x - y) * K; if (sx < -350 || sx > W + 150) continue;
    const [w, r] = pal[Math.floor(rnd(0, pal.length - 0.001))];
    s += house(x, y, 4.2, 3.2, 2.5 + rnd(0, 0.5), w, r, { win: 2 });
    s += tree(x + 5.3, y + 1.6, rnd(0.8, 1.0), Math.floor(rnd(1, 99)));
  }
  return s;
}
function backSvg() {
  let s = ekCevre('arka');
  s += house(-6.5, -13.5, 4.4, 3.6, 2.8, '#f6dca0', '#4f9e68', { win: 2 });
  s += house(0.2, -12.0, 4.0, 3.2, 2.6, '#f2d6c4', '#d9704f', { win: 2 });
  s += tree(-1.6, -9.0, 1.0, 21) + tree(6.2, -8.0, 0.95, 22);
  // the approved neighbourhood behind the road, without the little shop (the apartment takes its place)
  s += items.filter(i => i[2] === 'bg' && ![-1.6, -2, -1.3, -1.2].includes(i[0]))   // no shop, no tree beside the pocket, no pots at the entrance.sort((a, b) => a[0] - b[0]).map(i => i[1]).join('');
  s += apartment();
  // low wall at the back of the pocket
  s += box(LAY.pocket[0], LAY.pocket[1] - 0.25, 0, LAY.pocket[2] - LAY.pocket[0], 0.25, 0.7, '#e7d3b4', { lw: 4 });
  return s;
}

// ---------------------------------------------------------------- worker poses (all facing left; the game mirrors them)
const feet = G(...LAY.worker);
const hand = [feet[0] - 30, feet[1] - KZ * 0.98];
const sideTarget = [hand[0] - 120, hand[1] - 40];
const sponge = (h) => `<rect x="${r1(h[0] - 24)}" y="${r1(h[1] - 14)}" width="30" height="22" rx="7" fill="${C.yellow}" ${o(3.5)}/>` + foamCluster([[h[0] - 18, h[1] - 14, 8], [h[0] - 6, h[1] - 18, 9], [h[0] + 2, h[1] - 10, 6]]);
const cloth = (h) => `<path d="M${r1(h[0] - 4)},${r1(h[1] - 6)}l-30,4q-6,18 -2,36q8,-6 14,0q8,-6 16,-2l6,-34Z" fill="#f4ead6" ${o(3.5)}/><path d="M${r1(h[0] - 30)},${r1(h[1] + 6)}l24,-3M${r1(h[0] - 31)},${r1(h[1] + 16)}l25,-3" stroke="${C.water}" stroke-width="4" stroke-linecap="round"/>`;
function nozzle(h, col, len, w) {
  const d = [sideTarget[0] - h[0], sideTarget[1] - h[1]]; const L = Math.hypot(...d); const u = [d[0] / L, d[1] / L];
  const tip = [h[0] + u[0] * len, h[1] + u[1] * len];
  return { svg: `<path d="M${ps(h)}L${ps(tip)}" stroke="${INK}" stroke-width="${w + 6}" stroke-linecap="round"/><path d="M${ps(h)}L${ps(tip)}" stroke="${col}" stroke-width="${w}" stroke-linecap="round"/>`, tip };
}
const poses = {};
{
  poses.sunger = { body: worker(...LAY.worker, { flip: true, hand, tool: sponge }), tip: [hand[0] - 9, hand[1] - 3], hand, note: 'köpürtme: süngerle' };
  const gn = nozzle(hand, '#9aa3ad', 26, 7);
  poses.bahce_hortumu = { body: worker(...LAY.worker, { flip: true, hand, tool: () => gn.svg }), tip: gn.tip, hand, note: 'durulama: bahçe hortumunun ucu (hortumun kendisi oyunda çizilir)' };
  poses.basincli_lans = { body: worker(...LAY.worker, { flip: true, hand, tool: lance(sideTarget) }), tip: tipOf(hand, sideTarget), hand, note: 'durulama: sarı saplı lans' };
  poses.bez = { body: worker(...LAY.worker, { flip: true, hand, tool: cloth }), tip: [hand[0] - 16, hand[1] + 14], hand, note: 'kurulama: bez' };
  // Market items: the applicator sponge (teal and yellow) and the blue microfibre cloth
  const spongePro = (h) => `<rect x="${r1(h[0] - 26)}" y="${r1(h[1] - 15)}" width="32" height="22" rx="9" fill="${C.water}" ${o(3.5)}/><rect x="${r1(h[0] - 26)}" y="${r1(h[1] - 15)}" width="32" height="9" rx="5" fill="${C.yellow}" ${o(2.5)}/>` + foamCluster([[h[0] - 20, h[1] - 16, 8], [h[0] - 8, h[1] - 20, 9]]);
  const clothPro = (h) => cloth(h).replace(/#f4ead6/, '#2f6fe0').replace(new RegExp(C.water, 'g'), '#ffffff');
  poses.sunger_pro = { body: worker(...LAY.worker, { flip: true, hand, tool: spongePro }), tip: [hand[0] - 10, hand[1] - 4], hand, note: 'köpürtme: Uygulama Süngeri (Market)' };
  poses.bez_mikro = { body: worker(...LAY.worker, { flip: true, hand, tool: clothPro }), tip: [hand[0] - 16, hand[1] + 14], hand, note: 'kurulama: Mikrofiber Bez (Market)' };
  const rest = [feet[0] - 20, feet[1] - KZ * 0.72];
  poses.bos_mikro = { body: worker(...LAY.worker, { flip: true, hand: rest, tool: clothPro }), tip: rest, hand: rest, note: 'bekleme: mikrofiber bezle' };
  poses.bos = { body: worker(...LAY.worker, { flip: true, hand: rest, tool: cloth }), tip: rest, hand: rest, note: 'bekleme: bezi hazırlıyor' };
}

// ---------------------------------------------------------------- pieces
const pieces = [];
const add = (p) => pieces.push(p);
add({ file: 'arka_plan.png', body: groundSvg() + backSvg() + ekCevre('on'), mode: 'full', opaque: true, note: 'Opak. Yol, kaldırımlar, sade beton cep, duvarda musluğu olan apartman, arkadaki evler ve ağaçlar.' });
{
  // after the purchase: the tap feeds the yellow unit along the back wall of the pocket
  const [ux, uy] = LAY.unit;
  add({ file: 'hortum_unite_besleme.png', body: hose([P(LAY.tap[0] + 0.22, LAY.tap[1], LAY.tap[2] - 0.05), G(2.75, -2.1, 0.1), G(2.95, -4.45), G(5.7, -4.45), G(ux + 0.3, uy - 0.1, 0.25)], GREEN, 6), mode: 'bbox', note: 'basınçlı hortum alınınca: musluktan üniteye besleme hortumu (zemin katmanı)' });
}
add({ file: 'kabarcik.png', body: `<circle cx="540" cy="960" r="9" fill="#ffffff" fill-opacity="0.65" stroke="${INK}" stroke-width="2.5"/><path d="M535,955 q3,-3 7,-2" fill="none" stroke="#ffffff" stroke-width="2.5" stroke-linecap="round"/>`, mode: 'bbox', anchor: [540, 960], note: 'köpük kenarındaki küçük kabarcık' });
add({ file: 'kova.png', body: (() => { const b = G(...LAY.bucket); return `<ellipse cx="${r1(b[0] + 12)}" cy="${r1(b[1] + 3)}" rx="34" ry="11" fill="${INK}" opacity="0.2"/><path d="M${r1(b[0] - 26)},${r1(b[1] - 44)}L${r1(b[0] + 26)},${r1(b[1] - 44)}L${r1(b[0] + 20)},${r1(b[1])}L${r1(b[0] - 20)},${r1(b[1])}Z" fill="${C.hub}" ${o(4)}/><ellipse cx="${r1(b[0])}" cy="${r1(b[1] - 44)}" rx="26" ry="9" fill="#8fb4c4" ${o(3.5)}/><path d="M${r1(b[0] - 24)},${r1(b[1] - 44)}Q${r1(b[0])},${r1(b[1] - 86)} ${r1(b[0] + 24)},${r1(b[1] - 44)}" fill="none" ${o(3.5)}/>` + foamCluster([[b[0] - 12, b[1] - 50, 11], [b[0] + 4, b[1] - 54, 12], [b[0] + 14, b[1] - 47, 9]]); })(), mode: 'bbox', anchor: G(...LAY.bucket), note: 'köpüklü kova' });
{
  const [ux, uy, uw, ud] = LAY.unit;
  let s = shadowBox(ux, uy, uw, ud, 1.2, 0.18) + box(ux, uy, 0, uw, ud, 1.2, C.yellow, { lw: 4.5 });
  s += `<path d="${polyS(disc3([ux + uw * 0.5, uy + ud + 0.01, 0.72], [1, 0, 0], [0, 0, 1], 0.28))}" fill="${C.water}" ${o(3.5)}/><path d="${polyS(disc3([ux + uw * 0.5, uy + ud + 0.02, 0.72], [1, 0, 0], [0, 0, 1], 0.1, 12))}" fill="${INK}"/>`;
  s += `<path d="${poly3([[ux + uw + 0.01, uy + 0.15, 0.75], [ux + uw + 0.01, uy + 0.6, 0.75], [ux + uw + 0.01, uy + 0.6, 1.05], [ux + uw + 0.01, uy + 0.15, 1.05]])}" fill="${INK}" opacity="0.75"/>`;
  add({ file: 'basinc_unitesi.png', body: s, mode: 'bbox', anchor: G(ux + uw * 0.5, uy + ud), note: 'basınçlı hortum alınınca görünür' });
}
for (const [name, p] of Object.entries(poses)) add({ file: `calisan_${name}.png`, body: p.body, mode: 'bbox', anchor: feet, tip: p.tip, hand: p.hand, note: p.note });
add({ file: 'agac_on_1.png', body: tree(4.5, 7.5, 1.05, 31), mode: 'bbox', anchor: G(4.5, 7.5) });
add({ file: 'agac_on_2.png', body: tree(9.5, 7.8, 1.0, 32), mode: 'bbox', anchor: G(9.5, 7.8) });
add({ file: 'agac_on_3.png', body: tree(15.5, 8.0, 0.95, 34), mode: 'bbox', anchor: G(15.5, 8.0) });
add({ file: 'saksi_on.png', body: potPlant(3.6, 5.6, 33), mode: 'bbox', anchor: G(3.6, 5.6) });

(async () => {
  const live = pieces.filter(p => p.mode !== 'skip' && (!process.env.SADECE || process.env.SADECE.split(',').includes(p.file)));
  const jobs = live.map((p, i) => { const base = path.join(TMP, 'a' + i); fs.writeFileSync(base + '.svg', `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">${STYLE}${p.body}</svg>`); return { svg: base + '.svg', png: base + '.png', p }; });
  let i = 0; await Promise.all(Array.from({ length: 3 }, async () => { while (i < jobs.length) { const j = jobs[i++]; await render(j.svg, j.png); } }));
  for (let t = 0; t < 3; t++) for (const j of jobs) if (!fs.existsSync(j.png)) await render(j.svg, j.png);
  for (const j of jobs) {
    const p = j.p, img = readPNG(j.png), px = rgba(img);
    if (p.mode === 'full') { writePNG(path.join(OUT, p.file), W, H, px, true); p.pos = [0, 0]; p.size = [W, H]; continue; }
    const IW = img.w, IH = img.h;
    let x0 = IW, y0 = IH, x1 = -1, y1 = -1;
    for (let y = 0; y < IH; y++) for (let x = 0; x < IW; x++) if (px[(y * IW + x) * 4 + 3] > 2) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
    if (x1 < 0) throw new Error(p.file + ' empty');
    x0 -= 2; y0 -= 2; const w = x1 - x0 + 3, h = y1 - y0 + 3; const out = Buffer.alloc(w * h * 4);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const sx = x + x0, sy = y + y0; if (sx < 0 || sy < 0 || sx >= IW || sy >= IH) continue; px.copy(out, (y * w + x) * 4, (sy * IW + sx) * 4, (sy * IW + sx) * 4 + 4); }
    writePNG(path.join(OUT, p.file), w, h, out, false); p.pos = [x0, y0]; p.size = [w, h];
  }
  const sp = (q) => [r1(q[0]), r1(q[1])];
  if (OLCEK !== 1) {
    // only the pieces' sizes and feet (sprite pixels at this density); the 1x layout file stays the source of truth
    const O = { olcek: OLCEK, parcalar: Object.fromEntries(live.map(p => [p.file, { boyut: p.size, ...(p.anchor ? { ayak_sprite: [r1(p.anchor[0] * OLCEK - p.pos[0]), r1(p.anchor[1] * OLCEK - p.pos[1])] } : {}) }])) };
    fs.writeFileSync(path.join(OUT, 'olcek.json'), JSON.stringify(O, null, 2));
    console.log('olcek', OLCEK, 'pieces', live.length);
    return;
  }
  const J = {
    not: 'Aşama 1 · Kaldırım (el çizimine göre: yıkamacının oturduğu apartman, sağında sade beton tek araçlık cep, solda bekleme yeri). asama1_cizim.js üretti; çizim kodu ve kamera ölçeği onaylı kareyle aynı, yalnızca orijin farklı.',
    kamera: { K, KZ: r1(KZ), orijin: [OX, OY], formul: 'ekran_x = OX + (x - y) * K ; ekran_y = OY + (x + y) * K / 2 - z * KZ' },
    yerlesim: LAY,
    zemin: ['arka_plan.png', 'hortum_unite_besleme.png'],
    parcalar: Object.fromEntries(live.map(p => [p.file, { konum: p.pos, boyut: p.size, ...(p.anchor ? { sira_y: r1(p.anchor[1]), zemin_noktasi: sp(p.anchor) } : {}), ...(p.tip ? { lans_ucu: sp(p.tip), uc_sprite: [r1(p.tip[0] - p.pos[0]), r1(p.tip[1] - p.pos[1])] } : {}), ...(p.hand ? { el_sprite: [r1(p.hand[0] - p.pos[0]), r1(p.hand[1] - p.pos[1])] } : {}), ...(p.anchor ? { ayak_sprite: [r1(p.anchor[0] - p.pos[0]), r1(p.anchor[1] - p.pos[1])] } : {}), ...(p.note ? { not: p.note } : {}) }])),
  };
  fs.writeFileSync(path.join(OUT, 'asama1.json'), JSON.stringify(J, null, 2));
  console.log('pieces', live.length);
})();
