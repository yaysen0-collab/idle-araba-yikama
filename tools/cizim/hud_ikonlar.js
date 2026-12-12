'use strict';
// HUD icons (2nd delivery), drawn with the shapes of docs/iphone/hud/hud_onizleme.js (the approved draft):
// cream tiles, thick ink outline, teal / yellow / coral accents. No real-money symbols anywhere.
// Every piece is drawn on one sheet and cut out by its fixed box, so sizes never drift.
// usage: node hud_ikonlar.js <out-dir: assets/arayuz> <scratch-dir>
const fs = require('fs'), path = require('path'), zlib = require('zlib'), { spawn } = require('child_process');
const { readPNG } = require('./pngcheck.js');
const OUT = path.resolve(process.argv[2]), TMP = path.resolve(process.argv[3]);
fs.mkdirSync(OUT, { recursive: true });
fs.mkdirSync(TMP, { recursive: true });
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const INK = '#1f2440', CREAM = '#fbf4e4', TEAL = '#34c3b9', TEAL_D = '#1f9e95', YEL = '#f6c533', CORAL = '#ef7f5a', SKIN = '#f0b98d', GREEN = '#5fbf5a';
const o = (w = 5) => `stroke="${INK}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"`;

// ---------- shapes (same as the draft)
const coin = (cx, cy, r) => `<circle cx="${cx}" cy="${cy}" r="${r}" fill="${YEL}" ${o(r * 0.12)}/><circle cx="${cx}" cy="${cy}" r="${r * 0.72}" fill="#ffd95a" stroke="#d9a520" stroke-width="${r * 0.08}"/>` +
  `<path d="M${cx},${cy - r * 0.48} C${cx + r * 0.36},${cy - r * 0.05} ${cx + r * 0.34},${cy + r * 0.42} ${cx},${cy + r * 0.42} C${cx - r * 0.34},${cy + r * 0.42} ${cx - r * 0.36},${cy - r * 0.05} ${cx},${cy - r * 0.48}Z" fill="${TEAL}" ${o(r * 0.09)}/>` +
  `<circle cx="${cx - r * 0.1}" cy="${cy + r * 0.12}" r="${r * 0.1}" fill="#fff"/>`;
const gem = (cx, cy, s) => { const w = s, h = s * 0.82; const top = cy - h * 0.42, mid = cy - h * 0.12, bot = cy + h * 0.5;
  return `<path d="M${cx - w * 0.3},${top} L${cx + w * 0.3},${top} L${cx + w * 0.5},${mid} L${cx},${bot} L${cx - w * 0.5},${mid}Z" fill="#5fd8cf" ${o(s * 0.08)}/>` +
    `<path d="M${cx - w * 0.5},${mid} L${cx + w * 0.5},${mid} M${cx - w * 0.14},${top} L${cx - w * 0.2},${mid} L${cx},${bot} L${cx + w * 0.2},${mid} L${cx + w * 0.14},${top}" fill="none" stroke="${INK}" stroke-width="${s * 0.05}" stroke-linejoin="round"/>` +
    `<path d="M${cx - w * 0.26},${top + 3} L${cx - w * 0.14},${top + 3} L${cx - w * 0.2},${mid - 3}Z" fill="#fff" opacity="0.7"/>`; };
const sparkle = (x, y, r, col = '#fff6c8') => `<path d="M${x},${y - r} Q${x + r * 0.18},${y - r * 0.18} ${x + r},${y} Q${x + r * 0.18},${y + r * 0.18} ${x},${y + r} Q${x - r * 0.18},${y + r * 0.18} ${x - r},${y} Q${x - r * 0.18},${y - r * 0.18} ${x},${y - r}Z" fill="${col}" ${o(r * 0.16)}/>`;
const carIcon = (cx, cy, s) => `<path d="M${cx - s * 0.46},${cy + s * 0.12} L${cx - s * 0.4},${cy - s * 0.08} L${cx - s * 0.2},${cy - s * 0.1} L${cx - s * 0.08},${cy - s * 0.3} L${cx + s * 0.22},${cy - s * 0.3} L${cx + s * 0.36},${cy - s * 0.08} L${cx + s * 0.46},${cy - s * 0.04} L${cx + s * 0.46},${cy + s * 0.16}Z" fill="#2f6fe0" ${o(s * 0.06)}/>` +
  `<path d="M${cx - s * 0.04},${cy - s * 0.24} L${cx + s * 0.18},${cy - s * 0.24} L${cx + s * 0.27},${cy - s * 0.1} L${cx - s * 0.1},${cy - s * 0.1}Z" fill="#9fd3e0" ${o(s * 0.04)}/>` +
  `<circle cx="${cx - s * 0.24}" cy="${cy + s * 0.17}" r="${s * 0.11}" fill="#2a2d3a" ${o(s * 0.04)}/><circle cx="${cx + s * 0.27}" cy="${cy + s * 0.17}" r="${s * 0.11}" fill="#2a2d3a" ${o(s * 0.04)}/>` + sparkle(cx + s * 0.36, cy - s * 0.34, s * 0.13);
