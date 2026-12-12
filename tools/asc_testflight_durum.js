#!/usr/bin/env node
// Idle Araba Yıkama · TestFlight durumu (yalnızca okur, hiçbir şeyi değiştirmez).
// Bir derlemenin sürümünü, işlenme durumunu, iç test durumunu ve iç test gruplarında kullanılabilir olup
// olmadığını App Store Connect API'sinden okur; iç test durumu yerleşene kadar bekler.
// Ortam değişkenleri: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID, BUILD_NUMBER, BEKLEME_DK (varsayılan 30)
// Bağımlılık yok: Node 18+.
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
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
// internal test states that mean "testers can install it"
const READY = ['READY_FOR_BETA_TESTING', 'IN_BETA_TESTING'];
const SETTLED = READY.concat(['PROCESSING_EXCEPTION', 'MISSING_EXPORT_COMPLIANCE', 'EXPIRED', 'IN_EXPORT_COMPLIANCE_REVIEW']);

async function main() {
  const keyId = env('ASC_KEY_ID'), issuer = env('ASC_ISSUER_ID'), p8 = env('ASC_KEY_P8');
  const bundleId = env('BUNDLE_ID'), build = env('BUILD_NUMBER');
  const deadline = Date.now() + Number(env('BEKLEME_DK', '30')) * 60000;
  const api = async (path) => {
    const r = await fetch('https://api.appstoreconnect.apple.com' + path, { headers: { Authorization: 'Bearer ' + token(keyId, issuer, p8) } });
    const text = await r.text();
    if (!r.ok) throw new Error(`${path} → HTTP ${r.status}: ${text.slice(0, 300)}`);
    return JSON.parse(text);
  };
  const app = (await api(`/v1/apps?filter[bundleId]=${encodeURIComponent(bundleId)}&fields[apps]=name,bundleId`)).data[0];
  if (!app) throw new Error('uygulama bulunamadı: ' + bundleId);
  let b, detail, version = '?';
  for (;;) {
    const r = await api(`/v1/builds?filter[app]=${app.id}&filter[version]=${encodeURIComponent(build)}&include=preReleaseVersion,buildBetaDetail&limit=1`);
    b = r.data[0];
    if (b) {
      const inc = r.included || [];
      const pre = inc.find((x) => x.type === 'preReleaseVersions');
      detail = inc.find((x) => x.type === 'buildBetaDetails');
      version = pre ? pre.attributes.version : '?';
      const st = detail ? detail.attributes.internalBuildState : '?';
      console.log(`derleme ${version} (${build}): işlenme=${b.attributes.processingState} iç test=${st}`);
      if (b.attributes.processingState !== 'PROCESSING' && SETTLED.includes(st)) break;
    } else console.log(`derleme ${build}: henüz görünmüyor`);
    if (Date.now() > deadline) { console.log('süre doldu'); break; }
    await sleep(30000);
  }
  if (!b) return finish([`- Derleme ${build} App Store Connect'te görünmüyor.`], 'yok');
  const internal = detail ? detail.attributes.internalBuildState : '?';
  const groups = (await api(`/v1/betaGroups?filter[app]=${app.id}&filter[isInternalGroup]=true&fields[betaGroups]=name,isInternalGroup,hasAccessToAllBuilds&limit=50`)).data;
  // which internal groups hold this build (read from each group: the build→groups link is not readable with this key)
  const inBuild = new Set();
  for (const g of groups) { const ids = (await api(`/v1/betaGroups/${g.id}/relationships/builds?limit=200`)).data.map((x) => x.id); if (ids.includes(b.id)) inBuild.add(g.id); }
  const lines = [`### TestFlight durumu: ${app.attributes.name} ${version} (${build})`,
    `- İşlenme: ${b.attributes.processingState}${b.attributes.expired ? ' (süresi dolmuş)' : ''}`,
    `- İç test durumu: ${internal}${READY.includes(internal) ? ' → iç test için hazır' : ''}`,
    `- Şifreleme beyanı (usesNonExemptEncryption): ${b.attributes.usesNonExemptEncryption}`];
  if (!groups.length) lines.push('- İç test grubu yok.');
  let usable = false;
  for (const g of groups) {
    const has = inBuild.has(g.id) || g.attributes.hasAccessToAllBuilds;
    if (has && READY.includes(internal)) usable = true;
    lines.push(`- İç grup "${g.attributes.name}": ${inBuild.has(g.id) ? 'derleme grupta' : (g.attributes.hasAccessToAllBuilds ? 'tüm derlemelere otomatik erişim' : 'derleme grupta DEĞİL')}${has && READY.includes(internal) ? ' → test edenler yükleyebilir' : ''}`);
  }
  return finish(lines, usable ? 'kullanilabilir' : 'kullanilamaz');
}

function finish(lines, verdict) {
  console.log(lines.join('\n'));
  if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, lines.join('\n') + '\n');
  console.log('TESTFLIGHT_DURUM=' + verdict);
}

main().catch((e) => { console.error('hata: ' + e.message); process.exit(1); });
