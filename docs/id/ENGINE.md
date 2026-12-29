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

> **Languages:** [English](../ENGINE.md) · [العربية](../ar/ENGINE.md) · [Čeština](../cs/ENGINE.md) · [Deutsch](../de/ENGINE.md) · [Español](../es/ENGINE.md) · [فارسی](../fa/ENGINE.md) · [Français](../fr/ENGINE.md) · [हिन्दी](../hi/ENGINE.md) · Bahasa Indonesia · [Italiano](../it/ENGINE.md) · [日本語](../ja/ENGINE.md) · [한국어](../ko/ENGINE.md) · [Nederlands](../nl/ENGINE.md) · [Polski](../pl/ENGINE.md) · [Português](../pt/ENGINE.md) · [Русский](../ru/ENGINE.md) · [Svenska](../sv/ENGINE.md) · [ไทย](../th/ENGINE.md) · [Türkçe](../tr/ENGINE.md) · [Українська](../uk/ENGINE.md) · [Tiếng Việt](../vi/ENGINE.md) · [中文](../zh/ENGINE.md)

---

# Engine VDLU (`update.sh`)

Klien pembaruan flashless dan inkremental untuk modul KSU/Magisk. Mengimplementasikan
siklus `DIFF -> FETCH -> APPLY -> COMMIT` sebagai transaksi yang dapat dilanjutkan. Menyesuaikan diri dengan `INTERFACES.md` (hukum
konvergensi).

sh POSIX murni (mksh/busybox/toybox). **RAMPING:** ia hanya bergantung pada toybox (`sha256sum`/`gzip`/`base64`/`date`/`awk`/`sed`/`grep -o`/`find`/`head -c`/`tail -c`/`wc -c`) +
`ed25519-mini` yang tertanam (verify ed25519, **tanpa openssl di perangkat**) + `curl` statis yang **diambil** pada
pembaruan https pertama (WebUI melakukan `fetch()`, menyimpannya di Tier-2, dan `install-tool` memverifikasi
tanda tangan+hash-nya SEBELUM menggunakannya). `file://` tidak membutuhkan curl. Nol ketergantungan pada `jq`.

## Invokasi

```sh
VDLU_DIR=/data/adb/<mod>/vdlu MODULE_DIR=/data/adb/modules/<mod> MODID=<mod> \
  sh $MODULE_DIR/vdlu/update.sh <cmd>
```

`rc 0` = ok, `rc != 0` = error (alasan di stderr). `vdlu-verify` disediakan oleh komponen lain
(tanda tangan di `INTERFACES.md §6`), engine hanya memanggilnya.

| cmd | melakukan |
|---|---|
| `check` | DIFF hanya-baca, mencetak `{"update":bool,"from":N,"to":M,"fetch":K,"reboot":bool}`, tidak mengubah apa pun |
| `run` | siklus LIVE penuh + men-stage REBOOT-hard, menghormati `cancel`, progres di `journal.json` |
| `resume` | melanjutkan transaksi yang tertunda (`target.json`) dari fase saat ini, idempoten, **tidak** men-swap `.so` |
| `boot` | mode pre-zygote: resume **+** men-swap `staged/*.vdlu-new` -> menutup `PENDING_REBOOT`->`DONE`. Tanpa transaksi yang tertunda, ia menjalankan siklus segar dan menerapkan segalanya (termasuk `.so`) dalam satu boot |
| `status` | mencetak `journal.json` (atau `{"state":"idle"}`) |
| `cancel` | membuat `$VDLU_DIR/cancel`, sebuah `run` yang sedang berlangsung berhenti pada titik aman berikutnya |

## Mesin state (journal.json)

```
DIFFING -> PLANNED -> FETCHING -> FETCHED -> APPLYING -> APPLIED_LIVE -> (PENDING_REBOOT | DONE)
```

`DONE` hanya setelah re-hash SEGALANYA cocok. Jika ada REBOOT-hard yang di-stage ⇒ `PENDING_REBOOT` (tidak pernah
`DONE` palsu). `ERROR` pada kegagalan apa pun, tanpa merusak modul (file LIVE yang diterapkan dikembalikan
dari `rollback/<v>/`, tidak ada yang "setengah-diterapkan sambil berbohong tentangnya"). Fase `fetch` juga memiliki jalan keluar benign, **`DEFERRED`**:
unduhan ditunda oleh `net_policy` (jaringan tidak diizinkan), plan/target tetap ada dan dilanjutkan pada
check/boot berikutnya (WebUI menampilkan toast info biru "menunggu jaringan X", bukan error). `.zip` modul yang menunggu
reboot, atau modul yang sibuk, juga berakhir di `DEFERRED`.

## Jaminan ketat

