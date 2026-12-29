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

# Security and Trust Model

VDLU memperbarui modul di tempat, melalui jaringan, sebagai root. Itu kekuatan besar yang diarahkan pada file yang berasal dari sebuah feed, jadi seluruh engine dibangun di atas satu asumsi tunggal:

> **Setiap field dalam manifest adalah input yang bermusuhan.**

Sebuah feed dapat diracuni di sumbernya, atau di-swap dan dikacaukan dalam transit oleh MITM. Ketika itu terjadi manifest tetap tiba terlihat seperti manifest: ia membawa path file, string `sha256`, daftar `delete[]`, mode, class dan flag encoding. VDLU memperlakukan tidak satu pun dari itu sebagai tepercaya. Ia memvalidasi seluruh plan sebelum ia mengunduh satu byte pun, dan ia tidak pernah membiarkan nilai manifest mencapai shell.

Halaman ini adalah cerita trust lengkap. Lihat [[Feed Format]] untuk skema manifest yang divalidasinya, dan [[Engine]] untuk di mana pemeriksaan ini duduk dalam transaksi DIFF -> FETCH -> APPLY -> COMMIT.

---

## Versi yang didukung

Perbaikan keamanan mendarat di `ENGINE_VERSION` terbaru. Sebuah manifest yang ditandatangani
mendeklarasikan engine minimum yang dibutuhkannya via `engine_min`, dan engine di perangkat menolak
sebuah manifest yang meminta lebih dari yang diimplementasikannya. Engine ter-vendor yang lebih lama
diharapkan untuk **re-vendor** guna mengambil sebuah perbaikan, bukan di-back-patch di tempat.

| ENGINE_VERSION | status |
|---|---|
| 16 (saat ini) | didukung: perangkat tanpa `curl` mengunduh lewat `wget` milik busybox, dan tanpa jaringan hal itu diberitahukan |
| 15 | digantikan: tanpa ruang untuk salinan cadangan tidak ada yang ditukar, rollback hanya menghapus yang dibuat oleh pembaruan itu sendiri, dan `.zip` yang masih diekstrak tidak disentuh |
| 14 | digantikan: file yang dibawa versi lebih baru dipasang lagi setelah kembali ke `.zip` yang lebih lama, `.zip` yang menunggu reboot dihormati dan yang sudah live tidak dapat membatalkan pembaruan, disk penuh atau listrik padam tidak menghilangkan pembaruan yang tertunda maupun meninggalkan file terpotong, `delete[]` tidak pernah menghapus direktori, dan instalasi lite tetap lite (`vdlu/omit`) |
| 13 | digantikan: setiap `run`/`resume` berakhir pada status akhir jurnal (`ERROR` beserta alasannya, `DONE`, atau `DEFERRED`), permintaan pembatalan kedaluwarsa bersama transaksinya sendiri, dan perlindungan versi sama serta downgrade tetap berlaku tanpa `current.json` |
| 12 | digantikan: `run` atau `boot` yang tidak punya apa pun untuk diterapkan tidak lagi meninggalkan jurnal di `DIFFING`, dan lock yang sedang diambil proses lain tidak pernah dianggap usang |
| 11 | digantikan: sebuah feed yang `version`-nya sama dengan `versionCode` yang terpasang tidak pernah diterapkan ulang di atas pohon live (`validate_meta` mengembalikan terkini, untuk kedua profile trusted dan hardened), sehingga feed berversi sama tidak dapat me-rehash dan menimpa perubahan di perangkat, rilis bersifat tidak dapat diubah dan selalu menaikkan versionCode, sehingga feed berversi sama tidak pernah merupakan pembaruan maju yang sah |
| 10 | digantikan: `clear_stale_journal` kini juga berjalan di awal run/resume (bukan hanya saat boot), sehingga modul yang di-reflash ke `versionCode` lebih tinggi tidak melanjutkan plan downgrade usang sebelum reboot (menutup jendela revert mendahului feed sebelum reboot) |
| 9 | digantikan: verba `check` selalu mengembalikan JSON yang dapat diparse (`busy`/`offline`/`check_failed`, tidak pernah respons kosong) dan membatasi waktu fetch manifest, sehingga WebUI tetap responsif selama check bersamaan |
| 8 | digantikan: reduksi plan sadar-ABI (membuang paths ABI lain sehingga install yang dipangkas per-ABI berhenti mengunduh ulang pohon universal-full, reduksi murni setelah `validate_plan`, fail-safe ketika ABI perangkat tidak terdeteksi) |
| 7 | digantikan: jangan pernah merevert modul yang lebih maju dari feed (`versionCode` terpasang live menjadi lantai versi "from"), self-heal saat boot untuk plan downgrade usang |
| 6 | digantikan: self-heal saat boot untuk journal usang dengan `target <= 0` (baseline 0 dari stub yang dihapus tidak lagi memicu UI atau aksi boot apa pun) |
| 5 | digantikan: pengecualian jangkar-kepercayaan sisi-engine (dir `vdlu/` diabaikan bahkan jika sebuah feed membawanya), batas 128 MiB per-file / 2 MiB manifest |
| 4 | digantikan: allowlist `key_id`, penolakan path dot-segment/trailing-slash, batas ukuran, lock saat check |
| <= 3 | tidak didukung: re-vendor engine saat ini |

