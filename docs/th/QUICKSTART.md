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

> **Languages:** [English](../QUICKSTART.md) · [العربية](../ar/QUICKSTART.md) · [Čeština](../cs/QUICKSTART.md) · [Deutsch](../de/QUICKSTART.md) · [Español](../es/QUICKSTART.md) · [فارسی](../fa/QUICKSTART.md) · [Français](../fr/QUICKSTART.md) · [हिन्दी](../hi/QUICKSTART.md) · [Bahasa Indonesia](../id/QUICKSTART.md) · [Italiano](../it/QUICKSTART.md) · [日本語](../ja/QUICKSTART.md) · [한국어](../ko/QUICKSTART.md) · [Nederlands](../nl/QUICKSTART.md) · [Polski](../pl/QUICKSTART.md) · [Português](../pt/QUICKSTART.md) · [Русский](../ru/QUICKSTART.md) · [Svenska](../sv/QUICKSTART.md) · ไทย · [Türkçe](../tr/QUICKSTART.md) · [Українська](../uk/QUICKSTART.md) · [Tiếng Việt](../vi/QUICKSTART.md) · [中文](../zh/QUICKSTART.md)

---

# quickstart การ adopt VDLU

เช็คลิสต์แบบ copy-paste สำหรับการ vendor **VDLiveUpdate** เข้าไปในโมดูล VDLU ไม่ใช่โมดูลในตัวมันเอง:
มันถูกวางลงใน `<module>/vdlu/` และ ship อยู่ใน zip ของโมดูลคุณ สำหรับเหตุผลเต็มรูปแบบดูที่
[`INTERFACES.md`](INTERFACES.md) (สัญญา seam), [`ENGINE.md`](ENGINE.md), [`PRODUCER.md`](PRODUCER.md)
และ [`WEBUI.md`](WEBUI.md)

แทนที่ `<id>` ด้วย id ของคีย์สำหรับเซ็นของคุณ, `<abi>` ด้วย ABI ของอุปกรณ์ที่คุณ ship
(`arm64-v8a`, `armeabi-v7a`, `x86_64`, `x86`), และ `<module>` ด้วยต้นไม้โมดูลของคุณ

## Layout เป้าหมาย

นี่คือต้นไม้ `vdlu/` ที่โมดูลพกไว้หลังการ adopt อย่างแม่นยำ:

```
<module>/
├── module.prop
├── post-fs-data.sh            # pre-zygote trigger: sh "$MODDIR/vdlu/update.sh" boot
├── webroot/
│   └── index.html             # your WebUI, wiring the Updates panel (step 5)
└── vdlu/
    ├── update.sh              # the engine (vendored byte-for-byte)
    ├── vdlu-verify            # ed25519 verify shim (device-side, no openssl)
    ├── verify/
    │   └── <abi>/ed25519-mini # per-ABI verifier binary
    ├── keyring/
    │   └── <id>.pub           # RAW 32-byte public key (NEVER the PEM)
    ├── config.default         # profile + source + automation defaults
    └── baseline.json          # install seed (unsigned, keyless)
```

สถานะที่เปลี่ยนแปลงได้ของ engine (`config`, `current.json`, journal, lock) อยู่ใน Tier-2,
`/data/adb/<modid>/vdlu/`, นอก module dir, `config.default` seed มันในการรันครั้งแรก

## 1. Vendor engine

คัดลอก engine, verify shim และ verifier ต่อ ABI เข้าไปใน `<module>/vdlu/`:

```sh
mkdir -p <module>/vdlu/verify
cp engine/update.sh      <module>/vdlu/update.sh
cp engine/vdlu-verify    <module>/vdlu/vdlu-verify
cp -r verify/ed25519-mini/<abi> <module>/vdlu/verify/<abi>      # ed25519-mini per ABI
```

Ship เฉพาะ ABI ที่คุณรองรับ, `customize.sh` สามารถ prune `verify/` ให้เหลือ ABI ของอุปกรณ์ตอนติดตั้ง

## 2. สร้างคีย์สำหรับเซ็น (ทำครั้งเดียว)

```sh
producer/vdlu-keygen <id> ./keys
```

สิ่งนี้ปล่อย `<id>.pem` (priv, เก็บให้พ้นจากทุกอุปกรณ์และพ้นจากการ push repo ใด ๆ), `<id>.pub`
(PEM, PC-side เท่านั้น) และ `<id>.pub.raw` (RAW 32 ไบต์, สำหรับ keyring ของอุปกรณ์)

## 3. ฝัง raw public key

keyring ของอุปกรณ์ถือคีย์ **RAW 32 ไบต์**, ต้องไม่ใช่ PEM (`ed25519-mini` อ่าน PEM ไม่ได้):

```sh
mkdir -p <module>/vdlu/keyring
cp ./keys/<id>.pub.raw <module>/vdlu/keyring/<id>.pub
```

keyring เสถียรข้ามการ release (มันเปลี่ยนเฉพาะตอน rotate คีย์): ในการ re-vendor,
**verify, อย่าเขียนทับ** มัน

## 4. เขียน config

