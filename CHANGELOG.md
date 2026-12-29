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

# Changelog

Notable changes to the VDLU engine. Entries track ENGINE_VERSION, the on-device compatibility gate a
signed manifest declares via `engine_min`.

## ENGINE_VERSION 16 (2026-12-29)
- Engine (no `curl`): the `wget` of busybox refuses the long timeout options of the GNU one, so a device without `curl`
  could not download anything and only reported a failed check. The short option both of them have is used now.
- Engine (no `curl`, no network): busybox ends with the same code for every failure. Its message now tells a missing
  network from an answer of the server, so the run says `offline`, the boot retry works, and the reason is on stderr.

## ENGINE_VERSION 15 (2026-12-29)
- Engine (full disk): the backup copies of every library are made before the first one is swapped at the boot. With no
  room for them nothing is swapped, and the next boot tries again. ENGINE 14 went on without a copy, and undoing a
  later failure could then remove the library.
- Engine (rollback): a file is removed only when the update itself created it. One without a backup is kept.
- Engine (`.zip` waiting for the reboot): one still being extracted is no longer taken for a copy that is live already.
  A run that waits for it keeps an update pending the same reboot in the journal, and `status` gives the reason.
- Producer: the execute bit goes to whoever may read the file, so a private `0600` becomes `0700`, not `0711`.

## ENGINE_VERSION 14 (2026-12-29)
- Engine (older `.zip`, then forward again): a file that only the newer version has was taken as "removed by the
  installer" and never came back, while the update ended in `DONE`. Absent files are now compared with
  `vdlu/baseline.json`, the list of what the `.zip` shipped, and the ones an earlier engine lost are recovered.
- Engine (`.zip` waiting for the reboot): the manager puts `modules_update/<id>` in place of the module at the next
  boot. When it is identical to the live module it is removed before the update, or it would undo it. When it is not,
  the run ends in `DEFERRED` ("zip waiting for the reboot").
- Engine (full disk, power cut): a plan is written whole beside the old one before anything is replaced, a file is
  restored by rename and never cut short, a swap interrupted halfway is finished at the next boot, and an empty
  `config` is seeded again.
- Engine (lock): a lock is taken over where it stands, by one caller, and a takeover cut by a power loss or a clock
  set back does not hold the next boot.
- Engine: `delete[]` removes files and links, never a directory. A version that only changes the mode of a file applies it.
- Engine (`vdlu/omit`): a lite or per-ABI `.zip` lists what it leaves out, and an update over the feed neither
  brings it in nor changes its `updateJson`.
- Engine (`install-tool`): the fetched curl is adopted only if it runs on the device. The curl of the tools-feed is
  now 8.24.0 with Mbed TLS 3.6.8, built for API 26, so it also starts on Android 8.
- Producer: `vdlu-pack` refuses a file over 128 MiB and a file that became a folder, a folder that became a file or a
  file that became a link, no longer copies the umask of the build machine into `mode`, and writes a damaged blob
  again. `vdlu-gc` archives the manifest of a version packed again. `vdlu-keygen` never overwrites a public key.
- Widget: an update asked for during a check waits for it, a verdict that lands late is the one shown, the panel says
  when the engine is older than the screen, and spacing, contrast and right-to-left order were fixed on old WebViews.

## ENGINE_VERSION 13 (2026-12-24)
- Engine (every run answers): a `run` that ended at the diff left the journal in DIFFING or removed it, so the
  WebUI had nothing to show. It now ends in `ERROR` with the reason (`offline`, download failed, manifest
  rejected) or in `DONE` with `phase:"diff"` when there is nothing to apply. A `resume` with nothing left to
  resume does the same, and a busy module (`apply_busy_file`) reports `DEFERRED`.
- Engine (cancel stays in its transaction): a cancel request that arrived late was never cleared and aborted the
  NEXT update or boot. It is now removed when the lock is released and at the start of `boot`.
- Engine (never regress, without a baseline): the same-version and downgrade guards needed a `current.json`, so an
  install without one could be rewritten by a feed at the same or an older version. The live `versionCode` is enough,
  and a module reinstalled at an older version is offered the update again.
