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

> **Languages:** [English](../ENGINE.md) · [العربية](../ar/ENGINE.md) · [Čeština](../cs/ENGINE.md) · [Deutsch](../de/ENGINE.md) · [Español](../es/ENGINE.md) · فارسی · [Français](../fr/ENGINE.md) · [हिन्दी](../hi/ENGINE.md) · [Bahasa Indonesia](../id/ENGINE.md) · [Italiano](../it/ENGINE.md) · [日本語](../ja/ENGINE.md) · [한국어](../ko/ENGINE.md) · [Nederlands](../nl/ENGINE.md) · [Polski](../pl/ENGINE.md) · [Português](../pt/ENGINE.md) · [Русский](../ru/ENGINE.md) · [Svenska](../sv/ENGINE.md) · [ไทย](../th/ENGINE.md) · [Türkçe](../tr/ENGINE.md) · [Українська](../uk/ENGINE.md) · [Tiếng Việt](../vi/ENGINE.md) · [中文](../zh/ENGINE.md)

---

# موتور VDLU (`update.sh`)

کلاینت به‌روزرسانیِ flashless و تدریجی برای ماژول‌های KSU/Magisk. چرخه‌ی `DIFF -> FETCH -> APPLY -> COMMIT` را به‌صورت یک
تراکنشِ ازسرگیری‌پذیر پیاده می‌کند. با `INTERFACES.md` (قانون همگرایی) تطبیق دارد.

‏sh خالصِ POSIX (mksh/busybox/toybox). **SLIM:** تنها به toybox (`sha256sum`/`gzip`/`base64`/`date`/`awk`/`sed`/`grep -o`/`find`/`head -c`/`tail -c`/`wc -c`) + `ed25519-mini`
تعبیه‌شده (verify ed25519، **بدون openssl روی دستگاه**) + یک `curl` استاتیک که در نخستین به‌روزرسانی https **واکشی می‌شود**
(WebUI کارِ `fetch()` را انجام می‌دهد، آن را در Tier-2 ماندگار می‌کند، و `install-tool` پیش از استفاده امضا+هش آن را تایید
می‌کند) وابسته است. `file://` نیازی به curl ندارد. صفر وابستگی به `jq`.

## فراخوانی

```sh
VDLU_DIR=/data/adb/<mod>/vdlu MODULE_DIR=/data/adb/modules/<mod> MODID=<mod> \
  sh $MODULE_DIR/vdlu/update.sh <cmd>
```

‏`rc 0` = ok، `rc != 0` = خطا (دلیل روی stderr). `vdlu-verify` را مولفه‌ی دیگری تحویل می‌دهد (امضا در `INTERFACES.md §6`)،
و موتور تنها آن را صدا می‌زند.

| cmd | چه می‌کند |
|---|---|
| `check` | DIFF فقط‌خواندنی؛ `{"update":bool,"from":N,"to":M,"fetch":K,"reboot":bool}` را چاپ می‌کند؛ چیزی را تغییر نمی‌دهد |
| `run` | چرخه‌ی کاملِ LIVE + آماده‌سازیِ REBOOT-hard؛ به `cancel` احترام می‌گذارد؛ پیشرفت در `journal.json` |
| `resume` | تراکنشِ معلق (`target.json`) را از فاز جاری ازسر می‌گیرد؛ ایدمپوتنت؛ `.so` را swap **نمی‌کند** |
| `boot` | حالت pre-zygote: resume **+** فایل‌های `staged/*.vdlu-new` را swap می‌کند ← `PENDING_REBOOT`→`DONE` را می‌بندد. بدون تراکنشِ معلق، یک چرخه‌ی تازه اجرا می‌کند و همه‌چیز (ازجمله `.so`) را در یک boot اعمال می‌کند |
| `status` | `journal.json` را چاپ می‌کند (یا `{"state":"idle"}`) |
| `cancel` | `$VDLU_DIR/cancel` را می‌سازد؛ یک `run` در جریان در نخستین نقطه‌ی امن می‌ایستد |

## ماشین وضعیت (journal.json)

```
DIFFING -> PLANNED -> FETCHING -> FETCHED -> APPLYING -> APPLIED_LIVE -> (PENDING_REBOOT | DONE)
```

