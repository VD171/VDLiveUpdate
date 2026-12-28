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

> **Languages:** [English](../TRUST-MODEL.md) · [العربية](../ar/TRUST-MODEL.md) · [Čeština](../cs/TRUST-MODEL.md) · [Deutsch](../de/TRUST-MODEL.md) · [Español](../es/TRUST-MODEL.md) · فارسی · [Français](../fr/TRUST-MODEL.md) · [हिन्दी](../hi/TRUST-MODEL.md) · [Bahasa Indonesia](../id/TRUST-MODEL.md) · [Italiano](../it/TRUST-MODEL.md) · [日本語](../ja/TRUST-MODEL.md) · [한국어](../ko/TRUST-MODEL.md) · [Nederlands](../nl/TRUST-MODEL.md) · [Polski](../pl/TRUST-MODEL.md) · [Português](../pt/TRUST-MODEL.md) · [Русский](../ru/TRUST-MODEL.md) · [Svenska](../sv/TRUST-MODEL.md) · [ไทย](../th/TRUST-MODEL.md) · [Türkçe](../tr/TRUST-MODEL.md) · [Українська](../uk/TRUST-MODEL.md) · [Tiếng Việt](../vi/TRUST-MODEL.md) · [中文](../zh/TRUST-MODEL.md)

---

# سیاستِ امنیت و مدلِ اعتماد

VDLiveUpdate (VDLU) **به‌روزرسانی‌های root flashless** را روی یک ماژولِ زنده اعمال می‌کند: در
`/data/adb/modules/<mod>` می‌نویسد و یک `.so`ِ Zygisk را هنگام boot swap می‌کند. هر فیلدِ یک
مانیفستِ واکشی‌شده (`path`، `sha256`، `delete[]`، `mode`، ...) یک **ورودیِ خصمانه** است. یک
feedِ مسموم یا یک MITM آن را تحویل می‌دهد. این صفحه مدلِ اعتماد و سیاستِ افشای مسئولانه است.
برای قراردادِ کاملِ درز نگاه کنید به [`INTERFACES.md`](INTERFACES.md)، و بواطنِ engine/producer در
[`ENGINE.md`](ENGINE.md) و [`PRODUCER.md`](PRODUCER.md)، و صفحه‌ی ویکیِ
**Security-and-Trust-Model** همین مدل را برای خوانندگانِ بیرونِ مخزن حمل می‌کند.

## نسخه‌های پشتیبانی‌شده

رفع‌های امنیتی در تازه‌ترین `ENGINE_VERSION` فرود می‌آیند، و یک مانیفستِ امضاشده حداقلِ موتوری را که
نیاز دارد از طریقِ `engine_min` اعلام می‌کند، و موتورِ روی دستگاه مانیفستی را که بیش از آنچه
پیاده کرده بخواهد رد می‌کند. انتظار می‌رود موتورهای vendorشده‌ی قدیمی‌تر برای برداشتنِ یک رفع
**re-vendor** شوند، نه اینکه درجا patch شوند.

