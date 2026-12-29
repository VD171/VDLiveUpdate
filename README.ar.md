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

# VD Live Update

> **Languages:** [English](README.md) · العربية · [Čeština](README.cs.md) · [Deutsch](README.de.md) · [Español](README.es.md) · [فارسی](README.fa.md) · [Français](README.fr.md) · [हिन्दी](README.hi.md) · [Bahasa Indonesia](README.id.md) · [Italiano](README.it.md) · [日本語](README.ja.md) · [한국어](README.ko.md) · [Nederlands](README.nl.md) · [Polski](README.pl.md) · [Português](README.pt.md) · [Русский](README.ru.md) · [Svenska](README.sv.md) · [ไทย](README.th.md) · [Türkçe](README.tr.md) · [Українська](README.uk.md) · [Tiếng Việt](README.vi.md) · [中文](README.zh.md)

<p align="center">
  <img src="images/logo-wordmark.png" alt="VD Live Update" width="320">
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache--2.0-1a7f37" alt="License"></a>
  <a href="https://github.com/VD171/VDLiveUpdate/stargazers"><img src="https://img.shields.io/github/stars/VD171/VDLiveUpdate?color=d29922" alt="Stars"></a>
</p>

<p align="center">
  <a href="docs/QUICKSTART.md">Quickstart</a> ·
  <a href="docs/ENGINE.md">Engine</a> ·
  <a href="docs/PRODUCER.md">Producer</a> ·
  <a href="docs/WEBUI.md">WebUI</a> ·
  <a href="docs/INTERFACES.md">Interfaces</a> ·
  <a href="docs/AI-AGENTS.md">AI agents</a> ·
  <a href="docs/TRUST-MODEL.md">Trust model</a>
</p>

**‏VDLU** هو محرك تحديث ذاتي تزايدي بلا فلاش لوحدات **KernelSU / APatch / Magisk**. تُحدِّث الوحدة المثبّتة نفسها بجلب **الملفات التي تغيّرت فقط** (كتل معنونة بالمحتوى + ملف بيان موقَّع)، وتطبِّق الملفات الحية **دون إعادة تشغيل**، وتُجهِّز وتُؤشِّر القليل منها الذي يحتاج فعلًا إلى إعادة تشغيل (ملف `.so`، أو تراكب على `/system`، أو `sepolicy.rule`). بلا مدير جذر، وبلا إعادة تنزيل ملف `.zip` بالكامل، وبلا إعادة تشغيل إلا لتلك الملفات المُجهَّزة.

وهو مصمَّم ليُدمَج **بالاحتواء (vendored)** داخل وحدة (يُسقَط في `<module>/vdlu/`)، لا ليعمل كوحدة بذاته.

## لماذا

يُرسِل التحديث العادي للوحدة ملف `.zip` كاملًا من جديد. فبالنسبة لوحدة كبيرة يعني ذلك تنزيلًا كبيرًا من أجل بضعة أسطر متغيّرة، كما أن البيان الساكن للتحديث لا يستطيع الإشارة إلا إلى `zipUrl` واحد، فلا يمكنه خدمة النسخة (ABI، كامل مقابل lite) التي يملكها الجهاز فعلًا. يقارن VDLU الشجرة **المثبّتة** مقابل feed موقَّع ويجلب الفروق فقط، فيبقى تثبيت arm64-full على حاله arm64-full، ويبقى تثبيت lite على حاله lite، وتُطبَّق معظم التحديثات حيّة.

## كيف يعمل

- **المُنتِج (PC / الإصدار):** يحوّل `vdlu-pack` شجرة وحدة إلى feed معنون بالمحتوى (`manifest.json` + `blobs/<sha256>`، gzip، إزالة التكرار، `delete[]`)، و`vdlu-keygen` / `vdlu-sign` (ed25519)، ويُقلِّم `vdlu-gc` الكتل اليتيمة بالرجوع إلى آخر N من البيانات (آمن عند الفشل، تشغيل تجريبي افتراضيًا).
- **المحرك (الجهاز):** POSIX sh، بلا `jq`. يشغِّل `update.sh` (`check | run | resume | boot | status | cancel`) المسار DIFF -> FETCH -> APPLY -> COMMIT كمعاملة **قابلة للاستئناف** (journal)، مع تراجع وقفل `mkdir`. يُتحقَّق من التوقيع عبر `ed25519-mini` المُضمَّن (بلا `openssl` على الجهاز).
- **WebUI:** لوحة تحديثات جاهزة للإسقاط (إشعار تقدّم منبثق، إلغاء، لافتة إعادة تشغيل)، بلغة JS صِرفة.

