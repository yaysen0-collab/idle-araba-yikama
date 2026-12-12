#!/usr/bin/env node
// Köpük Mahallesi · App Store Connect boyut raporu.
// Yüklenen derleme işlenince (processingState = VALID) App Store Connect'in hesapladığı cihaz başına
// tahmini indirme ve kurulum boyutlarını okur, özetini yazar (GitHub'da iş özetine de ekler).
// Ortam değişkenleri:
//   ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 (anahtarın kendisi) ya da ASC_KEY_P8_PATH
//   BUNDLE_ID, BUILD_NUMBER (CFBundleVersion), BEKLEME_DK (varsayılan 40)
// Kuru deneme: node tools/asc_boyut.js --jwt-dene   (yalnızca imzalı belirteç üretir, ağa çıkmaz)
// Bağımlılık yok: Node 18+ (fetch ve crypto yerleşik).
'use strict';
const crypto = require('crypto');
const fs = require('fs');

const env = (k, d) => { const v = process.env[k]; if (v === undefined || v === '') { if (d !== undefined) return d; throw new Error('eksik ortam değişkeni: ' + k); } return v; };
const b64url = (buf) => Buffer.from(buf).toString('base64').replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_');

function token(keyId, issuer, p8) {
  const now = Math.floor(Date.now() / 1000);
  const head = b64url(JSON.stringify({ alg: 'ES256', kid: keyId, typ: 'JWT' }));
  const body = b64url(JSON.stringify({ iss: issuer, iat: now, exp: now + 15 * 60, aud: 'appstoreconnect-v1' }));
  const sig = crypto.sign('sha256', Buffer.from(`${head}.${body}`), { key: p8, dsaEncoding: 'ieee-p1363' });
  return `${head}.${body}.${b64url(sig)}`;
}

const mb = (n) => (n / 1048576).toFixed(1) + ' MB';
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function main() {
  if (process.argv.includes('--jwt-dene')) {
    const { privateKey } = crypto.generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
    const t = token('TESTKEY123', '00000000-0000-0000-0000-000000000000', privateKey.export({ type: 'pkcs8', format: 'pem' }));
    const [h, p, s] = t.split('.');
    console.log('belirteç tamam:', JSON.parse(Buffer.from(h, 'base64')).alg, JSON.parse(Buffer.from(p, 'base64')).aud, 'imza', Buffer.from(s, 'base64').length, 'bayt');
    return;
  }
  const keyId = env('ASC_KEY_ID'), issuer = env('ASC_ISSUER_ID');
  const p8 = process.env.ASC_KEY_P8 || fs.readFileSync(env('ASC_KEY_P8_PATH'), 'utf8');
  const bundleId = env('BUNDLE_ID'), build = env('BUILD_NUMBER');
  const deadline = Date.now() + Number(env('BEKLEME_DK', '40')) * 60000;
  const api = async (path) => {
    const r = await fetch('https://api.appstoreconnect.apple.com' + path, { headers: { Authorization: 'Bearer ' + token(keyId, issuer, p8) } });
    if (!r.ok) throw new Error(`${r.status} ${path}: ${(await r.text()).slice(0, 300)}`);
    return r.json();
  };

  const apps = await api(`/v1/apps?filter[bundleId]=${encodeURIComponent(bundleId)}&fields[apps]=name,bundleId`);
  if (!apps.data.length) throw new Error(`App Store Connect'te ${bundleId} için uygulama kaydı yok`);
  const app = apps.data[0];
  console.log(`uygulama: ${app.attributes.name} (${app.id})`);

  let b = null;
  for (;;) {
    const r = await api(`/v1/builds?filter[app]=${app.id}&filter[version]=${encodeURIComponent(build)}&fields[builds]=version,processingState,uploadedDate&limit=1`);
    b = r.data[0];
    const st = b ? b.attributes.processingState : 'henüz görünmüyor';
    console.log(`derleme ${build}: ${st}`);
    if (b && st === 'VALID') break;
    if (b && (st === 'FAILED' || st === 'INVALID')) throw new Error('App Store Connect derlemeyi işleyemedi: ' + st);
    if (Date.now() > deadline) { console.log('süre doldu; boyutlar App Store Connect › TestFlight › derleme › Derleme Meta Verileri altında görülebilir'); return; }
    await sleep(60000);
  }

  // build bundles come as an included relationship of the build (there is no separate list endpoint)
  const withBundles = await api(`/v1/builds/${b.id}?include=buildBundles&limit[buildBundles]=50`);
  const bundleList = (withBundles.included || []).filter((x) => x.type === 'buildBundles');
  console.log(`derleme paketleri: ${bundleList.length}`);
  const rows = [];
  for (const bb of bundleList) {
    const s = await api(`/v1/buildBundles/${bb.id}/buildBundleFileSizes?limit=200`);
    for (const f of s.data) rows.push({ cihaz: f.attributes.deviceModel, ios: f.attributes.osVersion, indirme: f.attributes.downloadBytes, kurulum: f.attributes.installBytes });
  }
  if (!rows.length) { console.log('boyut bilgisi henüz yok (işleme bitti ama boyutlar yayımlanmamış)'); return; }
  rows.sort((x, y) => x.indirme - y.indirme);
  const uni = rows.find(r => /universal/i.test(r.cihaz));
  const lo = rows[0], hi = rows[rows.length - 1];
  const lines = [
    `### App Store Connect · tahmini boyut (derleme ${build})`, '',
    `- Tahmini indirme: **${mb(lo.indirme)} – ${mb(hi.indirme)}** (cihaza göre)` + (uni ? ` · evrensel: ${mb(uni.indirme)}` : ''),
    `- Kurulum boyutu: ${mb(Math.min(...rows.map(r => r.kurulum)))} – ${mb(Math.max(...rows.map(r => r.kurulum)))}`, '',
    '| Cihaz | iOS | İndirme | Kurulum |', '|---|---|---|---|',
    ...rows.map(r => `| ${r.cihaz} | ${r.ios} | ${mb(r.indirme)} | ${mb(r.kurulum)} |`),
  ];
  console.log(lines.join('\n'));
  if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, lines.join('\n') + '\n');
}

main().catch((e) => { console.error('boyut raporu alınamadı: ' + e.message); process.exit(1); });