| ENGINE_VERSION | وضعیت |
|---|---|
| 13 (جاری) | پشتیبانی‌شده: هر `run`/`resume` در یک وضعیت پایانی ژورنال تمام می‌شود (`ERROR` همراه با دلیل، `DONE` یا `DEFERRED`)، درخواست لغو همراه با تراکنش خودش منقضی می‌شود، و محافظت‌های نسخهٔ یکسان و بازگشت به نسخهٔ قدیمی‌تر حتی بدون `current.json` برقرارند |
| 12 | جایگزین‌شده: یک `run` یا `boot` که چیزی برای اعمال ندارد دیگر ژورنال را در `DIFFING` رها نمی‌کند، و قفلی که فرایند دیگری همان لحظه در حال گرفتن آن است هرگز قدیمی به حساب نمی‌آید |
| 11 | جایگزین‌شده: فیدی که `version` آن با `versionCode` نصب‌شده برابر است هرگز دوباره روی درخت زنده اعمال نمی‌شود (`validate_meta` مقدار به‌روز را برمی‌گرداند، برای هر دو پروفایل trusted و hardened)، پس فیدی با همان نسخه نمی‌تواند دوباره هش کند و تغییری روی دستگاه را بازنویسی کند؛ انتشارها تغییرناپذیرند و همیشه versionCode را بالا می‌برند، پس فیدی با همان نسخه هرگز یک به‌روزرسانیِ روبه‌جلوی مشروع نیست |
| 10 | جایگزین‌شده: `clear_stale_journal` اکنون در ابتدای run/resume هم اجرا می‌شود (نه فقط هنگام بوت)، پس ماژولی که به `versionCode` بالاتر ری‌فلش شده پیش از ری‌بوت یک پلنِ downgrade کهنه را از سر نمی‌گیرد (پنجره‌ی بازگشت جلوتر از فید پیش از ری‌بوت را می‌بندد) |
| 9 | جایگزین‌شده: فعل `check` همیشه JSON قابل تجزیه برمی‌گرداند (`busy`/`offline`/`check_failed`، هرگز پاسخ خالی) و زمان دریافت manifest را محدود می‌کند، پس WebUI در حین یک check همزمان پاسخ‌گو می‌ماند |
| 8 | جایگزین‌شده: کاهش پلن آگاه از ABI (مسیرهای ABIهای دیگر را کنار می‌گذارد تا نصبِ هرس‌شده برای هر ABI درخت universal-full را دوباره دریافت نکند، یک کاهش خالص پس از `validate_plan`، ایمن-در-خطا وقتی ABI دستگاه قابل تشخیص نیست) |
| 7 | جایگزین‌شده: هرگز ماژولی که از فید جلوتر است را برنگردان (`versionCode` نصب‌شده‌ی زنده کفِ نسخه‌ی "from" را تعیین می‌کند)، خودترمیمی هنگام بوت برای یک پلنِ downgrade کهنه |
| 6 | جایگزین‌شده: خودترمیمی هنگام بوت برای journal کهنه با `target <= 0` (baseline 0 که یک stub حذف‌شده جا گذاشته دیگر هیچ UI یا کنش بوت را به راه نمی‌اندازد) |
| 5 | جایگزین‌شده: کنارگذاریِ لنگرِ اعتماد در سمتِ موتور (دایرکتوریِ `vdlu/` نادیده گرفته می‌شود حتی اگر یک feed آن را حمل کند)، سقفِ 128 MiB برای هر فایل / 2 MiB برای مانیفست |
| 4 | جایگزین‌شده: فهرست مجازِ `key_id`، ردِ path‌های dot-segment/trailing-slash، سقف‌های اندازه، قفلِ check-time |
| <= 3 | بدون پشتیبانی: موتورِ جاری را re-vendor کن |

هر تغییر در تاییدِ موتور یا منطقِ apply، `ENGINE_VERSION` را بالا می‌برد.

## گزارشِ یک آسیب‌پذیری

خصوصی گزارش بده. برای یک باگِ امنیتی یک issue، PR یا پستِ انجمنِ عمومی **باز نکن**. از
تماس‌های پروژه استفاده کن (نگاه کنید به [`CONTRIBUTING.md`](../CONTRIBUTING.md)):

