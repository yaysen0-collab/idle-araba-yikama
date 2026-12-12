'use strict';
// Minimal PNG reader (8-bit RGB/RGBA, non-interlaced) for checking exported layers.
const fs = require('fs');
const zlib = require('zlib');
function readPNG(file){
  const b = fs.readFileSync(file); let o = 8; let w, h, ct, bd; const idat = [];
  while (o < b.length) {
    const len = b.readUInt32BE(o), type = b.toString('ascii', o+4, o+8), data = b.subarray(o+8, o+8+len);
    if (type === 'IHDR') { w = data.readUInt32BE(0); h = data.readUInt32BE(4); bd = data[8]; ct = data[9]; }
    if (type === 'IDAT') idat.push(data);
    o += 12 + len;
  }
  if (bd !== 8 || (ct !== 6 && ct !== 2)) throw new Error(`${file}: unsupported bitdepth ${bd} colortype ${ct}`);
  const bpp = ct === 6 ? 4 : 3, stride = w*bpp, raw = zlib.inflateSync(Buffer.concat(idat)), px = Buffer.alloc(h*stride);
  for (let y = 0; y < h; y++) {
    const f = raw[y*(stride+1)], src = raw.subarray(y*(stride+1)+1, (y+1)*(stride+1)), cur = px.subarray(y*stride, (y+1)*stride), prev = y ? px.subarray((y-1)*stride, y*stride) : null;
    for (let i = 0; i < stride; i++) {
      const a = i >= bpp ? cur[i-bpp] : 0, u = prev ? prev[i] : 0, c = (prev && i >= bpp) ? prev[i-bpp] : 0;
      let v = src[i];
      if (f === 1) v += a; else if (f === 2) v += u; else if (f === 3) v += (a+u)>>1;
      else if (f === 4) { const p = a+u-c, pa = Math.abs(p-a), pb = Math.abs(p-u), pc = Math.abs(p-c); v += (pa<=pb && pa<=pc) ? a : (pb<=pc ? u : c); }
      cur[i] = v & 255;
    }
  }
  return { w, h, bpp, px };
}
module.exports = { readPNG };
if (require.main === module) {
  for (const f of process.argv.slice(2)) {
    const { w, h, bpp, px } = readPNG(f);
    let transparent=0, opaque=0, partial=0, x0=w, y0=h, x1=-1, y1=-1, nonWhite=0;
    for (let y=0;y<h;y++) for (let x=0;x<w;x++) {
      const i=(y*w+x)*bpp, A = bpp===4 ? px[i+3] : 255;
      if (A===0) transparent++; else { if (A===255) opaque++; else partial++; if(x<x0)x0=x; if(y<y0)y0=y; if(x>x1)x1=x; if(y>y1)y1=y;
        if (A>200 && (px[i]<250||px[i+1]<250||px[i+2]<250)) nonWhite++; }
    }
    const n=w*h;
    console.log(`${f.split(/[\\/]/).pop()}: ${w}x${h} ${bpp===4?'RGBA':'RGB'} | transparent ${(100*transparent/n).toFixed(1)}% partial ${(100*partial/n).toFixed(1)}% opaque ${(100*opaque/n).toFixed(1)}% | content bbox ${x0},${y0}-${x1},${y1} | nonwhite-opaque ${nonWhite}`);
  }
}
