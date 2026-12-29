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

> **Languages:** English · [العربية](ar/ENGINE.md) · [Čeština](cs/ENGINE.md) · [Deutsch](de/ENGINE.md) · [Español](es/ENGINE.md) · [فارسی](fa/ENGINE.md) · [Français](fr/ENGINE.md) · [हिन्दी](hi/ENGINE.md) · [Bahasa Indonesia](id/ENGINE.md) · [Italiano](it/ENGINE.md) · [日本語](ja/ENGINE.md) · [한국어](ko/ENGINE.md) · [Nederlands](nl/ENGINE.md) · [Polski](pl/ENGINE.md) · [Português](pt/ENGINE.md) · [Русский](ru/ENGINE.md) · [Svenska](sv/ENGINE.md) · [ไทย](th/ENGINE.md) · [Türkçe](tr/ENGINE.md) · [Українська](uk/ENGINE.md) · [Tiếng Việt](vi/ENGINE.md) · [中文](zh/ENGINE.md)

---

# VDLU engine (`update.sh`)

Flashless, incremental update client for KSU/Magisk modules. Implements the
`DIFF -> FETCH -> APPLY -> COMMIT` cycle as a resumable transaction. Conforms to `INTERFACES.md` (the law
of convergence).

Pure POSIX sh (mksh/busybox/toybox). **SLIM:** it depends only on toybox (`sha256sum`/`gzip`/`base64`/`date`/`awk`/`sed`/`grep -o`/`find`/`head -c`/`tail -c`/`wc -c`) +
the embedded `ed25519-mini` (ed25519 verify, **no openssl on the device**) + a static `curl` **fetched** on the
first https update (the WebUI does the `fetch()`, persists it in Tier-2, and `install-tool` verifies its
signature+hash BEFORE using it). `file://` needs no curl. Zero dependency on `jq`.

## Invocation

```sh
VDLU_DIR=/data/adb/<mod>/vdlu MODULE_DIR=/data/adb/modules/<mod> MODID=<mod> \
  sh $MODULE_DIR/vdlu/update.sh <cmd>
```

`rc 0` = ok, `rc != 0` = error (reason on stderr). `vdlu-verify` is delivered by another component
(signature in `INTERFACES.md §6`), the engine only calls it.

| cmd | does |
|---|---|
| `check` | read-only DIFF, prints `{"update":bool,"from":N,"to":M,"fetch":K,"reboot":bool}`, changes nothing |
| `run` | full LIVE cycle + stages REBOOT-hard, honors `cancel`, progress in `journal.json` |
| `resume` | resumes the pending transaction (`target.json`) from the current phase, idempotent, does **not** swap the `.so` |
| `boot` | pre-zygote mode: resume **+** swaps the `staged/*.vdlu-new` → closes `PENDING_REBOOT`→`DONE`. With no pending transaction, it runs a fresh cycle and applies everything (including the `.so`) in a single boot |
| `status` | prints `journal.json` (or `{"state":"idle"}`) |
| `cancel` | creates `$VDLU_DIR/cancel`, a `run` in progress stops at the next safe point |

## State machine (journal.json)

```
DIFFING -> PLANNED -> FETCHING -> FETCHED -> APPLYING -> APPLIED_LIVE -> (PENDING_REBOOT | DONE)
```

`DONE` only once a re-hash of EVERYTHING matches. If any REBOOT-hard was staged ⇒ `PENDING_REBOOT` (never a
bogus `DONE`). `ERROR` on any failure, without corrupting the module (the applied LIVE files are reverted
from `rollback/<v>/`, nothing "half-applied lying about it"). The `fetch` phase also has a benign exit, **`DEFERRED`**:
the download was deferred by `net_policy` (network not allowed), plan/target persist and it resumes on the next
check/boot (the WebUI shows a blue info toast "waiting for X network", not an error). A `.zip` of the module waiting for
the reboot, or a busy module, ends in `DEFERRED` too.

## Rigor guarantees

- **FETCH:** gated by `net_policy` (any/wifi/mobile, http/https only, `file://` never). A disallowed network ⇒
  `DEFERRED` (resumable), without spending data. Downloads only what is missing into `<sha>.part` (curl with
  `--connect-timeout` + `--speed-time`, never hangs), decompresses `gz` (toybox `gunzip`), checks `sha256sum` ==
  manifest, atomic `mv` to `blobs/<sha>`. A cached+ok blob is skipped. It can seed the blob from an unchanged
  local file (dedup/offline). **3 failures on the same blob = the phase aborts without applying anything.** It
  only becomes `FETCHED` with ALL the plan's blobs present+verified. At toolchain setup it logs the resolved
  TLS trust (CA path + readability, bundle size and cert count) so a boot-time curl `rc 77` is self-explaining
  in `boot.log`, distinguishing an empty store from an unreadable one (the boot SELinux-context case).
- **APPLY** (only from `FETCHED`): `live`/`soft` → backup to `rollback/<v>/` → `.vdlu-tmp` → `chmod` → verify →
  atomic `rename`. `reboot` → materializes into `staged/<path>.vdlu-new` (does NOT touch the live inode).
  `delete[]` → backup → remove (files and links, never a directory). Idempotent (a file already at the target hash is skipped, only its
  mode is set when the version changed it). A failure reverts what was applied, each file by copy and rename.
- **COMMIT:** re-hash of every `live`/`soft`, only then does it write `current.json`. With staged files ⇒
  `PENDING_REBOOT`. `boot` does `mv -f staged/....vdlu-new $MODULE_DIR/<path>` (pre-zygote) + re-verifies +
  `DONE`.
