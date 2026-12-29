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

> **Languages:** English · [العربية](ar/INTERFACES.md) · [Čeština](cs/INTERFACES.md) · [Deutsch](de/INTERFACES.md) · [Español](es/INTERFACES.md) · [فارسی](fa/INTERFACES.md) · [Français](fr/INTERFACES.md) · [हिन्दी](hi/INTERFACES.md) · [Bahasa Indonesia](id/INTERFACES.md) · [Italiano](it/INTERFACES.md) · [日本語](ja/INTERFACES.md) · [한국어](ko/INTERFACES.md) · [Nederlands](nl/INTERFACES.md) · [Polski](pl/INTERFACES.md) · [Português](pt/INTERFACES.md) · [Русский](ru/INTERFACES.md) · [Svenska](sv/INTERFACES.md) · [ไทย](th/INTERFACES.md) · [Türkçe](tr/INTERFACES.md) · [Українська](uk/INTERFACES.md) · [Tiếng Việt](vi/INTERFACES.md) · [中文](zh/INTERFACES.md)

---

# VDLU interface contract (the seam between the components)

**Law of convergence:** every component conforms to this file. The pieces have to **fit together**. The
CLI signatures, file names and JSON keys below are **immutable** (a change means aligning here first).

Principles inherited from the repos: **pure POSIX sh** on the device (no bashisms, runs with toybox/busybox +
toybox's `sha256sum`/`gzip`/`base64`/`awk`/`sed`/`grep -o`/`find`/`head -c`/`tail -c`/`wc -c` + the fetched `curl` + the embedded `ed25519-mini`, slim, no bin
bundle), **zero gratuitous comments**, **always release**, **rigor on failure** (resumable transaction, nothing
bogusly "done", nothing lost), **nothing loosened**.

---

## 1. State layout (Tier-2, outside the module dir)

```
$VDLU_DIR = /data/adb/<module>/vdlu
  config               # key=value (§5)
  current.json         # manifest of the ACTIVE version (diff base); absent = never updated
  journal.json         # transaction in progress (§4); absent = idle
  cancel               # presence = cancel request (WebUI creates it; engine deletes it on stop)
  lock.d/              # mkdir-lock (flock unworkable on toybox; stale-recovery by PID + its start time)
  blobs/<sha256>       # cache of verified blobs (ORIGINAL content, already decompressed); emptied when the transaction is DONE
  rollback/<version>/<path>   # backup of overwritten files
  staged/<path>.vdlu-new      # REBOOT-hard awaiting swap at boot
  target.json          # PINNED manifest of the in-flight transaction (presence = active transaction; becomes current.json on DONE)
  plan.tsv  plan.del   # engine's internal plan (progress); the WebUI IGNORES it (reads only journal/config/current)
  prop.kept            # published + installed hash of module.prop, when vdlu/omit keeps its updateJson
  target.bak  plan.settled  repair   # target copy, 'live files verified' mark, version to finish after both copies are lost
```
`cancelled:true` in the journal = the engine stopped on a cancel (a non-terminal, resumable state, `error`
stays null).

Engine vendored in the module: `$MODULE_DIR/vdlu/update.sh` (+ `vdlu-verify`). `$MODULE_DIR =
/data/adb/modules/<module>`. The engine receives via env: `VDLU_DIR`, `MODULE_DIR`, `MODID`.

## 2. Engine CLI (ENGINE component)

`sh update.sh <cmd>` returns rc 0 = ok, !=0 = error (stderr has the reason). `check` always returns 0, and a check that could not be done prints `{"ok":false,"error":"busy|offline|check_failed"}`:

| cmd | does |
|---|---|
| `check` | DIFF: downloads the manifest, compares, prints a 1-line JSON `{"update":bool,"from":N,"to":M,"fetch":K,"reboot":bool}`, changes nothing. Device AHEAD of the feed (downgrade blocked) = a BENIGN state: `{"update":false,"ahead":true,"from":N,"to":M}` + rc0 (never "check failed"). do_diff rc: 2 fetch/parse, 3 verify/meta, 4 ahead, 5 same version, 6 plan not written, 7 installed version unreadable |
| `run` | full cycle: DIFF→FETCH→APPLY→COMMIT, honors `cancel`, writes progress to `journal.json`, applies LIVE, stages REBOOT-hard |
| `resume` | resumes the `journal.json` transaction from the current phase (idempotent) |
| `boot` | pre-zygote mode: `resume` + does the SWAP of the `staged/*.vdlu-new` (applies the `.so`), closes `PENDING_REBOOT`→`DONE` |
| `status` | prints `journal.json` (or `{"state":"idle"}`) |
| `cancel` | creates `$VDLU_DIR/cancel` (a `run` in progress stops at the next safe point) |

Blob/manifest source: `source` from the config. `<source>` + `/manifest.json`, `/blobs/<sha>`, `/blobs/<sha>.gz`.
`source` begins with `https://` (static curl fetched, TLS) or `file://` (local staging).

## 3. manifest.json (produced by the PRODUCER, consumed by the ENGINE)

```json
{ "schema":1, "module":"<id>", "version":<int>, "version_name":"<str>", "built":"<ISO8601>",
  "engine_min":5, "key_id":"<str>", "channel":"stable",
  "files":[ {"path":"webroot/index.html","sha256":"<hex64>","size":<int>,"mode":"0644","enc":"raw|gz","class":"live|soft|reboot"} ],
  "delete":["<path>"], "sig":"<base64>" }
```

- `files[]` = the COMPLETE target tree. `class`: `live` (webroot/bin/lib/confs/scripts-on-demand/module.prop) ·
  `soft` (service.sh/post-fs-data.sh/boot-completed.sh) · `reboot` (`zygisk/**/*.so`, `system/**`, `*.rule`).
  Default by path, never downgrades `reboot`→`live`.
- `enc`: `gz` (gzip `-9 -n`, deterministic, toybox gunzip on the device) only when it compresses well AND the
  size is significant, `sha256` is ALWAYS of the original content.