‏`DONE` تنها زمانی که re-hash همه‌چیز مطابقت کند. اگر هر REBOOT-hardی آماده شده باشد ⇒ `PENDING_REBOOT` (هرگز یک `DONE`
ساختگی). `ERROR` در هر شکست، بدون خراب‌کردن ماژول (فایل‌های LIVEِ اعمال‌شده از `rollback/<v>/` بازگردانده می‌شوند، هیچ‌چیزِ
«نیمه‌اعمال‌شده که درباره‌اش دروغ بگوید»). خروجیِ خوش‌خیمِ فاز `fetch` همان **`DEFERRED`** است: دانلود توسط `net_policy` به‌تعویق
افتاد (شبکه مجاز نبود)، و plan/target باقی می‌مانند و در check/boot بعدی ازسر گرفته می‌شود (WebUI یک toast اطلاعاتیِ آبی
«در انتظار شبکه‌ی X» نشان می‌دهد، نه یک خطا). اگر یک `.zip` ماژول در انتظار راه‌اندازی مجدد باشد یا ماژول مشغول باشد، اجرا نیز در
`DEFERRED` تمام می‌شود.

## تضمین‌های سخت‌گیری

- **‏FETCH:** توسط `net_policy` دروازه‌بانی می‌شود (any/wifi/mobile، فقط http/https، `file://` هرگز). شبکه‌ی غیرمجاز ⇒
  `DEFERRED` (ازسرگیری‌پذیر)، بدون خرج داده. تنها آنچه را که کم است در `<sha>.part` دانلود می‌کند (curl با
  `--connect-timeout` + `--speed-time`، هرگز گیر نمی‌کند)، `gz` را از حالت فشرده خارج می‌کند (toybox `gunzip`)، بررسی می‌کند
  `sha256sum` == مانیفست، `mv` اتمی به `blobs/<sha>`. یک بلابِ کش‌شده+درست رد می‌شود. می‌تواند بلاب را از یک فایل محلیِ بدون
  تغییر بذر کند (dedup/آفلاین). **۳ شکست روی یک بلاب = فاز بدون اعمالِ چیزی abort می‌شود.** تنها زمانی `FETCHED` می‌شود که
  همه‌ی بلاب‌های plan حاضر+تاییدشده باشند. هنگامِ راه‌اندازیِ زنجیره‌ابزار، اعتمادِ TLSِ حل‌شده را لاگ می‌کند (مسیرِ CA +
  خوانا بودن، اندازه‌ی bundle و شمارِ گواهی‌ها) تا یک `rc 77`ِ curl در زمانِ boot در `boot.log` خودگویا باشد، و یک storeِ
  خالی را از یک storeِ ناخوانا تشخیص می‌دهد (حالتِ کانتکستِ SELinuxِ boot).
- **APPLY** (تنها از `FETCHED`): `live`/`soft` ← پشتیبان به `rollback/<v>/` → `.vdlu-tmp` → `chmod` → verify →
  `rename` اتمی. `reboot` ← در `staged/<path>.vdlu-new` تحقق می‌یابد (به inode زنده دست نمی‌زند).
  `delete[]` ← پشتیبان ← حذف (فایل‌ها و لینک‌ها، هرگز دایرکتوری نه). ایدمپوتنت (فایلی که پیشاپیش در هشِ هدف است رد می‌شود، و تنها اگر نسخه
  mode آن را تغییر داده باشد همان تنظیم می‌شود). شکست، آنچه را اعمال شده برمی‌گرداند، هر فایل با کپی و `rename`.
- **COMMIT:** re-hash هر `live`/`soft`، و تنها آنگاه `current.json` را می‌نویسد. با فایل‌های آماده‌شده ⇒ `PENDING_REBOOT`.
  `boot` کارِ `mv -f staged/....vdlu-new $MODULE_DIR/<path>` را می‌کند (pre-zygote) + دوباره تایید می‌کند + `DONE`.
- **cancel:** میان فایل‌ها بررسی می‌شود (نقطه‌ی امن)، `.vdlu-tmp`/`.part`ِ در جریان را حذف می‌کند، `cancel` را پاک می‌کند،
  journal را ازسرگیری‌پذیر می‌گذارد (`cancelled:true`، `error:null`).