## الملفات التعريفية (Profiles)

- ‏`trusted`: استخدام خاص، مصدر `file://` أو SSH، تحقّق بأفضل جهد (التجزئة دائمًا).
- `hardened`: استخدام عام، **التوقيع إلزامي**، والرجوع إلى إصدار أقدم محظور. البيان **مربوط بمعرِّف الوحدة**، وكل حقل يُتحقَّق منه fail-closed قبل تنزيل أي شيء.

## اعتمدْه في وحدتك

احتوِ `engine/update.sh` + `vdlu-verify` + `verify/<abi>/ed25519-mini` داخل `<module>/vdlu/`، وضمِّن **مفتاحك العام الخام 32 بايت** بوصفه `vdlu/keyring/<id>.pub`، وأضِف ملف `config` (الملف التعريفي + المصدر)، وصِل المُطلِقات (`post-fs-data.sh` قبل zygote للتحديث التلقائي عند الإقلاع، ومُطلِق فتح WebUI)، وأضِف `vdlu-pack` + `vdlu-sign` إلى إصدارك. انظر [`docs/QUICKSTART.md`](docs/ar/QUICKSTART.md) للاطّلاع على قالب مُنجَز.

## الأمان

- **كل حقل في البيان مُدخَل عدائي.** يرفض `validate_plan()` البيان كاملًا fail-closed عند أي مسار مطلق أو `..`، أو `sha256` ليس 64 خانة سداسية عشرية، أو وضع / صنف / ترميز غير صالح، **قبل** أي جلب أو تطبيق.
- **مفتاح التوقيع الخاص لا يلمس أبدًا CI ولا جهازًا**، يُضمَّن المفتاح العام الخام فقط، والتحقّق يستخدم `ed25519-mini`، لا `openssl`.
- `hardened` مغلق عند الفشل بالعكس: أي قيمة غير `trusted` الحرفية تُعامَل كأنها `hardened`، فلا يمكن لقيمة ملف تعريف تالفة أن تقبل بيانًا غير موقَّع بصمت أبدًا.
- ملفات صنف إعادة التشغيل (`.so`، تراكب `/system`، `sepolicy.rule`) **تُجهَّز أولًا، ولا تُكتَب أبدًا فوق inode حيّ**، وكل ما عداها يُطبَّق حيًّا. التطبيق الفاشل يتوقّف بدلًا من الكتابة فوق الملف دون نسخة احتياطية.

## البناء / الاختبار

كلّه سكربتات، لا شيء يحتاج إلى تصريف (compile). من طرف إلى طرف (المُنتِج + المحرك معًا):

```sh
producer/vdlu-keygen demo /tmp/k
producer/vdlu-pack /tmp/tree /tmp/feed demo 1 --version-name v1.0
producer/vdlu-sign /tmp/feed/manifest.json /tmp/k/demo.pem demo
VDLU_DIR=... MODULE_DIR=... MODID=demo sh engine/update.sh check   # then run / boot
```

‏`sh -n engine/*.sh`، و`node --check webui/vdlu.js`، وافتح `webui/demo.html` في متصفّح (يُحاكي جسر الجهاز).

## وكلاء الذكاء الاصطناعي

يُتحكَّم في المحرك بالكامل من الصدفة (`sh engine/update.sh <check|run|resume|boot|status|cancel>` يطبع حالة قابلة للقراءة آليًا)، لذا يمكن لوكيل ذكاء اصطناعي فحص التحديث وتطبيقه واستئنافه دون واجهة. عقد الوصل بين المكوّنات موثّق في [`docs/INTERFACES.md`](docs/ar/INTERFACES.md)، وتخضع تصحيحات الذكاء الاصطناعي لنفس معايير المراجعة مثل غيرها.

## التوثيق