const basket = (cx, cy, s) => `<path d="M${cx - s * 0.22},${cy - s * 0.1} Q${cx},${cy - s * 0.55} ${cx + s * 0.22},${cy - s * 0.1}" fill="none" ${o(s * 0.07)}/>` +
  `<path d="M${cx - s * 0.42},${cy - s * 0.1} L${cx + s * 0.42},${cy - s * 0.1} L${cx + s * 0.32},${cy + s * 0.34} L${cx - s * 0.32},${cy + s * 0.34}Z" fill="${CREAM}" ${o(s * 0.065)}/>` +
  `<path d="M${cx - s * 0.13},${cy - s * 0.02} L${cx - s * 0.1},${cy + s * 0.26} M${cx + s * 0.13},${cy - s * 0.02} L${cx + s * 0.1},${cy + s * 0.26} M${cx - s * 0.37},${cy + s * 0.1} L${cx + s * 0.37},${cy + s * 0.1}" stroke="${INK}" stroke-width="${s * 0.05}" stroke-linecap="round"/>` +
  `<circle cx="${cx - s * 0.18}" cy="${cy - s * 0.2}" r="${s * 0.09}" fill="#fff" ${o(s * 0.03)}/><circle cx="${cx + s * 0.02}" cy="${cy - s * 0.26}" r="${s * 0.06}" fill="#fff" ${o(s * 0.03)}/>`;
const hammer = (cx, cy, s) => `<g transform="translate(${cx},${cy}) rotate(45)"><path d="M0,${-s * 0.06}V${s * 0.42}" fill="none" ${o(s * 0.11)}/><rect x="${-s * 0.28}" y="${-s * 0.36}" width="${s * 0.52}" height="${s * 0.26}" rx="${s * 0.06}" fill="${YEL}" ${o(s * 0.08)}/></g>`;
const mapIcon = (cx, cy, s) => `<path d="M${cx - s * 0.4},${cy - s * 0.26} L${cx - s * 0.13},${cy - s * 0.36} L${cx + s * 0.13},${cy - s * 0.26} L${cx + s * 0.4},${cy - s * 0.36} L${cx + s * 0.4},${cy + s * 0.3} L${cx + s * 0.13},${cy + s * 0.4} L${cx - s * 0.13},${cy + s * 0.3} L${cx - s * 0.4},${cy + s * 0.4}Z" fill="#a9d07c" ${o(s * 0.06)}/>` +
  `<path d="M${cx - s * 0.13},${cy - s * 0.36} V${cy + s * 0.3} M${cx + s * 0.13},${cy - s * 0.26} V${cy + s * 0.4}" stroke="${INK}" stroke-width="${s * 0.04}"/>` +
  `<path d="M${cx + s * 0.05},${cy + s * 0.12} C${cx - s * 0.2},${cy - s * 0.12} ${cx - s * 0.12},${cy - s * 0.38} ${cx + s * 0.05},${cy - s * 0.38} C${cx + s * 0.22},${cy - s * 0.38} ${cx + s * 0.3},${cy - s * 0.12} ${cx + s * 0.05},${cy + s * 0.12}Z" fill="${CORAL}" ${o(s * 0.05)}/><circle cx="${cx + s * 0.05}" cy="${cy - s * 0.2}" r="${s * 0.06}" fill="#fff"/>`;
const graph = (cx, cy, s) => [[-0.28, 0.12], [-0.06, -0.02], [0.16, -0.18]].map(([dx, h], i) => `<rect x="${cx + dx * s - s * 0.08}" y="${cy + h * s}" width="${s * 0.16}" height="${(0.36 - h) * s}" rx="${s * 0.03}" fill="${[TEAL, YEL, CORAL][i]}" ${o(s * 0.045)}/>`).join('') +
  `<path d="M${cx - s * 0.38},${cy - s * 0.02} L${cx - s * 0.12},${cy - s * 0.2} L${cx + s * 0.04},${cy - s * 0.1} L${cx + s * 0.32},${cy - s * 0.38}" fill="none" stroke="${TEAL_D}" stroke-width="${s * 0.08}" stroke-linecap="round" stroke-linejoin="round"/><path d="M${cx + s * 0.18},${cy - s * 0.4} L${cx + s * 0.34},${cy - s * 0.4} L${cx + s * 0.34},${cy - s * 0.24}" fill="none" stroke="${TEAL_D}" stroke-width="${s * 0.08}" stroke-linecap="round" stroke-linejoin="round"/>`;
const gear = (cx, cy, s) => { let d = ''; for (let i = 0; i < 8; i++) d += `<rect x="${cx - s * 0.07}" y="${cy - s * 0.42}" width="${s * 0.14}" height="${s * 0.2}" rx="${s * 0.03}" fill="${CREAM}" ${o(s * 0.05)} transform="rotate(${i * 45} ${cx} ${cy})"/>`;
  return d + `<circle cx="${cx}" cy="${cy}" r="${s * 0.3}" fill="${CREAM}" ${o(s * 0.06)}/><circle cx="${cx}" cy="${cy}" r="${s * 0.11}" fill="${TEAL}" ${o(s * 0.05)}/>`; };
const helperFace = (cx, cy, s) => `<circle cx="${cx}" cy="${cy + s * 0.32}" r="${s * 0.3}" fill="${CORAL}" ${o(s * 0.05)}/>` +
  `<circle cx="${cx}" cy="${cy - s * 0.02}" r="${s * 0.25}" fill="${SKIN}" ${o(s * 0.05)}/>` +
  `<path d="M${cx - s * 0.26},${cy - s * 0.06} A${s * 0.26},${s * 0.26} 0 0 1 ${cx + s * 0.26},${cy - s * 0.06} L${cx + s * 0.4},${cy - s * 0.02}Z" fill="${TEAL}" ${o(s * 0.05)}/>` +
  `<circle cx="${cx + s * 0.04}" cy="${cy + s * 0.03}" r="${s * 0.03}" fill="${INK}"/><circle cx="${cx + s * 0.14}" cy="${cy + s * 0.03}" r="${s * 0.03}" fill="${INK}"/>`;