- **FETCH:** diatur oleh `net_policy` (any/wifi/mobile, hanya http/https, `file://` tidak pernah). Jaringan yang tidak diizinkan ⇒
  `DEFERRED` (dapat dilanjutkan), tanpa menghabiskan data. Mengunduh hanya yang hilang ke `<sha>.part` (curl dengan
  `--connect-timeout` + `--speed-time`, tidak pernah menggantung), mendekompresi `gz` (toybox `gunzip`), memeriksa `sha256sum` ==
  manifest, `mv` atomik ke `blobs/<sha>`. Sebuah blob cache+ok dilewati. Ia dapat menyemai blob dari file
  lokal yang tidak berubah (dedup/offline). **3 kegagalan pada blob yang sama = fase dibatalkan tanpa menerapkan apa pun.** Ia
  baru menjadi `FETCHED` ketika SEMUA blob dari plan ada+terverifikasi. Saat penyiapan toolchain ia mencatat
  trust TLS yang diselesaikan (path CA + keterbacaan, ukuran bundle dan jumlah sertifikat) sehingga sebuah
  curl `rc 77` saat boot menjelaskan dirinya sendiri di `boot.log`, ia membedakan store kosong dari yang
  tidak terbaca (kasus konteks-SELinux boot).
- **APPLY** (hanya dari `FETCHED`): `live`/`soft` -> backup ke `rollback/<v>/` -> `.vdlu-tmp` -> `chmod` -> verify ->
  `rename` atomik. `reboot` -> mematerialisasikan ke `staged/<path>.vdlu-new` (TIDAK menyentuh inode live).
  `delete[]` -> backup -> menghapus (file dan link, tidak pernah direktori). Idempoten (sebuah file yang sudah pada hash target dilewati,
  hanya mode-nya yang disetel bila versi itu mengubahnya). Kegagalan mengembalikan apa yang sudah diterapkan, tiap file dengan salin dan rename.
- **COMMIT:** re-hash setiap `live`/`soft`, baru kemudian menulis `current.json`. Dengan file yang di-stage ⇒
  `PENDING_REBOOT`. `boot` melakukan `mv -f staged/....vdlu-new $MODULE_DIR/<path>` (pre-zygote) + memverifikasi ulang +
  `DONE`.
- **cancel:** diperiksa di antara file (titik aman), menghapus `.vdlu-tmp`/`.part` yang berjalan, menghapus `cancel`,
  meninggalkan journal dalam keadaan dapat dilanjutkan (`cancelled:true`, `error:null`).
- **mkdir-lock `$VDLU_DIR/lock.d`** menserialisasi (flock tidak praktis di toybox, pemulihan stale berdasarkan PID). 
  boot-retry SABAR tidak menahan lock selama menunggu (`acquire_lock_try`+release di antara percobaan) maupun
  wakelock, sehingga hemat baterai. Sebuah crash/jaringan/reboot di tengah jalan -> `resume`/`boot` melanjutkan.
- `boot` dimulai oleh post-fs-data, pre-zygote. Bila ada file yang di-stage, hook menunggunya hingga 6 detik, sehingga swap `.so`
  selesai sebelum ada proses yang memetakannya. Bila tidak ada yang di-stage, ia berjalan di latar belakang. Boot-retry yang sabar hanya aktif
  dengan sumber non-file (http) DAN `boot_retry_minutes>0`, dan berjalan di latar belakang.
- **profile=hardened** ⇒ `vdlu-verify` wajib atas manifest SEBELUM digunakan, kegagalan = abort, downgrade diblokir
  (versi monotonik). **trusted** ⇒ verify bersifat best-effort, tetapi hash setiap blob SELALU diperiksa.
  Downgrade juga diblokir di sini: untuk kembali, pasang `.zip` yang lebih lama.
