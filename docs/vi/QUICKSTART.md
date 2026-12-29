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

> **Languages:** [English](../QUICKSTART.md) · [العربية](../ar/QUICKSTART.md) · [Čeština](../cs/QUICKSTART.md) · [Deutsch](../de/QUICKSTART.md) · [Español](../es/QUICKSTART.md) · [فارسی](../fa/QUICKSTART.md) · [Français](../fr/QUICKSTART.md) · [हिन्दी](../hi/QUICKSTART.md) · [Bahasa Indonesia](../id/QUICKSTART.md) · [Italiano](../it/QUICKSTART.md) · [日本語](../ja/QUICKSTART.md) · [한국어](../ko/QUICKSTART.md) · [Nederlands](../nl/QUICKSTART.md) · [Polski](../pl/QUICKSTART.md) · [Português](../pt/QUICKSTART.md) · [Русский](../ru/QUICKSTART.md) · [Svenska](../sv/QUICKSTART.md) · [ไทย](../th/QUICKSTART.md) · [Türkçe](../tr/QUICKSTART.md) · [Українська](../uk/QUICKSTART.md) · Tiếng Việt · [中文](../zh/QUICKSTART.md)

---

# Hướng dẫn nhanh áp dụng VDLU

Một danh sách kiểm sao-chép-dán để vendor **VDLiveUpdate** vào một module. VDLU tự nó không phải một module:
nó được thả vào `<module>/vdlu/` và ship bên trong zip của module bạn. Về lý do đầy đủ, xem
[`INTERFACES.md`](INTERFACES.md) (hợp đồng seam), [`ENGINE.md`](ENGINE.md), [`PRODUCER.md`](PRODUCER.md) và
[`WEBUI.md`](WEBUI.md).

Thay `<id>` bằng id khóa ký của bạn, `<abi>` bằng (các) ABI thiết bị mà bạn ship (`arm64-v8a`,
`armeabi-v7a`, `x86_64`, `x86`), và `<module>` bằng cây module của bạn.

## Layout đích

Đây là cây `vdlu/` chính xác mà module mang theo sau khi áp dụng:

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

Trạng thái thay đổi được của engine (`config`, `current.json`, journal, lock) nằm trong Tier-2,
`/data/adb/<modid>/vdlu/`, bên ngoài module dir, `config.default` gieo nó ở lần chạy đầu tiên.

## 1. Vendor engine

Sao chép engine, verify shim và verifier theo từng ABI vào `<module>/vdlu/`:

```sh
mkdir -p <module>/vdlu/verify
cp engine/update.sh      <module>/vdlu/update.sh
cp engine/vdlu-verify    <module>/vdlu/vdlu-verify
cp -r verify/ed25519-mini/<abi> <module>/vdlu/verify/<abi>      # ed25519-mini per ABI
```

Chỉ ship các ABI bạn hỗ trợ, `customize.sh` có thể cắt tỉa `verify/` xuống còn ABI của thiết bị lúc cài đặt.

## 2. Tạo một khóa ký (một lần)

```sh
producer/vdlu-keygen <id> ./keys
```

Lệnh này phát ra `<id>.pem` (priv, giữ nó khỏi mọi thiết bị và khỏi bất kỳ lần push repo nào), `<id>.pub`
(PEM, chỉ phía PC) và `<id>.pub.raw` (RAW 32 byte, cho keyring của thiết bị).

## 3. Nhúng khóa công khai thô

Keyring của thiết bị giữ khóa **RAW 32 byte**, không bao giờ là PEM (`ed25519-mini` không đọc được một PEM):

```sh
mkdir -p <module>/vdlu/keyring
cp ./keys/<id>.pub.raw <module>/vdlu/keyring/<id>.pub
```

Keyring ổn định qua các release (nó chỉ đổi khi luân chuyển khóa): khi re-vendor, **xác minh, đừng ghi đè** nó.

## 4. Viết config

Ship `config.default` trong `<module>/vdlu/` (gieo `config` ở Tier-2 lúc chạy lần đầu):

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

Chỉ dùng `profile=trusted` cho một nguồn `file://`/SSH riêng tư (verify best-effort, sha256 của mỗi blob vẫn
được kiểm tra). Bất kỳ giá trị nào khác với chữ `trusted` đúng nghĩa đều được xử lý như `hardened`
(fail-closed).

## 5. Đấu nối các trigger

**Lúc reboot** (`auto_on_reboot`): gọi engine pre-zygote từ `post-fs-data.sh` để các tệp đã staging (một
`.so`, một overlay `/system`, một `sepolicy.rule`) hoán đổi vào mà không cần reboot thêm:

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

**Lúc mở WebUI** (`auto_on_webui_open`): đấu nối Updates panel drop-in trong `webroot/index.html` của bạn:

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

(`vdlu.js` / `vdlu.css` được vendor từ `webui/`, có thể thêm một bản dịch với
`i18n: window.VDLU_I18N_<LANG>`.)

## 6. Ký feed trong release workflow của bạn

Mỗi release, đóng gói cây module cuối cùng và ký manifest. Giữ khóa private trên máy người vận hành, không bao
giờ trong CI:

```sh
producer/vdlu-pack  <module>  ./out  <module> <versionCode> --channel stable \
                    [--prev ./prev/manifest.json]        # delete[] = paths gone since prev
producer/vdlu-sign  ./out/manifest.json  ./keys/<id>.pem  <id>
# publish ./out/{manifest.json,blobs/} to <source>
```

## 7. Ship baseline

Tạo `baseline.json` trên cây đã ship và đặt nó tại `<module>/vdlu/baseline.json`. Nó gieo `current.json` trên
một lần cài mới để thiết bị sinh ra "đã cập nhật" (không tải lại). Nó là một **hạt giống tin cậy cục bộ**: chưa
ký và không khóa, nên CI có thể dựng nó mà không bao giờ chạm vào khóa ký:

```sh
producer/vdlu-pack  <module>  ./seed  <module> <versionCode>
cp ./seed/manifest.json <module>/vdlu/baseline.json
```

Nó không nghiêm trọng nếu vắng mặt (thiết bị chỉ bắt đầu từ `0` ở lần cập nhật đầu tiên).

Nếu bạn cũng phát hành một `.zip` lite hoặc theo từng ABI, hãy thêm vào đó `vdlu/omit` với các đường dẫn mà nó bỏ ra, mỗi dòng một đường dẫn, để bản cập nhật qua feed giữ nó ở dạng lite. Xem [`INTERFACES.md`](INTERFACES.md) mục 3.

## 8. Dọn dẹp khi gỡ cài đặt

Thư mục trạng thái nằm ngoài mô-đun, nên trình quản lý không xóa nó cùng với mô-đun. Nếu không dọn dẹp, các bản sao rollback, bộ nhớ đệm tải xuống và journal sẽ ở lại trên thiết bị, và lần cài đặt sau sẽ coi journal đó là của mình. Thêm đoạn này vào `uninstall.sh`:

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

`config` lưu các lựa chọn của người dùng, nên đó là thứ duy nhất được giữ lại.

---

Đó là toàn bộ việc áp dụng. `sh -n <module>/vdlu/update.sh` phải vượt qua, hãy kiểm thử producer và engine
đầu-cuối như trình bày trong [`PRODUCER.md`](PRODUCER.md) và README gốc trước khi bạn ship.

<!-- doc-footer -->

---

> _Tài liệu này được tạo bằng Claude (Anthropic) và được duy trì bởi VD171. Chúng tôi hoan nghênh các chỉnh sửa và cải tiến, xem [CONTRIBUTING.md](CONTRIBUTING.md)._
