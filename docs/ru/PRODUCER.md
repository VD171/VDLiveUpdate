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

> **Languages:** [English](../PRODUCER.md) · [العربية](../ar/PRODUCER.md) · [Čeština](../cs/PRODUCER.md) · [Deutsch](../de/PRODUCER.md) · [Español](../es/PRODUCER.md) · [فارسی](../fa/PRODUCER.md) · [Français](../fr/PRODUCER.md) · [हिन्दी](../hi/PRODUCER.md) · [Bahasa Indonesia](../id/PRODUCER.md) · [Italiano](../it/PRODUCER.md) · [日本語](../ja/PRODUCER.md) · [한국어](../ko/PRODUCER.md) · [Nederlands](../nl/PRODUCER.md) · [Polski](../pl/PRODUCER.md) · [Português](../pt/PRODUCER.md) · Русский · [Svenska](../sv/PRODUCER.md) · [ไทย](../th/PRODUCER.md) · [Türkçe](../tr/PRODUCER.md) · [Українська](../uk/PRODUCER.md) · [Tiếng Việt](../vi/PRODUCER.md) · [中文](../zh/PRODUCER.md)

---

# Слой producer + подписи VDLU

Строит адресуемую по содержимому доставку (манифест + блобы) для модуля и подписывает её.
Соответствует [`INTERFACES.md`](INTERFACES.md) §3/§6/§7.

| инструмент | работает на | язык | задача |
|---|---|---|---|
| `producer/vdlu-pack` | ПК / CI | python3 | обход финального дерева модуля -> `manifest.json` + `blobs/` |
| `producer/vdlu-keygen` | ПК | sh + openssl | пара ключей ed25519 (`<id>.pem` priv, `<id>.pub` PEM, `<id>.pub.raw` RAW 32B для компактного keyring) |
| `producer/vdlu-sign` | ПК | sh + openssl | внедрить `key_id` + `sig` в манифест, in place |
| `engine/vdlu-verify` | **устройство** | sh + ed25519-mini | проверить `sig` через встроенный ed25519-mini, keyring = pubkey RAW 32B (БЕЗ openssl на устройстве) |

## Конвейер

```sh
# 1. one-time: a signing key. Keep the .pem off every device and off any repo push.
producer/vdlu-keygen release-2026 ./keys

# 2. each release: pack the final tree (same tree the .zip ships, post-whitelist).
producer/vdlu-pack  ./module_tree  ./out  demo 106 --version-name v1.0.6 --channel stable \
                    [--prev ./prev/manifest.json]      # delete[] = paths gone since prev

# 3. sign the manifest in place.
producer/vdlu-sign  ./out/manifest.json  ./keys/release-2026.pem  release-2026

# 4. publish ./out/{manifest.json,blobs/} to <source> (Pages batch for public; rsync for private).
#    The slim device keyring holds ./keys/release-2026.pub.raw as keyring/release-2026.pub (RAW 32B).
```

`vdlu-pack` адресуем по содержимому и дедуплицирует: блоб, чей `<sha256>` уже существует, не
переписывается, если он не повреждён, поэтому публикация инкрементальна, а неизменное / откаченное содержимое никогда не пере-отправляется.

### Решение `enc` (vdlu-pack)

`sha256` **всегда** от оригинального (несжатого) содержимого, `enc` только называет, как блоб хранится.

- `gz`, когда `size >= 4096` **и** gzip (`-9 -n`, детерминированный) экономит минимум 10% (`comp <= raw*0.90`).
- `raw` иначе (маленький текст, который HTTP gzip уже покрывает, или уже-несжимаемые данные).
- gzip отсутствует на хосте сборки -> всё `raw` (никогда не падает).

Блоб хранится один раз, в одном формате: `blobs/<sha256>` (raw) или `blobs/<sha256>.gz` (gz). Устройство
распаковывает через toybox `gunzip` (всегда присутствует), поэтому zstd не поставляется.

### Решение `class` (vdlu-pack): таксономия reboot

Выводится из path (INTERFACES §3). Только дефолты, правило path никогда не понижает `reboot`->`live`.

| class | сопоставляется | применяется |
|---|---|---|
| `reboot` | `system/**`, `zygisk/**/*.so`, `*.rule` | подготовлен `.vdlu-new`, swap при загрузке |
| `soft` | корневые `service.sh` / `post-fs-data.sh` / `boot-completed.sh` | записан live, запускается при следующей загрузке |
| `live` | всё остальное (webroot, bin, lib, confs, module.prop, ...) | записан live, атомарно |

