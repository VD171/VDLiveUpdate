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

# Security and Trust Model

VDLU updates a module in place, over the network, as root. That is a lot of power pointed at a file that comes from a feed, so the whole engine is built on a single assumption:

> **Every field in the manifest is hostile input.**

A feed can be poisoned at the source, or swapped and mangled in transit by a MITM. When that happens the manifest still arrives looking like a manifest: it carries file paths, `sha256` strings, a `delete[]` list, modes, classes and an encoding flag. VDLU treats none of those as trustworthy. It validates the entire plan before it downloads a single byte, and it never lets a manifest value reach a shell.

This page is the full trust story. See [[Feed Format]] for the manifest schema it validates, and [[Engine]] for where these checks sit in the DIFF -> FETCH -> APPLY -> COMMIT transaction.

---

## Supported versions

Security fixes land in the latest `ENGINE_VERSION`. A signed manifest declares the
minimum engine it needs via `engine_min`, and the on-device engine refuses a manifest
that asks for more than it implements. Older vendored engines are expected to
**re-vendor** to pick up a fix, not to be back-patched in place.

| ENGINE_VERSION | status |
|---|---|
| 16 (current) | supported: a device with no `curl` downloads through the `wget` of busybox, and with no network it says so |
| 15 | superseded: with no room for the backup copies nothing is swapped, a rollback removes only what the update itself created, and a `.zip` still being extracted is left alone |
| 14 | superseded: a file that a newer version brought is installed again after going back to an older `.zip`, a `.zip` waiting for the reboot is respected and one already live cannot undo an update, a full disk or a power cut can neither lose a pending update nor leave a file cut short, `delete[]` never removes a directory, and a lite install stays lite (`vdlu/omit`) |
| 13 | superseded: every `run`/`resume` ends in a terminal journal state (`ERROR` with the reason, `DONE` or `DEFERRED`), a cancel request expires with its own transaction, and the same-version and downgrade guards hold even without a `current.json` |
| 12 | superseded: a `run` or `boot` with nothing to apply no longer leaves the journal in `DIFFING`, and a lock another process is just taking is never mistaken for a stale one |
| 11 | superseded: a feed whose `version` equals the installed `versionCode` is never re-applied over the live tree (`validate_meta` returns "up to date", both profiles), so a same-version feed cannot re-hash and overwrite an on-device change. Releases are immutable and always bump the versionCode, so same-version is never a legitimate forward update |
| 10 | superseded: `clear_stale_journal` also runs at the start of `run`/`resume` (not only `boot`), so a module reflashed to a higher `versionCode` cannot resume a stale downgrade plan when run or resume fires before a reboot (closes the pre-reboot revert-ahead-of-feed window) |
| 9 | superseded: the `check` verb always returns parseable JSON (`busy`/`offline`/`check_failed`, never an empty response) and bounds the manifest fetch time, so the WebUI stays responsive during a concurrent check |
| 8 | superseded: ABI-aware plan reduction (drops other-ABI paths so a pruned per-ABI install stops re-fetching the universal-full tree, a pure reduction run after `validate_plan`, fail-safe when the device ABI is undetectable) |
| 7 | superseded: never revert a module ahead of the feed (the live installed `versionCode` floors the "from" version), boot self-heal of a stale downgrade plan |
| 6 | superseded: boot self-heal of a stale `target <= 0` journal (a removed stub's baseline 0 no longer drives any UI or boot action) |
| 5 | superseded: engine-side trust-anchor exclusion (the `vdlu/` dir is ignored even if a feed carries it), 128 MiB per-file / 2 MiB manifest ceilings |
| 4 | superseded: `key_id` allowlist, dot-segment/trailing-slash path rejection, size caps, check-time lock |
| <= 3 | unsupported: re-vendor the current engine |

Any change to engine verification or apply logic bumps `ENGINE_VERSION`.

---

## The core idea: fail-closed, before anything happens

`validate_plan()` runs inside the `check`/diff phase, **before** any fetch and **before** any apply. It walks every entry in the planned file tree and every entry in `delete[]`, and if any single entry is malformed it **rejects the whole manifest** and the transaction never starts. There is no partial accept, no "skip the bad one and apply the rest". One bad field poisons the batch, on purpose.

A manifest is accepted only if **all** of these hold for **every** entry:

| Field | Rule | Why |
|---|---|---|
| `path` | not absolute, no `..` component, no `.` component, no leading `./`, no embedded `/./`, no trailing slash, no control character (tab / newline) | a path must stay inside `MODULE_DIR`, an absolute or `..` path is write-anywhere |
| `sha256` | matches `^[0-9a-f]{64}$` exactly | a non-hex sha would otherwise be interpolated into a shell path, it is the content address, so it must be a pure hex digest and nothing else |
| `mode` | octal only (`[0-7]`) | a mode string becomes a `chmod` argument |
| `size` | digits only, and `<=` the engine's size ceiling | bounds the download and the decompression |
| `class` | exactly `live`, `soft` or `reboot` | the class decides whether a file applies live or is staged for reboot |
| `enc` | exactly `raw` or `gz` | the encoding decides whether the blob is gunzipped |
| `delete[]` entries | the same path rules as above | a `delete[]` entry drives a removal, an unchecked `..` would be `rm` outside the tree |

Because this runs first, a poisoned manifest can never write outside the module, never delete outside the module, and never inject a non-hex token into a command line.

### Manifest values never touch a shell

The second half of the rule: even after a value passes validation, it is never interpolated into `sh`, and never fed to `awk system()`. The check command was deliberately rewritten to contain no `system()` call. Content addressing does the rest of the work: a blob is fetched by its `sha256`, written to a cache path named by that same `sha256`, and the downloaded bytes are re-hashed and compared before anything is applied. A value that is not a clean 64-hex digest never gets that far, because `validate_plan()` already rejected it.

### A second line of defense at apply time

`validate_plan()` blocks `..` **lexically**, but a pre-existing symlink already inside the tree could still redirect a write. So at apply time `contained()` resolves the real target path and confirms it sits under the module base, failing closed when it cannot resolve. Writes are atomic (write to a temp name, then `rename` over the target) and every overwrite is backed up to `rollback/` first. A failed backup aborts the apply rather than overwrite with no safety net.

---

## The two profiles

VDLU runs in one of two trust profiles, set by `profile=` in the config.

### `hardened` (the public default)

- **Signature is mandatory.** The manifest must carry a valid ed25519 signature from a key in the on-device keyring, or the transaction aborts.
- **Downgrade is blocked.** A manifest whose `version` is lower than the installed version is refused. An attacker cannot roll you back to a known-vulnerable build.
- This is the profile for any module distributed to the public over `https://`.

### `trusted` (private, SSH-staged source)

- Signature verification is **best-effort**: the source is a private `file://` or SSH-staged feed you control, so a missing or unverifiable signature does not hard-abort.
- **But every blob's `sha256` is still checked, always.** `trusted` relaxes *who signed the manifest*, never *whether the bytes match the plan*. Content integrity is non-negotiable in both profiles.

---

## Fail-closed by inversion

This is the subtle part, and it is the part most systems get wrong.

`trusted` is the **only** string that opts into relaxed verification. The engine does not test "is this `hardened`?" It tests "is this **not** `trusted`?":

```sh
prof=$(cfg profile hardened | tr -d '[:space:]')
...
if [ "$prof" != trusted ]; then
    # signature mandatory
fi
```

So **anything** other than the literal `trusted` resolves to hardened behaviour:

- the line is missing entirely -> hardened
- a typo like `hardend` -> hardened
- `trusted ` with a trailing space, or a `\r` from CRLF -> hardened
- `Trusted` with wrong case -> hardened
- a MITM-mangled value -> hardened

An earlier version defaulted a *missing* line to hardened, which still left a corrupted *value* falling through to the open path. That was a fail-open: a mangled profile string could silently accept an unsigned manifest, and an unsigned manifest means an attacker-supplied `.so` swapped in under MITM, which is root-level remote code execution. The inversion closes it. The only way to get relaxed verification is to spell `trusted` exactly, and even then the blob hashes are checked. The engine is never one typo away from accepting unsigned code. (The `tr -d` strips stray whitespace so a legitimate `trusted` with sloppy spacing is not wrongly rejected, without reopening the hole.)

**This test is load-bearing. It must stay `!= trusted` and never become `== hardened`.**

---

## The manifest is bound to the module

A single release key signs many modules. So a manifest that is validly signed, for a *different* module, could in principle be served to this one (a feed misconfiguration, a source swap, or a MITM redirect) and its signature would check out.

VDLU closes this with a bind: the signed `module` field inside the manifest must equal this install's `MODID`, or the manifest is rejected as a cross-module feed. Because `module` is inside the signed canonical form, an attacker cannot change it without breaking the signature. A validly signed feed for module B simply cannot be applied to module A.

---

## The slim on-device verifier

Verification on the device uses **ed25519-mini**, a tiny verify-only checker built on TweetNaCl (public domain). There is **no `openssl` on the device**.

- The keyring entry is the **raw 32-byte public key**, stored as `keyring/<key_id>.pub`. (The PEM public key is a PC-side artifact only. Copying a PEM into the device keyring breaks verification, since the verifier expects exactly 32 raw bytes.)
- `vdlu-verify <manifest.json> <keyring_dir>` reconstructs the canonical form (the manifest text with the `sig` field removed, compact, sorted keys), hashes it to the 64-char hex message the signature covers, decodes the base64 signature, checks it is 64 bytes, and asks `ed25519-mini <pub32> <msg> <sig64>` for a verdict. rc 0 = valid, anything else = reject.
- There is one binary per ABI (arm64-v8a, armeabi-v7a, x86, x86_64), linked only against bionic, with a `PROVENANCE.json` pinning the exact TweetNaCl sources, wrapper hash and build flags, so the thing running as root is auditable.
- The `key_id` from the manifest is itself sanitized (no `/`, no `..`, no quote) before it is used to pick a keyring file, so it cannot escape the keyring directory.

### The keyring is flash-only, verify-not-copy, stable

The keyring ships inside the module at flash time and does not get rewritten by the update engine. On re-vendor the rule is **verify, do not copy**: the keyring changes only on a deliberate key rotation, never as a side effect of an update.

### Key rotation does not brick older installs

When a signing key is rotated, the keyring ships **both the current and the previous raw public keys**. The verifier selects the key file by the manifest's `key_id`, so a feed still signed by the old key verifies against the old pubkey, and a feed signed by the new key verifies against the new one. A device that has not updated past the rotation keeps working. Nothing is stranded.

---

## The module-update key_id allowlist

Key rotation already means the keyring can legitimately hold more than one key, and a module can hold more than one for a second reason: it may ship a lower-trust key that signs a *different* feed. The fingerprint feed is exactly that case. A module can carry a narrow key whose only job is to sign a fingerprint feed, sitting in the same keyring right next to the release key that signs the module itself.

That raises a question the rotation story alone does not answer: once two keys live in the keyring, *which* of them is allowed to sign a **module update**? A module update is the most powerful thing a manifest can ask for, because it rewrites files the device runs as root. The verifier used to pick the pubkey named by the manifest's `key_id` and accept any key that happened to be present in the keyring. So the lower-trust fingerprint-feed key, if it leaked, could sign a module-update manifest and the device would honour it. That is a trust-root bypass: a key meant for one narrow job could drive a full flashless root update.

The fix pins the accepted module-update `key_id` to a fail-closed **allowlist**, checked **before** the pubkey is ever selected. The config key is `key_id`, and the engine resolves it like this:

- **A single-key keyring auto-pins that one key.** The common case needs no config at all: if the keyring holds exactly one key, that key *is* the allowlist, and nothing else can sign a module update.
- **A multi-key keyring must set `key_id`.** The moment a second key appears, the engine refuses to guess. It fails closed with "multiple keys in keyring; config must pin key_id" until the config names the key (or keys, comma-separated during a rotation window) that may sign module updates.

Because the check runs before pubkey selection, a manifest naming a key that is present but not allowlisted is rejected without the verifier ever loading that key. The resolved set is mirrored into `vdlu-verify` through `VDLU_KEYID_ALLOW`, so the slim on-device checker enforces the same pin and the two cannot disagree. This holds in **both** profiles: `hardened` and `trusted` both consult the allowlist, because the allowlist decides *which key* is a valid module-update root, not *whether* a signature is required.

The fingerprint feed keeps its own separate pinned trust root, `FEED_KEY_ID`. It is a distinct root with a distinct job, never reachable through the module-update path above, so pinning the module-update allowlist does not touch it and a leaked feed key still cannot sign a module update. This change bumped `ENGINE_VERSION` to 4.

---

## The engine-side trust-anchor exclusion

The allowlist above decides *which* key may sign a module update. A later change (`ENGINE_VERSION` 5) closes the adjacent risk from the other side: what a validly signed feed is even allowed to touch. A published feed carries the whole module tree, and that tree includes the module's own `vdlu/` directory: the engine, the `vdlu-verify` shim, the `verify/` binaries, the keyring and the config. Those are the trust anchor. If an update could rewrite them, a single leaked signing key could ship a new verifier or a new keyring and persist root indefinitely.

So the engine **ignores** every `vdlu/` path in a fetched plan. It never fetches, applies, or deletes them, even when the manifest lists them, and it does not reject the manifest either: the rest of the module still updates normally, and only the `vdlu/` paths are silently dropped. The trust anchor can change **only** by a full signed re-flash of the module zip, never over the wire. This complements the producer-side exclusion in `vdlu-pack` (which keeps those paths off the feed in the first place) with a second, independent guard on the device. The same change also lowered the hardening ceilings to **128 MiB per file** and **2 MiB per manifest**. Reported by Solomag (VD-Modules#1).

---

## What the tools-manifest closes

The slim fetch bootstrap downloads a static `curl` on first use for modules that do not ship their own. Because that binary runs as root, its own manifest signature (ed25519-mini) and its hash are **mandatory in any profile**, including `trusted`, before it is ever installed or executed. The webview is only transport. Trust comes from the on-device signature and hash check, never from the fact that a download succeeded.

---

## What an attacker CANNOT do

Even owning the feed, or sitting on the wire as a full MITM, an attacker cannot:

- **Write outside the module.** Absolute paths, `..`, `.`, control characters and trailing slashes are all rejected before any apply, and symlink redirection is caught again at apply time.
- **Delete outside the module.** `delete[]` entries pass the same path validation.
- **Inject a command.** No manifest value is interpolated into a shell or `awk system()`. `sha256` must be pure 64-hex or the whole manifest is rejected.
- **Ship unsigned code to a public install.** `hardened` makes the signature mandatory, and the profile is fail-closed by inversion, so no typo or mangled value downgrades that.
- **Sign a module update with a lower-trust key.** The module-update `key_id` is pinned to a fail-closed allowlist, checked before the pubkey is selected, so a leaked fingerprint-feed key sharing the keyring cannot sign a full root update.
- **Serve another module's signed feed here.** The signed `module` field must equal this `MODID`.
- **Roll you back.** Downgrade is blocked in every profile.
- **Corrupt a blob undetected.** Every downloaded blob is re-hashed against the manifest `sha256` in both profiles. A mismatch after three tries aborts the phase with nothing applied.
- **Swap in a fake root fetcher.** The bootstrapped `curl` is signature- and hash-checked before it is installed or run, in every profile.
- **Half-apply a corrupt update.** The transaction only reaches `DONE` when a re-hash of everything matches. A failed apply rolls back rather than overwrite without a backup.

---

See also: [[Feed Format]] for the manifest schema, [[Engine]] for the transaction these checks live in, and [[Architecture]] for the big picture.
