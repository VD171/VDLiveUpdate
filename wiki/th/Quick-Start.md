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

# เริ่มต้นอย่างรวดเร็ว

นี่คือเช็กลิสต์การนำเข้าใช้: วิธีฝัง **VDLiveUpdate (VDLU)** เข้าไปในโมดูล
KernelSU / APatch / Magisk VDLU ไม่ใช่โมดูลในตัวมันเอง มันถูกวางไว้ใน
`<module>/vdlu/` และส่งมาภายใน zip ของโมดูลคุณ เพื่อให้โมดูลที่ติดตั้งแล้วสามารถ
อัปเดตตัวเองโดยไม่ต้องแฟลชจากฟีดที่ลงลายเซ็นซึ่งคุณเผยแพร่

ตลอดทั้งหน้า ให้แทนที่ `<id>` ด้วย id คีย์ลงลายเซ็นของคุณ `<abi>` ด้วย
ABI ของอุปกรณ์ที่คุณส่ง (`arm64-v8a`, `armeabi-v7a`, `x86_64`, `x86`) และ `<module>`
ด้วยต้นไม้ไฟล์โมดูลของคุณ

สำหรับเหตุผลเบื้องหลังแต่ละส่วน ดู [[Engine]], [[Producer]], [[WebUI]] และ
[[Security and Trust Model]]

## โครงสร้าง `vdlu/` ในโมดูล

นี่คือต้นไม้ไฟล์ที่แน่ชัดที่โมดูลคุณพกหลังการนำเข้าใช้:

```
<module>/
|-- module.prop
|-- post-fs-data.sh            # pre-zygote trigger: sh "$MODDIR/vdlu/update.sh" boot
|-- webroot/
|   `-- index.html             # your WebUI, wiring the Updates panel (step 5)
`-- vdlu/
    |-- update.sh              # the engine (vendored byte-for-byte)
    |-- vdlu-verify            # ed25519 verify shim (device-side, no openssl)
    |-- verify/
    |   `-- <abi>/ed25519-mini # per-ABI verifier binary
    |-- keyring/
    |   `-- <id>.pub           # RAW 32-byte public key (NEVER the PEM)
    |-- config.default         # profile + source + automation defaults
    `-- baseline.json          # install seed (unsigned, keyless)
```

สถานะที่เปลี่ยนแปลงได้ของเอนจิน (`config`, `current.json`, journal, ล็อก, แคช blob)
อยู่ใน Tier-2 ที่ `/data/adb/<modid>/vdlu/` นอกไดเรกทอรีโมดูล
`config.default` seed `config` ใน Tier-2 นั้นในการรันครั้งแรก ดู [[Engine]] สำหรับ
โครงสร้างสถานะฉบับเต็ม

## 1. ฝังเอนจิน

คัดลอกเอนจิน verify shim และไบนารีตัวตรวจสอบต่อ ABI เข้าไปใน
`<module>/vdlu/`:

```sh
mkdir -p <module>/vdlu/verify
cp engine/update.sh   <module>/vdlu/update.sh
cp engine/vdlu-verify <module>/vdlu/vdlu-verify
cp -r verify/<abi>    <module>/vdlu/verify/<abi>    # ed25519-mini per ABI
```

ส่งเฉพาะ ABI ที่คุณรองรับ `customize.sh` ของคุณสามารถตัด `verify/` ลงเหลือ
ABI ของอุปกรณ์ในเวลาติดตั้ง

## 2. สร้างคีย์ลงลายเซ็น (ครั้งเดียว)

```sh
producer/vdlu-keygen <id> ./keys
```

สิ่งนี้ปล่อยสามไฟล์:

- `<id>.pem`: คีย์ส่วนตัว เก็บมันให้พ้นจากทุกอุปกรณ์และพ้นจากการ push repo ใด ๆ
  หรือ CI secret
- `<id>.pub`: คีย์สาธารณะ PEM ฝั่ง PC เท่านั้น (ใช้โดย `vdlu-sign`)
- `<id>.pub.raw`: คีย์สาธารณะดิบ 32 ไบต์ สำหรับ keyring ของอุปกรณ์

ดู [[Security and Trust Model]] สำหรับเหตุผลที่การแบ่งนี้สำคัญ

## 3. ฝังคีย์สาธารณะดิบ

keyring ของอุปกรณ์เก็บคีย์ **ดิบ 32 ไบต์** ไม่เคยเป็น PEM `ed25519-mini`
อ่าน PEM ไม่ได้ ดังนั้นการคัดลอก PEM มาที่นี่ทำลายการตรวจสอบบนอุปกรณ์:

```sh
mkdir -p <module>/vdlu/keyring
cp ./keys/<id>.pub.raw <module>/vdlu/keyring/<id>.pub
```

keyring เสถียรข้ามรีลีส: มันเปลี่ยนเฉพาะเมื่อมีการหมุนคีย์ เมื่อฝังซ้ำ
**ให้ตรวจสอบมัน อย่าเขียนทับมัน**

## 4. เขียนคอนฟิก

ส่ง `config.default` ใน `<module>/vdlu/` มัน seed `config` ใน Tier-2 ในการรันครั้ง
แรก:

```
auto_on_reboot=1
auto_on_webui_open=1
source=https://<user>.github.io/<repo>/<module>
channel=stable
profile=hardened        # public feed: signature mandatory, downgrade blocked
net_policy=any
pubkey_dir=keyring
```

ใช้ `profile=trusted` เฉพาะสำหรับต้นทาง `file://` ส่วนตัวหรือ SSH (การตรวจสอบเป็น
แบบพยายามอย่างดีที่สุดที่นั่น แต่ sha256 ของทุก blob ก็ยังถูกตรวจสอบ) ค่าใด ๆ ที่ไม่ใช่
`trusted` ตามตัวอักษรจะถูกปฏิบัติเป็น `hardened` แบบ fail-closed ดู
[[Security and Trust Model]] สำหรับความหมายของโปรไฟล์ฉบับเต็ม

