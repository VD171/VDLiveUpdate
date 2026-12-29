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

> **Languages:** [English](../PRODUCER.md) · [العربية](../ar/PRODUCER.md) · [Čeština](../cs/PRODUCER.md) · [Deutsch](../de/PRODUCER.md) · [Español](../es/PRODUCER.md) · [فارسی](../fa/PRODUCER.md) · [Français](../fr/PRODUCER.md) · [हिन्दी](../hi/PRODUCER.md) · [Bahasa Indonesia](../id/PRODUCER.md) · [Italiano](../it/PRODUCER.md) · [日本語](../ja/PRODUCER.md) · [한국어](../ko/PRODUCER.md) · [Nederlands](../nl/PRODUCER.md) · [Polski](../pl/PRODUCER.md) · [Português](../pt/PRODUCER.md) · [Русский](../ru/PRODUCER.md) · [Svenska](../sv/PRODUCER.md) · [ไทย](../th/PRODUCER.md) · [Türkçe](../tr/PRODUCER.md) · Українська · [Tiếng Việt](../vi/PRODUCER.md) · [中文](../zh/PRODUCER.md)

---

# VDLU producer + шар підпису

Будує content-addressed доставку (маніфест + блоби) для модуля і підписує її.
Узгоджується з [`INTERFACES.md`](INTERFACES.md) §3/§6/§7.

| інструмент | працює на | мова | завдання |
|---|---|---|---|
| `producer/vdlu-pack` | ПК / CI | python3 | обхід фінального дерева модуля -> `manifest.json` + `blobs/` |
| `producer/vdlu-keygen` | ПК | sh + openssl | ключова пара ed25519 (`<id>.pem` priv, `<id>.pub` PEM, `<id>.pub.raw` RAW 32B для компактного keyring) |
| `producer/vdlu-sign` | ПК | sh + openssl | впорскує `key_id` + `sig` у маніфест, на місці |
| `engine/vdlu-verify` | **пристрій** | sh + ed25519-mini | перевіряє `sig` через вбудований ed25519-mini, keyring = RAW 32B публічний ключ (БЕЗ openssl на пристрої) |

## Конвеєр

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

`vdlu-pack` є content-addressed і дедуплікуючим: блоб, чий `<sha256>` уже існує, не
переписується, якщо він не пошкоджений, тож публікація інкрементальна, а незмінний / відкочений вміст ніколи не пушиться повторно.

### Рішення про `enc` (vdlu-pack)

`sha256` **завжди** береться від оригінального (нестиснутого) вмісту, `enc` лише називає, як блоб зберігається.

- `gz` коли `size >= 4096` **і** gzip (`-9 -n`, детермінований) заощаджує щонайменше 10% (`comp <= raw*0.90`).
- `raw` інакше (малий текст, який HTTP gzip уже покриває, або вже-нестисковні дані).
- gzip відсутній на білд-хості -> усе `raw` (ніколи не падає).

Блоб зберігається один раз, в одному форматі: `blobs/<sha256>` (raw) або `blobs/<sha256>.gz` (gz). Пристрій
розпаковує через toybox `gunzip` (завжди присутній), тож zstd не пакується.

### Рішення про `class` (vdlu-pack): таксономія reboot

Виводиться зі шляху (INTERFACES §3). Лише значення за замовчуванням, правило шляху ніколи не знижує `reboot`->`live`.

| class | співставляється | застосовується |
|---|---|---|
| `reboot` | `system/**`, `zygisk/**/*.so`, `*.rule` | застейджено `.vdlu-new`, обмін під час завантаження |
| `soft` | root `service.sh` / `post-fs-data.sh` / `boot-completed.sh` | записано live, виконується наступним завантаженням |
| `live` | усе інше (webroot, bin, lib, confs, module.prop, ...) | записано live, атомарно |

Символьні посилання **не переходяться** (ніколи не витікає вміст ззовні дерева, напр. посилання на
`/etc/shadow`) і пропускаються з попередженням, оскільки схема маніфесту не має типу symlink.
Нерегулярні файли (каталоги, fifo, пристрої) пропускаються. Біт запису для групи та інших прибирається з `mode`, тож
umask складальної машини не доходить до пристроїв.
Скрипт (`#!`) або програма ELF завжди отримує біт виконання, хоч би який режим був на диску: після оновлення не запускається встановлювач, який би його виставив.

