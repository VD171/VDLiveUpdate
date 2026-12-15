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

# Contributing

Внески вітаються. VDLU є інкрементним рушієм самооновлення без перепрошивки,
вбудованим у модулі KernelSU / APatch / Magisk. Ця сторінка є практичним робочим процесом
розробника. Про те, як частини поєднуються, спершу прочитайте [[Architecture]], [[Engine]] та
[[Producer]].

## Ніщо не компілюється

VDLU є скриптами (POSIX sh, трохи Python на боці випусків, vanilla JS для
WebUI), тож кроку збірки немає. Ви перевіряєте зміну, запускаючи конвеєр
наскрізь і статично перевіряючи кожну частину.

## Спершу контракт шва

Контракт інтерфейсу між компонентами (сигнатури CLI, імена файлів та
JSON-ключі, спільні для рушія, producer та WebUI) є **законом збіжності**.
Трактуйте його як незмінний. Якщо ваша зміна торкається шва producer-до-рушія
(схема маніфесту, схема журналу, ключі конфігу, правило підпису/канонізації),
**спершу вирівняйте контракт інтерфейсу**, а тоді змініть код з обох боків для збігу.
Зміна з одного боку шва без іншого тихо ламає тих, хто впроваджує.
Про правило канонізації, яке підписувач і перевіряч мають узгодити байт-у-байт, див. [[Producer]].

## Тестуйте наскрізь перед PR

Запускайте producer і рушій разом на одноразовому дереві, тим самим способом, що й
випуск того, хто впроваджує:

```sh
# 1. a signing key
producer/vdlu-keygen demo /tmp/k

# 2. pack a module tree into a feed
producer/vdlu-pack /tmp/tree /tmp/feed demo 1 --version-name v1

# 3. sign the manifest in place
producer/vdlu-sign /tmp/feed/manifest.json /tmp/k/demo.pem demo

# 4. verify the manifest the way the device will (RAW 32B keyring)
engine/vdlu-verify /tmp/feed/manifest.json /tmp/keyring

# 5. drive the engine against the feed (source=file:///tmp/feed in the config)
VDLU_DIR=... MODULE_DIR=... MODID=demo sh engine/update.sh check   # then run / boot
```

Тоді статично перевірте кожен компонент:

```sh
sh -n engine/*.sh            # POSIX sh syntax, must pass
node --check webui/vdlu.js   # WebUI JS syntax
```

І відкрийте `webui/demo.html` у браузері: він мокає міст root-менеджера
(`ksu.exec`), тож ви можете прогнати панель Updates, toast прогресу, скасування
й банер перезавантаження без пристрою. Див. [[WebUI]].

## Внутрішні правила

- **POSIX sh на пристрої.** Жодних bash-конструкцій понад `local`, і жодного `jq`. Воно має
  працювати на toybox / busybox.
- **Безпека неузгоджувана.** Кожне поле маніфесту є ворожим входом.
  `validate_plan()` лишається fail-closed, а приватний ключ підпису ніколи не торкається
  CI чи пристрою. Не послаблюйте перевірку, аби тест пройшов.
- **Суворість при збої.** Тримайте транзакцію з можливістю відновлення: ніщо не звітує "done"
  без збіжного повторного хешування, ніщо не перезаписується без резервної копії, а
  apply лишаються атомарними.
- **Завжди якість випуску.** Тримайте коментарі стислими, без зайвих коментарів.
- **Одна логічна зміна на PR.** Скажіть, що змінилося й чому.

## Створення issue

Відкрийте issue з описом того, що ви зробили, чого очікували й що сталося.
Для бага включіть id модуля, профіль джерела (`hardened` чи `trusted`),
команду `update.sh`, яку ви запускали, та відповідний `journal.json` (він записує
фазу, стан і помилку). Для функції скажіть, якого компонента вона торкається (рушій,
producer чи WebUI), щоб вплив на шов був ясним від початку.
