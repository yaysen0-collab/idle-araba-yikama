#!/usr/bin/env node
// Idle Araba Yıkama · App Store Connect uygulama içi satın alma durumu (yalnızca okur, hiçbir şeyi değiştirmez).
// Uygulamanın kayıtlı uygulama içi ürünlerini (tür, durum, ürün kimliği) listeler ve beklenen elmas paketini arar.
// Sözleşme (Paid Applications Agreement) durumu App Store Connect API'sinde yoktur: bu betik onu söyleyemez.
// Ortam değişkenleri: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID, URUN_KIMLIGI (beklenen elmas paketi)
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

async function main() {
  const jwt = token(env('ASC_KEY_ID'), env('ASC_ISSUER_ID'), env('ASC_KEY_P8'));
  const bundleId = env('BUNDLE_ID'), want = env('URUN_KIMLIGI');
  const api = async (path) => {
    const r = await fetch('https://api.appstoreconnect.apple.com' + path, { headers: { Authorization: 'Bearer ' + jwt } });
    const text = await r.text();
    if (!r.ok) throw new Error(`${path} → HTTP ${r.status}: ${text.slice(0, 300)}`);
    return JSON.parse(text);
  };
  const lines = [];
  const say = (s) => { console.log(s); lines.push(s); };
  const apps = await api(`/v1/apps?filter[bundleId]=${encodeURIComponent(bundleId)}&fields[apps]=name,bundleId`);
  if (!apps.data.length) { say(`- Uygulama bulunamadı: ${bundleId}`); return finish(lines, 'uygulama-yok'); }
  const app = apps.data[0];
  say(`### Uygulama içi satın alma durumu: ${app.attributes.name} (${bundleId})`);
  const iaps = await api(`/v1/apps/${app.id}/inAppPurchasesV2?limit=200&fields[inAppPurchases]=name,productId,inAppPurchaseType,state`);
  if (!iaps.data.length) say('- Kayıtlı uygulama içi ürün yok.');
  for (const p of iaps.data) say(`- ${p.attributes.productId} · ${p.attributes.inAppPurchaseType} · durum: ${p.attributes.state} · ad: ${p.attributes.name}`);
  const hit = iaps.data.find((p) => p.attributes.productId === want);
  let verdict;
  if (!hit) verdict = `urun-yok: ${want} kayıtlı değil`;
  else if (hit.attributes.inAppPurchaseType !== 'CONSUMABLE') verdict = `tur-yanlis: ${want} tüketilebilir değil (${hit.attributes.inAppPurchaseType})`;
  else if (hit.attributes.state === 'MISSING_METADATA') verdict = `eksik-bilgi: ${want} kayıtlı ama fiyat/yerelleştirme/inceleme bilgisi eksik`;
  else verdict = `hazir: ${want} kayıtlı (durum ${hit.attributes.state}); sandbox denemesi için Paid Applications sözleşmesi de etkin olmalı`;
  say(`- Beklenen ürün: ${want} → ${verdict}`);
  say('- Not: Ücretli Uygulamalar sözleşmesinin durumu API\'de yok; App Store Connect › İş (Business) sayfasından bakılmalı.');
  return finish(lines, verdict.split(':')[0]);
}

function finish(lines, verdict) {
  if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, lines.join('\n') + '\n');
  console.log('IAP_DURUM=' + verdict);
}

main().catch((e) => { console.error('hata: ' + e.message); process.exit(1); });
