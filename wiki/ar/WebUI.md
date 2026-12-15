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

# WebUI

يرسل VDLU أداة WebUI اختيارية جاهزة للإدراج: لوحة "Updates" صغيرة لواجهة مدير روت KernelSU أو APatch. تعطي المستخدم زرّ Check، وزرّ Update now، وتوست تقدّم حيّ مع إلغاء، ولافتة إعادة تشغيل، ولوحة إعدادات، كل ذلك دون أن يلمس المستخدم طرفية قط.

وهي **JavaScript صرف**: بلا إطار عمل، بلا خطوة بناء، بلا CDN. ثلاثة ملفات:

| الملف | ما هو |
|---|---|
| `vdlu.js` | الأداة؛ تكشف `window.VDLU` |
| `vdlu.css` | أنماط التوست واللافتة واللوحة (سمة داكنة، ترث متغيّرات CSS للمضيف) |
| `demo.html` | صفحة قائمة بذاتها تحاكي جسر الجهاز، فتعمل الواجهة كلها في متصفّح عادي |

الأداة اختيارية بالكامل. يعمل [[Engine]] جيدًا بمفرده من مشغّلات الإقلاع. وWebUI مجرد وجه ودود فوقه. انظر [[Quick Start]] لربطه في وحدة.

---

## كيف تخاطب الواجهة المحرّك: جسر `ksu.exec`

لا تفعل الأداة شيئًا مميَّزًا بنفسها أبدًا. تبني أمر شِل وتسلّمه إلى جسر `ksu.exec` لمدير الروت، الذي يشغّله كروت ويُرجع stdout / stderr / رمز الخروج. كل ما تعرضه اللوحة يُقرأ مجددًا من ملفات يكتبها المحرّك.

تلفّ الأداة ذلك الجسر في دالة واحدة `exec(cmd)` تُرجع `Promise`:

- **تُحقَّق (resolves)** بـ stdout حين يخرج الأمر بـ 0
- **تُرفض (rejects)** بـ stderr (أو `rc=N`) فيما عدا ذلك

يحمل كل أمر بيئة العقد، المجمَّعة بالأداة:

```
VDLU_DIR=... MODULE_DIR=... MODID=... sh $MODULE_DIR/vdlu/update.sh <cmd>
```

بضعة استدعاءات ملموسة:

- **بدء تحديث:** يُطلق `update.sh run` في **الخلفية** (`(... &)`) كي لا تُحجَب الواجهة أبدًا بتنزيل طويل.
- **قراءة التقدّم:** استطلاع خفيف (نحو مرة في الثانية) لـ `cat $VDLU_DIR/journal.json`.
- **الإلغاء:** `touch $VDLU_DIR/cancel` (يتوقّف المحرّك عند النقطة الآمنة التالية).
- **الإعداد:** قراءة وكتابة `$VDLU_DIR/config` (key=value)، مع حفظ الترتيب والمفاتيح المجهولة ولمس المفاتيح التي غيّرها المستخدم فقط.

إن مرّر المضيف مساعديه `exec` و`toast` و`confirm` إلى `init()`، توجّه الأداة عبر طابور أوامر المضيف المتسلسل ومرئيّاته، فتبدو وتتصرّف كبقية تلك الواجهة. وإن حُذفت، ترجع الأداة إلى استدعاء `ksu.exec` مباشرة وتحقن توستها المصغّر الخاص.

---

## توست التقدّم (مع الإلغاء)

ما إن يعمل تحديث، تعرض الأداة توستًا زاويًا غير حاجب وتستطلع `journal.json`. يعكس التوست آلة حالة المحرّك:

```
PLANNED -> FETCHING -> FETCHED -> APPLYING -> APPLIED_LIVE -> (PENDING_REBOOT | DONE)
```

يرسم شريط تقدّم إضافةً إلى سطر `phase done/total - current file - bytes`، ويحمل زرّ **Cancel** طوال الوقت. وتحظى الحالات النهائية كلٌّ بمعاملتها الخاصة:

- **DONE** -> توست أخضر، "vX applied - all verified".
- **PENDING_REBOOT** -> توست أخضر إضافةً إلى لافتة إعادة تشغيل دائمة (أدناه).
- **ERROR** -> توست أحمر بالسبب من `journal.error` أو stderr، يعرض Retry. لا يزيّف النجاح أبدًا.
- **Cancelled** -> توست كهرماني، "cancelled - N/M applied, resumable"، يعرض **Resume**.
- **DEFERRED** -> توست معلومات أزرق لطيف، "download deferred, waiting for the allowed network". هذا انتظار حميد لسياسة الشبكة، لا خطأ. يُستأنف عند الفحص أو الإقلاع التالي على الشبكة الصحيحة.