Setiap perubahan pada logika verifikasi atau apply engine menaikkan `ENGINE_VERSION`.

---

## Ide inti: fail-closed, sebelum apa pun terjadi

`validate_plan()` berjalan di dalam fase `check`/diff, **sebelum** fetch apa pun dan **sebelum** apply apa pun. Ia menelusuri setiap entri dalam tree file yang direncanakan dan setiap entri dalam `delete[]`, dan jika satu entri tunggal mana pun cacat ia **menolak seluruh manifest** dan transaksi tidak pernah dimulai. Tidak ada penerimaan parsial, tidak ada "lewati yang buruk dan terapkan sisanya". Satu field buruk meracuni batch, dengan sengaja.

Sebuah manifest diterima hanya jika **semua** hal ini berlaku untuk **setiap** entri:

| Field | Aturan | Mengapa |
|---|---|---|
| `path` | tidak absolut, tanpa komponen `..`, tanpa komponen `.`, tanpa `./` di awal, tanpa `/./` tertanam, tanpa slash di akhir, tanpa karakter kontrol (tab / newline) | sebuah path harus tetap di dalam `MODULE_DIR`, path absolut atau `..` berarti write-anywhere |
| `sha256` | cocok `^[0-9a-f]{64}$` persis | sha non-hex jika tidak akan diinterpolasi ke dalam path shell, ia adalah content address, jadi ia harus digest hex murni dan tidak lebih |
| `mode` | oktal saja (`[0-7]`) | string mode menjadi argumen `chmod` |
| `size` | digit saja, dan `<=` plafon ukuran engine | membatasi download dan dekompresi |
| `class` | persis `live`, `soft` atau `reboot` | class memutuskan apakah file diterapkan live atau di-stage untuk reboot |
| `enc` | persis `raw` atau `gz` | encoding memutuskan apakah blob di-gunzip |
| entri `delete[]` | aturan path yang sama seperti di atas | entri `delete[]` menggerakkan sebuah penghapusan, `..` yang tidak diperiksa akan menjadi `rm` di luar tree |

Karena ini berjalan lebih dulu, manifest yang diracuni tidak pernah dapat menulis di luar modul, tidak pernah menghapus di luar modul, dan tidak pernah menyuntikkan token non-hex ke dalam command line.

### Nilai manifest tidak pernah menyentuh shell

