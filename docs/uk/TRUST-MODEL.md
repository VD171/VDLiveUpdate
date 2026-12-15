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

> **Languages:** [English](../TRUST-MODEL.md) · [العربية](../ar/TRUST-MODEL.md) · [Čeština](../cs/TRUST-MODEL.md) · [Deutsch](../de/TRUST-MODEL.md) · [Español](../es/TRUST-MODEL.md) · [فارسی](../fa/TRUST-MODEL.md) · [Français](../fr/TRUST-MODEL.md) · [हिन्दी](../hi/TRUST-MODEL.md) · [Bahasa Indonesia](../id/TRUST-MODEL.md) · [Italiano](../it/TRUST-MODEL.md) · [日本語](../ja/TRUST-MODEL.md) · [한국어](../ko/TRUST-MODEL.md) · [Nederlands](../nl/TRUST-MODEL.md) · [Polski](../pl/TRUST-MODEL.md) · [Português](../pt/TRUST-MODEL.md) · [Русский](../ru/TRUST-MODEL.md) · [Svenska](../sv/TRUST-MODEL.md) · [ไทย](../th/TRUST-MODEL.md) · [Türkçe](../tr/TRUST-MODEL.md) · Українська · [Tiếng Việt](../vi/TRUST-MODEL.md) · [中文](../zh/TRUST-MODEL.md)

---

# Політика безпеки та модель довіри

VDLiveUpdate (VDLU) застосовує **flashless root-оновлення** до живого модуля: воно пише в
`/data/adb/modules/<mod>` і обмінює Zygisk `.so` під час boot. Кожне поле завантаженого маніфесту
(`path`, `sha256`, `delete[]`, `mode`, ...) є **ворожим входом**. Отруєна стрічка чи MITM його доставляє.
Ця сторінка є моделлю довіри та політикою відповідального розкриття. Щодо повного seam-контракту див.
[`INTERFACES.md`](INTERFACES.md), а внутрішню будову engine/producer див. у [`ENGINE.md`](ENGINE.md) та
[`PRODUCER.md`](PRODUCER.md), вікі-сторінка **Security-and-Trust-Model** несе ту саму модель для читачів
поза repo.

## Підтримувані версії

Виправлення безпеки потрапляють у найновіший `ENGINE_VERSION`, підписаний маніфест оголошує мінімальний
engine, який йому потрібен, через `engine_min`, а engine на пристрої відхиляє маніфест, що просить більше,
ніж він реалізує. Від старіших vendor-ованих engine очікується **повторна вендоризація** задля отримання
виправлення, а не back-patch на місці.

| ENGINE_VERSION | статус |
|---|---|
| 10 (поточний) | підтримується - `clear_stale_journal` тепер виконується і на початку run/resume (не лише при boot), тому модуль, перепрошитий на вищий `versionCode`, не відновлює застарілий downgrade-план до перезавантаження (закриває вікно відкату попереду стрічки до перезавантаження) |
| 9 | замінений - команда `check` завжди повертає розбірний JSON (`busy`/`offline`/`check_failed`, ніколи не порожню відповідь) і обмежує час завантаження маніфесту, тому WebUI лишається чутливим під час паралельного check |
| 8 | замінений - скорочення плану з урахуванням ABI (відкидає шляхи інших ABI, щоб обрізана під одну ABI установка перестала повторно завантажувати дерево universal-full, чисте скорочення після `validate_plan`, fail-safe коли ABI пристрою не визначається) |
| 7 | замінений - ніколи не відкочувати модуль, що випереджає стрічку (живо встановлений `versionCode` задає нижню межу версії "from"), самовідновлення під час завантаження застарілого downgrade-плану |
| 6 | замінений - самовідновлення під час завантаження для застарілого journal з `target <= 0` (baseline 0, залишений видаленим stub, більше не керує жодним UI чи дією завантаження) |
| 5 | замінений - виключення якоря довіри з боку engine (каталог `vdlu/` ігнорується, навіть якщо стрічка його несе), обмеження 128 MiB на файл / 2 MiB на маніфест |
| 4 | замінений - allowlist `key_id`, відхилення path з dot-segment/trailing-slash, обмеження розміру, check-time lock |
| <= 3 | не підтримується - повторно вендоризуйте поточний engine |