const lock = (cx, cy, s) => `<path d="M${cx - s * 0.2},${cy - s * 0.05} V${cy - s * 0.22} A${s * 0.2},${s * 0.2} 0 0 1 ${cx + s * 0.2},${cy - s * 0.22} V${cy - s * 0.05}" fill="none" ${o(s * 0.09)}/><rect x="${cx - s * 0.3}" y="${cy - s * 0.08}" width="${s * 0.6}" height="${s * 0.46}" rx="${s * 0.08}" fill="${YEL}" ${o(s * 0.08)}/>`;
const iconTile = (x, y, w, fill, inner, sw = 5) => `<rect x="${x}" y="${y + 7}" width="${w}" height="${w}" rx="${w * 0.24}" fill="${INK}" opacity="0.25"/><rect x="${x}" y="${y}" width="${w}" height="${w}" rx="${w * 0.24}" fill="${fill}" ${o(sw)}/><rect x="${x + 8}" y="${y + 8}" width="${w - 16}" height="${w * 0.34}" rx="${w * 0.16}" fill="#fff" opacity="0.18"/>` + inner;
// new for the mission strip: a hose reel with its nozzle, and an order sheet with a tick
const hoseIcon = (cx, cy, s) => `<circle cx="${cx - s * 0.08}" cy="${cy + s * 0.04}" r="${s * 0.3}" fill="${GREEN}" ${o(s * 0.06)}/><circle cx="${cx - s * 0.08}" cy="${cy + s * 0.04}" r="${s * 0.18}" fill="none" stroke="${INK}" stroke-width="${s * 0.04}"/><circle cx="${cx - s * 0.08}" cy="${cy + s * 0.04}" r="${s * 0.07}" fill="${CREAM}" ${o(s * 0.04)}/>` +
  `<path d="M${cx + s * 0.2},${cy + s * 0.14} C${cx + s * 0.34},${cy + s * 0.12} ${cx + s * 0.3},${cy - s * 0.2} ${cx + s * 0.4},${cy - s * 0.3}" fill="none" stroke="${INK}" stroke-width="${s * 0.13}" stroke-linecap="round"/><path d="M${cx + s * 0.2},${cy + s * 0.14} C${cx + s * 0.34},${cy + s * 0.12} ${cx + s * 0.3},${cy - s * 0.2} ${cx + s * 0.4},${cy - s * 0.3}" fill="none" stroke="${GREEN}" stroke-width="${s * 0.06}" stroke-linecap="round"/>` +
  `<rect x="${cx + s * 0.32}" y="${cy - s * 0.46}" width="${s * 0.14}" height="${s * 0.2}" rx="${s * 0.03}" fill="${YEL}" ${o(s * 0.045)} transform="rotate(30 ${cx + s * 0.39} ${cy - s * 0.36})"/>` +
  `<path d="M${cx + s * 0.44},${cy - s * 0.5} q${s * 0.05},${s * 0.06} 0,${s * 0.1} q${-s * 0.05},${-s * 0.04} 0,${-s * 0.1}Z" fill="#9fd3e0" ${o(s * 0.025)}/>`;
const ordersIcon = (cx, cy, s) => `<rect x="${cx - s * 0.3}" y="${cy - s * 0.38}" width="${s * 0.6}" height="${s * 0.76}" rx="${s * 0.07}" fill="${CREAM}" ${o(s * 0.06)}/>` +
  `<rect x="${cx - s * 0.14}" y="${cy - s * 0.45}" width="${s * 0.28}" height="${s * 0.13}" rx="${s * 0.04}" fill="${CORAL}" ${o(s * 0.045)}/>` +
  [-0.14, 0.02, 0.18].map((dy) => `<path d="M${cx - s * 0.17},${cy + dy * s} H${cx + s * 0.17}" stroke="${INK}" stroke-width="${s * 0.045}" stroke-linecap="round" opacity="0.55"/>`).join('') +
  `<circle cx="${cx + s * 0.24}" cy="${cy + s * 0.26}" r="${s * 0.17}" fill="${TEAL}" ${o(s * 0.05)}/><path d="M${cx + s * 0.16},${cy + s * 0.26} l${s * 0.06},${s * 0.06} l${s * 0.11},${-s * 0.12}" fill="none" stroke="#fff" stroke-width="${s * 0.055}" stroke-linecap="round" stroke-linejoin="round"/>`;
const BLUE = '#3565ed', BLUE_D = '#2348ba', BLUE_L = '#9cc0ff', GREEN_D = '#2f9a52';
// a tile with a raised lip (darker underside), like a pressable game key
const liftTile = (x, y, w, fill, lip, inner) => `<rect x="${x}" y="${y + 12}" width="${w}" height="${w}" rx="${w * 0.24}" fill="${lip}" ${o(5)}/><rect x="${x}" y="${y}" width="${w}" height="${w}" rx="${w * 0.24}" fill="${fill}" ${o(5)}/><rect x="${x + 10}" y="${y + 9}" width="${w - 20}" height="${w * 0.3}" rx="${w * 0.14}" fill="#fff" opacity="0.16"/>` + inner;
const basketWhite = (cx, cy, s) => `<path d="M${cx - s * 0.22},${cy - s * 0.1} Q${cx},${cy - s * 0.55} ${cx + s * 0.22},${cy - s * 0.1}" fill="none" stroke="${INK}" stroke-width="${s * 0.12}" stroke-linecap="round"/><path d="M${cx - s * 0.22},${cy - s * 0.1} Q${cx},${cy - s * 0.55} ${cx + s * 0.22},${cy - s * 0.1}" fill="none" stroke="#fff" stroke-width="${s * 0.06}" stroke-linecap="round"/>` +
  `<path d="M${cx - s * 0.44},${cy - s * 0.1} L${cx + s * 0.44},${cy - s * 0.1} L${cx + s * 0.33},${cy + s * 0.36} L${cx - s * 0.33},${cy + s * 0.36}Z" fill="#fff" ${o(s * 0.065)}/>` +
  `<path d="M${cx - s * 0.14},${cy} L${cx - s * 0.11},${cy + s * 0.27} M${cx + s * 0.14},${cy} L${cx + s * 0.11},${cy + s * 0.27} M${cx - s * 0.38},${cy + s * 0.12} L${cx + s * 0.38},${cy + s * 0.12}" stroke="${BLUE}" stroke-width="${s * 0.055}" stroke-linecap="round"/>`;
