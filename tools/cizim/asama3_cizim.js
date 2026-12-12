'use strict';
// Köpük Mahallesi — "Aşama 3 · İlk Dükkân": a small car wash shop facing the street, two one-car bays side by side.
// Left bay: washing (sponge + pressure hose), right bay: drying (the helper with his cloth).
// Same drawing code and camera scale as the approved frame (izometrik.js); the origin is chosen so that both
// bays, the waiting customer and the way out fit on one phone screen.
// usage: node asama3_cizim.js <out-dir> <scratch-dir>   (writes PNGs + asama3.json; refuses a non-empty out-dir)
process.env.OX = String(200 + (+process.env.KAYMA_X || 0));   // KAYMA_X/Y: larger canvas, same world
process.env.OY = String(900 + (+process.env.KAYMA_Y || 0));
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { spawn } = require('child_process');
const { readPNG } = require('./pngcheck.js');
const M = require('./izometrik.js');
const { W, H, K, KZ, OX, OY, P, r1, ps, poly3, INK, C, o, box, shadowBox, tree, house, ground, rectG, disc3, polyS, seed, rnd, mix, shade } = M;

const OUT = path.resolve(process.argv[2]), TMP = path.resolve(process.argv[3]);
if (fs.existsSync(OUT) && fs.readdirSync(OUT).length) throw new Error('target exists: ' + OUT);
fs.mkdirSync(OUT, { recursive: true }); fs.mkdirSync(TMP, { recursive: true });
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';

// ---------------------------------------------------------------- layout (world metres; +x down-right, +y down-left)
const seg = (to, face, speed, extra = {}) => ({ to, face, speed, ...extra });
const LAY = {
  sidewalk_far: [-1.6, -0.05], curb_far: 0.12, road: [0.12, 3.5], centre_line: 1.95, curb_near: 3.67, sidewalk_near: [3.67, 5.1],
  lane_y: 1.0, spawn_x: -15.0, exit_x: 16.5,
  shop: [2.4, -4.15, 8.45, 0.12],               // concrete forecourt of the shop (both bays)
  wall: [2.3, -4.45, 8.75, -4.15], wall_h: 2.9,  // back wall with the sign
  wash_bay: [2.6, -4.1, 5.4], dry_bay: [5.65, -4.1, 8.35], divider: [5.45, 5.6, -4.1, -1.2],
  // left bay: the car stands nose in (rear view); right bay: reversed in, nose to the street
  pocket_car: [4.0, -1.85], pocket_facing: 'sag_yukari',
  dry_car: [7.1, -1.85], dry_facing: 'sol_asagi',
  waiting: [0.4, 1.0],
  worker: [5.3, -3.95],                          // the washer waits at the back right of the wash bay (between wall and divider), clear of every car line
  helper: [9.25, -1.8],                           // the helper waits right of the shop
  helper_loop_margin: 0.3,
  loop: [[5.15, -3.9], [5.15, 0.25], [2.85, 0.25], [2.85, -3.9]],   // starts (and the rinse ends) at the back right corner, next to the waiting spot
  to_car_via: [], away_via: [[5.3, -3.95]],
  mouth: [2.4, -0.8, 5.6, 2.2],
  bucket: [1.3, -0.8],
  unit: [1.45, -4.1, 0.7, 0.6],                  // pressure unit, outside left of the shop
  hose_source: [2.42, -4.12, 1.15],              // the hose hanger on the left end of the back wall
  hose_rest: [[2.5, -3.85], [2.55, -0.2], [2.9, 0.3]],
  // routes (car centres)
  route_in: [seg([2.4, 1.0], 'sag_asagi', 4.0), seg([4.0, -0.4], 'sag_yukari', 2.4, { blend: true, event: 'turn_into_wash_bay' }), seg([4.0, -1.85], 'sag_yukari', 2.4)],
  to_dry: [seg([4.0, 1.6], 'sag_yukari', 2.4, { event: 'reverse_out_of_wash_bay' }), seg([5.6, 0.9], 'sag_asagi', 2.4, { blend: true, event: 'turn_right' }),
    seg([8.8, 0.9], 'sag_asagi', 2.4), seg([7.1, -0.3], 'sol_asagi', 2.4, { blend: true, event: 'reverse_into_dry_bay' }), seg([7.1, -1.85], 'sol_asagi', 2.4)],
  dry_exit: [seg([7.1, 1.5], 'sol_asagi', 2.4, { event: 'drive_out_of_dry_bay' }), seg([9.2, 1.0], 'sag_asagi', 2.4, { blend: true, event: 'turn_in_street' }),
    seg([11.5, 1.0], 'sag_asagi', 4.0, { release: true }), seg([16.5, 1.0], 'sag_asagi', 5.0, { state: 'leaving' })],
};