## 5. ต่อเชื่อมทริกเกอร์

**เมื่อรีบูต** (`auto_on_reboot`): เรียกเอนจินก่อน zygote จาก
`post-fs-data.sh` เพื่อให้ไฟล์คลาสรีบูตที่จัดเตรียมไว้ (`.so`, overlay ของ `/system`,
`sepolicy.rule`) สลับเข้าโดยไม่มีการรีบูตเพิ่ม:

```sh
# <module>/post-fs-data.sh
MODDIR=${0%/*}
export MODID=<module> MODULE_DIR="$MODDIR" VDLU_DIR=/data/adb/<module>/vdlu
[ -f "$VDLU_DIR/config" ] || { mkdir -p "$VDLU_DIR" && cp "$MODDIR/vdlu/config.default" "$VDLU_DIR/config"; } 2>/dev/null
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

**เมื่อเปิด WebUI** (`auto_on_webui_open`): ต่อเชื่อมแผง Updates แบบ drop-in ใน
`webroot/index.html` ของคุณ:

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
  VDLU.onWebUIOpen();                                            // journal + banner + auto_on_webui_open
  VDLU.mountUpdatesPanel(document.getElementById('b-updates'));  // the "Updates" tab
</script>
```

`vdlu.js` และ `vdlu.css` ถูกฝังจาก `webui/` คำแปลสามารถเพิ่มได้
ด้วย `i18n: window.VDLU_I18N_<LANG>` ดู [[WebUI]] สำหรับสัญญาของแผง

## 6. ลงลายเซ็นฟีดในเวิร์กโฟลว์รีลีสของคุณ

ในแต่ละรีลีส pack ต้นไม้ไฟล์โมดูลสุดท้ายและลงลายเซ็น manifest เก็บคีย์ส่วนตัว
ไว้บนเครื่องผู้ปฏิบัติงาน ไม่เคยใน CI:

```sh
producer/vdlu-pack  <module>  ./out  <module> <versionCode> \
                    --version-name v<versionCode> --channel stable \
                    [--prev ./prev/manifest.json]      # delete[] = paths gone since prev
producer/vdlu-sign  ./out/manifest.json  ./keys/<id>.pem  <id>
# publish ./out/{manifest.json,blobs/} to <source>
```

`vdlu-pack` กำหนดที่อยู่ด้วยเนื้อหาและตัดข้อมูลซ้ำ ดังนั้นการเผยแพร่จึงเป็นแบบเพิ่มทีละส่วน:
blob ที่ไม่เปลี่ยนจะไม่เคยถูกส่งซ้ำ ดู [[Producer]] และ [[Feed Format]]

## 7. ส่ง baseline

สร้าง `baseline.json` ครอบคลุมต้นไม้ไฟล์ที่ส่งมาและวางมันที่
`<module>/vdlu/baseline.json` มัน seed `current.json` เมื่อติดตั้งใหม่ เพื่อให้
อุปกรณ์เกิดมาเป็น "ปัจจุบัน" และไม่ fetch เวอร์ชันที่ส่งมาของตัวเองซ้ำ มันเป็น
**seed ท้องถิ่นที่เชื่อถือได้**: ไม่ลงลายเซ็นและไร้คีย์ เพื่อให้ CI สร้างมันได้โดยไม่เคย
แตะต้องคีย์ลงลายเซ็น:

```sh
producer/vdlu-pack  <module>  ./seed  <module> <versionCode> --version-name v<versionCode>
cp ./seed/manifest.json <module>/vdlu/baseline.json
```

มันไม่ร้ายแรงหากขาดหาย: อุปกรณ์เพียงเริ่มจากเวอร์ชัน `0` ในการ
อัปเดตครั้งแรก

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

นั่นคือการนำเข้าใช้ทั้งหมด ก่อนที่คุณจะส่ง `sh -n <module>/vdlu/update.sh`
ต้องผ่าน และคุณควรทดสอบ producer และเอนจินตั้งแต่ต้นจนจบตามที่แสดงใน
[[Contributing]] และ [[Producer]]
