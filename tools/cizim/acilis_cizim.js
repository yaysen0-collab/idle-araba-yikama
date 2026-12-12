'use strict';
// Idle Araba Yıkama — opening screen art, in the game's diagonal 2D drawing language (izometrik.js):
//  acilis_logo.png   the logo (transparent): "Idle" pill, ARABA / YIKAMA in thick ink-outlined letters, foam bubbles.
//                    Also the boot splash and the iOS launch image, on the opening screen's background colour.
//  acilis_splash.png the logo centred on a transparent 1600x1600 square: boot splash (stretch mode Keep) and
//                    iOS launch image, so the logo covers ~60 % of a portrait screen width on any phone.
//  acilis_sahne.png  the approved blue hatchback on a turquoise wash pad, foam on roof and bonnet, bubbles (transparent).
// usage: node acilis_cizim.js <out-dir (empty)> <scratch-dir>
const fs = require('fs');
const path = require('path');
const { spawn } = require('child_process');
const M = require('./izometrik.js');
const { P, r1, INK, C, car, foamCluster, ground, rectG } = M;

const OUT = path.resolve(process.argv[2]), TMP = path.resolve(process.argv[3]);
if (fs.existsSync(OUT) && fs.readdirSync(OUT).length) throw new Error('target exists and is not empty: ' + OUT);
fs.mkdirSync(OUT, { recursive: true }); fs.mkdirSync(TMP, { recursive: true });
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const FONT = `font-family:'Segoe UI Black','Arial Rounded MT Bold','Trebuchet MS',sans-serif;font-weight:900`;
const render = (svg, png, w, h) => new Promise((res) => { const p = spawn(CHROME, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1', `--window-size=${w},${h}`, '--virtual-time-budget=3000', '--default-background-color=00000000', `--screenshot=${png}`, 'file:///' + svg.replace(/\\/g, '/')], { stdio: 'ignore' }); p.on('exit', () => res()); });
const doc = (w, h, body) => `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">${body}</svg>`;
// a soap bubble: ink rim, pale fill, white glint
const bubble = (x, y, r) => `<circle cx="${r1(x)}" cy="${r1(y)}" r="${r1(r + 4)}" fill="${INK}"/><circle cx="${r1(x)}" cy="${r1(y)}" r="${r1(r)}" fill="#eaf8fb"/><circle cx="${r1(x - r * 0.32)}" cy="${r1(y - r * 0.34)}" r="${r1(r * 0.26)}" fill="#ffffff"/>`;

// ---------------------------------------------------------------- logo (1000 x 560)
function logo() {
  const LW = 1000, LH = 560; let s = '';
  // "Idle" pill
  s += `<g transform="translate(500,92) rotate(-4)"><rect x="-120" y="-50" width="240" height="100" rx="50" fill="${C.padEdge}" stroke="${INK}" stroke-width="10"/>`;
  s += `<text x="0" y="28" text-anchor="middle" font-size="76" fill="#ffffff" style="${FONT}">Idle</text></g>`;
  // ARABA / YIKAMA: drop shade, thick ink outline, fill, a light top highlight
  const word = (txt, y, size, fill, hi) => {
    const t = (extra) => `<text x="500" y="${y}" text-anchor="middle" font-size="${size}" style="${FONT};letter-spacing:4px" ${extra}>${txt}</text>`;
    return t(`fill="${INK}" stroke="${INK}" stroke-width="30" stroke-linejoin="round" transform="translate(0,12)"`) +
      t(`fill="${fill}" stroke="${INK}" stroke-width="22" stroke-linejoin="round" paint-order="stroke"`) +
      `<clipPath id="hi${y}"><rect x="0" y="${y - size * 0.74}" width="${LW}" height="${size * 0.3}"/></clipPath>` + t(`fill="${hi}" clip-path="url(#hi${y})"`);
  };
  s += `<g transform="rotate(-4 500 300)">` + word('ARABA', 300, 176, '#ffffff', '#ffffff') + word('YIKAMA', 486, 176, C.yellow, '#ffe58a') + `</g>`;
  // foam on the letters' corners and a few loose bubbles
  s += foamCluster([[96, 232, 30], [134, 206, 24], [70, 196, 18], [120, 254, 18]]);
  s += foamCluster([[906, 420, 28], [872, 444, 22], [934, 448, 18], [890, 398, 16]]);
  s += bubble(842, 150, 22) + bubble(890, 110, 13) + bubble(150, 470, 16) + bubble(108, 506, 10);
  return { svg: doc(LW, LH, s), w: LW, h: LH };
}

// ---------------------------------------------------------------- scene (1080 x 900): pad, hatchback, foam, bubbles
function scene() {
  const SW = 1080, SH = 900, K = 1.75;
  const O = P(0, 0, 0);
  // everything in the game's world coordinates, then scaled around the car's ground centre
  const g = (inner) => `<g transform="translate(${SW / 2},${SH * 0.62}) scale(${K}) translate(${r1(-O[0])},${r1(-O[1])})">${inner}</g>`;
  let w = '';
  const [x0, y0, x1, y1] = [-2.4, -1.55, 2.4, 1.55];
  w += ground(rectG(x0 + 0.12, y0 + 0.2, x1 + 0.12, y1 + 0.2), INK, 'opacity="0.18"');
  w += ground(rectG(x0, y0, x1, y1), C.pad, `stroke="${C.padEdge}" stroke-width="9"`);
  w += ground(rectG(x0, y0, x1, y1), 'none', `stroke="${INK}" stroke-width="4"`);
  for (let k = 1; k < 6; k++) { const y = y0 + (y1 - y0) * k / 6; const a = P(x1 - 0.5, y, 0), b = P(x1 - 0.18, y, 0); w += `<path d="M${r1(a[0])},${r1(a[1])}L${r1(b[0])},${r1(b[1])}" stroke="${C.padEdge}" stroke-width="5" stroke-linecap="round"/>`; }
  // puddles of foam on the pad
  for (const [x, y, rx] of [[-1.7, 1.25, 0.36], [1.9, 1.15, 0.3], [0.4, 1.35, 0.42]]) { const c = P(x, y, 0); w += `<ellipse cx="${r1(c[0])}" cy="${r1(c[1])}" rx="${r1(rx * 70)}" ry="${r1(rx * 30)}" fill="${C.foam}" stroke="${INK}" stroke-width="3"/>`; }
  const c = car(0, 0, 'x', '#2f6fe0');
  w += c.svg;
  // foam on the roof and the bonnet, a little on the near side
  const fc = (x, y, z, list) => { const p = P(x, y, z); return foamCluster(list.map(([dx, dy, r]) => [p[0] + dx, p[1] + dy, r])); };
  w += fc(-0.3, 0, 1.52, [[-26, 2, 20], [0, -10, 24], [24, 2, 18], [6, 14, 15], [-14, 16, 13], [38, -8, 12]]);
  w += fc(1.15, 0.1, 0.9, [[-14, 0, 15], [8, -6, 17], [22, 8, 12], [0, 12, 11]]);
  w += fc(-1.2, 0.88, 0.78, [[-6, 0, 12], [10, -4, 10], [4, 10, 9]]);
  let s = g(w);
  // loose bubbles above (screen space)
  for (const [x, y, r] of [[230, 210, 24], [176, 150, 14], [858, 230, 20], [906, 168, 12], [780, 120, 9], [300, 120, 10], [960, 300, 8]]) s += bubble(x, y, r);
  return { svg: doc(SW, SH, s), w: SW, h: SH };
}

(async () => {
  const L = logo();
  const splash = { svg: doc(1600, 1600, '<g transform="translate(300,520)">' + L.svg.replace(/^<svg[^>]*>/, '').replace(/<\/svg>$/, '') + '</g>'), w: 1600, h: 1600 };
  for (const [name, art] of [['acilis_logo', L], ['acilis_splash', splash], ['acilis_sahne', scene()]]) {
    const svg = path.join(TMP, name + '.svg'), png = path.join(OUT, name + '.png');
    fs.writeFileSync(svg, art.svg);
    for (let t = 0; t < 4 && !fs.existsSync(png); t++) await render(svg, png, art.w, art.h);
    if (!fs.existsSync(png)) throw new Error('not rendered: ' + name);
    console.log(name, art.w + 'x' + art.h);
  }
})();
