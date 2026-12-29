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

> **Languages:** [English](../QUICKSTART.md) · العربية · [Čeština](../cs/QUICKSTART.md) · [Deutsch](../de/QUICKSTART.md) · [Español](../es/QUICKSTART.md) · [فارسی](../fa/QUICKSTART.md) · [Français](../fr/QUICKSTART.md) · [हिन्दी](../hi/QUICKSTART.md) · [Bahasa Indonesia](../id/QUICKSTART.md) · [Italiano](../it/QUICKSTART.md) · [日本語](../ja/QUICKSTART.md) · [한국어](../ko/QUICKSTART.md) · [Nederlands](../nl/QUICKSTART.md) · [Polski](../pl/QUICKSTART.md) · [Português](../pt/QUICKSTART.md) · [Русский](../ru/QUICKSTART.md) · [Svenska](../sv/QUICKSTART.md) · [ไทย](../th/QUICKSTART.md) · [Türkçe](../tr/QUICKSTART.md) · [Українська](../uk/QUICKSTART.md) · [Tiếng Việt](../vi/QUICKSTART.md) · [中文](../zh/QUICKSTART.md)

---

# دليل البدء السريع لتبنّي VDLU

قائمة تحقّق جاهزة للّصق لتضمين (vendor) **VDLiveUpdate** داخل وحدة. VDLU ليس وحدة بذاته: يُوضَع
في `<module>/vdlu/` ويُشحَن داخل zip وحدتك. للاطّلاع على الأساس المنطقي الكامل راجع
[`INTERFACES.md`](INTERFACES.md) (عقد التقارب)، و[`ENGINE.md`](ENGINE.md)
و[`PRODUCER.md`](PRODUCER.md) و[`WEBUI.md`](WEBUI.md).

استبدِل `<id>` بمعرّف مفتاح التوقيع لديك، و`<abi>` بالـ ABI(s) التي تشحنها على الجهاز
(`arm64-v8a`، `armeabi-v7a`، `x86_64`، `x86`)، و`<module>` بشجرة وحدتك.

## التخطيط المستهدف

هذه هي شجرة `vdlu/` بالضبط التي تحملها الوحدة بعد التبنّي:

```
<module>/
├── module.prop
├── post-fs-data.sh            # pre-zygote trigger: sh "$MODDIR/vdlu/update.sh" boot
├── webroot/
│   └── index.html             # your WebUI, wiring the Updates panel (step 5)
└── vdlu/
    ├── update.sh              # the engine (vendored byte-for-byte)
    ├── vdlu-verify            # ed25519 verify shim (device-side, no openssl)
    ├── verify/
    │   └── <abi>/ed25519-mini # per-ABI verifier binary
    ├── keyring/
    │   └── <id>.pub           # RAW 32-byte public key (NEVER the PEM)
    ├── config.default         # profile + source + automation defaults
    └── baseline.json          # install seed (unsigned, keyless)
```

الحالة المتغيّرة للمحرّك (`config`، `current.json`، journal، lock) تعيش في Tier-2،
`/data/adb/<modid>/vdlu/`، خارج دليل الوحدة، و`config.default` يبذرها عند أوّل تشغيل.

## 1. تضمين المحرّك

انسخ المحرّك، وshim التحقّق، والمتحقّق per-ABI إلى `<module>/vdlu/`:

```sh
mkdir -p <module>/vdlu/verify
cp engine/update.sh      <module>/vdlu/update.sh
cp engine/vdlu-verify    <module>/vdlu/vdlu-verify
cp -r verify/ed25519-mini/<abi> <module>/vdlu/verify/<abi>      # ed25519-mini per ABI
```

اشحن فقط الـ ABIs التي تدعمها، و`customize.sh` يمكنه تقليم `verify/` إلى ABI الجهاز وقت
التثبيت.

## 2. توليد مفتاح توقيع (مرّة واحدة)

```sh
producer/vdlu-keygen <id> ./keys
```

يُصدِر هذا `<id>.pem` (خاص، أبقِه بعيدًا عن كلّ جهاز وعن أيّ دفع (push) إلى مستودع)، و`<id>.pub`
(PEM، جهة الحاسوب فقط) و`<id>.pub.raw` (RAW بطول 32 بايت، لـ keyring الجهاز).

## 3. تضمين المفتاح العام الخام

يحمل keyring الجهاز المفتاح **RAW بطول 32 بايت**، وليس الـ PEM أبدًا (`ed25519-mini` لا يقدر على قراءة
PEM):

```sh
mkdir -p <module>/vdlu/keyring
cp ./keys/<id>.pub.raw <module>/vdlu/keyring/<id>.pub
```

الـ keyring مستقرّ عبر الإصدارات (لا يتغيّر إلا عند تدوير المفتاح): عند إعادة الـ vendor،
**تحقَّق، لا تكتب فوقه**.

## 4. كتابة الـ config

اشحن `config.default` في `<module>/vdlu/` (يبذر `config` في Tier-2 عند أوّل تشغيل):

```
auto_on_reboot=1
auto_on_webui_open=1
source=https://<user>.github.io/<repo>/<module>
channel=stable
# public feed: signature mandatory, downgrade blocked
profile=hardened
net_policy=any
pubkey_dir=keyring
# apply_busy_file=/data/adb/<modid>/.busy   # OPT-IN: defer APPLY while this path exists (e.g. a running backup)
```

استخدم `profile=trusted` فقط لمصدر `file://`/SSH خاص (التحقّق ببذل أفضل جهد، لكن sha256 كلّ blob
يُفحَص دائمًا). أيّ قيمة غير الحرفية `trusted` تُعامَل كـ `hardened` (fail-closed).

## 5. توصيل المحفّزات (triggers)

