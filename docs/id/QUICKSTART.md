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

> **Languages:** [English](../QUICKSTART.md) · [العربية](../ar/QUICKSTART.md) · [Čeština](../cs/QUICKSTART.md) · [Deutsch](../de/QUICKSTART.md) · [Español](../es/QUICKSTART.md) · [فارسی](../fa/QUICKSTART.md) · [Français](../fr/QUICKSTART.md) · [हिन्दी](../hi/QUICKSTART.md) · Bahasa Indonesia · [Italiano](../it/QUICKSTART.md) · [日本語](../ja/QUICKSTART.md) · [한국어](../ko/QUICKSTART.md) · [Nederlands](../nl/QUICKSTART.md) · [Polski](../pl/QUICKSTART.md) · [Português](../pt/QUICKSTART.md) · [Русский](../ru/QUICKSTART.md) · [Svenska](../sv/QUICKSTART.md) · [ไทย](../th/QUICKSTART.md) · [Türkçe](../tr/QUICKSTART.md) · [Українська](../uk/QUICKSTART.md) · [Tiếng Việt](../vi/QUICKSTART.md) · [中文](../zh/QUICKSTART.md)

---

# Quickstart adopsi VDLU

Sebuah checklist salin-tempel untuk mem-vendor **VDLiveUpdate** ke dalam sebuah modul. VDLU bukan
sebuah modul tersendiri: ia diletakkan ke dalam `<module>/vdlu/` dan dikirim di dalam zip modul Anda.
Untuk rasional lengkap lihat [`INTERFACES.md`](INTERFACES.md) (kontrak jahitan),
[`ENGINE.md`](ENGINE.md), [`PRODUCER.md`](PRODUCER.md) dan [`WEBUI.md`](WEBUI.md).

Ganti `<id>` dengan id kunci penandatanganan Anda, `<abi>` dengan ABI perangkat yang Anda kirim
(`arm64-v8a`, `armeabi-v7a`, `x86_64`, `x86`), dan `<module>` dengan pohon modul Anda.

## Tata letak target

Ini adalah pohon `vdlu/` persis yang dibawa modul setelah adopsi:

```
<module>/
├── module.prop
├── post-fs-data.sh            # trigger pre-zygote: sh "$MODDIR/vdlu/update.sh" boot
├── webroot/
│   └── index.html             # WebUI Anda, mengaitkan panel Updates (langkah 5)
└── vdlu/
    ├── update.sh              # engine (di-vendor byte-demi-byte)
    ├── vdlu-verify            # shim verify ed25519 (sisi-perangkat, tanpa openssl)
    ├── verify/
    │   └── <abi>/ed25519-mini # biner verifier per-ABI
    ├── keyring/
    │   └── <id>.pub           # kunci publik RAW 32-byte (TIDAK PERNAH PEM)
    ├── config.default         # default profile + source + otomatisasi
    └── baseline.json          # benih instalasi (tanpa tanda tangan, tanpa kunci)
```

State yang mutable milik engine (`config`, `current.json`, journal, lock) berada di
Tier-2, `/data/adb/<modid>/vdlu/`, di luar direktori modul, `config.default` menyemainya
pada run pertama.

## 1. Vendor engine

Salin engine, shim verify dan verifier per-ABI ke dalam `<module>/vdlu/`:

```sh
mkdir -p <module>/vdlu/verify
cp engine/update.sh      <module>/vdlu/update.sh
cp engine/vdlu-verify    <module>/vdlu/vdlu-verify
cp -r verify/ed25519-mini/<abi> <module>/vdlu/verify/<abi>      # ed25519-mini per ABI
```

Kirim hanya ABI yang Anda dukung, `customize.sh` dapat memangkas `verify/` ke ABI perangkat
saat instalasi.

## 2. Hasilkan kunci penandatanganan (sekali saja)

```sh
producer/vdlu-keygen <id> ./keys
```

Ini memancarkan `<id>.pem` (privat, jauhkan dari setiap perangkat dan dari setiap push repo),
`<id>.pub` (PEM, hanya sisi-PC) dan `<id>.pub.raw` (RAW 32 byte, untuk keyring perangkat).

## 3. Tanamkan kunci publik mentah

Keyring perangkat menyimpan kunci **RAW 32-byte**, tidak pernah PEM (`ed25519-mini`
tidak dapat membaca PEM):

```sh
mkdir -p <module>/vdlu/keyring
cp ./keys/<id>.pub.raw <module>/vdlu/keyring/<id>.pub
```

Keyring bersifat stabil lintas release (ia hanya berubah pada rotasi kunci): pada sebuah
re-vendor, **verifikasi, jangan timpa** ia.

## 4. Tulis config

Kirim `config.default` di `<module>/vdlu/` (menyemai `config` Tier-2 pada run pertama):

```
auto_on_reboot=1
auto_on_webui_open=1
source=https://<user>.github.io/<repo>/<module>
channel=stable
# feed publik: tanda tangan wajib, downgrade diblokir
profile=hardened
net_policy=any
pubkey_dir=keyring
# apply_busy_file=/data/adb/<modid>/.busy   # OPT-IN: defer APPLY while this path exists (e.g. a running backup)
```

Gunakan `profile=trusted` hanya untuk sumber `file://`/SSH privat (verify best-effort, tetapi
sha256 setiap blob tetap diperiksa). Nilai apa pun selain literal `trusted` diperlakukan
sebagai `hardened` (fail-closed).

## 5. Kaitkan trigger

