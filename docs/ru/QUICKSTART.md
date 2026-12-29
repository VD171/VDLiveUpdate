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

> **Languages:** [English](../QUICKSTART.md) · [العربية](../ar/QUICKSTART.md) · [Čeština](../cs/QUICKSTART.md) · [Deutsch](../de/QUICKSTART.md) · [Español](../es/QUICKSTART.md) · [فارسی](../fa/QUICKSTART.md) · [Français](../fr/QUICKSTART.md) · [हिन्दी](../hi/QUICKSTART.md) · [Bahasa Indonesia](../id/QUICKSTART.md) · [Italiano](../it/QUICKSTART.md) · [日本語](../ja/QUICKSTART.md) · [한국어](../ko/QUICKSTART.md) · [Nederlands](../nl/QUICKSTART.md) · [Polski](../pl/QUICKSTART.md) · [Português](../pt/QUICKSTART.md) · Русский · [Svenska](../sv/QUICKSTART.md) · [ไทย](../th/QUICKSTART.md) · [Türkçe](../tr/QUICKSTART.md) · [Українська](../uk/QUICKSTART.md) · [Tiếng Việt](../vi/QUICKSTART.md) · [中文](../zh/QUICKSTART.md)

---

# Quickstart по внедрению VDLU

Чек-лист «скопируй-вставь» для вендоринга **VDLiveUpdate** в модуль. VDLU сам по себе не
модуль: он кладётся в `<module>/vdlu/` и едет внутри zip вашего модуля. Полное обоснование см.
в [`INTERFACES.md`](INTERFACES.md) (контракт шва),
[`ENGINE.md`](ENGINE.md), [`PRODUCER.md`](PRODUCER.md) и [`WEBUI.md`](WEBUI.md).

Замените `<id>` на id вашего ключа подписи, `<abi>` на ABI устройства, которые вы поставляете
(`arm64-v8a`, `armeabi-v7a`, `x86_64`, `x86`), а `<module>` на дерево вашего модуля.

## Целевой макет

Это точное дерево `vdlu/`, которое модуль несёт после внедрения:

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

Изменяемое состояние engine (`config`, `current.json`, journal, lock) живёт в
Tier-2, `/data/adb/<modid>/vdlu/`, вне каталога модуля, `config.default` засевает его при
первом запуске.

## 1. Вендорьте engine

Скопируйте engine, shim verify и per-ABI верификатор в `<module>/vdlu/`:

```sh
mkdir -p <module>/vdlu/verify
cp engine/update.sh      <module>/vdlu/update.sh
cp engine/vdlu-verify    <module>/vdlu/vdlu-verify
cp -r verify/ed25519-mini/<abi> <module>/vdlu/verify/<abi>      # ed25519-mini per ABI
```

Поставляйте только те ABI, которые поддерживаете, `customize.sh` может подрезать `verify/` до
ABI устройства во время установки.

## 2. Сгенерируйте ключ подписи (единоразово)

```sh
producer/vdlu-keygen <id> ./keys
```

Это выдаёт `<id>.pem` (приватный, держите его вдали от каждого устройства и от любого пуша в
репо), `<id>.pub` (PEM, только на стороне ПК) и `<id>.pub.raw` (RAW 32 байта, для keyring
устройства).

## 3. Встройте сырой публичный ключ

Keyring устройства держит ключ **RAW 32 байта**, никогда PEM (`ed25519-mini`
не может прочитать PEM):

```sh
mkdir -p <module>/vdlu/keyring
cp ./keys/<id>.pub.raw <module>/vdlu/keyring/<id>.pub
```

Keyring стабилен между релизами (он меняется только при ротации ключа): при
пере-вендоринге **проверяйте, не перезаписывайте**.

## 4. Напишите config

Поставляйте `config.default` в `<module>/vdlu/` (засевает `config` в Tier-2 при первом запуске):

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

Используйте `profile=trusted` только для приватного источника `file://`/SSH (verify по
возможности, sha256 каждого блоба всё равно проверяется). Любое значение, кроме буквального
`trusted`, трактуется как `hardened` (fail-closed).

## 5. Подключите триггеры

**При перезагрузке** (`auto_on_reboot`): вызовите engine pre-zygote из `post-fs-data.sh`,
чтобы staged файлы (`.so`, оверлей `/system`, `sepolicy.rule`) подменились без лишней
перезагрузки:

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

**При открытии WebUI** (`auto_on_webui_open`): подключите готовую панель Updates в вашем
`webroot/index.html`:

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

(`vdlu.js` / `vdlu.css` вендорятся из `webui/`, перевод можно добавить через
`i18n: window.VDLU_I18N_<LANG>`.)

## 6. Подпишите фид в вашем workflow релиза

На каждый релиз упакуйте финальное дерево модуля и подпишите манифест. Держите приватный ключ
на машине оператора, никогда в CI:

```sh
producer/vdlu-pack  <module>  ./out  <module> <versionCode> --channel stable \
                    [--prev ./prev/manifest.json]        # delete[] = paths gone since prev
producer/vdlu-sign  ./out/manifest.json  ./keys/<id>.pem  <id>
# publish ./out/{manifest.json,blobs/} to <source>
```

## 7. Поставьте baseline

Сгенерируйте `baseline.json` над поставляемым деревом и поместите его в
`<module>/vdlu/baseline.json`. Он засевает `current.json` при чистой установке, чтобы
устройство рождалось «актуальным» (без повторной загрузки). Это **локальное доверенное семя**:
без подписи и без ключа, поэтому CI может собрать его, ни разу не касаясь ключа подписи:

```sh
producer/vdlu-pack  <module>  ./seed  <module> <versionCode>
cp ./seed/manifest.json <module>/vdlu/baseline.json
```

Не фатально при отсутствии (устройство просто начинает с `0` при первом обновлении).

Если вы также публикуете lite-`.zip` или `.zip` под один ABI, добавьте в него `vdlu/omit` с путями, которых в нём нет, по одному на строку, чтобы обновление через фид оставляло его lite. См. [`INTERFACES.md`](INTERFACES.md), раздел 3.

## 8. Очистка при удалении

Каталог состояния находится вне модуля, поэтому менеджер не удаляет его вместе с модулем. Без очистки копии rollback, кэш загрузок и journal остаются на устройстве, а последующая установка приняла бы этот journal за свой. Добавьте это в `uninstall.sh`:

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

`config` хранит выбор пользователя, поэтому остаётся только он.

---

Это всё внедрение целиком. `sh -n <module>/vdlu/update.sh` должен пройти, протестируйте
producer и engine от начала до конца, как показано в [`PRODUCER.md`](PRODUCER.md) и в корневом
README, прежде чем поставлять.

<!-- doc-footer -->

---

> _Эта документация создана с помощью Claude (Anthropic) и поддерживается VD171. Исправления и улучшения приветствуются, см. [CONTRIBUTING.md](CONTRIBUTING.md)._
