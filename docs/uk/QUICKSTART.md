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

> **Languages:** [English](../QUICKSTART.md) · [العربية](../ar/QUICKSTART.md) · [Čeština](../cs/QUICKSTART.md) · [Deutsch](../de/QUICKSTART.md) · [Español](../es/QUICKSTART.md) · [فارسی](../fa/QUICKSTART.md) · [Français](../fr/QUICKSTART.md) · [हिन्दी](../hi/QUICKSTART.md) · [Bahasa Indonesia](../id/QUICKSTART.md) · [Italiano](../it/QUICKSTART.md) · [日本語](../ja/QUICKSTART.md) · [한국어](../ko/QUICKSTART.md) · [Nederlands](../nl/QUICKSTART.md) · [Polski](../pl/QUICKSTART.md) · [Português](../pt/QUICKSTART.md) · [Русский](../ru/QUICKSTART.md) · [Svenska](../sv/QUICKSTART.md) · [ไทย](../th/QUICKSTART.md) · [Türkçe](../tr/QUICKSTART.md) · Українська · [Tiếng Việt](../vi/QUICKSTART.md) · [中文](../zh/QUICKSTART.md)

---

# Швидкий старт із впровадження VDLU

Чек-лист для копіювання-вставляння задля вендоризації **VDLiveUpdate** у модуль. VDLU не є модулем сам по
собі: його кладуть у `<module>/vdlu/` і він постачається всередині zip вашого модуля. Щодо повного обґрунтування
див. [`INTERFACES.md`](INTERFACES.md) (seam-контракт), [`ENGINE.md`](ENGINE.md), [`PRODUCER.md`](PRODUCER.md)
та [`WEBUI.md`](WEBUI.md).

Замініть `<id>` на id вашого ключа підпису, `<abi>` на ABI пристрою, які ви постачаєте (`arm64-v8a`,
`armeabi-v7a`, `x86_64`, `x86`), а `<module>` на дерево вашого модуля.

## Цільовий layout

Це точне дерево `vdlu/`, яке модуль несе після впровадження:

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

Змінний стан engine (`config`, `current.json`, journal, lock) живе в Tier-2, `/data/adb/<modid>/vdlu/`, поза
module dir, `config.default` засіває його на першому запуску.

## 1. Вендоризуйте engine

Скопіюйте engine, verify shim і verifier на кожен ABI у `<module>/vdlu/`:

```sh
mkdir -p <module>/vdlu/verify
cp engine/update.sh      <module>/vdlu/update.sh
cp engine/vdlu-verify    <module>/vdlu/vdlu-verify
cp -r verify/ed25519-mini/<abi> <module>/vdlu/verify/<abi>      # ed25519-mini per ABI
```

Постачайте лише ABI, які ви підтримуєте, `customize.sh` може обрізати `verify/` до ABI пристрою під час установки.

## 2. Згенеруйте ключ підпису (одноразово)

```sh
producer/vdlu-keygen <id> ./keys
```

Це видає `<id>.pem` (приватний ключ, тримайте його подалі від кожного пристрою й від будь-якого push-у repo), `<id>.pub`
(PEM, лише PC-side) і `<id>.pub.raw` (RAW 32 байти, для keyring пристрою).

## 3. Вбудуйте сирий публічний ключ

Keyring пристрою тримає **RAW 32-байтовий** ключ, ніколи PEM (`ed25519-mini` не може прочитати PEM):

```sh
mkdir -p <module>/vdlu/keyring
cp ./keys/<id>.pub.raw <module>/vdlu/keyring/<id>.pub
```

Keyring стабільний між релізами (він змінюється лише при ротації ключа): під час повторної вендоризації
**перевіряйте, не перезаписуйте** його.

## 4. Напишіть config

Постачайте `config.default` у `<module>/vdlu/` (засіває Tier-2 `config` на першому запуску):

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

Використовуйте `profile=trusted` лише для приватного `file://`/SSH-джерела (verify best-effort, sha256 кожного
блоба все одно перевіряється). Будь-яке значення, окрім буквального `trusted`, трактується як `hardened`
(fail-closed).

## 5. Підключіть тригери

**На reboot** (`auto_on_reboot`): викликайте engine pre-zygote з `post-fs-data.sh`, щоб застейджені файли
(`.so`, overlay `/system`, `sepolicy.rule`) обмінялися без зайвого reboot:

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

**На відкриття WebUI** (`auto_on_webui_open`): підключіть drop-in Updates panel у вашому `webroot/index.html`:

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

(`vdlu.js` / `vdlu.css` вендоризуються з `webui/`, переклад можна додати через
`i18n: window.VDLU_I18N_<LANG>`.)

## 6. Підпишіть стрічку у вашому release-workflow

У кожному релізі запакуйте фінальне дерево модуля й підпишіть маніфест. Тримайте приватний ключ на машині
оператора, ніколи в CI:

```sh
producer/vdlu-pack  <module>  ./out  <module> <versionCode> --channel stable \
                    [--prev ./prev/manifest.json]        # delete[] = paths gone since prev
producer/vdlu-sign  ./out/manifest.json  ./keys/<id>.pem  <id>
# publish ./out/{manifest.json,blobs/} to <source>
```

## 7. Постачайте baseline

Згенеруйте `baseline.json` над деревом, що постачається, і розмістіть його за `<module>/vdlu/baseline.json`. Воно
засіває `current.json` на свіжій установці, тож пристрій народжується "актуальним" (без re-fetch). Це
**локальне довірене насіння**: непідписане й без ключа, тож CI може збудувати його, жодного разу не торкнувшись
ключа підпису:

```sh
producer/vdlu-pack  <module>  ./seed  <module> <versionCode>
cp ./seed/manifest.json <module>/vdlu/baseline.json
```

Його відсутність не фатальна (пристрій просто стартує з `0` на першому оновленні).

Якщо ви також публікуєте lite-`.zip` або `.zip` для одного ABI, додайте до нього `vdlu/omit` зі шляхами, яких у ньому немає, по одному на рядок, щоб оновлення через стрічку залишало його lite. Див. [`INTERFACES.md`](INTERFACES.md), розділ 3.

## 8. Очищення під час видалення

Каталог стану розташований поза модулем, тому менеджер не видаляє його разом із модулем. Без очищення копії rollback, кеш завантажень і journal залишаються на пристрої, а наступне встановлення сприйняло б цей journal як власний. Додайте це до `uninstall.sh`:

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

`config` зберігає вибір користувача, тому залишається лише він.

---

Це і є все впровадження. `sh -n <module>/vdlu/update.sh` мусить пройти, протестуйте producer і engine
end-to-end, як показано в [`PRODUCER.md`](PRODUCER.md) і кореневому README, перш ніж постачати.

<!-- doc-footer -->

---

> _Ця документація створена за допомогою Claude (Anthropic) і підтримується VD171. Виправлення та покращення вітаються, див. [CONTRIBUTING.md](CONTRIBUTING.md)._