- **allowlist kunci module-update (kedua profiles):** `verify_manifest` menolak, fail-closed, setiap manifest yang `key_id`-nya tidak ada dalam allowlist `key_id` yang dikonfigurasi (lihat INTERFACES §5/§6) SEBELUM pubkey dipilih, sehingga kunci kepercayaan lebih rendah yang hanya berada di keyring (mis. kunci fingerprint-feed) tidak pernah dapat menandatangani pembaruan flashless root. Aman-secara-default saat tidak disetel: keyring kunci tunggal = hanya satu kunci itu, keyring multi-kunci = ditolak sampai `key_id` dipin.
- **Pengecualian jangkar-kepercayaan (VDLU#2):** engine MENGABAIKAN setiap path `vdlu/` dalam sebuah plan yang diambil (`update.sh`, `vdlu-verify`, `verify/*`, `keyring/*`, config). Path-path itu tidak pernah diambil, diterapkan, atau dihapus, bahkan jika sebuah feed bertanda tangan membawanya. Sebuah feed tidak pernah dapat menukar verifier atau kunci penandatanganan di perangkat, jangkar kepercayaan hanya berubah melalui re-flash bertanda tangan penuh, sehingga sebuah kunci penandatanganan tunggal yang bocor tidak dapat mempertahankan root lewat kabel.
- **Busy-defer (opt-in `apply_busy_file`):** dengan `apply_busy_file` disetel (sebuah path absolut yang disentuh modul host selama operasinya sendiri, mis. sebuah backup yang berjalan), APPLY ditunda selama path itu ada, sehingga sebuah pembaruan tidak pernah menukar file modul di tengah operasi. Blob sudah diambil, sehingga trigger berikutnya menerapkan tanpa unduh ulang.
- **`.zip` yang menunggu reboot:** manajer menyimpan `.zip` yang dipasang di `modules_update/<id>` dan menaruhnya menggantikan modul pada boot berikutnya, tanpa membandingkan versi. `run` memeriksanya lebih dulu. Identik dengan modul live (installer langsung mengaktifkannya) ⇒ dihapus, karena kalau tidak ia akan membatalkan pembaruan. Berbeda ⇒ `DEFERRED`, dan pembaruan berlanjut setelah reboot.
- **Kembali ke `.zip` yang lebih lama:** file yang tidak ada, tidak berubah sejak `current.json`, dan tidak tercantum di `vdlu/baseline.json` datang lewat feed dan hilang saat flash, jadi ia diambil lagi. File yang tercantum di baseline telah dihapus oleh installer dan tetap tidak dipasang.
- **Instalasi lite:** `vdlu/omit` mencantumkan apa yang tidak disertakan `.zip` ini, lihat INTERFACES §3.
- **Batas ukuran:** 128 MiB per file (`MAX_FILE_BYTES`) dan 2 MiB per manifest (`MAX_MANIFEST_BYTES`), ditegakkan sebelum dibaca di `update.sh` dan `vdlu-verify` (anti decompression-bomb / anti-OOM).
- Menurun secara anggun: biner hilang / jaringan mati / disk penuh -> error jelas di stderr + `state:ERROR` di
  journal, tanpa merusak modul.

## Parsing JSON tanpa jq

Sebuah flattener gaya gron di `awk` (POSIX murni: `substr`/`index`/`gsub`/`split`/`printf` + lokal yang diteruskan sebagai
parameter) men-tokenisasi manifest karakter-demi-karakter dan memancarkan satu baris `path<TAB>value` per daun skalar
(`files/0/sha256<TAB>ab..`, `version<TAB>6`, `delete/0<TAB>etc/x`). Tangguh terhadap JSON ringkas ATAU pretty-printed.
`sh` mengonsumsinya dengan `grep`/`cut`, plan per-file disusun ulang di `awk` ke-2 menjadi TSV
(`class st mode enc sha size path`), yang menjadi `$VDLU_DIR/plan.tsv`.

## File state (di `$VDLU_DIR`, Tier-2)

| file | peran |
|---|---|
| `config` | key=value (`source`/`profile`/`channel`/`net_policy`/`key_id`/`apply_busy_file`/`boot_retry_*`/…, lihat INTERFACES §5) |
| `current.json` | manifest versi AKTIF (basis diff), tidak ada = belum pernah diperbarui |
| `target.json` | manifest yang dipatok dari transaksi berjalan (keberadaan = transaksi aktif), menjadi `current.json` saat `DONE` |
| `plan.tsv` / `plan.del` | plan + progres per-file (st) / path untuk dihapus |
| `journal.json` | progres untuk WebUI (diregenerasi pada setiap transisi) |
| `blobs/<sha256>` | cache konten asli yang terverifikasi, dikosongkan ketika transaksi `DONE` |
| `rollback/<version>/<path>` | backup file yang ditimpa (undo, menyimpan 3 terakhir) |
| `staged/<path>.vdlu-new` | REBOOT-hard menunggu swap saat boot |
| `lock.d/` | mkdir-lock (flock tidak praktis di toybox, pemulihan stale berdasarkan PID) |
| `prop.kept` | `module.prop` terbitan mana yang diwakili oleh yang terpasang, ketika `vdlu/omit` mempertahankan `updateJson`-nya |
| `tools/<abi>/curl` | curl statis yang diambil (bootstrap ramping), bertahan lintas pembaruan |
| `cancel` | permintaan pembatalan |

<!-- doc-footer -->

---

> _Dokumentasi ini dibuat dengan Claude (Anthropic) dan dikelola oleh VD171. Koreksi dan perbaikan dipersilakan, lihat [CONTRIBUTING.md](CONTRIBUTING.md)._