- Boot hook (`docs/QUICKSTART.md`): the hook to copy ignored `auto_on_reboot`, and one that skips the engine when it is 0
  leaves a staged update waiting forever. It now looks for updates only when the option is on, and always finishes a staged
  one, also after a power loss in the middle of the swap. It works with engine 12 too.
- Engine (`auto_on_reboot=0` in the engine too): when the staged update turned out to be stale at boot, for example after a
  newer `.zip` was installed, `boot` went on to fetch from the feed. With the option off it now stops there.
- Engine (changes before the reboot): a file that changed after it was applied, edited by hand or a `module.prop` the module
  rewrites, made the boot undo the whole update. It is now kept and the update finishes. A lost or zeroed file is put back,
  an older `.zip` installed meanwhile drops the pending update, and a file that changed during a run no longer blocks the next ones.
- Engine (damaged transaction): with `target.json` lost to a power cut, the library was never swapped and the module reported
  itself up to date. The manifest now has a copy, and with both lost that one version is fetched again and finished.
- Engine (blob cache): the downloaded blobs were kept forever, so the state directory grew by the size of every update
  applied (356 MB on one device). The cache now lives as long as its transaction and is emptied when it is done.
- Engine (`status`): a journal left at DIFFING by a run that died before it had a plan was reported forever on a device
  with both automatic triggers off, since only `run`, `resume` and `boot` cleared it. `status` now answers idle for it
  when no engine holds the lock. It still only reads: no lock taken, no file changed.
- Engine (lock): several callers that found the same stale lock could all take it, and one could release the lock of a
  run that was working. A stale lock is now taken by rename, by one caller, and released only by its owner.
- Engine (interrupted update): when the plan of a pending update could not be rebuilt (no space left), the pending
  update was dropped, the staged files stayed behind and the module read as up to date. It is now kept for the next try.
- Engine (TLS bundle): the CA bundle is written whole and renamed into place, so a concurrent download never reads half.
- Docs (adoption): a new step 8, clean up on uninstall. The state directory lives outside the module and stayed on the
  device after the module was removed, and the guide now gives the block that removes everything but `config`.
- Engine and widget (lock): the lock named its holder by pid alone. When a killed engine's pid was handed to another
  process, every run answered "busy" and the WebUI showed an update in progress until the next reboot. The engine now
  writes the holder's start time beside the pid, and both sides take the pid as the holder only while it matches.
- WebUI (widget): the automatic check on open no longer hides the verdict of an update the user ran meanwhile, and two
  quick taps on a switch no longer flash the first one back.
- WebUI (widget): changing the source or the channel while a check was running showed the answer of the old source as if it
  were from the new one. The new source is now asked. A check whose bridge died gave up only after hours; it now stops after
  four reads with no answer. And an update on hold says why (network, or a busy module) in the user's language.
- Producer (`vdlu-gc`): it pruned with whatever manifests it could read, so a damaged current manifest left the live
  release unprotected, and a release with nothing to prune was never archived, so the next one removed its blobs.
  It now refuses to prune when the current manifest, an archived one or a `--keep` file cannot be read, and archives
  the current manifest on every `--apply`. `vdlu-pack` refuses a version name the verifier would reject.
- Engine (boot log): `boot.log`, which the boot hook appends to on every boot, grew without limit. Past 64 KiB the engine
  keeps the recent half.
- Engine (hand-written manifests): a file entry with no `class` was skipped in silence instead of taking the class its path
  implies, and one with no `sha256` or no `path` was skipped instead of rejecting the manifest.
- Verifier (large manifests): the signature field was cut out of the whole manifest with shell patterns, whose cost grows
  with the square of the size (a second at 47 KiB on a phone, over a minute at 190 KiB), and where `printf` is a program
  (Android) a manifest over 128 KiB could not be hashed at all. `vdlu-verify` and `vdlu-sign` now cut it by byte offset
  from the last 4 KiB of the file: the same signed bytes, so every published signature stays valid, in 0.4 s at 190 KiB.
  It uses only what busybox has (`grep -o`, `head -c`, `tail -c`, `wc -c`): module scripts run under it at boot.
  `vdlu-sign` reads its own output back and refuses a manifest the device would not accept.
