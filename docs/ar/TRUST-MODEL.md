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

> **Languages:** [English](../TRUST-MODEL.md) · العربية · [Čeština](../cs/TRUST-MODEL.md) · [Deutsch](../de/TRUST-MODEL.md) · [Español](../es/TRUST-MODEL.md) · [فارسی](../fa/TRUST-MODEL.md) · [Français](../fr/TRUST-MODEL.md) · [हिन्दी](../hi/TRUST-MODEL.md) · [Bahasa Indonesia](../id/TRUST-MODEL.md) · [Italiano](../it/TRUST-MODEL.md) · [日本語](../ja/TRUST-MODEL.md) · [한국어](../ko/TRUST-MODEL.md) · [Nederlands](../nl/TRUST-MODEL.md) · [Polski](../pl/TRUST-MODEL.md) · [Português](../pt/TRUST-MODEL.md) · [Русский](../ru/TRUST-MODEL.md) · [Svenska](../sv/TRUST-MODEL.md) · [ไทย](../th/TRUST-MODEL.md) · [Türkçe](../tr/TRUST-MODEL.md) · [Українська](../uk/TRUST-MODEL.md) · [Tiếng Việt](../vi/TRUST-MODEL.md) · [中文](../zh/TRUST-MODEL.md)

---

# سياسة الأمان ونموذج الثقة

يطبّق VDLiveUpdate (VDLU) **تحديثات root بلا فلاش (flashless)** على وحدة حيّة: يكتب
في `/data/adb/modules/<mod>` ويبدّل `.so` خاصًّا بـ Zygisk عند الإقلاع. كلّ حقل في
مانيفست مجلوب (`path`، `sha256`، `delete[]`، `mode`، ...) هو **مُدخَل عدائي**. تغذية
مسمومة أو MITM يسلّمه. هذه الصفحة هي نموذج الثقة وسياسة الإفصاح المسؤول. للاطّلاع على
عقد التقارب الكامل راجع [`INTERFACES.md`](INTERFACES.md)، وبواطن المحرّك/المنتِج في
[`ENGINE.md`](ENGINE.md) و[`PRODUCER.md`](PRODUCER.md)، وصفحة الويكي
**Security-and-Trust-Model** تحمل النموذج نفسه للقرّاء خارج المستودع.

## النسخ المدعومة

تهبط إصلاحات الأمان في أحدث `ENGINE_VERSION`، ومانيفست موقّع يعلن الحدّ الأدنى من المحرّك الذي
يحتاجه عبر `engine_min`، والمحرّك على الجهاز يرفض مانيفستًا يطلب أكثر مما يطبّقه. يُتوقَّع من
المحرّكات المُضمَّنة الأقدم أن تُعاد vendorتها (**re-vendor**) لتلتقط إصلاحًا، لا أن تُرقَّع في مكانها.

| ENGINE_VERSION | الحالة |
|---|---|
| 7 (الحالي) | مدعوم - لا تُرجِع أبداً وحدة متقدّمة على التغذية (الـ `versionCode` المثبّت حيّاً يضع أرضية لنسخة "from")، إصلاح ذاتي عند الإقلاع لخطة downgrade قديمة |
| 6 | مُتجاوَز - إصلاح ذاتي عند الإقلاع لِـ journal بـ `target <= 0` قديم (الأساس 0 الذي خلّفه stub محذوف لم يَعُد يُحرّك أي واجهة أو إجراء إقلاع) |
| 5 | مُتجاوَز - استبعاد مرساة الثقة جهة المحرّك (يُتجاهَل دليل `vdlu/` حتى لو حملته تغذية)، أسقف 128 MiB لكلّ ملف / 2 MiB للمانيفست |
| 4 | مُتجاوَز - قائمة سماح `key_id`، رفض مسارات dot-segment/trailing-slash، أسقف حجم، قفل وقت الفحص |
| <= 3 | غير مدعوم - أعِد vendorة المحرّك الحالي |

أيّ تغيير في تحقّق المحرّك أو منطق الـ apply يرفع `ENGINE_VERSION`.

## الإبلاغ عن ثغرة

أبلِغ بشكل خاص. **لا** تفتح issue أو PR أو منشور منتدى عموميًّا لأجل خلل أمني.
استخدم جهات اتصال المشروع (راجع [`CONTRIBUTING.md`](../CONTRIBUTING.md)):

