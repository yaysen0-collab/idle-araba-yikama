#!/usr/bin/env node
// Köpük Mahallesi · paket denetimi: dışa aktarılan Godot .pck dosyasının içini listeler ve kontrol eder.
//   - çalışma anında okunan JSON'lar, Market ikonları, İlk Dükkân varlıkları ve sahneler pakette mi,
//   - her .import dosyasının gösterdiği içe aktarılmış doku (.ctex) pakette mi,
//   - eski prototipler, kaynak çizimler, test videoları paketin dışında mı.
// Kullanım: node tools/pck_kontrol.js <paket.pck> [--liste]      (hata varsa çıkış kodu 1)
// tools/ klasörü dışa aktarmaya girmez; bu betik yalnızca derleme makinesinde ve geliştirici bilgisayarında çalışır.
'use strict';
const fs = require('fs');

const file = process.argv[2];
if (!file) { console.error('kullanım: node tools/pck_kontrol.js <paket.pck> [--liste]'); process.exit(2); }
const b = fs.readFileSync(file);
if (b.toString('ascii', 0, 4) !== 'GDPC') { console.error('GDPC paketi değil: ' + file); process.exit(2); }

// Godot 4 pack: header, then (format 3+) a directory at dir_offset; file offsets relative to file_base when flag 2 is set.
let o = 4;
const u32 = () => { const v = b.readUInt32LE(o); o += 4; return v; };
const u64 = () => { const v = Number(b.readBigUInt64LE(o)); o += 8; return v; };
const ver = u32(), maj = u32(), min = u32(), pat = u32(), flags = u32(), base = u64();
if (flags & 1) { console.error('dizini şifreli paket okunamaz'); process.exit(2); }
let dirOff = -1;
if (ver >= 3) dirOff = u64();
o += 16 * 4;
if (dirOff >= 0) o = dirOff;
const n = u32();
const files = new Map();
for (let i = 0; i < n; i++) {
  const pl = u32(); const p = b.toString('utf8', o, o + pl).replace(/\0+$/, ''); o += pl;
  const off = u64(), size = u64(); o += 16; if (ver >= 2) u32();
  files.set(p.replace(/^res:\/\//, ''), { off: (flags & 2 ? base : 0) + off, size });
}
const read = (p) => { const f = files.get(p); return b.toString('utf8', f.off, f.off + f.size); };
const has = (p) => files.has(p);
const total = [...files.values()].reduce((s, f) => s + f.size, 0);

const errors = [];
const need = (p, why) => { if (!has(p)) errors.push(`EKSİK  ${p}  (${why})`); };

// 1) files read at runtime
for (const j of ['assets/asama1/asama1.json', 'assets/asama2/asama2.json', 'assets/asama3/asama3.json',
  'assets/izometrik/arac_modelleri.json', 'assets/izometrik/sahne/yerlesim.json']) need(j, 'çalışma anında okunan JSON');
for (const s of ['scenes/asama1_kaldirim.tscn.remap', 'scenes/asama3_ilk_dukkan.tscn.remap', 'config/wash_config.tres.remap', 'project.binary']) need(s, 'sahne / ayar');
for (const g of ['elmas_magazasi', 'gorevler', 'iso', 'iso_car', 'iso_hud', 'asama1_kaldirim', 'kaldirim_worker', 'market', 'reputation', 'save_data', 'wash_config']) need(`scripts/${g}.gd.remap`, 'oyun betiği');
const market = ['cilali_sampuan', 'jant_temizleyici', 'uygulama_sungeri', 'mikrofiber_bez', 'lastik_tampon', 'cam_suyu', 'torpido_parlatici', 'ic_temizleyici', 'hizli_wax', 'kavun_koku'];
for (const m of market) need(`assets/market/${m}.png.import`, 'Market ikonu');
for (const a of ['arka_plan_genis', 'kova']) need(`assets/asama3/${a}.png.import`, 'İlk Dükkân varlığı');
need('assets/asama1/arka_plan_genis.png.import', 'Kaldırım geniş arka planı');
// HUD (2nd delivery): translations, missions, icons
need('locale/ceviri.tr.translation', 'çeviri (Türkçe)');
need('scripts/gorevler.gd.remap', 'görevler');
for (const i of ['jeton', 'jeton_kucuk', 'jeton_orta', 'elmas', 'elmas_kucuk', 'gelir_ok', 'gorev_araba', 'gorev_hortum', 'gorev_siparis', 'karo_yardimci', 'karo_harita', 'karo_itibar', 'karo_ayarlar', 'karo_sepet', 'karo_cekic', 'rozet_kilit', 'rozet_tamam', 'rozet_unlem', 'rozet_nokta', 'banknot', 'banknot_orta', 'banknot_kucuk', 'karo_sepet_mavi', 'karo_cekic_acik', 'ayar_yuvarlak', 'gelir_ok_acik', 'karo_alet', 'ekipman_hortum', 'ekipman_yardimci', 'ekipman_dukkan', 'etki_sure', 'etki_calisan', 'etki_bolme', 'tik_yesil', 'yildiz', 'yuz_mutlu', 'yuz_orta', 'yuz_uzgun', 'karo_cekic_secilen', 'hava_yagmur', 'ekipman_makine', 'sozlesme_dukkan']) need(`assets/arayuz/${i}.png.import`, 'HUD ikonu');
for (const a of ['calisan2_bez', 'calisan2_bez_mikro', 'calisan2_bos', 'calisan2_bos_mikro']) need(`assets/asama2/${a}.png.import`, 'kurulama yardımcısı');

// 2) every imported texture an .import file points to is really in the pack
let imports = 0;
for (const p of files.keys()) {
  if (!p.endsWith('.import')) continue;
  imports++;
  if (p.endsWith('.csv.import')) continue;   // translation tables: their .translation files are checked above
  const m = read(p).match(/^path(?:\.[a-z0-9_]+)?="res:\/\/([^"]+)"/m);
  if (!m) { errors.push(`OKUNAMADI  ${p}`); continue; }
  if (!has(m[1])) errors.push(`EKSİK  ${m[1]}  (${p} bunu gösteriyor)`);
}

// 3) old prototypes, source drawings, test videos stay out
const banned = [/^tests\//, /^tools\//, /^README\.md$/, /^scenes\/(main_ustten|asama3_tesis)\.tscn/,
  /^scripts\/(business|car_rig|hud|iso_business|iso_scene|site_view|top_car)\.gd/, /^assets\/(genis|ustten|kopuk|ui)\//,
  /^assets\/(sokak_arkaplan|araba_[a-z_]+)\.png/, /^assets\/izometrik\/sahne\/(istasyon|cevre|calisanlar)\//,
  /\.(avi|mp4|mov|psd|svg|xcf|kra|blend)$/i, /^build\//, /^docs\//,
  /^assets\/deneme_15x\//,
  /^scenes\/makine_deneme\.tscn/];   // machine prototype scene: Windows test only (the machine art ships: shops 2 and 3)  // 1.5x test drawings: simulator frames only (YUKSEK15), never in a release
for (const p of files.keys()) for (const r of banned) if (r.test(p)) errors.push(`FAZLA  ${p}  (paketin dışında kalmalı)`);
// 4) no imported texture that no .import in the pack points to (leftovers of excluded drawings)
const used = new Set();
for (const p of files.keys()) if (p.endsWith('.import')) for (const m of read(p).matchAll(/res:\/\/(\.godot\/imported\/[^"]+)/g)) used.add(m[1]);
for (const p of files.keys()) if (p.startsWith('.godot/imported/') && !used.has(p)) errors.push(`SAHİPSİZ  ${p}  (hiçbir .import göstermiyor)`);

console.log(`paket: ${file}`);
console.log(`biçim ${ver}, Godot ${maj}.${min}.${pat}, ${n} dosya, ${(b.length / 1048576).toFixed(2)} MB (dosyalar ${(total / 1048576).toFixed(2)} MB), ${imports} içe aktarma kaydı`);
const json = [...files.keys()].filter(p => p.endsWith('.json'));
console.log(`JSON (${json.length}): ${json.join(', ')}`);
console.log(`Market ikonu: ${market.filter(m => has(`assets/market/${m}.png.import`)).length}/10 · İlk Dükkân: ${['arka_plan_genis', 'kova'].filter(a => has(`assets/asama3/${a}.png.import`)).length}/2 + sahne ${has('scenes/asama3_ilk_dukkan.tscn.remap') ? 'var' : 'YOK'}`);
if (process.argv.includes('--liste')) for (const [p, f] of [...files].sort((x, y) => y[1].size - x[1].size)) console.log(`${String(f.size).padStart(9)}  ${p}`);
if (errors.length) { console.log(`\n${errors.length} sorun:`); for (const e of errors) console.log('  ' + e); process.exit(1); }
console.log('paket denetimi: tamam');
