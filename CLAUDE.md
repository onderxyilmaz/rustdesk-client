# rustdesk-client — Corpayss için özel adlı RustDesk istemcisi

## Amaç
Normal RustDesk (kişisel sunucu `rustdesk.onderyilmaz.com`) ile **aynı bilgisayarda aynı anda** çalışabilen,
Corpayss sunucusuna gömülü ayarlarla bağlanan ayrı bir istemci üretmek: **CorpayssDesk**.
Corpayss çalışanlarına ayar yapmadan dağıtılabilmeli.

## Çalışma şekli
- Yanıtlar **Türkçe, kısa, adım adım**.
- Commit, push ve `gh workflow run` için Önder izin verdi (2026-12-12); Claude kendisi yapar.
  Yönetici gerektiren komutları (servis durdurma, `C:\Windows\ServiceProfiles` altı) Önder çalıştırır.
- Değişiklikler ayrı dalda: `corpayss-desk`. Upstream'e (`rustdesk/rustdesk`) asla push yok. `master` upstream aynasıdır.
- Sır (private key, token, parola) repoya girmez. Sunucu **public** key'i gömülebilir (gizli değil). Repo **public**.
- Bir değişiklik yapmadan önce kaynakta ilgili yeri bul ve göster; tahminle düzenleme yapma.
- `libs/hbb_common` **submodule**'dür (upstream URL): içine dokunma. Fork mantığı ana crate'te kalır.

## Ortam
- Bu klasör: `E:\Calismalarim\_Claude_Code\rustdesk-client` → fork: `onderxyilmaz/rustdesk-client` (rustdesk/rustdesk fork'u)
- Temel sürüm: **1.5.5** etiketi (sahada kullanılan sürüm). `1.5.3` değil.
- Fork'un **varsayılan dalı `corpayss-desk`**: `workflow_dispatch` yalnızca varsayılan daldaki workflow dosyasını görür.
- Referans (dokunma): `..\rustdesk-src` (upstream sığ klon, 1.5.3, analiz için)
- İlgili projeler (gerekirse `/add-dir`): `..\rustdesk-api` (NestJS API, adres defteri/konsol), `..\rustdesk-server` (hbbs fork: secure TCP key exchange PR #745 + access-control)

## Corpayss sunucu bilgileri (gömülü)
- ID / Relay sunucusu: `rustdesk.corpayss.com` (Azure rustdesk-vm01, hbbs fork + hbbr, `-k _` key zorunlu)
- API sunucusu: `https://rustdesk.corpayss.com`
- Public key: `T2KvnldmFJSX1UzLFxhfWxZoVKW0wQver6De93C3+7Y=`
- Not: Resmi hbbs, API tanımlı 1.5.x istemcilerle secure TCP yapamıyor ("Failed to secure tcp"); bu yüzden sunucuda fork hbbs var.
- Kişisel RustDesk de şu an `rustdesk.corpayss.com`'a kayıtlı; bu yüzden iki istemcinin ID'si farklı olmak **zorunda**.

## Hedefler ve durum (2026-12-12)
1. **Ayrı kimlik** — tamam. `APP_NAME` derleme zamanında (`option_env!("APP_NAME")`, varsayılan "CorpayssDesk")
   `src/common.rs` → `load_custom_client()` içinde set edilir; upstream bu hook'u `core_main.rs`, `flutter_ffi.rs`,
   `service.rs` ve `platform/windows.rs` girişlerinde `Config` yüklenmeden çağırır.
   Flutter tarafı: `flutter/windows/CMakeLists.txt` `BINARY_NAME`, `Runner.rc` sürüm bilgisi, `libs/portable/Cargo.toml` winres.
2. **Gömülü sunucu ayarları** — tamam. `apply_embedded_server_settings()`: `OVERWRITE_SETTINGS` + `hide-server-settings`.
   Upstream 1.5.5'te `option_env!` **yok**; fork ekledi (`RENDEZVOUS_SERVER`, `RS_PUB_KEY`, `API_SERVER`).
3. **Güvenlik varsayılanları** — tamam. `apply_embedded_security_settings()`: `approve-mode=click`,
   `verification-method=use-temporary-password` (OVERWRITE → arayüzden değişmez).
4. **Build** — tamam. `.github/workflows/corpayss-desk-windows.yml` (`workflow_dispatch`, Windows x86_64, ~40 dk).
   Artifact: `CorpayssDesk-<sürüm>-windows-x86_64` (exe + MSI).
5. **Test** — çoğu tamam: iki servis, iki ID (RustDesk 119 298 689, CorpayssDesk 544 942 469), konsolda ikisi de görünür,
   tıklama ile onay çalışıyor. **Kalan:** CORP-ZEYNEP ile gerçek iki yönlü bağlantı testi.
6. **Dağıtım notları** — tamam: `res/corpayss/DAGITIM.md` (SmartScreen/imzalama, upstream merge rutini, lisans).

## Öğrenilenler (tekrar araştırma)
- Servis **LocalSystem** olarak çalışır; servisin config/log'u `%AppData%` değil
  `C:\Windows\ServiceProfiles\LocalService\AppData\Roaming\CorpayssDesk\`. ID sıfırlamak için orası silinir (yönetici).
- Cihaz ID'si upstream'de MAC'ten üretilir → aynı makinedeki iki istemci aynı ID alır. Fork `apply_embedded_device_id()` ile
  ilk açılışta SHA-256(MAC + APP_NAME)'den türetir. Normal RustDesk'ten geçen kullanıcının ID'si değişir.
- `windows-2022` imajı 20261207'de `unzip` yok → `flutter-action` sessizce patlar; workflow'da choco ile kurulur.
- Portable paketleyicinin sürüm bilgisi `libs/portable/Cargo.toml` winres metadata'sından gelir (Runner.res'ten değil).
- `.gitignore`'da `*png` toplu dışlama var; yeni PNG'ler için `!` istisnası gerekir.
- İkon/logo tek kaynaktan üretilir: `python res/corpayss/gen_icons.py` (Pillow), kaynak `res/corpayss/corpayss-logo.png`.
- Hakkında sayfası: website/gizlilik `corpayss.com` ve `corpayss.com/privacy-policy`; RustDesk/AGPL atfı korunur.

## Dikkat
- Lisans: RustDesk AGPL-3.0. Fork public olduğu sürece kaynak yükümlülüğü karşılanır; repoyu private yapma.
- Kişisel RustDesk kurulumu (`%AppData%\RustDesk`, `RustDesk` servisi) bozulmamalı; testlerde önce mevcut durumu yedekle.
- İlgili notlar (Obsidian): `01-Projects/RustDesk/_Status.md` → "Fikir: Özel adlı RustDesk istemcisi";
  Corpayss sunucusu: `01-Projects/Corpayss_Azure/02_Yapilan_Islemler/2026-12-11.md`.