Ship `config.default` ใน `<module>/vdlu/` (seed `config` ใน Tier-2 ในการรันครั้งแรก):

```
auto_on_reboot=1
auto_on_webui_open=1
source=https://<user>.github.io/<repo>/<module>
channel=stable
# public feed: signature mandatory, downgrade blocked
profile=hardened
net_policy=any
pubkey_dir=keyring
# apply_busy_file=/data/adb/<modid>/.busy   # OPT-IN: defer APPLY while this path exists (e.g. a running backup)
```

ใช้ `profile=trusted` เฉพาะกับ source แบบ `file://`/SSH ที่เป็นส่วนตัว (verify best-effort แต่
sha256 ของทุก blob ยังคงถูกตรวจสอบ) ค่าใด ๆ ที่ไม่ใช่ตัวอักษร `trusted` ล้วนถูกปฏิบัติเป็น
`hardened` (fail-closed)

## 5. เดินสาย trigger

**ตอน reboot** (`auto_on_reboot`): เรียก engine แบบ pre-zygote จาก `post-fs-data.sh` เพื่อให้ไฟล์ที่
stage ไว้ (`.so`, overlay ของ `/system`, `sepolicy.rule`) swap เข้ามาโดยไม่ต้อง reboot เพิ่ม:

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

**ตอนเปิด WebUI** (`auto_on_webui_open`): เดินสาย Updates panel แบบ drop-in ใน `webroot/index.html`
ของคุณ:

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
  VDLU.onWebUIOpen();                                             // evaluates journal + banner + auto_on_webui_open
  VDLU.mountUpdatesPanel(document.getElementById('b-updates'));  // the "Updates" tab
</script>
```

(`vdlu.js` / `vdlu.css` ถูก vendor มาจาก `webui/`, สามารถเพิ่มการแปลได้ด้วย
`i18n: window.VDLU_I18N_<LANG>`)

## 6. เซ็นฟีดใน release workflow ของคุณ

ในแต่ละ release, pack ต้นไม้โมดูลสุดท้ายและเซ็น manifest เก็บคีย์ private ไว้บนเครื่อง operator,
ห้ามเก็บไว้ใน CI เด็ดขาด:

```sh
producer/vdlu-pack  <module>  ./out  <module> <versionCode> --channel stable \
                    [--prev ./prev/manifest.json]        # delete[] = paths gone since prev
producer/vdlu-sign  ./out/manifest.json  ./keys/<id>.pem  <id>
# publish ./out/{manifest.json,blobs/} to <source>
```

## 7. Ship baseline

สร้าง `baseline.json` เหนือต้นไม้ที่ ship และวางไว้ที่ `<module>/vdlu/baseline.json` มัน seed
`current.json` ในการติดตั้งใหม่เพื่อให้อุปกรณ์เกิดมา "current" (ไม่มีการ re-fetch) มันเป็น **seed ที่
เชื่อถือได้แบบ local**: ไม่มีลายเซ็นและไม่มีคีย์, ดังนั้น CI จึงสร้างมันได้โดยไม่เคยแตะคีย์สำหรับเซ็น:

```sh
producer/vdlu-pack  <module>  ./seed  <module> <versionCode>
cp ./seed/manifest.json <module>/vdlu/baseline.json
```

มันไม่ fatal หากขาดหาย (อุปกรณ์แค่เริ่มจาก `0` ในการอัปเดตครั้งแรก)

หากคุณเผยแพร่ `.zip` แบบ lite หรือแบบแยกตาม ABI ด้วย ให้เพิ่ม `vdlu/omit` ลงไปพร้อม path ที่ไม่ได้รวมไว้ บรรทัดละหนึ่งรายการ เพื่อให้การอัปเดตผ่านฟีดยังคงความเป็น lite ดู [`INTERFACES.md`](INTERFACES.md) ส่วนที่ 3

## 8. ล้างข้อมูลเมื่อถอนการติดตั้ง

ไดเรกทอรีสถานะอยู่นอกโมดูล ตัวจัดการจึงไม่ลบไปพร้อมกับโมดูล หากไม่ล้าง สำเนา rollback แคชการดาวน์โหลด และ journal จะค้างอยู่ในอุปกรณ์ และการติดตั้งครั้งถัดไปจะถือว่า journal นั้นเป็นของตัวเอง เพิ่มส่วนนี้ลงใน `uninstall.sh`:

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

`config` เก็บตัวเลือกของผู้ใช้ จึงเป็นสิ่งเดียวที่คงอยู่

---

นั่นคือการ adopt ทั้งหมด `sh -n <module>/vdlu/update.sh` ต้องผ่าน, ทดสอบ producer และ engine
แบบ end-to-end ตามที่แสดงใน [`PRODUCER.md`](PRODUCER.md) และ README ของรากก่อนที่คุณจะ ship

<!-- doc-footer -->

---

> _เอกสารนี้สร้างขึ้นด้วย Claude (Anthropic) และดูแลโดย VD171 ยินดีรับการแก้ไขและการปรับปรุง ดู [CONTRIBUTING.md](CONTRIBUTING.md)_