- WebUI (widget): a config write on a full disk no longer replaces the config with half of it, a bridge that stops
  answering ends with a verdict, the one-time download toast no longer outlives a check, and a switch always shows what
  was saved.
- Engine (SELinux label): a file swapped in at boot kept the label of the staging directory. It now takes the label of the
  file it replaces, or of its directory when it is new.
- Engine (never regress, in any profile): the `trusted` profile accepted a feed older than the installed version. It is now
  refused there too and reported as "ahead of the feed", and so is any feed when `module.prop` gives no readable version. To
  go back, install the older `.zip`.
- Engine (permissions): root managers run module scripts with umask 0, so the engine's files and directories were
  world-writable. It now creates them closed and takes the extra write bits from what older versions left.
- Engine (two ABIs): on a 64-bit device that also runs 32-bit apps, the 32-bit library of a module was never updated over
  the feed. A second ABI the device runs is now kept under `zygisk/`, where the system loads it. Programs in `bin/` run
  with the main ABI only, so a second copy is still left out.
- Engine (one reboot): a newer version published while an update waits for the reboot replaces it, once fully downloaded.
- Engine (lock across a reboot): the lock records its boot, so a pid reused by another process after a reboot no
  longer keeps every run busy.
- Verifier (signed form): the only bytes left out of the signed hash are the base64 characters of the signature. A
  malformed or misplaced `sig` field, a NUL byte or anything that is not strict JSON is rejected. Every published manifest keeps verifying. The verifier is part of
  the trust anchor, so it changes by a re-flash, never over the feed.
- Verifier (temporary files): the data under test is kept private, beside the manifest instead of in the shared
  /data/local/tmp, so nothing else can replace it while it is checked.
- Engine (interrupted transactions): the plan is persisted whole before the target that activates it, one that is
  missing or cut short is rebuilt, and a commit with files not applied is refused. A download that failed before
  anything was applied plans again from the live feed, a corrupt staged file is fetched again, and the swap at boot needs no
  network.
- Widget: Retry and Resume no longer show the previous verdict while the new run works, one lost bridge callback no
  longer freezes the progress, two quick toggles both persist, and a failed config read never leads to a write that
  drops `source` and `profile`. Reopening the WebUI follows a run in progress, and a language switch reaches every
  string, English included. The switches have accessible names, and Cancel keeps responding while progress repaints.
- Tests: `tools/engine-flow-test.sh`, `tools/signature-test.sh` and `tools/webui-flow-test.js` cover these flows and gate in CI.
- Backward-compatible: `engine_min` unchanged. The new widget also works with older engines.

## ENGINE_VERSION 12 (2026-12-22)
- Engine (no more stuck "diffing"): `do_diff` clears the liveness journal on ANY non-success
  `validate_meta` result (ahead, up-to-date or fail), so an up-to-date run or boot never leaves
  `cmd_status` reporting DIFFING forever. This was the WebUI "diffing" hang, a regression of the
  ENGINE 11 rc 5 up-to-date path, which returned before the terminal journal write and left a stale
  DIFFING state.
- Engine (lock TOCTOU): `acquire_lock_try` no longer treats an empty pid as a stale lock. A concurrent
  acquirer caught mid-mkdir, before it writes its pid, is left alone and the retry backs off, instead of
  having its lock stolen. Only a present-but-dead pid, or an aged empty lock, is recovered.
- Backward-compatible: `engine_min` unchanged. The bump keeps `ENGINE_VERSION` honest per the "any check
  or apply logic change bumps this" rule.

## ENGINE_VERSION 11 (2026-12-21)
- Engine (never regress on the SAME version): a feed whose `version` EQUALS the installed `versionCode` no
  longer re-applies over the live tree. `validate_meta` returns a distinct "up to date" (rc 5) for
  `ver == FROMVER` BEFORE building a plan, for BOTH profiles (trusted and hardened). `check` reports
  `{"update":false}` and run/boot do nothing. Before, same-version proceeded to `build_plan`, which
  re-hashed the on-disk tree against the manifest and fetched every divergent file, overwriting a dev
  hot-sync = a revert. Releases are immutable and always bump the versionCode, so a same-version feed is
  never a legitimate forward update. This lets dev debug auto-update day to day without disabling it. rc 5
  is distinct from rc 4 (ahead / downgrade-blocked, non-trusted only).
