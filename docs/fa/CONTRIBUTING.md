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

> **Languages:** [English](../../CONTRIBUTING.md) · [العربية](../ar/CONTRIBUTING.md) · [Čeština](../cs/CONTRIBUTING.md) · [Deutsch](../de/CONTRIBUTING.md) · [Español](../es/CONTRIBUTING.md) · فارسی · [Français](../fr/CONTRIBUTING.md) · [हिन्दी](../hi/CONTRIBUTING.md) · [Bahasa Indonesia](../id/CONTRIBUTING.md) · [Italiano](../it/CONTRIBUTING.md) · [日本語](../ja/CONTRIBUTING.md) · [한국어](../ko/CONTRIBUTING.md) · [Nederlands](../nl/CONTRIBUTING.md) · [Polski](../pl/CONTRIBUTING.md) · [Português](../pt/CONTRIBUTING.md) · [Русский](../ru/CONTRIBUTING.md) · [Svenska](../sv/CONTRIBUTING.md) · [ไทย](../th/CONTRIBUTING.md) · [Türkçe](../tr/CONTRIBUTING.md) · [Українська](../uk/CONTRIBUTING.md) · [Tiếng Việt](../vi/CONTRIBUTING.md) · [中文](../zh/CONTRIBUTING.md)

---

# مشارکت در VDLiveUpdate

‏VDLU یک موتورِ خودبه‌روزرسانیِ flashless و تدریجی است که در ماژول‌های KernelSU/APatch/Magisk تعبیه (vendor) می‌شود.
مشارکت‌ها خوش‌آمدند.

- ابتدا [INTERFACES.md](INTERFACES.md) را بخوان: این قراردادِ درزِ میان مولفه‌هاست (قانون همگرایی). آن را تغییرناپذیر تلقی
  کن مگر آنکه یک تغییر در سراسرِ موتور، producer و WebUI هماهنگ شود.
- پیش از یک PR، سر-تا-سر آزمون کن: `producer/vdlu-keygen`، `vdlu-pack`، `vdlu-sign`، سپس موتور (`check` / `run` / `boot`).
  همچنین `sh -n engine/*.sh` و `node --check webui/vdlu.js`.
- امنیت غیرقابل‌مذاکره است: هر فیلدِ مانیفست ورودیِ خصمانه است و `validate_plan()`، fail-closed می‌ماند. کلیدِ خصوصیِ امضا هرگز
  CI یا یک دستگاه را لمس نمی‌کند.
- sh POSIX روی دستگاه (بدون bashism فراتر از `local`، بدون `jq`)، و کامنت‌ها را موجز نگه دار.
- یک تغییرِ منطقی در هر PR، و بگو چه تغییر کرد و چرا.

## تماس‌ها

- **Site:** https://vd171.ru
- **Site:** https://vd.priv8.ru
- **Site:** https://vd171.github.io/VD-Modules/
- **GitHub:** [@VD171](https://github.com/VD171)
- **XDA-Developers:** [@VD171](https://xdaforums.com/m/vd171.4699873/)
- **Telegram:** [@VD_Priv8](https://t.me/VD_Priv8)
- **Channel:** [@Priv8_VD](https://t.me/Priv8_VD)
- **Discord:** [@VD.Priv8](https://discord.com/users/1296831918989639721)
- **E-mail:** vd.priv8@pm.me

<!-- doc-footer -->

---

> _این مستندات با Claude (Anthropic) تولید شده و توسط VD171 نگهداری می‌شود. از اصلاحات و بهبودها استقبال می‌شود، به [CONTRIBUTING.md](CONTRIBUTING.md) مراجعه کنید._