const hammerBlue = (cx, cy, s) => `<g transform="translate(${cx},${cy}) rotate(45)"><path d="M0,${-s * 0.04}V${s * 0.46}" fill="none" stroke="${INK}" stroke-width="${s * 0.17}" stroke-linecap="round"/><path d="M0,${-s * 0.04}V${s * 0.46}" fill="none" stroke="${BLUE}" stroke-width="${s * 0.09}" stroke-linecap="round"/>` +
  `<rect x="${-s * 0.3}" y="${-s * 0.38}" width="${s * 0.46}" height="${s * 0.28}" rx="${s * 0.07}" fill="${BLUE_L}" ${o(s * 0.07)}/><path d="M${s * 0.16},${-s * 0.34} q${s * 0.2},${s * 0.02} ${s * 0.22},${s * 0.2} q${-s * 0.1},${-s * 0.05} ${-s * 0.22},${-s * 0.02}Z" fill="${BLUE_L}" ${o(s * 0.06)}/><rect x="${-s * 0.24}" y="${-s * 0.33}" width="${s * 0.12}" height="${s * 0.07}" rx="${s * 0.03}" fill="#fff" opacity="0.7"/></g>`;
const gearWhite = (cx, cy, s) => { let d = ''; for (let i = 0; i < 8; i++) d += `<rect x="${cx - s * 0.08}" y="${cy - s * 0.44}" width="${s * 0.16}" height="${s * 0.22}" rx="${s * 0.04}" fill="#fff" transform="rotate(${i * 45} ${cx} ${cy})"/>`;
  return d + `<circle cx="${cx}" cy="${cy}" r="${s * 0.31}" fill="#fff"/><circle cx="${cx}" cy="${cy}" r="${s * 0.12}" fill="#252a4a"/>`; };
// an original game banknote: two stacked green notes, a light frame, a round medallion with a foam drop (no currency sign)
const banknote = (cx, cy, k) => { const w = 84 * k, h = 52 * k;
  const note = (dx, dy, rot, fill) => `<g transform="translate(${cx + dx},${cy + dy}) rotate(${rot})"><rect x="${-w / 2}" y="${-h / 2}" width="${w}" height="${h}" rx="${8 * k}" fill="${fill}" ${o(4.5 * k + 0.6)}/></g>`;
  return note(-4 * k, 4 * k, -9, GREEN_D) + note(0, 0, 0, '#47c46f') +
    `<rect x="${cx - w / 2 + 7 * k}" y="${cy - h / 2 + 7 * k}" width="${w - 14 * k}" height="${h - 14 * k}" rx="${4 * k}" fill="none" stroke="#dcffe3" stroke-width="${2.6 * k}"/>` +
    `<circle cx="${cx}" cy="${cy}" r="${13 * k}" fill="#dcffe3" ${o(3 * k + 0.4)}/><path d="M${cx},${cy - 8 * k} C${cx + 6 * k},${cy - 1 * k} ${cx + 6 * k},${cy + 7 * k} ${cx},${cy + 7 * k} C${cx - 6 * k},${cy + 7 * k} ${cx - 6 * k},${cy - 1 * k} ${cx},${cy - 8 * k}Z" fill="${TEAL}" ${o(2 * k + 0.3)}/>` +
    `<circle cx="${cx - w / 2 + 15 * k}" cy="${cy}" r="${4 * k}" fill="#dcffe3"/><circle cx="${cx + w / 2 - 15 * k}" cy="${cy}" r="${4 * k}" fill="#dcffe3"/>`; };
// ---- 4th pass: equipment drawings, effect glyphs, tick, tools button, reputation star, faces
const GREEN_OK = '#3bb54a', STAR = '#ffcd49';
// pressure lance with a yellow grip, the green hose coiled behind and a short spray
const lanceIcon = (cx, cy, s) => hoseIcon(cx - s * 0.2, cy + s * 0.16, s * 0.6) +
  `<g transform="translate(${cx + s * 0.06},${cy + s * 0.04}) rotate(40)"><rect x="${-s * 0.045}" y="${-s * 0.4}" width="${s * 0.09}" height="${s * 0.42}" rx="${s * 0.035}" fill="#c9cfd8" ${o(s * 0.04)}/>` +
  `<rect x="${-s * 0.08}" y="${-s * 0.0}" width="${s * 0.16}" height="${s * 0.24}" rx="${s * 0.05}" fill="${YEL}" ${o(s * 0.04)}/>` +
  [-0.1, 0, 0.1].map((dx) => `<path d="M${s * dx * 0.3},${-s * 0.45} L${s * dx},${-s * 0.58}" stroke="${TEAL}" stroke-width="${s * 0.04}" stroke-linecap="round"/>`).join("") + "</g>";
// a standing air blower with a fan and air lines
const dryerIcon = (cx, cy, s) => `<rect x="${cx - s * 0.34}" y="${cy - s * 0.36}" width="${s * 0.5}" height="${s * 0.66}" rx="${s * 0.08}" fill="#c9cfd8" ${o(s * 0.045)}/>` +
  `<circle cx="${cx - s * 0.09}" cy="${cy - s * 0.06}" r="${s * 0.17}" fill="#3b4369" ${o(s * 0.035)}/>` + [0, 120, 240].map((r) => `<ellipse cx="${cx - s * 0.09}" cy="${cy - s * 0.13}" rx="${s * 0.035}" ry="${s * 0.07}" fill="#c9cfd8" transform="rotate(${r} ${cx - s * 0.09} ${cy - s * 0.06})"/>`).join("") +
  [-0.14, 0, 0.14].map((dy) => `<path d="M${cx + s * 0.22},${cy + s * dy} q${s * 0.1},${-s * 0.06} ${s * 0.2},0" fill="none" stroke="${TEAL}" stroke-width="${s * 0.05}" stroke-linecap="round"/>`).join('');
