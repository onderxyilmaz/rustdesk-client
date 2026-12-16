# CorpayssDesk — Dağıtım ve Bakım Notları

CorpayssDesk, RustDesk 1.5.5 üzerine kurulu, Corpayss sunucusuna gömülü ayarlarla
bağlanan ayrı adlı bir istemcidir. Bu dosya derleme, dağıtım, güncelleme ve
lisans konularını toplar. Kaynak: `onderxyilmaz/rustdesk-client`, dal `corpayss-desk`.

## 1. Derleme (GitHub Actions)

Yerelde derleme yapılmaz. Workflow: `.github/workflows/corpayss-desk-windows.yml`
(yalnızca Windows x86_64, `workflow_dispatch`).

```powershell
gh workflow run corpayss-desk-windows.yml --ref corpayss-desk
gh run list --workflow corpayss-desk-windows.yml --limit 3
gh run download <RUN_ID> -n CorpayssDesk-1.5.5-windows-x86_64 -D <bos_klasor>
```

- Süre: yaklaşık 40 dakika (vcpkg önbelleği doluyken daha kısa).
- Artifact `CorpayssDesk-<sürüm>-windows-x86_64` içinde:
  - `CorpayssDesk-<sürüm>-x86_64.exe` — kendiliğinden açılan (portable) kurucu
  - `CorpayssDesk-<sürüm>-x86_64.msi` — MSI kurucu (toplu dağıtım için tercih edilen)
- Artifact `CorpayssDesk-unsigned-windows-x86_64`: paketlenmemiş ham `dist` klasörü (hata ayıklama için).
- Workflow girdileri (`app-name`, `rendezvous-server`, `rs-pub-key`, `api-server`, `manufacturer`)
  varsayılan olarak Corpayss değerleriyle dolu; normalde girdi vermek gerekmez.
- Sadece `corpayss-desk` dalından çalışır: GitHub `workflow_dispatch` için workflow dosyasının
  fork'un **varsayılan dalında** olmasını ister; bu yüzden fork'un varsayılan dalı `corpayss-desk`'tir.
  `master` upstream aynasıdır, dokunulmaz.
- Workflow'da `unzip` kurma adımı vardır: `windows-2022` imajının 20261207 sürümünde `unzip` yok
  ve `flutter-action` onsuz sessizce başarısız oluyor ("flutter is not recognized").

## 1b. macOS derlemesi (GitHub Actions) — imzalı ve notarize

Workflow: `.github/workflows/corpayss-desk-macos.yml` (`workflow_dispatch`; girdiler `build-x86_64`,
`build-aarch64`, `sign` — varsayılan hepsi açık). Mac'te derleme yapılmaz; Mac yalnızca test için gerekir.

```powershell
gh workflow run corpayss-desk-macos.yml --ref corpayss-desk -f build-x86_64=true -f build-aarch64=false
gh run list --workflow corpayss-desk-macos.yml --limit 3
gh run download <RUN_ID> -n CorpayssDesk-1.5.5-macos-x86_64 -D <bos_klasor>
```

- Artifact `CorpayssDesk-<sürüm>-macos-<arch>`: Developer ID ile imzalı, notarize edilmiş ve staple'lanmış
  `CorpayssDesk-<sürüm>-<arch>.dmg`. Artifact yalnızca imza, notarization ve tüm kontroller geçerse yüklenir.
- Bundle id `com.corpayss.corpayssdesk`, URL şeması `corpayssdesk://`, uygulama `CorpayssDesk.app`;
  launchd etiketleri `com.carriez.CorpayssDesk_service` / `_server` (upstream `correct_app_name()` ile türetir).
  Kişisel RustDesk ile aynı Mac'te yan yana çalışır.
- **Kurulum:** DMG'yi aç → `CorpayssDesk.app`'i Applications'a sürükle → Applications'tan başlat (uygulama
  `/Applications/<APP_NAME>.app` yolunu bekler) → Sistem Ayarları → Gizlilik ve Güvenlik'te **Ekran Kaydı** ve
  **Erişilebilirlik** izinlerini ver. Gatekeeper uyarısı ve `xattr` gerekmez.

