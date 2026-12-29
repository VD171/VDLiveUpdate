<!--
  ======================================================================
   VDLiveUpdate (VDLU)  ::  flashless, incremental module updates
   A self-update engine for KernelSU/APatch/Magisk modules: fetch only the
   files that changed, apply the live ones with no reboot, verified by ed25519.

   Copyright (C) 2026  VD171
   SPDX-License-Identifier: Apache-2.0

   Licensed under the Apache License, Version 2.0; you may obtain a copy at
   http://www.apache.org/licenses/LICENSE-2.0

   Site           : https://vd171.ru
   Site           : https://vd.priv8.ru
   Site           : https://vd171.github.io/VD-Modules/
   Source         : https://github.com/VD171/VDLiveUpdate
   GitHub         : @VD171 https://github.com/VD171
   XDA-Developers : @VD171 https://xdaforums.com/m/vd171.4699873/
   Telegram       : @VD_Priv8 https://t.me/VD_Priv8
   Channel        : @Priv8_VD https://t.me/Priv8_VD
   Discord        : @VD.Priv8 https://discord.com/users/1296831918989639721
   E-mail         : vd.priv8@pm.me
  ======================================================================
-->

> **Languages:** [English](../INTERFACES.md) · [العربية](../ar/INTERFACES.md) · [Čeština](../cs/INTERFACES.md) · [Deutsch](../de/INTERFACES.md) · [Español](../es/INTERFACES.md) · [فارسی](../fa/INTERFACES.md) · [Français](../fr/INTERFACES.md) · [हिन्दी](../hi/INTERFACES.md) · Bahasa Indonesia · [Italiano](../it/INTERFACES.md) · [日本語](../ja/INTERFACES.md) · [한국어](../ko/INTERFACES.md) · [Nederlands](../nl/INTERFACES.md) · [Polski](../pl/INTERFACES.md) · [Português](../pt/INTERFACES.md) · [Русский](../ru/INTERFACES.md) · [Svenska](../sv/INTERFACES.md) · [ไทย](../th/INTERFACES.md) · [Türkçe](../tr/INTERFACES.md) · [Українська](../uk/INTERFACES.md) · [Tiếng Việt](../vi/INTERFACES.md) · [中文](../zh/INTERFACES.md)

---

# VDLU: Kontrak antarmuka (sambungan antar komponen)

**Hukum konvergensi:** setiap komponen menyesuaikan diri dengan file ini. Bagian-bagian harus **cocok
satu sama lain**. Tanda tangan CLI, nama file, dan kunci JSON di bawah ini bersifat **immutable** (sebuah perubahan berarti
menyelaraskannya di sini terlebih dahulu).

Prinsip yang diwarisi dari repo: **sh POSIX murni** di perangkat (tanpa bashism, berjalan dengan toybox/busybox +
`sha256sum`/`gzip`/`base64`/`awk`/`sed`/`grep -o`/`find`/`head -c`/`tail -c`/`wc -c` milik toybox + `curl` yang diambil + `ed25519-mini` yang tertanam, ramping, tanpa
bundle biner), **nol komentar cuma-cuma**, **selalu release**, **ketat saat gagal** (transaksi yang dapat dilanjutkan, tidak ada
yang palsu "selesai", tidak ada yang hilang), **tidak ada yang dilonggarkan**.

---

## 1. Tata letak state (Tier-2, di luar direktori modul)

```
$VDLU_DIR = /data/adb/<module>/vdlu
  config               # key=value (§5)
  current.json         # manifest of the ACTIVE version (diff base); absent = never updated
  journal.json         # transaction in progress (§4); absent = idle
  cancel               # presence = cancel request (WebUI creates it; engine deletes it on stop)
  lock.d/              # mkdir-lock (flock unworkable on toybox; stale-recovery by PID + its start time)
  blobs/<sha256>       # cache of verified blobs (ORIGINAL content, already decompressed); emptied when the transaction is DONE
  rollback/<version>/<path>   # backup of overwritten files
  staged/<path>.vdlu-new      # REBOOT-hard awaiting swap at boot
  target.json          # PINNED manifest of the in-flight transaction (presence = active transaction; becomes current.json on DONE)
  plan.tsv  plan.del   # engine's internal plan (progress); the WebUI IGNORES it (reads only journal/config/current)
  prop.kept            # published + installed hash of module.prop, when vdlu/omit keeps its updateJson
  target.bak  plan.settled  repair   # target copy, 'live files verified' mark, version to finish after both copies are lost
```
`cancelled:true` di journal = engine berhenti karena pembatalan (state non-terminal yang dapat dilanjutkan, `error`
tetap null).