Симлинки **не отслеживаются** (никогда не утекает содержимое извне дерева, напр. ссылка на
`/etc/shadow`) и пропускаются с предупреждением, так как схема манифеста не имеет типа симлинк.
Нерегулярные файлы (каталоги, fifo, устройства) пропускаются. Бит записи для группы и остальных убирается из `mode`, поэтому
umask сборочной машины не доходит до устройств.
Скрипт (`#!`) или программа ELF всегда получает бит исполнения, каким бы ни был режим на диске: после обновления не запускается установщик, который бы его выставил.

`vdlu-pack` отклоняет то, что не смогло бы применить ни одно устройство: файл больше 128 MiB (предупреждает начиная с 90%) и, с `--prev`,
файл, ставший каталогом, каталог, ставший файлом, или файл, ставший ссылкой. `built` уважает `SOURCE_DATE_EPOCH` для
воспроизводимых манифестов.

### Baseline (семя установки): без подписи, без ключа

`baseline.json` (поставляется по `vdlu/baseline.json` в zip модуля) сеет `current.json` при чистой установке,
чтобы устройство рождалось "актуальным" (без from:0, без повторной загрузки). Engine рассматривает его как **локальное доверенное семя**
(оно прибыло в прошитом zip, который является границей доверия установки) и **НЕ проверяет его подпись**.
Только манифест, ЗАГРУЖЕННЫЙ из фида, проходит через `vdlu-verify`. Поэтому baseline не нужен **ключ**: это
просто вывод `vdlu-pack` над поставляемым деревом (без подписи, `sig`/`key_id` остаются пустыми). CI может поэтому
генерировать его **без ключа**, держа ключ подписи на 100% вне CI. Только опубликованный ФИД подписывается (оператор,
локально). `vdlu-pack` исключает `baseline.json` из собственного манифеста (анти самоссылка). Не фатально, если
отсутствует: устройство просто начинает с from:0 при первом обновлении, никогда не сломано.

## Канонизация (точка сходимости)

`vdlu-sign` и `engine/vdlu-verify` должны выводить **одни и те же байты** из манифеста, на двух
разных рантаймах (openssl на ПК vs toybox на устройстве). Правило намеренно является байтовым
преобразованием, а не ре-сериализацией JSON, поэтому ему не нужна библиотека JSON на устройстве:

1. `vdlu-pack` пишет `manifest.json` **компактный, ключи отсортированы, UTF-8**
   (`json.dumps(obj, sort_keys=True, separators=(",",":"), ensure_ascii=False)`), всегда включая
   поля `key_id` и `sig` (плейсхолдеры в виде пустой строки до подписи). Это каноническая
   форма хранения.
2. **Каноническая форма = тот текст с удалённым полем `"sig"`.** Поскольку ключи отсортированы, `sig`
   всегда появляется как `,"sig":"<value>",` в окружении `"schema"` (до) и `"version"` (после),
   оба всегда присутствуют. Его удаление оставляет корректный `...,"schema":N,"version":...`.
   JSON экранирует каждую `"` внутри строковых значений в `\"`, поэтому структурный токен `"sig":"`
   однозначен даже против имени файла, буквально содержащего `"sig":"` (протестировано).
3. Подписанное/проверяемое сообщение это **hex sha256** (64 ASCII-символа, без newline) канонической
   формы. ed25519 над этим hex (`openssl pkeyutl -sign/-verify -rawin`).

Удаление в POSIX sh (идентичная функция в обоих инструментах, без `sed`/`jq`):

```sh
# $1 = the manifest file. Only its last bytes go through the shell, so the cost does not grow with the manifest.
_size=$(wc -c <"$_f"); _win=4096; [ "$_size" -ge "$_win" ] || _win=$_size
_t=$(tail -c "$_win" "$_f")                                   # ...,"schema":1,"sig":"<value>","version":...
_before=${_t%%\"sig\":\"*}; _rest=${_t#*\"sig\":\"}            # around the one "sig":" of the file
_off=$(( _size - _win + $(printf '%s' "$_before" | wc -c) ))  # byte offset of the field
_sig=${_rest%%\"*}; _tail=${_rest#"$_sig"}; _tail=${_tail#'",'}   # the base64 value, then "version":...
{ head -c "$_off" "$_f"; printf '%s' "$_tail"; } | sha256sum | cut -d' ' -f1
```

