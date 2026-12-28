#!/usr/bin/env bash
# ======================================================================
#  VDLiveUpdate (VDLU)  ::  flashless, incremental module updates
#  A self-update engine for KernelSU/APatch/Magisk modules.
#
#  Copyright (C) 2026  VD171
#  SPDX-License-Identifier: Apache-2.0
#
#  Site           : https://vd171.ru
#  Site           : https://vd.priv8.ru
#  Site           : https://vd171.github.io/VD-Modules/
#  Source         : https://github.com/VD171/VDLiveUpdate
#  GitHub         : @VD171 https://github.com/VD171
#  XDA-Developers : @VD171 https://xdaforums.com/m/vd171.4699873/
#  Telegram       : @VD_Priv8 https://t.me/VD_Priv8
#  Channel        : @Priv8_VD https://t.me/Priv8_VD
#  Discord        : @VD.Priv8 https://discord.com/users/1296831918989639721
#  E-mail         : vd.priv8@pm.me
# ======================================================================
# Reproducible build of ed25519-mini (verify-only, dynamic against bionic libc).
# Needs Android NDK r29. Outputs <abi>/ed25519-mini for arm64-v8a, armeabi-v7a, x86, x86_64.
set -euo pipefail
cd "$(dirname "$0")"
NDK="${NDK:-${ANDROID_NDK_HOME:-}}"
[ -n "$NDK" ] || { echo "set NDK or ANDROID_NDK_HOME to Android NDK r29" >&2; exit 1; }
TC="$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin"

# Supply-chain guard: the sources must match the sha256 recorded in PROVENANCE.json before we compile,
# so a tampered tweetnacl.c/.h or main.c can never reach the toolchain. Abort on any mismatch.
verify_sources() {
  local want_c want_h want_main
  want_c=$(python3 -c 'import json;print(json.load(open("PROVENANCE.json"))["crypto"]["sha256_tweetnacl_c"])')
  want_h=$(python3 -c 'import json;print(json.load(open("PROVENANCE.json"))["crypto"]["sha256_tweetnacl_h"])')
  want_main=$(python3 -c 'import json;print(json.load(open("PROVENANCE.json"))["wrapper"]["sha256"])')
  check_src tweetnacl.c "$want_c"
  check_src tweetnacl.h "$want_h"
  check_src main.c "$want_main"
}
check_src() { # <file> <expected-sha256>
  local got
  got=$(sha256sum "$1" | cut -d' ' -f1)
  if [ "$got" != "$2" ]; then
    echo "PROVENANCE mismatch: $1 is $got, expected $2 - aborting" >&2
    exit 1
  fi
}
verify_sources

# API 26 = the lowest Android the modules support. From API 28 on the NDK packs relocations as RELR, which the
# linker of Android 8 does not apply: the verifier would not start there and no update could be verified.
build() {
  mkdir -p "$2"
  "$TC/$1" -O2 -ffunction-sections -fdata-sections -Wl,--gc-sections \
    -o "$2/ed25519-mini" main.c tweetnacl.c
  "$TC/llvm-strip" "$2/ed25519-mini"
  if "$TC/llvm-readelf" -d "$2/ed25519-mini" | grep -q RELR; then echo "$2: RELR relocations, will not load on Android 8" >&2; exit 1; fi
}
build aarch64-linux-android26-clang   arm64-v8a
build armv7a-linux-androideabi26-clang armeabi-v7a
build i686-linux-android26-clang      x86
build x86_64-linux-android26-clang    x86_64