الاستطلاع دفاعي. يُتجاهَل سجلّ نصف مكتوب (يكتب المحرّك بتزامن) لتلك النبضة بدل إساءة تحليله. إن غاب السجلّ بعد أن شوهد تقدّم، فهذا يعني أن الـ commit مسحه: تبلّغ الأداة DONE. إن غاب السجلّ من البداية لـ 8 نبضات، تبلّغ "no response". وإن تجمّد السجلّ على القيم نفسها لـ 20 نبضة، تفحص الأداة `lock.d` الخاص بالمحرّك: إن كان القفل حيًّا فهو مجرد جلب كتلة واحدة بطيء ويبقى التوست منتظرًا. وإن كان القفل ميتًا فقد مات التشغيل في المنتصف، فتُظهر الأداة خطأً بزرّ Resume بدل الدوران على "updating" إلى الأبد.

---

## لافتة إعادة التشغيل

بعض الملفات لا يمكن تبديلها على نظام حيّ: ملف `.so`، تراكب `/system`، `sepolicy.rule`. يُجهّز المحرّك تلك ويعلّم المعاملة `PENDING_REBOOT`. عندئذٍ تعرض الأداة **لافتة علوية دائمة**: "Reboot to activate the new `.so` (vX)". تبقى حتى تُبدَّل الملفات المُجهَّزة عند الإقلاع التالي. عند فتح WebUI يُعاد تقييم اللافتة من السجلّ، فيظلّ المستخدم الذي يغلق الواجهة ويعيد فتحها يراها. انظر [[Reboot Handling]] لما يحدث عند الإقلاع.

لاحظ أن اللافتة تنطلق من الحالة النهائية `PENDING_REBOOT`، لا من راية `reboot_pending` (التي تصير صحيحة ما إن يدخل أي ملف `.so` في الخطة). هذا يمنع ظهور اللافتة في منتصف التشغيل قبل تجهيز أي شيء فعليًا.

---

## لوحة "Updates": مفاتيح مستقلّة لكل فئة

تُصيِّر `mountUpdatesPanel(el)` لوحة الإعدادات في `<div>` فارغ يوفّره المضيف. لها ثلاثة أقسام، وكل عنصر تحكّم مستقلّ ويحفظ بنفسه:

**Actions**
- **Check for updates** -> يشغّل `check`، يعرض النتيجة سطريًا (محدَّث / أحدث من التغذية / تحديث متاح مع عدد الملفات ووسم إعادة تشغيل).
- **Update now** -> يطلق `run` إضافةً إلى توست التقدّم.

**Automation** (مفاتيح مستقلّة، كل منها يُكتب إلى `config` لحظة قلبه)
- **On WebUI open** (`auto_on_webui_open`) -> تشغيل تحديث صامت حين تُفتح الواجهة.
- **On reboot** (`auto_on_reboot`) -> التطبيق في ما قبل الزايغوت عند الإقلاع.
- **Boot retry every (s)** و**Boot retry up to (min)** -> حقلان رقميّان لإعادة محاولة جلب بيان حين يُقلع الجهاز دون اتصال.

**Source**
- `source` (عنوان التغذية URL)، و`channel` (stable / canary)، و`profile` (trusted / hardened)، ومُنتقي **Network** يُطابق إلى `net_policy` (Wi-Fi + mobile / Wi-Fi only / mobile only).

تحفظ المفاتيح والحقول الرقمية فورًا وترجع بصريًا إن فشلت الكتابة. أما حقول النص والانتقاء في قسم Source فتعلّم نفسها متّسخة وتحفظ معًا عند زرّ Save صريح. لا تعيد اللوحة كتابة إلا المفاتيح التي لمسها المستخدم، فتُحفظ أي مفاتيح إعداد مجهولة أو مستقبلية.

### سلوك الفتح التلقائي

تُستدعى `onWebUIOpen()` عند تحميل المضيف. تقيّم السجلّ (عارضةً لافتة إعادة التشغيل أو عارضةً Resume لمعاملة غير نهائية تركتها جلسة سابقة)، ثم، إن كان `auto_on_webui_open=1`، تشغّل أولًا `check()` **صامتًا**. لا ينطلق توست التقدّم الدائم و`run` الفعلي إلا حين يكون هناك تنزيل حقيقي للقيام به (`update && fetch > 0`). إن كان الجهاز محدَّثًا أو متقدّمًا على التغذية، تظهر النتيجة سطريًا في اللوحة ولا يبقى توست على الشاشة، فيكون التحديث التلقائي غير مقتحم كزرّ اليدوي.

---

## i18n (سلاسل لكل لغة)

ترجع كل سلسلة واجهة افتراضيًا إلى **الإنجليزية**، وهي الخيار المحايد للوحدات العامة متعددة اللغات. خريطة المفاتيح الكاملة تعيش في كائن `DEFAULT_I18N` في `vdlu.js` (مكشوفة أيضًا كـ `VDLU.i18n`). يتجاوز مضيف أي مجموعة فرعية من المفاتيح بتمرير خريطة إلى `init({ i18n: ... })`:

```html
<script src="i18n/pt-BR.js"></script>   <!-- defines window.VDLU_I18N_PT_BR -->
<script>
  VDLU.init({ exec: ex, moduleDir: MOD, vdluDir: VDL, modid: 'x',
              i18n: window.VDLU_I18N_PT_BR });
</script>
```