- ‏[`INTERFACES.md`](docs/ar/INTERFACES.md): عقد الوصل بين المكوّنات (قانون التقارب، عامِله كأنه غير قابل للتغيير).
- [`ENGINE.md`](docs/ar/ENGINE.md): محرّك جهة الجهاز (`update.sh`): معاملة DIFF -> FETCH -> APPLY -> COMMIT القابلة للاستئناف.
- [`PRODUCER.md`](docs/ar/PRODUCER.md): جهة الحاسوب/الإصدار: بناء وتوقيع الخلاصة المعنونة بالمحتوى (`vdlu-pack`، `vdlu-sign`).
- [`WEBUI.md`](docs/ar/WEBUI.md): أداة لوحة التحديثات الجاهزة (إشعار التقدّم، الإلغاء، شريط إعادة التشغيل).
- [`docs/QUICKSTART.md`](docs/ar/QUICKSTART.md): دليل اعتماد خطوة بخطوة ومقتطفات التوصيل.

## انظر أيضًا

- **‏[COPG-VD](https://github.com/VD171/COPG-VD)**: انتحال شامل لبصمة الجهاز، للجهاز بأكمله مع نطاق لكل تطبيق و WebUI.
- **[VDBackup](https://github.com/VD171/VD-Backup)**: نسخ احتياطي واستعادة كاملان للتطبيقات والبيانات بصلاحية root، يُدار بالكامل من WebUI.
- **[VDdropbear](https://github.com/VD171/VD-dropbear)**: خادم SSH مستقل يعمل بصلاحية root (Dropbear).
- **[VDGoogle](https://github.com/VD171/VD-Google)**: خدمات Google الخاصة بك (RCS وWallet وشهادات Play Integrity)، تُقرأ على جهازك بصلاحية root.
- **[VDInstaller](https://github.com/VD171/VD-Installer)**: مثبّت تثبيت جانبي سلس بصلاحية root لملفات APK المفردة والمجمّعة والمقسّمة، مع مفتاح لمدقّق Play Protect وانتحال مصدر التثبيت.
- **[VDInfos](https://github.com/VD171/VD-Infos)**: مُنقّح لطرق الجهاز يقرأ كل عنصر من خلال كل طريقة قادرة على قراءته ويقارن بينها جنبًا إلى جنب.
- **[VDModules](https://github.com/VD171/VD-Modules)**: موطن وفهرس نظام VD171 البيئي لأندرويد.
- **[@VictorGabriel7Dev/build.prop](https://github.com/VictorGabriel7Dev/build.prop)**: مجموعة بيانات من بصمات `build.prop` لأجهزة Pixel (مشتق من [@T3SL4](https://github.com/0x11DFE)).
- **[@VictorGabriel7Dev/mtproto-store](https://github.com/VictorGabriel7Dev/mtproto-store)**: استخدم Telegram كمخزن كائنات من خلال أداة Go CLI صغيرة.

## جهات الاتصال

- https://vd171.ru
- https://vd.priv8.ru
- https://vd171.github.io/VD-Modules/
- **Telegram:** @VD_Priv8 https://t.me/VD_Priv8
- **Channel:** @Priv8_VD https://t.me/Priv8_VD
- **Discord:** @VD.Priv8 https://discord.com/users/1296831918989639721
- **E-mail:** vd.priv8@pm.me
- **XDA-Developers:** @VD171 https://xdaforums.com/m/vd171.4699873/
- **GitHub:** @VD171 https://github.com/VD171

## الرخصة

شيفرة VDLiveUpdate نفسها تحت **Apache-2.0**، انظر [LICENSE](LICENSE). وهي تحتوي مُحقِّق `ed25519-mini`
صغيرًا و`curl` ساكنًا لإقلاع الجلب، كلٌّ تحت رخصته الخاصة، انظر
[NOTICE.md](NOTICE.md) وملفات `PROVENANCE.json` المجاورة للملفات الثنائية المُضمَّنة.

## العلامات التجارية

‏VDLiveUpdate مشروع مستقل وغير رسمي، غير مرتبط بأي طرف ثالث ولا معتمَد منه.
"Android" علامة تجارية لـ Google LLC، و"KernelSU" و"Magisk" و"APatch" علامات أصحابها
المعنيّين. يعمل VDLU بالكامل على جهازك وعلى مضيف الإصدار الخاص بك.

## الوسوم

`VDLU` `flashless-update` `incremental-update` `KernelSU` `Magisk` `APatch` `module-update` `ed25519` `content-addressed` `OTA` `self-update` `Android` `VDLiveUpdate`

---

📣 **انضم إلى القناة للتحديثات:** @Priv8_VD https://t.me/Priv8_VD