Paruh kedua aturan: bahkan setelah sebuah nilai lolos validasi, ia tidak pernah diinterpolasi ke dalam `sh`, dan tidak pernah diumpankan ke `awk system()`. Perintah check sengaja ditulis ulang agar tidak mengandung panggilan `system()`. Content addressing melakukan sisa pekerjaan: sebuah blob diambil berdasarkan `sha256`-nya, ditulis ke path cache yang dinamai oleh `sha256` yang sama itu, dan byte yang diunduh di-re-hash dan dibandingkan sebelum apa pun diterapkan. Sebuah nilai yang bukan digest 64-hex bersih tidak pernah sampai sejauh itu, karena `validate_plan()` sudah menolaknya.

### Garis pertahanan kedua pada saat apply

`validate_plan()` memblokir `..` secara **leksikal**, tetapi symlink yang sudah ada di dalam tree masih bisa mengalihkan penulisan. Jadi pada saat apply `contained()` me-resolve path target nyata dan memastikan ia duduk di bawah base modul, fail-closed ketika ia tidak dapat me-resolve. Penulisan bersifat atomik (tulis ke nama temp, lalu `rename` di atas target) dan setiap penimpaan dibackup ke `rollback/` terlebih dahulu. Backup yang gagal membatalkan apply alih-alih menimpa tanpa jaring pengaman.

---

## Kedua profil

VDLU berjalan dalam salah satu dari dua profil trust, diatur oleh `profile=` dalam config.

### `hardened` (default publik)

- **Signature wajib.** Manifest harus membawa signature ed25519 yang valid dari sebuah key dalam keyring di perangkat, atau transaksi dibatalkan.
- **Downgrade diblokir.** Sebuah manifest yang `version`-nya lebih rendah dari versi yang terpasang ditolak. Penyerang tidak dapat memutar Anda kembali ke build yang diketahui-rentan.
- Ini adalah profil untuk modul apa pun yang didistribusikan ke publik melalui `https://`.

### `trusted` (privat, sumber SSH-staged)

- Verifikasi signature bersifat **best-effort**: sumbernya adalah feed `file://` privat atau SSH-staged yang Anda kontrol, jadi signature yang hilang atau tak terverifikasi tidak memaksa-batalkan.
- **Tetapi `sha256` setiap blob tetap diperiksa, selalu.** `trusted` melonggarkan *siapa yang menandatangani manifest*, tidak pernah *apakah byte cocok dengan plan*. Integritas konten tidak dapat ditawar dalam kedua profil.

---

## Fail-closed melalui inversi

Ini adalah bagian yang halus, dan ia adalah bagian yang paling sering salah dilakukan sebagian besar sistem.

`trusted` adalah **satu-satunya** string yang memilih verifikasi yang dilonggarkan. Engine tidak menguji "apakah ini `hardened`?" Ia menguji "apakah ini **bukan** `trusted`?":

```sh
prof=$(cfg profile hardened | tr -d '[:space:]')
...
if [ "$prof" != trusted ]; then
    # signature mandatory
fi
```

Jadi **apa pun** selain literal `trusted` di-resolve ke perilaku hardened:

- baris hilang sepenuhnya -> hardened
- salah ketik seperti `hardend` -> hardened
- `trusted ` dengan spasi di akhir, atau `\r` dari CRLF -> hardened
- `Trusted` dengan huruf besar yang salah -> hardened
- nilai yang dikacaukan MITM -> hardened

Versi lebih awal men-default sebuah baris yang *hilang* ke hardened, yang masih meninggalkan *nilai* yang rusak jatuh ke jalur open. Itu adalah fail-open: string profil yang dikacaukan dapat diam-diam menerima manifest tak-bertanda-tangan, dan manifest tak-bertanda-tangan berarti sebuah `.so` yang dipasok penyerang di-swap masuk di bawah MITM, yang itu adalah remote code execution tingkat root. Inversi menutupnya. Satu-satunya cara mendapatkan verifikasi yang dilonggarkan adalah mengeja `trusted` persis, dan bahkan saat itu hash blob diperiksa. Engine tidak pernah satu salah-ketik dari menerima kode tak-bertanda-tangan. (`tr -d` membersihkan whitespace liar sehingga `trusted` yang sah dengan spasi yang berantakan tidak keliru ditolak, tanpa membuka kembali lubangnya.)

