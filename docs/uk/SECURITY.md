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

> **Languages:** [English](../../SECURITY.md) · [العربية](../ar/SECURITY.md) · [Čeština](../cs/SECURITY.md) · [Deutsch](../de/SECURITY.md) · [Español](../es/SECURITY.md) · [فارسی](../fa/SECURITY.md) · [Français](../fr/SECURITY.md) · [हिन्दी](../hi/SECURITY.md) · [Bahasa Indonesia](../id/SECURITY.md) · [Italiano](../it/SECURITY.md) · [日本語](../ja/SECURITY.md) · [한국어](../ko/SECURITY.md) · [Nederlands](../nl/SECURITY.md) · [Polski](../pl/SECURITY.md) · [Português](../pt/SECURITY.md) · [Русский](../ru/SECURITY.md) · [Svenska](../sv/SECURITY.md) · [ไทย](../th/SECURITY.md) · [Türkçe](../tr/SECURITY.md) · Українська · [Tiếng Việt](../vi/SECURITY.md) · [中文](../zh/SECURITY.md)

---

# Політика безпеки

VDLiveUpdate (VDLU) застосовує flashless root-оновлення до працюючого модуля: він пише у
власний каталог модуля та підмінює під час завантаження бібліотеку `.so` Zygisk,
виконуючись у root-контексті модуля. Ми серйозно ставимося до безпеки.

## Повідомлення про вразливість

Звітуйте приватно. Не відкривайте публічний issue щодо бага безпеки.

- **Site:** https://vd171.ru
- **Site:** https://vd.priv8.ru
- **Site:** https://vd171.github.io/VD-Modules/
- **GitHub:** [@VD171](https://github.com/VD171)
- **XDA-Developers:** [@VD171](https://xdaforums.com/m/vd171.4699873/)
- **Telegram:** [@VD_Priv8](https://t.me/VD_Priv8)
- **Channel:** [@Priv8_VD](https://t.me/Priv8_VD)
- **Discord:** [@VD.Priv8](https://discord.com/users/1296831918989639721)
- **E-mail:** vd.priv8@pm.me

Додайте чіткий опис і, за можливості, маніфест або feed, що відтворює проблему. Ми
відповімо якомога швидше та згадаємо вас, якщо побажаєте.

## Зауваження щодо обсягу

- Оновлення є content-addressed блобами плюс `manifest.json`, підписаним за допомогою
  ed25519. Пристрій перевіряє підпис за допомогою вбудованого `ed25519-mini` (без openssl
  на пристрої), і кожен блоб звіряється зі своїм `sha256` перед використанням.
- Профіль hardened (публічне значення за замовчуванням) вимагає дійсний підпис і блокує
  downgrade. Версія "джерела" обмежена знизу значенням `versionCode` встановленого модуля
  (прочитаним із `module.prop`), тому модуль ніколи не відкочується назад відносно feed.
- Корінь довіри (сирий публічний ключ ed25519 у `keyring/` та бінарники у `verify/`)
  доступний лише через flash і ніколи не ротується мережею. Виробник виключає його з feed, а
  engine ігнорує будь-який шлях `vdlu/` у завантаженому плані, тому витоку ключа підпису не
  вистачить, щоб підмінити верифікатор або ключ і закріпити root.
- Маніфест, дійсно підписаний для іншого модуля, не може писати в каталог іншого модуля.
  Підписане поле `module` має дорівнювати `MODID` на пристрої (перевірка прив'язки між
  модулями), і будь-який запис та видалення обмежені каталогом модуля.
- Engine виконується у власному root-контексті модуля і ніколи його не послаблює. Він не
  додає привілеїв і не підставляє жодного поля маніфесту в shell, кожне значення `path`,
  `sha256`, `mode` і `delete[]` перевіряється як ворожий ввід перед використанням.
- Позиція є fail-closed. Пошкоджене або невідоме значення `profile` ніколи не провалюється
  до приймання непідписаного вмісту (усе, що не є точно `trusted`, трактується як
  `hardened`), і резервна копія записується до перезапису будь-якого файлу, тому невдалий
  apply ніколи не знищує встановлену версію.
- Повну модель довіри, гарантії fail-closed та подробиці hardening див. у
  [TRUST-MODEL.md](TRUST-MODEL.md).

<!-- doc-footer -->

---

> _Ця документація створена за допомогою Claude (Anthropic) і підтримується VD171. Виправлення та покращення вітаються, див. [CONTRIBUTING.md](CONTRIBUTING.md)._