**عند الإقلاع** (`auto_on_reboot`): نادِ المحرّك pre-zygote من `post-fs-data.sh` كي تبدَّل الملفات
المُجهَّزة (`.so`، أو overlay لـ `/system`، أو `sepolicy.rule`) دون إقلاع إضافي:

```sh
# <module>/post-fs-data.sh
MODDIR=${0%/*}
export MODID=<module> MODULE_DIR="$MODDIR" VDLU_DIR=/data/adb/<module>/vdlu
[ -s "$VDLU_DIR/config" ] || { mkdir -p "$VDLU_DIR" && cp "$MODDIR/vdlu/config.default" "$VDLU_DIR/config"; } 2>/dev/null
# auto_on_reboot=0 means "do not look for updates at boot". Files already staged by an update the user asked for are
# always swapped in, or they would wait forever. A failed update waits for the user.
pending=0
grep '"reboot_pending":true' "$VDLU_DIR/journal.json" 2>/dev/null | grep -qv '"state":"ERROR"' && pending=1
if [ "$pending" = 1 ] || grep -q '^auto_on_reboot=1' "$VDLU_DIR/config" 2>/dev/null; then
	sh "$MODDIR/vdlu/update.sh" boot &
	engine=$!
	# Staged files must land before zygote and need no network: wait for them, but never more than 6 s, because every
	# module shares the time the manager allows here. Any other boot may wait for the network, so it is not waited for.
	n=0
	while [ "$pending" = 1 ] && kill -0 "$engine" 2>/dev/null && [ "$n" -lt 60 ]; do sleep 0.1; n=$((n + 1)); done
fi
```

**عند فتح الـ WebUI** (`auto_on_webui_open`): صِل لوحة Updates الجاهزة في `webroot/index.html`:

```html
<link rel="stylesheet" href="vdlu.css">
<script src="vdlu.js"></script>
<script>
  VDLU.init({
    moduleDir: '/data/adb/modules/' + MODID,
    vdluDir:   '/data/adb/' + MODID + '/vdlu',
    modid:     MODID,
    module:    'YourModule'
  });
  VDLU.onWebUIOpen();                                             // evaluates journal + banner + auto_on_webui_open
  VDLU.mountUpdatesPanel(document.getElementById('b-updates'));  // the "Updates" tab
</script>
```

‏(`vdlu.js` / `vdlu.css` مُضمَّنان من `webui/`، ويمكن إضافة ترجمة بـ
`i18n: window.VDLU_I18N_<LANG>`.)

## 6. توقيع التغذية في سير عمل الإصدار لديك

في كلّ إصدار، احزم شجرة الوحدة النهائية ووقّع المانيفست. أبقِ المفتاح الخاص على جهاز المشغّل،
ولا تضعه أبدًا في CI:

```sh
producer/vdlu-pack  <module>  ./out  <module> <versionCode> --channel stable \
                    [--prev ./prev/manifest.json]        # delete[] = paths gone since prev
producer/vdlu-sign  ./out/manifest.json  ./keys/<id>.pem  <id>
# publish ./out/{manifest.json,blobs/} to <source>
```

## 7. شحن الـ baseline

ولّد `baseline.json` فوق الشجرة المشحونة وضعه في `<module>/vdlu/baseline.json`. يبذر
`current.json` عند تثبيت جديد ليولد الجهاز "محدَّثًا" (بلا إعادة جلب). هو **بذرة محلية موثوقة**:
غير موقّع وبلا مفتاح، فيستطيع CI بناءه دون أن يمسّ مفتاح التوقيع أبدًا:

```sh
producer/vdlu-pack  <module>  ./seed  <module> <versionCode>
cp ./seed/manifest.json <module>/vdlu/baseline.json
```

غير قاتل إن غاب (يبدأ الجهاز ببساطة من `0` عند أوّل تحديث).

إن كنت تنشر أيضًا ملف `.zip` من نوع lite أو خاصًا بـ ABI واحد، فأضف إليه `vdlu/omit` بالمسارات التي يتركها، مسار في كل سطر، كي يُبقيه التحديث عبر التغذية lite. انظر [`INTERFACES.md`](INTERFACES.md) القسم 3.

## 8. التنظيف عند إلغاء التثبيت

يقع مجلد الحالة خارج الوحدة، لذلك لا يحذفه المدير مع الوحدة. من دون تنظيف تبقى نسخ rollback وذاكرة التنزيل المؤقتة و journal على الجهاز، وأي تثبيت لاحق سيعدّ هذا الـ journal خاصًا به. أضف هذا إلى `uninstall.sh`:

```sh
VDLU_DIR=/data/adb/<module>/vdlu
case "${VDLU_DIR:-}" in
  /data/adb/?*/vdlu)
    if [ -d "$VDLU_DIR" ] && [ ! -L "$VDLU_DIR" ]; then
      for _v in "$VDLU_DIR"/* "$VDLU_DIR"/.[!.]* "$VDLU_DIR"/..?*; do
        [ -e "$_v" ] || [ -L "$_v" ] || continue
        [ "${_v##*/}" = config ] || rm -rf "$_v"
      done
    fi ;;
esac
```

يحفظ `config` اختيارات المستخدم، ولذلك هو الشيء الوحيد الذي يبقى.

---

هذا كلّ التبنّي. يجب أن يمرّ `sh -n <module>/vdlu/update.sh`. اختبر المنتِج والمحرّك من طرف إلى
طرف كما هو موضَّح في [`PRODUCER.md`](PRODUCER.md) وفي README الجذر قبل أن تشحن.

<!-- doc-footer -->

---

> _تم إنشاء هذا التوثيق باستخدام Claude (Anthropic) ويتولى صيانته VD171. التصحيحات والتحسينات مرحّب بها، راجع [CONTRIBUTING.md](CONTRIBUTING.md)._