Engine di-vendor dalam modul: `$MODULE_DIR/vdlu/update.sh` (+ `vdlu-verify`). `$MODULE_DIR =
/data/adb/modules/<module>`. Engine menerima via env: `VDLU_DIR`, `MODULE_DIR`, `MODID`.

## 2. CLI engine (komponen ENGINE)

`sh update.sh <cmd>` mengembalikan rc 0 = ok, !=0 = error (stderr berisi alasannya). `check` selalu mengembalikan 0, dan check yang tidak dapat dilakukan mencetak `{"ok":false,"error":"busy|offline|check_failed"}`:

| cmd | melakukan |
|---|---|
| `check` | DIFF: mengunduh manifest, membandingkan, mencetak JSON 1 baris `{"update":bool,"from":N,"to":M,"fetch":K,"reboot":bool}`, tidak mengubah apa pun. Perangkat LEBIH MAJU dari feed (downgrade diblokir) = state BENIGN: `{"update":false,"ahead":true,"from":N,"to":M}` + rc0 (tidak pernah "check failed"). rc do_diff: 2 fetch/parse, 3 verify/meta, 4 ahead, 5 versi sama, 6 plan tidak tertulis, 7 versi terpasang tidak terbaca |
| `run` | siklus penuh: DIFF->FETCH->APPLY->COMMIT, menghormati `cancel`, menulis progres ke `journal.json`, menerapkan LIVE, men-stage REBOOT-hard |
| `resume` | melanjutkan transaksi `journal.json` dari fase saat ini (idempoten) |
| `boot` | mode pre-zygote: `resume` + melakukan SWAP dari `staged/*.vdlu-new` (menerapkan `.so`), menutup `PENDING_REBOOT`->`DONE` |
| `status` | mencetak `journal.json` (atau `{"state":"idle"}`) |
| `cancel` | membuat `$VDLU_DIR/cancel` (sebuah `run` yang sedang berlangsung berhenti pada titik aman berikutnya) |

Sumber blob/manifest: `source` dari config. `<source>` + `/manifest.json`, `/blobs/<sha>`, `/blobs/<sha>.gz`.
`source` diawali dengan `https://` (curl statis yang diambil, TLS) atau `file://` (staging lokal).

## 3. manifest.json (dihasilkan oleh PRODUCER, dikonsumsi oleh ENGINE)

```json
{ "schema":1, "module":"<id>", "version":<int>, "version_name":"<str>", "built":"<ISO8601>",
  "engine_min":5, "key_id":"<str>", "channel":"stable",
  "files":[ {"path":"webroot/index.html","sha256":"<hex64>","size":<int>,"mode":"0644","enc":"raw|gz","class":"live|soft|reboot"} ],
  "delete":["<path>"], "sig":"<base64>" }
```

- `files[]` = pohon target LENGKAP. `class`: `live` (webroot/bin/lib/confs/script-on-demand/module.prop) ·
  `soft` (service.sh/post-fs-data.sh/boot-completed.sh) · `reboot` (`zygisk/**/*.so`, `system/**`, `*.rule`).
  Default berdasarkan path, tidak pernah men-downgrade `reboot`->`live`.
- `enc`: `gz` (gzip `-9 -n`, deterministik, gunzip toybox di perangkat) hanya ketika kompresi bagus DAN
  ukurannya signifikan, `sha256` SELALU dari konten asli.