- **mkdir-lock `$VDLU_DIR/lock.d`** سریالی می‌کند (flock روی toybox غیرقابل‌استفاده است، بازیابیِ stale با PID). تلاش مجددِ
  boot صبور، نه قفل را حین انتظار نگه می‌دارد (`acquire_lock_try`+release میان تلاش‌ها) و نه wakelock، که برای باتری ایمن است. یک
  crash/شبکه/reboot در میانه‌ی راه ← `resume`/`boot` ادامه می‌دهد.
- `boot` را post-fs-data پیش از zygote (pre-zygote) آغاز می‌کند. وقتی فایل‌های آماده‌شده وجود دارد، hook تا ۶ ثانیه منتظر آن می‌ماند تا جابه‌جاییِ `.so` پیش از آنکه هر فرآیندی آن را نگاشت کند انجام شود. وقتی چیزی آماده نشده باشد، در پس‌زمینه اجرا می‌شود. تلاش مجددِ boot صبور تنها با منبعی که فایل نباشد (http) **و** `boot_retry_minutes>0` وارد کار می‌شود و در پس‌زمینه اجرا می‌شود.
- **profile=hardened** ⇒ `vdlu-verify` روی مانیفست پیش از استفاده الزامی، شکست = abort، downgrade مسدود (نسخه‌ی یکنوا).
  **trusted** ⇒ verify تا حد امکان است، اما هشِ هر بلاب همیشه بررسی می‌شود.
  downgrade اینجا هم مسدود است: برای بازگشت، فایل `.zip` قدیمی‌تر را نصب کنید.
