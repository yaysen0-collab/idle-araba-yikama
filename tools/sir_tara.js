// scans every blob reachable from any ref; prints location + rule only, never the value
const {spawnSync}=require('child_process');const repo=process.argv[2];
const git=(a,i)=>{const r=spawnSync('git',['-C',repo,...a],{input:i,maxBuffer:2**31-1});if(r.status!==0)throw new Error(a[0]+': '+r.stderr);return r.stdout};
const objs=git(['rev-list','--objects','--all']).toString().trim().split('\n').map(l=>{const i=l.indexOf(' ');return i<0?[l,'']:[l.slice(0,i),l.slice(i+1)]}).filter(o=>o[1]);
const names=new Map(objs);
const info=git(['cat-file','--batch-check=%(objectname) %(objecttype) %(objectsize)'],[...names.keys()].join('\n')+'\n').toString().trim().split('\n').map(l=>l.split(' '));
const badName=/\.(p8|p12|pfx|pem|key|cer|mobileprovision|jks|keystore|env)$|(^|\/)\.env(\.|$)|id_rsa|id_ed25519|credentials|service-?account/i;
const rules={ozel_anahtar:/-----BEGIN (?:[A-Z]+ )*PRIVATE KEY-----[\s\S]{40}/,github:/\b(gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{50,})/,aws:/\bAKIA[0-9A-Z]{16}\b/,google:/\bAIza[0-9A-Za-z_-]{35}\b/,ai:/\bsk-(?:ant-|proj-)?[A-Za-z0-9_-]{24,}/,stripe:/\b[sr]k_live_[A-Za-z0-9]{16,}/,slack:/\bxox[abprs]-[A-Za-z0-9-]{10,}/,jwt:/\beyJ[A-Za-z0-9_-]{15,}\.eyJ[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{15,}/,p8_b64:/LS0tLS1CRUdJTi[A-Za-z0-9+\/=]{60,}/,p12_b64:/\bMII[A-Za-z0-9+\/]{400,}/,atama:/(?:password|passwd|parola|sifre|api[_-]?key|secret|token)["']?\s*[:=]\s*["'][^"'\s${}<>]{10,}["']/i,url_sifre:/https?:\/\/[^\/\s:@"'`]+:[^\/\s:@"'`$]{6,}@/};
let n=0,big=0,hits=new Map();
for(const [h,p] of names) if(badName.test(p)) hits.set('DOSYA_ADI '+p,h.slice(0,8));
for(const [h,t,s] of info){ if(t!=='blob')continue; if(+s>20e6){big++;continue}
 const p=names.get(h); if(/\.(png|jpe?g|webp|wav|ogg|mp3|mp4|ttf|otf|woff2?|ico|gif|pdf|zip|avi|icns)$/i.test(p))continue;
 const b=git(['cat-file','blob',h]).toString('latin1');n++;
 for(const k in rules){const m=rules[k].exec(b);if(m){const ln=b.slice(0,m.index).split('\n').length;hits.set(k+' '+p+':'+ln,h.slice(0,8))}}}
console.log('taranan metin blob',n,'atlanan buyuk',big,'toplam nesne',names.size);for(const [k,v] of hits)console.log(v,k);