- `sig`: signature of the canonical manifest WITHOUT the `sig` field (§6).
- **Trust-anchor exclusion (engine-side, VDLU#2):** the engine DROPS from the plan any `files[]`/`delete[]`
  path under `vdlu/` (its own `update.sh`/`vdlu-verify`/`verify/*`/`keyring/*`/config), never fetched,
  applied, or deleted, even if a signed feed carries them. The on-device trust anchor changes only by a full
  signed re-flash, not over the wire, `vdlu-pack` also excludes `vdlu/` producer-side, so this is a second,
  engine-side guard against a leaked signing key.
- **Per-ABI plan reduction (engine-side, VDLU#3):** the feed is packed from the universal-full zip (all 4 ABIs
  `arm64-v8a`/`armeabi-v7a`/`x86`/`x86_64`), but `customize.sh` prunes every install to the device's SINGLE
  in-use ABI. The engine detects that single on-device ABI (the one `bin/<abi>`, `vdlu/verify/<abi>`,
  `verify/<abi>`, `lib/<abi>` or `zygisk/<abi>.so` present under `MODULE_DIR`, else `getprop
  ro.product.cpu.abi`) and DROPS from the plan every path carrying a known-ABI segment that is NOT the device's, so a pruned/per-ABI install is not pushed back toward the universal-full tree (~255 MiB). ⛔ **HARD: this
  is a plan REDUCTION only (never adds/alters a path) and runs AFTER `validate_plan`, so the security checks
  always see the FULL manifest**. It cannot hide a malicious update of the device's own-ABI or non-ABI files.
  **Fail-SAFE:** if the ABI cannot be detected it drops nothing (behaves as before). The feed stays
  universal-full-packed (no `vdlu-pack` change).
  A second ABI the device also runs (`ro.product.cpu.abilist`) stays in the plan only under `zygisk/`, where the system loads the library into every app, so the 32-bit one beside the 64-bit one is updated too.

**Lite and per-ABI `.zip`s (`vdlu/omit`).** The feed is packed from the full tree. A `.zip` that leaves files out on
purpose ships `vdlu/omit`, one path or shell pattern per line (`#` starts a comment). An update over the feed skips the
listed files that are not on the device, updates the ones that are, and keeps the installed `updateJson` in
`module.prop`. An empty list, or one with only comments, keeps just the `updateJson`. Like everything under `vdlu/`, it
changes only by a flash, and `vdlu-pack` never puts it in the feed.

## 4. journal.json (ENGINE writes, WEBUI reads, the progress contract)

```json
{ "schema":1, "module":"<id>", "target":<version>, "from":<version>,
  "phase":"diff|fetch|apply|commit", "state":"DIFFING|PLANNED|FETCHING|FETCHED|APPLYING|APPLIED_LIVE|PENDING_REBOOT|DONE|ERROR|DEFERRED",
  "total":<int>, "done":<int>, "current":"<path>", "bytes":<int>, "reboot_pending":bool,
  "cancelled":bool, "error":"<str|null>", "updated":"<ISO8601>",
  "items":[ {"path":"<p>","sha256":"<h>","class":"<c>","st":"pending|fetched|applied|staged|skipped"} ] }
```

State machine (fixed order): `DIFFING→PLANNED→FETCHING→FETCHED→APPLYING→APPLIED_LIVE→(PENDING_REBOOT|DONE)`.
`DONE` only once a re-hash of EVERYTHING matches. A staged REBOOT-hard ⇒ `PENDING_REBOOT` (not `DONE`). Exits
from the `fetch` phase: `ERROR` (hard failure) or `DEFERRED` (net_policy blocked the download, benign/resumable,
not an error). `DEFERRED` also ends a run whose module is busy (`current` = `module busy`) or has a `.zip` waiting for the
reboot (`current` = `zip waiting for the reboot`).

Every `run`/`resume` ends in a terminal state, even when it stops at the diff: `ERROR` (`error` is `offline` or the reason), or `DONE` with `phase:"diff"` when there was nothing to apply. A module that is busy (`apply_busy_file`) ends in `DEFERRED`.

## 5. config (key=value, one per line, editable in the WEBUI)

```
auto_on_webui_open=0
auto_on_reboot=1
source=https://<user>.github.io/<repo>/<module>
channel=stable
# trusted | hardened. CODE DEFAULT (line absent) = hardened (fail-closed)
profile=trusted
# any (Wi-Fi+mobile) | wifi (Wi-Fi only) | mobile (mobile only) - gates the DOWNLOAD by network type
net_policy=any
# ⚠️ SUPERSEDED by net_policy (not consumed by the engine)
allow_metered=0
# WEBUI-ONLY (not consumed by the engine): 1 = suppress the update bar (reboot banner);
# the update still applies in the background. The bar's per-version "x" dismissal is
# persisted WebUI-side (localStorage, per-module), so it survives a WebUI restart.
silent_update=0
# relative to $MODULE_DIR/vdlu (keyring of pubkeys for verify)
pubkey_dir=keyring
# ALLOWLIST of accepted MODULE-UPDATE signing key id(s), comma-separated (rotation).
# UNSET = default-safe: a single-key keyring accepts only that one key; a MULTI-key
# keyring (one that also ships a fingerprint-feed key) MUST pin its module key here.
key_id=
# empty = auto-detect of the Android trust store; set a path to override
ca_path=
# empty = auto-build a CA bundle from the trust store; set a path to a bundle to override
ca_cert=
# empty = derived from source (.../vdlu-tools); feed of the static curl
tools_source=
# OPT-IN: absolute path the host module touches during its own operations (e.g. a
# backup). While it EXISTS, APPLY is deferred to the next trigger (blobs already
# fetched, no re-download) so an update never swaps module files mid-operation. UNSET = off.
apply_busy_file=
# seconds between probes when BOOT finds the device offline (floor 5s)
boot_retry_interval=30
# ceiling of the PATIENT retry (AWAKE-time) only at boot; 0 = off. Battery-safe (no wakelock,
# no held lock, route probe never wakes the radio) -> a generous ceiling is ~free
boot_retry_minutes=0
```

**Boot retry (offline), patient and battery-safe:** only at `boot` (never on check/auto-open). If the manifest
fetch fails due to NETWORK (`fetch_offline` classifies by the fetcher's exit), it waits and retries until
success OR `boot_retry_minutes` of AWAKE-time is exhausted. A design that **holds nothing and does not drain**:
- **Zero wakelock:** between tries it is `sleep`, which freezes in deep-sleep → the device sleeps normally
  (~zero battery), the retry pauses and resumes once the device is already awake.
- **Zero held lock:** `acquire_lock_try`+release BETWEEN tries (does not hold the lock while waiting) →
  `run`/manual check never block, if a manual run stages a TARGET in the meantime, the boot defers.
- **Does not wake the radio for nothing:** a `net_allowed` probe (via `net_type`/`ip route get`, a kernel route
  lookup that respects Android's policy-routing, no packet) gates each try, so it only spends a fetch once the
  network has appeared.
- NEVER retries a deterministic failure (manifest/sig/downgrade). `--connect-timeout 15` on the fetch (does not
  hang on a captive portal). `boot` finishes the `.so` swap before zygote (the hook waits for it up to 6 s), so with
  `boot_retry_minutes>0`, an http source and no network, the engine keeps trying in the background for up to that time, and
  the boot of the device does not wait for it.
- ⛔ **HARD: turning on `boot_retry_minutes>0` requires the PATIENT engine** (the one with
  `net_allowed`+`acquire_lock_try`). The PREVIOUS boot-retry (holds the lock the whole
  window + retries blind curl offline) **DRAINS the battery/wakes the radio**. Turning the retry on in an old
  engine is a footgun. When enabling it, vendor the current engine.

**`net_policy` (any|wifi|mobile):** gates the **DOWNLOAD** by network type. `net_type()` classifies the egress
of `ip route get` (cellular iface `rmnet`/`ccmni` = mobile, everything else = wifi, and a `v4-<iface>` clat counts as its base iface, kernel lookup, no
packet). `net_allowed()` compares against `net_policy` and gates `do_fetch` (blobs) + the patient boot-retry
probe. The **manifest check is not limited** (tiny → the UI reports an update on any network), only the download
waits for the allowed network. A download on a non-allowed network = the **`DEFERRED`** state in the journal
(NOT ERROR, a gentle blue INFO toast "waiting for X network", plan/target persist, it resumes on the next
check/boot on the right network). `net_policy` **supersedes** `allow_metered` (which was never consumed).
(`file://` is never gated).

## 6. Signature (PRODUCER signs on the PC via openssl, ENGINE verifies on the device via ed25519-mini)

- Canonicalization: the manifest WITHOUT `sig`, keys sorted, compact JSON (no superfluous spaces), UTF-8.
  What is signed/verified = the `sha256` hex of that canonical form (gives cross-tool determinism).
- `producer/vdlu-sign <manifest.json> <privkey.pem> <key_id>` → injects `key_id` + `sig` (base64 of the ed25519 signature of the canonical sha256) into the manifest, in place.
- `engine/vdlu-verify <manifest.json> <keyring_dir>` → rc 0 if the `sig` matches the `<key_id>.pub` pubkey in
  the keyring (SLIM: pubkey **RAW 32 bytes**). Internally, no openssl: toybox `sha256sum`/`base64 -d` + the
  embedded `ed25519-mini` binary (CLI `ed25519-mini <pub32> <msg> <sig64>`, rc 0=valid/1=invalid/2=usage).
  rc!=0 = reject. **`profile=hardened` ⇒ verify mandatory, failure = abort.**
  `profile=trusted` ⇒ verify is best-effort (source already trusted via SSH), but every blob's hash is ALWAYS checked.
- **Module-update key allowlist (fail-closed, before pubkey selection):** the manifest's `key_id` must be an
  accepted MODULE-UPDATE key before `<key_id>.pub` is selected. Config `key_id` (§5) is that allowlist. A
  keyring may ALSO carry a lower-trust key (e.g. a fingerprint-feed key, automated, different account), without
  the allowlist a manifest signed by that key would verify and apply a full flashless root update if it leaked.
  `verify_manifest` enforces it in BOTH profiles and passes the resolved set to `vdlu-verify` via the
  `VDLU_KEYID_ALLOW` env (so the standalone verifier agrees). UNSET is default-safe (single-key keyring → that
  key only, multi-key keyring → rejected until `key_id` is pinned). The fingerprint-feed trust root is a
  SEPARATE path with its own pinned key and is not affected.
- `producer/vdlu-keygen <id> <out>` → generates `<id>.pem` (priv) + `<id>.pub` (PEM, for tooling on the PC) +
  `<id>.pub.raw` (**RAW 32B** = the `<id>.pub` of the slim keyring on the device). openssl `genpkey -algorithm ed25519`.

## 7. Blob verification (ENGINE)

Downloads `<source>/blobs/<sha>` (or `.gz` if `enc=gz`), writes `.part`, if `gz` decompresses (`gunzip`),
checks `sha256sum` == the manifest's `sha256`, match → atomic `mv` to `$VDLU_DIR/blobs/<sha>`. 3 failures on
the same blob = aborts the phase (nothing applied). A blob already in `$VDLU_DIR/blobs/<sha>` with an ok hash =
skips the download.

## 8. APPLY by class (ENGINE)

- `live`/`soft`: backup `rollback/<v>/<path>` → writes `$MODULE_DIR/<path>.vdlu-tmp` from the blob → `chmod mode` →
  atomic `rename` over the target. Already at the target hash = skip. (In the Zygisk variant the write goes to
  the mounted dir = per-file merge, never `rm -rf` of the dir.)
- `reboot`: materializes into `$VDLU_DIR/staged/<path>.vdlu-new` (does NOT touch the live one). The swap is at `boot`.
- `delete[]`: backup → remove. Files and links only: a directory is kept, it may hold the user's files.

## 9. WEBUI ↔ ENGINE (WEBUI component)

- Fires: `ksu.exec("sh $MODULE_DIR/vdlu/update.sh run")` (background).
- Progress: a light poll `ksu.exec("cat $VDLU_DIR/journal.json")` every ~1s, renders `{phase,state,total,done,current,bytes}`.
- Liveness: journal absent for 8 ticks ⇒ "no response". Journal FROZEN (same values) for 20 ticks (5 ticks while `DIFFING`) ⇒ checks `lock.d` and its pid: alive = carries on (slow fetch of 1 blob), dead = error + Resume. Without this, a run that died mid-fetch would freeze the toast at "updating". A journal left by a PREVIOUS run is not an answer to a new one: the launch returns it, and the poll ignores it until it changes or the engine is gone.
- Cancel: `ksu.exec("touch $VDLU_DIR/cancel")`. The launch command removes a leftover one first, and the engine clears it when the transaction ends.
- Config: reads/writes `$VDLU_DIR/config` (key=value) in an "Updates" tab. One write at a time, each on a fresh read and landed by rename, and never when that read failed. Comments and unknown keys survive.
- Toast: bar + `phase done/total · current`, on finish with `reboot_pending` ⇒ a persistent banner "reboot to activate the .so".
- Update bar (reboot banner): dismissible via "x", and the dismissal is persisted WebUI-side (localStorage, per
  module, keyed by the target version) so it survives a WebUI restart. A LATER version re-shows the bar. The
  `silent_update` config toggle (Updates panel) suppresses the bar entirely, but the update still applies.
- Auto-open (`auto_on_webui_open=1`): does a QUIET `check()` first (no progress toast), only fires the `run`+persistent toast if `update && fetch>0`. Up-to-date/ahead/nothing-new = an inline result in the panel, zero leftover toast. Non-intrusive like the manual button (the toast only appears when there is a real download). The curl bootstrap is one-time.

## 10. Adoption into a host module (ADOPTION): the wiring an adopter applies

Vendoring VDLU into a module is a set of copy-paste snippets, not a running component.
[`docs/QUICKSTART.md`](QUICKSTART.md) is the step-by-step checklist, and it covers:
- the `auto_on_reboot` hook in `post-fs-data`/`service.sh` (pre-zygote → `update.sh boot`) and `auto_on_webui_open`.
- the `config` defaults + the embedded keyring + the vendoring (`<module>/vdlu/`).
- the WebUI panel wiring and the release-side `vdlu-pack` + `vdlu-sign` + `baseline.json` steps.

## 11. Fetched toolchain + baseline (SLIM, Approach B)

**Layout in the module (zip):** `vdlu/{update.sh, vdlu-verify, config.default, keyring/<id>.pub (RAW 32B),
verify/<abi>/ed25519-mini, baseline.json}`. **NO** `bin/` (openssl/curl/zstd). `customize.sh` can prune
`verify/` down to the device's ABI (`vdlu-verify` finds the mini at `<dir>/ed25519-mini` OR `<dir>/verify/<abi>/ed25519-mini`).

**ed25519-mini** (embedded binary, verify-only): `ed25519-mini <pubkey32> <msg> <sig64>` → rc 0=valid,
1=invalid, 2=usage/IO. msg = the exact signed bytes (does NOT re-hash). TweetNaCl PD, one binary per ABI linked only against bionic, PROVENANCE.

**tools-feed** (public/https profile only): served at `<tools_source>` (default derived: swaps the last segment
of `source` for `vdlu-tools`, e.g. `https://<user>.github.io/<repo>/vdlu-tools`). Contains:
- `tools-manifest.json`: a SIGNED `vdlu-pack` manifest over the `<abi>/curl` tree, pinning the `sha256` of
  each curl (same `release-2026` key).
- `<abi>/curl`: the RAW **static** curl (self-contained, ~1.5MB, curl 8.24.0 + mbedTLS, API 26). 🪤 mbedTLS does NOT
  carry a CA bundle: `fetch_url` passes `--capath` (auto-detect of the Android trust store: `/system/etc/security/cacerts`
  → APEX conscrypt, `ca_path` overrides). No capath = error 60. The integrity is the ed25519, the cert-check is defense-in-depth.

**install-tool** (ENGINE): `update.sh install-tool <abi>` reads `$VDLU_DIR/.work/{tools-manifest.json, tool.<abi>}`
(the WEBUI downloads it via `fetch()` and writes it there), **verifies the tools-manifest signature (ed25519-mini,
MANDATORY in any profile)** + the curl's hash == manifest + that it runs on this device, and only then installs it to `$VDLU_DIR/tools/<abi>/curl` (0755).
The curl runs as root → sig+hash before exec closes the RCE. Persists in Tier-2: never re-downloaded (except on uninstall).

**fetch-bootstrap** (WEBUI, `ensureToolchain()`): runs before check/run/resume. `file://` = no-op, curl ALREADY
available (Tier-2, OR `module/bin/<abi>/curl` from a **self-bundled** module, OR system) = no-op
(VDLU reuses the existing curl), only `https` **with no curl at all** downloads curl + tools-manifest via the webview, writes
them to `.work` (chunked base64 via `ksu.exec`), calls `install-tool`. Trust = the on-device check, not the download.

> 🪤 **Slim (fetch-bootstrap) ≠ mandatory.** A module whose `bin/` exists for ITS OWN features (e.g. it bundles
> restic/rclone/age/tar/curl...) does **not** slim down to ~2MB nor download curl. VDLU adopts the slim engine
> (gz, mini, baseline, fixes) and **reuses** the embedded toolchain. Only modules without their own toolchain
> gain the ~2MB.

**baseline.json** (fix from:0): the release copies the UNSIGNED `manifest.json` of the shipped version to
`vdlu/baseline.json` (it arrives inside the flashed `.zip`, so it needs no key), on a fresh install the engine seeds `current.json` from it (`init_paths`, only if absent) → the
device is born "current", with no auto-update of itself and no re-fetch.

<!-- doc-footer -->

---

> _This documentation was generated with Claude (Anthropic) and is maintained by VD171. Corrections and improvements are welcome, see [CONTRIBUTING.md](../CONTRIBUTING.md)._