// the helper with a blue cloth
const helperCloth = (cx, cy, s) => helperFace(cx - s * 0.05, cy - s * 0.06, s * 0.9) +
  `<path d="M${cx + s * 0.18},${cy + s * 0.08} l${s * 0.2},${-s * 0.04} l${s * 0.03},${s * 0.3} l${-s * 0.2},${s * 0.04}Z" fill="#2f6fe0" ${o(s * 0.035)}/>`;
// a small two-bay shop with the teal sign band
const shopIcon = (cx, cy, s) => `<path d="M${cx - s * 0.44},${cy - s * 0.12} L${cx},${cy - s * 0.4} L${cx + s * 0.44},${cy - s * 0.12}Z" fill="#cfc6b3" ${o(s * 0.04)}/>` +
  `<rect x="${cx - s * 0.42}" y="${cy - s * 0.14}" width="${s * 0.84}" height="${s * 0.52}" fill="#f5ecd8" ${o(s * 0.045)}/>` +
  `<rect x="${cx - s * 0.42}" y="${cy - s * 0.14}" width="${s * 0.84}" height="${s * 0.12}" fill="${TEAL}" ${o(s * 0.035)}/>` +
  [-0.21, 0.21].map((dx) => `<rect x="${cx + s * dx - s * 0.15}" y="${cy + s * 0.05}" width="${s * 0.3}" height="${s * 0.33}" fill="#2c3252" ${o(s * 0.035)}/><rect x="${cx + s * dx - s * 0.15}" y="${cy + s * 0.05}" width="${s * 0.3}" height="${s * 0.07}" fill="#c9cfd8" ${o(s * 0.025)}/>`).join('');
// small effect glyphs
const stopwatch = (cx, cy, r) => `<rect x="${cx - r * 0.22}" y="${cy - r * 1.32}" width="${r * 0.44}" height="${r * 0.3}" rx="${r * 0.08}" fill="${INK}"/><circle cx="${cx}" cy="${cy}" r="${r}" fill="#fff" ${o(r * 0.2)}/><path d="M${cx},${cy} V${cy - r * 0.6} M${cx},${cy} L${cx + r * 0.45},${cy + r * 0.2}" stroke="${INK}" stroke-width="${r * 0.16}" stroke-linecap="round"/>`;
const bayGlyph = (cx, cy, r) => [-0.5, 0.5].map((dx) => `<rect x="${cx + r * dx - r * 0.42}" y="${cy - r * 0.5}" width="${r * 0.84}" height="${r}" rx="${r * 0.1}" fill="#2c3252" ${o(r * 0.16)}/>`).join('');
const tick = (cx, cy, r) => `<circle cx="${cx}" cy="${cy}" r="${r}" fill="${GREEN_OK}" ${o(r * 0.14)}/><path d="M${cx - r * 0.45},${cy + r * 0.02} l${r * 0.3},${r * 0.3} l${r * 0.6},${-r * 0.62}" fill="none" stroke="#fff" stroke-width="${r * 0.24}" stroke-linecap="round" stroke-linejoin="round"/>`;
// tools button: our own crossed hammer and wrench, chunky and readable at phone size
const toolsIcon = (cx, cy, s) => `<g transform="translate(${cx},${cy}) rotate(-45)">` +
  // wrench under, handle to the lower left
  `<path d="M${-s * 0.06},${-s * 0.3} V${s * 0.42}" stroke="${INK}" stroke-width="${s * 0.17}" stroke-linecap="round"/><path d="M${-s * 0.06},${-s * 0.3} V${s * 0.42}" stroke="#8fa3c4" stroke-width="${s * 0.09}" stroke-linecap="round"/>` +
  `<path d="M${-s * 0.26},${-s * 0.3} a${s * 0.2},${s * 0.2} 0 1 1 ${s * 0.4},0 l${-s * 0.1},${s * 0.02} l${-s * 0.04},${-s * 0.14} l${-s * 0.12},0 l${-s * 0.04},${s * 0.14}Z" fill="#c9d3e6" ${o(s * 0.05)}/></g>` +
  `<g transform="translate(${cx},${cy}) rotate(45)">` +
  // hammer over it
  `<path d="M0,${-s * 0.06} V${s * 0.46}" stroke="${INK}" stroke-width="${s * 0.18}" stroke-linecap="round"/><path d="M0,${-s * 0.06} V${s * 0.46}" stroke="${BLUE}" stroke-width="${s * 0.1}" stroke-linecap="round"/>` +
  `<rect x="${-s * 0.3}" y="${-s * 0.4}" width="${s * 0.46}" height="${s * 0.3}" rx="${s * 0.07}" fill="${BLUE_L}" ${o(s * 0.07)}/><path d="M${s * 0.16},${-s * 0.36} q${s * 0.22},${s * 0.02} ${s * 0.24},${s * 0.22} q${-s * 0.12},${-s * 0.05} ${-s * 0.24},${-s * 0.02}Z" fill="${BLUE_L}" ${o(s * 0.06)}/><rect x="${-s * 0.24}" y="${-s * 0.35}" width="${s * 0.12}" height="${s * 0.07}" rx="${s * 0.03}" fill="#fff" opacity="0.7"/></g>`;