// ---------------------------------------------------------------- PNG helpers (same as asama1_cizim.js)
const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
const crc32 = (b) => { let c = 0xffffffff; for (const v of b) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc32(td)); return Buffer.concat([l, td, c]); };
function writePNG(file, w, h, rgba, opaque) {
  const bpp = opaque ? 3 : 4; const raw = Buffer.alloc(h * (w * bpp + 1));
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const i = (y * w + x) * 4, j = y * (w * bpp + 1) + 1 + x * bpp; raw[j] = rgba[i]; raw[j + 1] = rgba[i + 1]; raw[j + 2] = rgba[i + 2]; if (!opaque) raw[j + 3] = rgba[i + 3]; }
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = opaque ? 2 : 6;
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
}
const rgba = (img) => { if (img.bpp === 4) return img.px; const out = Buffer.alloc(img.w * img.h * 4); for (let i = 0; i < img.w * img.h; i++) { img.px.copy(out, i * 4, i * 3, i * 3 + 3); out[i * 4 + 3] = 255; } return out; };
const render = (svg, png) => new Promise((res) => { const p = spawn(CHROME, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1', `--window-size=${W},${H}`, '--virtual-time-budget=3000', '--default-background-color=00000000', `--screenshot=${png}`, 'file:///' + svg.replace(/\\/g, '/')], { stdio: 'ignore' }); p.on('exit', () => res()); });
const STYLE = `<style>.t{font-family:'Segoe UI Black','Arial Rounded MT Bold','Trebuchet MS',sans-serif;font-weight:900}</style>`;
const G = (x, y, z = 0) => P(x, y, z);
const TEAL = '#34c3b9', TEAL_DARK = '#1f9e95', CREAM = '#fbf4e4';

// ---------------------------------------------------------------- background
function groundSvg() {
  let s = `<rect width="${W}" height="${H}" fill="${C.grass}"/>`;
  seed(41);
  for (let i = 0; i < Math.round(80 * W * H / (1080 * 1920)); i++) { const x = rnd(0, W), y = rnd(0, H); s += `<path d="M${r1(x)},${r1(y)}l6,-12l6,12" fill="none" stroke="${C.grassDark}" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>`; }
  const [sx0, sy0, sx1, sy1] = LAY.shop;
  // far sidewalk (left and right of the shop), curb, road, near curb, near sidewalk
  s += ground(rectG(-40, LAY.sidewalk_far[0], 40, LAY.curb_far), C.walk, `stroke="${INK}" stroke-width="5"`);
  for (let x = -30; x < 40; x += 1.2) s += `<path d="M${ps(G(x, LAY.sidewalk_far[0] + 0.1))}L${ps(G(x, LAY.sidewalk_far[1] - 0.05))}" stroke="${C.walkJoint}" stroke-width="2.5"/>`;
  s += ground(rectG(-40, LAY.sidewalk_far[1], 40, LAY.curb_far), C.curb);
  s += ground(rectG(-40, LAY.road[0], 40, LAY.road[1]), C.asphalt, `stroke="${INK}" stroke-width="5"`);
  for (let x = -30; x < 40; x += 2.6) s += ground(rectG(x, LAY.centre_line - 0.07, x + 1.3, LAY.centre_line + 0.07), C.asphaltLine);
  s += ground(rectG(-40, LAY.road[1], 40, LAY.curb_near), C.curb, `stroke="${INK}" stroke-width="4"`);
  s += ground(rectG(-40, LAY.curb_near, 40, LAY.sidewalk_near[1]), C.walk, `stroke="${INK}" stroke-width="5"`);
  for (let x = -30; x < 40; x += 1.2) s += `<path d="M${ps(G(x, LAY.curb_near + 0.1))}L${ps(G(x, LAY.sidewalk_near[1] - 0.1))}" stroke="${C.walkJoint}" stroke-width="2.5"/>`;
  // yard behind the far sidewalk (paved strip where the unit stands)
  s += ground(rectG(0.6, -4.6, sx0, LAY.sidewalk_far[0]), C.concrete, `stroke="${INK}" stroke-width="4"`);
  s += ground(rectG(sx1 + 0.3, -4.6, 11.5, LAY.sidewalk_far[0]), C.concrete, `stroke="${INK}" stroke-width="4"`);
  // the shop forecourt: plain concrete from the back wall to the curb
  s += ground(rectG(sx0, sy0, sx1 + 0.3, sy1 + 0.02), C.concrete, `stroke="${INK}" stroke-width="5"`);
  for (let y = sy0 + 1.4; y < sy1 - 0.3; y += 1.4) s += `<path d="M${ps(G(sx0 + 0.05, y))}L${ps(G(sx1 + 0.25, y))}" stroke="${C.joint}" stroke-width="3"/>`;
  // bay lines (teal), the low divider kerb between the bays, a drain in each bay
  const line = (x, y0, y1) => ground(rectG(x - 0.05, y0, x + 0.05, y1), TEAL);
  s += line(LAY.wash_bay[0], LAY.wash_bay[1], 0.0) + line(LAY.dry_bay[2], LAY.dry_bay[1], 0.0);
  s += ground(rectG(LAY.wash_bay[0], -0.12, LAY.wash_bay[2], -0.02), TEAL) + ground(rectG(LAY.dry_bay[0], -0.12, LAY.dry_bay[2], -0.02), TEAL);
  const [d0, d1, dy0, dy1] = LAY.divider;
  s += box(d0, dy0, 0, d1 - d0, dy1 - dy0, 0.14, '#e0d6c0', { lw: 3.5 });
  for (const cx of [4.0, 7.1]) {
    const g0 = [cx - 0.35, -3.3];
    s += ground(rectG(g0[0], g0[1], g0[0] + 0.7, g0[1] + 0.3), '#9aa3ad', `stroke="${INK}" stroke-width="3"`);
    for (let k = 1; k < 5; k++) s += `<path d="M${ps(G(g0[0] + k * 0.14, g0[1] + 0.05))}L${ps(G(g0[0] + k * 0.14, g0[1] + 0.25))}" stroke="${INK}" stroke-width="2.5"/>`;
  }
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
  // neighbourhood behind the shop
  s += house(-4.2, -10.6, 4.2, 3.4, 2.7, '#f6dca0', '#4f9e68', { win: 2 });
  s += house(3.0, -11.0, 4.4, 3.2, 2.9, '#f2d6c4', '#d9704f', { win: 2 });
  s += tree(-0.6, -6.4, 0.95, 51) + tree(10.6, -6.6, 0.9, 52) + tree(-3.4, -5.6, 0.85, 53);
  // pressure unit, outside left of the shop
  {
    const [ux, uy, uw, ud] = LAY.unit;
    s += shadowBox(ux, uy, uw, ud, 1.2, 0.18) + box(ux, uy, 0, uw, ud, 1.15, C.yellow, { lw: 4.5 });
    s += `<path d="${polyS(disc3([ux + uw * 0.5, uy + ud + 0.01, 0.7], [1, 0, 0], [0, 0, 1], 0.26))}" fill="${C.water}" ${o(3.5)}/><path d="${polyS(disc3([ux + uw * 0.5, uy + ud + 0.02, 0.7], [1, 0, 0], [0, 0, 1], 0.09, 12))}" fill="${INK}"/>`;
    // feed from the unit to the hose hanger on the wall
    const a = P(ux + uw, uy + 0.3, 0.6), b = P(LAY.wall[0], -4.05, 1.0), c = P(LAY.hose_source[0], LAY.hose_source[1], LAY.hose_source[2] - 0.15);
    s += `<path d="M${ps(a)}Q${ps(b)} ${ps(c)}" fill="none" stroke="${INK}" stroke-width="13" stroke-linecap="round"/><path d="M${ps(a)}Q${ps(b)} ${ps(c)}" fill="none" stroke="${TEAL}" stroke-width="7" stroke-linecap="round"/>`;
  }
  // the shop building: a shallow block with a flat roof; from the street two framed openings show what each bay is for
  const [wx0, wy0, wx1, wy1] = LAY.wall, wh = LAY.wall_h, fy = wy1 + 0.01;
  const by0 = wy1 - 2.45;                                  // depth of the building behind the front wall
  const WALL = '#f5ecd8', DARKIN = '#2c3252', INNER = '#3b4369', FRAME = TEAL, PLATE = '#fffdf6';
  s += shadowBox(wx0, by0, wx1 - wx0, wy1 - by0, wh + 0.6, 0.18);
  s += box(wx0, by0, 0, wx1 - wx0, wy1 - by0, wh, WALL, { lw: 5, colTop: '#dcd3c1' });
  // flat roof: a parapet ring and a small roof unit
  s += `<path d="${poly3([[wx0 + 0.18, by0 + 0.18, wh], [wx1 - 0.18, by0 + 0.18, wh], [wx1 - 0.18, wy1 - 0.18, wh], [wx0 + 0.18, wy1 - 0.18, wh]])}" fill="#cfc6b3" ${o(3)}/>`;
  s += box(wx0 + 0.9, by0 + 0.5, wh, 0.9, 0.7, 0.45, '#c9cfd8', { lw: 3.5 });
  // a service window on the side face (+x)
  s += `<path d="${poly3([[wx1 + 0.01, by0 + 0.7, 0.9], [wx1 + 0.01, by0 + 1.6, 0.9], [wx1 + 0.01, by0 + 1.6, 1.9], [wx1 + 0.01, by0 + 0.7, 1.9]])}" fill="#8fc3d0" ${o(3.5)}/>`;
  const face = (x0, x1, z0, z1, fill, w = 3.5, dy = 0) => `<path d="${poly3([[x0, fy + dy, z0], [x1, fy + dy, z0], [x1, fy + dy, z1], [x0, fy + dy, z1]])}" fill="${fill}" ${o(w)}/>`;
  // two openings: left = washing, right = drying
  const OPEN = { yikama: [3.05, 5.2], kurulama: [5.85, 7.3] }, OZ = 1.8;
  // teal band on the wall pieces between the openings
  for (const [a, b] of [[wx0, OPEN.yikama[0] - 0.14], [OPEN.yikama[1] + 0.14, OPEN.kurulama[0] - 0.14], [OPEN.kurulama[1] + 0.14, wx1]]) if (b - a > 0.05) s += face(a, b, 1.35, 1.6, TEAL, 3);
  const bottle = (x, z, col, w = 0.16, h = 0.34) => face(x, x + w, z, z + h, col, 2.5, 0.03) + face(x + w * 0.3, x + w * 0.7, z + h, z + h + 0.08, '#e9edf2', 2, 0.03);
  for (const [kind, [x0, x1]] of Object.entries(OPEN)) {
    // inside: a dark back with a lighter wall band, shelves and the bay's own equipment
    s += face(x0, x1, 0, OZ, DARKIN, 4);
    s += face(x0 + 0.08, x1 - 0.08, 0.55, OZ - 0.3, INNER, 0);
    if (kind === 'yikama') {
      for (const z of [0.95]) s += face(x0 + 0.15, x1 - 0.15, z - 0.05, z, '#c79a6a', 2.5, 0.02);
      [['#2f6fe0', 0.25], ['#2f6fe0', 0.48], ['#f6a12e', 0.75], ['#f6a12e', 0.98], ['#34c3b9', 1.25], ['#e2513f', 1.5]].forEach(([c, dx], i) => { s += bottle(x0 + dx, 0.95, c, 0.16, 0.3); });
      // a bucket and a stack of sponges on the floor inside
      s += face(x0 + 1.55, x0 + 1.9, 0.05, 0.42, '#c9cfd8', 3, 0.04) + face(x0 + 1.6, x0 + 1.85, 0.42, 0.5, '#fdfdfb', 2, 0.04);
      s += face(x0 + 0.3, x0 + 0.62, 0.05, 0.16, '#f6c533', 2.5, 0.04) + face(x0 + 0.3, x0 + 0.62, 0.16, 0.27, '#34c3b9', 2.5, 0.04);
    } else {
      // towel shelves and a wall-mounted air blower
      s += face(x0 + 0.15, x1 - 0.15, 1.15, 1.2, '#c79a6a', 2.5, 0.02);
      [['#f4ead6'], ['#2f6fe0'], ['#34c3b9'], ['#f4ead6']].forEach(([c], i) => { s += face(x0 + 0.2 + i * 0.27, x0 + 0.42 + i * 0.27, 1.2, 1.37, c, 2.5, 0.03); });
      s += face(x0 + 0.2, x0 + 0.75, 0.35, 0.95, '#c9cfd8', 3, 0.03);
      const fc = P(x0 + 0.475, fy + 0.05, 0.65);
      s += `<circle cx="${r1(fc[0])}" cy="${r1(fc[1])}" r="15" fill="${INNER}" ${o(3)}/><path d="M${r1(fc[0] - 9)},${r1(fc[1])}h18M${r1(fc[0])},${r1(fc[1] - 9)}v18" stroke="#c9cfd8" stroke-width="3"/>`;
      s += [0.45, 0.63, 0.81].map((z) => `<path d="M${ps(P(x0 + 0.85, fy + 0.04, z))}L${ps(P(x0 + 1.25, fy + 0.04, z - 0.04))}" stroke="#b8f3ec" stroke-width="4" stroke-linecap="round"/>`).join('');
    }
    // a half-open roller door at the top of the opening
    s += face(x0, x1, OZ - 0.32, OZ, '#c9cfd8', 3.5);
    for (const z of [OZ - 0.22, OZ - 0.12]) s += `<path d="M${ps(P(x0 + 0.05, fy + 0.02, z))}L${ps(P(x1 - 0.05, fy + 0.02, z))}" stroke="${mix('#c9cfd8', INK, 0.35)}" stroke-width="2.5"/>`;
    // the frame: two posts and a lintel, standing a little proud of the wall
    s += face(x0 - 0.14, x0, 0, OZ + 0.14, FRAME, 4, 0.04) + face(x1, x1 + 0.14, 0, OZ + 0.14, FRAME, 4, 0.04) + face(x0 - 0.14, x1 + 0.14, OZ, OZ + 0.14, FRAME, 4, 0.04);
    // plaque above the opening with the bay's icon (no words)
    const mx = (x0 + x1) / 2, pz0 = OZ + 0.2, pz1 = OZ + 0.58;
    s += face(mx - 0.42, mx + 0.42, pz0, pz1, PLATE, 3.5, 0.03);
    const c = P(mx, fy + 0.05, (pz0 + pz1) / 2);
    if (kind === 'yikama') {
      s += `<path d="M${r1(c[0] - 6)},${r1(c[1] - 14)}c9,12 9,22 0,24c-9,-2 -9,-12 0,-24Z" fill="${C.water}" ${o(2.5)}/>` + [[14, -6, 7], [22, 4, 5], [-18, 2, 6]].map(([dx, dy, r]) => `<circle cx="${r1(c[0] + dx)}" cy="${r1(c[1] + dy)}" r="${r}" fill="#ffffff" ${o(2.2)}/>`).join('');
    } else {
      s += `<path d="M${r1(c[0] - 22)},${r1(c[1] - 10)}h22v20h-22Z" fill="#2f6fe0" ${o(2.5)}/><path d="M${r1(c[0] - 20)},${r1(c[1] - 2)}h18" stroke="#ffffff" stroke-width="2.5"/>` + [-6, 1, 8].map((dy) => `<path d="M${r1(c[0] + 6)},${r1(c[1] + dy)}q7,-4 14,0" fill="none" stroke="${C.water}" stroke-width="3.5" stroke-linecap="round"/>`).join('');
    }
  }
  // hose hanger (reel) on the left end of the wall, a coil of teal hose on it
  {
    const [hx, hy, hz] = LAY.hose_source;
    s += `<path d="${polyS(disc3([hx + 0.25, fy + 0.02, hz + 0.2], [1, 0, 0], [0, 0, 1], 0.34))}" fill="#c9cfd8" ${o(4)}/>`;
    s += `<path d="${polyS(disc3([hx + 0.25, fy + 0.05, hz + 0.2], [1, 0, 0], [0, 0, 1], 0.25))}" fill="none" stroke="${INK}" stroke-width="12"/><path d="${polyS(disc3([hx + 0.25, fy + 0.05, hz + 0.2], [1, 0, 0], [0, 0, 1], 0.25))}" fill="none" stroke="${TEAL}" stroke-width="6"/>`;
    s += `<circle cx="${r1(P(hx + 0.25, fy + 0.06, hz + 0.2)[0])}" cy="${r1(P(hx + 0.25, fy + 0.06, hz + 0.2)[1])}" r="7" fill="${INK}"/>`;
  }
  // towel shelf on the right end of the wall: a plank and folded towels, towels hanging under it
  {
    const x0 = 7.45, z = 1.75;
    s += box(x0, fy, z - 0.08, 0.85, 0.28, 0.08, '#c79a6a', { lw: 3 });
    const tw = [['#f4ead6', C.water], ['#2f6fe0', '#ffffff'], [TEAL, '#ffffff']];
    tw.forEach(([col, st], i) => { s += box(x0 + 0.05 + i * 0.27, fy + 0.03, z, 0.24, 0.22, 0.16, col, { lw: 3 }); s += `<path d="M${ps(P(x0 + 0.07 + i * 0.27, fy + 0.26, z + 0.08))}L${ps(P(x0 + 0.27 + i * 0.27, fy + 0.26, z + 0.08))}" stroke="${st}" stroke-width="3"/>`; });
    s += `<path d="${poly3([[x0 + 0.1, fy + 0.02, z - 0.1], [x0 + 0.4, fy + 0.02, z - 0.1], [x0 + 0.4, fy + 0.02, z - 0.7], [x0 + 0.1, fy + 0.02, z - 0.62]])}" fill="#2f6fe0" ${o(3)}/>`;
    s += `<path d="${poly3([[x0 + 0.48, fy + 0.02, z - 0.1], [x0 + 0.78, fy + 0.02, z - 0.1], [x0 + 0.78, fy + 0.02, z - 0.6], [x0 + 0.48, fy + 0.02, z - 0.68]])}" fill="#f4ead6" ${o(3)}/>`;
  }
  // the sign: a teal board on top of the wall, a bubble logo and the shop's name
  {
    const sx0 = 3.0, sx1 = 8.2, z0 = wh - 0.05, z1 = wh + 0.85;
    s += box(sx0, wy1 - 0.12, z0, sx1 - sx0, 0.14, z1 - z0, TEAL, { lw: 5, colY: TEAL });
    s += `<path d="${poly3([[sx0 + 0.12, wy1 + 0.03, z0 + 0.12], [sx1 - 0.12, wy1 + 0.03, z0 + 0.12], [sx1 - 0.12, wy1 + 0.03, z1 - 0.12], [sx0 + 0.12, wy1 + 0.03, z1 - 0.12]])}" fill="${CREAM}" ${o(3.5)}/>`;
    for (const [bx, bz, r] of [[sx0 + 0.45, z0 + 0.45, 13], [sx0 + 0.7, z0 + 0.58, 9], [sx0 + 0.66, z0 + 0.3, 7]]) { const q = P(bx, wy1 + 0.04, bz); s += `<circle cx="${r1(q[0])}" cy="${r1(q[1])}" r="${r}" fill="${C.waterLight}" ${o(3)}/>`; }
    // name, sheared to lie on the +y face of the board
    const a = P(sx0 + 0.95, wy1 + 0.04, z0 + 0.3), b = P(sx0 + 0.95 + 1, wy1 + 0.04, z0 + 0.3);
    const ux = (b[0] - a[0]), uy = (b[1] - a[1]);
    s += `<text class="t" font-size="34" fill="${INK}" transform="matrix(${r1(ux / K)} ${r1(uy / K)} 0 1 ${r1(a[0])} ${r1(a[1])})">KÖPÜK YIKAMA</text>`;
  }
  return s;
}

// near side: a few trees on the grass below the road, clear of the cars
function frontSvg() {
  return tree(2.0, 7.4, 1.0, 61) + tree(10.8, 7.8, 0.95, 62) + tree(15.6, 6.9, 0.9, 63);
}

// ---------------------------------------------------------------- sprites
const pieces = [];
const add = (p) => pieces.push(p);
add({ file: 'arka_plan.png', body: groundSvg() + backSvg() + frontSvg() + ekCevre('on'), mode: 'full', note: 'Opak. Sokak, iki bölmeli dükkânın beton zemini, bölme çizgileri, arka duvar, tabela, hortum askısı, havlu rafı, basınç ünitesi, arkadaki evler ve öndeki ağaçlar.' });
add({ file: 'kova.png', body: (() => { const b = G(...LAY.bucket); return `<ellipse cx="${r1(b[0] + 12)}" cy="${r1(b[1] + 3)}" rx="34" ry="11" fill="${INK}" opacity="0.2"/><path d="M${r1(b[0] - 26)},${r1(b[1] - 44)}L${r1(b[0] + 26)},${r1(b[1] - 44)}L${r1(b[0] + 20)},${r1(b[1])}L${r1(b[0] - 20)},${r1(b[1])}Z" fill="${C.hub}" ${o(4)}/><ellipse cx="${r1(b[0])}" cy="${r1(b[1] - 44)}" rx="26" ry="9" fill="${C.waterLight}" ${o(3.5)}/>` + [[-10, -50, 9], [6, -53, 10], [16, -47, 7]].map(([dx, dy, r]) => `<circle cx="${r1(b[0] + dx)}" cy="${r1(b[1] + dy)}" r="${r}" fill="${C.foam}" ${o(2.5)}/>`).join(''); })(), anchor: G(...LAY.bucket), note: 'köpüklü kova' });

(async () => {
  const jobs = pieces.filter(p => !process.env.SADECE || process.env.SADECE.split(',').includes(p.file)).map((p, i) => { const base = path.join(TMP, 'c' + i); fs.writeFileSync(base + '.svg', `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">${STYLE}${p.body}</svg>`); return { svg: base + '.svg', png: base + '.png', p }; });
  let i = 0; await Promise.all(Array.from({ length: 3 }, async () => { while (i < jobs.length) { const j = jobs[i++]; await render(j.svg, j.png); } }));
  for (let t = 0; t < 3; t++) for (const j of jobs) if (!fs.existsSync(j.png)) await render(j.svg, j.png);
  for (const j of jobs) {
    const p = j.p, img = readPNG(j.png), px = rgba(img);
    if (img.w !== W || img.h !== H) throw new Error(p.file + ' rendered ' + img.w + 'x' + img.h);
    if (p.mode === 'full') { writePNG(path.join(OUT, p.file), W, H, px, true); p.pos = [0, 0]; p.size = [W, H]; continue; }
    let x0 = W, y0 = H, x1 = -1, y1 = -1;
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if (px[(y * W + x) * 4 + 3] > 2) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
    if (x1 < 0) throw new Error(p.file + ' empty');
    x0 -= 2; y0 -= 2; const w = x1 - x0 + 3, h = y1 - y0 + 3; const out = Buffer.alloc(w * h * 4);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const sx = x + x0, sy = y + y0; if (sx < 0 || sy < 0 || sx >= W || sy >= H) continue; px.copy(out, (y * w + x) * 4, (sy * W + sx) * 4, (sy * W + sx) * 4 + 4); }
    writePNG(path.join(OUT, p.file), w, h, out, false); p.pos = [x0, y0]; p.size = [w, h];
  }
  const sp = (q) => [r1(q[0]), r1(q[1])];
  const J = {
    not: 'Aşama 3 · İlk Dükkân: sokağa bakan, yan yana iki tek araçlık bölmeli küçük oto yıkama dükkânı (solda yıkama, sağda kurulama). asama3_cizim.js üretti; çizim kodu ve kamera ölçeği onaylı kareyle aynı, yalnızca orijin farklı.',
    kamera: { K, KZ: r1(KZ), orijin: [OX, OY], formul: 'ekran_x = OX + (x - y) * K ; ekran_y = OY + (x + y) * K / 2 - z * KZ' },
    yerlesim: LAY,
    parcalar: Object.fromEntries(pieces.map(p => [p.file, { konum: p.pos, boyut: p.size, ...(p.anchor ? { sira_y: r1(p.anchor[1]), zemin_noktasi: sp(p.anchor) } : {}), not: p.note }])),
  };
  fs.writeFileSync(path.join(OUT, 'asama3.json'), JSON.stringify(J, null, 2));
  console.log('pieces', pieces.length, 'out', OUT);
})();