- Telegram: **@VD_Priv8** (https://t.me/VD_Priv8)
- کانال: **@Priv8_VD** (https://t.me/Priv8_VD)
- ایمیل: **vd.priv8@pm.me**

لطفاً نسخه‌ی موتور، `profile`ِ در استفاده، و یک مانیفست یا feed که مسئله را بازتولید کند بگنجان.
رفع‌ها به‌صورتِ یک `ENGINE_VERSION`ِ تازه با یک ورودی در `CHANGELOG.md` عرضه می‌شوند، و زمان‌بندیِ
افشا را روی رشته‌ی گزارش هماهنگ کن.

## مدلِ اعتماد

- **امضاهای ed25519ِ جدا (detached).** producer، مانیفستِ canonical را روی PC امضا می‌کند
  (openssl)، دستگاه با `ed25519-mini`ِ تعبیه‌شده تایید می‌کند، **بدون openssl روی دستگاه**.
  پیامِ امضاشده همان sha256 هگزِ مانیفست بدونِ فیلدِ `sig`ِ آن است (کلیدها مرتب، فشرده، UTF-8)،
  پس امضا و verify روی دو runtime همان بایت‌ها را بدونِ کتابخانه‌ی JSON روی دستگاه مشتق می‌کنند.
- **keyring = pubkeyهای RAWِ ۳۲ بایتی**، فقط-فلش. keyringِ دستگاه `<key_id>.pub` را به‌صورتِ کلیدِ
  rawِ ۳۲ بایتی عرضه می‌کند (هرگز PEM)، و `vdlu-pack`، keyring و باینری‌های `verify/` را از feed
  **کنار می‌گذارد**، پس یک مانیفست هرگز نمی‌تواند لنگرِ اعتمادِ روی دستگاه را از طریقِ شبکه بازنویسی کند.
- **کنارگذاریِ لنگرِ اعتماد در سمتِ موتور (VDLU#2).** مستقل از کنارگذاریِ سمتِ producerِ بالا، موتورِ
  روی دستگاه هر pathِ `vdlu/` (`update.sh`، `vdlu-verify`، `verify/*`، `keyring/*`، config) را در یک
  planِ واکشی‌شده **نادیده می‌گیرد**. هرگز آن‌ها را واکشی، اعمال، یا حذف نمی‌کند، حتی اگر یک feed آن‌ها
  را حمل کند. یک feedِ منتشرشده کلِ درختِ ماژول، از جمله `vdlu/`، را عرضه می‌کند، پس موتور به‌جای ردِ
  مانیفست آن path‌ها را بی‌صدا کنار می‌گذارد: ماژول همچنان به‌روز می‌شود، و لنگرِ اعتماد تنها از طریقِ یک
  فلشِ مجددِ کاملِ امضاشده تغییر می‌کند. یک کلیدِ امضای نشت‌یافته‌ی تنها دیگر نمی‌تواند تأییدکننده یا
  کلیدِ امضا را از طریقِ شبکه عوض کند و root را ماندگار نگه دارد.
- **فهرست مجازِ `key_id`ِ module-update (fail-closed، پیش از انتخابِ pubkey).** یک keyring ممکن است
  مشروعاً بیش از یک کلید حمل کند (مثلاً یک کلیدِ fingerprint-feedِ کم‌اعتمادتر در کنارِ کلیدِ
  release). پیش از آنکه `<key_id>.pub` اصلاً انتخاب شود، `verify_manifest` هر مانیفستی را که
  `key_id`ِ آن در فهرستِ مجازِ پیکربندی‌شده نباشد، در **هر دو** profiles رد می‌کند، و مجموعه‌ی
  حل‌شده را از طریقِ `VDLU_KEYID_ALLOW` به `vdlu-verify` منعکس می‌کند. این یک دور زدن را می‌بندد که
  در آن یک کلیدِ کم‌اعتمادترِ نشت‌یافته می‌توانست وگرنه یک به‌روزرسانیِ کاملِ flashless root را امضا
  کند. در حالتِ تنظیم‌نشده به‌طورِ پیش‌فرض امن: یک keyringِ **تک‌کلیدی** به‌طورِ خودکار به همان یک
  کلید پین می‌شود، و یک keyringِ **چندکلیدی** تا پین‌شدنِ `key_id` رد می‌شود (برای چرخش با کاما جدا).
- **ریشه‌ی اعتمادِ fingerprint-feed یک pathِ جدا و پین‌شده** با کلیدِ خودش است، و هرگز از طریقِ
  pathِ module-updateِ بالا قابلِ دسترسی نیست.
- **baseline یک بذرِ محلیِ موردِ اعتماد است.** `baseline.json` درونِ zipِ فلش‌شده می‌آید (مرزِ
  اعتمادِ نصب)، پس بدون امضا و بدون کلید است و از `vdlu-verify` **نمی‌گذرد**، و تنها مانیفستِ
  **واکشی‌شده** از feed تایید می‌شود. این کلیدِ امضا را بیرونِ CI نگه می‌دارد.

## تضمین‌های fail-closed

- **`validate_plan` پیش از هر fetch یا apply اجرا می‌شود.** در `do_diff`، به‌صورتِ fail-closed،
  **کلِ** مانیفست را رد می‌کند اگر هر `path` مطلق باشد، شاملِ یک segmentِ `..` یا `.` باشد، به
  `/` ختم شود، یا یک کاراکترِ کنترلی داشته باشد، اگر هر `sha256` برابرِ `^[0-9a-f]{64}$` نباشد،
  یا اگر هر `mode`/`class`/`enc` نامعتبر باشد. هیچ فیلدِ خصمانه‌ای به یک shell نمی‌رسد، و
  `cmd_check` هیچ درون‌یابیِ `system()` حمل نمی‌کند.
- **مهارِ path.** هر نوشتن و حذف از طریقِ `contained()` به `MODULE_DIR` محدود است: apply، delete،
  و `stage_file`ِ reboot همگی از همان نگهبان می‌گذرند. symlinkهای درونِ درخت را producer رد می‌کند
  (هرگز محتوایی از بیرونِ آن نشت نمی‌دهند).
- **دو profiles، fail-closed با وارونگی.** `trusted` (خصوصی، منبعِ staged از طریقِ SSH) **تنها**
  opt-in به verifyِ best-effort است، و **هر** مقدارِ دیگر (از جمله یک typo، یک فاصله/CRِ انتهایی،
  یا حروفِ متفاوت) به‌عنوانِ `hardened` تلقی می‌شود، که در آن یک امضای معتبر **الزامی** است و یک
  شکست abort می‌کند. `sha256`ِ هر blob در هر دو profiles بررسی می‌شود.
- **امضا + هش پیش از هر اجرای ابزار.** `curl`ِ استاتیکِ واکشی‌شده به‌عنوانِ root اجرا می‌شود، پس
  `install-tool` امضای tools-manifest (ed25519-mini، الزامی در **هر** profile) و هشِ curl را
  **پیش از** نصب و اجرای آن تایید می‌کند. sig+hash پیش از exec، RCE را می‌بندد.
- **تراکنشِ ازسرگیری‌پذیر و pin-safe.** مانیفستِ در جریان در `target.json` پین می‌شود. یک crash،
  قطعِ شبکه، یا reboot از journal ازسر گرفته می‌شود بدونِ تصمیم‌گیریِ دوباره‌ی plan. downgrade
  مسدود است (`version`ِ یکنوا)، فیلدِ `module`ِ امضاشده باید برابرِ `MODID` باشد، و `delete[]` تنها
  در `finalize_done` اجرا می‌شود (یک `PENDING_REBOOT` هیچ‌چیز حذف نمی‌کند). هیچ‌چیز هرگز بدونِ یک
  re-hashِ کامل «انجام‌شده» نیست، و هیچ‌چیز بدونِ یک پشتیبانِ `rollback/<v>/` از پیش بازنویسی نمی‌شود.

## سخت‌سازی (دفاع در عمق)

- **سقف‌های اندازه.** مانیفست، tools-manifest، و مسیرِ دانلودِ `wget`/`head -c`ِ بدونِ curl همگی
  پیش از خوانده‌شدن کران‌دار می‌شوند (ضدِ OOM / ضدِ flood). یک blob پس از ۳ تلاش در فازش شکست
  می‌خورد. سقف‌ها **128 MiB برای هر فایل** (`MAX_FILE_BYTES`) و **2 MiB برای مانیفست**
  (`MAX_MANIFEST_BYTES`) هستند، که در `update.sh` اعمال و در `vdlu-verify` بازتاب می‌یابند.
- **قفلِ check-time.** `check` پیش از بازسازیِ دایرکتوریِ کارش، mkdir-lock را می‌گیرد، پس یک runِ
  هم‌زمان نمی‌تواند با آن مسابقه دهد.
- **مهارِ staging.** `stage_file` همان نگهبانِ `contained()` را دارد که primitiveهای applyِ زنده
  دارند، پس یک pathِ reboot-hardِ staged نیز نمی‌تواند از `MODULE_DIR` بگریزد.
- **TLS دفاع در عمق است، نه ریشه‌ی اعتماد.** curlِ استاتیک از mbedTLS با trust storeِ اندروید
  استفاده می‌کند (`--capath`، overrideِ `ca_path`)، و تضمینِ یکپارچگی امضای ed25519 است، بررسیِ cert
  یک لایه‌ی دوم است.

## همچنین نگاه کنید

- [`INTERFACES.md`](INTERFACES.md): قراردادِ تغییرناپذیرِ درز (§5 config، §6 امضا، §11 toolchain).
- [`ENGINE.md`](ENGINE.md): موتورِ سمتِ دستگاه و ماشینِ وضعیتش.
- [`PRODUCER.md`](PRODUCER.md): packing، امضا، canonicalization، و چرخشِ کلید.
- ویکی: **Security-and-Trust-Model**.

<!-- doc-footer -->

---

> _این مستندات با Claude (Anthropic) تولید شده و توسط VD171 نگهداری می‌شود. اصلاحات و بهبودها خوش‌آمد است، به [CONTRIBUTING.md](CONTRIBUTING.md) مراجعه کنید._