// a five-point star badge (the score is written over it in the game)
const star = (cx, cy, R) => { const p = []; for (let i = 0; i < 10; i++) { const a = -Math.PI / 2 + i * Math.PI / 5, r = i % 2 ? R * 0.5 : R; p.push(`${(cx + Math.cos(a) * r).toFixed(1)},${(cy + Math.sin(a) * r).toFixed(1)}`); }
  return `<path d="M${p.join('L')}Z" fill="${STAR}" stroke="${INK}" stroke-width="${R * 0.07}" stroke-linejoin="round"/><path d="M${p.join('L')}Z" fill="none" stroke="#fff3c4" stroke-width="${R * 0.05}" stroke-linejoin="round" transform="translate(${cx * 0.12},${cy * 0.12}) scale(0.88)"/>`; };
// faces: the mouth tells the mood (shape, not only colour)
const face = (cx, cy, r, mood) => { const col = { mutlu: '#7ed957', orta: STAR, uzgun: '#ff8a65' }[mood];
  const mouth = { mutlu: `M${cx - r * 0.42},${cy + r * 0.12} Q${cx},${cy + r * 0.62} ${cx + r * 0.42},${cy + r * 0.12}`, orta: `M${cx - r * 0.38},${cy + r * 0.3} H${cx + r * 0.38}`, uzgun: `M${cx - r * 0.38},${cy + r * 0.45} Q${cx},${cy + r * 0.05} ${cx + r * 0.38},${cy + r * 0.45}` }[mood];
  const brows = mood === 'uzgun' ? `<path d="M${cx - r * 0.5},${cy - r * 0.42} l${r * 0.28},${-r * 0.1} M${cx + r * 0.5},${cy - r * 0.42} l${-r * 0.28},${-r * 0.1}" stroke="${INK}" stroke-width="${r * 0.1}" stroke-linecap="round"/>` : '';
  return `<circle cx="${cx}" cy="${cy}" r="${r}" fill="${col}" ${o(r * 0.13)}/><circle cx="${cx - r * 0.33}" cy="${cy - r * 0.18}" r="${r * 0.11}" fill="${INK}"/><circle cx="${cx + r * 0.33}" cy="${cy - r * 0.18}" r="${r * 0.11}" fill="${INK}"/>` + brows +
    `<path d="${mouth}" fill="${mood === 'mutlu' ? '#fff' : 'none'}" stroke="${INK}" stroke-width="${r * 0.13}" stroke-linecap="round" stroke-linejoin="round"/>`; };
// ---- 5th pass: the Ekipman hammer chosen by the user (variant A): ice-blue head, vivid dark blue handle,
// medium blue outline; head top left, handle bottom right; round flared striking face, short curved claw.
// Light rounded button with a thin blue lower edge. The notification dot is a separate sprite in the game.
const HM = { ICE: '#d8ecff', ICE_HI: '#f4faff', HANDLE: '#1f4fd6', LINE: '#3b78e7', BTN: '#f6f9ff', LIP: '#3b78e7' };
const hammerButton = () => `<rect x="5" y="11" width="168" height="168" rx="40" fill="${HM.LIP}"/><rect x="5" y="5" width="168" height="168" rx="40" fill="${HM.BTN}" stroke="${HM.LINE}" stroke-width="4"/><rect x="17" y="15" width="144" height="52" rx="26" fill="#ffffff" opacity="0.7"/>`;
const hammerA = (cx, cy, s) => {
  const hw = s * 0.15, hl = s * 0.62, hy0 = -s * 0.06, L = HM.LINE;
  const head = `<path d="M${-s * 0.08},${-s * 0.3} L${-s * 0.2},${-s * 0.27} L${-s * 0.2},${-s * 0.11} L${-s * 0.08},${-s * 0.08} Z" fill="${HM.ICE}" stroke="${L}" stroke-width="${s * 0.05}" stroke-linejoin="round"/>` +
    `<path d="M${-s * 0.2},${-s * 0.33} L${-s * 0.36},${-s * 0.34} Q${-s * 0.46},${-s * 0.19} ${-s * 0.36},${-s * 0.04} L${-s * 0.2},${-s * 0.05} Q${-s * 0.24},${-s * 0.19} ${-s * 0.2},${-s * 0.33} Z" fill="${HM.ICE}" stroke="${L}" stroke-width="${s * 0.05}" stroke-linejoin="round"/>` +
    `<path d="M${-s * 0.3},${-s * 0.29} Q${-s * 0.36},${-s * 0.24} ${-s * 0.35},${-s * 0.17}" fill="none" stroke="${HM.ICE_HI}" stroke-width="${s * 0.04}" stroke-linecap="round"/>` +
    `<path d="M${s * 0.06},${-s * 0.3} Q${s * 0.3},${-s * 0.32} ${s * 0.38},${-s * 0.12} Q${s * 0.25},${-s * 0.17} ${s * 0.06},${-s * 0.08} Z" fill="${HM.ICE}" stroke="${L}" stroke-width="${s * 0.05}" stroke-linejoin="round"/>` +
    `<rect x="${-s * 0.1}" y="${-s * 0.37}" width="${s * 0.2}" height="${s * 0.36}" rx="${s * 0.05}" fill="${HM.ICE}" stroke="${L}" stroke-width="${s * 0.05}"/>`;
  const handle = `<rect x="${-hw / 2}" y="${hy0}" width="${hw}" height="${hl}" rx="${hw / 2}" fill="${HM.HANDLE}" stroke="${L}" stroke-width="${s * 0.045}"/>` +
    `<rect x="${-hw / 2 + s * 0.025}" y="${hy0 + s * 0.04}" width="${s * 0.035}" height="${hl - s * 0.12}" rx="${s * 0.02}" fill="#ffffff" opacity="0.35"/>`;
  return `<g transform="translate(${cx},${cy}) rotate(-45)">${handle}${head}</g>`;
};
const badge = (cx, cy, r, fill, inner) => `<circle cx="${cx}" cy="${cy}" r="${r}" fill="${fill}" ${o(r * 0.16)}/>` + inner;