`key_id` является частью канонической формы (удаляется только `sig`), `vdlu-sign` устанавливает `key_id` **до**
хэширования. Плейсхолдер значения, будучи пустым (`"sig":""`, время подписи) или заполненным (время проверки), даёт
идентичные канонические байты, поэтому sign и verify согласуются по построению.

Python воспроизводит это как `re.sub(r'"sig":"[^"]*",', '', text.rstrip("\\n"), count=1)`, затем sha256, используется
только для перекрёстной проверки. Авторитетные производители это два sh-инструмента.

## Подпись (ed25519)

- `vdlu-keygen` (ПК): `openssl genpkey -algorithm ed25519` (priv `0600`) + `openssl pkey -pubout` (pub **PEM**,
  для подписи/openssl) + `openssl pkey -pubout -outform DER | tail -c 32` -> **`.pub.raw` (RAW 32B)** (ed25519
  SPKI DER это 12-байтовый префикс + 32-байтовый ключ, поэтому `tail -c 32` ЕСТЬ ключ). Выдаёт ОБА.
- `vdlu-sign` (ПК): `openssl pkeyutl -sign -rawin` над каноническим sha256 hex, подпись хранится в base64.
- `vdlu-verify` (**устройство, компактный**): `ed25519-mini <pubkey32> <msg> <sig64>`, читая keyring как pubkey **RAW 32B**,
  БЕЗ openssl на устройстве. `key_id` санируется по path (без `/`, `.`, `..`, `"`). 🚨 Keyring поставляет
  **`.pub.raw` (32B)**, никогда `.pub` PEM (113B): PEM только на стороне ПК, и `ed25519-mini` не может его прочитать.

Модель доверия (INTERFACES §6): `profile=hardened` (публичный) делает verify обязательным. Сбойная
или отсутствующая подпись прерывает обновление. `profile=trusted` (приватный, источник staged через SSH) рассматривает
verify по возможности, но sha256 каждого блоба проверяется в любом случае.

## Keyring + ротация

Keyring это каталог файлов `<key_id>.pub`, каждый из которых pubkey ed25519 **RAW 32B** (из
`.pub.raw` от `keygen`), НЕ PEM, так как `ed25519-mini` читает сырые 32 байта. Поставляйте текущий **и** предыдущий
сырой pubkey, чтобы ротированный ключ не ломал старые установки. `vdlu-sign` с новым `key_id` и устройство,
выбирающее `<keyring>/<key_id>.pub` (сырой), это весь механизм ротации, без изменения engine. Keyring
**стабилен** между релизами (его меняет только ротация ключа): пере-вендоринг должен **проверять-не-копировать** и никогда
не перезаписывать его PEM-файлом `.pub` со стороны ПК.

**Многоключевые keyring'и ОБЯЗАНЫ закрепить ключ модуля.** Engine ограничивает, какой `key_id` может подписать MODULE-UPDATE, до allowlist `key_id` из config (INTERFACES §5/§6), проверяемой fail-closed перед выбором pubkey. Keyring с одним ключом безопасен по умолчанию (этот единственный ключ принимается). Но модуль, чей keyring НЕСЁТ и ключ меньшего доверия (напр., ключ fingerprint-feed рядом с release-ключом), отклоняется, пока его `config` не объявит ключ модуля, напр. `key_id=vd-2026` (через запятую для ротации, напр. `key_id=vd-2026,vd-2027`). Это не даёт утёкшему ключу меньшего доверия подписать flashless root-обновление.

`vdlu-pack` **исключает keyring и бинарники `verify/` из фида** (корень доверия только во флэше, никогда не передаётся по сети), наряду с `baseline.json`, установочными каркасами (`META-INF/`, `customize.sh`), `vdlu/omit`, флэш-гейтом `.vd/`, заполняемыми CI `update.json`/`update-mmrl.json` и пофайловыми спутниками `.sha256`. Через фид обновляемо только собственное содержимое модуля, поэтому манифест никогда не может переписать якорь доверия на устройстве.

<!-- doc-footer -->

---

> _Эта документация создана с помощью Claude (Anthropic) и поддерживается VD171. Исправления и улучшения приветствуются, см. [CONTRIBUTING.md](CONTRIBUTING.md)._