`vdlu-pack` відхиляє те, що не зміг би застосувати жоден пристрій: файл понад 128 MiB (попереджає, починаючи з 90%) і, з `--prev`,
файл, що став каталогом, каталог, що став файлом, або файл, що став посиланням. `built` шанує `SOURCE_DATE_EPOCH` для
відтворюваних маніфестів.

### Baseline (насіння установки): непідписане, без ключа

`baseline.json` (відвантажується як `vdlu/baseline.json` у zip модуля) засіває `current.json` на свіжій установці,
тож пристрій народжується "актуальним" (без from:0, без повторного завантаження). Engine трактує його як **локальне довірене насіння**
(воно прибуло у прошитому zip, що є межею довіри установки) і **НЕ перевіряє його підпис**.
Лише маніфест, ЗАВАНТАЖЕНИЙ зі стрічки, проходить через `vdlu-verify`. Тож baseline не потребує **жодного ключа**: це
просто вивід `vdlu-pack` над відвантаженим деревом (непідписаний, `sig`/`key_id` лишаються порожніми). CI може, отже,
генерувати його **без ключа**, тримаючи ключ підпису на 100% поза CI. Лише опублікована СТРІЧКА підписана (оператором,
локально). `vdlu-pack` виключає `baseline.json` зі свого власного маніфесту (анти-самопосилання). Не фатально, якщо
відсутній: пристрій просто стартує from:0 на першому оновленні, ніколи не зламаний.

## Канонізація (точка конвергенції)

`vdlu-sign` та `engine/vdlu-verify` мають вивести **ті самі байти** з маніфесту, на двох
різних середовищах виконання (PC openssl проти device toybox). Правило навмисно є байтовим
перетворенням, а не повторною JSON-серіалізацією, тож воно не потребує JSON-бібліотеки на пристрої:

1. `vdlu-pack` пише `manifest.json` **компактно, ключі відсортовані, UTF-8**
   (`json.dumps(obj, sort_keys=True, separators=(",",":"), ensure_ascii=False)`), завжди включаючи
   поля `key_id` та `sig` (порожні рядкові заповнювачі до підпису). Це канонічна
   форма зберігання.
2. **Канонічна форма = той текст з видаленим полем `"sig"`.** Оскільки ключі відсортовані, `sig`
   завжди з'являється як `,"sig":"<value>",`, обрамлений `"schema"` (перед) і `"version"` (після),
   обидва завжди присутні. Видалення залишає добре сформований `...,"schema":N,"version":...`.
   JSON екранує кожну `"` всередині рядкових значень на `\"`, тож структурний токен `"sig":"` є
   однозначним навіть проти імені файлу, що буквально містить `"sig":"` (перевірено).
3. Підписане/перевірене повідомлення є **sha256 hex** (64 ASCII-символи, без переходу рядка) канонічної
   форми. ed25519 над тим hex (`openssl pkeyutl -sign/-verify -rawin`).

Видалення у POSIX sh (ідентична функція в обох інструментах, без `sed`/`jq`):

```sh
# $1 = the manifest file. Only its last bytes go through the shell, so the cost does not grow with the manifest.
_size=$(wc -c <"$_f"); _win=4096; [ "$_size" -ge "$_win" ] || _win=$_size
_t=$(tail -c "$_win" "$_f")                                   # ...,"schema":1,"sig":"<value>","version":...
_before=${_t%%\"sig\":\"*}; _rest=${_t#*\"sig\":\"}            # around the one "sig":" of the file
_off=$(( _size - _win + $(printf '%s' "$_before" | wc -c) ))  # byte offset of the field
_sig=${_rest%%\"*}; _tail=${_rest#"$_sig"}; _tail=${_tail#'",'}   # the base64 value, then "version":...
{ head -c "$_off" "$_f"; printf '%s' "$_tail"; } | sha256sum | cut -d' ' -f1
```

