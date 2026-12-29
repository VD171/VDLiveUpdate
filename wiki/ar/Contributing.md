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

المساهمات مرحّب بها. VDLU محرّك تحديث ذاتي تزايدي بلا فلاش،
مُضمَّن في وحدات KernelSU / APatch / Magisk. هذه الصفحة هي سير العمل التطويري
العملي. ولمعرفة كيف تتلاءم القطع، اقرأ [[Architecture]] و[[Engine]] و
[[Producer]] أولًا.

## لا شيء يُترجَم (compile)

‏VDLU سكربتات (POSIX sh، وقليل من بايثون على جانب الإصدار، وvanilla JS لـ
WebUI)، فلا توجد خطوة بناء. تتحقّق من تغيير بتشغيل خطّ الأنابيب
من طرف إلى طرف وبالفحص الثابت لكل قطعة.

## عقد الوصلة أولًا

عقد الواجهة بين المكوّنات (تواقيع CLI، وأسماء الملفات، و
مفاتيح JSON المشتركة بين المحرّك والمنتِج وWebUI) هو **قانون
التقارب**. عامله كثابت لا يتغيّر. إن مسّ تغييرك وصلة
المنتِج-المحرّك (مخطّط البيان، مخطّط السجلّ، مفاتيح الإعداد،
قاعدة التوقيع/التقنين)، **حاذِ عقد الواجهة أولًا**، ثم
غيّر الشفرة على الجانبين لتتطابق. تغيير على جانب من الوصلة دون
الآخر يكسر المتبنّين بصمت. انظر [[Producer]] لقاعدة التقنين
التي يجب أن يتّفق عليها الموقّع والمُتحقِّق بايتًا ببايت.

## اختبر من طرف إلى طرف قبل PR

شغّل المنتِج والمحرّك معًا على شجرة مؤقّتة، بالطريقة نفسها التي يفعلها
إصدار متبنٍّ:

```sh
# 1. a signing key
producer/vdlu-keygen demo /tmp/k

# 2. pack a module tree into a feed
producer/vdlu-pack /tmp/tree /tmp/feed demo 1 --version-name v1.0

# 3. sign the manifest in place
producer/vdlu-sign /tmp/feed/manifest.json /tmp/k/demo.pem demo

# 4. the signature chain, with the verifier built for the PC (needs openssl and a C compiler)
sh tools/signature-test.sh

# 5. drive the engine against the feed (source=file:///tmp/feed in the config)
VDLU_DIR=... MODULE_DIR=... MODID=demo sh engine/update.sh check   # then run / boot
```

ثم افحص كل مكوّن ثابتًا:

```sh
sh -n engine/*.sh            # POSIX sh syntax, must pass
node --check webui/vdlu.js   # WebUI JS syntax
```

وافتح `webui/demo.html` في متصفّح: فهو يحاكي جسر مدير الروت
(`ksu.exec`)، فتستطيع تجريب لوحة Updates، وتوست التقدّم، والإلغاء،
ولافتة إعادة التشغيل بلا جهاز. انظر [[WebUI]].

## قواعد البيت

- **‏POSIX sh على الجهاز.** لا تعبيرات bash تتجاوز `local`، ولا `jq`. يجب أن
  يعمل على toybox / busybox.
- **الأمان غير قابل للتفاوض.** كل حقل بيان مدخل عدائي.
  يبقى `validate_plan()` مغلقًا عند الفشل، ومفتاح التوقيع الخاص لا يلمس
  CI ولا جهازًا أبدًا. لا تُرخِ فحصًا لتمرير اختبار.
- **صرامة عند الإخفاق.** أبقِ المعاملة قابلة للاستئناف: لا شيء يبلّغ "done"
  دون إعادة تجزئة متطابقة، ولا شيء يُكتب فوقه دون نسخة احتياطية، و
  التطبيقات تبقى ذرّية.
- **جودة إصدار دائمًا.** أبقِ التعليقات موجزة، بلا تعليقات زائدة.
- **تغيير منطقي واحد لكل PR.** قل ما تغيّر ولماذا.

## رفع المشكلات (issues)

افتح مشكلة تصف ما فعلت، وما توقّعت، وما حدث.
للعلّة (bug)، أدرج معرّف الوحدة، وملف تعريف المصدر (`hardened` أو `trusted`)،
وأمر `update.sh` الذي شغّلته، وملف `journal.json` ذا الصلة (يسجّل
المرحلة والحالة والخطأ). للميزة، قل أي مكوّن تمسّ (المحرّك،
المنتِج، أو WebUI) كي يكون أثر الوصلة واضحًا مقدّمًا.