- `sig`: tanda tangan manifest kanonik TANPA field `sig` (§6).
- **Pengecualian jangkar-kepercayaan (sisi-engine, VDLU#2):** engine MEMBUANG dari plan setiap path `files[]`/`delete[]` di bawah `vdlu/` (`update.sh`/`vdlu-verify`/`verify/*`/`keyring/*`/config miliknya sendiri), tidak pernah diambil, diterapkan, atau dihapus, bahkan jika sebuah feed bertanda tangan membawanya. Jangkar kepercayaan di perangkat hanya berubah melalui re-flash bertanda tangan penuh, bukan lewat kabel, `vdlu-pack` juga mengecualikan `vdlu/` di sisi-producer, sehingga ini adalah penjaga kedua, sisi-engine, terhadap kunci penandatanganan yang bocor.
- **Pengurangan plan per-ABI (sisi-engine, VDLU#3):** feed dikemas dari zip universal-full (keempat ABI, `arm64-v8a`/`armeabi-v7a`/`x86`/`x86_64`), tetapi `customize.sh` memangkas setiap instalasi hingga hanya tersisa SATU ABI yang dipakai perangkat. Engine mendeteksi satu ABI di perangkat itu (yang memiliki `bin/<abi>`, `vdlu/verify/<abi>`, `verify/<abi>`, `lib/<abi>`, atau `zygisk/<abi>.so` di bawah `MODULE_DIR`, jika tidak ada maka `getprop ro.product.cpu.abi`) dan MEMBUANG dari plan setiap path yang memuat segmen ABI dikenal yang BUKAN milik perangkat, sehingga instalasi yang sudah dipangkas per-ABI tidak didorong kembali ke pohon universal-full (~255 MiB). ⛔ **HARD: ini hanya PENGURANGAN plan (tidak pernah menambah atau mengubah path) dan berjalan SETELAH `validate_plan`, sehingga pemeriksaan keamanan selalu melihat manifest LENGKAP**. Mekanisme ini tidak dapat menyembunyikan pembaruan berbahaya atas file ABI milik perangkat maupun file non-ABI. **Fail-SAFE:** jika ABI tidak dapat dideteksi, tidak ada yang dibuang (berperilaku seperti sebelumnya). Feed tetap dikemas sebagai universal-full (tanpa perubahan pada `vdlu-pack`).
  ABI kedua yang juga dijalankan perangkat (`ro.product.cpu.abilist`) tetap ada dalam rencana hanya di bawah `zygisk/`, tempat sistem memuat pustaka ke setiap aplikasi, sehingga pustaka Zygisk 32-bit di samping yang 64-bit ikut diperbarui.

**`.zip` lite dan per-ABI (`vdlu/omit`).** Feed dipaketkan dari pohon lengkap. `.zip` yang sengaja tidak menyertakan sebagian file membawa `vdlu/omit`, satu path atau pola shell per baris (`#` memulai komentar). Pembaruan lewat feed melewati file tercantum yang tidak ada di perangkat, memperbarui yang ada, dan mempertahankan `updateJson` terpasang di `module.prop`. Daftar kosong, atau yang hanya berisi komentar, hanya mempertahankan `updateJson`. Seperti semua yang ada di bawah `vdlu/`, ia hanya berubah lewat flash, dan `vdlu-pack` tidak pernah memasukkannya ke feed.

## 4. journal.json (ENGINE menulis, WEBUI membaca, kontrak progres)

```json
{ "schema":1, "module":"<id>", "target":<version>, "from":<version>,
  "phase":"diff|fetch|apply|commit", "state":"DIFFING|PLANNED|FETCHING|FETCHED|APPLYING|APPLIED_LIVE|PENDING_REBOOT|DONE|ERROR|DEFERRED",
  "total":<int>, "done":<int>, "current":"<path>", "bytes":<int>, "reboot_pending":bool,
  "cancelled":bool, "error":"<str|null>", "updated":"<ISO8601>",
  "items":[ {"path":"<p>","sha256":"<h>","class":"<c>","st":"pending|fetched|applied|staged|skipped"} ] }
```

Mesin state (urutan tetap): `DIFFING→PLANNED→FETCHING→FETCHED→APPLYING→APPLIED_LIVE→(PENDING_REBOOT|DONE)`.
`DONE` hanya setelah re-hash SEGALANYA cocok. Sebuah REBOOT-hard yang di-stage ⇒ `PENDING_REBOOT` (bukan `DONE`). Jalan keluar
dari fase `fetch`: `ERROR` (kegagalan keras) atau `DEFERRED` (net_policy memblokir unduhan, benign/dapat dilanjutkan,
bukan error). `DEFERRED` juga mengakhiri run yang modulnya sibuk (`current` = `module busy`) atau yang punya `.zip`
menunggu reboot (`current` = `zip waiting for the reboot`).

Setiap `run`/`resume` berakhir pada status akhir, bahkan jika berhenti di tahap diff: `ERROR` (`error` berisi `offline` atau alasannya), atau `DONE` dengan `phase:"diff"` bila tidak ada yang perlu diterapkan. Modul yang sibuk (`apply_busy_file`) berakhir di `DEFERRED`.

## 5. config (key=value, satu per baris, dapat diedit di WEBUI)

```
auto_on_webui_open=0
auto_on_reboot=1
source=https://<user>.github.io/<repo>/<module>
channel=stable
# trusted | hardened. CODE DEFAULT (line absent) = hardened (fail-closed)
profile=trusted
# any (Wi-Fi+mobile) | wifi (Wi-Fi only) | mobile (mobile only) - gates the DOWNLOAD by network type
net_policy=any
# ⚠️ SUPERSEDED by net_policy (not consumed by the engine)
allow_metered=0
# WEBUI-ONLY (not consumed by the engine): 1 = suppress the update bar (reboot banner);
# the update still applies in the background. The bar's per-version "x" dismissal is
# persisted WebUI-side (localStorage, per-module), so it survives a WebUI restart.
silent_update=0
# relative to $MODULE_DIR/vdlu (keyring of pubkeys for verify)
pubkey_dir=keyring
# ALLOWLIST of accepted MODULE-UPDATE signing key id(s), comma-separated (rotation).
# UNSET = default-safe: a single-key keyring accepts only that one key; a MULTI-key
# keyring (one that also ships a fingerprint-feed key) MUST pin its module key here.
key_id=
# empty = auto-detect of the Android trust store; set a path to override
ca_path=
# empty = auto-build a CA bundle from the trust store; set a path to a bundle to override
ca_cert=
# empty = derived from source (.../vdlu-tools); feed of the static curl
tools_source=
# OPT-IN: absolute path the host module touches during its own operations (e.g. a
# backup). While it EXISTS, APPLY is deferred to the next trigger (blobs already
# fetched, no re-download) so an update never swaps module files mid-operation. UNSET = off.
apply_busy_file=
# seconds between probes when BOOT finds the device offline (floor 5s)
boot_retry_interval=30
# ceiling of the PATIENT retry (AWAKE-time) only at boot; 0 = off. Battery-safe (no wakelock,
# no held lock, route probe never wakes the radio) -> a generous ceiling is ~free
boot_retry_minutes=0
```

**Boot retry (offline), SABAR, hemat baterai:** hanya saat `boot` (tidak pernah pada check/auto-open). Jika fetch manifest
gagal karena JARINGAN (`fetch_offline` mengklasifikasikan berdasarkan exit dari fetcher), ia menunggu dan mencoba lagi sampai
berhasil ATAU `boot_retry_minutes` waktu AWAKE habis. Sebuah desain yang **tidak menahan apa pun dan tidak menguras**:
- **Nol wakelock:** di antara percobaan ia adalah `sleep`, yang membeku di deep-sleep -> perangkat tidur normal
  (~nol baterai), retry berjeda dan dilanjutkan setelah perangkat sudah terjaga.
- **Nol lock ditahan:** `acquire_lock_try`+release DI ANTARA percobaan (tidak menahan lock selama menunggu) ->
  `run`/check manual tidak pernah memblokir, jika sebuah run manual men-stage sebuah TARGET sementara itu, boot menunda.
- **Tidak membangunkan radio percuma:** sebuah probe `net_allowed` (via `net_type`/`ip route get`, lookup route kernel
  yang menghormati policy-routing Android, tanpa paket) mengatur setiap percobaan, ia hanya menghabiskan sebuah fetch setelah
  jaringan muncul.
- TIDAK PERNAH mencoba lagi kegagalan deterministik (manifest/sig/downgrade). `--connect-timeout 15` pada fetch (tidak
  menggantung pada captive portal). `boot` menyelesaikan swap `.so` sebelum zygote (hook menunggunya hingga 6 detik), jadi dengan
  `boot_retry_minutes>0`, sumber http, dan tanpa jaringan, engine terus mencoba di latar belakang hingga selama waktu itu, dan
  proses boot perangkat tidak menunggunya.
- ⛔ **HARD: mengaktifkan `boot_retry_minutes>0` membutuhkan engine SABAR** (yang dengan
  `net_allowed`+`acquire_lock_try`). Boot-retry SEBELUMNYA (menahan lock sepanjang
  jendela + mencoba lagi curl buta offline) **MENGURAS baterai/membangunkan radio**. Mengaktifkan retry pada engine lama
  adalah bumerang. Saat mengaktifkannya, vendor engine saat ini.

**`net_policy` (any|wifi|mobile):** mengatur **UNDUHAN** berdasarkan tipe jaringan. `net_type()` mengklasifikasikan egress
dari `ip route get` (iface seluler `rmnet`/`ccmni` = mobile, segala sesuatu yang lain = wifi, dan clat `v4-<iface>` dihitung sebagai iface dasarnya, lookup kernel, tanpa
paket). `net_allowed()` membandingkannya dengan `net_policy` dan mengatur `do_fetch` (blob) + probe boot-retry
sabar. **Check manifest tetap bebas** (kecil -> UI melaporkan pembaruan pada jaringan apa pun), hanya unduhan yang
menunggu jaringan yang diizinkan. Sebuah unduhan pada jaringan yang tidak diizinkan = state **`DEFERRED`** di journal
(BUKAN ERROR, sebuah toast INFO biru yang lembut "menunggu jaringan X", plan/target tetap ada, dilanjutkan pada
check/boot berikutnya di jaringan yang benar). `net_policy` **menggantikan** `allow_metered` (yang tidak pernah dikonsumsi).
(`file://` tidak pernah diatur).

## 6. Tanda tangan (PRODUCER menandatangani di PC via openssl, ENGINE memverifikasi di perangkat via ed25519-mini)

- Kanonikalisasi: manifest TANPA `sig`, kunci terurut, JSON ringkas (tanpa spasi berlebih), UTF-8.
  Yang ditandatangani/diverifikasi = heksadesimal `sha256` dari bentuk kanonik tersebut (memberi determinisme lintas-tool).
- `producer/vdlu-sign <manifest.json> <privkey.pem> <key_id>` -> menyuntikkan `key_id` + `sig` (base64 dari tanda tangan ed25519 atas sha256 kanonik) ke dalam manifest, in place.
- `engine/vdlu-verify <manifest.json> <keyring_dir>` -> rc 0 jika `sig` cocok dengan pubkey `<key_id>.pub` di
  keyring (RAMPING: pubkey **RAW 32 byte**). Secara internal, tanpa openssl: `sha256sum`/`base64 -d` toybox + biner
  `ed25519-mini` yang tertanam (CLI `ed25519-mini <pub32> <msg> <sig64>`, rc 0=valid/1=invalid/2=penggunaan).
  rc!=0 = tolak. **`profile=hardened` ⇒ verify wajib, kegagalan = abort.**
  `profile=trusted` ⇒ verify bersifat best-effort (sumber sudah dipercaya via SSH), tetapi hash setiap blob SELALU diperiksa.
- **allowlist kunci module-update (fail-closed, sebelum pemilihan pubkey):** `key_id` manifest harus merupakan kunci MODULE-UPDATE yang diterima sebelum `<key_id>.pub` dipilih. `key_id` config (§5) adalah allowlist itu. Sebuah keyring JUGA dapat membawa kunci kepercayaan lebih rendah (mis. kunci fingerprint-feed, otomatis, akun berbeda), tanpa allowlist, sebuah manifest yang ditandatangani kunci itu akan terverifikasi dan menerapkan pembaruan flashless root penuh jika bocor. `verify_manifest` menegakkannya di KEDUA profiles dan meneruskan himpunan terselesaikan ke `vdlu-verify` lewat env `VDLU_KEYID_ALLOW` (agar verifier standalone sepakat). Tidak disetel adalah aman-secara-default (keyring kunci tunggal: hanya kunci itu, keyring multi-kunci: ditolak sampai `key_id` dipin). Akar kepercayaan fingerprint-feed adalah jalur TERPISAH dengan kunci pin-nya sendiri dan tidak terpengaruh.
- `producer/vdlu-keygen <id> <out>` -> menghasilkan `<id>.pem` (priv) + `<id>.pub` (PEM, untuk tooling di PC) +
  `<id>.pub.raw` (**RAW 32B** = `<id>.pub` dari keyring ramping di perangkat). openssl `genpkey -algorithm ed25519`.

## 7. Verifikasi blob (ENGINE)

Mengunduh `<source>/blobs/<sha>` (atau `.gz` jika `enc=gz`), menulis `.part`, jika `gz` mendekompresi (`gunzip`),
memeriksa `sha256sum` == `sha256` dari manifest, cocok -> `mv` atomik ke `$VDLU_DIR/blobs/<sha>`. 3 kegagalan pada
blob yang sama = membatalkan fase (tidak ada yang diterapkan). Sebuah blob yang sudah ada di `$VDLU_DIR/blobs/<sha>` dengan hash ok =
melewati unduhan.

## 8. APPLY berdasarkan class (ENGINE)

- `live`/`soft`: backup `rollback/<v>/<path>` -> menulis `$MODULE_DIR/<path>.vdlu-tmp` dari blob -> `chmod mode` ->
  `rename` atomik di atas target. Sudah pada hash target = lewati. (Dalam varian Zygisk penulisan menuju
  direktori yang di-mount = merge per-file, tidak pernah `rm -rf` direktori.)
- `reboot`: mematerialisasikan ke `$VDLU_DIR/staged/<path>.vdlu-new` (TIDAK menyentuh yang live). Swap dilakukan saat `boot`.
- `delete[]`: backup -> menghapus. Hanya file dan link: direktori dipertahankan, karena mungkin berisi file pengguna.

## 9. WEBUI ↔ ENGINE (komponen WEBUI)

- Memicu: `ksu.exec("sh $MODULE_DIR/vdlu/update.sh run")` (background).
- Progres: poll ringan `ksu.exec("cat $VDLU_DIR/journal.json")` setiap ~1s, merender `{phase,state,total,done,current,bytes}`.
- Liveness: journal tidak ada selama 8 tick ⇒ "tidak ada respons". Journal BEKU (nilai sama) selama 20 tick (5 tick saat `DIFFING`) ⇒ memeriksa `lock.d` dan pid-nya: hidup = berlanjut (fetch lambat 1 blob), mati = error + Resume. Tanpa ini, sebuah run yang mati di tengah fetch akan membekukan toast pada "updating". Journal yang ditinggalkan run SEBELUMNYA bukan jawaban untuk run yang baru: perintah peluncuran mengembalikannya, dan poll mengabaikannya sampai isinya berubah atau engine sudah tidak berjalan.
- Cancel: `ksu.exec("touch $VDLU_DIR/cancel")`. Perintah peluncuran terlebih dahulu menghapus permintaan yang tersisa, dan engine membersihkannya saat transaksi berakhir.
- Config: membaca/menulis `$VDLU_DIR/config` (key=value) di tab "Updates". Satu penulisan pada satu waktu, masing-masing berdasarkan pembacaan baru dan disimpan melalui rename, dan tidak pernah dilakukan jika pembacaan itu gagal. Komentar dan kunci yang tidak dikenal tetap dipertahankan.
- Toast: bar + `phase done/total · current`, saat selesai dengan `reboot_pending` ⇒ sebuah banner persisten "reboot untuk mengaktifkan .so".
- Bilah pembaruan (banner reboot): dapat ditutup lewat "x", dan penutupan itu disimpan di sisi WebUI (localStorage, per modul, dengan versi target sebagai kunci) sehingga bertahan setelah WebUI dimulai ulang. Versi yang LEBIH BARU menampilkan bilah itu lagi. Toggle config `silent_update` (panel Updates) menyembunyikan bilah sepenuhnya, tetapi pembaruan tetap diterapkan.
- Auto-open (`auto_on_webui_open=1`): melakukan `check()` SENYAP terlebih dahulu (tanpa toast progres), hanya memicu `run`+toast persisten jika `update && fetch>0`. Terkini/ahead/tidak-ada-yang-baru = hasil inline di panel, nol toast sisa. Tidak mengganggu seperti tombol manual (toast hanya muncul ketika ada unduhan nyata). Bootstrap curl bersifat sekali-saja.

## 10. Adopsi ke dalam modul host (ADOPTION): penyambungan yang diterapkan oleh pengadopsi

Mem-vendor VDLU ke dalam sebuah modul berarti menerapkan sekumpulan snippet salin-tempel, bukan komponen yang berjalan.
[`docs/QUICKSTART.md`](QUICKSTART.md) adalah daftar periksa langkah demi langkah, yang mencakup:
- hook `auto_on_reboot` di `post-fs-data`/`service.sh` (pre-zygote → `update.sh boot`) dan `auto_on_webui_open`.
- default `config` + keyring tertanam + vendoring (`<module>/vdlu/`).
- penyambungan panel WebUI serta langkah-langkah di sisi rilis: `vdlu-pack` + `vdlu-sign` + `baseline.json`.

## 11. Toolchain yang diambil + baseline (RAMPING, Pendekatan B)

**Tata letak dalam modul (zip):** `vdlu/{update.sh, vdlu-verify, config.default, keyring/<id>.pub (RAW 32B),
verify/<abi>/ed25519-mini, baseline.json}`. **TANPA** `bin/` (openssl/curl/zstd). `customize.sh` dapat memangkas
`verify/` hingga ke ABI perangkat (`vdlu-verify` menemukan mini di `<dir>/ed25519-mini` ATAU `<dir>/verify/<abi>/ed25519-mini`).

**ed25519-mini** (biner tertanam, hanya-verify): `ed25519-mini <pubkey32> <msg> <sig64>` -> rc 0=valid,
1=invalid, 2=penggunaan/IO. msg = byte yang ditandatangani persis (TIDAK me-rehash). TweetNaCl PD, satu biner per ABI yang hanya di-link ke bionic, PROVENANCE.

**tools-feed** (hanya profil publik/https): disajikan di `<tools_source>` (default diturunkan: menukar segmen terakhir
dari `source` dengan `vdlu-tools`, mis. `https://<user>.github.io/<repo>/vdlu-tools`). Berisi:
- `tools-manifest.json`: sebuah manifest `vdlu-pack` DITANDATANGANI atas pohon `<abi>/curl`, memaku `sha256` dari
  setiap curl (kunci `release-2026` yang sama).
- `<abi>/curl`: curl **statis** MENTAH (mandiri, ~1.5MB, curl 8.24.0 + mbedTLS, API 26). 🪤 mbedTLS TIDAK
  membawa CA bundle: `fetch_url` meneruskan `--capath` (auto-deteksi trust store Android: `/system/etc/security/cacerts`
  -> conscrypt APEX, `ca_path` menimpa). Tanpa capath = error 60. Integritasnya adalah ed25519, cert-check adalah pertahanan berlapis.

**install-tool** (ENGINE): `update.sh install-tool <abi>` membaca `$VDLU_DIR/.work/{tools-manifest.json, tool.<abi>}`
(WEBUI mengunduhnya via `fetch()` dan menulisnya di sana), **memverifikasi tanda tangan tools-manifest (ed25519-mini,
WAJIB di profil mana pun)** + hash curl == manifest + bahwa ia berjalan di perangkat ini, dan baru kemudian memasangnya ke `$VDLU_DIR/tools/<abi>/curl` (0755).
curl berjalan sebagai root -> sig+hash sebelum exec menutup RCE. Bertahan di Tier-2: tidak pernah diunduh ulang (kecuali saat uninstall).

**fetch-bootstrap** (WEBUI, `ensureToolchain()`): berjalan sebelum check/run/resume. `file://` = no-op, curl SUDAH
tersedia (Tier-2, ATAU `module/bin/<abi>/curl` dari modul **self-bundled**, ATAU sistem) = no-op
(VDLU menggunakan kembali curl yang ada), hanya `https` **tanpa curl sama sekali** yang mengunduh curl + tools-manifest via webview, menulisnya
ke `.work` (base64 ter-chunk via `ksu.exec`), memanggil `install-tool`. Kepercayaan = pemeriksaan on-device, bukan unduhan.

> 🪤 **Ramping (fetch-bootstrap) ≠ wajib.** Sebuah modul yang `bin/`-nya ada untuk fitur MILIKNYA SENDIRI (mis. membundel
> restic/rclone/age/tar/curl...) **tidak** diramping ke ~2MB maupun mengunduh curl. VDLU mengadopsi engine ramping
> (gz, mini, baseline, perbaikan) dan **menggunakan kembali** toolchain yang tertanam. Hanya modul tanpa toolchain sendiri
> yang mendapat ~2MB.

**baseline.json** (perbaikan from:0): release menyalin `manifest.json` TANPA TANDA TANGAN dari versi yang dikirim ke
`vdlu/baseline.json` (ia tiba di dalam `.zip` yang di-flash, jadi tidak memerlukan kunci), pada instalasi segar engine menyemai `current.json` darinya (`init_paths`, hanya jika tidak ada) -> 
perangkat lahir "terkini", tanpa auto-update dirinya sendiri dan tanpa re-fetch.

<!-- doc-footer -->

---

> _Dokumentasi ini dibuat dengan Claude (Anthropic) dan dikelola oleh VD171. Koreksi dan perbaikan dipersilakan, lihat [CONTRIBUTING.md](CONTRIBUTING.md)._