// ---------- pieces: [file, w, h, draw(x, y)] (x, y = top-left of the piece on the sheet; all sizes in viewport units)
const TILE_PAD = 4;
// a square tile of side w; inner(c) draws around (c, 0) and is moved to the tile centre (dy: vertical nudge)
const tile = (file, w, fill, inner, sw = 5, dy = 0) => [file, w + 2 * TILE_PAD, w + 2 * TILE_PAD + 8, (x, y) => iconTile(x + TILE_PAD, y + TILE_PAD, w, fill, `<g transform="translate(0,${y + TILE_PAD + w / 2 + dy})">${inner(x + TILE_PAD + w / 2)}</g>`, sw)];
const P = [
  ['jeton.png', 80, 80, (x, y) => coin(x + 40, y + 40, 34)],
  ['jeton_kucuk.png', 40, 40, (x, y) => coin(x + 20, y + 20, 17)],
  ['jeton_orta.png', 60, 60, (x, y) => coin(x + 30, y + 30, 26)],
  ['elmas_kucuk.png', 40, 38, (x, y) => gem(x + 20, y + 18, 32)],
  ['elmas.png', 70, 64, (x, y) => gem(x + 35, y + 30, 56)],
  ['gelir_ok.png', 56, 40, (x, y) => `<path d="M${x + 8},${y + 30} l14,-14 l10,10 l18,-18" fill="none" stroke="${TEAL_D}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>`],
  ['gorev_araba.png', 104, 104, (x, y) => `<circle cx="${x + 52}" cy="${y + 52}" r="48" fill="#dff3ef" ${o(4)}/>` + carIcon(x + 52, y + 54, 74)],
  ['gorev_hortum.png', 104, 104, (x, y) => `<circle cx="${x + 52}" cy="${y + 52}" r="48" fill="#dff3ef" ${o(4)}/>` + hoseIcon(x + 50, y + 56, 76)],
  ['gorev_siparis.png', 104, 104, (x, y) => `<circle cx="${x + 52}" cy="${y + 52}" r="48" fill="#dff3ef" ${o(4)}/>` + ordersIcon(x + 50, y + 54, 72)],
  // tiles: TILE_PAD of room on every side for the outline, plus the drop shadow below
  tile('karo_yardimci.png', 110, CREAM, (c) => helperFace(c, 0, 94), 5, -6),
  tile('karo_harita.png', 110, CREAM, (c) => mapIcon(c, 0, 94)),
  tile('karo_itibar.png', 110, CREAM, (c) => graph(c, 0, 94), 5, 2),
  tile('karo_ayarlar.png', 94, CREAM, (c) => gear(c, 0, 84), 4.5),
  tile('karo_sepet.png', 168, TEAL, (c) => basket(c, 0, 140), 6, 8),
  tile('karo_cekic.png', 168, CREAM, (c) => hammer(c, 0, 130), 6),
  ['rozet_kilit.png', 48, 48, (x, y) => badge(x + 24, y + 24, 20, YEL, lock(x + 24, y + 26, 26))],
  ['rozet_tamam.png', 48, 48, (x, y) => badge(x + 24, y + 24, 20, TEAL, `<path d="M${x + 15},${y + 25} l6,6 l12,-13" fill="none" stroke="#fff" stroke-width="5.5" stroke-linecap="round" stroke-linejoin="round"/>`)],
  ['rozet_unlem.png', 56, 56, (x, y) => badge(x + 28, y + 28, 24, '#e2513f', `<path d="M${x + 28},${y + 16} V${y + 31}" stroke="#fff" stroke-width="7" stroke-linecap="round"/><circle cx="${x + 28}" cy="${y + 40}" r="4" fill="#fff"/>`)],
  // added later: kept last so the pieces above stay byte-identical
  ['gelir_ok_acik.png', 56, 40, (x, y) => `<path d="M${x + 8},${y + 30} l14,-14 l10,10 l18,-18" fill="none" stroke="#8ff0e4" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>`],
  // 3rd pass (contrast): blue Market tile, light Ekipman tile, dark round settings, green game banknote, small dot
  ['karo_sepet_mavi.png', 178, 192, (x, y) => liftTile(x + 4, y + 4, 168, BLUE, BLUE_D, basketWhite(x + 88, y + 92, 140))],
  ['karo_cekic_acik.png', 178, 192, (x, y) => liftTile(x + 4, y + 4, 168, '#f6f8ff', '#c9d3f5', hammerBlue(x + 88, y + 86, 132))],
  ['ayar_yuvarlak.png', 104, 104, (x, y) => `<circle cx="${x + 52}" cy="${y + 55}" r="46" fill="${INK}" opacity="0.3"/><circle cx="${x + 52}" cy="${y + 51}" r="46" fill="#252a4a" ${o(4)}/><circle cx="${x + 52}" cy="${y + 51}" r="40" fill="none" stroke="#3a4170" stroke-width="3"/>` + gearWhite(x + 52, y + 51, 70)],
  ['banknot.png', 112, 84, (x, y) => banknote(x + 56, y + 42, 1)],
  ['banknot_orta.png', 64, 48, (x, y) => banknote(x + 32, y + 24, 0.6)],
  ['banknot_kucuk.png', 46, 34, (x, y) => banknote(x + 23, y + 17, 0.42)],
  ['rozet_nokta.png', 40, 40, (x, y) => `<circle cx="${x + 20}" cy="${y + 20}" r="14" fill="#ef3b3b" stroke="#fff" stroke-width="5"/><circle cx="${x + 20}" cy="${y + 20}" r="16.5" fill="none" stroke="${INK}" stroke-width="2.5"/>`],
  // colour revision: light-card (#fafbff) side tiles, same drawings
  tile('karo_yardimci_acik.png', 110, '#fafbff', (c) => helperFace(c, 0, 94), 5, -6),
  tile('karo_harita_acik.png', 110, '#fafbff', (c) => mapIcon(c, 0, 94)),
  tile('karo_itibar_acik.png', 110, '#fafbff', (c) => graph(c, 0, 94), 5, 2),
  // 4th pass: equipment card drawings, effect glyphs, tick, tools button, star, faces
  ['ekipman_hortum.png', 160, 160, (x, y) => lanceIcon(x + 80, y + 80, 140)],
  ['ekipman_kurutma.png', 160, 160, (x, y) => dryerIcon(x + 80, y + 82, 150)],
  ['ekipman_yardimci.png', 160, 160, (x, y) => helperCloth(x + 76, y + 70, 150)],
  ['ekipman_dukkan.png', 160, 160, (x, y) => shopIcon(x + 80, y + 82, 150)],
  ['etki_sure.png', 44, 48, (x, y) => stopwatch(x + 22, y + 28, 16)],
  ['etki_calisan.png', 44, 44, (x, y) => helperFace(x + 22, y + 16, 38)],
  ['etki_bolme.png', 48, 40, (x, y) => bayGlyph(x + 24, y + 20, 20)],
  ['tik_yesil.png', 60, 60, (x, y) => tick(x + 30, y + 30, 25)],
  ['karo_alet.png', 178, 192, (x, y) => liftTile(x + 4, y + 4, 168, '#f6f8ff', '#c9d3f5', toolsIcon(x + 88, y + 86, 138))],
  ['yildiz.png', 210, 200, (x, y) => star(x + 105, y + 106, 96)],
  ['yuz_mutlu.png', 100, 100, (x, y) => face(x + 50, y + 50, 44, 'mutlu')],
  ['yuz_orta.png', 100, 100, (x, y) => face(x + 50, y + 50, 44, 'orta')],
  ['yuz_uzgun.png', 100, 100, (x, y) => face(x + 50, y + 50, 44, 'uzgun')],
  ['yuz_mutlu_kucuk.png', 44, 44, (x, y) => face(x + 22, y + 22, 19, 'mutlu')],
  ['yuz_orta_kucuk.png', 44, 44, (x, y) => face(x + 22, y + 22, 19, 'orta')],
  ['yuz_uzgun_kucuk.png', 44, 44, (x, y) => face(x + 22, y + 22, 19, 'uzgun')],
  // 5th pass: the chosen Ekipman hammer button (same drawing as the approved preview, 178x192)
  ['karo_cekic_secilen.png', 178, 192, (x, y) => `<g transform="translate(${x},${y})">${hammerButton()}${hammerA(98, 96, 150)}</g>`],
  // running costs: a small rent glyph (the shop building)
  ['gider_kira.png', 48, 46, (x, y) => shopIcon(x + 24, y + 24, 42)],
];