- **فهرست مجازِ کلیدِ module-update (هر دو profiles):** `verify_manifest` هر مانیفستی را که `key_id`ِ آن در فهرستِ مجازِ `key_id`ِ پیکربندی‌شده (نگاه کنید به INTERFACES §5/§6) نباشد، پیش از انتخابِ pubkey به‌صورتِ fail-closed رد می‌کند، پس کلیدی با اعتمادِ پایین‌تر که فقط در keyring نشسته است (مثلاً یک کلیدِ fingerprint-feed) هرگز نمی‌تواند یک به‌روزرسانیِ flashless root را امضا کند. در حالتِ تنظیم‌نشده به‌طورِ پیش‌فرض امن: keyringِ تک‌کلیدی = فقط همان یک کلید، و keyringِ چندکلیدی = تا پین‌شدنِ `key_id` رد می‌شود.
- **کنارگذاریِ لنگرِ اعتماد (VDLU#2):** موتور هر pathِ `vdlu/` را در یک planِ واکشی‌شده (`update.sh`، `vdlu-verify`، `verify/*`، `keyring/*`، config) **نادیده می‌گیرد**. هرگز واکشی، اعمال، یا حذف نمی‌شود، حتی اگر یک feedِ امضاشده آن‌ها را حمل کند. یک feed هرگز نمی‌تواند تأییدکننده یا کلیدِ امضای روی دستگاه را عوض کند، و لنگرِ اعتماد تنها با یک فلشِ مجددِ کاملِ امضاشده تغییر می‌کند، پس یک کلیدِ امضای نشت‌یافته‌ی تنها نمی‌تواند root را از طریقِ شبکه ماندگار کند.
- **Busy-defer (`apply_busy_file`، opt-in):** با تنظیمِ `apply_busy_file` (یک مسیرِ مطلق که ماژولِ میزبان در حینِ عملیاتِ خودش لمس می‌کند، مثلاً یک backupِ در جریان)، APPLY تا زمانی که آن مسیر وجود دارد به‌تعویق می‌افتد، و یک به‌روزرسانی هرگز فایل‌های ماژول را وسطِ عملیات عوض نمی‌کند. بلاب‌ها پیشاپیش واکشی شده‌اند، پس triggerِ بعدی بدونِ دانلودِ دوباره اعمال می‌کند.
- **یک `.zip` در انتظار راه‌اندازی مجدد:** مدیر، `.zip` نصب‌شده را در `modules_update/<id>` نگه می‌دارد و در boot بعدی بدون مقایسه‌ی نسخه‌ها جای ماژول می‌گذارد. `run` نخست آن را بررسی می‌کند. یکسان با ماژول زنده (نصب‌کننده آن را فوراً فعال کرده) ⇒ حذف می‌شود، وگرنه به‌روزرسانی را برمی‌گرداند. متفاوت ⇒ `DEFERRED`، و به‌روزرسانی پس از راه‌اندازی مجدد ادامه می‌یابد.
- **بازگشت به یک `.zip` قدیمی‌تر:** فایلی که غایب است، از زمان `current.json` تغییری نکرده و در `vdlu/baseline.json` نیامده، از راه feed رسیده و با فلش از دست رفته است، پس دوباره واکشی می‌شود. فایلی را که در baseline آمده نصب‌کننده حذف کرده است و بیرون می‌ماند.
- **نصب‌های lite:** `vdlu/omit` آنچه را این `.zip` کنار می‌گذارد فهرست می‌کند، نگاه کن به INTERFACES §3.
- **سقف‌های اندازه:** 128 MiB برای هر فایل (`MAX_FILE_BYTES`) و 2 MiB برای هر مانیفست (`MAX_MANIFEST_BYTES`)، که پیش از خواندن در هر دو `update.sh` و `vdlu-verify` اعمال می‌شوند (ضدِ decompression-bomb / ضدِ OOM).
- با وقار افت می‌کند: باینریِ گم‌شده / شبکه‌ی قطع / دیسکِ پر ← یک خطای روشن روی stderr + `state:ERROR` در journal، بدون
  خراب‌کردن ماژول.

## تجزیه‌ی JSON بدون jq

یک مسطح‌کننده به‌سبکِ gron در `awk` (POSIX خالص: `substr`/`index`/`gsub`/`split`/`printf` + local‌هایی که به‌عنوان پارامتر
پاس می‌شوند) مانیفست را کاراکتربه‌کاراکتر توکن‌بندی می‌کند و برای هر برگِ اسکالر یک خط `path<TAB>value` می‌دهد
(`files/0/sha256<TAB>ab..`، `version<TAB>6`، `delete/0<TAB>etc/x`). در برابر JSONِ فشرده یا pretty-printed مقاوم است.
`sh` آن را با `grep`/`cut` مصرف می‌کند، و planِ فایل‌به‌فایل در یک `awk` دومِ به TSV دوباره مونتاژ می‌شود
(`class st mode enc sha size path`) که به `$VDLU_DIR/plan.tsv` بدل می‌شود.

## فایل‌های وضعیت (در `$VDLU_DIR`، Tier-2)

| file | role |
|---|---|
| `config` | key=value (`source`/`profile`/`channel`/`net_policy`/`key_id`/`apply_busy_file`/`boot_retry_*`/…؛ نگاه کن به INTERFACES §5) |
| `current.json` | مانیفست نسخه‌ی ACTIVE (پایه‌ی diff)؛ غایب = هرگز به‌روز نشده |
| `target.json` | مانیفست پین‌شده‌ی تراکنشِ در جریان (حضور = تراکنش فعال)؛ در `DONE` به `current.json` بدل می‌شود |
| `plan.tsv` / `plan.del` | plan + پیشرفت فایل‌به‌فایل (st) / path‌هایی برای حذف |
| `journal.json` | پیشرفت برای WebUI (در هر گذار بازتولید می‌شود) |
| `blobs/<sha256>` | کش محتوای اصلیِ تاییدشده، که وقتی تراکنش به `DONE` برسد خالی می‌شود |
| `rollback/<version>/<path>` | پشتیبان فایل‌های بازنویسی‌شده (undo؛ ۳ تای آخر را نگه می‌دارد) |
| `staged/<path>.vdlu-new` | REBOOT-hard در انتظار swap هنگام boot |
| `lock.d/` | mkdir-lock (flock روی toybox غیرقابل‌استفاده؛ بازیابیِ stale با PID) |
| `prop.kept` | اینکه `module.prop` نصب‌شده معادل کدام نسخهٔ منتشرشده است، وقتی `vdlu/omit` مقدار `updateJson` آن را نگه می‌دارد |
| `tools/<abi>/curl` | curlِ استاتیکِ واکشی‌شده (bootstrap سبک)؛ در طول به‌روزرسانی‌ها باقی می‌ماند |
| `cancel` | درخواست لغو |

<!-- doc-footer -->

---

> _این مستندات با Claude (Anthropic) تولید شده و توسط VD171 نگهداری می‌شود. از اصلاحات و بهبودها استقبال می‌شود، به [CONTRIBUTING.md](CONTRIBUTING.md) مراجعه کنید._