`key_id` є частиною канонічної форми (лише `sig` вирізається), `vdlu-sign` встановлює `key_id` **перед**
гешуванням. Порожній заповнювач значення (`"sig":""`, час підпису) чи заповнений (час перевірки) дає
ідентичні канонічні байти, тож sign і verify узгоджуються за побудовою.

Python відтворює це як `re.sub(r'"sig":"[^"]*",', '', text.rstrip("\\n"), count=1)` потім sha256, використовується
лише для кросс-перевірки. Авторитетними виробниками є два sh-інструменти.

## Підпис (ed25519)

- `vdlu-keygen` (ПК): `openssl genpkey -algorithm ed25519` (priv `0600`) + `openssl pkey -pubout` (pub **PEM**,
  для підпису/openssl) + `openssl pkey -pubout -outform DER | tail -c 32` -> **`.pub.raw` (RAW 32B)** (ed25519
  SPKI DER складається з 12-байтового префікса + 32-байтового ключа, тож `tail -c 32` Є ключем). Він видає ОБИДВА.
- `vdlu-sign` (ПК): `openssl pkeyutl -sign -rawin` над канонічним sha256 hex, підпис зберігається base64.
- `vdlu-verify` (**пристрій, slim**): `ed25519-mini <pubkey32> <msg> <sig64>`, читаючи keyring як **RAW 32B**
  публічний ключ, БЕЗ openssl на пристрої. `key_id` санітизується за шляхом (без `/`, `.`, `..`, `"`). 🚨 Keyring відвантажує
  **`.pub.raw` (32B)**, ніколи `.pub` PEM (113B): PEM лише PC-side, і `ed25519-mini` не може його прочитати.

Модель довіри (INTERFACES §6): `profile=hardened` (публічний) робить verify обов'язковим. Невдалий
чи відсутній підпис перериває оновлення. `profile=trusted` (приватний, SSH-стейджене джерело) трактує
verify як best-effort, але sha256 кожного блоба перевіряється незалежно.

## Keyring + ротація

Keyring є каталогом файлів `<key_id>.pub`, де кожен є **RAW 32B** публічним ключем ed25519 (з `.pub.raw`
від `keygen`), НЕ PEM, оскільки `ed25519-mini` читає сирі 32 байти. Відвантажуйте поточний **і** попередній сирий публічний ключ,
щоб ротований ключ не окирпичив старіші установки. `vdlu-sign` з новим `key_id` і пристрій,
що обирає `<keyring>/<key_id>.pub` (raw), становить увесь механізм ротації, без зміни engine. Keyring є
**стабільним** між релізами (лише ротація ключа змінює його): повторна вендоризація має **перевіряти-не-копіювати** його і ніколи
не перезаписувати його PC-side `.pub` PEM.

**Багатоключові keyring'и МУСЯТЬ закріпити ключ модуля.** Engine обмежує, який `key_id` може підписати MODULE-UPDATE, до allowlist `key_id` з config (INTERFACES §5/§6), що перевіряється fail-closed перед вибором pubkey. Keyring з одним ключем безпечний за замовчуванням (той єдиний ключ приймається). Але модуль, чий keyring НЕСЕ й ключ нижчої довіри (напр., ключ fingerprint-feed поруч із release-ключем), відхиляється, доки його `config` не оголосить ключ модуля, напр. `key_id=vd-2026` (через кому для ротації, напр. `key_id=vd-2026,vd-2027`). Це не дає витоку ключа нижчої довіри підписати flashless root-оновлення.

`vdlu-pack` **виключає keyring і бінарники `verify/` зі стрічки** (корінь довіри лише у прошивці, ніколи не передається по мережі), поряд з `baseline.json`, інсталяційним каркасом (`META-INF/`, `customize.sh`), `vdlu/omit`, флеш-ґейтом `.vd/`, заповнюваними CI `update.json`/`update-mmrl.json` та пофайловими супутниками `.sha256`. Через стрічку оновлюваний лише власний вміст модуля, тож маніфест ніколи не може переписати якір довіри на пристрої.

<!-- doc-footer -->

---

> _Ця документація створена за допомогою Claude (Anthropic) і підтримується VD171. Виправлення та покращення вітаються, див. [CONTRIBUTING.md](CONTRIBUTING.md)._