**Pengujian ini load-bearing. Ia harus tetap `!= trusted` dan tidak pernah menjadi `== hardened`.**

---

## Manifest terikat ke modul

Satu release key menandatangani banyak modul. Jadi sebuah manifest yang ditandatangani secara valid, untuk modul *lain*, pada prinsipnya dapat disajikan ke yang ini (misconfiguration feed, source swap, atau redirect MITM) dan signature-nya akan lolos.

VDLU menutup ini dengan sebuah bind: field `module` yang ditandatangani di dalam manifest harus sama dengan `MODID` instalasi ini, atau manifest ditolak sebagai feed lintas-modul. Karena `module` ada di dalam bentuk kanonik yang ditandatangani, penyerang tidak dapat mengubahnya tanpa merusak signature. Sebuah feed yang ditandatangani valid untuk modul B sama sekali tidak dapat diterapkan ke modul A.

---

## Verifier di perangkat yang ramping

Verifikasi di perangkat memakai **ed25519-mini**, pemeriksa verify-only mungil yang dibangun di atas TweetNaCl (public domain). **Tidak ada `openssl` di perangkat.**

- Entri keyring adalah **raw 32-byte public key**, disimpan sebagai `keyring/<key_id>.pub`. (PEM public key adalah artifact sisi PC saja. Menyalin PEM ke keyring perangkat merusak verifikasi, karena verifier mengharapkan tepat 32 raw byte.)
- `vdlu-verify <manifest.json> <keyring_dir>` merekonstruksi bentuk kanonik (teks manifest dengan field `sig` dihilangkan, compact, key terurut), meng-hash-nya ke message hex 64-karakter yang dicakup signature, mendekode signature base64, memeriksa ia 64 byte, dan menanyakan `ed25519-mini <pub32> <msg> <sig64>` untuk sebuah verdict. rc 0 = valid, selain itu = tolak.
- Ada satu biner per ABI (arm64-v8a, armeabi-v7a, x86, x86_64), yang hanya di-link ke bionic, dengan sebuah `PROVENANCE.json` yang memaku source TweetNaCl persis, hash wrapper dan build flag, sehingga hal yang berjalan sebagai root dapat diaudit.
- `key_id` dari manifest itu sendiri disanitasi (tanpa `/`, tanpa `..`, tanpa quote) sebelum ia dipakai untuk memilih file keyring, sehingga ia tidak dapat melarikan diri dari direktori keyring.

### Keyring bersifat flash-only, verify-not-copy, stabil

Keyring dikirim di dalam modul pada saat flash dan tidak ditulis ulang oleh engine update. Pada re-vendor aturannya adalah **verify, jangan copy**: keyring berubah hanya pada rotasi key yang disengaja, tidak pernah sebagai efek samping dari sebuah update.

### Rotasi key tidak mem-brick instalasi lama

Ketika sebuah signing key dirotasi, keyring mengirim **baik raw public key saat ini maupun yang sebelumnya**. Verifier memilih file key berdasarkan `key_id` manifest, jadi feed yang masih ditandatangani oleh key lama terverifikasi terhadap pubkey lama, dan feed yang ditandatangani oleh key baru terverifikasi terhadap yang baru. Perangkat yang belum update melewati rotasi tetap berjalan. Tidak ada yang terdampar.

---

## Allowlist `key_id` update-modul