- Telegram: **@VD_Priv8** (https://t.me/VD_Priv8)
- القناة: **@Priv8_VD** (https://t.me/Priv8_VD)
- البريد: **vd.priv8@pm.me**

رجاءً ضمّن إصدار المحرّك، و`profile` المستخدَم، ومانيفستًا أو تغذية تعيد إنتاج المشكلة.
تُشحَن الإصلاحات بوصفها `ENGINE_VERSION` جديدًا مع مدخلة في `CHANGELOG.md`، ونسّق توقيت
الإفصاح على خيط الإبلاغ.

## نموذج الثقة

- **توقيعات ed25519 منفصلة (detached).** يوقّع المنتِج المانيفست القانوني على الحاسوب
  (openssl)، والجهاز يتحقّق بالـ `ed25519-mini` المضمّن، **بلا openssl على الجهاز**. الرسالة
  الموقَّعة هي sha256 بالست عشري للمانيفست دون حقله `sig` (المفاتيح مرتّبة، مضغوط، UTF-8)،
  فيشتقّ التوقيع والتحقّق البايتات نفسها على بيئتَي تشغيل بلا مكتبة JSON على الجهاز.
- **الـ Keyring = مفاتيح عامة RAW بطول 32 بايت**، فلاش-فقط. keyring الجهاز يشحن `<key_id>.pub`
  كالمفتاح الخام بطول 32 بايت (أبدًا الـ PEM)، و`vdlu-pack` **يستبعد** الـ keyring وثنائيّات
  `verify/` من التغذية، فلا يقدر مانيفست أبدًا على إعادة كتابة مرساة الثقة على الجهاز عبر الشبكة.
- **استبعاد مرساة الثقة جهة المحرّك (VDLU#2).** بمعزل عن الاستبعاد جهة المنتِج أعلاه، فإنّ
  المحرّك على الجهاز **يتجاهل** كلّ مسار `vdlu/` (`update.sh`، `vdlu-verify`، `verify/*`،
  `keyring/*`، config) في خطّة مجلوبة. لا يجلبها ولا يطبّقها ولا يحذفها أبدًا، حتى لو حملتها
  تغذية. التغذية المنشورة تشحن شجرة الوحدة كاملةً، بما فيها `vdlu/`، فيُسقِط المحرّك تلك المسارات
  بصمت بدل رفض المانيفست: تظلّ الوحدة تُحدَّث، ولا تتغيّر مرساة الثقة إلا بإعادة فلاش موقّعة كاملة.
  ومفتاح توقيع واحد مسرَّب لم يعد قادرًا على تبديل المتحقِّق أو مفتاح التوقيع عبر الشبكة والإبقاء على
  الـ root.
- **قائمة سماح `key_id` لتحديث الوحدة (fail-closed، قبل اختيار pubkey).** قد يحمل keyring بشكل
  مشروع أكثر من مفتاح (مثلًا مفتاح fingerprint-feed أدنى ثقة إلى جانب مفتاح الإصدار). قبل أن
  يُختار `<key_id>.pub` أصلًا، يرفض `verify_manifest` أيّ مانيفست لا يكون `key_id` الخاص به ضمن
  قائمة السماح المضبوطة، في **كلا** الـ profiles، ويعكس المجموعة المحلولة إلى `vdlu-verify` عبر
  `VDLU_KEYID_ALLOW`. هذا يغلق تجاوزًا كان فيه مفتاح أدنى ثقة مسرَّب قد يوقّع لولاه تحديث root
  كامل بلا فلاش. آمن افتراضيًا حين لا يُضبَط `key_id`: keyring **بمفتاح واحد** يُثبَّت تلقائيًا على
  ذلك المفتاح الوحيد، وkeyring **متعدّد المفاتيح** يُرفَض حتى يُثبَّت `key_id` (مفصولًا بفواصل للتدوير).

- **جذر ثقة fingerprint-feed مسار منفصل ومثبَّت** بمفتاحه الخاص، ولا يُبلَغ أبدًا عبر مسار تحديث
  الوحدة أعلاه.
- **الـ Baseline بذرة محلية موثوقة.** يصل `baseline.json` داخل الـ zip المفلَّش (حدّ ثقة
  التثبيت)، فهو غير موقّع وبلا مفتاح و**لا** يمرّ عبر `vdlu-verify`، وحده مانيفست **مجلوب** من
  التغذية يُتحقَّق منه. هذا يُبقي مفتاح التوقيع خارج CI.

## ضمانات fail-closed

- **`validate_plan` يجري قبل أيّ جلب أو تطبيق.** في `do_diff`، بنمط fail-closed، يرفض المانيفست
  **كلّه** إن كان أيّ `path` مطلقًا، أو احتوى مقطع `..` أو `.`، أو انتهى بـ `/`، أو حمل محرف
  تحكّم، أو إن كان أيّ `sha256` ليس `^[0-9a-f]{64}$`، أو إن كان أيّ `mode`/`class`/`enc` غير
  صالح. لا يصل حقل عدائي إلى shell، و`cmd_check` لا يحمل أيّ استيفاء `system()`.
- **احتواء المسار.** كلّ كتابة وحذف محصوران في `MODULE_DIR` عبر `contained()`: الـ apply والـ
  delete و`stage_file` الخاص بالإقلاع كلّها تمرّ بالحارس نفسه. الروابط الرمزية في الشجرة يتخطّاها
  المنتِج (لا تسرّب أبدًا محتوى من خارجها).
- **profilان، fail-closed بالعكس.** `trusted` (خاص، مصدر مُجهَّز عبر SSH) هو **الوحيد** الذي يفعّل
  التحقّق ببذل أفضل جهد، و**أيّ** قيمة أخرى (بما في ذلك خطأ طباعي، أو مسافة/CR لاحقة، أو اختلاف
  حالة الأحرف) تُعامَل كـ `hardened`، حيث التوقيع الصالح **إلزامي** والفشل يُجهض. `sha256` كلّ
  blob يُفحَص في كلا الـ profiles.
- **توقيع + تجزئة قبل أيّ تنفيذ أداة.** الـ `curl` الثابت المجلوب يعمل كـ root، لذا يتحقّق
  `install-tool` من توقيع tools-manifest (ed25519-mini، إلزامي في **أيّ** profile) ومن تجزئة
  الـ curl **قبل** تثبيته وتنفيذه. sig+hash قبل exec يغلق الـ RCE.
- **معاملة قابلة للاستئناف وآمنة بالتثبيت (pin).** المانيفست الجاري مثبَّت في `target.json`.
  وتعطّلٌ أو فقدانُ شبكةٍ أو إقلاعٌ يستأنف من الـ journal دون إعادة تقرير الخطّة. الـ downgrade محجوب
  (`version` رتيبة التزايد)، وحقل `module` الموقَّع يجب أن يساوي `MODID`، و`delete[]` لا يجري إلا
  عند `finalize_done` (`PENDING_REBOOT` لا يحذف شيئًا). لا شيء "مُنجَز" أبدًا بلا إعادة تجزئة
  كاملة، ولا يُكتَب فوق شيء بلا نسخة احتياطية `rollback/<v>/` أولًا.

## التصليب (دفاع في العمق)

- **أسقف الحجم.** المانيفست، وtools-manifest، ومسار تنزيل `wget`/`head -c` بلا curl، كلّها
  محدودة قبل القراءة (مضادّ OOM / مضادّ إغراق). الـ blob يفشل في طوره بعد 3 محاولات. والأسقف هي **128 MiB لكلّ ملف** (`MAX_FILE_BYTES`) و**2 MiB للمانيفست** (`MAX_MANIFEST_BYTES`)، مفروضة في `update.sh` ومنعكسة في `vdlu-verify`.
- **قفل وقت الفحص.** `check` يأخذ mkdir-lock قبل إعادة بناء دليل عمله، فلا يستطيع run متزامن أن
  يسابقه.
- **احتواء التجهيز (staging).** لـ `stage_file` حارس `contained()` نفسه الذي لبدائيّات الـ apply
  الحيّة، فلا يستطيع مسار reboot-hard مُجهَّز أن يفرّ من `MODULE_DIR` أيضًا.
- **TLS دفاع في العمق، لا جذر الثقة.** الـ curl الثابت يستخدم mbedTLS مع متجر ثقة Android
  (`--capath`، تجاوز `ca_path`)، فضمان السلامة هو توقيع ed25519، وفحص الشهادة طبقة ثانية.

## انظر أيضًا

- [`INTERFACES.md`](INTERFACES.md) - عقد التقارب الثابت (§5 config، §6 التوقيع، §11 toolchain).
- [`ENGINE.md`](ENGINE.md) - المحرّك جهة الجهاز وآلة حالته.
- [`PRODUCER.md`](PRODUCER.md) - الحزم والتوقيع والتقنين وتدوير المفاتيح.
- الويكي: **Security-and-Trust-Model**.

<!-- doc-footer -->

---

> _تم إنشاء هذا التوثيق باستخدام Claude (Anthropic) ويتولى صيانته VD171. التصحيحات والتحسينات مرحّب بها، راجع [CONTRIBUTING.md](CONTRIBUTING.md)._
