# Hızlı CI Derlemeleri (Windows / macOS / iOS)

Her seferinde 20 dakika beklememek için üç yeni workflow da aynı düzeni kullanır:
kütüphaneler ve derleme ara çıktıları `$RUNNER_TEMP` (tmp) altında
`actions/cache` ile saklanır, bir sonraki koşuda geri yüklenir.

## Hangi butonu kullanacağım?

| Ne derlenecek? | Workflow | Runner | Çıktı (artifact) |
|---|---|---|---|
| Windows | **Windows Build (fast)** `windows-build.yml` | `windows-2022`, native MSVC | `Mio-Engine-windows-x64.zip` |
| Mac | **macOS Build (fast)** `macos-build.yml` | `macos-15` (arm64 veya x86_64 cross) | `Mio-Engine-macos-<arch>.zip` |
| iPhone | **iOS Build** `ios-build.yml` | `macos-15` | `Mio-Engine-iOS` (`.ipa`) |

Eski `windows.yml` (MinGW), `desktop.yml` ve `ios.yml` artık tavsiye edilmiyor;
başlıklarına uyarı yorumu eklendi. `main.yml`/`build.yml`/`mobile-release.yml` ve
Android workflow'larına dokunulmadı.

## Süreler

- **İlk koşu** (boş cache): ~15-25 dk. Kütüphaneler indirilir, her şey sıfırdan derlenir.
- **Sonraki koşular**: genelde ~3-6 dk. Kütüphane kurulumu ve C++ derlemesi cache'ten gelir;
  kalan süre Haxe derlemesi, link ve asset kopyalamadır.

## tmp'ye ne kaydediliyor?

Üç workflow da ortak adımı kullanır: `.github/actions/haxe-setup/action.yml`

| Cache | tmp'deki yeri | Anahtar |
|---|---|---|
| Kütüphaneler + lime ayarı | `$RUNNER_TEMP/haxelib`, `~/.lime` | hedef+mimari+OS+Haxe 4.3.6+`.github/haxe-libs.sh` hash'i |
| hxcpp derleme önbelleği | `$RUNNER_TEMP/hxcpp-cache` (`HXCPP_COMPILE_CACHE`) | hedef+mimari+OS+`Project.xml` & kütüphane listesi hash'i |
| Derleme ara çıktıları | `export/release/<hedef>/obj` | hedef+mimari+OS+`source/**` & `Project.xml` hash'i |
| Nihai paket (zip/IPA) | `$RUNNER_TEMP/dist` | her koşuda yeniden üretilir, artifact olarak yüklenir |

Kütüphane listesi **tek dosyadadır**: `.github/haxe-libs.sh`. Onu değiştirirsen
cache anahtarı değişir ve kütüphaneler bir sonraki koşuda otomatik tazelenir
(eski cache `restore-keys` ile getirilir, fark `--always` ile kapatılır).

## Bayat çıktı koruması (önemli)

Eski `windows.yml`, `export/` klasörünün **tümünü** cache'liyordu. Sorun şuydu:
`bin/` de geri gelince lime/hxcpp hiçbir şeyi yeniden derlemeden eski çıktıyı
yayınlayabiliyordu (bu bug Android tarafında zaten yaşandı, bkz.
`android-arm64.yml` içindeki not).

Yeni düzende:

1. Sadece `obj/` cache'lenir, **`bin/` asla cache'lenmez**.
2. Her koşu derlemeden önce nihai çıktı klasörü silinir (`bin/`, iOS'ta `build/`).
3. Koşunun başında tmp'ye bir `build-start.marker` konur; sonunda `.exe`/`.app`
   içindeki dosyaların bu marker'dan yeni olduğu **doğrulanır**. Değilse koşu
   hata verir, eski çıktı sessizce yüklenmez.
4. `HXCPP_COMPILE_CACHE`, içerik hash'iyle çalıştığı için kısmi restore bile güvenlidir:
   kaynağı değişen dosyanın objesi yanlışlıkla kullanılamaz.

## Seçenekler (`workflow_dispatch` girdileri)

- `full_clean`: Evet dersen geri yüklenen her şey silinir, kütüphaneler ve derleme
  sıfırdan yapılır. "Bir şeyler bozuk/tuhaf" hissedersen bunu aç. (Kalıcı temizlik için
  repo *Settings → Actions → Caches*'ten cache'leri de silebilirsin.)
- `official_build`: Videolar ve tam oyun dosyalarını (`-D officialBuild`) dahil eder.
  Windows/macOS'ta varsayılan kapalı, iOS'ta varsayılan açık (eski davranış).
- `arch` (sadece macOS): `arm64` (varsayılan) veya `x86_64`.

## Notlar

- **iPhone/IPA imzasızdır** (`-nosign`): cihaza kurmak için AltStore/SideStore gibi
  bir araçla kendi Apple imzanla imzalaman gerekir (eskisi gibi).
- Windows artık ubuntu+MinGW yerine gerçek `windows-2022` üzerinde MSVC ile derleniyor;
  hxvlc/luajit gibi Windows kütüphaneleri için doğru toolchain budur.
- Workflow'lar yalnızca elle başlatılır (`workflow_dispatch`), push'ta çalışıp
  dakikaları yakmaz. İstersen `on:` altına `push: branches: [main]` eklersin.
- GitHub cache kotası repo başına 10 GB'dir; üç hedefin cache'i bunu doldurursa
  en eski cache otomatik düşer (sonraki koşu sadece bir kez yavaş olur). Artifact'lar
  14 gün saklanır.
- Windows'ta `LNK4272: library machine type 'x64' conflicts with target machine type 'ARM64'`
  görürsen sebep `HXCPP_ARM64`'tür; tanım artık sadece `android || mac || ios` için geçerli
  (`Project.xml`). Eski ARM64 cache'leri anahtarlar v2'ye alındığı için kullanılmaz.
- Sorun çıkarsa ilk bakılacak yerler: koşudaki `Haxe + tmp cache kurulumu` adımının
  özeti (`cache-hit=...`), `full_clean` ile tekrar deneme, ve
  *Settings → Actions → Caches* üzerinden ilgili cache'i silme.
