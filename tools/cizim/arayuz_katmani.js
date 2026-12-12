'use strict';
// Köpük Mahallesi — separate UI layer for the approved isometric frame (1080x1920, transparent).
// Top: one small group with balance and income per minute. Bottom: one "Geliştir" button.
// Both sit over neighbourhood roofs / grass, never over cars, workers or the wash bay.
const fs = require('fs');
const W = 1080, H = 1920;
const INK = '#1f2440', CREAM = '#fbf4e4', TEAL = '#34c3b9', TEAL_DARK = '#1f9e95', YELLOW = '#f6c533';
const o = (w) => `stroke="${INK}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"`;
let s = '';
// ---- top group: balance | income per minute
const gx = 186, gy = 40, gw = 510, gh = 92;
s += `<rect x="${gx}" y="${gy + 6}" width="${gw}" height="${gh}" rx="46" fill="${INK}" opacity="0.22"/>`;
s += `<rect x="${gx}" y="${gy}" width="${gw}" height="${gh}" rx="46" fill="${CREAM}" ${o(5)}/>`;
s += `<circle cx="${gx + 50}" cy="${gy + 46}" r="28" fill="${YELLOW}" ${o(4)}/><text x="${gx + 50}" y="${gy + 58}" class="t" font-size="34" text-anchor="middle" fill="${INK}">₺</text>`;
s += `<text x="${gx + 92}" y="${gy + 62}" class="t" font-size="46" fill="${INK}">2.480</text>`;
s += `<path d="M${gx + 258},${gy + 18}V${gy + 74}" stroke="${INK}" stroke-width="3" opacity="0.3"/>`;
s += `<path d="M${gx + 282},${gy + 60}l16,-16l11,11l20,-20" fill="none" stroke="${TEAL_DARK}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/><path d="M${gx + 318},${gy + 34}h13v13" fill="none" stroke="${TEAL_DARK}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>`;
s += `<text x="${gx + 344}" y="${gy + 60}" class="t" font-size="34" fill="${INK}">450/dk</text>`;
// ---- bottom: one thumb-reachable "Geliştir" button
const bx = 330, by = 1748, bw = 420, bh = 116;
s += `<rect x="${bx}" y="${by + 8}" width="${bw}" height="${bh}" rx="58" fill="${INK}" opacity="0.25"/>`;
s += `<rect x="${bx}" y="${by}" width="${bw}" height="${bh}" rx="58" fill="${TEAL}" ${o(6)}/>`;
s += `<rect x="${bx + 14}" y="${by + 12}" width="${bw - 28}" height="${bh / 2 - 12}" rx="${bh / 4}" fill="#ffffff" opacity="0.18"/>`;
s += `<circle cx="${bx + 70}" cy="${by + bh / 2}" r="34" fill="${CREAM}" ${o(4.5)}/><path d="M${bx + 70},${by + bh / 2 + 18}V${by + bh / 2 - 16}M${bx + 56},${by + bh / 2 - 3}l14,-14l14,14" fill="none" stroke="${INK}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>`;
s += `<text x="${bx + 250}" y="${by + 76}" class="t" font-size="52" text-anchor="middle" fill="${CREAM}" stroke="${INK}" stroke-width="9" paint-order="stroke" stroke-linejoin="round">Geliştir</text>`;
const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">
<style>.t{font-family:'Segoe UI Black','Arial Rounded MT Bold','Trebuchet MS',sans-serif;font-weight:900}</style>
${s}
</svg>`;
fs.writeFileSync(process.argv[2] || 'arayuz_katmani.svg', svg);
// rectangles the UI occupies, for the coverage check
console.log(JSON.stringify({ ust: [gx, gy, gx + gw, gy + gh + 6], alt: [bx, by, bx + bw, by + bh + 8] }));