Будь-яка зміна у verify engine чи logic apply піднімає `ENGINE_VERSION`.

## Звітування про вразливість

Звітуйте приватно. **Не** відкривайте публічний issue, PR чи допис на форумі щодо бага безпеки.
Використовуйте контакти проєкту (див. [`CONTRIBUTING.md`](../CONTRIBUTING.md)):

- Telegram: **@VD_Priv8** (https://t.me/VD_Priv8)
- Канал: **@Priv8_VD** (https://t.me/Priv8_VD)
- E-mail: **vd.priv8@pm.me**

Будь ласка, вкажіть версію engine, `profile`, що використовується, і маніфест чи стрічку, які відтворюють
проблему. Виправлення виходять як новий `ENGINE_VERSION` із записом у `CHANGELOG.md`, узгоджуйте час
розкриття у треді звіту.

## Модель довіри

- **Detached-підписи ed25519.** Producer підписує канонічний маніфест на ПК (openssl), пристрій перевіряє
  вбудованим `ed25519-mini`, **без openssl на пристрої**. Підписане повідомлення є sha256 hex маніфесту
  без його поля `sig` (ключі відсортовані, compact, UTF-8), тож sign і verify виводять ті самі байти на двох
  середовищах виконання без JSON-бібліотеки на пристрої.
- **Keyring = RAW 32-байтові публічні ключі**, лише flash. Keyring пристрою відвантажує `<key_id>.pub` як
  сирий 32-байтовий ключ (ніколи PEM), `vdlu-pack` **виключає** keyring і бінарники `verify/` зі стрічки, тож
  маніфест ніколи не може переписати якір довіри на пристрої по мережі.
- **Виключення якоря довіри з боку engine (VDLU#2).** Незалежно від виключення на боці producer вище,
  engine на пристрої **ігнорує** кожен path `vdlu/` (`update.sh`, `vdlu-verify`, `verify/*`, `keyring/*`,
  config) у завантаженому плані. Він ніколи не завантажує, не застосовує й не видаляє їх, навіть якщо
  стрічка їх несе. Опублікована стрічка відвантажує все дерево модуля, включно з `vdlu/`, тож engine мовчки
  відкидає ці paths, а не відхиляє маніфест: модуль усе одно оновлюється, а якір довіри змінюється лише через
  повну підписану повторну прошивку. Один витеклий ключ підпису більше не може обміняти verifier чи ключ
  підпису по мережі й зберегти root.
- **Allowlist `key_id` для module-update (fail-closed, перед вибором pubkey).** Keyring може законно нести
  більш ніж один ключ (наприклад, ключ fingerprint-feed нижчої довіри поруч із release-ключем). Перш ніж
  `<key_id>.pub` узагалі буде обрано, `verify_manifest` відхиляє будь-який маніфест, чий `key_id` не входить
  до налаштованої allowlist, в **обох** profiles, і віддзеркалює розв'язану множину в `vdlu-verify` через
  `VDLU_KEYID_ALLOW`. Це закриває bypass, за якого витік ключа нижчої довіри міг би інакше підписати повне
  flashless root-оновлення. Безпечно за замовчуванням, коли `key_id` невстановлено: keyring з **одним ключем**
  авто-закріплюється на той єдиний ключ, **багатоключовий** keyring відхиляється, доки `key_id` не закріплено
  (через кому для ротації).
- **Корінь довіри fingerprint-feed є окремим, закріпленим path** зі власним ключем, він ніколи не досяжний
  через шлях module-update вище.
- **Baseline є локальним довіреним насінням.** `baseline.json` прибуває всередині прошитого zip (межа довіри
  установки), тож воно непідписане й без ключа і **не** проганяється через `vdlu-verify`, перевіряється лише
  маніфест, **завантажений** зі стрічки. Це тримає ключ підпису поза CI.

## Гарантії fail-closed

- **`validate_plan` виконується перед будь-яким fetch чи apply.** У `do_diff`, fail-closed, воно відхиляє
  **весь** маніфест, якщо будь-який `path` є absolute, містить сегмент `..` чи `.`, закінчується на `/` або
  містить control-символ, якщо будь-який `sha256` не відповідає `^[0-9a-f]{64}$`, або якщо будь-який
  `mode`/`class`/`enc` недійсний. Жодне ворожe поле не досягає shell, і `cmd_check` не несе інтерполяції
  `system()`.
- **Контейнмент path.** Кожен запис і видалення обмежені `MODULE_DIR` через `contained()`: apply, delete і
  reboot-овий `stage_file` усі проходять одну й ту саму перевірку. Символьні посилання в дереві пропускаються
  producer-ом (ніколи не витікає вміст ззовні нього).
- **Два profiles, fail-closed через інверсію.** `trusted` (приватний, SSH-стейджене джерело) є **єдиним**
  opt-in до best-effort verify, **будь-яке** інше значення (включно з опискою, trailing пробілом/CR чи іншим
  регістром) трактується як `hardened`, де дійсний підпис є **обов'язковим**, а збій перериває. `sha256`
  кожного блоба перевіряється в обох profiles.
- **Підпис + геш перед будь-яким exec інструмента.** Завантажений статичний `curl` виконується як root, тож
  `install-tool` перевіряє підпис tools-manifest (ed25519-mini, обов'язковий у **будь-якому** profile) і геш
  curl **перед** тим, як його встановлено й виконано. Sig+hash перед exec закриває RCE.
- **Поновлювана, pin-безпечна транзакція.** Маніфест у польоті закріплений у `target.json`. Крах, втрата
  мережі чи reboot поновлюються з журналу без переобдумування плану. Downgrade заблоковано (монотонна
  `version`), підписане поле `module` мусить дорівнювати `MODID`, а `delete[]` виконується лише на
  `finalize_done` (`PENDING_REBOOT` нічого не видаляє). Ніщо ніколи не є "готовим" без повного re-hash, ніщо
  не перезаписується без попередньої резервної копії `rollback/<v>/`.

## Hardening (ешелонована оборона)

- **Обмеження розміру.** Маніфест, tools-manifest і path завантаження через `wget`/`head -c` без curl усі
  обмежені перед читанням (anti-OOM / anti-flood). Блоб зазнає невдачі у своїй фазі після 3 спроб.
  Обмеження становлять **128 MiB на файл** (`MAX_FILE_BYTES`) і **2 MiB для маніфесту**
  (`MAX_MANIFEST_BYTES`), застосовані в `update.sh` і віддзеркалені у `vdlu-verify`.
- **Check-time lock.** `check` бере mkdir-lock перед перебудовою свого work dir, тож одночасний запуск не може
  з ним змагатися.
- **Контейнмент staging.** `stage_file` має ту саму перевірку `contained()`, що й примітиви живого apply, тож
  застейджений reboot-hard path теж не може вийти за межі `MODULE_DIR`.
- **TLS є ешелонованою обороною, а не коренем довіри.** Статичний curl використовує mbedTLS із trust store
  Android (`--capath`, override через `ca_path`), гарантією цілісності є підпис ed25519, перевірка сертифіката є
  другим шаром.

## Див. також

- [`INTERFACES.md`](INTERFACES.md) - незмінний seam-контракт (§5 config, §6 signature, §11 toolchain).
- [`ENGINE.md`](ENGINE.md) - engine на боці пристрою та його машина станів.
- [`PRODUCER.md`](PRODUCER.md) - пакування, підпис, canonicalization і ротація ключів.
- Вікі: **Security-and-Trust-Model**.

<!-- doc-footer -->

---

> _Ця документація створена за допомогою Claude (Anthropic) і підтримується VD171. Виправлення та покращення вітаються, див. [CONTRIBUTING.md](CONTRIBUTING.md)._