const SW = 1080, GAP = 16;
let cx = GAP, cy = GAP, rowH = 0; const boxes = [];
for (const [file, w, h, draw] of P) {
  if (cx + w + GAP > SW) { cx = GAP; cy += rowH + GAP; rowH = 0; }
  boxes.push({ file, x: cx, y: cy, w, h, body: draw(cx, cy) });
  cx += w + GAP; rowH = Math.max(rowH, h);
}
const SH = cy + rowH + GAP;

const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
const crc32 = (b) => { let c = 0xffffffff; for (const v of b) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc32(td)); return Buffer.concat([l, td, c]); };
function writePNG(file, w, h, rgba) {
  const raw = Buffer.alloc(h * (w * 4 + 1)); for (let y = 0; y < h; y++) rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = 6;
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
}

const svg = path.join(TMP, 'hud_ikonlar.svg'), png = path.join(TMP, 'hud_ikonlar.png');
fs.writeFileSync(svg, `<svg xmlns="http://www.w3.org/2000/svg" width="${SW}" height="${SH}" viewBox="0 0 ${SW} ${SH}">${boxes.map((b) => b.body).join('')}</svg>`);
const p = spawn(CHROME, ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1', `--window-size=${SW},${SH}`, '--virtual-time-budget=3000', '--default-background-color=00000000', `--screenshot=${png}`, 'file:///' + svg.replace(/\\/g, '/')], { stdio: 'ignore' });
p.on('exit', () => {
  const img = readPNG(png);
  if (img.bpp !== 4) throw new Error('sheet has no alpha');
  for (const b of boxes) {
    const out = Buffer.alloc(b.w * b.h * 4);
    for (let y = 0; y < b.h; y++) img.px.copy(out, y * b.w * 4, ((b.y + y) * img.w + b.x) * 4, ((b.y + y) * img.w + b.x + b.w) * 4);
    // nothing may touch the box edge (the box must hold the whole drawing)
    let edge = 0; for (let i = 0; i < b.w; i++) edge += out[i * 4 + 3] + out[((b.h - 1) * b.w + i) * 4 + 3]; for (let j = 0; j < b.h; j++) edge += out[j * b.w * 4 + 3] + out[(j * b.w + b.w - 1) * 4 + 3];
    if (edge > 0) console.log(`UYARI ${b.file}: çizim kutunun kenarına değiyor (${edge})`);
    writePNG(path.join(OUT, b.file), b.w, b.h, out);
  }
  console.log('wrote', boxes.length, 'pieces to', OUT, `(sheet ${SW}x${SH})`);
});