### İmzalama ve notarization

- İmza kimliği: "Developer ID Application: ONDER YILMAZ (H765743496)" (Apple Developer Program, yıllık).
- Repo secret'ları (değerleri repoda/loglarda yok): `MACOS_P12_BASE64`, `MACOS_P12_PASSWORD` (sertifika + özel anahtar),
  `NOTARY_KEY_P8_BASE64`, `NOTARY_KEY_ID`, `NOTARY_ISSUER_ID` (App Store Connect API anahtarı, notarytool).
- Akış (yalnızca `workflow_dispatch`; pull_request'te imza adımları çalışmaz): p12 geçici keychain'e aktarılır
  (Developer ID G2 ara sertifikası Apple'dan indirilip eklenir, tam 1 geçerli kimlik beklenir) →
  `.github/scripts/sign-macos-app.sh` ile önce Frameworks içindeki Mach-O'lar ve `.framework`'ler, sonra `service`,
  en son `.app` (`--options runtime --timestamp`, entitlements ana uygulamaya) → create-dmg → DMG imzası →
  `.github/scripts/corpayss-macos-notarize.sh` (`notarytool submit`, submission ID loglanır, 30 dk'lık dilimlerle
  en fazla 4 bekleme; süre dolarsa aynı ID `notarytool info` ile takip edilir, yeniden gönderilmez; red olursa
  `notarytool log` çıktısı) → `stapler staple` + `validate` → `.github/scripts/corpayss-macos-verify.sh`
  (`codesign --verify --deep --strict`, `spctl` DMG ve uygulama için, `lipo -archs`, `--version`, DMG'den kopyalanan
  uygulamayı açıp 15 sn sonra süreç yaşıyor mu ve crash raporu var mı kontrolü) → artifact. Keychain ve anahtar
  dosyaları `if: always()` adımında silinir.
- Sertifika yenileme: yeni p12'yi base64 ile `MACOS_P12_BASE64`/`MACOS_P12_PASSWORD` secret'larına yaz; notary
  anahtarı App Store Connect'te iptal edilirse `NOTARY_*` üçlüsünü güncelle.
- `sign=false`: hardened runtime kapatılır, paket ad-hoc imzalanır, artifact adı `-unsigned` olur; yalnızca iç test için.
  **Neden:** ad-hoc ana ikili + hardened runtime, Team ID ile imzalı `FlutterMacOS.framework`'ü yükleyemez
  ("different Team IDs" dyld hatası) → uygulama açılışta çöker (2026-12-15'teki ilk Intel paketi böyleydi).

### Runner notları

- **Intel (x86_64)**: `macos-26-intel` hemen alınır, ~85 dk. Apple Silicon Mac'te Rosetta 2 ile çalışır.
  Homebrew Intel için paket vermediğinden workflow'da `brew install llvm` **yoktur** (kaynaktan 5+ saat derleyip
  patlıyor; Xcode'un libclang'i yetiyor). GitHub Intel runner'ları 2027'de kaldırılacak.
- **Apple Silicon (aarch64)**: `macos-26` (arm64 havuzu: `macos-latest`/`macos-15`/`macos-26` aynı havuz, 3 vCPU M1).
  ABD gündüzünde çoğu zaman bulunamıyor; iş 15 dk bekleyip "not acquired by Runner" ile iptal oluyor (belgelenmemiş,
  uzatılamıyor). Daha büyük runner'lar yalnızca Team/Enterprise planında. Gece (TR 02:00–06:00) başlatın;
  upstream 03:23 TR'de anında runner alıyor. `macos-15` imajı Ağustos 2027'de kullanımdan kalkmaya başlıyor.

## 2. Kurulum ve birlikte çalışma

- MSI: `C:\Program Files\CorpayssDesk\`, Windows servisi `CorpayssDesk`, kayıt defteri
  `HKLM\SOFTWARE\CorpayssDesk`, Başlat menüsü ve masaüstü kısayolu, URL şeması `corpayssdesk://`.
- Normal RustDesk ile aynı makinede sorunsuz çalışır: ayrı servis, ayrı config klasörü, ayrı ID.
  İkisi de aynı anda "Hazır" durumunda kalır.
- Kullanıcı ayar dosyaları: `%AppData%\CorpayssDesk\config\CorpayssDesk*.toml`.
- **Servisin** ayar ve log dosyaları kullanıcı profilinde değildir (servis LocalSystem olarak çalışır):
  `C:\Windows\ServiceProfiles\LocalService\AppData\Roaming\CorpayssDesk\`.
  ID'yi sıfırlamak için (yönetici PowerShell):

```powershell
Stop-Service CorpayssDesk; Remove-Item "C:\Windows\ServiceProfiles\LocalService\AppData\Roaming\CorpayssDesk\config\CorpayssDesk.toml"; Start-Service CorpayssDesk
```

- Gömülü ayarlar (kaynak: `src/common.rs`, `load_custom_client()`):
  - ID/relay sunucusu `rustdesk.corpayss.com`, API `https://rustdesk.corpayss.com`, sunucu public key'i.
    Ayarlar → Ağ ekranında ID/Relay satırı gizlidir; kullanıcı değiştiremez.
  - Güvenlik: `approve-mode=click` (bağlantı tıklama ile onaylanır), kalıcı parola kapalı,
    sadece tek seferlik parola. Bunlar `OVERWRITE_SETTINGS` ile kilitlidir, arayüzden değiştirilemez.
  - Cihaz ID'si ilk açılışta MAC adresi + uygulama adından türetilir; böylece aynı makinedeki
    normal RustDesk ile farklı ID alır (ikisi de aynı sunucuya kayıtlı olduğunda çakışmaz).
    Zeynep gibi normal RustDesk'ten CorpayssDesk'e geçen kullanıcıların ID'si değişir;
    adres defterini güncellemeyi unutma.

## 3. İmzasız exe: SmartScreen ve Defender

Mevcut paketler **kod imzalı değil**. Beklenen davranış:

- İndirme sonrası Windows SmartScreen "Windows PC'nizi korudu" uyarısı verir.
  Kullanıcı **Daha fazla bilgi → Yine de çalıştır** demelidir.
- Tarayıcı (Edge/Chrome) indirmeyi "yaygın olarak indirilmiyor" diye engelleyebilir; "Sakla" seçilir.
- Defender genelde engellemez; engellerse MSI'ı Defender'da "izin ver" ile geçilir.
- MSI, exe'ye göre daha az uyarı üretir; dağıtımda **MSI'ı** tercih et.

Kurumsal dağıtımda uyarıyı tamamen kaldırmanın yolları (ucuzdan pahalıya):

1. **İç ağdan dağıtım:** MSI'ı paylaşımlı klasörden veya Intune/GPO ile kurmak SmartScreen'i tetiklemez
   (SmartScreen yalnızca internetten indirilen, "Mark of the Web" taşıyan dosyalara bakar).
2. **OV kod imzalama sertifikası** (Sectigo, DigiCert, GlobalSign; 2023'ten beri donanım token/HSM zorunlu).
   SmartScreen itibarı zamanla oluşur; ilk haftalarda uyarı sürebilir.
3. **EV kod imzalama sertifikası:** SmartScreen itibarı anında gelir, uyarı hiç çıkmaz. Daha pahalı.
4. **Azure Trusted Signing** (Azure aboneliği zaten var): aylık ücretli, EV'ye yakın itibar,
   GitHub Actions'tan `azure/trusted-signing-action` ile imzalanabilir. Şirket için en pratik seçenek.

İmzalama eklenirse workflow'da imzalanacak dosyalar: `dist\CorpayssDesk.exe` (paketlemeden önce),
sonra `Output\CorpayssDesk-*.exe` ve `Output\CorpayssDesk-*.msi`. Upstream `flutter-build.yml`'deki
`Sign rustdesk files` adımı (signtool) örnek alınabilir.

## 4. Upstream (rustdesk/rustdesk) güncellemelerini alma

Fork'taki değişiklikler 25 dosyada, çoğu birkaç satır. Çakışma riski en çok `src/common.rs`
(fork fonksiyonları `load_custom_client()` çevresinde) ve `flutter/lib/desktop/pages/desktop_setting_page.dart`'ta.

```powershell
git remote add upstream https://github.com/rustdesk/rustdesk.git   # bir kez
git fetch upstream --tags
git checkout corpayss-desk
git merge 1.5.6            # yeni etiket; master'a değil, doğrudan etikete merge
git submodule update --init --recursive
```

Merge sonrası kontrol listesi:

- `src/common.rs`: `load_custom_client()` hâlâ `core_main.rs`, `flutter_ffi.rs` ve servis girişinden çağrılıyor mu?
  Fork'un `apply_embedded_*` fonksiyonları yerinde mi?
- `flutter/windows/CMakeLists.txt`: `BINARY_NAME` "CorpayssDesk" kaldı mı?
- `flutter/windows/runner/Runner.rc`, `libs/portable/Cargo.toml`: sürüm bilgisi Corpayss mi?
- İkonlar (`res/*.png`, `res/icon.ico`, `flutter/assets/*`): upstream ikon değiştirdiyse
  `python res/corpayss/gen_icons.py` ile yeniden üret.
- `.github/workflows/corpayss-desk-windows.yml`: upstream `flutter-build.yml`'deki
  Flutter/Rust/LLVM/vcpkg sürüm pinlerini ve custom engine hash'ini karşılaştır, gerekirse eşitle.
- `libs/hbb_common` submodule'ü upstream'in yeni commit'ine geçer; fork orada değişiklik yapmaz.
- Workflow'u çalıştır, MSI'ı normal RustDesk'in de kurulu olduğu bir makinede test et
  (iki servis, iki ID, konsolda görünüm, tıklama ile onay).

`master` dalını upstream ile eşitlemek isteğe bağlıdır: `git checkout master && git merge --ff-only upstream/master && git push origin master`.
Asla upstream'e push yapılmaz.

## 5. Lisans (AGPL-3.0)

RustDesk AGPL-3.0 lisanslıdır. CorpayssDesk dağıtılan türev bir çalışmadır; yükümlülükler:

- Değiştirilmiş kaynak kodu alıcılara açık olmalı. Fork **public** (`github.com/onderxyilmaz/rustdesk-client`,
  dal `corpayss-desk`); her dağıtılan MSI/exe bu daldaki bir commit'ten üretilir. Bu yeterlidir.
- Hakkında sayfası RustDesk'e ve AGPL-3.0'a atıf yapar ("Based on RustDesk © Purslane Tech Pte. Ltd."); kaldırma.
- Sunucu public key'i ve adresleri kaynakta durur; bunlar gizli değildir. Private key, token, parola repoya girmez.
- Kaynak dalını silmeden veya repoyu private yapmadan önce lisans yükümlülüğünü yeniden değerlendir.

## 6. Sürüm kayıtları

| Tarih | Commit | Run | Not |
|---|---|---|---|
| 2026-12-12 | `abb9f374f` | 48932061006 | İlk dağıtım adayı: ayrı kimlik, gömülü sunucu/güvenlik, Corpayss ikon ve Hakkında sayfası |
| 2026-12-15 | `fc9a63c09` | 49581392419 | İlk macOS (Intel) DMG'si, imzasız: ad-hoc + hardened runtime yüzünden M6 Mac'te açılışta çöktü, **kullanma** |
| 2026-12-16 | `a7216b78b` | 49633536070 | İlk **imzalı + notarize** Intel DMG (`CorpayssDesk-1.5.5-macos-x86_64`); notarization `a0323cca-b7f5-46fb-8ec5-ffd871f21b03` Accepted, staple/spctl/launch testi geçti |
| 2026-12-16 | `a7216b78b` | 49682855216 | İlk **imzalı + notarize** Apple Silicon DMG (`CorpayssDesk-1.5.5-macos-aarch64`); gece 03:23 TR tetiklendi, runner 17 dk sonra alındı; notarization `1233fa37-9a57-4ce0-b798-970ac90d148a` Accepted, staple/spctl/lipo arm64/launch testi geçti |