- Trade-off: same-version REPAIR of on-disk corruption via the auto path (check/run/boot) is gone. A full
  re-flash or an explicit opt-in repair covers that rare case. Owner priority: never-regress in dev.
- Backward-compatible: `engine_min` unchanged (no manifest needs the new engine). The bump keeps
  `ENGINE_VERSION` honest per the "any check or apply logic change bumps this" rule.

## ENGINE_VERSION 10 (2026-12-15)
- Engine (revert-ahead self-heal in run/resume): `clear_stale_journal` ran only in `cmd_boot`. `cmd_run`
  and `cmd_resume` resumed a persisted target without it. A module reflashed to a higher `versionCode`
  leaves a stale downgrade plan (`target < installed`). Triggering run or resume BEFORE a reboot applied
  that plan, reverting the module ahead of the feed. Both `run` and `resume` now call `clear_stale_journal`
  right after `acquire_lock`, mirroring `cmd_boot`, which closes the pre-reboot window.
- Backward-compatible: `engine_min` is unchanged (no manifest needs the new engine). The bump keeps
  `ENGINE_VERSION` honest per the "any check or apply logic change bumps this" rule.

## ENGINE_VERSION 9 (2026-11-27)
- `check` (robustness): a busy lock or an offline/failed check now always returns parseable JSON on
  stdout and exits 0 (`{"ok":false,"error":"busy"|"offline"|"check_failed"}`), keeping the diagnostic
  on stderr. Before, a busy lock (`exit 4`) or a network/verify failure left stdout EMPTY, so the WebUI
  `JSON.parse`d an empty string and showed a generic "couldn't read the response" error. The WebUI now
  maps each error to a localized toast (offline / busy / check-failed) and treats empty or non-JSON as
  `check_failed`.
- `check` (lock window): the manifest fetch is bounded by `--max-time` (the manifest is tiny), so a slow
  DNS/connect no longer holds the mkdir-lock long enough to make a concurrent check report busy. Blob
  downloads are unchanged (no `--max-time` cap, so a slow-but-progressing download is never cut off).
- Backward-compatible: `engine_min` is unchanged (no manifest needs the new engine). The bump keeps
  `ENGINE_VERSION` honest per the "any check/apply logic change bumps this" rule.

## ENGINE_VERSION 8 (2026-11-26)
- Engine (ABI-aware plan reduction): the feed is packed from the universal-full zip (all 4 ABIs:
  `arm64-v8a`/`armeabi-v7a`/`x86`/`x86_64`), but `customize.sh` prunes every install to the device's SINGLE
  in-use ABI. The diff therefore saw the other 3 ABIs' files as missing and kept re-fetching them (~255 MiB),
  re-bloating the install on every run. The engine now detects the device's single on-device ABI (the one
  `bin/<abi>`, `vdlu/verify/<abi>`, `verify/<abi>`, `lib/<abi>` or `zygisk/<abi>.so` present under `MODULE_DIR`, falling back to `getprop ro.product.cpu.abi`) and DROPS other-ABI paths from the plan, mirroring what
  `customize.sh` does at install time.
- HARD invariant: the ABI filter is a plan REDUCTION only (it can never ADD or alter a path) and runs AFTER
  `validate_plan`, so every security check (path containment, 64-hex sha, mode/class/enc, downgrade block,
  signature) already saw the FULL manifest. It cannot hide a malicious update of the device's own-ABI or
  non-ABI files. Fail-SAFE: when the device ABI cannot be detected it drops nothing (behaves as before).
- The feed stays universal-full-packed: NO change to `producer/vdlu-pack`.
- Engine: `ENGINE_VERSION` 7->8. A backward-compatible, fail-safe plan reduction, so manifests keep their
  `engine_min`. The bump keeps the engine version honest per the "any logic change bumps" rule.
- WebUI widget (`vdlu.js`): the update bar (reboot banner) gains a persistent "x" dismissal (localStorage,
  per-module, keyed by target version, so a later version re-shows it) and a `silent_update` config toggle in the
  Updates panel that suppresses the bar entirely (the update still applies in the background). Prose: the
  `deferredSub` string now uses a comma clause separator instead of `" - "`.