Rotasi key sudah berarti keyring secara sah bisa memuat lebih dari satu key, dan sebuah modul bisa memuat lebih dari satu karena alasan kedua: ia bisa mengirim sebuah key berkepercayaan-lebih-rendah yang menandatangani feed yang *berbeda*. Feed fingerprint persis kasus itu. Sebuah modul bisa membawa key sempit yang satu-satunya tugasnya menandatangani feed fingerprint, duduk di keyring yang sama tepat di samping release key yang menandatangani modul itu sendiri.

Itu memunculkan pertanyaan yang tidak dijawab oleh cerita rotasi saja: begitu dua key hidup di keyring, *yang mana* dari keduanya yang boleh menandatangani sebuah **update modul**? Update modul adalah hal paling kuat yang bisa diminta sebuah manifest, karena ia menulis ulang file yang dijalankan perangkat sebagai root. Verifier dulu memilih pubkey yang disebut oleh `key_id` manifest dan menerima key apa pun yang kebetulan ada di keyring. Jadi key berkepercayaan-lebih-rendah milik feed fingerprint, jika bocor, bisa menandatangani manifest update modul dan perangkat akan menghormatinya. Itu adalah bypass trust-root: sebuah key yang dimaksudkan untuk satu tugas sempit bisa menggerakkan update root penuh tanpa flash.

Perbaikannya mengunci `key_id` update-modul yang diterima ke sebuah **allowlist** fail-closed, diperiksa **sebelum** pubkey pernah dipilih. Key config-nya adalah `key_id`, dan engine me-resolve-nya seperti ini:

- **Keyring satu-key otomatis mengunci satu key itu.** Kasus umum sama sekali tidak butuh config: jika keyring memuat tepat satu key, key itu *adalah* allowlist-nya, dan tidak ada yang lain yang bisa menandatangani update modul.
- **Keyring banyak-key wajib menyetel `key_id`.** Saat sebuah key kedua muncul, engine menolak menebak. Ia fail-closed dengan "multiple keys in keyring; config must pin key_id" sampai config menyebut key (atau key-key, dipisah koma selama jendela rotasi) yang boleh menandatangani update modul.

Karena pemeriksaan berjalan sebelum pemilihan pubkey, sebuah manifest yang menyebut key yang ada tetapi tidak di-allowlist ditolak tanpa verifier pernah memuat key itu. Himpunan yang di-resolve dicerminkan ke `vdlu-verify` melalui `VDLU_KEYID_ALLOW`, sehingga checker ramping di perangkat menegakkan pin yang sama dan keduanya tidak bisa berbeda. Ini berlaku di **kedua** profil: `hardened` dan `trusted` sama-sama berkonsultasi dengan allowlist, karena allowlist memutuskan *key mana* yang merupakan root update-modul yang valid, bukan *apakah* sebuah signature diperlukan.

Feed fingerprint mempertahankan trust root ter-pin-nya sendiri yang terpisah, `FEED_KEY_ID`. Ia adalah root berbeda dengan tugas berbeda, tidak pernah terjangkau melalui jalur update-modul di atas, sehingga mengunci allowlist update-modul tidak menyentuhnya dan key feed yang bocor tetap tidak bisa menandatangani update modul. Perubahan ini menaikkan `ENGINE_VERSION` ke 4.

---

## Pengecualian jangkar-kepercayaan sisi-engine

Allowlist di atas memutuskan *key mana* yang boleh menandatangani sebuah update modul. Sebuah perubahan kemudian (`ENGINE_VERSION` 5) menutup risiko di sebelahnya dari sisi lain: apa yang bahkan boleh disentuh oleh sebuah feed yang ditandatangani valid. Sebuah feed yang dipublikasikan membawa seluruh tree modul, dan tree itu mencakup direktori `vdlu/` milik modul itu sendiri: engine, shim `vdlu-verify`, biner `verify/`, keyring dan config. Itulah trust anchor. Jika sebuah update dapat menulis ulangnya, sebuah signing key tunggal yang bocor dapat mengirim verifier baru atau keyring baru dan mempertahankan root tanpa batas.

