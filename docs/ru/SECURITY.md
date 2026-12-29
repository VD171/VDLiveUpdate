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

> **Languages:** [English](../../SECURITY.md) · [العربية](../ar/SECURITY.md) · [Čeština](../cs/SECURITY.md) · [Deutsch](../de/SECURITY.md) · [Español](../es/SECURITY.md) · [فارسی](../fa/SECURITY.md) · [Français](../fr/SECURITY.md) · [हिन्दी](../hi/SECURITY.md) · [Bahasa Indonesia](../id/SECURITY.md) · [Italiano](../it/SECURITY.md) · [日本語](../ja/SECURITY.md) · [한국어](../ko/SECURITY.md) · [Nederlands](../nl/SECURITY.md) · [Polski](../pl/SECURITY.md) · [Português](../pt/SECURITY.md) · Русский · [Svenska](../sv/SECURITY.md) · [ไทย](../th/SECURITY.md) · [Türkçe](../tr/SECURITY.md) · [Українська](../uk/SECURITY.md) · [Tiếng Việt](../vi/SECURITY.md) · [中文](../zh/SECURITY.md)

---

# Политика безопасности

VDLiveUpdate (VDLU) применяет flashless root-обновления к работающему модулю: он пишет в
собственный каталог модуля и подменяет при загрузке библиотеку `.so` Zygisk, выполняясь в
root-контексте модуля. Мы серьёзно относимся к безопасности.

## Сообщение об уязвимости

Сообщайте приватно. Не открывайте публичную issue для бага безопасности.

- **Site:** https://vd171.ru
- **Site:** https://vd.priv8.ru
- **Site:** https://vd171.github.io/VD-Modules/
- **GitHub:** [@VD171](https://github.com/VD171)
- **XDA-Developers:** [@VD171](https://xdaforums.com/m/vd171.4699873/)
- **Telegram:** [@VD_Priv8](https://t.me/VD_Priv8)
- **Channel:** [@Priv8_VD](https://t.me/Priv8_VD)
- **Discord:** [@VD.Priv8](https://discord.com/users/1296831918989639721)
- **E-mail:** vd.priv8@pm.me

Приложите чёткое описание и, по возможности, манифест или feed, воспроизводящий проблему.
Мы ответим как можно скорее и упомянем вас, если пожелаете.

## Замечания об области действия

- Обновления представляют собой content-addressed блобы плюс `manifest.json`, подписанный с помощью
  ed25519. Устройство проверяет подпись с помощью встроенного `ed25519-mini` (без openssl
  на устройстве), и каждый блоб сверяется со своим `sha256` перед использованием.
- Профиль hardened (публичное значение по умолчанию) требует действительную подпись и
  блокирует downgrade. Версия "источника" ограничена снизу значением `versionCode`
  установленного модуля (считанным из `module.prop`), поэтому модуль никогда не
  откатывается назад относительно feed.
- Корень доверия (сырой публичный ключ ed25519 в `keyring/` и бинарники в `verify/`)
  доступен только через flash и никогда не ротируется по сети. Производитель исключает его
  из feed, а engine игнорирует любой путь `vdlu/` в загруженном плане, поэтому утёкший ключ
  подписи не может подменить верификатор или ключ и закрепить root.
- Манифест, действительно подписанный для другого модуля, не может писать в каталог другого
  модуля. Подписанное поле `module` должно быть равно `MODID` на устройстве (проверка
  привязки между модулями), и любая запись и удаление ограничены каталогом модуля.
- Engine выполняется в собственном root-контексте модуля и никогда его не ослабляет. Он не
  добавляет привилегий и не подставляет ни одно поле манифеста в shell, каждое значение
  `path`, `sha256`, `mode` и `delete[]` проверяется как враждебный ввод перед использованием.
- Позиция является fail-closed. Повреждённое или неизвестное значение `profile` никогда не
  проваливается к приёму неподписанного содержимого (всё, что не является в точности
  `trusted`, трактуется как `hardened`), и резервная копия записывается до перезаписи любого
  файла, поэтому неудачный apply никогда не уничтожает установленную версию.
- Полную модель доверия, гарантии fail-closed и подробности hardening см. в
  [TRUST-MODEL.md](TRUST-MODEL.md).

<!-- doc-footer -->

---

> _Эта документация создана с помощью Claude (Anthropic) и поддерживается VD171. Исправления и улучшения приветствуются, см. [CONTRIBUTING.md](CONTRIBUTING.md)._
