# Çizim üreticileri

Oyunun bütün çizimleri bu Node betikleriyle SVG olarak çizilir. Başsız Chrome PNG'ye çevirir, betik keser ve kendi PNG kodlayıcısıyla yazar. Gereken her şey burada; npm paketi gerekmez.

**Gerekenler:** Node 18 ve üstü, Chrome (`C:/Program Files/Google/Chrome/Application/chrome.exe`). `tools/` klasörü oyun paketine girmez.

**Kamera ölçeği:** Hepsinde aynı.
- `ekran_x = OX + (x − y) · 70`
- `ekran_y = OY + (x + y) · 35 − z · 82,6`
- Aşamalar yalnızca orijini (OX, OY) değiştirir.

**Güvenlik:** Çıktı klasörü doluysa betikler yazmayı reddeder; mevcut dosyaların üzerine yazmaz. Bu yüzden önce boş bir klasöre üretip karşılaştır, sonra kopyala.

## Betikler

| Betik | Ürettiği | Kullanım |
|---|---|---|
| `izometrik.js` | Ortak çizim kitaplığı (arabalar, çalışan, köpük, ağaç, ev, zemin) | Diğerleri `require` eder |
| `pngcheck.js` | PNG okuyucu | Diğerleri `require` eder |
| `onayli_katmanlar.js` | Onaylı karenin Godot katmanları (`assets/izometrik/sahne/`) | `node onayli_katmanlar.js <çıktı> <geçici> <onaylı_kare.png>` |
| `arayuz_katmani.js` | Onaylı karenin arayüz katmanı (SVG) | `node arayuz_katmani.js [çıktı.svg]` |
| `iso_katmanlar.js`, `iso_onizleme.js` | İlk izometrik konseptin katmanları ve önizlemesi | `node iso_katmanlar.js [çıktı]` |
| `arac_modelleri.js` | Şehir otomobili ve servis aracı modelleri (SVG pafta) | `node arac_modelleri.js [çıktı.svg]` |
| `arac_katmanlar.js` | Yeni araçların katmanları, iki yön (`assets/izometrik/araclar_yeni/`) | `node arac_katmanlar.js <çıktı> <geçici>` |
| `arac_arka.js` | Üçüncü yön `sag_yukari` (`assets/izometrik/araclar_arka/`) | `node arac_arka.js <assets/izometrik> <geçici>` |
| `hatch_camur.js` | Hatchback tekerlek çamuru (kir ve maske) | `node hatch_camur.js <klasör> <geçici> [önceki]` |
| `arac_onizleme.js`, `hatch_camur_onizleme.js` | Araç katmanları ve çamur için kontrol paftaları | `node arac_onizleme.js <klasör>` |
| `godot_iso_hazirla.js` | Katmanları ilk kez Godot projesine kopyalar, `arac_modelleri.json` yazar (bir kerelik) | `node godot_iso_hazirla.js` (`WORK_DIR` ile çalışma klasörü verilebilir) |
| `asama1_cizim.js` | Aşama 1 · Kaldırım (`assets/asama1/`, `asama1.json`) | `node asama1_cizim.js <çıktı> <geçici>` |
| `asama2_cizim.js` | Aşama 2 · kurulama köşesi, yardımcı (`assets/asama2/`) | `node asama2_cizim.js <çıktı> <geçici>` |
| `asama3_cizim.js` | Aşama 3 · İlk Dükkân (`assets/asama3/`, `asama3.json`) | `node asama3_cizim.js <çıktı> <geçici>` |
| `urun_ikonlari.js` | Market ürün ikonları (`assets/market/`) | `node urun_ikonlari.js <çıktı> <geçici>` |
| `cekic_ikonu.js` | Geliştir düğmesinin çekiç ikonu | `node cekic_ikonu.js <çıktı.png> <geçici> [önizleme.png]` |
| `uygulama_ikonu.js` | Uygulama ikonu 1024×1024 | `node uygulama_ikonu.js <proje> <çıktı.png> <geçici>` |
| `fark.js` | İki PNG arasındaki farkın istatistiği ve görseli | `node fark.js <a.png> <b.png> <fark.png>` |

HUD taslağının üreticisi `docs/iphone/hud/hud_onizleme.js` dosyasında.

## Geniş arka planlar

Uzun iPhone ekranları ve sürüklenen harita için `asama1_cizim.js` ve `asama3_cizim.js` ortam değişkenleriyle aynı dünyayı daha büyük bir tuvale çizer:

```
KANVAS_W=1620 KANVAS_H=3000 KAYMA_X=270 KAYMA_Y=540 SADECE=arka_plan.png node asama1_cizim.js <çıktı> <geçici>
```

Çıkan `arka_plan.png`, projede `arka_plan_genis.png` olarak (−270, −540) konumunda durur. Ek mahalle sıraları yalnızca geniş tuvalde çizilir; normal 1080×1920 çıktısı değişmez.

`SADECE=dosya1.png,dosya2.png` yalnızca o parçaları üretir.

## Doğrulama (30 Kasım 2026)

- `asama3_cizim.js` ile üretilen `kova.png`, depodakiyle bayt bayt aynı.
- Geniş Kaldırım arka planı, depodaki `assets/asama1/arka_plan_genis.png` ile bayt bayt aynı.

## Sıradaki deneme

Bir yıkama karesini (cepteki araba, çalışan, köpük) 1,5 kat çözünürlükte üretip iPhone 13'te karşılaştırmak; bkz. `docs/iphone/README.md`.

Bunun için iki yol var:

- **Ölçek tuvalde:** `izometrik.js` içindeki ölçek değerleri (`K`, `KZ`) ve çizgi kalınlıkları 1,5 ile çarpılır.
- **Ölçek Chrome'da:** Chrome `--force-device-scale-factor=1.5` ile çalıştırılır, çıktı aynı SVG'den 1,5 kat piksel yoğunluğunda alınır.