Jadi engine **mengabaikan** setiap path `vdlu/` dalam sebuah plan yang diambil. Ia tidak pernah mengambil, menerapkan, atau menghapusnya, bahkan ketika manifest mendaftarkannya, dan ia juga tidak menolak manifest: sisa modul tetap diperbarui secara normal, dan hanya path `vdlu/` yang secara diam-diam dibuang. Trust anchor dapat berubah **hanya** melalui re-flash bertanda tangan penuh atas zip modul, tidak pernah lewat kabel. Ini melengkapi eksklusi sisi-producer di `vdlu-pack` (yang menjauhkan path-path itu dari feed sejak awal) dengan penjaga kedua yang independen di perangkat. Perubahan yang sama juga menurunkan plafon hardening menjadi **128 MiB per file** dan **2 MiB per manifest**. Dilaporkan oleh Solomag (VD-Modules#1).

---

## Apa yang ditutup tools-manifest

Bootstrap fetch yang ramping mengunduh `curl` statis pada penggunaan pertama untuk modul yang tidak mengirim `curl`-nya sendiri. Karena biner itu berjalan sebagai root, signature manifest-nya sendiri (ed25519-mini) dan hash-nya **wajib dalam profil apa pun**, termasuk `trusted`, sebelum ia pernah dipasang atau dieksekusi. Webview hanyalah transport. Trust datang dari pemeriksaan signature dan hash di perangkat, tidak pernah dari fakta bahwa sebuah download berhasil.

---

## Apa yang TIDAK DAPAT dilakukan penyerang

Bahkan dengan memiliki feed, atau duduk di kabel sebagai MITM penuh, penyerang tidak dapat:

- **Menulis di luar modul.** Path absolut, `..`, `.`, karakter kontrol dan slash di akhir semuanya ditolak sebelum apply apa pun, dan pengalihan symlink tertangkap lagi pada saat apply.
- **Menghapus di luar modul.** Entri `delete[]` lolos validasi path yang sama.
- **Menyuntikkan perintah.** Tidak ada nilai manifest yang diinterpolasi ke dalam shell atau `awk system()`. `sha256` harus 64-hex murni atau seluruh manifest ditolak.
- **Mengirim kode tak-bertanda-tangan ke instalasi publik.** `hardened` membuat signature wajib, dan profil fail-closed melalui inversi, jadi tidak ada salah ketik atau nilai yang dikacaukan yang men-downgrade itu.
- **Menandatangani update modul dengan key berkepercayaan-lebih-rendah.** `key_id` update-modul dikunci ke allowlist fail-closed, diperiksa sebelum pubkey dipilih, sehingga key feed fingerprint yang bocor yang berbagi keyring tidak bisa menandatangani update root penuh.
- **Menyajikan feed yang ditandatangani milik modul lain di sini.** Field `module` yang ditandatangani harus sama dengan `MODID` ini.
- **Memutar Anda kembali.** Downgrade diblokir di semua profil.
- **Merusak sebuah blob tanpa terdeteksi.** Setiap blob yang diunduh di-re-hash terhadap `sha256` manifest dalam kedua profil. Ketidakcocokan setelah tiga percobaan membatalkan fase tanpa apa pun yang diterapkan.
- **Men-swap masuk fetcher root palsu.** `curl` yang di-bootstrap diperiksa signature dan hash-nya sebelum ia dipasang atau dijalankan, dalam setiap profil.
- **Setengah-menerapkan update yang rusak.** Transaksi hanya mencapai `DONE` ketika re-hash atas segalanya cocok. Apply yang gagal di-rollback alih-alih menimpa tanpa backup.

---

Lihat juga: [[Feed Format]] untuk skema manifest, [[Engine]] untuk transaksi tempat pemeriksaan ini hidup, dan [[Architecture]] untuk gambaran besar.