- **cancel:** checked between files (safe point), removes the in-flight `.vdlu-tmp`/`.part`, deletes `cancel`,
  leaves the journal resumable (`cancelled:true`, `error:null`).
- **mkdir-lock `$VDLU_DIR/lock.d`** serializes (flock is unworkable on toybox, stale-recovery by PID). The
  PATIENT boot-retry does not hold the lock while waiting (`acquire_lock_try`+release between tries) nor a
  wakelock, so it stays battery-safe. A crash/network/reboot mid-way → `resume`/`boot` continues.
- `boot` is started by post-fs-data, pre-zygote. When files are staged the hook waits for it, up to 6 s, so the
  `.so` swap lands before any process maps it. With nothing staged it runs in the background. The patient boot-retry only engages with a non-file (http) source AND
  `boot_retry_minutes>0`, and runs in the background.
- **profile=hardened** ⇒ `vdlu-verify` mandatory on the manifest BEFORE use, failure = abort, downgrade blocked
  (monotonic version). **trusted** ⇒ verify is best-effort, but every blob's hash is ALWAYS checked.
  Downgrade is blocked here too: to go back, install the older `.zip`.
- **Module-update key allowlist (both profiles):** `verify_manifest` rejects, fail-closed, any manifest whose
  `key_id` is not in the configured `key_id` allowlist (see INTERFACES §5/§6) BEFORE the pubkey is selected, so
  a lower-trust key that merely sits in the keyring (e.g. a fingerprint-feed key) can never sign a flashless
  root update. Default-safe when unset: single-key keyring → that one key, multi-key keyring → rejected until
  `key_id` is pinned.
- **Trust-anchor exclusion (VDLU#2):** the engine IGNORES every `vdlu/` path in a fetched plan (`update.sh`,
  `vdlu-verify`, `verify/*`, `keyring/*`, config). They are never fetched, applied, or deleted, even if a signed feed
  carries them. A feed can never swap the on-device verifier or signing key, the trust anchor changes only by a
  full signed re-flash, so a single leaked signing key cannot persist root over the wire.
- **Busy-defer (opt-in `apply_busy_file`):** with `apply_busy_file` set (an absolute path the host module
  touches during its own operations, e.g. a running backup), APPLY is deferred while that path exists, so an
  update never swaps module files mid-operation. The blobs are already fetched, so the next trigger applies
  with no re-download.
- **A `.zip` waiting for the reboot:** the manager keeps an installed `.zip` in `modules_update/<id>` and puts it in
  place of the module at the next boot, without comparing versions. `run` looks at it first. Identical to the live
  module (the installer activated it at once) ⇒ it is removed, or it would undo the update. Different ⇒ `DEFERRED`,
  and the update goes on after the reboot.
- **Back to an older `.zip`:** a file that is absent, unchanged since `current.json` and not listed in
  `vdlu/baseline.json` came over the feed and was lost with the flash, so it is fetched again. One that the baseline
  lists was removed by the installer and stays out.
- **Lite installs:** `vdlu/omit` lists what this `.zip` leaves out, see INTERFACES §3.
- **Size ceilings:** 128 MiB per file (`MAX_FILE_BYTES`) and 2 MiB per manifest (`MAX_MANIFEST_BYTES`),
  enforced before read in both `update.sh` and `vdlu-verify` (anti decompression-bomb / anti-OOM).
- Degrades gracefully: missing binary / network down / disk full → a clear error on stderr + `state:ERROR` in
  the journal, without corrupting the module.

## JSON parsing without jq

A gron-style flattener in `awk` (pure POSIX: `substr`/`index`/`gsub`/`split`/`printf` + locals passed as
parameters) tokenizes the manifest char-by-char and emits one `path<TAB>value` line per scalar leaf
(`files/0/sha256<TAB>ab..`, `version<TAB>6`, `delete/0<TAB>etc/x`). Robust against compact OR pretty-printed
JSON. The `sh` consumes it with `grep`/`cut`, the per-file plan is reassembled in a 2nd `awk` into TSV
(`class st mode enc sha size path`), which becomes `$VDLU_DIR/plan.tsv`.

## State files (in `$VDLU_DIR`, Tier-2)

| file | role |
|---|---|
| `config` | key=value (`source`/`profile`/`channel`/`net_policy`/`key_id`/`apply_busy_file`/`boot_retry_*`/…, see INTERFACES §5) |
| `current.json` | manifest of the ACTIVE version (diff base), absent = never updated |
| `target.json` | pinned manifest of the in-flight transaction (presence = active transaction), becomes `current.json` on `DONE` |
| `plan.tsv` / `plan.del` | plan + per-file progress (st) / paths to delete |
| `journal.json` | progress for the WebUI (regenerated on each transition) |
| `blobs/<sha256>` | cache of verified original content, emptied when the transaction is `DONE` |
| `rollback/<version>/<path>` | backup of overwritten files (undo, keeps the last 3) |
| `staged/<path>.vdlu-new` | REBOOT-hard awaiting swap at boot |
| `lock.d/` | mkdir-lock (flock unworkable on toybox, stale-recovery by PID) |
| `prop.kept` | which published `module.prop` the installed one stands for, when `vdlu/omit` keeps its `updateJson` |
| `tools/<abi>/curl` | fetched static curl (slim bootstrap), persists across updates |
| `cancel` | cancel request |

<!-- doc-footer -->

---

> _This documentation was generated with Claude (Anthropic) and is maintained by VD171. Corrections and improvements are welcome, see [CONTRIBUTING.md](../CONTRIBUTING.md)._