**Saat reboot** (`auto_on_reboot`): panggil engine pre-zygote dari `post-fs-data.sh`
sehingga file yang di-stage (sebuah `.so`, sebuah overlay `/system`, sebuah `sepolicy.rule`)
ditukar masuk tanpa reboot tambahan:

```sh
# <module>/post-fs-data.sh
MODDIR=${0%/*}
export MODID=<module> MODULE_DIR="$MODDIR" VDLU_DIR=/data/adb/<module>/vdlu
[ -s "$VDLU_DIR/config" ] || { mkdir -p "$VDLU_DIR" && cp "$MODDIR/vdlu/config.default" "$VDLU_DIR/config"; } 2>/dev/null
# auto_on_reboot=0 means "do not look for updates at boot". Files already staged by an update the user asked for are
# always swapped in, or they would wait forever. A failed update waits for the user.
pending=0
grep '"reboot_pending":true' "$VDLU_DIR/journal.json" 2>/dev/null | grep -qv '"state":"ERROR"' && pending=1
if [ "$pending" = 1 ] || grep -q '^auto_on_reboot=1' "$VDLU_DIR/config" 2>/dev/null; then
	sh "$MODDIR/vdlu/update.sh" boot &
	engine=$!
	# Staged files must land before zygote and need no network: wait for them, but never more than 6 s, because every
	# module shares the time the manager allows here. Any other boot may wait for the network, so it is not waited for.
	n=0
	while [ "$pending" = 1 ] && kill -0 "$engine" 2>/dev/null && [ "$n" -lt 60 ]; do sleep 0.1; n=$((n + 1)); done
fi
```

**Saat WebUI dibuka** (`auto_on_webui_open`): kaitkan panel Updates drop-in di
`webroot/index.html` Anda:

```html
<link rel="stylesheet" href="vdlu.css">
<script src="vdlu.js"></script>
<script>
  VDLU.init({
    moduleDir: '/data/adb/modules/' + MODID,
    vdluDir:   '/data/adb/' + MODID + '/vdlu',
    modid:     MODID,
    module:    'YourModule'
  });
  VDLU.onWebUIOpen();                                             // mengevaluasi journal + banner + auto_on_webui_open
  VDLU.mountUpdatesPanel(document.getElementById('b-updates'));  // tab "Updates"
</script>
```

(`vdlu.js` / `vdlu.css` di-vendor dari `webui/`, sebuah terjemahan dapat ditambahkan dengan
`i18n: window.VDLU_I18N_<LANG>`.)

## 6. Tandatangani feed di workflow release Anda

Setiap release, pack pohon modul final dan tandatangani manifest. Simpan kunci privat di mesin
operator, tidak pernah di CI:

```sh
producer/vdlu-pack  <module>  ./out  <module> <versionCode> --channel stable \
                    [--prev ./prev/manifest.json]        # delete[] = path yang hilang sejak prev
producer/vdlu-sign  ./out/manifest.json  ./keys/<id>.pem  <id>
# publikasikan ./out/{manifest.json,blobs/} ke <source>
```

## 7. Kirim baseline

Hasilkan `baseline.json` atas pohon yang dikirim dan tempatkan di `<module>/vdlu/baseline.json`.
Ia menyemai `current.json` pada instalasi segar sehingga perangkat lahir "terkini" (tanpa
re-fetch). Ia adalah **benih lokal yang dipercaya**: tanpa tanda tangan dan tanpa kunci, sehingga CI
dapat membangunnya tanpa pernah menyentuh kunci penandatanganan:

```sh
producer/vdlu-pack  <module>  ./seed  <module> <versionCode>
cp ./seed/manifest.json <module>/vdlu/baseline.json
```

Tidak fatal jika tidak ada (perangkat cukup mulai dari `0` pada pembaruan pertama).

Jika Anda juga menerbitkan `.zip` lite atau per-ABI, tambahkan `vdlu/omit` ke dalamnya berisi path yang tidak disertakan, satu per baris, agar pembaruan lewat feed menjaganya tetap lite. Lihat [`INTERFACES.md`](INTERFACES.md) bagian 3.

## 8. Bersihkan saat pencopotan

Direktori status berada di luar modul, sehingga manajer tidak menghapusnya bersama modul. Tanpa pembersihan, salinan rollback, cache unduhan, dan journal tetap tertinggal di perangkat, dan pemasangan berikutnya akan menganggap journal itu miliknya. Tambahkan ini ke `uninstall.sh`:

```sh
VDLU_DIR=/data/adb/<module>/vdlu
case "${VDLU_DIR:-}" in
  /data/adb/?*/vdlu)
    if [ -d "$VDLU_DIR" ] && [ ! -L "$VDLU_DIR" ]; then
      for _v in "$VDLU_DIR"/* "$VDLU_DIR"/.[!.]* "$VDLU_DIR"/..?*; do
        [ -e "$_v" ] || [ -L "$_v" ] || continue
        [ "${_v##*/}" = config ] || rm -rf "$_v"
      done
    fi ;;
esac
```

`config` menyimpan pilihan pengguna, jadi hanya itu yang tetap ada.

---

Itulah keseluruhan adopsi. `sh -n <module>/vdlu/update.sh` harus lolos, uji producer dan engine
ujung-ke-ujung seperti ditunjukkan di [`PRODUCER.md`](PRODUCER.md) dan README akar sebelum Anda
mengirim.

<!-- doc-footer -->

---

> _Dokumentasi ini dibuat dengan Claude (Anthropic) dan dikelola oleh VD171. Koreksi dan perbaikan dipersilakan, lihat [CONTRIBUTING.md](CONTRIBUTING.md)._