- خريطة **جزئية** مقبولة: أي مفتاح مفقود يرجع إلى الافتراضي الإنجليزي.
- تسميات المراحل والحالات تستخدم المفاتيح `ph_<phase>` و`st_<STATE>`. والبقية مفاتيح مسطّحة مثل `cancel` و`updateNow`.
- تُرسل ترجمة مشروحة (`i18n/pt-BR.js`) كقالب. ولغة جديدة هي مجرد ملف `i18n/<lang>.js` بالشكل نفسه، أو يبني المضيف الخريطة من نظام i18n الخاص به.

---

## demo.html: شغّل الواجهة بلا جهاز

يحاكي `demo.html` جسر `ksu.exec`، فيعمل نفس `vdlu.js` و`vdlu.css` تمامًا في متصفّح عادي، بلا روت وبلا هاتف:

```sh
xdg-open webui/demo.html
```

يحاكي الـ mock الأمر `update.sh` و`journal.json` متطوّرًا، وتبدّل أزراره بين السيناريوهات: تحديث حيّ وصولًا إلى DONE، وانتهاء `reboot_pending`، وخطأ في المنتصف، وتشغيل قابل للإلغاء. إنه أسرع طريقة لرؤية الواجهة والتكرار عليها، وهو ما تفحصه قبل تضمين الأداة في وحدة.

---

## ربطها في وحدة (مشغّل فتح WebUI)

يحمّل `index.html` المضيف الملفين ويستدعي ثلاث دوال:

```html
<link rel="stylesheet" href="vdlu.css">
<script src="vdlu.js"></script>
<script>
  VDLU.init({
    moduleDir: '/data/adb/modules/' + MODID,   // $MODULE_DIR (where the engine is vendored)
    vdluDir:   '/data/adb/' + MODID + '/vdlu',  // $VDLU_DIR  (Tier-2 state, outside the module dir)
    modid:     MODID,
    module:    'Demo',        // friendly name shown in the toast (default: modid)
    exec:   ex,               // optional: the host's ksu.exec wrapper
    toast:  toast,            // optional: the host's transient toast
    confirm: askConfirm       // optional: the host's modal
  });

  VDLU.onWebUIOpen();                          // the WebUI-open trigger: banner + auto-update eval
  VDLU.mountUpdatesPanel('b-updates');         // render the "Updates" tab into an empty div
</script>
```

لا يحتاج المضيف إلا أن يوفّر مسارات Tier-2 ويخصّص `<div>` فارغًا واحدًا للوحة. أما التوست واللافتة فتحقنهما الأداة في `document.body`. `onWebUIOpen()` هو مشغّل فتح WebUI: هو ما يقيّم لافتة إعادة التشغيل، ويعرض Resume عند معاملة مقطوعة، ويشغّل التحديث التلقائي الصامت حين يكون `auto_on_webui_open` مضبوطًا.

### مصدر واحد، مُعاد تضمينه بايتًا ببايت

`vdlu.js` و`vdlu.css` هما **النسخة القانونية**. وحدة تضمّن الأداة تعيد تضمين هذين الملفين دون تغيير في `webroot/` الخاص بها. ولا تحرّر نسختها الخاصة في مكانها أبدًا. تُولد ميزة جديدة في الملفات القانونية وتتدفّق للأسفل بإعادة التضمين. تحرير نسخة مُضمَّنة يُنتج انحرافًا صامتًا (حدث ذلك: نسخة عتيقة كانت تفتقد `net_policy` وتوست DEFERRED وحقول إعادة محاولة الإقلاع). حارس تكافؤ في شجرة المصدر يجد كل نسخة ويعلّم أو يعيد تضمين المنحرفة منها، مغطّيًا الأداة فقط. أما الـ keyring فله إيقاعه الخاص للتحقق-لا-النسخ.

---

### الواجهة البرمجية العامة (`window.VDLU`)

| الدالة | تفعل |
|---|---|
| `init(opts)` | تهيّئ الأداة؛ تُرجع `window.VDLU` |
| `onWebUIOpen()` | استدعِها عند التحميل: لافتة، عرض Resume، وتحديث تلقائي صامت |
| `mountUpdatesPanel(el)` | تصيّر لوحة Updates في `el` (سلسلة id أو عنصر) |
| `check()` | تشغّل `update.sh check`؛ `Promise<{update, from, to, fetch, reboot}>` |
| `startUpdate()` | تطلق `run` في الخلفية إضافةً إلى توست التقدّم مع Cancel |
| `cancel()` | تنشئ `$VDLU_DIR/cancel` (يتوقّف المحرّك عند نقطة آمنة) |
| `resume()` | تستأنف المعاملة الحالية إضافةً إلى توست |
| `refreshBanner()` | تعيد تقييم لافتة إعادة التشغيل المعلّقة الدائمة |

---

انظر أيضًا: [[Engine]] للأوامر التي تقودها الأداة، و[[Quick Start]] لخطوات التبنّي الكاملة، و[[Reboot Handling]] لما تنتظره اللافتة.