## ENGINE_VERSION 7 (2026-11-25)
- Fix (never revert a module ahead of the feed): the engine derived the "from" version ONLY from
  `current.json`, never from the installed module. When the feed was stale at an old version and the user had
  manually updated the module past it via the root manager, boot saw the live files differ from the old
  manifest and REVERTED the module back to the stale version (and it survived reinstall, because `current.json`
  persists). The live installed `versionCode` (from the module's own `module.prop`, local trusted device state)
  now FLOORS `FROMVER`, so a module ahead of the feed reads as AHEAD, so the existing downgrade guard returns
  benign (no plan, no revert). Forward updates (feed newer than installed) proceed unchanged.
- Engine (`update.sh`): `boot` self-heals existing installs: a persisted plan whose `target` version is below
  the live installed module would downgrade it, so it is cleared before any resume (reusing the v6 stale-journal
  self-heal, which keeps clearing a `target <= 0` journal too), so an install that already has a pending revert
  plan heals itself at boot.
- Engine: `ENGINE_VERSION` 6->7. A backward-compatible fix (reads only local device state and tightens an
  existing guard), so manifests keep their `engine_min`. The bump keeps the engine version honest per the
  "any logic change bumps" rule.

## ENGINE_VERSION 6 (2026-11-25)
- Fix (stale journal): a journal whose `target` is `<= 0` is a stale placeholder (the baseline `0`
  a removed stub left behind), never a real resumable update. It no longer drives any UI or boot action.
- WebUI widget (`vdlu.js`): `renderToast` and `onWebUIOpen` treat a `target <= 0` journal as a no-op and
  stay idle, so the widget never shows an "Updating `<module>` -> v0" toast or offers to "resume" a bogus v0.
  A real transaction (`target >= 1`) still resumes as before.
- Engine (`update.sh`): `boot` self-heals existing installs: a leftover `target <= 0` journal (and its
  `plan`/`target` state) is cleared before any resume or diff, so the widget sees a clean idle state. A real
  in-flight transaction (`target >= 1`) is left untouched.
- Engine: `ENGINE_VERSION` 5->6. The change is a backward-compatible self-heal, so manifests keep their
  existing `engine_min`. The bump keeps the engine version honest per the "any logic change bumps" rule.

## ENGINE_VERSION 5 (2026-11-24)
- Security (VDLU#2): the engine EXCLUDES its own trust anchor, the `vdlu/` dir (`update.sh`, `vdlu-verify`,
  `verify/*`, `keyring/*`, config), from the feed sync plan. A published feed carries the whole module tree,
  `vdlu/` included, so the engine IGNORES those paths (never fetches, applies or deletes them) rather than
  rejecting the manifest: the module still updates, the trust anchor changes only by a full signed re-flash,
  and a feed that tries to swap the verifier or signing key is silently ignored. A single signing-key leak
  can no longer swap the trust anchor and persist root. Reported by Solomag (VD-Modules#1).
- Engine: `ENGINE_VERSION` 4->5 (the VDLU#2 path rule above plus the lowered ceilings below). Both are
  backward-compatible tightenings, so manifests keep their existing `engine_min` (an older engine still
  applies a legit feed). The bump keeps the engine version honest per the "any logic change bumps" rule.
- Engine: lower the hardening ceilings: per-file `MAX_FILE_BYTES` 256->128 MiB and manifest
  `MAX_MANIFEST_BYTES` 4->2 MiB (in `update.sh`, and the inline copy in `vdlu-verify`). Defensive margin, as the
  largest legitimate fleet file is well under 128 MiB.
- Engine: defer applying an update while the module is busy, via the opt-in `apply_busy_file` config key (an absolute
  path the module touches during its own operations). An update never swaps module files mid-operation, e.g.
  during a running backup. The blobs are already fetched, so the next trigger applies with no re-download.
  (VD-Modules#1)
- Engine: log the resolved TLS trust at setup (CA path and its readability, plus the bundle file's
  readability, size and cert count), so a boot-time curl rc 77 is self-explaining in `boot.log` (it tells an
  empty store apart from an unreadable one, i.e. the boot SELinux-context case). curl already runs with -S,
  so its own error reaches boot.log too. (VD-Modules#1)
- Docs: add `docs/SECURITY.md`, the security policy and trust-model summary (supported versions, private
  vulnerability reporting, the `key_id` allowlist, the fail-closed guarantees, and the hardening caps), in
  English plus all 21 translations.
- Docs: translate `docs/QUICKSTART.md` (the module adoption checklist) into all 21 languages.
- Docs(de): restore proper German umlauts (ä/ö/ü/ß) in `docs/de/ENGINE.md`, `docs/de/INTERFACES.md`, and
  `docs/de/PRODUCER.md`, which a prior pass had transliterated to ae/oe/ue/ss.
- Public release: English README and dev docs, Apache-2.0 LICENSE, third-party NOTICE.
- Wiki is now repo-managed: page sources live in `wiki/` (see `wiki/README.md`), `.github/scripts/gen_wiki.sh`
  assembles the published pages, and `.github/workflows/wiki-sync.yml` publishes them to the GitHub Wiki on
  every push to `main` (no-op when unchanged).

## ENGINE_VERSION 4 (2026-11-19)
- **Trust root:** module-update signing key is now pinned to a fail-closed ALLOWLIST. `verify_manifest`
  rejects any manifest whose `key_id` is not in the configured `key_id` allowlist BEFORE selecting the
  pubkey, closing a bypass where a lower-trust key present in the keyring (e.g. a fingerprint-feed key)
  could sign a full flashless root update if it leaked. Default-safe when `key_id` is unset: a single-key
  keyring accepts only that one key, and a multi-key keyring is rejected until `key_id` is pinned (comma-
  separated for rotation). The same allowlist is mirrored in `vdlu-verify` (via `VDLU_KEYID_ALLOW`) and
  applied to the signed tools-manifest. The fingerprint-feed trust root stays a separate, pinned path.
- Path validation also rejects dot-segment (`.`/`..` as a whole segment) and trailing-slash paths (this
  rule shipped under v3 without a version bump, and is versioned here so `engine_min` can gate it).
- Hardening (defense in depth): cap the tools-manifest size before reading it (anti-OOM) in both
  `install-tool` and `vdlu-verify`. Bound the `wget` download path with `head -c` (the `--max-filesize`
  equivalent for curl-less devices). `check` now takes the lock before rebuilding its work dir.
  `stage_file` gets the same `contained()` containment guard as the other apply primitives. The WebUI
  poller gets an early `diff` journal at run start so a slow manifest fetch no longer shows a false
  "no response".
- `uname -m` to ABI fallback in `vdlu-verify` now also maps 32-bit x86 (`i686`/`i386`).
- Note: ANY change to engine verification/apply logic bumps `ENGINE_VERSION`.

## ENGINE_VERSION 3 (2026-11-16)
- `hardened` is the default profile. `profile` is fail-closed by inversion: only the literal `trusted`
  opts into best-effort verify, and any other value requires a valid signature.
- Manifest bound to the module id: the signed `module` field must match MODID, so a validly-signed feed
  for another module can no longer write here.
- Downgrade blocked (`version` must be >= the installed one).

## ENGINE_VERSION 2 (2026-11-15)
- `validate_plan()` runs fail-closed before any download or apply: rejects absolute or `..` paths, a
  `sha256` that is not 64 hex chars, and invalid mode/class/encoding.
- Closed three root-level issues from a cold audit: RCE via `sha256` injection, write path traversal via
  `files[].path`, and `rm -rf` via `delete[]`. `apply_live` now aborts if its backup fails.
- gzip decompress-bomb cap and symlink containment. `contained()` is fail-closed when `realpath` is missing.
- Slimmed down (Approach B): dropped openssl and zstd, and adopted the embedded `ed25519-mini` verifier and gzip.
- `mkdir`-based lock (toybox `flock` is broken on Android).

## ENGINE_VERSION 1 (2026-11-14)
- Initial VDLU engine: flashless, incremental module self-update (DIFF -> FETCH -> APPLY -> COMMIT),
  content-addressed feed, resumable journal, and rollback.

<!-- doc-footer -->

---

> _This documentation was generated with Claude (Anthropic) and is maintained by VD171. Corrections and improvements are welcome, see [CONTRIBUTING.md](CONTRIBUTING.md)._
