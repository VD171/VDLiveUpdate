#!/bin/sh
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
# producer-test.sh: the release-side tools on a throwaway feed. vdlu-gc must never remove a blob a retained
# release needs, and must refuse to prune whenever it cannot read a manifest it has to protect.
#
#   tools/producer-test.sh [path/to/vdlu-gc]     exit 0 = all pass, 1 = a case failed
set -u
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
gc=${1:-$here/producer/vdlu-gc}; pack=$here/producer/vdlu-pack
W=$(mktemp -d) || exit 2; trap 'rm -rf "$W"' EXIT
pass=0 fail=0
ck() { if [ "$2" = "$3" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL $1: got [$2] want [$3]"; fi; }
blobs() { ls "$F/blobs" | wc -l | tr -d ' '; }
release() { # version content: one file that changes every release, one that never does
	mkdir -p "$W/tree"; printf 'id=m\nversion=v%s\n' "$1" >"$W/tree/module.prop"; echo "$2" >"$W/tree/a.txt"; echo same >"$W/tree/b.txt"
	python3 "$pack" "$W/tree" "$F" m "$1" 2>/dev/null
}
feed() { F=$W/feed; rm -rf "$F" "$W/tree"; }
gcrun() { python3 "$gc" "$F" "$@" >"$W/out" 2>"$W/err"; }

feed; release 1 one; gcrun --apply; release 2 two; gcrun --apply
ck "a release with nothing to prune is still archived" "$(ls "$F/manifests" | tr '\n' ' ')" "1.json 2.json "
ck "the release before the current one keeps its blobs" "$(blobs)" 5
for v in 3 4 5 6; do release $v "v$v"; gcrun --apply; done
ck "only the retention window is kept" "$(blobs)" 9
feed; release 1 one; release 2 two; gcrun
ck "dry run by default: nothing removed" "$(blobs)/$(grep -c WOULD-REMOVE "$W/out")" 5/2
feed; release 1 one; gcrun --apply; release 2 two; echo '{"files":' >"$F/manifest.json"; gcrun --apply; rc=$?
ck "current manifest unreadable: refuses, removes nothing" "$rc/$(blobs)" 2/5
feed; release 1 one; gcrun --apply; release 2 two; rm "$F/manifest.json"; gcrun --apply; rc=$?
ck "current manifest absent: refuses, removes nothing" "$rc/$(blobs)" 2/5
feed; release 1 one; gcrun --apply; release 2 two; echo junk >"$F/manifests/1.json"; gcrun --apply; rc=$?
ck "an archived manifest unreadable: refuses" "$rc/$(blobs)" 2/5
feed; release 1 one; release 2 two; gcrun --apply --keep "$W/absent.json"; rc=$?
ck "a --keep file that cannot be read: refuses" "$rc/$(blobs)" 2/5
feed; release 1 one; cp "$F/manifest.json" "$W/keep.json"; release 2 two; gcrun --apply --keep "$W/keep.json"
ck "a --keep manifest protects its blobs" "$(blobs)" 5
feed; release 1 one; python3 "$pack" "$W/tree" "$F" m 2 --version-name 'v2 "x"' 2>/dev/null; rc=$?
ck "vdlu-pack refuses a version name the verifier would reject" "$rc/$(grep -c '"version":1' "$F/manifest.json")" 2/1
echo "producer-test: $pass passed, $fail failed"
[ "$fail" = 0 ]
